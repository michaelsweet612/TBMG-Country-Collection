include("shared.lua")

local DRIVER_MODELS = {
    "models/player/group01/male_02.mdl",
    "models/player/group01/male_04.mdl",
    "models/player/group01/male_07.mdl",
    "models/player/group03/male_06.mdl",
    "models/player/group01/female_04.mdl",
    "models/player/group03/female_06.mdl",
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
        TBMG_JEEP_BODY.DrawFilledJeep(self, "suspect", self:GetColor(), DRIVER_MODELS[idx], self:GetEngineActive(), false)
    else
        self:DrawModel()
    end
end

function ENT:DrawTranslucent()
    if TBMG_JEEP_BODY and TBMG_JEEP_BODY.DrawLights then
        TBMG_JEEP_BODY.DrawLights(self, self:GetEngineActive(), false, "suspect")
    end
end
