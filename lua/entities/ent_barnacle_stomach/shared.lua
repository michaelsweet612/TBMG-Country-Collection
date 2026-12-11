AddCSLuaFile()

ENT.Type        = "anim"
ENT.Base        = "base_gmodentity"
ENT.PrintName   = "Plant Barnacle Stomach"
ENT.Author      = "TbMg's Country Collection"
ENT.Spawnable   = false
ENT.AdminOnly   = false
ENT.RenderGroup = RENDERGROUP_BOTH

function ENT:SetupDataTables()
    self:NetworkVar("Bool",   0, "IsChewing")
    self:NetworkVar("Float",  0, "ConvulseEnd")
    self:NetworkVar("Entity", 0, "OwnerBarnacle")
end
