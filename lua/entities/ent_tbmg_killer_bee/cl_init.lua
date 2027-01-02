include("shared.lua")

local MODEL = "models/tbmg/echidna/killer_bee.mdl"
util.PrecacheModel(MODEL)

local sin = math.sin
local GlowMat = Material("sprites/light_glow02_add")

function ENT:Initialize()
    self:SetRenderBounds(Vector(-72, -64, -12), Vector(92, 64, 96))
end

function ENT:Draw()
    local state = self:GetBeeState()
    local t = CurTime()

    if TBMG_KILLER_BEE_BONES and TBMG_ECHIDNA then
        TBMG_ECHIDNA.BindBoneCallback(self, TBMG_KILLER_BEE_BONES)
        local dead   = (state == 3)
        local tele   = (state == 4)
        local dive   = (state == 2)
        local thrust = (state == 5)
        local flap = dead and 0 or sin(t * (tele and 72 or 46)) * 34
        local bob  = dead and 0 or sin(t * 4.8) * 3.8
        local pitch = dive and 32 or (thrust and 18 or (tele and -16 or (dead and 88 or (8 + sin(t * 2.8) * 4))))

        local armPitch = tele and -24 or ((dive or thrust) and 10 or (sin(t * 3.2) * 5))
        local spearX   = tele and -14 or ((dive or thrust) and 24 or 0)

        local turns = {
            body    = { pitch, 0, 0, move = { 0, 0, bob } },
            head    = { -pitch * 0.55, 0, 0 },
            wing_L  = { 0, -18 - flap * 0.5,  14 + flap },
            wing_R  = { 0,  18 + flap * 0.5, -14 - flap },
            abdomen = { (dive or thrust) and 24 or (sin(t * 5.6) * 6), 0, 0 },
            arm_R   = { armPitch, 0, 0 },
            arm_L   = { -armPitch * 0.4, 0, 0 },
            spear   = { (dive and 14 or 0), 0, 0, move = { spearX, 0, 0 } },
        }
        self._echidnaWorld = TBMG_ECHIDNA.SolveBones(TBMG_KILLER_BEE_BONES, turns)
    end
    self:DrawModel()

    -- Golden '!' spear rush telegraph glow above head!
    if state == 4 then
        local warnPos = self:GetPos() + Vector(0, 0, 74)
        local sz = 32 + sin(t * 28) * 7
        render.SetMaterial(GlowMat)
        render.DrawSprite(warnPos, sz, sz, Color(255, 220, 45, 255))
        render.DrawSprite(warnPos, sz * 0.45, sz * 0.45, Color(255, 255, 235, 255))
    end
end
