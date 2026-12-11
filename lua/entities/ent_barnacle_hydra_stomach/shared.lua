AddCSLuaFile()

ENT.Type        = "anim"
ENT.Base        = "base_gmodentity"
ENT.PrintName   = "Hydra Plant Barnacle Stomach"
ENT.Spawnable   = false
ENT.AdminOnly   = false
ENT.RenderGroup = RENDERGROUP_BOTH

function ENT:SetupDataTables()
    self:NetworkVar("Bool",   0, "IsChewing")
    self:NetworkVar("Float",  0, "ConvulseEnd")
    self:NetworkVar("Entity", 0, "OwnerBarnacle")
end
