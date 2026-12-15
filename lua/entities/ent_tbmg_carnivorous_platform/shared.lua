AddCSLuaFile()

-- The Carnivorous Plant hung in the air as a stepping stone that does not last:
-- land on it, and be gone before the thorns stop rattling. See
-- ent_tbmg_carnivorous_plant, which does the closing, holding and struggling.
ENT.Type        = "anim"
ENT.Base        = "ent_tbmg_carnivorous_plant"
ENT.PrintName   = "Carnivorous Platform"
ENT.Author      = "TbMg's Country Collection"
ENT.Category    = "TbMg's Country Collection"
ENT.Spawnable   = false
ENT.AdminOnly   = false
ENT.RenderGroup = RENDERGROUP_OPAQUE

ENT.DrawScale = 0.75
ENT.NoSoil    = true
