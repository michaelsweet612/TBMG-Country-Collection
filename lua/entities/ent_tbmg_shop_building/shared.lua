AddCSLuaFile()

ENT.Type      = "anim"
ENT.Base      = "base_anim"
ENT.PrintName = "TBMG Shop Building"
ENT.Author    = "TbMg's Country Collection"
ENT.Category  = "TbMg's Country Collection"
ENT.Spawnable = false
ENT.RenderGroup = RENDERGROUP_BOTH

function ENT:SetupDataTables()
    self:NetworkVar("String", 0, "ShopType")
    self:NetworkVar("Entity", 0, "Shopkeeper")
end
