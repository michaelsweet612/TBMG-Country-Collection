include("shared.lua")

-- ============================================================================
-- DEKU LIKE CLIENT RENDERER (Zelda: Twilight Princess — GPU-Cached IMesh!)
--   • Dense sprawling dark-ochre gnarled & thorny root carpet hugging the floor
--   • 10 dark-olive pointed calyx bracts cradling the base of the fluted urn
--   • Deeply 5-fluted plump wine-crimson urn with high-contrast silvery-mint &
--     crimson belly mottling + solid olive-brown inner neck collar (zero gaps!)
--   • 2 curled tan woody side tendrils with knobby tips
--   • 5 THICK SOLID 3D SCULPTED dark-crimson outer petals emerging seamlessly
--     from the 5 urn flutes — hugging the closed pod snugly when idle (Image 1)
--     and flaring wide outward like a chalice when open (Image 2)!
--   • Dual-state morphing 5-lobed golden-amber pumpkin crown:
--       - Closed: tall tightly-pinched 5-clove golden bud with tiny spiky black
--         star apex & deep dark-brown clefts + rusty vertical tiger streaks
--       - Open: massively inflated wide golden pumpkin crown (1.62x wider!)
--         with wide gaping pitch-black gullet & 8 prominent white fangs!
-- ============================================================================

local DekuMeshMat = CreateMaterial("tbmg_dekulike_mesh_v2", "UnlitGeneric", {
    ["$basetexture"] = "color/white",
    ["$vertexcolor"] = 1,
    ["$nocull"]      = 1,
    ["$color"]       = "[1 1 1]",
})

local SlimeMat = Material("effects/slime1")

local DSTATE_IDLE         = 0
local DSTATE_OPEN         = 1
local DSTATE_CHOMPING     = 2
local DSTATE_SPITOUT      = 3
local DSTATE_BOMB_SWALLOW = 4
local DSTATE_DEAD         = 5

local SUN_DIR         = Vector(0.42, 0.34, 0.84):GetNormalized()
local STATIC_VIEW_DIR = Vector(0.72, 0.24, 0.65):GetNormalized()
local STATIC_HALF_DIR = (SUN_DIR + STATIC_VIEW_DIR):GetNormalized()

local math_cos   = math.cos
local math_sin   = math.sin
local math_max   = math.max
local math_min   = math.min
local math_abs   = math.abs
local math_pow   = math.pow
local math_sqrt  = math.sqrt
local math_Clamp = math.Clamp
local math_pi    = math.pi

local TMP_MAT     = Matrix()
local TMP_VEC     = Vector()
local TMP_VEC2    = Vector()
local TMP_SCL     = Vector()
local TMP_ANG     = Angle()
local TMP_COL_VEC = Vector(1, 1, 1)
local TMP_COLOR   = Color(245, 220, 145, 230)

-- Matte-fleshy Twilight Princess shading
local function ShadeDeku(nx, ny, nz, baseR, baseG, baseB, specStrength)
    local sx, sy, sz = SUN_DIR.x, SUN_DIR.y, SUN_DIR.z
    local vx, vy, vz = STATIC_VIEW_DIR.x, STATIC_VIEW_DIR.y, STATIC_VIEW_DIR.z
    local hx, hy, hz = STATIC_HALF_DIR.x, STATIC_HALF_DIR.y, STATIC_HALF_DIR.z

    local ndotl = nx * sx + ny * sy + nz * sz
    local halfLambert = ndotl * 0.45 + 0.55
    local ndotv = math_abs(nx * vx + ny * vy + nz * vz)
    local rimBase = 1.0 - ndotv
    local rim = (rimBase * rimBase) * 0.15
    local ndoth = math_max(0, nx * hx + ny * hy + nz * hz)
    local h2 = ndoth * ndoth
    local h4 = h2 * h2
    local spec = (h4 * h4 * h2) * (specStrength or 0.14)

    local shade = halfLambert + rim
    local r = baseR * shade + spec * 0.80
    local g = baseG * shade + spec * 0.68
    local b = baseB * shade + spec * 0.38
    if r > 1 then r = 1 elseif r < 0 then r = 0 end
    if g > 1 then g = 1 elseif g < 0 then g = 0 end
    if b > 1 then b = 1 elseif b < 0 then b = 0 end
    return r * 255, g * 255, b * 255
end

-- ============================================================================
-- SHARED GPU-CACHED STATIC IMESHES (Built ONCE in VRAM!)
-- ============================================================================
local DEKU_MESHES_BUILT   = false
local MESH_ROOTS          = nil
local MESH_BASE_BRACTS    = nil
local MESH_BODY_URN       = nil
local MESH_SIDE_TENDRIL   = nil
local MESH_OUTER_PETAL    = nil
local MESH_CROWN_CLOSED   = nil
local MESH_CROWN_OPEN     = nil
local MESH_TEETH_CLOSED   = nil
local MESH_TEETH_OPEN     = nil

-- Stored vertex arrays for smooth zero-allocation crown morph during opening/chewing
local CROWN_U, CROWN_V = 40, 16
local CROWN_STRIDE     = CROWN_U + 1
local CROWN_DATA_CLOSED = nil
local CROWN_DATA_OPEN   = nil
local MORPH_PX, MORPH_PY, MORPH_PZ = {}, {}, {}
local MORPH_CR, MORPH_CG, MORPH_CB = {}, {}, {}

-- Helper: emit a tapered 3D woody root/branch ridge (4 tris per segment)
local function EmitRootSegment(x0, y0, z0, x1, y1, z1, w0, w1, h0, h1, r0, g0, b0, r1, g1, b1)
    local dx, dy = x1 - x0, y1 - y0
    local len = math_sqrt(dx * dx + dy * dy)
    if len < 0.001 then return end
    local px, py = -dy / len, dx / len

    local lx0, ly0 = x0 + px * w0, y0 + py * w0
    local rx0, ry0 = x0 - px * w0, y0 - py * w0
    local lx1, ly1 = x1 + px * w1, y1 + py * w1
    local rx1, ry1 = x1 - px * w1, y1 - py * w1

    local cr0, cg0, cb0 = math_min(255, r0 * 1.32), math_min(255, g0 * 1.30), math_min(255, b0 * 1.24)
    local cr1, cg1, cb1 = math_min(255, r1 * 1.32), math_min(255, g1 * 1.30), math_min(255, b1 * 1.24)
    local dr0, dg0, db0 = r0 * 0.55, g0 * 0.55, b0 * 0.55
    local dr1, dg1, db1 = r1 * 0.55, g1 * 0.55, b1 * 0.55

    TMP_VEC:SetUnpacked(lx0, ly0, z0)      mesh.Position(TMP_VEC) mesh.Color(dr0, dg0, db0, 255) mesh.AdvanceVertex()
    TMP_VEC:SetUnpacked(lx1, ly1, z1)      mesh.Position(TMP_VEC) mesh.Color(dr1, dg1, db1, 255) mesh.AdvanceVertex()
    TMP_VEC:SetUnpacked(x1,  y1,  z1 + h1) mesh.Position(TMP_VEC) mesh.Color(cr1, cg1, cb1, 255) mesh.AdvanceVertex()

    TMP_VEC:SetUnpacked(lx0, ly0, z0)      mesh.Position(TMP_VEC) mesh.Color(dr0, dg0, db0, 255) mesh.AdvanceVertex()
    TMP_VEC:SetUnpacked(x1,  y1,  z1 + h1) mesh.Position(TMP_VEC) mesh.Color(cr1, cg1, cb1, 255) mesh.AdvanceVertex()
    TMP_VEC:SetUnpacked(x0,  y0,  z0 + h0) mesh.Position(TMP_VEC) mesh.Color(cr0, cg0, cb0, 255) mesh.AdvanceVertex()

    TMP_VEC:SetUnpacked(x0,  y0,  z0 + h0) mesh.Position(TMP_VEC) mesh.Color(cr0, cg0, cb0, 255) mesh.AdvanceVertex()
    TMP_VEC:SetUnpacked(x1,  y1,  z1 + h1) mesh.Position(TMP_VEC) mesh.Color(cr1, cg1, cb1, 255) mesh.AdvanceVertex()
    TMP_VEC:SetUnpacked(rx1, ry1, z1)      mesh.Position(TMP_VEC) mesh.Color(dr1, dg1, db1, 255) mesh.AdvanceVertex()

    TMP_VEC:SetUnpacked(x0,  y0,  z0 + h0) mesh.Position(TMP_VEC) mesh.Color(cr0, cg0, cb0, 255) mesh.AdvanceVertex()
    TMP_VEC:SetUnpacked(rx1, ry1, z1)      mesh.Position(TMP_VEC) mesh.Color(dr1, dg1, db1, 255) mesh.AdvanceVertex()
    TMP_VEC:SetUnpacked(rx0, ry0, z0)      mesh.Position(TMP_VEC) mesh.Color(dr0, dg0, db0, 255) mesh.AdvanceVertex()
end

-- Dense gnarled Twilight Princess thorny root web sprawling flat across the ground
local function BuildDekuRootsMesh()
    local rootCount = 9
    local segs = {}

    local function AddSeg(x0, y0, z0, x1, y1, z1, w0, w1, h0, h1, bright0, bright1)
        segs[#segs + 1] = { x0, y0, z0, x1, y1, z1, w0, w1, h0, h1, bright0, bright1 }
    end

    for i = 0, rootCount - 1 do
        local baseAng = (i / rootCount) * math_pi * 2 + ((i % 2 == 0) and 0.12 or -0.09)
        local lenTot  = 78 + (i % 3) * 14
        local px, py, pz = math_cos(baseAng) * 15, math_sin(baseAng) * 15, 1.8
        local curAng = baseAng

        for step = 1, 4 do
            local f0 = (step - 1) / 4
            local f1 = step / 4
            local bend = math_sin(i * 2.7 + step * 2.1) * 0.26
            curAng = curAng + bend
            local stepLen = lenTot / 4
            local nx = px + math_cos(curAng) * stepLen
            local ny = py + math_sin(curAng) * stepLen
            local nz = Lerp(f1, 1.8, 0.35)
            local w0 = Lerp(f0, 3.8, 0.6)
            local w1 = Lerp(f1, 3.8, 0.6)
            local h0 = Lerp(f0, 3.0, 0.5)
            local h1 = Lerp(f1, 3.0, 0.5)
            AddSeg(px, py, pz, nx, ny, nz, w0, w1, h0, h1, Lerp(f0, 0.96, 0.58), Lerp(f1, 0.96, 0.58))

            if step <= 3 then
                for side = -1, 1, 2 do
                    local bAng = curAng + side * (0.58 + step * 0.12)
                    local bLen = (28 - step * 5.2) * (0.85 + ((i + step) % 2) * 0.28)
                    local mx = px + (nx - px) * 0.52
                    local my = py + (ny - py) * 0.52
                    local bx1 = mx + math_cos(bAng) * (bLen * 0.54)
                    local by1 = my + math_sin(bAng) * (bLen * 0.54)
                    local bx2 = bx1 + math_cos(bAng + side * 0.24) * (bLen * 0.54)
                    local by2 = by1 + math_sin(bAng + side * 0.24) * (bLen * 0.54)
                    AddSeg(mx, my, nz + 0.25, bx1, by1, 0.75, w0 * 0.58, w0 * 0.30, h0 * 0.50, h0 * 0.28, 0.88, 0.68)
                    AddSeg(bx1, by1, 0.75, bx2, by2, 0.25, w0 * 0.30, 0.38, h0 * 0.28, 0.30, 0.68, 0.48)

                    local tAng = bAng - side * 0.62
                    local tx = bx1 + math_cos(tAng) * 11.0
                    local ty = by1 + math_sin(tAng) * 11.0
                    AddSeg(bx1, by1, 0.65, tx, ty, 0.25, w0 * 0.26, 0.32, h0 * 0.22, 0.22, 0.74, 0.45)
                end
            end

            px, py, pz = nx, ny, nz
        end
    end

    local im = Mesh(DekuMeshMat)
    mesh.Begin(im, MATERIAL_TRIANGLES, #segs * 4)
    for _, sg in ipairs(segs) do
        local b0, b1 = sg[11], sg[12]
        local r0, g0, bl0 = 112 * b0, 84 * b0, 26 * b0
        local r1, g1, bl1 = 112 * b1, 84 * b1, 26 * b1
        EmitRootSegment(sg[1], sg[2], sg[3], sg[4], sg[5], sg[6], sg[7], sg[8], sg[9], sg[10], r0, g0, bl0, r1, g1, bl1)
    end
    mesh.End()
    return im
end

-- 10 pointed dark olive-ochre calyx bracts tightly cradling the bottom of the urn
local function BuildDekuBaseBractsMesh()
    local count = 10
    local im = Mesh(DekuMeshMat)
    mesh.Begin(im, MATERIAL_TRIANGLES, count * 4)
    for i = 0, count - 1 do
        local ang = (i / count) * math_pi * 2 + 0.18
        local c, s = math_cos(ang), math_sin(ang)
        local rx, ry = -s, c
        local len = (i % 2 == 0) and 23 or 19
        local wid = 9.5

        local root = Vector(c * 16.5, s * 16.5, 1.5)
        local mid  = Vector(c * (16.5 + len * 0.58), s * (16.5 + len * 0.58), 9.0)
        local tip  = Vector(c * (16.5 + len), s * (16.5 + len), 15.0)
        local lPt  = Vector(c * (16.5 + len * 0.44) - rx * wid, s * (16.5 + len * 0.44) - ry * wid, 6.5)
        local rPt  = Vector(c * (16.5 + len * 0.44) + rx * wid, s * (16.5 + len * 0.44) + ry * wid, 6.5)

        local rE, gE, bE = ShadeDeku(c * 0.4, s * 0.4, 0.9, 0.26, 0.24, 0.12, 0.06)
        local rV, gV, bV = ShadeDeku(c * 0.4, s * 0.4, 0.9, 0.48, 0.43, 0.22, 0.10)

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

-- Deeply 5-fluted bulbous burgundy urn with crisp silvery-mint & crimson mottling + sealed olive-brown inner collar!
local function BuildDekuBodyUrnMesh()
    local uSteps, vSteps = 30, 15
    local stride = uSteps + 1
    local px, py, pz, cr, cg, cb = {}, {}, {}, {}, {}, {}

    for iv = 0, vSteps do
        local vf = iv / vSteps
        local z  = 1.8 + vf * 40.2 -- z from 1.8 -> 42.0
        -- Plump vase silhouette: tight root -> fat rounded belly (z~18) -> cinched neck (z~36) -> subtle flare into petals (z=42)
        local baseRad = 16.5 + math_sin(vf * math_pi * 0.88) * 11.8 - math_sin(vf * math_pi * 1.68) * 4.4
        if vf > 0.80 then
            baseRad = baseRad + ((vf - 0.80) / 0.20) * 2.2
        end
        local row = iv * stride
        for iu = 0, uSteps do
            local theta = (iu / uSteps) * math_pi * 2
            -- 5 crisp vertical flutes aligned at 0, 72, 144, 216, 288 deg (EXACTLY matching the 5 outer petals!)
            local flute = math_cos(theta * 5.0)
            local rad   = baseRad * (1.0 + 0.115 * flute)
            local cx, cy = math_cos(theta), math_sin(theta)
            local idx = row + iu
            px[idx], py[idx], pz[idx] = cx * rad, cy * rad, z

            local nx, ny, nz = cx, cy, (vf - 0.45) * 0.35
            local invN = 1.0 / math_sqrt(nx * nx + ny * ny + nz * nz)
            nx, ny, nz = nx * invN, ny * invN, nz * invN

            -- High-contrast Twilight Princess Deku Like belly pattern (see Images 1 & 2!):
            -- Deep velvety wine-black grooves between ribs; bright pale silvery-mint halo + vivid rosy-red blotch on each belly rib!
            local crease    = math_Clamp((flute + 1.0) * 0.5, 0, 1)
            local bellyBand = math_sin(math_Clamp((vf - 0.06) / 0.68, 0, 1) * math_pi)
            local speckle   = 0.5 + 0.5 * math_sin(theta * 20.0 + vf * 13.0) * math_cos(theta * 10.0 - vf * 9.5)
            local mintMask  = math_Clamp((crease * bellyBand * (0.58 + speckle * 0.65) - 0.26) * 2.6, 0, 1)
            local redHeart  = math_Clamp((crease * bellyBand * (0.80 - math_abs(vf - 0.34) * 2.4) - 0.20) * 2.3, 0, 1)

            local br = Lerp(crease, 0.10, 0.38)
            local bg = Lerp(crease, 0.02, 0.07)
            local bb = Lerp(crease, 0.03, 0.08)

            -- Bright pale silvery-mint/ice-green mottled ring around each lobe center
            br = Lerp(mintMask * 0.78, br, 0.72)
            bg = Lerp(mintMask * 0.78, bg, 0.84)
            bb = Lerp(mintMask * 0.78, bb, 0.80)

            -- Rich crimson-rose core right inside the pale mint mottle
            br = Lerp(redHeart * 0.68, br, 0.68)
            bg = Lerp(redHeart * 0.68, bg, 0.16)
            bb = Lerp(redHeart * 0.68, bb, 0.20)

            local r, g, b = ShadeDeku(nx, ny, nz, br, bg, bb, 0.18)
            cr[idx], cg[idx], cb[idx] = r, g, b
        end
    end

    -- Outer urn (uSteps*vSteps*2) + solid earthy-brown neck collar (uSteps*2) + dark base seal cap (uSteps)
    local im = Mesh(DekuMeshMat)
    mesh.Begin(im, MATERIAL_TRIANGLES, uSteps * vSteps * 2 + uSteps * 3)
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

    -- Solid earthy olive-brown neck collar sitting between the crimson petals & golden crown (ZERO hollow gap!)
    local topRow = vSteps * stride
    for iu = 0, uSteps - 1 do
        local a0 = (iu / uSteps) * math_pi * 2
        local a1 = ((iu + 1) / uSteps) * math_pi * 2
        local i0, i1 = topRow + iu, topRow + iu + 1
        local pIn0 = Vector(math_cos(a0) * 14.0, math_sin(a0) * 14.0, 48.0)
        local pIn1 = Vector(math_cos(a1) * 14.0, math_sin(a1) * 14.0, 48.0)
        local rC, gC, bC = ShadeDeku(math_cos(a0) * 0.4, math_sin(a0) * 0.4, 0.9, 0.34, 0.25, 0.12, 0.08)

        TMP_VEC:SetUnpacked(px[i0], py[i0], pz[i0]) mesh.Position(TMP_VEC) mesh.Color(rC * 0.72, gC * 0.72, bC * 0.72, 255) mesh.AdvanceVertex()
        TMP_VEC:SetUnpacked(px[i1], py[i1], pz[i1]) mesh.Position(TMP_VEC) mesh.Color(rC * 0.72, gC * 0.72, bC * 0.72, 255) mesh.AdvanceVertex()
        mesh.Position(pIn1)                         mesh.Color(rC, gC, bC, 255) mesh.AdvanceVertex()

        TMP_VEC:SetUnpacked(px[i0], py[i0], pz[i0]) mesh.Position(TMP_VEC) mesh.Color(rC * 0.72, gC * 0.72, bC * 0.72, 255) mesh.AdvanceVertex()
        mesh.Position(pIn1)                         mesh.Color(rC, gC, bC, 255) mesh.AdvanceVertex()
        mesh.Position(pIn0)                         mesh.Color(rC, gC, bC, 255) mesh.AdvanceVertex()

        -- Inner top seal disc under crown
        mesh.Position(pIn0)               mesh.Color(20, 14, 8, 255) mesh.AdvanceVertex()
        mesh.Position(pIn1)               mesh.Color(20, 14, 8, 255) mesh.AdvanceVertex()
        TMP_VEC:SetUnpacked(0, 0, 44.0)   mesh.Position(TMP_VEC)     mesh.Color(6, 4, 3, 255) mesh.AdvanceVertex()
    end

    mesh.End()
    return im
end

-- 2 curled tan-olive woody vine tendrils sprouting from left & right sides with knobby curled bud tips
local function BuildDekuSideTendrilsMesh()
    local segs = 10
    local sides = 6
    local im = Mesh(DekuMeshMat)
    mesh.Begin(im, MATERIAL_TRIANGLES, 2 * segs * sides * 2)

    for sideSign = -1, 1, 2 do
        local ringX, ringY, ringZ = {}, {}, {}
        local ringR, ringG, ringB = {}, {}, {}
        local stride = sides + 1
        for i = 0, segs do
            local t = i / segs
            local outY = sideSign * (19.0 + math_sin(t * math_pi * 0.78) * 19.0 + t * 4.5)
            local outZ = 16.0 + math_sin(t * math_pi * 0.92) * 17.5 - math_max(0, t - 0.68) * 23.0
            local outX = math_sin(t * math_pi * 1.4) * 4.5
            local rad  = (t > 0.78) and (2.0 + math_sin(((t - 0.78) / 0.22) * math_pi) * 2.6) or Lerp(t, 2.8, 1.7)

            local row = i * stride
            for s = 0, sides do
                local a = (s / sides) * math_pi * 2
                local ca, sa = math_cos(a), math_sin(a)
                local idx = row + s
                ringX[idx] = outX + ca * rad
                ringY[idx] = outY + sa * rad * 0.65
                ringZ[idx] = outZ + sa * rad
                local r, g, b = ShadeDeku(ca, sideSign * 0.3, sa, 0.56, 0.48, 0.24, 0.10)
                ringR[idx], ringG[idx], ringB[idx] = r, g, b
            end
        end
        for i = 0, segs - 1 do
            local r0, r1 = i * stride, (i + 1) * stride
            for s = 0, sides - 1 do
                local i00, i10, i01, i11 = r0 + s, r0 + s + 1, r1 + s, r1 + s + 1
                TMP_VEC:SetUnpacked(ringX[i00], ringY[i00], ringZ[i00]) mesh.Position(TMP_VEC) mesh.Color(ringR[i00], ringG[i00], ringB[i00], 255) mesh.AdvanceVertex()
                TMP_VEC:SetUnpacked(ringX[i10], ringY[i10], ringZ[i10]) mesh.Position(TMP_VEC) mesh.Color(ringR[i10], ringG[i10], ringB[i10], 255) mesh.AdvanceVertex()
                TMP_VEC:SetUnpacked(ringX[i11], ringY[i11], ringZ[i11]) mesh.Position(TMP_VEC) mesh.Color(ringR[i11], ringG[i11], ringB[i11], 255) mesh.AdvanceVertex()

                TMP_VEC:SetUnpacked(ringX[i00], ringY[i00], ringZ[i00]) mesh.Position(TMP_VEC) mesh.Color(ringR[i00], ringG[i00], ringB[i00], 255) mesh.AdvanceVertex()
                TMP_VEC:SetUnpacked(ringX[i11], ringY[i11], ringZ[i11]) mesh.Position(TMP_VEC) mesh.Color(ringR[i11], ringG[i11], ringB[i11], 255) mesh.AdvanceVertex()
                TMP_VEC:SetUnpacked(ringX[i01], ringY[i01], ringZ[i01]) mesh.Position(TMP_VEC) mesh.Color(ringR[i01], ringG[i01], ringB[i01], 255) mesh.AdvanceVertex()
            end
        end
    end
    mesh.End()
    return im
end

-- THICK SOLID 3D SCULPTED DARK-CRIMSON OUTER PETAL (Outer back + Cupped inner face + Solid side/tip thickness!)
-- Local space: (0,0,0) = hinge seamlessly seated at the urn flute crest, +X = outward, +Z = upward, Y = width
local function BuildDekuOuterPetalMesh()
    local uSteps, vSteps = 8, 7
    local stride = uSteps + 1
    local ox, oy, oz, ocr, ocg, ocb = {}, {}, {}, {}, {}, {}
    local ix, iy, iz, icr, icg, icb = {}, {}, {}, {}, {}, {}

    for iv = 0, vSteps do
        local vf = iv / vSteps -- 0 = base hinge at urn rim, 1 = upturned pointed tip
        local z  = vf * 31.5
        -- Sweeps smoothly outward at mid-belly then hooks cleanly upward at the pointed tip (matches Images 1 & 2!)
        local xCurve = math_sin(vf * math_pi * 0.76) * 5.2 + vf * vf * 3.8
        local halfW  = (1.0 - math_pow(vf, 1.85)) * 13.8 + 1.2
        local thick  = Lerp(vf, 4.4, 1.5)
        local row    = iv * stride

        for iu = 0, uSteps do
            local uf   = (iu / uSteps) * 2 - 1 -- -1..+1 across petal width
            local cup  = (1.0 - uf * uf) * 3.8 -- cupped cradle profile
            local rib  = math_cos(uf * math_pi * 3.0) * 0.55
            local edge = 1.0 - uf * uf * 0.45
            local idx  = row + iu

            -- Outer convex dark-wine back face
            ox[idx] = xCurve + cup + rib + thick * 0.5 * edge
            oy[idx] = uf * halfW
            oz[idx] = z

            -- Inner concave ribbed deep-crimson face
            ix[idx] = xCurve + cup - thick * 0.5 * edge
            iy[idx] = uf * (halfW * 0.94)
            iz[idx] = z

            -- Outer shading (darker burgundy-maroon with lighter fleshy edge lip)
            local onx, ony, onz = 0.80, uf * 0.48, 0.35
            local oLen = 1.0 / math_sqrt(onx * onx + ony * ony + onz * onz)
            local vein = 0.5 + 0.5 * math_cos(uf * math_pi * 4.0)
            local rimH = math_abs(uf) * 0.22 + vf * 0.14
            local or1, og1, ob1 = ShadeDeku(onx * oLen, ony * oLen, onz * oLen,
                0.28 + vein * 0.10 + rimH * 0.18,
                0.04 + vein * 0.02 + rimH * 0.05,
                0.05 + vein * 0.02 + rimH * 0.05, 0.14)
            ocr[idx], ocg[idx], ocb[idx] = or1, og1, ob1

            -- Inner shading (rich velvety crimson with bright ribbed ridges!)
            local inx, iny, inz = -0.62, -uf * 0.42, 0.66
            local iLen = 1.0 / math_sqrt(inx * inx + iny * iny + inz * inz)
            local ir1, ig1, ib1 = ShadeDeku(inx * iLen, iny * iLen, inz * iLen,
                0.46 + vein * 0.16 + rimH * 0.16,
                0.08 + vein * 0.04 + rimH * 0.05,
                0.09 + vein * 0.04 + rimH * 0.05, 0.20)
            icr[idx], icg[idx], icb[idx] = ir1, ig1, ib1
        end
    end

    local triCount = uSteps * vSteps * 4 + vSteps * 4 + uSteps * 4
    local im = Mesh(DekuMeshMat)
    mesh.Begin(im, MATERIAL_TRIANGLES, triCount)

    -- 1. Outer & Inner faces
    for iv = 0, vSteps - 1 do
        local r0, r1 = iv * stride, (iv + 1) * stride
        for iu = 0, uSteps - 1 do
            local i00, i10, i01, i11 = r0 + iu, r0 + iu + 1, r1 + iu, r1 + iu + 1
            -- Outer face
            TMP_VEC:SetUnpacked(ox[i00], oy[i00], oz[i00]) mesh.Position(TMP_VEC) mesh.Color(ocr[i00], ocg[i00], ocb[i00], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(ox[i10], oy[i10], oz[i10]) mesh.Position(TMP_VEC) mesh.Color(ocr[i10], ocg[i10], ocb[i10], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(ox[i11], oy[i11], oz[i11]) mesh.Position(TMP_VEC) mesh.Color(ocr[i11], ocg[i11], ocb[i11], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(ox[i00], oy[i00], oz[i00]) mesh.Position(TMP_VEC) mesh.Color(ocr[i00], ocg[i00], ocb[i00], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(ox[i11], oy[i11], oz[i11]) mesh.Position(TMP_VEC) mesh.Color(ocr[i11], ocg[i11], ocb[i11], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(ox[i01], oy[i01], oz[i01]) mesh.Position(TMP_VEC) mesh.Color(ocr[i01], ocg[i01], ocb[i01], 255) mesh.AdvanceVertex()
            -- Inner cupped face
            TMP_VEC:SetUnpacked(ix[i00], iy[i00], iz[i00]) mesh.Position(TMP_VEC) mesh.Color(icr[i00], icg[i00], icb[i00], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(ix[i11], iy[i11], iz[i11]) mesh.Position(TMP_VEC) mesh.Color(icr[i11], icg[i11], icb[i11], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(ix[i10], iy[i10], iz[i10]) mesh.Position(TMP_VEC) mesh.Color(icr[i10], icg[i10], icb[i10], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(ix[i00], iy[i00], iz[i00]) mesh.Position(TMP_VEC) mesh.Color(icr[i00], icg[i00], icb[i00], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(ix[i01], iy[i01], iz[i01]) mesh.Position(TMP_VEC) mesh.Color(icr[i01], icg[i01], icb[i01], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(ix[i11], iy[i11], iz[i11]) mesh.Position(TMP_VEC) mesh.Color(icr[i11], icg[i11], icb[i11], 255) mesh.AdvanceVertex()
        end
    end

    -- 2. Solid fleshy left & right petal thickness edges
    for iv = 0, vSteps - 1 do
        local l0, l1 = iv * stride, (iv + 1) * stride
        local r0, r1 = l0 + uSteps, l1 + uSteps
        -- Left rim
        TMP_VEC:SetUnpacked(ox[l0], oy[l0], oz[l0]) mesh.Position(TMP_VEC) mesh.Color(icr[l0], icg[l0], icb[l0], 255) mesh.AdvanceVertex()
        TMP_VEC:SetUnpacked(ox[l1], oy[l1], oz[l1]) mesh.Position(TMP_VEC) mesh.Color(icr[l1], icg[l1], icb[l1], 255) mesh.AdvanceVertex()
        TMP_VEC:SetUnpacked(ix[l1], iy[l1], iz[l1]) mesh.Position(TMP_VEC) mesh.Color(icr[l1], icg[l1], icb[l1], 255) mesh.AdvanceVertex()
        TMP_VEC:SetUnpacked(ox[l0], oy[l0], oz[l0]) mesh.Position(TMP_VEC) mesh.Color(icr[l0], icg[l0], icb[l0], 255) mesh.AdvanceVertex()
        TMP_VEC:SetUnpacked(ix[l1], iy[l1], iz[l1]) mesh.Position(TMP_VEC) mesh.Color(icr[l1], icg[l1], icb[l1], 255) mesh.AdvanceVertex()
        TMP_VEC:SetUnpacked(ix[l0], iy[l0], iz[l0]) mesh.Position(TMP_VEC) mesh.Color(icr[l0], icg[l0], icb[l0], 255) mesh.AdvanceVertex()
        -- Right rim
        TMP_VEC:SetUnpacked(ox[r0], oy[r0], oz[r0]) mesh.Position(TMP_VEC) mesh.Color(icr[r0], icg[r0], icb[r0], 255) mesh.AdvanceVertex()
        TMP_VEC:SetUnpacked(ix[r1], iy[r1], iz[r1]) mesh.Position(TMP_VEC) mesh.Color(icr[r1], icg[r1], icb[r1], 255) mesh.AdvanceVertex()
        TMP_VEC:SetUnpacked(ox[r1], oy[r1], oz[r1]) mesh.Position(TMP_VEC) mesh.Color(icr[r1], icg[r1], icb[r1], 255) mesh.AdvanceVertex()
        TMP_VEC:SetUnpacked(ox[r0], oy[r0], oz[r0]) mesh.Position(TMP_VEC) mesh.Color(icr[r0], icg[r0], icb[r0], 255) mesh.AdvanceVertex()
        TMP_VEC:SetUnpacked(ix[r0], iy[r0], iz[r0]) mesh.Position(TMP_VEC) mesh.Color(icr[r0], icg[r0], icb[r0], 255) mesh.AdvanceVertex()
        TMP_VEC:SetUnpacked(ix[r1], iy[r1], iz[r1]) mesh.Position(TMP_VEC) mesh.Color(icr[r1], icg[r1], icb[r1], 255) mesh.AdvanceVertex()
    end

    -- 3. Solid top tip edge & bottom hinge cap
    local topOff = vSteps * stride
    for iu = 0, uSteps - 1 do
        local t0, t1 = topOff + iu, topOff + iu + 1
        TMP_VEC:SetUnpacked(ox[t0], oy[t0], oz[t0]) mesh.Position(TMP_VEC) mesh.Color(icr[t0], icg[t0], icb[t0], 255) mesh.AdvanceVertex()
        TMP_VEC:SetUnpacked(ox[t1], oy[t1], oz[t1]) mesh.Position(TMP_VEC) mesh.Color(icr[t1], icg[t1], icb[t1], 255) mesh.AdvanceVertex()
        TMP_VEC:SetUnpacked(ix[t1], iy[t1], iz[t1]) mesh.Position(TMP_VEC) mesh.Color(icr[t1], icg[t1], icb[t1], 255) mesh.AdvanceVertex()
        TMP_VEC:SetUnpacked(ox[t0], oy[t0], oz[t0]) mesh.Position(TMP_VEC) mesh.Color(icr[t0], icg[t0], icb[t0], 255) mesh.AdvanceVertex()
        TMP_VEC:SetUnpacked(ix[t1], iy[t1], iz[t1]) mesh.Position(TMP_VEC) mesh.Color(icr[t1], icg[t1], icb[t1], 255) mesh.AdvanceVertex()
        TMP_VEC:SetUnpacked(ix[t0], iy[t0], iz[t0]) mesh.Position(TMP_VEC) mesh.Color(icr[t0], icg[t0], icb[t0], 255) mesh.AdvanceVertex()

        local b0, b1 = iu, iu + 1
        TMP_VEC:SetUnpacked(ox[b0], oy[b0], oz[b0]) mesh.Position(TMP_VEC) mesh.Color(ocr[b0], ocg[b0], ocb[b0], 255) mesh.AdvanceVertex()
        TMP_VEC:SetUnpacked(ix[b1], iy[b1], iz[b1]) mesh.Position(TMP_VEC) mesh.Color(ocr[b1], ocg[b1], ocb[b1], 255) mesh.AdvanceVertex()
        TMP_VEC:SetUnpacked(ox[b1], oy[b1], oz[b1]) mesh.Position(TMP_VEC) mesh.Color(ocr[b1], ocg[b1], ocb[b1], 255) mesh.AdvanceVertex()
        TMP_VEC:SetUnpacked(ox[b0], oy[b0], oz[b0]) mesh.Position(TMP_VEC) mesh.Color(ocr[b0], ocg[b0], ocb[b0], 255) mesh.AdvanceVertex()
        TMP_VEC:SetUnpacked(ix[b0], iy[b0], iz[b0]) mesh.Position(TMP_VEC) mesh.Color(ocr[b0], ocg[b0], ocb[b0], 255) mesh.AdvanceVertex()
        TMP_VEC:SetUnpacked(ix[b1], iy[b1], iz[b1]) mesh.Position(TMP_VEC) mesh.Color(ocr[b1], ocg[b1], ocb[b1], 255) mesh.AdvanceVertex()
    end

    mesh.End()
    return im
end

-- Build matching topology vertex tables for CLOSED (Image 1) and SWOLLEN OPEN (Image 2) 5-lobed golden pumpkin crown!
local function BuildDekuCrownData(isOpen)
    local px, py, pz, cr, cg, cb = {}, {}, {}, {}, {}, {}

    for iv = 0, CROWN_V do
        local vf = iv / CROWN_V
        local baseR, baseZ, isThroat, throatDark
        if isOpen then
            -- IMAGE 2: Massively swollen wide golden-amber pumpkin crown with wide gaping black gullet!
            if vf <= 0.56 then
                local t = vf / 0.56
                local ang = -math_pi * 0.36 + t * (math_pi * 0.86)
                baseR = 17.8 + math_cos(ang) * 16.5
                baseZ = 6.5  + math_sin(ang) * 15.8
                isThroat, throatDark = false, 1.0
            elseif vf <= 0.72 then
                local t = (vf - 0.56) / 0.16
                baseR = Lerp(t, 17.8, 12.2)
                baseZ = Lerp(t, 22.3, 18.8)
                isThroat, throatDark = false, Lerp(t, 1.0, 0.06)
            else
                local t = (vf - 0.72) / 0.28
                baseR = Lerp(t, 12.2, 0.0)
                baseZ = Lerp(t, 18.8, -5.0)
                isThroat, throatDark = true, 0.0
            end
        else
            -- IMAGE 1: Tall tightly-pinched 5-clove closed golden-ochre pod with tiny black star sphincter!
            if vf <= 0.56 then
                local t = vf / 0.56
                local ang = -math_pi * 0.34 + t * (math_pi * 0.88)
                baseR = 7.4  + math_cos(ang) * 10.6
                baseZ = 6.0  + math_sin(ang) * 15.5
                isThroat, throatDark = false, 1.0
            elseif vf <= 0.72 then
                local t = (vf - 0.56) / 0.16
                baseR = Lerp(t, 7.4, 4.0)
                baseZ = Lerp(t, 21.4, 19.2)
                isThroat, throatDark = false, Lerp(t, 1.0, 0.05)
            else
                local t = (vf - 0.72) / 0.28
                baseR = Lerp(t, 4.0, 0.0)
                baseZ = Lerp(t, 19.2, 2.0)
                isThroat, throatDark = true, 0.0
            end
        end

        local row = iv * CROWN_STRIDE
        for iu = 0, CROWN_U do
            local theta = (iu / CROWN_U) * math_pi * 2
            -- 5 crisp deep pumpkin clefts aligned cleanly between the 5 lobes!
            local lobeWave = math_abs(math_sin(theta * 2.5))
            local crease   = math_pow(lobeWave, 0.38)
            local radMod   = isThroat and 1.0 or (0.76 + 0.28 * crease)
            local zMod     = isThroat and 0.0 or ((crease - 0.45) * (isOpen and 2.8 or 2.2))
            local r = baseR * radMod
            local z = baseZ + zMod

            local c, s = math_cos(theta), math_sin(theta)
            local idx = row + iu
            px[idx], py[idx], pz[idx] = c * r, s * r, z

            if isThroat then
                cr[idx], cg[idx], cb[idx] = 0, 0, 0
            else
                local nx, ny, nz = c * 0.72, s * 0.72, (vf - 0.26) * 1.45
                local invN = 1.0 / math_sqrt(nx * nx + ny * ny + nz * nz)
                nx, ny, nz = nx * invN, ny * invN, nz * invN

                -- Authentic mottled golden-ochre pumpkin flesh with deep chocolate clefts & rusty vertical tiger streaks!
                local streak = 0.5 + 0.5 * math_sin(theta * 15.0 + vf * 12.0) * math_cos(theta * 5.0 - vf * 8.0)
                local rustVein = math_Clamp((streak - 0.48) * 2.4, 0, 1)
                local cleftDark = Lerp(crease, 0.22, 1.0)

                local br = Lerp(vf, 0.66, 0.96) * cleftDark
                local bg = Lerp(vf, 0.38, 0.68) * cleftDark
                local bb = Lerp(vf, 0.07, 0.14) * cleftDark

                br = Lerp(rustVein * 0.65, br, 0.44)
                bg = Lerp(rustVein * 0.65, bg, 0.12)
                bb = Lerp(rustVein * 0.65, bb, 0.04)

                local rr, gg, bb2 = ShadeDeku(nx, ny, nz, br, bg, bb, 0.22)
                cr[idx] = rr * throatDark
                cg[idx] = gg * throatDark
                cb[idx] = bb2 * throatDark
            end
        end
    end
    return { px = px, py = py, pz = pz, cr = cr, cg = cg, cb = cb }
end

local function BuildDekuCrownIMesh(d)
    local px, py, pz, cr, cg, cb = d.px, d.py, d.pz, d.cr, d.cg, d.cb
    local im = Mesh(DekuMeshMat)
    mesh.Begin(im, MATERIAL_TRIANGLES, CROWN_U * CROWN_V * 2)
    for iv = 0, CROWN_V - 1 do
        local r0, r1 = iv * CROWN_STRIDE, (iv + 1) * CROWN_STRIDE
        for iu = 0, CROWN_U - 1 do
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

-- Zero-allocation smooth vertex morph between CLOSED bud (Image 1) and SWOLLEN OPEN crown (Image 2)!
local function DrawMorphedDekuCrown(pos, ang, sx, sy, sz, t)
    local d0, d1 = CROWN_DATA_CLOSED, CROWN_DATA_OPEN
    local p0x, p0y, p0z, c0r, c0g, c0b = d0.px, d0.py, d0.pz, d0.cr, d0.cg, d0.cb
    local p1x, p1y, p1z, c1r, c1g, c1b = d1.px, d1.py, d1.pz, d1.cr, d1.cg, d1.cb
    local inv = 1.0 - t

    local totalVerts = (CROWN_V + 1) * CROWN_STRIDE - 1
    for idx = 0, totalVerts do
        MORPH_PX[idx] = p0x[idx] * inv + p1x[idx] * t
        MORPH_PY[idx] = p0y[idx] * inv + p1y[idx] * t
        MORPH_PZ[idx] = p0z[idx] * inv + p1z[idx] * t
        MORPH_CR[idx] = c0r[idx] * inv + c1r[idx] * t
        MORPH_CG[idx] = c0g[idx] * inv + c1g[idx] * t
        MORPH_CB[idx] = c0b[idx] * inv + c1b[idx] * t
    end

    TMP_MAT:Identity()
    TMP_MAT:Translate(pos)
    TMP_MAT:Rotate(ang)
    if sx ~= 1 or sy ~= 1 or sz ~= 1 then
        TMP_SCL:SetUnpacked(sx, sy, sz)
        TMP_MAT:Scale(TMP_SCL)
    end
    cam.PushModelMatrix(TMP_MAT)
    mesh.Begin(MATERIAL_TRIANGLES, CROWN_U * CROWN_V * 2)
    for iv = 0, CROWN_V - 1 do
        local r0, r1 = iv * CROWN_STRIDE, (iv + 1) * CROWN_STRIDE
        for iu = 0, CROWN_U - 1 do
            local i00, i10, i01, i11 = r0 + iu, r0 + iu + 1, r1 + iu, r1 + iu + 1
            TMP_VEC:SetUnpacked(MORPH_PX[i00], MORPH_PY[i00], MORPH_PZ[i00]) mesh.Position(TMP_VEC) mesh.Color(MORPH_CR[i00], MORPH_CG[i00], MORPH_CB[i00], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(MORPH_PX[i10], MORPH_PY[i10], MORPH_PZ[i10]) mesh.Position(TMP_VEC) mesh.Color(MORPH_CR[i10], MORPH_CG[i10], MORPH_CB[i10], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(MORPH_PX[i11], MORPH_PY[i11], MORPH_PZ[i11]) mesh.Position(TMP_VEC) mesh.Color(MORPH_CR[i11], MORPH_CG[i11], MORPH_CB[i11], 255) mesh.AdvanceVertex()

            TMP_VEC:SetUnpacked(MORPH_PX[i00], MORPH_PY[i00], MORPH_PZ[i00]) mesh.Position(TMP_VEC) mesh.Color(MORPH_CR[i00], MORPH_CG[i00], MORPH_CB[i00], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(MORPH_PX[i11], MORPH_PY[i11], MORPH_PZ[i11]) mesh.Position(TMP_VEC) mesh.Color(MORPH_CR[i11], MORPH_CG[i11], MORPH_CB[i11], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(MORPH_PX[i01], MORPH_PY[i01], MORPH_PZ[i01]) mesh.Position(TMP_VEC) mesh.Color(MORPH_CR[i01], MORPH_CG[i01], MORPH_CB[i01], 255) mesh.AdvanceVertex()
        end
    end
    mesh.End()
    cam.PopModelMatrix()
end

-- Crisp triangular ivory-white fangs ringing the golden crown's pitch-black hole (Closed tiny star vs Open big teeth!)
local function BuildDekuCrownTeethMesh(isOpen)
    local toothCount = 8
    local im = Mesh(DekuMeshMat)
    mesh.Begin(im, MATERIAL_TRIANGLES, toothCount * 4)
    local step  = (math_pi * 2) / toothCount
    local aHalf = step * (isOpen and 0.28 or 0.26)
    local rBase = isOpen and 13.6 or 5.2
    local rTip  = isOpen and 5.6  or 1.4
    local zBase = isOpen and 20.0 or 20.0
    local zTip  = isOpen and 21.8 or 21.0
    local zBot  = isOpen and 16.8 or 17.8

    for i = 0, toothCount - 1 do
        local aMid = i * step + 0.18
        local aL, aR = aMid - aHalf, aMid + aHalf
        local pL   = Vector(math_cos(aL)   * rBase, math_sin(aL)   * rBase, zBase)
        local pR   = Vector(math_cos(aR)   * rBase, math_sin(aR)   * rBase, zBase)
        local pBot = Vector(math_cos(aMid) * (rBase + 0.8), math_sin(aMid) * (rBase + 0.8), zBot)
        local pTip = Vector(math_cos(aMid) * rTip,  math_sin(aMid) * rTip,  zTip)

        mesh.Position(pL)   mesh.Color(204, 194, 172, 255) mesh.AdvanceVertex()
        mesh.Position(pR)   mesh.Color(204, 194, 172, 255) mesh.AdvanceVertex()
        mesh.Position(pTip) mesh.Color(250, 245, 232, 255) mesh.AdvanceVertex()

        mesh.Position(pL)   mesh.Color(150, 140, 122, 255) mesh.AdvanceVertex()
        mesh.Position(pTip) mesh.Color(250, 245, 232, 255) mesh.AdvanceVertex()
        mesh.Position(pBot) mesh.Color(150, 140, 122, 255) mesh.AdvanceVertex()

        mesh.Position(pR)   mesh.Color(150, 140, 122, 255) mesh.AdvanceVertex()
        mesh.Position(pBot) mesh.Color(150, 140, 122, 255) mesh.AdvanceVertex()
        mesh.Position(pTip) mesh.Color(250, 245, 232, 255) mesh.AdvanceVertex()

        mesh.Position(pR)   mesh.Color(142, 132, 114, 255) mesh.AdvanceVertex()
        mesh.Position(pL)   mesh.Color(142, 132, 114, 255) mesh.AdvanceVertex()
        mesh.Position(pBot) mesh.Color(142, 132, 114, 255) mesh.AdvanceVertex()
    end
    mesh.End()
    return im
end

local function EnsureDekuMeshes()
    if DEKU_MESHES_BUILT then return end
    DEKU_MESHES_BUILT = true
    MESH_ROOTS        = BuildDekuRootsMesh()
    MESH_BASE_BRACTS  = BuildDekuBaseBractsMesh()
    MESH_BODY_URN     = BuildDekuBodyUrnMesh()
    MESH_SIDE_TENDRIL = BuildDekuSideTendrilsMesh()
    MESH_OUTER_PETAL  = BuildDekuOuterPetalMesh()
    CROWN_DATA_CLOSED = BuildDekuCrownData(false)
    CROWN_DATA_OPEN   = BuildDekuCrownData(true)
    MESH_CROWN_CLOSED = BuildDekuCrownIMesh(CROWN_DATA_CLOSED)
    MESH_CROWN_OPEN   = BuildDekuCrownIMesh(CROWN_DATA_OPEN)
    MESH_TEETH_CLOSED = BuildDekuCrownTeethMesh(false)
    MESH_TEETH_OPEN   = BuildDekuCrownTeethMesh(true)
end

local function DrawDekuIMesh(im, pos, ang, sx, sy, sz)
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

function ENT:Initialize()
    self:SetRenderBounds(Vector(-140, -140, -16), Vector(140, 140, 150))
    self.TrappedAvatarMdl  = nil
    self.TrappedAvatarPath = nil
    self.TrappedAvatarSeq  = -1
    self.SeenBumpSeq       = 0
    self.LastHandBumpAt    = 0
    self.LastLegBumpAt     = 0
    self.HandBumpAng       = 0
    self.LegBumpAng        = math_pi
    self.SpitSpray         = {}
    self.WasSpitting       = false
    self.CachedAmbLum      = 0.92
    self.NextLightCheck    = 0
end

function ENT:OnRemove()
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

function ENT:Draw(flags)
    if flags and bit.band(flags, STUDIO_SHADOWDEPTHTEXTURE) ~= 0 then return end
    EnsureDekuMeshes()

    local now      = CurTime()
    local basePos  = self:GetPos()
    local bx, by, bz = basePos.x, basePos.y, basePos.z
    local baseYaw  = self:GetAngles().y
    local st       = self:GetDekuState()
    local elapsed  = now - (self:GetStateStart() or now)
    local expand   = math_Clamp(self:GetHeadExpand() or 0, 0, 1)
    local chomping = (st == DSTATE_CHOMPING)
    local bombMode = (st == DSTATE_BOMB_SWALLOW)

    -- Track dual Hand + Leg struggle bumps!
    local seq = self:GetBumpSeq() or 0
    if seq ~= self.SeenBumpSeq then
        self.SeenBumpSeq    = seq
        local zone          = self:GetLastBumpZone() or 1
        self.HandBumpAng    = (zone / 6) * math_pi * 2
        self.LegBumpAng     = self.HandBumpAng + math_pi + math.Rand(-0.35, 0.35)
        self.LastHandBumpAt = now
        self.LastLegBumpAt  = now + 0.045
    end

    local handPop = 0
    local hAge = now - (self.LastHandBumpAt or -10)
    if hAge > 0 and hAge < 0.42 then
        handPop = math_sin((hAge / 0.42) * math_pi)
    end
    local legPop = 0
    local lAge = now - (self.LastLegBumpAt or -10)
    if lAge > 0 and lAge < 0.46 then
        legPop = math_sin((lAge / 0.46) * math_pi)
    end

    if now >= (self.NextLightCheck or 0) then
        self.NextLightCheck = now + 0.18
        local lc = render.GetLightColor(basePos + Vector(0, 0, 48))
        self.CachedAmbLum = math_Clamp(math_max(lc.x, lc.y, lc.z) * 1.35 + 0.38, 0.45, 1.15)
    end
    local ambLum = self.CachedAmbLum

    local colR, colG, colB = ambLum, ambLum, ambLum
    local bombSwell = 0
    local shkX, shkY, shkZ = 0, 0, 0
    if bombMode then
        local remain = math_max(0, (self:GetBombExplodeAt() or now) - now)
        bombSwell = math_Clamp(1.0 - remain / 1.35, 0, 1)
        local flash = 0.5 + 0.5 * math_sin(now * (14 + bombSwell * 26))
        colR = math_min(2.2, ambLum + bombSwell * (0.85 + flash * 0.65))
        colG = math_max(0.25, ambLum - bombSwell * 0.25 + flash * 0.25)
        colB = math_max(0.15, ambLum - bombSwell * 0.55)
        local mag = 2.5 + bombSwell * 5.5
        shkX, shkY, shkZ = math.Rand(-mag, mag), math.Rand(-mag, mag), math.Rand(-mag * 0.5, mag * 0.5)
    elseif now < (self:GetFlinchEnd() or 0) then
        shkX, shkY = math.Rand(-3.2, 3.2), math.Rand(-3.2, 3.2)
    end

    local deadSquash = 1.0
    if st == DSTATE_DEAD then
        local dt2 = math_Clamp(elapsed / 0.65, 0, 1)
        deadSquash = Lerp(dt2 * dt2, 1.0, 0.14)
    end

    local breath    = math_sin(now * 2.4 + self:EntIndex()) * 0.025
    local chewPulse = chomping and math_sin(now * 8.5) or 0
    local bodySX    = 1.0 + breath + (chomping and (0.14 + chewPulse * 0.08 + (handPop + legPop) * 0.10) or 0) + bombSwell * 0.36
    local bodySY    = 1.0 + breath + (chomping and (0.14 - chewPulse * 0.06 + (handPop + legPop) * 0.10) or 0) + bombSwell * 0.36
    local bodySZ    = (1.0 - breath * 0.6 + (chomping and (-chewPulse * 0.08) or 0) + bombSwell * 0.22) * deadSquash

    TMP_COL_VEC:SetUnpacked(colR, colG, colB)
    DekuMeshMat:SetVector("$color", TMP_COL_VEC)
    render.SetMaterial(DekuMeshMat)

    -- 1. SPRAWLING THORNY GROUND ROOTS + 10 OLIVE BASE BRACTS
    TMP_ANG:SetUnpacked(0, baseYaw, 0)
    DrawDekuIMesh(MESH_ROOTS, basePos, TMP_ANG, 1.0, 1.0, 1.0)
    DrawDekuIMesh(MESH_BASE_BRACTS, basePos, TMP_ANG, 1.0 + bombSwell * 0.12, 1.0 + bombSwell * 0.12, deadSquash)

    -- 2. 5-FLUTED MOTTLED CRIMSON URN BODY (with sealed brown collar) + 2 CURLED SIDE TENDRILS
    TMP_VEC2:SetUnpacked(bx + shkX, by + shkY, bz + shkZ)
    DrawDekuIMesh(MESH_BODY_URN, TMP_VEC2, TMP_ANG, bodySX, bodySY, bodySZ)
    DrawDekuIMesh(MESH_SIDE_TENDRIL, TMP_VEC2, TMP_ANG, bodySX, bodySY, bodySZ)

    -- 3. 5 THICK SOLID 3D OUTER CRIMSON PETALS (hinged directly onto the 5 urn flutes!)
    -- Closed (Image 1): upright cupping snugly around the tight golden pod!
    -- Open (Image 2): flares wide outward like a deep wine-red lotus cup!
    local petalBaseZ = bz + 38.0 * bodySZ + shkZ
    local petalRad   = 18.8 * bodySX
    local petalFlare = Lerp(expand, 4.0, 42.0) + (chomping and (chewPulse * 5.5) or 0) + bombSwell * 14.0
    for i = 0, 4 do
        local pYaw = baseYaw + i * 72
        local pRad = math.rad(pYaw)
        local bumpPush = 0
        if handPop > 0 then
            local diff = math_cos(pRad - self.HandBumpAng)
            if diff > 0.35 then bumpPush = bumpPush + diff * handPop * 18.0 end
        end
        if legPop > 0 then
            local diff = math_cos(pRad - self.LegBumpAng)
            if diff > 0.35 then bumpPush = bumpPush + diff * legPop * 18.0 end
        end

        TMP_VEC2:SetUnpacked(bx + shkX + math_cos(pRad) * petalRad, by + shkY + math_sin(pRad) * petalRad, petalBaseZ)
        TMP_ANG:SetUnpacked(petalFlare + bumpPush, pYaw, 0)
        DrawDekuIMesh(MESH_OUTER_PETAL, TMP_VEC2, TMP_ANG, 1.0 + expand * 0.14, 1.0 + expand * 0.18, (1.0 + expand * 0.06) * deadSquash)
    end

    -- 4. MORPHING 5-LOBED GOLDEN-AMBER PUMPKIN CROWN + 8 IVORY FANGS!
    -- Closed (Image 1): tall tightly-pinched 5-clove golden bud tucked snugly inside the 5 dark-red petals!
    -- Open (Image 2): SUDDENLY SWELLS MASSIVELY WIDE right over the flared petals with wide black gullet!
    local crownZ  = bz + Lerp(expand, 44.5, 45.5) * bodySZ + shkZ
    local crownXY = (1.0 + bombSwell * 0.28) + (chomping and (chewPulse * 0.08 + (handPop + legPop) * 0.14) or 0)
    local crownZS = (1.0 + bombSwell * 0.16) * deadSquash
    local tiltP   = (handPop > 0) and (math_cos(self.HandBumpAng) * handPop * 10.0) or 0
    local tiltR   = (legPop > 0)  and (math_sin(self.LegBumpAng) * legPop * 10.0) or 0

    TMP_VEC2:SetUnpacked(bx + shkX, by + shkY, crownZ)
    TMP_ANG:SetUnpacked(tiltP, baseYaw + 36, tiltR)
    if expand <= 0.02 then
        DrawDekuIMesh(MESH_CROWN_CLOSED, TMP_VEC2, TMP_ANG, crownXY, crownXY, crownZS)
        DrawDekuIMesh(MESH_TEETH_CLOSED, TMP_VEC2, TMP_ANG, crownXY, crownXY, crownZS)
    elseif expand >= 0.98 then
        DrawDekuIMesh(MESH_CROWN_OPEN, TMP_VEC2, TMP_ANG, crownXY, crownXY, crownZS)
        DrawDekuIMesh(MESH_TEETH_OPEN, TMP_VEC2, TMP_ANG, crownXY, crownXY, crownZS)
    else
        DrawMorphedDekuCrown(TMP_VEC2, TMP_ANG, crownXY, crownXY, crownZS, expand)
        local tScl = Lerp(expand, 0.42, 1.0)
        DrawDekuIMesh(MESH_TEETH_OPEN, TMP_VEC2, TMP_ANG, crownXY * tScl, crownXY * tScl, crownZS)
    end

    -- 4B. VISIBLE STRUGGLING PLAYER / NPC AVATAR PEEKING INSIDE WHILE BEING CHEWED!
    if chomping then
        local victim = self:GetTrappedVictim()
        local avMdl  = (victim ~= LocalPlayer()) and self:EnsureTrappedAvatar(victim) or nil
        if IsValid(avMdl) then
            local thrash = math_sin(now * 16.0)
            local avAng  = Angle(22 + thrash * 14, baseYaw + now * 85, math_cos(now * 13.0) * 18)
            TMP_VEC2:SetUnpacked(bx + shkX + thrash * 3.0, by + shkY + math_cos(now * 14.0) * 3.0, bz + 34.0 * bodySZ)
            avMdl:SetPos(TMP_VEC2)
            avMdl:SetAngles(avAng)
            if self.TrappedAvatarSeq and self.TrappedAvatarSeq >= 0 then
                avMdl:SetCycle((now * 2.2) % 1)
            end
            avMdl:SetupBones()
            render.MaterialOverride(nil)
            render.SetColorModulation(1, 1, 1)
            avMdl:DrawModel()
            TMP_COL_VEC:SetUnpacked(colR, colG, colB)
            DekuMeshMat:SetVector("$color", TMP_COL_VEC)
            render.SetMaterial(DekuMeshMat)
        end
    elseif self.TrappedAvatarMdl then
        self:CleanupTrappedAvatar()
    end
end

function ENT:DrawTranslucent()
    local st = self:GetDekuState()
    if st == DSTATE_DEAD then return end
    local spray = self.SpitSpray
    if st ~= DSTATE_SPITOUT and #spray == 0 then
        self.WasSpitting = false
        return
    end

    local now = CurTime()
    local topPos = self:GetPos() + Vector(0, 0, 66)
    if st == DSTATE_SPITOUT then
        local burst = (not self.WasSpitting) and 28 or 2
        self.WasSpitting = true
        for _ = 1, burst do
            if #spray >= 42 then break end
            local ang = math.Rand(0, math_pi * 2)
            local hSpd = math.Rand(80, 260)
            spray[#spray + 1] = {
                px   = topPos.x + math_cos(ang) * math.Rand(4, 16),
                py   = topPos.y + math_sin(ang) * math.Rand(4, 16),
                pz   = topPos.z,
                vx   = math_cos(ang) * hSpd,
                vy   = math_sin(ang) * hSpd,
                vz   = math.Rand(190, 420),
                born = now,
                life = math.Rand(0.75, 1.35),
                size = math.Rand(6.0, 14.0),
                gold = math.random() < 0.45,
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
            TMP_VEC:SetUnpacked(s.px + s.vx * age, s.py + s.vy * age, s.pz + s.vz * age - 380 * age * age)
            local alpha = math_Clamp((1 - age / s.life) * 230, 0, 230)
            if s.gold then
                TMP_COLOR.r, TMP_COLOR.g, TMP_COLOR.b, TMP_COLOR.a = 245, 200, 105, alpha
            else
                TMP_COLOR.r, TMP_COLOR.g, TMP_COLOR.b, TMP_COLOR.a = 225, 245, 215, alpha
            end
            render.DrawSprite(TMP_VEC, s.size, s.size * 1.25, TMP_COLOR)
        end
    end
end

hook.Add("PreDrawViewModel", "TBMG_DekuLikeHideViewModel", function()
    local lp = LocalPlayer()
    if IsValid(lp) and lp:GetNWBool("TBMG_DekuTrapped", false) then return true end
end)

hook.Add("PreDrawPlayerHands", "TBMG_DekuLikeHideHands", function()
    local lp = LocalPlayer()
    if IsValid(lp) and lp:GetNWBool("TBMG_DekuTrapped", false) then return true end
end)

hook.Add("CalcView", "TBMG_DekuLikeLockedThirdPerson", function(ply, pos, angles, fov)
    if not IsValid(ply) or not ply:Alive() then return end
    if not ply:GetNWBool("TBMG_DekuTrapped", false) then return end
    local trap = ply:GetNWEntity("TBMG_DekuTrapEnt", NULL)
    if not IsValid(trap) then return end

    local centerPos = trap:GetPos() + Vector(0, 0, 48)
    local yawRad    = math.rad(angles.y)
    local backDir   = Vector(-math_cos(yawRad), -math_sin(yawRad), 0)
    local desiredCam = centerPos + backDir * 126 + Vector(0, 0, 62)

    local tr = util.TraceLine({
        start  = centerPos,
        endpos = desiredCam,
        filter = { trap, ply },
        mask   = MASK_SOLID_BRUSHONLY,
    })
    local camPos = tr.Hit and (tr.HitPos - (desiredCam - centerPos):GetNormalized() * 14) or desiredCam

    local bumpAge = CurTime() - (trap:GetLastBumpTime() or 0)
    if bumpAge >= 0 and bumpAge < 0.16 then
        local mag = (1 - bumpAge / 0.16) * 4.5
        camPos = camPos + Vector(math.Rand(-mag, mag), math.Rand(-mag, mag), math.Rand(-mag, mag))
    end

    return {
        origin     = camPos,
        angles     = (centerPos - camPos):Angle(),
        fov        = fov,
        drawviewer = false,
    }
end)
