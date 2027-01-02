AddCSLuaFile()

ENT.Type        = "anim"
ENT.Base        = "base_gmodentity"
ENT.PrintName   = "Ouroboros Meteorite"
ENT.Author      = "TbMg's Country Collection"
ENT.Category    = "TbMg's Country Collection"
ENT.Spawnable   = false
ENT.AdminOnly   = false
ENT.RenderGroup = RENDERGROUP_BOTH

function ENT:SetupDataTables()
    self:NetworkVar("Vector", 0, "TargetPos")
    self:NetworkVar("Float",  0, "SpawnTime")
    self:NetworkVar("Float",  1, "FallDuration")
    self:NetworkVar("Bool",   0, "IsFinalMeteor")
end
