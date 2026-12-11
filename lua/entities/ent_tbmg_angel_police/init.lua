AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

function ENT:Initialize()
    self.IsPoliceAngelVariant = true
    self.BaseClass.Initialize(self)
    self.MaxHP = 550
    self:SetMaxHealth(self.MaxHP)
    self:SetHealth(self.MaxHP)
    self.PrintName = "Angel (MCPD K-9)"
    self:SetIsPoliceVariant(true)
    self:SetMCPDMode(true)
end
