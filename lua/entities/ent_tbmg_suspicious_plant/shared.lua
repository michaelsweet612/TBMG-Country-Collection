AddCSLuaFile()

ENT.Type        = "anim"
ENT.Base        = "base_gmodentity"
ENT.PrintName   = "Suspicious Bush"
ENT.Author      = "TbMg's Country Collection"
ENT.Category    = "TbMg's Country Collection"
ENT.Spawnable   = false
ENT.AdminOnly   = false
ENT.RenderGroup = RENDERGROUP_BOTH

function ENT:SetupDataTables()
    self:NetworkVar("Float",  0, "AmbushEnd")
    self:NetworkVar("Float",  1, "BellyFullness")
    self:NetworkVar("Float",  2, "PunchFlinchEnd")
    self:NetworkVar("Entity", 0, "StomachEnt")
end
