include("shared.lua")

local DRIVER_MODELS = {
    "models/player/group01/male_02.mdl",
    "models/player/group01/male_05.mdl",
    "models/player/group01/male_08.mdl",
    "models/player/group01/female_02.mdl",
}

function ENT:Initialize()
    self:SetRenderBounds(Vector(-90, -260, -10), Vector(90, 150, 190))
end

function ENT:OnRemove()
    if IsValid(self.DriverMdl) then self.DriverMdl:Remove() end
end

function ENT:Draw()
    if TBMG_JEEP_BODY and TBMG_JEEP_BODY.Draw then
        TBMG_JEEP_BODY.Draw(self, self:GetNWString("TBMG_ModelKey", "tow_truck"), {
            driverModel = DRIVER_MODELS[math.Clamp(self:GetDriverVariant(), 1, #DRIVER_MODELS)],
            hasDriver   = self:GetEngineActive(),
            sirenOn     = self:GetNWBool("TBMG_Lights", false),
        })
    else
        self:DrawModel()
    end
end

function ENT:DrawTranslucent()
    if TBMG_JEEP_BODY and TBMG_JEEP_BODY.DrawLights then
        TBMG_JEEP_BODY.DrawLights(self, self:GetEngineActive(), self:GetNWBool("TBMG_Lights", false), self:GetNWString("TBMG_ModelKey", "tow_truck"))
    end
end
