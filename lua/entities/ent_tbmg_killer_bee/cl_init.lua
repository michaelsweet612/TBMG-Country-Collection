include("shared.lua")

local MODEL = "models/tbmg/echidna/killer_bee.mdl"
util.PrecacheModel(MODEL)

local sin = math.sin

function ENT:Initialize()
    self:SetRenderBounds(Vector(-48, -48, -12), Vector(48, 48, 64))
end

function ENT:Draw()
    if TBMG_KILLER_BEE_BONES and TBMG_ECHIDNA then
        TBMG_ECHIDNA.BindBoneCallback(self, TBMG_KILLER_BEE_BONES)
        local t = CurTime()
        local state = self:GetBeeState()
        local dead = (state == 3)
        local flap = dead and 0 or sin(t * 48) * 34
        local bob = dead and 0 or sin(t * 5.2) * 3.5
        local pitch = (state == 2) and 28 or (dead and 88 or (10 + sin(t * 3.0) * 4))

        local turns = {
            body    = { pitch, 0, 0, move = { 0, 0, bob } },
            head    = { -pitch * 0.5, 0, 0 },
            wing_L  = { 0, -18 - flap * 0.5, 12 + flap },
            wing_R  = { 0,  18 + flap * 0.5, -12 - flap },
            abdomen = { (state == 2) and 24 or (sin(t * 6.0) * 6), 0, 0 },
        }
        self._echidnaWorld = TBMG_ECHIDNA.SolveBones(TBMG_KILLER_BEE_BONES, turns)
    end
    self:DrawModel()
end
