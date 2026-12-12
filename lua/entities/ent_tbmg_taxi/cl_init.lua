include("shared.lua")

local DRIVER_MODELS = {
    "models/player/group01/male_02.mdl",
    "models/player/group01/male_05.mdl",
    "models/player/group01/male_07.mdl",
    "models/player/group01/male_08.mdl",
    "models/player/group01/female_02.mdl",
    "models/player/group01/female_03.mdl",
}

function ENT:Initialize()
    self.DriverMdl = nil
end

function ENT:OnRemove()
    if IsValid(self.DriverMdl) then self.DriverMdl:Remove() end
end

function ENT:Draw()
    if not (TBMG_JEEP_BODY and TBMG_JEEP_BODY.Draw) then self:DrawModel() return end
    local idx = math.Clamp(self:GetDriverVariant(), 1, #DRIVER_MODELS)
    TBMG_JEEP_BODY.Draw(self, "taxi", {
        driverModel = DRIVER_MODELS[idx],
        hasDriver   = self:GetEngineActive(),
        bar         = (self:GetEngineActive() and self:GetTaxiState() <= TBMG_TAXI_WAITING) and 1 or 0,   -- roof sign lit = for hire
    })
end

function ENT:DrawTranslucent()
    if TBMG_JEEP_BODY and TBMG_JEEP_BODY.DrawLights then
        TBMG_JEEP_BODY.DrawLights(self, self:GetEngineActive(), false, "taxi")
    end
end
