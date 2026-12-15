AddCSLuaFile()

ENT.Type        = "anim"
ENT.Base        = "base_anim"
ENT.PrintName   = "TBMG Truck Driver"
ENT.Author      = "TbMg's Country Collection"
ENT.Category    = "TbMg's Country Collection"
ENT.Spawnable   = false
ENT.AdminOnly   = false
ENT.RenderGroup = RENDERGROUP_BOTH

-- Local layout (origin = ground under the cab, +X = nose):
--   Front bumper +158 | Front steer axle +100 | 5th wheel -66 | Rear tandem -55 / -95 | Frame end -118
ENT.CabMins = Vector(-118, -54, 0)
ENT.CabMaxs = Vector( 160,  54, 150)

function ENT:SetupDataTables()
    self:NetworkVar("Float",  0, "CabSpeed")
    self:NetworkVar("Float",  1, "SteerAngle")
    self:NetworkVar("Float",  2, "HornUntil")
    self:NetworkVar("Int",    0, "DriverVariant")
    self:NetworkVar("Int",    1, "PaintStyle")
    self:NetworkVar("Int",    2, "DriverHP")
    self:NetworkVar("Bool",   0, "DriverDead")
    self:NetworkVar("Bool",   1, "DriverPresent")
    self:NetworkVar("Bool",   2, "IsPeaceful")
    self:NetworkVar("Entity", 0, "TrailerEnt")
end

TBMG_TRUCK_PAINTS = TBMG_TRUCK_PAINTS or {
    { 0.70, 0.08, 0.08 }, -- Classic red
    { 0.10, 0.22, 0.55 }, -- Highway blue
    { 0.92, 0.92, 0.90 }, -- Fleet white
    { 0.12, 0.12, 0.13 }, -- Midnight black
    { 0.95, 0.62, 0.08 }, -- Construction orange
    { 0.10, 0.38, 0.18 }, -- Forest green
}

--- Full Solid Kinematic Semi Collision:
--- Every car, prop, NPC, and player collides SOLIDLY with the entire cab & 53-foot trailer,
--- while the kinematic semi rig ignores its own trailer, world brush seams, and driver seat
--- so nothing can ever snag, stall, or slow down the unstoppable rig!
hook.Add("ShouldCollide", "TBMG_TruckUnstoppableCollide", function(a, b)
    local truck, other
    if a.IsTBMGTruckPart then truck, other = a, b
    elseif b.IsTBMGTruckPart then truck, other = b, a
    else return end

    if other.IsTBMGTruckPart then return false end
    if other:IsWorld() then return false end
    if other == truck.PlayerSeat or other == truck.PlayerDriver then return false end
    if other.TBMG_ParentVehicle and other.TBMG_ParentVehicle.IsTBMGTruckPart then return false end
    return true
end)
