--[[===========================================================================
    TBMG Emergency Services — Client 3D Cosmetics & Pressurized Water Hose
    ---------------------------------------------------------------------------
    Verified HL2 Citizen Bone Axes (same as cl_tbmg_civilians.lua):
      • ValveBiped.Bip01_Head1  : +X = up, -Y = front face, +Y = back of head
      • ValveBiped.Bip01_Spine2 : +X = up, +Y = chest front, -Y = back
    Renders:
      • EMS Paramedic: Red-Cross Trauma Backpack + Hi-Vis EMT Vest Stripes
      • Firefighter:   Rounded Yellow/Red Firefighter Helmet + SCBA Air Tank +
                       Reflective Lime-Yellow Turnout Stripes + Pressurized
                       Animated Water Stream & Mist Spray when extinguishing!
===========================================================================--]]

if not CLIENT then return end

local WhiteMat = Material("models/debug/debugwhite")
local BeamMat  = Material("trails/laser")
local GlowMat  = Material("sprites/light_glow02_add")

local SharedCube = nil
local SharedDome = nil

local function EnsureAssets()
    if not IsValid(SharedCube) then
        SharedCube = ClientsideModel("models/hunter/blocks/cube025x025x025.mdl", RENDERGROUP_OPAQUE)
        if IsValid(SharedCube) then
            SharedCube:SetNoDraw(true)
            SharedCube:SetMaterial("models/debug/debugwhite")
        end
    end
    if not IsValid(SharedDome) then
        SharedDome = ClientsideModel("models/hunter/misc/sphere025x025.mdl", RENDERGROUP_OPAQUE)
        if IsValid(SharedDome) then
            SharedDome:SetNoDraw(true)
            SharedDome:SetMaterial("models/debug/debugwhite")
        end
    end
end

local function DrawBonePiece(mdl, bonePos, boneAng, localPos, localAng, scaleVec, r, g, b)
    if not IsValid(mdl) then return end
    local wPos, wAng = LocalToWorld(localPos, localAng, bonePos, boneAng)
    local m = Matrix()
    m:Scale(scaleVec)
    mdl:SetPos(wPos)
    mdl:SetAngles(wAng)
    mdl:EnableMatrix("RenderMultiply", m)
    render.SetColorModulation(r, g, b)
    mdl:DrawModel()
end

local function DrawParamedicGear(ent)
    local sp2 = ent:LookupBone("ValveBiped.Bip01_Spine2")
    if not sp2 then return end
    local sm = ent:GetBoneMatrix(sp2)
    if not sm or sm:GetTranslation():LengthSqr() <= 1 then return end

    local p, a = sm:GetTranslation(), sm:GetAngles()
    local ang0 = Angle(0, 0, 0)

    render.MaterialOverride(WhiteMat)
    -- Red Emergency Medical Trauma Backpack (-Y = back of Spine2!)
    DrawBonePiece(SharedCube, p, a, Vector(1.2, -7.8, 0), ang0, Vector(1.10, 0.56, 0.96), 0.86, 0.12, 0.14)
    -- White medical panel + crisp Red Cross on back of pack
    DrawBonePiece(SharedCube, p, a, Vector(1.4, -11.2, 0), ang0, Vector(0.62, 0.08, 0.62), 0.96, 0.97, 1.00)
    DrawBonePiece(SharedCube, p, a, Vector(1.4, -11.7, 0), ang0, Vector(0.44, 0.08, 0.16), 0.88, 0.10, 0.12)
    DrawBonePiece(SharedCube, p, a, Vector(1.4, -11.7, 0), ang0, Vector(0.16, 0.08, 0.44), 0.88, 0.10, 0.12)
    -- Hi-Vis EMT Reflective Chest & Back Stripes (+Y = front chest!)
    DrawBonePiece(SharedCube, p, a, Vector(2.4,  5.6, 0), ang0, Vector(0.10, 0.06, 0.88), 0.86, 0.98, 0.22)
    DrawBonePiece(SharedCube, p, a, Vector(-0.8, 5.6, 0), ang0, Vector(0.10, 0.06, 0.88), 0.86, 0.98, 0.22)
    render.SetColorModulation(1, 1, 1)
    render.MaterialOverride(nil)
end

local function DrawFirefighterGear(ent)
    local ang0 = Angle(0, 0, 0)
    render.MaterialOverride(WhiteMat)

    -- 1. Classic Rounded Yellow Firefighter Helmet with Rear Neck Guard & Red Front Shield!
    --    (`Head1`: +X = up, -Y = front face, +Y = back of head!)
    local headIdx = ent:LookupBone("ValveBiped.Bip01_Head1")
    if headIdx then
        local hm = ent:GetBoneMatrix(headIdx)
        if hm and hm:GetTranslation():LengthSqr() > 1 then
            local hPos, hAng = hm:GetTranslation(), hm:GetAngles()
            -- Rounded Safety-Yellow Helmet Dome
            DrawBonePiece(SharedDome, hPos, hAng, Vector(4.8, 0.2, 0), ang0, Vector(0.78, 1.00, 0.98), 0.98, 0.80, 0.06)
            -- Top structural fire-helmet ridge crest
            DrawBonePiece(SharedCube, hPos, hAng, Vector(7.4, 0.3, 0), ang0, Vector(0.18, 0.72, 0.18), 0.98, 0.82, 0.10)
            -- Wide protective helmet brim (extended longer toward +Y back of neck!)
            DrawBonePiece(SharedCube, hPos, hAng, Vector(3.0, 1.4, 0), ang0, Vector(0.08, 1.32, 1.04), 0.94, 0.75, 0.05)
            -- Red Front Leather Fire Shield Emblem (-Y = front!)
            DrawBonePiece(SharedCube, hPos, hAng, Vector(5.3, -5.2, 0), ang0, Vector(0.36, 0.09, 0.34), 0.86, 0.10, 0.10)
        end
    end

    -- 2. SCBA Yellow Air Cylinder + Reflective Turnout Coat Stripes
    --    (`Spine2`: +X = up, +Y = chest front, -Y = back!)
    local sp2 = ent:LookupBone("ValveBiped.Bip01_Spine2")
    if sp2 then
        local sm = ent:GetBoneMatrix(sp2)
        if sm and sm:GetTranslation():LengthSqr() > 1 then
            local p, a = sm:GetTranslation(), sm:GetAngles()
            -- Yellow SCBA breathing tank on back (-Y)
            DrawBonePiece(SharedCube, p, a, Vector(0.8, -8.2, 0), ang0, Vector(1.28, 0.50, 0.50), 0.96, 0.78, 0.08)
            DrawBonePiece(SharedCube, p, a, Vector(8.2, -8.2, 0), ang0, Vector(0.20, 0.22, 0.22), 0.74, 0.76, 0.80)
            DrawBonePiece(SharedCube, p, a, Vector(0.8, -8.8, 0), ang0, Vector(0.22, 0.56, 0.56), 0.12, 0.13, 0.15)
            -- High-visibility Lime-Yellow Reflective Turnout Coat Bands (Front & Back!)
            DrawBonePiece(SharedCube, p, a, Vector(2.4,  5.8, 0), ang0, Vector(0.14, 0.07, 0.96), 0.88, 0.98, 0.18)
            DrawBonePiece(SharedCube, p, a, Vector(-1.2, 5.8, 0), ang0, Vector(0.14, 0.07, 0.96), 0.88, 0.98, 0.18)
            DrawBonePiece(SharedCube, p, a, Vector(-1.2, -5.8, 0), ang0, Vector(0.14, 0.07, 0.94), 0.88, 0.98, 0.18)
        end
    end

    render.SetColorModulation(1, 1, 1)
    render.MaterialOverride(nil)
end

local function DrawFirefighterWaterStream(ent)
    if not ent:GetNWBool("TBMG_SprayingWater", false) then return end
    local target = ent:GetNWVector("TBMG_WaterTarget", vector_origin)
    if target == vector_origin then return end

    local startPos = ent:GetPos() + Vector(0, 0, 44) + ent:GetForward() * 20
    local handIdx = ent:LookupBone("ValveBiped.Bip01_R_Hand")
    if handIdx then
        local hMat = ent:GetBoneMatrix(handIdx)
        if hMat and hMat:GetTranslation():LengthSqr() > 1 then
            startPos = hMat:GetTranslation() + ent:GetForward() * 8
        end
    end

    local now  = CurTime()
    local segs = 10
    render.SetMaterial(BeamMat)
    render.StartBeam(segs + 1)
    for i = 0, segs do
        local frac = i / segs
        local p = LerpVector(frac, startPos, target)
        p.z = p.z + math.sin(frac * math.pi) * 26
        local wobble = math.sin(now * 26 + frac * 9) * (2.5 * frac)
        p.x = p.x + wobble
        p.y = p.y - wobble * 0.6
        local width = Lerp(frac, 5.5, 19.0)
        local alpha = Lerp(frac, 235, 155)
        render.AddBeam(p, width, frac * 3 - now * 6.5, Color(165, 225, 255, alpha))
    end
    render.EndBeam()

    render.SetMaterial(GlowMat)
    local puff = 36 + math.sin(now * 18) * 10
    render.DrawSprite(target, puff, puff, Color(200, 238, 255, 165))
end

local function DrawCoronerOfficerGear(ent)
    local sp2 = ent:LookupBone("ValveBiped.Bip01_Spine2")
    if sp2 then
        local sm = ent:GetBoneMatrix(sp2)
        if sm and sm:GetTranslation():LengthSqr() > 1 then
            local p, a = sm:GetTranslation(), sm:GetAngles()
            local ang0 = Angle(0, 0, 0)
            render.MaterialOverride(WhiteMat)
            -- Gold/Amber Coroner Crime-Scene Chest & Back Vest Trim
            DrawBonePiece(SharedCube, p, a, Vector(2.4,  5.7, 0), ang0, Vector(0.11, 0.06, 0.90), 0.94, 0.76, 0.16)
            DrawBonePiece(SharedCube, p, a, Vector(2.4, -5.9, 0), ang0, Vector(0.14, 0.07, 0.92), 0.94, 0.76, 0.16)
            render.SetColorModulation(1, 1, 1)
            render.MaterialOverride(nil)
        end
    end
end

local function UpdateEmergencyHeadAndArmBones(ent, now)
    local headIdx = ent:LookupBone("ValveBiped.Bip01_Head1")
    local disUntil = ent:GetNWFloat("TBMG_DisappointedUntil", 0)
    local isKneeling = ent:GetNWBool("TBMG_MedicKneeling", false)

    if headIdx then
        if disUntil > now then
            -- Look slightly downward at the body + slow disappointed head shake!
            local shake = math.sin(now * 6.8) * 18
            ent:ManipulateBoneAngles(headIdx, Angle(0, shake, 22))
            ent.TBMG_HeadBoneMod = true
        elseif isKneeling then
            -- Look down toward the patient while kneeling & checking vitals
            ent:ManipulateBoneAngles(headIdx, Angle(0, 0, 24))
            ent.TBMG_HeadBoneMod = true
        elseif ent.TBMG_HeadBoneMod then
            ent:ManipulateBoneAngles(headIdx, Angle(0, 0, 0))
            ent.TBMG_HeadBoneMod = false
        end
    end

    -- Subtle CPR / vital-check arm movement while kneeling over a patient
    local rArm = ent:LookupBone("ValveBiped.Bip01_R_UpperArm")
    local lArm = ent:LookupBone("ValveBiped.Bip01_L_UpperArm")
    if rArm and lArm then
        if isKneeling then
            local pump = math.sin(now * 9.0) * 10
            ent:ManipulateBoneAngles(rArm, Angle(-12, 26 + pump, 8))
            ent:ManipulateBoneAngles(lArm, Angle( 12, 26 + pump, -8))
            ent.TBMG_ArmBoneMod = true
        elseif ent.TBMG_ArmBoneMod then
            ent:ManipulateBoneAngles(rArm, Angle(0, 0, 0))
            ent:ManipulateBoneAngles(lArm, Angle(0, 0, 0))
            ent.TBMG_ArmBoneMod = false
        end
    end
end

hook.Add("PostDrawOpaqueRenderables", "TBMG_EmergencyNPCGear", function(bDepth, bSkybox)
    if bSkybox then return end
    local now = CurTime()
    local anyFound = false
    for _, ent in ipairs(ents.FindByClass("npc_citizen")) do
        if IsValid(ent) and not ent:IsDormant() then
            UpdateEmergencyHeadAndArmBones(ent, now)
            if ent:GetNWBool("TBMG_IsEMSParamedic", false) or ent:GetNWBool("TBMG_IsFirefighter", false) then
                if not anyFound then
                    EnsureAssets()
                    anyFound = true
                end
                if ent:GetNWBool("TBMG_IsEMSParamedic", false) then
                    DrawParamedicGear(ent)
                else
                    DrawFirefighterGear(ent)
                end
            end
        end
    end
    for _, ent in ipairs(ents.FindByClass("npc_metropolice")) do
        if IsValid(ent) and not ent:IsDormant() then
            UpdateEmergencyHeadAndArmBones(ent, now)
            if ent:GetNWBool("TBMG_IsCoronerOfficer", false) then
                if not anyFound then
                    EnsureAssets()
                    anyFound = true
                end
                DrawCoronerOfficerGear(ent)
            end
        end
    end
end)

hook.Add("PostDrawTranslucentRenderables", "TBMG_FirefighterWaterStreams", function(bDepth, bSkybox)
    if bSkybox then return end
    for _, ent in ipairs(ents.FindByClass("npc_citizen")) do
        if IsValid(ent) and not ent:IsDormant() and ent:GetNWBool("TBMG_IsFirefighter", false) then
            DrawFirefighterWaterStream(ent)
        end
    end
end)
