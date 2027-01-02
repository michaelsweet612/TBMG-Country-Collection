include("shared.lua")

local MODEL = "models/tbmg/echidna/delta.mdl"
util.PrecacheModel(MODEL)

local sin = math.sin

function ENT:Initialize()
    self:SetRenderBounds(Vector(-28, -28, -6), Vector(28, 28, 42))
end

function ENT:Draw()
    local st = self:GetMobState()
    local t = CurTime()
    if TBMG_DELTA_BONES and TBMG_ECHIDNA then
        TBMG_ECHIDNA.BindBoneCallback(self, TBMG_DELTA_BONES)
        local dead = (st == 4)
        local hold = (st == 3)
        local pounce = (st == 1)
        local butt = (st == 2)
        local flinch = (t < self:GetFlinchEnd()) and sin(t * 50) * 14 or 0
        local squish = dead and 0.45 or (1.0 + sin(t * (hold and 9 or 5.2)) * (hold and 0.14 or 0.06))
        local turns = {
            body = {
                (pounce and -24 or (butt and 22 or (dead and 0 or sin(t * 5.2) * 5))) + flinch,
                0,
                0,
                scale = { 1.0 / squish, squish, squish },
            },
            head = {
                pounce and 22 or (butt and 18 or sin(t * 4.5 + 1.0) * 7),
                sin(t * 3.1) * 8,
                0,
            },
        }
        self._echidnaWorld = TBMG_ECHIDNA.SolveBones(TBMG_DELTA_BONES, turns)
    end
    self:DrawModel()
end
