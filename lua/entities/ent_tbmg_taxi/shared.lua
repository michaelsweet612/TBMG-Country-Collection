AddCSLuaFile()

ENT.Type        = "anim"
ENT.Base        = "base_gmodentity"
ENT.PrintName   = "TbMg Taxi"
ENT.Author      = "TbMg's Country Collection"
ENT.Category    = "TbMg's Country Collection"
ENT.Spawnable   = false
ENT.RenderGroup = RENDERGROUP_BOTH

-- Back seat, kerb side (vehicle space: +X = right, +Y = nose)
ENT.RiderSeat = Vector(15, -40, 17)

TBMG_TAXI_CRUISE  = 0   -- empty, driving around
TBMG_TAXI_WAITING = 1   -- empty, stopped for someone
TBMG_TAXI_ASKING  = 2   -- rider aboard, no destination yet
TBMG_TAXI_PLANNING = 3
TBMG_TAXI_DRIVING = 4
TBMG_TAXI_ARRIVED = 5

function ENT:SetupDataTables()
    self:NetworkVar("Bool",   0, "EngineActive")
    self:NetworkVar("Int",    0, "DriverVariant")
    self:NetworkVar("Int",    1, "TaxiState")
    self:NetworkVar("Float",  0, "Fare")
    self:NetworkVar("Float",  1, "DistLeft")
    self:NetworkVar("Vector", 0, "Destination")
    self:NetworkVar("Entity", 0, "Passenger")
end
