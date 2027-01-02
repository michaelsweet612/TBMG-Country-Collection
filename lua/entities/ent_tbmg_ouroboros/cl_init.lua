include("shared.lua")

local MODEL = "models/tbmg/echidna/ouroboros.mdl"
util.PrecacheModel(MODEL)

local sin, Clamp = math.sin, math.Clamp

local OSTATE_SLITHER       = 0
local OSTATE_SWORD_THROW   = 1
local OSTATE_TAIL_LUNGE    = 2
local OSTATE_FIERCE_HUG    = 3
local OSTATE_COIL_BIND     = 4
local OSTATE_RAGE_METEORS  = 5
local OSTATE_CRYSTAL_VULN  = 6
local OSTATE_CRYSTAL_FINAL = 7
local OSTATE_DEAD          = 8

local ShieldMat = Material("models/props_combine/portalball001_sheet")
local GlowMat   = Material("sprites/light_glow02_add")
local RingMat   = Material("effects/select_ring")
local BeamMat   = Material("sprites/physbeam")

-- Client-side 4-projectile Arcane Sword Crescent trails & Crystal shatter bursts
local ActiveBolts = {}
local CrystalBursts = {}

net.Receive("TBMG_OuroBoltFX", function()
    local pos = net.ReadVector()
    local vel = net.ReadVector()
    ActiveBolts[#ActiveBolts + 1] = {
        pos = pos,
        vel = vel,
        start = CurTime(),
        dieAt = CurTime() + 2.6,
    }
end)

net.Receive("TBMG_OuroCrystalFX", function()
    local pos = net.ReadVector()
    local shatter = net.ReadBool()
    CrystalBursts[#CrystalBursts + 1] = {
        pos = pos,
        shatter = shatter,
        start = CurTime(),
        dieAt = CurTime() + (shatter and 1.1 or 0.38),
    }
end)

hook.Add("PostDrawTranslucentRenderables", "TBMG_OuroborosFXDraw", function()
    local now = CurTime()

    -- Draw blazing violet Arcane Sword Crescent projectiles!
    local keepB = {}
    for _, b in ipairs(ActiveBolts) do
        if now < b.dieAt then
            local age = now - b.start
            local pos = b.pos + b.vel * age
            local tr = util.TraceLine({ start = b.pos, endpos = pos, mask = MASK_SOLID_BRUSHONLY })
            if not tr.Hit then
                keepB[#keepB + 1] = b
                local tail = pos - b.vel:GetNormalized() * 52
                render.SetMaterial(BeamMat)
                render.DrawBeam(tail, pos, 22, 0, 1, Color(210, 95, 255, 240))
                render.SetMaterial(GlowMat)
                render.DrawSprite(pos, 84, 84, Color(185, 65, 255, 245))
                render.DrawSprite(pos, 40, 40, Color(255, 225, 255, 255))
            end
        end
    end
    ActiveBolts = keepB

    -- Draw Central Purple Crystal crit flashes & final shatter detonation!
    local keepC = {}
    for _, c in ipairs(CrystalBursts) do
        if now < c.dieAt then
            keepC[#keepC + 1] = c
            local frac = Clamp((now - c.start) / math.max(c.dieAt - c.start, 0.01), 0, 1)
            local size = c.shatter and (120 + frac * 420) or (75 + frac * 115)
            local alpha = (1 - frac) * 255
            render.SetMaterial(GlowMat)
            render.DrawSprite(c.pos, size, size, Color(245, 130, 255, alpha))
            render.DrawSprite(c.pos, size * 0.55, size * 0.55, Color(255, 245, 255, alpha))
        end
    end
    CrystalBursts = keepC
end)

function ENT:Initialize()
    -- Huge render bounds so her ~1,075u sweeping serpent tail NEVER culls out of view!
    self:SetRenderBounds(Vector(-480, -260, -40), Vector(240, 280, 320))
end

function ENT:Draw()
    local state = self:GetOuroState()
    local t = CurTime()
    local elapsed = t - self:GetStateStart()

    if TBMG_OUROBOROS_BONES and TBMG_ECHIDNA then
        TBMG_ECHIDNA.BindBoneCallback(self, TBMG_OUROBOROS_BONES)
        local flinch = (t < self:GetFlinchEnd()) and sin(t * 60) * 6 or 0
        local trackY = self:GetTailTrackYaw()
        local trackP = self:GetTailTrackPitch()
        local exposed = self:GetCrystalExposed()

        -- Majestic rolling serpentine slither wave across ALL 10 tail segments!
        local w1  = sin(t * 2.6)
        local w2  = sin(t * 2.6 - 0.7)
        local w3  = sin(t * 2.6 - 1.4)
        local w4  = sin(t * 2.6 - 2.1)
        local w5  = sin(t * 2.6 - 2.8)
        local w6  = sin(t * 2.6 - 3.5)
        local w7  = sin(t * 2.6 - 4.2)
        local w8  = sin(t * 2.6 - 4.9)

        local waistP, torsoP = 2 + sin(t * 2.1) * 3, 2
        local armLP, armLY = 0, 6
        local armRP, armRY = 0, -8
        local staffP = 0
        local tHeadY, tHeadP = trackY, trackP
        local tJawUp, tJawLow = -12 + sin(t * 3.6) * 6, 14 + sin(t * 3.6) * 6
        local rootP = 0

        if state == OSTATE_SWORD_THROW then
            local k = sin(Clamp(elapsed / 0.96, 0, 1) * math.pi)
            torsoP = -10 * k
            armLP  = -52 * k
            armLY  = 24 * k
            armRP  = -34 * k
            staffP =  28 * k
            tJawUp = -26 * k
            tJawLow = 28 * k
        elseif state == OSTATE_TAIL_LUNGE then
            local k = sin(Clamp(elapsed / 0.90, 0, 1) * math.pi)
            torsoP  =  8 * k
            tHeadY  = trackY * 0.5 - 52 * k
            tHeadP  = trackP * 0.5 + 32 * k
            tJawUp  = -42 * k
            tJawLow =  46 * k
        elseif state == OSTATE_FIERCE_HUG then
            -- Telegraph arms wide open (0..0.65s), then lunge torso & arms forward (0.65..1.25s)!
            if elapsed < 0.65 then
                local k = Clamp(elapsed / 0.65, 0, 1)
                torsoP = -14 * k
                armLP  = -38 * k
                armLY  =  54 * k
                armRP  = -38 * k
                armRY  = -54 * k
            else
                local k = sin(Clamp((elapsed - 0.65) / 0.60, 0, 1) * math.pi)
                torsoP =  24 * k
                armLP  = -68 * k
                armLY  = -22 * k
                armRP  = -68 * k
                armRY  =  22 * k
            end
        elseif state == OSTATE_COIL_BIND then
            torsoP  = 12 + sin(t * 6.5) * 4
            armLP   = -52
            armLY   = -18
            armRP   = -52
            armRY   =  18
            tJawUp  = -18 - sin(t * 8) * 10
            tJawLow =  20 + sin(t * 8) * 10
        elseif state == OSTATE_RAGE_METEORS then
            torsoP  = -16 + sin(t * 5.0) * 3
            armLP   = -56
            armRP   = -38
            staffP  = -20
            tJawUp  = -34
            tJawLow =  38
        elseif state == OSTATE_CRYSTAL_VULN or state == OSTATE_CRYSTAL_FINAL then
            -- Exposed vulnerable crystal stance!
            torsoP  = -18 + sin(t * 4.5) * 4
            armLP   = -24
            armLY   =  34
            armRP   = -24
            armRY   = -34
            tJawUp  = -24
            tJawLow =  28
        elseif state == OSTATE_DEAD then
            local k = Clamp(elapsed / 1.2, 0, 1)
            rootP = 74 * k
            waistP = 18 * k
            tJawUp = -18 * k
            tJawLow = 28 * k
        end

        -- Central Purple Crystal pulses & spins dramatically when exposed!
        local cScale = exposed and (1.35 + sin(t * 14) * 0.16) or (0.95 + sin(t * 3.5) * 0.05)
        local cBob = sin(t * (exposed and 9.0 or 3.0)) * (exposed and 9 or 4)
        local cSpin = (t * (exposed and 180 or 45)) % 360

        local turns = {
            root         = { rootP, 0, 0 },
            coil_base    = { 0, w1 * 5, 0 },
            waist        = { waistP, -w1 * 4, 0 },
            torso        = { torsoP, flinch, w1 * 2.2 },
            head         = { -torsoP * 0.4, flinch * 0.7, 0 },
            arm_L        = { armLP, armLY, 0 },
            forearm_L    = { armLP * 0.4, 0, 0 },
            staff        = { staffP, 0, 0 },
            arm_R        = { armRP, armRY, -6 },
            forearm_R    = { armRP * 0.35, 0, 0 },
            crystal      = { 0, cSpin, 0, move = { exposed and 16 or 0, 0, cBob }, scale = { cScale, cScale, cScale } },
            tail1        = { 0, w1 * 6, 0 },
            tail2        = { 0, w2 * 8, 0 },
            tail3        = { 0, w3 * 9, 0 },
            tail4        = { 0, w4 * 10, 0 },
            tail5        = { 0, w5 * 10, 0 },
            tail6        = { 0, w6 * 10, 0 },
            tail7        = { 0, w7 * 9, 0 },
            tail8        = { tHeadP * 0.25, w8 * 8 + tHeadY * 0.25, 0 },
            tail9        = { tHeadP * 0.35, tHeadY * 0.35, 0 },
            tail10       = { tHeadP * 0.40, tHeadY * 0.40, 0 },
            tail_head    = { tHeadP * 0.35, tHeadY * 0.35, 0 },
            tail_jaw_up  = { tJawUp, 0, 0 },
            tail_jaw_low = { tJawLow, 0, 0 },
        }
        self._echidnaWorld = TBMG_ECHIDNA.SolveBones(TBMG_OUROBOROS_BONES, turns)
    end

    self:DrawModel()

    if state ~= OSTATE_DEAD then
        -- 1. Glowing purple orb sprite on her colossal Magic Serpent Staff!
        local orbPos = self:GetPos() + self:GetForward() * 44 + self:GetRight() * -28 + Vector(0, 0, 196)
        local pulse = 68 + sin(t * 6.5) * 14
        render.SetMaterial(GlowMat)
        render.DrawSprite(orbPos, pulse, pulse, Color(185, 65, 255, 195))

        -- 2. Glowing Violet Arcane Sword Energy Blade during Arcane Sword Throw!
        if state == OSTATE_SWORD_THROW then
            local hilt = self:GetPos() + self:GetForward() * 38 + self:GetRight() * -32 + Vector(0, 0, 165)
            local swing = sin(Clamp(elapsed / 0.96, 0, 1) * math.pi)
            local tip = hilt + self:GetForward() * (115 * swing + 35) + Vector(0, 0, 80 - swing * 110)
            render.SetMaterial(BeamMat)
            render.DrawBeam(hilt, tip, 24, 0, 1, Color(235, 120, 255, 255))
            render.DrawBeam(hilt, tip, 10, 0, 1, Color(255, 240, 255, 255))
        end

        -- 3. Central Purple Crystal aura (pulses brilliantly white-magenta when EXPOSED!)
        local crysPos = self:GetPos() + self:GetForward() * (self:GetCrystalExposed() and 64 or 48) + Vector(0, 0, 78)
        if self:GetCrystalExposed() then
            local cp = 135 + sin(t * 14) * 28
            render.SetMaterial(GlowMat)
            render.DrawSprite(crysPos, cp, cp, Color(235, 95, 255, 240))
            render.DrawSprite(crysPos, cp * 0.52, cp * 0.52, Color(255, 240, 255, 255))
            render.SetMaterial(RingMat)
            render.DrawQuadEasy(crysPos, self:GetForward(), 105 + sin(t * 12) * 14, 105 + sin(t * 12) * 14, Color(255, 160, 255, 220), t * 140)
        else
            render.SetMaterial(GlowMat)
            render.DrawSprite(crysPos, 66, 66, Color(165, 55, 245, 145))
        end

        -- 4. Pink-violet Fierce Embrace crouch-to-dodge warning zone!
        if state == OSTATE_FIERCE_HUG and elapsed < 0.72 then
            local hugPos = self:GetPos() + self:GetForward() * 145 + Vector(0, 0, 6)
            render.SetMaterial(RingMat)
            render.DrawQuadEasy(hugPos, Vector(0, 0, 1), 245, 245, Color(255, 85, 190, 225), t * 160)
        end

        -- 5. Shimmering Violet Arcane Shield during Fury Phase Baptism of Meteorites!
        if self:GetShieldActive() then
            render.SetMaterial(ShieldMat)
            render.DrawSphere(self:GetPos() + Vector(0, 0, 132), 148 + sin(t * 9) * 6, 26, 20, Color(175, 65, 255, 95))
        end
    end
end
