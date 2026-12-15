AddCSLuaFile()

-- The Carnivorous Plant's taller cousin: its trap grows on a thick stalk. See
-- ent_tbmg_carnivorous_plant, which does the grabbing, holding and struggling.
ENT.Type        = "anim"
ENT.Base        = "ent_tbmg_carnivorous_plant"
ENT.PrintName   = "Carnivorous Stalk"
ENT.Author      = "TbMg's Country Collection"
ENT.Category    = "TbMg's Country Collection"
ENT.Spawnable   = false
ENT.AdminOnly   = false
ENT.RenderGroup = RENDERGROUP_OPAQUE

ENT.StalkHeight = 92          -- where the head rests
ENT.Reach       = 46          -- how far the head leans out over whoever is under it
