include("shared.lua")

function ENT:Initialize()
    self.PartCube  = nil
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

    -- Headlights on the road (it is dark and you are close)
    if self:GetDriverPresent() or self:GetNWBool("TBMG_PlayerDriven", false) then
        local hlight = DynamicLight(self:EntIndex() + 8200)
        if hlight then
            hlight.pos        = self:LocalToWorld(Vector(0, 118, 36))
            hlight.r          = 255
            hlight.g          = 244
            hlight.b          = 215
            hlight.brightness = 1.6
            hlight.Decay      = 1000
            hlight.Size       = 260
            hlight.DieTime    = now + 0.12
        end
    end

    -- High-intensity alternating strobe dlight (BLUE / AMBER for Parking Enforcement; BLUE / RED for all other MCPD!)
    if not self:GetSirenActive() then return end
    local flashRight = (math.floor(now * 8.0) % 2 == 0)
    local vVar = self:GetVehicleVariant()
    local isSuv = (vVar == "foot_explorer")
    local isParking = (vVar == "parking_enforce")

    local dlight = DynamicLight(self:EntIndex() + 7000)
    if dlight then
        dlight.pos        = self:LocalToWorld(Vector(flashRight and 15 or -15, isSuv and -4 or -14, isSuv and 92 or 84))
        if flashRight then
            dlight.r = 255
            dlight.g = isParking and 185 or 25
            dlight.b = isParking and 25 or 30
        else
            dlight.r = 25
            dlight.g = 110
            dlight.b = 255
        end
        dlight.brightness = 3.6
        dlight.Decay      = 1000
        dlight.Size       = 400
        dlight.DieTime    = now + 0.12
    end
end

function ENT:Draw()
    if TBMG_JEEP_BODY and TBMG_JEEP_BODY.DrawFilledJeep then
        local v = self:GetVehicleVariant()
        if not v or v == "" or v == "cruiser" then v = "police" end
        local col = (v == "pink_interceptor") and Color(245, 163, 201) or Color(242, 245, 250)
        TBMG_JEEP_BODY.DrawFilledJeep(self, v, col, "models/player/police.mdl", self:GetDriverPresent(), self:GetSirenActive())
    else
        self:DrawModel()
    end
end

function ENT:DrawTranslucent()
    if TBMG_JEEP_BODY and TBMG_JEEP_BODY.DrawLights then
        local v = self:GetVehicleVariant()
        if not v or v == "" or v == "cruiser" then v = "police" end
        TBMG_JEEP_BODY.DrawLights(self, self:GetDriverPresent() or self:GetNWBool("TBMG_PlayerDriven", false), self:GetSirenActive(), v)
    end
end
