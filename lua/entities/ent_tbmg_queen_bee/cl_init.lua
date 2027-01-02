include("shared.lua")

local MODEL = "models/tbmg/echidna/queen_bee.mdl"
util.PrecacheModel(MODEL)

local sin, Clamp = math.sin, math.Clamp

local QSTATE_HOVER      = 0
local QSTATE_SUMMON     = 1
local QSTATE_SWOOP_BITE = 2
local QSTATE_HONEY_GRAB = 3
local QSTATE_SLAM_UP    = 4
local QSTATE_SLAM_DOWN  = 5
local QSTATE_DEAD       = 6

local RingMat = Material("effects/select_ring")

function ENT:Initialize()
    self:SetRenderBounds(Vector(-96, -96, -24), Vector(96, 96, 148))
end

function ENT:Draw()
    local state = self:GetQueenState()
    local t = CurTime()
    local elapsed = t - self:GetStateStart()

    if TBMG_QUEEN_BEE_BONES and TBMG_ECHIDNA then
        TBMG_ECHIDNA.BindBoneCallback(self, TBMG_QUEEN_BEE_BONES)
        local dead = (state == QSTATE_DEAD)
        local flinch = (t < self:GetFlinchEnd()) and sin(t * 60) * 6 or 0
        local flapSpeed = (state == QSTATE_SLAM_UP or state == QSTATE_SWOOP_BITE) and 68 or 48
        local flap = dead and 0 or sin(t * flapSpeed) * 32
        local sway = sin(t * 2.8) * 5

        local torsoP = 4 + sin(t * 2.4) * 3
        local armP, armOut = 6, 8
        local abdP = 6 + sin(t * 3.1) * 5
        local rootP = 0

        if state == QSTATE_SUMMON then
            local k = sin(Clamp(elapsed / 1.1, 0, 1) * math.pi)
            torsoP = -12 * k
            armP   = -58 * k
            armOut =  24 * k
            abdP   = -10 * k
        elseif state == QSTATE_SWOOP_BITE then
            torsoP = 22
            armP   = -36
            armOut = 18
            abdP   = -14
        elseif state == QSTATE_HONEY_GRAB then
            torsoP = 12 + sin(t * 8) * 4
            armP   = -48
            armOut = -16
            abdP   = 12 + sin(t * 6) * 5
        elseif state == QSTATE_SLAM_UP then
            torsoP = -16
            armP   = -42
            abdP   = -18
        elseif state == QSTATE_SLAM_DOWN then
            torsoP = 26
            armP   = -24
            abdP   = 18
        elseif dead then
            local k = Clamp(elapsed / 0.85, 0, 1)
            rootP = 78 * k
            torsoP = 12 * k
            abdP = -20 * k
        end

        local turns = {
            root      = { rootP, 0, 0 },
            torso     = { torsoP, flinch, sway * 0.4 },
            head      = { -torsoP * 0.45, flinch * 0.6, 0 },
            antenna_L = { sin(t * 7.2) * 10, 0, sin(t * 5.0) * 6 },
            antenna_R = { sin(t * 7.2 + 1.2) * 10, 0, -sin(t * 5.0) * 6 },
            wing_L    = { 0, -16 - flap * 0.5,  10 + flap },
            wing_R    = { 0,  16 + flap * 0.5, -10 - flap },
            arm_L     = { armP,  armOut,  10 },
            forearm_L = { -16, 0, 0 },
            arm_R     = { armP, -armOut, -10 },
            forearm_R = { -16, 0, 0 },
            leg_L     = { sin(t * 2.4) * 5, 0, 0 },
            leg_R     = { sin(t * 2.4 + 0.7) * 5, 0, 0 },
            abd1      = { abdP * 0.4, sway * 0.6, 0 },
            abd2      = { abdP * 0.6, sway * 0.9, 0 },
            abd3      = { abdP * 0.5, sway * 0.8, 0 },
            abd4      = { abdP * 0.4, sway * 0.6, 0 },
        }
        self._echidnaWorld = TBMG_ECHIDNA.SolveBones(TBMG_QUEEN_BEE_BONES, turns)
    end

    self:DrawModel()

    -- Golden-amber Royal Slam telegraph ring on the ground!
    if state == QSTATE_SLAM_UP or state == QSTATE_SLAM_DOWN then
        local tgt = self:GetSlamTarget()
        if tgt and tgt:LengthSqr() > 1 then
            local pulse = 135 + sin(t * 16) * 20
            render.SetMaterial(RingMat)
            render.DrawQuadEasy(tgt + Vector(0, 0, 4), Vector(0, 0, 1), pulse * 2, pulse * 2, Color(255, 175, 40, 210), t * 90)
        end
    end
end
