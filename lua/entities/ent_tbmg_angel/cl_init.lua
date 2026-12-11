include("shared.lua")

-- ============================================================================
-- ANGEL — CLIENT RENDERING & FLUID PROCEDURAL ANIMATION
--   The model itself is built from scratch in cl_model.lua to match the Angel
--   reference art (portrait + full body). This file builds it in the
--   background (no freeze), animates the skeleton and draws every part.
-- ============================================================================

local SparkleMat = Material("sprites/light_glow02_add")

-- Fur parts: vertex colors x a tiling fur-strand detail texture
local AngelFurMat = CreateMaterial("tbmg_angel_fur_v6", "UnlitGeneric", {
    ["$basetexture"] = "color/white",
    ["$vertexcolor"] = "1",
    ["$nocull"]      = "1",
})

-- Eyes, nose, pads, claws, glasses frame & tongue: vertex colors only
local AngelPlainMat = CreateMaterial("tbmg_angel_plain_v6", "UnlitGeneric", {
    ["$basetexture"] = "color/white",
    ["$vertexcolor"] = "1",
    ["$nocull"]      = "1",
})

local AngelGlassMat = CreateMaterial("tbmg_angel_glass_v6", "UnlitGeneric", {
    ["$basetexture"] = "color/white",
    ["$vertexcolor"] = "1",
    ["$vertexalpha"] = "1",
    ["$translucent"] = "1",
    ["$nocull"]      = "1",
})

surface.CreateFont("TBMG_Angel_VestFont", { font = "Roboto", size = 34, weight = 900, antialias = true })
surface.CreateFont("TBMG_Angel_HUDTitle", { font = "Roboto", size = 16, weight = 900, antialias = true })
surface.CreateFont("TBMG_Angel_HUDSub",   { font = "Roboto", size = 13, weight = 700, antialias = true })

include("cl_model.lua")

local AngelModel = TBMG_ANGEL_MODEL
local SKEL       = AngelModel.SKEL

-- Fur detail texture (if it is ever missing, Angel simply renders without it)
local furPng = Material(AngelModel.FUR_TEXTURE, "noclamp smooth mips")
if furPng and not furPng:IsError() then
    local furTex = furPng:GetTexture("$basetexture")
    if furTex then AngelFurMat:SetTexture("$basetexture", furTex) end
end

-- ----------------------------------------------------------------------------
-- Background model build: the shared meshes are made inside a coroutine a few
-- milliseconds per frame, so spawning Angel never freezes the game.
-- ----------------------------------------------------------------------------
local ANGEL_MESHES, ANGEL_FAILED = nil, false
local AngelBuildCo   = nil
local AngelLastStep  = { draw = -1, think = -1 }

local function StepAngelBuild(who, budget)
    if ANGEL_MESHES or ANGEL_FAILED then return end
    local fn = FrameNumber()
    if AngelLastStep[who] == fn then return end
    AngelLastStep[who] = fn
    if not AngelBuildCo then
        AngelBuildCo   = coroutine.create(AngelModel.Build)
        AngelModel._co = AngelBuildCo
    end
    AngelModel._deadline = SysTime() + budget
    local ok, res = coroutine.resume(AngelBuildCo)
    if not ok then
        ANGEL_FAILED   = true
        AngelModel._co = nil
        ErrorNoHalt("[Angel] Model build failed: " .. tostring(res) .. "\n")
    elseif coroutine.status(AngelBuildCo) == "dead" then
        AngelModel._co = nil
        if istable(res) then ANGEL_MESHES = res else ANGEL_FAILED = true end
    end
end

local function EnsureAngelMeshes()
    if not ANGEL_MESHES and not ANGEL_FAILED then
        StepAngelBuild("draw", 0.010)
    end
    return ANGEL_MESHES
end

-- Quietly start building as soon as any Angel exists, before it is even on screen
local nextPrebuildCheck = 0
hook.Add("Think", "TBMG_Angel_PrebuildModel", function()
    if ANGEL_MESHES or ANGEL_FAILED then
        hook.Remove("Think", "TBMG_Angel_PrebuildModel")
        return
    end
    if not AngelBuildCo then
        local now = CurTime()
        if now < nextPrebuildCheck then return end
        nextPrebuildCheck = now + 1
        if #ents.FindByClass("ent_tbmg_angel*") == 0 then return end
    end
    StepAngelBuild("think", 0.004)
end)

-- Draws one model part (fur chunks with the fur material, plain chunks without)
local function DrawPart(part, worldPos, worldAng, scaleVec, overrideMat)
    if not part then return end
    local mtx = Matrix()
    mtx:Translate(worldPos)
    mtx:Rotate(worldAng)
    if scaleVec then mtx:Scale(scaleVec) end
    cam.PushModelMatrix(mtx)
        local fur, plain = part.fur, part.plain
        if fur and fur[1] then
            render.SetMaterial(overrideMat or AngelFurMat)
            for i = 1, #fur do fur[i]:Draw() end
        end
        if plain and plain[1] then
            render.SetMaterial(overrideMat or AngelPlainMat)
            for i = 1, #plain do plain[i]:Draw() end
        end
    cam.PopModelMatrix()
end

-- ============================================================================
-- ENTITY LIFECYCLE & SMOOTH 60-144 FPS PROCEDURAL ANIMATION
-- ============================================================================

function ENT:Initialize()
    self:SetRenderBounds(Vector(-80, -80, -14), Vector(80, 80, 132))
    self.RenderPos   = self:GetPos()
    self.RenderYaw   = self:GetAngles().y
    self.WalkPhase   = 0
    self.QuadBlend   = 0
    self.SitBlend    = 0
    self.SpeedSmooth = 0
    self.LeanSmooth  = 0
    self.LookYaw     = 0
    self.LookPitch   = 0
    self.NextBlinkAt = CurTime() + math.Rand(2.2, 4.5)
    self.BlinkEndAt  = 0
    self.EarFlickL   = 0
    self.EarFlickR   = 0
    self.NextFlickAt = CurTime() + math.Rand(1.8, 5.0)
    self.HeldMdl     = nil
    self.HeldMdlPath = ""
    self.Hearts      = {}
    self.NextHeart   = 0
end

function ENT:OnRemove()
    if IsValid(self.HeldMdl) then self.HeldMdl:Remove() end
end

function ENT:Draw()
    local meshes = EnsureAngelMeshes()
    if not meshes then return end
    local now    = CurTime()
    local ft     = math.Clamp(FrameTime(), 0.001, 0.08)

    -- Stomach visibility isolation: ONLY render Angel to players inside that exact same stomach!
    local myStomach = self:GetNWEntity("BG_ActiveStomach", NULL)
    if IsValid(myStomach) then
        local lp = LocalPlayer()
        if not IsValid(lp) or not lp:GetNWBool("BG_Swallowed", false) or lp:GetNWEntity("BG_ActiveStomach", NULL) ~= myStomach then
            return
        end
    end

    -- 1. ULTRA-SMOOTH 60-144 FPS INTERPOLATION
    local netPos = self:GetPos()
    local netYaw = self:GetAngles().y
    if (not self.RenderPos) or self.RenderPos:DistToSqr(netPos) > (240 * 240) then
        self.RenderPos = netPos
        self.RenderYaw = netYaw
    else
        self.RenderPos = LerpVector(math.Clamp(ft * 20, 0, 1), self.RenderPos, netPos)
        self.RenderYaw = LerpAngle(math.Clamp(ft * 16, 0, 1), Angle(0, self.RenderYaw or netYaw, 0), Angle(0, netYaw, 0)).y
    end

    -- Smooth speed, posture blends, & turn banking
    self.SpeedSmooth = Lerp(math.Clamp(ft * 10, 0, 1), self.SpeedSmooth or 0, self:GetMoveSpeed())
    local spd        = self.SpeedSmooth
    local moveAmt    = math.Clamp(spd / 135, 0, 1)

    local targetQ    = self:GetIsQuadruped() and 1.0 or 0.0
    self.QuadBlend   = Lerp(math.Clamp(ft * 7.5, 0, 1), self.QuadBlend or 0, targetQ)
    local q          = self.QuadBlend

    local targetSit  = (self:GetIsSitting() and q < 0.25) and 1.0 or 0.0
    self.SitBlend    = Lerp(math.Clamp(ft * 7.0, 0, 1), self.SitBlend or 0, targetSit)
    local sit        = self.SitBlend

    local targetLean = math.Clamp((self:GetTurnRate() or 0) * -0.065 * math.Clamp(spd / 120, 0, 1.4), -16, 16)
    self.LeanSmooth  = Lerp(math.Clamp(ft * 8.5, 0, 1), self.LeanSmooth or 0, targetLean)
    local lean       = self.LeanSmooth

    -- Living ambient states
    local patting      = now < self:GetPatUntil()
    local pattingOwner = now < self:GetPattingOwnerUntil()
    local happy        = patting or pattingOwner or (now < self:GetHappyUntil()) or self:GetAskingGoodJob()
    local mcpdMode     = self:GetMCPDMode()
    local belly        = self:GetBellyFullness()
    local struggle     = now < self:GetStruggleUntil()

    if now >= (self.NextBlinkAt or 0) then
        self.BlinkEndAt  = now + 0.14
        self.NextBlinkAt = now + math.Rand(2.6, 5.4)
    end
    local eyesClosed = patting or (now < (self.BlinkEndAt or 0))

    if now >= (self.NextFlickAt or 0) then
        if math.random() < 0.5 then self.EarFlickL = now + 0.24 else self.EarFlickR = now + 0.24 end
        self.NextFlickAt = now + math.Rand(2.0, 5.8)
    end
    local flickL = (now < (self.EarFlickL or 0)) and (math.sin((self.EarFlickL - now) / 0.24 * math.pi) * 15) or 0
    local flickR = (now < (self.EarFlickR or 0)) and (math.sin((self.EarFlickR - now) / 0.24 * math.pi) * 15) or 0

    local hopAge = now - self:GetHopStart()
    local hopZ   = (hopAge >= 0 and hopAge < 0.42) and (math.sin((hopAge / 0.42) * math.pi) * 18) or 0

    -- Natural stride & rotary gallop gait phase
    local stepFreq   = (spd > 5) and (spd * (0.056 + q * 0.022)) or 0
    self.WalkPhase   = (self.WalkPhase or 0) + ft * stepFreq
    local ph         = self.WalkPhase
    local breath     = math.sin(now * 2.4)
    local biBob      = math.abs(math.sin(ph)) * 2.1 * moveAmt * (1 - q)
    local quadBound  = math.sin(ph * 1.15) * 3.8 * moveAmt * q
    local spineFlex  = math.cos(ph * 1.15) * 10.5 * moveAmt * q
    local hipSwayY   = math.sin(ph) * 1.1 * moveAmt * (1 - q)
    local hipYaw     = math.sin(ph) * 6.5 * moveAmt * (1 - q)

    local basePos    = self.RenderPos + Vector(0, 0, hopZ)
    local baseAng    = Angle(0, self.RenderYaw, 0)

    -- Real-world light sampling
    local lCol = render.GetLightColor(basePos + Vector(0, 0, 38))
    local lr = math.Clamp(0.70 + lCol.x * 0.45, 0.66, 1.12)
    local lg = math.Clamp(0.70 + lCol.y * 0.45, 0.66, 1.12)
    local lb = math.Clamp(0.71 + lCol.z * 0.45, 0.67, 1.13)
    render.SetColorModulation(lr, lg, lb)

    -- ========================================================================
    -- 1. TORSO & NECK
    -- ========================================================================
    local torsoZ     = Lerp(q, Lerp(sit, SKEL.TORSO_Z, SKEL.TORSO_Z_SIT) + biBob + breath * 0.35, SKEL.TORSO_Z_QUAD + quadBound)
    local torsoX     = Lerp(q, Lerp(sit, 0.0, SKEL.TORSO_X_SIT), SKEL.TORSO_X_QUAD)
    local torsoPitch = Lerp(q, Lerp(sit, 4.0 + moveAmt * 6.5, SKEL.TORSO_PITCH_SIT), SKEL.TORSO_PITCH_QUAD + spineFlex)
    local torsoLocalPos = Vector(torsoX, hipSwayY, torsoZ)
    local torsoLocalAng = Angle(torsoPitch, hipYaw, lean)

    local torsoPos, torsoAng = LocalToWorld(torsoLocalPos, torsoLocalAng, basePos, baseAng)
    local breathSc = Vector(1 + breath * 0.015, 1 + breath * 0.018, 1)
    DrawPart(meshes.Torso, torsoPos, torsoAng, breathSc)

    if belly > 0.06 then
        local jiggle = struggle and Vector(math.sin(now * 28) * 1.4, math.cos(now * 24) * 1.6, math.sin(now * 20) * 1.1) or Vector(0, 0, 0)
        local bPos, bAng = LocalToWorld(Vector(SKEL.BELLY[1] + belly * 2.8, SKEL.BELLY[2], SKEL.BELLY[3]) + jiggle, Angle(0, 0, 0), torsoPos, torsoAng)
        DrawPart(meshes.BellyBulge, bPos, bAng, Vector(0.85 + belly * 0.55, 0.92 + belly * 0.52, 0.92 + belly * 0.42))
    end

    local neckBasePos, neckBaseAng = LocalToWorld(Vector(SKEL.NECK_BASE[1], SKEL.NECK_BASE[2], SKEL.NECK_BASE[3]), Angle(Lerp(q, -4, SKEL.NECK_PITCH_QUAD), 0, 0), torsoPos, torsoAng)
    DrawPart(meshes.Neck, neckBasePos, neckBaseAng)

    -- ========================================================================
    -- 2. HEAD WITH LIVE LOOK-AT, TALL CONCAVE EARS, GLASSES & EXPRESSIONS!
    -- ========================================================================
    local headAttachPos, headAttachAng = LocalToWorld(Vector(SKEL.HEAD_ATTACH[1], SKEL.HEAD_ATTACH[2], SKEL.HEAD_ATTACH[3]), Angle(Lerp(q, 0, -18), 0, -lean * 0.55), neckBasePos, neckBaseAng)

    local lookTarget = self:GetLookTarget()
    if not IsValid(lookTarget) then lookTarget = self:GetOwnerPlayer() end
    local goalLookYaw, goalLookPitch = 0, 0
    if IsValid(lookTarget) then
        local tEye = lookTarget:IsPlayer() and lookTarget:EyePos() or (lookTarget:WorldSpaceCenter() + Vector(0, 0, 8))
        if tEye:DistToSqr(headAttachPos) < (950 * 950) then
            local toT = (tEye - headAttachPos):Angle()
            goalLookYaw   = math.Clamp(math.AngleDifference(toT.y, self.RenderYaw), -52, 52)
            goalLookPitch = math.Clamp(math.AngleDifference(toT.p, 0), -26, 28)
        end
    end
    self.LookYaw   = Lerp(math.Clamp(ft * 6.5, 0, 1), self.LookYaw or 0, goalLookYaw)
    self.LookPitch = Lerp(math.Clamp(ft * 6.5, 0, 1), self.LookPitch or 0, goalLookPitch)

    local patNod   = patting and (7.5 + math.sin(now * 9.5) * 5.2) or 0
    local idleTilt = (self:GetHeadTilt() or 0) + (patting and (math.sin(now * 4.8) * 9.5) or (happy and (math.sin(now * 4.2) * 5.5) or (math.sin(now * 1.4) * 2.0)))
    local headWorldAng = Angle(
        math.Clamp(self.LookPitch + patNod + Lerp(q, 0, -4), -32, 34),
        self.RenderYaw + self.LookYaw,
        idleTilt + lean * 0.35
    )

    local hs = SKEL.HEAD_SCALE
    local headScale = Vector(hs, hs, hs)
    -- Mouth stays closed in a gentle smile; it opens (tongue out) only when happy / being petted,
    -- panting while running on all fours, or carrying something in it. Stays open briefly to avoid flicker.
    local holdingSomething = self:GetHoldingGrenade() or self:GetHoldingProp()
    if happy or holdingSomething or (q > 0.5 and spd > 80) then
        self.MouthOpenUntil = now + 1.2
    end
    local mouthOpen = now < (self.MouthOpenUntil or 0)
    DrawPart(mouthOpen and meshes.HeadOpen or meshes.HeadClosed, headAttachPos, headWorldAng, headScale)
    DrawPart(meshes.Hair, headAttachPos, headWorldAng, headScale)
    DrawPart(eyesClosed and meshes.EyesClosed or meshes.EyesOpen, headAttachPos, headWorldAng, headScale)

    local tongueAng = headWorldAng + Angle((happy and math.sin(now * 10) * 4.0 or 0) + breath * 1.4, 0, 0)
    if mouthOpen and not holdingSomething then
        DrawPart(meshes.Tongue, headAttachPos, tongueAng, headScale)
    end

    -- Tall outward-tilted (~22°) concave wolf ears matching reference angle!
    local earPitch = Lerp(q, 0, -24) + (patting and -14 or 0) + (happy and 4 or 0)
    local earRoll  = patting and 14 or (q * 10)
    local earLPos, earLAng = LocalToWorld(Vector(AngelModel.EAR_X * hs,  AngelModel.EAR_Y * hs, AngelModel.EAR_Z * hs), Angle(earPitch + flickL, -AngelModel.EAR_YAW, -AngelModel.EAR_ROLL - earRoll - flickL * 0.5), headAttachPos, headWorldAng)
    local earRPos, earRAng = LocalToWorld(Vector(AngelModel.EAR_X * hs, -AngelModel.EAR_Y * hs, AngelModel.EAR_Z * hs), Angle(earPitch + flickR,  AngelModel.EAR_YAW,  AngelModel.EAR_ROLL + earRoll + flickR * 0.5), headAttachPos, headWorldAng)
    DrawPart(meshes.EarL, earLPos, earLAng, headScale)
    DrawPart(meshes.EarR, earRPos, earRAng, headScale)

    DrawPart(meshes.GlassFrame, headAttachPos, headWorldAng, headScale)

    -- ========================================================================
    -- 3. ARTICULATED ARMS (NO WEIRD ARM-WAVING!) & DIGITIGRADE WOLF LEGS
    -- ========================================================================
    for _, side in ipairs({ 1, -1 }) do
        local biPhase   = ph + ((side == 1) and math.pi or 0)
        local qfPhase   = ph * 1.15 + ((side == 1) and 0.0 or 0.72)

        -- Natural subtle breathing sway when idle; clean swing while walking (no upward arm wave!)
        local idleArm   = breath * 2.2 * side
        local biShPitch = math.sin(biPhase) * 26 * moveAmt + idleArm * (1 - moveAmt)
        local biElPitch = -math.max(0, math.sin(biPhase)) * 30 * moveAmt - 12
        local qShPitch  = math.sin(qfPhase) * 42 * moveAmt + SKEL.Q_SHOULDER
        local qElPitch  = math.max(0, -math.cos(qfPhase)) * 46 * moveAmt + SKEL.Q_ELBOW

        -- Gentle comforting head-pat ONLY when inside another creature's stomach!
        if pattingOwner and q < 0.25 and side == -1 then
            biShPitch = -86 + math.sin(now * 6.5) * 9
            biElPitch = -24 + math.sin(now * 6.5) * 8
        elseif sit > 0.15 and q < 0.25 then
            biShPitch = Lerp(sit, biShPitch, -18)
            biElPitch = Lerp(sit, biElPitch, -10)
        end

        local shPitch = Lerp(q, biShPitch, qShPitch)
        local elPitch = Lerp(q, biElPitch, qElPitch)
        local shRoll  = side * Lerp(q, 11, 2)

        local shPos, shAng = LocalToWorld(Vector(Lerp(q, SKEL.SHOULDER[1], SKEL.SHOULDER_Q[1]), side * Lerp(q, SKEL.SHOULDER[2], SKEL.SHOULDER_Q[2]), SKEL.SHOULDER[3]), Angle(shPitch, 0, shRoll), torsoPos, torsoAng)
        DrawPart(meshes.UpperArm, shPos, shAng)

        local elPos, elAng = LocalToWorld(Vector(0, 0, -SKEL.UPPER_ARM), Angle(elPitch, 0, -shRoll * 0.5), shPos, shAng)
        DrawPart(meshes.ForeArm, elPos, elAng)

        -- On all fours the front paws level themselves so the pads stay flat on the ground
        local qHandPitch = SKEL.HAND_PITCH_Q - (SKEL.TORSO_PITCH_QUAD + spineFlex + qShPitch + qElPitch)
        local handPos, handAng = LocalToWorld(Vector(0, 0, -SKEL.FOREARM), Angle(Lerp(q, SKEL.HAND_PITCH, qHandPitch), 0, side * Lerp(q, SKEL.HAND_ROLL, 0)), elPos, elAng)
        DrawPart((side == 1) and meshes.HandL or meshes.HandR, handPos, handAng)

        -- ---- HIND DIGITIGRADE WOLF LEGS ----
        local biHipPh   = ph + ((side == 1) and 0 or math.pi)
        local qhPhase   = ph * 1.15 + math.pi + ((side == 1) and 0.0 or 0.65)

        local biThPitch = -math.sin(biHipPh) * 30 * moveAmt - 14
        local biKnPitch = math.max(0, math.sin(biHipPh + 0.6)) * 42 * moveAmt + 28
        local biHkPitch = -28 - math.max(0, math.sin(biHipPh + 0.6)) * 22 * moveAmt

        if sit > 0.05 and q < 0.25 then
            biThPitch = Lerp(sit, biThPitch, SKEL.SIT_THIGH)
            biKnPitch = Lerp(sit, biKnPitch, SKEL.SIT_KNEE)
            biHkPitch = Lerp(sit, biHkPitch, SKEL.SIT_HOCK)
        end

        local qThPitch  = math.sin(qhPhase) * 44 * moveAmt + SKEL.Q_THIGH
        local qKnPitch  = SKEL.Q_KNEE + math.max(0, math.cos(qhPhase)) * 38 * moveAmt
        local qHkPitch  = SKEL.Q_HOCK - math.max(0, math.cos(qhPhase)) * 24 * moveAmt

        local thPitch   = Lerp(q, biThPitch, qThPitch)
        local knPitch   = Lerp(q, biKnPitch, qKnPitch)
        local hkPitch   = Lerp(q, biHkPitch, qHkPitch)

        local hipPos, hipAng = LocalToWorld(Vector(SKEL.HIP[1], side * SKEL.HIP[2], SKEL.HIP[3]), Angle(thPitch, 0, side * 4), torsoPos, torsoAng)
        DrawPart((side == 1) and meshes.ThighL or meshes.ThighR, hipPos, hipAng)

        if mcpdMode and side == -1 then
            local holPos, holAng = LocalToWorld(Vector(0, 0, SKEL.HOLSTER_Z), Angle(0, 0, 0), hipPos, hipAng)
            DrawPart(meshes.Holster, holPos, holAng)
        end

        local knPos, knAng = LocalToWorld(Vector(0, 0, -SKEL.THIGH), Angle(knPitch, 0, 0), hipPos, hipAng)
        DrawPart(meshes.Shin, knPos, knAng)

        local hkPos, hkAng = LocalToWorld(Vector(0, 0, -SKEL.SHIN), Angle(hkPitch, 0, 0), knPos, knAng)
        DrawPart(meshes.Hock, hkPos, hkAng)

        local pawPos, _ = LocalToWorld(Vector(0, 0, -SKEL.HOCK), Angle(0, 0, 0), hkPos, hkAng)
        local pawPitch = Lerp(sit, -math.max(0, math.sin(biHipPh)) * 14 * moveAmt * (1 - q), 0)
        DrawPart(meshes.Foot, pawPos, Angle(pawPitch, self.RenderYaw + side * SKEL.FOOT_TOE_OUT * (1 - q), 0))
    end

    -- ========================================================================
    -- 4. EXTRA-PLUSH FLOWING WOLF TAIL
    -- ========================================================================
    local wagSpeed = (patting or happy) and 13.5 or (spd > 10 and 8.5 or 3.6)
    local wagAmp   = (patting or happy) and 22.0 or (spd > 10 and 12.0 or 8.5)
    local tailPitch = Lerp(q, Lerp(sit, SKEL.TAIL_PITCH, SKEL.TAIL_PITCH_SIT), SKEL.TAIL_PITCH_Q)
    local tPos, tAng = LocalToWorld(Vector(SKEL.TAIL_ROOT[1], SKEL.TAIL_ROOT[2], SKEL.TAIL_ROOT[3]), Angle(tailPitch, math.sin(now * wagSpeed) * wagAmp - lean * 1.1 + SKEL.TAIL_YAW * (1 - q) * (1 - sit) * (1 - moveAmt * 0.7), 0), torsoPos, torsoAng)

    -- Big J-curved plume: each segment curls a little further up toward the white tip
    local curl = (1 - q * 0.55) * (1 - sit * 0.75)
    for k = 1, 5 do
        local segYaw = math.sin(now * wagSpeed - (k - 1) * 0.55) * (wagAmp * 0.65)
        tAng = tAng + Angle(SKEL.TAIL_DP[k] * curl, segYaw * 0.35, 0)
        DrawPart(meshes["Tail" .. k], tPos, tAng)
        tPos = tPos - tAng:Forward() * SKEL.TAIL_STEP
    end

    -- ========================================================================
    -- 5. SCULPTED MCPD K-9 TACTICAL VEST & CRISP "MCPD" LETTERING!
    -- ========================================================================
    if mcpdMode then
        DrawPart(meshes.Vest, torsoPos, torsoAng)

        render.SetColorModulation(1, 1, 1)
        local frontPos, frontAng = LocalToWorld(Vector(SKEL.VEST_TEXT_FRONT[1], SKEL.VEST_TEXT_FRONT[2], SKEL.VEST_TEXT_FRONT[3]), Angle(0, 90, 90), torsoPos, torsoAng)
        cam.Start3D2D(frontPos, frontAng, 0.095)
            draw.SimpleText("MCPD", "TBMG_Angel_VestFont", 0, 0, Color(242, 248, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        cam.End3D2D()

        local backPos, backAng = LocalToWorld(Vector(SKEL.VEST_TEXT_BACK[1], SKEL.VEST_TEXT_BACK[2], SKEL.VEST_TEXT_BACK[3]), Angle(0, -90, 90), torsoPos, torsoAng)
        cam.Start3D2D(backPos, backAng, 0.105)
            draw.SimpleText("MCPD", "TBMG_Angel_VestFont", 0, 0, Color(242, 248, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        cam.End3D2D()
        render.SetColorModulation(lr, lg, lb)
    end

    -- ========================================================================
    -- 6. TRANSLUCENT GLASS LENSES
    -- ========================================================================
    render.SetColorModulation(1, 1, 1)
    DrawPart(meshes.GlassLens, headAttachPos, headWorldAng, headScale, AngelGlassMat)

    -- ========================================================================
    -- 7. CAUGHT PROP OR LIVE GRENADE CARRIED IN ANGEL'S MOUTH!
    -- ========================================================================
    if self:GetHoldingGrenade() or self:GetHoldingProp() then
        local mdlPath = self:GetHoldingGrenade() and "models/weapons/w_grenade.mdl" or self:GetHeldPropModel()
        if mdlPath and mdlPath ~= "" then
            if (not IsValid(self.HeldMdl)) or self.HeldMdlPath ~= mdlPath then
                if IsValid(self.HeldMdl) then self.HeldMdl:Remove() end
                self.HeldMdl = ClientsideModel(mdlPath, RENDERGROUP_OPAQUE)
                self.HeldMdlPath = mdlPath
                if IsValid(self.HeldMdl) then self.HeldMdl:SetNoDraw(true) end
            end
            if IsValid(self.HeldMdl) then
                local mPos, mAng = LocalToWorld(Vector(AngelModel.MOUTH_HOLD[1], AngelModel.MOUTH_HOLD[2], AngelModel.MOUTH_HOLD[3]) * hs, Angle(0, 90, 0), headAttachPos, headWorldAng)
                self.HeldMdl:SetPos(mPos)
                self.HeldMdl:SetAngles(mAng)
                local sc = self:GetHoldingGrenade() and 1.0 or 0.55
                local mat = Matrix()
                mat:Scale(Vector(sc, sc, sc))
                self.HeldMdl:EnableMatrix("RenderMultiply", mat)
                self.HeldMdl:DrawModel()
            end
        end
    elseif IsValid(self.HeldMdl) then
        self.HeldMdl:Remove()
        self.HeldMdl = nil
        self.HeldMdlPath = ""
    end

    -- ========================================================================
    -- 8. FLOATING SPARKLES WHEN HAPPY OR GETTING HEAD RUBS!
    -- ========================================================================
    if (patting or happy) and now >= (self.NextHeart or 0) then
        self.NextHeart = now + (patting and 0.14 or 0.42)
        self.Hearts[#self.Hearts + 1] = {
            pos  = headAttachPos + Vector(math.Rand(-12, 12), math.Rand(-12, 12), 11),
            vel  = Vector(math.Rand(-7, 7), math.Rand(-7, 7), math.Rand(20, 32)),
            born = now,
            life = 1.0,
        }
    end
    if #self.Hearts > 0 then
        render.SetMaterial(SparkleMat)
        for i = #self.Hearts, 1, -1 do
            local h = self.Hearts[i]
            local age = now - h.born
            if age >= h.life then
                table.remove(self.Hearts, i)
            else
                h.pos = h.pos + h.vel * ft
                local a = math.floor((1 - age / h.life) * 230)
                render.DrawSprite(h.pos, 9, 9, Color(115, 232, 255, a))
            end
        end
    end
end

-- ============================================================================
-- CLEAN INTERACTION PROMPT WHEN AIMING AT ANGEL (NORMAL OR POLICE K-9)
-- ============================================================================

hook.Add("HUDPaint", "TBMG_Angel_HUDPrompts", function()
    local lp = LocalPlayer()
    if not IsValid(lp) or not lp:Alive() then return end

    local tr = lp:GetEyeTrace()
    if not tr or not IsValid(tr.Entity) then return end
    local cls = tr.Entity:GetClass()
    if cls ~= "ent_tbmg_angel" and cls ~= "ent_tbmg_angel_police" then return end
    local angel = tr.Entity
    if lp:GetPos():DistToSqr(angel:GetPos()) > (175 * 175) then return end

    local headThresh = angel:GetPos().z + (angel:GetIsQuadruped() and 23 or 61)
    local aimingHead = tr.HitPos and (tr.HitPos.z >= headThresh)
    local sw, sh     = ScrW(), ScrH()
    local badge      = angel:GetMCPDMode() and "Angel [MCPD K-9 Partner]" or "Angel"
    local isFollow   = angel.GetIsFollowing and angel:GetIsFollowing() or false

    local cvEat = GetConVar("tbmg_angel_can_eat_player")
    local cvHng = GetConVar("tbmg_angel_hunger")
    local hungerOn = (cvEat and cvEat:GetBool()) and (cvHng and cvHng:GetBool())

    if aimingHead then
        draw.SimpleTextOutlined(
            badge .. " — Press [E] for Head Rubs!",
            "TBMG_Angel_HUDTitle",
            sw * 0.5, sh * 0.57,
            Color(135, 235, 255),
            TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER,
            1, Color(0, 0, 0, 220)
        )
    else
        local followHint = isFollow and "Press [E] to Wait Here" or "Press [E] to Follow You"
        local tip
        if angel:GetAskingGoodJob() then
            tip = "\"Did I do a good job?\" (Aim at Angel's HEAD & press [E] for Head Rubs!)"
        elseif hungerOn then
            local hunger = math.floor(angel:GetHunger() or 0)
            tip = followHint .. "  |  Aim at Head + [E] to Pet  |  Hunger: " .. hunger .. "%"
        else
            tip = followHint .. "  |  Aim at Head + [E] to Pet  |  Hold C + Right-Click for Menu"
        end
        draw.SimpleTextOutlined(
            badge .. " — " .. tip,
            "TBMG_Angel_HUDSub",
            sw * 0.5, sh * 0.57,
            Color(225, 245, 255),
            TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER,
            1, Color(0, 0, 0, 220)
        )
    end
end)
