include("shared.lua")

local DRIVER_MODELS = {
    "models/player/group03/male_04.mdl",
    "models/player/group03/male_06.mdl",
    "models/player/group03/male_08.mdl",
    "models/player/group03/female_02.mdl",
}

function ENT:Initialize()
    self.PartCube  = nil
    self.TireMdl   = nil
    self.DriverMdl = nil
    self.WheelMdl  = nil
end

function ENT:OnRemove()
    if IsValid(self.PartCube)  then self.PartCube:Remove()  end
    if IsValid(self.TireMdl)   then self.TireMdl:Remove()   end
    if IsValid(self.DriverMdl) then self.DriverMdl:Remove() end
    if IsValid(self.WheelMdl)  then self.WheelMdl:Remove()  end
end

function ENT:Draw()
    if TBMG_JEEP_BODY and TBMG_JEEP_BODY.DrawFilledJeep then
        local idx = math.Clamp(self:GetDriverVariant(), 1, #DRIVER_MODELS)
        TBMG_JEEP_BODY.DrawFilledJeep(self, "fire_truck", Color(210, 22, 24), DRIVER_MODELS[idx], self:GetEngineActive(), self:GetSirenActive())
    end
end

function ENT:DrawTranslucent()
    if TBMG_JEEP_BODY and TBMG_JEEP_BODY.DrawLights then
        TBMG_JEEP_BODY.DrawLights(self, self:GetEngineActive(), self:GetSirenActive(), "fire_truck")
    end
end
