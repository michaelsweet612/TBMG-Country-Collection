include("shared.lua")

-- ============================================================================
-- GIANT FROG CLIENT RENDERER (High-FPS GPU-Cached IMesh + Dynamic Bulge Mesh!)
--   • Plump mottled emerald/olive giant bullfrog with cream-yellow underbelly,
--     pulsing throat vocal sac, wide hinged snout/lower jaw, wet pink-crimson
--     mouth cavity, prominent golden-amber frog eyes with horizontal pupils
--     that actively stare at the target, folded muscular hind legs & webbed
--     feet, and planted front arms!
--   • Ultra-fast glossy bright-red stretchy tongue with sticky bulbous tip!
--   • Visible trapped player/NPC avatar glimpsed inside the slowly opening &
--     closing mouth during Stage 1 (In Mouth)!
--   • Venus Flytrap-style dynamic outward hand-punch & leg-kick bulges pushing
--     out of the frog's cheeks/snout/jaw (Stage 1: In Mouth) and across the
--     frog's swollen churning belly (Stage 2: Swallowed)!
--   • Locked 3rd-person camera framing the Giant Frog (NO interior stomach!).
-- ============================================================================

local FrogSkinMat = CreateMaterial("tbmg_giant_frog_skin_v1", "UnlitGeneric", {
    ["$basetexture"] = "color/white",
    ["$vertexcolor"] = 1,
    ["$nocull"]      = 1,
    ["$color"]       = "[1 1 1]",
})

local SlimeMat = Material("effects/slime1")

local FSTATE_IDLE       = 0
local FSTATE_STARE      = 1
local FSTATE_TONGUE_OUT = 2
local FSTATE_TONGUE_REEL= 3
local FSTATE_IN_MOUTH   = 4
local FSTATE_SWALLOWING = 5
local FSTATE_SWALLOWED  = 6
local FSTATE_SPITOUT    = 7
local FSTATE_DEAD       = 8

-- Frog proportions (imposing ~105u wide x ~92u tall sitting bullfrog!)
local BODY_RX = 46.0
local BODY_RY = 43.0
local BODY_RZ = 34.0

local HEAD_RX = 31.0
local HEAD_RY = 37.5
local HEAD_RZ = 17.5

-- Rich amphibian color palette (mottled forest/emerald back + warm cream belly + glossy red tongue)
local FROG_BACK_RGB   = { 0.22, 0.49, 0.18 }
local FROG_SPOT_RGB   = { 0.13, 0.30, 0.11 }
local FROG_BELLY_RGB  = { 0.78, 0.80, 0.56 }
local FROG_THROAT_RGB = { 0.84, 0.85, 0.62 }
local FROG_MOUTH_RGB  = { 0.78, 0.19, 0.26 }
local FROG_TONGUE_RGB = { 0.94, 0.12, 0.16 }
local FROG_EYE_RGB    = { 0.96, 0.76, 0.16 }
local FROG_PUPIL_RGB  = { 0.04, 0.04, 0.05 }

-- 8 punch/kick bump directions (used on head/cheeks during IN_MOUTH and on bloated belly during SWALLOWED!)
local BUMP_DIRS = {
    [1] = { dir = Vector( 0.18,  0.00,  0.98):GetNormalized(), push = 19.0, radius = 0.56 }, -- Top/back (hand)
    [2] = { dir = Vector( 0.15,  0.96,  0.22):GetNormalized(), push = 22.0, radius = 0.56 }, -- Left flank/cheek (hand)
    [3] = { dir = Vector( 0.15, -0.96,  0.22):GetNormalized(), push = 22.0, radius = 0.56 }, -- Right flank/cheek (hand)
    [4] = { dir = Vector( 0.20,  0.00, -0.98):GetNormalized(), push = 18.0, radius = 0.58 }, -- Lower belly/jaw (leg)
    [5] = { dir = Vector( 0.36,  0.66,  0.66):GetNormalized(), push = 20.0, radius = 0.55 }, -- Upper-left (hand)
    [6] = { dir = Vector( 0.36, -0.66,  0.66):GetNormalized(), push = 20.0, radius = 0.55 }, -- Upper-right (hand)
    [7] = { dir = Vector(-0.18, -0.78, -0.58):GetNormalized(), push = 23.0, radius = 0.60 }, -- Lower-right belly (leg kick)
    [8] = { dir = Vector(-0.18,  0.78, -0.58):GetNormalized(), push = 23.0, radius = 0.60 }, -- Lower-left belly (leg kick)
}

local OPPOSITE_KICK_ZONE = {
    [1] = 4,
    [2] = 7,
    [3] = 8,
    [4] = 1,
    [5] = 7,
    [6] = 8,
}

local STATIC_SUN_DIR  = Vector(0.42, 0.28, 0.86):GetNormalized()
local STATIC_VIEW_DIR = Vector(0.75, 0.22, 0.62):GetNormalized()
local STATIC_HALF_DIR = (STATIC_SUN_DIR + STATIC_VIEW_DIR):GetNormalized()

local math_cos   = math.cos
local math_sin   = math.sin
local math_max   = math.max
local math_min   = math.min
local math_abs   = math.abs
local math_sqrt  = math.sqrt
local math_Clamp = math.Clamp
local math_pi    = math.pi

local TMP_MAT     = Matrix()
local TMP_VEC     = Vector()
local TMP_VEC2    = Vector()
local TMP_SCL     = Vector()
local TMP_ANG     = Angle()
local TMP_COL_VEC = Vector(1, 1, 1)
local TMP_COLOR   = Color(205, 245, 195, 230)

-- Glossy moist amphibian skin vertex shading (zero Vector allocations!)
local function ShadeAmphibian(nx, ny, nz, vx, vy, vz, hx, hy, hz, sx, sy, sz, baseR, baseG, baseB, wetness, stretchBoost)
    local ndotl = nx * sx + ny * sy + nz * sz
    local halfLambert = ndotl * 0.44 + 0.56
    local ndotv = math_abs(nx * vx + ny * vy + nz * vz)
    local rimBase = 1.0 - ndotv
    local rim = (rimBase * rimBase * math_sqrt(rimBase)) * 0.24
    local ndoth = math_max(0, nx * hx + ny * hy + nz * hz)
    local h2 = ndoth * ndoth
    local h4 = h2 * h2
    local spec = (h4 * h4 * h4) * (wetness + stretchBoost * 0.24)
    local shade = halfLambert + rim

    local r = (baseR + stretchBoost * 0.16) * shade + spec * 0.78
    local g = (baseG + stretchBoost * 0.14) * shade + spec * 0.84
    local b = (baseB + stretchBoost * 0.10) * shade + spec * 0.62
    if r > 1 then r = 1 elseif r < 0 then r = 0 end
    if g > 1 then g = 1 elseif g < 0 then g = 0 end
    if b > 1 then b = 1 elseif b < 0 then b = 0 end
    return r * 255, g * 255, b * 255
end

-- Deterministic smooth amphibian skin color blending mottled dark-green dorsal back into cream-yellow belly
local function SampleFrogBodyColor(ux, uy, uz)
    -- Smooth blend from cream belly (uz < -0.22) to emerald green back (uz > 0.15)
    local bellyBlend = math_Clamp((-uz - 0.08) / 0.50, 0, 1)
    bellyBlend = bellyBlend * bellyBlend * (3 - 2 * bellyBlend)

    -- Organic darker olive spots on back & upper flanks
    local s1 = math_sin(ux * 9.5 + uy * 6.2) * math_cos(uy * 10.4 - uz * 5.8)
    local s2 = math_sin(ux * 16.0 - uz * 11.0) * math_sin(uy * 13.5 + ux * 7.0)
    local spotMask = math_Clamp((s1 * 0.65 + s2 * 0.35 - 0.26) * 2.8, 0, 1) * (1.0 - bellyBlend)

    local br = FROG_BACK_RGB[1] * (1 - spotMask) + FROG_SPOT_RGB[1] * spotMask
    local bg = FROG_BACK_RGB[2] * (1 - spotMask) + FROG_SPOT_RGB[2] * spotMask
    local bb = FROG_BACK_RGB[3] * (1 - spotMask) + FROG_SPOT_RGB[3] * spotMask

    local r = br * (1 - bellyBlend) + FROG_BELLY_RGB[1] * bellyBlend
    local g = bg * (1 - bellyBlend) + FROG_BELLY_RGB[2] * bellyBlend
    local b = bb * (1 - bellyBlend) + FROG_BELLY_RGB[3] * bellyBlend
    return r, g, b
end

-- ============================================================================
-- GPU-CACHED STATIC IMESH BUILDERS (Built ONCE and shared by all Giant Frogs!)
-- ============================================================================
local STATIC_BUILT      = false
local MESH_BODY         = nil
local MESH_THROAT_SAC   = nil
local MESH_UPPER_HEAD   = nil
local MESH_UPPER_MOUTH  = nil
local MESH_LOWER_JAW    = nil
local MESH_LOWER_MOUTH  = nil
local MESH_THROAT_CAV   = nil
local MESH_EYE_SOCKET   = nil
local MESH_EYE_BALL     = nil
local MESH_EYE_PUPIL    = nil
local MESH_NOSTRIL      = nil
local MESH_LEGS         = nil

local function BuildEllipsoidMesh(rx, ry, rz, uSteps, vSteps, colorFn, wetness, offsetX, offsetY, offsetZ)
    offsetX, offsetY, offsetZ = offsetX or 0, offsetY or 0, offsetZ or 0
    local sx, sy, sz = STATIC_SUN_DIR.x, STATIC_SUN_DIR.y, STATIC_SUN_DIR.z
    local vx, vy, vz = STATIC_VIEW_DIR.x, STATIC_VIEW_DIR.y, STATIC_VIEW_DIR.z
    local hx, hy, hz = STATIC_HALF_DIR.x, STATIC_HALF_DIR.y, STATIC_HALF_DIR.z

    local px, py, pz = {}, {}, {}
    local cr, cg, cb = {}, {}, {}
    local stride = uSteps + 1

    for iv = 0, vSteps do
        local phi = -math_pi * 0.5 + (iv / vSteps) * math_pi
        local cosP = math_cos(phi)
        local sinP = math_sin(phi)
        local row = iv * stride
        for iu = 0, uSteps do
            local theta = (iu / uSteps) * math_pi * 2
            local ux = cosP * math_cos(theta)
            local uy = cosP * math_sin(theta)
            local uz = sinP
            local idx = row + iu

            px[idx] = ux * rx + offsetX
            py[idx] = uy * ry + offsetY
            pz[idx] = uz * rz + offsetZ

            local nx, ny, nz = ux / rx, uy / ry, uz / rz
            local invL = 1.0 / math_sqrt(nx * nx + ny * ny + nz * nz)
            nx, ny, nz = nx * invL, ny * invL, nz * invL

            local br, bg, bb = colorFn(ux, uy, uz)
            cr[idx], cg[idx], cb[idx] = ShadeAmphibian(nx, ny, nz, vx, vy, vz, hx, hy, hz, sx, sy, sz, br, bg, bb, wetness, 0)
        end
    end

    local im = Mesh(FrogSkinMat)
    mesh.Begin(im, MATERIAL_TRIANGLES, uSteps * vSteps * 2)
    for iv = 0, vSteps - 1 do
        local r0, r1 = iv * stride, (iv + 1) * stride
        for iu = 0, uSteps - 1 do
            local i00, i10 = r0 + iu, r0 + iu + 1
            local i01, i11 = r1 + iu, r1 + iu + 1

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

-- Half-shell frog jaw (upper snout or lower jaw), hinged cleanly at rear (local X shifted forward +12 so pivot is at back of jaw!)
local function BuildFrogJawMesh(isUpper, isInner)
    local uSteps, vSteps = 22, 10
    local phiSign = isUpper and 1 or -1
    local scale = isInner and 0.90 or 1.0
    local rx, ry, rz = HEAD_RX * scale, HEAD_RY * scale, HEAD_RZ * scale
    local xShift = 13.0 -- Pivot is at back of mouth; snout extends forward!

    local sx, sy, sz = STATIC_SUN_DIR.x, STATIC_SUN_DIR.y, STATIC_SUN_DIR.z
    local vx, vy, vz = STATIC_VIEW_DIR.x, STATIC_VIEW_DIR.y, STATIC_VIEW_DIR.z
    local hx, hy, hz = STATIC_HALF_DIR.x, STATIC_HALF_DIR.y, STATIC_HALF_DIR.z

    local px, py, pz = {}, {}, {}
    local cr, cg, cb = {}, {}, {}
    local stride = uSteps + 1

    for iv = 0, vSteps do
        local vFrac = iv / vSteps
        local phi   = vFrac * (math_pi * 0.5) * phiSign
        local cosP  = math_cos(phi)
        local sinP  = math_sin(phi)
        local row   = iv * stride
        for iu = 0, uSteps do
            local theta = (iu / uSteps) * math_pi * 2
            local cosT  = math_cos(theta)
            local ux = cosP * cosT
            local uy = cosP * math_sin(theta)
            local uz = sinP
            local idx = row + iu

            -- Broad blunt bullfrog snout taper
            local frontRound = (ux > 0) and (1.0 + ux * 0.08) or 1.0
            px[idx] = ux * rx * frontRound + xShift
            py[idx] = uy * ry
            pz[idx] = uz * rz + (isInner and (phiSign * 0.9) or 0)

            local nx, ny, nz = ux / rx, uy / ry, uz / rz
            if isInner then nx, ny, nz = -nx, -ny, -nz end
            local invL = 1.0 / math_sqrt(nx * nx + ny * ny + nz * nz)
            nx, ny, nz = nx * invL, ny * invL, nz * invL

            local br, bg, bb
            if isInner then
                -- Rich wet pink-crimson mouth roof/floor fading into dark deep gullet at back
                local gulletFade = math_Clamp((ux + 0.72) / 0.75, 0.14, 1.0)
                br = FROG_MOUTH_RGB[1] * gulletFade
                bg = FROG_MOUTH_RGB[2] * gulletFade
                bb = FROG_MOUTH_RGB[3] * gulletFade
            else
                if isUpper then
                    br, bg, bb = SampleFrogBodyColor(ux, uy, math_max(0.12, uz + 0.25))
                else
                    -- Lower jaw blends green lip edge smoothly into pale cream chin/throat
                    local chinBlend = math_Clamp((-uz) * 1.15, 0, 1)
                    br = FROG_BACK_RGB[1] * (1 - chinBlend) + FROG_THROAT_RGB[1] * chinBlend
                    bg = FROG_BACK_RGB[2] * (1 - chinBlend) + FROG_THROAT_RGB[2] * chinBlend
                    bb = FROG_BACK_RGB[3] * (1 - chinBlend) + FROG_THROAT_RGB[3] * chinBlend
                end
            end
            cr[idx], cg[idx], cb[idx] = ShadeAmphibian(nx, ny, nz, vx, vy, vz, hx, hy, hz, sx, sy, sz, br, bg, bb, isInner and 0.34 or 0.24, 0)
        end
    end

    local im = Mesh(FrogSkinMat)
    mesh.Begin(im, MATERIAL_TRIANGLES, uSteps * vSteps * 2)
    for iv = 0, vSteps - 1 do
        local r0, r1 = iv * stride, (iv + 1) * stride
        for iu = 0, uSteps - 1 do
            local i00, i10 = r0 + iu, r0 + iu + 1
            local i01, i11 = r1 + iu, r1 + iu + 1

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

-- Helper to emit a tapered limb capsule into an active mesh.Begin() triangle list
local function EmitLimbCapsule(p0x, p0y, p0z, p1x, p1y, p1z, r0, r1, segs, colRGB, trisOut)
    local dx, dy, dz = p1x - p0x, p1y - p0y, p1z - p0z
    local len = math_sqrt(dx * dx + dy * dy + dz * dz)
    if len < 0.01 then return end
    local ax, ay, az = dx / len, dy / len, dz / len
    -- Perpendicular basis (u, v)
    local ux, uy, uz
    if math_abs(az) < 0.9 then
        ux, uy, uz = -ay, ax, 0
    else
        ux, uy, uz = 0, -az, ay
    end
    local uL = math_sqrt(ux * ux + uy * uy + uz * uz)
    ux, uy, uz = ux / uL, uy / uL, uz / uL
    local vx = ay * uz - az * uy
    local vy = az * ux - ax * uz
    local vz = ax * uy - ay * ux

    local sx, sy, sz = STATIC_SUN_DIR.x, STATIC_SUN_DIR.y, STATIC_SUN_DIR.z
    local ex, ey, ez = STATIC_VIEW_DIR.x, STATIC_VIEW_DIR.y, STATIC_VIEW_DIR.z
    local hx, hy, hz = STATIC_HALF_DIR.x, STATIC_HALF_DIR.y, STATIC_HALF_DIR.z

    local rings = 4
    local rxA, ryA, rzA, rrA, rgA, rbA = {}, {}, {}, {}, {}, {}
    local stride = segs + 1

    for ir = 0, rings do
        local t = ir / rings
        -- Bulge subtly in middle & round ends like organic frog muscles!
        local endTaper = math_sin(t * math_pi)
        local rad = (r0 * (1 - t) + r1 * t) * (0.55 + 0.45 * math_sqrt(math_max(0.05, endTaper)))
        local cx = p0x + dx * t
        local cy = p0y + dy * t
        local cz = p0z + dz * t
        local row = ir * stride
        for is = 0, segs do
            local ang = (is / segs) * math_pi * 2
            local ca, sa = math_cos(ang), math_sin(ang)
            local nx = ux * ca + vx * sa
            local ny = uy * ca + vy * sa
            local nz = uz * ca + vz * sa
            local idx = row + is
            rxA[idx] = cx + nx * rad
            ryA[idx] = cy + ny * rad
            rzA[idx] = cz + nz * rad
            local r, g, b = ShadeAmphibian(nx, ny, nz, ex, ey, ez, hx, hy, hz, sx, sy, sz, colRGB[1], colRGB[2], colRGB[3], 0.22, 0)
            rrA[idx], rgA[idx], rbA[idx] = r, g, b
        end
    end

    for ir = 0, rings - 1 do
        local row0, row1 = ir * stride, (ir + 1) * stride
        for is = 0, segs - 1 do
            local i00, i10 = row0 + is, row0 + is + 1
            local i01, i11 = row1 + is, row1 + is + 1
            trisOut[#trisOut + 1] = {
                rxA[i00], ryA[i00], rzA[i00], rrA[i00], rgA[i00], rbA[i00],
                rxA[i10], ryA[i10], rzA[i10], rrA[i10], rgA[i10], rbA[i10],
                rxA[i11], ryA[i11], rzA[i11], rrA[i11], rgA[i11], rbA[i11],
            }
            trisOut[#trisOut + 1] = {
                rxA[i00], ryA[i00], rzA[i00], rrA[i00], rgA[i00], rbA[i00],
                rxA[i11], ryA[i11], rzA[i11], rrA[i11], rgA[i11], rbA[i11],
                rxA[i01], ryA[i01], rzA[i01], rrA[i01], rgA[i01], rbA[i01],
            }
        end
    end
end

-- All 4 frog limbs (muscular folded hind thighs/calves + 3-toed webbed hind feet + sturdy front arms & hands) in 1 GPU IMesh!
local function BuildFrogLegsMesh()
    local tris = {}
    local darkGreen  = { 0.19, 0.43, 0.15 }
    local lightGreen = { 0.27, 0.54, 0.20 }
    local webColor   = { 0.34, 0.56, 0.22 }

    for s = -1, 1, 2 do
        -- HIND LEGS: folded bullfrog haunch (hip -> outer knee -> ankle -> 3 webbed toes flat on floor)
        EmitLimbCapsule(-24, s * 28, 22,  -6, s * 54, 34,  18.5, 14.5, 10, darkGreen, tris)  -- Thick thigh
        EmitLimbCapsule( -6, s * 54, 34, -34, s * 48, 12,  13.5, 10.5, 10, lightGreen, tris) -- Folded calf
        EmitLimbCapsule(-34, s * 48, 12,  -4, s * 58,  5,   9.5,  7.5,  8, lightGreen, tris) -- Foot arch
        -- 3 webbed hind toes splayed forward-outward on the ground
        EmitLimbCapsule( -6, s * 55,  4.5,  22, s * 48, 3.2, 5.0, 2.8, 6, webColor, tris)
        EmitLimbCapsule( -4, s * 58,  4.5,  24, s * 62, 3.2, 5.2, 2.8, 6, webColor, tris)
        EmitLimbCapsule( -8, s * 60,  4.5,  14, s * 74, 3.2, 4.6, 2.5, 6, webColor, tris)

        -- FRONT ARMS: upper arm -> planted forearm -> 3 webbed front toes
        EmitLimbCapsule( 18, s * 28, 38,  32, s * 42, 22,  11.5,  9.2,  8, darkGreen, tris)
        EmitLimbCapsule( 32, s * 42, 22,  38, s * 32,  5,   9.0,  7.2,  8, lightGreen, tris)
        EmitLimbCapsule( 38, s * 32,  4.2, 54, s * 24, 2.8, 4.2, 2.3, 6, webColor, tris)
        EmitLimbCapsule( 38, s * 32,  4.2, 56, s * 36, 2.8, 4.2, 2.3, 6, webColor, tris)
        EmitLimbCapsule( 36, s * 34,  4.2, 48, s * 46, 2.8, 3.8, 2.2, 6, webColor, tris)
    end

    local im = Mesh(FrogSkinMat)
    mesh.Begin(im, MATERIAL_TRIANGLES, #tris)
    for i = 1, #tris do
        local t = tris[i]
        TMP_VEC:SetUnpacked(t[1], t[2], t[3])    mesh.Position(TMP_VEC) mesh.Color(t[4],  t[5],  t[6],  255) mesh.AdvanceVertex()
        TMP_VEC:SetUnpacked(t[7], t[8], t[9])    mesh.Position(TMP_VEC) mesh.Color(t[10], t[11], t[12], 255) mesh.AdvanceVertex()
        TMP_VEC:SetUnpacked(t[13], t[14], t[15]) mesh.Position(TMP_VEC) mesh.Color(t[16], t[17], t[18], 255) mesh.AdvanceVertex()
    end
    mesh.End()
    return im
end

local function EnsureStaticMeshes()
    if STATIC_BUILT then return end
    STATIC_BUILT = true

    MESH_BODY        = BuildEllipsoidMesh(BODY_RX, BODY_RY, BODY_RZ, 24, 16, SampleFrogBodyColor, 0.25)
    MESH_THROAT_SAC  = BuildEllipsoidMesh(20.0, 25.0, 16.0, 16, 12, function() return FROG_THROAT_RGB[1], FROG_THROAT_RGB[2], FROG_THROAT_RGB[3] end, 0.22)
    MESH_UPPER_HEAD  = BuildFrogJawMesh(true, false)
    MESH_UPPER_MOUTH = BuildFrogJawMesh(true, true)
    MESH_LOWER_JAW   = BuildFrogJawMesh(false, false)
    MESH_LOWER_MOUTH = BuildFrogJawMesh(false, true)
    MESH_THROAT_CAV  = BuildEllipsoidMesh(20.0, 27.0, 15.0, 16, 10, function(ux)
        local f = math_Clamp((ux + 0.5) * 0.65, 0.08, 0.68)
        return FROG_MOUTH_RGB[1] * f, FROG_MOUTH_RGB[2] * f, FROG_MOUTH_RGB[3] * f
    end, 0.28, 3.0, 0, 0)
    MESH_EYE_SOCKET  = BuildEllipsoidMesh(11.5, 11.5, 10.5, 14, 10, function() return FROG_BACK_RGB[1] * 1.05, FROG_BACK_RGB[2] * 1.08, FROG_BACK_RGB[3] * 1.05 end, 0.26)
    MESH_EYE_BALL    = BuildEllipsoidMesh(8.8, 8.8, 8.8, 14, 10, function() return FROG_EYE_RGB[1], FROG_EYE_RGB[2], FROG_EYE_RGB[3] end, 0.55)
    MESH_EYE_PUPIL   = BuildEllipsoidMesh(2.6, 5.4, 2.3, 10, 8, function() return FROG_PUPIL_RGB[1], FROG_PUPIL_RGB[2], FROG_PUPIL_RGB[3] end, 0.70)
    MESH_NOSTRIL     = BuildEllipsoidMesh(2.1, 2.6, 1.5, 8, 6, function() return 0.06, 0.14, 0.05 end, 0.15)
    MESH_LEGS        = BuildFrogLegsMesh()
end

local function DrawStaticIMesh(im, pos, ang, sx, sy, sz)
    if not im then return end
    TMP_MAT:Identity()
    TMP_MAT:SetTranslation(pos)
    TMP_MAT:SetAngles(ang)
    if sx then
        TMP_SCL:SetUnpacked(sx, sy or sx, sz or sx)
        TMP_MAT:SetScale(TMP_SCL)
    end
    cam.PushModelMatrix(TMP_MAT)
    im:Draw()
    cam.PopModelMatrix()
end

-- Dynamic bulging ellipsoid mesh (used on the frog's bloated belly during SWALLOWED or head/cheeks during IN_MOUTH!)
local DYN_PX, DYN_PY, DYN_PZ = {}, {}, {}
local DYN_CR, DYN_CG, DYN_CB = {}, {}, {}

local function DrawBulgingEllipsoid(pos, ang, rx, ry, rz, activeBumps, now, isUpperJaw, isLowerJaw, xShift, churnAmp)
    local uSteps = 20
    local vSteps = (isUpperJaw or isLowerJaw) and 9 or 14
    local stride = uSteps + 1
    local sx, sy, sz = STATIC_SUN_DIR.x, STATIC_SUN_DIR.y, STATIC_SUN_DIR.z
    local vx, vy, vz = STATIC_VIEW_DIR.x, STATIC_VIEW_DIR.y, STATIC_VIEW_DIR.z
    local hx, hy, hz = STATIC_HALF_DIR.x, STATIC_HALF_DIR.y, STATIC_HALF_DIR.z
    local nBumps = #activeBumps
    xShift = xShift or 0
    churnAmp = churnAmp or 0

    for iv = 0, vSteps do
        local phi
        if isUpperJaw then
            phi = (iv / vSteps) * (math_pi * 0.5)
        elseif isLowerJaw then
            phi = -(iv / vSteps) * (math_pi * 0.5)
        else
            phi = -math_pi * 0.5 + (iv / vSteps) * math_pi
        end
        local cosP = math_cos(phi)
        local sinP = math_sin(phi)
        local row  = iv * stride

        for iu = 0, uSteps do
            local theta = (iu / uSteps) * math_pi * 2
            local ux = cosP * math_cos(theta)
            local uy = cosP * math_sin(theta)
            local uz = sinP
            local idx = row + iu

            local disp = 0
            local stretch = 0
            for b = 1, nBumps do
                local bmp = activeBumps[b]
                local age = now - bmp.born
                if age >= 0 and age < bmp.life then
                    local t = age / bmp.life
                    -- Snappy punch pop-out then smooth elastic recoil!
                    local env = (t < 0.22) and (t / 0.22) or math_max(0, 1.0 - (t - 0.22) / 0.78)
                    env = env * env * (3 - 2 * env)
                    local d = ux * bmp.dir.x + uy * bmp.dir.y + uz * bmp.dir.z
                    if d > (1.0 - bmp.radius) then
                        local w = (d - (1.0 - bmp.radius)) / bmp.radius
                        local tent = w * w * (3 - 2 * w) * env
                        disp = disp + tent * bmp.push
                        stretch = math_max(stretch, tent)
                    end
                end
            end

            -- Subtle organic peristalsis wave on swollen belly while digesting!
            local churn = 0
            if churnAmp > 0 then
                churn = (math_sin(now * 4.4 + ux * 5.0 + uy * 3.5) * 0.6 + math_cos(now * 3.1 - uz * 6.0) * 0.4) * churnAmp
            end

            local totalOut = disp + churn
            local px = ux * (rx + totalOut) + xShift
            local py = uy * (ry + totalOut)
            local pz = uz * (rz + totalOut)
            DYN_PX[idx], DYN_PY[idx], DYN_PZ[idx] = px, py, pz

            local nx, ny, nz = ux / rx, uy / ry, uz / rz
            local invL = 1.0 / math_sqrt(nx * nx + ny * ny + nz * nz)
            nx, ny, nz = nx * invL, ny * invL, nz * invL

            local br, bg, bb
            if isUpperJaw then
                br, bg, bb = SampleFrogBodyColor(ux, uy, math_max(0.12, uz + 0.25))
            elseif isLowerJaw then
                local chinBlend = math_Clamp((-uz) * 1.15, 0, 1)
                br = FROG_BACK_RGB[1] * (1 - chinBlend) + FROG_THROAT_RGB[1] * chinBlend
                bg = FROG_BACK_RGB[2] * (1 - chinBlend) + FROG_THROAT_RGB[2] * chinBlend
                bb = FROG_BACK_RGB[3] * (1 - chinBlend) + FROG_THROAT_RGB[3] * chinBlend
            else
                br, bg, bb = SampleFrogBodyColor(ux, uy, uz)
            end
            DYN_CR[idx], DYN_CG[idx], DYN_CB[idx] = ShadeAmphibian(nx, ny, nz, vx, vy, vz, hx, hy, hz, sx, sy, sz, br, bg, bb, 0.25, stretch)
        end
    end

    TMP_MAT:Identity()
    TMP_MAT:SetTranslation(pos)
    TMP_MAT:SetAngles(ang)
    cam.PushModelMatrix(TMP_MAT)
    mesh.Begin(MATERIAL_TRIANGLES, uSteps * vSteps * 2)
    for iv = 0, vSteps - 1 do
        local r0, r1 = iv * stride, (iv + 1) * stride
        for iu = 0, uSteps - 1 do
            local i00, i10 = r0 + iu, r0 + iu + 1
            local i01, i11 = r1 + iu, r1 + iu + 1

            TMP_VEC:SetUnpacked(DYN_PX[i00], DYN_PY[i00], DYN_PZ[i00]) mesh.Position(TMP_VEC) mesh.Color(DYN_CR[i00], DYN_CG[i00], DYN_CB[i00], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(DYN_PX[i10], DYN_PY[i10], DYN_PZ[i10]) mesh.Position(TMP_VEC) mesh.Color(DYN_CR[i10], DYN_CG[i10], DYN_CB[i10], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(DYN_PX[i11], DYN_PY[i11], DYN_PZ[i11]) mesh.Position(TMP_VEC) mesh.Color(DYN_CR[i11], DYN_CG[i11], DYN_CB[i11], 255) mesh.AdvanceVertex()

            TMP_VEC:SetUnpacked(DYN_PX[i00], DYN_PY[i00], DYN_PZ[i00]) mesh.Position(TMP_VEC) mesh.Color(DYN_CR[i00], DYN_CG[i00], DYN_CB[i00], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(DYN_PX[i11], DYN_PY[i11], DYN_PZ[i11]) mesh.Position(TMP_VEC) mesh.Color(DYN_CR[i11], DYN_CG[i11], DYN_CB[i11], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(DYN_PX[i01], DYN_PY[i01], DYN_PZ[i01]) mesh.Position(TMP_VEC) mesh.Color(DYN_CR[i01], DYN_CG[i01], DYN_CB[i01], 255) mesh.AdvanceVertex()
        end
    end
    mesh.End()
    cam.PopModelMatrix()
end

-- Glossy bright-red stretchy frog tongue with bulbous sticky tip!
local function DrawRedTongue(startPos, tipPos)
    local delta = tipPos - startPos
    local dist = delta:Length()
    if dist < 2 then return end

    local dir = delta / dist
    local up = (math_abs(dir.z) < 0.92) and Vector(0, 0, 1) or Vector(1, 0, 0)
    local right = dir:Cross(up):GetNormalized()
    local trueUp = right:Cross(dir):GetNormalized()

    local rings = 10
    local segs  = 10
    local stride = segs + 1
    local sx, sy, sz = STATIC_SUN_DIR.x, STATIC_SUN_DIR.y, STATIC_SUN_DIR.z
    local vx, vy, vz = STATIC_VIEW_DIR.x, STATIC_VIEW_DIR.y, STATIC_VIEW_DIR.z
    local hx, hy, hz = STATIC_HALF_DIR.x, STATIC_HALF_DIR.y, STATIC_HALF_DIR.z

    for ir = 0, rings do
        local t = ir / rings
        -- Slight organic whip arch
        local arch = math_sin(t * math_pi) * math_min(10, dist * 0.04)
        local cx = startPos.x + delta.x * t + trueUp.x * arch
        local cy = startPos.y + delta.y * t + trueUp.y * arch
        local cz = startPos.z + delta.z * t + trueUp.z * arch

        -- Thick muscular base -> sleek glossy shaft -> sticky bulbous red pad at the tip!
        local rad
        if t > 0.84 then
            local tipT = (t - 0.84) / 0.16
            rad = 6.2 + math_sin(tipT * math_pi) * 5.8
        else
            rad = Lerp(t, 11.5, 5.8)
        end
        local row = ir * stride
        for is = 0, segs do
            local ang = (is / segs) * math_pi * 2
            local ca, sa = math_cos(ang), math_sin(ang)
            local nx = right.x * ca + trueUp.x * sa
            local ny = right.y * ca + trueUp.y * sa
            local nz = right.z * ca + trueUp.z * sa
            local idx = row + is
            DYN_PX[idx] = cx + nx * rad
            DYN_PY[idx] = cy + ny * rad
            DYN_PZ[idx] = cz + nz * rad
            -- Glossy crimson-red tongue with bright wet specular!
            local tipBright = (t > 0.82) and 0.08 or 0.0
            DYN_CR[idx], DYN_CG[idx], DYN_CB[idx] = ShadeAmphibian(
                nx, ny, nz, vx, vy, vz, hx, hy, hz, sx, sy, sz,
                FROG_TONGUE_RGB[1], FROG_TONGUE_RGB[2] + tipBright * 0.4, FROG_TONGUE_RGB[3] + tipBright * 0.4,
                0.55, tipBright
            )
        end
    end

    mesh.Begin(MATERIAL_TRIANGLES, rings * segs * 2)
    for ir = 0, rings - 1 do
        local r0, r1 = ir * stride, (ir + 1) * stride
        for is = 0, segs - 1 do
            local i00, i10 = r0 + is, r0 + is + 1
            local i01, i11 = r1 + is, r1 + is + 1

            TMP_VEC:SetUnpacked(DYN_PX[i00], DYN_PY[i00], DYN_PZ[i00]) mesh.Position(TMP_VEC) mesh.Color(DYN_CR[i00], DYN_CG[i00], DYN_CB[i00], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(DYN_PX[i10], DYN_PY[i10], DYN_PZ[i10]) mesh.Position(TMP_VEC) mesh.Color(DYN_CR[i10], DYN_CG[i10], DYN_CB[i10], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(DYN_PX[i11], DYN_PY[i11], DYN_PZ[i11]) mesh.Position(TMP_VEC) mesh.Color(DYN_CR[i11], DYN_CG[i11], DYN_CB[i11], 255) mesh.AdvanceVertex()

            TMP_VEC:SetUnpacked(DYN_PX[i00], DYN_PY[i00], DYN_PZ[i00]) mesh.Position(TMP_VEC) mesh.Color(DYN_CR[i00], DYN_CG[i00], DYN_CB[i00], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(DYN_PX[i11], DYN_PY[i11], DYN_PZ[i11]) mesh.Position(TMP_VEC) mesh.Color(DYN_CR[i11], DYN_CG[i11], DYN_CB[i11], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(DYN_PX[i01], DYN_PY[i01], DYN_PZ[i01]) mesh.Position(TMP_VEC) mesh.Color(DYN_CR[i01], DYN_CG[i01], DYN_CB[i01], 255) mesh.AdvanceVertex()
        end
    end
    mesh.End()
end

-- ============================================================================
-- ENTITY LIFECYCLE & DRAWING
-- ============================================================================

function ENT:Initialize()
    self:SetRenderBounds(Vector(-520, -520, -40), Vector(520, 520, 260))
    self.TrappedAvatarMdl  = nil
    self.TrappedAvatarPath = nil
    self.TrappedAvatarSeq  = -1
    self.ActiveBumps       = {}
    self.SeenBumpSeq       = 0
    self.LastHeadPos       = self:GetPos() + Vector(0, 0, 60)
    self.LastBodyPos       = self:GetPos() + Vector(0, 0, 42)
    self.LastAimYaw        = 0
    self.SalivaSpray       = {}
    self.WasSpitting       = false
    self.CachedAmbLum      = 0.92
    self.NextLightCheck    = 0
    self.NextBlinkAt       = CurTime() + math.Rand(2.5, 5.5)
    self.BlinkEndAt        = 0
end

function ENT:OnRemove()
    self:CleanupTrappedAvatar()
end

function ENT:CleanupTrappedAvatar()
    if IsValid(self.TrappedAvatarMdl) then
        self.TrappedAvatarMdl:Remove()
        self.TrappedAvatarMdl  = nil
        self.TrappedAvatarPath = nil
        self.TrappedAvatarSeq  = -1
    end
end

function ENT:EnsureTrappedAvatar(victim)
    if not IsValid(victim) then
        self:CleanupTrappedAvatar()
        return nil
    end
    local mdlPath = victim:GetModel()
    if not isstring(mdlPath) or mdlPath == "" then return nil end

    if not IsValid(self.TrappedAvatarMdl) or self.TrappedAvatarPath ~= mdlPath then
        self:CleanupTrappedAvatar()
        util.PrecacheModel(mdlPath)
        local cm = ClientsideModel(mdlPath, RENDERGROUP_OPAQUE)
        if not IsValid(cm) then return nil end
        cm:SetNoDraw(true)
        cm:SetModelScale(0.45, 0)
        cm:SetSkin(victim:GetSkin() or 0)
        for bg = 0, (victim:GetNumBodyGroups() or 0) - 1 do
            cm:SetBodygroup(bg, victim:GetBodygroup(bg))
        end
        if victim:IsPlayer() and victim.GetPlayerColor then
            local pcol = victim:GetPlayerColor()
            cm.GetPlayerColor = function() return pcol end
        end
        local seq = -1
        for _, name in ipairs({ "swimming_all", "jump_slam", "run_all_panicked", "idle_all_01", "idle_subtle", "idle" }) do
            local idx = cm:LookupSequence(name)
            if idx and idx >= 0 then seq = idx break end
        end
        if seq >= 0 then cm:ResetSequence(seq) end
        self.TrappedAvatarMdl  = cm
        self.TrappedAvatarPath = mdlPath
        self.TrappedAvatarSeq  = seq
    end
    return self.TrappedAvatarMdl
end

function ENT:Draw(flags)
    if flags and bit.band(flags, STUDIO_SHADOWDEPTHTEXTURE) ~= 0 then return end

    EnsureStaticMeshes()

    local now      = CurTime()
    local basePos  = self:GetPos()
    local bx, by, bz = basePos.x, basePos.y, basePos.z
    local st       = self:GetFrogState()
    local elapsed  = now - (self:GetStateStart() or now)
    local yaw      = self:GetAimYaw()
    local aimPitch = self:GetAimPitch() or 0
    local yawRad   = math.rad(yaw)
    local fwdX     = math_cos(yawRad)
    local fwdY     = math_sin(yawRad)
    local rightX   = -fwdY
    local rightY   =  fwdX
    local jawOpen  = math_Clamp(self:GetJawOpen() or 0, 0, 1)

    -- Track incoming struggle punches & kicks (hand punch + opposing leg kick!)
    local seq = self:GetBumpSeq() or 0
    if seq ~= self.SeenBumpSeq then
        self.SeenBumpSeq = seq
        local handZone = math_Clamp(self:GetLastBumpZone() or 1, 1, 6)
        local handCfg  = BUMP_DIRS[handZone] or BUMP_DIRS[1]
        local legZone  = OPPOSITE_KICK_ZONE[handZone] or 4
        local legCfg   = BUMP_DIRS[legZone] or BUMP_DIRS[4]

        self.ActiveBumps[#self.ActiveBumps + 1] = {
            dir    = (handCfg.dir + Vector(math.Rand(-0.10, 0.10), math.Rand(-0.10, 0.10), math.Rand(-0.08, 0.08))):GetNormalized(),
            push   = handCfg.push,
            radius = handCfg.radius,
            born   = now,
            life   = 0.52,
        }
        self.ActiveBumps[#self.ActiveBumps + 1] = {
            dir    = (legCfg.dir + Vector(math.Rand(-0.10, 0.10), math.Rand(-0.10, 0.10), math.Rand(-0.08, 0.08))):GetNormalized(),
            push   = legCfg.push,
            radius = legCfg.radius,
            born   = now + 0.045,
            life   = 0.56,
        }
    end
    local activeBumps = self.ActiveBumps
    for i = #activeBumps, 1, -1 do
        if (now - activeBumps[i].born) >= activeBumps[i].life then
            table.remove(activeBumps, i)
        end
    end

    -- Natural blinking when idle (never blink during intense STARE!)
    local eyeSquint = 1.0
    if st == FSTATE_IDLE then
        if now >= (self.NextBlinkAt or 0) then
            self.BlinkEndAt = now + 0.16
            self.NextBlinkAt = now + math.Rand(3.2, 6.8)
        end
        if now < (self.BlinkEndAt or 0) then
            eyeSquint = 0.12
        end
    elseif st == FSTATE_SWALLOWING then
        -- Frogs actually pull their eyes shut to help push food down their throat!
        eyeSquint = 0.25
    elseif now < (self:GetFlinchEnd() or 0) then
        eyeSquint = 0.45
    end

    -- Subtle breathing, stare crouch, swallow gulp tilt, and death flop!
    local breath     = math_sin(now * 2.6 + self:EntIndex())
    local bodyPitch  = -22.0 + breath * 1.4
    local headTilt   = aimPitch * 0.42
    local bodyLiftZ  = 40.0 + breath * 1.2
    local bellyScale = 1.0
    local headScale  = 1.0
    local throatPulse = 1.0 + math_max(0, math_sin(now * 3.1 + self:EntIndex())) * 0.14
    local shkX, shkY, shkZ = 0, 0, 0

    if now < (self:GetFlinchEnd() or 0) then
        shkX, shkY, shkZ = math.Rand(-3.2, 3.2), math.Rand(-3.2, 3.2), math.Rand(-2.2, 2.2)
    end

    if st == FSTATE_STARE then
        -- Leans intently forward toward prey with quivering inflated throat sac!
        local stareT = math_Clamp(elapsed / 2.2, 0, 1)
        bodyPitch   = Lerp(stareT, -22.0, -14.0)
        bodyLiftZ   = Lerp(stareT, 40.0, 36.5)
        throatPulse = 1.16 + math_sin(now * 14.0) * 0.14 * stareT
    elseif st == FSTATE_TONGUE_OUT or st == FSTATE_TONGUE_REEL then
        bodyPitch   = -12.0
        bodyLiftZ   = 38.0
        throatPulse = 0.88
    elseif st == FSTATE_IN_MOUTH then
        -- Cheeks & head slightly puffed out holding the player inside while jaw slowly opens & closes!
        headScale   = 1.16 + math_sin(now * 2.6) * 0.03
        throatPulse = 1.24 + math_sin(now * 2.6) * 0.12
    elseif st == FSTATE_SWALLOWING then
        -- Dramatic head-back gulp wave sliding from throat into belly!
        local gT = math_Clamp(elapsed / 0.95, 0, 1)
        local gulpWave = math_sin(gT * math_pi)
        bodyPitch   = -22.0 - gulpWave * 14.0
        headTilt    = -gulpWave * 24.0
        headScale   = Lerp(gT, 1.16, 1.0)
        throatPulse = 1.0 + gulpWave * 0.62
        bellyScale  = Lerp(gT, 1.0, 1.32)
    elseif st == FSTATE_SWALLOWED then
        -- MASSIVELY BLOATED CHURNING BELLY!
        bellyScale  = 1.32 + math_sin(now * 4.2) * 0.035
        bodyLiftZ   = 44.0 + math_sin(now * 4.2) * 1.4
        throatPulse = 1.04 + math_sin(now * 3.0) * 0.06
    elseif st == FSTATE_SPITOUT then
        local spT = math_Clamp(elapsed / 1.15, 0, 1)
        bodyPitch   = Lerp(spT, -8.0, -22.0)
        bellyScale  = Lerp(spT, 1.22, 1.0)
    elseif st == FSTATE_DEAD then
        local dT = math_Clamp(elapsed / 0.85, 0, 1)
        dT = dT * dT
        bodyPitch  = Lerp(dT, -22.0, 8.0)
        bodyLiftZ  = Lerp(dT, 40.0, 22.0)
        bellyScale = Lerp(dT, 1.0, 0.84)
    end

    local bodyPos = Vector(bx - fwdX * 8 + shkX, by - fwdY * 8 + shkY, bz + bodyLiftZ + shkZ)
    local headPos = Vector(bx + fwdX * 22 + shkX, by + fwdY * 22 + shkY, bz + bodyLiftZ + 18.0 + shkZ)
    self.LastBodyPos = bodyPos
    self.LastHeadPos = headPos
    self.LastAimYaw  = yaw

    -- Throttle world ambient light sampling
    if now >= (self.NextLightCheck or 0) then
        self.NextLightCheck = now + 0.18
        local lightCol = render.GetLightColor(headPos)
        self.CachedAmbLum = math_Clamp(math_max(lightCol.x, lightCol.y, lightCol.z) * 1.35 + 0.36, 0.42, 1.12)
    end
    local ambLum = self.CachedAmbLum

    TMP_COL_VEC:SetUnpacked(ambLum, ambLum, ambLum)
    FrogSkinMat:SetVector("$color", TMP_COL_VEC)
    render.SetMaterial(FrogSkinMat)

    -- 1. LEGS & WEBBED FEET (planted firmly on the ground)
    TMP_ANG:SetUnpacked(0, yaw, 0)
    DrawStaticIMesh(MESH_LEGS, basePos, TMP_ANG, 1.0, 1.0, (st == FSTATE_DEAD) and 0.65 or 1.0)

    -- 2. PLUMP AMPHIBIAN BODY / BELLY (Dynamic bulging mesh during SWALLOWED so punches & kicks deform the belly!)
    local bodyAng = Angle(bodyPitch, yaw, 0)
    if st == FSTATE_SWALLOWED then
        DrawBulgingEllipsoid(
            bodyPos, bodyAng,
            BODY_RX * (0.94 + (bellyScale - 1.0) * 0.72),
            BODY_RY * bellyScale,
            BODY_RZ * (0.98 + (bellyScale - 1.0) * 0.92),
            activeBumps, now, false, false, 0, 2.2
        )
    else
        DrawStaticIMesh(
            MESH_BODY, bodyPos, bodyAng,
            0.96 + (bellyScale - 1.0) * 0.72,
            bellyScale,
            0.98 + (bellyScale - 1.0) * 0.92
        )
    end

    -- 3. PULSING CREAM-YELLOW THROAT VOCAL SAC
    local throatPos = Vector(
        bx + fwdX * 24 + shkX,
        by + fwdY * 24 + shkY,
        bz + bodyLiftZ - 3.0 + shkZ
    )
    TMP_ANG:SetUnpacked(bodyPitch * 0.5, yaw, 0)
    DrawStaticIMesh(MESH_THROAT_SAC, throatPos, TMP_ANG, throatPulse, throatPulse * 1.04, throatPulse)

    -- 4. WIDE HINGED FROG HEAD, UPPER SNOUT, LOWER JAW & WET PINK MOUTH CAVITY!
    local upperPitch = headTilt - jawOpen * 26.0
    local lowerPitch = headTilt + jawOpen * 38.0
    local upperAng = Angle(upperPitch, yaw, 0)
    local lowerAng = Angle(lowerPitch, yaw, 0)
    local headBaseAng = Angle(headTilt, yaw, 0)

    -- Dark pink rear gullet cavity sealing the back of the mouth
    DrawStaticIMesh(MESH_THROAT_CAV, headPos, headBaseAng, headScale)

    -- Visible trapped victim avatar glimpsed inside the slowly opening & closing mouth during Stage 1 (IN_MOUTH)!
    if st == FSTATE_IN_MOUTH then
        local victim = self:GetTrappedVictim()
        local avMdl  = self:EnsureTrappedAvatar(victim)
        if IsValid(avMdl) then
            local hFwd, hRight, hUp = headBaseAng:Forward(), headBaseAng:Right(), headBaseAng:Up()
            local thrash = math_sin(now * 14.0)
            local avAng  = Angle(headTilt + 10 + thrash * 9, yaw + math_cos(now * 10.0) * 14, 84 + math_sin(now * 12.0) * 10)
            local avUp   = avAng:Up()
            TMP_VEC2:SetUnpacked(
                headPos.x + hFwd.x * 16.0 - hUp.x * 2.5 - avUp.x * 16.0 + hRight.x * (thrash * 2.5),
                headPos.y + hFwd.y * 16.0 - hUp.y * 2.5 - avUp.y * 16.0 + hRight.y * (thrash * 2.5),
                headPos.z + hFwd.z * 16.0 - hUp.z * 2.5 - avUp.z * 16.0 + hRight.z * (thrash * 2.5)
            )
            avMdl:SetPos(TMP_VEC2)
            avMdl:SetAngles(avAng)
            if self.TrappedAvatarSeq and self.TrappedAvatarSeq >= 0 then
                avMdl:SetCycle((now * 2.0) % 1)
            end
            avMdl:SetupBones()
            render.MaterialOverride(nil)
            render.SetColorModulation(1, 1, 1)
            avMdl:DrawModel()
            TMP_COL_VEC:SetUnpacked(ambLum, ambLum, ambLum)
            FrogSkinMat:SetVector("$color", TMP_COL_VEC)
            render.SetMaterial(FrogSkinMat)
        end
    elseif self.TrappedAvatarMdl then
        self:CleanupTrappedAvatar()
    end

    -- Dynamic outward cheek/snout/jaw punch bumps during IN_MOUTH (and smooth static IMesh otherwise!)
    local mouthBulging = (st == FSTATE_IN_MOUTH) and (#activeBumps > 0)
    if mouthBulging then
        DrawBulgingEllipsoid(headPos, upperAng, HEAD_RX * headScale, HEAD_RY * headScale, HEAD_RZ * headScale, activeBumps, now, true, false, 13.0 * headScale, 0)
        DrawStaticIMesh(MESH_UPPER_MOUTH, headPos, upperAng, headScale)

        DrawBulgingEllipsoid(headPos, lowerAng, HEAD_RX * headScale, HEAD_RY * headScale, HEAD_RZ * headScale, activeBumps, now, false, true, 13.0 * headScale, 0)
        DrawStaticIMesh(MESH_LOWER_MOUTH, headPos, lowerAng, headScale)
    else
        DrawStaticIMesh(MESH_UPPER_HEAD, headPos, upperAng, headScale)
        DrawStaticIMesh(MESH_UPPER_MOUTH, headPos, upperAng, headScale)

        DrawStaticIMesh(MESH_LOWER_JAW, headPos, lowerAng, headScale)
        DrawStaticIMesh(MESH_LOWER_MOUTH, headPos, lowerAng, headScale)
    end

    -- 5. TWO NOSTRILS ON FRONT OF SNOUT + TWO PROMINENT BULGING GOLDEN FROG EYES!
    local uFwd, uRight, uUp = upperAng:Forward(), upperAng:Right(), upperAng:Up()
    for s = -1, 1, 2 do
        -- Snout nostril
        TMP_VEC2:SetUnpacked(
            headPos.x + uFwd.x * (36.0 * headScale) + uRight.x * (s * 9.5 * headScale) + uUp.x * (8.5 * headScale),
            headPos.y + uFwd.y * (36.0 * headScale) + uRight.y * (s * 9.5 * headScale) + uUp.y * (8.5 * headScale),
            headPos.z + uFwd.z * (36.0 * headScale) + uRight.z * (s * 9.5 * headScale) + uUp.z * (8.5 * headScale)
        )
        DrawStaticIMesh(MESH_NOSTRIL, TMP_VEC2, upperAng, headScale)

        -- Prominent eye-socket dome perched atop the upper head
        local eyeBase = Vector(
            headPos.x + uFwd.x * (16.5 * headScale) + uRight.x * (s * 21.5 * headScale) + uUp.x * (16.0 * headScale),
            headPos.y + uFwd.y * (16.5 * headScale) + uRight.y * (s * 21.5 * headScale) + uUp.y * (16.0 * headScale),
            headPos.z + uFwd.z * (16.5 * headScale) + uRight.z * (s * 21.5 * headScale) + uUp.z * (16.0 * headScale)
        )
        DrawStaticIMesh(MESH_EYE_SOCKET, eyeBase, upperAng, headScale, headScale, headScale * (0.65 + 0.35 * eyeSquint))

        -- Golden-amber eyeball & dark horizontal frog pupil actively tracking the stared-at target!
        local lookAng = upperAng
        if st == FSTATE_STARE or st == FSTATE_TONGUE_OUT or st == FSTATE_TONGUE_REEL then
            local stareTgt = self:GetStareTarget()
            local aimPt = IsValid(stareTgt) and stareTgt:WorldSpaceCenter() or self:GetTongueTarget()
            if aimPt then
                lookAng = (aimPt - eyeBase):Angle()
            end
        end
        local lFwd = lookAng:Forward()

        -- Bright eye boost so the golden eyes pop menacingly!
        local eyeLum = math_Clamp(ambLum * 1.18, 0.82, 1.15)
        TMP_COL_VEC:SetUnpacked(eyeLum, eyeLum, eyeLum)
        FrogSkinMat:SetVector("$color", TMP_COL_VEC)

        local ballPos = eyeBase + lFwd * (4.0 * headScale) + uUp * (1.2 * headScale)
        DrawStaticIMesh(MESH_EYE_BALL, ballPos, lookAng, headScale, headScale, headScale * eyeSquint)

        if eyeSquint > 0.25 then
            local pupilPos = ballPos + lFwd * (7.2 * headScale)
            DrawStaticIMesh(MESH_EYE_PUPIL, pupilPos, lookAng, headScale, headScale, headScale * eyeSquint)
        end

        TMP_COL_VEC:SetUnpacked(ambLum, ambLum, ambLum)
        FrogSkinMat:SetVector("$color", TMP_COL_VEC)
    end

    -- 6. ULTRA-FAST GLOSSY BRIGHT-RED STICKY TONGUE!
    if st == FSTATE_TONGUE_OUT or st == FSTATE_TONGUE_REEL then
        local mouthStart = headPos + Vector(fwdX * 14, fwdY * 14, -2)
        local tgtPos = self:GetTongueTarget()
        local tipPos
        if st == FSTATE_TONGUE_OUT then
            local t = math_Clamp(elapsed / 0.12, 0, 1)
            tipPos = LerpVector(t, mouthStart, tgtPos)
        else
            local t = math_Clamp(elapsed / 0.18, 0, 1)
            local victim = self:GetTrappedVictim()
            if IsValid(victim) then
                tipPos = tgtPos
            else
                tipPos = LerpVector(t, tgtPos, mouthStart)
            end
        end
        -- Slight brightness boost so the bright red tongue pops vividly during the lightning snatch!
        local tongueLum = math_Clamp(ambLum * 1.15, 0.78, 1.15)
        TMP_COL_VEC:SetUnpacked(tongueLum, tongueLum, tongueLum)
        FrogSkinMat:SetVector("$color", TMP_COL_VEC)
        DrawRedTongue(mouthStart, tipPos)
    end
end

function ENT:DrawTranslucent()
    local st = self:GetFrogState()
    if st == FSTATE_DEAD then return end
    local spray = self.SalivaSpray
    if st ~= FSTATE_SPITOUT and #spray == 0 then
        self.WasSpitting = false
        return
    end

    local hp = self.LastHeadPos
    if not hp then return end
    local now = CurTime()

    if st == FSTATE_SPITOUT then
        local yawRad = math.rad(self.LastAimYaw or 0)
        local fwdX, fwdY = math_cos(yawRad), math_sin(yawRad)
        local rightX, rightY = -fwdY, fwdX
        local burstCount = (not self.WasSpitting) and 30 or 3
        self.WasSpitting = true
        for _ = 1, burstCount do
            if #spray >= 48 then break end
            local fSpd = math.Rand(210, 520)
            local rSpd = math.Rand(-200, 200)
            spray[#spray + 1] = {
                px   = hp.x + fwdX * 26 + rightX * math.Rand(-18, 18),
                py   = hp.y + fwdY * 26 + rightY * math.Rand(-18, 18),
                pz   = hp.z + math.Rand(-6, 6),
                vx   = fwdX * fSpd + rightX * rSpd,
                vy   = fwdY * fSpd + rightY * rSpd,
                vz   = math.Rand(35, 210),
                born = now,
                life = math.Rand(0.80, 1.45),
                size = math.Rand(6.5, 14.0),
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
            TMP_VEC:SetUnpacked(s.px + s.vx * age, s.py + s.vy * age, s.pz + s.vz * age - 340 * age * age)
            TMP_COLOR.a = math_Clamp((1 - age / s.life) * 230, 0, 230)
            render.DrawSprite(TMP_VEC, s.size, s.size * 1.3, TMP_COLOR)
        end
    end
end

-- Hide first-person weapon & hands viewmodel while inside the Giant Frog (exact Venus Flytrap mechanic!)
hook.Add("PreDrawViewModel", "TBMG_GiantFrogHideViewModel", function()
    local lp = LocalPlayer()
    if IsValid(lp) and lp:GetNWBool("TBMG_FrogTrapped", false) then
        return true
    end
end)

hook.Add("PreDrawPlayerHands", "TBMG_GiantFrogHideHands", function()
    local lp = LocalPlayer()
    if IsValid(lp) and lp:GetNWBool("TBMG_FrogTrapped", false) then
        return true
    end
end)

-- ============================================================================
-- LOCKED 3RD-PERSON CAMERA (Venus Flytrap style — NO interior stomach!)
--   • Stage 1 (In Mouth): Frames the frog's slowly opening/closing mouth & cheeks
--   • Stage 2 (Swallowed): Smoothly pulls to frame the frog's bloated churning belly
-- ============================================================================
hook.Add("CalcView", "TBMG_GiantFrogLockedThirdPerson", function(ply, pos, angles, fov)
    if not IsValid(ply) or not ply:Alive() then return end
    if not ply:GetNWBool("TBMG_FrogTrapped", false) then return end
    local frog = ply:GetNWEntity("TBMG_FrogEnt", NULL)
    if not IsValid(frog) then return end

    local st      = frog:GetFrogState()
    local yawRad  = math.rad(frog:GetAimYaw() or 0)
    local fwd     = Vector(math_cos(yawRad), math_sin(yawRad), 0)
    local right   = Vector(-math_sin(yawRad), math_cos(yawRad), 0)

    local focusPos
    local desiredCam
    if st == FSTATE_SWALLOWED or st == FSTATE_SWALLOWING then
        -- Frame the frog's massive bulging belly from a dramatic 3/4 side-front angle!
        focusPos   = frog.LastBodyPos or (frog:GetPos() + Vector(0, 0, 46))
        desiredCam = focusPos + fwd * 124 + right * 78 + Vector(0, 0, 22)
    else
        -- Frame the frog's wide slowly opening & closing mouth & bulging cheeks!
        focusPos   = frog.LastHeadPos or (frog:GetPos() + Vector(0, 0, 60))
        desiredCam = focusPos + fwd * 118 + right * 44 + Vector(0, 0, 12)
    end

    local tr = util.TraceLine({
        start  = focusPos,
        endpos = desiredCam,
        filter = { frog, ply },
        mask   = MASK_SOLID_BRUSHONLY,
    })
    local camPos = tr.Hit and (tr.HitPos - (desiredCam - focusPos):GetNormalized() * 14) or desiredCam

    local bumpAge = CurTime() - (frog:GetLastBumpTime() or 0)
    if bumpAge >= 0 and bumpAge < 0.16 then
        local mag = (1 - bumpAge / 0.16) * 4.5
        camPos = camPos + Vector(math.Rand(-mag, mag), math.Rand(-mag, mag), math.Rand(-mag, mag))
    end

    return {
        origin     = camPos,
        angles     = (focusPos - camPos):Angle(),
        fov        = fov,
        drawviewer = (st == FSTATE_TONGUE_REEL),
    }
end)

-- Clean minimal stage banner & struggle bar while trapped inside the Giant Frog
hook.Add("HUDPaint", "TBMG_GiantFrogTrappedHUD", function()
    local ply = LocalPlayer()
    if not IsValid(ply) or not ply:Alive() or not ply:GetNWBool("TBMG_FrogTrapped", false) then return end
    local frog = ply:GetNWEntity("TBMG_FrogEnt", NULL)
    if not IsValid(frog) then return end

    local st = frog:GetFrogState()
    if st ~= FSTATE_IN_MOUTH and st ~= FSTATE_SWALLOWING and st ~= FSTATE_SWALLOWED then return end

    local sw, sh = ScrW(), ScrH()
    local w, h = 340, 56
    local x, y = (sw - w) * 0.5, sh - 122

    local swallowed = (st == FSTATE_SWALLOWED)
    local swallowing = (st == FSTATE_SWALLOWING)
    local accent = swallowed and Color(255, 80, 65, 235) or (swallowing and Color(255, 175, 60, 235) or Color(125, 235, 110, 235))
    local title  = swallowed and "SWALLOWED — HEAVY DIGESTION DAMAGE!" or (swallowing and "GULP! BEING SWALLOWED DOWN..." or "IN FROG'S MOUTH — Slow Damage")

    draw.RoundedBox(8, x, y, w, h, Color(12, 16, 14, 195))
    draw.SimpleText(title, "DermaDefaultBold", sw * 0.5, y + 14, accent, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    draw.SimpleText("Mash [CLICK], [E], [R], or [SPACE] to punch & kick out!", "DermaDefault", sw * 0.5, y + 30, Color(235, 240, 235, 225), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

    local needed = math_max(1, frog:GetStruggleNeeded() or 10)
    local frac   = math_Clamp((frog:GetStruggleCount() or 0) / needed, 0, 1)
    local bx, by, bw, bh = x + 16, y + 42, w - 32, 8
    draw.RoundedBox(4, bx, by, bw, bh, Color(40, 48, 42, 220))
    if frac > 0 then
        draw.RoundedBox(4, bx, by, bw * frac, bh, accent)
    end
end)
