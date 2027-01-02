include("shared.lua")

local MODEL = "models/tbmg/echidna/ouroboros.mdl"
util.PrecacheModel(MODEL)

local sin, Clamp = math.sin, math.Clamp

local OSTATE_SLITHER      = 0
local OSTATE_ARCANE_SLASH = 1
local OSTATE_TAIL_LUNGE   = 2
local OSTATE_COIL_BIND    = 3
local OSTATE_RAGE_METEORS = 4
local OSTATE_DEAD         = 5

local ShieldMat = Material("models/props_combine/portalball001_sheet")
local GlowMat   = Material("sprites/light_glow02_add")
local RingMat   = Material("effects/select_ring")

-- Client-side meteor telegraph & arcane bolt visual trails
local ActiveMeteors = {}
local ActiveBolts = {}

net.Receive("TBMG_OuroMeteorWarn", function()
    local pos = net.ReadVector()
    ActiveMeteors[#ActiveMeteors + 1] = {
        pos = pos,
        start = CurTime(),
        impact = CurTime() + 0.95,
    }
end)

net.Receive("TBMG_OuroBoltFX", function()
    local pos = net.ReadVector()
    local vel = net.ReadVector()
    ActiveBolts[#ActiveBolts + 1] = {
        pos = pos,
        vel = vel,
        start = CurTime(),
        dieAt = CurTime() + 2.4,
    }
end)

hook.Add("PostDrawTranslucentRenderables", "TBMG_OuroborosFXDraw", function()
    local now = CurTime()

    -- Draw falling purple Arcane Meteors + glowing warning circles!
    local keepM = {}
    for _, m in ipairs(ActiveMeteors) do
        if now <= m.impact + 0.25 then
            keepM[#keepM + 1] = m
            local frac = Clamp((now - m.start) / math.max(m.impact - m.start, 0.01), 0, 1)
            local radius = 128
            render.SetMaterial(RingMat)
            render.DrawQuadEasy(m.pos + Vector(0, 0, 4), Vector(0, 0, 1), radius * 2, radius * 2, Color(195, 70, 255, 220), now * 140)
            render.DrawQuadEasy(m.pos + Vector(0, 0, 5), Vector(0, 0, 1), radius * 2 * frac, radius * 2 * frac, Color(255, 130, 255, 190), -now * 160)

            -- Falling blazing violet meteor orb!
            if frac < 1.0 then
                local mPos = m.pos + Vector(0, 0, (1 - frac) * 620 + 18)
                render.SetMaterial(GlowMat)
                render.DrawSprite(mPos, 92, 92, Color(205, 85, 255, 255))
                render.DrawSprite(mPos, 46, 46, Color(255, 220, 255, 255))
            end
        end
    end
    ActiveMeteors = keepM

    -- Draw glowing violet Arcane Staff Bolts!
    local keepB = {}
    for _, b in ipairs(ActiveBolts) do
        if now < b.dieAt then
            local age = now - b.start
            local pos = b.pos + b.vel * age
            local tr = util.TraceLine({ start = b.pos, endpos = pos, mask = MASK_SOLID_BRUSHONLY })
            if not tr.Hit then
                keepB[#keepB + 1] = b
                render.SetMaterial(GlowMat)
                render.DrawSprite(pos, 64, 64, Color(175, 55, 255, 240))
                render.DrawSprite(pos, 30, 30, Color(255, 210, 255, 255))
            end
        end
    end
    ActiveBolts = keepB
end)

function ENT:Initialize()
    self:SetRenderBounds(Vector(-130, -110, -24), Vector(140, 110, 180))
end

function ENT:Draw()
    local state = self:GetOuroState()
    local t = CurTime()
    local elapsed = t - self:GetStateStart()

    if TBMG_OUROBOROS_BONES and TBMG_ECHIDNA then
        TBMG_ECHIDNA.BindBoneCallback(self, TBMG_OUROBOROS_BONES)
        local flinch = (t < self:GetFlinchEnd()) and sin(t * 60) * 6 or 0
        local slither = sin(t * 3.0)
        local slither2 = sin(t * 3.0 - 1.2)
        local slither3 = sin(t * 3.0 - 2.4)

        local waistP, torsoP = 2 + sin(t * 2.1) * 3, 2
        local armLP, armRP = 0, 0
        local staffP = 0
        local tHeadY, tHeadP = 0, 0
        local tJawUp, tJawLow = -10 + sin(t * 3.6) * 6, 12 + sin(t * 3.6) * 6
        local rootP = 0

        if state == OSTATE_ARCANE_SLASH then
            local k = sin(Clamp(elapsed / 0.95, 0, 1) * math.pi)
            torsoP = -8 * k
            armLP  = -38 * k
            armRP  = -28 * k
            staffP =  22 * k
            tJawUp = -24 * k
            tJawLow = 26 * k
        elseif state == OSTATE_TAIL_LUNGE then
            local k = sin(Clamp(elapsed / 0.85, 0, 1) * math.pi)
            torsoP  =  8 * k
            tHeadY  = -42 * k
            tHeadP  =  26 * k
            tJawUp  = -38 * k
            tJawLow =  42 * k
        elseif state == OSTATE_COIL_BIND then
            torsoP  = 10 + sin(t * 6.5) * 4
            armRP   = -40
            tJawUp  = -18 - sin(t * 8) * 10
            tJawLow =  20 + sin(t * 8) * 10
        elseif state == OSTATE_RAGE_METEORS then
            torsoP  = -14 + sin(t * 5.0) * 3
            armLP   = -52
            armRP   = -34
            staffP  = -18
            tJawUp  = -32
            tJawLow =  36
        elseif state == OSTATE_DEAD then
            local k = Clamp(elapsed / 1.1, 0, 1)
            rootP = 74 * k
            waistP = 18 * k
            tJawUp = -18 * k
            tJawLow = 28 * k
        end

        local turns = {
            root         = { rootP, 0, 0 },
            coil_base    = { 0, slither * 7, 0 },
            waist        = { waistP, -slither * 5, 0 },
            torso        = { torsoP, flinch, slither * 2.5 },
            head         = { -torsoP * 0.4, flinch * 0.7, 0 },
            arm_L        = { armLP, 6, 0 },
            forearm_L    = { armLP * 0.4, 0, 0 },
            staff        = { staffP, 0, 0 },
            arm_R        = { armRP, -8, -6 },
            forearm_R    = { armRP * 0.35, 0, 0 },
            tail1        = { 0, slither * 12, 0 },
            tail2        = { 0, slither2 * 16, 0 },
            tail3        = { 0, slither3 * 16, 0 },
            tail4        = { tHeadP * 0.4, slither2 * 12 + tHeadY * 0.4, 0 },
            tail5        = { tHeadP * 0.6, tHeadY * 0.6, 0 },
            tail_head    = { tHeadP * 0.4, tHeadY * 0.4, 0 },
            tail_jaw_up  = { tJawUp, 0, 0 },
            tail_jaw_low = { tJawLow, 0, 0 },
        }
        self._echidnaWorld = TBMG_ECHIDNA.SolveBones(TBMG_OUROBOROS_BONES, turns)
    end

    self:DrawModel()

    -- Glowing purple orb sprite on her Magic Serpent Staff!
    if state ~= OSTATE_DEAD then
        local orbPos = self:GetPos() + self:GetForward() * 24 + self:GetRight() * -17 + Vector(0, 0, 114)
        local pulse = 44 + sin(t * 6.5) * 10
        render.SetMaterial(GlowMat)
        render.DrawSprite(orbPos, pulse, pulse, Color(185, 65, 255, 190))

        -- Shimmering Violet Arcane Shield during Rage Meteor Barrage!
        if self:GetShieldActive() then
            render.SetMaterial(ShieldMat)
            render.DrawSphere(self:GetPos() + Vector(0, 0, 74), 92 + sin(t * 9) * 4, 24, 18, Color(175, 65, 255, 95))
        end
    end
end
