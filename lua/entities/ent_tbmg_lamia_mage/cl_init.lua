include("shared.lua")

local MODEL = "models/tbmg/echidna/lamia_mage.mdl"
util.PrecacheModel(MODEL)

local sin = math.sin
local GlowMat = Material("sprites/light_glow02_add")

function ENT:Initialize()
    self:SetRenderBounds(Vector(-310, -120, -12), Vector(86, 120, 132))
end

function ENT:Draw()
    local st = self:GetMobState()
    local t = CurTime()
    local el = t - self:GetStateStart()

    if TBMG_LAMIA_MAGE_BONES and TBMG_ECHIDNA then
        TBMG_ECHIDNA.BindBoneCallback(self, TBMG_LAMIA_MAGE_BONES)
        local dead = (st == 5)
        local cast = (st == 1 or st == 2)
        local whip = (st == 3)
        local coil = (st == 4)
        local slith = dead and 0 or 1
        local whipY = whip and sin(math.Clamp(el / 0.65, 0, 1) * math.pi * 2) * 56 or 0
        local flinch = (t < self:GetFlinchEnd()) and sin(t * 50) * 12 or 0

        local turns = {
            coil_base = { dead and 72 or 0, slith * sin(t * 4.8) * 10, 0 },
            waist     = { (cast and -8 or (coil and 10 or 0)) + flinch, sin(t * 2.8) * 6, 0 },
            torso     = { cast and -6 or sin(t * 2.4) * 4, 0, 0 },
            head      = { sin(t * 2.2) * 5, 0, 0 },
            arm_L     = { cast and -32 or (coil and -42 or sin(t * 2.6) * 8), 0, 0 },
            arm_R     = { coil and -42 or (cast and -18 or -sin(t * 2.6) * 8), 0, 0 },
            staff     = { cast and 24 or sin(t * 3.0) * 6, 0, 0 },
            tail1     = { 0, slith * sin(t * 4.8 - 0.8) * 18 + whipY * 0.4, 0 },
            tail2     = { 0, slith * sin(t * 4.8 - 1.6) * 24 + whipY * 0.7, 0 },
            tail3     = { 0, slith * sin(t * 4.8 - 2.4) * 28 + whipY, 0 },
            tail4     = { 0, slith * sin(t * 4.8 - 3.2) * 32 + whipY * 0.9, 0 },
            tail5     = { 0, slith * sin(t * 4.8 - 4.0) * 34 + whipY * 0.7, 0 },
        }
        self._echidnaWorld = TBMG_ECHIDNA.SolveBones(TBMG_LAMIA_MAGE_BONES, turns)
    end
    self:DrawModel()

    -- Glowing arcane staff orb aura (intensifies dramatically when casting!)
    if st ~= 5 then
        local orbPos = self:GetPos() + self:GetForward() * 20 + self:GetRight() * -13 + Vector(0, 0, 99)
        local sz = (st == 1 or st == 2) and (48 + sin(t * 24) * 10) or (24 + sin(t * 5) * 4)
        local col = (st == 2) and Color(255, 86, 232, 235) or Color(152, 136, 255, 220)
        render.SetMaterial(GlowMat)
        render.DrawSprite(orbPos, sz, sz, col)
    end
end
