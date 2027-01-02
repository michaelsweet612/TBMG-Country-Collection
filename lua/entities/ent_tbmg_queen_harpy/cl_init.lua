include("shared.lua")

local MODEL = "models/tbmg/echidna/queen_harpy.mdl"
util.PrecacheModel(MODEL)

local sin = math.sin

function ENT:Initialize()
    self:SetRenderBounds(Vector(-74, -92, -16), Vector(74, 92, 114))
end

function ENT:Draw()
    local st = self:GetMobState()
    local t = CurTime()
    if TBMG_QUEEN_HARPY_BONES and TBMG_ECHIDNA then
        TBMG_ECHIDNA.BindBoneCallback(self, TBMG_QUEEN_HARPY_BONES)
        local dead = (st == 4)
        local cast = (st == 1)
        local dive = (st == 2)
        local lift = (st == 3)
        local flap = dead and 0 or sin(t * (dive and 14 or (cast and 16 or 7.5))) * 36
        local bob  = dead and 0 or sin(t * 3.8) * 5.2
        local pitch = dive and 34 or (cast and -14 or (dead and 86 or (8 + sin(t * 2.5) * 4)))
        local legP = dive and -42 or (lift and -30 or (sin(t * 3.4) * 8))
        local flinch = (t < self:GetFlinchEnd()) and sin(t * 50) * 14 or 0

        local turns = {
            body       = { pitch + flinch, 0, 0, move = { 0, 0, bob } },
            head       = { -pitch * 0.6, 0, 0 },
            wing_L     = { cast and -28 or (dive and -16 or 0), -12 - flap * 0.4,  18 + flap },
            wing_R     = { cast and -28 or (dive and -16 or 0),  12 + flap * 0.4, -18 - flap },
            leg_L      = { legP, 0, 0 },
            leg_R      = { legP, 0, 0 },
            tail_plume = { sin(t * 4.5) * 12, 0, 0 },
        }
        self._echidnaWorld = TBMG_ECHIDNA.SolveBones(TBMG_QUEEN_HARPY_BONES, turns)
    end
    self:DrawModel()
end
