include("shared.lua")

local MODEL = "models/tbmg/echidna/dryad.mdl"
util.PrecacheModel(MODEL)

local sin, cos = math.sin, math.cos
local RingMat = Material("sprites/light_glow02_add")

function ENT:Initialize()
    self:SetRenderBounds(Vector(-260, -260, -12), Vector(260, 260, 110))
end

function ENT:Draw()
    local st = self:GetMobState()
    local t = CurTime()
    local el = t - self:GetStateStart()

    if TBMG_DRYAD_BONES and TBMG_ECHIDNA then
        TBMG_ECHIDNA.BindBoneCallback(self, TBMG_DRYAD_BONES)
        local dead   = (st == 4)
        local erupt  = (st == 1)
        local rain   = (st == 2)
        local engulf = (st == 3)
        local flinch = (t < self:GetFlinchEnd()) and sin(t * 48) * 10 or 0
        local waveS  = erupt and (1.15 + (el % 0.42) * 1.9) or (1.0 + sin(t * 3.8) * 0.08)

        local turns = {
            pillar    = { flinch * 0.5, sin(t * 2.2) * 6, 0, move = { 0, 0, dead and -24 or sin(t * 3.2) * 2.5 } },
            waist     = { engulf and 10 or sin(t * 2.8) * 4, 0, 0 },
            torso     = { erupt and -12 or (rain and -16 or 0), 0, 0 },
            head      = { sin(t * 2.4) * 5, 0, 0 },
            arm_L     = { erupt and -58 or (rain and -68 or (engulf and -34 or sin(t * 3.4) * 10)), 0, erupt and 22 or 0 },
            arm_R     = { erupt and -58 or (rain and -68 or (engulf and -34 or -sin(t * 3.4) * 10)), 0, erupt and -22 or 0 },
            hair_back = { 8 + sin(t * 4.2) * 7, 0, 0 },
            wave_ring = { 0, t * 48, 0, scale = { waveS, waveS, erupt and 1.35 or 1.0 } },
        }
        self._echidnaWorld = TBMG_ECHIDNA.SolveBones(TBMG_DRYAD_BONES, turns)
    end
    self:DrawModel()

    -- Draw expanding earthen mud shockwave ring sprites during 3-Ring Mud Eruption!
    if st == 1 then
        local pos = self:GetPos() + Vector(0, 0, 12)
        local rad = 60 + ((el % 0.42) / 0.42) * 195
        render.SetMaterial(RingMat)
        for i = 0, 11 do
            local a = (i / 12) * math.pi * 2 + t * 2.0
            local sp = pos + Vector(cos(a) * rad, sin(a) * rad, 0)
            render.DrawSprite(sp, 34, 34, Color(175, 118, 66, 200))
        end
    end
end
