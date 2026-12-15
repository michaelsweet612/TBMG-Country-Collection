AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- ============================================================================
-- ANGEL'S CUSTOM ANATOMICAL J-SHAPED HUMAN-STYLE STOMACH CHAMBER
--   • Completely separate from `ent_barnacle_stomach`!
--   • Spacious curved J-shaped walkable basin (Esophagus -> Fundus -> Corpus
--     -> Pyloric Antrum) with smooth longitudinal mucosal rugae folds.
--   • Isolated in high open sky via ShouldCollide so outsiders never bump
--     into it or see it!
-- ============================================================================

local CHAMBER_RX     = 88
local CHAMBER_RY     = 62
local CHAMBER_HEIGHT = 122

function ENT:FindSafeChamberPos(fallbackPos)
    local skyCams = ents.FindByClass("sky_camera")
    local spawns  = ents.FindByClass("info_player_start")

    local function IsHighSkyPocketClear(center, minGroundClearance)
        if not util.IsInWorld(center) then return false end
        if not util.IsInWorld(center + Vector(0, 0, CHAMBER_HEIGHT)) then return false end

        for _, cam in ipairs(skyCams) do
            if IsValid(cam) and cam:GetPos():DistToSqr(center) < (4000 * 4000) then
                return false
            end
        end

        for _, cls in ipairs({ "ent_barnacle_stomach", "ent_barnacle_sand_stomach", "ent_barnacle_hydra_stomach", "ent_angel_stomach", "ent_tbmg_dragon_stomach" }) do
            for _, other in ipairs(ents.FindByClass(cls)) do
                if IsValid(other) and other ~= self and other:GetPos():DistToSqr(center) < (740 * 740) then
                    return false
                end
            end
        end

        local halfW = CHAMBER_RX + 36
        local pts = {
            Vector(0, 0, 0),
            Vector( halfW,  halfW, 0),
            Vector(-halfW,  halfW, 0),
            Vector( halfW, -halfW, 0),
            Vector(-halfW, -halfW, 0),
        }
        for _, off in ipairs(pts) do
            local p = center + off
            if not util.IsInWorld(p) or not util.IsInWorld(p + Vector(0, 0, CHAMBER_HEIGHT)) then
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

        local hullTr = util.TraceHull({
            start  = center - Vector(0, 0, 50),
            endpos = center + Vector(0, 0, CHAMBER_HEIGHT + 50),
            mins   = Vector(-halfW, -halfW, 0),
            maxs   = Vector( halfW,  halfW, 16),
            mask   = MASK_SOLID_BRUSHONLY,
        })
        return (not hullTr.Hit) and (not hullTr.StartSolid) and (not hullTr.AllSolid)
    end

    local origins = { fallbackPos }
    for _, sp in ipairs(spawns) do
        if IsValid(sp) then origins[#origins + 1] = sp:GetPos() end
    end

    local probeOffsets = {
        Vector(0, 0, 0),
        Vector(420, 0, 0), Vector(-420, 0, 0), Vector(0, 420, 0), Vector(0, -420, 0),
        Vector(820, 560, 0), Vector(-820, 560, 0), Vector(820, -560, 0), Vector(-820, -560, 0),
        Vector(1280, 0, 0), Vector(-1280, 0, 0), Vector(0, 1280, 0), Vector(0, -1280, 0),
    }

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
                    local maxZ  = ceilZ - (CHAMBER_HEIGHT + 160)
                    local minZ  = groundZ + minClear
                    if maxZ >= minZ then
                        local targetZ = math.Clamp(groundZ + math.max(minClear + 360, 1750), minZ, maxZ)
                        local cand = Vector(col.x, col.y, targetZ)
                        if IsHighSkyPocketClear(cand, minClear) then
                            return cand
                        end
                    end
                end
            end
        end
    end

    return fallbackPos + Vector(0, 0, 950)
end

local function CreateIsolatedPlate(owner, pos, ang)
    local wall = ents.Create("prop_physics")
    if not IsValid(wall) then return nil end

    wall:SetModel("models/hunter/plates/plate6x6.mdl")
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
    self.DoNotDuplicate  = true
    self.PhysgunDisabled = true

    self:SetModel("models/hunter/misc/sphere375x375.mdl")
    self:SetSolid(SOLID_NONE)
    self:SetMoveType(MOVETYPE_NONE)
    self:DrawShadow(false)

    self:SetIsChewing(false)
    self:SetConvulseEnd(0)

    local c  = self:GetPos()
    local rx = CHAMBER_RX
    local ry = CHAMBER_RY
    local h  = CHAMBER_HEIGHT

    local defs = {
        { c + Vector(0, 0, -2),          Angle(0, 0, 0)   }, -- Soft curved floor
        { c + Vector(0, 0, h),           Angle(0, 0, 0)   }, -- Ceiling
        { c + Vector( rx, 0, h * 0.5),   Angle(90, 0, 0)  }, -- +X Pyloric end wall
        { c + Vector(-rx, 0, h * 0.5),   Angle(90, 0, 0)  }, -- -X Fundus end wall
        { c + Vector(0,  ry, h * 0.5),   Angle(90, 90, 0) }, -- +Y Lesser curvature wall
        { c + Vector(0, -ry, h * 0.5),   Angle(90, 90, 0) }, -- -Y Greater curvature wall
    }

    for _, d in ipairs(defs) do
        local w = CreateIsolatedPlate(self, d[1], d[2])
        if IsValid(w) then
            self.Walls[#self.Walls + 1] = w
        end
    end
end

function ENT:GetSpawnPoint(slotOffset)
    local off = slotOffset or 0
    local ang = off * 2.1
    local rad = (off > 0) and math.min(48, 22 + off * 7) or 0
    return self:GetPos() + Vector(-12 + math.cos(ang) * rad, -8 + math.sin(ang) * rad, 12)
end

function ENT:GetExploreFloorZ()
    return 6
end

function ENT:PickExplorePath()
    local x = math.Rand(-62, 62)
    local y = math.Rand(-38, 38)
    return { Vector(x, y, 6) }
end

function ENT:ConfinePlayer(ply)
    if not IsValid(ply) then return end
    local c = self:GetPos()
    local p = ply:GetPos()
    local dx, dy = p.x - c.x, p.y - c.y
    if math.abs(dx) > (CHAMBER_RX + 14) or math.abs(dy) > (CHAMBER_RY + 14) or p.z < (c.z - 22) or p.z > (c.z + CHAMBER_HEIGHT + 16) then
        ply:SetPos(self:GetSpawnPoint(0))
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
