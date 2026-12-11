AddCSLuaFile()

ENT.Type             = "anim"
ENT.Base             = "base_anim"
ENT.PrintName        = "TBMG Country Flagpole"
ENT.Author           = "TbMg"
ENT.Category         = "TbMg's Country Collection"
ENT.Spawnable        = true
ENT.AdminOnly        = false
ENT.RenderGroup      = RENDERGROUP_OPAQUE
ENT.IconOverride     = "entities/ent_tbmg_flag_country.png"

function ENT:SetupDataTables()
    self:NetworkVar("Bool", 0, "HalfMast")
end
