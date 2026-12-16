--[[===========================================================================
    TBMG Smart Autopilot AI Driving System (Universal Ground Vehicle Brain)
    ---------------------------------------------------------------------------
    Powers ALL AI ground vehicles in "TbMg's Country Collection":
      • Civilian Cars & Civilian Vans (`ent_tbmg_civilian_car`, `ent_tbmg_van`)
      • Killable Semi-Truck + Trailer — Aggressive & Peaceful (`ent_tbmg_truck_driver`)
      • ALL MCPD Police Vehicles (`ent_mcpd_cruiser` variants, `ent_mcpd_swat_van`,
        `ent_mcpd_semi`, `ent_mcpd_apc`)
      • Emergency Services (`ent_tbmg_ambulance`, `ent_tbmg_firetruck`)

    Core Capabilities:
      1. True Bumper-to-Obstacle Vehicle-Width Hull Clearance (clears curbs &
         slopes cleanly while rejecting tiny doorways & gaps narrower than chassis)
      2. Road, Curb & Narrow-Indoor-Opening Detection (stays cleanly on roads
         with strong straight-line stability and zero random U-turns!)
      3. Predictive Crash-Avoidance 11-Arc Planner + Smooth Braking
         (optional `brushOnly = true` mode for Aggressive Truck Driver plower!)
      4. Intelligent 3-Point Reverse & Go-Around State Machine
         (only activates when genuinely blocked/wedged — never on spawn, open
          roads, red lights, or moving traffic!)
      5. Dynamic "Learns As It Drives" Map Memory
         (learns confirmed road corridors, true solid dead-ends, and static
          non-cycling fake traffic lights across all AI vehicles)
      6. Strict Traffic Light Detection & Obedience
         (only matches real traffic-light entities/sprites, never random red
          map lights; learns static fake lights in 11s and drives straight through)
===========================================================================--]]

if not SERVER then return end

TBMG_AUTOPILOT = TBMG_AUTOPILOT or {}

-- ============================================================================
-- 1. VEHICLE PHYSICAL FOOTPRINT PROFILES
-- ============================================================================

local PROFILES = {
    sedan = {
        halfW = 44, halfL = 102, height = 74,
        cruise = 365, pursuit = 525, corner = 215,
        revSpeed = 190, maxRevSteer = 0.88, isArticulated = false,
    },
    cruiser = {
        halfW = 46, halfL = 104, height = 78,
        cruise = 395, pursuit = 665, corner = 235,
        revSpeed = 205, maxRevSteer = 0.88, isArticulated = false,
    },
    van = {
        halfW = 48, halfL = 110, height = 92,
        cruise = 345, pursuit = 505, corner = 200,
        revSpeed = 180, maxRevSteer = 0.84, isArticulated = false,
    },
    swat_van = {
        halfW = 50, halfL = 112, height = 96,
        cruise = 380, pursuit = 605, corner = 220,
        revSpeed = 190, maxRevSteer = 0.82, isArticulated = false,
    },
    ambulance = {
        halfW = 48, halfL = 110, height = 92,
        cruise = 380, pursuit = 590, corner = 215,
        revSpeed = 185, maxRevSteer = 0.84, isArticulated = false,
    },
    firetruck = {
        halfW = 52, halfL = 118, height = 104,
        cruise = 365, pursuit = 555, corner = 205,
        revSpeed = 175, maxRevSteer = 0.78, isArticulated = false,
    },
    apc = {
        halfW = 56, halfL = 122, height = 112,
        cruise = 325, pursuit = 445, corner = 190,
        revSpeed = 160, maxRevSteer = 0.75, isArticulated = false,
    },
    police_semi = {
        halfW = 54, halfL = 148, height = 120,
        cruise = 440, pursuit = 680, corner = 255,
        revSpeed = 175, maxRevSteer = 0.62, isArticulated = false,
    },
    dot_tow = {
        halfW = 48, halfL = 140, height = 90,
        cruise = 300, pursuit = 340, corner = 190,
        revSpeed = 170, maxRevSteer = 0.75, isArticulated = false,
    },
    dot_wrecker = {
        halfW = 54, halfL = 148, height = 124,
        cruise = 260, pursuit = 310, corner = 180,
        revSpeed = 150, maxRevSteer = 0.70, isArticulated = false,
    },
    semi_trailer = {
        halfW = 56, halfL = 156, height = 124,
        cruise = 390, pursuit = 540, corner = 235,
        revSpeed = 145, maxRevSteer = 0.40, isArticulated = true,
    },
}

TBMG_AUTOPILOT.Profiles = PROFILES

local function GetProfile(profileKey)
    return PROFILES[profileKey or "sedan"] or PROFILES.sedan
end

-- ============================================================================
-- 2. DYNAMIC "LEARNS AS IT DRIVES" MAP MEMORY (ROADS, DEAD-ENDS & FAKE LIGHTS)
-- ============================================================================

local CELL_SIZE         = 256
local MAX_MEMORY_CELLS  = 2800
local HAZARD_TTL        = 75.0

local RoadMemory        = {}
local RoadMemoryCount   = 0
local FakeTrafficLights = {}
local WorkingLightCache = {}

local function CellKey(x, y)
    return math.floor(x / CELL_SIZE) .. "," .. math.floor(y / CELL_SIZE)
end

local function DirOctant(vec)
    local yaw = math.deg(math.atan2(vec.y, vec.x))
    if yaw < 0 then yaw = yaw + 360 end
    return math.floor(((yaw + 22.5) % 360) / 45)
end

local function PruneMemoryIfNeeded(now)
    if RoadMemoryCount <= MAX_MEMORY_CELLS then return end
    local removed = 0
    for k, cell in pairs(RoadMemory) do
        if (now - (cell.lastTouch or 0)) > 180 then
            RoadMemory[k] = nil
            RoadMemoryCount = RoadMemoryCount - 1
            removed = removed + 1
            if removed >= 400 then break end
        end
    end
end

local function GetOrCreateCell(pos, now)
    local k = CellKey(pos.x, pos.y)
    local cell = RoadMemory[k]
    if not cell then
        PruneMemoryIfNeeded(now)
        cell = {
            roadScore = 0,
            dirX      = 0,
            dirY      = 0,
            samples   = 0,
            hazards   = {},
            lastTouch = now,
        }
        RoadMemory[k] = cell
        RoadMemoryCount = RoadMemoryCount + 1
    else
        cell.lastTouch = now
    end
    return cell
end

function TBMG_AUTOPILOT.RecordLearnedRoad(pos, dir, now)
    local cell = GetOrCreateCell(pos, now)
    cell.roadScore = math.min(20, cell.roadScore + 1.0)
    cell.samples   = math.min(60, cell.samples + 1)
    local dot = cell.dirX * dir.x + cell.dirY * dir.y
    if cell.samples <= 1 or dot >= -0.25 then
        local blend = 1 / math.min(cell.samples, 12)
        cell.dirX = Lerp(blend, cell.dirX, dir.x)
        cell.dirY = Lerp(blend, cell.dirY, dir.y)
        local len = math.sqrt(cell.dirX * cell.dirX + cell.dirY * cell.dirY)
        if len > 0.01 then
            cell.dirX = cell.dirX / len
            cell.dirY = cell.dirY / len
        end
    end
end

function TBMG_AUTOPILOT.RecordLearnedHazard(pos, dir, weight, now)
    local cell = GetOrCreateCell(pos, now)
    local oct  = DirOctant(dir)
    local prev = cell.hazards[oct]
    local prevW = (prev and prev.exp > now) and prev.w or 0
    cell.hazards[oct] = {
        w   = math.min(8, prevW + (weight or 2.0)),
        exp = now + HAZARD_TTL,
    }
end

local function QueryMemoryScore(pos, dir, now)
    local cell = RoadMemory[CellKey(pos.x, pos.y)]
    if not cell then return 0 end

    local bonus = 0
    if cell.roadScore > 0 then
        bonus = bonus + math.min(1.2, cell.roadScore * 0.10)
        if cell.samples >= 2 then
            local align = math.abs(cell.dirX * dir.x + cell.dirY * dir.y)
            bonus = bonus + align * 0.45
        end
    end

    local oct = DirOctant(dir)
    local hz = cell.hazards[oct]
    if hz then
        if hz.exp > now then
            bonus = bonus - math.min(4.0, hz.w * 0.65)
        else
            cell.hazards[oct] = nil
        end
    end
    return bonus
end

hook.Add("InitPostEntity", "TBMG_Autopilot_ResetMapMemory", function()
    RoadMemory        = {}
    RoadMemoryCount   = 0
    FakeTrafficLights = {}
    WorkingLightCache = {}
end)

-- ============================================================================
-- 3. STRICT TRAFFIC LIGHT SCANNER & SELF-LEARNING RED-LIGHT OBEDIENCE
--    (ONLY matches actual traffic-light entities/sprites — NEVER random red
--     map lights, beacons, antennas, or decorative glows!)
-- ============================================================================

local CachedTrafficLights = {}
local NextLightCacheBuild = 0

local TRAFFIC_NAME_PATTERNS = {
    "traffic", "stoplight", "stop_light", "trafficlight", "semafore", "semaphore", "light_traffic", "road_signal",
}

local function NameLooksLikeTrafficLight(str)
    if not str or str == "" then return false end
    local low = string.lower(str)
    for _, pat in ipairs(TRAFFIC_NAME_PATTERNS) do
        if string.find(low, pat, 1, true) then return true end
    end
    return false
end

local function RefreshTrafficLightCache(now)
    if now < NextLightCacheBuild then return end
    NextLightCacheBuild = now + 15.0

    local list = {}
    local seen = {}

    local function AddCandidate(ent, kind)
        if not IsValid(ent) or seen[ent] then return end
        seen[ent] = true
        list[#list + 1] = {
            ent  = ent,
            kind = kind,
            key  = tostring(ent:EntIndex()) .. "_" .. math.Round(ent:GetPos().x / 32) .. "_" .. math.Round(ent:GetPos().y / 32),
        }
    end

    for _, ent in ipairs(ents.GetAll()) do
        if IsValid(ent) then
            local cls = ent:GetClass()
            if cls == "env_sprite" or cls == "env_lightglow" or cls == "light_dynamic" then
                local par = ent:GetParent()
                -- STRICT: sprite MUST be explicitly named or parented to a traffic-light entity!
                local isRealTrafficSprite = NameLooksLikeTrafficLight(ent:GetName())
                    or (IsValid(par) and (NameLooksLikeTrafficLight(par:GetModel()) or NameLooksLikeTrafficLight(par:GetClass()) or NameLooksLikeTrafficLight(par:GetName())))
                if isRealTrafficSprite then
                    AddCandidate(ent, "sprite")
                end
            elseif NameLooksLikeTrafficLight(cls) or NameLooksLikeTrafficLight(ent:GetModel()) or NameLooksLikeTrafficLight(ent:GetName()) then
                AddCandidate(ent, "prop")
            end
        end
    end

    CachedTrafficLights = list
end

local function ClassifyLightEntityState(item, approachNose)
    local ent = item.ent
    if not IsValid(ent) then return "none" end

    if item.kind == "sprite" then
        if ent:IsEffectActive(EF_NODRAW) then return "off" end
        local col = ent:GetColor()
        if (col.a or 255) < 25 then return "off" end

        local par = ent:GetParent()
        if IsValid(par) then
            local pf = par:GetForward()
            pf.z = 0
            if pf:LengthSqr() > 0.01 then
                pf:Normalize()
                local dot  = pf:Dot(-approachNose)
                local dotR = par:GetRight():Dot(-approachNose)
                if math.abs(dot) < 0.25 and math.abs(dotR) > 0.75 then
                    return "side"
                end
            end
        end

        if col.r >= 180 and col.g <= 95 and col.b <= 95 then
            return "red"
        elseif col.g >= 155 and col.r <= 115 and col.b <= 115 then
            return "green"
        elseif col.r >= 180 and col.g >= 120 and col.b <= 85 then
            return "amber"
        end
        return "other"
    end

    local nwStr = string.lower(ent:GetNWString("LightState", ent:GetNWString("State", "")))
    if nwStr == "red" or nwStr == "stop" then return "red" end
    if nwStr == "green" or nwStr == "go" then return "green" end
    if nwStr == "yellow" or nwStr == "amber" then return "amber" end

    local nwInt = ent:GetNWInt("LightState", -1)
    if nwInt >= 0 then
        if nwInt == 0 then return "red"
        elseif nwInt == 2 then return "green"
        elseif nwInt == 1 then return "amber" end
    end

    local skin = ent:GetSkin() or 0
    local wc = WorkingLightCache[item.key]
    if not wc then
        WorkingLightCache[item.key] = { lastSkin = skin, changed = false }
        return "unknown"
    elseif wc.lastSkin ~= skin then
        wc.lastSkin = skin
        wc.changed  = true
    end

    if wc.changed then
        if skin == 1 then return "red" end
        if skin == 2 or skin == 0 then return "green" end
    end
    return "unknown"
end

local function CheckRedTrafficLight(ent, pos, nose, carRight, now, isEmergencySiren)
    local cvTL = GetConVar("tbmg_autopilot_traffic_lights")
    if cvTL and not cvTL:GetBool() then
        ent.AP_RedLightKey = nil
        return false, nil, nil
    end

    RefreshTrafficLightCache(now)
    if #CachedTrafficLights == 0 then
        ent.AP_RedLightKey = nil
        return false, nil, nil
    end

    local foundRedKey  = nil
    local foundRedDist = 9999
    local hasGreenSame = false

    for _, item in ipairs(CachedTrafficLights) do
        if IsValid(item.ent) and not FakeTrafficLights[item.key] then
            local lp = item.ent:GetPos()
            local dz = lp.z - pos.z
            if dz >= 80 and dz <= 360 then
                local rel   = lp - pos
                local along = rel.x * nose.x + rel.y * nose.y
                if along >= 110 and along <= 520 then
                    local lat = math.abs(rel.x * carRight.x + rel.y * carRight.y)
                    if lat <= 220 then
                        local st = ClassifyLightEntityState(item, nose)
                        if st == "red" then
                            if along < foundRedDist then
                                foundRedDist = along
                                foundRedKey  = item.key
                            end
                        elseif st == "green" then
                            hasGreenSame = true
                        end
                    end
                end
            end
        end
    end

    if hasGreenSame or not foundRedKey then
        ent.AP_RedLightKey   = nil
        ent.AP_RedLightSince = nil
        return false, nil, nil
    end

    if isEmergencySiren then
        ent.AP_RedLightKey = nil
        return false, foundRedDist, foundRedKey
    end

    if ent.AP_RedLightKey ~= foundRedKey then
        ent.AP_RedLightKey   = foundRedKey
        ent.AP_RedLightSince = now
    elseif (now - (ent.AP_RedLightSince or now)) >= 11.0 then
        -- Learned that this traffic light prop never cycles -> ignore forever & drive straight through!
        FakeTrafficLights[foundRedKey] = true
        ent.AP_RedLightKey   = nil
        ent.AP_RedLightSince = nil
        return false, nil, nil
    end

    return true, foundRedDist, foundRedKey
end

-- ============================================================================
-- 4. TRUE BUMPER-TO-OBSTACLE HULL CORRIDOR & INDOOR DOORWAY REJECTION
-- ============================================================================

local function IsIgnorableObstacle(hitEnt, selfEnt)
    if not IsValid(hitEnt) or hitEnt:IsWorld() then return false end
    if hitEnt == selfEnt or hitEnt == selfEnt.Trailer or hitEnt == selfEnt.PlayerDriver or hitEnt == selfEnt.PlayerSeat then
        return true
    end
    local cls = hitEnt:GetClass()
    if cls == "prop_ragdoll" or cls == "ent_tbmg_cash" or cls == "item_healthkit"
        or cls == "item_battery" or cls == "item_ammo_pistol_large"
        or string.StartWith(cls, "weapon_")
    then
        return true
    end
    return false
end

local function IsMovingTrafficEnt(hitEnt)
    if not IsValid(hitEnt) or hitEnt:IsWorld() then return false end
    if hitEnt:IsPlayer() or hitEnt:IsNPC() or hitEnt:IsVehicle() then return true end
    if hitEnt.IsSimfphyscar or hitEnt.LVS or hitEnt.IsGlideVehicle or hitEnt.IsTBMGTruckPart then return true end
    local cls = hitEnt:GetClass()
    return cls == "ent_tbmg_civilian_car"
        or cls == "ent_tbmg_taxi"
        or cls == "ent_tbmg_van"
        or cls == "ent_tbmg_ambulance"
        or cls == "ent_tbmg_firetruck"
        or cls == "ent_tbmg_coroner_van" or cls == "ent_tbmg_detective_car"
        or cls == "ent_mcpd_cruiser"
        or cls == "ent_mcpd_swat_van"
        or cls == "ent_mcpd_semi"
        or cls == "ent_mcpd_suspect_car"
        or cls == "ent_mcpd_apc"
        or cls == "ent_tbmg_dot_truck"
end

--- Sweeps a curb-clearing vehicle-width hull along `dir` up to `wantBumperDist`
--- BEYOND the vehicle's bumper!
--- Returns: bumperClearDist (0..wantBumperDist), hitEnt, didHit, startSolid
local function SweepBumperClearance(pos, dir, wantBumperDist, prof, filterTbl, mask, widthScale)
    local sc        = widthScale or 0.90
    local hw        = math.max(28, prof.halfW * sc)
    local bumperOff = math.max(0, prof.halfL - hw)
    local sweepDist = wantBumperDist + bumperOff

    -- Elevated safe origin (Z+34..Z+82): clears ALL road crowns, slopes & curbs,
    -- while still colliding cleanly with walls, doorways, props, fences, & cars!
    local origin = pos + Vector(0, 0, 34)
    local mins   = Vector(-hw, -hw, 0)
    local maxs   = Vector( hw,  hw, 48)

    local tr = util.TraceHull({
        start  = origin,
        endpos = origin + dir * sweepDist,
        mins   = mins,
        maxs   = maxs,
        filter = filterTbl,
        mask   = mask or MASK_SOLID,
    })

    if tr.StartSolid and sc > 0.72 then
        return SweepBumperClearance(pos, dir, wantBumperDist, prof, filterTbl, mask, 0.66)
    end

    if tr.Hit and IsIgnorableObstacle(tr.Entity, filterTbl[1]) then
        local extFilter = table.Copy(filterTbl)
        extFilter[#extFilter + 1] = tr.Entity
        tr = util.TraceHull({
            start  = origin,
            endpos = origin + dir * sweepDist,
            mins   = mins,
            maxs   = maxs,
            filter = extFilter,
            mask   = mask or MASK_SOLID,
        })
    end

    local clear, hitEnt, didHit, startSolid = wantBumperDist, nil, false, false
    if tr.Hit then
        clear, hitEnt, didHit, startSolid = math.max(0, tr.Fraction * sweepDist - bumperOff), tr.Entity, true, tr.StartSolid
    end

    -- DOT cones are lower than the sweep, so they are checked separately
    local me = filterTbl[1]
    if TBMG_DOT and TBMG_DOT.ConeClearance and not (me and me.AP_IgnoreCones) then
        local coneClear, cone = TBMG_DOT.ConeClearance(pos, dir, prof.halfW + 12, prof.halfL, math.min(clear, wantBumperDist))
        if cone then return coneClear, cone, true, false end
    end
    return clear, hitEnt, didHit, startSolid
end

--- Rejects narrow human doorways / hallways when outdoors (allows wide bridges & tunnels!).
TBMG_AUTOPILOT.Sweep = SweepBumperClearance          -- the road follower (sv_tbmg_roads.lua) uses it too

local function IsNarrowIndoorOpening(worldPos, dir, prof, filterTbl, vehIsOutdoors)
    if not vehIsOutdoors then return false end
    local upTr = util.TraceLine({
        start  = worldPos + Vector(0, 0, 48),
        endpos = worldPos + Vector(0, 0, 175),
        filter = filterTbl,
        mask   = MASK_SOLID_BRUSHONLY,
    })
    if not upTr.Hit then return false end
    local ceilHeight = upTr.HitPos.z - worldPos.z
    if ceilHeight >= 152 then return false end

    local side = Vector(dir.y, -dir.x, 0)
    local probeW = prof.halfW * 2.2
    local trL = util.TraceLine({
        start  = worldPos + Vector(0, 0, 56),
        endpos = worldPos + Vector(0, 0, 56) - side * probeW,
        filter = filterTbl,
        mask   = MASK_SOLID_BRUSHONLY,
    })
    local trR = util.TraceLine({
        start  = worldPos + Vector(0, 0, 56),
        endpos = worldPos + Vector(0, 0, 56) + side * probeW,
        filter = filterTbl,
        mask   = MASK_SOLID_BRUSHONLY,
    })
    local totalWidth = (trL.Fraction + trR.Fraction) * probeW
    return totalWidth < (prof.halfW * 2.55)
end

-- 11-arc directional fan (-66° to +66°)
local ARC_ANGLES = {
    { deg =   0, steer =  0.00, distMult = 1.00 },
    { deg = -10, steer =  0.22, distMult = 0.96 },
    { deg =  10, steer = -0.22, distMult = 0.96 },
    { deg = -20, steer =  0.44, distMult = 0.92 },
    { deg =  20, steer = -0.44, distMult = 0.92 },
    { deg = -34, steer =  0.68, distMult = 0.84 },
    { deg =  34, steer = -0.68, distMult = 0.84 },
    { deg = -50, steer =  0.88, distMult = 0.72 },
    { deg =  50, steer = -0.88, distMult = 0.72 },
    { deg = -66, steer =  1.00, distMult = 0.62 },
    { deg =  66, steer = -1.00, distMult = 0.62 },
}

local function RotVec2D(nose, carRight, deg)
    local rad = math.rad(deg)
    local c, s = math.cos(rad), math.sin(rad)
    local v = nose * c + carRight * s
    v.z = 0
    if v:LengthSqr() > 0.0001 then v:Normalize() end
    return v
end

-- ============================================================================
-- 4B. GETTING ROUND THINGS: nose-to-nose stand-offs and early swerves
-- ============================================================================

local STANDOFF_WAIT = 2.2      -- two drivers honk at each other this long before backing up
local PARKED_WAIT   = 1.4      -- sat behind a car nobody is driving

local function NoseOf(obj)
    local ours = string.sub(obj:GetClass(), 1, 4) == "ent_"
    local cab = obj.IsTBMGTruckCab or obj:GetClass() == "ent_mcpd_semi"
    local v = (cab or not ours) and obj:GetForward() or -obj:GetRight()
    v.z = 0
    v:Normalize()
    return v
end

--- Half the size of something measured along `axis`
local function Extent(obj, axis)
    local size = obj:OBBMaxs() - obj:OBBMins()
    return math.abs(axis:Dot(obj:GetForward())) * size.x / 2 + math.abs(axis:Dot(obj:GetRight())) * size.y / 2
end

local function SpeedOf(obj)                -- script-moved semis report no engine velocity
    return obj.CurSpeed and math.abs(obj.CurSpeed) or obj:GetVelocity():Length2D()
end

--- A vehicle that isn't going anywhere: nobody in it, wrecked, or stood with its hazards on
local function IsParkedVehicle(obj)
    if obj.IsTBMGTruckPart or IsValid(obj.PlayerDriver) or SpeedOf(obj) > 20 then return false end
    if obj:IsVehicle() then return not IsValid(obj:GetDriver()) end
    if obj.IsDestroyed or obj.BailedOut or obj.Dismounted or obj.AP_InitTime == nil then return true end
    return obj:GetNWInt("TBMG_TurnSignal", 0) == 3 and not obj:GetNWBool("TBMG_Reversing", false)
end

--- Is this worth steering round?  Returns yes, and whether only the right-hand side will do.
local function Dodgeable(obj, nose, goalPos)
    if not IsValid(obj) or obj:IsWorld() then return false end
    local cls = obj:GetClass()
    if string.sub(cls, 1, 5) == "func_" or string.sub(cls, 1, 9) == "prop_door" then return false end     -- gates
    if TBMG_DOT and TBMG_DOT.Cones and TBMG_DOT.Cones[obj] then return false end                          -- cones have their own rules
    if goalPos and obj:WorldSpaceCenter():DistToSqr(goalPos) < 220 * 220 then return false end           -- that's who we're after
    if obj:IsPlayer() or obj:IsNPC() then return true, false end
    if IsMovingTrafficEnt(obj) then
        if IsParkedVehicle(obj) then return true, false end
        -- coming the other way: both keep right.  Same way as us is a queue, so wait in it.
        return NoseOf(obj):Dot(nose) < -0.5, true
    end
    return true, false
end

--- Which side to go round `obj` (1 = right, -1 = left), or nil if neither is open
local function PassSide(pos, nose, carRight, obj, rightOnly, prof, filterTbl, mask)
    local rel = obj:WorldSpaceCenter() - pos
    local lat, dist = rel:Dot(carRight), math.max(60, rel:Dot(nose))
    local off = prof.halfW + Extent(obj, carRight) + 26
    local fallback
    for _, side in ipairs(rightOnly and { 1 } or { 1, -1 }) do
        local shift = lat + side * off
        local dir = carRight * (shift >= 0 and 1 or -1)
        local lane = pos + carRight * shift
        if SweepBumperClearance(pos, dir, math.abs(shift), prof, filterTbl, MASK_SOLID_BRUSHONLY, 0.6) >= math.abs(shift) - 1
            and SweepBumperClearance(lane, nose, dist, prof, filterTbl, mask, 0.8) >= dist - 1 then
            local road = true
            if TBMG_TRAFFIC and TBMG_TRAFFIC.EnsureMapRoadAnalysis and TBMG_TRAFFIC.EnsureMapRoadAnalysis(false) then
                local _, onRoad = TBMG_TRAFFIC.ProbeRoadSurface(lane + nose * math.min(dist, 300), filterTbl)
                road = onRoad
            end
            if road then return side end
            fallback = fallback or side
        end
    end
    return fallback
end

--- Steering that takes us round whatever we're passing; nil once we're past it
local function AvoidSteer(ent, pos, nose, prof, now)
    local a = ent.AP_Avoid
    if not a then return end
    if now > a.deadline or not IsValid(a.obj) then ent.AP_Avoid = nil return end
    local c = a.obj:WorldSpaceCenter()
    local along = (c - pos):Dot(a.fwd)
    if along < -(prof.halfL * 0.7 + Extent(a.obj, a.fwd)) then ent.AP_Avoid = nil return end
    local wide = (pos - c):Dot(a.rt) * a.side >= prof.halfW + Extent(a.obj, a.rt) + 8
    if along < 0 and wide then
        return math.Clamp(math.AngleDifference(a.fwd:Angle().y, nose:Angle().y) / 30, -1, 1), along
    end
    local aim = c + a.rt * (a.side * (prof.halfW + Extent(a.obj, a.rt) + 26))
        - a.fwd * (Extent(a.obj, a.fwd) + prof.halfL * 0.6)       -- be out there before we reach its near end
    local ahead = (aim - pos):Dot(a.fwd)
    if ahead < 150 then aim = aim + a.fwd * (150 - ahead) end
    local to = aim - pos
    return math.Clamp(math.AngleDifference(to:Angle().y, nose:Angle().y) / 30, -1, 1), along
end

-- ============================================================================
-- 5. MAIN UNIVERSAL AUTOPILOT CONTROLLER
--    opts = {
--        profile            = "sedan" | "cruiser" | "van" | "swat_van" |
--                             "ambulance" | "firetruck" | "apc" |
--                             "police_semi" | "semi_trailer",
--        goalPos            = Vector or nil,
--        isFleeing          = bool,
--        isEmergency        = bool,
--        brushOnly          = bool (ignores cars/props/NPCs -> reckless plower!),
--        ignoreRedLights    = bool,
--        ignoreTrafficYield = bool,
--        maxSpeed           = number (optional override),
--        filter             = table (optional extra ignore ents),
--    }
-- ============================================================================

function TBMG_AUTOPILOT.ComputeDriveCommand(ent, pos, nose, carRight, curFwdSpeed, opts)
    opts = opts or {}
    local now  = CurTime()
    local prof = GetProfile(opts.profile)

    if not ent.AP_InitTime then
        ent.AP_InitTime         = now
        ent.AP_LastProgressPos  = pos
        ent.AP_LastProgressTime = now
    end

    local filterTbl = { ent }
    if IsValid(ent.Trailer)      then filterTbl[#filterTbl + 1] = ent.Trailer end
    if IsValid(ent.PlayerDriver) then filterTbl[#filterTbl + 1] = ent.PlayerDriver end
    if IsValid(ent.PlayerSeat)   then filterTbl[#filterTbl + 1] = ent.PlayerSeat end
    if istable(opts.filter) then
        for _, f in ipairs(opts.filter) do
            if IsValid(f) then filterTbl[#filterTbl + 1] = f end
        end
    end

    local isEmergency     = opts.isEmergency == true
    local brushOnly       = opts.brushOnly == true
    if not ent.IsDOTUnit then ent.AP_IgnoreCones = brushOnly end    -- the Aggressive Truck Driver flattens them
    local ignoreRedLights = opts.ignoreRedLights == true or brushOnly
    local goalPos         = opts.goalPos
    local isFleeing       = opts.isFleeing == true
    local baseMaxSpd      = opts.maxSpeed or (goalPos and prof.pursuit or prof.cruise)
    if (not goalPos) and (not isEmergency) then
        -- every ordinary driver has their own habits (a bit cautious or a bit heavy-footed), so traffic spreads out
        ent.AP_SpeedHabit = ent.AP_SpeedHabit or math.Rand(0.90, 1.06)
        baseMaxSpd = baseMaxSpd * ent.AP_SpeedHabit
    end
    local solidMask       = brushOnly and MASK_SOLID_BRUSHONLY or MASK_SOLID

    -- 1. Yield & pull over cleanly for approaching emergency sirens (unless emergency or reckless!)
    if (not isEmergency) and (not brushOnly) and (not opts.ignoreTrafficYield) and TBMG_TRAFFIC and TBMG_TRAFFIC.CheckEmergencySirenYield then
        local yielding, pullSteer, pullSpeed, sirenSig, sirenBrake = TBMG_TRAFFIC.CheckEmergencySirenYield(ent, pos, nose, carRight)
        if yielding then
            ent.AP_LastProgressPos  = pos
            ent.AP_LastProgressTime = now
            return {
                steer        = pullSteer,
                targetSpeed  = pullSpeed or 0,
                isReversing  = false,
                isBraking    = sirenBrake,
                forcedSignal = sirenSig,
                redLightStop = false,
                clearFrac    = 1.0,
                shouldHonk   = false,
            }
        end
    end

    local absSpd = math.abs(curFwdSpeed or 0)

    -- 2. Immediate Forward Bumper Safety Sweep (always covers full stopping horizon!)
    local bumperCheckDist = math.Clamp(280 + absSpd * 0.42, 280, 480)
    local immClear, immEnt, immHit = SweepBumperClearance(pos, nose, bumperCheckDist, prof, filterTbl, solidMask, 0.86)
    local immIsTraffic = (not brushOnly) and immHit and IsMovingTrafficEnt(immEnt)
    local immFrac = math.Clamp(immClear / bumperCheckDist, 0, 1)

    -- 3. Active 3-Point Reverse & Go-Around State Machine (runs every tick while reversing!)
    if now < (ent.AP_ReverseUntil or 0) then
        local backClear, _, backHit = SweepBumperClearance(pos, -nose, 150, prof, filterTbl, solidMask, 0.84)
        local exitArcVec = RotVec2D(nose, carRight, (ent.AP_GoAroundSteer or 0) < 0 and 28 or -28)
        local exitClear  = SweepBumperClearance(pos, exitArcVec, 240, prof, filterTbl, solidMask, 0.88)
        local minRevElapsed = (now - (ent.AP_ReverseStart or now)) >= (ent.AP_MinRev or 0.75)

        local trailerJackknife = false
        if prof.isArticulated and IsValid(ent.Trailer) then
            local hitchDiff = math.abs(math.AngleDifference(ent:GetAngles().y, ent.Trailer:GetAngles().y))
            if hitchDiff > 34 then trailerJackknife = true end
        end

        if (backHit and backClear < 42) or trailerJackknife or (minRevElapsed and exitClear >= 165 and immClear >= 95) then
            ent.AP_ReverseUntil     = 0
            ent.AP_MinRev           = nil
            ent.AP_CommitForwardEnd = now + 1.85
            ent.AP_LastProgressPos  = pos
            ent.AP_LastProgressTime = now
        else
            local revSteer = math.Clamp(ent.AP_RevSteer or 0, -prof.maxRevSteer, prof.maxRevSteer)
            local revSpd   = -prof.revSpeed
            if backHit and backClear < 110 then
                revSpd = -Lerp(math.Clamp((backClear - 42) / 68, 0, 1), 65, prof.revSpeed)
            end
            return {
                steer        = revSteer,
                targetSpeed  = revSpd,
                isReversing  = true,
                isBraking    = false,
                forcedSignal = 3,
                redLightStop = false,
                clearFrac    = immFrac,
                shouldHonk   = false,
            }
        end
    end

    -- 4. Traffic Light Check (cached every 0.22s — skipped for Aggressive Truck Driver!)
    if ignoreRedLights then
        ent.AP_StopAtRed = false
        ent.AP_RedDist   = nil
    elseif now >= (ent.AP_NextLightCheck or 0) then
        ent.AP_NextLightCheck = now + 0.22
        local stopRed, redDist = CheckRedTrafficLight(ent, pos, nose, carRight, now, isEmergency)
        ent.AP_StopAtRed  = stopRed
        ent.AP_RedDist    = redDist
    end

    local redLightStop = ent.AP_StopAtRed == true
    local redDist      = ent.AP_RedDist

    -- 4b. Road paths somebody recorded: follow those exactly. The guessing planner below is only for
    --     where there is no road, for getting round a blockage and for the last stretch to a target.
    if TBMG_ROADS and TBMG_ROADS.Drive then
        local cmd = TBMG_ROADS.Drive(ent, pos, nose, absSpd, prof, opts, baseMaxSpd, filterTbl, redLightStop, redDist)
        if cmd then
            ent.AP_CachedPlan, ent.AP_Avoid, ent.AP_StandObj = nil, nil, nil
            ent.AP_LastProgressPos, ent.AP_LastProgressTime = pos, now
            ent.UpcomingTurnDir = 0
            return cmd
        end
    end

    -- 5. Full 11-Arc Multi-Sector Path Planning (~10 Hz per vehicle, smooth cached output!)
    if now >= (ent.AP_NextPlanTime or 0) or not ent.AP_CachedPlan then
        ent.AP_NextPlanTime = now + 0.10

        local hasRealRoads = TBMG_TRAFFIC and TBMG_TRAFFIC.EnsureMapRoadAnalysis and TBMG_TRAFFIC.EnsureMapRoadAnalysis(false) or false
        local _, onRoadNow, groundPos = false, false, nil
        if TBMG_TRAFFIC and TBMG_TRAFFIC.ProbeRoadSurface then
            _, onRoadNow, groundPos = TBMG_TRAFFIC.ProbeRoadSurface(pos, filterTbl)
        end

        local skyCheck = util.TraceLine({
            start  = pos + Vector(0, 0, prof.height + 10),
            endpos = pos + Vector(0, 0, 320),
            filter = filterTbl,
            mask   = MASK_SOLID_BRUSHONLY,
        })
        local vehIsOutdoors = not skyCheck.Hit

        -- Record confirmed open road node while driving smoothly!
        if onRoadNow and vehIsOutdoors and absSpd > 110 and immClear > 200 and now >= (ent.AP_NextLearnRoad or 0) then
            ent.AP_NextLearnRoad = now + 0.65
            TBMG_AUTOPILOT.RecordLearnedRoad(pos, nose, now)
        end

        -- Goal direction (pursuit/response target OR virtual road circuit if roadless map)
        local goalDir = nil
        if goalPos then
            local gd = goalPos - pos
            gd.z = 0
            if gd:LengthSqr() > 64 then
                gd:Normalize()
                goalDir = isFleeing and -gd or gd
            end
        elseif ent.RP_Seek then                          -- off a recorded road: make for the nearest one
            local gd = ent.RP_Seek - pos
            gd.z = 0
            if gd:LengthSqr() > 16 then
                gd:Normalize()
                goalDir = gd
            end
        elseif (not hasRealRoads) and TBMG_TRAFFIC and TBMG_TRAFFIC.VirtualLoop and #TBMG_TRAFFIC.VirtualLoop >= 3 then
            local loop = TBMG_TRAFFIC.VirtualLoop
            ent.VirtualRoadIdx = ent.VirtualRoadIdx or math.random(1, #loop)
            local wp = loop[ent.VirtualRoadIdx]
            if wp and pos:DistToSqr(wp) < (260 * 260) then
                ent.VirtualRoadIdx = (ent.VirtualRoadIdx % #loop) + 1
                wp = loop[ent.VirtualRoadIdx]
            end
            if wp then
                local gd = wp - pos
                gd.z = 0
                if gd:LengthSqr() > 16 then
                    gd:Normalize()
                    goalDir = gd
                end
            end
        end

        -- Right-hand lane & curb awareness (keeps cars neatly in right-hand lane off sidewalks!)
        local laneRightUrgency = 0
        local atIntersection   = false
        local curbPushSteer    = 0
        local baseZ            = groundPos and groundPos.z or pos.z

        if hasRealRoads and TBMG_TRAFFIC and TBMG_TRAFFIC.ProbeRoadSurface then
            local sideOff = prof.halfW + 52
            local vL1, roadL1, hitL1 = TBMG_TRAFFIC.ProbeRoadSurface(pos - carRight * sideOff, filterTbl)
            local vR1, roadR1, hitR1 = TBMG_TRAFFIC.ProbeRoadSurface(pos + carRight * sideOff, filterTbl)
            local _, roadL2 = TBMG_TRAFFIC.ProbeRoadSurface(pos - carRight * 225, filterTbl)
            local _, roadR2 = TBMG_TRAFFIC.ProbeRoadSurface(pos + carRight * 225, filterTbl)

            if vR1 and hitR1 and (hitR1.z - baseZ) >= 4.5 and (hitR1.z - baseZ) <= 22.0 and not roadR1 then
                curbPushSteer = curbPushSteer + 0.28
            end
            if vL1 and hitL1 and (hitL1.z - baseZ) >= 4.5 and (hitL1.z - baseZ) <= 22.0 and not roadL1 then
                curbPushSteer = curbPushSteer - 0.28
            end

            if onRoadNow and not goalPos then
                if roadL2 and roadR2 then
                    atIntersection = true
                elseif roadR1 and not roadL1 then
                    laneRightUrgency = 1.45
                elseif roadR2 and not roadL2 then
                    laneRightUrgency = 0.70
                elseif roadL1 and not roadR1 then
                    laneRightUrgency = -0.08
                end
            elseif (not onRoadNow) and not goalPos then
                if roadL1 or roadL2 then laneRightUrgency = -1.85
                elseif roadR1 or roadR2 then laneRightUrgency = 1.85 end
            end
        end

        local scanBaseDist    = math.Clamp(340 + absSpd * 0.40, 340, 520)
        local bestScore       = -99999
        local bestSteer       = 0
        local bestClearFrac   = 0
        local bestStaticClear = 0
        local passableArcs    = 0
        local centerBrushClr  = scanBaseDist
        local arcScores       = {}
        local bestDeg         = 0

        for idx, arc in ipairs(ARC_ANGLES) do
            local dir  = RotVec2D(nose, carRight, arc.deg)
            local dist = scanBaseDist * arc.distMult

            local bClr = SweepBumperClearance(pos, dir, dist, prof, filterTbl, MASK_SOLID_BRUSHONLY, 0.88)
            local dClr, dEnt, dHit = bClr, nil, (bClr < dist - 1)
            if not brushOnly then
                dClr, dEnt, dHit = SweepBumperClearance(pos, dir, dist, prof, filterTbl, MASK_SOLID, 0.88)
            end

            local hitTraffic = (not brushOnly) and dHit and IsMovingTrafficEnt(dEnt)
            local staticClr  = hitTraffic and bClr or math.min(bClr, dClr)
            local effClr     = staticClr
            if hitTraffic and dClr < staticClr then
                -- Moving vehicle ahead: mildly prefer an open adjacent lane, never treat as a brick wall!
                effClr = math.min(staticClr, dClr * 0.70 + dist * 0.30)
            end

            if idx == 1 then
                centerBrushClr = bClr
            end
            if staticClr > bestStaticClear then
                bestStaticClear = staticClr
            end

            local effFrac   = math.Clamp(effClr / dist, 0, 1)
            local bFrac     = math.Clamp(bClr / dist, 0, 1)
            local isPassable = (staticClr >= 72)

            -- Reject narrow human doorways/hallways when outdoors!
            local sampleDist = math.min(180, math.max(95, staticClr * 0.65))
            local nearPt = pos + dir * (prof.halfL * 0.5 + sampleDist)
            if isPassable and IsNarrowIndoorOpening(nearPt, dir, prof, filterTbl, vehIsOutdoors) then
                isPassable = false
            end

            if isPassable then
                passableArcs = passableArcs + 1
            end

            local score = effFrac * 4.2 + bFrac * 1.6

            if not isPassable then
                score = score - 11.0
            elseif staticClr < 150 then
                score = score - 2.2
            end

            -- Road & surface scoring
            if hasRealRoads and TBMG_TRAFFIC and TBMG_TRAFFIC.ProbeRoadSurface then
                local vNear, roadNear, hitNear = TBMG_TRAFFIC.ProbeRoadSurface(nearPt, filterTbl)
                local vFar,  roadFar           = TBMG_TRAFFIC.ProbeRoadSurface(pos + dir * math.min(360, dist * 0.85), filterTbl)

                if not vNear then
                    score = score - 6.5
                else
                    if roadNear then
                        score = score + 2.0
                    else
                        score = score - (goalPos and 0.9 or 2.4)
                    end
                    if hitNear and (hitNear.z - baseZ) >= 5.0 and (hitNear.z - baseZ) <= 24.0 and not roadNear then
                        score = score - 1.6
                    end
                end
                if roadFar then score = score + 1.3 elseif vFar == false then score = score - 1.8 end

                if laneRightUrgency > 0 then
                    if arc.deg > 0 and arc.deg <= 36 then score = score + laneRightUrgency * 0.85
                    elseif arc.deg < 0 then score = score - laneRightUrgency * 0.70 end
                elseif laneRightUrgency < 0 then
                    if arc.deg < 0 and arc.deg >= -36 then score = score + math.abs(laneRightUrgency) * 0.85
                    elseif arc.deg > 0 then score = score - math.abs(laneRightUrgency) * 0.45 end
                end
            end

            -- Strong straight-line lane momentum so cars drive smoothly and NEVER randomly zigzag or U-turn!
            if idx == 1 and staticClr >= 165 then
                score = score + 2.35
            elseif math.abs(arc.deg) <= 12 and staticClr >= 165 then
                score = score + 0.95
            end

            -- Dynamic Learned Map Memory
            score = score + QueryMemoryScore(nearPt, dir, now)

            -- Goal alignment (pursuit / emergency / virtual circuit)
            if goalDir and isPassable then
                local align = dir:Dot(goalDir)
                local gw = goalPos and (isFleeing and 1.25 or 2.65) or 1.75
                score = score + align * gw
            end

            -- Post-reverse go-around commitment
            if now < (ent.AP_CommitForwardEnd or 0) and (ent.AP_GoAroundSteer or 0) ~= 0 then
                if (arc.steer * ent.AP_GoAroundSteer) > 0 then
                    score = score + 2.4
                end
            end

            -- Mild natural intersection choice when at an open crossroads or dead-end
            if (atIntersection or centerBrushClr < 160) and not goalPos then
                if arc.steer > 0.15 then
                    score = score + (ent.RoadTurnBias or 0) * 0.35
                elseif arc.steer < -0.15 then
                    score = score - (ent.RoadTurnBias or 0) * 0.35
                end
            end

            -- Prefer calm smooth steering over jerky hard turns!
            score = score - math.abs(arc.steer) * 0.85

            arcScores[idx] = score
            if score > bestScore then
                bestScore     = score
                bestSteer     = arc.steer
                bestDeg       = arc.deg
                bestClearFrac = effFrac
            end
        end

        -- Blend the winning arc with its close neighbours (within ~20 deg) instead of snapping to one of 11 fixed
        -- angles: smooth, continuous steering with no twitching. Arcs on the far side are never mixed in, so the
        -- car can't average two ways round an obstacle and drive straight into it.
        local wSum, sSum = 0, 0
        for idx, arc in ipairs(ARC_ANGLES) do
            local sc = arcScores[idx]
            if sc and math.abs(arc.deg - bestDeg) <= 22 and sc > bestScore - 2.2 then
                local w = math.exp((sc - bestScore) * 1.5)
                wSum = wSum + w
                sSum = sSum + w * arc.steer
            end
        end
        if wSum > 0 then bestSteer = sSum / wSum end

        -- Smooth direct pursuit steering when target is close & straight path is clear
        if goalPos and (not isFleeing) and goalDir and centerBrushClr > 200 then
            local noseYaw = nose:Angle().y
            local goalYaw = goalDir:Angle().y
            local yawDiff = math.AngleDifference(goalYaw, noseYaw)
            local directSteer = math.Clamp(yawDiff / 36, -1, 1)
            local distSq = pos:DistToSqr(goalPos)
            local blend = (distSq < (680 * 680)) and 0.78 or 0.45
            bestSteer = Lerp(blend, bestSteer, directSteer)
        end

        if math.abs(bestSteer) < 0.35 and curbPushSteer ~= 0 then
            bestSteer = math.Clamp(bestSteer + curbPushSteer * 0.45, -1, 1)
        end

        -- Record learned hazard ONLY for genuine solid world-brush dead-ends!
        if centerBrushClr < 55 and passableArcs <= 1 then
            TBMG_AUTOPILOT.RecordLearnedHazard(pos + nose * (prof.halfL + 40), nose, 2.0, now)
        end

        -- Look-ahead turn anticipation for turn signals!
        ent.UpcomingTurnDir = 0
        if hasRealRoads and not goalPos and TBMG_TRAFFIC and TBMG_TRAFFIC.ProbeRoadSurface then
            local _, roadFarAhead = TBMG_TRAFFIC.ProbeRoadSurface(pos + nose * 520, filterTbl)
            if (not roadFarAhead) or centerBrushClr < 190 then
                local _, roadAheadL = TBMG_TRAFFIC.ProbeRoadSurface(pos + nose * 360 - carRight * 230, filterTbl)
                local _, roadAheadR = TBMG_TRAFFIC.ProbeRoadSurface(pos + nose * 360 + carRight * 230, filterTbl)
                if roadAheadR and not roadAheadL then ent.UpcomingTurnDir = 2
                elseif roadAheadL and not roadAheadR then ent.UpcomingTurnDir = 1
                elseif bestSteer > 0.24 then ent.UpcomingTurnDir = 1
                elseif bestSteer < -0.24 then ent.UpcomingTurnDir = 2 end
            end
        end

        -- Something in the way well ahead: start easing round it now rather than at the last moment
        if not ent.AP_Avoid and not brushOnly and absSpd > 60 and not ent.AP_StopAtRed and not ent.AP_RoadShut then
            local look = math.Clamp(420 + absSpd * 1.2, 480, 900)
            local clear, obj = SweepBumperClearance(pos, nose, look, prof, filterTbl, MASK_SOLID, 0.8)
            if obj and clear > 70 and clear < look then
                local yes, rightOnly = Dodgeable(obj, nose, goalPos)
                local side = yes and PassSide(pos, nose, carRight, obj, rightOnly, prof, filterTbl, MASK_SOLID)
                if side then
                    ent.AP_Avoid = { obj = obj, side = side, fwd = nose, rt = carRight, deadline = now + 8 }
                end
            end
        end

        ent.AP_CachedPlan = {
            steer           = math.Clamp(bestSteer, -1, 1),
            bestClearFrac   = bestClearFrac,
            bestStaticClear = bestStaticClear,
            centerBrushClr  = centerBrushClr,
            passableArcs    = passableArcs,
        }
    end

    local plan = ent.AP_CachedPlan

    -- 6. Smooth Follow-Distance & Traffic Yielding behind moving vehicles/pedestrians
    local followCap, followBraking, stoppedClose = nil, false, false
    if (not brushOnly) and (not opts.ignoreTrafficYield) and TBMG_TRAFFIC and TBMG_TRAFFIC.ComputeTrafficFollowSpeed then
        followCap, followBraking, stoppedClose = TBMG_TRAFFIC.ComputeTrafficFollowSpeed(ent, pos, nose, baseMaxSpd)
    end
    local waitingBehindTraffic = (followCap ~= nil and followCap <= 18)

    -- 7. Compute Full-Speed Target Velocity with Predictive Static-Obstacle Braking!
    local cornerMult = Lerp(math.abs(plan.steer), 1.0, prof.corner / math.max(1, baseMaxSpd))
    local upCap      = ((ent.UpcomingTurnDir or 0) > 0 and not goalPos) and math.min(baseMaxSpd, 255) or baseMaxSpd
    local targetSpd  = math.min(baseMaxSpd, upCap) * cornerMult

    -- Closing in on a target that is off to the side or behind: slow down enough to swing round it
    -- (a real car can't turn tighter than its steering allows, so charging past it at full speed just circles it)
    if goalPos and (not isFleeing) then
        local gv = goalPos - pos
        gv.z = 0
        local gDist = gv:Length()
        if gDist < 650 then
            local off = math.abs(math.AngleDifference(gv:Angle().y, nose:Angle().y))
            if off > 40 then
                targetSpd = math.min(targetSpd, 110 + gDist * 0.4)
            end
        end
    end

    -- Stand-off: nose to nose with another driver, or stuck behind a car nobody is driving
    local stuckOn, facing
    if (not brushOnly) and (not redLightStop) and absSpd < 45 and immHit and immClear < 150 and IsValid(immEnt)
        and IsMovingTrafficEnt(immEnt) and not immEnt:IsPlayer() and not immEnt:IsNPC() and not ent.AP_RoadShut
        and not (goalPos and immEnt:WorldSpaceCenter():DistToSqr(goalPos) < 220 * 220) then
        local parked = IsParkedVehicle(immEnt)
        facing = (not parked) and NoseOf(immEnt):Dot(nose) < -0.5 and SpeedOf(immEnt) < 45
        if parked or facing then
            if ent.AP_StandObj ~= immEnt then ent.AP_StandObj, ent.AP_StandSince = immEnt, now end
            if now - ent.AP_StandSince >= (parked and PARKED_WAIT or STANDOFF_WAIT) then stuckOn = immEnt end
        else
            ent.AP_StandObj = nil
        end
    else
        ent.AP_StandObj = nil
    end
    local told = ent.AP_StandTold                -- the other one has started backing: so do we
    if told and (now - told.t > 3 or not IsValid(told.obj)) then told, ent.AP_StandTold = nil, nil end
    if told then stuckOn, facing = told.obj, false end

    if stuckOn and now >= (ent.AP_StandCooldown or 0) then
        local side = told and told.side
            or PassSide(pos, nose, carRight, stuckOn, false, prof, filterTbl, MASK_SOLID_BRUSHONLY) or 1
        ent.AP_StandTold, ent.AP_StandObj = nil, nil
        ent.AP_StandCooldown = now + 5
        if facing then stuckOn.AP_StandTold = { obj = ent, side = side, t = now } end   -- both keep to the same hand
        ent.AP_Avoid = { obj = stuckOn, side = side, fwd = nose, rt = carRight, deadline = now + 9 }

        if SweepBumperClearance(pos, -nose, 180, prof, filterTbl, solidMask, 0.84) >= 58 then
            ent.AP_RevSteer         = side == 1 and prof.maxRevSteer or -prof.maxRevSteer
            ent.AP_GoAroundSteer    = side == 1 and -0.85 or 0.85
            ent.AP_MinRev           = 1.3
            ent.AP_ReverseStart     = now
            ent.AP_ReverseUntil     = now + (prof.isArticulated and 2.4 or 1.9)
            ent.AP_RevCooldownUntil = now + 4.0
            ent.AP_LastProgressPos, ent.AP_LastProgressTime = pos, now
            return { steer = ent.AP_RevSteer, targetSpeed = -prof.revSpeed, isReversing = true, isBraking = false,
                     forcedSignal = 3, redLightStop = false, clearFrac = immFrac, shouldHonk = false }
        end
    end

    -- Passing something: steer for the gap beside it, and don't stop for the very thing we're going round
    local passSteer, passAlong
    if not redLightStop then passSteer, passAlong = AvoidSteer(ent, pos, nose, prof, now) end
    local passingIt = passSteer ~= nil and (not immHit or (immEnt == ent.AP_Avoid.obj and immClear > 25))
    if passingIt then followCap, followBraking, stoppedClose = nil, false, false end
    if passSteer then targetSpd = math.min(targetSpd, passAlong < 320 and 190 or 320) end

    -- ONLY brake when an obstacle is ACTUALLY detected in front of the front bumper!
    if immHit and (not immIsTraffic) and not passingIt then
        -- Brake at an even rate (about 6.5 m/s^2) so the car comes to rest right at the obstacle instead of
        -- hammering the brakes at the last moment: the speed that can still be stopped in the room left.
        local vSafe = math.sqrt(2 * 260 * math.max(0, immClear - 28))
        -- If already turning onto a clearly open arc, keep smooth cornering momentum!
        local turnEscape = (plan.bestStaticClear >= 195 and math.abs(plan.steer) > 0.30 and immClear > 28)
        local minCrawl   = turnEscape and 145 or 0
        targetSpd = math.min(targetSpd, math.max(vSafe, minCrawl))
    end

    if followCap ~= nil then
        targetSpd = math.min(targetSpd, followCap)
    end

    -- Smooth Red-Light Stopping (only on verified traffic lights!)
    local isBraking = followBraking or (targetSpd < (absSpd - 42))
    if redLightStop and redDist then
        if redDist <= 210 then
            targetSpd = 0
            isBraking = true
        elseif redDist <= 450 then
            -- even, gentle braking (about 5.8 m/s^2) all the way down to the stop line
            targetSpd = math.min(targetSpd, 40 + math.sqrt(2 * 230 * (redDist - 210)))
            isBraking = targetSpd < (absSpd - 20)
        end
    elseif isEmergency and redDist and redDist <= 320 then
        targetSpd = math.min(targetSpd, baseMaxSpd * 0.68)
    end

    -- 8. Conservative, Smart 3-Point Reverse & Go-Around Trigger
    --    NEVER triggers right after spawn, at red lights, or behind moving traffic!
    local spawnGraceDone = (now - (ent.AP_InitTime or now)) >= 2.0
    local movedDistSq    = pos:DistToSqr(ent.AP_LastProgressPos or pos)
    local stalledTooLong = false

    if (not spawnGraceDone) or redLightStop or waitingBehindTraffic or targetSpd < 70 then
        ent.AP_LastProgressPos  = pos
        ent.AP_LastProgressTime = now
    elseif movedDistSq >= (26 * 26) then
        ent.AP_LastProgressPos  = pos
        ent.AP_LastProgressTime = now
    elseif (now - (ent.AP_LastProgressTime or now)) >= 2.6 then
        stalledTooLong = true
    end

    local nearWall = spawnGraceDone and (not waitingBehindTraffic) and (not redLightStop)
        and immHit and (not immIsTraffic) and (immClear <= 70) and absSpd < 40
    if nearWall then ent.AP_BlockedSince = ent.AP_BlockedSince or now else ent.AP_BlockedSince = nil end

    local noseDeadBlocked = (spawnGraceDone
        and (not waitingBehindTraffic)
        and (not redLightStop)
        and immHit
        and (not immIsTraffic)
        and (immClear <= 32)
        and (plan.bestStaticClear < 82))
        or (nearWall and (now - ent.AP_BlockedSince) >= 0.8)

    if (noseDeadBlocked or stalledTooLong) and now >= (ent.AP_RevCooldownUntil or 0) then
        if plan.centerBrushClr < 60 then
            TBMG_AUTOPILOT.RecordLearnedHazard(pos + nose * (prof.halfL + 40), nose, 2.5, now)
        end

        local backClear = SweepBumperClearance(pos, -nose, 180, prof, filterTbl, solidMask, 0.84)
        local leftOpen  = SweepBumperClearance(pos, -carRight, 340, prof, filterTbl, solidMask, 0.88) / 340
        local rightOpen = SweepBumperClearance(pos,  carRight, 340, prof, filterTbl, solidMask, 0.88) / 340

        if TBMG_TRAFFIC and TBMG_TRAFFIC.ProbeRoadSurface then
            local _, roadL = TBMG_TRAFFIC.ProbeRoadSurface(pos - carRight * 220, filterTbl)
            local _, roadR = TBMG_TRAFFIC.ProbeRoadSurface(pos + carRight * 220, filterTbl)
            if roadL then leftOpen  = leftOpen + 0.55 end
            if roadR then rightOpen = rightOpen + 0.55 end
        end
        if goalPos then
            local gd = (goalPos - pos):GetNormalized()
            local sideDot = gd:Dot(carRight)
            if sideDot > 0.25 then rightOpen = rightOpen + 0.45
            elseif sideDot < -0.25 then leftOpen = leftOpen + 0.45 end
        end

        if backClear >= 58 then
            local wantNoseLeft = (leftOpen >= rightOpen)
            ent.AP_RevSteer         = wantNoseLeft and (-prof.maxRevSteer) or prof.maxRevSteer
            ent.AP_GoAroundSteer    = wantNoseLeft and 0.85 or -0.85
            ent.AP_ReverseStart     = now
            ent.AP_ReverseUntil     = now + (prof.isArticulated and 1.85 or 1.35)
            ent.AP_RevCooldownUntil = now + 4.0
            ent.AP_LastProgressPos  = pos
            ent.AP_LastProgressTime = now
            return {
                steer        = ent.AP_RevSteer,
                targetSpeed  = -prof.revSpeed,
                isReversing  = true,
                isBraking    = false,
                forcedSignal = 3,
                redLightStop = false,
                clearFrac    = immFrac,
                shouldHonk   = false,
            }
        else
            ent.AP_LastProgressPos  = pos
            ent.AP_LastProgressTime = now
            ent.AP_RevCooldownUntil = now + 2.5
        end
    end

    return {
        steer        = passSteer or plan.steer,
        targetSpeed  = math.max(0, targetSpd),
        isReversing  = false,
        isBraking    = isBraking,
        forcedSignal = 0,
        redLightStop = redLightStop,
        clearFrac    = math.min(immFrac, plan.bestClearFrac),
        shouldHonk   = (stoppedClose or ent.AP_StandObj ~= nil) and not redLightStop,
    }
end

-- ----------------------------------------------------------------------------
-- A DOT road block is a hard stop: nobody steers round the end of it
-- ----------------------------------------------------------------------------
local Plan = TBMG_AUTOPILOT.ComputeDriveCommand

function TBMG_AUTOPILOT.ComputeDriveCommand(ent, pos, nose, carRight, curFwdSpeed, opts)
    local shut
    if TBMG_DOT and TBMG_DOT.BlockAhead and not ent.IsDOTUnit and not (opts and opts.brushOnly) then
        shut = TBMG_DOT.BlockAhead(pos, nose, carRight)
    end
    if shut and shut < 260 then                         -- at the line: sit and wait, don't back up and try again
        ent.AP_LastProgressPos, ent.AP_LastProgressTime = pos, CurTime()
        return { steer = 0, targetSpeed = 0, isReversing = false, isBraking = true, forcedSignal = 0,
                 redLightStop = false, clearFrac = 0, shouldHonk = false }
    end
    ent.AP_RoadShut = shut ~= nil
    if shut then ent.AP_Avoid, ent.AP_StandTold = nil, nil end
    local cmd = Plan(ent, pos, nose, carRight, curFwdSpeed, opts)
    if shut and cmd and not cmd.isReversing then
        cmd.targetSpeed = math.min(cmd.targetSpeed, (shut - 190) * 1.2)
    end
    return cmd
end
