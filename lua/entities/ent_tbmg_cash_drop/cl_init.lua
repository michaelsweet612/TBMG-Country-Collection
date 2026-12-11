include("shared.lua")

-- ============================================================================
-- CLASSIC GTA FLOATING GREEN CASH BRICK + WHITE CURRENCY BAND RENDERER
--   • Layered crisp dollar-green brick stack with white paper strap around
--     the center, gentle nostalgic tilt, continuous 360° spinning circle,
--     smooth up-and-down bobbing, and soft emerald GTA pickup glow!
-- ============================================================================

local WhiteMat = Material("models/debug/debugwhite")
local GlowMat  = Material("sprites/light_glow02_add")

surface.CreateFont("TBMG_CashDropTag", {
    font      = "Arial Black",
    size      = 32,
    weight    = 900,
    antialias = true,
})

function ENT:Initialize()
    self:SetRenderBounds(Vector(-24, -24, -4), Vector(24, 24, 48))
    self.CubeMdl = nil
    self.Phase   = (self:EntIndex() * 1.37) % (math.pi * 2)
end

function ENT:OnRemove()
    if IsValid(self.CubeMdl) then
        self.CubeMdl:Remove()
        self.CubeMdl = nil
    end
end

local function EnsureCube(self)
    if not IsValid(self.CubeMdl) then
        self.CubeMdl = ClientsideModel("models/hunter/blocks/cube025x025x025.mdl", RENDERGROUP_OPAQUE)
        if IsValid(self.CubeMdl) then
            self.CubeMdl:SetNoDraw(true)
            self.CubeMdl:SetMaterial("models/debug/debugwhite")
        end
    end
end

local function DrawCashPart(cube, origin, ang, localOff, scaleVec, r, g, b)
    local m = Matrix()
    m:Scale(scaleVec)
    local worldPos = origin + ang:Forward() * localOff.x - ang:Right() * localOff.y + ang:Up() * localOff.z
    cube:SetPos(worldPos)
    cube:SetAngles(ang)
    cube:EnableMatrix("RenderMultiply", m)
    render.SetColorModulation(r, g, b)
    cube:DrawModel()
end

function ENT:GetFloatTransform(now)
    local phase = self.Phase or 0
    local bobZ  = 19.0 + math.sin(now * 3.1 + phase) * 5.0
    local yaw   = (now * 118.0 + phase * 57.3) % 360
    local pos   = self:GetPos() + Vector(0, 0, bobZ)
    local ang   = Angle(12, yaw, 14)
    return pos, ang
end

function ENT:ShouldBlinkHide(now)
    local despawn = self:GetDespawnTime()
    if despawn > 0 and (despawn - now) <= 10.0 then
        return (math.floor(now * 7.0) % 2 == 0)
    end
    return false
end

function ENT:Draw()
    local now = CurTime()
    if self:ShouldBlinkHide(now) then return end

    EnsureCube(self)
    local cube = self.CubeMdl
    if not IsValid(cube) then return end

    local origin, ang = self:GetFloatTransform(now)

    render.MaterialOverride(WhiteMat)

    -- 1. Main Thick Dollar-Bill Green Cash Brick (outer crisp bill green + subtle layered bill edges!)
    DrawCashPart(cube, origin, ang, Vector(0, 0,  0.0), Vector(1.45, 0.76, 0.56), 0.16, 0.64, 0.24) -- Rich GTA bill green core
    DrawCashPart(cube, origin, ang, Vector(0, 0,  2.3), Vector(1.48, 0.78, 0.14), 0.24, 0.78, 0.34) -- Bright top bill sheet
    DrawCashPart(cube, origin, ang, Vector(0, 0, -2.3), Vector(1.48, 0.78, 0.14), 0.12, 0.52, 0.19) -- Shaded bottom bill sheet
    -- Subtle dark-green engraved note frame on top & bottom faces
    DrawCashPart(cube, origin, ang, Vector(0, 0,  3.2), Vector(1.26, 0.58, 0.04), 0.10, 0.44, 0.16)
    DrawCashPart(cube, origin, ang, Vector(0, 0, -3.2), Vector(1.26, 0.58, 0.04), 0.10, 0.44, 0.16)

    -- 2. Crisp WHITE Paper Currency Band / Stack Wrapper wrapped tightly around the center of the green brick!
    DrawCashPart(cube, origin, ang, Vector(0, 0,  0.0), Vector(0.38, 0.84, 0.64), 0.96, 0.97, 0.95)
    -- Subtle thin emerald stripe inside the white paper currency strap
    DrawCashPart(cube, origin, ang, Vector(0, 0,  0.0), Vector(0.14, 0.86, 0.66), 0.18, 0.70, 0.28)

    render.SetColorModulation(1, 1, 1)
    render.MaterialOverride(nil)
end

function ENT:DrawTranslucent()
    local now = CurTime()
    if self:ShouldBlinkHide(now) then return end

    local origin = self:GetFloatTransform(now)
    local basePos = self:GetPos()
    local pulse = 0.75 + 0.25 * math.sin(now * 3.8 + (self.Phase or 0))

    -- Classic original-GTA soft emerald pickup glow aura around the floating stack & ground spot!
    render.SetMaterial(GlowMat)
    render.DrawSprite(origin, 38 * pulse, 38 * pulse, Color(75, 255, 115, 115))
    render.DrawSprite(basePos + Vector(0, 0, 2.5), 32 * pulse, 32 * pulse, Color(55, 235, 95, 85))

    -- Subtle floating "$XX" readout when player is close (< 240u)
    local lp = LocalPlayer()
    if IsValid(lp) and lp:GetPos():DistToSqr(basePos) <= (240 * 240) then
        local amt = self:GetCashAmount()
        if amt > 0 then
            local eyeAng = (lp:EyePos() - origin):Angle()
            local tagAng = Angle(0, eyeAng.y + 90, 90)
            cam.Start3D2D(origin + Vector(0, 0, 12.5), tagAng, 0.11)
                draw.SimpleText("$" .. string.Comma(amt), "TBMG_CashDropTag", 1, 1, Color(0, 0, 0, 210), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                draw.SimpleText("$" .. string.Comma(amt), "TBMG_CashDropTag", 0, 0, Color(115, 255, 145, 245), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            cam.End3D2D()
        end
    end
end
