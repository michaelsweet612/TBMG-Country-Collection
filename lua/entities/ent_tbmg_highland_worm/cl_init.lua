include("shared.lua")

local MODEL = "models/tbmg/echidna/highland_worm.mdl"
util.PrecacheModel(MODEL)

local sin, cos, Clamp = math.sin, math.cos, math.Clamp

local WSTATE_IDLE          = 0
local WSTATE_WINDUP        = 1
local WSTATE_LUNGE         = 2
local WSTATE_SPIT          = 3
local WSTATE_HOLDING       = 4
local WSTATE_BURROW_DOWN   = 5
local WSTATE_UNDERGROUND   = 6
local WSTATE_SEISMIC_ERUPT = 7
local WSTATE_RECOVER       = 8
local WSTATE_DEAD          = 9
local WSTATE_LEAP_PREP     = 10
local WSTATE_LEAP          = 11

local RingMat = Material("effects/select_ring")

function ENT:Initialize()
    -- Generous render bounds covering the full ~952u colossal body & leaping arcs!
    self:SetRenderBounds(Vector(-720, -260, -340), Vector(360, 260, 440))
end

function ENT:Draw()
    local state = self:GetWormState()
    if state == WSTATE_UNDERGROUND then return end

    local t = CurTime()
    local elapsed = t - self:GetStateStart()

    if TBMG_HIGHLAND_WORM_BONES and TBMG_ECHIDNA then
        TBMG_ECHIDNA.BindBoneCallback(self, TBMG_HIGHLAND_WORM_BONES)
        local flinch = (t < self:GetFlinchEnd()) and sin(t * 65) * 6 or 0
        local sway = sin(t * 1.8) * 5
        local breathe = sin(t * 2.5) * 3.5

        -- Living colossal tail undulation (rear tip gently dips into earth when grounded!)
        local tWave1 = sin(t * 2.0) * 6
        local tWave2 = sin(t * 2.0 - 0.9) * 8
        local tWave3 = sin(t * 2.0 - 1.8) * 9
        local tWave4 = sin(t * 2.0 - 2.7) * 8
        local tWave5 = sin(t * 2.0 - 3.6) * 6
        local tailDip1, tailDip2, tailDip3, tailDip4, tailDip5, tailDip6 = 0, 2, 0, -2, -8, -14

        local rootZ = 0
        local rootPitch = 0
        local pitch1, pitch2, pitch3, pitch4, pitchN = breathe * 0.4, breathe * 0.5, breathe * 0.6, breathe * 0.4, 0
        local jawUp, jawLow, tongueP = 0, 0, 0

        if state == WSTATE_WINDUP then
            local reach = self:GetLungeReach()
            local k = Clamp(elapsed / 0.58, 0, 1)
            pitch1 = (-16 - 6 * reach) * k
            pitch2 = (-18 - 6 * reach) * k
            pitch3 = -14 * k
            pitch4 = -8 * k
            jawUp  = -34 * k
            jawLow =  38 * k
            tongueP = 14 * k
            -- Rear tail braces firmly against the ground!
            tailDip2 = 8 * k
        elseif state == WSTATE_LUNGE then
            local reach = self:GetLungeReach()
            local strike = Clamp(elapsed / 0.22, 0, 1)
            local back = Clamp((elapsed - 0.38) / 0.40, 0, 1)
            local k = strike * (1 - back)
            pitch1 = (24 + 12 * reach) * k
            pitch2 = (26 + 10 * reach) * k
            pitch3 =  18 * k
            pitch4 = -14 * k
            pitchN = -18 * k
            local snap = Clamp((elapsed - 0.20) / 0.14, 0, 1)
            jawUp  = -38 * (1 - snap * 0.85) * k
            jawLow =  44 * (1 - snap * 0.85) * k
        elseif state == WSTATE_SPIT then
            local k = sin(Clamp(elapsed / 0.95, 0, 1) * math.pi)
            pitch2 = -14 * k
            pitch3 = -12 * k
            jawUp  = -30 * k
            jawLow =  34 * k
            tongueP = 20 * k
        elseif state == WSTATE_HOLDING then
            local chew = sin(t * 7.5) * 0.5 + 0.5
            pitch1 = 10 + sin(t * 3.2) * 4
            pitch2 = 12
            jawUp  = -6 - chew * 14
            jawLow =  8 + chew * 16
        elseif state == WSTATE_LEAP_PREP then
            local k = Clamp(elapsed / 0.58, 0, 1)
            rootZ = -24 * k
            pitch1 = -18 * k
            pitch2 = -16 * k
            pitch3 = -10 * k
            jawUp  = -24 * k
            jawLow =  28 * k
            -- Entire long tail coils tight ready to spring!
            tailDip1 = -14 * k
            tailDip2 =  22 * k
            tailDip3 = -16 * k
            tailDip4 =  14 * k
            tailDip5 =  -6 * k
            tailDip6 =   0
        elseif state == WSTATE_LEAP then
            -- Full ~952u super-long worm unfurls into a dramatic flying sky-arc!
            local frac = Clamp(elapsed / 1.25, 0, 1)
            local arcSlope = cos(frac * math.pi) -- +1 rising, 0 apex, -1 diving!
            rootPitch = -arcSlope * 32
            pitch1 =  18 - arcSlope * 10
            pitch2 =  20 - arcSlope * 8
            pitch3 =  16
            pitch4 =  10
            pitchN =  -8
            jawUp  = -28 * sin(frac * math.pi)
            jawLow =  32 * sin(frac * math.pi)
            -- Tail streams & arcs cleanly behind the leaping worm in mid-air!
            local airWave = sin(frac * math.pi * 2.5)
            tailDip1 =  arcSlope * 14 + airWave * 8
            tailDip2 =  arcSlope * 12 - airWave * 10
            tailDip3 =  arcSlope * 10 + airWave * 10
            tailDip4 =  arcSlope * 8  - airWave * 8
            tailDip5 =  arcSlope * 6  + airWave * 6
            tailDip6 =  arcSlope * 4
        elseif state == WSTATE_BURROW_DOWN then
            local k = Clamp(elapsed / 0.88, 0, 1)
            rootZ = -350 * (k * k)
            pitch1 = 24 * k
            pitch2 = 26 * k
            jawUp  = -12 * k
            jawLow =  14 * k
            tailDip1 = -18 * k
            tailDip2 = -16 * k
            tailDip3 = -14 * k
        elseif state == WSTATE_SEISMIC_ERUPT then
            local k = Clamp(elapsed / 0.32, 0, 1)
            local ease = 1 - (1 - k) * (1 - k)
            rootZ = -340 * (1 - ease)
            local roar = sin(Clamp(elapsed / 0.95, 0, 1) * math.pi)
            pitch1 = -14 * roar
            pitch2 = -12 * roar
            jawUp  = -40 * roar
            jawLow =  46 * roar
            tongueP = 18 * roar
        elseif state == WSTATE_DEAD then
            local k = Clamp(elapsed / 1.2, 0, 1)
            local ease = 1 - (1 - k) * (1 - k)
            rootZ = -28 * ease
            pitch1 = 36 * ease
            pitch2 = 34 * ease
            pitch3 = 22 * ease
            jawUp  = -12 * ease
            jawLow =  28 * ease
        end

        local turns = {
            root    = { rootPitch, 0, 0, move = { 0, 0, rootZ } },
            seg1    = { pitch1, sway * 0.5 + flinch, 0 },
            seg2    = { pitch2, sway * 0.7, 0 },
            seg3    = { pitch3, -sway * 0.5, 0 },
            seg4    = { pitch4, -sway * 0.4, 0 },
            neck    = { pitchN, flinch * 0.6, 0 },
            head    = { 0, 0, flinch },
            jaw_up  = { jawUp, 0, 0 },
            jaw_low = { jawLow, 0, 0 },
            tongue  = { tongueP, 0, 0 },
            tail1   = { tailDip1, tWave1, 0 },
            tail2   = { tailDip2, tWave2, 0 },
            tail3   = { tailDip3, tWave3, 0 },
            tail4   = { tailDip4, tWave4, 0 },
            tail5   = { tailDip5, tWave5, 0 },
            tail6   = { tailDip6, -tWave4 * 0.6, 0 },
        }
        self._echidnaWorld = TBMG_ECHIDNA.SolveBones(TBMG_HIGHLAND_WORM_BONES, turns)
    end

    self:DrawModel()

    -- Show green-gold landing shockwave telegraph ring during Phase 2 Colossal Leap Attack!
    if state == WSTATE_LEAP_PREP or state == WSTATE_LEAP then
        local landPos = self:GetLeapEnd()
        if landPos and landPos:LengthSqr() > 1 then
            local pulse = 185 + sin(t * 16) * 22
            render.SetMaterial(RingMat)
            render.DrawQuadEasy(landPos + Vector(0, 0, 5), Vector(0, 0, 1), pulse * 2, pulse * 2, Color(120, 245, 95, 220), t * 95)
        end
    end
end
