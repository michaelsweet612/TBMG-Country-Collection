include("shared.lua")

local MODEL = "models/tbmg/echidna/lambda.mdl"
util.PrecacheModel(MODEL)

local sin = math.sin

function ENT:Initialize()
    self:SetRenderBounds(Vector(-28, -28, -6), Vector(32, 28, 48))
end

function ENT:Draw()
    local st = self:GetMobState()
    local t = CurTime()
    local el = t - self:GetStateStart()
    if TBMG_LAMBDA_BONES and TBMG_ECHIDNA then
        TBMG_ECHIDNA.BindBoneCallback(self, TBMG_LAMBDA_BONES)
        local dead = (st == 3)
        local spit = (st == 1)
        local hold = (st == 2)
        local walk = sin(t * 7.5)
        local neckP = spit and (el < 0.34 and -28 or 24) or (dead and 65 or (sin(t * 3.8) * 6))
        local spoutP = spit and (el < 0.34 and -18 or 28) or (sin(t * 4.5) * 8)
        local flinch = (t < self:GetFlinchEnd()) and sin(t * 50) * 14 or 0
        local turns = {
            body   = { (hold and sin(t * 9) * 8 or 0) + flinch, 0, walk * 5, scale = dead and { 1.3, 1.3, 0.45 } or nil },
            neck   = { neckP, 0, 0 },
            spout  = { spoutP, 0, 0 },
            foot_L = { walk * 24, 0, 0 },
            foot_R = { -walk * 24, 0, 0 },
        }
        self._echidnaWorld = TBMG_ECHIDNA.SolveBones(TBMG_LAMBDA_BONES, turns)
    end
    self:DrawModel()
end
