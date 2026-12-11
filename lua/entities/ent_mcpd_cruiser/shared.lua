AddCSLuaFile()

ENT.Type        = "anim"
ENT.Base        = "base_gmodentity"
ENT.PrintName   = "MCPD Police Cruiser"
ENT.Author      = "TbMg's Country Collection"
ENT.Category    = "TbMg's Country Collection"
ENT.Spawnable   = false
ENT.AdminOnly   = false
ENT.RenderGroup = RENDERGROUP_BOTH

function ENT:SetupDataTables()
    self:NetworkVar("Bool",   0, "SirenActive")
    self:NetworkVar("Bool",   1, "DriverPresent")
    self:NetworkVar("Entity", 0, "PursuitTarget")
    self:NetworkVar("String", 0, "VehicleVariant")
end
