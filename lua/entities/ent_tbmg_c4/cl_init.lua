include("shared.lua")

local MatGlow = Material("sprites/light_glow02_add")

function ENT:Draw()
    -- Render our studio-shaded 3D Military M112 C4 Demolition Charge directly onto the planted surface!
    if TBMG_GetC4Meshes then
        local meshes, mat = TBMG_GetC4Meshes()
        if meshes and meshes.brick and mat then
            local m = Matrix()
            m:Translate(self:GetPos())
            m:Rotate(self:GetAngles())
            m:Scale(Vector(0.95, 0.95, 0.95))
            render.SetMaterial(mat)
            render.SetColorModulation(1, 1, 1)
            cam.PushModelMatrix(m)
                meshes.brick:Draw()
            cam.PopModelMatrix()
        else
            self:DrawModel()
        end
    else
        self:DrawModel()
    end

    if not self:GetNWBool("TBMG_C4Armed", false) then return end

    local now = CurTime()
    local trig = self:GetNWBool("TBMG_C4Triggered", false)
    local blink = trig and (math.sin(now * 36) > 0) or (math.sin(now * 4.5) > 0.65)
    if not blink then return end

    local ledPos = self:LocalToWorld(Vector(2.05, 1.06, 3.15))
    render.SetMaterial(MatGlow)
    render.DrawSprite(ledPos, trig and 22 or 14, trig and 22 or 14, Color(255, 35, 25, 240))
    render.DrawSprite(ledPos, 6, 6, Color(255, 235, 210, 255))

    local dl = DynamicLight(self:EntIndex())
    if dl then
        dl.pos        = ledPos
        dl.r          = 255
        dl.g          = 35
        dl.b          = 20
        dl.brightness = trig and 3.4 or 1.6
        dl.decay      = 1200
        dl.size       = trig and 140 or 80
        dl.dietime    = now + 0.12
    end
end

net.Receive("TBMG_C4_Boom", function()
    local pos = net.ReadVector()
    local nrm = net.ReadVector()

    local dl = DynamicLight(math.random(72000, 78999))
    if dl then
        dl.pos        = pos
        dl.r          = 255
        dl.g          = 175
        dl.b          = 65
        dl.brightness = 7.5
        dl.decay      = 2200
        dl.size       = 680
        dl.dietime    = CurTime() + 0.4
    end

    local em = ParticleEmitter(pos)
    if not em then return end

    for i = 1, 28 do
        local p = em:Add("particles/flamelet" .. math.random(1, 5), pos + VectorRand() * 16)
        if p then
            p:SetVelocity(VectorRand() * math.Rand(140, 420) - nrm * math.Rand(80, 260) + Vector(0, 0, math.Rand(40, 180)))
            p:SetDieTime(math.Rand(0.32, 0.78))
            p:SetStartAlpha(255)
            p:SetEndAlpha(0)
            p:SetStartSize(math.Rand(28, 56))
            p:SetEndSize(math.Rand(85, 145))
            p:SetColor(255, math.random(130, 215), 55)
            p:SetAirResistance(140)
        end
    end

    for i = 1, 34 do
        local p = em:Add("particle/smokesprites_000" .. math.random(1, 9), pos + VectorRand() * 24)
        if p then
            p:SetVelocity(VectorRand() * math.Rand(80, 280) - nrm * math.Rand(40, 180) + Vector(0, 0, math.Rand(60, 220)))
            p:SetDieTime(math.Rand(1.6, 3.4))
            p:SetStartAlpha(200)
            p:SetEndAlpha(0)
            p:SetStartSize(math.Rand(36, 68))
            p:SetEndSize(math.Rand(135, 225))
            local g = math.random(36, 72)
            p:SetColor(g, g, g)
            p:SetAirResistance(90)
        end
    end

    for i = 1, 24 do
        local p = em:Add("effects/spark", pos + VectorRand() * 10)
        if p then
            p:SetVelocity(VectorRand() * math.Rand(240, 680) + Vector(0, 0, math.Rand(60, 260)))
            p:SetDieTime(math.Rand(0.35, 0.85))
            p:SetStartAlpha(255)
            p:SetEndAlpha(0)
            p:SetStartSize(math.Rand(3, 6))
            p:SetEndSize(1)
            p:SetStartLength(22)
            p:SetEndLength(6)
            p:SetColor(255, 210, 120)
            p:SetGravity(Vector(0, 0, -560))
            p:SetCollide(true)
            p:SetBounce(0.45)
        end
    end

    em:Finish()
end)
