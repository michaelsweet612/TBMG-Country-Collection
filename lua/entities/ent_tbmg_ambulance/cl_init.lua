include("shared.lua")

local DRIVER_MODELS = {
    "models/player/group03m/male_02.mdl",
    "models/player/group03m/male_07.mdl",
    "models/player/group03m/female_01.mdl",
    "models/player/group03m/male_04.mdl",
}

function ENT:Initialize()
    self:SetRenderBounds(Vector(-90, -180, -10), Vector(90, 130, 130))   -- room for the open rear doors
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
        TBMG_JEEP_BODY.DrawFilledJeep(self, "ambulance", Color(246, 248, 252), DRIVER_MODELS[idx],
            self:GetEngineActive() and not self:GetNWBool("TBMG_CabEmpty", false), self:GetSirenActive())
    end
end

function ENT:DrawTranslucent()
    if TBMG_JEEP_BODY and TBMG_JEEP_BODY.DrawLights then
        TBMG_JEEP_BODY.DrawLights(self, self:GetEngineActive(), self:GetSirenActive(), "ambulance")
    end
end
