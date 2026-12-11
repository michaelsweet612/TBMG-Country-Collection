include("shared.lua")

local PSTATE_IDLE        = 0
local PSTATE_COIL        = 1
local PSTATE_LUNGE       = 2
local PSTATE_SWALLOW     = 3
local PSTATE_DIGEST_IDLE = 4
local PSTATE_CHEWING     = 5
local PSTATE_SPIT_OUT    = 6
local PSTATE_DEAD        = 7
local PSTATE_RETRACT     = 8
local PSTATE_SPIT_ACID   = 9
local PSTATE_BURP        = 10

local FleshMat    = Material("models/flesh")
local BarnacleMat = Material("models/barnacle/barnacle_sheet")
local SlimeMat    = Material("effects/slime1")

local TONGUE_BONES = {
    "Barnacle.tongue1",
    "Barnacle.tongue2",
    "Barnacle.tongue3",
    "Barnacle.tongue4",
    "Barnacle.tongue5",
    "Barnacle.tongue6",
    "Barnacle.tongue7",
    "Barnacle.tongue8",
}

local function EvalQuadraticBezier(p0, p1, p2, t)
    local u = 1 - t
    return p0 * (u * u) + p1 * (2 * u * t) + p2 * (t * t)
end

local function EvalQuadraticTangent(p0, p1, p2, t)
    local tan = (p1 - p0) * (2 * (1 - t)) + (p2 - p1) * (2 * t)
    if tan:LengthSqr() < 0.0001 then return Vector(0, 0, 1) end
    return tan:GetNormalized()
end

function ENT:Initialize()
    self:SetRenderBounds(Vector(-290, -290, -24), Vector(290, 290, 270))
    self.SacModel    = nil
    self.SegModel    = nil
    self.HeadModel   = nil
    self.RootModel   = nil
    self.LastHeadSeq = ""
    self.DroolDrops  = {}
    self.NextDrool   = 0
end

function ENT:OnRemove()
    if IsValid(self.SacModel) then self.SacModel:Remove() end
    if IsValid(self.SegModel) then self.SegModel:Remove() end
    if IsValid(self.HeadModel) then self.HeadModel:Remove() end
    if IsValid(self.RootModel) then self.RootModel:Remove() end
end

function ENT:EnsureModels()
    if not IsValid(self.SacModel) then
        self.SacModel = ClientsideModel("models/hunter/misc/sphere175x175.mdl", RENDERGROUP_OPAQUE)
        if IsValid(self.SacModel) then self.SacModel:SetNoDraw(true) end
    end
    if not IsValid(self.SegModel) then
        self.SegModel = ClientsideModel("models/hunter/misc/sphere075x075.mdl", RENDERGROUP_OPAQUE)
        if IsValid(self.SegModel) then self.SegModel:SetNoDraw(true) end
    end
    if not IsValid(self.RootModel) then
        self.RootModel = ClientsideModel("models/gibs/antlion_gib_medium_1.mdl", RENDERGROUP_OPAQUE)
        if IsValid(self.RootModel) then self.RootModel:SetNoDraw(true) end
    end
    if not IsValid(self.HeadModel) then
        self.HeadModel = ClientsideModel("models/barnacle.mdl", RENDERGROUP_OPAQUE)
        if IsValid(self.HeadModel) then
            self.HeadModel:SetNoDraw(true)
            self.HeadModel:SetModelScale(1.85, 0)
            for _, bName in ipairs(TONGUE_BONES) do
                local b = self.HeadModel:LookupBone(bName)
                if b then self.HeadModel:ManipulateBoneScale(b, Vector(0, 0, 0)) end
            end
        end
    end
end

function ENT:UpdateHeadSequence(seqName, rate)
    if not IsValid(self.HeadModel) then return end
    if self.LastHeadSeq ~= seqName then
        self.LastHeadSeq = seqName
        local seq = self.HeadModel:LookupSequence(seqName)
        if seq and seq >= 0 then
            self.HeadModel:ResetSequence(seq)
            self.HeadModel:SetCycle(0)
        end
    end
    self.HeadModel:SetPlaybackRate(rate or 1.0)
    self.HeadModel:FrameAdvance(FrameTime())
end

function ENT:ComputeNeckPose(now)
    local pos = self:GetPos()
    local st = self:GetPlantState()
    local elapsed = now - (self:GetStateStart() or now)
    local yawRad = math.rad(self:GetAimYaw())
    local fwd = Vector(math.cos(yawRad), math.sin(yawRad), 0)
    local right = Vector(-math.sin(yawRad), math.cos(yawRad), 0)

    local full = math.Clamp(self:GetBellyFullness(), 0, 1.25)
    local droop = full * 18 -- Heavier sleepy droop when stuffed with prey!

    local basePos = pos + Vector(0, 0, 34)
    local swayA = math.sin(now * 1.45 + self:EntIndex()) * 14
    local swayB = math.cos(now * 1.15 + self:EntIndex() * 0.7) * 8

    local idleCtrl = pos + fwd * (-10) + right * (swayA * 0.6) + Vector(0, 0, 128 - droop * 0.5 + swayB * 0.4)
    local idleHead = pos + fwd * 44 + right * swayA + Vector(0, 0, 122 - droop + swayB)
    local ctrlPos  = idleCtrl
    local headPos  = idleHead
    local aimDir   = (fwd * 0.92 + Vector(0, 0, -0.35 - full * 0.12)):GetNormalized()

    if st == PSTATE_COIL then
        local t = math.Clamp(elapsed / 0.35, 0, 1)
        local ease = math.sin(t * math.pi * 0.5)
        ctrlPos = pos - fwd * (42 * ease) + Vector(0, 0, 118 - 18 * ease)
        headPos = pos + fwd * (44 - 62 * ease) + Vector(0, 0, 122 - 14 * ease)
        local tgt = self:GetStrikeTargetPos()
        aimDir = (tgt - headPos):GetNormalized()

    elseif st == PSTATE_LUNGE then
        local t = math.Clamp(elapsed / 0.28, 0, 1)
        local ease = 1 - (1 - t) * (1 - t)
        local tgt = self:GetStrikeTargetPos()
        local startHead = pos - fwd * 18 + Vector(0, 0, 108)
        local endHead   = tgt - (tgt - pos):GetNormalized() * 24
        headPos = LerpVector(ease, startHead, endHead)
        ctrlPos = LerpVector(0.5, basePos, headPos) + Vector(0, 0, 62 * (1 - ease * 0.45))
        aimDir  = (tgt - headPos):GetNormalized()

    elseif st == PSTATE_RETRACT then
        local t = math.Clamp(elapsed / 0.55, 0, 1)
        local ease = t * t * (3 - 2 * t)
        local tgt = self:GetStrikeTargetPos()
        local missedHead = tgt - (tgt - pos):GetNormalized() * 24
        headPos = LerpVector(ease, missedHead, idleHead)
        ctrlPos = LerpVector(ease, LerpVector(0.5, basePos, missedHead) + Vector(0, 0, 38), idleCtrl)
        aimDir  = (tgt - headPos):GetNormalized()

    elseif st == PSTATE_SPIT_ACID then
        local tgt = self:GetStrikeTargetPos()
        if elapsed < 0.34 then
            local t = math.Clamp(elapsed / 0.34, 0, 1)
            ctrlPos = pos - fwd * (28 * t) + Vector(0, 0, 134 + 14 * t)
            headPos = pos + fwd * (44 - 46 * t) + Vector(0, 0, 128 + 20 * t)
        else
            local t = math.Clamp((elapsed - 0.34) / 0.44, 0, 1)
            local snap = math.sin(t * math.pi)
            ctrlPos = pos + fwd * (18 * snap) + Vector(0, 0, 132 - 8 * snap)
            headPos = pos + fwd * (44 + 42 * snap) + Vector(0, 0, 126 + 6 * snap)
        end
        aimDir = (tgt - headPos + Vector(0, 0, 42)):GetNormalized()

    elseif st == PSTATE_SWALLOW then
        local prog = math.Clamp(self:GetSwallowProgress(), 0, 1)
        local lift = math.sin(prog * math.pi * 0.75)
        ctrlPos = pos - fwd * 18 + Vector(0, 0, 132 + lift * 22)
        headPos = pos + fwd * (16 - prog * 10) + Vector(0, 0, 152 + lift * 26)
        aimDir  = (fwd * 0.35 + Vector(0, 0, 0.92)):GetNormalized()

    elseif st == PSTATE_CHEWING then
        local chomp = math.sin(now * 16.0)
        ctrlPos = pos + fwd * (4 + chomp * 8) + Vector(0, 0, 112 - chomp * 10)
        headPos = pos + fwd * (52 + chomp * 10) + Vector(0, 0, 96 + chomp * 8)
        aimDir  = (fwd * 0.90 + Vector(0, 0, -0.40 + chomp * 0.15)):GetNormalized()

    elseif st == PSTATE_BURP then
        local t = math.Clamp(elapsed / 1.0, 0, 1)
        local heave = math.sin(t * math.pi)
        ctrlPos = pos - fwd * (12 * heave) + Vector(0, 0, 126 + 14 * heave)
        headPos = pos + fwd * (48 + 28 * heave) + Vector(0, 0, 124 + 18 * heave)
        aimDir  = (fwd * 0.85 + Vector(0, 0, 0.35 * heave)):GetNormalized()

    elseif st == PSTATE_SPIT_OUT then
        local t = math.Clamp(elapsed / 0.9, 0, 1)
        local heave = math.sin(t * math.pi)
        ctrlPos = pos + fwd * (24 * heave) + Vector(0, 0, 118 - 18 * heave)
        headPos = pos + fwd * (44 + 68 * heave) + Vector(0, 0, 108 - 28 * heave)
        aimDir  = (fwd * 0.96 + Vector(0, 0, -0.25)):GetNormalized()

    elseif st == PSTATE_DEAD then
        local t = math.Clamp(elapsed / 0.85, 0, 1)
        local ease = t * t
        ctrlPos = pos + fwd * (25 * ease) + Vector(0, 0, Lerp(ease, 115, 28))
        headPos = pos + fwd * (48 + 56 * ease) + Vector(0, 0, Lerp(ease, 110, 20))
        aimDir  = (fwd * 0.95 + Vector(0, 0, -0.2)):GetNormalized()
    end

    if now < (self:GetPunchFlinchEnd() or 0) then
        local j = Vector(math.Rand(-5, 5), math.Rand(-5, 5), math.Rand(-4, 4))
        ctrlPos = ctrlPos + j
        headPos = headPos + j * 1.2
    end

    return basePos, ctrlPos, headPos, aimDir
end

function ENT:Draw()
    self:EnsureModels()
    local now = CurTime()
    local pos = self:GetPos()
    local st = self:GetPlantState()
    local full = math.Clamp(self:GetBellyFullness(), 0, 1.25)
    local basePos, ctrlPos, headPos, aimDir = self:ComputeNeckPose(now)

    self.LastHeadPos = headPos
    self.LastAimDir  = aimDir

    -- 1. Bulbous Lower Green Stomach Sac (visibly SWELLS fatter as it eats up to 2 large / 15 headcrabs!)
    if IsValid(self.SacModel) then
        local swell = 1.0 + full * 0.36
        local sacPulse = swell * (1.0 + math.sin(now * 2.2) * 0.04)
        if st == PSTATE_CHEWING then
            sacPulse = swell * (1.06 + math.sin(now * 16.0) * 0.14)
        elseif now < (self:GetPunchFlinchEnd() or 0) then
            sacPulse = swell * (1.08 + math.sin(now * 32.0) * 0.09)
        end

        render.MaterialOverride(BarnacleMat)
        render.SetColorModulation(0.24, 0.56, 0.22)
        self.SacModel:SetPos(pos + Vector(0, 0, 24 + full * 6))
        self.SacModel:SetAngles(Angle(0, self:GetAimYaw(), 0))
        local sm = Matrix()
        sm:Scale(Vector(1.25 * sacPulse, 1.25 * sacPulse, 0.88 * swell))
        self.SacModel:EnableMatrix("RenderMultiply", sm)
        self.SacModel:DrawModel()
    end

    -- 2. Ground Anchoring Plant Roots
    if IsValid(self.RootModel) then
        render.MaterialOverride(FleshMat)
        render.SetColorModulation(0.18, 0.44, 0.16)
        for i = 0, 5 do
            local a = (i / 6) * (math.pi * 2) + math.rad(self:GetAimYaw())
            local rPos = pos + Vector(math.cos(a) * (38 + full * 10), math.sin(a) * (38 + full * 10), 8)
            self.RootModel:SetPos(rPos)
            self.RootModel:SetAngles(Angle(25, math.deg(a), 0))
            local rm = Matrix()
            rm:Scale(Vector(1.2, 0.85, 0.75))
            self.RootModel:EnableMatrix("RenderMultiply", rm)
            self.RootModel:DrawModel()
        end
    end

    -- 3. Articulated Long Curved Green Plant Neck (12 Bezier spine segments)
    if IsValid(self.SegModel) then
        render.MaterialOverride(FleshMat)
        local segCount = 12
        local swallowProg = self:GetSwallowProgress()

        for i = 1, segCount do
            local t = (i - 0.5) / segCount
            local p = EvalQuadraticBezier(basePos, ctrlPos, headPos, t)
            local tan = EvalQuadraticTangent(basePos, ctrlPos, headPos, t)
            local ang = tan:Angle()

            local rad = Lerp(t, 1.05, 0.68)
            if t > 0.82 then rad = rad + (t - 0.82) * 1.45 end

            if st == PSTATE_SWALLOW then
                local bulgeCenter = 1.0 - swallowProg
                local distToBulge = math.abs(t - bulgeCenter)
                if distToBulge < 0.24 then
                    local bFactor = math.cos((distToBulge / 0.24) * math.pi * 0.5)
                    rad = rad + bFactor * 0.88
                end
            elseif st == PSTATE_CHEWING then
                rad = rad + math.sin(now * 14.0 - t * 6.0) * 0.10
            end

            local gR = Lerp(t, 0.22, 0.36)
            local gG = Lerp(t, 0.52, 0.72)
            local gB = Lerp(t, 0.20, 0.24)
            render.SetColorModulation(gR, gG, gB)

            self.SegModel:SetPos(p)
            self.SegModel:SetAngles(ang)
            local m = Matrix()
            m:Scale(Vector(1.05, rad, rad))
            self.SegModel:EnableMatrix("RenderMultiply", m)
            self.SegModel:DrawModel()
        end
    end

    -- 4. Giant Toothy Barnacle Head mounted at neck tip
    if IsValid(self.HeadModel) then
        if st == PSTATE_COIL then
            self:UpdateHeadSequence("slurp", 1.2)
        elseif st == PSTATE_LUNGE then
            self:UpdateHeadSequence("eat_humanoid", 1.6)
        elseif st == PSTATE_RETRACT then
            self:UpdateHeadSequence("taste_spit", 1.2)
        elseif st == PSTATE_SPIT_ACID or st == PSTATE_BURP then
            self:UpdateHeadSequence("barf_humanoid", 1.4)
        elseif st == PSTATE_SWALLOW then
            self:UpdateHeadSequence("eat_humanoid", 1.1)
        elseif st == PSTATE_CHEWING then
            self:UpdateHeadSequence("chew_humanoid", 1.0)
        elseif st == PSTATE_SPIT_OUT then
            self:UpdateHeadSequence("barf_humanoid", 1.1)
        elseif st == PSTATE_DEAD then
            self:UpdateHeadSequence("death", 1.0)
        else
            self:UpdateHeadSequence("idle01", 1.0)
        end

        render.MaterialOverride(nil)
        render.SetColorModulation(0.55, 0.85, 0.44)

        local aimAng = aimDir:Angle()
        local headAng = Angle(aimAng.p - 90, aimAng.y, 0)
        self.HeadModel:SetPos(headPos - aimDir * 14)
        self.HeadModel:SetAngles(headAng)
        self.HeadModel:DrawModel()
    end

    render.SetColorModulation(1, 1, 1)
    render.MaterialOverride(nil)
end

function ENT:DrawTranslucent()
    if self:GetPlantState() == PSTATE_DEAD then return end
    if not self.LastHeadPos or not self.LastAimDir then return end

    local now = CurTime()
    local mouthPos = self.LastHeadPos + self.LastAimDir * 36

    if now >= (self.NextDrool or 0) then
        self.NextDrool = now + math.Rand(0.28, 0.60)
        self.DroolDrops[#self.DroolDrops + 1] = {
            pos  = mouthPos + Vector(math.Rand(-14, 14), math.Rand(-14, 14), math.Rand(-8, 6)),
            born = now,
            life = math.Rand(0.75, 1.25),
            size = math.Rand(4.0, 7.5),
        }
    end

    render.SetMaterial(SlimeMat)
    for i = #self.DroolDrops, 1, -1 do
        local d = self.DroolDrops[i]
        local age = now - d.born
        if age >= d.life then
            table.remove(self.DroolDrops, i)
        else
            local zOff = -190 * age * age
            local alpha = math.Clamp((1 - age / d.life) * 210, 0, 210)
            render.DrawSprite(d.pos + Vector(0, 0, zOff), d.size, d.size * 1.4, Color(115, 225, 65, alpha))
        end
    end
end
