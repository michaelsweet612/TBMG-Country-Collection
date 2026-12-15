AddCSLuaFile()

ENT.Type        = "anim"
ENT.Base        = "base_gmodentity"
ENT.PrintName   = "The Furry"
ENT.Author      = "TbMg's Country Collection"
ENT.Category    = "TbMg's Country Collection"
ENT.Spawnable   = false
ENT.AdminOnly   = false
ENT.RenderGroup = RENDERGROUP_BOTH

function ENT:SetupDataTables()
    self:NetworkVar("Int",   0, "FurTheme")
    self:NetworkVar("Bool",  0, "IsSitting")
    self:NetworkVar("Bool",  1, "IsZoomies")
    self:NetworkVar("Bool",  2, "IsFollowing")
    self:NetworkVar("Float", 0, "MoveSpeed")
    self:NetworkVar("Float", 1, "HappyUntil")
    self:NetworkVar("Float", 2, "PanicUntil")
    self:NetworkVar("Float", 3, "HopStart")
    self:NetworkVar("Float", 4, "SpinStart")
end
