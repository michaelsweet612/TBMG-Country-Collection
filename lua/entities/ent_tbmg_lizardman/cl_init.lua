include("shared.lua")

local MODEL = "models/tbmg/echidna/lizardman.mdl"
util.PrecacheModel(MODEL)

local sin = math.sin

function ENT:Initialize()
    self:SetRenderBounds(Vector(-78, -48, -10), Vector(68, 48, 98))
end

function ENT:Draw()
    local st = self:GetMobState()
    local t = CurTime()

    if TBMG_LIZARDMAN_BONES and TBMG_ECHIDNA then
        TBMG_ECHIDNA.BindBoneCallback(self, TBMG_LIZARDMAN_BONES)
        local dead = (st == 7)
        local wind = (st == 1)
        local swing = (st == 2)
        local tackle = (st == 3)
        local leap = (st == 4)
        local hold = (st == 5)
        local stag = (st == 6)
        local w = dead and 0 or sin(t * (self:GetShieldBroken() and 10.5 or 7.8))
        local flinch = (t < self:GetFlinchEnd() or stag) and sin(t * 48) * 14 or 0
        local broken = self:GetShieldBroken()

        local turns = {
            pelvis = { dead and 84 or (tackle and 22 or 0), 0, 0, move = { 0, 0, dead and -24 or math.abs(w) * 2.5 } },
            torso  = { (wind and -16 or (swing and 26 or (tackle and 14 or 0))) + flinch, wind and -28 or (swing and 36 or 0), 0 },
            head   = { leap and -16 or 0, 0, 0 },
            jaw    = { (wind or swing or tackle or hold) and 28 or (4 + math.abs(sin(t * 2.5)) * 6), 0, 0 },
            tail1  = { 0, w * 18, 0 },
            tail2  = { 0, w * 26, 0 },
            arm_R  = { wind and -78 or (swing and 56 or (hold and -38 or -w * 20)), 0, 0 },
            axe    = { swing and 42 or (wind and -20 or 0), 0, 0 },
            arm_L  = { tackle and -24 or (hold and -38 or w * 16), tackle and 26 or 0, 0 },
            shield = broken and { 0, 0, 0, scale = { 0.001, 0.001, 0.001 } } or { tackle and 12 or 0, 0, 0 },
            leg_L  = { leap and -34 or (w * 28), 0, 0 },
            leg_R  = { leap and -34 or (-w * 28), 0, 0 },
        }
        self._echidnaWorld = TBMG_ECHIDNA.SolveBones(TBMG_LIZARDMAN_BONES, turns)
    end
    self:DrawModel()
end
