--[[===========================================================================
    TBMG Automatic In-Engine 3D Spawnicon Studio
    ---------------------------------------------------------------------------
    Automatically captures REAL, accurate 3D in-game portraits for EVERY NPC,
    creature, vehicle, prop, and entity in "TbMg's Country Collection" using
    each entity's ACTUAL models, weapons, bone cosmetics, procedural `ENT:Draw`
    renderers, and `TBMG_JEEP_BODY` vehicle liveries!

    • ZERO manual screenshots needed from the player!
    • Renders offscreen to a 256x256 depth-buffered RenderTarget paced at
      1 icon every 2 frames so FPS stays completely smooth (no freezes!).
    • Saves crisp PNGs to `garrysmod/data/tbmg_live_icons/v<N>/<key>.png` so
      subsequent launches load instantly from disk cache!
    • Automatically hot-swaps every spawnmenu ContentIcon tile live (both
      `Q -> NPCs` and `Q -> Entities`, plus Spawnmenu Search!).
    • Run `tbmg_rebuild_icons` in console (or click "Rebuild Real 3D Icons"
      in Hold-C -> TBMG Settings) anytime to re-snap fresh portraits!
===========================================================================--]]

if not CLIENT then return end

TBMG_LIVE_ICONS = TBMG_LIVE_ICONS or {}

local STUDIO_VERSION  = 22
local ICON_SIZE       = 256
local FRAMES_PER_SNAP = 2
local CACHE_ROOT      = "tbmg_live_icons"
local META_FILE       = CACHE_ROOT .. "/active_gen.txt"

local WhiteMat    = Material("models/debug/debugwhite")
local MissingMat  = Material("debug/debugempty")
local VoidBlackMat = CreateMaterial("tbmg_studio_void_black_v1", "UnlitGeneric", {
    ["$basetexture"] = "color/black",
    ["$color2"]      = "[0 0 0]",
    ["$model"]       = 1,
    ["$nolod"]       = 1,
})

local StudioRT        = nil
local ActiveCacheDir  = CACHE_ROOT .. "/v" .. STUDIO_VERSION .. "_g1"
local ActiveGenNum    = 1
local MatCache        = {} -- [canonicalKey] = IMaterial
local MatPathCache    = {} -- [canonicalKey] = "data/..."
local TrackedIcons    = {} -- [canonicalKey] = { panel1, panel2, ... }
local CaptureQueue    = {} -- ordered list of canonical keys waiting to render
local QueuedSet       = {} -- [canonicalKey] = true
local CapturedSet     = {} -- [canonicalKey] = true
local FailedSet       = {} -- [canonicalKey] = true
local FrameTicker     = 0
local StudioReadyAt   = 0
local IsCapturing     = false

-- Reusable studio cosmetic prop pool (created lazily, never leaks!)
local PropPool = {}

local function SafeCreateClientModel(mdlPath, matOverride)
    if not isstring(mdlPath) or mdlPath == "" then return nil end
    util.PrecacheModel(mdlPath)
    local mdl = ClientsideModel(mdlPath, RENDERGROUP_OPAQUE)
    if not IsValid(mdl) then return nil end
    mdl:SetNoDraw(true)
    if matOverride and matOverride ~= "" then
        mdl:SetMaterial(matOverride)
    end
    return mdl
end

local function GetPoolModel(mdlPath, matOverride)
    local key = mdlPath .. "|" .. (matOverride or "")
    local mdl = PropPool[key]
    if not IsValid(mdl) then
        mdl = SafeCreateClientModel(mdlPath, matOverride)
        if IsValid(mdl) then
            PropPool[key] = mdl
        end
    end
    return IsValid(mdl) and mdl or nil
end

-- ============================================================================
-- PERSISTENT CACHE GENERATION DIRECTORY MANAGEMENT
-- ============================================================================

local function InitCacheDir()
    file.CreateDir(CACHE_ROOT)
    local saved = file.Read(META_FILE, "DATA")
    local ver, gen = nil, nil
    if saved then
        local vStr, gStr = string.match(saved, "^v(%d+)_g(%d+)")
        ver = tonumber(vStr)
        gen = tonumber(gStr)
    end
    if ver == STUDIO_VERSION and gen and gen >= 1 then
        ActiveGenNum = gen
    else
        ActiveGenNum = (gen or 0) + 1
        file.Write(META_FILE, "v" .. STUDIO_VERSION .. "_g" .. ActiveGenNum)
    end
    ActiveCacheDir = CACHE_ROOT .. "/v" .. STUDIO_VERSION .. "_g" .. ActiveGenNum
    file.CreateDir(ActiveCacheDir)
end

local function BumpCacheGeneration()
    -- Clean up PNGs in previous generation folder so data/ stays tidy
    if file.IsDir(ActiveCacheDir, "DATA") then
        local files = file.Find(ActiveCacheDir .. "/*.png", "DATA")
        for _, f in ipairs(files or {}) do
            file.Delete(ActiveCacheDir .. "/" .. f)
        end
    end
    ActiveGenNum = ActiveGenNum + 1
    file.Write(META_FILE, "v" .. STUDIO_VERSION .. "_g" .. ActiveGenNum)
    ActiveCacheDir = CACHE_ROOT .. "/v" .. STUDIO_VERSION .. "_g" .. ActiveGenNum
    file.CreateDir(ActiveCacheDir)
    MatCache     = {}
    MatPathCache = {}
    CapturedSet  = {}
    FailedSet    = {}
end

local function GetIconRelPath(canonKey)
    return ActiveCacheDir .. "/" .. canonKey .. ".png"
end

local function LoadDiskIconMaterial(canonKey)
    if MatCache[canonKey] and not MatCache[canonKey]:IsError() then
        return MatCache[canonKey], MatPathCache[canonKey]
    end
    local relPath = GetIconRelPath(canonKey)
    if not file.Exists(relPath, "DATA") then return nil, nil end

    local matPath = "data/" .. relPath
    local mat = Material(matPath, "smooth")
    if (not mat) or mat:IsError() then
        matPath = "../data/" .. relPath
        mat = Material(matPath, "smooth")
    end
    if mat and not mat:IsError() then
        MatCache[canonKey]     = mat
        MatPathCache[canonKey] = matPath
        CapturedSet[canonKey]  = true
        return mat, matPath
    end
    return nil, nil
end

-- ============================================================================
-- STUDIO PROXY ENTITY FACTORY (FOR DIRECT CALLS TO REAL `ENT:Draw()`!)
-- ============================================================================

local ProxyMT = {}
ProxyMT.__index = function(self, key)
    local m = rawget(ProxyMT, key)
    if m ~= nil then return m end

    -- Delegate to real scripted ENT table methods (e.g., DrawBox, EnsureModels, ComputeHeadPose)
    local entTbl = rawget(self, "_entTbl")
    if entTbl and entTbl[key] ~= nil then
        return entTbl[key]
    end

    -- Auto-answer NetworkVar getters (`GetBossHP`, `GetJawOpen`, `GetFurTheme`, etc.)
    if isstring(key) and string.StartWith(key, "Get") then
        local field = string.sub(key, 4)
        local nw = rawget(self, "_vars")
        if nw and nw[field] ~= nil then
            local val = nw[field]
            return function() return val end
        end
        return function() return 0 end
    end
    return nil
end

function ProxyMT:IsValid()        return true end
function ProxyMT:IsDormant()      return false end
function ProxyMT:EntIndex()       return rawget(self, "_entIdx") or 9001 end
function ProxyMT:GetPos()         return rawget(self, "_pos") end
function ProxyMT:GetAngles()      return rawget(self, "_ang") end
function ProxyMT:GetVelocity()    return Vector(0, 0, 0) end
function ProxyMT:GetColor()       return rawget(self, "_col") or Color(255, 255, 255, 255) end
function ProxyMT:GetModel()       return rawget(self, "_model") or "" end
function ProxyMT:GetClass()       return rawget(self, "_cls") or "" end
function ProxyMT:SetRenderBounds() end
function ProxyMT:SetRenderOrigin(v) rawset(self, "_renderOrigin", v) end

function ProxyMT:GetForward() return rawget(self, "_ang"):Forward() end
function ProxyMT:GetRight()   return rawget(self, "_ang"):Right() end
function ProxyMT:GetUp()      return rawget(self, "_ang"):Up() end

function ProxyMT:LocalToWorld(v)
    local p, _ = LocalToWorld(v, Angle(0, 0, 0), rawget(self, "_pos"), rawget(self, "_ang"))
    return p
end

function ProxyMT:LocalToWorldAngles(a)
    local _, ang = LocalToWorld(Vector(0, 0, 0), a, rawget(self, "_pos"), rawget(self, "_ang"))
    return ang
end

function ProxyMT:WorldSpaceCenter()
    return rawget(self, "_pos") + Vector(0, 0, 32)
end

function ProxyMT:GetNWBool(k, def)
    local t = rawget(self, "_nw")
    if t and t[k] ~= nil then return t[k] end
    return def or false
end

function ProxyMT:GetNWInt(k, def)
    local t = rawget(self, "_nw")
    if t and t[k] ~= nil then return t[k] end
    return def or 0
end

function ProxyMT:GetNWFloat(k, def)
    local t = rawget(self, "_nw")
    if t and t[k] ~= nil then return t[k] end
    return def or 0
end

function ProxyMT:GetNWString(k, def)
    local t = rawget(self, "_nw")
    if t and t[k] ~= nil then return t[k] end
    return def or ""
end

function ProxyMT:GetNWEntity(k, def)
    local t = rawget(self, "_nw")
    if t and t[k] ~= nil then return t[k] end
    return def or NULL
end

function ProxyMT:LookupAttachment(name)
    local bm = rawget(self, "_baseMdl")
    return IsValid(bm) and bm:LookupAttachment(name) or 0
end

function ProxyMT:GetAttachment(id)
    local bm = rawget(self, "_baseMdl")
    return IsValid(bm) and bm:GetAttachment(id) or nil
end

function ProxyMT:DrawModel()
    local bm = rawget(self, "_baseMdl")
    if not IsValid(bm) then return end
    bm:SetPos(rawget(self, "_renderOrigin") or rawget(self, "_pos"))
    bm:SetAngles(rawget(self, "_ang"))
    local col = rawget(self, "_col")
    if col and not rawget(self, "_skipColorMod") then
        render.SetColorModulation(col.r / 255, col.g / 255, col.b / 255)
    end
    bm:SetupBones()
    bm:DrawModel()
end

local function CleanupStudioProxy(proxy)
    if not proxy then return end
    local entTbl = rawget(proxy, "_entTbl")
    if entTbl and isfunction(entTbl.OnRemove) then
        pcall(entTbl.OnRemove, proxy)
    end
    local bm = rawget(proxy, "_baseMdl")
    if IsValid(bm) then bm:Remove() end

    -- Sweep any ClientsideModels created directly on the proxy table (including HeadModels tables!)
    for k, v in pairs(proxy) do
        if k ~= "_entTbl" and k ~= "_vars" and k ~= "_nw" then
            if IsEntity(v) and IsValid(v) then
                v:Remove()
            elseif istable(v) then
                for _, sub in pairs(v) do
                    if IsEntity(sub) and IsValid(sub) then
                        sub:Remove()
                    end
                end
            end
        end
    end
end

local function CreateStudioProxy(cls, pos, ang, opts)
    opts = opts or {}
    local stored = cls and scripted_ents.GetStored(cls)
    local entTbl = stored and stored.t or nil

    local proxy = {
        _cls          = cls or "",
        _entTbl       = entTbl,
        _pos          = pos,
        _ang          = ang or Angle(0, 0, 0),
        _col          = opts.color or Color(255, 255, 255, 255),
        _model        = opts.model or "",
        _vars         = opts.vars or {},
        _nw           = opts.nw or {},
        _entIdx       = opts.entIdx or 9001,
        _skipColorMod = opts.skipColorMod or false,
        DroolDrops    = {},
        DroolBeads    = {},
        SalivaSpray   = {},
        LastHeadPos   = {},
        LastAimDir    = {},
        LastEyePos    = {},
        HeadModels    = {},
        LastHeadSeqs  = { "", "", "" },
        LastHeadSeq   = "",
        ActiveBumps   = {},
        SeenBumpSeq   = 0,
        LastAimYaw    = 0,
        WasSpitting   = false,
        WalkPhase     = 0,
        Sparkles      = {},
        EyeWorldPos   = {},
        WheelSpinDeg  = 0,
        ClientSteer   = 0,
        NextDrool     = 0,
        NextSpark     = 0,
    }
    setmetatable(proxy, ProxyMT)

    if opts.model and opts.model ~= "" then
        local bm = SafeCreateClientModel(opts.model, opts.material)
        if IsValid(bm) then
            bm:SetPos(pos)
            bm:SetAngles(ang or Angle(0, 0, 0))
            if opts.scale then bm:SetModelScale(opts.scale, 0) end
            if opts.seq then
                local seq = bm:LookupSequence(opts.seq)
                if seq and seq >= 0 then
                    bm:ResetSequence(seq)
                    bm:SetCycle(opts.cycle or 0)
                end
            end
            bm:SetupBones()
            proxy._baseMdl = bm
        end
    end

    if opts.initFields then
        for k, v in pairs(opts.initFields) do
            proxy[k] = v
        end
    end

    return proxy
end

-- ============================================================================
-- HUMANOID NPC STUDIO HELPERS (EXACT BONE COSMETICS & WEAPONS — ZERO CRASH!)
-- ============================================================================

local function DrawBoneCube(bonePos, boneAng, lPos, lAng, scaleVec, r, g, b)
    local cube = GetPoolModel("models/hunter/blocks/cube025x025x025.mdl", "models/debug/debugwhite")
    if not cube then return end
    local wPos, wAng = LocalToWorld(lPos, lAng, bonePos, boneAng)
    cube:SetPos(wPos)
    cube:SetAngles(wAng)
    local m = Matrix()
    m:Scale(scaleVec)
    cube:EnableMatrix("RenderMultiply", m)
    render.MaterialOverride(WhiteMat)
    render.SetColorModulation(r, g, b)
    cube:DrawModel()
    render.SetColorModulation(1, 1, 1)
    render.MaterialOverride(nil)
end

local function DrawBoneSphere(bonePos, boneAng, lPos, lAng, scaleVec, r, g, b)
    local sph = GetPoolModel("models/hunter/misc/sphere025x025.mdl", "models/debug/debugwhite")
    if not sph then return end
    local wPos, wAng = LocalToWorld(lPos, lAng, bonePos, boneAng)
    sph:SetPos(wPos)
    sph:SetAngles(wAng)
    local m = Matrix()
    m:Scale(scaleVec)
    sph:EnableMatrix("RenderMultiply", m)
    render.MaterialOverride(WhiteMat)
    render.SetColorModulation(r, g, b)
    sph:DrawModel()
    render.SetColorModulation(1, 1, 1)
    render.MaterialOverride(nil)
end

local function DrawBoneProp(mdlPath, bonePos, boneAng, lPos, lAng, scaleVec, r, g, b, useWhiteMat)
    local mdl = GetPoolModel(mdlPath)
    if not mdl then return end
    local wPos, wAng = LocalToWorld(lPos, lAng, bonePos, boneAng)
    mdl:SetPos(wPos)
    mdl:SetAngles(wAng)
    local m = Matrix()
    m:Scale(scaleVec or Vector(1, 1, 1))
    mdl:EnableMatrix("RenderMultiply", m)
    render.MaterialOverride(useWhiteMat and WhiteMat or nil)
    render.SetColorModulation(r or 1, g or 1, b or 1)
    mdl:DrawModel()
    render.SetColorModulation(1, 1, 1)
    render.MaterialOverride(nil)
end

local function GetBoneTransform(mdl, boneName)
    local id = mdl:LookupBone(boneName)
    if not id then return nil, nil end
    local mat = mdl:GetBoneMatrix(id)
    if not mat then return nil, nil end
    local pos = mat:GetTranslation()
    if pos:LengthSqr() < 0.01 then return nil, nil end
    return pos, mat:GetAngles()
end

local function PickBestSequence(mdl, candidates)
    if not candidates then return end
    for _, name in ipairs(candidates) do
        local seq = mdl:LookupSequence(name)
        if seq and seq >= 0 then
            mdl:ResetSequence(seq)
            mdl:SetCycle(0.15)
            return
        end
    end
end

local function DrawHeldWeaponOnNPC(npcMdl, wepSpec)
    if not wepSpec or not wepSpec.model then return end
    local wep = GetPoolModel(wepSpec.model)
    if not wep then return end

    local attId = npcMdl:LookupAttachment("anim_attachment_RH")
    local pos, ang = nil, nil
    if attId and attId > 0 then
        local att = npcMdl:GetAttachment(attId)
        if att and att.Pos then
            pos, ang = att.Pos, att.Ang
        end
    end
    if not pos then
        pos, ang = GetBoneTransform(npcMdl, "ValveBiped.Bip01_R_Hand")
    end
    if not pos then return end

    local wPos, wAng = LocalToWorld(wepSpec.pos or Vector(0, 0, 0), wepSpec.ang or Angle(0, 0, 0), pos, ang)
    wep:SetPos(wPos)
    wep:SetAngles(wAng)
    local m = Matrix()
    local sc = wepSpec.scale or 1.0
    m:Scale(Vector(sc, sc, sc))
    wep:EnableMatrix("RenderMultiply", m)
    render.MaterialOverride(nil)
    render.SetColorModulation(1, 1, 1)
    wep:DrawModel()
end

local function DrawHumanoidCosmetics(npcMdl, origin, cosmeticType, extra)
    if not cosmeticType then return end

    if cosmeticType == "top_hat" then
        -- Father Brother's iconic Top Hat placed mathematically onto crown of skull!
        local hat = GetPoolModel("models/player/items/humans/top_hat.mdl")
        local hPos = GetBoneTransform(npcMdl, "ValveBiped.Bip01_Head1")
        if hat and hPos then
            local mn, mx = hat:GetModelBounds()
            local cx = (mn.x + mx.x) * 0.5
            local cy = (mn.y + mx.y) * 0.5
            hat:SetPos(hPos + Vector(-cx, -cy, 5.2 - mn.z))
            hat:SetAngles(Angle(0, 0, 0))
            local m = Matrix()
            m:Scale(Vector(1.06, 1.06, 1.06))
            hat:EnableMatrix("RenderMultiply", m)
            local c = extra and extra.hatColor or Color(255, 255, 255)
            render.MaterialOverride(nil)
            render.SetColorModulation(c.r / 255, c.g / 255, c.b / 255)
            hat:DrawModel()
            render.SetColorModulation(1, 1, 1)
        end

    elseif cosmeticType == "construction" then
        if TBMG_VEST then TBMG_VEST.Wear(npcMdl, "builder", GetBoneTransform, true) end

    elseif cosmeticType == "snitch_phone" then
        -- Exact Sketchy Snitch retro brick phone held up to his ear!
        local hPos, hAng = GetBoneTransform(npcMdl, "ValveBiped.Bip01_Head1")
        if hPos then
            DrawBoneCube(hPos, hAng, Vector(2.2, 1.5, -5.2), Angle(15, 0, 10), Vector(0.58, 0.24, 0.16), 0.18, 0.20, 0.24)
            -- Little antenna sticking up off the brick phone so it's unmistakable!
            DrawBoneCube(hPos, hAng, Vector(5.8, 1.8, -5.6), Angle(15, 0, 10), Vector(0.32, 0.04, 0.04), 0.12, 0.14, 0.16)
        end

    elseif cosmeticType == "gun_dealer_crate" then
        -- Small HL2 ammo crate right beside Normal Gun Dealer so he reads instantly as shopkeeper!
        local crate = GetPoolModel("models/items/ammocrate_smg1.mdl")
        if crate then
            crate:SetPos(origin + Vector(10, -20, 0))
            crate:SetAngles(Angle(0, 28, 0))
            local m = Matrix()
            m:Scale(Vector(0.55, 0.55, 0.55))
            crate:EnableMatrix("RenderMultiply", m)
            render.MaterialOverride(nil)
            render.SetColorModulation(1, 1, 1)
            crate:DrawModel()
        end

    elseif cosmeticType == "sketchy_cash" then
        -- Green GTA cash brick with white band in right hand for Sketchy Civilian!
        local hp, ha = GetBoneTransform(npcMdl, "ValveBiped.Bip01_R_Hand")
        if hp then
            DrawBoneCube(hp, ha, Vector(3.2, -1.2, 0.2), Angle(15, 25, 0), Vector(0.45, 0.24, 0.16), 0.16, 0.68, 0.26)
            DrawBoneCube(hp, ha, Vector(3.2, -1.2, 0.2), Angle(15, 25, 0), Vector(0.14, 0.27, 0.19), 0.96, 0.97, 0.95)
        end

    elseif cosmeticType == "rich_hat" then
        -- Classy Black Silk Top Hat with Gold Band on Rich Civilian!
        local hPos, hAng = GetBoneTransform(npcMdl, "ValveBiped.Bip01_Head1")
        if hPos then
            DrawBoneProp("models/props_c17/oildrum001.mdl", hPos, hAng, Vector(5.2, 0.2, 0), Angle(90, 0, 0), Vector(0.46, 0.46, 0.024), 0.08, 0.08, 0.11, "models/debug/debugwhite")
            DrawBoneProp("models/props_c17/oildrum001.mdl", hPos, hAng, Vector(5.6, 0.2, 0), Angle(90, 0, 0), Vector(0.31, 0.31, 0.22),  0.07, 0.07, 0.10, "models/debug/debugwhite")
            DrawBoneProp("models/props_c17/oildrum001.mdl", hPos, hAng, Vector(6.2, 0.2, 0), Angle(90, 0, 0), Vector(0.326, 0.326, 0.042), 0.98, 0.78, 0.14, "models/debug/debugwhite")
        end

    elseif cosmeticType == "mcpd_rank" then
        -- Waist Manhack (vest, badge & rank chevrons are baked on the texture)
        local wp, wa = GetBoneTransform(npcMdl, "ValveBiped.Bip01_Spine")
        if wp then DrawBoneProp("models/manhack.mdl", wp, wa, Vector(-1.8, 0.4, -7.8), Angle(0, 90, 0), Vector(0.34, 0.34, 0.34), 1, 1, 1) end

    elseif cosmeticType == "mcpd_juggernaut" then
        local sp, sa = GetBoneTransform(npcMdl, "ValveBiped.Bip01_Spine2")
        if sp then
            DrawBoneCube(sp, sa, Vector(2.2,  6.2, 0), Angle(0, 0, 0), Vector(1.15, 0.28, 1.12), 0.16, 0.19, 0.25)
            DrawBoneCube(sp, sa, Vector(1.8, -6.4, 0), Angle(0, 0, 0), Vector(1.10, 0.26, 1.08), 0.15, 0.18, 0.23)
        end
        for idxArm, armBoneName in ipairs({ "ValveBiped.Bip01_L_UpperArm", "ValveBiped.Bip01_R_UpperArm" }) do
            local aPos, aAng = GetBoneTransform(npcMdl, armBoneName)
            if aPos then
                DrawBoneCube(aPos, aAng, Vector(2.4, 0, 0), Angle(0, 0, 0), Vector(0.68, 0.72, 0.72), 0.18, 0.21, 0.28)
                if idxArm == 1 then
                    DrawBoneCube(aPos, aAng, Vector(0.6, 2.2,  3.6), Angle(0, 0, 0), Vector(0.26, 0.26, 0.26), 1.0, 0.10, 0.10)
                else
                    DrawBoneCube(aPos, aAng, Vector(0.6, 2.2, -3.6), Angle(0, 0, 0), Vector(0.26, 0.26, 0.26), 0.10, 0.35, 1.0)
                end
            end
        end

    elseif cosmeticType == "mcpd_swat" then
        if TBMG_VEST then TBMG_VEST.Wear(npcMdl, "swat", GetBoneTransform, true) end

    elseif cosmeticType == "mcpd_area_guard" then
        local wp, wa = GetBoneTransform(npcMdl, "ValveBiped.Bip01_Spine")
        if wp then DrawBoneProp("models/manhack.mdl", wp, wa, Vector(-1.8, 0.4, -7.8), Angle(0, 90, 0), Vector(0.34, 0.34, 0.34), 1, 1, 1) end
        for _, armBoneName in ipairs({ "ValveBiped.Bip01_L_UpperArm", "ValveBiped.Bip01_R_UpperArm" }) do
            local aPos, aAng = GetBoneTransform(npcMdl, armBoneName)
            if aPos then
                DrawBoneCube(aPos, aAng, Vector(3.2, 0, 0), Angle(0, 0, 0), Vector(0.14, 0.46, 0.46), 1.0, 0.76, 0.08)
                DrawBoneCube(aPos, aAng, Vector(4.6, 0, 0), Angle(0, 0, 0), Vector(0.06, 0.44, 0.44), 0.12, 0.12, 0.14)
            end
        end

    elseif cosmeticType == "civilian_gobbler" then
        local hPos, hAng = GetBoneTransform(npcMdl, "ValveBiped.Bip01_Head1")
        if hPos then
            local sc = (extra and extra.headScale) or 2.15
            local hUp    = hAng:Forward()
            local hFront = -hAng:Right()
            local mPos   = hPos + hFront * (4.3 * sc) + hUp * (1.2 * sc)
            local mAng   = hFront:Angle()
            local sph = SafeCreateClientModel("models/hunter/misc/sphere025x025.mdl")
            if IsValid(sph) then
                render.MaterialOverride(WhiteMat)
                local rimM = Matrix()
                rimM:Scale(Vector(0.28 * sc, 0.72 * sc, 0.86 * sc))
                sph:SetPos(mPos)
                sph:SetAngles(mAng)
                sph:EnableMatrix("RenderMultiply", rimM)
                render.SetColorModulation(0.58, 0.14, 0.16)
                sph:DrawModel()
                local pitM = Matrix()
                pitM:Scale(Vector(0.22 * sc, 0.56 * sc, 0.70 * sc))
                sph:SetPos(mPos + hFront * (0.45 * sc))
                sph:EnableMatrix("RenderMultiply", pitM)
                render.SetColorModulation(0.08, 0.02, 0.03)
                sph:DrawModel()
                render.SetColorModulation(1, 1, 1)
                render.MaterialOverride(nil)
                sph:Remove()
            end
        end

    elseif cosmeticType == "mcpd_undercover" then
        local tPos, tAng = GetBoneTransform(npcMdl, "ValveBiped.Bip01_R_Thigh")
        if tPos then
            DrawBoneCube(tPos, tAng, Vector(2.8, 0.2, -5.8), Angle(0, 0, 0), Vector(0.42, 0.24, 0.14), 0.09, 0.10, 0.12)
            DrawBoneProp("models/weapons/w_pistol.mdl", tPos, tAng, Vector(2.4, 0.2, -6.4), Angle(8, 0, -90), Vector(0.95, 0.95, 0.95), 0.78, 0.80, 0.84)
        end

    elseif cosmeticType == "mcpd_parking" then
        -- Parking vest is baked on the texture; draw only the handheld electronic ticket PDA
        local hp, ha = GetBoneTransform(npcMdl, "ValveBiped.Bip01_R_Hand")
        if hp then
            DrawBoneCube(hp, ha, Vector(3.4, -1.6, 0.4), Angle(15, 0, 0), Vector(0.42, 0.14, 0.28), 0.12, 0.14, 0.18)
            DrawBoneCube(hp, ha, Vector(3.6, -2.3, 0.4), Angle(15, 0, 0), Vector(0.28, 0.06, 0.20), 0.28, 0.78, 0.96)
        end

    elseif cosmeticType == "ems_paramedic" then
        if TBMG_VEST then TBMG_VEST.Wear(npcMdl, "ems", GetBoneTransform, true) end

    elseif cosmeticType == "firefighter" then
        if TBMG_EMERGENCY and TBMG_EMERGENCY.DressFirefighter then TBMG_EMERGENCY.DressFirefighter(npcMdl) end
        if TBMG_VEST then TBMG_VEST.Wear(npcMdl, "fire", GetBoneTransform, true) end

    elseif cosmeticType == "detective" then
        TBMG_DETECTIVE.Dress(npcMdl)          -- painted on: vest, belt, gun and badge
    end
end

-- ============================================================================
-- MASTER STUDIO CATALOG (ALL 53 UNIQUE REAL-3D PORTRAITS + ALIASES!)
-- ============================================================================

-- Entity-tab keys that share the exact same 3D render as an NPC-tab key:
local KEY_ALIASES = {
    ent_tbmg_van                = "tbmg_civilian_van",
    ent_tbmg_hotdog_stand       = "tbmg_hotdog_stand",
    ent_tbmg_atm                = "tbmg_bank_atm",
    ent_mcpd_terminal           = "tbmg_mcpd_terminal",
    ent_tbmg_truck_driver       = "tbmg_truck_driver",
    ent_tbmg_civilian_gobbler   = "tbmg_civilian_gobbler",
    ent_mcpd_swat_van           = "tbmg_mcpd_swat_van",
    ent_mcpd_semi               = "tbmg_mcpd_semi",
    ent_tbmg_ambulance          = "tbmg_ems_ambulance",
    ent_tbmg_firetruck          = "tbmg_fire_truck",
    ent_tbmg_coroner_van        = "tbmg_coroner_van",
    ent_tbmg_detective_car      = "tbmg_detective_car",
    ent_mcpd_apc                = "tbmg_mcpd_apc",
    ent_mcpd_chopper            = "tbmg_mcpd_chopper",
    ent_tbmg_furry              = "tbmg_furry",
    ent_tbmg_furry_hostile      = "tbmg_furry_hostile",
    ent_tbmg_headcrab_dumb      = "tbmg_headcrab_dumb",
    ent_tbmg_headcrab_smart     = "tbmg_headcrab_smart",
    ent_tbmg_normal_plant       = "tbmg_normal_plant",
    ent_tbmg_suspicious_plant   = "tbmg_suspicious_plant",
    ent_tbmg_suspicious_flower  = "tbmg_suspicious_flower",
    ent_tbmg_venus_flytrap      = "tbmg_venus_flytrap",
    ent_tbmg_highland_worm      = "tbmg_highland_worm",
    ent_tbmg_queen_bee          = "tbmg_queen_bee",
    ent_tbmg_killer_bee         = "tbmg_killer_bee",
    ent_tbmg_ouroboros          = "tbmg_ouroboros",
    ent_tbmg_delta              = "tbmg_delta",
    ent_tbmg_lambda             = "tbmg_lambda",
    ent_tbmg_worm               = "tbmg_worm",
    ent_tbmg_honey_worm         = "tbmg_honey_worm",
    ent_tbmg_honey_bee          = "tbmg_honey_bee",
    ent_tbmg_harpy              = "tbmg_harpy",
    ent_tbmg_queen_harpy        = "tbmg_queen_harpy",
    ent_tbmg_lamia              = "tbmg_lamia",
    ent_tbmg_lamia_mage         = "tbmg_lamia_mage",
    ent_tbmg_arachne            = "tbmg_arachne",
    ent_tbmg_lizardman          = "tbmg_lizardman",
    ent_tbmg_lizardman_general  = "tbmg_lizardman_general",
    ent_tbmg_salamander         = "tbmg_salamander",
    ent_tbmg_cybele             = "tbmg_cybele",
    ent_tbmg_dryad              = "tbmg_dryad",
    ent_tbmg_undine             = "tbmg_undine",
    ent_tbmg_hungry_housewife   = "tbmg_hungry_housewife",
    ent_zelda_dekulike          = "zelda_dekulike",
    ent_zelda_firebaba          = "zelda_firebaba",
    -- Q -> Vehicles tab aliases (all 17 TBMG vehicles)
    tbmg_veh_civilian_car       = "tbmg_civilian_car",
    tbmg_veh_civilian_van       = "tbmg_civilian_van",
    tbmg_veh_armored_truck      = "tbmg_armored_truck",
    tbmg_veh_armored_tbmg       = "tbmg_armored_tbmg",
    tbmg_veh_armored_blinks     = "tbmg_armored_blinks",
    tbmg_veh_armored_lumis      = "tbmg_armored_lumis",
    tbmg_veh_crown_civ          = "tbmg_crown_civ",
    tbmg_veh_charger            = "tbmg_charger_civ",
    tbmg_veh_f150               = "tbmg_f150",
    tbmg_veh_rancher            = "tbmg_rancher",
    tbmg_veh_taxi               = "tbmg_taxi",
    tbmg_veh_tanker             = "tbmg_tanker",
    tbmg_veh_truck_driver       = "tbmg_truck_driver",
    tbmg_veh_suspect_car        = "tbmg_fleeing_suspect_chase",
    tbmg_veh_ambulance          = "tbmg_ems_ambulance",
    tbmg_veh_firetruck          = "tbmg_fire_truck",
    tbmg_veh_coroner_van        = "tbmg_coroner_van",
    tbmg_veh_detective_car      = "tbmg_detective_car",
    tbmg_veh_mcpd_cruiser       = "tbmg_mcpd_patrol_cruiser",
    tbmg_veh_mcpd_crown_vic     = "tbmg_mcpd_crown_vic",
    tbmg_veh_mcpd_explorer      = "tbmg_mcpd_foot_explorer",
    tbmg_veh_mcpd_interceptor   = "tbmg_mcpd_interceptor",
    tbmg_veh_mcpd_pink_interceptor = "tbmg_mcpd_pink_interceptor",
    tbmg_veh_mcpd_parking       = "tbmg_mcpd_parking_car",
    tbmg_veh_mcpd_police_van    = "tbmg_mcpd_police_van",
    tbmg_veh_mcpd_swat_van      = "tbmg_mcpd_swat_van",
    tbmg_veh_mcpd_apc           = "tbmg_mcpd_apc",
    tbmg_veh_mcpd_semi          = "tbmg_mcpd_semi",
    weapon_mcpd_tablet          = "tbmg_mcpd_terminal",
}

local NPC_CAM_STD     = Vector(94, -42, 56)
local NPC_LOOK_STD    = Vector(0, 0, 44)
local NPC_CAM_FULL    = Vector(116, -50, 52)
local NPC_LOOK_FULL   = Vector(0, 0, 38)
local CAR_CAM_STD     = Vector(-224, 198, 96)
local CAR_LOOK_STD    = Vector(0, -4, 38)
local SUV_CAM_STD     = Vector(-242, 212, 108)
local SUV_LOOK_STD    = Vector(0, -4, 46)
local VAN_CAM_STD     = Vector(-256, 222, 116)
local VAN_LOOK_STD    = Vector(0, -4, 52)

local STUDIO_SPECS = {
    -- ========================================================================
    -- 1. FATHER BROTHER
    -- ========================================================================
    npc_grigori_brother = {
        kind = "humanoid",
        model = "models/monk.mdl",
        seqs = { "idle_angry_shotgun", "idle_shotgun", "idle_subtle", "idle1" },
        weapon = { model = "models/weapons/w_shotgun.mdl", pos = Vector(2, 0.5, 0), ang = Angle(0, 0, 0) },
        cosmetic = "top_hat",
        extra = { hatColor = Color(255, 255, 255) },
        camOffset = Vector(100, -44, 60),
        lookOffset = Vector(0, 0, 48),
        fov = 38,
        backdrop = "warm",
    },
    npc_grigori_brother_hostile = {
        kind = "humanoid",
        model = "models/monk.mdl",
        seqs = { "idle_angry_shotgun", "idle_shotgun", "idle_subtle", "idle1" },
        weapon = { model = "models/weapons/w_shotgun.mdl", pos = Vector(2, 0.5, 0), ang = Angle(0, 0, 0) },
        cosmetic = "top_hat",
        extra = { hatColor = Color(215, 110, 110) },
        camOffset = Vector(100, -44, 60),
        lookOffset = Vector(0, 0, 48),
        fov = 38,
        backdrop = "crimson",
    },

    -- ========================================================================
    -- 2. GUN DEALERS
    -- ========================================================================
    tbmg_gun_dealer = {
        kind = "humanoid",
        model = "models/humans/group01/male_04.mdl",
        seqs = { "idle_subtle", "lineidle01", "idle1" },
        weapon = { model = "models/weapons/w_pistol.mdl", pos = Vector(1, 0, 0), ang = Angle(0, 0, 0) },
        cosmetic = "gun_dealer_crate",
        camOffset = Vector(108, -48, 54),
        lookOffset = Vector(2, -5, 40),
        fov = 38,
        backdrop = "cool",
    },
    tbmg_sketchy_gun_dealer = {
        kind = "humanoid",
        model = "models/humans/group03/male_06.mdl",
        seqs = { "idle_angry_pistol", "idle_subtle", "idle1" },
        weapon = { model = "models/weapons/w_357.mdl", pos = Vector(1.5, 0, 0), ang = Angle(0, 0, 0) },
        camOffset = NPC_CAM_STD,
        lookOffset = NPC_LOOK_STD,
        fov = 38,
        backdrop = "crimson",
    },
    tbmg_shop_dealer = {
        kind = "humanoid",
        model = "models/humans/group01/male_04.mdl",
        seqs = { "idle_subtle", "lineidle02", "idle1" },
        camOffset = NPC_CAM_STD,
        lookOffset = NPC_LOOK_STD,
        fov = 38,
        backdrop = "cool",
    },
    tbmg_computer_shop = {
        kind = "humanoid",
        model = "models/humans/group01/male_08.mdl",
        seqs = { "idle_subtle", "lineidle01", "idle1" },
        weapon = { model = "models/props_c17/computer01_keyboard.mdl", pos = Vector(6, 0, 2), ang = Angle(15, 90, 0), scale = 0.72 },
        camOffset = NPC_CAM_STD,
        lookOffset = NPC_LOOK_STD,
        fov = 38,
        backdrop = "cool",
    },
    tbmg_detonate_shop = {
        kind = "humanoid",
        model = "models/humans/group01/male_03.mdl",
        seqs = { "idle_subtle", "lineidle03", "idle1" },
        weapon = { model = "models/weapons/w_slam.mdl", pos = Vector(2, 0, 0), ang = Angle(0, 0, 0) },
        camOffset = NPC_CAM_STD,
        lookOffset = NPC_LOOK_STD,
        fov = 38,
        backdrop = "warm",
    },
    tbmg_sketchy_shop = {
        kind = "humanoid",
        model = "models/humans/group03/male_09.mdl",
        seqs = { "idle_subtle", "lineidle02", "idle1" },
        weapon = { model = "models/weapons/w_slam.mdl", pos = Vector(2, 0, 0), ang = Angle(0, 0, 0) },
        camOffset = NPC_CAM_STD,
        lookOffset = NPC_LOOK_STD,
        fov = 38,
        backdrop = "crimson",
    },

    -- ========================================================================
    -- 3. CIVILIANS & STREET PROPS
    -- ========================================================================
    tbmg_regular_civilian = {
        kind = "humanoid",
        model = "models/humans/group01/male_07.mdl",
        seqs = { "idle_subtle", "lineidle02", "idle1" },
        camOffset = NPC_CAM_STD,
        lookOffset = NPC_LOOK_STD,
        fov = 38,
        backdrop = "slate",
    },
    tbmg_rich_civilian = {
        kind = "humanoid",
        model = "models/humans/group01/male_07.mdl",
        seqs = { "idle_subtle", "lineidle02", "idle1" },
        cosmetic = "rich_hat",
        camOffset = Vector(98, -44, 58),
        lookOffset = Vector(0, 0, 48),
        fov = 38,
        backdrop = "warm",
    },
    tbmg_construction_worker = {
        kind = "humanoid",
        model = "models/humans/group01/male_02.mdl",
        seqs = { "idle_subtle", "lineidle01", "idle1" },
        cosmetic = "construction",
        camOffset = Vector(98, -44, 58),
        lookOffset = Vector(0, 0, 46),
        fov = 38,
        backdrop = "warm",
    },
    tbmg_sketchy_civilian = {
        kind = "humanoid",
        model = "models/humans/group01/male_09.mdl",
        seqs = { "idle_subtle", "lineidle03", "idle1" },
        cosmetic = "sketchy_cash",
        camOffset = Vector(96, -44, 54),
        lookOffset = Vector(0, 0, 42),
        fov = 38,
        backdrop = "emerald",
    },
    tbmg_sketchy_snitch = {
        kind = "humanoid",
        model = "models/humans/group01/male_05.mdl",
        seqs = { "idle_subtle", "lineidle01", "idle1" },
        cosmetic = "snitch_phone",
        camOffset = Vector(84, -44, 60),
        lookOffset = Vector(0, -2, 50),
        fov = 36,
        backdrop = "slate",
    },
    tbmg_criminal = {
        kind = "humanoid",
        model = "models/humans/group03/male_04.mdl",
        seqs = { "Crouch_idleD", "crouch_idle_all", "idle_subtle", "idle1" },
        weapon = { model = "models/weapons/w_crowbar.mdl", pos = Vector(0, 0, 0), ang = Angle(0, 0, 0) },
        camOffset = Vector(92, -46, 44),
        lookOffset = Vector(0, 0, 32),
        fov = 38,
        backdrop = "crimson",
    },
    tbmg_rpg_gang = {
        kind = "humanoid",
        model = "models/humans/group03/male_03.mdl",
        seqs = { "idle_rpg", "idle_rpg_relaxed", "idle_angry_rpg", "idle_subtle" },
        weapon = { model = "models/weapons/w_rocket_launcher.mdl", pos = Vector(0, 0, 0), ang = Angle(0, 0, 0) },
        camOffset = Vector(110, -52, 56),
        lookOffset = Vector(4, 0, 44),
        fov = 39,
        backdrop = "warm",
    },
    tbmg_civilian_car = {
        kind = "jeep",
        variant = "civilian",
        color = Color(195, 42, 42),
        driverModel = "models/player/group01/male_07.mdl",
        siren = false,
        camOffset = CAR_CAM_STD,
        lookOffset = CAR_LOOK_STD,
        fov = 39,
        backdrop = "slate",
    },
    tbmg_crown_civ = {
        kind = "jeep",
        variant = "crown_civ",
        color = Color(118, 22, 30),
        driverModel = "models/player/group01/male_04.mdl",
        siren = false,
        camOffset = CAR_CAM_STD,
        lookOffset = CAR_LOOK_STD,
        fov = 39,
        backdrop = "slate",
    },
    tbmg_taxi = {
        kind = "jeep",
        variant = "taxi",
        color = Color(245, 186, 14),
        driverModel = "models/player/group01/male_05.mdl",
        siren = false,
        camOffset = CAR_CAM_STD,
        lookOffset = CAR_LOOK_STD,
        fov = 39,
        backdrop = "slate",
    },
    tbmg_tanker = {
        kind = "civilian_semi",
        extra = { peaceful = true, tanker = true },
        camOffset = Vector(398, 336, 166),
        lookOffset = Vector(-30, 0, 74),
        fov = 44,
        backdrop = "cool",
    },
    tbmg_charger_civ = {
        kind = "jeep",
        variant = "charger_civ",
        color = Color(22, 24, 28),
        driverModel = "models/player/group01/male_05.mdl",
        siren = false,
        camOffset = CAR_CAM_STD,
        lookOffset = CAR_LOOK_STD,
        fov = 39,
        backdrop = "slate",
    },
    tbmg_f150 = {
        kind = "jeep",
        variant = "f150",
        color = Color(28, 62, 124),
        driverModel = "models/player/group01/male_08.mdl",
        siren = false,
        camOffset = CAR_CAM_STD,
        lookOffset = CAR_LOOK_STD,
        fov = 39,
        backdrop = "slate",
    },
    tbmg_rancher = {
        kind = "jeep",
        variant = "rancher",
        color = Color(196, 108, 30),
        driverModel = "models/player/group01/male_03.mdl",
        siren = false,
        camOffset = CAR_CAM_STD,
        lookOffset = CAR_LOOK_STD,
        fov = 39,
        backdrop = "warm",
    },
    tbmg_civilian_van = {
        kind = "jeep",
        variant = "van",
        color = Color(58, 108, 178),
        driverModel = "models/player/group01/male_02.mdl",
        siren = false,
        camOffset = VAN_CAM_STD,
        lookOffset = VAN_LOOK_STD,
        fov = 40,
        backdrop = "slate",
    },
    tbmg_armored_truck = {
        kind = "jeep",
        variant = "armored_truck",
        color = Color(255, 255, 255),
        driverModel = "models/player/group01/male_07.mdl",
        siren = false,
        camOffset = VAN_CAM_STD * 1.3,
        lookOffset = VAN_LOOK_STD + Vector(0, 0, 8),
        fov = 40,
        backdrop = "slate",
    },
    tbmg_armored_lumis = {
        kind = "jeep",
        variant = "armored_lumis",
        color = Color(255, 255, 255),
        driverModel = "models/player/group01/male_07.mdl",
        siren = false,
        camOffset = VAN_CAM_STD * 1.3,
        lookOffset = VAN_LOOK_STD + Vector(0, 0, 8),
        fov = 40,
        backdrop = "slate",
    },
    tbmg_armored_blinks = {
        kind = "jeep",
        variant = "armored_blinks",
        color = Color(255, 255, 255),
        driverModel = "models/player/group01/male_07.mdl",
        siren = false,
        camOffset = VAN_CAM_STD * 1.3,
        lookOffset = VAN_LOOK_STD + Vector(0, 0, 8),
        fov = 40,
        backdrop = "slate",
    },
    tbmg_armored_tbmg = {
        kind = "jeep",
        variant = "armored_tbmg",
        color = Color(255, 255, 255),
        driverModel = "models/player/group01/male_07.mdl",
        siren = false,
        camOffset = VAN_CAM_STD * 1.3,
        lookOffset = VAN_LOOK_STD + Vector(0, 0, 8),
        fov = 40,
        backdrop = "slate",
    },
    tbmg_hotdog_stand = {
        kind = "hotdog_stand",
        camOffset = Vector(142, 218, 114),
        lookOffset = Vector(0, 0, 74),
        fov = 45,
        backdrop = "warm",
    },
    tbmg_bank_atm = {
        kind = "entity",
        cls = "ent_tbmg_atm",
        drawTranslucent = true,
        camOffset = Vector(118, -46, 62),
        lookOffset = Vector(4, 0, 44),
        fov = 39,
        backdrop = "cool",
    },
    tbmg_mcpd_terminal = {
        kind = "entity",
        cls = "ent_mcpd_terminal",
        drawTranslucent = true,
        camOffset = Vector(112, -48, 56),
        lookOffset = Vector(4, 0, 42),
        fov = 40,
        backdrop = "police",
    },
    tbmg_truck_driver = {
        kind = "civilian_semi",
        extra = { peaceful = false },
        camOffset = Vector(398, 336, 166),
        lookOffset = Vector(-30, 0, 74),
        fov = 44,
        backdrop = "warm",
    },
    tbmg_truck_driver_peaceful = {
        kind = "civilian_semi",
        extra = { peaceful = true },
        camOffset = Vector(398, 336, 166),
        lookOffset = Vector(-30, 0, 74),
        fov = 44,
        backdrop = "cool",
    },
    tbmg_civilian_gobbler = {
        kind = "humanoid",
        model = "models/humans/group01/male_07.mdl",
        seqs = { "idle_subtle", "idle1" },
        headScale = 2.15,
        cosmetic = "civilian_gobbler",
        extra = { headScale = 2.15 },
        camOffset = Vector(98, -44, 62),
        lookOffset = Vector(0, 0, 50),
        fov = 40,
        backdrop = "crimson",
    },

    -- ========================================================================
    -- 4. MCPD OFFICERS (RANKS 1-8)
    -- ========================================================================
    mcpd_officer = {
        kind = "humanoid",
        model = "models/police.mdl",
        seqs = { "batonidle1", "batonidle2", "idle_subtle", "idle1" },
        weapon = { model = "models/weapons/w_stunbaton.mdl", pos = Vector(0, 0, 0), ang = Angle(0, 0, 0) },
        cosmetic = "mcpd_rank",
        extra = { rank = 1, holdSMG = false },
        camOffset = NPC_CAM_STD,
        lookOffset = NPC_LOOK_STD,
        fov = 38,
        backdrop = "police",
    },
    mcpd_corporal = {
        kind = "humanoid",
        model = "models/police.mdl",
        seqs = { "pistolangryidle2", "idle_pistol", "batonidle1", "idle1" },
        weapon = { model = "models/weapons/w_pistol.mdl", pos = Vector(1, 0, 0), ang = Angle(0, 0, 0) },
        cosmetic = "mcpd_rank",
        extra = { rank = 2, holdSMG = false },
        camOffset = NPC_CAM_STD,
        lookOffset = NPC_LOOK_STD,
        fov = 38,
        backdrop = "police",
    },
    mcpd_sergeant = {
        kind = "humanoid",
        model = "models/police.mdl",
        seqs = { "pistolangryidle2", "idle_pistol_relaxed", "batonidle1", "idle1" },
        weapon = { model = "models/weapons/w_pistol.mdl", pos = Vector(1, 0, 0), ang = Angle(0, 0, 0) },
        cosmetic = "mcpd_rank",
        extra = { rank = 3 },
        camOffset = NPC_CAM_STD,
        lookOffset = NPC_LOOK_STD,
        fov = 38,
        backdrop = "police",
    },
    mcpd_juggernaut = {
        kind = "humanoid",
        model = "models/combine_super_soldier.mdl",
        color = Color(44, 50, 64),
        scale = 1.18,
        seqs = { "combatidle1_ar2", "idle1", "idle_unarmed" },
        weapon = { model = "models/weapons/w_irifle.mdl", pos = Vector(1, 0, 0), ang = Angle(0, 0, 0) },
        cosmetic = "mcpd_juggernaut",
        camOffset = Vector(114, -50, 68),
        lookOffset = Vector(0, 0, 52),
        fov = 39,
        backdrop = "steel",
    },
    mcpd_swat = {
        kind = "humanoid",
        model = "models/police.mdl",
        swatUniform = true,
        seqs = { "smg1angryidle1", "idle_smg1_relaxed", "batonidle1", "idle1" },
        weapon = { model = "models/weapons/w_smg1.mdl", pos = Vector(1, 0, 0), ang = Angle(0, 0, 0) },
        cosmetic = "mcpd_swat",
        camOffset = Vector(96, -42, 56),
        lookOffset = Vector(0, 0, 44),
        fov = 38,
        backdrop = "steel",
    },
    mcpd_area_guard = {
        kind = "humanoid",
        model = "models/police.mdl",
        seqs = { "batonidle2", "batonidle1", "idle1" },
        cosmetic = "mcpd_area_guard",
        camOffset = NPC_CAM_STD,
        lookOffset = NPC_LOOK_STD,
        fov = 38,
        backdrop = "police",
    },
    mcpd_undercover = {
        kind = "humanoid",
        model = "models/humans/group01/male_07.mdl",
        seqs = { "idle_subtle", "lineidle01", "idle1" },
        cosmetic = "mcpd_undercover",
        camOffset = NPC_CAM_FULL,
        lookOffset = NPC_LOOK_FULL,
        fov = 38,
        backdrop = "police",
    },
    mcpd_parking_officer = {
        kind = "humanoid",
        model = "models/police.mdl",
        seqs = { "batonidle2", "batonidle1", "idle1" },
        cosmetic = "mcpd_parking",
        camOffset = Vector(96, -44, 55),
        lookOffset = Vector(0, 0, 43),
        fov = 38,
        backdrop = "police",
    },

    -- ========================================================================
    -- 4B. MCPD VEHICLES (REAL NYPD-STYLE IN-GAME MODELS + 3D2D LIVERIES!)
    -- ========================================================================
    tbmg_mcpd_patrol_cruiser = {
        kind = "jeep",
        variant = "police",
        color = Color(255, 255, 255),
        driverModel = "models/player/police.mdl",
        siren = true,
        camOffset = CAR_CAM_STD,
        lookOffset = CAR_LOOK_STD,
        fov = 39,
        backdrop = "police",
    },
    tbmg_mcpd_crown_vic = {
        kind = "jeep",
        variant = "crown_vic",
        color = Color(255, 255, 255),
        driverModel = "models/player/police.mdl",
        siren = true,
        camOffset = CAR_CAM_STD,
        lookOffset = CAR_LOOK_STD,
        fov = 39,
        backdrop = "police",
    },
    tbmg_mcpd_foot_explorer = {
        kind = "jeep",
        variant = "foot_explorer",
        color = Color(255, 255, 255),
        driverModel = "models/player/police.mdl",
        siren = true,
        camOffset = SUV_CAM_STD,
        lookOffset = SUV_LOOK_STD,
        fov = 39,
        backdrop = "police",
    },
    tbmg_mcpd_interceptor = {
        kind = "jeep",
        variant = "interceptor",
        color = Color(255, 255, 255),
        driverModel = "models/player/police.mdl",
        siren = true,
        camOffset = CAR_CAM_STD,
        lookOffset = CAR_LOOK_STD,
        fov = 39,
        backdrop = "police",
    },
    tbmg_mcpd_pink_interceptor = {
        kind = "jeep",
        variant = "pink_interceptor",
        color = Color(245, 165, 202),
        driverModel = "models/player/police.mdl",
        siren = true,
        camOffset = CAR_CAM_STD,
        lookOffset = CAR_LOOK_STD,
        fov = 39,
        backdrop = "pink",
    },
    tbmg_mcpd_police_van = {
        kind = "jeep",
        variant = "police_van",
        color = Color(255, 255, 255),
        driverModel = "models/player/police.mdl",
        siren = true,
        camOffset = VAN_CAM_STD,
        lookOffset = VAN_LOOK_STD,
        fov = 40,
        backdrop = "police",
    },
    tbmg_mcpd_swat_van = {
        kind = "jeep",
        variant = "swat_van",
        color = Color(28, 30, 36),
        driverModel = "models/player/police.mdl",
        siren = true,
        camOffset = Vector(-258, 224, 120),
        lookOffset = Vector(0, -4, 56),
        fov = 40,
        backdrop = "light",
    },
    tbmg_mcpd_semi = {
        kind = "entity",
        cls = "ent_mcpd_semi",
        drawTranslucent = true,
        vars = { CabSpeed = 0, SteerAngle = 0.25, HornUntil = 0, SirenActive = true, DriverPresent = true, PursuitTarget = NULL },
        camOffset = Vector(288, 240, 126),
        lookOffset = Vector(16, 0, 74),
        fov = 41,
        backdrop = "police",
    },
    tbmg_mcpd_parking_car = {
        kind = "jeep",
        variant = "parking_enforce",
        color = Color(255, 255, 255),
        driverModel = "models/player/police.mdl",
        siren = true,
        camOffset = CAR_CAM_STD,
        lookOffset = CAR_LOOK_STD,
        fov = 39,
        backdrop = "police",
    },
    tbmg_mcpd_apc = {
        kind = "entity",
        cls = "ent_mcpd_apc",
        model = "models/combine_apc.mdl",
        drawTranslucent = true,
        vars = { SirenActive = true, PursuitTarget = NULL },
        camOffset = Vector(-235, 242, 124),
        lookOffset = Vector(0, 8, 56),
        fov = 40,
        backdrop = "police",
    },
    tbmg_mcpd_chopper = {
        kind = "entity",
        cls = "ent_mcpd_chopper",
        model = "models/combine_helicopter.mdl",
        seq = "idle",
        drawTranslucent = false,
        vars = { IsFiring = false, PursuitTarget = NULL, SpotlightTarget = Vector(0, 0, 0) },
        camOffset = Vector(315, -220, 96),
        lookOffset = Vector(10, 0, 12),
        fov = 42,
        backdrop = "police",
    },
    tbmg_fleeing_suspect_chase = {
        kind = "chase_duo",
        camOffset = Vector(-295, 232, 152),
        lookOffset = Vector(12, 4, 34),
        fov = 44,
        backdrop = "police",
    },

    -- ========================================================================
    -- 5. WILD CREATURES & ANOMALIES
    -- ========================================================================
    barnacle_hydra = {
        kind = "entity",
        cls = "ent_barnacle_hydra",
        drawTranslucent = true,
        vars = {
            BossHP = 10000, BossMaxHP = 10000, BossDead = false,
            HeadState1 = 0, HeadState2 = 0, HeadState3 = 0,
            HeadYaw1 = 26, HeadYaw2 = 0, HeadYaw3 = -26,
            HeadStart1 = 0, HeadStart2 = 0, HeadStart3 = 0,
            HeadSwallow1 = 0, HeadSwallow2 = 0, HeadSwallow3 = 0,
            HeadStrike1 = Vector(150, 0, 120), HeadStrike2 = Vector(150, 0, 120), HeadStrike3 = Vector(150, 0, 120),
            BellyFullness = 0.2, PunchFlinchEnd = 0, AcidWaveStart = 0, StomachEnt = NULL,
        },
        camOffset = Vector(405, -158, 195),
        lookOffset = Vector(0, 0, 110),
        fov = 46,
        backdrop = "emerald",
    },
    barnacle_plant = {
        kind = "entity",
        cls = "ent_barnacle_plant",
        drawTranslucent = true,
        vars = {
            PlantState = 0, StateStart = 0, AimYaw = 0,
            SwallowProgress = 0, PunchFlinchEnd = 0, BellyFullness = 0.15,
            StrikeTargetPos = Vector(120, 0, 70), StomachEnt = NULL,
        },
        camOffset = Vector(205, -100, 118),
        lookOffset = Vector(10, 0, 66),
        fov = 44,
        backdrop = "emerald",
    },
    barnacle_sand = {
        kind = "entity",
        cls = "ent_barnacle_sand",
        drawTranslucent = false,
        vars = { SandState = 1, EmergeFrac = 1.0, IsChewing = false, MouthOpen = 0.85 },
        camOffset = Vector(160, -76, 110),
        lookOffset = Vector(0, 0, 26),
        fov = 42,
        backdrop = "warm",
    },
    zelda_likelike = {
        kind = "entity",
        cls = "ent_zelda_likelike",
        drawTranslucent = false,
        vars = {
            LLState = 0, StateStart = 0, AimYaw = 0, ChewPulseEnd = 0,
            FlinchEnd = 0, IsVacuuming = false, TrappedVictim = NULL, VacuumTarget = NULL,
        },
        initFields = {
            NextLightCheck = CurTime() + 9999,
            CachedAmbLum   = 1.04,
        },
        camOffset = Vector(122, -56, 76),
        lookOffset = Vector(0, 0, 32),
        fov = 39,
        backdrop = "warm",
    },
    zelda_ceiling_likelike = {
        kind = "ceiling_likelike",
        camOffset = Vector(308, -132, 62),
        lookOffset = Vector(0, 0, 92),
        fov = 46,
        backdrop = "warm",
    },
    zelda_dekulike = {
        kind = "entity",
        cls = "ent_zelda_dekulike",
        drawTranslucent = false,
        vars = {
            DekuState = 1, StruggleCount = 0, StruggleNeeded = 10,
            LastBumpZone = 1, BumpSeq = 0, StateStart = 0,
            HeadExpand = 0.85, LastBumpTime = 0, FlinchEnd = 0,
            BombExplodeAt = 0, TrappedVictim = NULL,
        },
        initFields = {
            NextLightCheck = CurTime() + 9999,
            CachedAmbLum   = 1.05,
        },
        camOffset = Vector(136, -68, 128),
        lookOffset = Vector(0, 0, 38),
        fov = 44,
        backdrop = "warm",
    },
    zelda_firebaba = {
        kind = "entity",
        cls = "ent_zelda_firebaba",
        drawTranslucent = false,
        vars = {
            BabaState = 0, StruggleCount = 0, StruggleNeeded = 10,
            LastBumpZone = 1, BumpSeq = 0, StateStart = 0,
            AimYaw = 0, MouthOpen = 0.72, LastBumpTime = 0, FlinchEnd = 0,
            TrappedVictim = NULL, StrikePos = Vector(120, 0, 72),
        },
        initFields = {
            LastHeadPos    = Vector(52, 0, 88),
            NextLightCheck = CurTime() + 9999,
            CachedAmbLum   = 1.05,
        },
        camOffset = Vector(196, -92, 114),
        lookOffset = Vector(20, 0, 66),
        fov = 43,
        backdrop = "cool",
    },
    tbmg_headcrab_dumb = {
        kind = "entity",
        cls = "ent_tbmg_headcrab_dumb",
        model = "models/headcrabclassic.mdl",
        seq = "idle01",
        drawTranslucent = false,
        vars = { IsAirborneFail = false },
        camOffset = Vector(38, -20, 18),
        lookOffset = Vector(2, 0, 8),
        fov = 38,
        backdrop = "warm",
    },
    tbmg_headcrab_smart = {
        kind = "entity",
        cls = "ent_tbmg_headcrab_smart",
        model = "models/headcrabclassic.mdl",
        color = Color(195, 115, 110),
        seq = "idle01",
        drawTranslucent = false,
        vars = { HostEntity = NULL, BreakProgress = 0, BreakNeeded = 10, ZombieYaw = 0 },
        camOffset = Vector(38, -20, 18),
        lookOffset = Vector(2, 0, 8),
        fov = 38,
        backdrop = "crimson",
    },
    tbmg_normal_plant = {
        kind = "entity",
        cls = "ent_tbmg_normal_plant",
        model = "models/props_foliage/shrub_01a.mdl",
        skipColorMod = true,
        drawTranslucent = false,
        camOffset = Vector(122, -56, 58),
        lookOffset = Vector(0, 0, 30),
        fov = 40,
        backdrop = "emerald",
    },
    tbmg_suspicious_plant = {
        kind = "suspicious_plant",
        camOffset = Vector(122, -56, 58),
        lookOffset = Vector(0, 0, 32),
        fov = 40,
        backdrop = "emerald",
    },
    tbmg_suspicious_flower = {
        kind = "entity",
        cls = "ent_tbmg_suspicious_flower",
        drawTranslucent = false,
        vars = {
            IsTransformed = false, PlantState = 0, TransformFrac = 0.0,
            StateStart = 0, AimYaw = 0, PunchFlinchEnd = 0, StrikeTargetPos = Vector(80, 0, 40),
        },
        initFields = {
            NextLightCheck = CurTime() + 9999,
            CachedAmbLum   = 1.05,
        },
        camOffset = Vector(58, -26, 42),
        lookOffset = Vector(2, 0, 17),
        fov = 39,
        backdrop = "emerald",
    },
    tbmg_venus_flytrap = {
        kind = "venus_flytrap",
        camOffset = Vector(206, -96, 112),
        lookOffset = Vector(18, 0, 68),
        fov = 43,
        backdrop = "emerald",
    },
    tbmg_highland_worm = {
        kind = "simple_model",
        model = "models/tbmg/echidna/highland_worm.mdl",
        camOffset = Vector(430, -560, 265),
        lookOffset = Vector(-135, 0, 145),
        fov = 44,
        backdrop = "emerald",
    },
    tbmg_queen_bee = {
        kind = "simple_model",
        model = "models/tbmg/echidna/queen_bee.mdl",
        camOffset = Vector(145, -125, 86),
        lookOffset = Vector(-8, 0, 64),
        fov = 41,
        backdrop = "warm",
    },
    tbmg_killer_bee = {
        kind = "simple_model",
        model = "models/tbmg/echidna/killer_bee.mdl",
        camOffset = Vector(128, -98, 66),
        lookOffset = Vector(8, 0, 36),
        fov = 41,
        backdrop = "warm",
    },
    tbmg_ouroboros = {
        kind = "simple_model",
        model = "models/tbmg/echidna/ouroboros.mdl",
        camOffset = Vector(420, -330, 230),
        lookOffset = Vector(-95, 36, 115),
        fov = 44,
        backdrop = "cool",
    },
    tbmg_delta = {
        kind = "simple_model",
        model = "models/tbmg/echidna/delta.mdl",
        camOffset = Vector(62, -46, 28),
        lookOffset = Vector(0, 0, 14),
        fov = 40,
        backdrop = "warm",
    },
    tbmg_lambda = {
        kind = "simple_model",
        model = "models/tbmg/echidna/lambda.mdl",
        camOffset = Vector(64, -48, 30),
        lookOffset = Vector(2, 0, 16),
        fov = 40,
        backdrop = "cool",
    },
    tbmg_worm = {
        kind = "simple_model",
        model = "models/tbmg/echidna/worm.mdl",
        camOffset = Vector(118, -96, 62),
        lookOffset = Vector(0, 0, 38),
        fov = 41,
        backdrop = "warm",
    },
    tbmg_honey_worm = {
        kind = "simple_model",
        model = "models/tbmg/echidna/honey_worm.mdl",
        camOffset = Vector(82, -64, 34),
        lookOffset = Vector(0, 0, 15),
        fov = 40,
        backdrop = "warm",
    },
    tbmg_honey_bee = {
        kind = "simple_model",
        model = "models/tbmg/echidna/honey_bee.mdl",
        camOffset = Vector(68, -54, 42),
        lookOffset = Vector(-4, 0, 26),
        fov = 40,
        backdrop = "warm",
    },
    tbmg_harpy = {
        kind = "simple_model",
        model = "models/tbmg/echidna/harpy.mdl",
        camOffset = Vector(136, -96, 56),
        lookOffset = Vector(-4, 0, 32),
        fov = 42,
        backdrop = "cool",
    },
    tbmg_queen_harpy = {
        kind = "simple_model",
        model = "models/tbmg/echidna/queen_harpy.mdl",
        camOffset = Vector(182, -128, 74),
        lookOffset = Vector(-8, 0, 44),
        fov = 43,
        backdrop = "cool",
    },
    tbmg_lamia = {
        kind = "simple_model",
        model = "models/tbmg/echidna/lamia.mdl",
        camOffset = Vector(165, -210, 96),
        lookOffset = Vector(-58, 0, 42),
        fov = 43,
        backdrop = "emerald",
    },
    tbmg_lamia_mage = {
        kind = "simple_model",
        model = "models/tbmg/echidna/lamia_mage.mdl",
        camOffset = Vector(180, -228, 112),
        lookOffset = Vector(-62, 0, 50),
        fov = 43,
        backdrop = "cool",
    },
    tbmg_arachne = {
        kind = "simple_model",
        model = "models/tbmg/echidna/arachne.mdl",
        camOffset = Vector(136, -116, 72),
        lookOffset = Vector(-6, 0, 38),
        fov = 42,
        backdrop = "cool",
    },
    tbmg_lizardman = {
        kind = "simple_model",
        model = "models/tbmg/echidna/lizardman.mdl",
        camOffset = Vector(132, -106, 66),
        lookOffset = Vector(-10, 4, 38),
        fov = 41,
        backdrop = "emerald",
    },
    tbmg_lizardman_general = {
        kind = "simple_model",
        model = "models/tbmg/echidna/lizardman_general.mdl",
        camOffset = Vector(162, -130, 84),
        lookOffset = Vector(-12, 6, 48),
        fov = 42,
        backdrop = "warm",
    },
    tbmg_salamander = {
        kind = "simple_model",
        model = "models/tbmg/echidna/salamander.mdl",
        camOffset = Vector(162, -158, 66),
        lookOffset = Vector(-14, 0, 28),
        fov = 42,
        backdrop = "cool",
    },
    tbmg_hungry_housewife = {
        kind = "simple_model",
        model = "models/tbmg/housewife/hungry_housewife.mdl",
        camOffset = Vector(270, -145, 178),
        lookOffset = Vector(0, 0, 142),
        fov = 45,
        backdrop = "warm",
    },
    tbmg_cybele = {
        kind = "simple_model",
        model = "models/tbmg/echidna/cybele.mdl",
        camOffset = Vector(154, -124, 88),
        lookOffset = Vector(0, 0, 56),
        fov = 42,
        backdrop = "cool",
    },
    tbmg_dryad = {
        kind = "simple_model",
        model = "models/tbmg/echidna/dryad.mdl",
        camOffset = Vector(116, -92, 66),
        lookOffset = Vector(0, 0, 42),
        fov = 41,
        backdrop = "warm",
    },
    tbmg_undine = {
        kind = "simple_model",
        model = "models/tbmg/echidna/undine.mdl",
        camOffset = Vector(122, -96, 70),
        lookOffset = Vector(0, 0, 44),
        fov = 41,
        backdrop = "cool",
    },
    tbmg_furry = {
        kind = "entity",
        cls = "ent_tbmg_furry",
        drawTranslucent = false,
        vars = {
            FurTheme = 1, IsSitting = false, IsZoomies = false, IsFollowing = false,
            MoveSpeed = 0, HappyUntil = 0, PanicUntil = 0, HopStart = -99, SpinStart = -99,
        },
        camOffset = Vector(112, -48, 54),
        lookOffset = Vector(0, 0, 37),
        fov = 39,
        backdrop = "cool",
    },
    tbmg_furry_hostile = {
        kind = "entity",
        cls = "ent_tbmg_furry_hostile",
        drawTranslucent = false,
        vars = {
            MoveSpeed = 0, JawOpen = 0.65, BellyFullness = 0, LungeUntil = 0,
            PunchFlinchEnd = 0, IsChasing = false, StomachEnt = NULL, GrabbedPlayer = NULL,
            GrabStruggle = 0, GrabNeeded = 15,
        },
        camOffset = Vector(122, -52, 58),
        lookOffset = Vector(2, 0, 40),
        fov = 39,
        backdrop = "crimson",
    },
    tbmg_black_figure = {
        kind = "humanoid",
        model = "models/player/gman_high.mdl",
        seqs = { "idle_all_01", "idle_subtle", "idle" },
        materialOverride = VoidBlackMat,
        color = Color(0, 0, 0),
        camOffset = Vector(112, -48, 54),
        lookOffset = Vector(0, 0, 40),
        fov = 38,
        backdrop = "light",
    },
    tbmg_missing_figure = {
        kind = "humanoid",
        model = "models/player/gman_high.mdl",
        seqs = { "idle_all_01", "idle_subtle", "idle" },
        materialOverride = MissingMat,
        color = Color(255, 255, 255),
        camOffset = Vector(112, -48, 54),
        lookOffset = Vector(0, 0, 40),
        fov = 38,
        backdrop = "slate",
    },
    tbmg_the_g = {
        kind = "humanoid",
        model = "models/gman_high.mdl",
        seqs = { "idle_subtle", "idle", "tiefidget" },
        camOffset = Vector(90, -38, 58),
        lookOffset = Vector(0, 0, 46),
        fov = 37,
        backdrop = "cool",
    },

    -- ========================================================================
    -- BONUS ENTITIES-TAB EXCLUSIVES
    -- ========================================================================
    ent_tbmg_cash_drop = {
        kind = "entity",
        cls = "ent_tbmg_cash_drop",
        drawTranslucent = false,
        vars = { CashAmount = 250, DespawnTime = 0 },
        initFields = { Phase = 0.6 },
        camOffset = Vector(34, -22, 34),
        lookOffset = Vector(0, 0, 19),
        fov = 36,
        backdrop = "emerald",
    },
    ent_tbmg_hotdog = {
        kind = "simple_model",
        model = "models/food/hotdog.mdl",
        ang = Angle(14, 28, -10),
        camOffset = Vector(22, -14, 11),
        lookOffset = Vector(0, 0, 2),
        fov = 36,
        backdrop = "warm",
    },
    ent_mcpd_food = {
        kind = "simple_model",
        model = "models/props_junk/garbage_takeoutcarton001a.mdl",
        ang = Angle(0, 32, 0),
        camOffset = Vector(24, -14, 14),
        lookOffset = Vector(0, 0, 3),
        fov = 36,
        backdrop = "slate",
    },

    -- ========================================================================
    -- EMERGENCY SERVICES (EMS & FIRE) + CUSTOM TBMG FLAGPOLES
    -- ========================================================================
    tbmg_ems_paramedic = {
        kind = "humanoid",
        model = "models/humans/group03m/male_07.mdl",
        seqs = { "idle_subtle", "lineidle01", "idle1" },
        cosmetic = "ems_paramedic",
        camOffset = Vector(86, -38, 56),
        lookOffset = Vector(0, 0, 44),
        fov = 38,
        backdrop = "crimson",
    },
    tbmg_ems_ambulance = {
        kind = "jeep",
        variant = "ambulance",
        color = Color(246, 248, 252),
        driverModel = "models/player/group03m/male_02.mdl",
        siren = true,
        camOffset = Vector(235, 195, 108),
        lookOffset = Vector(0, -10, 48),
        fov = 40,
        backdrop = "crimson",
    },
    tbmg_firefighter = {
        kind = "humanoid",
        model = "models/humans/group03/male_04.mdl",
        seqs = { "idle_subtle", "lineidle01", "idle1" },
        cosmetic = "firefighter",
        camOffset = Vector(86, -38, 56),
        lookOffset = Vector(0, 0, 44),
        fov = 38,
        backdrop = "warm",
    },
    tbmg_detective = {
        kind = "humanoid",
        model = "models/humans/group01/male_07.mdl",
        seqs = { "idle_subtle", "lineidle01", "idle1" },
        cosmetic = "detective",
        camOffset = Vector(86, -38, 56),
        lookOffset = Vector(0, 0, 44),
        fov = 38,
        backdrop = "slate",
    },
    tbmg_detective_car = {
        kind = "jeep",
        variant = "detective_car",
        color = Color(236, 238, 240),
        driverModel = "models/player/group01/male_07.mdl",
        siren = true,
        camOffset = CAR_CAM_STD,
        lookOffset = CAR_LOOK_STD,
        fov = 39,
        backdrop = "slate",
    },
    tbmg_fire_truck = {
        kind = "jeep",
        variant = "fire_truck",
        color = Color(210, 22, 24),
        driverModel = "models/player/group03/male_04.mdl",
        siren = true,
        camOffset = Vector(242, 200, 112),
        lookOffset = Vector(0, -10, 50),
        fov = 40,
        backdrop = "warm",
    },
    tbmg_coroner_van = {
        kind = "jeep",
        variant = "coroner_van",
        color = Color(28, 32, 38),
        driverModel = "models/police.mdl",
        siren = true,
        camOffset = Vector(235, 195, 108),
        lookOffset = Vector(0, -10, 48),
        fov = 40,
        backdrop = "navy",
    },
    tbmg_coroner_officer = {
        kind = "humanoid",
        model = "models/police.mdl",
        seqs = { "idle_subtle", "batonidle1", "idle1" },
        camOffset = Vector(86, -38, 56),
        lookOffset = Vector(0, 0, 44),
        fov = 38,
        backdrop = "navy",
    },
    ent_tbmg_flag_country = {
        kind = "entity",
        cls = "ent_tbmg_flag_country",
        drawTranslucent = false,
        vars = { HalfMast = false },
        camOffset = Vector(56, -210, 170),
        lookOffset = Vector(46, 0, 148),
        fov = 46,
        backdrop = "cool",
    },
    ent_tbmg_flag_usa = {
        kind = "entity",
        cls = "ent_tbmg_flag_usa",
        drawTranslucent = false,
        vars = { HalfMast = false },
        camOffset = Vector(60, -218, 170),
        lookOffset = Vector(52, 0, 148),
        fov = 46,
        backdrop = "police",
    },
    weapon_mcpd_glock = {
        kind = "simple_model",
        model = "models/weapons/w_pistol.mdl",
        ang = Angle(0, 28, -8),
        color = Color(26, 28, 34),
        scale = 1.65,
        camOffset = Vector(6, -24, 5),
        lookOffset = Vector(2, 0, 2),
        fov = 38,
        backdrop = "police",
    },
    weapon_mcpd_scanner = {
        kind = "simple_model",
        model = "models/props_lab/reciever01d.mdl",
        ang = Angle(12, 34, 0),
        color = Color(255, 152, 36),
        scale = 1.15,
        camOffset = Vector(28, -26, 12),
        lookOffset = Vector(0, 0, 2),
        fov = 38,
        backdrop = "warm",
    },
}

local function ResolveCanonicalKey(spawnName)
    if not isstring(spawnName) or spawnName == "" then return nil end
    if STUDIO_SPECS[spawnName] then return spawnName end
    local alias = KEY_ALIASES[spawnName]
    if alias and STUDIO_SPECS[alias] then return alias end
    return nil
end

-- ============================================================================
-- 2D STUDIO BACKDROP PAINTER
-- ============================================================================

local BACKDROPS = {
    slate   = { top = Color(56, 66, 84),  bot = Color(24, 29, 38),  floor = Color(36, 42, 54) },
    police  = { top = Color(34, 58, 98),  bot = Color(16, 26, 46),  floor = Color(26, 40, 68) },
    cool    = { top = Color(38, 64, 88),  bot = Color(18, 28, 42),  floor = Color(28, 46, 64) },
    warm    = { top = Color(78, 64, 48),  bot = Color(32, 26, 22),  floor = Color(52, 42, 32) },
    emerald = { top = Color(36, 72, 52),  bot = Color(16, 32, 24),  floor = Color(26, 50, 38) },
    crimson = { top = Color(78, 34, 38),  bot = Color(28, 14, 18),  floor = Color(50, 22, 26) },
    pink    = { top = Color(76, 44, 68),  bot = Color(30, 18, 30),  floor = Color(50, 30, 46) },
    steel   = { top = Color(98, 114, 138), bot = Color(48, 58, 74), floor = Color(70, 82, 102) },
    light   = { top = Color(162, 172, 186), bot = Color(96, 106, 122), floor = Color(124, 134, 150) },
}

local function DrawStudioBackdrop(themeKey)
    local pal = BACKDROPS[themeKey or "slate"] or BACKDROPS.slate
    local steps = 32
    local stepH = math.ceil(ICON_SIZE / steps)
    for i = 0, steps - 1 do
        local t = i / (steps - 1)
        local r = Lerp(t, pal.top.r, pal.bot.r)
        local g = Lerp(t, pal.top.g, pal.bot.g)
        local b = Lerp(t, pal.top.b, pal.bot.b)
        surface.SetDrawColor(r, g, b, 255)
        surface.DrawRect(0, i * stepH, ICON_SIZE, stepH + 1)
    end
    -- Subtle studio floor horizon & vignette frame so every icon looks polished!
    surface.SetDrawColor(pal.floor.r, pal.floor.g, pal.floor.b, 155)
    surface.DrawRect(0, math.floor(ICON_SIZE * 0.72), ICON_SIZE, math.ceil(ICON_SIZE * 0.28))
    surface.SetDrawColor(255, 255, 255, 16)
    surface.DrawRect(0, math.floor(ICON_SIZE * 0.72), ICON_SIZE, 2)
end

-- ============================================================================
-- 3D ENTITY RENDERERS (CALLS REAL MODELS / REAL `ENT:Draw` / REAL `TBMG_JEEP_BODY`)
-- ============================================================================

local function RenderEntitySpec3D(spec, origin)
    local kind = spec.kind

    if kind == "humanoid" then
        local npc = SafeCreateClientModel(spec.model)
        if not IsValid(npc) then return end
        npc:SetPos(origin)
        npc:SetAngles(Angle(0, 0, 0))
        if spec.scale then npc:SetModelScale(spec.scale, 0) end
        if spec.headScale then
            local hb = npc:LookupBone("ValveBiped.Bip01_Head1")
            if hb and hb >= 0 then
                npc:ManipulateBoneScale(hb, Vector(spec.headScale, spec.headScale, spec.headScale))
            end
        end
        PickBestSequence(npc, spec.seqs)
        npc:InvalidateBoneCache()
        npc:SetupBones()
        if spec.swatUniform and TBMG_SWAT_Dress then TBMG_SWAT_Dress(npc) end
        if TBMG_OFFICER_Dress then
            if spec.cosmetic == "mcpd_parking" then
                TBMG_OFFICER_Dress(npc, "parking")
            elseif spec.cosmetic == "mcpd_area_guard" then
                TBMG_OFFICER_Dress(npc, 1)
            elseif spec.cosmetic and string.find(spec.cosmetic, "mcpd_rank", 1, true) then
                TBMG_OFFICER_Dress(npc, (spec.extra and spec.extra.rank) or 1)
            end
        end

        if spec.materialOverride then
            render.MaterialOverride(spec.materialOverride)
        else
            render.MaterialOverride(nil)
        end
        local c = spec.color or Color(255, 255, 255)
        render.SetColorModulation(c.r / 255, c.g / 255, c.b / 255)
        npc:DrawModel()
        render.SetColorModulation(1, 1, 1)
        render.MaterialOverride(nil)

        -- Refresh bone matrices after first draw so every bone cosmetic & weapon snaps cleanly!
        npc:SetupBones()
        if spec.cosmetic then
            DrawHumanoidCosmetics(npc, origin, spec.cosmetic, spec.extra)
        end
        if spec.weapon then
            DrawHeldWeaponOnNPC(npc, spec.weapon)
        end

        npc:Remove()

    elseif kind == "jeep" then
        if not TBMG_JEEP_BODY or not TBMG_JEEP_BODY.DrawFilledJeep then return end
        local proxy = CreateStudioProxy(nil, origin, Angle(0, 0, 0), {
            color = spec.color or Color(255, 255, 255),
            nw = { TBMG_Steer = 0.22, TBMG_PlayerDriven = false, TBMG_Braking = false, TBMG_TurnSignal = 0 },
        })
        TBMG_JEEP_BODY.DrawFilledJeep(proxy, spec.variant, spec.color or Color(255, 255, 255), spec.driverModel or "models/player/police.mdl", true, spec.siren == true)
        if TBMG_JEEP_BODY.DrawLights then
            TBMG_JEEP_BODY.DrawLights(proxy, true, spec.siren == true, spec.variant)
        end
        CleanupStudioProxy(proxy)

    elseif kind == "chase_duo" then
        if not TBMG_JEEP_BODY or not TBMG_JEEP_BODY.DrawFilledJeep then return end
        -- Fleeing suspect red coupe in front + pursuing MCPD Patrol Cruiser with flashing lights behind!
        local suspect = CreateStudioProxy(nil, origin + Vector(-28, 78, 0), Angle(0, -10, 0), {
            color = Color(210, 38, 38),
            nw = { TBMG_Steer = -0.35, TBMG_PlayerDriven = false, TBMG_Braking = false },
        })
        local cop = CreateStudioProxy(nil, origin + Vector(56, -86, 0), Angle(0, 8, 0), {
            color = Color(255, 255, 255),
            nw = { TBMG_Steer = 0.25, TBMG_PlayerDriven = false, TBMG_Braking = false },
        })
        TBMG_JEEP_BODY.DrawFilledJeep(suspect, "suspect", Color(210, 38, 38), "models/player/group01/male_09.mdl", true, false)
        TBMG_JEEP_BODY.DrawFilledJeep(cop, "police", Color(255, 255, 255), "models/player/police.mdl", true, true)
        if TBMG_JEEP_BODY.DrawLights then
            TBMG_JEEP_BODY.DrawLights(suspect, true, false, "suspect")
            TBMG_JEEP_BODY.DrawLights(cop, true, true, "police")
        end
        CleanupStudioProxy(suspect)
        CleanupStudioProxy(cop)

    elseif kind == "hotdog_stand" then
        local proxy = CreateStudioProxy("ent_tbmg_hotdog_stand", origin, Angle(0, 0, 0), {
            vars = { VendorAvailable = true, VendorNPC = NULL },
        })
        local entTbl = rawget(proxy, "_entTbl")
        if entTbl and entTbl.Draw then entTbl.Draw(proxy) end
        -- Draw stationary Hot Dog Vendor standing behind the counter facing customers (+Y)!
        local vendor = ClientsideModel("models/humans/group01/male_07.mdl", RENDERGROUP_OPAQUE)
        if IsValid(vendor) then
            vendor:SetNoDraw(true)
            vendor:SetPos(origin + Vector(0, -34, 0))
            vendor:SetAngles(Angle(0, 90, 0))
            PickBestSequence(vendor, { "idle_subtle", "lineidle01", "idle1" })
            vendor:SetupBones()
            render.MaterialOverride(nil)
            render.SetColorModulation(1, 0.97, 0.91)
            vendor:DrawModel()
            render.SetColorModulation(1, 1, 1)
            vendor:Remove()
        end
        if entTbl and entTbl.DrawTranslucent then entTbl.DrawTranslucent(proxy) end
        CleanupStudioProxy(proxy)

    elseif kind == "civilian_semi" then
        local isPeaceful = (spec.extra and spec.extra.peaceful == true)
        local pStyle     = isPeaceful and 2 or 1
        local cab = CreateStudioProxy("ent_tbmg_truck_driver", origin + Vector(96, 0, 0), Angle(0, 0, 0), {
            vars = { CabSpeed = 0, SteerAngle = 0.22, HornUntil = 0, DriverVariant = isPeaceful and 3 or 1, PaintStyle = pStyle, TrailerEnt = NULL, DriverHP = 100, DriverDead = false, DriverPresent = true, IsPeaceful = isPeaceful },
        })
        local trailer = CreateStudioProxy("ent_tbmg_truck_trailer", origin + Vector(-182, 0, 0), Angle(0, 0, 0), {
            vars = { CabEnt = cab, PaintStyle = pStyle, AdVariant = isPeaceful and 2 or 1 },
            nw = { TBMG_Tanker = spec.extra ~= nil and spec.extra.tanker == true },
        })
        local cabTbl = rawget(cab, "_entTbl")
        local trlTbl = rawget(trailer, "_entTbl")
        if trlTbl and trlTbl.Draw then trlTbl.Draw(trailer) end
        if cabTbl and cabTbl.Draw then cabTbl.Draw(cab) end
        if trlTbl and trlTbl.DrawTranslucent then trlTbl.DrawTranslucent(trailer) end
        if cabTbl and cabTbl.DrawTranslucent then cabTbl.DrawTranslucent(cab) end
        CleanupStudioProxy(trailer)
        CleanupStudioProxy(cab)

    elseif kind == "ceiling_likelike" then
        -- Hang from studio ceiling (`z = +215`) with wide-open peeling coral-red maw & glowing orange weak-point orb!
        local ceilOrigin = origin + Vector(0, 0, 215)
        local orbPos     = ceilOrigin + Vector(24, 0, -196)
        local proxy = CreateStudioProxy("ent_zelda_ceiling_likelike", ceilOrigin, Angle(0, 0, 0), {
            vars = {
                CLState = 1, StateStart = CurTime() - 0.45, AimYaw = 0,
                TongueHP = 180, TongueMaxHP = 180, BellyFullness = 0.15,
                PunchFlinchEnd = 0, TongueHurtEnd = 0, TongueExposed = true,
                StrikeTargetPos = orbPos, ExposedTonguePos = orbPos,
                WatchPos = orbPos, HasWatchTarget = false, StomachEnt = NULL,
            },
        })
        local entTbl = rawget(proxy, "_entTbl")
        if entTbl and entTbl.Draw then entTbl.Draw(proxy) end
        CleanupStudioProxy(proxy)

    elseif kind == "venus_flytrap" then
        local proxy = CreateStudioProxy("ent_tbmg_venus_flytrap", origin, Angle(0, 0, 0), {
            vars = {
                TrapState = 0, StruggleCount = 0, StruggleNeeded = 15,
                LastBumpZone = 1, BumpSeq = 0, StateStart = 0,
                AimYaw = 0, JawOpen = 0.78, LastBumpTime = 0, FlinchEnd = 0,
                TrappedVictim = NULL, StrikePos = origin + Vector(120, 0, 72),
            },
            initFields = {
                LastHeadPos    = origin + Vector(56, 0, 82),
                NextLightCheck = CurTime() + 9999,
                CachedAmbLum   = 1.02,
            },
        })
        local entTbl = rawget(proxy, "_entTbl")
        if entTbl and entTbl.Draw then entTbl.Draw(proxy) end
        CleanupStudioProxy(proxy)

    elseif kind == "suspicious_plant" then
        local proxy = CreateStudioProxy("ent_tbmg_suspicious_plant", origin, Angle(0, 0, 0), {
            model = "models/props_foliage/shrub_01a.mdl",
            skipColorMod = true,
            vars = {
                AmbushEnd = CurTime() + 10.0, -- Peek hidden toothy green barnacle jaw out of the leaves!
                BellyFullness = 0.1,
                PunchFlinchEnd = 0,
                StomachEnt = NULL,
            },
        })
        local entTbl = rawget(proxy, "_entTbl")
        if entTbl and entTbl.Draw then entTbl.Draw(proxy) end
        CleanupStudioProxy(proxy)

    elseif kind == "simple_model" then
        local mdl = SafeCreateClientModel(spec.model)
        if not IsValid(mdl) then return end
        mdl:SetPos(origin)
        mdl:SetAngles(spec.ang or Angle(0, 0, 0))
        if spec.scale then mdl:SetModelScale(spec.scale, 0) end
        mdl:SetupBones()
        render.MaterialOverride(nil)
        render.SetColorModulation(1, 1, 1)
        mdl:DrawModel()
        mdl:Remove()

    elseif kind == "entity" then
        local proxy = CreateStudioProxy(spec.cls, origin, spec.ang or Angle(0, 0, 0), {
            model        = spec.model,
            color        = spec.color,
            scale        = spec.scale,
            material     = spec.material,
            seq          = spec.seq,
            skipColorMod = spec.skipColorMod,
            vars         = spec.vars,
            nw           = spec.nw,
            initFields   = spec.initFields,
        })
        local entTbl = rawget(proxy, "_entTbl")
        if entTbl and entTbl.Draw then
            entTbl.Draw(proxy)
        elseif rawget(proxy, "_baseMdl") then
            proxy:DrawModel()
        end
        if spec.drawTranslucent and entTbl and entTbl.DrawTranslucent then
            entTbl.DrawTranslucent(proxy)
        end
        CleanupStudioProxy(proxy)
    end
end

-- ============================================================================
-- OFFSCREEN 256x256 RENDERTARGET CAPTURE ENGINE (PACED IN `PostRender`)
-- ============================================================================

local function GetStudioRT()
    if not StudioRT then
        StudioRT = GetRenderTargetEx(
            "tbmg_live_icon_studio_256_v1",
            ICON_SIZE, ICON_SIZE,
            RT_SIZE_NO_CHANGE,
            MATERIAL_RT_DEPTH_SEPARATE,
            0, 0,
            IMAGE_FORMAT_RGBA8888
        )
    end
    return StudioRT
end

local function GetStudioOrigin()
    local lp = LocalPlayer()
    if IsValid(lp) then
        return lp:EyePos() + Vector(0, 0, 12)
    end
    return Vector(0, 0, 64)
end

local function ApplyMaterialToPanel(iconPnl, mat, matPath)
    if not IsValid(iconPnl) or not mat or mat:IsError() then return end
    if IsValid(iconPnl.Image) then
        iconPnl.Image:SetMaterial(mat)
    end
    if matPath then
        iconPnl.m_MaterialName = matPath
    end
end

local function NotifyIconPanels(canonKey, mat, matPath)
    local listPnls = TrackedIcons[canonKey]
    if not listPnls then return end
    for i = #listPnls, 1, -1 do
        local pnl = listPnls[i]
        if IsValid(pnl) then
            ApplyMaterialToPanel(pnl, mat, matPath)
        else
            table.remove(listPnls, i)
        end
    end
end

local function CaptureSingleIcon(canonKey)
    local spec = STUDIO_SPECS[canonKey]
    if not spec then return false end

    local rt = GetStudioRT()
    if not rt then return false end

    local origin = GetStudioOrigin()
    local camPos = origin + (spec.camOffset or NPC_CAM_STD)
    local lookAt = origin + (spec.lookOffset or NPC_LOOK_STD)
    local camAng = (lookAt - camPos):Angle()
    local fov    = spec.fov or 38

    local ok, err = false, nil
    local pngData = nil

    render.PushRenderTarget(rt, 0, 0, ICON_SIZE, ICON_SIZE)
        render.OverrideAlphaWriteEnable(true, true)
        render.Clear(32, 38, 48, 255, true, true)

        cam.Start2D()
            DrawStudioBackdrop(spec.backdrop)
        cam.End2D()

        render.ClearDepth()

        cam.Start3D(camPos, camAng, fov, 0, 0, ICON_SIZE, ICON_SIZE, 4, 4096)
            render.SuppressEngineLighting(true)
            render.ResetModelLighting(0.42, 0.45, 0.50)
            render.SetModelLighting(BOX_TOP,    0.94, 0.96, 1.00)
            render.SetModelLighting(BOX_FRONT,  0.90, 0.88, 0.84)
            render.SetModelLighting(BOX_RIGHT,  0.66, 0.72, 0.82)
            render.SetModelLighting(BOX_LEFT,   0.82, 0.80, 0.76)
            render.SetModelLighting(BOX_BACK,   0.48, 0.54, 0.64)
            render.SetModelLighting(BOX_BOTTOM, 0.30, 0.32, 0.36)
            render.SetColorModulation(1, 1, 1)
            render.SetBlend(1)
            render.MaterialOverride(nil)

            ok, err = pcall(RenderEntitySpec3D, spec, origin)

            render.MaterialOverride(nil)
            render.SetColorModulation(1, 1, 1)
            render.SetBlend(1)
            render.SuppressEngineLighting(false)
        cam.End3D()

        if ok then
            pngData = render.Capture({
                format = "png",
                x      = 0,
                y      = 0,
                w      = ICON_SIZE,
                h      = ICON_SIZE,
                alpha  = false,
            })
        end

        render.OverrideAlphaWriteEnable(false)
    render.PopRenderTarget()

    if not ok then
        ErrorNoHalt("[TBMG Live Icons] Render error for '" .. tostring(canonKey) .. "': " .. tostring(err) .. "\n")
        FailedSet[canonKey] = true
        return false
    end

    if isstring(pngData) and #pngData > 128 then
        local relPath = GetIconRelPath(canonKey)
        local f = file.Open(relPath, "wb", "DATA")
        if f then
            f:Write(pngData)
            f:Close()
        else
            file.Write(relPath, pngData)
        end

        local mat, matPath = LoadDiskIconMaterial(canonKey)
        if mat then
            NotifyIconPanels(canonKey, mat, matPath)
            return true
        end
    end

    FailedSet[canonKey] = true
    return false
end

local function EnqueueCapture(canonKey, frontPriority)
    if not canonKey or not STUDIO_SPECS[canonKey] then return end
    if CapturedSet[canonKey] or QueuedSet[canonKey] or FailedSet[canonKey] then return end
    QueuedSet[canonKey] = true
    if frontPriority then
        table.insert(CaptureQueue, 1, canonKey)
    else
        CaptureQueue[#CaptureQueue + 1] = canonKey
    end
end

local function EnqueueAllMissing()
    for canonKey, _ in SortedPairs(STUDIO_SPECS) do
        local mat = LoadDiskIconMaterial(canonKey)
        if not mat then
            EnqueueCapture(canonKey, false)
        end
    end
end

-- ============================================================================
-- SPAWNMENU `ContentIcon` AUTOMATIC HOOK & TREE SWEEPER
-- ============================================================================

local function RegisterIconPanel(iconPnl, spawnName)
    if not IsValid(iconPnl) then return end
    local canonKey = ResolveCanonicalKey(spawnName)
    if not canonKey then return end

    TrackedIcons[canonKey] = TrackedIcons[canonKey] or {}
    local listPnls = TrackedIcons[canonKey]
    for _, existing in ipairs(listPnls) do
        if existing == iconPnl then
            local mat, matPath = LoadDiskIconMaterial(canonKey)
            if mat then ApplyMaterialToPanel(iconPnl, mat, matPath) end
            return
        end
    end
    listPnls[#listPnls + 1] = iconPnl

    local mat, matPath = LoadDiskIconMaterial(canonKey)
    if mat then
        ApplyMaterialToPanel(iconPnl, mat, matPath)
    else
        -- Visible spawnmenu tile gets top priority in the capture queue!
        EnqueueCapture(canonKey, true)
    end
end

local function SweepPanelTree(pnl)
    if not IsValid(pnl) then return end
    if pnl.GetSpawnName and pnl.Image then
        local sn = pnl:GetSpawnName()
        if isstring(sn) and sn ~= "" then
            RegisterIconPanel(pnl, sn)
        end
    end
    local children = pnl:GetChildren()
    if children then
        for _, child in ipairs(children) do
            SweepPanelTree(child)
        end
    end
end

local function InstallSpawnmenuHook()
    if not spawnmenu or not isfunction(spawnmenu.CreateContentIcon) then return end
    if TBMG_LIVE_ICONS.WrappedCreateContentIcon then return end
    TBMG_LIVE_ICONS.WrappedCreateContentIcon = true

    local origCreate = spawnmenu.CreateContentIcon
    spawnmenu.CreateContentIcon = function(ctype, container, obj, ...)
        local icon = origCreate(ctype, container, obj, ...)
        if IsValid(icon) and istable(obj) and isstring(obj.spawnname) then
            RegisterIconPanel(icon, obj.spawnname)
        end
        return icon
    end
end

-- ============================================================================
-- PUBLIC REBUILD API, CONSOLE COMMAND, & LIFECYCLE HOOKS
-- ============================================================================

function TBMG_LIVE_ICONS.RebuildAll(announce)
    BumpCacheGeneration()
    CaptureQueue = {}
    QueuedSet    = {}
    StudioReadyAt = CurTime() + 0.15

    -- Re-scan open spawnmenu tiles first so visible icons refresh immediately!
    if IsValid(g_SpawnMenu) then
        SweepPanelTree(g_SpawnMenu)
    end
    EnqueueAllMissing()

    if announce then
        chat.AddText(
            Color(255, 220, 120), "[TbMg's Country Collection] ",
            Color(240, 245, 255), "Rebuilding all " .. tostring(table.Count(STUDIO_SPECS)) .. " real 3D in-game spawnmenu icons automatically..."
        )
    end
end

concommand.Add("tbmg_rebuild_icons", function()
    TBMG_LIVE_ICONS.RebuildAll(true)
end)

InitCacheDir()
InstallSpawnmenuHook()

hook.Add("InitPostEntity", "TBMG_LiveIcons_Init", function()
    InstallSpawnmenuHook()
    StudioReadyAt = CurTime() + 1.8

    timer.Simple(2.0, function()
        InstallSpawnmenuHook()
        if IsValid(g_SpawnMenu) then
            SweepPanelTree(g_SpawnMenu)
        end
        EnqueueAllMissing()
    end)
end)

hook.Add("OnSpawnMenuOpen", "TBMG_LiveIcons_OnMenuOpen", function()
    InstallSpawnmenuHook()
    if IsValid(g_SpawnMenu) then
        SweepPanelTree(g_SpawnMenu)
    end
    EnqueueAllMissing()
end)

hook.Add("PostRender", "TBMG_LiveIcons_CaptureTick", function()
    if IsCapturing then return end
    if #CaptureQueue == 0 then return end
    if CurTime() < StudioReadyAt then return end
    if not IsValid(LocalPlayer()) then return end

    FrameTicker = FrameTicker + 1
    if (FrameTicker % FRAMES_PER_SNAP) ~= 0 then return end

    local nextKey = table.remove(CaptureQueue, 1)
    if not nextKey then return end
    QueuedSet[nextKey] = nil

    if CapturedSet[nextKey] or FailedSet[nextKey] then return end

    IsCapturing = true
    CaptureSingleIcon(nextKey)
    IsCapturing = false
end)

hook.Add("ShutDown", "TBMG_LiveIcons_CleanupPool", function()
    for k, mdl in pairs(PropPool) do
        if IsValid(mdl) then mdl:Remove() end
        PropPool[k] = nil
    end
end)
