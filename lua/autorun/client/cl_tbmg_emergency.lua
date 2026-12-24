--[[===========================================================================
    TBMG Emergency Services — Client 3D Cosmetics & Pressurized Water Hose
    ---------------------------------------------------------------------------
    Verified HL2 Citizen Bone Axes (same as cl_tbmg_civilians.lua):
      • ValveBiped.Bip01_Head1  : +X = up, -Y = front face, +Y = back of head
      • ValveBiped.Bip01_Spine2 : +X = up, +Y = chest front, -Y = back
    Renders:
      • EMS Paramedic and Firefighter gear: drawn by cl_tbmg_vest.lua
      • Firefighter:   pressurized animated water stream & mist when extinguishing
===========================================================================--]]

if not CLIENT then return end

local WhiteMat = Material("models/debug/debugwhite")
local BeamMat  = Material("trails/laser")
local GlowMat  = Material("sprites/light_glow02_add")

local SharedCube = nil

local function EnsureAssets()
    if not IsValid(SharedCube) then
        SharedCube = ClientsideModel("models/hunter/blocks/cube025x025x025.mdl", RENDERGROUP_OPAQUE)
        if IsValid(SharedCube) then
            SharedCube:SetNoDraw(true)
            SharedCube:SetMaterial("models/debug/debugwhite")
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

local function DrawFirefighterWaterStream(ent)
    if not (TBMG_SYNC and TBMG_SYNC.HasFlag(ent, TBMG_SYNC.F_SPRAYING_WATER)) then return end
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
    local S = TBMG_SYNC
    local headIdx = ent:LookupBone("ValveBiped.Bip01_Head1")
    local disUntil = ent:GetNWFloat("TBMG_DisappointedUntil", 0)
    local isKneeling = S and S.HasFlag(ent, S.F_MEDIC_KNEELING) or false

    if headIdx then
        if disUntil > now then
            -- Look slightly downward at the body + slow disappointed head shake!
            local shake = math.sin(now * 6.8) * 18
            ent:ManipulateBoneAngles(headIdx, Angle(0, shake, 22))
            ent.TBMG_HeadBoneMod = true
        elseif ent:GetNWFloat("TBMG_LookUntil", 0) > now then
            -- looking around the scene
            ent:ManipulateBoneAngles(headIdx, Angle(0, math.sin(now * 3.2) * 55, 0))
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
            -- hands still while checking breathing, pumping only during CPR
            local pump = (S and S.HasFlag(ent, S.F_MEDIC_CPR)) and math.sin(now * 11.5) * 14 or 0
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
    local S = TBMG_SYNC
    local now = CurTime()
    local anyFound = false
    for _, ent in ipairs(ents.FindByClass("npc_citizen")) do
        if IsValid(ent) and not ent:IsDormant() then
            UpdateEmergencyHeadAndArmBones(ent, now)
        end
    end
    for _, ent in ipairs(ents.FindByClass("npc_metropolice")) do
        if IsValid(ent) and not ent:IsDormant() then
            UpdateEmergencyHeadAndArmBones(ent, now)
            if S and S.HasFlag(ent, S.F_CORONER) then
                if not anyFound then
                    EnsureAssets()
                    anyFound = true
                end
                DrawCoronerOfficerGear(ent)
            end
        end
    end
end)

local cachedFirefighters = {}
local nextFirefighterScan = 0

hook.Add("PostDrawTranslucentRenderables", "TBMG_FirefighterWaterStreams", function(bDepth, bSkybox)
    if bSkybox then return end
    local S = TBMG_SYNC
    if not S then return end
    local now = CurTime()
    if now >= nextFirefighterScan then
        nextFirefighterScan = now + 0.25
        cachedFirefighters = {}
        for _, ent in ipairs(ents.FindByClass("npc_citizen")) do
            if IsValid(ent) and not ent:IsDormant() and S.HasFlag(ent, S.F_FIREFIGHTER) then
                cachedFirefighters[#cachedFirefighters + 1] = ent
            end
        end
    end
    for _, ent in ipairs(cachedFirefighters) do
        if IsValid(ent) and not ent:IsDormant() and S.HasFlag(ent, S.F_FIREFIGHTER) then
            DrawFirefighterWaterStream(ent)
        end
    end
end)
