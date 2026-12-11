AddCSLuaFile()

ENT.Type        = "anim"
ENT.Base        = "base_gmodentity"
ENT.PrintName   = "C4 Explosive Charge"
ENT.Author      = "TbMg"
ENT.Category    = "TbMg's Country Collection"
ENT.Spawnable   = true
ENT.AdminOnly   = false

function ENT:SetupDataTables()
    self:NetworkVar("Bool", 0, "Armed")
    self:NetworkVar("Float", 0, "DetonateTime")
end
