AddCSLuaFile()

ENT.Type                  = "anim"
ENT.Base                  = "base_gmodentity"
ENT.PrintName             = "Suspicious Flower"
ENT.Author                = "TbMg's Country Collection"
ENT.Category              = "TbMg's Country Collection"
ENT.Spawnable             = false
ENT.AdminOnly             = false
ENT.AutomaticFrameAdvance = true
ENT.RenderGroup           = RENDERGROUP_BOTH

function ENT:SetupDataTables()
    self:NetworkVar("Bool",   0, "IsTransformed")
    self:NetworkVar("Int",    0, "PlantState")
    self:NetworkVar("Float",  0, "TransformFrac")
    self:NetworkVar("Float",  1, "StateStart")
    self:NetworkVar("Float",  2, "AimYaw")
    self:NetworkVar("Float",  3, "PunchFlinchEnd")
    self:NetworkVar("Vector", 0, "StrikeTargetPos")
end
