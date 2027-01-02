include("shared.lua")

local MODEL = "models/tbmg/echidna/lamia.mdl"
util.PrecacheModel(MODEL)

local sin = math.sin

function ENT:Initialize()
    self:SetRenderBounds(Vector(-275, -110, -12), Vector(78, 110, 112))
end

function ENT:Draw()
    local st = self:GetMobState()
    local t = CurTime()
    local el = t - self:GetStateStart()

    if TBMG_LAMIA_BONES and TBMG_ECHIDNA then
        TBMG_ECHIDNA.BindBoneCallback(self, TBMG_LAMIA_BONES)
        local dead = (st == 4)
        local charge = (st == 1)
        local whip = (st == 2)
        local coil = (st == 3)
        local slith = dead and 0 or 1
        local spd = charge and 9.5 or 5.2
        local whipY = whip and sin(math.Clamp(el / 0.65, 0, 1) * math.pi * 2) * 58 or 0
        local flinch = (t < self:GetFlinchEnd()) and sin(t * 50) * 12 or 0

        local turns = {
            coil_base = { dead and 72 or 0, slith * sin(t * spd) * 10, 0 },
            waist     = { (charge and 20 or (coil and 10 or 0)) + flinch, sin(t * 3.0) * 6, 0 },
            torso     = { charge and 12 or (sin(t * 2.8) * 4), 0, 0 },
            head      = { charge and -16 or (sin(t * 2.4) * 5), 0, 0 },
            arm_L     = { coil and -46 or (charge and -26 or (sin(t * 3.2) * 8)), coil and -26 or 0, 0 },
            arm_R     = { coil and -46 or (charge and -26 or (-sin(t * 3.2) * 8)), coil and 26 or 0, 0 },
            tail1     = { 0, slith * sin(t * spd - 0.8) * 18 + whipY * 0.4, 0 },
            tail2     = { 0, slith * sin(t * spd - 1.6) * 24 + whipY * 0.7, 0 },
            tail3     = { 0, slith * sin(t * spd - 2.4) * 28 + whipY, 0 },
            tail4     = { 0, slith * sin(t * spd - 3.2) * 32 + whipY * 0.9, 0 },
            tail5     = { 0, slith * sin(t * spd - 4.0) * 34 + whipY * 0.7, 0 },
        }
        self._echidnaWorld = TBMG_ECHIDNA.SolveBones(TBMG_LAMIA_BONES, turns)
    end
    self:DrawModel()
end
