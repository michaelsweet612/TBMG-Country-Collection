include("shared.lua")

-- ============================================================================
-- FIRE BABA CLIENT RENDERER (Zelda: Phantom Hourglass / Spirit Tracks — Exact!)
--   • Dark-plum octagonal faceted base mound with green edge mottling &
--     7 jagged serrated emerald-to-lime leaves sprouting around the base
--   • Tall crisp 8-sided tapered stalk: vibrant forest-green with vertical
--     dark-blue stripes on the lower 65%, transitioning cleanly to deep
--     navy-blue on the upper sharp forward crook into the rear skull!
--   • 5 crisp serrated bright-green calyx leaves fanning behind the head
--   • True 8-sided FLAT-FACETED octagonal bell head: deep navy-cobalt rear
--     half -> icy creamy-white front slope with 4 crisp solid hot-magenta
--     longitudinal stripes & 4 hot-magenta center diamond spots (zero smear!)
--   • Bold circular protruding raspberry-magenta lip ring fused 1:1 with the
--     head + 16 sharp white inward fangs + stepped dark-crimson-to-black maw!
-- ============================================================================

local BabaMeshMat = CreateMaterial("tbmg_firebaba_mesh_v2", "UnlitGeneric", {
    ["$basetexture"] = "color/white",
    ["$vertexcolor"] = 1,
    ["$nocull"]      = 1,
    ["$color"]       = "[1 1 1]",
})

local SlimeMat = Material("effects/slime1")

local FSTATE_IDLE        = 0
local FSTATE_COIL        = 1
local FSTATE_LUNGE       = 2
local FSTATE_CHOMPING    = 3
local FSTATE_SPITOUT     = 4
local FSTATE_FIRE_CHARGE = 5
local FSTATE_DEAD        = 6
local FSTATE_STEM_CUT    = 7
local FSTATE_REGROW      = 8

local BUMP_DIRS = {
    [1] = { dir = Vector( 0.05,  0.00,  0.99):GetNormalized(), push = 18.0, radius = 0.62 },
    [2] = { dir = Vector( 0.05,  0.99,  0.14):GetNormalized(), push = 19.0, radius = 0.60 },
    [3] = { dir = Vector( 0.05, -0.99,  0.14):GetNormalized(), push = 19.0, radius = 0.60 },
    [4] = { dir = Vector( 0.05,  0.00, -0.99):GetNormalized(), push = 18.0, radius = 0.62 },
    [5] = { dir = Vector( 0.14,  0.70,  0.70):GetNormalized(), push = 18.0, radius = 0.60 },
    [6] = { dir = Vector( 0.14, -0.70,  0.70):GetNormalized(), push = 18.0, radius = 0.60 },
    [7] = { dir = Vector( 0.12, -0.72, -0.68):GetNormalized(), push = 20.0, radius = 0.62 },
    [8] = { dir = Vector( 0.12,  0.72, -0.68):GetNormalized(), push = 20.0, radius = 0.62 },
}

local OPPOSITE_KICK_ZONE = {
    [1] = 4, [2] = 7, [3] = 8, [4] = 1, [5] = 7, [6] = 8,
}

local SUN_DIR         = Vector(0.45, 0.30, 0.84):GetNormalized()
local STATIC_VIEW_DIR = Vector(0.74, 0.22, 0.62):GetNormalized()
local STATIC_HALF_DIR = (SUN_DIR + STATIC_VIEW_DIR):GetNormalized()

local math_cos   = math.cos
local math_sin   = math.sin
local math_acos  = math.acos
local math_max   = math.max
local math_min   = math.min
local math_abs   = math.abs
local math_pow   = math.pow
local math_sqrt  = math.sqrt
local math_floor = math.floor
local math_Clamp = math.Clamp
local math_pi    = math.pi

local TMP_MAT     = Matrix()
local TMP_VEC     = Vector()
local TMP_VEC2    = Vector()
local TMP_SCL     = Vector()
local TMP_ANG     = Angle()
local TMP_COL_VEC = Vector(1, 1, 1)
local TMP_COLOR   = Color(255, 165, 65, 235)

local function ShadeBaba(nx, ny, nz, baseR, baseG, baseB, specStrength)
    local sx, sy, sz = SUN_DIR.x, SUN_DIR.y, SUN_DIR.z
    local vx, vy, vz = STATIC_VIEW_DIR.x, STATIC_VIEW_DIR.y, STATIC_VIEW_DIR.z
    local hx, hy, hz = STATIC_HALF_DIR.x, STATIC_HALF_DIR.y, STATIC_HALF_DIR.z

    local ndotl = nx * sx + ny * sy + nz * sz
    local halfLambert = ndotl * 0.40 + 0.60
    local ndotv = math_abs(nx * vx + ny * vy + nz * vz)
    local rim = (1.0 - ndotv) * (1.0 - ndotv) * 0.12
    local ndoth = math_max(0, nx * hx + ny * hy + nz * hz)
    local h2 = ndoth * ndoth
    local spec = (h2 * h2 * h2 * h2) * (specStrength or 0.10)

    local shade = halfLambert + rim
    local r = baseR * shade + spec * 0.55
    local g = baseG * shade + spec * 0.55
    local b = baseB * shade + spec * 0.62
    if r > 1 then r = 1 elseif r < 0 then r = 0 end
    if g > 1 then g = 1 elseif g < 0 then g = 0 end
    if b > 1 then b = 1 elseif b < 0 then b = 0 end
    return r * 255, g * 255, b * 255
end

-- ============================================================================
-- EXACT 8-SIDED OCTAGONAL VERTEX RING (16 vertices lying strictly on 8 flat edges!)
-- Even indices = exact octagon corners; Odd indices = exact flat-edge midpoints!
-- ============================================================================
local OCT_U = 16
local OCT_Y, OCT_Z = {}, {}
for iu = 0, OCT_U do
    local k   = math_floor(iu / 2) % 8
    local sub = iu % 2
    local a0  = (k + 0.5) * (math_pi * 0.25)
    if sub == 0 then
        OCT_Y[iu] = math_cos(a0)
        OCT_Z[iu] = math_sin(a0)
    else
        local a1 = (k + 1.5) * (math_pi * 0.25)
        OCT_Y[iu] = (math_cos(a0) + math_cos(a1)) * 0.5
        OCT_Z[iu] = (math_sin(a0) + math_sin(a1)) * 0.5
    end
end

-- Crisp 8-ring Phantom Hourglass / Spirit Tracks "ball + wineglass waist" octagonal head profile!
-- iv=0..1 form the little rounded rear bump/knob; iv=2..4 form the bulbous dome; iv=5..7 pinch INWARD like a wineglass neck!
local BELL_V = 7
local BELL_X = { [0] = -29.5, [1] = -25.8, [2] = -19.0, [3] = -8.5, [4] = 2.0,  [5] = 11.0, [6] = 17.5, [7] = 22.0 }
local BELL_R = { [0] =   0.0, [1] =   9.5, [2] =  23.2, [3] = 30.6, [4] = 29.8, [5] = 22.8, [6] = 15.8, [7] = 13.0 }

-- Exact Nintendo PH/ST Fire Baba bold color pattern (zero diagonal smearing!)
local function GetOctBabaColor(iv, iu)
    local uMod = iu % 16
    if iv == 0 then
        -- Little rear stem-knob bump (dark emerald-navy nub!)
        return 0.12, 0.42, 0.24
    elseif iv <= 3 then
        -- Chunky rear half: deep rich cobalt/navy blue!
        local f = (iv - 1) / 2.0
        local facetShade = ((math_floor(uMod / 2) % 2) == 0) and 1.0 or 0.88
        return Lerp(f, 0.07, 0.14) * facetShade, Lerp(f, 0.20, 0.36) * facetShade, Lerp(f, 0.40, 0.62) * facetShade
    end

    -- Front sloped half (iv = 4..7): bright icy-white panels with 4 sharp magenta stripes & 4 magenta center spots!
    local isStripe = (uMod == 0 or uMod == 4 or uMod == 8 or uMod == 12)
    local isSpot   = (iv == 5) and (uMod == 2 or uMod == 6 or uMod == 10 or uMod == 14)

    if isStripe then
        return 0.86, 0.05, 0.38
    elseif isSpot then
        return 0.90, 0.06, 0.42
    elseif iv == 7 then
        -- Seamless wineglass-waist collar transition into magenta lip
        return 0.82, 0.08, 0.38
    else
        -- Crisp icy white-blue front octagonal panels
        local panelTint = (iv == 4) and 0.84 or 0.94
        return 0.86 * panelTint, 0.90 * panelTint, 0.97 * panelTint
    end
end

-- ============================================================================
-- SHARED GPU-CACHED STATIC IMESHES (Built ONCE in VRAM!)
-- ============================================================================
local BABA_MESHES_BUILT = false
local MESH_BASE_MOUND   = nil
local MESH_BACK_CALYX   = nil
local MESH_HEAD_BELL    = nil
local MESH_HEAD_BLANKET = nil
local MESH_MOUTH_RING   = nil
local MESH_MOUTH_CHEW   = nil
local MESH_THROAT_DARK  = nil
local MESH_THROAT_CHEW  = nil
local MESH_THROAT_FIRE  = nil
local MESH_CUT_STEM_CAP = nil

-- Chunky dark-plum octagonal ground mound with mossy green rim + 7 jagged upright-flaring lime/emerald leaves
local function BuildBabaBaseMesh()
    local uMound, vMound = 8, 4
    local leafCount = 7
    local im = Mesh(BabaMeshMat)
    mesh.Begin(im, MATERIAL_TRIANGLES, uMound * vMound * 2 + leafCount * 6)

    local stride = uMound + 1
    local mx, my, mz, mr, mg, mb = {}, {}, {}, {}, {}, {}
    for iv = 0, vMound do
        local vf  = iv / vMound
        local rad = Lerp(vf, 27.0, 11.5)
        local z   = math_sin(vf * math_pi * 0.5) * 14.5
        local row = iv * stride
        for iu = 0, uMound do
            local th  = ((iu % uMound) + 0.5) * (math_pi * 0.25)
            local idx = row + iu
            local c, s = math_cos(th), math_sin(th)
            mx[idx], my[idx], mz[idx] = c * rad, s * rad, z
            local greenEdge = (iv <= 1) and ((iu % 2 == 0) and 0.68 or 0.32) or 0.0
            local br = Lerp(greenEdge, 0.26, 0.16)
            local bg = Lerp(greenEdge, 0.15, 0.52)
            local bb = Lerp(greenEdge, 0.28, 0.18)
            mr[idx], mg[idx], mb[idx] = ShadeBaba(c * 0.5, s * 0.5, 0.85, br, bg, bb, 0.06)
        end
    end
    for iv = 0, vMound - 1 do
        local r0, r1 = iv * stride, (iv + 1) * stride
        for iu = 0, uMound - 1 do
            local i00, i10, i01, i11 = r0 + iu, r0 + iu + 1, r1 + iu, r1 + iu + 1
            TMP_VEC:SetUnpacked(mx[i00], my[i00], mz[i00]) mesh.Position(TMP_VEC) mesh.Color(mr[i00], mg[i00], mb[i00], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(mx[i10], my[i10], mz[i10]) mesh.Position(TMP_VEC) mesh.Color(mr[i10], mg[i10], mb[i10], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(mx[i11], my[i11], mz[i11]) mesh.Position(TMP_VEC) mesh.Color(mr[i11], mg[i11], mb[i11], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(mx[i00], my[i00], mz[i00]) mesh.Position(TMP_VEC) mesh.Color(mr[i00], mg[i00], mb[i00], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(mx[i11], my[i11], mz[i11]) mesh.Position(TMP_VEC) mesh.Color(mr[i11], mg[i11], mb[i11], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(mx[i01], my[i01], mz[i01]) mesh.Position(TMP_VEC) mesh.Color(mr[i01], mg[i01], mb[i01], 255) mesh.AdvanceVertex()
        end
    end

    -- 7 chunky serrated bright emerald-to-lime leaves sticking UP & OUT around the dark plum base (matching Image 8!)
    for i = 0, leafCount - 1 do
        local a = (i / leafCount) * math_pi * 2 + 0.18
        local c, s = math_cos(a), math_sin(a)
        local rx, ry = -s, c
        local len = (i % 2 == 0) and 32 or 26
        local wid = 11.5
        local root = Vector(c * 17, s * 17, 2.0)
        local mid  = Vector(c * (17 + len * 0.48), s * (17 + len * 0.48), 16.5)
        local tip  = Vector(c * (17 + len * 0.90), s * (17 + len * 0.90), 29.0)
        local lPt  = Vector(c * (17 + len * 0.40) - rx * wid, s * (17 + len * 0.40) - ry * wid, 11.5)
        local rPt  = Vector(c * (17 + len * 0.40) + rx * wid, s * (17 + len * 0.40) + ry * wid, 11.5)
        local lTip = Vector(c * (17 + len * 0.72) - rx * (wid * 0.58), s * (17 + len * 0.72) - ry * (wid * 0.58), 22.5)
        local rTip = Vector(c * (17 + len * 0.72) + rx * (wid * 0.58), s * (17 + len * 0.72) + ry * (wid * 0.58), 22.5)

        local rE, gE, bE = ShadeBaba(c * 0.4, s * 0.4, 0.9, 0.10, 0.48, 0.22, 0.05)
        local rM, gM, bM = ShadeBaba(c * 0.4, s * 0.4, 0.9, 0.20, 0.68, 0.18, 0.07)
        local rT, gT, bT = ShadeBaba(c * 0.4, s * 0.4, 0.9, 0.40, 0.92, 0.12, 0.10)

        mesh.Position(root) mesh.Color(rE, gE, bE, 255) mesh.AdvanceVertex()
        mesh.Position(lPt)  mesh.Color(rE, gE, bE, 255) mesh.AdvanceVertex()
        mesh.Position(mid)  mesh.Color(rM, gM, bM, 255) mesh.AdvanceVertex()

        mesh.Position(mid)  mesh.Color(rM, gM, bM, 255) mesh.AdvanceVertex()
        mesh.Position(lPt)  mesh.Color(rE, gE, bE, 255) mesh.AdvanceVertex()
        mesh.Position(lTip) mesh.Color(rT, gT, bT, 255) mesh.AdvanceVertex()

        mesh.Position(mid)  mesh.Color(rM, gM, bM, 255) mesh.AdvanceVertex()
        mesh.Position(lTip) mesh.Color(rT, gT, bT, 255) mesh.AdvanceVertex()
        mesh.Position(tip)  mesh.Color(rT, gT, bT, 255) mesh.AdvanceVertex()

        mesh.Position(root) mesh.Color(rE, gE, bE, 255) mesh.AdvanceVertex()
        mesh.Position(mid)  mesh.Color(rM, gM, bM, 255) mesh.AdvanceVertex()
        mesh.Position(rPt)  mesh.Color(rE, gE, bE, 255) mesh.AdvanceVertex()

        mesh.Position(mid)  mesh.Color(rM, gM, bM, 255) mesh.AdvanceVertex()
        mesh.Position(rTip) mesh.Color(rT, gT, bT, 255) mesh.AdvanceVertex()
        mesh.Position(rPt)  mesh.Color(rE, gE, bE, 255) mesh.AdvanceVertex()

        mesh.Position(mid)  mesh.Color(rM, gM, bM, 255) mesh.AdvanceVertex()
        mesh.Position(tip)  mesh.Color(rT, gT, bT, 255) mesh.AdvanceVertex()
        mesh.Position(rTip) mesh.Color(rT, gT, bT, 255) mesh.AdvanceVertex()
    end
    mesh.End()
    return im
end

-- 5 crisp serrated bright-green calyx leaves fanning radially behind the octagonal skull (-23u!)
local function BuildBabaBackCalyxMesh()
    local count = 5
    local im = Mesh(BabaMeshMat)
    mesh.Begin(im, MATERIAL_TRIANGLES, count * 4)
    for i = 0, count - 1 do
        local roll = (i / count) * 360 + 18
        local ang  = Angle(-12, 0, roll)
        local fwd, right, up = ang:Forward(), ang:Right(), ang:Up()
        local base = -fwd * 24.5
        local mid  = base + up * 21.0 - fwd * 1.5
        local tip  = base + up * 36.0 - fwd * 4.5
        local lPt  = base + up * 17.5 - right * 11.5 - fwd * 2.5
        local rPt  = base + up * 17.5 + right * 11.5 - fwd * 2.5

        local rE, gE, bE = ShadeBaba(fwd.x, fwd.y, fwd.z, 0.12, 0.50, 0.18, 0.05)
        local rT, gT, bT = ShadeBaba(fwd.x, fwd.y, fwd.z, 0.38, 0.88, 0.14, 0.08)

        mesh.Position(base) mesh.Color(rE, gE, bE, 255) mesh.AdvanceVertex()
        mesh.Position(lPt)  mesh.Color(rE, gE, bE, 255) mesh.AdvanceVertex()
        mesh.Position(mid)  mesh.Color(rT, gT, bT, 255) mesh.AdvanceVertex()

        mesh.Position(mid)  mesh.Color(rT, gT, bT, 255) mesh.AdvanceVertex()
        mesh.Position(lPt)  mesh.Color(rE, gE, bE, 255) mesh.AdvanceVertex()
        mesh.Position(tip)  mesh.Color(rT, gT, bT, 255) mesh.AdvanceVertex()

        mesh.Position(base) mesh.Color(rE, gE, bE, 255) mesh.AdvanceVertex()
        mesh.Position(mid)  mesh.Color(rT, gT, bT, 255) mesh.AdvanceVertex()
        mesh.Position(rPt)  mesh.Color(rE, gE, bE, 255) mesh.AdvanceVertex()

        mesh.Position(mid)  mesh.Color(rT, gT, bT, 255) mesh.AdvanceVertex()
        mesh.Position(tip)  mesh.Color(rT, gT, bT, 255) mesh.AdvanceVertex()
        mesh.Position(rPt)  mesh.Color(rE, gE, bE, 255) mesh.AdvanceVertex()
    end
    mesh.End()
    return im
end

-- Exact 8-sided FLAT-FACETED octagonal Fire Baba blue-white-magenta bell head (GPU-cached!)
local function BuildBabaHeadBellMesh()
    local stride = OCT_U + 1
    local px, py, pz, cr, cg, cb = {}, {}, {}, {}, {}, {}

    for iv = 0, BELL_V do
        local x   = BELL_X[iv]
        local rad = BELL_R[iv]
        local row = iv * stride
        local xf  = iv / BELL_V
        for iu = 0, OCT_U do
            local oy, oz = OCT_Y[iu], OCT_Z[iu]
            local idx = row + iu
            px[idx], py[idx], pz[idx] = x, oy * rad, oz * rad

            -- Flat octagonal face normal for crisp Nintendo PH faceted lighting
            local faceAng = (math_floor((iu % 16) / 2) + 1.0) * (math_pi * 0.25)
            local nx, ny, nz = (xf - 0.42) * 0.65, math_cos(faceAng), math_sin(faceAng)
            local invN = 1.0 / math_sqrt(nx * nx + ny * ny + nz * nz)
            nx, ny, nz = nx * invN, ny * invN, nz * invN

            local br, bg, bb = GetOctBabaColor(iv, iu)
            cr[idx], cg[idx], cb[idx] = ShadeBaba(nx, ny, nz, br, bg, bb, 0.12)
        end
    end

    local im = Mesh(BabaMeshMat)
    mesh.Begin(im, MATERIAL_TRIANGLES, OCT_U * BELL_V * 2)
    for iv = 0, BELL_V - 1 do
        local r0, r1 = iv * stride, (iv + 1) * stride
        for iu = 0, OCT_U - 1 do
            local i00, i10, i01, i11 = r0 + iu, r0 + iu + 1, r1 + iu, r1 + iu + 1
            TMP_VEC:SetUnpacked(px[i00], py[i00], pz[i00]) mesh.Position(TMP_VEC) mesh.Color(cr[i00], cg[i00], cb[i00], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(px[i10], py[i10], pz[i10]) mesh.Position(TMP_VEC) mesh.Color(cr[i10], cg[i10], cb[i10], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(px[i11], py[i11], pz[i11]) mesh.Position(TMP_VEC) mesh.Color(cr[i11], cg[i11], cb[i11], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(px[i00], py[i00], pz[i00]) mesh.Position(TMP_VEC) mesh.Color(cr[i00], cg[i00], cb[i00], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(px[i11], py[i11], pz[i11]) mesh.Position(TMP_VEC) mesh.Color(cr[i11], cg[i11], cb[i11], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(px[i01], py[i01], pz[i01]) mesh.Position(TMP_VEC) mesh.Color(cr[i01], cg[i01], cb[i01], 255) mesh.AdvanceVertex()
        end
    end
    mesh.End()
    return im
end

-- Bold protruding wineglass-flared raspberry-magenta trumpet lip ring + 16 razor-sharp white inward fangs!
local function BuildBabaMouthRingMesh()
    local uSides = 16
    local toothCount = 16
    local im = Mesh(BabaMeshMat)
    mesh.Begin(im, MATERIAL_TRIANGLES, uSides * 4 + toothCount * 4)

    for iu = 0, uSides - 1 do
        local a0 = (iu / uSides) * math_pi * 2
        local a1 = ((iu + 1) / uSides) * math_pi * 2
        local c0, s0 = math_cos(a0), math_sin(a0)
        local c1, s1 = math_cos(a1), math_sin(a1)

        -- Wineglass flare: starts narrow at the bell pinch (rBack = 12.8 at x = 21.4) and flares OUT into the magenta lip (rOut = 21.2 at x = 29.5)!
        local rBack, rOut, rIn = 12.8, 21.2, 15.8
        local pB0 = Vector(21.4, c0 * rBack, s0 * rBack)
        local pB1 = Vector(21.4, c1 * rBack, s1 * rBack)
        local pO0 = Vector(29.5, c0 * rOut,  s0 * rOut)
        local pO1 = Vector(29.5, c1 * rOut,  s1 * rOut)
        local pI0 = Vector(30.4, c0 * rIn,   s0 * rIn)
        local pI1 = Vector(30.4, c1 * rIn,   s1 * rIn)

        local rM0, gM0, bM0 = ShadeBaba(0.4, c0, s0, 0.84, 0.05, 0.38, 0.16)
        local rM1, gM1, bM1 = ShadeBaba(0.4, c1, s1, 0.84, 0.05, 0.38, 0.16)
        local rF0, gF0, bF0 = ShadeBaba(0.95, c0 * 0.2, s0 * 0.2, 0.94, 0.10, 0.46, 0.20)
        local rF1, gF1, bF1 = ShadeBaba(0.95, c1 * 0.2, s1 * 0.2, 0.94, 0.10, 0.46, 0.20)

        mesh.Position(pB0) mesh.Color(rM0, gM0, bM0, 255) mesh.AdvanceVertex()
        mesh.Position(pB1) mesh.Color(rM1, gM1, bM1, 255) mesh.AdvanceVertex()
        mesh.Position(pO1) mesh.Color(rM1, gM1, bM1, 255) mesh.AdvanceVertex()
        mesh.Position(pB0) mesh.Color(rM0, gM0, bM0, 255) mesh.AdvanceVertex()
        mesh.Position(pO1) mesh.Color(rM1, gM1, bM1, 255) mesh.AdvanceVertex()
        mesh.Position(pO0) mesh.Color(rM0, gM0, bM0, 255) mesh.AdvanceVertex()

        mesh.Position(pO0) mesh.Color(rF0, gF0, bF0, 255) mesh.AdvanceVertex()
        mesh.Position(pO1) mesh.Color(rF1, gF1, bF1, 255) mesh.AdvanceVertex()
        mesh.Position(pI1) mesh.Color(rF1, gF1, bF1, 255) mesh.AdvanceVertex()
        mesh.Position(pO0) mesh.Color(rF0, gF0, bF0, 255) mesh.AdvanceVertex()
        mesh.Position(pI1) mesh.Color(rF1, gF1, bF1, 255) mesh.AdvanceVertex()
        mesh.Position(pI0) mesh.Color(rF0, gF0, bF0, 255) mesh.AdvanceVertex()
    end

    -- 16 razor-sharp bright-white triangular fangs lining the entire 360-degree inner rim!
    local step = (math_pi * 2) / toothCount
    local aHalf = step * 0.36
    for i = 0, toothCount - 1 do
        local aMid = i * step
        local aL, aR = aMid - aHalf, aMid + aHalf
        local rBase, rTip = 16.2, 9.4
        local pL   = Vector(29.8, math_cos(aL)   * rBase, math_sin(aL)   * rBase)
        local pR   = Vector(29.8, math_cos(aR)   * rBase, math_sin(aR)   * rBase)
        local pIn  = Vector(26.8, math_cos(aMid) * rBase, math_sin(aMid) * rBase)
        local pTip = Vector(29.4, math_cos(aMid) * rTip,  math_sin(aMid) * rTip)

        mesh.Position(pL)   mesh.Color(235, 232, 226, 255) mesh.AdvanceVertex()
        mesh.Position(pR)   mesh.Color(235, 232, 226, 255) mesh.AdvanceVertex()
        mesh.Position(pTip) mesh.Color(255, 252, 248, 255) mesh.AdvanceVertex()

        mesh.Position(pL)   mesh.Color(185, 178, 174, 255) mesh.AdvanceVertex()
        mesh.Position(pTip) mesh.Color(255, 252, 248, 255) mesh.AdvanceVertex()
        mesh.Position(pIn)  mesh.Color(170, 160, 158, 255) mesh.AdvanceVertex()

        mesh.Position(pR)   mesh.Color(185, 178, 174, 255) mesh.AdvanceVertex()
        mesh.Position(pIn)  mesh.Color(170, 160, 158, 255) mesh.AdvanceVertex()
        mesh.Position(pTip) mesh.Color(255, 252, 248, 255) mesh.AdvanceVertex()

        mesh.Position(pR)   mesh.Color(168, 158, 154, 255) mesh.AdvanceVertex()
        mesh.Position(pL)   mesh.Color(168, 158, 154, 255) mesh.AdvanceVertex()
        mesh.Position(pIn)  mesh.Color(156, 146, 142, 255) mesh.AdvanceVertex()
    end

    mesh.End()
    return im
end

-- Concentric ribbed dark-burgundy -> pitch-black circular funnel throat (or blazing fiery orange when charging!)
local function BuildBabaThroatFunnelMesh(isFireGlow, topRad)
    local uSides, vRings = 16, 7
    local stride = uSides + 1
    local openR  = topRad or 15.8
    local px, py, pz, cr, cg, cb = {}, {}, {}, {}, {}, {}

    for iv = 0, vRings do
        local vf  = iv / vRings
        local x   = Lerp(vf, 29.8, -12.0)
        local rad = Lerp(vf, openR, 0.0)
        local row = iv * stride
        for iu = 0, uSides do
            local th  = (iu / uSides) * math_pi * 2
            local idx = row + iu
            px[idx], py[idx], pz[idx] = x, math_cos(th) * rad, math_sin(th) * rad

            if isFireGlow then
                cr[idx] = math_min(255, Lerp(vf, 225, 255))
                cg[idx] = math_min(255, Lerp(vf, 60,  230))
                cb[idx] = math_min(255, Lerp(vf, 18,  98))
            else
                local dark = math_pow(1.0 - vf, 1.45)
                local band = (iv % 2 == 0) and 1.0 or 0.78
                cr[idx] = 162 * dark * band
                cg[idx] = 16  * dark * band
                cb[idx] = 40  * dark * band
            end
        end
    end

    local im = Mesh(BabaMeshMat)
    mesh.Begin(im, MATERIAL_TRIANGLES, uSides * vRings * 2)
    for iv = 0, vRings - 1 do
        local r0, r1 = iv * stride, (iv + 1) * stride
        for iu = 0, uSides - 1 do
            local i00, i10, i01, i11 = r0 + iu, r0 + iu + 1, r1 + iu, r1 + iu + 1
            TMP_VEC:SetUnpacked(px[i00], py[i00], pz[i00]) mesh.Position(TMP_VEC) mesh.Color(cr[i00], cg[i00], cb[i00], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(px[i11], py[i11], pz[i11]) mesh.Position(TMP_VEC) mesh.Color(cr[i11], cg[i11], cb[i11], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(px[i10], py[i10], pz[i10]) mesh.Position(TMP_VEC) mesh.Color(cr[i10], cg[i10], cb[i10], 255) mesh.AdvanceVertex()

            TMP_VEC:SetUnpacked(px[i00], py[i00], pz[i00]) mesh.Position(TMP_VEC) mesh.Color(cr[i00], cg[i00], cb[i00], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(px[i01], py[i01], pz[i01]) mesh.Position(TMP_VEC) mesh.Color(cr[i01], cg[i01], cb[i01], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(px[i11], py[i11], pz[i11]) mesh.Position(TMP_VEC) mesh.Color(cr[i11], cg[i11], cb[i11], 255) mesh.AdvanceVertex()
        end
    end
    mesh.End()
    return im
end

-- SPIRIT TRACKS GIANT FLATTENED "BLANKET" MAW (Super wide saucer opening for ground-scoop & airborne pounce!)
local function BuildBabaBlanketMesh()
    local uSides = 16
    local toothCount = 16
    local stride = uSides + 1
    -- Compressed flat along X (-11..+12) and flared MASSIVELY outward in Y/Z (up to 48u wide blanket!)
    local bX = { [0] = -11.0, [1] = -8.5, [2] = -4.5, [3] = 0.0,  [4] = 3.2,  [5] = 6.5,  [6] = 9.5,  [7] = 11.2 }
    local bR = { [0] =   7.0, [1] = 22.0, [2] = 34.0, [3] = 41.5, [4] = 45.5, [5] = 48.0, [6] = 49.5, [7] = 47.0 }
    local px, py, pz, cr, cg, cb = {}, {}, {}, {}, {}, {}

    for iv = 0, BELL_V do
        local x, rad = bX[iv], bR[iv]
        local row = iv * stride
        for iu = 0, OCT_U do
            local oy, oz = OCT_Y[iu], OCT_Z[iu]
            local idx = row + iu
            px[idx], py[idx], pz[idx] = x, oy * rad, oz * rad
            local br, bg, bb = GetOctBabaColor(iv, iu)
            cr[idx], cg[idx], cb[idx] = ShadeBaba(iv >= 4 and 0.65 or -0.45, oy * 0.7, oz * 0.7, br, bg, bb, 0.14)
        end
    end

    -- Outer shell + wide flat magenta blanket rim + inner dark red/black saucer + 16 big fangs
    local triCount = OCT_U * BELL_V * 2 + uSides * 6 + toothCount * 2
    local im = Mesh(BabaMeshMat)
    mesh.Begin(im, MATERIAL_TRIANGLES, triCount)

    -- 1. Wide flattened octagonal exterior shell
    for iv = 0, BELL_V - 1 do
        local r0, r1 = iv * stride, (iv + 1) * stride
        for iu = 0, OCT_U - 1 do
            local i00, i10, i01, i11 = r0 + iu, r0 + iu + 1, r1 + iu, r1 + iu + 1
            TMP_VEC:SetUnpacked(px[i00], py[i00], pz[i00]) mesh.Position(TMP_VEC) mesh.Color(cr[i00], cg[i00], cb[i00], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(px[i10], py[i10], pz[i10]) mesh.Position(TMP_VEC) mesh.Color(cr[i10], cg[i10], cb[i10], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(px[i11], py[i11], pz[i11]) mesh.Position(TMP_VEC) mesh.Color(cr[i11], cg[i11], cb[i11], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(px[i00], py[i00], pz[i00]) mesh.Position(TMP_VEC) mesh.Color(cr[i00], cg[i00], cb[i00], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(px[i11], py[i11], pz[i11]) mesh.Position(TMP_VEC) mesh.Color(cr[i11], cg[i11], cb[i11], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(px[i01], py[i01], pz[i01]) mesh.Position(TMP_VEC) mesh.Color(cr[i01], cg[i01], cb[i01], 255) mesh.AdvanceVertex()
        end
    end

    -- 2. Giant flat hot-magenta lip rim + deep crimson-to-black open saucer throat
    local pCenter = Vector(-4.0, 0, 0)
    for iu = 0, uSides - 1 do
        local a0 = (iu / uSides) * math_pi * 2
        local a1 = ((iu + 1) / uSides) * math_pi * 2
        local c0, s0 = math_cos(a0), math_sin(a0)
        local c1, s1 = math_cos(a1), math_sin(a1)

        local pOut0 = Vector(11.4, c0 * 50.5, s0 * 50.5)
        local pOut1 = Vector(11.4, c1 * 50.5, s1 * 50.5)
        local pIn0  = Vector(12.2, c0 * 39.5, s0 * 39.5)
        local pIn1  = Vector(12.2, c1 * 39.5, s1 * 39.5)
        local pMid0 = Vector(5.0,  c0 * 22.0, s0 * 22.0)
        local pMid1 = Vector(5.0,  c1 * 22.0, s1 * 22.0)

        -- Wide flat magenta lip face
        mesh.Position(pOut0) mesh.Color(232, 24, 114, 255) mesh.AdvanceVertex()
        mesh.Position(pOut1) mesh.Color(232, 24, 114, 255) mesh.AdvanceVertex()
        mesh.Position(pIn1)  mesh.Color(248, 36, 128, 255) mesh.AdvanceVertex()
        mesh.Position(pOut0) mesh.Color(232, 24, 114, 255) mesh.AdvanceVertex()
        mesh.Position(pIn1)  mesh.Color(248, 36, 128, 255) mesh.AdvanceVertex()
        mesh.Position(pIn0)  mesh.Color(248, 36, 128, 255) mesh.AdvanceVertex()

        -- Outer crimson throat ring
        mesh.Position(pIn0)  mesh.Color(156, 16, 44, 255) mesh.AdvanceVertex()
        mesh.Position(pIn1)  mesh.Color(156, 16, 44, 255) mesh.AdvanceVertex()
        mesh.Position(pMid1) mesh.Color(74, 8, 22, 255)   mesh.AdvanceVertex()
        mesh.Position(pIn0)  mesh.Color(156, 16, 44, 255) mesh.AdvanceVertex()
        mesh.Position(pMid1) mesh.Color(74, 8, 22, 255)   mesh.AdvanceVertex()
        mesh.Position(pMid0) mesh.Color(74, 8, 22, 255)   mesh.AdvanceVertex()

        -- Pitch-dark center pit
        mesh.Position(pMid0)   mesh.Color(62, 6, 18, 255) mesh.AdvanceVertex()
        mesh.Position(pMid1)   mesh.Color(62, 6, 18, 255) mesh.AdvanceVertex()
        mesh.Position(pCenter) mesh.Color(10, 2, 6, 255)  mesh.AdvanceVertex()

        -- Back cover of lip rim
        mesh.Position(pOut1) mesh.Color(186, 14, 86, 255) mesh.AdvanceVertex()
        mesh.Position(pOut0) mesh.Color(186, 14, 86, 255) mesh.AdvanceVertex()
        mesh.Position(pIn0)  mesh.Color(196, 18, 92, 255) mesh.AdvanceVertex()
    end

    -- 3. 16 huge fanned white fangs lining the flattened blanket mouth!
    local step = (math_pi * 2) / toothCount
    local aHalf = step * 0.34
    for i = 0, toothCount - 1 do
        local aMid = i * step
        local aL, aR = aMid - aHalf, aMid + aHalf
        local pL   = Vector(12.6, math_cos(aL)   * 41.5, math_sin(aL)   * 41.5)
        local pR   = Vector(12.6, math_cos(aR)   * 41.5, math_sin(aR)   * 41.5)
        local pTip = Vector(13.8, math_cos(aMid) * 28.5, math_sin(aMid) * 28.5)
        mesh.Position(pL)   mesh.Color(235, 232, 226, 255) mesh.AdvanceVertex()
        mesh.Position(pR)   mesh.Color(235, 232, 226, 255) mesh.AdvanceVertex()
        mesh.Position(pTip) mesh.Color(255, 254, 250, 255) mesh.AdvanceVertex()

        mesh.Position(pR)   mesh.Color(195, 190, 184, 255) mesh.AdvanceVertex()
        mesh.Position(pL)   mesh.Color(195, 190, 184, 255) mesh.AdvanceVertex()
        mesh.Position(pTip) mesh.Color(245, 242, 238, 255) mesh.AdvanceVertex()
    end

    mesh.End()
    return im
end

-- MEDIUM-SMALL CONE / WINEGLASS CHEWING MOUTH (Pinches inward to narrow waist, then flares gently out like a small wineglass!)
local function BuildBabaChewMouthMesh()
    local uSides = 16
    local toothCount = 16
    local im = Mesh(BabaMeshMat)
    mesh.Begin(im, MATERIAL_TRIANGLES, uSides * 6 + toothCount * 4)

    for iu = 0, uSides - 1 do
        local a0 = (iu / uSides) * math_pi * 2
        local a1 = ((iu + 1) / uSides) * math_pi * 2
        local c0, s0 = math_cos(a0), math_sin(a0)
        local c1, s1 = math_cos(a1), math_sin(a1)

        -- Wineglass pinch & flare: seamlessly meets bell waist (rBack=12.8 at x=21.4) -> dips IN to rWaist=10.2 -> flares OUT into compact cone rim (rOut=14.6, rIn=9.2)!
        local rBack, rWaist, rOut, rIn = 12.8, 10.2, 14.6, 9.2
        local pB0 = Vector(21.4, c0 * rBack,  s0 * rBack)
        local pB1 = Vector(21.4, c1 * rBack,  s1 * rBack)
        local pW0 = Vector(24.6, c0 * rWaist, s0 * rWaist)
        local pW1 = Vector(24.6, c1 * rWaist, s1 * rWaist)
        local pO0 = Vector(29.4, c0 * rOut,   s0 * rOut)
        local pO1 = Vector(29.4, c1 * rOut,   s1 * rOut)
        local pI0 = Vector(30.2, c0 * rIn,    s0 * rIn)
        local pI1 = Vector(30.2, c1 * rIn,    s1 * rIn)

        local rW0, gW0, bW0 = ShadeBaba(0.25, c0, s0, 0.78, 0.04, 0.34, 0.14)
        local rW1, gW1, bW1 = ShadeBaba(0.25, c1, s1, 0.78, 0.04, 0.34, 0.14)
        local rM0, gM0, bM0 = ShadeBaba(0.45, c0, s0, 0.86, 0.06, 0.40, 0.18)
        local rM1, gM1, bM1 = ShadeBaba(0.45, c1, s1, 0.86, 0.06, 0.40, 0.18)
        local rF0, gF0, bF0 = ShadeBaba(0.95, c0 * 0.2, s0 * 0.2, 0.94, 0.10, 0.46, 0.20)
        local rF1, gF1, bF1 = ShadeBaba(0.95, c1 * 0.2, s1 * 0.2, 0.94, 0.10, 0.46, 0.20)

        -- Pinch-in collar (goes down a bit)
        mesh.Position(pB0) mesh.Color(rW0, gW0, bW0, 255) mesh.AdvanceVertex()
        mesh.Position(pB1) mesh.Color(rW1, gW1, bW1, 255) mesh.AdvanceVertex()
        mesh.Position(pW1) mesh.Color(rW1, gW1, bW1, 255) mesh.AdvanceVertex()
        mesh.Position(pB0) mesh.Color(rW0, gW0, bW0, 255) mesh.AdvanceVertex()
        mesh.Position(pW1) mesh.Color(rW1, gW1, bW1, 255) mesh.AdvanceVertex()
        mesh.Position(pW0) mesh.Color(rW0, gW0, bW0, 255) mesh.AdvanceVertex()

        -- Wineglass flare-out cone (goes back up/out!)
        mesh.Position(pW0) mesh.Color(rW0, gW0, bW0, 255) mesh.AdvanceVertex()
        mesh.Position(pW1) mesh.Color(rW1, gW1, bW1, 255) mesh.AdvanceVertex()
        mesh.Position(pO1) mesh.Color(rM1, gM1, bM1, 255) mesh.AdvanceVertex()
        mesh.Position(pW0) mesh.Color(rW0, gW0, bW0, 255) mesh.AdvanceVertex()
        mesh.Position(pO1) mesh.Color(rM1, gM1, bM1, 255) mesh.AdvanceVertex()
        mesh.Position(pO0) mesh.Color(rM0, gM0, bM0, 255) mesh.AdvanceVertex()

        -- Lip rim face
        mesh.Position(pO0) mesh.Color(rF0, gF0, bF0, 255) mesh.AdvanceVertex()
        mesh.Position(pO1) mesh.Color(rF1, gF1, bF1, 255) mesh.AdvanceVertex()
        mesh.Position(pI1) mesh.Color(rF1, gF1, bF1, 255) mesh.AdvanceVertex()
        mesh.Position(pO0) mesh.Color(rF0, gF0, bF0, 255) mesh.AdvanceVertex()
        mesh.Position(pI1) mesh.Color(rF1, gF1, bF1, 255) mesh.AdvanceVertex()
        mesh.Position(pI0) mesh.Color(rF0, gF0, bF0, 255) mesh.AdvanceVertex()
    end

    -- 16 clean white fangs scaled to the compact wineglass chewing opening!
    local step = (math_pi * 2) / toothCount
    local aHalf = step * 0.36
    for i = 0, toothCount - 1 do
        local aMid = i * step
        local aL, aR = aMid - aHalf, aMid + aHalf
        local rBase, rTip = 9.6, 5.6
        local pL   = Vector(29.8, math_cos(aL)   * rBase, math_sin(aL)   * rBase)
        local pR   = Vector(29.8, math_cos(aR)   * rBase, math_sin(aR)   * rBase)
        local pIn  = Vector(27.0, math_cos(aMid) * rBase, math_sin(aMid) * rBase)
        local pTip = Vector(29.4, math_cos(aMid) * rTip,  math_sin(aMid) * rTip)

        mesh.Position(pL)   mesh.Color(235, 232, 226, 255) mesh.AdvanceVertex()
        mesh.Position(pR)   mesh.Color(235, 232, 226, 255) mesh.AdvanceVertex()
        mesh.Position(pTip) mesh.Color(255, 252, 248, 255) mesh.AdvanceVertex()

        mesh.Position(pL)   mesh.Color(185, 178, 174, 255) mesh.AdvanceVertex()
        mesh.Position(pTip) mesh.Color(255, 252, 248, 255) mesh.AdvanceVertex()
        mesh.Position(pIn)  mesh.Color(170, 160, 158, 255) mesh.AdvanceVertex()

        mesh.Position(pR)   mesh.Color(185, 178, 174, 255) mesh.AdvanceVertex()
        mesh.Position(pIn)  mesh.Color(170, 160, 158, 255) mesh.AdvanceVertex()
        mesh.Position(pTip) mesh.Color(255, 252, 248, 255) mesh.AdvanceVertex()

        mesh.Position(pR)   mesh.Color(168, 158, 154, 255) mesh.AdvanceVertex()
        mesh.Position(pL)   mesh.Color(168, 158, 154, 255) mesh.AdvanceVertex()
        mesh.Position(pIn)  mesh.Color(156, 146, 142, 255) mesh.AdvanceVertex()
    end

    mesh.End()
    return im
end

-- Sliced green plant stem cross-section cap (shown when stem is cut in two!)
local function BuildCutStemCapMesh()
    local uSides = 12
    local im = Mesh(BabaMeshMat)
    mesh.Begin(im, MATERIAL_TRIANGLES, uSides * 2)
    local pCenter = Vector(0, 0, 0.8)
    for iu = 0, uSides - 1 do
        local a0 = (iu / uSides) * math_pi * 2
        local a1 = ((iu + 1) / uSides) * math_pi * 2
        local pOut0 = Vector(math_cos(a0) * 11.2, math_sin(a0) * 11.2, 0)
        local pOut1 = Vector(math_cos(a1) * 11.2, math_sin(a1) * 11.2, 0)
        local pIn0  = Vector(math_cos(a0) * 8.2,  math_sin(a0) * 8.2,  0.4)
        local pIn1  = Vector(math_cos(a1) * 8.2,  math_sin(a1) * 8.2,  0.4)

        mesh.Position(pOut0) mesh.Color(42, 138, 62, 255) mesh.AdvanceVertex()
        mesh.Position(pOut1) mesh.Color(42, 138, 62, 255) mesh.AdvanceVertex()
        mesh.Position(pIn1)  mesh.Color(174, 242, 136, 255) mesh.AdvanceVertex()
        mesh.Position(pIn0)  mesh.Color(174, 242, 136, 255) mesh.AdvanceVertex()
        mesh.Position(pIn1)  mesh.Color(174, 242, 136, 255) mesh.AdvanceVertex()
        mesh.Position(pCenter) mesh.Color(218, 255, 182, 255) mesh.AdvanceVertex()
    end
    mesh.End()
    return im
end

local function EnsureBabaMeshes()
    if BABA_MESHES_BUILT then return end
    BABA_MESHES_BUILT = true
    MESH_BASE_MOUND   = BuildBabaBaseMesh()
    MESH_BACK_CALYX   = BuildBabaBackCalyxMesh()
    MESH_HEAD_BELL    = BuildBabaHeadBellMesh()
    MESH_HEAD_BLANKET = BuildBabaBlanketMesh()
    MESH_MOUTH_RING   = BuildBabaMouthRingMesh()
    MESH_MOUTH_CHEW   = BuildBabaChewMouthMesh()
    MESH_THROAT_DARK  = BuildBabaThroatFunnelMesh(false, 15.8)
    MESH_THROAT_CHEW  = BuildBabaThroatFunnelMesh(false, 10.4)
    MESH_THROAT_FIRE  = BuildBabaThroatFunnelMesh(true, 15.8)
    MESH_CUT_STEM_CAP = BuildCutStemCapMesh()
end

local function DrawBabaIMesh(im, pos, ang, sx, sy, sz)
    if not im then return end
    TMP_MAT:Identity()
    TMP_MAT:Translate(pos)
    TMP_MAT:Rotate(ang)
    if sx ~= 1 or sy ~= 1 or sz ~= 1 then
        TMP_SCL:SetUnpacked(sx, sy, sz)
        TMP_MAT:Scale(TMP_SCL)
    end
    cam.PushModelMatrix(TMP_MAT)
        im:Draw()
    cam.PopModelMatrix()
end

-- ============================================================================
-- ZERO-ALLOCATION DYNAMIC STRUGGLE-BUMP OCTAGONAL HEAD (ONLY runs during 0.54s punches!)
-- ============================================================================
local DYN_STRIDE = OCT_U + 1
local SCR_PX, SCR_PY, SCR_PZ = {}, {}, {}
local SCR_CR, SCR_CG, SCR_CB = {}, {}, {}
local B_DX, B_DY, B_DZ, B_PP, B_IR = {}, {}, {}, {}, {}

local function DrawDeformedBabaHead(headPos, headAng, sx, sy, sz, activeBumps, now)
    local fwd, right, up = headAng:Forward(), headAng:Right(), headAng:Up()
    local fx, fy, fz     = fwd.x, fwd.y, fwd.z
    local rxA, ryA, rzA  = right.x, right.y, right.z
    local uxA, uyA, uzA  = up.x, up.y, up.z
    local hpx, hpy, hpz  = headPos.x, headPos.y, headPos.z

    local bumpCount = #activeBumps
    for bi = 1, bumpCount do
        local b = activeBumps[bi]
        local age = now - b.born
        local pop = 0
        if age > 0 then
            local frac = math_Clamp(age / b.life, 0, 1)
            pop = (frac < 0.18) and math_sin((frac / 0.18) * (math_pi * 0.5))
                or math_pow(math_cos(((frac - 0.18) / 0.82) * (math_pi * 0.5)), 1.35)
        end
        B_DX[bi], B_DY[bi], B_DZ[bi] = b.dir.x, b.dir.y, b.dir.z
        B_PP[bi], B_IR[bi] = b.push * pop, 1.0 / b.radius
    end

    for iv = 0, BELL_V do
        local x   = BELL_X[iv] * sx
        local rad = BELL_R[iv]
        local row = iv * DYN_STRIDE
        local xf  = iv / BELL_V
        -- Lock rear stem seam (iv=0..1) and front mouth seam (iv=7) to 0 displacement so punching NEVER detaches the mouth!
        local seamLock = (iv <= 1 or iv >= BELL_V) and 0.0 or ((iv == 2 or iv == BELL_V - 1) and 0.45 or 1.0)
        for iu = 0, OCT_U do
            local oy, oz = OCT_Y[iu], OCT_Z[iu]
            local lx, ly, lz = x, oy * rad * sy, oz * rad * sz

            local ux = (xf * 2 - 1) * 0.65
            local uy, uz = oy * 0.76, oz * 0.76
            local uLen = math_sqrt(ux * ux + uy * uy + uz * uz)
            if uLen > 0.001 then ux, uy, uz = ux / uLen, uy / uLen, uz / uLen end

            local stretch = 0
            if seamLock > 0 then
                for bi = 1, bumpCount do
                    local dot = ux * B_DX[bi] + uy * B_DY[bi] + uz * B_DZ[bi]
                    if dot > 0.15 then
                        if dot > 1 then dot = 1 end
                        local fall = 1.0 - math_acos(dot) * B_IR[bi]
                        if fall > 0 then
                            local tent = fall * fall * (3.0 - 2.0 * fall)
                            local disp = tent * B_PP[bi] * seamLock
                            lx = lx + B_DX[bi] * disp
                            ly = ly + B_DY[bi] * disp
                            lz = lz + B_DZ[bi] * disp
                            if tent > stretch then stretch = tent end
                        end
                    end
                end
            end

            local idx = row + iu
            SCR_PX[idx] = hpx + fx * lx + rxA * ly + uxA * lz
            SCR_PY[idx] = hpy + fy * lx + ryA * ly + uyA * lz
            SCR_PZ[idx] = hpz + fz * lx + rzA * ly + uzA * lz

            local br, bg, bb = GetOctBabaColor(iv, iu)
            SCR_CR[idx], SCR_CG[idx], SCR_CB[idx] = ShadeBaba(ux, uy, uz, math_min(1, br + stretch * 0.18), math_min(1, bg + stretch * 0.14), math_min(1, bb + stretch * 0.12), 0.14 + stretch * 0.15)
        end
    end

    mesh.Begin(MATERIAL_TRIANGLES, OCT_U * BELL_V * 2)
    for iv = 0, BELL_V - 1 do
        local r0, r1 = iv * DYN_STRIDE, (iv + 1) * DYN_STRIDE
        for iu = 0, OCT_U - 1 do
            local i00, i10, i01, i11 = r0 + iu, r0 + iu + 1, r1 + iu, r1 + iu + 1
            TMP_VEC:SetUnpacked(SCR_PX[i00], SCR_PY[i00], SCR_PZ[i00]) mesh.Position(TMP_VEC) mesh.Color(SCR_CR[i00], SCR_CG[i00], SCR_CB[i00], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(SCR_PX[i10], SCR_PY[i10], SCR_PZ[i10]) mesh.Position(TMP_VEC) mesh.Color(SCR_CR[i10], SCR_CG[i10], SCR_CB[i10], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(SCR_PX[i11], SCR_PY[i11], SCR_PZ[i11]) mesh.Position(TMP_VEC) mesh.Color(SCR_CR[i11], SCR_CG[i11], SCR_CB[i11], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(SCR_PX[i00], SCR_PY[i00], SCR_PZ[i00]) mesh.Position(TMP_VEC) mesh.Color(SCR_CR[i00], SCR_CG[i00], SCR_CB[i00], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(SCR_PX[i11], SCR_PY[i11], SCR_PZ[i11]) mesh.Position(TMP_VEC) mesh.Color(SCR_CR[i11], SCR_CG[i11], SCR_CB[i11], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(SCR_PX[i01], SCR_PY[i01], SCR_PZ[i01]) mesh.Position(TMP_VEC) mesh.Color(SCR_CR[i01], SCR_CG[i01], SCR_CB[i01], 255) mesh.AdvanceVertex()
        end
    end
    mesh.End()
end

-- ============================================================================
-- SINGLE-DRAW-CALL 8-SIDED GREEN-STRIPED -> NAVY-BLUE TAPERED CROOKED STALK!
-- ============================================================================
local STEM_RINGS = 11
local STEM_SIDES = 8
local STEM_COS, STEM_SIN = {}, {}
for s = 0, STEM_SIDES do
    local a = (s / STEM_SIDES) * math_pi * 2
    STEM_COS[s] = math_cos(a)
    STEM_SIN[s] = math_sin(a)
end
local SP_X, SP_Y, SP_Z, SP_RAD = {}, {}, {}, {}
local STEM_RX, STEM_RY, STEM_RZ = {}, {}, {}
local STEM_CR, STEM_CG, STEM_CB = {}, {}, {}

local function DrawFireBabaStem(p0x, p0y, p0z, b1x, b1y, b1z, b2x, b2y, b2z, p3x, p3y, p3z, rightX, rightY)
    local a1x, a1y, a1z = p0x + (b1x - p0x) * 0.80, p0y + (b1y - p0y) * 0.80, p0z + (b1z - p0z) * 0.80
    local c1x, c1y, c1z = b1x + (b2x - b1x) * 0.20, b1y + (b2y - b1y) * 0.20, b1z + (b2z - b1z) * 0.20
    local a2x, a2y, a2z = b1x + (b2x - b1x) * 0.80, b1y + (b2y - b1y) * 0.80, b1z + (b2z - b1z) * 0.80
    local c2x, c2y, c2z = b2x + (p3x - b2x) * 0.24, b2y + (p3y - b2y) * 0.24, b2z + (p3z - b2z) * 0.24

    -- Thick tapered lower stalk (rad 12.2 at ground -> 5.0 at sharp upper crook!)
    SP_X[0],  SP_Y[0],  SP_Z[0],  SP_RAD[0]  = p0x, p0y, p0z, 12.2
    SP_X[1],  SP_Y[1],  SP_Z[1],  SP_RAD[1]  = p0x + (a1x - p0x) * 0.50, p0y + (a1y - p0y) * 0.50, p0z + (a1z - p0z) * 0.50, 9.8
    SP_X[2],  SP_Y[2],  SP_Z[2],  SP_RAD[2]  = a1x, a1y, a1z, 8.2
    SP_X[3],  SP_Y[3],  SP_Z[3],  SP_RAD[3]  = 0.25 * a1x + 0.50 * b1x + 0.25 * c1x, 0.25 * a1y + 0.50 * b1y + 0.25 * c1y, 0.25 * a1z + 0.50 * b1z + 0.25 * c1z, 7.4
    SP_X[4],  SP_Y[4],  SP_Z[4],  SP_RAD[4]  = c1x, c1y, c1z, 6.8
    SP_X[5],  SP_Y[5],  SP_Z[5],  SP_RAD[5]  = c1x + (a2x - c1x) * 0.50, c1y + (a2y - c1y) * 0.50, c1z + (a2z - c1z) * 0.50, 6.0
    SP_X[6],  SP_Y[6],  SP_Z[6],  SP_RAD[6]  = a2x, a2y, a2z, 5.4
    SP_X[7],  SP_Y[7],  SP_Z[7],  SP_RAD[7]  = 0.25 * a2x + 0.50 * b2x + 0.25 * c2x, 0.25 * a2y + 0.50 * b2y + 0.25 * c2y, 0.25 * a2z + 0.50 * b2z + 0.25 * c2z, 5.4
    SP_X[8],  SP_Y[8],  SP_Z[8],  SP_RAD[8]  = c2x, c2y, c2z, 5.0
    SP_X[9],  SP_Y[9],  SP_Z[9],  SP_RAD[9]  = c2x + (p3x - c2x) * 0.55, c2y + (p3y - c2y) * 0.55, c2z + (p3z - c2z) * 0.55, 4.7
    SP_X[10], SP_Y[10], SP_Z[10], SP_RAD[10] = p3x, p3y, p3z, 4.5

    local sx, sy, sz = SUN_DIR.x, SUN_DIR.y, SUN_DIR.z
    local stride = STEM_SIDES + 1

    for i = 0, STEM_RINGS - 1 do
        local cx, cy, cz, rad = SP_X[i], SP_Y[i], SP_Z[i], SP_RAD[i]
        local iPrev = (i > 0) and (i - 1) or 0
        local iNext = (i < STEM_RINGS - 1) and (i + 1) or (STEM_RINGS - 1)
        local tx = SP_X[iNext] - SP_X[iPrev]
        local ty = SP_Y[iNext] - SP_Y[iPrev]
        local tz = SP_Z[iNext] - SP_Z[iPrev]
        local tLen = math_sqrt(tx * tx + ty * ty + tz * tz)
        if tLen > 0.001 then tx, ty, tz = tx / tLen, ty / tLen, tz / tLen else tx, ty, tz = 0, 0, 1 end

        local bx = -tz * rightY
        local by =  tz * rightX
        local bz =  tx * rightY - ty * rightX
        local bLen = math_sqrt(bx * bx + by * by + bz * bz)
        if bLen > 0.001 then bx, by, bz = bx / bLen, by / bLen, bz / bLen else bx, by, bz = 1, 0, 0 end

        -- Exact Fire Baba stalk color (Image 8!): emerald green with dark-blue vertical stripes -> solid deep navy crook!
        local blueFrac = math_Clamp((i - 4) / 2.2, 0, 1)
        local row = i * stride
        for s = 0, STEM_SIDES do
            local cs, sn = STEM_COS[s], STEM_SIN[s]
            local nx = rightX * cs + bx * sn
            local ny = rightY * cs + by * sn
            local nz = bz * sn
            local idx = row + s
            STEM_RX[idx], STEM_RY[idx], STEM_RZ[idx] = cx + nx * rad, cy + ny * rad, cz + nz * rad

            local isBlueStripe = ((s % 2) == 1) and 0.65 or 0.0
            local mixBlue = math_max(blueFrac, isBlueStripe * (1.0 - blueFrac * 0.5))
            local baseR = Lerp(mixBlue, 0.24, 0.11)
            local baseG = Lerp(mixBlue, 0.62, 0.29)
            local baseB = Lerp(mixBlue, 0.18, 0.52)

            local shade = (nx * sx + ny * sy + nz * sz) * 0.36 + 0.68
            STEM_CR[idx] = math_min(255, baseR * shade * 255)
            STEM_CG[idx] = math_min(255, baseG * shade * 255)
            STEM_CB[idx] = math_min(255, baseB * shade * 255)
        end
    end

    mesh.Begin(MATERIAL_TRIANGLES, (STEM_RINGS - 1) * STEM_SIDES * 2)
    for i = 0, STEM_RINGS - 2 do
        local r0, r1 = i * stride, (i + 1) * stride
        for s = 0, STEM_SIDES - 1 do
            local i00, i10, i01, i11 = r0 + s, r0 + s + 1, r1 + s, r1 + s + 1
            TMP_VEC:SetUnpacked(STEM_RX[i00], STEM_RY[i00], STEM_RZ[i00]) mesh.Position(TMP_VEC) mesh.Color(STEM_CR[i00], STEM_CG[i00], STEM_CB[i00], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(STEM_RX[i10], STEM_RY[i10], STEM_RZ[i10]) mesh.Position(TMP_VEC) mesh.Color(STEM_CR[i10], STEM_CG[i10], STEM_CB[i10], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(STEM_RX[i11], STEM_RY[i11], STEM_RZ[i11]) mesh.Position(TMP_VEC) mesh.Color(STEM_CR[i11], STEM_CG[i11], STEM_CB[i11], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(STEM_RX[i00], STEM_RY[i00], STEM_RZ[i00]) mesh.Position(TMP_VEC) mesh.Color(STEM_CR[i00], STEM_CG[i00], STEM_CB[i00], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(STEM_RX[i11], STEM_RY[i11], STEM_RZ[i11]) mesh.Position(TMP_VEC) mesh.Color(STEM_CR[i11], STEM_CG[i11], STEM_CB[i11], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(STEM_RX[i01], STEM_RY[i01], STEM_RZ[i01]) mesh.Position(TMP_VEC) mesh.Color(STEM_CR[i01], STEM_CG[i01], STEM_CB[i01], 255) mesh.AdvanceVertex()
        end
    end
    mesh.End()
end

function ENT:Initialize()
    self:SetRenderBounds(Vector(-280, -280, -20), Vector(280, 280, 240))
    self.ActiveBumps    = {}
    self.SeenBumpSeq    = 0
    self.LastHeadPos    = self:GetPos() + Vector(0, 0, 90)
    self.LastAimYaw     = 0
    self.EmberSpray     = {}
    self.WasSpitting    = false
    self.CachedAmbLum   = 0.92
    self.NextLightCheck = 0
end

function ENT:OnRemove()
end

-- Shared Fire Baba head renderer exported for `ent_zelda_firebaba_head` (100% identical art, ZERO ragdoll!)
TBMG_FIREBABA_RENDER = TBMG_FIREBABA_RENDER or {}
function TBMG_FIREBABA_RENDER.DrawHead(headPos, headAng, mode, chewPulse, ambLum, activeBumps, now, fireMode, extraScale)
    EnsureBabaMeshes()
    ambLum = ambLum or 0.92
    extraScale = extraScale or 1.0
    if extraScale <= 0.04 then return end
    TMP_COL_VEC:SetUnpacked(ambLum, ambLum, ambLum)
    BabaMeshMat:SetVector("$color", TMP_COL_VEC)
    render.SetMaterial(BabaMeshMat)

    if mode == "blanket" then
        -- Huge wide flattened Spirit Tracks catcher blanket mouth!
        DrawBabaIMesh(MESH_BACK_CALYX, headPos, headAng, 1.12 * extraScale, 1.38 * extraScale, 1.38 * extraScale)
        DrawBabaIMesh(MESH_HEAD_BLANKET, headPos, headAng, extraScale, extraScale, extraScale)
        return
    end

    chewPulse = chewPulse or 0
    local isClosed = (mode == "closed")
    local isSpit   = (mode == "spit")
    -- Intense Spirit Tracks chewing: heavy squash & stretch backward/forward while keeping mouth 100% welded!
    local headSX, headSY, headSZ
    if isClosed then
        headSX = (1.16 + chewPulse * 0.28) * extraScale
        headSY = (1.16 - chewPulse * 0.20) * extraScale
        headSZ = (1.16 - chewPulse * 0.20) * extraScale
    elseif isSpit then
        headSX = 0.90 * extraScale
        headSY = 1.28 * extraScale
        headSZ = 1.28 * extraScale
    elseif fireMode then
        local fp = (1.06 + math_sin((now or CurTime()) * 22) * 0.04) * extraScale
        headSX, headSY, headSZ = fp, fp, fp
    else
        headSX, headSY, headSZ = extraScale, extraScale, extraScale
    end

    DrawBabaIMesh(MESH_BACK_CALYX, headPos, headAng, headSX, headSY, headSZ)

    local hasActivePunch = isClosed and activeBumps and (#activeBumps > 0)
    if hasActivePunch then
        DrawDeformedBabaHead(headPos, headAng, headSX, headSY, headSZ, activeBumps, now or CurTime())
    else
        DrawBabaIMesh(MESH_HEAD_BELL, headPos, headAng, headSX, headSY, headSZ)
    end

    if isClosed then
        -- Clean medium-small open mouth + dark sealed throat funnel (NO stem bleed-through & NO ragdoll!)
        DrawBabaIMesh(MESH_THROAT_CHEW, headPos, headAng, headSX, headSY, headSZ)
        DrawBabaIMesh(MESH_MOUTH_CHEW, headPos, headAng, headSX, headSY, headSZ)
    else
        if fireMode then
            TMP_COL_VEC:SetUnpacked(1.35, 1.35, 1.35)
            BabaMeshMat:SetVector("$color", TMP_COL_VEC)
            DrawBabaIMesh(MESH_THROAT_FIRE, headPos, headAng, headSX, headSY, headSZ)
            TMP_COL_VEC:SetUnpacked(ambLum, ambLum, ambLum)
            BabaMeshMat:SetVector("$color", TMP_COL_VEC)
        else
            DrawBabaIMesh(MESH_THROAT_DARK, headPos, headAng, headSX, headSY, headSZ)
        end
        DrawBabaIMesh(MESH_MOUTH_RING, headPos, headAng, headSX, headSY, headSZ)
    end
end

function ENT:Draw(flags)
    if flags and bit.band(flags, STUDIO_SHADOWDEPTHTEXTURE) ~= 0 then return end
    EnsureBabaMeshes()

    local now      = CurTime()
    local basePos  = self:GetPos()
    local bx, by, bz = basePos.x, basePos.y, basePos.z
    local st       = self:GetBabaState()
    local elapsed  = now - (self:GetStateStart() or now)
    local yaw      = self:GetAimYaw()
    local yawRad   = math.rad(yaw)
    local fwdX     = math_cos(yawRad)
    local fwdY     = math_sin(yawRad)
    local rightX   = -fwdY
    local rightY   =  fwdX
    local chomping = (st == FSTATE_CHOMPING)
    local fireMode = (st == FSTATE_FIRE_CHARGE)

    -- Lighting update
    if now >= (self.NextLightCheck or 0) then
        self.NextLightCheck = now + 0.18
        local lc = render.GetLightColor(basePos + Vector(0, 0, 72))
        self.CachedAmbLum = math_Clamp(math_max(lc.x, lc.y, lc.z) * 1.35 + 0.36, 0.44, 1.14)
    end
    local ambLum = self.CachedAmbLum

    TMP_COL_VEC:SetUnpacked(ambLum, ambLum, ambLum)
    BabaMeshMat:SetVector("$color", TMP_COL_VEC)
    render.SetMaterial(BabaMeshMat)

    -- STEM CUT STATE (or died while stem was cut): rooted base mound + clean sliced short stem stub (NEVER pop a phantom head back!)
    if st == FSTATE_STEM_CUT or (st == FSTATE_DEAD and self:GetNWBool("TBMG_DiedStemCut", false)) then
        local dieFade = (st == FSTATE_DEAD) and math_Clamp(1.0 - (elapsed - 1.2) / 1.2, 0.08, 1.0) or 1.0
        TMP_ANG:SetUnpacked(0, yaw, 0)
        DrawBabaIMesh(MESH_BASE_MOUND, basePos, TMP_ANG, dieFade, dieFade, dieFade)
        local stubTopZ = bz + 28 * dieFade
        if dieFade > 0.15 then
            DrawFireBabaStem(bx, by, bz + 5, bx, by, bz + 13 * dieFade, bx, by, bz + 21 * dieFade, bx, by, stubTopZ, rightX, rightY)
            TMP_VEC2:SetUnpacked(bx, by, stubTopZ)
            DrawBabaIMesh(MESH_CUT_STEM_CAP, TMP_VEC2, TMP_ANG, dieFade, dieFade, dieFade)
        end
        self.LastHeadPos:SetUnpacked(bx, by, stubTopZ)
        return
    end

    -- Track dual Hand + Leg struggle bumps!
    local seq = self:GetBumpSeq() or 0
    if seq ~= self.SeenBumpSeq then
        self.SeenBumpSeq = seq
        local handZone = math_Clamp(self:GetLastBumpZone() or 1, 1, 6)
        local handCfg  = BUMP_DIRS[handZone] or BUMP_DIRS[1]
        local legZone  = OPPOSITE_KICK_ZONE[handZone] or 4
        local legCfg   = BUMP_DIRS[legZone] or BUMP_DIRS[4]

        self.ActiveBumps[#self.ActiveBumps + 1] = {
            dir    = (handCfg.dir + Vector(math.Rand(-0.09, 0.09), math.Rand(-0.09, 0.09), math.Rand(-0.07, 0.07))):GetNormalized(),
            push   = handCfg.push,
            radius = handCfg.radius,
            born   = now,
            life   = 0.50,
        }
        self.ActiveBumps[#self.ActiveBumps + 1] = {
            dir    = (legCfg.dir + Vector(math.Rand(-0.10, 0.10), math.Rand(-0.10, 0.10), math.Rand(-0.08, 0.08))):GetNormalized(),
            push   = legCfg.push,
            radius = legCfg.radius,
            born   = now + 0.045,
            life   = 0.54,
        }
    end
    local activeBumps = self.ActiveBumps
    for i = #activeBumps, 1, -1 do
        if (now - activeBumps[i].born) >= activeBumps[i].life then
            table.remove(activeBumps, i)
        end
    end

    -- 1. AUTHENTIC SPIRIT TRACKS FIRE BABA SILHOUETTE & ANIMATIONS!
    local sway = math_sin(now * 2.1 + self:EntIndex()) * 4.5
    local hpx  = bx + fwdX * 34 + rightX * sway
    local hpy  = by + fwdY * 34 + rightY * sway
    local hpz  = bz + 92 + math_cos(now * 2.4) * 2.6
    local b1x  = bx - fwdX * 14 + rightX * (sway * 0.22)
    local b1y  = by - fwdY * 14 + rightY * (sway * 0.22)
    local b1z  = bz + 58
    local b2x  = bx - fwdX * 10 + rightX * (sway * 0.62)
    local b2y  = by - fwdY * 10 + rightY * (sway * 0.62)
    local b2z  = bz + 102
    local headPitch = 14.0
    local headRoll  = 0.0
    local headMode  = "normal"
    local chewPulse = 0
    local deathScale = 1.0

    if st == FSTATE_REGROW then
        local rf = math_Clamp(self:GetRegrowFrac() or (elapsed / 1.15), 0, 1)
        local ease = rf * rf * (3.0 - 2.0 * rf)
        hpx = bx + fwdX * Lerp(ease, 4, 34)
        hpy = by + fwdY * Lerp(ease, 4, 34)
        hpz = bz + Lerp(ease, 36, 92)
        b1x = bx - fwdX * Lerp(ease, 2, 14)
        b1y = by - fwdY * Lerp(ease, 2, 14)
        b1z = bz + Lerp(ease, 16, 58)
        b2x = bx - fwdX * Lerp(ease, 2, 10)
        b2y = by - fwdY * Lerp(ease, 2, 10)
        b2z = bz + Lerp(ease, 26, 102)
        headPitch = Lerp(ease, -15.0, 14.0)
    elseif st == FSTATE_COIL then
        -- Coils up high and opens mouth SUPER WIDE & FLATTENED OUT like a big blanket!
        local t = math_Clamp(elapsed / 0.34, 0, 1)
        hpx = bx + fwdX * Lerp(t, 34, 18)
        hpy = by + fwdY * Lerp(t, 34, 18)
        hpz = bz + Lerp(t, 92, 108)
        b1x, b1y, b1z = bx - fwdX * Lerp(t, 14, 28), by - fwdY * Lerp(t, 14, 28), bz + Lerp(t, 58, 66)
        b2x, b2y, b2z = bx - fwdX * Lerp(t, 10, 22), by - fwdY * Lerp(t, 10, 22), bz + 114
        headPitch = Lerp(t, 14.0, 48.0)
        if t >= 0.30 then headMode = "blanket" end
    elseif st == FSTATE_LUNGE then
        -- Lunges ALL THE WAY DOWN TO THE GROUND with giant flat blanket mouth to scoop target up!
        local t = math_Clamp(elapsed / 0.28, 0, 1)
        local strike = self:GetStrikePos()
        local sx0, sy0, sz0 = bx + fwdX * 18, by + fwdY * 18, bz + 106
        local sx1, sy1, sz1 = strike.x, strike.y, bz + 15
        local dx, dy, dz = sx1 - bx, sy1 - by, sz1 - (bz + 5)
        local dLen = math_sqrt(dx * dx + dy * dy + dz * dz)
        if dLen > 192 then
            local sc = 192 / dLen
            sx1, sy1, sz1 = bx + dx * sc, by + dy * sc, (bz + 5) + dz * sc
        end
        hpx = sx0 + (sx1 - sx0) * t
        hpy = sy0 + (sy1 - sy0) * t
        hpz = sz0 + (sz1 - sz0) * t
        local arcLift = math_sin(t * math_pi) * 24 + (1.0 - t) * 28
        b1x = Lerp(0.36, bx, hpx) - fwdX * (16 * (1.0 - t))
        b1y = Lerp(0.36, by, hpy) - fwdY * (16 * (1.0 - t))
        b1z = Lerp(0.36, bz + 5, hpz) + arcLift + 20
        b2x = Lerp(0.72, bx, hpx) - fwdX * (10 * (1.0 - t))
        b2y = Lerp(0.72, by, hpy) - fwdY * (10 * (1.0 - t))
        b2z = Lerp(0.72, bz + 5, hpz) + arcLift + 26
        headPitch = Lerp(t, 52.0, 74.0)
        headMode  = "blanket"
    elseif chomping then
        -- INTENSE SPIRIT TRACKS CHEWING: lifts quickly from scoop, then SWINGS VIOLENTLY back & forth with ferocious chomp squash/stretch!
        local liftT = math_Clamp(elapsed / 0.32, 0, 1)
        liftT = liftT * (2.0 - liftT)
        local chewPhase = now * 12.2
        local swing     = math_sin(chewPhase)
        chewPulse       = math_cos(chewPhase)
        local fbShift   = swing * 34.0 * liftT
        local sideShift = math_sin(chewPhase * 0.5) * 10.0 * liftT
        local shkX, shkY, shkZ = 0, 0, 0
        if now < (self:GetFlinchEnd() or 0) then
            shkX, shkY, shkZ = math.Rand(-4.5, 4.5), math.Rand(-4.5, 4.5), math.Rand(-3.5, 3.5)
        end
        local strike = self:GetStrikePos()
        local upX = bx + fwdX * (24 + fbShift) + rightX * sideShift
        local upY = by + fwdY * (24 + fbShift) + rightY * sideShift
        local upZ = bz + 94 + math_abs(swing) * 14.0 - chewPulse * 8.0
        hpx = Lerp(liftT, strike.x, upX) + shkX
        hpy = Lerp(liftT, strike.y, upY) + shkY
        hpz = Lerp(liftT, bz + 18,  upZ) + shkZ
        b1x = bx - fwdX * Lerp(liftT, 8, 24 - fbShift * 0.55) + rightX * (sideShift * 0.35)
        b1y = by - fwdY * Lerp(liftT, 8, 24 - fbShift * 0.55) + rightY * (sideShift * 0.35)
        b1z = bz + Lerp(liftT, 34, 58 + swing * 8.0)
        b2x = bx - fwdX * Lerp(liftT, 4, 18 - fbShift * 0.80) + rightX * (sideShift * 0.70)
        b2y = by - fwdY * Lerp(liftT, 4, 18 - fbShift * 0.80) + rightY * (sideShift * 0.70)
        b2z = bz + Lerp(liftT, 46, 102 + math_abs(swing) * 10.0)
        headPitch = Lerp(liftT, 66.0, 6.0 + swing * 32.0)
        headRoll  = math_sin(chewPhase * 0.5) * 14.0 * liftT
        headMode  = "closed"
    elseif fireMode then
        local ft  = math_Clamp(elapsed / 0.55, 0, 1)
        local shk = ft * 2.4
        hpx = bx + fwdX * Lerp(ft, 34, 22) + math.Rand(-shk, shk)
        hpy = by + fwdY * Lerp(ft, 34, 22) + math.Rand(-shk, shk)
        hpz = bz + Lerp(ft, 92, 100)
        b1x, b1y, b1z = bx - fwdX * Lerp(ft, 14, 24), by - fwdY * Lerp(ft, 14, 24), bz + 60
        b2x, b2y, b2z = bx - fwdX * Lerp(ft, 10, 20), by - fwdY * Lerp(ft, 10, 20), bz + 108
        headPitch = Lerp(ft, 14.0, -4.0)
    elseif st == FSTATE_SPITOUT then
        -- SPIT OUT BACK TOWARD WHERE THE VICTIM WAS EATEN (forward-and-up launch thrust!)
        local spT = math_Clamp(elapsed / 0.65, 0, 1)
        local aimOut = (spT < 0.62) and 1.0 or (1.0 - (spT - 0.62) / 0.38)
        hpx = bx + fwdX * Lerp(aimOut, 34, 62)
        hpy = by + fwdY * Lerp(aimOut, 34, 62)
        hpz = bz + Lerp(aimOut, 92, 100)
        b1x, b1y, b1z = bx - fwdX * Lerp(aimOut, 14, 4), by - fwdY * Lerp(aimOut, 14, 4), bz + 64
        b2x, b2y, b2z = bx - fwdX * Lerp(aimOut, 10, -20), by - fwdY * Lerp(aimOut, 10, -20), bz + 104
        headPitch = Lerp(aimOut, 14.0, -28.0)
        headMode  = (aimOut > 0.35) and "spit" or "normal"
    elseif st == FSTATE_DEAD then
        local t2 = math_Clamp(elapsed / 0.85, 0, 1)
        t2 = t2 * t2
        deathScale = math_Clamp(1.0 - math.max(0, elapsed - 2.0) / 1.1, 0.05, 1.0)
        hpx = bx + fwdX * Lerp(t2, 34, 82)
        hpy = by + fwdY * Lerp(t2, 34, 82)
        hpz = bz + Lerp(t2, 92, 18) * deathScale
        b1x, b1y, b1z = Lerp(t2, bx - fwdX * 14, bx + fwdX * 18), Lerp(t2, by - fwdY * 14, by + fwdY * 18), Lerp(t2, bz + 58, bz + 24) * deathScale + bz * (1 - deathScale)
        b2x, b2y, b2z = Lerp(t2, bx - fwdX * 10, bx + fwdX * 48), Lerp(t2, by - fwdY * 10, by + fwdY * 48), Lerp(t2, bz + 102, bz + 20) * deathScale + bz * (1 - deathScale)
        headPitch = Lerp(t2, 14.0, 42.0)
        headMode  = "closed"
    end

    self.LastHeadPos:SetUnpacked(hpx, hpy, hpz)
    self.LastAimYaw = yaw

    local headAng = Angle(headPitch, yaw, headRoll)
    local hFwd, hUp = headAng:Forward(), headAng:Up()

    -- 2. DARK PLUM OCTAGONAL MOUND + 7 SERRATED GREEN LEAVES + 8-SIDED GREEN-BLUE STALK!
    TMP_ANG:SetUnpacked(0, yaw, 0)
    DrawBabaIMesh(MESH_BASE_MOUND, basePos, TMP_ANG, deathScale, deathScale, deathScale)
    if deathScale > 0.12 then
        local stemBack = (headMode == "blanket") and 10.0 or ((headMode == "closed") and (24.0 * (1.16 + chewPulse * 0.28) * deathScale) or (24.5 * deathScale))
        local stemTopX = hpx - hFwd.x * stemBack - hUp.x * 2.0
        local stemTopY = hpy - hFwd.y * stemBack - hUp.y * 2.0
        local stemTopZ = hpz - hFwd.z * stemBack - hUp.z * 2.0
        DrawFireBabaStem(bx, by, bz + 5, b1x, b1y, b1z, b2x, b2y, b2z, stemTopX, stemTopY, stemTopZ, rightX, rightY)

        -- 3. HEAD RENDERER (Blanket-Flat Grab / Medium-Small Chew / Upward Sky Spit — ZERO Ragdoll!)
        TBMG_FIREBABA_RENDER.DrawHead(self.LastHeadPos, headAng, headMode, chewPulse, ambLum, activeBumps, now, fireMode, deathScale)
    end
end

function ENT:DrawTranslucent()
    local st = self:GetBabaState()
    if st == FSTATE_DEAD then return end
    local spray = self.EmberSpray
    if st ~= FSTATE_SPITOUT and st ~= FSTATE_FIRE_CHARGE and #spray == 0 then
        self.WasSpitting = false
        return
    end

    local hp = self.LastHeadPos
    if not hp then return end
    local now = CurTime()
    local yawRad = math.rad(self.LastAimYaw or 0)
    local fwdX, fwdY = math_cos(yawRad), math_sin(yawRad)
    local rightX, rightY = -fwdY, fwdX

    if st == FSTATE_SPITOUT then
        local burst = (not self.WasSpitting) and 28 or 3
        self.WasSpitting = true
        for _ = 1, burst do
            if #spray >= 46 then break end
            local fSpd = math.Rand(90, 240)
            local rSpd = math.Rand(-160, 160)
            spray[#spray + 1] = {
                px = hp.x + fwdX * 10 + rightX * math.Rand(-12, 12),
                py = hp.y + fwdY * 10 + rightY * math.Rand(-12, 12),
                pz = hp.z + 24 + math.Rand(-4, 10),
                vx = fwdX * fSpd + rightX * rSpd,
                vy = fwdY * fSpd + rightY * rSpd,
                vz = math.Rand(260, 480),
                born = now,
                life = math.Rand(0.65, 1.25),
                size = math.Rand(6.5, 14.0),
                hot  = math.random() < 0.65,
            }
        end
    elseif st == FSTATE_FIRE_CHARGE then
        self.WasSpitting = false
        if #spray < 24 and math.random() < 0.55 then
            spray[#spray + 1] = {
                px = hp.x + fwdX * 28 + rightX * math.Rand(-10, 10),
                py = hp.y + fwdY * 28 + rightY * math.Rand(-10, 10),
                pz = hp.z + math.Rand(-8, 8),
                vx = fwdX * math.Rand(30, 90) + rightX * math.Rand(-40, 40),
                vy = fwdY * math.Rand(30, 90) + rightY * math.Rand(-40, 40),
                vz = math.Rand(40, 110),
                born = now,
                life = math.Rand(0.30, 0.55),
                size = math.Rand(5.0, 10.5),
                hot  = true,
            }
        end
    else
        self.WasSpitting = false
    end

    if #spray == 0 then return end
    render.SetMaterial(SlimeMat)
    for i = #spray, 1, -1 do
        local s = spray[i]
        local age = now - s.born
        if age >= s.life then
            table.remove(spray, i)
        else
            TMP_VEC:SetUnpacked(s.px + s.vx * age, s.py + s.vy * age, s.pz + s.vz * age - 240 * age * age)
            local alpha = math_Clamp((1 - age / s.life) * 235, 0, 235)
            if s.hot then
                TMP_COLOR.r, TMP_COLOR.g, TMP_COLOR.b, TMP_COLOR.a = 255, 145, 35, alpha
            else
                TMP_COLOR.r, TMP_COLOR.g, TMP_COLOR.b, TMP_COLOR.a = 255, 100, 165, alpha
            end
            render.DrawSprite(TMP_VEC, s.size, s.size * 1.25, TMP_COLOR)
        end
    end
end

hook.Add("PreDrawViewModel", "TBMG_FireBabaHideViewModel", function()
    local lp = LocalPlayer()
    if IsValid(lp) and lp:GetNWBool("TBMG_FireBabaTrapped", false) then return true end
end)

hook.Add("PreDrawPlayerHands", "TBMG_FireBabaHideHands", function()
    local lp = LocalPlayer()
    if IsValid(lp) and lp:GetNWBool("TBMG_FireBabaTrapped", false) then return true end
end)

hook.Add("CalcView", "TBMG_FireBabaLockedThirdPerson", function(ply, pos, angles, fov)
    if not IsValid(ply) or not ply:Alive() then return end
    if not ply:GetNWBool("TBMG_FireBabaTrapped", false) then return end
    local trap = ply:GetNWEntity("TBMG_FireBabaTrapEnt", NULL)
    if not IsValid(trap) then return end

    local headPos = trap.LastHeadPos or (trap:GetPos() + Vector(0, 0, 90))
    local yawRad  = math.rad(trap:GetAimYaw() or 0)
    local fwd     = Vector(math_cos(yawRad), math_sin(yawRad), 0)
    local right   = Vector(-math_sin(yawRad), math_cos(yawRad), 0)

    local isDetachedHead = (trap:GetClass() == "ent_zelda_firebaba_head")
    local desiredCam = isDetachedHead
        and (headPos + fwd * 105 + right * 36 + Vector(0, 0, 34))
        or  (headPos + fwd * 116 + right * 38 + Vector(0, 0, -4))
    local tr = util.TraceLine({
        start  = headPos,
        endpos = desiredCam,
        filter = { trap, ply },
        mask   = MASK_SOLID_BRUSHONLY,
    })
    local camPos = tr.Hit and (tr.HitPos - (desiredCam - headPos):GetNormalized() * 14) or desiredCam

    local bumpAge = CurTime() - (trap:GetLastBumpTime() or 0)
    if bumpAge >= 0 and bumpAge < 0.16 then
        local mag = (1 - bumpAge / 0.16) * 4.2
        camPos = camPos + Vector(math.Rand(-mag, mag), math.Rand(-mag, mag), math.Rand(-mag, mag))
    end

    return {
        origin     = camPos,
        angles     = (headPos - camPos):Angle(),
        fov        = fov,
        drawviewer = false,
    }
end)
