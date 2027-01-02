--[[===========================================================================
    TBMG Jeep Suspension Physics, Smart Road-Following, & Global Traffic System
    ---------------------------------------------------------------------------
    Part of "TbMg's Country Collection" (bundled inside npc_grigori_brother).
    Powers:
      1. Real 4-wheel spring-damper raycast suspension + curb-climb assist on
         `models/buggy.mdl` (HL2 Jeep chassis) so police cruisers, fleeing
         suspect cars, and civilian cars climb curbs & sidewalks smoothly!
      2. Smart Road Detection (recognizes asphalt/street/road textures on maps
         like gm_bigcity, rp_downtown, gm_construct) + automatic Virtual Road
         Circuit fallback on open roadless maps (like gm_flatgrass)!
      3. Global Traffic Manager (`tbmg_traffic_mode`: off / both / civilians /
         police) to populate any map with ambient road-following traffic!
===========================================================================--]]

if not SERVER then return end

TBMG_TRAFFIC = TBMG_TRAFFIC or {}

-- ============================================================================
-- 1. SURFACE / ROAD DETECTION & VIRTUAL ROAD CIRCUIT FALLBACK
-- ============================================================================

local ROAD_KEYWORDS = {
    "road", "asphalt", "street", "highway", "pavement", "tarmac",
    "blacktop", "freeway", "crosswalk", "lane", "parking", "driveway",
    "asph", "roadway", "bitumen", "concretefloor033", "concretefloor028",
    "concretefloor011", "concretefloor013", "concretefloor023",
    "concretefloor037", "concretefloor039",
}

local NON_ROAD_KEYWORDS = {
    "grass", "dirt", "sand", "mud", "wood", "brick", "carpet", "tile",
    "sidewalk", "curb", "roof", "foliage", "water", "gravel", "snow",
    "plaster", "wallpaper", "metal", "grate",
}

local function IsRoadTexture(texName, matType)
    if not texName or texName == "" then return false end
    local low = string.lower(texName)
    for _, bad in ipairs(NON_ROAD_KEYWORDS) do
        if string.find(low, bad, 1, true) then return false end
    end
    for _, good in ipairs(ROAD_KEYWORDS) do
        if string.find(low, good, 1, true) then return true end
    end
    -- Generic concrete in city maps often serves as roadbed if flat & open
    if matType == MAT_CONCRETE and string.find(low, "floor", 1, true) then
        return true
    end
    return false
end

function TBMG_TRAFFIC.ProbeRoadSurface(worldPos, filterTbl)
    local tr = util.TraceLine({
        start  = worldPos + Vector(0, 0, 72),
        endpos = worldPos - Vector(0, 0, 150),
        filter = filterTbl or {},
        mask   = MASK_SOLID_BRUSHONLY,
    })
    if not tr.Hit or tr.StartSolid then
        return false, false, nil
    end
    local flat = tr.HitNormal.z >= 0.85
    if not flat then
        return false, false, tr.HitPos
    end
    local isRoad = IsRoadTexture(tr.HitTexture, tr.MatType)
    return true, isRoad, tr.HitPos
end

-- Virtual Road Circuit cache (auto-generated when a map has no real roads!)
TBMG_TRAFFIC.VirtualLoop     = nil
TBMG_TRAFFIC.MapHasRealRoads = nil
TBMG_TRAFFIC.NextRoadScan    = 0

local function GetMapAnchorPos()
    for _, ply in ipairs(player.GetAll()) do
        if IsValid(ply) and ply:Alive() then
            return ply:GetPos()
        end
    end
    return Vector(0, 0, 64)
end

function TBMG_TRAFFIC.EnsureMapRoadAnalysis(force)
    local now = CurTime()
    if (not force) and TBMG_TRAFFIC.MapHasRealRoads ~= nil and now < (TBMG_TRAFFIC.NextRoadScan or 0) then
        return TBMG_TRAFFIC.MapHasRealRoads
    end
    TBMG_TRAFFIC.NextRoadScan = now + 20.0

    local anchor = GetMapAnchorPos()
    local roadHits = 0
    local openPoints = {}

    for ring = 1, 3 do
        local rad = ring * 650
        for i = 0, 11 do
            local a = (i / 12) * math.pi * 2
            local p = anchor + Vector(math.cos(a) * rad, math.sin(a) * rad, 32)
            local valid, isRoad, hitPos = TBMG_TRAFFIC.ProbeRoadSurface(p)
            if valid and hitPos then
                if isRoad then
                    roadHits = roadHits + 1
                end
                if ring == 2 then
                    openPoints[#openPoints + 1] = hitPos
                end
            end
        end
    end

    TBMG_TRAFFIC.MapHasRealRoads = (roadHits >= 4)

    -- Always keep a clean virtual road circuit ready as fallback on roadless maps!
    if #openPoints >= 4 then
        TBMG_TRAFFIC.VirtualLoop = openPoints
    else
        -- Compact fallback loop right around the anchor
        local loop = {}
        for i = 0, 7 do
            local a = (i / 8) * math.pi * 2
            local p = anchor + Vector(math.cos(a) * 520, math.sin(a) * 520, 32)
            local valid, _, hitPos = TBMG_TRAFFIC.ProbeRoadSurface(p)
            if valid and hitPos then
                loop[#loop + 1] = hitPos
            end
        end
        if #loop >= 3 then
            TBMG_TRAFFIC.VirtualLoop = loop
        end
    end

    return TBMG_TRAFFIC.MapHasRealRoads
end

local function TraceClearance(origin, dir, dist, filterTbl, brushOnly)
    local tr = util.TraceHull({
        start  = origin,
        endpos = origin + dir * dist,
        mins   = Vector(-22, -22, -8),
        maxs   = Vector( 22,  22, 24),
        filter = filterTbl,
        mask   = brushOnly and MASK_SOLID_BRUSHONLY or MASK_SOLID,
    })
    return tr.Fraction, tr.Entity
end

local function IsTrafficObstacleEnt(ent)
    if not IsValid(ent) or ent:IsWorld() then return false end
    if ent:IsPlayer() or ent:IsNPC() or ent:IsVehicle() then return true end
    if ent.IsSimfphyscar or ent.LVS or ent.IsGlideVehicle or ent.IsTBMGTruckPart then return true end
    local cls = ent:GetClass()
    return cls == "ent_tbmg_civilian_car"
        or cls == "ent_tbmg_taxi"
        or cls == "ent_tbmg_van"
        or cls == "ent_tbmg_ambulance"
        or cls == "ent_tbmg_firetruck"
        or cls == "ent_tbmg_coroner_van"
        or cls == "ent_tbmg_detective_car"
        or cls == "ent_mcpd_cruiser"
        or cls == "ent_mcpd_swat_van"
        or cls == "ent_mcpd_semi"
        or cls == "ent_mcpd_suspect_car"
        or cls == "ent_mcpd_apc"
        or cls == "ent_tbmg_dot_truck"
end

--- Smart road-following steering with TRUE Right-Hand Lane Keeping & ZERO random U-turns for cars!
--- Returns: desiredSteer (-1..+1, + = left, - = right), fCenter (0..1), shouldReverse (bool)
--- brushOnly = true -> only map walls/buildings count as obstacles (TBMG Truck Driver ignores cars, props, NPCs & players!)
function TBMG_TRAFFIC.ComputeRoadSteering(ent, pos, nose, carRight, filterTbl, pursuePos, isFleeing, brushOnly)
    local eye = pos + Vector(0, 0, 46)
    local hasRealRoads = TBMG_TRAFFIC.EnsureMapRoadAnalysis(false)

    -- 5-direction clearance & road-surface fan
    local dirs = {
        { ang =   0, vec = nose,                                       steer =  0.00 },
        { ang = -22, vec = (nose - carRight * 0.40):GetNormalized(),   steer =  0.48 }, -- Left
        { ang =  22, vec = (nose + carRight * 0.40):GetNormalized(),   steer = -0.48 }, -- Right
        { ang = -50, vec = (nose - carRight * 1.05):GetNormalized(),   steer =  0.90 }, -- Hard Left
        { ang =  50, vec = (nose + carRight * 1.05):GetNormalized(),   steer = -0.90 }, -- Hard Right
    }

    local fCenter = 1.0
    local brushCenter, brushLeft1, brushRight1 = 1.0, 1.0, 1.0
    local bestScore = -9999
    local bestSteer = 0

    -- Determine goal vector (pursuit target OR virtual road waypoint when map has no real roads)
    local goalDir = nil
    if pursuePos then
        local gd = pursuePos - pos
        gd.z = 0
        if gd:LengthSqr() > 4 then
            gd:Normalize()
            goalDir = isFleeing and -gd or gd
        end
    elseif (not hasRealRoads) and TBMG_TRAFFIC.VirtualLoop and #TBMG_TRAFFIC.VirtualLoop >= 3 then
        local loop = TBMG_TRAFFIC.VirtualLoop
        ent.VirtualRoadIdx = ent.VirtualRoadIdx or math.random(1, #loop)
        local wp = loop[ent.VirtualRoadIdx]
        if wp and pos:DistToSqr(wp) < (240 * 240) then
            ent.VirtualRoadIdx = (ent.VirtualRoadIdx % #loop) + 1
            wp = loop[ent.VirtualRoadIdx]
        end
        if wp then
            local gd = wp - pos
            gd.z = 0
            if gd:LengthSqr() > 4 then
                gd:Normalize()
                goalDir = gd
            end
        end
    end

    -- TRUE RIGHT-HAND LANE KEEPING: probe road width to our LEFT vs RIGHT!
    -- On any 2-lane road, driving on the RIGHT side means road is to our LEFT (oncoming lane)
    -- and the curb/edge is close on our RIGHT. If road is to our RIGHT but NOT our LEFT,
    -- we are on the WRONG (left) side of the road -> steer smoothly back RIGHT!
    local _, onRoadNow = TBMG_TRAFFIC.ProbeRoadSurface(pos, filterTbl)
    local laneRightUrgency = 0 -- negative steer = steer RIGHT
    local atIntersection   = false
    if hasRealRoads and onRoadNow and not pursuePos then
        local _, roadL1 = TBMG_TRAFFIC.ProbeRoadSurface(pos - carRight * 105, filterTbl)
        local _, roadL2 = TBMG_TRAFFIC.ProbeRoadSurface(pos - carRight * 220, filterTbl)
        local _, roadR1 = TBMG_TRAFFIC.ProbeRoadSurface(pos + carRight * 105, filterTbl)
        local _, roadR2 = TBMG_TRAFFIC.ProbeRoadSurface(pos + carRight * 220, filterTbl)

        if roadL2 and roadR2 then
            atIntersection = true
        elseif roadR1 and not roadL1 then
            -- Definitely drifting on the LEFT (wrong!) side of the road -> pull back RIGHT!
            laneRightUrgency = 1.65
        elseif roadR2 and not roadL2 then
            -- Slightly left of center -> nudge gently right!
            laneRightUrgency = 0.85
        elseif roadL1 and not roadR1 then
            -- Nicely positioned inside the right-hand lane -> stay straight & smooth!
            laneRightUrgency = -0.05
        end
    end

    for idx, d in ipairs(dirs) do
        local dist = (idx == 1) and 400 or 310
        -- Always trace BRUSH ONLY separately so cars/NPCs in the road NEVER trigger wall U-turns!
        local bClr = TraceClearance(eye, d.vec, dist, filterTbl, true)
        local clr, hitEnt = bClr, nil
        if not brushOnly then
            local dynClr, dynEnt = TraceClearance(eye, d.vec, dist, filterTbl, false)
            if IsTrafficObstacleEnt(dynEnt) then
                -- Vehicle/person in our lane: do NOT treat as a dead-end wall! Only gently prefer open lane!
                clr = math.max(0.55, dynClr)
                hitEnt = dynEnt
            else
                clr = math.min(bClr, dynClr)
                hitEnt = dynEnt
            end
        end

        if idx == 1 then
            fCenter = clr
            brushCenter = bClr
        elseif idx == 2 then
            brushLeft1 = bClr
        elseif idx == 3 then
            brushRight1 = bClr
        end

        local score = bClr * 2.5 + clr * 0.6

        -- Road-following bonus: strongly prefer directions that stay on real asphalt/road!
        if hasRealRoads then
            local _, roadNear = TBMG_TRAFFIC.ProbeRoadSurface(pos + d.vec * 195, filterTbl)
            local _, roadFar  = TBMG_TRAFFIC.ProbeRoadSurface(pos + d.vec * 370, filterTbl)
            if roadNear then score = score + 1.55 end
            if roadFar  then score = score + 1.25 end

            -- Strong straight-ahead lane stability so cars don't zigzag or drift left on straightaways!
            if onRoadNow and idx == 1 and bClr > 0.75 then
                score = score + 1.05
            end

            -- Enforce right-hand lane keeping!
            if laneRightUrgency > 0 then
                if idx == 3 then score = score + laneRightUrgency * 1.15
                elseif idx == 5 then score = score + laneRightUrgency * 0.45
                elseif idx == 2 or idx == 4 then score = score - laneRightUrgency * 0.85 end
            elseif laneRightUrgency < 0 then
                -- Already snugly in right lane: avoid swerving left into oncoming traffic!
                if idx == 2 or idx == 4 then score = score - 0.55 end
            end
        else
            if idx == 1 then score = score + 0.55 end
        end

        -- Blend pursuit / virtual-road goal alignment (roads still guide turns when unobstructed!)
        if goalDir then
            local align = d.vec:Dot(goalDir)
            local goalWeight = pursuePos and (isFleeing and 0.95 or 1.85) or 1.40
            score = score + align * goalWeight
        end

        -- Only apply mild intersection turn bias AT genuine intersections or dead-ends (NEVER on straight roads!)
        if atIntersection or brushCenter < 0.45 then
            if idx == 2 or idx == 4 then
                score = score + (ent.RoadTurnBias or 0) * 0.30
            elseif idx == 3 or idx == 5 then
                score = score - (ent.RoadTurnBias or 0) * 0.30
            end
        end

        if score > bestScore then
            bestScore = score
            bestSteer = d.steer
        end
    end

    -- Smooth direct pursuit steering when close and road/path ahead is clear
    if pursuePos and (not isFleeing) and brushCenter > 0.65 and goalDir then
        local noseYaw = nose:Angle().y
        local goalYaw = goalDir:Angle().y
        local yawDiff = math.AngleDifference(goalYaw, noseYaw)
        local directSteer = math.Clamp(yawDiff / 38, -1, 1)
        local distSq = pos:DistToSqr(pursuePos)
        local blend = (distSq < (650 * 650)) and 0.85 or 0.55
        bestSteer = Lerp(blend, bestSteer, directSteer)
    end

    -- Look-ahead curve anticipation (520u ahead!) so cars turn on their turn signal BEFORE corners & brake smoothly!
    ent.UpcomingTurnDir = 0
    if hasRealRoads and not pursuePos then
        local _, roadFarAhead = TBMG_TRAFFIC.ProbeRoadSurface(pos + nose * 520, filterTbl)
        if (not roadFarAhead) or brushCenter < 0.55 then
            local _, roadAheadL = TBMG_TRAFFIC.ProbeRoadSurface(pos + nose * 360 - carRight * 230, filterTbl)
            local _, roadAheadR = TBMG_TRAFFIC.ProbeRoadSurface(pos + nose * 360 + carRight * 230, filterTbl)
            if roadAheadR and not roadAheadL then
                ent.UpcomingTurnDir = 2 -- Right turn ahead!
            elseif roadAheadL and not roadAheadR then
                ent.UpcomingTurnDir = 1 -- Left turn ahead!
            elseif bestSteer > 0.22 then
                ent.UpcomingTurnDir = 1
            elseif bestSteer < -0.22 then
                ent.UpcomingTurnDir = 2
            end
        end
    end

    -- ONLY reverse for genuine solid world walls/dead ends — NEVER because another car is in the road!
    local shouldReverse = (brushCenter < 0.22 and brushLeft1 < 0.30 and brushRight1 < 0.30)
    return math.Clamp(bestSteer, -1, 1), fCenter, shouldReverse
end

-- ============================================================================
-- 1B. REALISTIC EMERGENCY SIREN PULL-OVER, SMOOTH FOLLOW-DISTANCE, & SIGNALS!
-- ============================================================================

--- Detects ANY approaching police vehicle with active sirens (Cruiser, Crown Vic,
--- Foot Explorer, Street Interceptor, or SWAT Van — AI OR player-driven!) within 1150u!
--- Returns: yielding (bool), pullOverSteer (-1..1), targetSpeed, turnSignal (0..3), braking (bool)
local SIREN_CLASSES = { "ent_mcpd_cruiser", "ent_mcpd_swat_van", "ent_mcpd_semi", "ent_tbmg_ambulance", "ent_tbmg_firetruck" }
local SirenCache = { t = -10, list = {} }

--- Every vehicle that currently has its siren on. Looked up at most ~3x per second and shared by all cars
--- (each car used to search the whole map for sirens 40 times a second).
function TBMG_TRAFFIC.GetActiveSirenVehicles()
    local now = CurTime()
    if now - SirenCache.t > 0.3 then
        SirenCache.t = now
        local list = {}
        for _, cls in ipairs(SIREN_CLASSES) do
            for _, e in ipairs(ents.FindByClass(cls)) do
                if IsValid(e) and e.GetSirenActive and e:GetSirenActive() then list[#list + 1] = e end
            end
        end
        SirenCache.list = list
    end
    return SirenCache.list
end

function TBMG_TRAFFIC.CheckEmergencySirenYield(veh, pos, nose, carRight)
    local now = CurTime()
    local sirenNear = false
    local sirenDist = 99999

    for _, cop in ipairs(TBMG_TRAFFIC.GetActiveSirenVehicles()) do
        if IsValid(cop) and cop ~= veh and cop:GetSirenActive() then
            local cPos = cop:GetPos()
            if math.abs(cPos.z - pos.z) <= 220 then
                local d2 = pos:DistToSqr(cPos)
                if d2 <= (1150 * 1150) then
                    local d = math.sqrt(d2)
                    -- React if close (< 780u) OR if siren car is approaching toward us!
                    local toMe = (pos - cPos):GetNormalized()
                    local copVel = cop:GetVelocity()
                    local approaching = (d < 780) or (copVel:Length2D() > 70 and copVel:GetNormalized():Dot(toMe) > 0.25)
                    if approaching then
                        sirenNear = true
                        if d < sirenDist then sirenDist = d end
                    end
                end
            end
        end
    end

    if sirenNear then
        veh.SirenYieldActive = true
        veh.SirenYieldUntil  = now + 2.4
    elseif veh.SirenYieldActive and now >= (veh.SirenYieldUntil or 0) then
        -- Siren passed cleanly -> turn on LEFT blinker & smoothly merge back onto the road!
        veh.SirenYieldActive     = false
        veh.MergeBackSignalUntil = now + 2.2
    end

    if not veh.SirenYieldActive then
        return false, 0, nil, 0, false
    end

    -- Check room to pull over onto the RIGHT curb/shoulder without slamming a wall
    local rightWall = util.TraceHull({
        start  = pos + Vector(0, 0, 38),
        endpos = pos + Vector(0, 0, 38) + carRight * 96,
        mins   = Vector(-22, -22, -8),
        maxs   = Vector( 22,  22,  22),
        filter = { veh },
        mask   = MASK_SOLID_BRUSHONLY,
    })
    local _, roadRight = TBMG_TRAFFIC.ProbeRoadSurface(pos + carRight * 95, { veh })

    local vel = veh:GetVelocity()
    local curFwd = vel.x * nose.x + vel.y * nose.y

    if (not rightWall.Hit) and roadRight and curFwd > 42 then
        -- Pulling over smoothly to the right edge with RIGHT turn signal blinking!
        return true, -0.58, 72, 2, true
    else
        -- Stopped cleanly out of the way on the shoulder -> hazards blinking + brake lights ON!
        return true, 0, 0, 3, true
    end
end

--- Follow-the-leader spacing: the faster the car in front is going, the bigger the gap we keep (about 0.6 s),
--- and we close or open that gap smoothly instead of stop/go. Checked ~12x per second (cached) per car.
--- Returns: capSpeed (number or nil), isBraking (bool), hitClose (bool)
function TBMG_TRAFFIC.ComputeTrafficFollowSpeed(veh, pos, nose, cruiseMax)
    local now = CurTime()
    local cache = veh.TBMG_FollowCache
    if cache and now < cache.t then return cache.cap, cache.brake, cache.close end

    local cap, brake, close = nil, false, false
    -- a riot line across the road: ambient traffic waits well short of it and keeps out of that part of town
    if TBMG_RIOT and TBMG_RIOT.AvoidedBy and TBMG_RIOT.AvoidedBy(veh) then
        local shut = TBMG_RIOT.BlockAhead(pos, nose, nose:Angle():Right())
        if shut and shut < 900 then
            local room = shut - TBMG_RIOT.Standoff
            cap, brake = math.max(0, room * 0.8), room < 160
            if room < 40 then cap, brake, close = 0, true, false end
        end
    end
    local vel        = veh:GetVelocity()
    local selfFwd    = math.max(0, vel.x * nose.x + vel.y * nose.y)
    local filterTbl  = { veh }
    if IsValid(veh.Trailer) then filterTbl[2] = veh.Trailer end
    local frontStart = veh.IsTBMGTruckCab and 164 or 106
    local scan       = math.Clamp(300 + selfFwd * 0.9, 320, 620)

    local tr = util.TraceHull({
        start  = pos + Vector(0, 0, 38) + nose * frontStart,
        endpos = pos + Vector(0, 0, 38) + nose * (frontStart + scan),
        mins   = Vector(-34, -34, 0),
        maxs   = Vector( 34,  34, 34),
        filter = filterTbl,
        mask   = MASK_SOLID,
    })

    if tr.Hit and IsValid(tr.Entity) and IsTrafficObstacleEnt(tr.Entity) and not (cap and cap < 20) then
        local gap      = tr.Fraction * scan
        local otherVel = tr.Entity:GetVelocity()
        local otherFwd = math.max(0, otherVel.x * nose.x + otherVel.y * nose.y)
        local minGap   = 58
        local stdGap   = minGap + otherFwd * 0.6
        local desired  = math.Clamp(otherFwd + (gap - stdGap) * 0.9, 0, cruiseMax)
        if desired < cruiseMax then
            cap   = cap and math.min(cap, desired) or desired
            brake = desired < (selfFwd - 35)
            close = (gap <= minGap + 10) and otherFwd < 25
        end
    end

    veh.TBMG_FollowCache = { t = now + 0.08, cap = cap, brake = brake, close = close }
    return cap, brake, close
end

--- Updates networked Turn Signals (0=off, 1=left, 2=right, 3=hazards), Brake Lights, & Reverse Lights!
function TBMG_TRAFFIC.UpdateVehicleSignals(veh, desiredSteer, isBraking, isReversing, forcedSignal)
    local now = CurTime()
    local sig = 0
    if forcedSignal and forcedSignal > 0 then
        sig = forcedSignal
    elseif now < (veh.MergeBackSignalUntil or 0) then
        sig = 1 -- Left blinker while merging back into traffic after siren passes!
    elseif not isReversing then
        local up = veh.UpcomingTurnDir or 0
        if desiredSteer > 0.24 or up == 1 then
            sig = 1 -- Left turn signal
        elseif desiredSteer < -0.24 or up == 2 then
            sig = 2 -- Right turn signal
        end
    end

    -- Smooth signal hold so blinkers don't flicker for 0.1s on tiny corrections
    if sig ~= 0 and sig ~= 3 then
        veh.LastActiveSig = sig
        veh.SigHoldUntil  = now + 0.85
    elseif sig == 0 and now < (veh.SigHoldUntil or 0) then
        sig = veh.LastActiveSig or 0
    end

    veh:SetNWInt("TBMG_TurnSignal", sig)
    veh:SetNWBool("TBMG_Braking", isBraking == true)
    veh:SetNWBool("TBMG_Reversing", isReversing == true)
end

-- ============================================================================
-- 2. REAL 4-WHEEL JEEP SUSPENSION & CURB-CLIMBING PHYSICS (`models/buggy.mdl`)
--    NOTE: `models/buggy.mdl` nose is `+Y` (`-ent:GetRight()`), right is `+X` (`ent:GetForward()`)!
-- ============================================================================

local WHEEL_LOCAL_OFFSETS = {
    Vector(-34,  66, 26), -- Front-Left
    Vector( 34,  66, 26), -- Front-Right
    Vector(-34, -66, 26), -- Rear-Left
    Vector( 34, -66, 26), -- Rear-Right
}

-- Steering / grip limits per vehicle class: wheelbase (units), full-lock angle (deg), max sideways accel (units/s^2).
-- AI cars steer like a real car: turn rate = speed * tan(lock) / wheelbase, so they can't spin on the spot and
-- sweep wide at speed; heavy trucks turn wider and corner slower than cars.
-- L = wheelbase, maxDeg = full-lock angle, latA = max sideways accel before the tyres slide,
-- accel/brake = player acceleration & braking (units/s^2), rev = reverse top speed, grip = sideways tyre grip.
local DYN_BY_CLASS = {
    ent_tbmg_firetruck    = { L = 150, maxDeg = 36, latA = 230, accel = 330, brake = 600, rev = 190, grip = 6.6 },
    ent_tbmg_ambulance    = { L = 140, maxDeg = 38, latA = 250, accel = 420, brake = 700, rev = 220, grip = 7.2 },
    ent_tbmg_coroner_van  = { L = 134, maxDeg = 40, latA = 270, accel = 440, brake = 720, rev = 230, grip = 7.4 },
    ent_tbmg_detective_car = { L = 118, maxDeg = 40, latA = 300, accel = 540, brake = 760, rev = 240, grip = 7.8 },
    ent_tbmg_van          = { L = 134, maxDeg = 40, latA = 270, accel = 450, brake = 720, rev = 230, grip = 7.4 },
    ent_mcpd_swat_van     = { L = 138, maxDeg = 38, latA = 260, accel = 410, brake = 700, rev = 220, grip = 7.2 },
    ent_mcpd_apc          = { L = 144, maxDeg = 36, latA = 240, accel = 360, brake = 640, rev = 200, grip = 6.8 },
    ent_mcpd_cruiser      = { L = 128, maxDeg = 42, latA = 360, accel = 560, brake = 820, rev = 270, grip = 8.4 },
    ent_mcpd_suspect_car  = { L = 128, maxDeg = 42, latA = 340, accel = 580, brake = 820, rev = 270, grip = 8.2 },
    ent_tbmg_taxi         = { L = 128, maxDeg = 42, latA = 320, accel = 520, brake = 800, rev = 260, grip = 8.4 },
    ent_tbmg_civilian_car = { L = 128, maxDeg = 42, latA = 300, accel = 540, brake = 800, rev = 270, grip = 8.2 },
    -- kinematic semis (driven by their own Think): long wheelbase, limited lock
    ent_mcpd_semi         = { L = 165, maxDeg = 33, latA = 210 },
    ent_tbmg_truck_driver = { L = 170, maxDeg = 32, latA = 200 },
}
local DYN_DEFAULT = { L = 132, maxDeg = 40, latA = 300, accel = 520, brake = 800, rev = 250, grip = 8.0 }

local GetDyn
function GetDyn(ent)
    local d = ent.TBMG_Dyn or DYN_BY_CLASS[ent:GetClass()] or DYN_DEFAULT
    -- low-slung supercar variants of the cruiser grip and pull harder
    local vs = ent.VariantStats
    if vs and (vs.maxSpeed or 0) >= 800 then
        return { L = d.L, maxDeg = d.maxDeg, latA = d.latA * 1.25, accel = (d.accel or 520) * 1.2, brake = d.brake, rev = d.rev, grip = (d.grip or 8) + 0.6 }
    end
    return d
end

TBMG_TRAFFIC.GetDyn = GetDyn          -- the road follower steers by the same numbers

--- May this vehicle, driven by a player, do highway speed where it is? Looks a few times a second.
function TBMG_TRAFFIC.PlayerHighway(veh)
    local now = CurTime()
    veh.TBMG_Highway = nil                       -- that mark is the AI's
    if now >= (veh.TBMG_HighwayLook or 0) then
        veh.TBMG_HighwayLook = now + 0.25
        veh.PlayerOnHighway = TBMG_ROADS ~= nil and TBMG_ROADS.OnHighway ~= nil and TBMG_ROADS.OnHighway(veh:GetPos())
    end
    return veh.PlayerOnHighway == true
end

--- Steering at highway speed: the wheel's full travel is just what the tyres can take, so a tap of
--- A or D does not fling you off the road, and the wide bends can still be driven flat out.
function TBMG_TRAFFIC.HighwaySteering(ent, speed, latMul, lockMul)
    local v = math.abs(speed)
    if v <= 700 then return latMul, lockMul end
    local dyn = GetDyn(ent)
    local full = math.deg(math.atan(dyn.latA * 3.5 * dyn.L / (v * v))) / dyn.maxDeg
    return 3.5, math.min(lockMul, full)
end

--- Turn rate (deg/s, + = left) of a real car: speed * tan(steer angle) / wheelbase, limited by tyre grip.
--- Shared by the physics cars (AI & player) and the kinematic semis.
function TBMG_TRAFFIC.GetYawRate(ent, fwdSpeed, steer, latMul, lockMul)
    local dyn  = GetDyn(ent)
    local rate = fwdSpeed * math.tan(math.rad(dyn.maxDeg * (lockMul or 1)) * steer) / dyn.L
    local rMax = dyn.latA * (latMul or 1) / math.max(math.abs(fwdSpeed), 60)
    return math.deg(math.Clamp(rate, -rMax, rMax))
end

local SUSPENSION_REST_LEN = 34.0 -- Target clearance from wheel mount (z=26) to ground -> glides over 16-22u curbs!
local SUSPENSION_MAX_LEN  = 52.0

function TBMG_TRAFFIC.GetJeepAxes(ent)
    -- `models/buggy.mdl` faces +Y (`-ent:GetRight()`), right side is +X (`ent:GetForward()`)!
    local nose = -ent:GetRight()
    nose.z = 0
    if nose:LengthSqr() > 0.01 then nose:Normalize() else nose = Vector(0, 1, 0) end

    local carRight = ent:GetForward()
    carRight.z = 0
    if carRight:LengthSqr() > 0.01 then carRight:Normalize() else carRight = Vector(1, 0, 0) end

    return nose, carRight
end

-- Four spring wheels. Returns how many touch the ground and which way the ground faces.
local function ApplyWheelSprings(ent, phys, dt)
    local up = ent:GetUp()
    local mass = phys:GetMass()
    local springK = mass * 22.0
    local damperC = mass * 3.8
    local filterTbl = { ent }
    local hits, count, normalSum = {}, 0, Vector(0, 0, 0)

    for i = 1, 4 do
        local wStart = ent:LocalToWorld(WHEEL_LOCAL_OFFSETS[i])
        local wTr = util.TraceLine({
            start  = wStart,
            endpos = wStart - up * SUSPENSION_MAX_LEN,
            filter = filterTbl,
            mask   = MASK_SOLID_BRUSHONLY,
        })
        if wTr.Hit and not wTr.StartSolid then
            count = count + 1
            hits[i] = wTr.HitPos
            normalSum = normalSum + wTr.HitNormal
            local compression = SUSPENSION_REST_LEN - wTr.Fraction * SUSPENSION_MAX_LEN
            if compression > -6 then
                local vertSpd = phys:GetVelocityAtPoint(wStart):Dot(up)
                local springForce = math.max(0, compression * springK - vertSpd * damperC)
                phys:ApplyForceOffset(up * (springForce * dt), wStart)
            end
        end
    end

    -- With all four down, the slope is the plane through the contact points
    local n = normalSum
    if count == 4 then
        n = ((hits[2] + hits[4]) - (hits[1] + hits[3])):Cross((hits[1] + hits[2]) - (hits[3] + hits[4]))
    end
    n:Normalize()
    if n.z < 0.75 then n = Vector(0, 0, 1) end -- nothing under us, or too steep to be road
    return count, n
end

function TBMG_TRAFFIC.ApplyJeepSuspensionPhysics(ent, phys, dt, desiredSteer, desiredSpeed, isReversing)
    -- Use the time that really passed: Think only runs on server ticks, so it is rarely what was asked for
    local now = CurTime()
    if ent.LastPhysAt and now - ent.LastPhysAt < 0.2 then
        dt = math.Clamp(now - ent.LastPhysAt, 0.005, 0.066)
    end
    ent.LastPhysAt = now

    if (ent.TBMG_ThrownUntil or 0) > CurTime() then     -- flying from a blast: don't steer or brake it
        local nose = TBMG_TRAFFIC.GetJeepAxes(ent)
        return phys:GetVelocity():Dot(nose)
    end

    local ang = ent:GetAngles()
    -- Self-right smoothly ONLY if genuinely flipped onto roof/side
    if math.abs(ang.p) > 58 or math.abs(ang.r) > 58 then
        ent:SetAngles(Angle(0, ang.y, 0))
        phys:SetAngleVelocity(Vector(0, 0, 0))
        ang = ent:GetAngles()
    end

    local nose, carRight = TBMG_TRAFFIC.GetJeepAxes(ent)
    local up = ent:GetUp()
    local vel = phys:GetVelocity()
    local mass = phys:GetMass()

    -- 1. Spring wheels, then drive along the slope under them rather than flat
    local filterTbl = { ent }
    local wheelsOnGround, groundUp = ApplyWheelSprings(ent, phys, dt)
    nose = nose - groundUp * nose:Dot(groundUp)
    nose:Normalize()
    carRight = carRight - groundUp * carRight:Dot(groundUp)
    carRight:Normalize()

    -- 2. Curb-Climb Front Suspension Assist (glides effortlessly over 8u-22u city curbs & sidewalks!)
    local fwdSpeed  = vel:Dot(nose)
    local sideSpeed = vel:Dot(carRight)
    local absSpeed  = math.abs(fwdSpeed)

    if wheelsOnGround >= 1 and (not isReversing) and desiredSpeed > 60 then
        local frontLowStart  = ent:LocalToWorld(Vector(0, 96, 11))
        local frontHighStart = ent:LocalToWorld(Vector(0, 96, 30))
        local lowTr = util.TraceLine({
            start  = frontLowStart,
            endpos = frontLowStart + nose * 52,
            filter = filterTbl,
            mask   = MASK_SOLID_BRUSHONLY,
        })
        if lowTr.Hit and not lowTr.StartSolid then
            local highTr = util.TraceLine({
                start  = frontHighStart,
                endpos = frontHighStart + nose * 64,
                filter = filterTbl,
                mask   = MASK_SOLID_BRUSHONLY,
            })
            if not highTr.Hit then
                -- It's a curb or low step! Smoothly lift the front suspension right over it!
                local frontMount = ent:LocalToWorld(Vector(0, 74, 24))
                phys:ApplyForceOffset(Vector(0, 0, mass * 340 * dt), frontMount)
                phys:ApplyForceCenter(Vector(0, 0, mass * 165 * dt))
            end
        end
    end

    -- Smooth steering wheel interpolation (silky realistic rate — zero twitchy zig-zagging!)
    local steerLerpRate = (ent.IsCivilianTraffic) and 4.6 or 6.2
    local curSteer  = ent.SmoothSteer or 0
    local nextSteer = Lerp(math.min(1, dt * steerLerpRate), curSteer, math.Clamp(desiredSteer, -1, 1))
    if not IsValid(ent.PlayerDriver) then
        -- a steering wheel can only be turned so fast, and more slowly the faster you drive
        local slew = Lerp(math.Clamp(absSpeed / 420, 0, 1), 3.4, 1.7) * dt
        nextSteer = curSteer + math.Clamp(nextSteer - curSteer, -slew, slew)
    end
    ent.SmoothSteer = nextSteer
    if TBMG_SYNC then TBMG_SYNC.SetSteer(ent, ent.SmoothSteer) end

    -- Engine pitch modulation
    if ent.EnginePatch then
        local targetPitch = math.Clamp(86 + (absSpeed / 680) * 58, 86, 146)
        ent.CurEnginePitch = Lerp(math.min(1, dt * 5), ent.CurEnginePitch or 92, targetPitch)
        ent.EnginePatch:ChangePitch(math.Round(ent.CurEnginePitch), 0.08)
    end

    if wheelsOnGround == 0 then
        -- Gentle airborne level stabilization
        phys:SetAngleVelocity(Vector(-ang.r * 1.2, -ang.p * 1.2, phys:GetAngleVelocity().z * 0.92))
        return fwdSpeed
    end

    -- 3. Smooth Longitudinal Acceleration / Braking + Realistic Lateral Tire Grip
    local isPlayerDriven = IsValid(ent.PlayerDriver)
    local accelRate
    local dyn = GetDyn(ent)
    if isPlayerDriven then
        if ent.PlayerHandbrake then
            -- straight handbrake = hard stop; handbrake + steering at speed = a slide that keeps most of its momentum
            accelRate = dyn.brake * ((math.abs(ent.SmoothSteer) > 0.3 and absSpeed > 200) and 0.28 or 0.7)
        elseif ent.PlayerBraking then
            accelRate = dyn.brake
        elseif ent.PlayerCoasting then
            accelRate = 135 -- Smooth realistic rolling coast when throttle is released!
        else
            -- engine pulls hard from a standstill and tapers off towards top speed
            local topRef = math.max(ent.PlayerTopSpeed or 600, 200)
            accelRate = dyn.accel * (ent.PlayerBoosting and 1.3 or 1.0) * Lerp(math.Clamp(absSpeed / topRef, 0, 1), 1.0, 0.45)
        end
    elseif ent.IsCivilianTraffic then
        accelRate = (math.abs(desiredSpeed) < absSpeed) and 420 or 370
    else
        accelRate = (math.abs(desiredSpeed) < absSpeed) and 500 or 490
    end
    if isPlayerDriven and ent.PlayerOnHighway and not ent.PlayerHandbrake and not ent.PlayerCoasting then
        accelRate = ent.PlayerBraking and 900 or 520 * Lerp(math.Clamp(absSpeed / 2200, 0, 1), 1.0, 0.65)
    end
    -- on the highway (sv_tbmg_roads.lua) they need to get up to 200 km/h and back down again
    if ent.TBMG_Highway and not isPlayerDriven then
        accelRate = (math.abs(desiredSpeed) < absSpeed) and 900 or 750
    end
    local speedDiff = desiredSpeed - fwdSpeed
    if not isPlayerDriven then
        if speedDiff < 0 then
            -- brake progressively: gentle for small corrections, hard only when the speed gap is big
            accelRate = Lerp(math.Clamp(-speedDiff / 210, 0, 1), 230, accelRate)
        else
            -- the engine pulls less hard the faster it already goes
            if not ent.TBMG_Highway then accelRate = accelRate * Lerp(math.Clamp(absSpeed / 520, 0, 1), 1.0, 0.5) end
        end
    end
    local clampedDelta = math.Clamp(speedDiff, -accelRate * dt, accelRate * dt)
    local newFwd = fwdSpeed + clampedDelta

    local lateralGrip
    if isPlayerDriven then
        lateralGrip = ent.PlayerHandbrake and 2.2 or ((absSpeed > 440 and math.abs(ent.SmoothSteer) > 0.65) and (dyn.grip * 0.57) or dyn.grip)
    else
        lateralGrip = (absSpeed > 420 and math.abs(ent.SmoothSteer) > 0.65) and 3.8 or 7.4
    end
    local newSide = sideSpeed * math.max(0, 1 - lateralGrip * dt)

    if now >= (ent.NextSkidSound or 0) and ((math.abs(sideSpeed) > 140 and absSpeed > 260) or (speedDiff < -240 and absSpeed > 320)) then
        ent.NextSkidSound = now + 1.35
        ent:EmitSound("vehicles/v8/skid_normalfriction.wav", 80, math.random(92, 108), 0.50, CHAN_AUTO)
    end

    local targetVel = nose * newFwd + carRight * newSide + groundUp * vel:Dot(groundUp)
    phys:ApplyForceCenter((targetVel - vel) * mass)

    -- 4. Speed-Coupled Ackermann Steering + Suspension Leveling
    --    When parked (absSpeed < 12), player cars NEVER spin in place!
    local yawVel
    if isPlayerDriven then
        -- full lock when crawling, less at speed so a tap of A/D doesn't throw the car about
        local lockMul = Lerp(math.Clamp((absSpeed - 150) / 500, 0, 1), 1.0, 0.6)
        if ent.PlayerHandbrake and absSpeed > 120 then
            -- handbrake turn: the tail lets go and the car rotates much more than the tyres could normally allow
            yawVel = TBMG_TRAFFIC.GetYawRate(ent, fwdSpeed, ent.SmoothSteer, 2.1, 1.0)
        else
            local latMul = 1.6
            if ent.PlayerOnHighway then latMul, lockMul = TBMG_TRAFFIC.HighwaySteering(ent, fwdSpeed, latMul, lockMul) end
            yawVel = TBMG_TRAFFIC.GetYawRate(ent, fwdSpeed, ent.SmoothSteer, latMul, lockMul)
        end
    else
        yawVel = TBMG_TRAFFIC.GetYawRate(ent, fwdSpeed, ent.SmoothSteer, 1, 1)
    end

    -- Sit at the slope of the road, dipping a little when braking and leaning out of corners
    ent.LeanAccel = Lerp(math.min(1, dt * 5), ent.LeanAccel or 0, math.Clamp(-(clampedDelta / dt) * 0.0000524, -0.042, 0.042))
    ent.LeanTurn  = Lerp(math.min(1, dt * 5), ent.LeanTurn or 0, math.Clamp(yawVel * 0.01745 * fwdSpeed * 0.000148, -0.056, 0.056))
    local wantUp = groundUp + nose * ent.LeanAccel + carRight * ent.LeanTurn
    wantUp:Normalize()

    local axis = up:Cross(wantUp)
    local off  = axis:Length()
    local level = Vector(0, 0, 0)
    if off > 0.0005 then
        level = phys:WorldToLocalVector(axis * (math.deg(math.asin(math.min(off, 1))) * 4.5 / off))
    end

    local curAngVel = phys:GetAngleVelocity()
    phys:SetAngleVelocity(Vector(Lerp(0.45, curAngVel.x, level.x), Lerp(0.45, curAngVel.y, level.y), yawVel))

    return fwdSpeed
end

-- Parked vehicles sit on their springs too. Without this they drop onto their
-- bodywork and the wheels sink into the road.
local SPRUNG = {
    ent_mcpd_cruiser = true, ent_mcpd_suspect_car = true, ent_mcpd_swat_van = true,
    ent_tbmg_ambulance = true, ent_tbmg_civilian_car = true, ent_tbmg_coroner_van = true, ent_tbmg_detective_car = true,
    ent_tbmg_firetruck = true, ent_tbmg_van = true, ent_tbmg_taxi = true,
    ent_tbmg_dot_truck = true,
}
local sprungEnts = {}

for class in pairs(SPRUNG) do
    for _, ent in ipairs(ents.FindByClass(class)) do sprungEnts[ent] = true end
end
hook.Add("OnEntityCreated", "TBMG_ParkedSprings_Track", function(ent)
    if IsValid(ent) and SPRUNG[ent:GetClass()] then sprungEnts[ent] = true end
end)
hook.Add("OnPhysgunPickup", "TBMG_ParkedSprings_Held", function(ply, ent)
    if sprungEnts[ent] then ent.HeldByGun = ply end
end)
hook.Add("PhysgunDrop", "TBMG_ParkedSprings_Dropped", function(ply, ent)
    if not sprungEnts[ent] then return end
    ent.HeldByGun = nil
    local phys = ent:GetPhysicsObject()
    if IsValid(phys) then phys:Wake() end
end)

-- The parking brake: nobody is driving, so it stays where it stopped and does not turn.
-- A hard shove still slides it; it then holds wherever it ends up.
local function HoldParked(ent, phys, dt)
    local vel  = phys:GetVelocity()
    local flat = Vector(vel.x, vel.y, 0)
    local speed = flat:Length()
    local want = Vector(0, 0, 0)
    if speed < 90 then
        -- lean back to the exact spot, so it can't creep away down a slope
        local pos = ent:GetPos()
        local back = ent.ParkAnchor and Vector(ent.ParkAnchor.x - pos.x, ent.ParkAnchor.y - pos.y, 0)
        if not back or back:Length() > 24 then ent.ParkAnchor, back = pos, Vector(0, 0, 0) end
        want = back * 3
    else
        ent.ParkAnchor = nil
        want = flat * (math.max(0, speed - 500 * dt) / speed)
    end
    phys:ApplyForceCenter((want - flat) * phys:GetMass())

    -- stop it spinning on the spot (the tyres have to take the turn out, they don't get it for free)
    local turn = phys:GetAngleVelocity()
    local yaw = turn.z
    if math.abs(yaw) < 120 then yaw = 0 else yaw = yaw - (yaw > 0 and 1 or -1) * 540 * dt end
    phys:SetAngleVelocity(Vector(turn.x, turn.y, yaw))
    return speed < 90 and yaw == 0
end

hook.Add("Tick", "TBMG_ParkedSprings", function()
    if TBMG_BG and not TBMG_BG.On("parked") then return end
    local now = CurTime()
    local dt  = engine.TickInterval()
    for ent in pairs(sprungEnts) do
        if not IsValid(ent) then
            sprungEnts[ent] = nil
        elseif now - (ent.LastPhysAt or 0) > 0.1          -- nobody is driving it
            and not IsValid(ent.HeldByGun) and (ent.TBMG_ThrownUntil or 0) < now then
            local phys = ent:GetPhysicsObject()
            if IsValid(phys) and phys:IsMotionEnabled() and not phys:IsAsleep() and ent:GetUp().z > 0.6 then
                local before = phys:GetVelocity()
                local wheels = ApplyWheelSprings(ent, phys, dt)
                -- two wheels on a kerb, or resting on something: the brake is on all the same
                if wheels >= 2 or math.abs(before.z) < 8 then
                    local held = HoldParked(ent, phys, dt)
                    -- once it has settled, let the engine put it to sleep so it costs nothing
                    local turn = phys:GetAngleVelocity()
                    local still = held and math.abs(before.z) < 3 and turn:LengthSqr() < 9
                    ent.SettledTicks = still and (ent.SettledTicks or 0) + 1 or 0
                    if ent.SettledTicks > 60 then
                        ent.SettledTicks = 0
                        phys:Sleep()
                    end
                end
            end
        else
            ent.ParkAnchor = nil                          -- driven or carried: park afresh next time
        end
    end
end)

-- ============================================================================
-- 3. ROAD SPAWN FINDER & GLOBAL TRAFFIC MANAGER
--    Modes (`tbmg_traffic_mode`):
--      "off"       -> Disabled (default)
--      "both"      -> Police & Civilians
--      "civilians" -> Civilians Only
--      "police"    -> Police Only
-- ============================================================================

local TrafficVehicles = {} -- [ent] = true

function TBMG_TRAFFIC.FindTrafficSpawnTransform(preferRoad)
    local players = player.GetAll()
    if #players == 0 then return nil, 0 end
    local anchorPly = players[math.random(1, #players)]
    if not IsValid(anchorPly) then return nil, 0 end
    local anchor = anchorPly:GetPos()

    -- With recorded road paths, traffic only appears on them, facing the way the road goes
    if TBMG_ROADS and TBMG_ROADS.HasRoads() then
        for _ = 1, 16 do
            local spot, yaw = TBMG_ROADS.RandomSpot(anchor, 700, 3200)
            if not spot then break end
            local free = not util.TraceHull({ start = spot + Vector(0, 0, 30), endpos = spot + Vector(0, 0, 80),
                mins = Vector(-60, -60, 0), maxs = Vector(60, 60, 16), mask = MASK_SOLID }).Hit
            for _, p in ipairs(players) do
                if IsValid(p) and p:GetPos():DistToSqr(spot) < (620 * 620) then free = false end
            end
            for veh in pairs(TrafficVehicles) do
                if IsValid(veh) and veh:GetPos():DistToSqr(spot) < (460 * 460) then free = false end
            end
            if free then return spot + Vector(0, 0, 24), yaw end
        end
        return nil, 0
    end

    local hasRoads = TBMG_TRAFFIC.EnsureMapRoadAnalysis(false)
    local bestPos, bestYaw = nil, 0

    for attempt = 1, 24 do
        local a = math.Rand(0, math.pi * 2)
        local r = math.Rand(780, 2400)
        local cand = anchor + Vector(math.cos(a) * r, math.sin(a) * r, 48)
        local valid, isRoad, hitPos = TBMG_TRAFFIC.ProbeRoadSurface(cand)
        if valid and hitPos then
            local accept = (not hasRoads) or (not preferRoad) or isRoad or (attempt > 16)
            if accept then
                -- Ensure clear vehicle hull and not right next to another car or player
                local hullTr = util.TraceHull({
                    start  = hitPos + Vector(0, 0, 24),
                    endpos = hitPos + Vector(0, 0, 88),
                    mins   = Vector(-64, -64, 0),
                    maxs   = Vector( 64,  64, 16),
                    mask   = MASK_SOLID,
                })
                if not hullTr.Hit and not hullTr.StartSolid then
                    local crowded = false
                    for _, p in ipairs(players) do
                        if IsValid(p) and p:GetPos():DistToSqr(hitPos) < (620 * 620) then
                            crowded = true
                            break
                        end
                    end
                    if not crowded then
                        for veh, _ in pairs(TrafficVehicles) do
                            if IsValid(veh) and veh:GetPos():DistToSqr(hitPos) < (460 * 460) then
                                crowded = true
                                break
                            end
                        end
                    end
                    if not crowded then
                        -- Pick the direction along the longest open road stretch!
                        local bestDirYaw, bestDirScore = math.Rand(0, 360), -1
                        for dIdx = 0, 7 do
                            local dy = dIdx * 45
                            local dv = Angle(0, dy, 0):Forward()
                            local clr = TraceClearance(hitPos + Vector(0, 0, 42), dv, 420, {})
                            local sc = clr
                            if hasRoads then
                                local _, rAhead = TBMG_TRAFFIC.ProbeRoadSurface(hitPos + dv * 220)
                                if rAhead then sc = sc + 1.5 end
                            end
                            if sc > bestDirScore then
                                bestDirScore = sc
                                bestDirYaw = dy
                            end
                        end
                        bestPos = hitPos + Vector(0, 0, 24)
                        bestYaw = bestDirYaw
                        break
                    end
                end
            end
        end
    end

    return bestPos, bestYaw
end

function TBMG_TRAFFIC.OnOptimizedMap()
    return game.GetMap() == "tbmg_main_city_optimized"
end

function TBMG_TRAFFIC.SpawnCivilianCar(pos, yaw, spawnerPly, isGlobalTraffic, variant)
    local car = ents.Create("ent_tbmg_civilian_car")
    if not IsValid(car) then return NULL end
    car:SetPos(pos + Vector(0, 0, 22))
    -- `models/buggy.mdl` nose points at +Y -> yaw - 90 aligns nose with `yaw`!
    car:SetAngles(Angle(0, (yaw or 0) - 90, 0))
    car.IsGlobalTraffic = isGlobalTraffic and true or false
    car.InitialVariant = variant
    car:Spawn()
    car:Activate()
    if IsValid(spawnerPly) then
        undo.Create("Civilian Car")
            undo.AddEntity(car)
            undo.SetPlayer(spawnerPly)
        undo.Finish()
    end
    if isGlobalTraffic then
        TrafficVehicles[car] = true
        car.TBMG_Reckless = math.random() < 0.15          -- a few drive too fast and chance the lights
    end
    return car
end

--- A cab that wanders the streets until someone flags it down
function TBMG_TRAFFIC.SpawnTaxi(pos, yaw)
    local cab = ents.Create("ent_tbmg_taxi")
    if not IsValid(cab) then return NULL end
    cab:SetPos(pos + Vector(0, 0, 22))
    cab:SetAngles(Angle(0, (yaw or 0) - 90, 0))
    cab.IsGlobalTraffic = true
    cab:Spawn()
    cab:Activate()
    TrafficVehicles[cab] = true
    return cab
end

--- Spawns an articulated TBMG Truck Driver semi (Aggressive bullbar plower OR Peaceful law-abiding trucker!).
function TBMG_TRAFFIC.SpawnTruckDriver(pos, yaw, spawnerPly, isGlobalTraffic, isPeaceful, isTanker)
    if not pos then return NULL end
    local groundTr = util.TraceLine({
        start  = pos + Vector(0, 0, 80),
        endpos = pos - Vector(0, 0, 260),
        mask   = MASK_SOLID_BRUSHONLY,
    })
    local base = groundTr.Hit and groundTr.HitPos or pos

    local function ClearScore(testYaw)
        local fwd = Angle(0, testYaw, 0):Forward()
        local origin = base + Vector(0, 0, 60)
        local back = util.TraceHull({
            start = origin, endpos = origin - fwd * 470,
            mins = Vector(-40, -40, -20), maxs = Vector(40, 40, 50),
            mask = MASK_SOLID_BRUSHONLY,
        })
        local front = util.TraceHull({
            start = origin, endpos = origin + fwd * 200,
            mins = Vector(-40, -40, -20), maxs = Vector(40, 40, 50),
            mask = MASK_SOLID_BRUSHONLY,
        })
        if back.StartSolid then return 0 end
        return back.Fraction * 0.7 + front.Fraction * 0.3
    end

    local baseYaw = yaw or 0
    local bestYaw, bestScore = baseYaw, -1
    for _, off in ipairs({ 0, 180, 90, -90, 45, -45, 135, -135 }) do
        local s = ClearScore(baseYaw + off)
        if off == 0 then s = s + 0.15 end
        if s > bestScore then
            bestScore = s
            bestYaw = baseYaw + off
        end
    end
    if bestScore < 0.55 and isGlobalTraffic then return NULL end

    local truck = ents.Create("ent_tbmg_truck_driver")
    if not IsValid(truck) then return NULL end
    truck.InitialPeaceful = isPeaceful == true
    truck.InitialTanker   = isTanker == true
    truck:SetPos(base + Vector(0, 0, 2))
    truck:SetAngles(Angle(0, bestYaw, 0))
    truck.IsGlobalTraffic = isGlobalTraffic and true or false
    truck:Spawn()
    truck:Activate()

    if IsValid(spawnerPly) then
        undo.Create(isPeaceful and "Peaceful Truck Driver" or "Aggressive Truck Driver")
            undo.AddEntity(truck)
            undo.SetPlayer(spawnerPly)
        undo.Finish()
    end
    if isGlobalTraffic then
        TrafficVehicles[truck] = true
    end
    return truck
end

function TBMG_TRAFFIC.SpawnCivilianVan(pos, yaw, spawnerPly, isGlobalTraffic, variant)
    local van = ents.Create("ent_tbmg_van")
    if not IsValid(van) then return NULL end
    van.InitialVariant = variant
    van:SetPos(pos + Vector(0, 0, 24))
    van:SetAngles(Angle(0, (yaw or 0) - 90, 0))
    van.IsGlobalTraffic = isGlobalTraffic and true or false
    van:Spawn()
    van:Activate()
    if IsValid(spawnerPly) then
        undo.Create(TBMG_ARMORED[variant] and TBMG_ARMORED[variant].name or "Civilian Van")
            undo.AddEntity(van)
            undo.SetPlayer(spawnerPly)
        undo.Finish()
    end
    if isGlobalTraffic then
        TrafficVehicles[van] = true
    end
    return van
end

function TBMG_TRAFFIC.SpawnSwatVan(pos, yaw, spawnerPly, target, isMilitary)
    local van = ents.Create("ent_mcpd_swat_van")
    if not IsValid(van) then return NULL end
    van.InitialVariant = "swat_van"
    van:SetPos(pos + Vector(0, 0, 24))
    van:SetAngles(Angle(0, (yaw or 0) - 90, 0))
    van.PatrolMode     = not IsValid(target)
    van.IsMilitaryVan  = isMilitary == true
    van:Spawn()
    van:Activate()
    if IsValid(target) then
        van:SetPursuitTarget(target)
    end
    if IsValid(spawnerPly) then
        undo.Create("MCPD SWAT Van")
            undo.AddEntity(van)
            undo.SetPlayer(spawnerPly)
        undo.Finish()
    end
    return van
end

function TBMG_TRAFFIC.SpawnPoliceVan(pos, yaw, spawnerPly, isGlobalTraffic)
    local van = ents.Create("ent_mcpd_swat_van")
    if not IsValid(van) then return NULL end
    van.InitialVariant  = "police_van"
    van.PatrolMode      = true
    van.IsGlobalTraffic = isGlobalTraffic and true or false
    van:SetPos(pos + Vector(0, 0, 24))
    van:SetAngles(Angle(0, (yaw or 0) - 90, 0))
    van:Spawn()
    van:Activate()
    if IsValid(spawnerPly) then
        undo.Create("MCPD Police Van")
            undo.AddEntity(van)
            undo.SetPlayer(spawnerPly)
        undo.Finish()
        if TBMG_NotifyEvent then TBMG_NotifyEvent(spawnerPly, "[MCPD] MCPD Police Van deployed!") end
    end
    if isGlobalTraffic then
        TrafficVehicles[van] = true
    end
    return van
end

function TBMG_TRAFFIC.SpawnPoliceSemi(pos, yaw, spawnerPly, isGlobalTraffic)
    if not pos then return NULL end
    local groundTr = util.TraceLine({
        start  = pos + Vector(0, 0, 80),
        endpos = pos - Vector(0, 0, 260),
        mask   = MASK_SOLID_BRUSHONLY,
    })
    local base = groundTr.Hit and groundTr.HitPos or pos

    local semi = ents.Create("ent_mcpd_semi")
    if not IsValid(semi) then return NULL end
    semi:SetPos(base + Vector(0, 0, 2))
    semi:SetAngles(Angle(0, yaw or 0, 0))
    semi.IsGlobalTraffic = isGlobalTraffic and true or false
    semi:Spawn()
    semi:Activate()

    if IsValid(spawnerPly) then
        undo.Create("MCPD Police Semi Truck")
            undo.AddEntity(semi)
            undo.SetPlayer(spawnerPly)
        undo.Finish()
        if TBMG_NotifyEvent then TBMG_NotifyEvent(spawnerPly, "[MCPD] MCPD Police Semi Truck deployed!") end
    end
    if isGlobalTraffic then
        TrafficVehicles[semi] = true
    end
    return semi
end

-- ============================================================================
-- 4. UNIVERSAL STEALABLE VEHICLE DRIVING (Civilian Cars, Cop Cars, Vans, SWAT Vans, & Semi!)
--    Press [E] to hijack & drive with W/A/S/D/Space, [LMB] Horn, [RMB] Siren/Flashers,
--    [Scroll] / [E] / [R] Car Radio, Hold [E] to exit!
-- ============================================================================

local VEHICLE_ENGINE_SOUNDS = {
    ent_tbmg_civilian_car  = { snd = "vehicles/v8/v8_idle_loop1.wav",         vol = 0.32, pitch = 96  },
    ent_tbmg_van           = { snd = "vehicles/v8/v8_idle_loop1.wav",         vol = 0.34, pitch = 88  },
    ent_tbmg_ambulance     = { snd = "vehicles/v8/v8_idle_loop1.wav",         vol = 0.36, pitch = 92  },
    ent_tbmg_firetruck     = { snd = "vehicles/v8/v8_idle_loop1.wav",         vol = 0.42, pitch = 78  },
    ent_tbmg_coroner_van   = { snd = "vehicles/v8/v8_idle_loop1.wav",         vol = 0.34, pitch = 88  },
    ent_tbmg_detective_car = { snd = "vehicles/v8/v8_idle_loop1.wav",         vol = 0.34, pitch = 92  },
    ent_mcpd_cruiser       = { snd = "vehicles/apc/apc_cruise_loop3.wav",     vol = 0.40, pitch = 92  },
    ent_mcpd_swat_van      = { snd = "vehicles/apc/apc_cruise_loop3.wav",     vol = 0.44, pitch = 86  },
    ent_mcpd_apc           = { snd = "vehicles/apc/apc_cruise_loop3.wav",     vol = 0.45, pitch = 92  },
    ent_mcpd_semi          = { snd = "vehicles/apc/apc_cruise_loop3.wav",     vol = 0.42, pitch = 92  },
    ent_tbmg_truck_driver  = { snd = "vehicles/apc/apc_cruise_loop3.wav",     vol = 0.42, pitch = 92  },
    ent_mcpd_suspect_car   = { snd = "vehicles/v8/v8_firstgear_rev_loop1.wav", vol = 0.45, pitch = 108 },
}

--- Unified car ignition toggle: every parked/exited car stays OFF (silent + dark lights)
--- and only turns ON when a player gets in!
function TBMG_TRAFFIC.SetVehicleIgnition(veh, on, stopLights)
    if not IsValid(veh) then return end
    local wantOn = (on == true)
    veh:SetNWBool("TBMG_EngineOn", wantOn)

    if veh.SetEngine then
        veh:SetEngine(wantOn)
    else
        if veh.SetEngineActive then veh:SetEngineActive(wantOn) end
        if wantOn then
            if not veh.EnginePatch then
                local cfg = VEHICLE_ENGINE_SOUNDS[veh:GetClass()] or { snd = "vehicles/v8/v8_idle_loop1.wav", vol = 0.34, pitch = 92 }
                veh.EnginePatch = CreateSound(veh, cfg.snd)
                if veh.EnginePatch then
                    veh.EnginePatch:PlayEx(cfg.vol, cfg.pitch)
                end
            end
        else
            if veh.EnginePatch then
                veh.EnginePatch:Stop()
                veh.EnginePatch = nil
            end
        end
    end

    if wantOn then
        veh:EmitSound("doors/latchunlocked1.wav", 68, 125, 0.45, CHAN_AUTO)
    else
        veh:SetNWBool("TBMG_Braking", false)
        veh:SetNWBool("TBMG_Reversing", false)
        if stopLights then
            if veh.SetSirenState then
                veh:SetSirenState(false)
            elseif veh.StopSiren then
                veh:StopSiren()
            end
            if veh.StopFlashers then veh:StopFlashers() end
            veh:SetNWInt("TBMG_TurnSignal", 0)
        end
    end
end

--- Semis are moved by script, so a player would otherwise drive them through walls
function TBMG_TRAFFIC.SemiHitsWall(veh, pos, nextPos, fwd, speed, dt)
    local from, to
    if speed > 0 then
        from, to = pos + Vector(0, 0, 64), nextPos + fwd * 162 + Vector(0, 0, 64)
    elseif IsValid(veh.Trailer) then
        from = veh.Trailer:LocalToWorld(Vector(-120, 0, 72))
        to   = veh.Trailer:LocalToWorld(Vector(-196 + speed * dt, 0, 72))
    else
        from, to = pos + Vector(0, 0, 64), nextPos - fwd * 125 + Vector(0, 0, 64)
    end
    local tr = util.TraceHull({
        start  = from,
        endpos = to,
        mins   = Vector(-38, -38, -16),
        maxs   = Vector(38, 38, 24),
        filter = { veh, veh.Trailer },
        mask   = MASK_SOLID_BRUSHONLY,
    })
    return tr.Hit and not tr.StartSolid and tr.HitNormal.z < 0.7
end

function TBMG_TRAFFIC.EnterStolenVehicle(veh, ply, seatLocalPos, seatLocalAng, hintMsg)
    if not IsValid(veh) or not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return false end
    if IsValid(veh.PlayerDriver) or ply:InVehicle() then return false end
    local now = CurTime()
    if now < (ply.TBMG_NextVehEnter or 0) then return false end
    ply.TBMG_NextVehEnter = now + 0.6

    if IsValid(veh.PlayerSeat) then
        veh.PlayerSeat:Remove()
        veh.PlayerSeat = nil
    end

    local seat = ents.Create("prop_vehicle_prisoner_pod")
    if not IsValid(seat) then return false end
    seat:SetModel("models/nova/airboat_seat.mdl")
    seat:SetKeyValue("vehiclescript", "scripts/vehicles/prisoner_pod.txt")
    seat:SetPos(veh:LocalToWorld(seatLocalPos or Vector(-15, -10, 20)))
    seat:SetAngles(veh:LocalToWorldAngles(seatLocalAng or Angle(0, 0, 0)))
    seat:Spawn()
    seat:Activate()
    seat:SetNoDraw(true)
    seat:DrawShadow(false)
    seat:SetSolid(SOLID_NONE)
    seat:SetCollisionGroup(COLLISION_GROUP_IN_VEHICLE)
    seat:SetParent(veh)
    seat.DoNotDuplicate     = true
    seat.TBMG_ParentVehicle = veh
    seat:SetNWBool("TBMG_IsTBMGSeat", true)
    seat:SetNWEntity("TBMG_ParentVehicle", veh)

    veh.PlayerSeat   = seat
    veh.PlayerDriver = ply
    veh:SetNWBool("TBMG_PlayerDriven", true)
    TBMG_TRAFFIC.SetVehicleIgnition(veh, true, false)

    -- Unfreeze/switch to slick tire material if vehicle was parked!
    local phys = veh:GetPhysicsObject()
    if IsValid(phys) then
        phys:SetMaterial("gmod_ice")
        phys:Wake()
    end

    ply:EnterVehicle(seat)
    if hintMsg and TBMG_SendGuide then
        TBMG_SendGuide(ply, hintMsg)
    end
    return true
end

function TBMG_TRAFFIC.DriveStolenJeep(veh, phys, dt, maxFwdSpd)
    local ply = veh.PlayerDriver
    if not IsValid(ply) or not ply:Alive() or not ply:InVehicle() then
        veh.PlayerDriver = NULL
        veh:SetNWBool("TBMG_PlayerDriven", false)
        return false
    end

    local nose = TBMG_TRAFFIC.GetJeepAxes(veh)
    local vel  = phys:GetVelocity()
    local fwdSpd = vel.x * nose.x + vel.y * nose.y

    local throttle = 0
    if ply:KeyDown(IN_FORWARD) then throttle = throttle + 1 end
    if ply:KeyDown(IN_BACK)    then throttle = throttle - 1 end

    local steer = 0
    if ply:KeyDown(IN_MOVELEFT)  then steer = steer + 1 end
    if ply:KeyDown(IN_MOVERIGHT) then steer = steer - 1 end

    local handbrake = ply:KeyDown(IN_JUMP)
    local boosting  = ply:KeyDown(IN_SPEED) and (throttle > 0) and (not handbrake)
    local topSpd    = (maxFwdSpd or 680) * (boosting and 1.22 or 1.0)
    veh.PlayerTopSpeed = maxFwdSpd or 680
    local revSpd    = (DYN_BY_CLASS[veh:GetClass()] or DYN_DEFAULT).rev or 250

    if TBMG_TRAFFIC.PlayerHighway(veh) and TBMG_ROADS then          -- 200 km/h on the highway
        topSpd = TBMG_ROADS.HighwaySpeed
        veh.PlayerTopSpeed = topSpd
    end

    local isBraking  = handbrake
    local isReversing = false
    local isCoasting  = false
    local targetSpd   = 0

    if handbrake then
        targetSpd = 0
    elseif throttle > 0 then
        if fwdSpd < -25 then
            -- Pressing W while reversing smoothly brakes to 0 first!
            isBraking = true
            targetSpd = 0
        else
            targetSpd = topSpd
        end
    elseif throttle < 0 then
        if fwdSpd > 28 then
            -- Pressing S while driving forward applies smooth brakes BEFORE shifting to Reverse!
            isBraking = true
            targetSpd = 0
        else
            isReversing = true
            targetSpd   = -revSpd
        end
    else
        -- Smooth rolling coast when neither W nor S is pressed!
        isCoasting = true
        targetSpd  = 0
    end

    veh.PlayerBraking   = isBraking
    veh.PlayerCoasting  = isCoasting
    veh.PlayerBoosting  = boosting
    veh.PlayerHandbrake = handbrake

    local sig = (steer > 0.3) and 1 or ((steer < -0.3) and 2 or 0)
    veh:SetNWInt("TBMG_TurnSignal", sig)
    veh:SetNWBool("TBMG_Braking", isBraking)
    veh:SetNWBool("TBMG_Reversing", isReversing)

    TBMG_TRAFFIC.ApplyJeepSuspensionPhysics(veh, phys, dt, steer, targetSpd, isReversing)
    return true
end

-- ============================================================================
-- 4B. Q -> VEHICLES TAB SPAWNER (ALL TBMG VEHICLE TYPES PARKED & READY TO DRIVE!)
-- ============================================================================

local function MarkVehicleReadyForPlayer(veh, ply, label)
    if not IsValid(veh) then return end
    veh.BailedOut      = true
    veh.Dismounted     = true
    veh.DriverHijacked = true
    if veh.SetDriverPresent then veh:SetDriverPresent(false) end
    TBMG_TRAFFIC.SetVehicleIgnition(veh, false, true)
    local phys = veh:GetPhysicsObject()
    if IsValid(phys) then phys:SetMaterial("metalvehicle") end
    if IsValid(ply) then
        undo.Create(label or "TBMG Vehicle")
            undo.AddEntity(veh)
            if IsValid(veh.Trailer) then undo.AddEntity(veh.Trailer) end
            undo.SetPlayer(ply)
        undo.Finish()
        ply:ChatPrint("[" .. (label or "TBMG Vehicle") .. "] Spawned parked (engine OFF)! Press [E] to start & drive, [Scroll]/[E]/[R] radio, Hold [E] to exit.")
    end
end

hook.Add("PlayerSpawnedVehicle", "TBMG_ConvertSpawnmenuVehicles", function(ply, vehPod)
    if not IsValid(vehPod) then return end
    -- The spawnmenu names the entry it spawned from (VehicleName); custom keyvalues are not reliably readable back
    local vType = vehPod.VehicleName
    if not (isstring(vType) and string.sub(vType, 1, 9) == "tbmg_veh_") then
        local kv = vehPod:GetKeyValues()
        vType = kv and kv.tbmg_vehicle_type
    end
    if not vType or vType == "" then return end

    local pos = vehPod:GetPos()
    local yaw = IsValid(ply) and ply:EyeAngles().y or vehPod:GetAngles().y
    vehPod:Remove()

    local spawnAng = Angle(0, yaw - 90, 0)
    local spawnPos = pos + Vector(0, 0, 22)

    local function SpawnSimple(cls, label, variant)
        local e = ents.Create(cls)
        if not IsValid(e) then return NULL end
        if variant then e.InitialVariant = variant end
        e.PatrolMode = false
        e:SetPos(spawnPos)
        e:SetAngles(spawnAng)
        e:Spawn()
        e:Activate()
        MarkVehicleReadyForPlayer(e, ply, label)
        return e
    end

    if vType == "tbmg_veh_civilian_car" then
        SpawnSimple("ent_tbmg_civilian_car", "Civilian Sedan", "civilian")
    elseif vType == "tbmg_veh_crown_civ" then
        SpawnSimple("ent_tbmg_civilian_car", "Focus Crown Victoria", "crown_civ")
    elseif vType == "tbmg_veh_charger" then
        SpawnSimple("ent_tbmg_civilian_car", "Duke Stallion", "charger_civ")
    elseif vType == "tbmg_veh_f150" then
        SpawnSimple("ent_tbmg_civilian_car", "Focus A-250", "f150")
    elseif vType == "tbmg_veh_rancher" then
        SpawnSimple("ent_tbmg_civilian_car", "TbMg Rancher 1500", "rancher")
    elseif vType == "tbmg_veh_civilian_van" then
        SpawnSimple("ent_tbmg_van", "Civilian Cargo Van")
    elseif TBMG_ARMORED[string.sub(vType, 10)] then            -- tbmg_veh_armored_*
        SpawnSimple("ent_tbmg_van", TBMG_ARMORED[string.sub(vType, 10)].name, string.sub(vType, 10))
    elseif vType == "tbmg_veh_ambulance" then
        SpawnSimple("ent_tbmg_ambulance", "EMS Ambulance")
    elseif vType == "tbmg_veh_firetruck" then
        SpawnSimple("ent_tbmg_firetruck", "Fire Truck (Engine 01)")
    elseif vType == "tbmg_veh_detective_car" then
        SpawnSimple("ent_tbmg_detective_car", "Unmarked Detective Car")
    elseif vType == "tbmg_veh_coroner_van" then
        SpawnSimple("ent_tbmg_coroner_van", "The Coroner (MCPD Van)")
    elseif vType == "tbmg_veh_suspect_car" then
        SpawnSimple("ent_mcpd_suspect_car", "Fugitive Getaway Car")
    elseif vType == "tbmg_veh_mcpd_cruiser" then
        SpawnSimple("ent_mcpd_cruiser", "MCPD Patrol Cruiser", "cruiser")
    elseif vType == "tbmg_veh_mcpd_crown_vic" then
        SpawnSimple("ent_mcpd_cruiser", "MCPD Crown Vic", "crown_vic")
    elseif vType == "tbmg_veh_mcpd_explorer" then
        SpawnSimple("ent_mcpd_cruiser", "MCPD Foot Explorer SUV", "foot_explorer")
    elseif vType == "tbmg_veh_mcpd_interceptor" then
        SpawnSimple("ent_mcpd_cruiser", "MCPD Street Interceptor", "interceptor")
    elseif vType == "tbmg_veh_mcpd_pink_interceptor" then
        SpawnSimple("ent_mcpd_cruiser", "MCPD Pink Interceptor", "pink_interceptor")
    elseif vType == "tbmg_veh_mcpd_parking" then
        SpawnSimple("ent_mcpd_cruiser", "MCPD Parking Enforcement", "parking_enforce")
    elseif vType == "tbmg_veh_mcpd_police_van" then
        SpawnSimple("ent_mcpd_swat_van", "MCPD Police Transport Van", "police_van")
    elseif vType == "tbmg_veh_mcpd_swat_van" then
        SpawnSimple("ent_mcpd_swat_van", "MCPD SWAT BearCat Van", "swat_van")
    elseif vType == "tbmg_veh_mcpd_apc" then
        SpawnSimple("ent_mcpd_apc", "MCPD Armored APC")
    elseif vType == "tbmg_veh_mcpd_semi" then
        local semi = TBMG_TRAFFIC.SpawnPoliceSemi(pos, yaw, nil, false)
        MarkVehicleReadyForPlayer(semi, ply, "MCPD Police Semi Truck")
    elseif vType == "tbmg_veh_taxi" then
        -- not parked like the others: it has a driver, waits a while, then goes looking for fares
        local cab = ents.Create("ent_tbmg_taxi")
        if IsValid(cab) then
            cab:SetPos(spawnPos)
            cab:SetAngles(spawnAng)
            cab:Spawn()
            cab:Activate()
            cab:Wait(30)
            undo.Create("TbMg Taxi")
                undo.AddEntity(cab)
                undo.SetPlayer(ply)
            undo.Finish()
            ply:ChatPrint("[TbMg Taxi] Press [E] at the taxi to get in, then pick where to go.")
        end
    elseif string.StartsWith(vType, "tbmg_veh_dot_") then
        local variant = ({ tbmg_veh_dot_tow = "tow_truck", tbmg_veh_dot_flatbed_ts = "flatbed_ts",
            tbmg_veh_dot_flatbed_mv = "flatbed_mv", tbmg_veh_dot_heavy = "heavy_wrecker" })[vType] or "dot_truck"
        local e = TBMG_DOT and TBMG_DOT.SpawnTruck(variant, pos, yaw, "player") or NULL
        if IsValid(e) then
            undo.Create("DOT Truck")
                undo.AddEntity(e)
                undo.SetPlayer(ply)
            undo.Finish()
            ply:ChatPrint("[DOT] Parked and ready. Press [E] to drive." ..
                (variant == "dot_truck" and "" or " Left click loads the vehicle behind you."))
        end
    elseif vType == "tbmg_veh_tanker" then
        local trk = TBMG_TRAFFIC.SpawnTruckDriver(pos, yaw, nil, false, true, true)
        MarkVehicleReadyForPlayer(trk, ply, "Fuel Tanker Truck")
    elseif vType == "tbmg_veh_truck_driver" then
        local trk = TBMG_TRAFFIC.SpawnTruckDriver(pos, yaw, nil, false, true)
        MarkVehicleReadyForPlayer(trk, ply, "Semi-Truck & Trailer")
    end
end)

hook.Add("PlayerLeaveVehicle", "TBMG_StolenVehExit", function(ply, seat)
    if not IsValid(seat) or not IsValid(seat.TBMG_ParentVehicle) then return end
    local veh = seat.TBMG_ParentVehicle
    veh.PlayerDriver       = NULL
    veh.LastDriverExitTime = CurTime()
    veh:SetNWBool("TBMG_PlayerDriven", false)
    ply.TBMG_NextVehEnter  = CurTime() + 0.6

    -- Place player cleanly outside the driver's door so they never clip inside the body!
    local exitLeft
    if veh.IsTBMGTruckCab then
        exitLeft = veh:GetRight() * -78 -- Left side of +X-nose semi cab
    else
        local _, carRight = TBMG_TRAFFIC.GetJeepAxes(veh)
        exitLeft = -carRight * 76
    end
    local goal = veh:GetPos() + exitLeft + Vector(0, 0, 14)
    local tr = util.TraceHull({
        start  = veh:GetPos() + Vector(0, 0, 42),
        endpos = goal,
        mins   = Vector(-16, -16, 0),
        maxs   = Vector(16, 16, 72),
        filter = { veh, seat, ply, veh.Trailer },
        mask   = MASK_PLAYERSOLID,
    })
    timer.Simple(0, function()
        if IsValid(ply) and ply:Alive() then
            ply:SetPos(tr.Hit and (veh:GetPos() - exitLeft + Vector(0, 0, 14)) or goal)
        end
        if IsValid(seat) then seat:Remove() end
    end)

    if veh.OnPlayerExitVehicle then
        veh:OnPlayerExitVehicle(ply)
    end
    -- Every player-driven car shuts its engine OFF on exit (except the AI-driven taxi!)
    if veh:GetClass() ~= "ent_tbmg_taxi" then
        TBMG_TRAFFIC.SetVehicleIgnition(veh, false, false)
    end
end)

hook.Add("KeyPress", "TBMG_StolenVehHornSiren", function(ply, key)
    -- [R] (IN_RELOAD) is reserved for Next Radio Channel; use Left Click (Horn/Winch) & Right Click (Siren/Flashers/Menu)
    if key ~= IN_ATTACK and key ~= IN_ATTACK2 then return end
    if not IsValid(ply) or not ply:Alive() or not ply:InVehicle() then return end
    local seat = ply:GetVehicle()
    if not IsValid(seat) or not IsValid(seat.TBMG_ParentVehicle) then return end
    local veh = seat.TBMG_ParentVehicle
    if veh.OnPlayerHornOrSiren then
        local mappedKey = (key == IN_ATTACK2) and IN_RELOAD or IN_ATTACK
        veh:OnPlayerHornOrSiren(ply, mappedKey)
    end
end)

function TBMG_TRAFFIC.ClearAllTraffic()
    local removed = 0
    for veh, _ in pairs(TrafficVehicles) do
        if IsValid(veh) then
            veh:Remove()
            removed = removed + 1
        end
    end
    TrafficVehicles = {}
    return removed
end

concommand.Add("tbmg_traffic_set", function(ply, cmd, args)
    if IsValid(ply) and not (TBMG_IsServerOwner and TBMG_IsServerOwner(ply)) then return end
    local mode = string.lower(tostring(args[1] or "off"))
    if mode ~= "off" and mode ~= "both" and mode ~= "civilians" and mode ~= "police" then
        mode = "off"
    end
    RunConsoleCommand("tbmg_traffic_mode", mode)

    if mode == "off" then
        local n = TBMG_TRAFFIC.ClearAllTraffic()
        if IsValid(ply) and TBMG_NotifyAdmin then
            TBMG_NotifyAdmin(ply, "[TBMG Global Traffic] Traffic stopped & cleared (" .. n .. " vehicles removed).")
        end
    else
        -- Clear vehicles that don't match the new mode
        for veh, _ in pairs(TrafficVehicles) do
            if IsValid(veh) then
                local cls = veh:GetClass()
                if (mode == "civilians" and (cls == "ent_mcpd_cruiser" or cls == "ent_mcpd_swat_van" or cls == "ent_mcpd_semi")) or (mode == "police" and (cls == "ent_tbmg_taxi" or cls == "ent_tbmg_civilian_car" or cls == "ent_tbmg_van" or cls == "ent_tbmg_truck_driver")) then
                    veh:Remove()
                    TrafficVehicles[veh] = nil
                end
            end
        end
        local labels = {
            both      = "Police & Civilians",
            civilians = "Civilians Only",
            police    = "Police Only",
        }
        if IsValid(ply) and TBMG_NotifyAdmin then
            TBMG_NotifyAdmin(ply, "[TBMG Global Traffic] Mode set to: " .. (labels[mode] or mode) .. " (Works best on Big City!)")
        end
    end
end)

concommand.Add("tbmg_traffic_clear", function(ply)
    if IsValid(ply) and not (TBMG_IsServerOwner and TBMG_IsServerOwner(ply)) then return end
    RunConsoleCommand("tbmg_traffic_mode", "off")
    local n = TBMG_TRAFFIC.ClearAllTraffic()
    if IsValid(ply) and TBMG_NotifyAdmin then
        TBMG_NotifyAdmin(ply, "[TBMG Global Traffic] Cleared all traffic (" .. n .. " vehicles removed).")
    end
end)

local nextTrafficTick = 0
hook.Add("Think", "TBMG_GlobalTrafficManager", function()
    if TBMG_BG and not TBMG_BG.On("traffic") then return end
    local now = CurTime()
    if now < nextTrafficTick then return end
    nextTrafficTick = now + 2.2

    local cvMode = GetConVar("tbmg_traffic_mode")
    local mode = cvMode and string.lower(cvMode:GetString() or "off") or "off"

    -- Prune dead/removed or ultra-far traffic vehicles
    local players = player.GetAll()
    local activeCount = 0
    for veh, _ in pairs(TrafficVehicles) do
        if not IsValid(veh) or (veh.Dismounted and not IsValid(veh.PlayerDriver)) or (veh.BailedOut and not IsValid(veh.PlayerDriver)) then
            TrafficVehicles[veh] = nil
        else
            local tooFar = (#players > 0) and (not IsValid(veh.PlayerDriver)) and (not IsValid(veh.Rider))
            for _, p in ipairs(players) do
                if IsValid(p) and p:GetPos():DistToSqr(veh:GetPos()) < (5200 * 5200) then
                    tooFar = false
                    break
                end
            end
            if (tooFar or mode == "off") and not IsValid(veh.PlayerDriver) and not IsValid(veh.Rider) then
                veh:Remove()
                TrafficVehicles[veh] = nil
            else
                activeCount = activeCount + 1
            end
        end
    end

    if mode == "off" or #players == 0 or (TBMG_IsAIDisabled and TBMG_IsAIDisabled()) then return end

    local cvMax = GetConVar("tbmg_traffic_max")
    local maxVehs = math.Clamp(cvMax and cvMax:GetInt() or 6, 2, 14)
    if activeCount >= maxVehs then return end

    -- Spawn up to 2 vehicles per tick until reaching cap so the city fills in smoothly!
    local toSpawn = math.min(2, maxVehs - activeCount)
    for _ = 1, toSpawn do
        local pos, yaw = TBMG_TRAFFIC.FindTrafficSpawnTransform(true)
        if not pos then break end

        local civilWar = MCPD_POLICE and MCPD_POLICE.IsCivilWarActive and MCPD_POLICE.IsCivilWarActive() or false
        local spawnPolice = (not civilWar) and ((mode == "police") or (mode == "both" and math.random() < 0.35))
        if civilWar and mode == "police" then continue end
        if spawnPolice then
            local canCop  = (not MCPD_POLICE or not MCPD_POLICE.CanSpawnVehicleType) or MCPD_POLICE.CanSpawnVehicleType("cop_car")
            local canPVan = (not MCPD_POLICE or not MCPD_POLICE.CanSpawnVehicleType) or MCPD_POLICE.CanSpawnVehicleType("police_van")
            local canSemi = (not MCPD_POLICE or not MCPD_POLICE.CanSpawnVehicleType) or MCPD_POLICE.CanSpawnVehicleType("police_semi")
            local canPark = (not MCPD_POLICE or not MCPD_POLICE.CanSpawnVehicleType) or MCPD_POLICE.CanSpawnVehicleType("parking_car")

            local roll = math.random()
            if roll < 0.14 and canPVan then
                TBMG_TRAFFIC.SpawnPoliceVan(pos, yaw, nil, true)
            elseif roll < 0.22 and canSemi then
                TBMG_TRAFFIC.SpawnPoliceSemi(pos, yaw, nil, true)
            elseif roll < 0.34 and canPark then
                local cr = ents.Create("ent_mcpd_cruiser")
                if IsValid(cr) then
                    cr.InitialVariant  = "parking_enforce"
                    cr:SetPos(pos)
                    cr:SetAngles(Angle(0, yaw - 90, 0))
                    cr.PatrolMode      = true
                    cr.IsGlobalTraffic = true
                    cr:Spawn()
                    cr:Activate()
                    TrafficVehicles[cr] = true
                end
            elseif canCop then
                local cr = ents.Create("ent_mcpd_cruiser")
                if IsValid(cr) then
                    local variants = { "cruiser", "crown_vic", "foot_explorer", "interceptor", "pink_interceptor" }
                    cr.InitialVariant  = variants[math.random(1, #variants)]
                    cr:SetPos(pos)
                    cr:SetAngles(Angle(0, yaw - 90, 0))
                    cr.PatrolMode      = true
                    cr.IsGlobalTraffic = true
                    cr:Spawn()
                    cr:Activate()
                    TrafficVehicles[cr] = true
                end
            end
        else
            -- Civilian Traffic Mix (respects tbmg_traffic_trucks & tbmg_traffic_vans ConVars!)
            local cvTrucks = GetConVar("tbmg_traffic_trucks")
            local cvVans   = GetConVar("tbmg_traffic_vans")
            local allowTrucks = (not cvTrucks) or cvTrucks:GetBool()
            local allowVans   = (not cvVans) or cvVans:GetBool()

            local truckCount = 0
            for veh, _ in pairs(TrafficVehicles) do
                if IsValid(veh) and veh:GetClass() == "ent_tbmg_truck_driver" then truckCount = truckCount + 1 end
            end
            local roll = math.random()
            local spawned = false
            if TBMG_TRAFFIC.OnOptimizedMap() then                 -- only the light cars here
                if allowVans and roll < 0.2 then
                    TBMG_TRAFFIC.SpawnCivilianVan(pos, yaw, nil, true, "opt_van")
                else
                    TBMG_TRAFFIC.SpawnCivilianCar(pos, yaw, nil, true, ({ "opt_sedan", "opt_crown", "opt_pickup" })[math.random(3)])
                end
                spawned = true
            elseif allowTrucks and truckCount < 2 and roll < 0.24 then
                local spawnPeaceful = (math.random() < 0.55)
                spawned = IsValid(TBMG_TRAFFIC.SpawnTruckDriver(pos, yaw, nil, true, spawnPeaceful, math.random() < 0.25))
            elseif roll > 0.86 then
                spawned = IsValid(TBMG_TRAFFIC.SpawnTaxi(pos, yaw))
            elseif allowVans and roll < 0.50 then
                -- now and then the bank's cash run comes through instead
                spawned = IsValid(TBMG_TRAFFIC.SpawnCivilianVan(pos, yaw, nil, true, math.random() < 0.2 and (math.random() < 0.4 and "armored_truck" or TBMG_GUARD.RandomTruck()) or nil))
            end
            if not spawned then
                TBMG_TRAFFIC.SpawnCivilianCar(pos, yaw, nil, true)
            end
        end
    end
end)
