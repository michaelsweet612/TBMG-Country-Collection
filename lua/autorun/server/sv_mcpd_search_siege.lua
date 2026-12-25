--[[===========================================================================
    MCPD Active Search Mode + Building Barricade Siege & SWAT Breaching
    ---------------------------------------------------------------------------
    1. ACTIVE SEARCH MODE (automatic whenever Wanted Stars start flashing):
       - Tracks each wanted player's last known position (sight + gunshots).
       - As soon as stars begin flashing (police lost line-of-sight), nearby
         MCPD officers automatically fan out into walkable search waypoints
         around the last known area, walking and visibly scanning left/right.
       - If any searching officer spots the player, search cancels immediately
         and normal combat pursuit resumes.
       - Once the escape timer expires and stars drop to 0, officers cleanly
         call off the search, announce giving up, and return to calm idle.

    2. BUILDING BARRICADE SIEGE (surround -> megaphone -> civilian negotiation
       -> SWAT-only door breach via Breaching Shotgun OR C4 + Stand Back):
       - Players can lock/unlock any building door easily with [ALT] + [E]
         or console command `tbmg_lock_door`.
       - When a wanted player barricades themselves indoors behind a locked or
         prop-barricaded closed door while police are outside:
         * Regular MCPD officers surround the exterior of the building.
         * One lead officer raises a visible 3D Megaphone and demands surrender.
         * If living civilians (`npc_citizen`) are inside the building with the
           player, the megaphone officer attempts negotiation ("Hey! Can we
           negotiate? You don't have to hurt people!").
         * If the player does not respond or refuses to come out, ONLY SWAT
           (`Rank 5`) are called in to breach the door!
         * SWAT breaches using EITHER:
           - Breaching Shotgun: shoots the door lock without warning,
             immediately unlocking and blasting the door wide open.
           - Breaching C4: plants a blinking/beeping C4 on the door, yells
             stand back, ALL SWAT & nearby officers sprint back to safe cover,
             C4 blows the door violently wide open, then SWAT storms in!
===========================================================================--]]

if not SERVER then return end

util.AddNetworkString("MCPD_MegaphoneCallout")
util.AddNetworkString("MCPD_SiegeBlastFX")

local CV_SearchEnabled = CreateConVar("tbmg_police_search_mode", "1", bit.bor(FCVAR_ARCHIVE), "Enable automatic MCPD search mode when wanted stars flash.", 0, 1)
local CV_SiegeEnabled  = CreateConVar("tbmg_police_barricade_siege", "1", bit.bor(FCVAR_ARCHIVE), "Enable MCPD building surround, megaphone negotiation, and SWAT door breaching.", 0, 1)
local CV_BreachMode    = CreateConVar("tbmg_siege_breach_mode", "0", bit.bor(FCVAR_ARCHIVE), "SWAT siege breach method: 0 = Random (Shotgun/C4/Ram), 1 = Breaching Shotgun, 2 = C4, 3 = Battering Ram.", 0, 3)

MCPD_SIEGE = MCPD_SIEGE or {}
local S = MCPD_SIEGE

local UP = Vector(0, 0, 1)
local DOOR_CLASSES = {
    prop_door_rotating = true,
    func_door_rotating = true,
    func_door          = true,
}

local Searches = {}   -- [ply] = search state
local Sieges   = {}   -- [ply] = active barricade siege state
local Cooldowns = {}  -- [ply] = CurTime() when next siege may start
local LastKnown = {}  -- [ply] = { pos = Vector, time = CurTime() }
local PrevStars = {}  -- [ply] = previous star count for give-up detection

-- ============================================================================
-- HELPERS
-- ============================================================================

local function ActiveMCPD()
    return MCPD_POLICE and MCPD_POLICE.GetActiveMCPDTable and MCPD_POLICE.GetActiveMCPDTable()
end

local function Alive(ent)
    return IsValid(ent) and ent:Health() > 0
end

local function FlatDir(v)
    local f = Vector(v.x, v.y, 0)
    if f:LengthSqr() < 0.01 then return Vector(1, 0, 0) end
    return f:GetNormalized()
end

local function IsDoorClosed(door)
    if not IsValid(door) then return false end
    if door:GetClass() == "prop_door_rotating" then
        return (door:GetInternalVariable("m_eDoorState") or 0) == 0
    end
    return (door:GetInternalVariable("m_toggle_state") or 1) == 1
end

local function IsDoorLocked(door)
    if not IsValid(door) then return false end
    if door.TBMG_PlayerLocked then return true end
    local locked = door:GetInternalVariable("m_bLocked")
    return locked == true or locked == 1
end

local function IsDoorPropBarricaded(door)
    if not IsValid(door) then return false end
    local c = door:WorldSpaceCenter()
    for _, ent in ipairs(ents.FindInSphere(c, 88)) do
        if IsValid(ent) and ent ~= door and (ent:GetClass() == "prop_physics" or ent:GetClass() == "prop_physics_multiplayer") then
            local phys = ent:GetPhysicsObject()
            if IsValid(phys) and phys:GetMass() >= 18 then
                return true
            end
        end
    end
    return false
end

local function IsPlayerIndoors(ply)
    if not IsValid(ply) then return false end
    local startPos = ply:GetPos() + Vector(0, 0, 48)
    local tr = util.TraceLine({
        start  = startPos,
        endpos = startPos + Vector(0, 0, 440),
        filter = ply,
        mask   = MASK_SOLID_BRUSHONLY,
    })
    return tr.Hit and not tr.HitSky
end

local function SnapFloor(pos)
    local tr = util.TraceLine({
        start  = pos + Vector(0, 0, 48),
        endpos = pos - Vector(0, 0, 220),
        mask   = MASK_SOLID_BRUSHONLY,
    })
    return tr.Hit and tr.HitPos or pos
end

local function ClearStepPos(origin, target)
    local tr = util.TraceHull({
        start  = origin + Vector(0, 0, 16),
        endpos = target + Vector(0, 0, 16),
        mins   = Vector(-15, -15, 0),
        maxs   = Vector(15, 15, 64),
        mask   = MASK_SOLID_BRUSHONLY,
    })
    if not tr.Hit then return SnapFloor(target) end
    local dir = FlatDir(target - origin)
    return SnapFloor(tr.HitPos - dir * 20)
end

local function SendMegaphoneBanner(ply, speaker, message, mode)
    if not IsValid(ply) then return end
    net.Start("MCPD_MegaphoneCallout")
        net.WriteString(speaker or "MCPD OFFICER")
        net.WriteString(message or "")
        net.WriteString(mode or "demand") -- "demand", "negotiate", "swat", "c4", "search", "giveup"
    net.Send(ply)
end

local function MoveOfficer(npc, pos, run, now)
    if not Alive(npc) then return true end
    if npc:GetPos():DistToSqr(pos) < 40 * 40 then
        npc:StopMoving()
        return true
    end
    if now >= (npc._TBMG_SiegeNextGo or 0) or not npc._TBMG_SiegeGoal or npc._TBMG_SiegeGoal:DistToSqr(pos) > 500 then
        npc._TBMG_SiegeNextGo = now + 1.15
        npc._TBMG_SiegeGoal = pos
        npc:SetLastPosition(pos)
        npc:SetSchedule(run and SCHED_FORCED_GO_RUN or SCHED_FORCED_GO)
    end
    return false
end

local function FacePos(npc, targetPos)
    if not Alive(npc) then return end
    local ang = (targetPos - npc:GetPos()):Angle()
    npc:SetAngles(Angle(0, ang.y, 0))
end

local function ShoveBarricadeProps(doorMid, inwardDir, power)
    for _, ent in ipairs(ents.FindInSphere(doorMid, 120)) do
        if IsValid(ent) and (ent:GetClass() == "prop_physics" or ent:GetClass() == "prop_physics_multiplayer") then
            local phys = ent:GetPhysicsObject()
            if IsValid(phys) then
                if not phys:IsMotionEnabled() then
                    phys:EnableMotion(true)
                end
                phys:Wake()
                phys:SetVelocity(inwardDir * power + Vector(math.Rand(-70, 70), math.Rand(-70, 70), 170))
                phys:AddAngleVelocity(VectorRand() * 240)
            end
        end
    end
end

function S.IsActive(ply)
    return IsValid(ply) and Sieges[ply] ~= nil
end

function S.IsSearching(ply)
    return IsValid(ply) and Searches[ply] ~= nil
end

-- ============================================================================
-- EASY DOOR LOCK / UNLOCK UTILITY FOR BARRICADING ([ALT] + [E] or tbmg_lock_door)
-- ============================================================================

local function TogglePlayerDoorLock(ply)
    if not (IsValid(ply) and ply:Alive()) then return false end
    local tr = util.TraceLine({
        start  = ply:EyePos(),
        endpos = ply:EyePos() + ply:GetAimVector() * 115,
        filter = ply,
    })
    local door = tr.Entity
    if not (IsValid(door) and DOOR_CLASSES[door:GetClass()]) then return false end

    local now = CurTime()
    if (ply._TBMG_NextDoorLock or 0) > now then return true end
    ply._TBMG_NextDoorLock = now + 0.55

    if IsDoorLocked(door) then
        door.TBMG_PlayerLocked = false
        door:Fire("Unlock")
        door:EmitSound("doors/door_latch3.wav", 75, 108)
        if TBMG_NotifyEvent then
            TBMG_NotifyEvent(ply, "[Door] Door UNLOCKED.")
        else
            ply:PrintMessage(HUD_PRINTCENTER, "Door UNLOCKED")
        end
    else
        door.TBMG_PlayerLocked = true
        if not IsDoorClosed(door) then
            door:Fire("Close")
        end
        door:Fire("Lock")
        door:EmitSound("doors/door_latch1.wav", 78, 92)
        if TBMG_NotifyEvent then
            TBMG_NotifyEvent(ply, "[Door] Door LOCKED — police must negotiate or call SWAT to breach!")
        else
            ply:PrintMessage(HUD_PRINTCENTER, "Door LOCKED")
        end
    end
    return true
end

hook.Add("KeyPress", "MCPD_Siege_AltELockDoor", function(ply, key)
    if key == IN_USE and IsValid(ply) and ply:KeyDown(IN_WALK) then
        TogglePlayerDoorLock(ply)
    end
end)

concommand.Add("tbmg_lock_door", function(ply)
    if IsValid(ply) then
        if not TogglePlayerDoorLock(ply) then
            ply:PrintMessage(HUD_PRINTCENTER, "Look closely at a door to lock/unlock it")
        end
    end
end)

-- ============================================================================
-- FEATURE 1: AUTOMATIC ACTIVE POLICE SEARCH MODE (WHEN STARS START FLASHING)
-- ============================================================================

local SEARCH_VOICES = {
    "npc/metropolice/vo/searchingforsuspect.wav",
    "npc/metropolice/vo/investigating10-103.wav",
    "npc/metropolice/vo/checkformiscount.wav",
    "npc/metropolice/vo/unitis10-8standingby.wav",
}

local function PickSearchWaypoint(center, angleDeg, dist)
    local rad = math.rad(angleDeg)
    local raw = center + Vector(math.cos(rad) * dist, math.sin(rad) * dist, 0)
    return ClearStepPos(center, raw)
end

local function ReleaseSearch(ply, didGiveUp)
    local sr = Searches[ply]
    if not sr then return end

    local speakerCop = nil
    local bestDistSqr = math.huge
    local plyPos = IsValid(ply) and ply:GetPos() or sr.origin

    for npc, rec in pairs(sr.officers) do
        if rec.state then
            rec.state.tactical = nil
            rec.state.searchOwner = nil
        end
        if Alive(npc) then
            npc._TBMG_SiegeGoal = nil
            npc:StopMoving()
            npc:ClearSchedule()
            if didGiveUp then
                npc:SetEnemy(NULL)
                npc:SetSchedule(SCHED_IDLE_STAND)
                local d2 = npc:GetPos():DistToSqr(plyPos)
                if d2 < bestDistSqr then
                    bestDistSqr = d2
                    speakerCop = npc
                end
            end
        end
    end

    if didGiveUp and IsValid(ply) and ply:Alive() then
        if Alive(speakerCop) then
            speakerCop:EmitSound("npc/metropolice/vo/clearandcode100.wav", 84, 100)
        end
        SendMegaphoneBanner(ply, "MCPD DISPATCH", "Unable to locate suspect — all units stand down, search called off.", "giveup")
    end

    Searches[ply] = nil
end

local function UpdateSearchForPlayer(ply, stars, flashing, active, now)
    local sr = Searches[ply]

    -- Abort search if player died, cleared wanted level, entered barricade siege, or stopped flashing
    if not CV_SearchEnabled:GetBool() or not IsValid(ply) or not ply:Alive() or S.IsActive(ply) then
        if sr then ReleaseSearch(ply, false) end
        return
    end

    if stars <= 0 then
        if sr then
            -- Stars dropped to 0 while police were actively searching -> they gave up!
            ReleaseSearch(ply, true)
        end
        return
    end

    if not flashing then
        if sr then
            ReleaseSearch(ply, false)
        end
        return
    end

    -- Player's stars ARE flashing! Start or continue active Search Mode automatically.
    local lk = LastKnown[ply]
    local center = (lk and lk.pos) or ply:GetPos()

    if not sr then
        sr = {
            origin      = center,
            startedAt   = now,
            nextRecruit = 0,
            nextChatter = now + 4.5,
            officers    = {},
        }
        Searches[ply] = sr

        -- Recruit initial search squad immediately
        local candidates = {}
        for npc, state in pairs(active) do
            if Alive(npc) and not state.isParking and not state.standoffLocked and not state.nonLethalLocked
                and not state.batonBeatdown and not state.tactical and not state.siegeLocked and not state.searchOwner then
                local d2 = npc:GetPos():DistToSqr(center)
                if d2 < 2800 * 2800 then
                    candidates[#candidates + 1] = { npc = npc, state = state, d2 = d2 }
                end
            end
        end
        table.sort(candidates, function(a, b) return a.d2 < b.d2 end)

        local maxSearchers = math.min(#candidates, 10)
        for i = 1, maxSearchers do
            local c = candidates[i]
            c.state.tactical = true
            c.state.searchOwner = ply
            local ang = (i / math.max(1, maxSearchers)) * 360 + math.Rand(-22, 22)
            local dist = math.Rand(170, 620)
            local wp = PickSearchWaypoint(center, ang, dist)
            sr.officers[c.npc] = {
                state      = c.state,
                waypoint   = wp,
                scanUntil  = 0,
                scanBaseYaw = 0,
                scanPhase  = math.Rand(0, math.pi * 2),
                nextPick   = now + math.Rand(4.5, 7.5),
            }
        end

        if maxSearchers > 0 then
            local lead = candidates[1].npc
            if Alive(lead) then
                lead:EmitSound("npc/metropolice/vo/searchingforsuspect.wav", 85, 100)
            end
            SendMegaphoneBanner(ply, "MCPD SEARCH MODE", "Visual lost — officers are fanning out to search the area!", "search")
        end
    end

    -- Periodically recruit any newly-freed nearby officers into the search
    if now >= sr.nextRecruit then
        sr.nextRecruit = now + 3.0
        local count = table.Count(sr.officers)
        if count < 10 then
            for npc, state in pairs(active) do
                if count >= 10 then break end
                if Alive(npc) and not sr.officers[npc] and not state.isParking and not state.standoffLocked
                    and not state.nonLethalLocked and not state.batonBeatdown and not state.tactical
                    and not state.siegeLocked and not state.searchOwner then
                    if npc:GetPos():DistToSqr(sr.origin) < 2600 * 2600 then
                        state.tactical = true
                        state.searchOwner = ply
                        local wp = PickSearchWaypoint(sr.origin, math.Rand(0, 360), math.Rand(180, 680))
                        sr.officers[npc] = {
                            state      = state,
                            waypoint   = wp,
                            scanUntil  = 0,
                            scanBaseYaw = 0,
                            scanPhase  = math.Rand(0, math.pi * 2),
                            nextPick   = now + math.Rand(4.5, 7.5),
                        }
                        count = count + 1
                    end
                end
            end
        end
    end

    -- Check if any searching officer spots the player OR advance their search/look-around behavior
    local hiddenInBush = ply:GetNWBool("TBMG_HiddenInBush", false)
    local chatterCop = nil

    for npc, rec in pairs(sr.officers) do
        if not Alive(npc) or rec.state.standoffLocked or rec.state.nonLethalLocked or rec.state.siegeLocked then
            if rec.state then
                rec.state.tactical = nil
                rec.state.searchOwner = nil
            end
            sr.officers[npc] = nil
        else
            -- Did this searching officer spot the suspect?
            if not hiddenInBush and npc:GetPos():DistToSqr(ply:GetPos()) < 2200 * 2200 and npc:Visible(ply) then
                npc:EmitSound("npc/metropolice/vo/contactwith243suspect.wav", 88, 102)
                LastKnown[ply] = { pos = ply:GetPos(), time = now }
                ReleaseSearch(ply, false)
                npc:SetEnemy(ply)
                npc:UpdateEnemyMemory(ply, ply:GetPos())
                return
            end

            chatterCop = chatterCop or npc
            npc:SetEnemy(NULL)

            if now < rec.scanUntil then
                -- Standing at search point: actively look left & right scanning corners!
                npc:StopMoving()
                local sweep = math.sin((now - (rec.scanUntil - 2.6)) * 2.4 + rec.scanPhase) * 68
                npc:SetAngles(Angle(0, math.NormalizeAngle(rec.scanBaseYaw + sweep), 0))
            else
                local arrived = MoveOfficer(npc, rec.waypoint, false, now)
                if arrived or now >= rec.nextPick then
                    if arrived and rec.scanUntil == 0 then
                        rec.scanUntil   = now + math.Rand(2.2, 3.0)
                        rec.scanBaseYaw = npc:GetAngles().y
                    else
                        -- Pick a fresh search point around the last known area
                        rec.scanUntil = 0
                        local basePos = (LastKnown[ply] and LastKnown[ply].pos) or sr.origin
                        rec.waypoint  = PickSearchWaypoint(basePos, math.Rand(0, 360), math.Rand(160, 740))
                        rec.nextPick  = now + math.Rand(5.0, 8.5)
                        npc._TBMG_SiegeGoal = nil
                    end
                end
            end
        end
    end

    if now >= sr.nextChatter and Alive(chatterCop) then
        sr.nextChatter = now + math.Rand(6.5, 10.5)
        chatterCop:EmitSound(SEARCH_VOICES[math.random(#SEARCH_VOICES)], 80, math.random(96, 104))
    end
end

-- ============================================================================
-- FEATURE 2: BUILDING BARRICADE SIEGE (SURROUND -> MEGAPHONE -> NEGOTIATE -> SWAT BREACH)
-- ============================================================================

local function FindBarricadeDoor(ply, active)
    if not IsPlayerIndoors(ply) then return nil end

    -- Find nearest outside officer to establish which side is "outside"
    local plyPos = ply:GetPos()
    local outsideCops = {}
    for npc, state in pairs(active) do
        if Alive(npc) and not state.isParking and not state.standoffLocked and not state.nonLethalLocked then
            local d2 = npc:GetPos():DistToSqr(plyPos)
            if d2 < 1650 * 1650 and not npc:Visible(ply) then
                outsideCops[#outsideCops + 1] = npc
            end
        end
    end
    if #outsideCops == 0 then return nil end

    local bestDoor, bestScore = nil, math.huge
    for _, door in ipairs(ents.FindInSphere(plyPos, 540)) do
        if IsValid(door) and DOOR_CLASSES[door:GetClass()] and IsDoorClosed(door)
            and (door.TBMG_SiegeBreachedUntil or 0) < CurTime() then

            local locked = IsDoorLocked(door)
            local barricaded = IsDoorPropBarricaded(door)
            -- ONLY trigger barricade siege when police KNOW they can't get in (locked or prop-barricaded!)
            if locked or barricaded then
                local mins, maxs = door:OBBMins(), door:OBBMaxs()
                local size = maxs - mins
                local thin = size.x < size.y
                local n = FlatDir(thin and door:GetForward() or door:GetRight())
                local c = door:WorldSpaceCenter()
                local plySide = (plyPos - c):Dot(n)

                if math.abs(plySide) > 10 and math.abs(plySide) < 460 and math.abs(plyPos.z - c.z) < 120 then
                    -- Check if at least one cop is on the opposite (outside) side of this door
                    local hasOutsideCop = false
                    local outSign = (plySide > 0) and -1 or 1
                    for _, cop in ipairs(outsideCops) do
                        local copSide = (cop:GetPos() - c):Dot(n)
                        if copSide * outSign > 18 and math.abs(cop:GetPos().z - c.z) < 170 then
                            hasOutsideCop = true
                            break
                        end
                    end

                    if hasOutsideCop then
                        local d2 = c:DistToSqr(plyPos)
                        if d2 < bestScore then
                            bestScore = d2
                            bestDoor = {
                                ent        = door,
                                mid        = c,
                                out        = n * outSign,
                                half       = math.max(18, (thin and size.y or size.x) * 0.5),
                                locked     = locked,
                                barricaded = barricaded,
                            }
                        end
                    end
                end
            end
        end
    end
    return bestDoor
end

local function CountCiviliansInside(ply, doorInfo)
    local count = 0
    local plyPos = ply:GetPos()
    for _, ent in ipairs(ents.FindInSphere(plyPos, 560)) do
        if IsValid(ent) and ent:IsNPC() and ent:Health() > 0 and ent:GetClass() == "npc_citizen" then
            if not ent.IsTBMGRPGGang and not ent.IsSketchyGunDealer and not ent.IsMCPDOfficer
                and not ent.IsGrigoriBrotherHostile and not ent.IsMCPDDetained then
                -- Same side of door as player (inside the building)
                local side = (ent:GetPos() - doorInfo.mid):Dot(doorInfo.out)
                if side < 16 and math.abs(ent:GetPos().z - plyPos.z) < 130 then
                    count = count + 1
                end
            end
        end
    end
    return count
end

local function CleanupSiege(ply, reasonCooldown)
    local sg = Sieges[ply]
    if not sg then return end

    if IsValid(sg.c4Prop) then
        sg.c4Prop:Remove()
    end

    if Alive(sg.megaphoneCop) then
        sg.megaphoneCop:SetNWBool("MCPD_HoldingMegaphone", false)
    end

    for _, rec in ipairs(sg.perimeter or {}) do
        if rec.state then
            rec.state.tactical = nil
            rec.state.siegeLocked = nil
        end
        if Alive(rec.npc) then
            rec.npc:SetNWBool("MCPD_HoldingMegaphone", false)
            rec.npc._TBMG_SiegeGoal = nil
            rec.npc:StopMoving()
        end
    end

    for _, rec in ipairs(sg.swatTeam or {}) do
        if rec.state then
            rec.state.tactical = nil
            rec.state.siegeLocked = nil
        end
        if Alive(rec.npc) then
            rec.npc:SetNWBool("MCPD_UsingMirrorGun", false)
            rec.npc:SetNWBool("MCPD_HoldingBatteringRam", false)
            rec.npc._TBMG_SiegeGoal = nil
            rec.npc:StopMoving()
        end
    end

    Sieges[ply] = nil
    if IsValid(ply) then
        Cooldowns[ply] = CurTime() + (reasonCooldown or 18)
    end
end

local function ComputePerimeterPositions(door)
    local c, out = door.mid, door.out
    local right = (-out):Cross(UP)
    local angles = { 0, -34, 34, -62, 62, -82, 82, -18 }
    local dists  = { 225, 250, 250, 285, 285, 310, 310, 295 }
    local outPositions = {}
    for i = 1, #angles do
        local rad = math.rad(angles[i])
        local dir = out * math.cos(rad) + right * math.sin(rad)
        outPositions[i] = ClearStepPos(c + out * 45, c + dir * dists[i])
    end
    return outPositions
end

local function ComputeStandBackPositions(door, count)
    local c, out = door.mid, door.out
    local right = (-out):Cross(UP)
    local angles = { -42, 42, -68, 68, -22, 22, -84, 84 }
    local positions = {}
    for i = 1, math.max(count, 4) do
        local a = angles[((i - 1) % #angles) + 1]
        local rad = math.rad(a)
        local dir = out * math.cos(rad) + right * math.sin(rad)
        positions[i] = ClearStepPos(c + out * 48, c + dir * 290)
    end
    return positions
end

local function GatherOrSpawnSWAT(sg, ply, active, now)
    local team = {}
    local used = {}
    local c = sg.door.mid

    -- Gather existing nearby SWAT ONLY (state.isSWAT == true, Rank 5)
    local existing = {}
    for npc, state in pairs(active) do
        if Alive(npc) and state.isSWAT and not state.isParking and not state.standoffLocked and not state.nonLethalLocked then
            local d2 = npc:GetPos():DistToSqr(c)
            if d2 < 2400 * 2400 then
                existing[#existing + 1] = { npc = npc, state = state, d2 = d2 }
            end
        end
    end
    table.sort(existing, function(a, b) return a.d2 < b.d2 end)

    for i = 1, math.min(#existing, 4) do
        local e = existing[i]
        e.state.tactical = true
        e.state.siegeLocked = true
        used[e.npc] = true
        team[#team + 1] = { npc = e.npc, state = e.state }
    end

    -- Release any SWAT from the perimeter list so they aren't double-commanded
    for idx = #sg.perimeter, 1, -1 do
        if used[sg.perimeter[idx].npc] then
            table.remove(sg.perimeter, idx)
        end
    end

    -- Spawn fresh SWAT (Rank 5 ONLY) around the corner if fewer than 3 SWAT are on scene
    local needed = math.max(0, 4 - #team)
    if needed > 0 and MCPD_POLICE and MCPD_POLICE.SpawnArmedOfficerAt then
        local spawnBase = (MCPD_POLICE.FindReinforcementSpawnPos and MCPD_POLICE.FindReinforcementSpawnPos(ply))
            or ClearStepPos(c + sg.door.out * 60, c + sg.door.out * 460)
        for i = 1, needed do
            local off = Vector(math.Rand(-70, 70), math.Rand(-70, 70), 0)
            local pos = SnapFloor(spawnBase + off) + Vector(0, 0, 6)
            local swat = MCPD_POLICE.SpawnArmedOfficerAt(pos, 5, ply)
            if Alive(swat) then
                local st = active[swat]
                if st then
                    st.tactical = true
                    st.siegeLocked = true
                    team[#team + 1] = { npc = swat, state = st }
                end
            end
        end
    end

    return team
end

local function BlastDoorWideOpen(doorInfo, breacher, speed, isC4)
    local ent = doorInfo.ent
    if not IsValid(ent) then return end

    ent.TBMG_PlayerLocked = false
    ent.TBMG_SiegeBreachedUntil = CurTime() + 50
    ent.TBMG_BreachedUntil = CurTime() + 50
    ent:Fire("Unlock")

    if ent:GetClass() == "prop_door_rotating" then
        ent:Fire("SetSpeed", tostring(speed or 750))
        ent:Fire("OpenAwayFrom", "!activator", 0, breacher, breacher)
        timer.Simple(2.5, function()
            if IsValid(ent) then
                ent:Fire("SetSpeed", "100")
            end
        end)
    else
        ent:Fire("Open", "", 0, breacher, breacher)
    end

    ShoveBarricadeProps(doorInfo.mid, -doorInfo.out, isC4 and 560 or 340)
end

local function StartBarricadeSiege(ply, doorInfo, active, now)
    -- Stop search mode and any generic SWAT tactics hunt if active
    if Searches[ply] then ReleaseSearch(ply, false) end
    if MCPD_TACTICS and MCPD_TACTICS.Hunts and MCPD_TACTICS.Hunts[ply] and MCPD_TACTICS.Release then
        MCPD_TACTICS.Release(MCPD_TACTICS.Hunts[ply], now, 5)
    end

    local perimeterPos = ComputePerimeterPositions(doorInfo)
    local perimeter = {}

    -- Gather nearby MCPD officers outside to surround the building
    local cops = {}
    for npc, state in pairs(active) do
        if Alive(npc) and not state.isParking and not state.standoffLocked and not state.nonLethalLocked
            and not state.batonBeatdown and not state.siegeLocked then
            local d2 = npc:GetPos():DistToSqr(doorInfo.mid)
            if d2 < 1900 * 1900 then
                cops[#cops + 1] = { npc = npc, state = state, d2 = d2, isSWAT = state.isSWAT and true or false }
            end
        end
    end
    -- Prefer regular patrol officers for outer surround + megaphone (keep SWAT ready for breach)
    table.sort(cops, function(a, b)
        if a.isSWAT ~= b.isSWAT then return not a.isSWAT end
        return a.d2 < b.d2
    end)

    for i = 1, math.min(#cops, #perimeterPos) do
        local c = cops[i]
        c.state.tactical = true
        c.state.siegeLocked = true
        perimeter[#perimeter + 1] = {
            npc   = c.npc,
            state = c.state,
            pos   = perimeterPos[i],
        }
    end

    -- Ensure at least 2 officers are surrounding the building
    if #perimeter < 2 and MCPD_POLICE and MCPD_POLICE.SpawnArmedOfficerAt then
        local base = (MCPD_POLICE.FindReinforcementSpawnPos and MCPD_POLICE.FindReinforcementSpawnPos(ply))
            or ClearStepPos(doorInfo.mid + doorInfo.out * 60, doorInfo.mid + doorInfo.out * 360)
        for i = #perimeter + 1, 3 do
            local cop = MCPD_POLICE.SpawnArmedOfficerAt(SnapFloor(base + Vector(math.Rand(-60, 60), math.Rand(-60, 60), 0)) + Vector(0, 0, 6), 1, ply)
            if Alive(cop) and active[cop] then
                active[cop].tactical = true
                active[cop].siegeLocked = true
                perimeter[#perimeter + 1] = {
                    npc   = cop,
                    state = active[cop],
                    pos   = perimeterPos[i] or perimeterPos[1],
                }
            end
        end
    end

    if #perimeter == 0 then return end

    local megaphoneCop = perimeter[1].npc
    if Alive(megaphoneCop) then
        megaphoneCop:SetNWBool("MCPD_HoldingMegaphone", true)
    end

    local civCount = CountCiviliansInside(ply, doorInfo)

    Sieges[ply] = {
        door          = doorInfo,
        phase         = "megaphone",
        startedAt     = now,
        phaseAt       = now,
        perimeter     = perimeter,
        megaphoneCop  = megaphoneCop,
        hasCivilians  = civCount > 0,
        civCount      = civCount,
        spoken1       = false,
        spoken2       = false,
        swatTeam      = {},
        breachMethod  = nil,
        c4Prop        = nil,
        c4DetAt       = 0,
        c4NextBeep    = 0,
        entryAt       = 0,
    }
end

local function EscalateToSWAT(sg, ply, active, now)
    if Alive(sg.megaphoneCop) then
        sg.megaphoneCop:SetNWBool("MCPD_HoldingMegaphone", false)
    end

    sg.phase = "swat_approach"
    sg.phaseAt = now
    sg.swatTeam = GatherOrSpawnSWAT(sg, ply, active, now)

    local modeCV = CV_BreachMode:GetInt()
    if modeCV == 1 then
        sg.breachMethod = "shotgun"
    elseif modeCV == 2 then
        sg.breachMethod = "c4"
    elseif modeCV == 3 then
        sg.breachMethod = "ram"
    else
        local methods = { "shotgun", "c4", "ram" }
        sg.breachMethod = methods[math.random(#methods)]
    end

    if #sg.swatTeam == 0 then
        CleanupSiege(ply, 12)
        return
    end

    -- Equip lead breacher with our tactical Breaching Shotgun or Battering Ram
    local breacher = sg.swatTeam[1]
    if sg.breachMethod == "shotgun" and Alive(breacher.npc) and MCPD_POLICE and MCPD_POLICE.SetMCPDWeapon then
        MCPD_POLICE.SetMCPDWeapon(breacher.npc, breacher.state, "weapon_tbmg_breaching_shotgun", false)
    elseif sg.breachMethod == "ram" and Alive(breacher.npc) then
        breacher.npc:SetNWBool("MCPD_HoldingBatteringRam", true)
    end

    if Alive(breacher.npc) then
        breacher.npc:EmitSound("npc/metropolice/vo/allunitsmovein.wav", 86, 98)
    end
    SendMegaphoneBanner(ply, "MCPD DISPATCH", "No response from suspect — SWAT team deployed to mirror & breach the door!", "swat")
end

local function ExecuteRamBreach(sg, ply, now)
    local door = sg.door
    local breacher = sg.swatTeam[1]
    if not (breacher and Alive(breacher.npc)) or not IsValid(door.ent) then
        CleanupSiege(ply, 10)
        return
    end

    FacePos(breacher.npc, door.mid)
    breacher.npc:StopMoving()
    breacher.npc:SetNWBool("MCPD_HoldingBatteringRam", true)
    if MCPD_POLICE and MCPD_POLICE.PlayOneShot then
        MCPD_POLICE.PlayOneShot(breacher.npc, breacher.state, "kickdoorbaton", false, true)
    end
    breacher.npc:EmitSound("npc/metropolice/vo/breakhisdoor.wav", 90, 98)

    local bNpc = breacher.npc
    local entDoor = door.ent
    timer.Simple(0.32, function()
        if not IsValid(entDoor) then return end
        entDoor:EmitSound("physics/metal/metal_solid_impact_hard4.wav", 104, 84)
        entDoor:EmitSound("physics/wood/wood_panel_break1.wav", 98, 86)
        entDoor:EmitSound("physics/wood/wood_crate_break2.wav", 96, 92)
        util.ScreenShake(door.mid, 10, 10, 0.5, 480)

        local ed = EffectData()
        ed:SetOrigin(door.mid + door.out * 4)
        ed:SetNormal(door.out)
        ed:SetScale(2.4)
        ed:SetMagnitude(3)
        util.Effect("MetalSpark", ed, true, true)
        util.Effect("GlassImpact", ed, true, true)

        BlastDoorWideOpen(door, IsValid(bNpc) and bNpc or game.GetWorld(), 860, false)
        if IsValid(bNpc) then
            bNpc:SetNWBool("MCPD_HoldingBatteringRam", false)
        end
    end)

    SendMegaphoneBanner(ply, "SWAT BREACH", "SWAT smashed the door open with a Battering Ram — MOVE IN!", "swat")
    sg.phase = "swat_entry"
    sg.phaseAt = now
    sg.entryAt = now + 0.55
end

local function ExecuteShotgunBreach(sg, ply, now)
    local door = sg.door
    local breacher = sg.swatTeam[1]
    if not (breacher and Alive(breacher.npc)) or not IsValid(door.ent) then
        CleanupSiege(ply, 10)
        return
    end

    FacePos(breacher.npc, door.mid)
    breacher.npc:StopMoving()

    -- Shoot the door lock point-blank without warning!
    local lockPos = door.mid + door.out * 4 - Vector(0, 0, 4)
    breacher.npc:EmitSound("weapons/shotgun/shotgun_fire7.wav", 105, 96)
    door.ent:EmitSound("physics/metal/metal_box_impact_bullet1.wav", 95, 92)
    door.ent:EmitSound("physics/wood/wood_panel_break1.wav", 95, 88)

    local ed = EffectData()
    ed:SetOrigin(lockPos)
    ed:SetNormal(door.out)
    ed:SetMagnitude(3)
    ed:SetScale(2)
    util.Effect("MetalSpark", ed, true, true)
    util.Effect("StunstickImpact", ed, true, true)

    -- Rapid second breaching round 0.14s later + instant unlock & blast wide open!
    local entDoor = door.ent
    local bNpc = breacher.npc
    BlastDoorWideOpen(door, bNpc, 760, false)

    timer.Simple(0.14, function()
        if IsValid(bNpc) then
            bNpc:EmitSound("weapons/shotgun/shotgun_dbl_fire7.wav", 100, 102)
        end
        if IsValid(entDoor) then
            local ed2 = EffectData()
            ed2:SetOrigin(lockPos)
            ed2:SetNormal(door.out)
            ed2:SetMagnitude(3)
            util.Effect("MetalSpark", ed2, true, true)
        end
    end)

    SendMegaphoneBanner(ply, "SWAT BREACH", "SWAT blasted the lock with a breaching shotgun — MOVE IN!", "swat")
    sg.phase = "swat_entry"
    sg.phaseAt = now
    sg.entryAt = now + 0.25
end

local function PlantBreachingC4(sg, ply, now)
    local door = sg.door
    local breacher = sg.swatTeam[1]
    if not (breacher and Alive(breacher.npc)) or not IsValid(door.ent) then
        CleanupSiege(ply, 10)
        return
    end

    FacePos(breacher.npc, door.mid)
    breacher.npc:StopMoving()

    local c4 = ents.Create("prop_dynamic")
    if IsValid(c4) then
        local mdl = util.IsValidModel("models/weapons/w_c4_planted.mdl") and "models/weapons/w_c4_planted.mdl" or "models/Items/combine_rifle_ammo01.mdl"
        c4:SetModel(mdl)
        c4:SetPos(door.mid + door.out * 7)
        c4:SetAngles(door.out:Angle() + Angle(90, 0, 0))
        c4:Spawn()
        c4:SetParent(door.ent)
        c4:SetNWBool("MCPD_SiegeC4", true)
        c4:SetNWFloat("MCPD_SiegeC4DetTime", now + 3.4)
        sg.c4Prop = c4
    end

    door.ent:EmitSound("buttons/button17.wav", 85, 115)
    breacher.npc:EmitSound("npc/metropolice/vo/takecover.wav", 90, 100)

    -- Compute stand-back positions so EVERY SWAT & perimeter officer sprints back to safety!
    sg.standBackPos = ComputeStandBackPositions(door, #sg.swatTeam + #sg.perimeter)
    sg.c4DetAt      = now + 3.4
    sg.c4NextBeep   = now + 0.65
    sg.phase        = "c4_standback"
    sg.phaseAt      = now

    SendMegaphoneBanner(ply, "SWAT BREACHER", "Breaching C4 planted on the door — ALL UNITS STAND BACK!", "c4")
end

local function DetonateBreachingC4(sg, ply, now)
    local door = sg.door
    local breacher = sg.swatTeam[1] and sg.swatTeam[1].npc or NULL
    local blastPos = door.mid + door.out * 4

    if IsValid(sg.c4Prop) then
        sg.c4Prop:Remove()
        sg.c4Prop = nil
    end

    -- Dramatic breaching explosion audio + effects
    sound.Play("ambient/explosions/explode_4.wav", blastPos, 112, 105, 1.0)
    sound.Play("weapons/explode3.wav", blastPos, 115, 96, 1.0)
    util.ScreenShake(blastPos, 16, 12, 1.4, 950)

    local ed = EffectData()
    ed:SetOrigin(blastPos)
    ed:SetNormal(-door.out)
    ed:SetScale(2.6)
    ed:SetMagnitude(5)
    util.Effect("Explosion", ed, true, true)
    util.Effect("cball_explode", ed, true, true)
    util.Effect("ManhackSparks", ed, true, true)

    net.Start("MCPD_SiegeBlastFX")
        net.WriteVector(blastPos)
        net.WriteVector(-door.out)
    net.Broadcast()

    -- Directional inward blast: hurts/knocks anyone standing right behind the door inside, ZERO friendly fire to MCPD/SWAT!
    for _, ent in ipairs(ents.FindInSphere(door.mid - door.out * 40, 165)) do
        if IsValid(ent) and ent ~= door.ent and (ent:IsPlayer() or ent:IsNPC()) and ent:Health() > 0 then
            local isPolice = ent.IsMCPDOfficer or (ActiveMCPD() and ActiveMCPD()[ent] ~= nil)
            if not isPolice then
                local side = (ent:GetPos() - door.mid):Dot(door.out)
                if side < 30 then
                    local dist = ent:GetPos():Distance(door.mid)
                    local dmgAmt = math.Clamp(110 * (1 - dist / 180), 25, 110)
                    local d = DamageInfo()
                    d:SetDamage(dmgAmt)
                    d:SetDamageType(DMG_BLAST)
                    d:SetAttacker(IsValid(breacher) and breacher or game.GetWorld())
                    d:SetInflictor(IsValid(breacher) and breacher or game.GetWorld())
                    d:SetDamageForce(-door.out * 42000 + UP * 12000)
                    ent:TakeDamageInfo(d)
                end
            end
        end
    end

    -- Violently unlock & fling the door wide open very quickly!
    BlastDoorWideOpen(door, breacher, 920, true)

    if Alive(breacher) then
        breacher:EmitSound("npc/metropolice/vo/allunitsmovein.wav", 90, 102)
    end
    SendMegaphoneBanner(ply, "SWAT BREACH", "C4 DETONATED — SWAT TEAM STORMING IN!", "swat")

    sg.phase = "swat_entry"
    sg.phaseAt = now
    sg.entryAt = now + 0.45
end

local function UpdateSiegeForPlayer(ply, stars, active, now)
    local sg = Sieges[ply]

    if not CV_SiegeEnabled:GetBool() or not IsValid(ply) or not ply:Alive()
        or ply:InVehicle() or ply:GetMoveType() == MOVETYPE_NOCLIP
        or ply:GetNWBool("MCPD_PlayerSurrendering", false) or ply:GetNWBool("TBMG_Cuffed", false)
        or stars < 1 then
        if sg then CleanupSiege(ply, 10) end
        return
    end

    -- Try detecting a new building barricade siege
    if not sg then
        if now < (Cooldowns[ply] or 0) then return end
        local doorInfo = FindBarricadeDoor(ply, active)
        if doorInfo then
            StartBarricadeSiege(ply, doorInfo, active, now)
        end
        return
    end

    -- Keep wanted timer alive while police know the suspect is barricaded inside this building
    local wantedTbl = MCPD_POLICE and MCPD_POLICE.GetEntityWantedTable and MCPD_POLICE.GetEntityWantedTable()
    local wState = wantedTbl and wantedTbl[ply]
    if wState and wState.stars and wState.stars > 0 then
        wState.lastSeenTime = now
        if wState.flashing then
            wState.flashing = false
            ply:SetNWBool("MCPD_WantedFlashing", false)
        end
    end

    -- Abort cleanly if door disappeared or player unlocked/opened it and came outside during megaphone phase
    local door = sg.door
    if not IsValid(door.ent) then
        CleanupSiege(ply, 12)
        return
    end

    if sg.phase == "megaphone" then
        -- Did player open the door or walk outside?
        local plyOutside = (ply:GetPos() - door.mid):Dot(door.out) > 28
        if not IsDoorClosed(door.ent) or plyOutside then
            SendMegaphoneBanner(ply, "MCPD OFFICER", "Door is open — move in!", "demand")
            CleanupSiege(ply, 14)
            return
        end

        -- Keep surrounding officers in perimeter around the building facing the door
        local livingPerim = 0
        for _, rec in ipairs(sg.perimeter) do
            if Alive(rec.npc) then
                livingPerim = livingPerim + 1
                rec.npc:SetEnemy(NULL)
                local atSpot = MoveOfficer(rec.npc, rec.pos, true, now)
                if atSpot then
                    FacePos(rec.npc, door.mid)
                end
            end
        end
        if livingPerim == 0 then
            CleanupSiege(ply, 10)
            return
        end

        -- Keep megaphone officer alive or reassign
        if not Alive(sg.megaphoneCop) then
            for _, rec in ipairs(sg.perimeter) do
                if Alive(rec.npc) then
                    sg.megaphoneCop = rec.npc
                    rec.npc:SetNWBool("MCPD_HoldingMegaphone", true)
                    break
                end
            end
        end

        -- Re-check living civilians inside before speaking
        sg.civCount = CountCiviliansInside(ply, door)
        sg.hasCivilians = sg.civCount > 0

        local elapsed = now - sg.phaseAt
        if not sg.spoken1 and elapsed >= 1.2 then
            sg.spoken1 = true
            if Alive(sg.megaphoneCop) then
                sg.megaphoneCop:EmitSound("buttons/button17.wav", 85, 130)
                sg.megaphoneCop:EmitSound(sg.hasCivilians and "npc/metropolice/vo/holditrightthere.wav" or "npc/metropolice/vo/getdown.wav", 95, 95)
            end
            if sg.hasCivilians then
                SendMegaphoneBanner(ply, "OFFICER (MEGAPHONE)", "Hey! We know civilians are in there — can we negotiate? You don't have to hurt people!", "negotiate")
            else
                SendMegaphoneBanner(ply, "OFFICER (MEGAPHONE)", "MCPD! We have the building surrounded! Unlock the door and come out with your hands up!", "demand")
            end
        elseif not sg.spoken2 and elapsed >= 7.8 then
            sg.spoken2 = true
            if Alive(sg.megaphoneCop) then
                sg.megaphoneCop:EmitSound("npc/metropolice/vo/finalwarning.wav", 95, 96)
            end
            if sg.hasCivilians then
                SendMegaphoneBanner(ply, "OFFICER (MEGAPHONE)", "Please talk to us! Let the civilians go and step outside — nobody has to get hurt!", "negotiate")
            else
                SendMegaphoneBanner(ply, "OFFICER (MEGAPHONE)", "Last chance! Open the door right now or SWAT is coming in to breach!", "demand")
            end
        elseif elapsed >= 14.5 then
            -- No response from player -> call in SWAT ONLY!
            EscalateToSWAT(sg, ply, active, now)
        end
        return
    end

    -- Keep outer perimeter cops holding their positions during SWAT approach/breach
    for _, rec in ipairs(sg.perimeter) do
        if Alive(rec.npc) then
            rec.npc:SetEnemy(NULL)
            local targetPos = rec.pos
            -- During C4 stand-back, make sure perimeter cops are also safely far back (>= 260u)
            if sg.phase == "c4_standback" and rec.npc:GetPos():DistToSqr(door.mid) < 255 * 255 then
                targetPos = ClearStepPos(door.mid + door.out * 45, door.mid + FlatDir(rec.npc:GetPos() - door.mid) * 300)
            end
            if MoveOfficer(rec.npc, targetPos, true, now) then
                FacePos(rec.npc, door.mid)
            end
        end
    end

    -- Prune dead SWAT
    local liveSwat = {}
    for _, rec in ipairs(sg.swatTeam) do
        if Alive(rec.npc) then liveSwat[#liveSwat + 1] = rec end
    end
    sg.swatTeam = liveSwat
    if #liveSwat == 0 then
        CleanupSiege(ply, 14)
        return
    end

    local right = (-door.out):Cross(UP)

    if sg.phase == "swat_approach" then
        -- Breacher runs straight to door; support SWAT stack up on flanks (or hold back if C4)
        local breacherPos = ClearStepPos(door.mid + door.out * 36, door.mid + door.out * 48)
        local stackOffsets = sg.breachMethod == "c4"
            and {
                door.mid + door.out * 165 - right * 80,
                door.mid + door.out * 165 + right * 80,
                door.mid + door.out * 220,
            }
            or {
                door.mid + door.out * 46 - right * (door.half + 32),
                door.mid + door.out * 46 + right * (door.half + 32),
                door.mid + door.out * 90 - right * (door.half + 26),
            }

        for i, rec in ipairs(liveSwat) do
            rec.npc:SetEnemy(NULL)
            local dest = (i == 1) and breacherPos or ClearStepPos(door.mid + door.out * 40, stackOffsets[i - 1] or breacherPos)
            if MoveOfficer(rec.npc, dest, true, now) then
                FacePos(rec.npc, door.mid)
            end
        end

        local breacherReady = liveSwat[1].npc:GetPos():DistToSqr(breacherPos) < 85 * 85
        local timedOut = (now - sg.phaseAt) >= 9.0
        if breacherReady or timedOut then
            -- SWAT deploys Mirror Gun / Optiwand underneath the door before breaching!
            sg.phase = "swat_mirror"
            sg.phaseAt = now
            sg.mirrorReported = false
            liveSwat[1].npc:StopMoving()
            FacePos(liveSwat[1].npc, door.mid)
            liveSwat[1].npc:SetNWBool("MCPD_HoldingBatteringRam", false)
            liveSwat[1].npc:SetNWBool("MCPD_UsingMirrorGun", true)
            liveSwat[1].npc:EmitSound("buttons/blip1.wav", 78, 125)
        end
        return
    end

    if sg.phase == "swat_mirror" then
        local breacher = liveSwat[1].npc
        breacher:StopMoving()
        FacePos(breacher, door.mid)
        for i = 2, #liveSwat do
            liveSwat[i].npc:SetEnemy(NULL)
            FacePos(liveSwat[i].npc, door.mid)
        end

        local elapsed = now - sg.phaseAt
        if not sg.mirrorReported and elapsed >= 0.95 then
            sg.mirrorReported = true
            local civs = CountCiviliansInside(ply, door)
            local distToDoor = ply:GetPos():Distance(door.mid)
            breacher:EmitSound("npc/metropolice/vo/investigating10-103.wav", 86, 100)
            if civs > 0 then
                SendMegaphoneBanner(ply, "SWAT POINTMAN (MIRROR GUN)", "Optiwand under the door — suspect & civilians inside! Watch your fire on breach!", "mirror")
            elseif distToDoor < 120 then
                SendMegaphoneBanner(ply, "SWAT POINTMAN (MIRROR GUN)", "Mirror under the door — suspect is RIGHT behind the door! Breaching now!", "mirror")
            else
                SendMegaphoneBanner(ply, "SWAT POINTMAN (MIRROR GUN)", "Optiwand under the door — armed suspect spotted inside! Preparing breach!", "mirror")
            end
        elseif elapsed >= 2.5 then
            breacher:SetNWBool("MCPD_UsingMirrorGun", false)
            if sg.breachMethod == "c4" then
                PlantBreachingC4(sg, ply, now)
            elseif sg.breachMethod == "ram" then
                ExecuteRamBreach(sg, ply, now)
            else
                ExecuteShotgunBreach(sg, ply, now)
            end
        end
        return
    end

    if sg.phase == "c4_standback" then
        -- ALL SWAT officers sprint back away from the C4 door before detonation!
        local allSafe = true
        for i, rec in ipairs(liveSwat) do
            rec.npc:SetEnemy(NULL)
            local safePos = (sg.standBackPos and sg.standBackPos[i]) or ClearStepPos(door.mid + door.out * 50, door.mid + door.out * 290)
            local arrived = MoveOfficer(rec.npc, safePos, true, now)
            if arrived then
                FacePos(rec.npc, door.mid)
            end
            if rec.npc:GetPos():DistToSqr(door.mid) < 165 * 165 then
                allSafe = false
            end
        end

        -- Accelerating countdown beeps on C4
        if now >= sg.c4NextBeep and IsValid(sg.c4Prop) then
            local rem = math.max(0.1, sg.c4DetAt - now)
            sg.c4Prop:EmitSound("buttons/blip1.wav", 90, math.Clamp(105 + (3.4 - rem) * 20, 105, 175))
            sg.c4NextBeep = now + math.Clamp(rem * 0.28, 0.16, 0.72)
        end

        -- Detonate once countdown finishes AND SWAT have stood back (with 1.2s max safety cap)
        if now >= sg.c4DetAt and (allSafe or now >= sg.c4DetAt + 1.2) then
            DetonateBreachingC4(sg, ply, now)
        end
        return
    end

    if sg.phase == "swat_entry" then
        if now < sg.entryAt then return end
        local insidePos = ClearStepPos(door.mid - door.out * 20, door.mid - door.out * 140)
        for i, rec in ipairs(liveSwat) do
            local spread = insidePos + right * ((i - 2) * 48)
            MoveOfficer(rec.npc, spread, true, now)
            if rec.npc:Visible(ply) then
                rec.npc:SetEnemy(ply)
                rec.npc:UpdateEnemyMemory(ply, ply:GetPos())
            end
        end
        if now - sg.phaseAt >= 3.2 then
            -- Hand SWAT & perimeter officers back to live combat AI inside the building!
            for _, rec in ipairs(liveSwat) do
                if Alive(rec.npc) then
                    rec.npc:SetEnemy(ply)
                    rec.npc:UpdateEnemyMemory(ply, ply:GetPos())
                end
            end
            CleanupSiege(ply, 22)
        end
    end
end

-- ============================================================================
-- MASTER THINK LOOP & EVENT HOOKS
-- ============================================================================

local NextTick = 0
hook.Add("Think", "MCPD_SearchAndSiege_Think", function()
    if TBMG_IsAIDisabled and TBMG_IsAIDisabled() then return end
    local now = CurTime()
    if now < NextTick then return end
    NextTick = now + 0.25

    local active = ActiveMCPD()
    if not active or not MCPD_POLICE or not MCPD_POLICE.GetEntityStars then return end

    for _, ply in ipairs(player.GetAll()) do
        if IsValid(ply) then
            local stars    = MCPD_POLICE.GetEntityStars(ply) or 0
            local flashing = ply:GetNWBool("MCPD_WantedFlashing", false)

            -- Keep LastKnown updated whenever player is seen or not flashing
            if stars > 0 and ply:Alive() and not flashing then
                LastKnown[ply] = { pos = ply:GetPos(), time = now }
            end

            -- Run Barricade Siege first (takes priority over Search Mode)
            UpdateSiegeForPlayer(ply, stars, active, now)

            -- Run Active Search Mode whenever stars are flashing (and handle clean give-up when stars drop to 0)
            UpdateSearchForPlayer(ply, stars, flashing, active, now)

            PrevStars[ply] = stars
        end
    end
end)

-- Gunshots update last-known position for searching cops, and firing during negotiation escalates straight to SWAT!
hook.Add("EntityFireBullets", "MCPD_SearchAndSiege_Gunshot", function(ent)
    if not (IsValid(ent) and ent:IsPlayer()) then return end
    local now = CurTime()
    LastKnown[ent] = { pos = ent:GetPos(), time = now }

    local sg = Sieges[ent]
    if sg and sg.phase == "megaphone" and (now - sg.phaseAt) > 1.5 then
        local active = ActiveMCPD()
        if active then
            SendMegaphoneBanner(ent, "OFFICER (MEGAPHONE)", "SHOTS FIRED INSIDE! Calling SWAT to breach immediately!", "swat")
            EscalateToSWAT(sg, ent, active, now)
        end
    end
end)

hook.Add("PlayerDisconnected", "MCPD_SearchAndSiege_Cleanup", function(ply)
    ReleaseSearch(ply, false)
    CleanupSiege(ply, 0)
    LastKnown[ply] = nil
    Cooldowns[ply] = nil
    PrevStars[ply] = nil
end)
