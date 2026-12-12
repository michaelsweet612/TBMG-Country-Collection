--[[===========================================================================
    TBMG big explosion (client): fireball, smoke column, dust ring and flash.
===========================================================================--]]

if not CLIENT then return end

local function Puff(emitter, mat, pos, vel, life, size0, size1, shade, alpha)
    local p = emitter:Add(mat, pos)
    if not p then return nil end
    p:SetVelocity(vel)
    p:SetDieTime(life)
    p:SetStartAlpha(alpha)
    p:SetEndAlpha(0)
    p:SetStartSize(size0)
    p:SetEndSize(size1)
    p:SetRoll(math.Rand(0, 360))
    p:SetRollDelta(math.Rand(-0.7, 0.7))
    p:SetColor(shade.r, shade.g, shade.b)
    p:SetAirResistance(110)
    return p
end

net.Receive("TBMG_BigBlast", function()
    local center = net.ReadVector()
    local emitter = ParticleEmitter(center)
    if not emitter then return end

    for _ = 1, 90 do            -- the fireball
        local v = VectorRand():GetNormalized() * math.Rand(120, 900)
        v.z = math.abs(v.z) * 1.1
        Puff(emitter, "particles/flamelet" .. math.random(1, 5), center + VectorRand() * 60, v,
            math.Rand(0.7, 1.7), math.Rand(70, 130), math.Rand(190, 320), Color(255, math.random(150, 235), 120), 255)
    end
    for _ = 1, 55 do            -- the smoke column
        local v = Vector(math.Rand(-190, 190), math.Rand(-190, 190), math.Rand(90, 640))
        local grey = math.random(28, 70)
        local p = Puff(emitter, "particle/particle_smokegrenade", center + VectorRand() * 90, v,
            math.Rand(3.5, 8), math.Rand(90, 160), math.Rand(300, 470), Color(grey, grey, grey), 235)
        if p then p:SetGravity(Vector(0, 0, 45)) end
    end
    for i = 1, 48 do            -- dust racing along the ground
        local a = i / 48 * math.pi * 2
        Puff(emitter, "particle/particle_smokegrenade", center - Vector(0, 0, 70),
            Vector(math.cos(a), math.sin(a), 0.03) * math.Rand(1100, 1500), math.Rand(1.2, 2.2), 50, 220, Color(150, 135, 115), 170)
    end
    emitter:Finish()

    local light = DynamicLight(math.random(8000, 9000))
    if light then
        light.pos = center + Vector(0, 0, 90)
        light.r, light.g, light.b = 255, 160, 70
        light.brightness = 7
        light.size = 2600
        light.decay = 2200
        light.dietime = CurTime() + 1.6
    end

    local ply = LocalPlayer()
    if IsValid(ply) then
        local near = 1 - math.Clamp(ply:GetPos():Distance(center) / 3200, 0, 1)
        if near > 0 then ply:ScreenFade(SCREENFADE.IN, Color(255, 214, 150, math.floor(190 * near)), 0.7, 0.04) end
    end
end)
