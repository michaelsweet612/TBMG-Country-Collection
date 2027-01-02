include("shared.lua")

local MODEL = "models/tbmg/echidna/honey_worm.mdl"
util.PrecacheModel(MODEL)

local sin = math.sin

function ENT:Initialize()
    self:SetRenderBounds(Vector(-48, -32, -8), Vector(52, 32, 48))
end

function ENT:Draw()
    local st = self:GetMobState()
    local t = CurTime()
    if TBMG_HONEY_WORM_BONES and TBMG_ECHIDNA then
        TBMG_ECHIDNA.BindBoneCallback(self, TBMG_HONEY_WORM_BONES)
        local dead = (st == 4)
        local lunge = (st == 1)
        local stag = (st == 2)
        local hold = (st == 3)
        local spd = lunge and 18 or (hold and 10 or 11)
        local wave = dead and 0 or sin(t * spd)
        local flinch = (t < self:GetFlinchEnd() or stag) and sin(t * 48) * 16 or 0
        local turns = {
            rear  = { wave * 12, 0, 0 },
            mid   = { (lunge and -18 or (-wave * 18)) + flinch, 0, 0, move = { 0, 0, dead and -6 or (math.abs(wave) * 4.5) } },
            front = { lunge and 24 or (wave * 16), 0, 0 },
            head  = { lunge and -14 or (sin(t * spd + 1.2) * 10), sin(t * 4.0) * 8, 0 },
        }
        self._echidnaWorld = TBMG_ECHIDNA.SolveBones(TBMG_HONEY_WORM_BONES, turns)
    end
    self:DrawModel()
end
