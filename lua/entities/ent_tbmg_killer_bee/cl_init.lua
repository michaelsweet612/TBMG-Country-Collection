include("shared.lua")

local MODEL = "models/tbmg/echidna/killer_bee.mdl"
util.PrecacheModel(MODEL)

local sin = math.sin
local GlowMat = Material("sprites/light_glow02_add")

function ENT:Initialize()
    self:SetRenderBounds(Vector(-48, -48, -12), Vector(48, 48, 76))
end

function ENT:Draw()
    local state = self:GetBeeState()
    local t = CurTime()

    if TBMG_KILLER_BEE_BONES and TBMG_ECHIDNA then
        TBMG_ECHIDNA.BindBoneCallback(self, TBMG_KILLER_BEE_BONES)
        local dead = (state == 3)
        local tele = (state == 4)
        local flap = dead and 0 or sin(t * (tele and 74 or 48)) * 34
        local bob = dead and 0 or sin(t * 5.2) * 3.5
        local pitch = (state == 2) and 30 or (tele and -16 or (dead and 88 or (10 + sin(t * 3.0) * 4)))

        local turns = {
            body    = { pitch, 0, 0, move = { 0, 0, bob } },
            head    = { -pitch * 0.5, 0, 0 },
            wing_L  = { 0, -18 - flap * 0.5, 12 + flap },
            wing_R  = { 0,  18 + flap * 0.5, -12 - flap },
            abdomen = { (state == 2) and 26 or (sin(t * 6.0) * 6), 0, 0 },
        }
        self._echidnaWorld = TBMG_ECHIDNA.SolveBones(TBMG_KILLER_BEE_BONES, turns)
    end
    self:DrawModel()

    -- Wiki '!' golden rush telegraph glow above the bee right before diving!
    if state == 4 then
        local warnPos = self:GetPos() + Vector(0, 0, 56)
        local sz = 28 + sin(t * 28) * 6
        render.SetMaterial(GlowMat)
        render.DrawSprite(warnPos, sz, sz, Color(255, 220, 45, 255))
        render.DrawSprite(warnPos, sz * 0.45, sz * 0.45, Color(255, 255, 235, 255))
    end
end
