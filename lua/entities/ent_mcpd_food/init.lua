AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

local FOOD_MODELS = {
    "models/props_junk/garbage_takeoutcarton001a.mdl",
    "models/props_junk/watermelon01.mdl",
    "models/props_junk/garbage_metalcan001a.mdl",
}

function ENT:Initialize()
    local mdl = FOOD_MODELS[math.random(1, #FOOD_MODELS)]
    self:SetModel(mdl)
    self:PhysicsInit(SOLID_VPHYSICS)
    self:SetMoveType(MOVETYPE_VPHYSICS)
    self:SetSolid(SOLID_VPHYSICS)
    self:SetUseType(SIMPLE_USE)

    local phys = self:GetPhysicsObject()
    if IsValid(phys) then
        phys:Wake()
    end

    -- Auto-cleanup after 5 minutes if never eaten
    timer.Simple(300, function()
        if IsValid(self) then self:Remove() end
    end)
end

function ENT:Use(activator)
    if not IsValid(activator) or not activator:IsPlayer() or not activator:Alive() then return end

    -- Restore health & play satisfying eating sound!
    local newHP = math.min(activator:GetMaxHealth(), activator:Health() + 25)
    activator:SetHealth(newHP)
    activator:EmitSound("npc/barnacle/barnacle_crunch2.wav", 75, math.random(112, 126), 0.85, CHAN_AUTO)
    if TBMG_NotifyEvent then TBMG_NotifyEvent(activator, "[MCPD Prison] You ate the prison meal (+25 HP).") end

    self:Remove()
end
