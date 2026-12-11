AddCSLuaFile()

ENT.Type             = "anim"
ENT.Base             = "base_anim"
ENT.PrintName        = "Ceiling Like Like"
ENT.Author           = "TbMg's Country Collection"
ENT.Category         = "TbMg's Country Collection"
ENT.Spawnable        = false
ENT.AdminSpawnable   = false
ENT.AutomaticFrameAdvance = true

function ENT:SetupDataTables()
    self:NetworkVar("Int",    0, "CLState")
    self:NetworkVar("Float",  0, "StateStart")
    self:NetworkVar("Float",  1, "AimYaw")
    self:NetworkVar("Float",  2, "TongueHP")
    self:NetworkVar("Float",  3, "TongueMaxHP")
    self:NetworkVar("Float",  4, "BellyFullness")
    self:NetworkVar("Float",  5, "PunchFlinchEnd")
    self:NetworkVar("Float",  6, "TongueHurtEnd")
    self:NetworkVar("Bool",   0, "TongueExposed")
    self:NetworkVar("Vector", 0, "StrikeTargetPos")
    self:NetworkVar("Vector", 1, "ExposedTonguePos")
    self:NetworkVar("Vector", 2, "WatchPos")
    self:NetworkVar("Bool",   1, "HasWatchTarget")
    self:NetworkVar("Entity", 0, "StomachEnt")
end
