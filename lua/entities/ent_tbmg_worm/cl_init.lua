include("shared.lua")

local MODEL = "models/tbmg/echidna/worm.mdl"
util.PrecacheModel(MODEL)

local sin = math.sin

function ENT:Initialize()
    self:SetRenderBounds(Vector(-58, -54, -85), Vector(145, 54, 115))
end

function ENT:Draw()
    local st = self:GetMobState()
    if st == 5 then return end -- Underground!
    local t = CurTime()
    local el = t - self:GetStateStart()

    if TBMG_WORM_BONES and TBMG_ECHIDNA then
        TBMG_ECHIDNA.BindBoneCallback(self, TBMG_WORM_BONES)
        local dead = (st == 8)
        local lash = (st == 1)
        local bite = (st == 2)
        local spit = (st == 3)
        local bdown = (st == 4)
        local erupt = (st == 6)
        local hold = (st == 7)

        local sinkZ = bdown and (-math.Clamp(el / 0.65, 0, 1) * 84) or (erupt and (-(1 - math.Clamp(el / 0.4, 0, 1)) * 78) or (dead and -18 or 0))
        local lashPulse = lash and math.sin(math.Clamp(el / 0.7, 0, 1) * math.pi) or 0
        local bitePulse = bite and math.sin(math.Clamp(el / 0.6, 0, 1) * math.pi) or 0
        local flinch = (t < self:GetFlinchEnd()) and sin(t * 50) * 10 or 0

        local turns = {
            root   = { dead and 24 or 0, 0, 0, move = { 0, 0, sinkZ } },
            seg1   = { (bitePulse * 24 + lashPulse * 14 + flinch), sin(t * 2.4) * 6, 0 },
            seg2   = { (spit and -22 or (bitePulse * 26 + lashPulse * 20)), sin(t * 2.4 - 0.8) * 9, 0 },
            seg3   = { (hold and sin(t * 8) * 10 or (spit and -18 or (bitePulse * 20))), sin(t * 2.4 - 1.5) * 10, 0 },
            head   = { lashPulse * -18 + (spit and -20 or 0), 0, 0 },
            tongue = { 0, sin(t * 14) * 12, 0, scale = { 1.0 + lashPulse * 3.4, 1.0, 1.0 } },
        }
        self._echidnaWorld = TBMG_ECHIDNA.SolveBones(TBMG_WORM_BONES, turns)
    end
    self:DrawModel()
end
