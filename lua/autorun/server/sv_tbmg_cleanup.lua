--[[===========================================================================
    TBMG DOT road clean-up
    ---------------------------------------------------------------------------
    Props a player leaves on a road get tidied away:
      • a DOT arrow board truck turns up, parks upstream and raises its board;
      • the worker carries cones out and closes one lane (the whole road only
        when the mess leaves no room to pass), then loads the props one by one;
      • the cones go back in the truck, the board folds down and it drives off.
      • anything too big to carry is roped to the heavy wrecker and dragged away.
    Only props players spawned are touched, and never welded contraptions.
    Settings: tbmg_dot_litter, tbmg_dot_litter_wait (Hold C -> TBMG Settings).
===========================================================================--]]

TBMG_CLEAN = TBMG_CLEAN or {}
local C = TBMG_CLEAN
C.Litter = C.Litter or {}       -- [prop] = when it last moved
C.Jobs = C.Jobs or {}           -- [truck] = job

local LITTER = C.Litter
local REACH = 500               -- props this close together are one mess
local GIANT, HEAVY = 90, 400    -- longer or heavier than this: the wrecker's job
local MAX_CREWS, MAX_WRECKERS = 2, 1
local FEW = 4        -- this many things or fewer is a quick grab: no cones, no arrow board
local CLASSES = { prop_physics = true, prop_physics_multiplayer = true }

-- ============================================================================
-- WHICH PROPS COUNT
-- ============================================================================

local function Track(ent)
    if IsValid(ent) and CLASSES[ent:GetClass()] then
        ent.TBMG_Litter = true
        LITTER[ent] = CurTime()
    end
end
hook.Add("PlayerSpawnedProp", "TBMG_Clean_Track", function(_, _, ent) Track(ent) end)
hook.Add("OnPhysgunPickup", "TBMG_Clean_Held", function(_, ent) if IsValid(ent) then ent.TBMG_Held = true end end)
hook.Add("PhysgunDrop", "TBMG_Clean_Dropped", function(_, ent)
    if not IsValid(ent) then return end
    ent.TBMG_Held = nil
    if LITTER[ent] then LITTER[ent] = CurTime() end
end)

local function Size(ent)
    local d = ent:OBBMaxs() - ent:OBBMins()
    return math.max(d.x, d.y, d.z)
end

local function IsGiant(ent)
    local phys = ent:GetPhysicsObject()
    return Size(ent) > GIANT or (IsValid(phys) and phys:GetMass() > HEAVY)
end

--- Is this spot on the road? Maps with no roads use the loop traffic drives round instead.
function C.OnRoad(pos)
    if not TBMG_TRAFFIC or not TBMG_TRAFFIC.ProbeRoadSurface then return false end
    if TBMG_TRAFFIC.EnsureMapRoadAnalysis and not TBMG_TRAFFIC.EnsureMapRoadAnalysis(false) then
        local loop = TBMG_TRAFFIC.VirtualLoop
        if not loop then return false end
        for i = 1, #loop do
            local a, b = loop[i], loop[i % #loop + 1]
            local ab = b - a
            local t = math.Clamp((pos - a):Dot(ab) / math.max(ab:LengthSqr(), 1), 0, 1)
            local p = a + ab * t
            if (pos - p):Length2D() < 200 and math.abs(pos.z - p.z) < 100 then return true, (ab * 1):GetNormalized() end
        end
        return false
    end
    local ok, isRoad, hit = TBMG_TRAFFIC.ProbeRoadSurface(pos)
    return ok == true and isRoad == true and hit ~= nil and math.abs(pos.z - hit.z) < 90
end

local function Free(ent)
    if not IsValid(ent) or ent.TBMG_CleanJob or ent.TBMG_Held or ent:IsPlayerHolding() then return false end
    if IsValid(ent:GetParent()) or (constraint and constraint.HasConstraints(ent)) then return false end
    return IsValid(ent:GetPhysicsObject())
end

local function Moving(ent)
    local phys = ent:GetPhysicsObject()
    return IsValid(phys) and phys:IsMotionEnabled() and phys:GetVelocity():LengthSqr() > 400
end

local function Ready(ent, wait)
    if not Free(ent) or CurTime() - LITTER[ent] < wait then return false end
    return C.OnRoad(ent:WorldSpaceCenter() - Vector(0, 0, (ent:OBBMaxs().z - ent:OBBMins().z) / 2 - 8))
end

-- ============================================================================
-- THE SHAPE OF THE ROAD AROUND THE MESS
-- ============================================================================

local function Flat(v) return Vector(v.x, v.y, 0) end
local function RightOf(u) return Vector(u.y, -u.x, 0) end

--- How far the road goes from `pos` along `dir`
local function RoadRun(pos, dir, step, most)
    local last = pos
    for d = step, most, step do
        local p = pos + dir * d
        if util.TraceLine({ start = last + Vector(0, 0, 30), endpos = p + Vector(0, 0, 30), mask = MASK_SOLID_BRUSHONLY }).Hit
            or not C.OnRoad(p + Vector(0, 0, 8)) then
            return d - step
        end
        last = p
    end
    return most
end

--- Which way the road runs at `pos`, and how far it reaches to each side
function C.RoadAt(pos)
    local onRoad, along = C.OnRoad(pos)
    local best, bestLen = along and Flat(along):GetNormalized() or nil, 0
    if not best then
        for i = 0, 11 do
            local a = math.rad(i * 15)
            local dir = Vector(math.cos(a), math.sin(a), 0)
            local len = RoadRun(pos, dir, 80, 1200) + RoadRun(pos, -dir, 80, 1200)
            if len > bestLen then best, bestLen = dir, len end
        end
    end
    local right = RightOf(best)
    if along then return best, 200, 200 end
    return best, math.max(60, RoadRun(pos, -right, 24, 600)), math.max(60, RoadRun(pos, right, 24, 600))
end

-- ============================================================================
-- PLANNING A CREW
-- ============================================================================

local function Ground(pos)
    local tr = util.TraceLine({ start = pos + Vector(0, 0, 60), endpos = pos - Vector(0, 0, 220), mask = MASK_SOLID_BRUSHONLY })
    return tr.Hit and tr.HitPos or pos
end

--- Where the truck parks, which lane gets closed and where the cones go.
--- "a" is along the road (the way the truck faces), "s" to its right.
function C.Plan(props, centre, u, leftW, rightW)
    local v = RightOf(u)
    local aLo, aHi, sLo, sHi = 0, 0, 0, 0
    for _, prop in ipairs(props) do
        local d = Flat(prop:WorldSpaceCenter() - centre)
        local r = Size(prop) / 2
        aLo, aHi = math.min(aLo, d:Dot(u) - r), math.max(aHi, d:Dot(u) + r)
        sLo, sHi = math.min(sLo, d:Dot(v) - r), math.max(sHi, d:Dot(v) + r)
    end

    -- only a few things: just pull over toward the near kerb with the lights going
    if #props <= FEW then
        local kerbS = (sLo + sHi) >= 0 and rightW - 60 or -leftW + 60
        return { u = u, quick = true, side = "quick", block = false, cones = {},
                 park = Ground(centre + u * (aLo - 220) + v * kerbS) }
    end

    local freeLeft, freeRight = leftW + sLo, rightW - sHi
    local plan = { u = u, block = math.max(freeLeft, freeRight) < 150 }
    local function At(a, s) return Ground(centre + u * a + v * s) end

    local truckS = math.Clamp((sLo + sHi) / 2, -leftW + 60, rightW - 60)
    plan.park = At(aLo - 250, truckS)
    plan.cones = {}
    local start = aLo - 250
    if plan.block then
        plan.side = "block"
        for _, a in ipairs({ start - 220, aHi + 160 }) do              -- a line across, both ends
            for s = -leftW + 25, rightW - 25, 60 do plan.cones[#plan.cones + 1] = At(a, s) end
        end
        plan.lines = { { At(start - 220, -leftW - 200), At(start - 220, rightW + 200) },
                       { At(aHi + 160, -leftW - 200), At(aHi + 160, rightW + 200) } }
    else
        local open = freeRight >= freeLeft and 1 or -1            -- the side traffic may still use
        plan.side = open == 1 and "right" or "left"
        local edge = open == 1 and math.max(sHi, truckS + 48) + 30 or math.min(sLo, truckS - 48) - 30
        local kerb = open == 1 and -leftW + 25 or rightW - 25
        for i = 0, 3 do                                            -- taper in from the kerb behind the truck
            plan.cones[#plan.cones + 1] = At(start - 330 + i * 75, kerb + (edge - kerb) * i / 3)
        end
        for a = start + 40, aHi + 90, 130 do plan.cones[#plan.cones + 1] = At(a, edge) end
        plan.cones[#plan.cones + 1] = At(aHi + 130, (edge + kerb) / 2)
        plan.cones[#plan.cones + 1] = At(aHi + 160, kerb)
    end
    return plan
end

-- ============================================================================
-- SENDING A TRUCK
-- ============================================================================

local function IdleTruck(variant, near)
    for _, truck in ipairs(ents.FindByClass("ent_tbmg_dot_truck")) do
        if truck.Mode == "patrol" and truck.Variant == variant and not truck.IsDestroyed and not truck.Load
            and truck:GetPos():DistToSqr(near) < 3500 * 3500 then
            return truck
        end
    end
end

--- A truck of this kind, driving in toward `park` from back down the road
local function Send(variant, park, u)
    local truck = IdleTruck(variant, park)
    if truck then return truck end
    local spot
    for _, back in ipairs({ 1500, 1100, 800, 550 }) do
        local p = park - u * back
        if C.OnRoad(p + Vector(0, 0, 8)) and TBMG_DOT.ClearSpot(p, 90) and (back > 600 or not TBMG_DOT.Seen(p)) then spot = p break end
    end
    spot = spot or TBMG_DOT.FindSpot(park, 700, 2000)
    if not spot then return end
    truck = TBMG_DOT.SpawnTruck(variant, spot, (park - spot):Angle().y, "patrol")
    if not IsValid(truck) then return end
    truck.Dispatched = true
    return truck
end

local function StartJob(kind, props)
    local centre = Vector(0, 0, 0)
    for _, p in ipairs(props) do centre = centre + p:WorldSpaceCenter() end
    centre = Ground(centre / #props)

    local u, leftW, rightW = C.RoadAt(centre)
    if not u then return false end
    if math.random(1, 2) == 1 then u, leftW, rightW = -u, rightW, leftW end

    local job = { kind = kind, props = props, centre = centre, u = u, leftW = leftW, rightW = rightW }
    local variant, park = "dot_truck", nil
    if kind == "crew" then
        job.plan = C.Plan(props, centre, u, leftW, rightW)
        park = job.plan.park
    else
        variant = "heavy_wrecker"
        park = Ground(centre + u * (Size(props[1]) / 2 + 300))          -- just past it, back end toward it
    end

    local truck = Send(variant, park, u)
    if not IsValid(truck) then return false end
    job.truck, job.park = truck, park
    job.stage, job.since = "drive", CurTime()
    C.Jobs[truck] = job
    for _, p in ipairs(props) do p.TBMG_CleanJob = job end

    truck.Mode, truck.CleanJob = "clean", job
    truck:SetEngine(true)
    truck:SetNWBool("TBMG_Lights", true)
    truck.Stage = "go"
    truck:RouteTo(park)
    return true
end

-- ============================================================================
-- FINISHING AND GIVING UP
-- ============================================================================

local function Release(prop)
    if not IsValid(prop) then return end
    prop:SetParent(nil)
    prop.TBMG_CleanJob = nil
    prop:SetSolid(SOLID_VPHYSICS)
    prop:SetMoveType(MOVETYPE_VPHYSICS)
    prop:SetNWEntity("TBMG_RopeTo", NULL)
    prop:StopSound("physics/metal/metal_box_scrape_rough_loop1.wav")
    local phys = prop:GetPhysicsObject()
    if IsValid(phys) then
        phys:SetPos(prop:GetPos())
        phys:SetAngles(prop:GetAngles())
        phys:EnableMotion(true)
        phys:Wake()
    end
    LITTER[prop] = CurTime()
end

--- Call the whole thing off: cones gone, the worker gone, anything in hand back on the road
function C.Abort(truck)
    local job = C.Jobs[truck]
    if not job then return end
    C.Jobs[truck] = nil
    truck.CleanJob = nil
    truck:SetNWBool("TBMG_BoardUp", false)
    truck:SetNWEntity("TBMG_RopeTo", NULL)
    TBMG_DOT.Blocks[truck] = nil
    if IsValid(job.worker) then
        if IsValid(job.worker.Held) then Release(job.worker.Held) end
        for _, p in ipairs(job.worker.Packed or {}) do Release(p) end     -- tip the crate back out
        if IsValid(job.worker.Crate) then job.worker.Crate:Remove() end
        TBMG_DOT.Blocks[job.worker] = nil
        job.worker:Remove()
    end
    for _, c in ipairs(job.coneEnts or {}) do if IsValid(c) then c:Remove() end end
    if IsValid(job.dragging) then Release(job.dragging) end
    for _, p in ipairs(job.props) do if IsValid(p) and p.TBMG_CleanJob == job then p.TBMG_CleanJob = nil end end
end

--- The job is done (or called off): drive away
local function Depart(truck, job)
    truck:SetNWBool("TBMG_BoardUp", false)
    local phys = truck:GetPhysicsObject()
    if IsValid(phys) then
        phys:EnableMotion(true)
        phys:Wake()
    end
    truck.Mode, truck.CleanJob = "tow", nil
    truck:SetEngine(true)
    truck:Leave()
    C.Jobs[truck] = nil
end

-- ============================================================================
-- THE TRUCK'S SHARE: DRIVE IN, PARK, RUN THE CREW OR DRAG THE BIG ONE
-- ============================================================================

local function StartParking(truck, job, phys)
    job.stage, job.since = "park", CurTime()
    job.from, job.fromAng = truck:GetPos(), truck:GetAngles()
    job.lift = job.from.z - Ground(job.from).z
    phys:EnableMotion(false)
end

local function Parked(truck, job)
    job.stage, job.since = "work", CurTime()
    truck:SetEngine(false)
    truck:SetNWInt("TBMG_TurnSignal", 3)
    if job.kind == "drag" then
        truck:SetEngine(true)
        return
    end
    if not job.plan.quick then
        truck:SetNWString("TBMG_DOTSide", job.plan.side)
        truck:SetNWBool("TBMG_BoardUp", true)
    end

    local worker = ents.Create("ent_tbmg_dot_cleaner")
    if not IsValid(worker) then return end
    worker:SetPos(Ground(truck:LocalToWorld(Vector(-66, 12, 10))))
    worker:SetAngles(Angle(0, job.u:Angle().y + 180, 0))
    worker.Truck, worker.Job = truck, job
    worker:Spawn()
    job.worker = worker
    if job.plan.quick then
        worker.Step = "props"                 -- straight to the crate
        TBMG_DOT.Cones[worker] = true         -- no cones out, so traffic has to steer round him
    end
    if job.plan.lines then
        TBMG_DOT.Blocks[truck], TBMG_DOT.Blocks[worker] = job.plan.lines[1], job.plan.lines[2]
    end
end

local function Drag(truck, job)
    local prop = job.dragging
    if not IsValid(prop) then return end
    local anchor = truck:LocalToWorld(Vector(0, -186, 44))
    local at = prop:WorldSpaceCenter()
    local to = Flat(at - anchor)
    local len = to:Length()
    if len > job.rope then
        local offset = prop:GetPos() - at
        local p = anchor + to * (job.rope / len)
        local floor = Ground(Vector(p.x, p.y, at.z)).z
        p.z = floor + job.half
        prop:SetPos(p + offset)
        local ang = prop:GetAngles()
        ang.y = math.ApproachAngle(ang.y, to:Angle().y + job.twist, FrameTime() * 40)
        prop:SetAngles(ang)
    end
end

local SCRAPE = "physics/metal/metal_box_scrape_rough_loop1.wav"

function C.TruckThink(truck, now, phys, dt)
    local job = C.Jobs[truck]
    if not job then
        truck.Mode = "patrol"
        return
    end

    if job.stage == "drive" then
        local dist = (job.park - truck:GetPos()):Length2D()
        -- the wrecker has to get past the big one first, so its back end faces it
        local past = job.kind == "crew" or (truck:GetPos() - job.centre):Dot(job.u) > 90
        if (dist < 320 and past) or now - job.since > 30 then
            StartParking(truck, job, phys)
        else
            truck:DriveGoal(phys, dt)
        end
    elseif job.stage == "park" then
        local f = math.Clamp((now - job.since) / 2.5, 0, 1)
        local e = f * f * (3 - 2 * f)
        local yaw = job.u:Angle().y
        local target = job.park + Vector(0, 0, math.Clamp(job.lift, 0, 30))
        truck:SetPos(LerpVector(e, job.from, target))
        truck:SetAngles(LerpAngle(e, job.fromAng, Angle(0, yaw - 90, 0)))
        phys:SetPos(truck:GetPos())
        phys:SetAngles(truck:GetAngles())
        if f >= 1 then Parked(truck, job) end
    elseif job.kind == "drag" then
        local prop = job.props[1]
        if job.stage == "work" then
            if not IsValid(prop) or prop.TBMG_Held then
                C.Abort(truck)
                truck.Mode = "tow"
                truck:Leave()
                return
            end
            prop:SetNWEntity("TBMG_RopeTo", truck)
            if now - job.since > 2.5 then
                local p = prop:GetPhysicsObject()
                if IsValid(p) then p:EnableMotion(false) end
                prop:SetMoveType(MOVETYPE_NONE)
                prop:SetSolid(SOLID_NONE)
                job.dragging = prop
                job.rope = math.Clamp((Flat(prop:WorldSpaceCenter() - truck:LocalToWorld(Vector(0, -186, 44)))):Length(), 90, 420)
                job.half = prop:WorldSpaceCenter().z - Ground(prop:WorldSpaceCenter()).z
                job.twist = math.random(-25, 25)
                prop:EmitSound(SCRAPE, 68, 100, 0.5)
                truck:EmitSound("physics/metal/metal_chainlink_impact_hard1.wav", 78, 90)
                truck.Drag = job                          -- the truck keeps hauling it (see Think) until it's gone
                Depart(truck, job)
                truck:RouteTo(truck:GetPos() + job.u * 2400)      -- straight on, away with it
            end
        end
    elseif job.stage == "work" then
        if not IsValid(job.worker) then
            C.Abort(truck)
            truck.Mode = "tow"
            truck:Leave()
        elseif job.worker.Done then
            job.worker:Remove()
            TBMG_DOT.Blocks[truck] = nil
            truck.CleanCargo = job.loaded
            Depart(truck, job)
        end
    end
end

--- Run from the truck's Think while it drives off with something on the rope
function C.Haul(truck)
    Drag(truck, truck.Drag)
end

--- The truck has left the map (or given up its load)
function C.Cleared(truck)
    local job = truck.Drag
    if job and IsValid(job.dragging) then job.dragging:Remove() end
    truck.Drag = nil
    for _, p in ipairs(truck.CleanCargo or {}) do if IsValid(p) then p:Remove() end end
    truck.CleanCargo = nil
end

-- ============================================================================
-- DISPATCH
-- ============================================================================

local function Count(kind)
    local n = 0
    for truck, job in pairs(C.Jobs) do
        if not IsValid(truck) then C.Jobs[truck] = nil
        elseif job.kind == kind then n = n + 1 end
    end
    return n
end

function C.Dispatch()
    local on = GetConVar("tbmg_dot_litter")
    if not TBMG_DOT or (on and not on:GetBool()) or (TBMG_IsAIDisabled and TBMG_IsAIDisabled()) then return end
    local cv = GetConVar("tbmg_dot_litter_wait")
    local wait = cv and cv:GetFloat() or 12
    local now = CurTime()

    local ready = {}
    for prop in pairs(LITTER) do
        if not IsValid(prop) then
            LITTER[prop] = nil
        else
            if prop.TBMG_Held or prop:IsPlayerHolding() or Moving(prop) then LITTER[prop] = now end
            if Ready(prop, wait) then ready[#ready + 1] = prop end
        end
    end
    if #ready == 0 then return end

    -- a crew already on the job takes on anything new beside it
    for _, job in pairs(C.Jobs) do
        if job.kind == "crew" and not job.closing then
            for i = #ready, 1, -1 do
                local p = ready[i]
                if not IsGiant(p) and p:GetPos():DistToSqr(job.centre) < REACH * REACH then
                    job.props[#job.props + 1], p.TBMG_CleanJob = p, job
                    table.remove(ready, i)
                end
            end
            -- more turned up before it got there: now it's worth doing properly
            if job.plan.quick and job.stage == "drive" and #job.props > FEW and IsValid(job.truck) then
                job.plan = C.Plan(job.props, job.centre, job.u, job.leftW, job.rightW)
                job.park = job.plan.park
                job.truck:RouteTo(job.park)
            end
        end
    end

    for _, seed in ipairs(ready) do
        if IsValid(seed) and not seed.TBMG_CleanJob then
            if IsGiant(seed) then
                if Count("drag") < MAX_WRECKERS then StartJob("drag", { seed }) end
            elseif Count("crew") < MAX_CREWS then
                local group = {}
                for _, p in ipairs(ready) do
                    if not IsGiant(p) and not p.TBMG_CleanJob and p:GetPos():DistToSqr(seed:GetPos()) < REACH * REACH then
                        group[#group + 1] = p
                    end
                end
                StartJob("crew", group)
            end
        end
    end
end

timer.Create("TBMG_Clean_Dispatch", 2, 0, C.Dispatch)
