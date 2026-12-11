AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

local TUBE_HALF_X    = 106 -- Curvy S-bend horizontal span: X in [-106, +106]
local TUBE_HALF_Y    = 46  -- Tight claustrophobic digestive tube width: Y in [-46, +46] (92u wide!)
local TUBE_HEIGHT    = 428 -- Total vertical height of curvy digestive tract
local TOP_ZONE_MIN_Z = 316 -- Must physically climb back up to the Top Right-Turn Throat (Z >= 316) to punch & escape!

--- Places the stomach HIGH UP in the playable map's open sky (1400-2400u above ground!),
--- tracing straight up from playable map coordinates so it NEVER spawns inside a 3D Skybox
--- room or anywhere near grass/terrain displacements!
function ENT:FindSafeChamberPos(fallbackPos)
    local skyCams = ents.FindByClass("sky_camera")
    local spawns  = ents.FindByClass("info_player_start")

    local function IsHighSkyPocketClear(center, minGroundClearance)
        if not util.IsInWorld(center) then return false end
        if not util.IsInWorld(center + Vector(0, 0, TUBE_HEIGHT)) then return false end

        -- Strictly stay FAR away from any 3D Skybox `sky_camera`!
        for _, cam in ipairs(skyCams) do
            if IsValid(cam) and cam:GetPos():DistToSqr(center) < (4000 * 4000) then
                return false
            end
        end

        -- Avoid overlapping other stomachs
        for _, cls in ipairs({ "ent_barnacle_stomach", "ent_barnacle_sand_stomach" }) do
            for _, other in ipairs(ents.FindByClass(cls)) do
                if IsValid(other) and other ~= self and other:GetPos():DistToSqr(center) < (680 * 680) then
                    return false
                end
            end
        end

        -- Check downward clearance from center + all 4 corners so NO grass/hill/roof ever pokes inside!
        local halfX, halfY = TUBE_HALF_X + 26, TUBE_HALF_Y + 26
        local pts = {
            Vector(0, 0, 0),
            Vector( halfX,  halfY, 0),
            Vector(-halfX,  halfY, 0),
            Vector( halfX, -halfY, 0),
            Vector(-halfX, -halfY, 0),
        }
        for _, off in ipairs(pts) do
            local p = center + off
            if not util.IsInWorld(p) or not util.IsInWorld(p + Vector(0, 0, TUBE_HEIGHT)) then
                return false
            end
            local dTr = util.TraceLine({
                start  = p + Vector(0, 0, 20),
                endpos = p - Vector(0, 0, minGroundClearance + 40),
                mask   = MASK_SOLID_BRUSHONLY,
            })
            if dTr.Hit and (p.z - dTr.HitPos.z) < minGroundClearance then
                return false
            end
        end

        -- Full 3D swept hull check confirming 100% empty air
        local hullTr = util.TraceHull({
            start  = center - Vector(0, 0, 50),
            endpos = center + Vector(0, 0, TUBE_HEIGHT + 50),
            mins   = Vector(-halfX, -halfY, 0),
            maxs   = Vector( halfX,  halfY, 16),
            mask   = MASK_SOLID_BRUSHONLY,
        })
        return (not hullTr.Hit) and (not hullTr.StartSolid) and (not hullTr.AllSolid)
    end

    -- Build candidate playable-map columns (never random world-bounds that might land in the 3D Skybox!)
    local origins = { fallbackPos }
    for _, sp in ipairs(spawns) do
        if IsValid(sp) then origins[#origins + 1] = sp:GetPos() end
    end

    local probeOffsets = {
        Vector(0, 0, 0),
        Vector(360, 0, 0), Vector(-360, 0, 0), Vector(0, 360, 0), Vector(0, -360, 0),
        Vector(760, 520, 0), Vector(-760, 520, 0), Vector(760, -520, 0), Vector(-760, -520, 0),
        Vector(1200, 0, 0), Vector(-1200, 0, 0), Vector(0, 1200, 0), Vector(0, -1200, 0),
    }

    -- Pass 1: Lift HIGH into playable sky (>= 1200u clear air above ground/grass!)
    -- Pass 2: Medium-high playable sky (>= 650u clear air) for shorter maps
    for _, minClear in ipairs({ 1200, 650, 260 }) do
        for _, base in ipairs(origins) do
            for _, off in ipairs(probeOffsets) do
                local col = Vector(base.x + off.x, base.y + off.y, base.z + 64)
                if util.IsInWorld(col) then
                    local downTr = util.TraceLine({
                        start  = col,
                        endpos = col - Vector(0, 0, 2000),
                        mask   = MASK_SOLID_BRUSHONLY,
                    })
                    local groundZ = downTr.Hit and downTr.HitPos.z or base.z
                    local upTr = util.TraceLine({
                        start  = Vector(col.x, col.y, groundZ + 64),
                        endpos = Vector(col.x, col.y, groundZ + 9000),
                        mask   = MASK_SOLID_BRUSHONLY,
                    })
                    local ceilZ = upTr.Hit and upTr.HitPos.z or (groundZ + 3200)
                    local maxZ  = ceilZ - (TUBE_HEIGHT + 160)
                    local minZ  = groundZ + minClear
                    if maxZ >= minZ then
                        local targetZ = math.Clamp(groundZ + math.max(minClear + 320, 1650), minZ, maxZ)
                        local cand = Vector(col.x, col.y, targetZ)
                        if IsHighSkyPocketClear(cand, minClear) then
                            return cand
                        end
                    end
                end
            end
        end
    end

    return fallbackPos + Vector(0, 0, 900)
end

local function CreateIsolatedPlate(owner, pos, ang, mdl)
    local wall = ents.Create("prop_physics")
    if not IsValid(wall) then return nil end

    wall:SetModel(mdl or "models/hunter/plates/plate5x5.mdl")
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

function ENT:Initialize()
    self.Walls           = {}
    self.IsSandStomach   = true
    self.DoNotDuplicate  = true
    self.PhysgunDisabled = true

    self:SetModel("models/hunter/misc/sphere375x375.mdl")
    self:SetSolid(SOLID_NONE)
    self:SetMoveType(MOVETYPE_NONE)
    self:DrawShadow(false)

    self:SetIsChewing(false)
    self:SetConvulseEnd(0)

    local c = self:GetPos()

    --[[
        EXACT CURVY TIGHT-TUBE S-BEND DIGESTIVE TRACT (X in [-106, +106], Y in [-46, +46], Z in [0, 428]):
          1. Top Entry (-66, 0, 334) -> turns RIGHT (+X) ~6ft along Tier 3 (Z=324, X=[-106..+36]) -> drops DOWN at X=[+36..+106]
             (with climbable fleshy step ledge at X=+82, Z=272)
          2. Curves BACK LEFT (-X) right underneath on Tier 2 (Z=218, X=[-36..+106]) -> drops DOWN & LEFT at X=[-106..-36]
             (with climbable fleshy step ledge at X=-82, Z=164)
          3. Curves BACK RIGHT (+X) right underneath on Tier 1 (Z=112, X=[-106..-10]) -> MIDWAY DROP DOWN into Stomach Acid (Z=0)!
             (with climbable fleshy step ledge at X=+16, Z=58 to climb back out of the acid pit!)
    --]]
    local defs = {
        -- Outer Tight Tubular Shell (sealed walls, floor, ceiling)
        { c + Vector(0, 0, -2),                 Angle(0, 0, 0),   "models/hunter/plates/plate5x5.mdl" }, -- Bottom acid floor (Z=0)
        { c + Vector(0, 0, TUBE_HEIGHT),        Angle(0, 0, 0),   "models/hunter/plates/plate5x5.mdl" }, -- Top ceiling (Z=428)
        { c + Vector(0,  TUBE_HALF_Y, 114),     Angle(90, 90, 0), "models/hunter/plates/plate5x5.mdl" }, -- +Y Tight Wall (lower)
        { c + Vector(0,  TUBE_HALF_Y, 326),     Angle(90, 90, 0), "models/hunter/plates/plate5x5.mdl" }, -- +Y Tight Wall (upper)
        { c + Vector(0, -TUBE_HALF_Y, 114),     Angle(90, 90, 0), "models/hunter/plates/plate5x5.mdl" }, -- -Y Tight Wall (lower)
        { c + Vector(0, -TUBE_HALF_Y, 326),     Angle(90, 90, 0), "models/hunter/plates/plate5x5.mdl" }, -- -Y Tight Wall (upper)
        { c + Vector( TUBE_HALF_X, 0, 114),     Angle(90, 0, 0),  "models/hunter/plates/plate5x5.mdl" }, -- +X Right Wall (lower)
        { c + Vector( TUBE_HALF_X, 0, 326),     Angle(90, 0, 0),  "models/hunter/plates/plate5x5.mdl" }, -- +X Right Wall (upper)
        { c + Vector(-TUBE_HALF_X, 0, 114),     Angle(90, 0, 0),  "models/hunter/plates/plate5x5.mdl" }, -- -X Left Wall (lower)
        { c + Vector(-TUBE_HALF_X, 0, 326),     Angle(90, 0, 0),  "models/hunter/plates/plate5x5.mdl" }, -- -X Left Wall (upper)

        -- Standable S-Bend Platforms & Climb-Back Fleshy Ledges!
        { c + Vector(-35, 0, 324),              Angle(0, 90, 0),  "models/hunter/plates/plate2x3.mdl" }, -- Tier 3: Top Throat -> Turns RIGHT (+X)
        { c + Vector( 82, 0, 272),              Angle(0, 0, 0),   "models/hunter/plates/plate1x2.mdl" }, -- Right Chute Step Ledge (climb back to Tier 3!)
        { c + Vector( 35, 0, 218),              Angle(0, 90, 0),  "models/hunter/plates/plate2x3.mdl" }, -- Tier 2: Curves BACK LEFT underneath Tier 3
        { c + Vector(-82, 0, 164),              Angle(0, 0, 0),   "models/hunter/plates/plate1x2.mdl" }, -- Left Chute Step Ledge (climb back to Tier 2!)
        { c + Vector(-58, 0, 112),              Angle(0, 0, 0),   "models/hunter/plates/plate2x2.mdl" }, -- Tier 1: Curves RIGHT underneath -> Midway Drop to Acid!
        { c + Vector( 16, 0,  58),              Angle(0, 0, 0),   "models/hunter/plates/plate1x2.mdl" }, -- Acid Pit Climb-Out Step Ledge (climb back to Tier 1!)
    }

    for _, d in ipairs(defs) do
        local w = CreateIsolatedPlate(self, d[1], d[2], d[3])
        if IsValid(w) then
            self.Walls[#self.Walls + 1] = w
        end
    end
end

--- Starts swallowed players at the TOP ENTRY facing RIGHT (+X) down the first 5-6ft bend!
function ENT:GetSpawnPoint(slotOffset)
    local off = slotOffset or 0
    return self:GetPos() + Vector(-66 + (off % 2) * 14, (off % 3 - 1) * 10, 336)
end

--- Returns 0.0 at Top Throat (Tier 3, Z>=324) -> 1.0 at Bottom Acid Pit (Z<=24).
function ENT:GetDepthFraction(ply)
    if not IsValid(ply) then return 0 end
    local relZ = ply:GetPos().z - self:GetPos().z
    return math.Clamp(1.0 - ((relZ - 16) / 316), 0, 1)
end

--- Exact depth-scaling damage: 5 at top -> 6 -> 7 -> 8 -> 9 -> 10 at bottom acid pit!
function ENT:GetDepthDamage(ply)
    local frac = self:GetDepthFraction(ply)
    return math.Clamp(5 + math.floor(frac * 5.99), 5, 10)
end

--- True ONLY when player is physically up on the Top Entry Throat Platform (Tier 3, Z >= 316)!
function ENT:IsInTopEscapeZone(ply)
    if not IsValid(ply) then return false end
    local relZ = ply:GetPos().z - self:GetPos().z
    return relZ >= TOP_ZONE_MIN_Z
end

--- Returns gentle peristaltic slide push direction along the curvy digestive tract!
function ENT:GetPeristalsisPush(ply)
    if not IsValid(ply) then return Vector(0, 0, 0) end
    local relZ = ply:GetPos().z - self:GetPos().z
    if relZ >= 312 then
        return Vector(22, 0, 0)   -- Tier 3: slowly urges you RIGHT (+X) toward the first drop!
    elseif relZ >= 205 then
        return Vector(-24, 0, 0)  -- Tier 2: slowly urges you BACK LEFT (-X) underneath!
    elseif relZ >= 100 then
        return Vector(24, 0, 0)   -- Tier 1: slowly urges you RIGHT (+X) toward the midway acid drop!
    end
    return Vector(0, 0, 0)        -- Bottom acid pit: churning acid!
end

function ENT:ConfinePlayer(ply)
    if not IsValid(ply) then return end
    local c = self:GetPos()
    local p = ply:GetPos()
    if math.abs(p.x - c.x) > (TUBE_HALF_X + 18) or math.abs(p.y - c.y) > (TUBE_HALF_Y + 18)
        or p.z < (c.z - 22) or p.z > (c.z + TUBE_HEIGHT + 18)
    then
        local safeX = math.Clamp(p.x, c.x - TUBE_HALF_X + 20, c.x + TUBE_HALF_X - 20)
        local safeY = math.Clamp(p.y, c.y - TUBE_HALF_Y + 20, c.y + TUBE_HALF_Y - 20)
        local safeZ = math.Clamp(p.z, c.z + 14, c.z + TUBE_HEIGHT - 82)
        ply:SetPos(Vector(safeX, safeY, safeZ))
        ply:SetVelocity(Vector(0, 0, 0))
    end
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
