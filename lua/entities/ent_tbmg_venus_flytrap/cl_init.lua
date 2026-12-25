include("shared.lua")

-- ============================================================================
-- VENUS FLYTRAP CLIENT RENDERER (High-FPS GPU-Cached IMesh Architecture!)
--   • Pre-builds static GPU-resident IMesh buffers ONCE for the upper/lower
--     clam shells, curved concave crimson inner mouth lining + lip rim,
--     interlocking 3D zig-zag teeth, 4 back emerald leaves, and 7-leaf ground
--     rosette — shared across ALL Venus Flytraps on the map!
--   • Replaces 14 high-poly PHX stem/thorn sphere draw calls with 1 smooth
--     tapered Bezier vine-tube mesh (zero Vector/Matrix GC allocations!).
--   • Switches smoothly to a zero-allocation scalar-float dynamic shell mesh
--     ONLY during active punch-tent deformations while a victim struggles!
-- ============================================================================

local LeatherMeshMat = CreateMaterial("tbmg_venus_leather_mesh_v2", "UnlitGeneric", {
    ["$basetexture"] = "color/white",
    ["$vertexcolor"] = 1,
    ["$nocull"]      = 1,
    ["$color"]       = "[1 1 1]",
})

local WhiteMat = Material("models/debug/debugwhite")
local SlimeMat = Material("effects/slime1")

local VSTATE_IDLE     = 0
local VSTATE_COIL     = 1
local VSTATE_LUNGE    = 2
local VSTATE_CHOMPING = 3
local VSTATE_SPITOUT  = 4
local VSTATE_DIZZY    = 5
local VSTATE_DEAD     = 6

local BASE_RX = 25.0
local BASE_RY = 41.0
local BASE_RZ = 16.5

local OUTER_UPPER_RGB = { 0.36, 0.62, 0.22 }
local OUTER_LOWER_RGB = { 0.31, 0.55, 0.19 }
local TEETH_LOWER_RGB = { 0.33, 0.58, 0.20 }
local INNER_RED_RGB   = { 0.72, 0.08, 0.10 }

-- 8 unit-sphere punch/kick directions across the wide green head (Hand punches + opposing Leg kicks!)
local BUMP_DIRS = {
    [1] = { dir = Vector( 0.14,  0.00,  0.99):GetNormalized(), push = 22.0, radius = 0.58 }, -- Top roof (hand)
    [2] = { dir = Vector( 0.18,  0.96,  0.22):GetNormalized(), push = 23.0, radius = 0.56 }, -- Left cheek (hand)
    [3] = { dir = Vector( 0.18, -0.96,  0.22):GetNormalized(), push = 23.0, radius = 0.56 }, -- Right cheek (hand)
    [4] = { dir = Vector( 0.16,  0.00, -0.99):GetNormalized(), push = 22.0, radius = 0.60 }, -- Bottom jaw (leg)
    [5] = { dir = Vector( 0.28,  0.68,  0.68):GetNormalized(), push = 22.0, radius = 0.56 }, -- Upper-left (hand)
    [6] = { dir = Vector( 0.28, -0.68,  0.68):GetNormalized(), push = 22.0, radius = 0.56 }, -- Upper-right (hand)
    [7] = { dir = Vector( 0.22, -0.74, -0.64):GetNormalized(), push = 24.0, radius = 0.60 }, -- Lower-right (leg kick)
    [8] = { dir = Vector( 0.22,  0.74, -0.64):GetNormalized(), push = 24.0, radius = 0.60 }, -- Lower-left (leg kick)
}

-- Pairs each primary hand-punch zone with an opposing leg-kick zone so EVERY struggle pops BOTH a hand & leg!
local OPPOSITE_KICK_ZONE = {
    [1] = 4, -- Roof hand -> Bottom jaw leg
    [2] = 7, -- Left hand -> Lower-right leg
    [3] = 8, -- Right hand -> Lower-left leg
    [4] = 1, -- Bottom leg -> Roof hand
    [5] = 7, -- Upper-left hand -> Lower-right leg
    [6] = 8, -- Upper-right hand -> Lower-left leg
}

local SUN_DIR         = Vector(0.45, 0.32, 0.84):GetNormalized()
local STATIC_SUN_DIR  = Vector(0.42, 0.28, 0.86):GetNormalized()
local STATIC_VIEW_DIR = Vector(0.75, 0.22, 0.62):GetNormalized()
local STATIC_HALF_DIR = (STATIC_SUN_DIR + STATIC_VIEW_DIR):GetNormalized()

local math_cos   = math.cos
local math_sin   = math.sin
local math_acos  = math.acos
local math_max   = math.max
local math_min   = math.min
local math_abs   = math.abs
local math_pow   = math.pow
local math_sqrt  = math.sqrt
local math_Clamp = math.Clamp
local math_pi    = math.pi

-- Reusable zero-allocation temporaries for rendering
local TMP_MAT     = Matrix()
local TMP_VEC     = Vector()
local TMP_VEC2    = Vector()
local TMP_SCL     = Vector()
local TMP_ANG     = Angle()
local TMP_COL_VEC = Vector(1, 1, 1)
local TMP_COLOR   = Color(225, 248, 255, 235)

-- Fast scalar matte-leather vertex shading (ZERO Vector allocations!)
local function ShadeScalar(nx, ny, nz, vx, vy, vz, hx, hy, hz, sx, sy, sz, baseR, baseG, baseB, stretchBoost)
    local ndotl = nx * sx + ny * sy + nz * sz
    local halfLambert = ndotl * 0.42 + 0.58
    local ndotv = math_abs(nx * vx + ny * vy + nz * vz)
    local rimBase = 1.0 - ndotv
    local rim = (rimBase * rimBase * math_sqrt(rimBase)) * 0.22 -- ~pow(rimBase, 2.5), much faster than math.pow
    local ndoth = math_max(0, nx * hx + ny * hy + nz * hz)
    local h2 = ndoth * ndoth
    local h4 = h2 * h2
    local spec = (h4 * h4 * h4) * (0.14 + stretchBoost * 0.22) -- exact pow(ndoth, 12) without pow()!
    local shade = halfLambert + rim

    local r = (baseR + stretchBoost * 0.16) * shade + spec * 0.72
    local g = (baseG + stretchBoost * 0.14) * shade + spec * 0.85
    local b = (baseB + stretchBoost * 0.10) * shade + spec * 0.35
    if r > 1 then r = 1 elseif r < 0 then r = 0 end
    if g > 1 then g = 1 elseif g < 0 then g = 0 end
    if b > 1 then b = 1 elseif b < 0 then b = 0 end
    return r * 255, g * 255, b * 255
end

-- ============================================================================
-- SHARED GPU-RESIDENT STATIC IMESH CACHE (Built ONCE on first ENT:Draw!)
-- ============================================================================
local STATIC_MESHES_BUILT = false
local MESH_UPPER_OUTER    = nil
local MESH_UPPER_INNER    = nil
local MESH_UPPER_TEETH    = nil
local MESH_LOWER_OUTER    = nil
local MESH_LOWER_INNER    = nil
local MESH_LOWER_TEETH    = nil
local MESH_THROAT_BACK    = nil
local MESH_BACK_LEAVES    = nil
local MESH_BASE_ROSETTE   = nil
local MESH_EYE_DOME       = nil
local MESH_UVULA          = nil
local MESH_STEM_BULB      = nil

local function BuildStaticShellMesh(isUpper, outerRGB)
    local uSteps, vSteps = 22, 10
    local phiSign = isUpper and 1 or -1
    local sx, sy, sz = STATIC_SUN_DIR.x, STATIC_SUN_DIR.y, STATIC_SUN_DIR.z
    local vx, vy, vz = STATIC_VIEW_DIR.x, STATIC_VIEW_DIR.y, STATIC_VIEW_DIR.z
    local hx, hy, hz = STATIC_HALF_DIR.x, STATIC_HALF_DIR.y, STATIC_HALF_DIR.z

    local px, py, pz = {}, {}, {}
    local cr, cg, cb = {}, {}, {}
    local stride = uSteps + 1

    for iv = 0, vSteps do
        local phi  = (iv / vSteps) * (math_pi * 0.5) * phiSign
        local cosP = math_cos(phi)
        local sinP = math_sin(phi)
        local row  = iv * stride
        for iu = 0, uSteps do
            local theta = (iu / uSteps) * math_pi * 2
            local ux = cosP * math_cos(theta)
            local uy = cosP * math_sin(theta)
            local uz = sinP

            local idx = row + iu
            -- Extend the rear/side hinge skirt slightly past z=0 behind the mouth corners so no gap ever shows!
            local rearSeam = (iv == 0) and math_Clamp((-math_cos(theta) + 0.22) / 0.55, 0, 1) or 0
            px[idx] = ux * BASE_RX
            py[idx] = uy * BASE_RY
            pz[idx] = uz * BASE_RZ - phiSign * rearSeam * 2.4

            local nx, ny, nz = ux / BASE_RX, uy / BASE_RY, uz / BASE_RZ
            local invL = 1.0 / math_sqrt(nx * nx + ny * ny + nz * nz)
            nx, ny, nz = nx * invL, ny * invL, nz * invL

            local r, g, b = ShadeScalar(nx, ny, nz, vx, vy, vz, hx, hy, hz, sx, sy, sz, outerRGB[1], outerRGB[2], outerRGB[3], 0)
            cr[idx], cg[idx], cb[idx] = r, g, b
        end
    end

    local im = Mesh(LeatherMeshMat)
    mesh.Begin(im, MATERIAL_TRIANGLES, uSteps * vSteps * 2)
    for iv = 0, vSteps - 1 do
        local r0 = iv * stride
        local r1 = (iv + 1) * stride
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

local function BuildStaticInnerMesh(isUpper)
    local uSteps, vSteps = 22, 10
    local phiSign = isUpper and 1 or -1
    local inRx, inRy, inRz = BASE_RX * 0.90, BASE_RY * 0.90, BASE_RZ * 0.85
    local sx, sy, sz = STATIC_SUN_DIR.x, STATIC_SUN_DIR.y, STATIC_SUN_DIR.z
    local vx, vy, vz = STATIC_VIEW_DIR.x, STATIC_VIEW_DIR.y, STATIC_VIEW_DIR.z
    local hx, hy, hz = STATIC_HALF_DIR.x, STATIC_HALF_DIR.y, STATIC_HALF_DIR.z

    local opx, opy, opz = {}, {}, {}
    local ipx, ipy, ipz = {}, {}, {}
    local cr, cg, cb    = {}, {}, {}
    local stride = uSteps + 1

    for iv = 0, vSteps do
        local vFrac = iv / vSteps
        local phi   = vFrac * (math_pi * 0.5) * phiSign
        local cosP  = math_cos(phi)
        local sinP  = math_sin(phi)
        -- Keep upper roof & lower floor richly crimson (only darken gently near deep crown)
        local vFade = Lerp(vFrac, 1.0, 0.72)
        local row   = iv * stride

        for iu = 0, uSteps do
            local theta = (iu / uSteps) * math_pi * 2
            local cosT  = math_cos(theta)
            local ux = cosP * cosT
            local uy = cosP * math_sin(theta)
            local uz = sinP

            local idx = row + iu
            local rearSeam = (iv == 0) and math_Clamp((-cosT + 0.22) / 0.55, 0, 1) or 0
            if iv == 0 then
                opx[iu] = ux * BASE_RX
                opy[iu] = uy * BASE_RY
                opz[iu] = uz * BASE_RZ - phiSign * rearSeam * 2.4
            end

            ipx[idx] = ux * inRx
            ipy[idx] = uy * inRy
            ipz[idx] = uz * inRz + phiSign * (1.2 - rearSeam * 2.8)

            local nx, ny, nz = -(ux / BASE_RX), -(uy / BASE_RY), -(uz / BASE_RZ)
            local invL = 1.0 / math_sqrt(nx * nx + ny * ny + nz * nz)
            nx, ny, nz = nx * invL, ny * invL, nz * invL

            -- Keep front & mid-mouth vibrant deep crimson, fading to PITCH BLACK ONLY at the very back throat!
            local backFade = math_Clamp((ux + 0.78) / 0.62, 0, 1)
            local darkMul  = (backFade * backFade) * vFade

            local r, g, b = ShadeScalar(nx, ny, nz, vx, vy, vz, hx, hy, hz, sx, sy, sz,
                INNER_RED_RGB[1] * 1.06, INNER_RED_RGB[2], INNER_RED_RGB[3], 0.05)
            cr[idx] = math_min(255, r * darkMul)
            cg[idx] = math_min(255, g * darkMul)
            cb[idx] = math_min(255, b * darkMul)
        end
    end

    local im = Mesh(LeatherMeshMat)
    -- Curved concave inner crimson dome fading to focused black throat + crimson lip rim!
    mesh.Begin(im, MATERIAL_TRIANGLES, uSteps * vSteps * 2 + uSteps * 2)
    for iv = 0, vSteps - 1 do
        local r0 = iv * stride
        local r1 = (iv + 1) * stride
        for iu = 0, uSteps - 1 do
            local i00, i10 = r0 + iu, r0 + iu + 1
            local i01, i11 = r1 + iu, r1 + iu + 1

            TMP_VEC:SetUnpacked(ipx[i00], ipy[i00], ipz[i00]) mesh.Position(TMP_VEC) mesh.Color(cr[i00], cg[i00], cb[i00], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(ipx[i11], ipy[i11], ipz[i11]) mesh.Position(TMP_VEC) mesh.Color(cr[i11], cg[i11], cb[i11], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(ipx[i10], ipy[i10], ipz[i10]) mesh.Position(TMP_VEC) mesh.Color(cr[i10], cg[i10], cb[i10], 255) mesh.AdvanceVertex()

            TMP_VEC:SetUnpacked(ipx[i00], ipy[i00], ipz[i00]) mesh.Position(TMP_VEC) mesh.Color(cr[i00], cg[i00], cb[i00], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(ipx[i01], ipy[i01], ipz[i01]) mesh.Position(TMP_VEC) mesh.Color(cr[i01], cg[i01], cb[i01], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(ipx[i11], ipy[i11], ipz[i11]) mesh.Position(TMP_VEC) mesh.Color(cr[i11], cg[i11], cb[i11], 255) mesh.AdvanceVertex()
        end
    end

    -- Curved fleshy crimson lip rim joining outer jaw edge to curved red inner dome
    for iu = 0, uSteps - 1 do
        local j0, j1 = iu, iu + 1
        local th0 = (j0 / uSteps) * math_pi * 2
        local th1 = (j1 / uSteps) * math_pi * 2
        local f0 = math_Clamp((math_cos(th0) + 0.85) / 1.10, 0.22, 1.0)
        local f1 = math_Clamp((math_cos(th1) + 0.85) / 1.10, 0.22, 1.0)
        local lr0, lg0, lb0 = INNER_RED_RGB[1] * 0.90 * f0 * 255, INNER_RED_RGB[2] * 0.90 * f0 * 255, INNER_RED_RGB[3] * 0.90 * f0 * 255
        local lr1, lg1, lb1 = INNER_RED_RGB[1] * 0.90 * f1 * 255, INNER_RED_RGB[2] * 0.90 * f1 * 255, INNER_RED_RGB[3] * 0.90 * f1 * 255

        local ox0 = opx[j0] + (ipx[j0] - opx[j0]) * 0.06
        local oy0 = opy[j0] + (ipy[j0] - opy[j0]) * 0.06
        local oz0 = opz[j0] + (ipz[j0] - opz[j0]) * 0.06
        local ox1 = opx[j1] + (ipx[j1] - opx[j1]) * 0.06
        local oy1 = opy[j1] + (ipy[j1] - opy[j1]) * 0.06
        local oz1 = opz[j1] + (ipz[j1] - opz[j1]) * 0.06

        TMP_VEC:SetUnpacked(ox0, oy0, oz0) mesh.Position(TMP_VEC) mesh.Color(lr0, lg0, lb0, 255) mesh.AdvanceVertex()
        TMP_VEC:SetUnpacked(ox1, oy1, oz1) mesh.Position(TMP_VEC) mesh.Color(lr1, lg1, lb1, 255) mesh.AdvanceVertex()
        TMP_VEC:SetUnpacked(ipx[j1], ipy[j1], ipz[j1]) mesh.Position(TMP_VEC) mesh.Color(lr1, lg1, lb1, 255) mesh.AdvanceVertex()

        TMP_VEC:SetUnpacked(ox0, oy0, oz0) mesh.Position(TMP_VEC) mesh.Color(lr0, lg0, lb0, 255) mesh.AdvanceVertex()
        TMP_VEC:SetUnpacked(ipx[j1], ipy[j1], ipz[j1]) mesh.Position(TMP_VEC) mesh.Color(lr1, lg1, lb1, 255) mesh.AdvanceVertex()
        TMP_VEC:SetUnpacked(ipx[j0], ipy[j0], ipz[j0]) mesh.Position(TMP_VEC) mesh.Color(lr0, lg0, lb0, 255) mesh.AdvanceVertex()
    end
    mesh.End()
    return im
end

-- Opaque rear mouth cavity bowl: rich deep crimson cheeks fading into a FOCUSED pitch-black throat hole at the very back!
local function BuildStaticThroatBackMesh()
    local uSteps, vSteps = 20, 14
    local rx, ry, rz = BASE_RX * 0.87, BASE_RY * 0.87, BASE_RZ * 0.88
    local px, py, pz = {}, {}, {}
    local cr, cg, cb = {}, {}, {}
    local stride = uSteps + 1

    for iv = 0, vSteps do
        local phi = ((iv / vSteps) * 2 - 1) * (math_pi * 0.48)
        local cosP = math_cos(phi)
        local sinP = math_sin(phi)
        local row  = iv * stride
        for iu = 0, uSteps do
            -- Spans ONLY the rear half of the cavity (theta 90 deg -> 270 deg) so it never encroaches into the front mouth!
            local theta = math_pi * 0.50 + (iu / uSteps) * math_pi
            local ux = cosP * math_cos(theta)
            local uy = cosP * math_sin(theta)
            local uz = sinP
            local idx = row + iu

            px[idx] = ux * rx
            py[idx] = uy * ry
            pz[idx] = uz * rz

            -- Radial oval throat hole centered at the very back (-1, 0, 0):
            -- Outer cheeks/rim stay rich deep crimson; only the focused center-back gullet fades to pitch black!
            local radFromThroat = math_sqrt((uy / 0.56) * (uy / 0.56) + (uz / 0.62) * (uz / 0.62))
            local depthFromFront = math_Clamp((ux + 0.55) / 0.55, 0, 1)
            local redAmt = math_Clamp(math_max((radFromThroat - 0.55) / 0.72, depthFromFront * 0.88), 0, 1)
            redAmt = redAmt * redAmt * 0.72
            cr[idx] = math_min(255, INNER_RED_RGB[1] * redAmt * 255)
            cg[idx] = math_min(255, INNER_RED_RGB[2] * redAmt * 255)
            cb[idx] = math_min(255, INNER_RED_RGB[3] * redAmt * 255)
        end
    end

    local im = Mesh(LeatherMeshMat)
    mesh.Begin(im, MATERIAL_TRIANGLES, uSteps * vSteps * 2)
    for iv = 0, vSteps - 1 do
        local r0 = iv * stride
        local r1 = (iv + 1) * stride
        for iu = 0, uSteps - 1 do
            local i00, i10 = r0 + iu, r0 + iu + 1
            local i01, i11 = r1 + iu, r1 + iu + 1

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

local function BuildStaticTeethMesh(isUpper, outerRGB)
    -- Curved SHARK-STYLE fangs in medium-slim thickness (13 upper + 12 lower)
    -- 2-tier curved blade curving subtly inward & back toward the jaw corners, cleanly interlocking!
    local rx, ry     = BASE_RX * 0.995, BASE_RY * 0.995
    local slots      = 12
    local toothCount = isUpper and (slots + 1) or slots
    local spanAng    = 1.38
    local step       = (spanAng * 2) / slots
    local aHalf      = step * 0.25 -- Balanced medium-slim thickness (not too wide, not too thin!)
    local signH      = isUpper and -1 or 1
    local sx, sy, sz = STATIC_SUN_DIR.x, STATIC_SUN_DIR.y, STATIC_SUN_DIR.z
    local vx, vy, vz = STATIC_VIEW_DIR.x, STATIC_VIEW_DIR.y, STATIC_VIEW_DIR.z
    local hx, hy, hz = STATIC_HALF_DIR.x, STATIC_HALF_DIR.y, STATIC_HALF_DIR.z

    local im = Mesh(LeatherMeshMat)
    mesh.Begin(im, MATERIAL_TRIANGLES, toothCount * 10)
    for i = 0, toothCount - 1 do
        local aMid   = isUpper and (-spanAng + i * step) or (-spanAng + (i + 0.5) * step)
        local aLeft  = aMid - aHalf
        local aRight = aMid + aHalf

        -- Subtle outward-swept shark-tooth curve (left teeth curve slightly left, right curve slightly right, center curves inward!)
        local curveSign = 0
        if aMid > 0.04 then curveSign = 1 elseif aMid < -0.04 then curveSign = -1 end
        local aMidCurve = aMid + curveSign * 0.016
        local aTipCurve = aMid + curveSign * 0.042
        local midHalf   = aHalf * 0.56

        -- Front fangs taller, tapering cleanly toward the jaw corners
        local arcTaper = 0.62 + 0.38 * math_max(0, math_cos(aMid))
        local toothH   = signH * (9.4 * arcTaper)
        local midZ     = toothH * 0.48

        -- Base ring at lip (z = 0)
        local pL    = Vector(math_cos(aLeft)  * rx, -math_sin(aLeft)  * ry, 0)
        local pR    = Vector(math_cos(aRight) * rx, -math_sin(aRight) * ry, 0)
        local pIn   = Vector(math_cos(aMid) * (rx - 2.3), -math_sin(aMid) * (ry - 2.3), 0)

        -- Curved mid-blade ring (swept subtly sideways & inward like a shark tooth!)
        local midRx, midRy = rx - 0.35, ry - 0.35
        local pMidL  = Vector(math_cos(aMidCurve - midHalf) * midRx, -math_sin(aMidCurve - midHalf) * midRy, midZ)
        local pMidR  = Vector(math_cos(aMidCurve + midHalf) * midRx, -math_sin(aMidCurve + midHalf) * midRy, midZ)
        local pMidIn = Vector(math_cos(aMidCurve) * (rx - 1.9), -math_sin(aMidCurve) * (ry - 1.9), midZ)

        -- Sharp curved shark tip (hooks subtly inward toward the throat!)
        local pTip = Vector(math_cos(aTipCurve) * (rx - 1.25), -math_sin(aTipCurve) * (ry - 1.25), toothH)

        local outX, outY = math_cos(aMid), -math_sin(aMid)
        local rF, gF, bF = ShadeScalar(outX, outY, 0, vx, vy, vz, hx, hy, hz, sx, sy, sz, outerRGB[1], outerRGB[2], outerRGB[3], 0.04)
        local rM, gM, bM = ShadeScalar(outX, outY, 0, vx, vy, vz, hx, hy, hz, sx, sy, sz, outerRGB[1] * 1.06, outerRGB[2] * 1.06, outerRGB[3] * 1.03, 0.07)
        local rT, gT, bT = ShadeScalar(outX, outY, 0, vx, vy, vz, hx, hy, hz, sx, sy, sz, outerRGB[1] * 1.14, outerRGB[2] * 1.14, outerRGB[3] * 1.08, 0.11)
        local rI, gI, bI = rF * 0.48, gF * 0.48, bF * 0.48

        -- Outer curved front face: base -> mid (2 tris) + mid -> tip (1 tri)
        mesh.Position(pL)    mesh.Color(rF, gF, bF, 255) mesh.AdvanceVertex()
        mesh.Position(pR)    mesh.Color(rF, gF, bF, 255) mesh.AdvanceVertex()
        mesh.Position(pMidR) mesh.Color(rM, gM, bM, 255) mesh.AdvanceVertex()

        mesh.Position(pL)    mesh.Color(rF, gF, bF, 255) mesh.AdvanceVertex()
        mesh.Position(pMidR) mesh.Color(rM, gM, bM, 255) mesh.AdvanceVertex()
        mesh.Position(pMidL) mesh.Color(rM, gM, bM, 255) mesh.AdvanceVertex()

        mesh.Position(pMidL) mesh.Color(rM, gM, bM, 255) mesh.AdvanceVertex()
        mesh.Position(pMidR) mesh.Color(rM, gM, bM, 255) mesh.AdvanceVertex()
        mesh.Position(pTip)  mesh.Color(rT, gT, bT, 255) mesh.AdvanceVertex()

        -- Left inner bevel: base -> mid (2 tris) + mid -> tip (1 tri)
        mesh.Position(pIn)    mesh.Color(rI, gI, bI, 255) mesh.AdvanceVertex()
        mesh.Position(pL)     mesh.Color(rI, gI, bI, 255) mesh.AdvanceVertex()
        mesh.Position(pMidL)  mesh.Color(rI, gI, bI, 255) mesh.AdvanceVertex()

        mesh.Position(pIn)    mesh.Color(rI, gI, bI, 255) mesh.AdvanceVertex()
        mesh.Position(pMidL)  mesh.Color(rI, gI, bI, 255) mesh.AdvanceVertex()
        mesh.Position(pMidIn) mesh.Color(rI, gI, bI, 255) mesh.AdvanceVertex()

        mesh.Position(pMidIn) mesh.Color(rI, gI, bI, 255) mesh.AdvanceVertex()
        mesh.Position(pMidL)  mesh.Color(rM, gM, bM, 255) mesh.AdvanceVertex()
        mesh.Position(pTip)   mesh.Color(rT, gT, bT, 255) mesh.AdvanceVertex()

        -- Right inner bevel: base -> mid (2 tris) + mid -> tip (1 tri)
        mesh.Position(pR)     mesh.Color(rI, gI, bI, 255) mesh.AdvanceVertex()
        mesh.Position(pIn)    mesh.Color(rI, gI, bI, 255) mesh.AdvanceVertex()
        mesh.Position(pMidIn) mesh.Color(rI, gI, bI, 255) mesh.AdvanceVertex()

        mesh.Position(pR)     mesh.Color(rI, gI, bI, 255) mesh.AdvanceVertex()
        mesh.Position(pMidIn) mesh.Color(rI, gI, bI, 255) mesh.AdvanceVertex()
        mesh.Position(pMidR)  mesh.Color(rI, gI, bI, 255) mesh.AdvanceVertex()

        mesh.Position(pMidR)  mesh.Color(rM, gM, bM, 255) mesh.AdvanceVertex()
        mesh.Position(pMidIn) mesh.Color(rI, gI, bI, 255) mesh.AdvanceVertex()
        mesh.Position(pTip)   mesh.Color(rT, gT, bT, 255) mesh.AdvanceVertex()

        -- Base cap (1 tri)
        mesh.Position(pR)  mesh.Color(rI, gI, bI, 255) mesh.AdvanceVertex()
        mesh.Position(pL)  mesh.Color(rI, gI, bI, 255) mesh.AdvanceVertex()
        mesh.Position(pIn) mesh.Color(rI, gI, bI, 255) mesh.AdvanceVertex()
    end
    mesh.End()
    return im
end

-- GPU-cached vibrant BRIGHT ORANGE 3D oval eye dome (UnlitGeneric LeatherMeshMat -> NEVER turns black!)
local function BuildStaticEyeMesh()
    local uSteps, vSteps = 16, 7
    local rx, ry, rz = 4.6, 2.7, 1.8
    local sx, sy, sz = STATIC_SUN_DIR.x, STATIC_SUN_DIR.y, STATIC_SUN_DIR.z
    local vx, vy, vz = STATIC_VIEW_DIR.x, STATIC_VIEW_DIR.y, STATIC_VIEW_DIR.z
    local hx, hy, hz = STATIC_HALF_DIR.x, STATIC_HALF_DIR.y, STATIC_HALF_DIR.z

    local px, py, pz = {}, {}, {}
    local cr, cg, cb = {}, {}, {}
    local stride = uSteps + 1

    for iv = 0, vSteps do
        -- Start slightly below equator (-0.12 rad) so eye perimeter seats flush into green skin with zero gap!
        local phi  = -0.12 + (iv / vSteps) * (math_pi * 0.5 + 0.12)
        local cosP = math_cos(phi)
        local sinP = math_sin(phi)
        local row  = iv * stride
        for iu = 0, uSteps do
            local theta = (iu / uSteps) * math_pi * 2
            local ux = cosP * math_cos(theta)
            local uy = cosP * math_sin(theta)
            local uz = sinP
            local idx = row + iu

            px[idx] = ux * rx
            py[idx] = uy * ry
            pz[idx] = uz * rz

            local nx, ny, nz = ux / rx, uy / ry, uz / rz
            local invL = 1.0 / math_sqrt(nx * nx + ny * ny + nz * nz)
            nx, ny, nz = nx * invL, ny * invL, nz * invL

            -- Luminous Luigi's Mansion tangerine-orange eye with warm golden highlight on top!
            local r, g, b = ShadeScalar(nx, ny, nz, vx, vy, vz, hx, hy, hz, sx, sy, sz, 1.0, 0.48, 0.03, 0.14)
            -- Floor brightness so eyes always glow vibrant orange even in dark corners
            cr[idx] = math_Clamp(math_max(r, 215), 0, 255)
            cg[idx] = math_Clamp(math_max(g, 92),  0, 255)
            cb[idx] = math_Clamp(b, 0, 255)
        end
    end

    local im = Mesh(LeatherMeshMat)
    mesh.Begin(im, MATERIAL_TRIANGLES, uSteps * vSteps * 2)
    for iv = 0, vSteps - 1 do
        local r0 = iv * stride
        local r1 = (iv + 1) * stride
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

-- GPU-cached GREEN dangling uvula/tonsil (stalk + plump teardrop bulb) for the back of the throat!
local function BuildStaticUvulaMesh()
    local uSteps = 12
    local stalkRings = 4
    local bulbRings  = 8
    local sx, sy, sz = STATIC_SUN_DIR.x, STATIC_SUN_DIR.y, STATIC_SUN_DIR.z
    local vx, vy, vz = STATIC_VIEW_DIR.x, STATIC_VIEW_DIR.y, STATIC_VIEW_DIR.z
    local hx, hy, hz = STATIC_HALF_DIR.x, STATIC_HALF_DIR.y, STATIC_HALF_DIR.z

    local im = Mesh(LeatherMeshMat)
    mesh.Begin(im, MATERIAL_TRIANGLES, (stalkRings + bulbRings) * uSteps * 2)

    -- 1. Slim green hanging stalk from z = 0 down to z = -4.6
    for ir = 0, stalkRings - 1 do
        local f0, f1 = ir / stalkRings, (ir + 1) / stalkRings
        local z0, z1 = -f0 * 4.6, -f1 * 4.6
        local rad0, rad1 = Lerp(f0, 1.15, 0.78), Lerp(f1, 1.15, 0.78)
        for iu = 0, uSteps - 1 do
            local a0 = (iu / uSteps) * math_pi * 2
            local a1 = ((iu + 1) / uSteps) * math_pi * 2
            local c0, s0 = math_cos(a0), math_sin(a0)
            local c1, s1 = math_cos(a1), math_sin(a1)
            local r0, g0, b0 = ShadeScalar(c0, s0, 0, vx, vy, vz, hx, hy, hz, sx, sy, sz, 0.42, 0.76, 0.18, 0.04)
            local r1, g1, b1 = ShadeScalar(c1, s1, 0, vx, vy, vz, hx, hy, hz, sx, sy, sz, 0.42, 0.76, 0.18, 0.04)

            TMP_VEC:SetUnpacked(c0 * rad0, s0 * rad0, z0) mesh.Position(TMP_VEC) mesh.Color(r0, g0, b0, 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(c1 * rad0, s1 * rad0, z0) mesh.Position(TMP_VEC) mesh.Color(r1, g1, b1, 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(c1 * rad1, s1 * rad1, z1) mesh.Position(TMP_VEC) mesh.Color(r1, g1, b1, 255) mesh.AdvanceVertex()

            TMP_VEC:SetUnpacked(c0 * rad0, s0 * rad0, z0) mesh.Position(TMP_VEC) mesh.Color(r0, g0, b0, 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(c1 * rad1, s1 * rad1, z1) mesh.Position(TMP_VEC) mesh.Color(r1, g1, b1, 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(c0 * rad1, s0 * rad1, z1) mesh.Position(TMP_VEC) mesh.Color(r0, g0, b0, 255) mesh.AdvanceVertex()
        end
    end

    -- 2. Bright green plump teardrop bulb hanging at z = -6.0
    local brx, bry, brz = 2.0, 2.0, 2.4
    local bzOff = -6.0
    for iv = 0, bulbRings - 1 do
        local p0 = -math_pi * 0.5 + (iv / bulbRings) * math_pi
        local p1 = -math_pi * 0.5 + ((iv + 1) / bulbRings) * math_pi
        local cp0, sp0 = math_cos(p0), math_sin(p0)
        local cp1, sp1 = math_cos(p1), math_sin(p1)
        for iu = 0, uSteps - 1 do
            local a0 = (iu / uSteps) * math_pi * 2
            local a1 = ((iu + 1) / uSteps) * math_pi * 2
            local c0, s0 = math_cos(a0), math_sin(a0)
            local c1, s1 = math_cos(a1), math_sin(a1)

            local r00, g00, b00 = ShadeScalar(cp0 * c0, cp0 * s0, sp0, vx, vy, vz, hx, hy, hz, sx, sy, sz, 0.54, 0.88, 0.24, 0.12)
            local r10, g10, b10 = ShadeScalar(cp0 * c1, cp0 * s1, sp0, vx, vy, vz, hx, hy, hz, sx, sy, sz, 0.54, 0.88, 0.24, 0.12)
            local r01, g01, b01 = ShadeScalar(cp1 * c0, cp1 * s0, sp1, vx, vy, vz, hx, hy, hz, sx, sy, sz, 0.54, 0.88, 0.24, 0.12)
            local r11, g11, b11 = ShadeScalar(cp1 * c1, cp1 * s1, sp1, vx, vy, vz, hx, hy, hz, sx, sy, sz, 0.54, 0.88, 0.24, 0.12)

            TMP_VEC:SetUnpacked(cp0 * c0 * brx, cp0 * s0 * bry, bzOff + sp0 * brz) mesh.Position(TMP_VEC) mesh.Color(r00, g00, b00, 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(cp0 * c1 * brx, cp0 * s1 * bry, bzOff + sp0 * brz) mesh.Position(TMP_VEC) mesh.Color(r10, g10, b10, 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(cp1 * c1 * brx, cp1 * s1 * bry, bzOff + sp1 * brz) mesh.Position(TMP_VEC) mesh.Color(r11, g11, b11, 255) mesh.AdvanceVertex()

            TMP_VEC:SetUnpacked(cp0 * c0 * brx, cp0 * s0 * bry, bzOff + sp0 * brz) mesh.Position(TMP_VEC) mesh.Color(r00, g00, b00, 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(cp1 * c1 * brx, cp1 * s1 * bry, bzOff + sp1 * brz) mesh.Position(TMP_VEC) mesh.Color(r11, g11, b11, 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(cp1 * c0 * brx, cp1 * s0 * bry, bzOff + sp1 * brz) mesh.Position(TMP_VEC) mesh.Color(r01, g01, b01, 255) mesh.AdvanceVertex()
        end
    end
    mesh.End()
    return im
end

-- GPU-cached stem base bulb dome (replaces ClientsideModel sphere at the root!)
local function BuildStaticStemBulbMesh()
    local uSteps, vSteps = 14, 6
    local rx, ry, rz = 7.2, 7.2, 4.5
    local sx, sy, sz = STATIC_SUN_DIR.x, STATIC_SUN_DIR.y, STATIC_SUN_DIR.z
    local vx, vy, vz = STATIC_VIEW_DIR.x, STATIC_VIEW_DIR.y, STATIC_VIEW_DIR.z
    local hx, hy, hz = STATIC_HALF_DIR.x, STATIC_HALF_DIR.y, STATIC_HALF_DIR.z

    local px, py, pz, cr, cg, cb = {}, {}, {}, {}, {}, {}
    local stride = uSteps + 1
    for iv = 0, vSteps do
        local phi = (iv / vSteps) * (math_pi * 0.5)
        local cosP, sinP = math_cos(phi), math_sin(phi)
        local row = iv * stride
        for iu = 0, uSteps do
            local theta = (iu / uSteps) * math_pi * 2
            local ux, uy, uz = cosP * math_cos(theta), cosP * math_sin(theta), sinP
            local idx = row + iu
            px[idx], py[idx], pz[idx] = ux * rx, uy * ry, uz * rz + 2.0
            local r, g, b = ShadeScalar(ux, uy, uz, vx, vy, vz, hx, hy, hz, sx, sy, sz, 0.24, 0.48, 0.14, 0)
            cr[idx], cg[idx], cb[idx] = r, g, b
        end
    end
    local im = Mesh(LeatherMeshMat)
    mesh.Begin(im, MATERIAL_TRIANGLES, uSteps * vSteps * 2)
    for iv = 0, vSteps - 1 do
        local r0, r1 = iv * stride, (iv + 1) * stride
        for iu = 0, uSteps - 1 do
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

local function BuildStaticBackLeavesMesh()
    local leaves = {
        { roll =   0, pitch = -18, len = 46, wid = 16 },
        { roll =  56, pitch = -16, len = 48, wid = 15 },
        { roll = -56, pitch = -16, len = 48, wid = 15 },
        { roll = 180, pitch =  16, len = 40, wid = 14 },
    }
    local sx, sy, sz = STATIC_SUN_DIR.x, STATIC_SUN_DIR.y, STATIC_SUN_DIR.z
    local vx, vy, vz = STATIC_VIEW_DIR.x, STATIC_VIEW_DIR.y, STATIC_VIEW_DIR.z
    local hx, hy, hz = STATIC_HALF_DIR.x, STATIC_HALF_DIR.y, STATIC_HALF_DIR.z

    local im = Mesh(LeatherMeshMat)
    mesh.Begin(im, MATERIAL_TRIANGLES, #leaves * 4)
    for _, lf in ipairs(leaves) do
        local ang = Angle(lf.pitch, 0, lf.roll)
        local fwd, right, up = ang:Forward(), ang:Right(), ang:Up()
        -- Attached cleanly behind the exterior rear skull (-26.5) so leaves NEVER poke into the mouth!
        local base = -fwd * 26.5
        local mid  = base + up * (lf.len * 0.56) - fwd * 2.5
        local tip  = base + up * lf.len - fwd * 8.0
        local lPt  = base + up * (lf.len * 0.52) - right * lf.wid - fwd * 5.5
        local rPt  = base + up * (lf.len * 0.52) + right * lf.wid - fwd * 5.5

        local rE, gE, bE = ShadeScalar(fwd.x, fwd.y, fwd.z, vx, vy, vz, hx, hy, hz, sx, sy, sz, 0.18, 0.42, 0.12, 0)
        local rV, gV, bV = ShadeScalar(fwd.x, fwd.y, fwd.z, vx, vy, vz, hx, hy, hz, sx, sy, sz, 0.34, 0.58, 0.19, 0.04)

        mesh.Position(base) mesh.Color(rE, gE, bE, 255) mesh.AdvanceVertex()
        mesh.Position(lPt)  mesh.Color(rE, gE, bE, 255) mesh.AdvanceVertex()
        mesh.Position(mid)  mesh.Color(rV, gV, bV, 255) mesh.AdvanceVertex()

        mesh.Position(mid)  mesh.Color(rV, gV, bV, 255) mesh.AdvanceVertex()
        mesh.Position(lPt)  mesh.Color(rE, gE, bE, 255) mesh.AdvanceVertex()
        mesh.Position(tip)  mesh.Color(rE, gE, bE, 255) mesh.AdvanceVertex()

        mesh.Position(base) mesh.Color(rE, gE, bE, 255) mesh.AdvanceVertex()
        mesh.Position(mid)  mesh.Color(rV, gV, bV, 255) mesh.AdvanceVertex()
        mesh.Position(rPt)  mesh.Color(rE, gE, bE, 255) mesh.AdvanceVertex()

        mesh.Position(mid)  mesh.Color(rV, gV, bV, 255) mesh.AdvanceVertex()
        mesh.Position(tip)  mesh.Color(rE, gE, bE, 255) mesh.AdvanceVertex()
        mesh.Position(rPt)  mesh.Color(rE, gE, bE, 255) mesh.AdvanceVertex()
    end
    mesh.End()
    return im
end

local function BuildStaticBaseRosetteMesh()
    local leafCount = 7
    local sx, sy, sz = STATIC_SUN_DIR.x, STATIC_SUN_DIR.y, STATIC_SUN_DIR.z
    local vx, vy, vz = STATIC_VIEW_DIR.x, STATIC_VIEW_DIR.y, STATIC_VIEW_DIR.z
    local hx, hy, hz = STATIC_HALF_DIR.x, STATIC_HALF_DIR.y, STATIC_HALF_DIR.z

    local im = Mesh(LeatherMeshMat)
    mesh.Begin(im, MATERIAL_TRIANGLES, leafCount * 4)
    for i = 0, leafCount - 1 do
        local a     = (i / leafCount) * 360
        local pitch = (i % 2 == 0) and 22 or 34
        local len   = (i % 2 == 0) and 38 or 30
        local wid   = (i % 2 == 0) and 13 or 11
        local ang   = Angle(-pitch, a, 0)
        local fwd, right, up = ang:Forward(), ang:Right(), ang:Up()
        local root  = Vector(0, 0, 4)
        local mid   = root + fwd * (len * 0.54) + up * 7.5
        local tip   = root + fwd * len + up * 2.0
        local lPt   = root + fwd * (len * 0.48) - right * wid + up * 4.5
        local rPt   = root + fwd * (len * 0.48) + right * wid + up * 4.5

        local rE, gE, bE = ShadeScalar(up.x, up.y, up.z, vx, vy, vz, hx, hy, hz, sx, sy, sz, 0.16, 0.40, 0.12, 0)
        local rV, gV, bV = ShadeScalar(up.x, up.y, up.z, vx, vy, vz, hx, hy, hz, sx, sy, sz, 0.32, 0.56, 0.18, 0.05)

        mesh.Position(root) mesh.Color(rE, gE, bE, 255) mesh.AdvanceVertex()
        mesh.Position(lPt)  mesh.Color(rE, gE, bE, 255) mesh.AdvanceVertex()
        mesh.Position(mid)  mesh.Color(rV, gV, bV, 255) mesh.AdvanceVertex()

        mesh.Position(mid)  mesh.Color(rV, gV, bV, 255) mesh.AdvanceVertex()
        mesh.Position(lPt)  mesh.Color(rE, gE, bE, 255) mesh.AdvanceVertex()
        mesh.Position(tip)  mesh.Color(rE, gE, bE, 255) mesh.AdvanceVertex()

        mesh.Position(root) mesh.Color(rE, gE, bE, 255) mesh.AdvanceVertex()
        mesh.Position(mid)  mesh.Color(rV, gV, bV, 255) mesh.AdvanceVertex()
        mesh.Position(rPt)  mesh.Color(rE, gE, bE, 255) mesh.AdvanceVertex()

        mesh.Position(mid)  mesh.Color(rV, gV, bV, 255) mesh.AdvanceVertex()
        mesh.Position(tip)  mesh.Color(rE, gE, bE, 255) mesh.AdvanceVertex()
        mesh.Position(rPt)  mesh.Color(rE, gE, bE, 255) mesh.AdvanceVertex()
    end
    mesh.End()
    return im
end

local function EnsureStaticMeshes()
    if STATIC_MESHES_BUILT then return end
    STATIC_MESHES_BUILT = true
    MESH_UPPER_OUTER  = BuildStaticShellMesh(true,  OUTER_UPPER_RGB)
    MESH_UPPER_INNER  = BuildStaticInnerMesh(true)
    MESH_UPPER_TEETH  = BuildStaticTeethMesh(true,  OUTER_UPPER_RGB)
    MESH_LOWER_OUTER  = BuildStaticShellMesh(false, OUTER_LOWER_RGB)
    MESH_LOWER_INNER  = BuildStaticInnerMesh(false)
    MESH_LOWER_TEETH  = BuildStaticTeethMesh(false, TEETH_LOWER_RGB)
    MESH_THROAT_BACK  = BuildStaticThroatBackMesh()
    MESH_BACK_LEAVES  = BuildStaticBackLeavesMesh()
    MESH_BASE_ROSETTE = BuildStaticBaseRosetteMesh()
    MESH_EYE_DOME     = BuildStaticEyeMesh()
    MESH_UVULA        = BuildStaticUvulaMesh()
    MESH_STEM_BULB    = BuildStaticStemBulbMesh()
end

local function DrawStaticIMeshScale(im, pos, ang, sx, sy, sz)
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

local function DrawStaticIMesh(im, pos, ang, scale)
    if not im then return end
    TMP_MAT:Identity()
    TMP_MAT:Translate(pos)
    TMP_MAT:Rotate(ang)
    if scale and scale ~= 1 then
        TMP_SCL:SetUnpacked(scale, scale, scale)
        TMP_MAT:Scale(TMP_SCL)
    end
    cam.PushModelMatrix(TMP_MAT)
        im:Draw()
    cam.PopModelMatrix()
end

-- ============================================================================
-- ZERO-ALLOCATION FAST DYNAMIC PUNCH-TENT SHELL (ONLY runs during 0.52s punches!)
-- ============================================================================
local DYN_U = 16
local DYN_V = 7
local DYN_STRIDE = DYN_U + 1

local DYN_COS_T, DYN_SIN_T = {}, {}
for iu = 0, DYN_U do
    local th = (iu / DYN_U) * math_pi * 2
    DYN_COS_T[iu] = math_cos(th)
    DYN_SIN_T[iu] = math_sin(th)
end

local DYN_COS_P_UP, DYN_SIN_P_UP = {}, {}
local DYN_COS_P_DN, DYN_SIN_P_DN = {}, {}
for iv = 0, DYN_V do
    local phi = (iv / DYN_V) * (math_pi * 0.5)
    DYN_COS_P_UP[iv] = math_cos(phi)
    DYN_SIN_P_UP[iv] = math_sin(phi)
    DYN_COS_P_DN[iv] = math_cos(-phi)
    DYN_SIN_P_DN[iv] = math_sin(-phi)
end

-- Reusable flat scalar scratch buffers (ZERO tables/Vectors created per frame!)
local SCR_PX, SCR_PY, SCR_PZ = {}, {}, {}
local SCR_NX, SCR_NY, SCR_NZ = {}, {}, {}
local SCR_ST                 = {}
local SCR_CR, SCR_CG, SCR_CB = {}, {}, {}
local B_DX, B_DY, B_DZ, B_PP, B_IR = {}, {}, {}, {}, {}

local function DrawDeformedClamShellFast(headPos, jawAng, isUpper, rx, ry, rz, activeBumps, now, viewDir, outerRGB)
    local fwd, right, up = jawAng:Forward(), jawAng:Right(), jawAng:Up()
    local fx, fy, fz = fwd.x, fwd.y, fwd.z
    local rxA, ryA, rzA = right.x, right.y, right.z
    local uxA, uyA, uzA = up.x, up.y, up.z
    local hpx, hpy, hpz = headPos.x, headPos.y, headPos.z

    local sx, sy, sz = SUN_DIR.x, SUN_DIR.y, SUN_DIR.z
    local vx, vy, vz = viewDir.x, viewDir.y, viewDir.z
    local hx, hy, hz = sx + vx, sy + vy, sz + vz
    local hLen = math_sqrt(hx * hx + hy * hy + hz * hz)
    if hLen > 0.0001 then
        local invH = 1.0 / hLen
        hx, hy, hz = hx * invH, hy * invH, hz * invH
    end

    -- Precompute bump pop envelopes ONCE per jaw (supports staggered hand + leg punches!)
    local bumpCount = #activeBumps
    for bi = 1, bumpCount do
        local b = activeBumps[bi]
        local age = now - b.born
        local pop = 0
        if age > 0 then
            local frac = math_Clamp(age / b.life, 0, 1)
            pop = (frac < 0.18)
                and math_sin((frac / 0.18) * (math_pi * 0.5))
                or math_pow(math_cos(((frac - 0.18) / 0.82) * (math_pi * 0.5)), 1.35)
        end
        local bd = b.dir
        B_DX[bi] = bd.x
        B_DY[bi] = bd.y
        B_DZ[bi] = bd.z
        B_PP[bi] = b.push * pop
        B_IR[bi] = 1.0 / b.radius
    end

    local cosPTbl = isUpper and DYN_COS_P_UP or DYN_COS_P_DN
    local sinPTbl = isUpper and DYN_SIN_P_UP or DYN_SIN_P_DN
    local invRx, invRy, invRz = 1.0 / rx, 1.0 / ry, 1.0 / rz
    local baseR, baseG, baseB = outerRGB[1], outerRGB[2], outerRGB[3]

    for iv = 0, DYN_V do
        local cosP = cosPTbl[iv]
        local sinP = sinPTbl[iv]
        local row  = iv * DYN_STRIDE
        for iu = 0, DYN_U do
            local ux = cosP * DYN_COS_T[iu]
            local uy = cosP * DYN_SIN_T[iu]
            local uz = sinP

            local lx = ux * rx
            local ly = uy * ry
            local lz = uz * rz

            local stretch = 0
            for bi = 1, bumpCount do
                local bdx, bdy, bdz = B_DX[bi], B_DY[bi], B_DZ[bi]
                local dot = ux * bdx + uy * bdy + uz * bdz
                if dot > 0.15 then
                    if dot > 1 then dot = 1 end
                    local angDist = math_acos(dot)
                    local fall = 1.0 - angDist * B_IR[bi]
                    if fall > 0 then
                        local tent = fall * fall * (3.0 - 2.0 * fall)
                        local disp = tent * B_PP[bi]
                        lx = lx + bdx * disp
                        ly = ly + bdy * disp
                        lz = lz + bdz * disp
                        if tent > stretch then stretch = tent end
                    end
                end
            end

            local idx = row + iu
            SCR_PX[idx] = hpx + fx * lx + rxA * ly + uxA * lz
            SCR_PY[idx] = hpy + fy * lx + ryA * ly + uyA * lz
            SCR_PZ[idx] = hpz + fz * lx + rzA * ly + uzA * lz

            local nx = fx * (ux * invRx) + rxA * (uy * invRy) + uxA * (uz * invRz)
            local ny = fy * (ux * invRx) + ryA * (uy * invRy) + uyA * (uz * invRz)
            local nz = fz * (ux * invRx) + rzA * (uy * invRy) + uzA * (uz * invRz)
            local invN = 1.0 / math_sqrt(nx * nx + ny * ny + nz * nz)
            nx, ny, nz = nx * invN, ny * invN, nz * invN

            SCR_NX[idx], SCR_NY[idx], SCR_NZ[idx] = nx, ny, nz
            SCR_ST[idx] = stretch

            -- Pre-shade each shared grid vertex ONCE!
            local r, g, b = ShadeScalar(nx, ny, nz, vx, vy, vz, hx, hy, hz, sx, sy, sz, baseR, baseG, baseB, stretch)
            SCR_CR[idx], SCR_CG[idx], SCR_CB[idx] = r, g, b
        end
    end

    mesh.Begin(MATERIAL_TRIANGLES, DYN_U * DYN_V * 2)
    for iv = 0, DYN_V - 1 do
        local r0 = iv * DYN_STRIDE
        local r1 = (iv + 1) * DYN_STRIDE
        for iu = 0, DYN_U - 1 do
            local i00, i10 = r0 + iu, r0 + iu + 1
            local i01, i11 = r1 + iu, r1 + iu + 1

            local s00, s10, s01, s11 = SCR_ST[i00], SCR_ST[i10], SCR_ST[i01], SCR_ST[i11]
            local c00r, c00g, c00b = SCR_CR[i00], SCR_CG[i00], SCR_CB[i00]
            local c10r, c10g, c10b = SCR_CR[i10], SCR_CG[i10], SCR_CB[i10]
            local c01r, c01g, c01b = SCR_CR[i01], SCR_CG[i01], SCR_CB[i01]
            local c11r, c11g, c11b = SCR_CR[i11], SCR_CG[i11], SCR_CB[i11]

            -- Recompute true deformed 3D slope normal ONLY on actively stretched punch-tent quads!
            if s00 > 0.02 or s10 > 0.02 or s01 > 0.02 or s11 > 0.02 then
                local e1x = SCR_PX[i10] - SCR_PX[i00]
                local e1y = SCR_PY[i10] - SCR_PY[i00]
                local e1z = SCR_PZ[i10] - SCR_PZ[i00]
                local e2x = SCR_PX[i01] - SCR_PX[i00]
                local e2y = SCR_PY[i01] - SCR_PY[i00]
                local e2z = SCR_PZ[i01] - SCR_PZ[i00]
                local fnx = e1y * e2z - e1z * e2y
                local fny = e1z * e2x - e1x * e2z
                local fnz = e1x * e2y - e1y * e2x
                local fl2 = fnx * fnx + fny * fny + fnz * fnz
                if fl2 > 0.0001 then
                    local invF = 1.0 / math_sqrt(fl2)
                    fnx, fny, fnz = fnx * invF, fny * invF, fnz * invF
                    if (fnx * SCR_NX[i00] + fny * SCR_NY[i00] + fnz * SCR_NZ[i00]) < 0 then
                        fnx, fny, fnz = -fnx, -fny, -fnz
                    end
                    c00r, c00g, c00b = ShadeScalar(fnx, fny, fnz, vx, vy, vz, hx, hy, hz, sx, sy, sz, baseR, baseG, baseB, s00)
                    c10r, c10g, c10b = ShadeScalar(fnx, fny, fnz, vx, vy, vz, hx, hy, hz, sx, sy, sz, baseR, baseG, baseB, s10)
                    c01r, c01g, c01b = ShadeScalar(fnx, fny, fnz, vx, vy, vz, hx, hy, hz, sx, sy, sz, baseR, baseG, baseB, s01)
                    c11r, c11g, c11b = ShadeScalar(fnx, fny, fnz, vx, vy, vz, hx, hy, hz, sx, sy, sz, baseR, baseG, baseB, s11)
                end
            end

            TMP_VEC:SetUnpacked(SCR_PX[i00], SCR_PY[i00], SCR_PZ[i00]) mesh.Position(TMP_VEC) mesh.Color(c00r, c00g, c00b, 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(SCR_PX[i10], SCR_PY[i10], SCR_PZ[i10]) mesh.Position(TMP_VEC) mesh.Color(c10r, c10g, c10b, 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(SCR_PX[i11], SCR_PY[i11], SCR_PZ[i11]) mesh.Position(TMP_VEC) mesh.Color(c11r, c11g, c11b, 255) mesh.AdvanceVertex()

            TMP_VEC:SetUnpacked(SCR_PX[i00], SCR_PY[i00], SCR_PZ[i00]) mesh.Position(TMP_VEC) mesh.Color(c00r, c00g, c00b, 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(SCR_PX[i11], SCR_PY[i11], SCR_PZ[i11]) mesh.Position(TMP_VEC) mesh.Color(c11r, c11g, c11b, 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(SCR_PX[i01], SCR_PY[i01], SCR_PZ[i01]) mesh.Position(TMP_VEC) mesh.Color(c01r, c01g, c01b, 255) mesh.AdvanceVertex()
        end
    end
    mesh.End()
end

-- ============================================================================
-- SINGLE-DRAW-CALL ARTICULATED BENT-STICK VINE NECK + 4 THORNS (Zero Allocations!)
-- Builds a tall Luigi's Mansion 2 vine stalk: straight stick -> crisp curved
-- elbow joint -> straight stick -> crisp curved elbow joint -> head socket!
-- ============================================================================
local STEM_RINGS = 11 -- 10 segments (0..10)
local STEM_SIDES = 7
local STEM_COS, STEM_SIN = {}, {}
for s = 0, STEM_SIDES do
    local a = (s / STEM_SIDES) * math_pi * 2
    STEM_COS[s] = math_cos(a)
    STEM_SIN[s] = math_sin(a)
end
local SP_X, SP_Y, SP_Z, SP_RAD = {}, {}, {}, {}
local STEM_RX, STEM_RY, STEM_RZ = {}, {}, {}
local STEM_CR, STEM_CG, STEM_CB = {}, {}, {}

local function DrawArticulatedVineStem(p0x, p0y, p0z, b1x, b1y, b1z, b2x, b2y, b2z, p3x, p3y, p3z, rightX, rightY)
    -- Build 11 spine rings: straight stick P0->B1, tight curved fillet at B1, straight stick B1->B2,
    -- tight curved fillet at B2, and final stick segment into the rear skull socket P3!
    -- Corner fillet points around Bend 1 (f = 0.78 on P0->B1 and f = 0.22 on B1->B2)
    local a1x, a1y, a1z = p0x + (b1x - p0x) * 0.78, p0y + (b1y - p0y) * 0.78, p0z + (b1z - p0z) * 0.78
    local c1x, c1y, c1z = b1x + (b2x - b1x) * 0.22, b1y + (b2y - b1y) * 0.22, b1z + (b2z - b1z) * 0.22
    -- Corner fillet points around Bend 2 (f = 0.78 on B1->B2 and f = 0.26 on B2->P3)
    local a2x, a2y, a2z = b1x + (b2x - b1x) * 0.78, b1y + (b2y - b1y) * 0.78, b1z + (b2z - b1z) * 0.78
    local c2x, c2y, c2z = b2x + (p3x - b2x) * 0.26, b2y + (p3y - b2y) * 0.26, b2z + (p3z - b2z) * 0.26

    -- Ring 0: Ground root
    SP_X[0], SP_Y[0], SP_Z[0], SP_RAD[0] = p0x, p0y, p0z, 5.6
    -- Ring 1: Mid Straight Stick #1
    SP_X[1], SP_Y[1], SP_Z[1], SP_RAD[1] = p0x + (a1x - p0x) * 0.50, p0y + (a1y - p0y) * 0.50, p0z + (a1z - p0z) * 0.50, 5.2
    -- Ring 2: End of Straight Stick #1 (entry to Curve #1)
    SP_X[2], SP_Y[2], SP_Z[2], SP_RAD[2] = a1x, a1y, a1z, 5.0
    -- Ring 3: Peak of Curve #1 (quadratic Bezier midpoint with crisp woody knuckle bulge!)
    SP_X[3], SP_Y[3], SP_Z[3], SP_RAD[3] = 0.25 * a1x + 0.50 * b1x + 0.25 * c1x, 0.25 * a1y + 0.50 * b1y + 0.25 * c1y, 0.25 * a1z + 0.50 * b1z + 0.25 * c1z, 5.7
    -- Ring 4: Exit of Curve #1 (start of Straight Stick #2)
    SP_X[4], SP_Y[4], SP_Z[4], SP_RAD[4] = c1x, c1y, c1z, 4.9
    -- Ring 5: Mid Straight Stick #2
    SP_X[5], SP_Y[5], SP_Z[5], SP_RAD[5] = c1x + (a2x - c1x) * 0.50, c1y + (a2y - c1y) * 0.50, c1z + (a2z - c1z) * 0.50, 4.6
    -- Ring 6: End of Straight Stick #2 (entry to Curve #2)
    SP_X[6], SP_Y[6], SP_Z[6], SP_RAD[6] = a2x, a2y, a2z, 4.5
    -- Ring 7: Peak of Curve #2 (upper curved woody knuckle!)
    SP_X[7], SP_Y[7], SP_Z[7], SP_RAD[7] = 0.25 * a2x + 0.50 * b2x + 0.25 * c2x, 0.25 * a2y + 0.50 * b2y + 0.25 * c2y, 0.25 * a2z + 0.50 * b2z + 0.25 * c2z, 5.1
    -- Ring 8: Exit of Curve #2 (start of upper neck stick)
    SP_X[8], SP_Y[8], SP_Z[8], SP_RAD[8] = c2x, c2y, c2z, 4.3
    -- Ring 9: Mid upper neck stick
    SP_X[9], SP_Y[9], SP_Z[9], SP_RAD[9] = c2x + (p3x - c2x) * 0.55, c2y + (p3y - c2y) * 0.55, c2z + (p3z - c2z) * 0.55, 4.1
    -- Ring 10: Rear skull attachment socket
    SP_X[10], SP_Y[10], SP_Z[10], SP_RAD[10] = p3x, p3y, p3z, 4.0

    local sx, sy, sz = SUN_DIR.x, SUN_DIR.y, SUN_DIR.z
    local stride = STEM_SIDES + 1

    for i = 0, STEM_RINGS - 1 do
        local cx, cy, cz, rad = SP_X[i], SP_Y[i], SP_Z[i], SP_RAD[i]
        -- Compute true 3D tangent along the bent stick so rings stay round at every bend!
        local iPrev = (i > 0) and (i - 1) or 0
        local iNext = (i < STEM_RINGS - 1) and (i + 1) or (STEM_RINGS - 1)
        local tx = SP_X[iNext] - SP_X[iPrev]
        local ty = SP_Y[iNext] - SP_Y[iPrev]
        local tz = SP_Z[iNext] - SP_Z[iPrev]
        local tLen = math_sqrt(tx * tx + ty * ty + tz * tz)
        if tLen > 0.001 then
            local invT = 1.0 / tLen
            tx, ty, tz = tx * invT, ty * invT, tz * invT
        else
            tx, ty, tz = 0, 0, 1
        end

        -- Orthonormal basis perpendicular to tangent using plant right vector (rightX, rightY, 0)
        local bx = ty * 0 - tz * rightY
        local by = tz * rightX - tx * 0
        local bz = tx * rightY - ty * rightX
        local bLen = math_sqrt(bx * bx + by * by + bz * bz)
        if bLen > 0.001 then
            local invB = 1.0 / bLen
            bx, by, bz = bx * invB, by * invB, bz * invB
        else
            bx, by, bz = 1, 0, 0
        end

        local row = i * stride
        for s = 0, STEM_SIDES do
            local cs, sn = STEM_COS[s], STEM_SIN[s]
            local nx = rightX * cs + bx * sn
            local ny = rightY * cs + by * sn
            local nz = bz * sn
            local idx = row + s
            STEM_RX[idx] = cx + nx * rad
            STEM_RY[idx] = cy + ny * rad
            STEM_RZ[idx] = cz + nz * rad
            local shade = (nx * sx + ny * sy + nz * sz) * 0.36 + 0.68
            -- Slightly richer knuckle contrast on the bent elbows (rings 3 & 7)
            local knuckleTint = (i == 3 or i == 7) and 0.90 or 1.0
            STEM_CR[idx] = math_min(255, 0.30 * knuckleTint * shade * 255)
            STEM_CG[idx] = math_min(255, 0.54 * knuckleTint * shade * 255)
            STEM_CB[idx] = math_min(255, 0.17 * knuckleTint * shade * 255)
        end
    end

    local fwdX, fwdY = rightY, -rightX
    -- 1 single mesh submission: 10 articulated stick/bend tube segments + 4 thorns on straight stick segments!
    mesh.Begin(MATERIAL_TRIANGLES, (STEM_RINGS - 1) * STEM_SIDES * 2 + 12)
    for i = 0, STEM_RINGS - 2 do
        local r0 = i * stride
        local r1 = (i + 1) * stride
        for s = 0, STEM_SIDES - 1 do
            local i00, i10 = r0 + s, r0 + s + 1
            local i01, i11 = r1 + s, r1 + s + 1

            TMP_VEC:SetUnpacked(STEM_RX[i00], STEM_RY[i00], STEM_RZ[i00]) mesh.Position(TMP_VEC) mesh.Color(STEM_CR[i00], STEM_CG[i00], STEM_CB[i00], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(STEM_RX[i10], STEM_RY[i10], STEM_RZ[i10]) mesh.Position(TMP_VEC) mesh.Color(STEM_CR[i10], STEM_CG[i10], STEM_CB[i10], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(STEM_RX[i11], STEM_RY[i11], STEM_RZ[i11]) mesh.Position(TMP_VEC) mesh.Color(STEM_CR[i11], STEM_CG[i11], STEM_CB[i11], 255) mesh.AdvanceVertex()

            TMP_VEC:SetUnpacked(STEM_RX[i00], STEM_RY[i00], STEM_RZ[i00]) mesh.Position(TMP_VEC) mesh.Color(STEM_CR[i00], STEM_CG[i00], STEM_CB[i00], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(STEM_RX[i11], STEM_RY[i11], STEM_RZ[i11]) mesh.Position(TMP_VEC) mesh.Color(STEM_CR[i11], STEM_CG[i11], STEM_CB[i11], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(STEM_RX[i01], STEM_RY[i01], STEM_RZ[i01]) mesh.Position(TMP_VEC) mesh.Color(STEM_CR[i01], STEM_CG[i01], STEM_CB[i01], 255) mesh.AdvanceVertex()
        end
    end

    -- 4 crisp alternating thorns mounted on the straight stick & lower bend sections (rings 1, 2, 4, 6 — never near skull!)
    local thornRings = { 1, 2, 4, 6 }
    for ti = 1, 4 do
        local ri   = thornRings[ti]
        local cx, cy, cz = SP_X[ri], SP_Y[ri], SP_Z[ri]
        local side = (ti % 2 == 0) and 1 or -1
        local bx = cx + rightX * (side * 3.8)
        local by = cy + rightY * (side * 3.8)
        local tx = cx + rightX * (side * 10.6)
        local ty = cy + rightY * (side * 10.6)
        local tz = cz + 3.2

        TMP_VEC:SetUnpacked(bx + fwdX * 1.8, by + fwdY * 1.8, cz - 1.8) mesh.Position(TMP_VEC) mesh.Color(124, 166, 62, 255) mesh.AdvanceVertex()
        TMP_VEC:SetUnpacked(bx - fwdX * 1.8, by - fwdY * 1.8, cz - 1.8) mesh.Position(TMP_VEC) mesh.Color(102, 144, 52, 255) mesh.AdvanceVertex()
        TMP_VEC:SetUnpacked(tx, ty, tz)                                 mesh.Position(TMP_VEC) mesh.Color(148, 188, 76, 255) mesh.AdvanceVertex()

        TMP_VEC:SetUnpacked(bx, by, cz + 2.2)                           mesh.Position(TMP_VEC) mesh.Color(134, 176, 68, 255) mesh.AdvanceVertex()
        TMP_VEC:SetUnpacked(bx + fwdX * 1.8, by + fwdY * 1.8, cz - 1.8) mesh.Position(TMP_VEC) mesh.Color(112, 154, 56, 255) mesh.AdvanceVertex()
        TMP_VEC:SetUnpacked(tx, ty, tz)                                 mesh.Position(TMP_VEC) mesh.Color(148, 188, 76, 255) mesh.AdvanceVertex()

        TMP_VEC:SetUnpacked(bx - fwdX * 1.8, by - fwdY * 1.8, cz - 1.8) mesh.Position(TMP_VEC) mesh.Color(96, 136, 48, 255) mesh.AdvanceVertex()
        TMP_VEC:SetUnpacked(bx, by, cz + 2.2)                           mesh.Position(TMP_VEC) mesh.Color(124, 166, 62, 255) mesh.AdvanceVertex()
        TMP_VEC:SetUnpacked(tx, ty, tz)                                 mesh.Position(TMP_VEC) mesh.Color(148, 188, 76, 255) mesh.AdvanceVertex()
    end
    mesh.End()
end

-- Zero-allocation DrawPart helper (only used for 3-5 small spheres: bulb, 2 eyes, optional uvula!)
local function DrawPartFast(mdl, px, py, pz, ap, ay, ar, sx, sy, sz, r, g, b)
    TMP_VEC:SetUnpacked(px, py, pz)
    TMP_ANG:SetUnpacked(ap, ay, ar)
    TMP_SCL:SetUnpacked(sx, sy, sz)
    TMP_MAT:Identity()
    TMP_MAT:Scale(TMP_SCL)
    mdl:SetPos(TMP_VEC)
    mdl:SetAngles(TMP_ANG)
    mdl:EnableMatrix("RenderMultiply", TMP_MAT)
    render.SetColorModulation(r, g, b)
    mdl:DrawModel()
end

function ENT:Initialize()
    self:SetRenderBounds(Vector(-280, -280, -20), Vector(280, 280, 240))
    self.SphereSmall       = nil
    self.TrappedAvatarMdl  = nil
    self.TrappedAvatarPath = nil
    self.TrappedAvatarSeq  = -1
    self.ActiveBumps       = {}
    self.SeenBumpSeq       = 0
    self.LastHeadPos       = self:GetPos() + Vector(0, 0, 82)
    self.LastAimYaw        = 0
    self.SalivaSpray       = {}
    self.WasSpitting       = false
    self.CachedAmbLum      = 0.92
    self.NextLightCheck    = 0
end

function ENT:OnRemove()
    if IsValid(self.SphereSmall) then self.SphereSmall:Remove() end
    if IsValid(self.TrappedAvatarMdl) then self.TrappedAvatarMdl:Remove() end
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
        cm:SetModelScale(0.46, 0)
        cm:SetSkin(victim:GetSkin() or 0)
        for bg = 0, (victim:GetNumBodyGroups() or 0) - 1 do
            cm:SetBodygroup(bg, victim:GetBodygroup(bg))
        end
        if victim:IsPlayer() and victim.GetPlayerColor then
            local pcol = victim:GetPlayerColor()
            cm.GetPlayerColor = function() return pcol end
        end
        local seq = -1
        for _, name in ipairs({ "swimming_all", "jump_slam", "zombie_climb_loop", "run_all_panicked", "idle_all_01", "idle_subtle", "idle" }) do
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

function ENT:EnsureModels()
    -- All plant geometry is GPU-cached IMesh; keep method for live-icon studio compatibility
end

function ENT:Draw(flags)
    -- Skip real-time shadow depth map passes so we never draw twice per frame!
    if flags and bit.band(flags, STUDIO_SHADOWDEPTHTEXTURE) ~= 0 then return end

    EnsureStaticMeshes()

    local now      = CurTime()
    local basePos  = self:GetPos()
    local bx, by, bz = basePos.x, basePos.y, basePos.z
    local st       = self:GetTrapState()
    local elapsed  = now - (self:GetStateStart() or now)
    local yaw      = self:GetAimYaw()
    local yawRad   = math.rad(yaw)
    local fwdX     = math_cos(yawRad)
    local fwdY     = math_sin(yawRad)
    local rightX   = -fwdY
    local rightY   =  fwdX
    local jawOpen  = math_Clamp(self:GetJawOpen() or 0.32, 0, 1)
    local chomping = (st == VSTATE_CHOMPING)

    -- Track incoming struggle impulses: EVERY struggle pops TWO bumps — a HAND punch + an opposing LEG kick!
    local seq = self:GetBumpSeq() or 0
    if seq ~= self.SeenBumpSeq then
        self.SeenBumpSeq = seq
        local handZone = math_Clamp(self:GetLastBumpZone() or 1, 1, 6)
        local handCfg  = BUMP_DIRS[handZone] or BUMP_DIRS[1]
        local legZone  = OPPOSITE_KICK_ZONE[handZone] or 4
        local legCfg   = BUMP_DIRS[legZone] or BUMP_DIRS[4]

        -- 1. Hand / fist punch tent
        self.ActiveBumps[#self.ActiveBumps + 1] = {
            dir    = (handCfg.dir + Vector(math.Rand(-0.09, 0.09), math.Rand(-0.09, 0.09), math.Rand(-0.07, 0.07))):GetNormalized(),
            push   = handCfg.push,
            radius = handCfg.radius,
            born   = now,
            life   = 0.50,
        }
        -- 2. Opposing leg / boot kick tent (tiny 0.045s natural kick stagger!)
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

    -- 1. CROUCHED-OVER LONG BENT-STICK NECK (STICK -> CURVE -> STICK -> BEND DOWNWARD INTO HEAD!)
    -- Keeps the same long ~185u articulated vine stalk, naturally arched UP and CROUCHED OVER FORWARD at player height!
    local sway = math_sin(now * 1.9 + self:EntIndex()) * 6.5
    local hpx  = bx + fwdX * 56 + rightX * sway
    local hpy  = by + fwdY * 56 + rightY * sway
    local hpz  = bz + 82 + math_cos(now * 2.2) * 3.5
    -- Bend #1 (lower-back stick knee) & Bend #2 (high arched shoulder elbow bending DOWNWARD into crouched head!)
    local b1x  = bx - fwdX * 42 + rightX * (sway * 0.25)
    local b1y  = by - fwdY * 42 + rightY * (sway * 0.25)
    local b1z  = bz + 68
    local b2x  = bx + fwdX * 14 + rightX * (sway * 0.70)
    local b2y  = by + fwdY * 14 + rightY * (sway * 0.70)
    local b2z  = bz + 116
    local headLeanPitch = 14.0 -- Crouched-over predatory downward gaze in primary resting posture!

    if st == VSTATE_COIL then
        local t = math_Clamp(elapsed / 0.34, 0, 1)
        hpx = bx + fwdX * Lerp(t, 56, 4)
        hpy = by + fwdY * Lerp(t, 56, 4)
        hpz = bz + Lerp(t, 82, 92)
        b1x = bx - fwdX * Lerp(t, 42, 64)
        b1y = by - fwdY * Lerp(t, 42, 64)
        b1z = bz + Lerp(t, 68, 60)
        b2x = bx + fwdX * Lerp(t, 14, -26)
        b2y = by + fwdY * Lerp(t, 14, -26)
        b2z = bz + Lerp(t, 116, 114)
        headLeanPitch = Lerp(t, 14.0, -4.0)
    elseif st == VSTATE_LUNGE then
        local t = math_Clamp(elapsed / 0.22, 0, 1)
        local strike = self:GetStrikePos()
        local sx0, sy0, sz0 = bx + fwdX * 4, by + fwdY * 4, bz + 92
        local sx1, sy1, sz1 = strike.x - fwdX * 12, strike.y - fwdY * 12, strike.z
        -- Enforce true physical vine length limit (~192u from root) so the head NEVER stretches beyond its neck!
        local dx, dy, dz = sx1 - bx, sy1 - by, sz1 - (bz + 5)
        local dLen = math_sqrt(dx * dx + dy * dy + dz * dz)
        if dLen > 192 then
            local sc = 192 / dLen
            sx1, sy1, sz1 = bx + dx * sc, by + dy * sc, (bz + 5) + dz * sc
        end
        hpx = sx0 + (sx1 - sx0) * t
        hpy = sy0 + (sy1 - sy0) * t
        hpz = sz0 + (sz1 - sz0) * t
        -- Articulated bends uncoil taut from crouched spring to full straight-stick extension!
        local slack = 1.0 - t
        b1x = Lerp(0.34, bx, hpx) - fwdX * (34 * slack)
        b1y = Lerp(0.34, by, hpy) - fwdY * (34 * slack)
        b1z = Lerp(0.34, bz + 5, hpz) + 26 * slack + 8
        b2x = Lerp(0.68, bx, hpx) - fwdX * (16 * slack)
        b2y = Lerp(0.68, by, hpy) - fwdY * (16 * slack)
        b2z = Lerp(0.68, bz + 5, hpz) + 34 * slack + 10
        headLeanPitch = Lerp(t, -2.0, 12.0)
    elseif chomping then
        -- Crouched bent-stick neck crunches tightly BACK & head leans STEEPLY DOWNWARD while chewing!
        local crunchT = math_Clamp(elapsed / 0.28, 0, 1)
        crunchT = crunchT * (2.0 - crunchT) -- smooth ease-out
        local chompWob = math_sin(now * 9.0) * 2.4
        local shkX, shkY, shkZ = 0, 0, 0
        if now < (self:GetFlinchEnd() or 0) then
            shkX, shkY, shkZ = math.Rand(-4.0, 4.0), math.Rand(-4.0, 4.0), math.Rand(-3.0, 3.0)
        end
        local pullX = Lerp(crunchT, 44.0, 6.0)
        local pullZ = Lerp(crunchT, 84.0, 80.0)
        hpx = bx + fwdX * pullX + rightX * chompWob + shkX
        hpy = by + fwdY * pullX + rightY * chompWob + shkY
        hpz = bz + pullZ + math_sin(now * 7.5) * 2.2 + shkZ
        b1x = bx - fwdX * Lerp(crunchT, 42.0, 66.0) + rightX * (chompWob * 0.3)
        b1y = by - fwdY * Lerp(crunchT, 42.0, 66.0) + rightY * (chompWob * 0.3)
        b1z = bz + 56
        b2x = bx - fwdX * Lerp(crunchT, -8.0, 26.0) + rightX * (chompWob * 0.55)
        b2y = by - fwdY * Lerp(crunchT, -8.0, 26.0) + rightY * (chompWob * 0.55)
        b2z = bz + 108
        -- Steep downward eating lean (+34 deg): hides most of the mouth while letting camera slightly peek inside!
        headLeanPitch = Lerp(crunchT, 14.0, 34.0)
    elseif st == VSTATE_SPITOUT then
        local spT = math_Clamp(elapsed / 0.55, 0, 1)
        hpx = bx + fwdX * Lerp(spT, 72, 56)
        hpy = by + fwdY * Lerp(spT, 72, 56)
        hpz = bz + Lerp(spT, 76, 82)
        b1x, b1y, b1z = bx - fwdX * Lerp(spT, 48, 42), by - fwdY * Lerp(spT, 48, 42), bz + 64
        b2x, b2y, b2z = bx + fwdX * Lerp(spT, 24, 14), by + fwdY * Lerp(spT, 24, 14), bz + 112
        headLeanPitch = Lerp(spT, 18.0, 14.0)
    elseif st == VSTATE_DIZZY then
        hpx = bx + fwdX * 52
        hpy = by + fwdY * 52
        hpz = bz + 76
        b1x, b1y, b1z = bx - fwdX * 42, by - fwdY * 42, bz + 64
        b2x, b2y, b2z = bx + fwdX * 12, by + fwdY * 12, bz + 110
        headLeanPitch = 18.0
    elseif st == VSTATE_DEAD then
        local t2 = math_Clamp(elapsed / 0.85, 0, 1)
        t2 = t2 * t2
        local sx0, sy0, sz0 = bx + fwdX * 56, by + fwdY * 56, bz + 82
        local sx1, sy1, sz1 = bx + fwdX * 92, by + fwdY * 92, bz + 14
        hpx = sx0 + (sx1 - sx0) * t2
        hpy = sy0 + (sy1 - sy0) * t2
        hpz = sz0 + (sz1 - sz0) * t2
        b1x, b1y, b1z = Lerp(t2, bx - fwdX * 42, bx + fwdX * 12), Lerp(t2, by - fwdY * 42, by + fwdY * 12), Lerp(t2, bz + 68, bz + 26)
        b2x, b2y, b2z = Lerp(t2, bx + fwdX * 14, bx + fwdX * 52), Lerp(t2, by + fwdY * 14, by + fwdY * 52), Lerp(t2, bz + 116, bz + 22)
        headLeanPitch = Lerp(t2, 14.0, 42.0)
    end

    self.LastHeadPos:SetUnpacked(hpx, hpy, hpz)
    self.LastAimYaw = yaw

    -- Throttle world ambient light sampling to ~5.5 Hz (zero visual difference, saves a lightmap trace every frame!)
    if now >= (self.NextLightCheck or 0) then
        self.NextLightCheck = now + 0.18
        local lightCol = render.GetLightColor(self.LastHeadPos)
        self.CachedAmbLum = math_Clamp(math_max(lightCol.x, lightCol.y, lightCol.z) * 1.35 + 0.36, 0.42, 1.12)
    end
    local ambLum = self.CachedAmbLum

    -- Apply ambient world lighting to the GPU leather shader once for all meshes!
    TMP_COL_VEC:SetUnpacked(ambLum, ambLum, ambLum)
    LeatherMeshMat:SetVector("$color", TMP_COL_VEC)
    render.SetMaterial(LeatherMeshMat)

    -- Head orientation frame (includes eating steep downward lean!)
    local headAng = Angle(headLeanPitch, yaw, 0)
    local hFwd, hRight, hUp = headAng:Forward(), headAng:Right(), headAng:Up()

    -- 2. STATIC GPU-CACHED 7-LEAF GROUND ROSETTE + STEM BULB + WAY LONGER ARTICULATED BENT-STICK VINE NECK!
    TMP_ANG:SetUnpacked(0, yaw, 0)
    DrawStaticIMesh(MESH_BASE_ROSETTE, basePos, TMP_ANG, 1.0)
    DrawStaticIMesh(MESH_STEM_BULB, basePos, TMP_ANG, 1.0)
    local stemTopX = hpx - hFwd.x * (BASE_RX * 1.02) - hUp.x * 5.0
    local stemTopY = hpy - hFwd.y * (BASE_RX * 1.02) - hUp.y * 5.0
    local stemTopZ = hpz - hFwd.z * (BASE_RX * 1.02) - hUp.z * 5.0
    DrawArticulatedVineStem(bx, by, bz + 5, b1x, b1y, b1z, b2x, b2y, b2z, stemTopX, stemTopY, stemTopZ, rightX, rightY)

    -- 3. VENUS FLYTRAP HEAD MESH + FOCUSED BLACK THROAT + CURVED SHARK TEETH + 4 BACK LEAVES!
    local headBulge  = chomping and (1.16 + math_sin(now * 9.5) * 0.025) or 1.0
    -- While chewing, jaws part just slightly (0.09..0.22) so you can glimpse the struggling player avatar inside!
    local chewOpen   = chomping and (0.09 + math_pow(math_max(0, math_sin(now * 5.5)), 2) * 0.13) or jawOpen
    local openAmt    = math_Clamp(chewOpen, 0, 1)
    local upperPitch = headLeanPitch - (4.4 + openAmt * 28.0)
    local lowerPitch = headLeanPitch + (4.4 + openAmt * 24.0)
    local jawGap     = 2.0 * headBulge

    -- 4 Flat Pointed Emerald-Green Leaves behind the head (1 GPU IMesh draw call, tilted with head!)
    DrawStaticIMesh(MESH_BACK_LEAVES, self.LastHeadPos, headAng, headBulge)

    local upperAng = Angle(upperPitch, yaw, 0)
    local lowerAng = Angle(lowerPitch, yaw, 0)
    local showInner = true
    local hasActivePunch = chomping and (#activeBumps > 0)

    -- Always draw rear mouth cavity bowl (strictly inside outer shell -> seals side/back corners with zero gaps!)
    DrawStaticIMesh(MESH_THROAT_BACK, self.LastHeadPos, headAng, headBulge)

    -- 3B. VISIBLE TRAPPED PLAYER / NPC AVATAR STRUGGLING INSIDE THE MOUTH (other players & NPCs; hide local player's own avatar!)
    if chomping then
        local victim = self:GetTrappedVictim()
        local avMdl  = (victim ~= LocalPlayer()) and self:EnsureTrappedAvatar(victim) or nil
        if IsValid(avMdl) then
            -- Lay avatar curled/sideways across the wide 74-unit interior mouth behind the front shark teeth!
            local thrash = math_sin(now * 16.0)
            local avAng  = Angle(headLeanPitch + 12 + thrash * 10, yaw + math_cos(now * 11.0) * 14, 82 + math_sin(now * 13.0) * 12)
            local avUp   = avAng:Up()
            -- Origin of humanoid model is at feet; offset by -avUp * 16 so chest/torso is centered inside the jaws!
            local avPosX = hpx + hFwd.x * 4.5 - hUp.x * 4.0 - avUp.x * 16.0 + hRight.x * (thrash * 2.5)
            local avPosY = hpy + hFwd.y * 4.5 - hUp.y * 4.0 - avUp.y * 16.0 + hRight.y * (thrash * 2.5)
            local avPosZ = hpz + hFwd.z * 4.5 - hUp.z * 4.0 - avUp.z * 16.0 + hRight.z * (thrash * 2.5)
            TMP_VEC2:SetUnpacked(avPosX, avPosY, avPosZ)
            avMdl:SetPos(TMP_VEC2)
            avMdl:SetAngles(avAng)
            if self.TrappedAvatarSeq and self.TrappedAvatarSeq >= 0 then
                avMdl:SetCycle((now * 2.1) % 1)
            end
            avMdl:SetupBones()
            render.MaterialOverride(nil)
            render.SetColorModulation(1, 1, 1)
            avMdl:DrawModel()
            -- Restore GPU leather shader for remaining plant shells/teeth/eyes!
            TMP_COL_VEC:SetUnpacked(ambLum, ambLum, ambLum)
            LeatherMeshMat:SetVector("$color", TMP_COL_VEC)
            render.SetMaterial(LeatherMeshMat)
        end
    elseif self.TrappedAvatarMdl then
        self:CleanupTrappedAvatar()
    end

    local upOffX, upOffY, upOffZ = hUp.x * jawGap, hUp.y * jawGap, hUp.z * jawGap
    if hasActivePunch then
        -- ONLY during active 0.52s punch-tent struggle: run zero-allocation scalar dynamic shell!
        local viewDir = EyePos() - self.LastHeadPos
        if viewDir:LengthSqr() > 1 then viewDir:Normalize() else viewDir:SetUnpacked(fwdX, fwdY, 0) end

        local rx = BASE_RX * headBulge
        local ry = BASE_RY * headBulge
        local rz = BASE_RZ * headBulge

        TMP_VEC2:SetUnpacked(hpx + upOffX, hpy + upOffY, hpz + upOffZ)
        DrawDeformedClamShellFast(TMP_VEC2, upperAng, true, rx, ry, rz, activeBumps, now, viewDir, OUTER_UPPER_RGB)
        if showInner then DrawStaticIMesh(MESH_UPPER_INNER, TMP_VEC2, upperAng, headBulge) end
        DrawStaticIMesh(MESH_UPPER_TEETH, TMP_VEC2, upperAng, headBulge)

        TMP_VEC2:SetUnpacked(hpx - upOffX, hpy - upOffY, hpz - upOffZ)
        DrawDeformedClamShellFast(TMP_VEC2, lowerAng, false, rx, ry, rz, activeBumps, now, viewDir, OUTER_LOWER_RGB)
        if showInner then DrawStaticIMesh(MESH_LOWER_INNER, TMP_VEC2, lowerAng, headBulge) end
        DrawStaticIMesh(MESH_LOWER_TEETH, TMP_VEC2, lowerAng, headBulge)
    else
        -- 99% of frames: 100% GPU-cached VRAM IMeshes (ZERO Lua vertex loops, ZERO GC!)
        TMP_VEC2:SetUnpacked(hpx + upOffX, hpy + upOffY, hpz + upOffZ)
        DrawStaticIMesh(MESH_UPPER_OUTER, TMP_VEC2, upperAng, headBulge)
        if showInner then DrawStaticIMesh(MESH_UPPER_INNER, TMP_VEC2, upperAng, headBulge) end
        DrawStaticIMesh(MESH_UPPER_TEETH, TMP_VEC2, upperAng, headBulge)

        TMP_VEC2:SetUnpacked(hpx - upOffX, hpy - upOffY, hpz - upOffZ)
        DrawStaticIMesh(MESH_LOWER_OUTER, TMP_VEC2, lowerAng, headBulge)
        if showInner then DrawStaticIMesh(MESH_LOWER_INNER, TMP_VEC2, lowerAng, headBulge) end
        DrawStaticIMesh(MESH_LOWER_TEETH, TMP_VEC2, lowerAng, headBulge)
    end

    -- 4. GPU-CACHED GREEN BACK-OF-THROAT UVULA + VIBRANT BRIGHT-ORANGE EXTERIOR EYES (ZERO lighting blackouts!)
    if not chomping and openAmt > 0.10 then
        local uvBack = -10.5 * headBulge
        local uvUp   = (6.5 + 4.5 * openAmt) * headBulge
        TMP_VEC2:SetUnpacked(
            hpx + hFwd.x * uvBack + hUp.x * uvUp,
            hpy + hFwd.y * uvBack + hUp.y * uvUp,
            hpz + hFwd.z * uvBack + hUp.z * uvUp
        )
        TMP_ANG:SetUnpacked(headLeanPitch, yaw, math_sin(now * 8.0) * 9.0)
        DrawStaticIMesh(MESH_UVULA, TMP_VEC2, TMP_ANG, headBulge)
    end

    -- 2 Bright-Orange Angled Oval Eye Domes seated cleanly on the EXTERIOR upper dome (always bright orange!)
    local uFwd, uRight, uUp = upperAng:Forward(), upperAng:Right(), upperAng:Up()
    local eyeSquint = (chomping and now < (self:GetFlinchEnd() or 0)) and 0.42 or ((st == VSTATE_DIZZY) and 0.52 or 1.0)
    local eyeF = BASE_RX * headBulge * 0.45
    local eyeU = BASE_RZ * headBulge * 0.865
    local eyeR = 10.4 * headBulge
    -- Boost eye ambient floor slightly so eyes always pop vibrant bright orange like Luigi's Mansion!
    local eyeLum = math_Clamp(ambLum * 1.15, 0.82, 1.12)
    TMP_COL_VEC:SetUnpacked(eyeLum, eyeLum, eyeLum)
    LeatherMeshMat:SetVector("$color", TMP_COL_VEC)
    for sideSign = -1, 1, 2 do
        TMP_VEC2:SetUnpacked(
            (hpx + upOffX) + uFwd.x * eyeF + uRight.x * (sideSign * eyeR) + uUp.x * eyeU,
            (hpy + upOffY) + uFwd.y * eyeF + uRight.y * (sideSign * eyeR) + uUp.y * eyeU,
            (hpz + upOffZ) + uFwd.z * eyeF + uRight.z * (sideSign * eyeR) + uUp.z * eyeU
        )
        TMP_ANG:SetUnpacked(upperPitch + 22, yaw, sideSign * 14)
        DrawStaticIMeshScale(MESH_EYE_DOME, TMP_VEC2, TMP_ANG, headBulge, headBulge * eyeSquint, headBulge)
    end
end

function ENT:DrawTranslucent()
    local st = self:GetTrapState()
    if st == VSTATE_DEAD then return end
    local spray = self.SalivaSpray
    -- Fast zero-cost early-out when not spitting and no active saliva droplets!
    if st ~= VSTATE_SPITOUT and #spray == 0 then
        self.WasSpitting = false
        return
    end

    local hp = self.LastHeadPos
    if not hp then return end
    local now = CurTime()

    -- Saliva sprays ONLY when spitting a victim out (NO idle drooling!)
    if st == VSTATE_SPITOUT then
        local yawRad = math.rad(self.LastAimYaw or 0)
        local fwdX, fwdY = math_cos(yawRad), math_sin(yawRad)
        local rightX, rightY = -fwdY, fwdX
        local burstCount = (not self.WasSpitting) and 32 or 3
        self.WasSpitting = true
        for _ = 1, burstCount do
            if #spray >= 48 then break end
            local fSpd = math.Rand(210, 560)
            local rSpd = math.Rand(-220, 220)
            local rOff = math.Rand(-22, 22)
            spray[#spray + 1] = {
                px   = hp.x + fwdX * 18 + rightX * rOff,
                py   = hp.y + fwdY * 18 + rightY * rOff,
                pz   = hp.z + math.Rand(-8, 8),
                vx   = fwdX * fSpd + rightX * rSpd,
                vy   = fwdY * fSpd + rightY * rSpd,
                vz   = math.Rand(30, 220),
                born = now,
                life = math.Rand(0.85, 1.55),
                size = math.Rand(6.5, 15.0),
                tint = math.random() < 0.35,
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
            local alpha = math_Clamp((1 - age / s.life) * 235, 0, 235)
            if s.tint then
                TMP_COLOR.r, TMP_COLOR.g, TMP_COLOR.b, TMP_COLOR.a = 185, 245, 145, alpha
            else
                TMP_COLOR.r, TMP_COLOR.g, TMP_COLOR.b, TMP_COLOR.a = 225, 248, 255, alpha
            end
            render.DrawSprite(TMP_VEC, s.size, s.size * 1.35, TMP_COLOR)
        end
    end
end

-- Hide first-person weapon & hands viewmodel while trapped inside the Venus Flytrap in 3rd-person!
hook.Add("PreDrawViewModel", "TBMG_VenusHideViewModel", function(vm, ply, wep)
    local lp = LocalPlayer()
    if IsValid(lp) and lp:GetNWBool("TBMG_VenusTrapped", false) then
        return true
    end
end)

hook.Add("PreDrawPlayerHands", "TBMG_VenusHideHands", function(hands, vm, ply, wep)
    local lp = LocalPlayer()
    if IsValid(lp) and lp:GetNWBool("TBMG_VenusTrapped", false) then
        return true
    end
end)

-- ============================================================================
-- LUIGI'S MANSION 2 LOCKED 3RD-PERSON CAMERA (Clean cinematic view — NO bottom punch counter HUD!)
-- ============================================================================

hook.Add("CalcView", "TBMG_VenusFlytrapLockedThirdPerson", function(ply, pos, angles, fov)
    if not IsValid(ply) or not ply:Alive() then return end
    if not ply:GetNWBool("TBMG_VenusTrapped", false) then return end
    local trap = ply:GetNWEntity("TBMG_VenusTrapEnt", NULL)
    if not IsValid(trap) then return end

    local headPos = trap.LastHeadPos or (trap:GetPos() + Vector(0, 0, 82))
    local yawRad  = math.rad(trap:GetAimYaw() or 0)
    local fwd     = Vector(math_cos(yawRad), math_sin(yawRad), 0)
    local right   = Vector(-math_sin(yawRad), math_cos(yawRad), 0)

    -- Positioned slightly low-3/4 in front so the steeply downward-leaning head hides most of the interior
    -- while letting the player slightly peek between the curved shark teeth at their avatar inside!
    local back = trap.CamDist or 116                -- a bigger trap asks to be seen from further off
    local desiredCam = headPos + fwd * back + right * 38 + Vector(0, 0, -4)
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
        drawviewer = trap.ShowsHeld ~= nil and trap:ShowsHeld() or false,
    }
end)
