include("shared.lua")

local MODEL = "models/tbmg/echidna/arachne.mdl"
util.PrecacheModel(MODEL)

local sin = math.sin
local GlowMat = Material("sprites/light_glow02_add")

function ENT:Initialize()
    self:SetRenderBounds(Vector(-72, -56, -10), Vector(64, 56, 98))
end

function ENT:Draw()
    local st = self:GetMobState()
    local t = CurTime()

    if TBMG_ARACHNE_BONES and TBMG_ECHIDNA then
        TBMG_ECHIDNA.BindBoneCallback(self, TBMG_ARACHNE_BONES)
        local dead = (st == 4)
        local web  = (st == 1)
        local slash = (st == 2)
        local coc = (st == 3)
        local g = dead and 0 or sin(t * 11.5)
        local flinch = (t < self:GetFlinchEnd()) and sin(t * 50) * 12 or 0

        local turns = {
            thorax  = { (web and -12 or (dead and 0 or sin(t * 5.5) * 3)) + flinch, 0, 0, move = { 0, 0, dead and -16 or 0 } },
            abdomen = { web and 14 or sin(t * 4.5) * 5, 0, 0 },
            torso   = { web and 12 or (slash and 18 or (coc and 14 or 0)), 0, 0 },
            head    = { sin(t * 3.0) * 5, 0, 0 },
            arm_L   = { web and -36 or (coc and -44 or sin(t * 4.0) * 8), 0, 0 },
            arm_R   = { web and -36 or (coc and -44 or -sin(t * 4.0) * 8), 0, 0 },
            -- Authentic alternating tripod spider gait across all 6 legs!
            leg_FL  = { (slash and -32 or g * 18),  g * 14, 0 },
            leg_FR  = { (slash and -32 or -g * 18), g * 14, 0 },
            leg_ML  = { -g * 16, -g * 12, 0 },
            leg_MR  = {  g * 16, -g * 12, 0 },
            leg_BL  = {  g * 16,  g * 12, 0 },
            leg_BR  = { -g * 16,  g * 12, 0 },
        }
        self._echidnaWorld = TBMG_ECHIDNA.SolveBones(TBMG_ARACHNE_BONES, turns)
    end
    self:DrawModel()

    -- Clear glowing pink-white silk windup charge telegraph right before Web Shot!
    if st == 1 then
        local chargePos = self:GetPos() + self:GetForward() * 28 + Vector(0, 0, 52)
        local sz = 36 + sin(t * 28) * 9
        render.SetMaterial(GlowMat)
        render.DrawSprite(chargePos, sz, sz, Color(255, 118, 194, 240))
        render.DrawSprite(chargePos, sz * 0.45, sz * 0.45, Color(255, 245, 252, 255))
    end
end
