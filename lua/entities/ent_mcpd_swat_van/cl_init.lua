include("shared.lua")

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

function ENT:Think()
    local now = CurTime()
    if not (TBMG_JEEP_BODY and TBMG_JEEP_BODY.NightNear and TBMG_JEEP_BODY.NightNear(self)) then return end
    if self:GetDriverPresent() or self:GetNWBool("TBMG_PlayerDriven", false) then
        local hlight = DynamicLight(self:EntIndex() + 8400)
        if hlight then
            hlight.pos        = self:LocalToWorld(Vector(0, 120, 38))
            hlight.r          = 255
            hlight.g          = 246
            hlight.b          = 220
            hlight.brightness = 1.8
            hlight.Decay      = 1000
            hlight.Size       = 280
            hlight.DieTime    = now + 0.12
        end
    end

    if not self:GetSirenActive() then return end
    local flashRed = (math.floor(now * 9.0) % 2 == 0)
    local dlight = DynamicLight(self:EntIndex() + 7400)
    if dlight then
        dlight.pos        = self:LocalToWorld(Vector(flashRed and -18 or 18, 32, 98))
        dlight.r          = flashRed and 255 or 25
        dlight.g          = 25
        dlight.b          = flashRed and 30 or 255
        dlight.brightness = 3.8
        dlight.Decay      = 1000
        dlight.Size       = 420
        dlight.DieTime    = now + 0.12
    end
end

function ENT:Draw()
    if TBMG_JEEP_BODY and TBMG_JEEP_BODY.DrawFilledJeep then
        local v = self:GetVehicleVariant()
        if v ~= "police_van" then v = "swat_van" end
        local col = (v == "police_van") and Color(242, 245, 250) or Color(24, 26, 30)
        TBMG_JEEP_BODY.DrawFilledJeep(self, v, col, "models/player/police.mdl", self:GetDriverPresent(), self:GetSirenActive())
    end
end

function ENT:DrawTranslucent()
    if TBMG_JEEP_BODY and TBMG_JEEP_BODY.DrawLights then
        local v = self:GetVehicleVariant()
        if v ~= "police_van" then v = "swat_van" end
        TBMG_JEEP_BODY.DrawLights(self, self:GetDriverPresent() or self:GetNWBool("TBMG_PlayerDriven", false), self:GetSirenActive(), v)
    end
end
