include("shared.lua")

-- the three lenses, on the side of the head that faces the driver: green, yellow, red
local GlowMat = Material("sprites/light_glow02_add")
local LAMPS = { [0] = { Vector(-9, 170, 218), Color(60, 255, 120) }, [1] = { Vector(-9, 170, 232), Color(255, 200, 40) },
                [2] = { Vector(-9, 170, 246), Color(255, 50, 40) } }

function ENT:Initialize()
    self:SetRenderBounds(Vector(-20, -16, -4), Vector(20, 190, 270))
end

function ENT:Draw()
    self:DrawModel()
end

function ENT:DrawTranslucent()
    local lamp = LAMPS[self:GetNWInt("State", 2)]
    if not lamp then return end
    local at = self:LocalToWorld(lamp[1])
    if at:DistToSqr(EyePos()) > 6000 * 6000 then return end
    render.SetMaterial(GlowMat)
    render.DrawSprite(at, 26, 26, lamp[2])
    render.DrawSprite(at, 12, 12, Color(255, 255, 255, 210))
end
