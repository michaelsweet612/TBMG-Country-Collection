include("shared.lua")

local MODEL = "models/tbmg/housewife/hungry_housewife.mdl"
util.PrecacheModel(MODEL)

local sin, cos, clamp = math.sin, math.cos, math.Clamp
local ST_STALK, ST_SWEEP_GRAB, ST_FIST_SLAM, ST_HAND_HOLD, ST_MOUTH_HOLD, ST_SWALLOW, ST_DEAD = 0, 1, 2, 3, 4, 5, 6

function ENT:Initialize()
    self:SetRenderBounds(Vector(-110, -110, -16), Vector(140, 110, 295))
end

function ENT:Draw()
    local st      = self:GetMobState()
    local t       = CurTime()
    local el      = t - self:GetStateStart()
    local walking = self:GetIsWalking()

    if TBMG_HUNGRY_HOUSEWIFE_BONES and TBMG_ECHIDNA then
        TBMG_ECHIDNA.BindBoneCallback(self, TBMG_HUNGRY_HOUSEWIFE_BONES)

        local flinch = (t < self:GetFlinchEnd()) and sin(t * 48) * 10 or 0
        local breath = sin(t * 2.1) * 2.2
        local stride = (walking and st == ST_STALK) and (t * 5.05) or 0
        local wAmp   = (walking and st == ST_STALK) and 1.0 or 0.0

        -- Graceful towering 1950s stride on sculpted legs & red heels!
        local legL   = sin(stride) * 24 * wAmp
        local legR   = -legL
        local kneeL  = math.max(0, -cos(stride)) * 32 * wAmp
        local kneeR  = math.max(0,  cos(stride)) * 32 * wAmp
        local hipBob = math.abs(sin(stride)) * 4.5 * wAmp

        local turns = {
            root      = { 0, 0, 0, move = { 0, 0, hipBob } },
            pelvis    = { 0, sin(stride) * 5 * wAmp, sin(stride) * 4 * wAmp },
            waist     = { breath * 0.6 + flinch, -sin(stride) * 6 * wAmp, 0 },
            chest     = { breath, 0, 0 },
            neck      = { 4 + sin(t * 1.7) * 2, 0, 0 },
            head      = { 8 + sin(t * 1.9) * 3, sin(t * 1.2) * 5, 0 },
            jaw       = { 2 + math.max(0, sin(t * 1.4)) * 4, 0, 0 },
            ear_L     = { 0, 0, sin(t * 3.1) * 4 },
            ear_R     = { 0, 0, -sin(t * 3.1 + 0.6) * 4 },
            hair_back = { 5 + math.abs(hipBob) * 1.2, sin(t * 2.6) * 4, 0 },
            arm_L     = { -10 + legR * 0.45, 6, 8 },
            forearm_L = { -16, 0, 0 },
            hand_L    = { 0, 0, 0 },
            arm_R     = { -10 + legL * 0.45, -6, -8 },
            forearm_R = { -16, 0, 0 },
            hand_R    = { 0, 0, 0 },
            thigh_L   = { -legL, 0, 0 },
            shin_L    = { kneeL, 0, 0 },
            foot_L    = { -kneeL * 0.35 + legL * 0.35, 0, 0 },
            thigh_R   = { -legR, 0, 0 },
            shin_R    = { kneeR, 0, 0 },
            foot_R    = { -kneeR * 0.35 + legR * 0.35, 0, 0 },
        }

        if st == ST_SWEEP_GRAB then
            local p = clamp(el / 1.05, 0, 1)
            local reach = sin(p * math.pi)
            local sweep = (p < 0.42) and (-28 * (p / 0.42)) or (42 * ((p - 0.42) / 0.58) - 28)
            turns.waist     = { 28 * reach + flinch, sweep * 0.4, 0 }
            turns.head      = { 22 * reach, 0, 0 }
            turns.jaw       = { 26 * reach, 0, 0 }
            turns.arm_R     = { -66 * reach, sweep, -16 * reach }
            turns.forearm_R = { -26 * reach, 0, 0 }
            turns.hand_R    = { 18 * reach, -22 * reach, 0 }
            turns.arm_L     = { 14 * reach, -12 * reach, 12 * reach }
        elseif st == ST_FIST_SLAM then
            local p = clamp(el / 1.25, 0, 1)
            local windup = clamp(p / 0.42, 0, 1)
            local slam   = clamp((p - 0.42) / 0.16, 0, 1)
            local recov  = clamp((p - 0.72) / 0.28, 0, 1)
            local liftA  = (1 - slam) * windup
            local downA  = slam * (1 - recov)
            turns.waist     = { -14 * liftA + 34 * downA + flinch, -16 * liftA + 18 * downA, 0 }
            turns.head      = { -12 * liftA + 20 * downA, 0, 0 }
            turns.jaw       = { 18 * liftA + 30 * downA, 0, 0 }
            turns.arm_L     = { -135 * liftA - 42 * downA, 18 * liftA - 12 * downA, 18 * liftA }
            turns.forearm_L = { -35 * liftA - 12 * downA, 0, 0 }
            turns.hand_L    = { 25 * downA, 0, 0 }
            turns.arm_R     = { 18 * downA, -12, -14 }
        elseif st == ST_HAND_HOLD then
            -- Smoothly lifts captured victim in her giant right hand up to her wide-open mouth!
            local lift = clamp(el / 4.0, 0, 1)
            turns.waist     = { -6 * lift + flinch, -8 + 8 * lift, 0 }
            turns.head      = { 14 - 18 * lift, -10 * (1 - lift), 0 }
            turns.jaw       = { 14 + 30 * lift, 0, 0 }
            turns.arm_R     = { -48 - 44 * lift, 22 - 10 * lift, -14 + 26 * lift }
            turns.forearm_R = { -35 - 52 * lift, 12 * lift, 0 }
            turns.hand_R    = { 12 + 18 * lift, -18, 0 }
            turns.arm_L     = { -14, 16, 12 }
            turns.forearm_L = { -38, 0, 0 }
        elseif st == ST_MOUTH_HOLD then
            -- Head tilted back slightly, jaw wide open & rhythmically chewing!
            local chew = sin(t * 7.5) * 14
            turns.waist     = { -10 + flinch, 0, 0 }
            turns.head      = { -14 + sin(t * 3.5) * 3, 0, 0 }
            turns.jaw       = { 34 + chew, 0, 0 }
            turns.arm_R     = { -78, 14, 14 }
            turns.forearm_R = { -72, 16, 0 }
            turns.arm_L     = { -62, -12, -10 }
            turns.forearm_L = { -66, -14, 0 }
        elseif st == ST_SWALLOW then
            local p = clamp(el / 1.55, 0, 1)
            local gulp = sin(p * math.pi)
            turns.head      = { -20 * gulp, 0, 0 }
            turns.jaw       = { 8 * (1 - p), 0, 0 }
            turns.chest     = { 6 * gulp, 0, 0 }
            turns.arm_R     = { -30 * gulp, 18 * gulp, 0 }
            turns.forearm_R = { -55 * gulp, 0, 0 }
        elseif st == ST_DEAD then
            local fall = clamp(el / 1.05, 0, 1)
            local f2 = fall * fall
            turns.root      = { -84 * f2, 0, 14 * f2, move = { -38 * f2, 0, -24 * f2 } }
            turns.head      = { -18 * f2, 16 * f2, 0 }
            turns.jaw       = { 24 * f2, 0, 0 }
            turns.arm_L     = { -24 * f2, 32 * f2, 36 * f2 }
            turns.arm_R     = { -24 * f2, -32 * f2, -36 * f2 }
            turns.thigh_L   = { 12 * f2, 0, 10 * f2 }
            turns.thigh_R   = { 8 * f2, 0, -10 * f2 }
        end

        self._echidnaWorld = TBMG_ECHIDNA.SolveBones(TBMG_HUNGRY_HOUSEWIFE_BONES, turns)
    end
    self:DrawModel()
end
