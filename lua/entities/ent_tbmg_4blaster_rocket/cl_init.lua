include("shared.lua")

local GlowMat = Material("sprites/light_glow02_add")

function ENT:Draw()
    self:DrawModel()
end

function ENT:DrawTranslucent()
    local tailPos = self:GetPos() - self:GetForward() * 14
    render.SetMaterial(GlowMat)
    local pulse = math.Rand(28, 44)
    render.DrawSprite(tailPos, pulse, pulse, Color(255, 175, 65, 240))
    render.DrawSprite(tailPos, pulse * 0.55, pulse * 0.55, Color(255, 245, 210, 255))

    local dl = DynamicLight(self:EntIndex())
    if dl then
        dl.pos        = tailPos
        dl.r          = 255
        dl.g          = 150
        dl.b          = 55
        dl.brightness = 3.2
        dl.Decay      = 1400
        dl.Size       = 220
        dl.DieTime    = CurTime() + 0.08
    end
end

-- ============================================================================
-- MASSIVE REALISTIC MULTI-LAYER EXPLOSION VFX (Fireball, Mushroom Plume,
-- Shockwave Dust Ring, Glowing Sparks, Embers, & Intense Dynamic Flash!)
-- ============================================================================
local SMOKE_SPRITES = {
    "particle/smokesprites_0001",
    "particle/smokesprites_0002",
    "particle/smokesprites_0003",
    "particle/smokesprites_0004",
    "particle/smokesprites_0005",
    "particle/smokesprites_0006",
    "particle/smokesprites_0007",
    "particle/smokesprites_0008",
    "particle/smokesprites_0009",
    "particle/smokesprites_0010",
}

local function SpawnRealisticExplosion(pos, norm, salvoIdx)
    -- Intense blinding explosion flash light
    local dl = DynamicLight(7400 + (salvoIdx or 1) + math.random(0, 60))
    if dl then
        dl.pos        = pos + norm * 24
        dl.r          = 255
        dl.g          = 165
        dl.b          = 60
        dl.brightness = 7.5
        dl.Decay      = 1200
        dl.Size       = 720
        dl.DieTime    = CurTime() + 0.65
    end

    local em = ParticleEmitter(pos)
    if not em then return end

    -- 1. Incandescent white-hot & fiery-orange expanding fireball core
    for i = 1, 16 do
        local p = em:Add("particles/flamelet" .. math.random(1, 5), pos + VectorRand() * 24)
        if p then
            local dir = (VectorRand() + Vector(0, 0, 0.55)):GetNormalized()
            p:SetVelocity(dir * math.Rand(140, 420))
            p:SetDieTime(math.Rand(0.35, 0.82))
            p:SetStartAlpha(255)
            p:SetEndAlpha(0)
            p:SetStartSize(math.Rand(42, 78))
            p:SetEndSize(math.Rand(135, 225))
            p:SetRoll(math.Rand(0, 360))
            p:SetRollDelta(math.Rand(-2.5, 2.5))
            p:SetAirResistance(140)
            p:SetGravity(Vector(0, 0, 120))
            p:SetColor(255, math.random(145, 215), math.random(45, 95))
        end
    end

    -- 2. Towering dark-grey / black billowing mushroom smoke column
    for i = 1, 22 do
        local p = em:Add(SMOKE_SPRITES[math.random(1, #SMOKE_SPRITES)], pos + VectorRand() * 34)
        if p then
            local rise = (i <= 10) and Vector(math.Rand(-0.4, 0.4), math.Rand(-0.4, 0.4), math.Rand(0.85, 1.45)) or (VectorRand() + Vector(0, 0, 0.4))
            p:SetVelocity(rise:GetNormalized() * math.Rand(160, 460))
            p:SetDieTime(math.Rand(2.2, 4.6))
            p:SetStartAlpha(215)
            p:SetEndAlpha(0)
            p:SetStartSize(math.Rand(54, 92))
            p:SetEndSize(math.Rand(190, 320))
            p:SetRoll(math.Rand(0, 360))
            p:SetRollDelta(math.Rand(-1.2, 1.2))
            p:SetAirResistance(95)
            p:SetGravity(Vector(0, 0, math.Rand(35, 95)))
            local shade = math.random(26, 62)
            p:SetColor(shade + 6, shade + 2, shade)
        end
    end

    -- 3. Expanding ground-hugging shockwave dust ring
    for i = 0, 15 do
        local ang = (i / 16) * math.pi * 2
        local ringDir = Vector(math.cos(ang), math.sin(ang), 0.08)
        local p = em:Add(SMOKE_SPRITES[math.random(1, #SMOKE_SPRITES)], pos + ringDir * 18 + Vector(0, 0, 8))
        if p then
            p:SetVelocity(ringDir * math.Rand(460, 680))
            p:SetDieTime(math.Rand(0.75, 1.45))
            p:SetStartAlpha(155)
            p:SetEndAlpha(0)
            p:SetStartSize(math.Rand(36, 56))
            p:SetEndSize(math.Rand(115, 180))
            p:SetRoll(math.Rand(0, 360))
            p:SetRollDelta(math.Rand(-2, 2))
            p:SetAirResistance(190)
            p:SetGravity(Vector(0, 0, 20))
            p:SetColor(145, 134, 118)
        end
    end

    -- 4. High-velocity incandescent sparks & burning shrapnel arcing out with gravity
    for i = 1, 28 do
        local p = em:Add("effects/spark", pos + VectorRand() * 14)
        if p then
            local dir = (VectorRand() + Vector(0, 0, 0.7)):GetNormalized()
            p:SetVelocity(dir * math.Rand(320, 960))
            p:SetDieTime(math.Rand(0.65, 1.85))
            p:SetStartAlpha(255)
            p:SetEndAlpha(0)
            p:SetStartSize(math.Rand(4, 9))
            p:SetEndSize(1)
            p:SetStartLength(math.Rand(16, 36))
            p:SetEndLength(2)
            p:SetAirResistance(24)
            p:SetGravity(Vector(0, 0, -540))
            p:SetCollide(true)
            p:SetBounce(0.35)
            p:SetColor(255, math.random(175, 235), math.random(70, 125))
        end
    end

    em:Finish()
end

net.Receive("TBMG_4Blaster_Boom", function()
    local pos      = net.ReadVector()
    local norm     = net.ReadVector()
    local salvoIdx = net.ReadUInt(3)
    SpawnRealisticExplosion(pos, norm, salvoIdx)
end)
