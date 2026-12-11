include("shared.lua")

-- ============================================================================
-- ANGEL — CLIENT RENDERING & FLUID PROCEDURAL ANIMATION
--   The model itself is built from scratch in cl_model.lua (smooth sculpted
--   head/torso/paws, wrapped eyes & brows, lofted ears, hair, glasses, tongue,
--   limbs & tail) to match the Angel reference portrait. This file animates
--   and draws it.
-- ============================================================================

local SparkleMat = Material("sprites/light_glow02_add")

local AngelFurMat = CreateMaterial("tbmg_angel_sculpt_opaque_v5", "UnlitGeneric", {
    ["$basetexture"] = "color/white",
    ["$vertexcolor"] = "1",
    ["$nocull"]      = "1",
})

local AngelGlassMat = CreateMaterial("tbmg_angel_sculpt_glass_v5", "UnlitGeneric", {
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

local AngelModel   = TBMG_ANGEL_MODEL
local ANGEL_MESHES = nil
local ANGEL_FAILED = false

-- Builds the shared Angel meshes once per client (safe: a build error never spams every frame)
local function EnsureAngelMeshes()
    if ANGEL_MESHES or ANGEL_FAILED then return ANGEL_MESHES end
    local ok, res = pcall(AngelModel.Build)
    if ok and istable(res) then
        ANGEL_MESHES = res
    else
        ANGEL_FAILED = true
        ErrorNoHalt("[Angel] Model build failed: " .. tostring(res) .. "\n")
    end
    return ANGEL_MESHES
end

-- Draws one model part (a list of IMesh chunks) with a world transform
local function DrawSculptMesh(list, worldPos, worldAng, scaleVec, mat)
    if not list then return end
    local mtx = Matrix()
    mtx:Translate(worldPos)
    mtx:Rotate(worldAng)
    if scaleVec then mtx:Scale(scaleVec) end
    render.SetMaterial(mat or AngelFurMat)
    cam.PushModelMatrix(mtx)
        for i = 1, #list do
            list[i]:Draw()
        end
    cam.PopModelMatrix()
end

-- ============================================================================
-- ENTITY LIFECYCLE & SMOOTH 60-144 FPS PROCEDURAL ANIMATION
-- ============================================================================

function ENT:Initialize()
    self:SetRenderBounds(Vector(-72, -72, -12), Vector(72, 72, 128))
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
    local lr = math.Clamp(0.58 + lCol.x * 0.50, 0.54, 1.14)
    local lg = math.Clamp(0.58 + lCol.y * 0.50, 0.54, 1.14)
    local lb = math.Clamp(0.60 + lCol.z * 0.50, 0.56, 1.16)
    render.SetColorModulation(lr, lg, lb)

    -- ========================================================================
    -- 1. TORSO & NECK
    -- ========================================================================
    local torsoZ     = Lerp(q, Lerp(sit, 36.2, 23.8) + biBob + breath * 0.35, 22.8 + quadBound)
    local torsoX     = Lerp(q, Lerp(sit, 0.0, -3.5), -1.0)
    local torsoPitch = Lerp(q, Lerp(sit, 4.0 + moveAmt * 6.5, -6.0), 75.0 + spineFlex)
    local torsoLocalPos = Vector(torsoX, hipSwayY, torsoZ)
    local torsoLocalAng = Angle(torsoPitch, hipYaw, lean)

    local torsoPos, torsoAng = LocalToWorld(torsoLocalPos, torsoLocalAng, basePos, baseAng)
    local breathSc = Vector(1 + breath * 0.015, 1 + breath * 0.018, 1)
    DrawSculptMesh(meshes.Torso, torsoPos, torsoAng, breathSc)

    if belly > 0.06 then
        local jiggle = struggle and Vector(math.sin(now * 28) * 1.4, math.cos(now * 24) * 1.6, math.sin(now * 20) * 1.1) or Vector(0, 0, 0)
        local bPos, bAng = LocalToWorld(Vector(4.2 + belly * 2.8, 0, -2.5) + jiggle, Angle(0, 0, 0), torsoPos, torsoAng)
        DrawSculptMesh(meshes.BellyBulge, bPos, bAng, Vector(0.85 + belly * 0.55, 0.92 + belly * 0.52, 0.92 + belly * 0.42))
    end

    local neckBasePos, neckBaseAng = LocalToWorld(Vector(0.6, 0, 11.4), Angle(Lerp(q, -4, -52), 0, 0), torsoPos, torsoAng)
    DrawSculptMesh(meshes.Neck, neckBasePos + neckBaseAng:Up() * 7.8, neckBaseAng, Vector(0.88, 0.92, 0.85))

    -- ========================================================================
    -- 2. HEAD WITH LIVE LOOK-AT, TALL CONCAVE EARS, GLASSES & EXPRESSIONS!
    -- ========================================================================
    local headAttachPos, headAttachAng = LocalToWorld(Vector(0.8, 0, 9.2), Angle(Lerp(q, 0, -18), 0, -lean * 0.55), neckBasePos, neckBaseAng)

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

    DrawSculptMesh(meshes.Head, headAttachPos, headWorldAng)
    DrawSculptMesh(eyesClosed and meshes.EyesClosed or meshes.EyesOpen, headAttachPos, headWorldAng)

    local tongueAng = headWorldAng + Angle((happy and math.sin(now * 10) * 4.0 or 0) + breath * 1.4, 0, 0)
    DrawSculptMesh(meshes.Tongue, headAttachPos, tongueAng)

    -- Tall outward-tilted (~22°) concave wolf ears matching reference angle!
    local earPitch = Lerp(q, 0, -24) + (patting and -14 or 0) + (happy and 4 or 0)
    local earRoll  = patting and 14 or (q * 10)
    local earLPos, earLAng = LocalToWorld(Vector(AngelModel.EAR_X,  AngelModel.EAR_Y, AngelModel.EAR_Z), Angle(earPitch + flickL, -AngelModel.EAR_YAW, -AngelModel.EAR_ROLL - earRoll - flickL * 0.5), headAttachPos, headWorldAng)
    local earRPos, earRAng = LocalToWorld(Vector(AngelModel.EAR_X, -AngelModel.EAR_Y, AngelModel.EAR_Z), Angle(earPitch + flickR,  AngelModel.EAR_YAW,  AngelModel.EAR_ROLL + earRoll + flickR * 0.5), headAttachPos, headWorldAng)
    DrawSculptMesh(meshes.EarL, earLPos, earLAng)
    DrawSculptMesh(meshes.EarR, earRPos, earRAng)

    DrawSculptMesh(meshes.GlassFrame, headAttachPos, headWorldAng)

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
        local qShPitch  = math.sin(qfPhase) * 42 * moveAmt - 82
        local qElPitch  = math.max(0, -math.cos(qfPhase)) * 46 * moveAmt + 16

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

        local shPos, shAng = LocalToWorld(Vector(Lerp(q, 0.8, 1.8), side * Lerp(q, 8.2, 6.2), 7.8), Angle(shPitch, 0, shRoll), torsoPos, torsoAng)
        DrawSculptMesh(meshes.UpperArm, shPos, shAng, Vector(1, 1, 1.12))

        local elPos, elAng = LocalToWorld(Vector(0, 0, -10.8), Angle(elPitch, 0, -shRoll * 0.5), shPos, shAng)
        DrawSculptMesh(meshes.ForeArm, elPos, elAng, Vector(1, 1, 1.05))

        local handPos, handAng = LocalToWorld(Vector(0, 0, -10.2), Angle(Lerp(q, 72, 12), 0, 0), elPos, elAng)
        DrawSculptMesh(meshes.Paw, handPos, handAng, Vector(0.76, 0.76, 0.76))

        -- ---- HIND DIGITIGRADE WOLF LEGS ----
        local biHipPh   = ph + ((side == 1) and 0 or math.pi)
        local qhPhase   = ph * 1.15 + math.pi + ((side == 1) and 0.0 or 0.65)

        local biThPitch = -math.sin(biHipPh) * 30 * moveAmt - 14
        local biKnPitch = math.max(0, math.sin(biHipPh + 0.6)) * 42 * moveAmt + 28
        local biHkPitch = -28 - math.max(0, math.sin(biHipPh + 0.6)) * 22 * moveAmt

        if sit > 0.05 and q < 0.25 then
            biThPitch = Lerp(sit, biThPitch, -78)
            biKnPitch = Lerp(sit, biKnPitch, 74)
            biHkPitch = Lerp(sit, biHkPitch, -64)
        end

        local qThPitch  = math.sin(qhPhase) * 44 * moveAmt - 96
        local qKnPitch  = 42 + math.max(0, math.cos(qhPhase)) * 38 * moveAmt
        local qHkPitch  = -38 - math.max(0, math.cos(qhPhase)) * 24 * moveAmt

        local thPitch   = Lerp(q, biThPitch, qThPitch)
        local knPitch   = Lerp(q, biKnPitch, qKnPitch)
        local hkPitch   = Lerp(q, biHkPitch, qHkPitch)

        local hipPos, hipAng = LocalToWorld(Vector(-0.4, side * 5.2, -9.2), Angle(thPitch, 0, side * 3), torsoPos, torsoAng)
        DrawSculptMesh(meshes.Thigh, hipPos, hipAng, Vector(1, 1, 1.18))

        if mcpdMode and side == -1 then
            local holPos, holAng = LocalToWorld(Vector(0, 0, -5.0), Angle(0, 0, 0), hipPos, hipAng)
            DrawSculptMesh(meshes.Holster, holPos, holAng)
        end

        local knPos, knAng = LocalToWorld(Vector(0, 0, -11.4), Angle(knPitch, 0, 0), hipPos, hipAng)
        DrawSculptMesh(meshes.Shin, knPos, knAng, Vector(1, 1, 0.96))

        local hkPos, hkAng = LocalToWorld(Vector(0, 0, -9.2), Angle(hkPitch, 0, 0), knPos, knAng)
        DrawSculptMesh(meshes.Hock, hkPos, hkAng, Vector(1, 1, 0.62))

        local pawPos, _ = LocalToWorld(Vector(0, 0, -5.8), Angle(0, 0, 0), hkPos, hkAng)
        local pawPitch = Lerp(sit, -math.max(0, math.sin(biHipPh)) * 14 * moveAmt * (1 - q), -8)
        DrawSculptMesh(meshes.Paw, pawPos, Angle(pawPitch, self.RenderYaw, 0), Vector(1.02, 0.96, 0.95))
    end

    -- ========================================================================
    -- 4. EXTRA-PLUSH FLOWING WOLF TAIL
    -- ========================================================================
    local wagSpeed = (patting or happy) and 13.5 or (spd > 10 and 8.5 or 3.6)
    local wagAmp   = (patting or happy) and 22.0 or (spd > 10 and 12.0 or 8.5)
    local tPos, tAng = LocalToWorld(Vector(-4.6, 0, -8.5), Angle(Lerp(q, -22 + sit * 30, -58), math.sin(now * wagSpeed) * wagAmp - lean * 1.1, 0), torsoPos, torsoAng)

    local tailSegs = {
        { m = meshes.TailBase, sc = Vector(1.0, 1.0, 1.0), dp = -8,  lag = 0.0 },
        { m = meshes.TailMid,  sc = Vector(1.0, 1.0, 1.0), dp = -10, lag = 0.55 },
        { m = meshes.TailMid,  sc = Vector(1.0, 1.06, 1.06), dp = -8, lag = 1.10 },
        { m = meshes.TailMid,  sc = Vector(0.95, 0.98, 0.98), dp = -4, lag = 1.65 },
        { m = meshes.TailTip,  sc = Vector(1.14, 1.04, 1.04), dp =  4, lag = 2.20 },
    }
    for _, ts in ipairs(tailSegs) do
        local segYaw = math.sin(now * wagSpeed - ts.lag) * (wagAmp * 0.65)
        tAng = tAng + Angle(ts.dp * (1 - q * 0.55), segYaw * 0.35, 0)
        DrawSculptMesh(ts.m, tPos, tAng, ts.sc)
        tPos = tPos - tAng:Forward() * 5.2
    end

    -- ========================================================================
    -- 5. SCULPTED MCPD K-9 TACTICAL VEST & CRISP "MCPD" LETTERING!
    -- ========================================================================
    if mcpdMode then
        DrawSculptMesh(meshes.Vest, torsoPos, torsoAng)

        render.SetColorModulation(1, 1, 1)
        local frontPos, frontAng = LocalToWorld(Vector(7.25, 0, 1.8), Angle(0, 90, 90), torsoPos, torsoAng)
        cam.Start3D2D(frontPos, frontAng, 0.095)
            draw.SimpleText("MCPD", "TBMG_Angel_VestFont", 0, 0, Color(242, 248, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        cam.End3D2D()

        local backPos, backAng = LocalToWorld(Vector(-7.15, 0, 1.8), Angle(0, -90, 90), torsoPos, torsoAng)
        cam.Start3D2D(backPos, backAng, 0.105)
            draw.SimpleText("MCPD", "TBMG_Angel_VestFont", 0, 0, Color(242, 248, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        cam.End3D2D()
        render.SetColorModulation(lr, lg, lb)
    end

    -- ========================================================================
    -- 6. TRANSLUCENT GLASS LENSES
    -- ========================================================================
    render.SetColorModulation(1, 1, 1)
    DrawSculptMesh(meshes.GlassLens, headAttachPos, headWorldAng, nil, AngelGlassMat)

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
                local mPos, mAng = LocalToWorld(Vector(AngelModel.MOUTH_HOLD[1], AngelModel.MOUTH_HOLD[2], AngelModel.MOUTH_HOLD[3]), Angle(0, 90, 0), headAttachPos, headWorldAng)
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

    local headThresh = angel:GetPos().z + (angel:GetIsQuadruped() and 24 or 46)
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
