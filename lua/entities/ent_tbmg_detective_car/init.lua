--[[===========================================================================
    The detective's unmarked car. It drives like The Coroner's van (its base):
    comes when there is a body, parks, the detective gets out, and it drives off
    when he is done. See autorun/server/sv_tbmg_detective.lua.
===========================================================================--]]

AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

function ENT:Initialize()
    self.BaseClass.Initialize(self)
    self:SetModel(TBMG_VehInfo("detective_car").model)
    self:PhysicsInit(SOLID_VPHYSICS)
    self:SetMoveType(MOVETYPE_VPHYSICS)
    self:SetSolid(SOLID_VPHYSICS)
    local phys = self:GetPhysicsObject()
    if IsValid(phys) then
        phys:SetMass(1400)
        phys:SetMaterial("gmod_ice")
        phys:Wake()
    end
    self.IsCoronerVan   = false
    self.IsDetectiveCar = true
    self:SetNWString("TBMG_VehicleType", "detective_car")
    self:SetNWInt("TBMG_Detective", math.random(1, #TBMG_DETECTIVE.Models))
end

function ENT:AddSceneBody() end

function ENT:OnPlayerHornOrSiren(ply)
    if self:GetSirenActive() then self:StopFlashers() else self:StartFlashers() end
    if IsValid(ply) then ply:ChatPrint("[Detective Car] Dash light " .. (self:GetSirenActive() and "ON." or "OFF.")) end
end

function ENT:Use(activator)
    if self.IsDestroyed or not IsValid(activator) or not activator:IsPlayer() or not activator:Alive() then return end
    if IsValid(self.PlayerDriver) or activator:InVehicle() then return end
    self.BailedOut = true
    self:SetEngineActive(true)
    self:SetNWBool("TBMG_CabEmpty", false)
    if TBMG_TRAFFIC and TBMG_TRAFFIC.EnterStolenVehicle then
        TBMG_TRAFFIC.EnterStolenVehicle(self, activator, TBMG_VehSeatPos("detective_car"), Angle(0, 0, 0),
            "[Detective Car] W/A/S/D steer, [SPACE] brake, [R] dash light, [E] exit.")
    end
end

-- the base calls this when it has pulled up at the scene
function ENT:DeployCoronerOfficer()
    if self.DeployedNow then return end
    self.DeployedNow, self.DispatchState, self.ParkGoalPos = true, "on_scene", nil
    self:StartFlashers()
    self:SetNWInt("TBMG_TurnSignal", 3)
    self:EmitSound("doors/car_door_open1.wav", 72, 100, 0.8)

    local _, carRight = TBMG_TRAFFIC.GetJeepAxes(self)
    local spPos = self:GetPos() - carRight * 74 + Vector(0, 0, 10)
    local tr = util.TraceHull({
        start = self:GetPos() + Vector(0, 0, 44), endpos = spPos,
        mins = Vector(-16, -16, 0), maxs = Vector(16, 16, 72), filter = { self }, mask = MASK_NPCSOLID,
    })
    if tr.Hit then spPos = self:GetPos() + carRight * 74 + Vector(0, 0, 10) end

    local npc = TBMG_DETECTIVE.StepOut(self, spPos)
    if IsValid(npc) then
        self.DeployedOfficer = npc
        self:SetNWBool("TBMG_CabEmpty", true)
    end
end

function ENT:OnCoronerOfficerReturned(done)
    -- one that was placed by hand waits where it is; a called-out one drives off
    self.BaseClass.OnCoronerOfficerReturned(self, self.IsAutoDispatched)
    self:SetNWBool("TBMG_CabEmpty", false)
end
