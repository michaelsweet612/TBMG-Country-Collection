include("shared.lua")

local GlowMat = Material("sprites/light_glow02_add")

function ENT:Draw()
    self:DrawModel()
end

function ENT:DrawTranslucent()
    local fuseAt = self:GetNWFloat("FuseAt", 0)
    local rem = math.max(0, fuseAt - CurTime())
    local rate = (rem < 0.75) and 24 or ((rem < 1.5) and 13 or 7)
    local pulse = 0.5 + 0.5 * math.sin(CurTime() * rate)
    local top = self:GetPos() + self:GetUp() * 14
    render.SetMaterial(GlowMat)
    local sz = 22 + pulse * 26
    render.DrawSprite(top, sz, sz, Color(255, 45, 28, math.floor(140 + pulse * 115)))

    local dl = DynamicLight(self:EntIndex())
    if dl then
        dl.pos        = top
        dl.r          = 255
        dl.g          = 40
        dl.b          = 20
        dl.brightness = 1.5 + pulse * 2.5
        dl.Decay      = 1200
        dl.Size       = 140
        dl.DieTime    = CurTime() + 0.08
    end
end

local SMOKE_SPRITES = {
    "particle/smokesprites_0001",
    "particle/smokesprites_0002",
    "particle/smokesprites_0003",
    "particle/smokesprites_0004",
    "particle/smokesprites_0005",
    "particle/smokesprites_0006",
    "particle/smokesprites_0007",
    "particle/smokesprites_0008",
}

local function SpawnMassiveBigGrenadeExplosion(pos)
    local dl = DynamicLight(7800 + math.random(0, 40))
    if dl then
        dl.pos        = pos + Vector(0, 0, 40)
        dl.r          = 255
        dl.g          = 175
        dl.b          = 65
        dl.brightness = 9.5
        dl.Decay      = 850
        dl.Size       = 1150
        dl.DieTime    = CurTime() + 0.95
    end

    local em = ParticleEmitter(pos)
    if not em then return end

    -- 1. Colossal blinding fireball dome
    for _ = 1, 28 do
        local p = em:Add("particles/flamelet" .. math.random(1, 5), pos + VectorRand() * 36)
        if p then
            local dir = (VectorRand() + Vector(0, 0, 0.65)):GetNormalized()
            p:SetVelocity(dir * math.Rand(220, 640))
            p:SetDieTime(math.Rand(0.55, 1.25))
            p:SetStartAlpha(255)
            p:SetEndAlpha(0)
            p:SetStartSize(math.Rand(68, 120))
            p:SetEndSize(math.Rand(220, 360))
            p:SetRoll(math.Rand(0, 360))
            p:SetRollDelta(math.Rand(-2.2, 2.2))
            p:SetAirResistance(120)
            p:SetGravity(Vector(0, 0, 150))
            p:SetColor(255, math.random(135, 220), math.random(40, 95))
        end
    end

    -- 2. Towering mushroom smoke column
    for i = 1, 34 do
        local p = em:Add(SMOKE_SPRITES[math.random(1, #SMOKE_SPRITES)], pos + VectorRand() * 48)
        if p then
            local dir = (i <= 16)
                and Vector(math.Rand(-0.35, 0.35), math.Rand(-0.35, 0.35), math.Rand(0.95, 1.65))
                or (VectorRand() + Vector(0, 0, 0.35))
            p:SetVelocity(dir:GetNormalized() * math.Rand(220, 620))
            p:SetDieTime(math.Rand(3.0, 5.8))
            p:SetStartAlpha(225)
            p:SetEndAlpha(0)
            p:SetStartSize(math.Rand(82, 130))
            p:SetEndSize(math.Rand(280, 460))
            p:SetRoll(math.Rand(0, 360))
            p:SetRollDelta(math.Rand(-1.0, 1.0))
            p:SetAirResistance(85)
            p:SetGravity(Vector(0, 0, math.Rand(40, 110)))
            local shade = math.random(22, 54)
            p:SetColor(shade + 8, shade + 2, shade)
        end
    end

    -- 3. Huge ground shockwave dust ring
    for i = 0, 23 do
        local ang = (i / 24) * math.pi * 2
        local ringDir = Vector(math.cos(ang), math.sin(ang), 0.06)
        local p = em:Add(SMOKE_SPRITES[math.random(1, #SMOKE_SPRITES)], pos + ringDir * 28 + Vector(0, 0, 10))
        if p then
            p:SetVelocity(ringDir * math.Rand(680, 980))
            p:SetDieTime(math.Rand(1.1, 2.0))
            p:SetStartAlpha(175)
            p:SetEndAlpha(0)
            p:SetStartSize(math.Rand(54, 84))
            p:SetEndSize(math.Rand(175, 270))
            p:SetRoll(math.Rand(0, 360))
            p:SetRollDelta(math.Rand(-2, 2))
            p:SetAirResistance(165)
            p:SetGravity(Vector(0, 0, 22))
            p:SetColor(152, 140, 122)
        end
    end

    -- 4. Blazing shrapnel & sparks flying across the block
    for _ = 1, 44 do
        local p = em:Add("effects/spark", pos + VectorRand() * 20)
        if p then
            local dir = (VectorRand() + Vector(0, 0, 0.75)):GetNormalized()
            p:SetVelocity(dir * math.Rand(420, 1280))
            p:SetDieTime(math.Rand(0.85, 2.4))
            p:SetStartAlpha(255)
            p:SetEndAlpha(0)
            p:SetStartSize(math.Rand(6, 12))
            p:SetEndSize(1)
            p:SetStartLength(math.Rand(24, 52))
            p:SetEndLength(2)
            p:SetAirResistance(20)
            p:SetGravity(Vector(0, 0, -560))
            p:SetCollide(true)
            p:SetBounce(0.35)
            p:SetColor(255, math.random(165, 235), math.random(60, 120))
        end
    end

    em:Finish()
end

net.Receive("TBMG_BigGrenade_Boom", function()
    local pos = net.ReadVector()
    SpawnMassiveBigGrenadeExplosion(pos)
end)
