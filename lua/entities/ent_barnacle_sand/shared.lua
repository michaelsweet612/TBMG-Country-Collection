AddCSLuaFile()

ENT.Type        = "anim"
ENT.Base        = "base_gmodentity"
ENT.PrintName   = "Sand Barnacle"
ENT.Author      = "TbMg's Country Collection"
ENT.Category    = "TbMg's Country Collection"
ENT.Spawnable   = false
ENT.AdminOnly   = false
ENT.RenderGroup = RENDERGROUP_BOTH

-- States:
-- 0 = BURROWED, 1 = STALKING, 2 = TELEGRAPH (dust spray), 3 = LUNGING, 4 = DIGESTING, 5 = RETRACTING
function ENT:SetupDataTables()
    self:NetworkVar("Int",   0, "SandState")
    self:NetworkVar("Float", 0, "EmergeFrac")
    self:NetworkVar("Bool",  0, "IsChewing")
    self:NetworkVar("Float", 1, "MouthOpen")
end
