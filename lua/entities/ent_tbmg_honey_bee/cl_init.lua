include("shared.lua")

local MODEL = "models/tbmg/echidna/honey_bee.mdl"
util.PrecacheModel(MODEL)

local sin = math.sin
local GlowMat = Material("sprites/light_glow02_add")

function ENT:Initialize()
    self:SetRenderBounds(Vector(-44, -44, -12), Vector(44, 44, 68))
end

function ENT:Draw()
    local st = self:GetBeeState()
    local t = CurTime()

    if TBMG_HONEY_BEE_BONES and TBMG_ECHIDNA then
        TBMG_ECHIDNA.BindBoneCallback(self, TBMG_HONEY_BEE_BONES)
        local dead = (st == 6)
        local heart = (st == 2)
        local alert = (st == 3)
        local dive = (st == 4)
        local hug = (st == 5)
        local flap = dead and 0 or sin(t * ((alert or hug) and 82 or 54)) * 36
        local bob = dead and 0 or sin(t * 5.8) * 3.2
        local pitch = dive and 32 or (alert and -18 or (dead and 88 or (8 + sin(t * 3.4) * 4)))
        local armP = hug and -42 or (dive and -26 or (sin(t * 5.0) * 10))

        local turns = {
            body    = { pitch, 0, 0, move = { 0, 0, bob } },
            head    = { -pitch * 0.5, 0, 0 },
            wing_L  = { 0, -18 - flap * 0.5,  12 + flap },
            wing_R  = { 0,  18 + flap * 0.5, -12 - flap },
            abdomen = { (dive or hug) and 22 or sin(t * 6.5) * 6, 0, 0 },
            arm_L   = { armP, hug and -24 or 0, 0 },
            arm_R   = { armP, hug and  24 or 0, 0 },
        }
        self._echidnaWorld = TBMG_ECHIDNA.SolveBones(TBMG_HONEY_BEE_BONES, turns)
    end
    self:DrawModel()

    -- Authentic Honey Bee pink Heart -> golden '!' rush telegraph sprites!
    if st == 2 or st == 3 then
        local warnPos = self:GetPos() + Vector(0, 0, 52)
        local sz = 24 + sin(t * 26) * 5
        render.SetMaterial(GlowMat)
        if st == 2 then
            render.DrawSprite(warnPos, sz, sz, Color(255, 92, 184, 245))
            render.DrawSprite(warnPos, sz * 0.45, sz * 0.45, Color(255, 224, 242, 255))
        else
            render.DrawSprite(warnPos, sz * 1.15, sz * 1.15, Color(255, 220, 48, 255))
            render.DrawSprite(warnPos, sz * 0.45, sz * 0.45, Color(255, 255, 235, 255))
        end
    end
end
