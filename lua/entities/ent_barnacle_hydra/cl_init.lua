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
local EyeHaloMat  = Material("sprites/light_glow02_add")
-- Pure self-illuminated unlit yellow eye material (glows vividly even in dark rooms, casts ZERO dynamic world light!)
local EyeGlowMat  = CreateMaterial("tbmg_hydra_yellow_eye_unlit", "UnlitGeneric", {
    ["$basetexture"] = "color/white",
    ["$model"]       = 1,
})
local EyePupilMat = CreateMaterial("tbmg_hydra_pupil_unlit", "UnlitGeneric", {
    ["$basetexture"] = "color/white",
    ["$model"]       = 1,
})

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

local HEAD_VISUAL_CFG = {
    -- idx 1 = Left Head, idx 2 = Towering Alpha Center Head, idx 3 = Right Head
    { sideOff = -36, baseZ = 52, idleH = 162, idleFwd = 72, scale = 2.05, phase = 0.0 },
    { sideOff =   0, baseZ = 62, idleH = 204, idleFwd = 64, scale = 2.48, phase = 2.1 },
    { sideOff =  36, baseZ = 52, idleH = 162, idleFwd = 72, scale = 2.05, phase = 4.2 },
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

function ENT:GetHeadState(idx)
    if idx == 1 then return self:GetHeadState1()
    elseif idx == 2 then return self:GetHeadState2()
    else return self:GetHeadState3() end
end

function ENT:GetHeadStart(idx)
    if idx == 1 then return self:GetHeadStart1()
    elseif idx == 2 then return self:GetHeadStart2()
    else return self:GetHeadStart3() end
end

function ENT:GetHeadYaw(idx)
    if idx == 1 then return self:GetHeadYaw1()
    elseif idx == 2 then return self:GetHeadYaw2()
    else return self:GetHeadYaw3() end
end

function ENT:GetHeadSwallow(idx)
    if idx == 1 then return self:GetHeadSwallow1()
    elseif idx == 2 then return self:GetHeadSwallow2()
    else return self:GetHeadSwallow3() end
end

function ENT:GetHeadStrike(idx)
    if idx == 1 then return self:GetHeadStrike1()
    elseif idx == 2 then return self:GetHeadStrike2()
    else return self:GetHeadStrike3() end
end

function ENT:Initialize()
    self:SetRenderBounds(Vector(-680, -680, -40), Vector(680, 680, 480))
    self.SacModel     = nil
    self.SegModel     = nil
    self.RootModel    = nil
    self.EyeModel     = nil
    self.HeadModels   = {}
    self.LastHeadSeqs = { "", "", "" }
    self.LastHeadPos  = {}
    self.LastAimDir   = {}
    self.LastEyePos   = {}
    self.DroolDrops   = {}
    self.NextDrool    = 0
end

function ENT:OnRemove()
    if IsValid(self.SacModel) then self.SacModel:Remove() end
    if IsValid(self.SegModel) then self.SegModel:Remove() end
    if IsValid(self.RootModel) then self.RootModel:Remove() end
    if IsValid(self.EyeModel) then self.EyeModel:Remove() end
    for i = 1, 3 do
        if IsValid(self.HeadModels[i]) then self.HeadModels[i]:Remove() end
    end
end

function ENT:EnsureModels()
    if not IsValid(self.SacModel) then
        self.SacModel = ClientsideModel("models/hunter/misc/sphere375x375.mdl", RENDERGROUP_OPAQUE)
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
    if not IsValid(self.EyeModel) then
        self.EyeModel = ClientsideModel("models/hunter/misc/sphere025x025.mdl", RENDERGROUP_OPAQUE)
        if IsValid(self.EyeModel) then self.EyeModel:SetNoDraw(true) end
    end
    for i = 1, 3 do
        if not IsValid(self.HeadModels[i]) then
            local hm = ClientsideModel("models/barnacle.mdl", RENDERGROUP_OPAQUE)
            if IsValid(hm) then
                hm:SetNoDraw(true)
                hm:SetModelScale(HEAD_VISUAL_CFG[i].scale, 0)
                for _, bName in ipairs(TONGUE_BONES) do
                    local b = hm:LookupBone(bName)
                    if b then hm:ManipulateBoneScale(b, Vector(0, 0, 0)) end
                end
                self.HeadModels[i] = hm
            end
        end
    end
end

function ENT:UpdateHeadSequence(idx, seqName, rate)
    local hm = self.HeadModels[idx]
    if not IsValid(hm) then return end
    if self.LastHeadSeqs[idx] ~= seqName then
        self.LastHeadSeqs[idx] = seqName
        local seq = hm:LookupSequence(seqName)
        if seq and seq >= 0 then
            hm:ResetSequence(seq)
            hm:SetCycle(0)
        end
    end
    hm:SetPlaybackRate(rate or 1.0)
    hm:FrameAdvance(FrameTime())
end

function ENT:ComputeHeadPose(idx, now)
    local pos     = self:GetPos()
    local st      = self:GetHeadState(idx)
    local elapsed = now - (self:GetHeadStart(idx) or now)
    local yawRad  = math.rad(self:GetHeadYaw(idx))
    local fwd     = Vector(math.cos(yawRad), math.sin(yawRad), 0)
    local right   = Vector(-math.sin(yawRad), math.cos(yawRad), 0)

    local bodyRight = self:GetRight()
    local cfg  = HEAD_VISUAL_CFG[idx]
    local full = math.Clamp(self:GetBellyFullness(), 0, 1.30)
    local droop = full * 16

    local basePos = pos + bodyRight * cfg.sideOff + Vector(0, 0, cfg.baseZ)
    local swayA = math.sin(now * 1.55 + cfg.phase + self:EntIndex()) * 18
    local swayB = math.cos(now * 1.25 + cfg.phase * 0.7) * 11

    local idleCtrl = basePos - fwd * 14 + right * (swayA * 0.55) + Vector(0, 0, (cfg.idleH - cfg.baseZ) * 0.85 - droop * 0.4 + swayB * 0.45)
    local idleHead = basePos + fwd * cfg.idleFwd + right * swayA + Vector(0, 0, (cfg.idleH - cfg.baseZ) - droop + swayB)
    local ctrlPos  = idleCtrl
    local headPos  = idleHead
    local aimDir   = (fwd * 0.90 + Vector(0, 0, -0.35 - full * 0.08)):GetNormalized()

    if st == PSTATE_COIL then
        local t = math.Clamp(elapsed / 0.40, 0, 1)
        local ease = math.sin(t * math.pi * 0.5)
        ctrlPos = basePos - fwd * (58 * ease) + Vector(0, 0, cfg.idleH * 0.72 - 22 * ease)
        headPos = basePos + fwd * (cfg.idleFwd - 82 * ease) + Vector(0, 0, cfg.idleH * 0.78 - 18 * ease)
        aimDir  = (self:GetHeadStrike(idx) - headPos):GetNormalized()

    elseif st == PSTATE_LUNGE then
        local t = math.Clamp(elapsed / 0.26, 0, 1)
        local ease = 1 - (1 - t) * (1 - t)
        local tgt = self:GetHeadStrike(idx)
        local startHead = basePos - fwd * 20 + Vector(0, 0, cfg.idleH * 0.72)
        local endHead   = tgt - (tgt - basePos):GetNormalized() * 28
        headPos = LerpVector(ease, startHead, endHead)
        ctrlPos = LerpVector(0.5, basePos, headPos) + Vector(0, 0, 82 * (1 - ease * 0.45))
        aimDir  = (tgt - headPos):GetNormalized()

    elseif st == PSTATE_RETRACT then
        local t = math.Clamp(elapsed / 0.48, 0, 1)
        local ease = t * t * (3 - 2 * t)
        local tgt = self:GetHeadStrike(idx)
        local missedHead = tgt - (tgt - basePos):GetNormalized() * 28
        headPos = LerpVector(ease, missedHead, idleHead)
        ctrlPos = LerpVector(ease, LerpVector(0.5, basePos, missedHead) + Vector(0, 0, 52), idleCtrl)
        aimDir  = (tgt - headPos):GetNormalized()

    elseif st == PSTATE_SPIT_ACID then
        local tgt = self:GetHeadStrike(idx)
        if elapsed < 0.30 then
            local t = math.Clamp(elapsed / 0.30, 0, 1)
            ctrlPos = basePos - fwd * (38 * t) + Vector(0, 0, (cfg.idleH - cfg.baseZ) + 20 * t)
            headPos = basePos + fwd * (cfg.idleFwd - 54 * t) + Vector(0, 0, (cfg.idleH - cfg.baseZ) + 28 * t)
        else
            local t = math.Clamp((elapsed - 0.30) / 0.42, 0, 1)
            local snap = math.sin(t * math.pi)
            ctrlPos = basePos + fwd * (24 * snap) + Vector(0, 0, (cfg.idleH - cfg.baseZ) - 10 * snap)
            headPos = basePos + fwd * (cfg.idleFwd + 52 * snap) + Vector(0, 0, (cfg.idleH - cfg.baseZ) + 8 * snap)
        end
        aimDir = (tgt - headPos + Vector(0, 0, 48)):GetNormalized()

    elseif st == PSTATE_SWALLOW then
        local prog = math.Clamp(self:GetHeadSwallow(idx), 0, 1)
        local lift = math.sin(prog * math.pi * 0.75)
        ctrlPos = basePos - fwd * 22 + Vector(0, 0, (cfg.idleH - cfg.baseZ) + 28 * lift)
        headPos = basePos + fwd * (24 - prog * 14) + Vector(0, 0, (cfg.idleH - cfg.baseZ) + 46 + lift * 32)
        aimDir  = (fwd * 0.35 + Vector(0, 0, 0.92)):GetNormalized()

    elseif st == PSTATE_CHEWING then
        local chomp = math.sin(now * 16.0 + cfg.phase)
        ctrlPos = basePos + fwd * (8 + chomp * 10) + Vector(0, 0, (cfg.idleH - cfg.baseZ) * 0.85 - chomp * 12)
        headPos = basePos + fwd * (cfg.idleFwd + chomp * 12) + Vector(0, 0, (cfg.idleH - cfg.baseZ) * 0.76 + chomp * 10)
        aimDir  = (fwd * 0.90 + Vector(0, 0, -0.40 + chomp * 0.15)):GetNormalized()

    elseif st == PSTATE_SPIT_OUT then
        local t = math.Clamp(elapsed / 0.90, 0, 1)
        local heave = math.sin(t * math.pi)
        ctrlPos = basePos + fwd * (32 * heave) + Vector(0, 0, (cfg.idleH - cfg.baseZ) * 0.8 - 22 * heave)
        headPos = basePos + fwd * (cfg.idleFwd + 80 * heave) + Vector(0, 0, (cfg.idleH - cfg.baseZ) * 0.7 - 32 * heave)
        aimDir  = (fwd * 0.96 + Vector(0, 0, -0.25)):GetNormalized()

    elseif st == PSTATE_DEAD then
        local t = math.Clamp(elapsed / 0.95, 0, 1)
        local ease = t * t
        ctrlPos = basePos + fwd * (42 * ease) + Vector(0, 0, Lerp(ease, cfg.idleH * 0.65, 22))
        headPos = basePos + fwd * (cfg.idleFwd + 92 * ease) + Vector(0, 0, Lerp(ease, cfg.idleH * 0.60, 18))
        aimDir  = (fwd * 0.95 + Vector(0, 0, -0.20)):GetNormalized()
    end

    if now < (self:GetPunchFlinchEnd() or 0) then
        local j = Vector(math.Rand(-6, 6), math.Rand(-6, 6), math.Rand(-5, 5))
        ctrlPos = ctrlPos + j
        headPos = headPos + j * 1.25
    end

    return basePos, ctrlPos, headPos, aimDir
end

function ENT:Draw()
    self:EnsureModels()
    local now = CurTime()
    local pos = self:GetPos()
    local full = math.Clamp(self:GetBellyFullness(), 0, 1.30)
    local hpFrac = math.Clamp(self:GetBossHP() / math.max(1, self:GetBossMaxHP()), 0, 1)
    local cvEn = GetConVar("hydra_enrage_enabled")
    local cvPct = GetConVar("hydra_enrage_percent")
    local enrageFrac = math.Clamp(cvPct and cvPct:GetFloat() or 50, 10, 90) * 0.01
    local enraged = (not self:GetBossDead()) and ((not cvEn) or cvEn:GetBool()) and (hpFrac <= enrageFrac)

    -- 1. Colossal Mossy-Crimson Root Stomach Bulb
    if IsValid(self.SacModel) then
        local swell = 1.0 + full * 0.28
        local pulse = swell * (1.0 + math.sin(now * (enraged and 5.5 or 2.4)) * (enraged and 0.06 or 0.035))
        render.MaterialOverride(BarnacleMat)
        if enraged then
            render.SetColorModulation(0.46, 0.34, 0.18)
        else
            render.SetColorModulation(0.20, 0.48, 0.22)
        end
        self.SacModel:SetPos(pos + Vector(0, 0, 40 + full * 8))
        self.SacModel:SetAngles(self:GetAngles())
        local sm = Matrix()
        sm:Scale(Vector(0.92 * pulse, 0.92 * pulse, 0.62 * swell))
        self.SacModel:EnableMatrix("RenderMultiply", sm)
        self.SacModel:DrawModel()
    end

    -- 2. 10 Massive Ground-Anchoring Hydra Roots
    if IsValid(self.RootModel) then
        render.MaterialOverride(FleshMat)
        render.SetColorModulation(enraged and 0.34 or 0.15, enraged and 0.26 or 0.38, 0.14)
        for i = 0, 9 do
            local a = (i / 10) * (math.pi * 2) + math.rad(self:GetAngles().y)
            local rPos = pos + Vector(math.cos(a) * (72 + full * 14), math.sin(a) * (72 + full * 14), 14)
            self.RootModel:SetPos(rPos)
            self.RootModel:SetAngles(Angle(24, math.deg(a), 0))
            local rm = Matrix()
            rm:Scale(Vector(2.05, 1.45, 1.25))
            self.RootModel:EnableMatrix("RenderMultiply", rm)
            self.RootModel:DrawModel()
        end
    end

    -- 3. Three Independent Boss Necks & Giant Toothy Heads!
    for idx = 1, 3 do
        local st = self:GetHeadState(idx)
        local basePos, ctrlPos, headPos, aimDir = self:ComputeHeadPose(idx, now)
        self.LastHeadPos[idx] = headPos
        self.LastAimDir[idx]  = aimDir

        if IsValid(self.SegModel) then
            render.MaterialOverride(FleshMat)
            local segCount = 18
            local swallowProg = self:GetHeadSwallow(idx)
            local thickMult = (idx == 2) and 1.38 or 1.15

            for i = 1, segCount do
                local t = (i - 0.5) / segCount
                local p = EvalQuadraticBezier(basePos, ctrlPos, headPos, t)
                local tan = EvalQuadraticTangent(basePos, ctrlPos, headPos, t)
                local ang = tan:Angle()

                local rad = Lerp(t, 1.22, 0.78) * thickMult
                if t > 0.82 then rad = rad + (t - 0.82) * 1.65 end

                if st == PSTATE_SWALLOW then
                    local bulgeCenter = 1.0 - swallowProg
                    local distToBulge = math.abs(t - bulgeCenter)
                    if distToBulge < 0.24 then
                        rad = rad + math.cos((distToBulge / 0.24) * math.pi * 0.5) * 1.05
                    end
                elseif st == PSTATE_CHEWING then
                    rad = rad + math.sin(now * 14.0 - t * 6.0) * 0.12
                end

                local gR = enraged and Lerp(t, 0.42, 0.68) or Lerp(t, 0.18, 0.34)
                local gG = enraged and Lerp(t, 0.38, 0.50) or Lerp(t, 0.46, 0.72)
                local gB = Lerp(t, 0.16, 0.22)
                render.SetColorModulation(gR, gG, gB)

                self.SegModel:SetPos(p)
                self.SegModel:SetAngles(ang)
                local m = Matrix()
                m:Scale(Vector(1.25, rad, rad))
                self.SegModel:EnableMatrix("RenderMultiply", m)
                self.SegModel:DrawModel()
            end
        end

        local hm = self.HeadModels[idx]
        if IsValid(hm) then
            if st == PSTATE_COIL then self:UpdateHeadSequence(idx, "slurp", 1.2)
            elseif st == PSTATE_LUNGE then self:UpdateHeadSequence(idx, "eat_humanoid", 1.6)
            elseif st == PSTATE_RETRACT then self:UpdateHeadSequence(idx, "taste_spit", 1.2)
            elseif st == PSTATE_SPIT_ACID or st == PSTATE_BURP then self:UpdateHeadSequence(idx, "barf_humanoid", 1.4)
            elseif st == PSTATE_SWALLOW then self:UpdateHeadSequence(idx, "eat_humanoid", 1.1)
            elseif st == PSTATE_CHEWING then self:UpdateHeadSequence(idx, "chew_humanoid", 1.0)
            elseif st == PSTATE_SPIT_OUT then self:UpdateHeadSequence(idx, "barf_humanoid", 1.1)
            elseif st == PSTATE_DEAD then self:UpdateHeadSequence(idx, "death", 1.0)
            else self:UpdateHeadSequence(idx, "idle01", 1.0) end

            render.MaterialOverride(nil)
            if enraged then
                render.SetColorModulation(0.86, 0.52, 0.36)
            else
                render.SetColorModulation(0.48, 0.84, 0.40)
            end

            local aimAng = aimDir:Angle()
            local headAng = Angle(aimAng.p - 90, aimAng.y, 0)
            local hmPos = headPos - aimDir * 18
            hm:SetPos(hmPos)
            hm:SetAngles(headAng)
            hm:DrawModel()

            -- TWO Glowing Self-Illuminated Yellow Eyes on EACH Boss Head (casts ZERO dynamic light!)
            local cvEyes = GetConVar("hydra_glowing_eyes")
            local showEyes = (not cvEyes) or cvEyes:GetBool()
            if showEyes and IsValid(self.EyeModel) and not self:GetBossDead() then
                local s = HEAD_VISUAL_CFG[idx].scale
                local eyeFwd   = aimAng:Forward()
                local eyeRight = aimAng:Right()
                local eyeUp    = aimAng:Up()
                local eyePulse = 0.94 + math.sin(now * (enraged and 11.0 or 3.8) + idx * 1.7) * 0.06
                local eyePair  = {}

                for sideIdx, side in ipairs({ -1, 1 }) do
                    local eyePos = hmPos + eyeFwd * (13.5 * s) + eyeUp * (10.5 * s) + eyeRight * (side * 8.2 * s)
                    eyePair[sideIdx] = eyePos

                    -- Unlit vivid yellow glowing eye orb
                    render.MaterialOverride(EyeGlowMat)
                    if enraged then
                        render.SetColorModulation(1.00 * eyePulse, 0.78 * eyePulse, 0.05)
                    else
                        render.SetColorModulation(1.00 * eyePulse, 0.93 * eyePulse, 0.14)
                    end
                    self.EyeModel:SetPos(eyePos)
                    self.EyeModel:SetAngles(aimAng)
                    local em = Matrix()
                    em:Scale(Vector(0.32 * s, 0.36 * s, 0.30 * s))
                    self.EyeModel:EnableMatrix("RenderMultiply", em)
                    self.EyeModel:DrawModel()

                    -- Sharp dark-amber slit pupil facing prey
                    render.MaterialOverride(EyePupilMat)
                    render.SetColorModulation(0.14, 0.08, 0.02)
                    self.EyeModel:SetPos(eyePos + eyeFwd * (1.85 * s))
                    self.EyeModel:SetAngles(aimAng)
                    local pm = Matrix()
                    pm:Scale(Vector(0.08 * s, 0.09 * s, 0.23 * s))
                    self.EyeModel:EnableMatrix("RenderMultiply", pm)
                    self.EyeModel:DrawModel()
                end
                self.LastEyePos[idx] = eyePair
            else
                self.LastEyePos[idx] = nil
            end
        end
    end

    render.SetColorModulation(1, 1, 1)
    render.MaterialOverride(nil)
end

function ENT:DrawTranslucent()
    if self:GetBossDead() then return end
    local now = CurTime()

    -- Soft yellow self-glowing eye aura sprites (pure billboard glow — casts ZERO light onto the map!)
    render.SetMaterial(EyeHaloMat)
    for idx = 1, 3 do
        local pair = self.LastEyePos and self.LastEyePos[idx]
        if pair then
            local haloSz = (idx == 2) and 32 or 26
            for _, ePos in ipairs(pair) do
                render.DrawSprite(ePos, haloSz, haloSz, Color(255, 232, 48, 175))
            end
        end
    end

    if now >= (self.NextDrool or 0) then
        self.NextDrool = now + math.Rand(0.18, 0.38)
        local idx = math.random(1, 3)
        local hp, ad = self.LastHeadPos[idx], self.LastAimDir[idx]
        if hp and ad then
            local mouthPos = hp + ad * 44
            self.DroolDrops[#self.DroolDrops + 1] = {
                pos  = mouthPos + Vector(math.Rand(-18, 18), math.Rand(-18, 18), math.Rand(-8, 6)),
                born = now,
                life = math.Rand(0.80, 1.35),
                size = math.Rand(5.5, 9.5),
            }
        end
    end

    render.SetMaterial(SlimeMat)
    for i = #self.DroolDrops, 1, -1 do
        local d = self.DroolDrops[i]
        local age = now - d.born
        if age >= d.life then
            table.remove(self.DroolDrops, i)
        else
            local zOff = -195 * age * age
            local alpha = math.Clamp((1 - age / d.life) * 220, 0, 220)
            render.DrawSprite(d.pos + Vector(0, 0, zOff), d.size, d.size * 1.4, Color(120, 235, 68, alpha))
        end
    end
end

-- ============================================================================
-- GLOBAL ON-SCREEN BOSS HEALTH BAR HUD (ZERO CLIENT :Health() CALLS!)
-- ============================================================================

surface.CreateFont("TBMG_BossBarTitle", { font = "Roboto", size = 24, weight = 900, antialias = true })
surface.CreateFont("TBMG_BossBarSub",   { font = "Roboto", size = 15, weight = 700, antialias = true })
surface.CreateFont("TBMG_BossBarHP",    { font = "Roboto", size = 17, weight = 900, antialias = true })

local smoothBarFrac = 1.0
local lastBossEnt   = NULL
local cachedHydras  = {}
local nextHydraScan = 0

hook.Add("HUDPaint", "HydraBarnacle_BossHealthBar", function()
    local now = CurTime()
    if now >= nextHydraScan then
        nextHydraScan = now + 0.25
        cachedHydras = ents.FindByClass("ent_barnacle_hydra")
    end
    if #cachedHydras == 0 then
        lastBossEnt = NULL
        return
    end

    -- Pick nearest living Hydra Plant Barnacle Boss
    local lp = LocalPlayer()
    local lpPos = IsValid(lp) and lp:GetPos() or Vector(0, 0, 0)
    local activeBoss, bestD2 = nil, math.huge

    for _, boss in ipairs(cachedHydras) do
        if IsValid(boss) and not boss:GetBossDead() and boss:GetBossHP() > 0 then
            local d2 = boss:GetPos():DistToSqr(lpPos)
            if d2 < bestD2 then
                bestD2 = d2
                activeBoss = boss
            end
        end
    end
    if not IsValid(activeBoss) then return end

    local curHP = math.max(0, activeBoss:GetBossHP())
    local maxHP = math.max(1, activeBoss:GetBossMaxHP())
    local frac  = math.Clamp(curHP / maxHP, 0, 1)

    if lastBossEnt ~= activeBoss then
        lastBossEnt = activeBoss
        smoothBarFrac = frac
    else
        smoothBarFrac = Lerp(math.Clamp(FrameTime() * 3.8, 0, 1), smoothBarFrac, frac)
    end

    local cvEn = GetConVar("hydra_enrage_enabled")
    local cvPct = GetConVar("hydra_enrage_percent")
    local enrageFrac = math.Clamp(cvPct and cvPct:GetFloat() or 50, 10, 90) * 0.01
    local enrageOn = (not cvEn) or cvEn:GetBool()
    local enraged = enrageOn and (frac <= enrageFrac)
    local superThresh = math.min(4000, math.floor(maxHP * 0.40))
    local superEnraged = enrageOn and (curHP <= superThresh)
    local sw = ScrW()
    local barW = math.Clamp(sw * 0.44, 420, 680)
    local barH = 26
    local x = math.floor((sw - barW) * 0.5)
    local y = 44

    -- Outer Dark Boss Frame
    draw.RoundedBox(8, x - 14, y - 34, barW + 28, barH + 62, Color(14, 16, 20, 222))
    local borderCol = superEnraged and Color(255, 45, 35, 245) or (enraged and Color(255, 72, 62, 235) or Color(108, 218, 92, 220))
    surface.SetDrawColor(borderCol)
    surface.DrawOutlinedRect(x - 14, y - 34, barW + 28, barH + 62, 2)

    -- Boss Title + Furious / Enraged Indicator
    local titleTxt = superEnraged and "HYDRA PLANT BARNACLE  [FURIOUS]" or (enraged and "HYDRA PLANT BARNACLE  [ENRAGED]" or "HYDRA PLANT BARNACLE")
    local titleCol = superEnraged and Color(255, 78, 52) or (enraged and Color(255, 108, 92) or Color(175, 250, 145))
    draw.SimpleText(titleTxt, "TBMG_BossBarTitle", x + barW * 0.5, y - 19, titleCol, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

    -- Health Bar Background
    draw.RoundedBox(5, x, y, barW, barH, Color(32, 20, 22, 240))

    -- Trailing White/Gold Damage-Ghost Bar
    local ghostW = math.floor(barW * math.max(smoothBarFrac, frac))
    if ghostW > 0 then
        draw.RoundedBox(5, x, y, ghostW, barH, Color(255, 215, 115, 195))
    end

    -- Live Crimson/Toxic Boss Health Bar Fill
    local fillW = math.floor(barW * frac)
    if fillW > 0 then
        local fillCol = superEnraged and Color(210, 22, 22, 250) or (enraged and Color(225, 42, 42, 245) or Color(62, 185, 68, 245))
        draw.RoundedBox(5, x, y, fillW, barH, fillCol)
        -- Subtle top specular highlight strip
        draw.RoundedBox(4, x + 2, y + 2, math.max(0, fillW - 4), 7, Color(255, 255, 255, 48))
    end

    -- Exact HP Readout Centered Inside Bar
    local hpText = string.Comma(curHP) .. " / " .. string.Comma(maxHP) .. " HP"
    draw.SimpleText(hpText, "TBMG_BossBarHP", x + barW * 0.5 + 1, y + barH * 0.5 + 1, Color(0, 0, 0, 210), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    draw.SimpleText(hpText, "TBMG_BossBarHP", x + barW * 0.5,     y + barH * 0.5,     Color(255, 255, 255, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

    -- Emergency Truce / Furious / Enraged Subtitle
    local truceActive = GetGlobalBool("MCPD_ApexTruceActive", false)
    local subTxt
    if superEnraged then
        subTxt = "FURIOUS — OVERHEAD ANTLION ACID BARRAGE"
    elseif enraged then
        subTxt = "ENRAGED — CIRCULAR ANTLION ACID SURGE"
    elseif truceActive then
        subTxt = "EMERGENCY TRUCE ACTIVE — ALL CRIMES REVOKED • ALL FACTIONS UNITED"
    else
        subTxt = "THREE-HEADED APEX BOSS — 2★ WANTED TARGET"
    end
    local subCol = superEnraged and Color(255, 145, 75) or (enraged and Color(155, 255, 95) or (truceActive and Color(255, 215, 95) or Color(205, 215, 225)))
    draw.SimpleText(subTxt, "TBMG_BossBarSub", x + barW * 0.5, y + barH + 15, subCol, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end)
