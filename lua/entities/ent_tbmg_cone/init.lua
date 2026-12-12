AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- A traffic cone. NPC drivers go round any of these (see sv_tbmg_dot.lua).
function ENT:Initialize()
    self:SetModel("models/props_junk/trafficcone001a.mdl")
    local tr = util.TraceLine({
        start = self:GetPos() + Vector(0, 0, 40),
        endpos = self:GetPos() - Vector(0, 0, 200),
        filter = self,
        mask = MASK_SOLID_BRUSHONLY,
    })
    if tr.Hit and not tr.StartSolid then self:SetPos(tr.HitPos - Vector(0, 0, self:OBBMins().z - 0.5)) end
    self:PhysicsInit(SOLID_VPHYSICS)
    self:SetMoveType(MOVETYPE_VPHYSICS)
    self:SetSolid(SOLID_VPHYSICS)
    local phys = self:GetPhysicsObject()
    if IsValid(phys) then
        phys:SetMass(12)
        phys:Wake()
    end
    TBMG_DOT = TBMG_DOT or {}
    TBMG_DOT.Cones = TBMG_DOT.Cones or {}
    TBMG_DOT.Cones[self] = true
end

function ENT:OnRemove()
    if TBMG_DOT and TBMG_DOT.Cones then TBMG_DOT.Cones[self] = nil end
end
