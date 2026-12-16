include("shared.lua")

local GlowMat = Material("sprites/light_glow02_add")
local HEAD = Vector(98, 0, 309)          -- just under the glass
local WARM = Color(255, 224, 160)

function ENT:Initialize()
    self:SetRenderBounds(Vector(-20, -30, -10), Vector(130, 30, 340))
    self.NextLook = 0
end

function ENT:Think()
    local now = CurTime()
    if now >= self.NextLook then
        self.NextLook = now + 1 + math.Rand(0, 0.5)
        -- look well above the lamp so its own light cannot switch it off again
        local c = render.GetLightColor(self:GetPos() + Vector(0, 0, 640))
        local light = c.x * 0.2126 + c.y * 0.7152 + c.z * 0.0722
        local limit = GetConVar("tbmg_headlight_dark")
        self.Lit = light < (limit and limit:GetFloat() or 0.06) * (self.Lit and 1.5 or 1)
        self:SetSkin(self.Lit and 1 or 0)
    end
    -- real light on the street is costly: only for the lamps close to you
    if self.Lit and self:GetPos():DistToSqr(EyePos()) < 1100 * 1100 then
        local light = DynamicLight(self:EntIndex())
        if light then
            light.pos = self:LocalToWorld(HEAD - Vector(0, 0, 30))
            light.r, light.g, light.b = 255, 214, 150
            light.brightness, light.Size, light.Decay, light.DieTime = 2, 520, 1000, now + 0.25
        end
    end
    self:SetNextClientThink(now + 0.1)
    return true
end

function ENT:Draw()
    self:DrawModel()
end

function ENT:DrawTranslucent()
    if not self.Lit then return end
    render.SetMaterial(GlowMat)
    render.DrawSprite(self:LocalToWorld(HEAD), 70, 70, WARM)
end
