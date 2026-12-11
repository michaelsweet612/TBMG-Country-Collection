AddCSLuaFile()

ENT.Type        = "anim"
ENT.Base        = "base_gmodentity"
ENT.PrintName   = "Hot Dog Stand"
ENT.Author      = "TbMg's Country Collection"
ENT.Category    = "TbMg's Country Collection"
ENT.Spawnable   = true
ENT.AdminOnly   = false
ENT.RenderGroup = RENDERGROUP_BOTH

function ENT:SetupDataTables()
    self:NetworkVar("Entity", 0, "VendorNPC")
    self:NetworkVar("Bool",   0, "VendorAvailable")
end
