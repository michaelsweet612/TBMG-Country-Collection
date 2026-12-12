AddCSLuaFile()

ENT.Type        = "anim"
ENT.Base        = "base_anim"
ENT.PrintName   = "DOT Truck"
ENT.Author      = "TbMg's Country Collection"
ENT.Category    = "TbMg's Country Collection"
ENT.Spawnable   = false        -- spawned from Q -> NPCs -> DOT and Q -> Vehicles
ENT.RenderGroup = RENDERGROUP_BOTH

function ENT:SetupDataTables()
    self:NetworkVar("Int",  0, "DriverVariant")
    self:NetworkVar("Bool", 0, "EngineActive")
end
