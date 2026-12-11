AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

util.PrecacheModel("models/food/hotdog.mdl")

function ENT:Initialize()
    self:SetModel("models/food/hotdog.mdl")
    self:PhysicsInit(SOLID_VPHYSICS)
    self:SetMoveType(MOVETYPE_VPHYSICS)
    self:SetSolid(SOLID_VPHYSICS)
    self:SetUseType(SIMPLE_USE)

    local phys = self:GetPhysicsObject()
    if IsValid(phys) then
        phys:SetMass(3)
        phys:Wake()
    end

    timer.Simple(180, function()
        if IsValid(self) then self:Remove() end
    end)
end

function ENT:Use(activator, caller)
    if not IsValid(activator) or not activator:IsPlayer() or not activator:Alive() then return end
    local maxHP = activator:GetMaxHealth() or 100
    local newHP = math.min(maxHP, activator:Health() + 25)
    activator:SetHealth(newHP)
    activator:EmitSound("npc/barnacle/barnacle_gulp2.wav", 75, math.random(106, 118), 0.85, CHAN_AUTO)
    if TBMG_SendNotice then
        TBMG_SendNotice(activator, "[Hot Dog] Delicious $20.99 Hot Dog! (+25 HP)", "255,215,90", 2.2)
    end
    self:Remove()
end
