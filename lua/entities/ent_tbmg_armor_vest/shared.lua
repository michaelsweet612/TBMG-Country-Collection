AddCSLuaFile()

-- A vest you can pick up and wear (autorun/sh_tbmg_armor.lua). The two you spawn,
-- ent_tbmg_armor_mcpd and ent_tbmg_armor_civilian, only choose the style.
ENT.Type      = "anim"
ENT.Base      = "base_anim"
ENT.PrintName = "Armor Vest"
ENT.Author    = "TbMg's Country Collection"
ENT.Category  = "TbMg's Country Collection"
ENT.Spawnable = false
ENT.AdminOnly = false
ENT.Tier      = "light"                -- which armour this is (autorun/sh_tbmg_armor.lua)
ENT.RenderGroup = RENDERGROUP_OPAQUE

function ENT:SetupDataTables()
    self:NetworkVar("Bool",  0, "Broken")
    self:NetworkVar("Float", 0, "DieAt")
end
