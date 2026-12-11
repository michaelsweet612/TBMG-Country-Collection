include("shared.lua")

-- ============================================================================
-- AUTHENTIC ZELDA (OCARINA OF TIME / MAJORA'S MASK) LIKE LIKE RENDERER
--   • 100% GPU-cached organic IMesh (ZERO Lego cubes, ZERO per-frame GC!):
--     1. Three stacked, independently undulating plump mahogany-terracotta
--        fleshy accordion tiers embossed with 12 raised U-arched peach-tan
--        scales per tier (staggered like the classic OoT/MM Like Like!).
--     2. Thick, rolled pale-peach / salmon-rose fleshy mouth rim that curls
--        smoothly inward and flares wider while vacuuming prey.
--     3. Watertight dark glossy crimson-burgundy undulating fleshy interior
--        throat & sealed bottom pit (zero gaps even when looking inside!).
-- ============================================================================

local LikeLikeMat = CreateMaterial("tbmg_zelda_likelike_v2", "UnlitGeneric", {
    ["$basetexture"] = "color/white",
    ["$vertexcolor"] = 1,
    ["$nocull"]      = 1,
})

local SUN_DIR  = Vector(0.45, 0.32, 0.84):GetNormalized()
local FILL_DIR = Vector(-0.55, -0.35, 0.42):GetNormalized()

local MESH_TIER     = nil
local MESH_LIP      = nil
local MESH_INTERIOR = nil
local MESHES_BUILT  = false

local _matWork = Matrix()
local _vecPos  = Vector(0, 0, 0)
local _vecScl  = Vector(1, 1, 1)
local _angWork = Angle(0, 0, 0)

local function PushTri(p0, c0, p1, c1, p2, c2)
    mesh.Position(p0) mesh.Color(c0[1], c0[2], c0[3], 255) mesh.AdvanceVertex()
    mesh.Position(p1) mesh.Color(c1[1], c1[2], c1[3], 255) mesh.AdvanceVertex()
    mesh.Position(p2) mesh.Color(c2[1], c2[2], c2[3], 255) mesh.AdvanceVertex()
end

local function ShadeSkin(nx, ny, nz, r, g, b, specAmt, rimBoost)
    local ndotl = nx * SUN_DIR.x + ny * SUN_DIR.y + nz * SUN_DIR.z
    local wrap  = math.Clamp(ndotl * 0.44 + 0.60, 0.24, 1.12)
    local fill  = math.max(0, nx * FILL_DIR.x + ny * FILL_DIR.y + nz * FILL_DIR.z) * 0.18
    local rim   = math.pow(math.Clamp(1.0 - math.abs(nz), 0, 1), 2.0) * (rimBoost or 0.14)
    local spec  = math.pow(math.max(0, ndotl), 10) * (specAmt or 0.12)
    local shade = wrap + fill + rim
    return {
        math.Clamp(math.floor((r * shade + spec * 0.92) * 255), 0, 255),
        math.Clamp(math.floor((g * shade + spec * 0.78) * 255), 0, 255),
        math.Clamp(math.floor((b * shade + spec * 0.66) * 255), 0, 255),
    }
end

-- 1. Single Plump Undulating OoT/MM Like Like Accordion Tier with 12 Embossed U-Arched Scales
--    Local Z spans [-10.8 .. +10.8] so 3 tiers at z=10, 27.5, 44.5 overlap seamlessly with ZERO gaps!
local function BuildTierMesh()
    local uSegs = 48
    local vSegs = 14
    local gridP = {}
    local gridC = {}

    for iv = 0, vSegs do
        local v = iv / vSegs -- 0 = bottom tuck crease, 0.5 = plump bulge crest, 1 = top tuck crease
        local z = Lerp(v, -10.8, 10.8)
        local bulge = math.sin(v * math.pi)
        -- Rounded pillow profile (plump full belly with soft recessed creases at top & bottom)
        local profileR = 23.6 + math.pow(bulge, 0.68) * 6.4
        local creaseShade = Lerp(math.pow(bulge, 0.55), 0.58, 1.04)

        -- Vertical normal slope along pillow bulge
        local nzBase = -math.cos(v * math.pi) * 0.62

        gridP[iv] = {}
        gridC[iv] = {}

        for iu = 0, uSegs do
            local uFrac = iu / uSegs
            local a     = uFrac * math.pi * 2
            local ca, sa = math.cos(a), math.sin(a)

            -- Subtle 6-cushion organic waviness recalling the iconic Zelda silhouette (smooth, NEVER blocky!)
            local hexWave = 1.0 + 0.032 * math.cos(a * 6.0)

            -- 12 Smooth Embossed U-Arched Scale Bands around the tier (2 arches per 60-degree flank!)
            local cellU = (uFrac * 12.0) % 1.0
            local du    = cellU * 2.0 - 1.0 -- -1..+1 across each scale arch
            local ay    = (v - 0.16) / 0.70 -- Arch rises smoothly from bottom crease up over the bulge
            local archDist = math.sqrt(du * du * 1.12 + math.max(0, ay) * math.max(0, ay) * 0.92)

            local relief = 0.0
            local r, g, b

            -- Base rich mahogany-brown fleshy skin
            r, g, b = 0.44, 0.15, 0.12

            if ay > -0.10 and v > 0.09 and v < 0.93 then
                if archDist < 0.36 then
                    -- Deep reddish-brown recessed center dimple inside each U-arch
                    local tIn = 1.0 - archDist / 0.36
                    r = Lerp(tIn, 0.38, 0.28)
                    g = Lerp(tIn, 0.12, 0.08)
                    b = Lerp(tIn, 0.10, 0.07)
                    relief = -0.45 * tIn
                elseif archDist < 0.64 then
                    -- Iconic creamy peach-tan / warm ochre U-arch ridge band!
                    local bandMid = 1.0 - math.abs((archDist - 0.50) / 0.14)
                    local bPow = math.Clamp(bandMid, 0, 1)
                    r = Lerp(bPow, 0.80, 0.95)
                    g = Lerp(bPow, 0.46, 0.67)
                    b = Lerp(bPow, 0.34, 0.50)
                    relief = 0.85 + 0.55 * bPow
                elseif archDist < 0.88 then
                    -- Warm terracotta-sienna outer arch halo blending into fleshy skin
                    local tOut = 1.0 - (archDist - 0.64) / 0.24
                    r = Lerp(tOut, 0.46, 0.75)
                    g = Lerp(tOut, 0.16, 0.30)
                    b = Lerp(tOut, 0.12, 0.20)
                    relief = 0.55 * tOut
                end
            end

            -- Soft organic fleshy dimpling so skin feels alive, never plastic
            local fleshNoise = math.sin(a * 12.0 + v * 7.5) * 0.03
            r = math.Clamp((r + fleshNoise) * creaseShade, 0.06, 1.0)
            g = math.Clamp((g + fleshNoise * 0.5) * creaseShade, 0.03, 1.0)
            b = math.Clamp((b + fleshNoise * 0.4) * creaseShade, 0.03, 1.0)

            local rad = profileR * hexWave + relief
            local nx  = ca * 0.84
            local ny  = sa * 0.84
            local nz  = nzBase + relief * 0.08
            local nl  = math.sqrt(nx * nx + ny * ny + nz * nz)
            nx, ny, nz = nx / nl, ny / nl, nz / nl

            gridP[iv][iu] = Vector(ca * rad, sa * rad, z)
            gridC[iv][iu] = ShadeSkin(nx, ny, nz, r, g, b, 0.16, 0.15)
        end
    end

    local m = Mesh(LikeLikeMat)
    mesh.Begin(m, MATERIAL_TRIANGLES, uSegs * vSegs * 2)
    for iv = 0, vSegs - 1 do
        for iu = 0, uSegs - 1 do
            local p00, c00 = gridP[iv][iu],     gridC[iv][iu]
            local p10, c10 = gridP[iv][iu + 1], gridC[iv][iu + 1]
            local p01, c01 = gridP[iv + 1][iu], gridC[iv + 1][iu]
            local p11, c11 = gridP[iv + 1][iu + 1], gridC[iv + 1][iu + 1]
            PushTri(p00, c00, p10, c10, p11, c11)
            PushTri(p00, c00, p11, c11, p01, c01)
        end
    end
    mesh.End()
    return m
end

-- 2. Thick Rolled Pale-Peach / Salmon-Rose Fleshy Top Mouth Lip (curls seamlessly into inner throat!)
local function BuildLipMesh()
    local uSegs = 36
    local vSegs = 12
    local gridP = {}
    local gridC = {}

    -- Profile wraps around a plump fleshy donut collar:
    -- v=0.0: outer tuck under top tier (r=26.2, z=-4.0)
    -- v=0.45: plump pale-peach top lip crest (r=24.6, z=+5.6)
    -- v=0.75: soft salmon-rose inner lip roll (r=21.2, z=+3.2)
    -- v=1.0: deep wet crimson throat transition (r=20.6, z=-4.5)
    for iv = 0, vSegs do
        local v = iv / vSegs
        local phi = Lerp(v, -0.58, math.pi * 1.18) -- sweeps outer -> top crest -> inner throat
        local torusCenterR = 23.4
        local tubeR        = Lerp(v, 3.6, 3.0)
        local rBase = torusCenterR + math.cos(phi) * tubeR
        local zBase = math.sin(phi) * 5.2 + 0.4

        gridP[iv] = {}
        gridC[iv] = {}

        for iu = 0, uSegs do
            local a = (iu / uSegs) * math.pi * 2
            local ca, sa = math.cos(a), math.sin(a)

            -- Subtle soft fleshy lip puckering (12 gentle organic waves, NEVER spiky)
            local pucker = 0.55 * math.sin(a * 12.0) * math.sin(v * math.pi)
            local hexWave = 1.0 + 0.025 * math.cos(a * 6.0)
            local rad = (rBase + pucker) * hexWave
            local z   = zBase + pucker * 0.45

            local r, g, b, specAmt
            if v < 0.22 then
                -- Blending smoothly out of upper mahogany-terracotta tier
                local t = v / 0.22
                r = Lerp(t, 0.58, 0.90)
                g = Lerp(t, 0.24, 0.62)
                b = Lerp(t, 0.19, 0.48)
                specAmt = 0.16
            elseif v < 0.62 then
                -- Iconic pale peach-orange / creamy salmon outer & top rim
                local t = (v - 0.22) / 0.40
                r = Lerp(t, 0.92, 0.96)
                g = Lerp(t, 0.64, 0.70)
                b = Lerp(t, 0.50, 0.57)
                specAmt = 0.22
            elseif v < 0.84 then
                -- Soft wet rose-salmon inner lip bevel curving into the maw
                local t = (v - 0.62) / 0.22
                r = Lerp(t, 0.92, 0.72)
                g = Lerp(t, 0.58, 0.24)
                b = Lerp(t, 0.48, 0.23)
                specAmt = 0.28
            else
                -- Deep glossy crimson-maroon throat collar meeting the interior cavity
                local t = (v - 0.84) / 0.16
                r = Lerp(t, 0.72, 0.46)
                g = Lerp(t, 0.24, 0.09)
                b = Lerp(t, 0.23, 0.10)
                specAmt = 0.24
            end

            local nx = ca * math.cos(phi)
            local ny = sa * math.cos(phi)
            local nz = math.sin(phi)
            local nl = math.sqrt(nx * nx + ny * ny + nz * nz)
            if nl < 0.001 then nl = 1 end
            nx, ny, nz = nx / nl, ny / nl, nz / nl

            gridP[iv][iu] = Vector(ca * rad, sa * rad, z)
            gridC[iv][iu] = ShadeSkin(nx, ny, nz, r, g, b, specAmt, 0.14)
        end
    end

    local m = Mesh(LikeLikeMat)
    mesh.Begin(m, MATERIAL_TRIANGLES, uSegs * vSegs * 2)
    for iv = 0, vSegs - 1 do
        for iu = 0, uSegs - 1 do
            local p00, c00 = gridP[iv][iu],     gridC[iv][iu]
            local p10, c10 = gridP[iv][iu + 1], gridC[iv][iu + 1]
            local p01, c01 = gridP[iv + 1][iu], gridC[iv + 1][iu]
            local p11, c11 = gridP[iv + 1][iu + 1], gridC[iv + 1][iu + 1]
            PushTri(p00, c00, p10, c10, p11, c11)
            PushTri(p00, c00, p11, c11, p01, c01)
        end
    end
    mesh.End()
    return m
end

-- 3. Watertight Glossy Crimson-Burgundy Undulating Fleshy Interior Cavity + Sealed Floor Pit
local function BuildInteriorMesh()
    local uSegs = 32
    local vSegs = 14
    local gridP = {}
    local gridC = {}

    for iv = 0, vSegs do
        local v = iv / vSegs -- 0 = bottom pit floor edge (z=2), 1 = top inner lip junction (z=52)
        local z = Lerp(v, 2.0, 52.0)
        -- 3 soft undulating inward swallowing ridges along the inner fleshy throat
        local ridge = math.sin(v * 3.0 * math.pi * 2) * 1.15
        local baseR = Lerp(v, 19.8, 21.2) - ridge

        gridP[iv] = {}
        gridC[iv] = {}

        for iu = 0, uSegs do
            local a = (iu / uSegs) * math.pi * 2
            local ca, sa = math.cos(a), math.sin(a)
            local bump = math.sin(a * 8.0 + v * 10.0) * 0.55
            local rad  = baseR - bump

            -- Deep dark crimson-black pit at bottom -> wet moist blood-red throat near top!
            local depth = math.pow(v, 1.35)
            local bumpTone = 0.88 + 0.12 * math.sin(a * 8.0 + v * 10.0)
            local r = Lerp(depth, 0.16, 0.52) * bumpTone
            local g = Lerp(depth, 0.025, 0.10) * bumpTone
            local b = Lerp(depth, 0.03, 0.11) * bumpTone

            -- Inward-pointing normal for interior specular wetness
            local nx, ny, nz = -ca * 0.90, -sa * 0.90, 0.42
            gridP[iv][iu] = Vector(ca * rad, sa * rad, z)
            gridC[iv][iu] = ShadeSkin(nx, ny, nz, r, g, b, 0.24 * depth, 0.06)
        end
    end

    local floorCenter = Vector(0, 0, 1.6)
    local floorCol    = { 24, 4, 5 }

    local m = Mesh(LikeLikeMat)
    mesh.Begin(m, MATERIAL_TRIANGLES, uSegs * vSegs * 2 + uSegs)
    -- Inner cylindrical fleshy wall
    for iv = 0, vSegs - 1 do
        for iu = 0, uSegs - 1 do
            local p00, c00 = gridP[iv][iu],     gridC[iv][iu]
            local p10, c10 = gridP[iv][iu + 1], gridC[iv][iu + 1]
            local p01, c01 = gridP[iv + 1][iu], gridC[iv + 1][iu]
            local p11, c11 = gridP[iv + 1][iu + 1], gridC[iv + 1][iu + 1]
            PushTri(p00, c00, p11, c11, p10, c10)
            PushTri(p00, c00, p01, c01, p11, c11)
        end
    end
    -- Sealed fleshy pit floor fan (zero gaps ever!)
    for iu = 0, uSegs - 1 do
        PushTri(floorCenter, floorCol, gridP[0][iu], gridC[0][iu], gridP[0][iu + 1], gridC[0][iu + 1])
    end
    mesh.End()
    return m
end

local function EnsureMeshes()
    if MESHES_BUILT then return end
    MESHES_BUILT  = true
    MESH_TIER     = BuildTierMesh()
    MESH_LIP      = BuildLipMesh()
    MESH_INTERIOR = BuildInteriorMesh()
end

local function DrawMeshXform(m, pos, ang, sx, sy, sz)
    if not m then return end
    _matWork:Identity()
    _matWork:SetTranslation(pos)
    _matWork:SetAngles(ang)
    _vecScl.x, _vecScl.y, _vecScl.z = sx, sy, sz
    _matWork:Scale(_vecScl)
    cam.PushModelMatrix(_matWork)
        m:Draw()
    cam.PopModelMatrix()
end

function ENT:Initialize()
    self:SetRenderBounds(Vector(-76, -76, -12), Vector(76, 76, 108))
    self.LastChewBurst  = 0
    self.NextChewSpray  = 0
    self.NextVacDust    = 0
    self.NextLightCheck = 0
    self.CachedAmbLum   = 1.0
    ZLL_ActiveEntities[self] = true
end

function ENT:OnRemove()
    ZLL_ActiveEntities[self] = nil
end

--- Sprays tiny fleshy/saliva specks flying out of the top mouth when chewing!
function ENT:EmitChewingSpecks(count)
    local mouthPos = self:GetPos() + Vector(0, 0, 56)
    local emitter = ParticleEmitter(mouthPos, false)
    if not emitter then return end

    for i = 1, (count or 16) do
        local p = emitter:Add("effects/blood_core", mouthPos + Vector(math.Rand(-12, 12), math.Rand(-12, 12), math.Rand(-2, 4)))
        if p then
            local ang = math.Rand(0, math.pi * 2)
            local spd = math.Rand(60, 175)
            p:SetVelocity(Vector(math.cos(ang) * spd, math.sin(ang) * spd, math.Rand(105, 235)))
            p:SetDieTime(math.Rand(0.45, 0.95))
            p:SetStartAlpha(240)
            p:SetEndAlpha(0)
            p:SetStartSize(math.Rand(1.8, 4.2))
            p:SetEndSize(math.Rand(0.7, 1.6))
            p:SetGravity(Vector(0, 0, -490))
            p:SetRoll(math.Rand(0, 360))
            p:SetRollDelta(math.Rand(-8, 8))
            p:SetCollide(true)
            p:SetBounce(0.32)
            local mod = i % 3
            if mod == 0 then
                p:SetColor(238, 175, 146)
            elseif mod == 1 then
                p:SetColor(198, 72, 54)
            else
                p:SetColor(150, 28, 26)
            end
        end
    end

    emitter:Finish()
end

--- Swirling inward suction wind/dust streaks pulled straight into the open mouth while vacuuming!
function ENT:EmitVacuumStreaks()
    local mouthPos = self:GetPos() + Vector(0, 0, 55)
    local emitter = ParticleEmitter(mouthPos, false)
    if not emitter then return end

    local tgt = self:GetVacuumTarget()
    local aimDir
    if IsValid(tgt) then
        aimDir = (tgt:WorldSpaceCenter() - mouthPos)
        if aimDir:LengthSqr() > 4 then aimDir:Normalize() else aimDir = Angle(0, self:GetAimYaw(), 0):Forward() end
    else
        aimDir = Angle(0, self:GetAimYaw(), 0):Forward()
    end

    for _ = 1, 4 do
        local startDist = math.Rand(95, 280)
        local spread    = Vector(math.Rand(-45, 45), math.Rand(-45, 45), math.Rand(-20, 32))
        local spawnPos  = mouthPos + aimDir * startDist + spread
        local toMouth   = (mouthPos - spawnPos)
        local d         = math.max(1, toMouth:Length())
        local p = emitter:Add("particle/smokesprites_000" .. math.random(1, 9), spawnPos)
        if p then
            local travelTime = math.Clamp(d / 420, 0.22, 0.55)
            p:SetVelocity((toMouth / d) * (d / travelTime))
            p:SetDieTime(travelTime)
            p:SetStartAlpha(0)
            p:SetEndAlpha(135)
            p:SetStartSize(math.Rand(5, 11))
            p:SetEndSize(2)
            p:SetColor(215, 195, 185)
        end
    end

    emitter:Finish()
end

function ENT:Think()
    local now = CurTime()
    local chewEnd = self:GetChewPulseEnd() or 0
    if chewEnd > self.LastChewBurst and chewEnd > now then
        self.LastChewBurst = chewEnd
        self.NextChewSpray = now + 0.09
        self:EmitChewingSpecks(16)
    elseif chewEnd > now and now >= (self.NextChewSpray or 0) then
        self.NextChewSpray = now + 0.09
        self:EmitChewingSpecks(5)
    end

    if self:GetIsVacuuming() and now >= (self.NextVacDust or 0) then
        self.NextVacDust = now + 0.08
        self:EmitVacuumStreaks()
    end
end

local TIER_DEFS = {
    { z = 10.2, rScale = 0.99, hScale = 1.02, sway = 1.15, phase = 0.00, rot =  0 }, -- Bottom tier
    { z = 27.6, rScale = 1.05, hScale = 1.04, sway = 2.15, phase = 0.85, rot = 15 }, -- Plump wider middle tier
    { z = 44.6, rScale = 0.99, hScale = 1.00, sway = 1.55, phase = 1.70, rot =  0 }, -- Upper tier
}

function ENT:Draw()
    EnsureMeshes()

    local now       = CurTime()
    local basePos   = self:GetPos()
    local baseYaw   = self:GetAimYaw()
    local idx       = self:EntIndex()
    local trapped   = IsValid(self:GetTrappedVictim())
    local chewing   = now < (self:GetChewPulseEnd() or 0)
    local flinch    = now < (self:GetFlinchEnd() or 0)
    local vacuuming = self:GetIsVacuuming()

    if now >= (self.NextLightCheck or 0) then
        self.NextLightCheck = now + 0.15
        local lc = render.GetLightColor(basePos + Vector(0, 0, 32))
        self.CachedAmbLum = math.Clamp(math.max(lc.x, lc.y, lc.z) * 1.12 + 0.56, 0.58, 1.08)
    end
    local lum = self.CachedAmbLum or 1.0

    local speedMult = trapped and (chewing and 10.5 or 5.2) or (vacuuming and 7.6 or 3.2)
    local baseSqueeze = chewing and (0.95 + math.sin(now * 16.0) * 0.06)
        or (flinch and (1.07 + math.sin(now * 34.0) * 0.04)
        or (vacuuming and (1.04 + math.sin(now * 19.0) * 0.04) or 1.0))
    local bodyBobZ  = math.sin(now * (speedMult * 0.9) + idx) * (chewing and 1.15 or 0.55)
    local stretchZ  = chewing and (1.0 + math.cos(now * 16.0) * 0.05) or (vacuuming and 1.04 or 1.0)

    render.SetMaterial(LikeLikeMat)
    render.SetColorModulation(lum, lum, lum)

    -- 1. Watertight Glossy Crimson-Burgundy Fleshy Interior Cavity + Sealed Pit Floor
    _vecPos.x = basePos.x
    _vecPos.y = basePos.y
    _vecPos.z = basePos.z + bodyBobZ * 0.5
    _angWork.p, _angWork.y, _angWork.r = 0, baseYaw, 0
    DrawMeshXform(MESH_INTERIOR, _vecPos, _angWork, baseSqueeze, baseSqueeze, stretchZ)

    -- 2. Three Plump Undulating OoT/MM Like Like Accordion Tiers with Embossed U-Arched Scales!
    local topWobX, topWobY = 0, 0
    local topTiltP, topTiltR = 0, 0

    for tIdx = 1, 3 do
        local td   = TIER_DEFS[tIdx]
        local ph   = now * speedMult + td.phase + idx
        local wobX = math.sin(ph) * td.sway
        local wobY = math.cos(ph * 0.86) * td.sway
        -- Classic Zelda wave ripple squeezing up & down the stacked fleshy rings!
        local waveScl = 1.0 + math.sin(now * (speedMult * 1.1) - tIdx * 1.15 + idx) * (chewing and 0.055 or 0.032)
        local rScl    = td.rScale * baseSqueeze * waveScl
        local tiltP   = math.cos(ph) * (chewing and 3.4 or 1.8)
        local tiltR   = math.sin(ph * 0.86) * (chewing and 3.4 or 1.8)

        if tIdx == 3 then
            topWobX, topWobY   = wobX, wobY
            topTiltP, topTiltR = tiltP, tiltR
        end

        _vecPos.x = basePos.x + wobX
        _vecPos.y = basePos.y + wobY
        _vecPos.z = basePos.z + td.z * stretchZ + bodyBobZ
        _angWork.p = tiltP
        _angWork.y = baseYaw + td.rot
        _angWork.r = tiltR
        DrawMeshXform(MESH_TIER, _vecPos, _angWork, rScl, rScl, td.hScale * stretchZ)
    end

    -- 3. Thick Rolled Pale-Peach / Salmon-Rose Fleshy Top Mouth Lip (flares wider when vacuuming!)
    local lipFlare = (vacuuming and (1.10 + math.sin(now * 22.0) * 0.04) or (chewing and (0.96 + math.sin(now * 16.0) * 0.06) or 1.0)) * baseSqueeze
    _vecPos.x = basePos.x + topWobX
    _vecPos.y = basePos.y + topWobY
    _vecPos.z = basePos.z + 52.8 * stretchZ + bodyBobZ
    _angWork.p = topTiltP * 1.15
    _angWork.y = baseYaw
    _angWork.r = topTiltR * 1.15
    DrawMeshXform(MESH_LIP, _vecPos, _angWork, lipFlare, lipFlare, vacuuming and 1.15 or 1.0)

    render.SetColorModulation(1, 1, 1)
end

-- Authentic HL2-styled Struggle Hint while player is trapped inside with their head sticking out!
hook.Add("HUDPaint", "ZeldaLikeLike_TrappedHintHUD", function()
    local lp = LocalPlayer()
    if not IsValid(lp) or not lp:Alive() then return end
    local ll = lp:GetNWEntity("ZLL_TrappedBy", NULL)
    if not IsValid(ll) then return end

    local sw, sh = ScrW(), ScrH()
    local now    = CurTime()
    local pulse  = 0.72 + 0.28 * math.sin(now * 5.0)
    local keyTxt = "MOUSE1 / SPACE"
    local msgTxt = "STRUGGLE OUT OF LIKE LIKE"

    surface.SetFont("Barnacle_HL2HintKey")
    local keyW = surface.GetTextSize(keyTxt) + 18
    surface.SetFont("Barnacle_HL2HintText")
    local txtW = surface.GetTextSize(msgTxt)

    local padX = 14
    local boxW = padX + keyW + 12 + txtW + padX
    local boxH = 44
    local boxX = sw - boxW - 28
    local boxY = sh * 0.56

    draw.RoundedBox(6, boxX, boxY, boxW, boxH, Color(0, 0, 0, 155))
    local amberA = math.floor(235 * pulse)
    draw.RoundedBox(4, boxX + padX, boxY + 9, keyW, 26, Color(255, 200, 30, 42))
    surface.SetDrawColor(255, 220, 60, amberA)
    surface.DrawOutlinedRect(boxX + padX, boxY + 9, keyW, 26, 1)

    draw.SimpleText(keyTxt, "Barnacle_HL2HintKey", boxX + padX + keyW * 0.5, boxY + 22, Color(255, 225, 80, amberA), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    draw.SimpleText(msgTxt, "Barnacle_HL2HintText", boxX + padX + keyW + 12, boxY + 22, Color(255, 220, 60, 235), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
end)
