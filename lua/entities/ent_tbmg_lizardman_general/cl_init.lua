include("shared.lua")

local MODEL = "models/tbmg/echidna/lizardman_general.mdl"
util.PrecacheModel(MODEL)

local sin = math.sin

function ENT:Initialize()
    self:SetRenderBounds(Vector(-98, -62, -12), Vector(86, 62, 124))
end

function ENT:Draw()
    local st = self:GetMobState()
    local t = CurTime()
    local el = t - self:GetStateStart()

    if TBMG_LIZARDMAN_GENERAL_BONES and TBMG_ECHIDNA then
        TBMG_ECHIDNA.BindBoneCallback(self, TBMG_LIZARDMAN_GENERAL_BONES)
        local dead = (st == 7)
        local combo = (st == 1)
        local bash = (st == 2)
        local leap = (st == 3)
        local tackle = (st == 4)
        local hold = (st == 5)
        local stag = (st == 6)
        local w = dead and 0 or sin(t * (self:GetShieldBroken() and 9.5 or 7.0))
        local flinch = (t < self:GetFlinchEnd() or stag) and sin(t * 48) * 14 or 0
        local broken = self:GetShieldBroken()

        local swingAng = 0
        local twistAng = 0
        if combo then
            if el < 0.36 then
                swingAng, twistAng = -82, -32
            elseif el < 0.62 then
                swingAng, twistAng = 56, 40
            elseif el < 0.78 then
                swingAng, twistAng = -68, -28
            else
                swingAng, twistAng = 62, 44
            end
        end

        local turns = {
            pelvis = { dead and 84 or (tackle and 22 or 0), 0, 0, move = { 0, 0, dead and -30 or math.abs(w) * 3.0 } },
            torso  = { (tackle and 16 or (bash and 18 or 0)) + flinch, twistAng + (bash and -28 or 0), 0 },
            head   = { leap and -18 or 0, 0, 0 },
            jaw    = { (combo or bash or tackle or hold or leap) and 32 or (5 + math.abs(sin(t * 2.2)) * 6), 0, 0 },
            tail1  = { 0, w * 18, 0 },
            tail2  = { 0, w * 26, 0 },
            arm_R  = { combo and swingAng or (leap and -64 or (hold and -38 or -w * 20)), 0, 0 },
            axe    = { combo and (swingAng * 0.45) or 0, 0, 0 },
            arm_L  = { (bash or tackle) and -32 or (hold and -38 or w * 16), (bash or tackle) and 34 or 0, 0 },
            shield = broken and { 0, 0, 0, scale = { 0.001, 0.001, 0.001 } } or { bash and 22 or 0, 0, 0 },
            leg_L  = { leap and -38 or (w * 26), 0, 0 },
            leg_R  = { leap and -38 or (-w * 26), 0, 0 },
        }
        self._echidnaWorld = TBMG_ECHIDNA.SolveBones(TBMG_LIZARDMAN_GENERAL_BONES, turns)
    end
    self:DrawModel()
end
