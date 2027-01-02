include("shared.lua")

local MODEL = "models/tbmg/echidna/undine.mdl"
util.PrecacheModel(MODEL)

local sin = math.sin
local GlowMat = Material("sprites/light_glow02_add")

function ENT:Initialize()
    self:SetRenderBounds(Vector(-88, -88, -12), Vector(88, 88, 124))
end

function ENT:Draw()
    local st = self:GetMobState()
    local t = CurTime()

    if TBMG_UNDINE_BONES and TBMG_ECHIDNA then
        TBMG_ECHIDNA.BindBoneCallback(self, TBMG_UNDINE_BONES)
        local dead   = (st == 4)
        local rain   = (st == 1)
        local wave   = (st == 2)
        local engulf = (st == 3)
        local flinch = (t < self:GetFlinchEnd()) and sin(t * 48) * 10 or 0
        local waveS  = wave and (1.28 + sin(t * 14.0) * 0.18) or (1.0 + sin(t * 4.2) * 0.10)

        local turns = {
            pillar    = { flinch * 0.5, sin(t * 2.6) * 7, 0, move = { 0, 0, dead and -26 or sin(t * 3.8) * 3.2 } },
            waist     = { engulf and 12 or sin(t * 3.1) * 5, 0, 0 },
            torso     = { rain and -18 or (wave and 12 or 0), 0, 0 },
            head      = { sin(t * 2.8) * 5, 0, 0 },
            arm_L     = { rain and -74 or (wave and -48 or (engulf and -34 or sin(t * 3.8) * 12)), 0, wave and 24 or 0 },
            arm_R     = { rain and -74 or (wave and -48 or (engulf and -34 or -sin(t * 3.8) * 12)), 0, wave and -24 or 0 },
            hair_back = { 10 + sin(t * 4.8) * 9, 0, 0 },
            wave_ring = { 0, t * 62, 0, scale = { waveS, waveS, wave and 1.45 or 1.0 } },
        }
        self._echidnaWorld = TBMG_ECHIDNA.SolveBones(TBMG_UNDINE_BONES, turns)
    end
    self:DrawModel()

    -- Glowing luminous cyan-aqua casting aura during Water Rain or Ground Wave Barrage!
    if st == 1 or st == 2 then
        local auraPos = self:GetPos() + self:GetForward() * 14 + Vector(0, 0, 62)
        local sz = 44 + sin(t * 22) * 10
        render.SetMaterial(GlowMat)
        render.DrawSprite(auraPos, sz, sz, Color(72, 224, 255, 220))
        render.DrawSprite(auraPos, sz * 0.45, sz * 0.45, Color(220, 250, 255, 255))
    end
end
