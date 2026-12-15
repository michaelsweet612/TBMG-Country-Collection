AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

local STOMACH_RADIUS = 116
local STOMACH_HEIGHT = 160
local AllocatedStomachIndex = 0

--- Places the stomach HIGH UP in the playable map's open sky (1400-2400u above ground!),
--- tracing straight up from playable map coordinates so it NEVER spawns inside a 3D Skybox
--- room or anywhere near grass/terrain displacements!
function ENT:FindSafeChamberPos(fallbackPos)
    AllocatedStomachIndex = AllocatedStomachIndex + 1
    local skyCams = ents.FindByClass("sky_camera")
    local spawns  = ents.FindByClass("info_player_start")

    local function IsHighSkyPocketClear(center, minGroundClearance)
        if not util.IsInWorld(center) then return false end
        if not util.IsInWorld(center + Vector(0, 0, STOMACH_HEIGHT)) then return false end

        -- Strictly stay FAR away from any 3D Skybox `sky_camera`!
        for _, cam in ipairs(skyCams) do
            if IsValid(cam) and cam:GetPos():DistToSqr(center) < (4000 * 4000) then
                return false
            end
        end

        -- Never overlap another Plant, Sand, Hydra, or Angel stomach
        for _, cls in ipairs({ "ent_barnacle_stomach", "ent_barnacle_sand_stomach", "ent_barnacle_hydra_stomach", "ent_angel_stomach", "ent_tbmg_dragon_stomach" }) do
            for _, other in ipairs(ents.FindByClass(cls)) do
                if IsValid(other) and other ~= self and other:GetPos():DistToSqr(center) < (680 * 680) then
                    return false
                end
            end
        end

        -- Check downward clearance from center + all 4 corners so NO grass/hill/roof ever pokes inside!
        local halfW = STOMACH_RADIUS + 30
        local pts = {
            Vector(0, 0, 0),
            Vector( halfW,  halfW, 0),
            Vector(-halfW,  halfW, 0),
            Vector( halfW, -halfW, 0),
            Vector(-halfW, -halfW, 0),
        }
        for _, off in ipairs(pts) do
            local p = center + off
            if not util.IsInWorld(p) or not util.IsInWorld(p + Vector(0, 0, STOMACH_HEIGHT)) then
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
            endpos = center + Vector(0, 0, STOMACH_HEIGHT + 50),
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
        Vector(360, 0, 0), Vector(-360, 0, 0), Vector(0, 360, 0), Vector(0, -360, 0),
        Vector(760, 520, 0), Vector(-760, 520, 0), Vector(760, -520, 0), Vector(-760, -520, 0),
        Vector(1200, 0, 0), Vector(-1200, 0, 0), Vector(0, 1200, 0), Vector(0, -1200, 0),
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
                    local maxZ  = ceilZ - (STOMACH_HEIGHT + 160)
                    local minZ  = groundZ + minClear
                    if maxZ >= minZ then
                        local targetZ = math.Clamp(groundZ + math.max(minClear + 360, 1700), minZ, maxZ)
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

--- Frozen MOVETYPE_VPHYSICS plate with fleshy surface friction + custom collision isolation
--- (ONLY entities inside THIS stomach collide with these plates; outsiders pass straight through!).
local function CreateIsolatedStomachPlate(owner, pos, ang)
    local wall = ents.Create("prop_physics")
    if not IsValid(wall) then return nil end

    wall:SetModel("models/hunter/plates/plate5x5.mdl")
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
    local r = STOMACH_RADIUS + 4
    local h = STOMACH_HEIGHT

    local defs = {
        { c + Vector(0, 0, -2),         Angle(0, 0, 0)   }, -- Solid fleshy floor
        { c + Vector(0, 0, h),          Angle(0, 0, 0)   }, -- Ceiling
        { c + Vector( r, 0, h * 0.5),   Angle(90, 0, 0)  }, -- +X Wall
        { c + Vector(-r, 0, h * 0.5),   Angle(90, 0, 0)  }, -- -X Wall
        { c + Vector(0,  r, h * 0.5),   Angle(90, 90, 0) }, -- +Y Wall
        { c + Vector(0, -r, h * 0.5),   Angle(90, 90, 0) }, -- -Y Wall
    }

    for _, d in ipairs(defs) do
        local w = CreateIsolatedStomachPlate(self, d[1], d[2])
        if IsValid(w) then
            self.Walls[#self.Walls + 1] = w
        end
    end
end

function ENT:GetSpawnPoint(slotOffset)
    local off = slotOffset or 0
    local ang = off * 2.1
    local rad = (off > 0) and math.min(54, 24 + off * 7) or 0
    return self:GetPos() + Vector(math.cos(ang) * rad, math.sin(ang) * rad, 10)
end

function ENT:GetExploreFloorZ()
    return 4
end

function ENT:PickExplorePath()
    local a = math.Rand(0, math.pi * 2)
    local r = math.Rand(16, STOMACH_RADIUS - 34)
    return { Vector(math.cos(a) * r, math.sin(a) * r, 4) }
end

--- Emergency-only bounds rescue (NEVER glues/snaps players near walls!)
function ENT:ConfinePlayer(ply)
    if not IsValid(ply) then return end
    local c = self:GetPos()
    local p = ply:GetPos()
    local dx, dy = p.x - c.x, p.y - c.y
    local dist2D = math.sqrt(dx * dx + dy * dy)

    if dist2D > (STOMACH_RADIUS + 18) or p.z < (c.z - 24) or p.z > (c.z + STOMACH_HEIGHT + 16) then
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
