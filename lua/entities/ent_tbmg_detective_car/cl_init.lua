include("shared.lua")

local WHITE = Color(236, 238, 240)

function ENT:Draw()
    if not (TBMG_JEEP_BODY and TBMG_JEEP_BODY.DrawFilledJeep) then return self:DrawModel() end
    local name = TBMG_DETECTIVE.Models[self:GetNWInt("TBMG_Detective", 1)] or TBMG_DETECTIVE.Models[1]
    local driving = self:GetEngineActive() and not self:GetNWBool("TBMG_PlayerDriven", false)
        and not self:GetNWBool("TBMG_CabEmpty", false)
    self.TBMG_Dress = TBMG_DETECTIVE.Dress
    TBMG_JEEP_BODY.DrawFilledJeep(self, "detective_car", WHITE, "models/player/group01/" .. name .. ".mdl", driving, self:GetSirenActive())
end

function ENT:DrawTranslucent()
    if TBMG_JEEP_BODY and TBMG_JEEP_BODY.DrawLights then
        local driving = self:GetEngineActive() and not self:GetNWBool("TBMG_PlayerDriven", false)
            and not self:GetNWBool("TBMG_CabEmpty", false)
        TBMG_JEEP_BODY.DrawLights(self, driving, self:GetSirenActive(), "detective_car")
    end
end
