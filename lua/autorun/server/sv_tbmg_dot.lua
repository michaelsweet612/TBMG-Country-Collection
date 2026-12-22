--[[===========================================================================
    TBMG DOT (Department of Transportation)
    ---------------------------------------------------------------------------
      • Traffic cones that traffic drives around instead of through.
      • Destroyed vehicles are collected: a DOT truck arrives from out of sight,
        coned off the scene, loads the wreck, drives off and despawns.
    The truck entity is `ent_tbmg_dot_truck`, the cone is `ent_tbmg_cone`.
===========================================================================--]]

TBMG_DOT = TBMG_DOT or {}
TBMG_DOT.Cones = TBMG_DOT.Cones or {}
TBMG_DOT.Jobs = TBMG_DOT.Jobs or {}
TBMG_DOT.Blocks = TBMG_DOT.Blocks or {}     -- [truck] = { a, b }: a closed road's stop line

local Cones, Jobs = TBMG_DOT.Cones, TBMG_DOT.Jobs
local CONE_RADIUS = 11
local WAIT_BEFORE_CALL = 7      -- seconds a wreck sits before a truck is sent
local MAX_ON_THE_ROAD = 2
local MAX_CLAIMED = 8

-- What each destroyed vehicle needs: the flatbed or the heavy wrecker
local TOWABLE = {
    ent_tbmg_civilian_car = "tow_truck", ent_tbmg_van = "tow_truck", ent_tbmg_taxi = "tow_truck",
    ent_tbmg_coroner_van = "tow_truck", ent_tbmg_detective_car = "tow_truck", ent_mcpd_cruiser = "tow_truck", ent_mcpd_suspect_car = "tow_truck",
    ent_tbmg_truck_driver = "heavy_wrecker", ent_mcpd_semi = "heavy_wrecker", ent_tbmg_firetruck = "heavy_wrecker",
    ent_mcpd_swat_van = "heavy_wrecker", ent_tbmg_ambulance = "heavy_wrecker", ent_tbmg_dot_truck = "heavy_wrecker",
}
TBMG_DOT.Towable = TOWABLE

-- ============================================================================
-- CONES AND TRAFFIC
-- ============================================================================

--- How far (from the front bumper) a car can go along `dir` before it reaches a cone, at most `want`
function TBMG_DOT.ConeClearance(pos, dir, halfW, halfL, want)
    local dx, dy = dir.x, dir.y
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 0.01 then return want, nil end
    dx, dy = dx / len, dy / len

    local best, hit = want, nil
    for cone in pairs(Cones) do
        if not IsValid(cone) then
            Cones[cone] = nil
        else
            local p = cone:GetPos()
            local rx, ry = p.x - pos.x, p.y - pos.y
            local along = rx * dx + ry * dy
            if along > halfL * 0.35 and math.abs(rx * dy - ry * dx) < halfW + CONE_RADIUS and math.abs(p.z - pos.z) < 110 then
                local clear = math.max(0, along - halfL - CONE_RADIUS)
                if clear < best then best, hit = clear, cone end
            end
        end
    end
    return best, hit
end

--- For drivers that follow their own route (the taxi): swerve round cones, or stop short of them
function TBMG_DOT.Detour(pos, nose, right, steer, want, halfW, halfL)
    local shut = TBMG_DOT.BlockAhead(pos, nose, right)
    if shut then return 0, math.min(want, math.max(0, (shut - 190) * 1.1)) end     -- no way round a road block
    local riot = TBMG_RIOT and TBMG_RIOT.BlockAhead and TBMG_RIOT.BlockAhead(pos, nose, right)
    if riot then return 0, math.min(want, math.max(0, (riot - TBMG_RIOT.Standoff) * 0.8)) end    -- nor a riot line
    local look = 440
    local ahead = TBMG_DOT.ConeClearance(pos, nose, halfW, halfL, look)
    if ahead >= look then return steer, want end

    local best, bestSteer = ahead, 0
    for _, deg in ipairs({ 14, 28, 42 }) do
        for _, side in ipairs({ 1, -1 }) do           -- left first, like passing on the road
            local a = math.rad(deg)
            local dir = nose * math.cos(a) - right * (side * math.sin(a))
            local clear = TBMG_DOT.ConeClearance(pos, dir, halfW, halfL, look)
            if clear > best + 20 then best, bestSteer = clear, side * math.min(1, deg / 34) end
        end
    end
    if bestSteer == 0 then return steer, math.min(want, math.max(0, ahead - 30)) end
    return bestSteer, math.min(want, 90 + best * 0.8)
end

--- How far ahead a road block's stop line is (nil if there is none that way)
function TBMG_DOT.BlockAhead(pos, nose, right)
    local best
    for truck, line in pairs(TBMG_DOT.Blocks) do
        if not IsValid(truck) then
            TBMG_DOT.Blocks[truck] = nil
        elseif math.abs(line[1].z - pos.z) < 150 then
            local a, b = line[1], line[2]
            local ex, ey = b.x - a.x, b.y - a.y
            local den = nose.x * ey - nose.y * ex
            if math.abs(den) > 0.001 then
                for _, off in ipairs({ -36, 0, 36 }) do           -- both front corners and the middle
                    local px, py = a.x - pos.x - right.x * off, a.y - pos.y - right.y * off
                    local d = (px * ey - py * ex) / den
                    local u = (px * nose.y - py * nose.x) / den
                    if d > 0 and d < 600 and u >= 0 and u <= 1 and (not best or d < best) then best = d end
                end
            end
        end
    end
    return best
end

function TBMG_DOT.PlaceCone(pos)
    local tr = util.TraceLine({
        start = pos + Vector(0, 0, 90),
        endpos = pos - Vector(0, 0, 200),
        mask = MASK_SOLID_BRUSHONLY,
    })
    if not tr.Hit or tr.StartSolid then return nil end
    local cone = ents.Create("ent_tbmg_cone")
    if not IsValid(cone) then return nil end
    cone:SetPos(tr.HitPos)
    cone:Spawn()
    cone:Activate()
    return cone
end

--- A cone, unless there is a wall between `from` and the spot
function TBMG_DOT.PlaceConeFrom(from, pos)
    local lift = Vector(0, 0, 30)
    if util.TraceLine({ start = from + lift, endpos = pos + lift, mask = MASK_SOLID_BRUSHONLY }).Hit then return nil end
    return TBMG_DOT.PlaceCone(pos)
end

-- ============================================================================
-- LOADING A VEHICLE ONTO A TRUCK
-- ============================================================================

-- Deck height of each flatbed (the cars ride on it); anything not listed tows on a wheel lift
local BED_HEIGHT = { tow_truck = 43, flatbed_ts = 48, flatbed_mv = 48 }
TBMG_DOT.BED_HEIGHT = BED_HEIGHT
local FLATBEDS = { "tow_truck", "flatbed_ts", "flatbed_mv" }

--- Where a towed vehicle rides, in the truck's own space
local function Placement(truck, ent)
    local mins, maxs = ent:GetModelBounds()
    local xnose = ent.IsTBMGTruckCab == true or ent:GetClass() == "ent_tbmg_truck_driver" or ent:GetClass() == "ent_mcpd_semi"
    local front = xnose and maxs.x or maxs.y
    local rear = xnose and -mins.x or -mins.y

    local bed = BED_HEIGHT[truck:GetNWString("TBMG_ModelKey", "tow_truck")]
    if bed then     -- flat on the bed
        return Vector(0, -104 - (front - rear) / 2, bed), Angle(0, xnose and 90 or 0, 0), xnose
    end
    -- heavy wrecker: nose lifted on the underlift, the rest rolling behind
    local lift = (front + rear) * 0.025
    local ang = xnose and Angle(-3, 90, 0) or Angle(0, 0, 3)
    return Vector(0, -182 - front, lift), ang, xnose
end

local function Item(ent, lpos, lang)
    return { ent = ent, lpos = lpos, lang = lang, from = ent:GetPos(), fromAng = ent:GetAngles(),
        think = ent.Think, move = ent:GetMoveType(), solid = ent:GetSolid() }
end

local function Freeze(ent)
    ent.TBMG_Towed = true
    ent.TBMG_DOTClaimed = true
    if ent.Extinguish then ent:Extinguish() end
    if ent.StopSiren then ent:StopSiren() end
    if ent.StopFlashers then ent:StopFlashers() end
    if ent.EnginePatch then
        ent.EnginePatch:Stop()
        ent.EnginePatch = nil
    end
    ent:SetNWInt("TBMG_TurnSignal", 0)
    local phys = ent:GetPhysicsObject()
    if IsValid(phys) then phys:EnableMotion(false) end
    ent:SetMoveType(MOVETYPE_NONE)
    ent:SetSolid(SOLID_NONE)
end

--- Start winching a vehicle (and its trailer) onto the truck
function TBMG_DOT.Hook(truck, ent)
    local lpos, lang, xnose = Placement(truck, ent)
    local items = { Item(ent, lpos, lang) }
    local trailer = ent.Trailer
    if IsValid(trailer) then
        -- the trailer stays on the cab's fifth wheel (66 behind, 44 up) with its kingpin 135 ahead of its middle
        items[2] = Item(trailer, Vector(0, lpos.y - 201, lpos.z), Angle(0, 90, 0))
        Freeze(trailer)
    end
    Freeze(ent)
    ent.Think = function(self)        -- a vehicle on a tow truck does not drive itself
        self:NextThink(CurTime() + 1)
        return true
    end
    truck:EmitSound("vehicles/apc/apc_start_loop3.wav", 68, 130, 0.5)
    truck:EmitSound("physics/metal/metal_chainlink_impact_hard1.wav", 75, 90)
    return { items = items, start = CurTime(), xnose = xnose }
end

--- Called every tick by the truck: drags the load up, then fastens it on
function TBMG_DOT.Winch(truck, load)
    if load.attached then return true end
    local f = math.Clamp((CurTime() - load.start) / 3, 0, 1)
    local ease = f * f * (3 - 2 * f)
    for _, it in ipairs(load.items) do
        if IsValid(it.ent) then
            local pos, ang = truck:LocalToWorld(it.lpos), truck:LocalToWorldAngles(it.lang)
            it.ent:SetPos(LerpVector(ease, it.from, pos))
            it.ent:SetAngles(LerpAngle(ease, it.fromAng, ang))
        end
    end
    if f < 1 then return false end
    load.attached = true
    truck:StopSound("vehicles/apc/apc_start_loop3.wav")
    for _, it in ipairs(load.items) do
        if IsValid(it.ent) then
            it.ent:SetParent(truck)
            it.ent:SetLocalPos(it.lpos)
            it.ent:SetLocalAngles(it.lang)
        end
    end
    return true
end

--- Put the load back on the road behind the truck (player unloading, or the truck was destroyed)
function TBMG_DOT.Drop(truck, load)
    truck:StopSound("vehicles/apc/apc_start_loop3.wav")
    local yaw = truck:GetAngles().y
    for _, it in ipairs(load.items) do
        local ent = it.ent
        if IsValid(ent) then
            ent:SetParent(nil)
            local spot = truck:LocalToWorld(Vector(0, it.lpos.y - 240, 40))
            local tr = util.TraceLine({ start = spot + Vector(0, 0, 60), endpos = spot - Vector(0, 0, 300), mask = MASK_SOLID_BRUSHONLY })
            ent:SetPos(tr.Hit and tr.HitPos + Vector(0, 0, 14) or spot)
            ent:SetAngles(Angle(0, yaw + it.lang.y, 0))
            ent.Think = it.think
            ent:SetSolid(it.solid)
            ent:SetMoveType(it.move)
            ent.TBMG_Towed = nil
            local phys = ent:GetPhysicsObject()
            if IsValid(phys) then
                phys:SetPos(ent:GetPos())
                phys:SetAngles(ent:GetAngles())
                if it.move == MOVETYPE_VPHYSICS then
                    phys:EnableMotion(true)
                    phys:Wake()
                end
            end
            ent:NextThink(CurTime())
        end
    end
end

--- The load leaves the game with the truck
function TBMG_DOT.Scrap(load)
    for i = #load.items, 1, -1 do
        if IsValid(load.items[i].ent) then load.items[i].ent:Remove() end
    end
end

-- ============================================================================
-- SENDING TRUCKS
-- ============================================================================

function TBMG_DOT.IsWreck(ent)
    return IsValid(ent) and TOWABLE[ent:GetClass()] ~= nil and ent.IsDestroyed == true
        and not ent.TBMG_Towed and not IsValid(ent.PlayerDriver)
end

--- Can any player see this spot?
function TBMG_DOT.Seen(pos)
    for _, ply in ipairs(player.GetAll()) do
        local eye = ply:EyePos()
        if eye:DistToSqr(pos) < 3200 * 3200 then
            if not util.TraceLine({ start = eye, endpos = pos + Vector(0, 0, 60), mask = MASK_SOLID_BRUSHONLY }).Hit then
                return true
            end
        end
    end
    return false
end

function TBMG_DOT.ClearSpot(pos, half)
    local tr = util.TraceHull({
        start = pos + Vector(0, 0, 30),
        endpos = pos + Vector(0, 0, 74),
        mins = Vector(-half, -half, 0),
        maxs = Vector(half, half, 30),
        mask = MASK_SOLID,
    })
    return not tr.Hit and not tr.StartSolid
end

--- A stretch of road about `near`..`far` away, out of everyone's sight if there is one
function TBMG_DOT.FindSpot(centre, near, far)
    if not TBMG_TRAFFIC or not TBMG_TRAFFIC.ProbeRoadSurface then return nil end
    for attempt = 1, 40 do
        local a = math.Rand(0, math.pi * 2)
        local r = math.Rand(near, far)
        local valid, isRoad, hit = TBMG_TRAFFIC.ProbeRoadSurface(centre + Vector(math.cos(a) * r, math.sin(a) * r, 60))
        if valid and hit and (isRoad or attempt > 20) and math.abs(hit.z - centre.z) < 400
            and TBMG_DOT.ClearSpot(hit, 110) and (attempt > 32 or not TBMG_DOT.Seen(hit)) then
            return hit
        end
    end
    return nil
end

function TBMG_DOT.SpawnTruck(variant, pos, yaw, mode)
    local truck = ents.Create("ent_tbmg_dot_truck")
    if not IsValid(truck) then return NULL end
    truck.Variant, truck.Mode = variant, mode
    truck:SetPos(pos + Vector(0, 0, 22))
    truck:SetAngles(Angle(0, yaw - 90, 0))     -- the model's nose points down its +Y
    truck:Spawn()
    truck:Activate()
    return truck
end

local function FindIdle(kind, pos)
    local best, bestDist = nil, 4500 * 4500
    for _, truck in ipairs(ents.FindByClass("ent_tbmg_dot_truck")) do
        local fits = truck.Variant == kind or (kind == "tow_truck" and BED_HEIGHT[truck.Variant])     -- any flatbed will do
        if truck.Mode == "patrol" and fits and not truck.IsDestroyed and not truck.Load then
            local d = truck:GetPos():DistToSqr(pos)
            if d < bestDist then best, bestDist = truck, d end
        end
    end
    return best
end

local function Send(wreck, job)
    local class = wreck:GetClass()
    local kind = TOWABLE[class]
    if class == "ent_tbmg_dot_truck" and wreck.Variant == "dot_truck" then kind = "tow_truck" end
    if wreck.IsArmored then kind = "heavy_wrecker" end

    local truck = FindIdle(kind, wreck:GetPos())
    if not truck then
        local spot = TBMG_DOT.FindSpot(wreck:GetPos(), 800, 2200)
        if not spot then return false end
        local send = kind == "tow_truck" and FLATBEDS[math.random(1, #FLATBEDS)] or kind
        truck = TBMG_DOT.SpawnTruck(send, spot, (wreck:GetPos() - spot):Angle().y, "patrol")
        if not IsValid(truck) then return false end
        truck.Dispatched = true
    end
    job.truck = truck
    truck:StartTow(wreck)
    return true
end

local function Dispatch()
    local cv = GetConVar("tbmg_dot_cleanup")
    if cv and not cv:GetBool() then return end
    if TBMG_IsAIDisabled and TBMG_IsAIDisabled() then return end
    local now = CurTime()

    local claimed, busy = 0, 0
    for wreck, job in pairs(Jobs) do
        if not IsValid(wreck) then
            Jobs[wreck] = nil
        else
            claimed = claimed + 1
            if job.truck and (not IsValid(job.truck) or job.truck.IsDestroyed or job.truck.Mode == "player") then
                job.truck, job.since = nil, now      -- that truck isn't coming, send another
            end
            if job.truck then busy = busy + 1 end
        end
    end

    for class in pairs(TOWABLE) do
        for _, ent in ipairs(ents.FindByClass(class)) do
            if claimed < MAX_CLAIMED and not Jobs[ent] and TBMG_DOT.IsWreck(ent) then
                Jobs[ent] = { since = now }
                ent.TBMG_DOTClaimed = true           -- don't let it despawn before the truck gets there
                claimed = claimed + 1
            end
        end
    end

    for wreck, job in pairs(Jobs) do
        if busy >= MAX_ON_THE_ROAD then break end
        if not job.truck and not wreck.TBMG_Towed and not IsValid(wreck.PlayerDriver) and now - job.since >= WAIT_BEFORE_CALL then
            if Send(wreck, job) then
                busy = busy + 1
            else
                job.tries = (job.tries or 0) + 1
                job.since = now - WAIT_BEFORE_CALL + 3
                if job.tries >= 6 and not TBMG_DOT.Seen(wreck:GetPos()) then   -- no road for a truck: just tidy up
                    Jobs[wreck] = nil
                    if IsValid(wreck.Trailer) then wreck.Trailer:Remove() end
                    wreck:Remove()
                end
            end
        end
    end
end

timer.Create("TBMG_DOT_Dispatch", 1, 0, function()
    if TBMG_BG and not TBMG_BG.On("dot") then return end
    Dispatch()
end)

-- ============================================================================
-- SPAWN MENU
-- ============================================================================

hook.Add("PlayerSpawnedNPC", "TBMG_DOT_Spawned", function(ply, ent)
    if not IsValid(ent) then return end
    if ent:GetClass() == "ent_tbmg_dot_truck" then
        ent:Place(IsValid(ply) and ply:EyeAngles().y or 0)
    elseif ent.NPCName == "tbmg_dot_worker" then
        TBMG_DOT.PostWorker(ent, ent:GetAngles().y)
    end
end)

-- ============================================================================
-- WORKERS STAY AT THEIR POST AND WAVE TRAFFIC ON
-- ============================================================================

-- he faces the traffic, so "move left" for the drivers is his own right hand
local SIGNALS = {
    left = { "G_righthandmotion", "G_righthandpoint" }, right = { "G_lefthandmotion" },
    both = { "G_righthandmotion", "G_lefthandmotion" }, block = { "G_noway_big", "G_medurgent_mid" },
}
local Workers = {}

function TBMG_DOT.PostWorker(npc, yaw, side)
    npc.IsDOTWorker = true
    npc.PrintName = "DOT Worker"
    if TBMG_SYNC then
        TBMG_SYNC.SetEntity(npc, { flags = TBMG_SYNC.F_DOT_WORKER, name = "DOT Worker" })
    end
    npc:CapabilitiesRemove(CAP_MOVE_GROUND)       -- nothing gets to walk him off the job
    npc.TBMG_PostYaw = yaw
    npc.TBMG_Signals = SIGNALS[side or ""]
    Workers[npc] = true
end

timer.Create("TBMG_DOT_Workers", 2.6, 0, function()
    if TBMG_BG and not TBMG_BG.On("dot") then return end
    for npc in pairs(Workers) do
        if not IsValid(npc) or npc:Health() <= 0 then
            Workers[npc] = nil
        elseif not IsValid(npc:GetEnemy()) then
            npc:SetAngles(Angle(0, npc.TBMG_PostYaw, 0))
            local list = npc.TBMG_Signals
            if list then
                npc.TBMG_SignalIndex = (npc.TBMG_SignalIndex or 0) % #list + 1
                local seq = npc:LookupSequence(list[npc.TBMG_SignalIndex])
                if seq and seq >= 0 then npc:AddGestureSequence(seq) end
            end
        end
    end
end)

hook.Add("EntityTakeDamage", "TBMG_DOT_WorkerHurt", function(ent)
    if Workers[ent] then             -- shot at: he's free to run
        Workers[ent] = nil
        ent:CapabilitiesAdd(CAP_MOVE_GROUND)
    end
end)
