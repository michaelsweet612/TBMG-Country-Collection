AddCSLuaFile()

ENT.Type         = "anim"
ENT.Base         = "base_anim"
ENT.PrintName    = "Billboard Ads"
ENT.Author       = "TbMg's Country Collection"
ENT.Category     = "TbMg's Country Collection"
ENT.Spawnable    = true
ENT.AdminOnly    = false
ENT.RenderGroup  = RENDERGROUP_OPAQUE
ENT.IconOverride = "entities/ent_tbmg_billboard.png"

-- Local layout (origin = ground under the middle, +X = the side you read)
ENT.BoardWidth  = 320
ENT.BoardHeight = 160
ENT.BoardBottom = 96
ENT.BoardDepth  = 10
ENT.PostY       = 110

function ENT:SetupDataTables()
    self:NetworkVar("Int", 0, "AdSeed")
end
