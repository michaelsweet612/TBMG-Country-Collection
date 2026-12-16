include("shared.lua")

local GlowMat = Material("sprites/light_glow02_add")

function ENT:Think()
    if not self:GetSirenActive() then return end
    if not (TBMG_JEEP_BODY and TBMG_JEEP_BODY.NightNear and TBMG_JEEP_BODY.NightNear(self)) then return end
    local now      = CurTime()
    local flashRed = (math.floor(now * 7.5) % 2 == 0)

    local dlight = DynamicLight(self:EntIndex() + 16000)
    if dlight then
        dlight.pos        = self:LocalToWorld(Vector(flashRed and -34 or 34, 10, 142))
        dlight.r          = flashRed and 255 or 25
        dlight.g          = 25
        dlight.b          = flashRed and 25 or 255
        dlight.brightness = 4.2
        dlight.Decay      = 1000
        dlight.Size       = 460
        dlight.DieTime    = now + 0.12
    end
end

function ENT:Draw()
    self:DrawModel()
end

function ENT:DrawTranslucent()
    render.SetMaterial(GlowMat)
    -- Twin front headlights (+Y nose!), on by themselves when it is dark
    if TBMG_JEEP_BODY and TBMG_JEEP_BODY.IsDark and TBMG_JEEP_BODY.IsDark(self) then
        render.DrawSprite(self:LocalToWorld(Vector( 42, 118, 44)), 38, 38, Color(220, 240, 255, 225))
        render.DrawSprite(self:LocalToWorld(Vector(-42, 118, 44)), 38, 38, Color(220, 240, 255, 225))
    end
    if not self:GetSirenActive() then return end
    local flashRed = (math.floor(CurTime() * 7.5) % 2 == 0)

    -- Bright alternating RED & BLUE roof emergency strobes!
    if flashRed then
        render.DrawSprite(self:LocalToWorld(Vector(-42, 14, 134)), 76, 76, Color(255, 35, 35, 250))
        render.DrawSprite(self:LocalToWorld(Vector(-38, 116, 68)), 42, 42, Color(255, 35, 35, 230))
    else
        render.DrawSprite(self:LocalToWorld(Vector( 42, 14, 134)), 76, 76, Color(35, 115, 255, 250))
        render.DrawSprite(self:LocalToWorld(Vector( 38, 116, 68)), 42, 42, Color(35, 115, 255, 230))
    end
end
