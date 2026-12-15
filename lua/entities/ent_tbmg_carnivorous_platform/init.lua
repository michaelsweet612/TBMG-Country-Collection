AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- ============================================================================
-- CARNIVOROUS PLATFORM: stays wherever it is put, open and solid, so it can be
-- jumped onto. Landing on it sets the thorns rattling, and then it shuts, every
-- time. Still on it: you are caught. Jumped off: it closes on nothing, and there
-- is no platform until it opens again.
-- ============================================================================

local OPEN, WARN, SNAP, HOLD = 0, 1, 2, 3

local LIFT = 56          -- how high above the spot it is spawned at

ENT.Trigger      = 58
ENT.WarnTime     = 1.1
ENT.AlwaysCloses = true
ENT.ExitDist     = 104
ENT.OpenMins, ENT.OpenMaxs = Vector(-52, -52, -8), Vector(52, 52, 4)
ENT.ShutMins, ENT.ShutMaxs = Vector(-44, -34, 0), Vector(44, 34, 84)
ENT.PlantName = "Carnivorous Platform"

function ENT:SpawnFunction(ply, tr, ClassName)
    if not tr.Hit then return end
    local ent = ents.Create(ClassName)
    ent:SetPos(tr.HitPos + Vector(0, 0, LIFT))
    ent:SetAngles(Angle(0, ply:EyeAngles().y + 90, 0))
    ent:Spawn()
    ent:Activate()
    return ent
end

function ENT:SnapToFloor() end        -- it hangs where it was put

--- solid to stand on while open; shut, only bullets find it
function ENT:SetStanding(standing, shut)
    if standing then
        self:SetCollisionGroup(COLLISION_GROUP_NONE)
        self:SetSolid(SOLID_BBOX)
    elseif shut then
        self:SetCollisionGroup(COLLISION_GROUP_WEAPON)
        self:SetSolid(SOLID_BBOX)
    else
        self:SetSolid(SOLID_NONE)
    end
end

function ENT:Initialize()
    self.BaseClass.Initialize(self)
    self.PrintName = "Carnivorous Platform"
    self:SetStanding(true)
end

function ENT:Enter(state)
    self.BaseClass.Enter(self, state)
    if state == OPEN or state == WARN or state == SNAP then     -- still underfoot as it closes
        self:SetStanding(true)
    elseif state == HOLD then
        self:SetStanding(false, true)
    else
        self:SetStanding(false)          -- closing or opening: nothing to stand on
    end
end
