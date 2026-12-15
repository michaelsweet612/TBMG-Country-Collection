AddCSLuaFile()

ENT.Type        = "anim"
ENT.Base        = "base_anim"
ENT.PrintName   = "MCPD Police Semi Truck"
ENT.Author      = "TbMg's Country Collection"
ENT.Category    = "TbMg's Country Collection"
ENT.Spawnable   = false
ENT.AdminOnly   = false
ENT.RenderGroup = RENDERGROUP_BOTH

-- Local layout (origin = ground under cab, +X = nose, +Y = left, -Y = right, +Z = up):
ENT.CabMins = Vector(-118, -54, 0)
ENT.CabMaxs = Vector( 160,  54, 152)

function ENT:SetupDataTables()
    self:NetworkVar("Float",  0, "CabSpeed")
    self:NetworkVar("Float",  1, "SteerAngle")
    self:NetworkVar("Float",  2, "HornUntil")
    self:NetworkVar("Bool",   0, "SirenActive")
    self:NetworkVar("Bool",   1, "DriverPresent")
    self:NetworkVar("Entity", 0, "PursuitTarget")
end
