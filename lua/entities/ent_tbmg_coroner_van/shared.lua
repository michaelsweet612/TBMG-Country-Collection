AddCSLuaFile()

ENT.Type      = "anim"
ENT.Base      = "base_gmodentity"
ENT.PrintName = "The Coroner"
ENT.Author    = "TbMg's Country Collection"
ENT.Category  = "TbMg's Country Collection"
ENT.Spawnable = true

function ENT:SetupDataTables()
    self:NetworkVar("Bool", 0, "EngineActive")
    self:NetworkVar("Bool", 1, "SirenActive") -- Amber/White Coroner Roof Flashers
end
