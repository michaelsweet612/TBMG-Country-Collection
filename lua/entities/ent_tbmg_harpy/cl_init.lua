include("shared.lua")

local MODEL = "models/tbmg/echidna/harpy.mdl"
util.PrecacheModel(MODEL)

local sin = math.sin

function ENT:Initialize()
    self:SetRenderBounds(Vector(-56, -68, -14), Vector(56, 68, 86))
end

function ENT:Draw()
    local st = self:GetMobState()
    local t = CurTime()
    if TBMG_HARPY_BONES and TBMG_ECHIDNA then
        TBMG_ECHIDNA.BindBoneCallback(self, TBMG_HARPY_BONES)
        local dead = (st == 3)
        local dive = (st == 1)
        local lift = (st == 2)
        local flap = dead and 0 or sin(t * (dive and 14 or (lift and 12 or 8.5))) * 34
        local bob  = dead and 0 or sin(t * 4.5) * 4.5
        local pitch = dive and 32 or (lift and -10 or (dead and 86 or (10 + sin(t * 2.8) * 5)))
        local legP = dive and -38 or (lift and -28 or (sin(t * 3.8) * 8))
        local flinch = (t < self:GetFlinchEnd()) and sin(t * 50) * 14 or 0

        local turns = {
            body       = { pitch + flinch, 0, 0, move = { 0, 0, bob } },
            head       = { -pitch * 0.6, 0, 0 },
            wing_L     = { dive and -14 or 0, -10 - flap * 0.35,  14 + flap },
            wing_R     = { dive and -14 or 0,  10 + flap * 0.35, -14 - flap },
            leg_L      = { legP, 0, 0 },
            leg_R      = { legP, 0, 0 },
            tail_plume = { sin(t * 5.0) * 10, 0, 0 },
        }
        self._echidnaWorld = TBMG_ECHIDNA.SolveBones(TBMG_HARPY_BONES, turns)
    end
    self:DrawModel()
end
