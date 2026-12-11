AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- ============================================================================
-- HUGE TWO-LEVEL HYDRA BOSS STOMACH (BOSS-ONLY!)
--   1. Primary Circular Upper Stomach (Spawn Chamber):
--        Center = (0, 0, 280), Radius = 230u (460u wide!), Height = 210u
--   2. Descending Circular Fleshy Tunnel (Walkable 26.565-deg slope!):
--        Runs from x = +215, z = 280  -->  x = +775, z = 0  (Length = 626u, Radius = 82u)
--   3. Colossal Deeper Lower Circular Stomach Cavern:
--        Center = (1020, 0, 0), Radius = 275u (550u wide!), Height = 250u
-- ============================================================================

local UPPER_CENTER  = Vector(0, 0, 280)
local UPPER_RADIUS  = 230
local UPPER_HEIGHT  = 210

local LOWER_CENTER  = Vector(1020, 0, 0)
local LOWER_RADIUS  = 275
local LOWER_HEIGHT  = 250

local TUNNEL_X0     = 215
local TUNNEL_X1     = 775
local TUNNEL_PITCH  = 26.565 -- atan2(280, 560): silky smooth walking both DOWN and UP!

local function CreateIsolatedPlate(owner, mdl, pos, ang)
    local wall = ents.Create("prop_physics")
    if not IsValid(wall) then return nil end

    wall:SetModel(mdl)
    wall:SetPos(pos)
    wall:SetAngles(ang)
    wall:Spawn()
    wall:Activate()

    wall:SetRenderMode(RENDERMODE_TRANSALPHA)
    wall:SetColor(Color(255, 255, 255, 0))
    wall:SetNoDraw(true)
    wall:DrawShadow(false)
    wall:SetCustomCollisionCheck(true)
    wall:SetNWBool("BG_IsStomachWall", true)
    wall:SetNWEntity("BG_StomachOwner", owner)
    wall.PhysgunDisabled = true
    wall.DoNotDuplicate  = true
    wall.BG_StomachWall  = owner

    local phys = wall:GetPhysicsObject()
    if IsValid(phys) then
        phys:SetMaterial("flesh")
        phys:EnableMotion(false)
        phys:Sleep()
    end
    return wall
end

function ENT:FindSafeChamberPos(fallbackPos)
    local skyCams = ents.FindByClass("sky_camera")
    local spawns  = ents.FindByClass("info_player_start")

    local function IsPocketClear(base, minGroundClear)
        local testPts = {
            base + Vector(0, 0, 280),
            base + Vector(0, 0, 500),
            base + Vector(1020, 0, 0),
            base + Vector(1020, 0, 260),
            base + Vector(500, 0, 140),
            base + Vector(-240, -240, 280),
            base + Vector(1290, 280, 20),
            base + Vector(1290, -280, 20),
        }
        for _, p in ipairs(testPts) do
            if not util.IsInWorld(p) then return false end
            for _, cam in ipairs(skyCams) do
                if IsValid(cam) and cam:GetPos():DistToSqr(p) < (3800 * 3800) then
                    return false
                end
            end
        end

        for _, cls in ipairs({ "ent_barnacle_stomach", "ent_barnacle_sand_stomach", "ent_barnacle_hydra_stomach" }) do
            for _, other in ipairs(ents.FindByClass(cls)) do
                if IsValid(other) and other ~= self and other:GetPos():DistToSqr(base) < (1500 * 1500) then
                    return false
                end
            end
        end

        -- Check open sky clearance over upper, tunnel, and lower footprints
        for _, checkOff in ipairs({ Vector(0, 0, 260), Vector(520, 0, 100), Vector(1020, 0, 0) }) do
            local p = base + checkOff
            local dTr = util.TraceLine({
                start  = p + Vector(0, 0, 20),
                endpos = p - Vector(0, 0, minGroundClear + 40),
                mask   = MASK_SOLID_BRUSHONLY,
            })
            if dTr.Hit and (p.z - dTr.HitPos.z) < minGroundClear then
                return false
            end
        end

        local hullUp = util.TraceHull({
            start  = base + Vector(0, 0, 250),
            endpos = base + Vector(0, 0, 510),
            mins   = Vector(-250, -250, 0),
            maxs   = Vector( 250,  250, 16),
            mask   = MASK_SOLID_BRUSHONLY,
        })
        if hullUp.Hit or hullUp.StartSolid then return false end

        local hullLow = util.TraceHull({
            start  = base + Vector(1020, 0, -20),
            endpos = base + Vector(1020, 0, 270),
            mins   = Vector(-295, -295, 0),
            maxs   = Vector( 295,  295, 16),
            mask   = MASK_SOLID_BRUSHONLY,
        })
        if hullLow.Hit or hullLow.StartSolid then return false end

        return true
    end

    local origins = { fallbackPos }
    for _, sp in ipairs(spawns) do
        if IsValid(sp) then origins[#origins + 1] = sp:GetPos() end
    end

    local offsets = {
        Vector(-450, 0, 0), Vector(-600, 400, 0), Vector(-600, -400, 0),
        Vector(0, 0, 0), Vector(-900, 0, 0), Vector(0, 700, 0), Vector(0, -700, 0),
    }

    for _, minClear in ipairs({ 900, 450, 180 }) do
        for _, orig in ipairs(origins) do
            for _, off in ipairs(offsets) do
                local probe = Vector(orig.x + off.x, orig.y + off.y, orig.z + 64)
                if util.IsInWorld(probe) then
                    local downTr = util.TraceLine({
                        start  = probe,
                        endpos = probe - Vector(0, 0, 2400),
                        mask   = MASK_SOLID_BRUSHONLY,
                    })
                    local groundZ = downTr.Hit and downTr.HitPos.z or orig.z
                    local upTr = util.TraceLine({
                        start  = Vector(probe.x, probe.y, groundZ + 64),
                        endpos = Vector(probe.x, probe.y, groundZ + 9000),
                        mask   = MASK_SOLID_BRUSHONLY,
                    })
                    local ceilZ = upTr.Hit and upTr.HitPos.z or (groundZ + 3200)
                    local maxZ  = ceilZ - 580
                    local minZ  = groundZ + minClear
                    if maxZ >= minZ then
                        local targetZ = math.Clamp(groundZ + math.max(minClear + 260, 1250), minZ, maxZ)
                        local cand = Vector(probe.x, probe.y, targetZ)
                        if IsPocketClear(cand, minClear) then
                            return cand
                        end
                    end
                end
            end
        end
    end

    return fallbackPos + Vector(-400, 0, 850)
end

function ENT:Initialize()
    self.Walls = {}
    self.DoNotDuplicate  = true
    self.PhysgunDisabled = true

    self:SetModel("models/hunter/misc/sphere375x375.mdl")
    self:SetSolid(SOLID_NONE)
    self:SetMoveType(MOVETYPE_NONE)
    self:DrawShadow(false)

    self:SetIsChewing(false)
    self:SetConvulseEnd(0)

    local c = self:GetPos()
    local function AddPlate(mdl, localPos, ang)
        local w = CreateIsolatedPlate(self, mdl, c + localPos, ang)
        if IsValid(w) then
            self.Walls[#self.Walls + 1] = w
        end
    end

    -- ========================================================================
    -- 1. PRIMARY CIRCULAR UPPER STOMACH (Radius 230u, z = 280 .. 490)
    -- ========================================================================
    for _, ox in ipairs({ -118, 118 }) do
        for _, oy in ipairs({ -118, 118 }) do
            AddPlate("models/hunter/plates/plate5x5.mdl", UPPER_CENTER + Vector(ox, oy, -2), Angle(0, 0, 0))
            AddPlate("models/hunter/plates/plate5x5.mdl", UPPER_CENTER + Vector(ox, oy, UPPER_HEIGHT + 2), Angle(0, 0, 0))
        end
    end

    -- 12-sided circular fleshy upper wall ring (leaves angle 0 / +X wide open for circular tunnel mouth!)
    for i = 0, 11 do
        local deg = i * 30
        local rad = math.rad(deg)
        if i == 0 then
            -- Upper lintel plate ONLY above the circular tunnel entrance (opening is 150u tall x 155u wide!)
            AddPlate("models/hunter/plates/plate3x3.mdl", UPPER_CENTER + Vector(UPPER_RADIUS + 4, 0, 185), Angle(90, 0, 0))
        else
            local wx = math.cos(rad) * (UPPER_RADIUS + 4)
            local wy = math.sin(rad) * (UPPER_RADIUS + 4)
            AddPlate("models/hunter/plates/plate3x3.mdl", UPPER_CENTER + Vector(wx, wy, 70),  Angle(90, deg, 0))
            AddPlate("models/hunter/plates/plate3x3.mdl", UPPER_CENTER + Vector(wx, wy, 175), Angle(90, deg, 0))
        end
    end

    -- ========================================================================
    -- 2. DESCENDING CIRCULAR FLESHY TUNNEL (x = 215..775, z = 280..0, walkable 26.565 deg!)
    -- ========================================================================
    -- 4 tiled sloped tube segments (each ~170u long along the slope) forming a sealed 360-deg tube!
    local segCount = 4
    local radPitch = math.rad(TUNNEL_PITCH)
    local cosP, sinP = math.cos(radPitch), math.sin(radPitch)
    local upNormal = Vector(sinP, 0, cosP) -- Perpendicular "up" inside the sloped circular tunnel

    for s = 0, segCount - 1 do
        local frac = (s + 0.5) / segCount
        local tx = Lerp(frac, TUNNEL_X0, TUNNEL_X1)
        local tz = Lerp(frac, UPPER_CENTER.z, LOWER_CENTER.z)
        local segCenter = Vector(tx, 0, tz)

        -- Walkable sloped bottom floor (wide enough to seal cleanly against lower walls)
        AddPlate("models/hunter/plates/plate4x4.mdl", segCenter - upNormal * 2, Angle(TUNNEL_PITCH, 0, 0))
        -- Sloped arched top ceiling (+150u perpendicular above tunnel floor)
        AddPlate("models/hunter/plates/plate4x4.mdl", segCenter + upNormal * 150, Angle(TUNNEL_PITCH, 0, 0))
        -- Left & Right circular-angled tunnel side walls (radius 82u)
        AddPlate("models/hunter/plates/plate4x4.mdl", segCenter + upNormal * 74 + Vector(0,  82, 0), Angle(TUNNEL_PITCH, 0, 90))
        AddPlate("models/hunter/plates/plate4x4.mdl", segCenter + upNormal * 74 + Vector(0, -82, 0), Angle(TUNNEL_PITCH, 0, 90))
    end

    -- ========================================================================
    -- 3. COLOSSAL DEEPER LOWER CIRCULAR STOMACH CAVERN (Center x=1020, Radius 275u, z = 0..250)
    -- ========================================================================
    for _, ox in ipairs({ -190, 0, 190 }) do
        for _, oy in ipairs({ -190, 0, 190 }) do
            AddPlate("models/hunter/plates/plate4x4.mdl", LOWER_CENTER + Vector(ox, oy, -2), Angle(0, 0, 0))
            AddPlate("models/hunter/plates/plate4x4.mdl", LOWER_CENTER + Vector(ox, oy, LOWER_HEIGHT + 2), Angle(0, 0, 0))
        end
    end

    -- 12-sided colossal lower cavern wall ring (leaves angle 180 / -X wide open where circular tunnel arrives!)
    for i = 0, 11 do
        local deg = i * 30
        local rad = math.rad(deg)
        if i == 6 then
            -- Upper lintel ONLY above tunnel entry into lower stomach
            AddPlate("models/hunter/plates/plate4x4.mdl", LOWER_CENTER + Vector(-(LOWER_RADIUS + 4), 0, 215), Angle(90, 180, 0))
        else
            local wx = math.cos(rad) * (LOWER_RADIUS + 4)
            local wy = math.sin(rad) * (LOWER_RADIUS + 4)
            AddPlate("models/hunter/plates/plate4x4.mdl", LOWER_CENTER + Vector(wx, wy, 90),  Angle(90, deg, 0))
            AddPlate("models/hunter/plates/plate4x4.mdl", LOWER_CENTER + Vector(wx, wy, 195), Angle(90, deg, 0))
        end
    end
end

function ENT:GetSpawnPoint(slotOffset)
    local off = slotOffset or 0
    if off == 0 then
        -- Players spawn cleanly inside the Primary Circular Upper Stomach facing the glowing circular tunnel!
        return self:GetPos() + UPPER_CENTER + Vector(-105, 0, 14)
    end
    -- Spread up to 90 swallowed NPCs across BOTH the Upper Primary Circular Stomach & Deeper Lower Stomach!
    local inLower = (off % 2 == 0)
    local ang = off * 2.39996 -- Golden angle distribution (zero stacking!)
    if inLower then
        local rad = 30 + ((off * 19) % 190)
        return self:GetPos() + LOWER_CENTER + Vector(math.cos(ang) * rad, math.sin(ang) * rad, 14)
    else
        local rad = 28 + ((off * 17) % 145)
        return self:GetPos() + UPPER_CENTER + Vector(math.cos(ang) * rad, math.sin(ang) * rad, 14)
    end
end

--- Returns exact walkable fleshy floor Z for any local (x,y) inside the 2-level Hydra Stomach!
function ENT:GetExploreFloorZ(relPos)
    if relPos.x <= TUNNEL_X0 then
        return UPPER_CENTER.z + 2
    elseif relPos.x >= TUNNEL_X1 then
        return LOWER_CENTER.z + 2
    else
        local t = math.Clamp((relPos.x - TUNNEL_X0) / math.max(1, TUNNEL_X1 - TUNNEL_X0), 0, 1)
        return Lerp(t, UPPER_CENTER.z, LOWER_CENTER.z) + 2
    end
end

--- Builds a clean multi-step exploration path (Upper Circular Stomach <-> Circular Tunnel <-> Deeper Lower Cavern!)
--- so swallowed NPCs actively wander around BOTH levels and walk right down the circular tunnel!
function ENT:PickExplorePath(curLocalPos)
    local inUpper = (curLocalPos.x < 340)
    local inLower = (curLocalPos.x > 700)

    local function RandomUpperPt()
        local a = math.Rand(0, math.pi * 2)
        local r = math.Rand(32, UPPER_RADIUS - 55)
        return Vector(UPPER_CENTER.x + math.cos(a) * r, UPPER_CENTER.y + math.sin(a) * r, UPPER_CENTER.z + 2)
    end
    local function RandomLowerPt()
        local a = math.Rand(0, math.pi * 2)
        local r = math.Rand(36, LOWER_RADIUS - 62)
        return Vector(LOWER_CENTER.x + math.cos(a) * r, LOWER_CENTER.y + math.sin(a) * r, LOWER_CENTER.z + 2)
    end

    -- 45% chance to travel through the circular tunnel to explore the other chamber!
    if inUpper and math.random() < 0.48 then
        local dest = RandomLowerPt()
        return {
            Vector(UPPER_CENTER.x + 175, math.Rand(-26, 26), UPPER_CENTER.z + 2),
            Vector(TUNNEL_X0 + 18,       math.Rand(-22, 22), UPPER_CENTER.z + 2),
            Vector(TUNNEL_X1 + 25,       math.Rand(-22, 22), LOWER_CENTER.z + 2),
            dest,
        }
    elseif inLower and math.random() < 0.35 then
        local dest = RandomUpperPt()
        return {
            Vector(TUNNEL_X1 + 25,       math.Rand(-22, 22), LOWER_CENTER.z + 2),
            Vector(TUNNEL_X0 + 18,       math.Rand(-22, 22), UPPER_CENTER.z + 2),
            Vector(UPPER_CENTER.x + 150, math.Rand(-28, 28), UPPER_CENTER.z + 2),
            dest,
        }
    elseif inUpper then
        return { RandomUpperPt() }
    elseif inLower then
        return { RandomLowerPt() }
    else
        -- Currently mid-tunnel -> finish walking down into Deeper Lower Cavern!
        return {
            Vector(TUNNEL_X1 + 25, math.Rand(-20, 20), LOWER_CENTER.z + 2),
            RandomLowerPt(),
        }
    end
end

function ENT:ConfinePlayer(ply)
    if not IsValid(ply) then return end
    local c = self:GetPos()
    local rel = ply:GetPos() - c

    -- Check 1: Inside Primary Circular Upper Stomach
    local dUp = Vector(rel.x - UPPER_CENTER.x, rel.y - UPPER_CENTER.y, 0):Length()
    if dUp <= (UPPER_RADIUS + 34) and rel.z >= (UPPER_CENTER.z - 28) and rel.z <= (UPPER_CENTER.z + UPPER_HEIGHT + 24) then
        return
    end

    -- Check 2: Inside Descending Circular Fleshy Tunnel
    if rel.x >= (TUNNEL_X0 - 45) and rel.x <= (TUNNEL_X1 + 65) and math.abs(rel.y) <= 102 then
        local t = math.Clamp((rel.x - TUNNEL_X0) / math.max(1, TUNNEL_X1 - TUNNEL_X0), 0, 1)
        local floorZ = Lerp(t, UPPER_CENTER.z, LOWER_CENTER.z)
        if rel.z >= (floorZ - 48) and rel.z <= (floorZ + 195) then
            return
        end
    end

    -- Check 3: Inside Colossal Deeper Lower Circular Stomach Cavern
    local dLow = Vector(rel.x - LOWER_CENTER.x, rel.y - LOWER_CENTER.y, 0):Length()
    if dLow <= (LOWER_RADIUS + 34) and rel.z >= -32 and rel.z <= (LOWER_HEIGHT + 24) then
        return
    end

    -- Fell completely outside the entire 2-level Hydra stomach -> rescue cleanly to Upper Primary Stomach!
    ply:SetPos(self:GetSpawnPoint(0))
    ply:SetVelocity(Vector(0, 0, 0))
end

function ENT:SetChewing(active)
    self:SetIsChewing(active == true)
end

function ENT:PulseConvulsion()
    self:SetConvulseEnd(CurTime() + 0.38)
end

function ENT:OnRemove()
    for _, w in ipairs(self.Walls or {}) do
        if IsValid(w) then w:Remove() end
    end
    self.Walls = {}
end

function ENT:UpdateTransmitState()
    return TRANSMIT_ALWAYS
end
