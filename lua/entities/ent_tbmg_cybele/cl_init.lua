include("shared.lua")

local MODEL = "models/tbmg/echidna/cybele.mdl"
util.PrecacheModel(MODEL)

local sin = math.sin
local GlowMat = Material("sprites/light_glow02_add")

function ENT:Initialize()
    self:SetRenderBounds(Vector(-76, -68, -14), Vector(68, 68, 130))
end

function ENT:Draw()
    local st = self:GetMobState()
    local t = CurTime()

    if TBMG_CYBELE_BONES and TBMG_ECHIDNA then
        TBMG_ECHIDNA.BindBoneCallback(self, TBMG_CYBELE_BONES)
        local dead   = (st == 5)
        local venom  = (st == 1)
        local glide  = (st == 2)
        local pounce = (st == 3)
        local hold   = (st == 4)
        local stride = dead and 0 or sin(t * 10.0)
        local flinch = (t < self:GetFlinchEnd()) and sin(t * 50) * 12 or 0

        local wingRoll = glide and (34 + sin(t * 18) * 14) or (dead and -18 or (8 + sin(t * 5.2) * 10))
        local tailPitch = venom and 24 or (hold and 32 or sin(t * 4.0) * 8)

        local turns = {
            body      = { (glide and 22 or (pounce and 16 or 0)) + flinch, 0, 0, move = { 0, 0, dead and -16 or 0 } },
            chest     = { glide and -10 or sin(t * 3.5) * 4, 0, 0 },
            head      = { glide and -14 or sin(t * 3.0) * 5, 0, 0 },
            wing_L    = { glide and -14 or 0, 0, wingRoll },
            wing_R    = { glide and -14 or 0, 0, -wingRoll },
            arm_L     = { pounce and -44 or (hold and -36 or stride * 18), 0, 0 },
            arm_R     = { pounce and -44 or (hold and -36 or -stride * 18), 0, 0 },
            leg_L     = { glide and 26 or -stride * 22, 0, 0 },
            leg_R     = { glide and 26 or stride * 22, 0, 0 },
            tail1     = { tailPitch * 0.5, sin(t * 3.2) * 8, 0 },
            tail2     = { tailPitch * 0.7, -sin(t * 3.2) * 10, 0 },
            tail3     = { tailPitch * 0.9, 0, 0 },
            tail_bulb = { venom and 22 or (hold and 26 or sin(t * 6.5) * 9), 0, 0 },
        }
        self._echidnaWorld = TBMG_ECHIDNA.SolveBones(TBMG_CYBELE_BONES, turns)
    end
    self:DrawModel()

    -- Glowing toxic purple-magenta venom glow on tail bulb during Venom Spit windup!
    if st == 1 then
        local bulbPos = self:GetPos() + self:GetForward() * 18 + Vector(0, 0, 98)
        local sz = 38 + sin(t * 28) * 9
        render.SetMaterial(GlowMat)
        render.DrawSprite(bulbPos, sz, sz, Color(210, 62, 255, 240))
        render.DrawSprite(bulbPos, sz * 0.45, sz * 0.45, Color(255, 210, 255, 255))
    end
end
