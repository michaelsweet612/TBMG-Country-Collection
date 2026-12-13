include("shared.lua")

local DRIVER_MODELS = {
    "models/player/group01/male_01.mdl",
    "models/player/group01/male_04.mdl",
    "models/player/group01/male_07.mdl",
    "models/player/group01/male_09.mdl",
    "models/player/group01/female_01.mdl",
    "models/player/group01/female_04.mdl",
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

local function ModelKey(ent)
    local key = ent:GetNWString("TBMG_ModelKey", "van")
    return key ~= "" and key or "van"
end

function ENT:Draw()
    if TBMG_JEEP_BODY and TBMG_JEEP_BODY.DrawFilledJeep then
        local idx = math.Clamp(self:GetDriverVariant(), 1, #DRIVER_MODELS)
        TBMG_JEEP_BODY.DrawFilledJeep(self, ModelKey(self), self:GetColor(), DRIVER_MODELS[idx], self:GetEngineActive(), false)
    end
end

function ENT:DrawTranslucent()
    if TBMG_JEEP_BODY and TBMG_JEEP_BODY.DrawLights then
        TBMG_JEEP_BODY.DrawLights(self, self:GetEngineActive(), false, ModelKey(self))
    end
end
