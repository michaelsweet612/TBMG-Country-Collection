--[[===========================================================================
    MCPD Riot Control: a line of officers behind shields.

    They stand shoulder to shoulder and do not move. They carry only less-lethal
    gear: beanbag shotguns and tasers, plus a baton for anybody who walks right
    up. The shields stop most of what comes from the front.

    Police are never targets, and the line opens a little door to let them by.
    Civilians keep well away from it, and so does ambient traffic: cars stop well
    short of the line, and one that does bump somebody is not an attack on them.
===========================================================================--]]

TBMG_RIOT = TBMG_RIOT or {}
local R = TBMG_RIOT

local COUNT, GAP = 6, 36
local WARN, SHOOT, BATON = 300, 190, 82       -- shouted at, shot, hit with the baton
local ANGRY_RANGE, ANGRY_TIME = 750, 12       -- how far the line answers somebody who attacked it

local officers = {}                           -- npc -> state
R.Officers = officers
R.Lines = R.Lines or {}                       -- each row, for its door
local handled = {}                            -- target -> when the line may shoot them again
local struck = {}                             -- target -> when it may swing at them again

--- One officer at `pos`, facing `yaw`, with "beanbag" or "taser".
function R.Spawn(pos, yaw, kit)
    local npc = ents.Create("npc_metropolice")
    if not IsValid(npc) then return nil end
    npc:SetKeyValue("manhacks", "0")
    npc:SetKeyValue("spawnflags", "8192")                  -- their gear is not left lying about
    npc:SetPos(pos)
    npc:SetAngles(Angle(0, yaw, 0))
    npc:Spawn()
    npc:Activate()
    npc.IsMCPDUnit, npc.IsMCPDAreaGuard, npc.TBMG_Riot = true, true, true     -- police, but never sent anywhere
    npc.PrintName = "MCPD Riot Control"
    if TBMG_SYNC then
        TBMG_SYNC.SetEntity(npc, {
            flags = bit.bor(TBMG_SYNC.F_MCPD_UNIT, TBMG_SYNC.F_MCPD_SWAT, TBMG_SYNC.F_RIOT),
            rank = 5,
            name = npc.PrintName,
        })
    end
    if TBMG_SWAT_Dress then TBMG_SWAT_Dress(npc) end
    npc:SetMaxHealth(260)
    npc:SetHealth(260)
    -- no legs to move with and no gun AI: the line decides when to use what is in their hands
    npc:CapabilitiesClear()
    npc:CapabilitiesAdd(bit.bor(CAP_ANIMATEDFACE, CAP_TURN_HEAD))
    npc:Give(kit == "taser" and "weapon_mcpd_taser" or "weapon_mcpd_beanbag")
    npc:AddRelationship("player D_LI 99")
    npc:AddRelationship("npc_citizen D_LI 99")
    npc:AddRelationship("npc_metropolice D_LI 99")
    npc:DropToFloor()
    npc:SetMoveType(MOVETYPE_NONE)
    officers[npc] = { kit = kit, yaw = yaw, angry = {}, nextBaton = 0, nextShot = 0 }
    return npc
end

--- A row of them across `yaw`, centred on `pos`.
function R.Line(pos, yaw, count)
    count = count or COUNT
    local right = Angle(0, yaw, 0):Right()
    local made = {}
    local line = { at = pos, yaw = yaw, right = right, forward = Angle(0, yaw, 0):Forward(), members = {}, hold = 0 }
    R.Lines[#R.Lines + 1] = line
    for i = 1, count do
        local at = pos + right * ((i - (count + 1) / 2) * GAP)
        local tr = util.TraceLine({ start = at + Vector(0, 0, 40), endpos = at - Vector(0, 0, 200), mask = MASK_SOLID_BRUSHONLY })
        if tr.Hit then at = tr.HitPos end
        local npc = R.Spawn(at + Vector(0, 0, 2), yaw, i % 2 == 0 and "taser" or "beanbag")
        if IsValid(npc) then
            made[#made + 1] = npc
            local state = officers[npc]
            state.home, state.along, state.swing = npc:GetPos(), (npc:GetPos() - pos):Dot(right), 0
            line.members[#line.members + 1] = npc
        end
    end
    return made
end

--- one of their own: another officer, a soldier or guard on the force, or an on-duty player
local function Friendly(e)
    if not IsValid(e) then return false end
    if e.TBMG_Riot then return true end
    if MCPD_POLICE and MCPD_POLICE.IsPolice then return MCPD_POLICE.IsPolice(e) end
    if e:IsPlayer() then return e:GetNWBool("MCPD_PlayerOnDuty", false) end
    return e:GetClass() == "npc_metropolice" or e.IsMCPDUnit == true or e.IsMCPDMilitary == true
end

local function Threat(e)
    if not IsValid(e) or Friendly(e) then return false end
    if e:IsPlayer() then
        return e:Alive() and e:GetMoveType() ~= MOVETYPE_NOCLIP and not e:GetNWBool("MCPD_PlayerOnDuty", false)
            and not (TBMG_IgnorePlayers and TBMG_IgnorePlayers()) and not e:GetNWBool("TBMG_InDragon", false)
    end
    return TBMG_IsNPC(e) and e:Health() > 0
end

local function Shout(npc, state, path, now)
    if now < (state.nextShout or 0) then return end
    state.nextShout = now + 4
    npc:EmitSound(path, 80, 100)
end

local function Baton(npc, state, foe, now)
    state.nextBaton = now + 1.1
    local seq = npc:LookupSequence("swinggesture")
    if seq and seq > 0 then npc:AddGestureSequence(seq) end
    npc:SetNWFloat("TBMG_BatonAt", now)
    npc:EmitSound("weapons/stunstick/stunstick_fleshhit" .. math.random(1, 2) .. ".wav", 82, 100)
    local away = foe:GetPos() - npc:GetPos()
    away.z = 0
    away:Normalize()
    local hurt = math.min(7, foe:Health() - 5)                -- it never finishes anybody off
    if hurt > 0 then
        local dmg = DamageInfo()
        dmg:SetDamage(hurt)
        dmg:SetDamageType(DMG_CLUB)
        dmg:SetAttacker(npc)
        dmg:SetInflictor(npc)
        foe:TakeDamageInfo(dmg)
    end
    foe:SetVelocity(away * 330 + Vector(0, 0, 170))
    if foe:IsPlayer() then foe:ViewPunch(Angle(-8, math.Rand(-6, 6), math.Rand(-4, 4))) end
end

--- nobody on their own side between the officer and the target
local function ClearShot(npc, foe)
    local from, to = npc:GetShootPos(), foe:WorldSpaceCenter()
    for _, drop in ipairs({ 0, -14 }) do                     -- the second taser prong flies a little low
        local tr = util.TraceHull({ start = from, endpos = to + Vector(0, 0, drop), mins = Vector(-6, -6, -6),
            maxs = Vector(6, 6, 6), filter = npc, mask = MASK_SHOT })
        if IsValid(tr.Entity) and tr.Entity ~= foe and Friendly(tr.Entity) then return false end
    end
    return true
end

local function Shoot(npc, state, foe, now)
    state.nextShot = now + (state.kit == "taser" and 4.5 or 1.6)
    local wep = npc:GetActiveWeapon()
    if not (IsValid(wep) and wep.NPCShoot_Primary) then return end
    local from = npc:GetShootPos()
    wep:NPCShoot_Primary(from, (foe:WorldSpaceCenter() - from):GetNormalized())
    npc:RestartGesture(ACT_GESTURE_RANGE_ATTACK_SMG1)
end

--- somebody has gone for one of them: the whole line takes note
local function Angered(who)
    -- a stray round or a shove from a colleague is not an attack
    if not (IsValid(who) and (who:IsPlayer() or who:IsNPC())) or Friendly(who) then return end
    for _, other in pairs(officers) do other.angry[who] = CurTime() + ANGRY_TIME end
end

--- who last threw `ent`, if anybody did
local function Thrower(ent)
    if not IsValid(ent) then return nil end
    if IsValid(ent.TBMG_Thrower) and CurTime() - (ent.TBMG_ThrownAt or 0) < 5 then return ent.TBMG_Thrower end
    local who = ent.GetPhysicsAttacker and ent:GetPhysicsAttacker(5)
    if IsValid(who) then return who end
    return nil
end

local function Thrown(ply, ent)
    if IsValid(ent) then ent.TBMG_Thrower, ent.TBMG_ThrownAt = ply, CurTime() end
end
hook.Add("PhysgunDrop", "TBMG_Riot_Thrown", Thrown)
hook.Add("GravGunPunt", "TBMG_Riot_Thrown", Thrown)
hook.Add("OnPlayerPhysicsDrop", "TBMG_Riot_Thrown", Thrown)

--- anything flying at an officer, whether or not it manages to hurt
local function Incoming(npc)
    local at = npc:WorldSpaceCenter()
    for _, ent in ipairs(ents.FindInSphere(at, 90)) do
        if IsValid(ent) and ent ~= npc and not ent:IsPlayer() and not ent:IsNPC() and not ent:IsWeapon() then
            local vel = ent:GetVelocity()
            if vel:LengthSqr() > 200 * 200 and vel:Dot(at - ent:GetPos()) > 0 then
                local who = Thrower(ent)
                if who then Angered(who) end
            end
        end
    end
end

local nextThink = 0
hook.Add("Think", "TBMG_Riot", function()
    if not next(officers) then return end
    local now = CurTime()
    if now < nextThink then return end
    nextThink = now + 0.1
    if TBMG_IsAIDisabled and TBMG_IsAIDisabled() then return end

    local people = player.GetAll()
    for npc, state in pairs(officers) do
        if not IsValid(npc) or npc:Health() <= 0 then
            officers[npc] = nil
        else
            Incoming(npc)
            -- who is nearest: anybody walking up, or anybody who attacked the line
            local foe, best, angry = nil, WARN, false
            local pos = npc:GetPos()
            for _, ply in ipairs(people) do
                if Threat(ply) then
                    local d = ply:GetPos():Distance(pos)
                    local mad = (state.angry[ply] or 0) > now and d < ANGRY_RANGE
                    if (mad and not angry) or (mad == angry and d < best) or (mad and d < best) then foe, best, angry = ply, d, mad end
                end
            end
            for who, untilWhen in pairs(state.angry) do
                if untilWhen <= now or not IsValid(who) then
                    state.angry[who] = nil
                elseif not who:IsPlayer() and Threat(who) then
                    local d = who:GetPos():Distance(pos)
                    if d < ANGRY_RANGE and (not angry or d < best) then foe, best, angry = who, d, true end
                end
            end

            if foe then
                local turn = math.NormalizeAngle((foe:GetPos() - pos):Angle().y - state.yaw)
                if (state.swing or 0) <= 0 then npc:SetAngles(Angle(0, state.yaw + math.Clamp(turn, -55, 55), 0)) end
                if best <= BATON then
                    if now >= state.nextBaton and now >= (struck[foe] or 0) then
                        struck[foe] = now + 0.7
                        Shout(npc, state, "npc/metropolice/vo/movebackrightnow.wav", now)
                        Baton(npc, state, foe, now)
                    end
                elseif (best <= SHOOT or angry) and math.abs(turn) < 75 then
                    if now >= state.nextShot and now >= (handled[foe] or 0) and npc:Visible(foe) and ClearShot(npc, foe) then
                        handled[foe] = now + 1.0                  -- one officer at a time, not all six at once
                        Shoot(npc, state, foe, now)
                    end
                else
                    Shout(npc, state, "npc/metropolice/vo/movealong.wav", now)
                end
            elseif (state.swing or 0) <= 0 then
                npc:SetAngles(Angle(0, state.yaw, 0))
            end
        end
    end
end)

-- ------------------------------------------------------------------ the door for officers

local DOOR_NEAR = 120         -- how near an officer has to be to the line to be let through
local DOOR_SWING = 2.4        -- doors per second
local DOOR_HOLD = 1.0         -- stays open this long after they are clear

--- is this officer trying to get to the other side?
local function WantsThrough(line, cop, through)
    if math.abs(through) < 40 then return true end               -- in the doorway
    local into = line.forward * (through > 0 and -1 or 1)        -- the way across from where they are
    if cop:GetVelocity():Dot(into) > 25 then return true end
    if cop:IsPlayer() then
        return cop:KeyDown(IN_FORWARD) and cop:GetAimVector():Dot(into) > 0.5
    end
    if cop.IsMoving and cop:IsMoving() and cop:GetForward():Dot(into) > 0.6 then return true end
    local foe = cop.GetEnemy and cop:GetEnemy()
    return IsValid(foe) and (foe:GetPos() - line.at):Dot(line.forward) * through < 0
end

--- every officer on the force near enough to a line to matter
local function Colleagues()
    local out = {}
    for _, ply in ipairs(player.GetAll()) do
        if ply:Alive() and Friendly(ply) and ply:GetMoveType() ~= MOVETYPE_NOCLIP then out[#out + 1] = ply end
    end
    for _, class in ipairs({ "npc_metropolice", "npc_combine_s" }) do
        for _, npc in ipairs(ents.FindByClass(class)) do
            if IsValid(npc) and npc:Health() > 0 and not npc.TBMG_Riot and Friendly(npc) then out[#out + 1] = npc end
        end
    end
    return out
end

--- is somebody standing where this officer would step back to?
local function InTheWay(spot)
    for _, ply in ipairs(player.GetAll()) do
        if ply:Alive() and ply:GetMoveType() ~= MOVETYPE_NOCLIP then
            local d = ply:GetPos() - spot
            if d.x * d.x + d.y * d.y < 34 * 34 and math.abs(d.z) < 70 then return true end
        end
    end
    return false
end

--- `t` 0 shut .. 1 open: the officer swings back like a door on the neighbor on their outer side
local function Swing(npc, state, line, side, t)
    local hinge = state.home + line.right * (side * GAP)
    local a = t * math.pi / 2
    npc:SetPos(hinge - line.right * (side * GAP * math.cos(a)) - line.forward * (GAP * math.sin(a)))
    local inward = (line.right * -side):Angle().y
    npc:SetAngles(Angle(0, line.yaw + math.NormalizeAngle(inward - line.yaw) * t, 0))
end

local nextLook, cops, lastSwing = 0, {}, CurTime()
hook.Add("Think", "TBMG_Riot_Door", function()
    local now = CurTime()
    local dt = math.min(0.1, now - lastSwing)
    lastSwing = now
    if #R.Lines == 0 then return end
    if now >= nextLook then
        nextLook = now + 0.15
        cops = Colleagues()
    end

    for i = #R.Lines, 1, -1 do
        local line = R.Lines[i]
        local lo, hi, alive = math.huge, -math.huge, 0
        for _, npc in ipairs(line.members) do
            local state = officers[npc]
            if state and IsValid(npc) then
                lo, hi, alive = math.min(lo, state.along), math.max(hi, state.along), alive + 1
            end
        end
        if alive == 0 then
            table.remove(R.Lines, i)
        else
            -- who wants by, and where along the row
            local want, busy
            for _, cop in ipairs(cops) do
                if IsValid(cop) then
                    local rel = cop:GetPos() - line.at
                    local along, through = rel:Dot(line.right), rel:Dot(line.forward)
                    if along > lo - 40 and along < hi + 40 and math.abs(through) < DOOR_NEAR and math.abs(rel.z) < 80
                        and WantsThrough(line, cop, through) then
                        -- doors open between two officers: pick the pair on either side of them
                        want = want or lo + (math.floor((along - lo) / GAP) + 0.5) * GAP
                        if line.gap and now < line.hold and math.abs(along - line.gap) <= 25 then busy = true end
                    end
                end
            end
            if busy then
                line.hold = now + DOOR_HOLD                     -- somebody is still going through this door
            elseif want and now >= line.hold - DOOR_HOLD * 0.5 then
                line.gap, line.hold = want, now + DOOR_HOLD     -- open (or move the door) for them
            end
            local open = line.gap and now < line.hold

            -- the two either side of the gap are the door
            local left, right
            if open then
                for _, npc in ipairs(line.members) do
                    local state = officers[npc]
                    if state and IsValid(npc) then
                        if state.along <= line.gap and (not left or state.along > officers[left].along) then left = npc end
                        if state.along > line.gap and (not right or state.along < officers[right].along) then right = npc end
                    end
                end
            end
            for _, npc in ipairs(line.members) do
                local state = officers[npc]
                if state and IsValid(npc) then
                    local side = npc == left and -1 or npc == right and 1 or state.side
                    local goal = (npc == left or npc == right) and 1 or 0
                    if state.side and side ~= state.side and state.swing > 0 then goal, side = 0, state.side end
                    if goal == 0 and state.swing > 0 and InTheWay(state.home) then goal = state.swing end     -- never shut on anybody
                    if side and (state.swing ~= goal) then
                        state.side = side
                        state.swing = math.Approach(state.swing, goal, DOOR_SWING * dt)
                        Swing(npc, state, line, side, state.swing)
                        if state.swing == 0 then
                            state.side = nil
                            npc:SetPos(state.home)
                        end
                    end
                end
            end
        end
    end
end)

-- ------------------------------------------------------------------ civilians keep clear

local CLEAR = 230             -- nobody sensible stands nearer than this

local function Civilian(e)
    if not (IsValid(e) and e:GetClass() == "npc_citizen" and e:Health() > 0) then return false end
    if e.IsMCPDUnit or e.IsEMSParamedic or e.IsFirefighter or e.IsCoronerOfficer or e.IsDetective or e.IsSecurityGuard
        or e.IsTBMGManaged or e.IsHotdogVendor or e.IsGunDealer or e.IsPropShopDealer
        or e.IsDOTWorker or (TBMG_SYNC and TBMG_SYNC.HasFlag(e, TBMG_SYNC.F_DOT_WORKER)) then return false end                                           -- at work
    if e.TBMG_Cuffed or e.TBMG_VenusCaptured or IsValid(e:GetParent()) then return false end                    -- not free to go
    if BARNACLE_GIANT and BARNACLE_GIANT.IsNPCSwallowed and BARNACLE_GIANT.IsNPCSwallowed(e) then return false end
    local gang = TBMG_GANGS and TBMG_GANGS.Members and TBMG_GANGS.Members[e]
    return not (gang and next(gang.angry))                                                                      -- or itching for it
end

-- ------------------------------------------------------------------ traffic keeps its distance

local STANDOFF = 430          -- cars wait this far back
local SIDE = 150              -- and give the ends of the line this much room too

--- cars nobody is driving, which are only ever a nuisance to the line (never "the suspect")
R.TrafficClasses = {
    ent_tbmg_civilian_car = true, ent_tbmg_taxi = true, ent_tbmg_van = true, ent_tbmg_ambulance = true,
    ent_tbmg_firetruck = true, ent_tbmg_coroner_van = true, ent_tbmg_detective_car = true, ent_tbmg_truck_driver = true,
    ent_tbmg_dot_truck = true,
}

--- A line's two ends (a stop line across the road), for as long as it has anybody standing in it.
local function Ends(line)
    local now = CurTime()
    if line.endsAt and now < line.endsAt then return line.a, line.b end
    local lo, hi
    for _, npc in ipairs(line.members) do
        if IsValid(npc) and npc:Health() > 0 then
            local along = (npc:GetPos() - line.at):Dot(line.right)
            lo, hi = math.min(lo or along, along), math.max(hi or along, along)
        end
    end
    line.endsAt = now + 0.5
    if not lo then line.a, line.b = nil, nil return nil end
    line.a, line.b = line.at + line.right * (lo - SIDE), line.at + line.right * (hi + SIDE)
    return line.a, line.b
end

--- How far ahead a riot line's stop line is (nil if there is none that way), measured like the DOT road blocks.
function R.BlockAhead(pos, nose, right)
    local best
    for _, line in ipairs(R.Lines) do
        local a, b = Ends(line)
        if a and math.abs(a.z - pos.z) < 150 then
            local ex, ey = b.x - a.x, b.y - a.y
            local den = nose.x * ey - nose.y * ex
            if math.abs(den) > 0.001 then
                for _, off in ipairs({ -36, 0, 36 }) do
                    local px, py = a.x - pos.x - right.x * off, a.y - pos.y - right.y * off
                    local d = (px * ey - py * ex) / den
                    local u = (px * nose.y - py * nose.x) / den
                    if d > 0 and d < 900 and u >= 0 and u <= 1 and (not best or d < best) then best = d end
                end
            end
        end
    end
    return best
end
R.Standoff = STANDOFF

--- is this car something other than the police (they have their own business here) or somebody's own wheels
function R.AvoidedBy(veh)
    if not IsValid(veh) or veh.IsMCPDUnit or IsValid(veh.PlayerDriver) then return false end
    local cls = veh:GetClass()
    return cls:sub(1, 9) ~= "ent_mcpd_" and (R.TrafficClasses[cls] == true or veh.IsTBMGTraffic == true)
end

local nextShoo = 0
hook.Add("Think", "TBMG_Riot_CiviliansKeepClear", function()
    local now = CurTime()
    if now < nextShoo or not next(officers) then return end
    nextShoo = now + 0.5
    if TBMG_IsAIDisabled and TBMG_IsAIDisabled() then return end
    for npc in pairs(officers) do
        if IsValid(npc) and npc:Health() > 0 then
            for _, e in ipairs(ents.FindInSphere(npc:GetPos(), CLEAR)) do
                if Civilian(e) and now >= (e.TBMG_RiotShoo or 0) then
                    e.TBMG_RiotShoo = now + 1.2
                    local away = e:GetPos() - npc:GetPos()
                    away.z = 0
                    if away:LengthSqr() < 1 then away = npc:GetForward() end
                    away:Normalize()
                    e:SetLastPosition(e:GetPos() + away * 260)
                    e:SetSchedule(SCHED_FORCED_GO_RUN)
                end
            end
        end
    end
end)

hook.Add("EntityTakeDamage", "TBMG_Riot_Shield", function(target, dmg)
    local state = officers[target]
    if not state then return end
    local att = dmg:GetAttacker()
    if not IsValid(att) or att == target or att.TBMG_Riot then return end
    if R.TrafficClasses[att:GetClass()] and not IsValid(att.PlayerDriver) then
        dmg:ScaleDamage(0.2)                                    -- a driverless civilian car is a nuisance, not an attack
        return
    end
    if att:IsPlayer() or att:IsNPC() then
        Angered(att)
    else                                                        -- hit by a thing: who threw it?
        Angered(Thrower(dmg:GetInflictor()) or Thrower(att))
    end
    local to = att:GetPos() - target:GetPos()
    to.z = 0
    to:Normalize()
    if not dmg:IsDamageType(DMG_BLAST) and target:GetForward():Dot(to) > 0.4 then
        dmg:ScaleDamage(0.12)                                    -- caught on the shield
        target:EmitSound("physics/metal/metal_solid_impact_bullet" .. math.random(1, 4) .. ".wav", 76, 110)
    end
end)

hook.Add("PhysgunPickup", "TBMG_Riot_StayPut", function(_, ent)
    if ent.TBMG_Riot then return false end
end)

-- spawned from the menu: the one marker becomes the whole line
hook.Add("PlayerSpawnedNPC", "TBMG_Riot_Spawned", function(ply, ent)
    if not IsValid(ent) or ent:GetClass() ~= "ent_tbmg_riot_line" then return end
    local pos, yaw = ent:GetPos(), ent:GetAngles().y
    ent:Remove()
    local made = R.Line(pos, yaw)
    if not (IsValid(ply) and #made > 0) then return end
    undo.Create("MCPD Riot Line")
    for _, npc in ipairs(made) do
        undo.AddEntity(npc)
        ply:AddCleanup("npcs", npc)
    end
    undo.SetPlayer(ply)
    undo.Finish()
end)
