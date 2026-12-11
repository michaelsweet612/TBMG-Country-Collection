include("shared.lua")

local CORONER_COL = Color(28, 32, 38)

function ENT:Draw()
    if TBMG_JEEP_BODY and TBMG_JEEP_BODY.DrawFilledJeep then
        local hasDriver = self:GetEngineActive() and not self:GetNWBool("TBMG_PlayerDriven", false)
        TBMG_JEEP_BODY.DrawFilledJeep(self, "coroner_van", CORONER_COL, "models/player/police.mdl", hasDriver, self:GetSirenActive())
    else
        self:DrawModel()
    end
end

function ENT:DrawTranslucent()
    if TBMG_JEEP_BODY and TBMG_JEEP_BODY.DrawLights then
        local hasDriver = self:GetEngineActive() and not self:GetNWBool("TBMG_PlayerDriven", false)
        TBMG_JEEP_BODY.DrawLights(self, hasDriver, self:GetSirenActive(), "coroner_van")
    end
end

function ENT:OnRemove()
    if TBMG_JEEP_BODY and TBMG_JEEP_BODY.Cleanup then
        TBMG_JEEP_BODY.Cleanup(self)
    end
end

ENT.RenderGroup = RENDERGROUP_BOTH
