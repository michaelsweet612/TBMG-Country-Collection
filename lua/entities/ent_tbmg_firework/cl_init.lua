include("shared.lua")

local glow = Material("sprites/light_glow02_add")
local spark = "effects/spark"

function ENT:Draw()
    self:DrawModel()
    render.SetMaterial(glow)
    render.DrawSprite(self:GetPos(), 30, 30, Color(255, 180, 80))
end

-- a trail of sparks behind the rocket
function ENT:Think()
    local em = ParticleEmitter(self:GetPos())
    if not em then return end
    for _ = 1, 3 do
        local p = em:Add(spark, self:GetPos() - self:GetForward() * 6)
        if p then
            p:SetVelocity(VectorRand() * 40 - self:GetForward() * 60)
            p:SetDieTime(math.Rand(0.3, 0.6))
            p:SetStartAlpha(255) p:SetEndAlpha(0)
            p:SetStartSize(math.Rand(2, 4)) p:SetEndSize(0)
            p:SetColor(255, math.random(120, 210), 60)
            p:SetGravity(Vector(0, 0, -150))
        end
    end
    em:Finish()
    self:SetNextClientThink(CurTime() + 0.03)
    return true
end

-- the burst: a ball of coloured sparks, then a second smaller one
net.Receive("TBMG_FireworkBurst", function()
    local pos = net.ReadVector()
    local r, g, b = net.ReadUInt(8), net.ReadUInt(8), net.ReadUInt(8)
    local em = ParticleEmitter(pos)
    if not em then return end
    for i = 1, 140 do
        local p = em:Add(spark, pos)
        if p then
            local dir = VectorRand():GetNormalized()
            p:SetVelocity(dir * math.Rand(180, 420))
            p:SetDieTime(math.Rand(1.2, 2.2))
            p:SetStartAlpha(255) p:SetEndAlpha(0)
            p:SetStartSize(math.Rand(4, 7)) p:SetEndSize(0)
            p:SetColor(r, g, b)
            p:SetGravity(Vector(0, 0, -160))
            p:SetAirResistance(70)
        end
    end
    for i = 1, 40 do
        local p = em:Add(spark, pos)
        if p then
            p:SetVelocity(VectorRand():GetNormalized() * math.Rand(60, 160))
            p:SetDieTime(math.Rand(0.8, 1.4))
            p:SetStartAlpha(255) p:SetEndAlpha(0)
            p:SetStartSize(5) p:SetEndSize(0)
            p:SetColor(255, 255, 255)
            p:SetGravity(Vector(0, 0, -100))
        end
    end
    em:Finish()
    local d = DynamicLight(math.random(1000, 9999))
    if d then
        d.pos, d.r, d.g, d.b, d.brightness, d.size, d.decay, d.dietime = pos, r, g, b, 4, 500, 1000, CurTime() + 0.5
    end
end)
