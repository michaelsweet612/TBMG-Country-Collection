--[[===========================================================================
    How SWAT move when they know you are around but can't see you.

      * Gun up: officers aiming a rifle or beanbag are flagged so their clients
        shoulder it (cl_tbmg_swat_grip.lua) and point it where they are looking.
      * Corners: hunting officers walk in with the gun trained on the next
        corner or opening, not on the wall.
      * Doors: if you are behind a closed door they stack on it, one breaches
        it, and they go in: two to the left, two to the right, breacher last.

    `tbmg_swat_tactics 0` turns the hunting and breaching off.
===========================================================================--]]

local CV = CreateConVar("tbmg_swat_tactics", "1", bit.bor(FCVAR_ARCHIVE), "SWAT aim around corners and stack up to breach doors when they know where you are.", 0, 1)

MCPD_TACTICS = MCPD_TACTICS or {}
local T = MCPD_TACTICS

local TEAM = 5                      -- a breacher, two for the left, two for the right
local KNOWS_FOR = 40                -- seconds they stay sure you are still around
local NEAR_LAST = 900               -- ...as long as you haven't gone further than this from where they saw you
local ORDER = { "B", "L1", "R1", "L2", "R2" }
local ENTRY = { "L1", "R1", "L2", "R2", "B" }
local AIMED_GUNS = { weapon_mcpd_rifle = true, weapon_mcpd_beanbag = true }

local hunts = {}                    -- wanted player -> what SWAT know and are doing
local UP = Vector(0, 0, 1)

local function Flat(v)
    local f = Vector(v.x, v.y, 0)
    if f:LengthSqr() < 0.01 then return Vector(1, 0, 0) end
    return f:GetNormalized()
end

local function Active()
    return MCPD_POLICE and MCPD_POLICE.GetActiveMCPDTable and MCPD_POLICE.GetActiveMCPDTable()
end

local function Alive(npc) return IsValid(npc) and npc:Health() > 0 end

-- ---------------------------------------------------------------- gun up

local function Aim(npc, at)
    npc.TBMG_AimSet = CurTime()
    if not npc:GetNWBool("TBMG_Aiming", false) then npc:SetNWBool("TBMG_Aiming", true) end
    local was = npc.TBMG_AimSent
    if not was or was:DistToSqr(at) > 36 then          -- only send it when it has really moved
        npc.TBMG_AimSent = at
        npc:SetNWVector("TBMG_AimAt", at)
    end
end

local function Lower(npc)
    if npc:GetNWBool("TBMG_Aiming", false) then npc:SetNWBool("TBMG_Aiming", false) end
    npc.TBMG_AimSent = nil
end
T.Aim, T.Lower = Aim, Lower

--- Anyone holding a long gun on somebody they can see has it up at the shoulder.
function T.UpdateAim(now)
    local active = Active()
    if not active then return end
    for npc, state in pairs(active) do
        if Alive(npc) and not state.tactical then
            local wep = npc:GetActiveWeapon()
            if IsValid(wep) and AIMED_GUNS[wep:GetClass()] and npc:GetClass() == "npc_metropolice" then
                local target = state.nonLethalLocked and state.nonLethalTarget or npc:GetEnemy()
                local at
                if IsValid(target) and target:Health() > 0 and npc:Visible(target) then
                    at = target:WorldSpaceCenter() + Vector(0, 0, 8)
                    npc.TBMG_LastAt, npc.TBMG_LastAtTime = at, now
                elseif npc.TBMG_LastAtTime and now - npc.TBMG_LastAtTime < 4 then
                    at = npc.TBMG_LastAt                       -- they ducked out of sight: stay on that spot
                end
                if at and npc:GetPos():DistToSqr(at) < 3000 * 3000 and npc:GetVelocity():Length2D() < 170 then
                    Aim(npc, at)
                else
                    Lower(npc)
                end
            else
                Lower(npc)
            end
        end
    end
end

-- ---------------------------------------------------------------- corners

local function Clear(from, to, filter)
    local tr = util.TraceLine({ start = from, endpos = to, filter = filter, mask = MASK_SOLID_BRUSHONLY })
    return tr.Fraction, tr
end

--- Where to point the gun while working towards `goal`: straight at it if nothing is in the way,
--- otherwise past the nearest edge that opens up on either side of the wall ("slicing the corner").
function T.Corner(npc, goal)
    local eye = npc:EyePos()
    local to = Vector(goal.x, goal.y, eye.z) - eye
    local straight, tr = Clear(eye, eye + to, npc)
    if straight >= 0.98 then return Vector(goal.x, goal.y, goal.z + 40) end
    local yaw, wall = to:Angle().y, tr.HitNormal
    for off = 6, 96, 6 do
        for _, side in ipairs({ 1, -1 }) do
            local dir = Angle(0, yaw + off * side, 0):Forward()
            local into = dir:Dot(wall)
            if into < -0.15 then
                -- how far this way the wall in front would be; seeing past that means it has ended
                local plane = (tr.HitPos - eye):Dot(wall) / into
                if plane < 900 and Clear(eye, eye + dir * (plane + 90), npc) * (plane + 90) > plane + 60 then
                    return eye + dir * (plane + 50) - Vector(0, 0, 8)
                end
            end
        end
    end
    local v = npc:GetVelocity()
    return eye + (v:Length2D() > 20 and Flat(v) or npc:GetForward()) * 200
end

-- ---------------------------------------------------------------- doors

local DOORS = { prop_door_rotating = true, func_door_rotating = true, func_door = true }

local function Closed(door)
    if door:GetClass() == "prop_door_rotating" then return door:GetInternalVariable("m_eDoorState") == 0 end
    return door:GetInternalVariable("m_toggle_state") == 1
end

--- The closed door between the team and the suspect, if there is one:
--- its middle, the direction out of it on the team's side, and half its width.
function T.FindDoor(ply, team)
    local mid = Vector(0, 0, 0)
    for _, m in ipairs(team) do mid = mid + m.npc:GetPos() end
    mid = mid / #team
    local at = ply:GetPos()
    local best, bestD
    for _, door in ipairs(ents.FindInSphere(at, 450)) do
        if IsValid(door) and DOORS[door:GetClass()] and Closed(door) and (door.TBMG_BreachedUntil or 0) < CurTime() then
            local mins, maxs = door:OBBMins(), door:OBBMaxs()
            local size = maxs - mins
            local thin = size.x < size.y
            local n = Flat(thin and door:GetForward() or door:GetRight())
            local c = door:WorldSpaceCenter()
            local theirs, ours = (at - c):Dot(n), (mid - c):Dot(n)
            if theirs * ours < 0 and math.abs(theirs) < 400 and math.abs(at.z - c.z) < 100 and math.abs(mid.z - c.z) < 140 then
                local d = c:DistToSqr(at)
                if not bestD or d < bestD then
                    bestD = d
                    best = { ent = door, mid = c, out = n * (ours > 0 and 1 or -1), half = math.max(16, (thin and size.y or size.x) * 0.5) }
                end
            end
        end
    end
    return best
end

local function Floor(p)
    local tr = util.TraceLine({ start = p + UP * 30, endpos = p - UP * 160, mask = MASK_SOLID_BRUSHONLY })
    return tr.Hit and tr.HitPos or Vector(p.x, p.y, p.z - 40)
end

--- as far towards `to` as a person fits
local function Fit(from, to)
    local tr = util.TraceHull({ start = from + UP * 8, endpos = to + UP * 8, mins = Vector(-14, -14, 0), maxs = Vector(14, 14, 60), mask = MASK_SOLID_BRUSHONLY })
    if not tr.Hit then return to end
    local dir = Flat(to - from)
    return Vector(tr.HitPos.x, tr.HitPos.y, to.z) - dir * 16
end

--- where each of them waits, and where each goes once it is open
function T.Positions(door)
    local out, c = door.out, door.mid
    local right = (-out):Cross(UP)                     -- their right, as they face the door
    local side = door.half + 30
    local stack = {
        B  = c + out * 52,
        L1 = c + out * 42 - right * side,
        L2 = c + out * 86 - right * (side + 4),
        R1 = c + out * 42 + right * side,
        R2 = c + out * 86 + right * (side + 4),
    }
    local inside = c - out * 46
    local room = {
        B  = { deep = 130, over = 0,    look = 0 },
        L1 = { deep = 110, over = -100, look = -230 },
        R1 = { deep = 110, over = 100,  look = 230 },
        L2 = { deep = 70,  over = -170, look = -260 },
        R2 = { deep = 70,  over = 170,  look = 260 },
    }
    local floor = Floor(inside)
    local goal, look = {}, {}
    for slot, p in pairs(stack) do
        stack[slot] = Floor(Fit(c + out * 36 - UP * 20, p - UP * 20))
        local r = room[slot]
        goal[slot] = Fit(floor, Vector(c.x, c.y, floor.z) - out * r.deep + right * r.over)
        look[slot] = c - out * 260 + right * r.look
    end
    return stack, goal, look, floor
end

-- ---------------------------------------------------------------- moving officers

local function Go(npc, pos, run, now)
    if npc:GetPos():DistToSqr(pos) < 34 * 34 then
        npc:StopMoving()
        return true
    end
    if now >= (npc.TBMG_NextGo or 0) or not npc.TBMG_GoTo or npc.TBMG_GoTo:DistToSqr(pos) > 400 then
        npc.TBMG_NextGo, npc.TBMG_GoTo = now + 1.2, pos
        npc:SetLastPosition(pos)
        npc:SetSchedule(run and SCHED_FORCED_GO_RUN or SCHED_FORCED_GO)
    end
    if not run then npc:SetMovementActivity(ACT_WALK_AIM_RIFLE) end
    return false
end

local function Face(npc, at)
    npc:SetAngles(Angle(0, (at - npc:GetPos()):Angle().y, 0))
end

local function Release(hunt, now, rest)
    for _, m in ipairs(hunt.team or {}) do
        if m.state.tactical then
            m.state.tactical = nil
            if Alive(m.npc) then
                m.npc.TBMG_GoTo = nil
                m.npc:StopMoving()                              -- whatever comes next takes over from here
                Lower(m.npc)
            end
        end
    end
    hunt.team, hunt.door, hunt.phase = nil, nil, nil
    hunt.restUntil = now + (rest or 0)
end
T.Release = Release

local function Available(state)
    return state.isSWAT and not state.standoffLocked and not state.nonLethalLocked and not state.batonBeatdown and not state.isParking
end

local function Gather(active, hunt, ply)
    local team = {}
    for npc, state in pairs(active) do
        if Alive(npc) and Available(state) and npc:GetPos():DistToSqr(hunt.last) < 2600 * 2600 then
            team[#team + 1] = { npc = npc, state = state }
        end
    end
    table.sort(team, function(a, b) return a.npc:GetPos():DistToSqr(hunt.last) < b.npc:GetPos():DistToSqr(hunt.last) end)
    for i = #team, TEAM + 1, -1 do team[i] = nil end
    for i, m in ipairs(team) do m.slot = ORDER[i] end
    return team
end

local function Seen(active, ply)
    for npc, state in pairs(active) do
        if Alive(npc) and not state.isParking and npc:GetPos():DistToSqr(ply:GetPos()) < 2500 * 2500 and npc:Visible(ply) then
            return true
        end
    end
    return false
end

local function Huntable(ply)
    if not (IsValid(ply) and ply:IsPlayer() and ply:Alive()) then return false end
    if ply:InVehicle() or ply:GetMoveType() == MOVETYPE_NOCLIP then return false end
    if ply:GetNWBool("MCPD_PlayerSurrendering", false) or ply:GetNWBool("TBMG_Cuffed", false) then return false end
    if MCPD_POLICE.ShouldUseNonLethalOn and MCPD_POLICE.ShouldUseNonLethalOn(ply) then return false end   -- the arrest has its own moves
    return MCPD_POLICE.GetEntityStars(ply) >= 3
end

-- ---------------------------------------------------------------- the breach

local function Open(door, breacher)
    local ent = door.ent
    if not IsValid(ent) then return end
    ent.TBMG_BreachedUntil = CurTime() + 45
    ent:Fire("Unlock")
    if ent:GetClass() == "prop_door_rotating" then
        ent:Fire("SetSpeed", "500")
        ent:Fire("OpenAwayFrom", "!activator", 0, breacher, breacher)
        timer.Simple(3, function() if IsValid(ent) then ent:Fire("SetSpeed", "100") end end)
    else
        ent:Fire("Open", "", 0, breacher, breacher)
    end
    ent:EmitSound("physics/wood/wood_panel_break1.wav", 90, 88)
    ent:EmitSound("physics/metal/metal_box_impact_hard2.wav", 92, 82)
    local dust = EffectData()
    dust:SetOrigin(door.mid)
    dust:SetScale(2)
    util.Effect("GlassImpact", dust)
end

--- line the team up on a door
local function Stack(hunt, door, now)
    local stack, goal, look, floor = T.Positions(door)
    hunt.door, hunt.stack, hunt.goal, hunt.look, hunt.inside = door, stack, goal, look, floor
    hunt.phase, hunt.since, hunt.setAt, hunt.opened = "stack", now, nil, nil
    hunt.team[1].npc:EmitSound("npc/metropolice/vo/allunitsmovein.wav", 80, 100)
end

local function Run(hunt, ply, now)
    local team, door = hunt.team, hunt.door
    local living = {}
    for _, m in ipairs(team) do
        if Alive(m.npc) and Available(m.state) then
            living[#living + 1] = m
        else
            m.state.tactical = nil
        end
    end
    hunt.team, team = living, living
    if #team == 0 then Release(hunt, now, 5) return end

    for _, m in ipairs(team) do
        m.npc:SetEnemy(NULL)
    end

    if hunt.phase == "sweep" then
        if now >= (hunt.nextDoorLook or 0) then                              -- you may have shut yourself in
            hunt.nextDoorLook = now + 2
            local door = T.FindDoor(ply, team)
            if door then Stack(hunt, door, now) return end
        end
        for i, m in ipairs(team) do
            local back = Flat(m.npc:GetPos() - hunt.last) * ((i - 1) * 55)      -- one behind the other, not a crowd
            local goal = hunt.last + back
            local at = T.Corner(m.npc, hunt.last)
            local far = m.npc:GetPos():DistToSqr(goal) > 520 * 520
            if Go(m.npc, goal, far, now) then Face(m.npc, at) end
            if far then Lower(m.npc) else Aim(m.npc, at) end
        end
        return
    end

    if hunt.phase == "stack" then
        local ready = 0
        for _, m in ipairs(team) do
            local there = Go(m.npc, hunt.stack[m.slot], true, now) or m.npc:GetPos():DistToSqr(hunt.stack[m.slot]) < 55 * 55
            if there then
                ready = ready + 1
                Face(m.npc, door.mid)
                Aim(m.npc, door.mid + UP * 10)
            elseif m.npc:GetPos():DistToSqr(door.mid) < 420 * 420 then
                Aim(m.npc, door.mid + UP * 10)
            else
                Lower(m.npc)
            end
        end
        local breacher = team[1]
        local set = breacher.npc:GetPos():DistToSqr(hunt.stack[breacher.slot]) < 75 * 75
        if set and (ready == #team or now - hunt.since > 9) then
            hunt.setAt = hunt.setAt or now
            if now - hunt.setAt > 0.9 then
                hunt.phase, hunt.since = "breach", now
                Lower(breacher.npc)
                Face(breacher.npc, door.mid)
                if MCPD_POLICE.PlayOneShot then MCPD_POLICE.PlayOneShot(breacher.npc, breacher.state, "kickdoorbaton", false, true) end
                breacher.npc:EmitSound("npc/metropolice/vo/breakhisdoor.wav", 85, 100)
            end
        elseif now - hunt.since > 16 then
            Release(hunt, now, 20)                                              -- can't get to it
        end
        return
    end

    if hunt.phase == "breach" then
        if not hunt.opened and now - hunt.since > 0.45 then
            hunt.opened = true
            Open(door, team[1].npc)
        elseif hunt.opened and now - hunt.since > 0.9 then
            hunt.phase, hunt.since = "entry", now
            local n = 0
            for _, slot in ipairs(ENTRY) do
                for _, m in ipairs(team) do
                    if m.slot == slot then
                        m.goAt, m.through = now + n * 0.45, false
                        n = n + 1
                    end
                end
            end
        end
        return
    end

    -- entry: through the doorway first, then peel off to your own side
    local done = 0
    for _, m in ipairs(team) do
        if now >= m.goAt then
            Aim(m.npc, hunt.look[m.slot])
            if not m.through then
                m.through = Go(m.npc, hunt.inside, true, now) or (m.npc:GetPos() - door.mid):Dot(door.out) < -24
                if m.through then m.npc.TBMG_GoTo = nil end
            elseif Go(m.npc, hunt.goal[m.slot], true, now) then
                Face(m.npc, hunt.look[m.slot])
                done = done + 1
            end
        else
            Aim(m.npc, door.mid - door.out * 80 + UP * 10)
        end
    end
    if done == #team or now - hunt.since > 8 then Release(hunt, now, 6) end
end

-- ---------------------------------------------------------------- what they know

function T.Tick(now)
    local active = Active()
    if not active or not MCPD_POLICE.GetEntityStars then return end

    for ply, hunt in pairs(hunts) do
        if not Huntable(ply) or not CV:GetBool() then
            Release(hunt, now)
            hunts[ply] = nil
        end
    end
    if not CV:GetBool() then return end

    for _, ply in ipairs(player.GetAll()) do
        if Huntable(ply) then
            local hunt = hunts[ply]
            if not hunt then
                -- the call that brought them said where you were
                hunt = { last = ply:GetPos(), seenAt = now, restUntil = 0 }
                hunts[ply] = hunt
            end
            if Seen(active, ply) then
                hunt.last, hunt.seenAt = ply:GetPos(), now
                if hunt.team then Release(hunt, now, 3) end              -- contact: they fight as usual
            elseif hunt.team then
                local lost = now - hunt.seenAt >= KNOWS_FOR or ply:GetPos():DistToSqr(hunt.last) >= NEAR_LAST * NEAR_LAST
                if hunt.phase == "sweep" and lost then
                    Release(hunt, now, 5)                                    -- gone: back to searching as usual
                else
                    Run(hunt, ply, now)
                end
            elseif now >= hunt.restUntil and now - hunt.seenAt > 1.5 and now - hunt.seenAt < KNOWS_FOR
                and ply:GetPos():DistToSqr(hunt.last) < NEAR_LAST * NEAR_LAST then
                local team = Gather(active, hunt, ply)
                if #team >= 2 then
                    for _, m in ipairs(team) do m.state.tactical = true end
                    hunt.team, hunt.since, hunt.nextDoorLook = team, now, now + 2
                    local door = T.FindDoor(ply, team)
                    if door then Stack(hunt, door, now) else hunt.phase = "sweep" end
                end
            end
        end
    end
end
T.Hunts = hunts

local nextAim, nextTick = 0, 0
hook.Add("Think", "MCPD_Tactics", function()
    if TBMG_IsAIDisabled and TBMG_IsAIDisabled() then return end
    local now = CurTime()
    if now >= nextAim then
        nextAim = now + 0.15
        T.UpdateAim(now)
    end
    if now >= nextTick then
        nextTick = now + 0.25
        T.Tick(now)
    end
end)

-- a gunshot gives your position away
hook.Add("EntityFireBullets", "MCPD_Tactics_Heard", function(ent)
    if IsValid(ent) and ent:IsPlayer() then
        local hunt = hunts[ent]
        if hunt then hunt.last, hunt.seenAt = ent:GetPos(), CurTime() end
    end
end)
