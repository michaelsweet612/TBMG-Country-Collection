include("shared.lua")

local MODEL = "models/tbmg/echidna/salamander.mdl"
util.PrecacheModel(MODEL)

local sin = math.sin
local GlowMat = Material("sprites/light_glow02_add")

function ENT:Initialize()
    self:SetRenderBounds(Vector(-120, -64, -12), Vector(88, 64, 84))
end

function ENT:Draw()
    local st = self:GetMobState()
    local t = CurTime()
    local el = t - self:GetStateStart()

    if TBMG_SALAMANDER_BONES and TBMG_ECHIDNA then
        TBMG_ECHIDNA.BindBoneCallback(self, TBMG_SALAMANDER_BONES)
        local dead  = (st == 5)
        local slide = (st == 1)
        local whip  = (st == 2)
        local chomp = (st == 3)
        local hold  = (st == 4)
        local walk  = dead and 0 or sin(t * 6.8)
        local flinch = (t < self:GetFlinchEnd()) and sin(t * 48) * 11 or 0

        local jawOpen = 6 + sin(t * 3.0) * 4
        if chomp then
            jawOpen = (el < 0.36) and 48 or 12
        elseif hold then
            jawOpen = 24 + sin(t * 14.0) * 10
        elseif slide then
            jawOpen = 20
        elseif dead then
            jawOpen = 28
        end

        local whipYaw = whip and sin(el * 13.5) * 62 or sin(t * 3.8) * 14
        local turns = {
            body   = { (slide and 6 or 0) + flinch, whip and whipYaw * 0.25 or walk * 5, 0, move = { 0, 0, dead and -14 or (slide and -7 or 0) } },
            chest  = { slide and -6 or (chomp and -12 or 0), -walk * 6, 0 },
            head   = { slide and -10 or (chomp and -18 or sin(t * 2.5) * 4), 0, 0 },
            jaw    = { jawOpen, 0, 0 },
            gill_L = { 0, sin(t * 5.2) * 12, sin(t * 4.4) * 8 },
            gill_R = { 0, -sin(t * 5.2) * 12, -sin(t * 4.4) * 8 },
            tail1  = { 0, whipYaw * 0.65, 0 },
            tail2  = { 0, whipYaw * 0.85, 0 },
            tail3  = { 0, whipYaw * 1.05, 0 },
            leg_FL = { slide and -32 or walk * 24, 0, 0 },
            leg_FR = { slide and -32 or -walk * 24, 0, 0 },
            leg_BL = { slide and 34 or -walk * 24, 0, 0 },
            leg_BR = { slide and 34 or walk * 24, 0, 0 },
        }
        self._echidnaWorld = TBMG_ECHIDNA.SolveBones(TBMG_SALAMANDER_BONES, turns)
    end
    self:DrawModel()

    -- Telegraphed cerulean mucus gleam during Wide-Maw Chomp windup or Belly Slide!
    if st == 3 and el < 0.38 then
        local mawPos = self:GetPos() + self:GetForward() * 54 + Vector(0, 0, 34)
        local sz = 36 + sin(t * 30) * 8
        render.SetMaterial(GlowMat)
        render.DrawSprite(mawPos, sz, sz, Color(90, 215, 255, 230))
    end
end
