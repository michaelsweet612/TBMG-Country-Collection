include("shared.lua")

-- MCPD POLICE SEMI TRUCK (client). The tractor is the entity's own compiled model,
-- livery included. Local layout: +X = nose, +Y = left (driver side), +Z = up.

local GlowMat = Material("sprites/light_glow02_add")

function ENT:Initialize()
    self.IsTBMGTruckPart = true
    self:SetRenderBounds(Vector(-150, -80, -12), Vector(180, 80, 190))
end

function ENT:OnRemove()
    if IsValid(self.DriverMdl) then self.DriverMdl:Remove() end
end

function ENT:Think()
    local now = CurTime()
    if not (TBMG_JEEP_BODY and TBMG_JEEP_BODY.NightNear and TBMG_JEEP_BODY.NightNear(self)) then return end
    if self:GetDriverPresent() or self:GetNWBool("TBMG_PlayerDriven", false) then
        local hlight = DynamicLight(self:EntIndex() + 8600)
        if hlight then
            hlight.pos        = self:LocalToWorld(Vector(170, 0, 42))
            hlight.r          = 255
            hlight.g          = 248
            hlight.b          = 225
            hlight.brightness = 2.0
            hlight.Decay      = 1000
            hlight.Size       = 320
            hlight.DieTime    = now + 0.12
        end
    end

    if not self:GetSirenActive() then return end
    local flashRight = (math.floor(now * 8.5) % 2 == 0)
    local dlight = DynamicLight(self:EntIndex() + 7600)
    if dlight then
        dlight.pos        = self:LocalToWorld(Vector(66, flashRight and -17 or 17, 130))
        dlight.r          = flashRight and 30 or 255      -- blue on the passenger side, red on the driver side
        dlight.g          = 30
        dlight.b          = flashRight and 255 or 35
        dlight.brightness = 4.0
        dlight.Decay      = 1000
        dlight.Size       = 460
        dlight.DieTime    = now + 0.12
    end
end

function ENT:Draw()
    if not (TBMG_JEEP_BODY and TBMG_JEEP_BODY.Draw) then self:DrawModel() return end
    TBMG_JEEP_BODY.Draw(self, "semi_police", {
        hasDriver = self:GetDriverPresent(),
        sirenOn   = self:GetSirenActive(),
        steer     = self:GetSteerAngle() * 28,
        speed     = self:GetCabSpeed(),
    })
end

function ENT:DrawTranslucent()
    if not (TBMG_JEEP_BODY and TBMG_JEEP_BODY.DrawLights) then return end
    local engineOn = self:GetDriverPresent() or self:GetNWBool("TBMG_PlayerDriven", false)
    TBMG_JEEP_BODY.DrawLights(self, engineOn, self:GetSirenActive(), "semi_police")

    if engineOn then
        render.SetMaterial(GlowMat)
        for _, y in ipairs({ -36, -18, 0, 18, 36 }) do     -- amber lamps above the windscreen
            render.DrawSprite(self:LocalToWorld(Vector(61.5, y, 124.4)), 16, 16, Color(255, 175, 35, 220))
        end
    end
end
