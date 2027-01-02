include("shared.lua")

local MODEL = "models/tbmg/echidna/highland_worm.mdl"
util.PrecacheModel(MODEL)

local sin, Clamp = math.sin, math.Clamp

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

function ENT:Initialize()
    self:SetRenderBounds(Vector(-140, -140, -40), Vector(240, 140, 220))
end

function ENT:Draw()
    local state = self:GetWormState()
    if state == WSTATE_UNDERGROUND then return end

    if TBMG_HIGHLAND_WORM_BONES and TBMG_ECHIDNA then
        TBMG_ECHIDNA.BindBoneCallback(self, TBMG_HIGHLAND_WORM_BONES)
        local t = CurTime()
        local elapsed = t - self:GetStateStart()
        local flinch = (t < self:GetFlinchEnd()) and sin(t * 65) * 6 or 0
        local sway = sin(t * 1.9) * 5
        local breathe = sin(t * 2.6) * 3.5

        local rootZ = 0
        local pitch1, pitch2, pitch3, pitch4, pitchN = breathe * 0.4, breathe * 0.5, breathe * 0.6, breathe * 0.4, 0
        local jawUp, jawLow, tongueP = 0, 0, 0

        if state == WSTATE_WINDUP then
            local k = Clamp(elapsed / 0.55, 0, 1)
            pitch1 = -16 * k
            pitch2 = -18 * k
            pitch3 = -14 * k
            pitch4 = -8 * k
            jawUp  = -32 * k
            jawLow =  36 * k
            tongueP = 12 * k
        elseif state == WSTATE_LUNGE then
            local reach = self:GetLungeReach()
            local strike = Clamp(elapsed / 0.22, 0, 1)
            local back = Clamp((elapsed - 0.36) / 0.39, 0, 1)
            local k = strike * (1 - back)
            pitch1 =  24 * k * (0.7 + 0.3 * reach)
            pitch2 =  26 * k * (0.7 + 0.3 * reach)
            pitch3 =  18 * k
            pitch4 = -14 * k
            pitchN = -18 * k
            -- Jaw snaps shut at peak lunge!
            local snap = Clamp((elapsed - 0.20) / 0.14, 0, 1)
            jawUp  = -36 * (1 - snap * 0.85) * k
            jawLow =  42 * (1 - snap * 0.85) * k
        elseif state == WSTATE_SPIT then
            local k = sin(Clamp(elapsed / 0.95, 0, 1) * math.pi)
            pitch2 = -14 * k
            pitch3 = -12 * k
            jawUp  = -28 * k
            jawLow =  32 * k
            tongueP = 18 * k
        elseif state == WSTATE_HOLDING then
            local chew = sin(t * 7.5) * 0.5 + 0.5
            pitch1 = 10 + sin(t * 3.2) * 4
            pitch2 = 12
            jawUp  = -6 - chew * 14
            jawLow =  8 + chew * 16
        elseif state == WSTATE_BURROW_DOWN then
            local k = Clamp(elapsed / 0.85, 0, 1)
            rootZ = -185 * (k * k)
            pitch1 = 22 * k
            pitch2 = 25 * k
            jawUp  = -12 * k
            jawLow =  14 * k
        elseif state == WSTATE_SEISMIC_ERUPT then
            local k = Clamp(elapsed / 0.32, 0, 1)
            local ease = 1 - (1 - k) * (1 - k)
            rootZ = -175 * (1 - ease)
            local roar = sin(Clamp(elapsed / 0.95, 0, 1) * math.pi)
            pitch1 = -12 * roar
            pitch2 = -10 * roar
            jawUp  = -38 * roar
            jawLow =  44 * roar
            tongueP = 16 * roar
        elseif state == WSTATE_DEAD then
            local k = Clamp(elapsed / 1.1, 0, 1)
            local ease = 1 - (1 - k) * (1 - k)
            rootZ = -18 * ease
            pitch1 = 36 * ease
            pitch2 = 34 * ease
            pitch3 = 22 * ease
            jawUp  = -12 * ease
            jawLow =  28 * ease
        end

        local turns = {
            root    = { 0, 0, 0, move = { 0, 0, rootZ } },
            seg1    = { pitch1, sway * 0.5 + flinch, 0 },
            seg2    = { pitch2, sway * 0.7, 0 },
            seg3    = { pitch3, -sway * 0.5, 0 },
            seg4    = { pitch4, -sway * 0.4, 0 },
            neck    = { pitchN, flinch * 0.6, 0 },
            head    = { 0, 0, flinch },
            jaw_up  = { jawUp, 0, 0 },
            jaw_low = { jawLow, 0, 0 },
            tongue  = { tongueP, 0, 0 },
        }
        self._echidnaWorld = TBMG_ECHIDNA.SolveBones(TBMG_HIGHLAND_WORM_BONES, turns)
    end

    self:DrawModel()
end
