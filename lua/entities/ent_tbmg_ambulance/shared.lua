AddCSLuaFile()

ENT.Type             = "anim"
ENT.Base             = "base_anim"
ENT.PrintName        = "EMS Ambulance"
ENT.Author           = "TbMg"
ENT.Category         = "TbMg's Country Collection"
ENT.Spawnable        = false
ENT.AdminOnly        = false
ENT.RenderGroup      = RENDERGROUP_BOTH
ENT.AutomaticFrameAdvance = true

function ENT:SetupDataTables()
    self:NetworkVar("Bool", 0, "EngineActive")
    self:NetworkVar("Bool", 1, "SirenActive")
    self:NetworkVar("Int",  0, "DriverVariant")
end
