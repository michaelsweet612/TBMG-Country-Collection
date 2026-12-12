AddCSLuaFile()

ENT.Type        = "anim"
ENT.Base        = "base_anim"
ENT.PrintName   = "TBMG Semi Trailer"
ENT.Author      = "TbMg's Country Collection"
ENT.Category    = "TbMg's Country Collection"
ENT.Spawnable   = false
ENT.AdminOnly   = false
ENT.RenderGroup = RENDERGROUP_BOTH

-- Local layout (origin = ground under trailer center, +X = front nose toward cab):
--   Front wall +158 | Kingpin pivot +135 | Rear tandem axles -118 / -162 | Rear doors -195 | Roof Z = 152
ENT.TrailerMins = Vector(-196, -54, 0)
ENT.TrailerMaxs = Vector( 160,  54, 154)

function ENT:SetupDataTables()
    self:NetworkVar("Entity", 0, "CabEnt")
    self:NetworkVar("Int",    0, "PaintStyle")
    self:NetworkVar("Int",    1, "AdVariant")
    self:NetworkVar("Int",    2, "AdSeed")
end
