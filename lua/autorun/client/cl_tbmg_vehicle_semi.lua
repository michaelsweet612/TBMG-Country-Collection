--[[===========================================================================
    TBMG Police Semi Tractor body (client only)
    ---------------------------------------------------------------------------
    A long-nose sleeper tractor assembled from lofted rounded-rectangle shells
    (hood + fenders, cab + sleeper with roof fairing) plus the usual detail
    parts (grille, bull bar, fuel tanks, steps, mirrors, light bar ...).

    Built on the helpers exported by cl_tbmg_vehicle_mesh.lua (TBMG_VEHMESH.H).
    Modelled nose-+Y like every other body; the semi entity (nose +X) draws it
    through spec.yawOff = -90 (see ent_mcpd_semi/cl_init.lua).
===========================================================================--]]

if not CLIENT then return end
if not (TBMG_VEHMESH and TBMG_VEHMESH.H and TBMG_VEHMESH.BUILD) then return end

local M = TBMG_VEHMESH
local H = M.H
local RBox, V, Tri, Quad, WallPanel, C, Curve, Lerp = H.RBox, H.V, H.Tri, H.Quad, H.WallPanel, H.C, H.Curve, H.Lerp
local sqrt, abs, min, max = math.sqrt, math.abs, math.min, math.max
local sin, cos, pi = math.sin, math.cos, math.pi

local WHITE, BLACK, INK = C.white, C.black, C.ink
local ALU, ALU_D = { 192, 196, 204 }, { 150, 154, 162 }
local GREY_D, RED_OVAL, AMBER = { 74, 78, 86 }, { 176, 26, 30 }, { 246, 160, 28 }
local CLEAR = { 226, 232, 242 }

-- ============================================================================
-- SHAPE TABLES (canonical space: +X right, +Y nose, +Z up, 1 unit = 1 inch)
-- ============================================================================
local CAB_FLOOR = 44.5
local ARCH = { y = 104, z = 21, R = 24 }                 -- steer wheel arch (tire centre / radius + gap)

-- tables are sorted by ascending y (Curve() requirement)
local HW_HOOD  = { { 94, 46.4 }, { 112, 46.4 }, { 128, 46.0 }, { 138, 44.6 }, { 145, 41.8 }, { 149, 37.5 }, { 151, 31.5 }, { 152, 25.5 } }
local ZHI_HOOD = { { 94, 88.0 }, { 112, 83.0 }, { 128, 77.0 }, { 138, 72.5 }, { 145, 69.5 }, { 149, 67.8 }, { 151, 66.6 }, { 152, 66.0 } }
local HW_CAB   = { { -32.5, 40.0 }, { -31.5, 43.5 }, { -29.5, 45.2 }, { -26, 46.3 }, { 94, 46.3 } }
local ZHI_CAB  = { { -32.5, 140.0 }, { -31.5, 143.5 }, { -29.5, 145.5 }, { -26, 146.3 }, { -20, 146.5 }, { -4, 146.5 }, { 8, 145.5 }, { 20, 143.0 },
                   { 30, 139.0 }, { 40, 134.0 }, { 50, 129.0 }, { 58, 125.0 }, { 66, 123.0 }, { 74, 122.0 }, { 79, 120.5 }, { 82, 117.5 },
                   { 85, 112.0 }, { 88, 105.0 }, { 91, 97.0 }, { 94, 88.0 } }
local HOOD_Y = { 152, 151, 149, 145, 138, 134, 130, 127, 124, 120, 116, 112, 108, 104, 100, 96, 94 }
local CAB_Y  = { 94, 91, 88, 85, 82, 79, 74, 66, 58, 50, 40, 30, 20, 8, -4, -20, -26, -29.5, -31.5, -32.5 }
local R_HOOD, R_CAB, RB = 5.5, 6.5, 3.0

local function ArchZ(y)
    local d = y - ARCH.y
    if abs(d) >= ARCH.R then return 0 end
    return ARCH.z + sqrt(ARCH.R * ARCH.R - d * d)
end
local function HoodZlo(y) return max(Curve({ { 94, CAB_FLOOR }, { 128, 27 }, { 152, 26 } }, y), ArchZ(y)) end

local function HW(y)
    if y >= 94 then return Curve(HW_HOOD, y) end
    return Curve(HW_CAB, y)
end
M.SemiHW = HW
function M.SemiTopZ(y)   -- roof / hood top height at station y
    if y >= 94 then return Curve(ZHI_HOOD, y) end
    return Curve(ZHI_CAB, y)
end

-- flat vertical wall range (z) at station y: where decals / stripes may sit
function M.SemiWall(y)
    if y >= 94 then return HoodZlo(y) + RB, Curve(ZHI_HOOD, y) - (y > 147 and 4.5 or R_HOOD) end
    return CAB_FLOOR + RB, Curve(ZHI_CAB, y) - R_CAB
end

-- ============================================================================
-- LOFT of rounded-rectangle cross-sections along Y
-- ============================================================================
local NB, NA, NW, NT = 3, 5, 2, 3

local function HalfRing(hw, z0, z1, r, rb)
    rb = min(rb or RB, hw - 0.4, (z1 - z0) * 0.4)
    r  = min(r, hw - 0.4, (z1 - z0) - rb - 0.6)
    local pts = {}
    for k = 0, NB - 1 do pts[#pts + 1] = { (hw - rb) * k / NB, z0 } end
    for j = 0, NA do
        local a = -pi / 2 + (pi / 2) * j / NA
        pts[#pts + 1] = { hw - rb + rb * cos(a), z0 + rb + rb * sin(a) }
    end
    for k = 1, NW do pts[#pts + 1] = { hw, Lerp(z0 + rb, z1 - r, k / (NW + 1)) } end
    for j = 0, NA do
        local a = (pi / 2) * j / NA
        pts[#pts + 1] = { hw - r + r * cos(a), z1 - r + r * sin(a) }
    end
    for k = 1, NT do pts[#pts + 1] = { (hw - r) * (1 - k / NT), z1 } end
    return pts
end

-- st[i] = { y, hw, zlo, zhi, rTop, rBottom }
local function Loft(buf, st, col, capFront, capBack)
    local rows, n = {}, 0
    for i, s in ipairs(st) do
        local half = HalfRing(s[2], s[3], s[4], s[5] or R_CAB, s[6])
        local ring = {}
        for k = 1, #half do ring[k] = { half[k][1], half[k][2] } end
        for k = #half - 1, 2, -1 do ring[#ring + 1] = { -half[k][1], half[k][2] } end
        rows[i] = { y = s[1], ring = ring, zm = (s[3] + s[4]) * 0.5 }
        n = #ring
    end
    local S = #rows
    local function P(i, k)
        k = (k - 1) % n + 1
        local p = rows[i].ring[k]
        return p[1], rows[i].y, p[2]
    end
    local VG = {}
    for i = 1, S do
        VG[i] = {}
        for k = 1, n do
            local ax, ay, az = P(i, k - 1)
            local bx, by, bz = P(i, k + 1)
            local i0, i1 = max(1, i - 1), min(S, i + 1)
            local cx, cy, cz = P(i0, k)
            local dx, dy, dz = P(i1, k)
            local nx, ny, nz = H.Cross(bx - ax, by - ay, bz - az, dx - cx, dy - cy, dz - cz)
            nx, ny, nz = H.Norm3(nx, ny, nz)
            local px, py, pz = P(i, k)
            if nx * px + nz * (pz - rows[i].zm) < 0 then nx, ny, nz = -nx, -ny, -nz end
            VG[i][k] = V(px, py, pz, nx, ny, nz, col)
        end
        M.Yield()
    end
    for i = 1, S - 1 do
        for k = 1, n do
            Quad(buf, VG[i][k], VG[i][k % n + 1], VG[i + 1][k % n + 1], VG[i + 1][k])
        end
    end
    local function Cap(i, ny)
        local r = rows[i]
        local c0 = V(0, r.y, r.zm, 0, ny, 0, col)
        for k = 1, n do
            local a, b = r.ring[k], r.ring[k % n + 1]
            Tri(buf, c0, V(a[1], r.y, a[2], 0, ny, 0, col), V(b[1], r.y, b[2], 0, ny, 0, col))
        end
    end
    if capFront then Cap(1, 1) end
    if capBack then Cap(S, -1) end
end

-- tube revolved around an axis parallel to Y through (cx, *, cz); prof = { {y, r}, ... }
local function YTube(buf, cx, cz, prof, col, segs, flat)
    segs = segs or 24
    local rows = {}
    for i, p in ipairs(prof) do
        local i0, i1 = max(1, i - 1), min(#prof, i + 1)
        local dy, dr = prof[i1][1] - prof[i0][1], prof[i1][2] - prof[i0][2]
        local len = sqrt(dy * dy + dr * dr)
        local nr, ny = dy / len, -dr / len
        rows[i] = {}
        for k = 0, segs do
            local a = (k / segs) * pi * 2
            local ca, sa = cos(a), sin(a)
            rows[i][k] = V(cx + p[2] * ca, p[1], cz + p[2] * sa, nr * ca, ny, nr * sa, col, 255, flat)
        end
    end
    for i = 1, #prof - 1 do
        for k = 0, segs - 1 do Quad(buf, rows[i][k], rows[i][k + 1], rows[i + 1][k + 1], rows[i + 1][k]) end
    end
end

-- flat polygon on a side wall (x = const), convex, points in (y, z); s = +1 right / -1 left
local function WallPoly(buf, s, x, pts, col, alpha, flat)
    local vs = {}
    for i, p in ipairs(pts) do vs[i] = V(x, p[1], p[2], s, 0, 0, col, alpha or 255, flat) end
    for i = 2, #vs - 1 do
        if s > 0 then Tri(buf, vs[1], vs[i], vs[i + 1]) else Tri(buf, vs[1], vs[i + 1], vs[i]) end
    end
end

-- ribbon glued to the side wall following the real hood / cab outline. pts = { {y, z, halfHeight}, ... }
local function Stripe(buf, pts, col, lift)
    lift = lift or 0.12
    for i = 1, #pts - 1 do
        local a, b = pts[i], pts[i + 1]
        local n = max(1, math.floor(abs(b[1] - a[1]) / 3.0 + 0.5))
        for k = 0, n - 1 do
            local t0, t1 = k / n, (k + 1) / n
            local ya, yb = Lerp(a[1], b[1], t0), Lerp(a[1], b[1], t1)
            local za, zb = Lerp(a[2], b[2], t0), Lerp(a[2], b[2], t1)
            local ha, hb = Lerp(a[3], b[3], t0), Lerp(a[3], b[3], t1)
            for _, s in ipairs({ 1, -1 }) do
                local v1 = V(s * (HW(ya) + lift), ya, za - ha, s, 0, 0, col, 255, true)
                local v2 = V(s * (HW(yb) + lift), yb, zb - hb, s, 0, 0, col, 255, true)
                local v3 = V(s * (HW(yb) + lift), yb, zb + hb, s, 0, 0, col, 255, true)
                local v4 = V(s * (HW(ya) + lift), ya, za + ha, s, 0, 0, col, 255, true)
                if s > 0 then Quad(buf, v1, v2, v3, v4) else Quad(buf, v1, v4, v3, v2) end
            end
        end
    end
end

local function Seam(buf, y, z0, z1)
    for _, s in ipairs({ 1, -1 }) do WallPanel(buf, s, s * (HW(y) + 0.09), y - 0.22, y + 0.22, z0, z1, C.gasket, true) end
end

-- ============================================================================
-- THE SPEC
-- ============================================================================
local SPEC = {
    key = "semi", custom = true, yawOff = -90, y0 = -125, y1 = 162, hw = 46.3,
    wheel = { style = "chrome", tr = 21, tw = 5.7 },
    wheels = { { x = 39.5, y = 104, z = 21, front = true } },
    headZ = 40, tailZ = 34, grilleZ = 44,
}
for _, ay in ipairs({ -55, -101 }) do
    for _, ax in ipairs({ 29.5, 43.5 }) do SPEC.wheels[#SPEC.wheels + 1] = { x = ax, y = ay, z = 21 } end
end
for _, w in ipairs(SPEC.wheels) do w.tr = SPEC.wheel.tr; w.R = w.tr + 2.5; w.inX = 6 end

-- bull bar: black steel frame in front of the bumper / grille
local function BullBar(buf, y, hwd, zlo, zhi, t, dep, up)
    local zm = (zlo + zhi) * 0.5
    for _, s in ipairs({ 1, -1 }) do
        RBox(buf, s * up, y, zm, t * 1.15, t, (zhi - zlo) * 0.5, BLACK, { p = 0.45 })
        RBox(buf, s * hwd, y - dep * 0.5, zhi - t * 0.5, t, dep * 0.5, t, BLACK, { p = 0.4 })
        RBox(buf, s * hwd, y - dep * 0.5, zlo + t * 0.5, t, dep * 0.5, t, BLACK, { p = 0.4 })
        RBox(buf, s * hwd, y - dep, zm, t, t, (zhi - zlo) * 0.5, BLACK, { p = 0.4 })
    end
    for _, zz in ipairs({ zhi - t * 0.5, zm, zlo + t * 0.5 }) do RBox(buf, 0, y, zz, hwd, t * 0.9, t * 0.9, BLACK, { p = 0.4 }) end
end

local function SemiLightBar(B, y, z, halfW)
    B.lb = { y = y, z = z + 3.6, hx = halfW * 0.5 }
    local n = 6
    local mw = halfW * 2 / n
    RBox(B.trim, 0, y, z + 1.5, halfW + 1.0, 4.8, 1.5, INK, { p = 0.3 })
    for _, s in ipairs({ -1, 1 }) do RBox(B.trim, s * halfW * 0.78, y, z + 0.35, 2.4, 3.8, 0.7, INK, { p = 0.3 }) end
    for i = 1, n do
        local cx = -halfW + mw * (i - 0.5)
        local grp = (i <= 2) and "L" or ((i > 4) and "R" or "C")
        local col = (grp == "L") and { 255, 34, 34 } or ((grp == "R") and { 20, 64, 255 } or { 226, 232, 246 })   -- red driver side, blue passenger side (as in the photo)
        RBox(B[grp], cx, y, z + 3.4, mw * 0.47, 4.0, 1.9, col, { p = 0.45, flat = true, segU = 8, segV = 5 })
    end
end

M.BUILD.semi = function(B, sp, variant)
    local paint, glass, liner, trim, decor, lamp = B.paint, B.glass, B.liner, B.trim, B.decor, B.lamp

    -- ---------------------------------------------------------------- shells
    local st = {}
    for _, y in ipairs(HOOD_Y) do
        st[#st + 1] = { y, Curve(HW_HOOD, y), HoodZlo(y), Curve(ZHI_HOOD, y), (y > 147) and 4.5 or R_HOOD, RB }
    end
    Loft(paint, st, WHITE, true, false)
    st = {}
    for _, y in ipairs(CAB_Y) do st[#st + 1] = { y, Curve(HW_CAB, y), CAB_FLOOR, Curve(ZHI_CAB, y), R_CAB, RB } end
    Loft(paint, st, WHITE, false, true)
    M.Yield()

    -- dark wheel-well liners behind the steer tires (seen through the fender arch)
    for _, s in ipairs({ 1, -1 }) do
        local pts = {}
        for y = 80, 128, 3 do pts[#pts + 1] = { y, ArchZ(y) + 0.4 } end
        local vs, vb = {}, {}
        for i, p in ipairs(pts) do
            vs[i] = V(s * 34.0, p[1], p[2], s, 0, 0, C.gasket, 255, true)
            vb[i] = V(s * 34.0, p[1], 26, s, 0, 0, C.gasket, 255, true)
        end
        for i = 1, #pts - 1 do Quad(liner, vb[i], vb[i + 1], vs[i + 1], vs[i]) end
    end

    -- ---------------------------------------------------------------- glass
    local gy = { 92.5, 90, 87, 84, 81.5 }
    for i = 1, #gy - 1 do
        local za, zb = Curve(ZHI_CAB, gy[i]) + 0.3, Curve(ZHI_CAB, gy[i + 1]) + 0.3
        local a1, a2 = V(-41, gy[i], za, 0, 0.5, 0.85, C.glassTint, 205, true), V(41, gy[i], za, 0, 0.5, 0.85, C.glassTint, 205, true)
        local b1, b2 = V(-41, gy[i + 1], zb, 0, 0.5, 0.85, C.glassTint, 205, true), V(41, gy[i + 1], zb, 0, 0.5, 0.85, C.glassTint, 205, true)
        Quad(glass, a1, a2, b2, b1)
    end
    -- windshield frame (thin gasket strips lying on the sloped top)
    local wsY = { 93.4, 90, 87, 84, 81.5, 80.2 }
    for i = 1, #wsY - 1 do
        local za, zb = Curve(ZHI_CAB, wsY[i]) + 0.2, Curve(ZHI_CAB, wsY[i + 1]) + 0.2
        for _, s in ipairs({ 1, -1 }) do
            local x0, x1 = 40.8, 43.0
            Quad(decor, V(s * x0, wsY[i], za, 0, 0.5, 0.85, C.gasket, 255, true), V(s * x1, wsY[i], za, 0, 0.5, 0.85, C.gasket, 255, true),
                        V(s * x1, wsY[i + 1], zb, 0, 0.5, 0.85, C.gasket, 255, true), V(s * x0, wsY[i + 1], zb, 0, 0.5, 0.85, C.gasket, 255, true))
        end
    end
    local wsTop = Curve(ZHI_CAB, 80.4) + 0.2
    Quad(decor, V(-43, 80.2, wsTop, 0, 0.5, 0.85, C.gasket, 255, true), V(43, 80.2, wsTop, 0, 0.5, 0.85, C.gasket, 255, true),
                V(43, 81.6, Curve(ZHI_CAB, 81.6) + 0.2, 0, 0.5, 0.85, C.gasket, 255, true), V(-43, 81.6, Curve(ZHI_CAB, 81.6) + 0.2, 0, 0.5, 0.85, C.gasket, 255, true))
    local WIN = { { 88.5, 84 }, { 52, 84 }, { 52, 107 }, { 84, 107 } }   -- door window (y, z)
    for _, s in ipairs({ 1, -1 }) do
        local frame = { { 90.0, 82.6 }, { 50.6, 82.6 }, { 50.6, 108.4 }, { 83.6, 108.4 } }
        WallPoly(decor, s, s * (46.3 + 0.10), frame, C.gasket, 255, true)
        WallPoly(glass, s, s * (46.3 + 0.18), WIN, C.glassTint, 205, true)
    end

    -- ---------------------------------------------------------------- stripes (blue + thin gold), following the real outline
    local BLUE, GOLD = C.blue, { 232, 182, 56 }
    Stripe(decor, { { 141, 59.4, 1.5 }, { 112, 71.2, 1.5 }, { 94, 78.8, 1.45 }, { -26, 78.8, 1.45 } }, BLUE, 0.14)
    Stripe(decor, { { 141, 56.4, 0.4 }, { 112, 68.0, 0.4 }, { 94, 75.6, 0.38 }, { -26, 75.6, 0.38 } }, GOLD, 0.16)

    -- ---------------------------------------------------------------- front end: grille, emblem, bumper, bull bar, lights
    RBox(trim, 0, 151.7, 44.5, 24.0, 1.6, 21.5, BLACK, { p = 0.15 })
    for _, gx in ipairs({ -12, 0, 12 }) do RBox(trim, gx, 152.7, 43, 0.9, 0.5, 18.5, { 104, 106, 116 }, { p = 0.3, flat = true, segU = 4, segV = 4 }) end
    for k = 0, 5 do RBox(trim, 0, 152.5, 29 + k * 6.0, 23.0, 0.4, 0.5, { 44, 46, 52 }, { p = 0.3, flat = true, segU = 4, segV = 4 }) end
    RBox(trim, 0, 152.9, 62.4, 4.8, 0.45, 3.3, ALU, { p = 0.5, flat = true })
    RBox(trim, 0, 153.2, 62.4, 3.9, 0.4, 2.5, RED_OVAL, { p = 0.5, flat = true })
    RBox(trim, 0, 148.2, 20.0, 40.5, 5.2, 7.6, BLACK, { p = 0.28 })                                   -- bumper
    for _, s in ipairs({ 1, -1 }) do
        RBox(trim, s * 37.4, 143.8, 20.0, 6.6, 4.4, 7.6, BLACK, { p = 0.28, yaw = -s * 30 })
        -- headlight (swept clear lens), turn signal, side marker
        RBox(lamp, s * 33.0, 149.2, 41.0, 6.8, 1.0, 3.3, CLEAR, { p = 0.3, flat = true, yaw = -s * 14 })
        RBox(lamp, s * 41.0, 144.6, 37.0, 2.0, 2.6, 1.7, AMBER, { p = 0.3, flat = true })
        WallPanel(lamp, s, s * (HW(131) + 0.12), 130.4, 131.8, 33.5, 40, AMBER, true)
        -- side vent behind the badge + oval side badge
        WallPanel(decor, s, s * (HW(108) + 0.10), 102, 114, 53, 61, C.gasket, true)
        for k = 0, 3 do WallPanel(decor, s, s * (HW(108) + 0.16), 103, 113, 54.2 + k * 1.9, 54.9 + k * 1.9, { 60, 62, 70 }, true) end
        RBox(trim, s * (HW(121) + 0.18), 121, 58.6, 0.22, 5.2, 3.3, ALU, { p = 0.5, flat = true })
        RBox(trim, s * (HW(121) + 0.30), 121, 58.6, 0.22, 4.3, 2.5, RED_OVAL, { p = 0.5, flat = true })
        -- fender wheel-arch trim ring (dark rubber lip)
    end
    RBox(trim, -13.0, 153.6, 20.5, 6.2, 0.5, 3.0, C.plate, { p = 0.3, flat = true })                   -- plate
    BullBar(trim, 157.6, 36, 23, 55, 1.9, 9.5, 22)

    -- ---------------------------------------------------------------- cab details
    Seam(decor, 91, CAB_FLOOR + 3, 89.5)
    Seam(decor, 50.6, CAB_FLOOR + 3, 112)
    for _, s in ipairs({ 1, -1 }) do
        -- door handle + amber reflector strip on the door front
        RBox(trim, s * (46.3 + 0.55), 55.0, 54.0, 0.6, 3.6, 0.8, ALU_D, { p = 0.3, segU = 6, segV = 4 })
        WallPanel(lamp, s, s * (46.3 + 0.12), 86.6, 88.2, 48.5, 57, AMBER, true)
        -- cab skirt (dark band + amber markers along the lower edge)
        WallPanel(decor, s, s * (46.3 + 0.11), -26, 90, 47.6, 50.2, C.gasket, true)
        for _, my in ipairs({ 80, 62, 44, 26, 8, -10, -24 }) do
            RBox(lamp, s * (46.3 + 0.35), my, 48.9, 0.45, 1.7, 0.75, AMBER, { p = 0.4, flat = true, segU = 6, segV = 4 })
        end
        -- mirrors: white housing on black arms; round spotlight on the A-pillar
        RBox(trim, s * 50.9, 85.6, 83.5, 4.7, 0.9, 0.9, BLACK, { p = 0.35 })
        RBox(trim, s * 50.9, 86.6, 76.6, 4.7, 0.9, 0.9, BLACK, { p = 0.35 })
        RBox(paint, s * 57.2, 81.6, 89.5, 1.9, 4.6, 10.8, WHITE, { p = 0.22 })
        RBox(trim, s * 49.0, 94.6, 90.0, 3.2, 3.2, 3.2, BLACK, { p = 0.9, segU = 10, segV = 8 })
        RBox(lamp, s * 49.0, 97.2, 90.0, 2.3, 0.5, 2.3, { 214, 222, 234 }, { p = 0.9, flat = true, segU = 10, segV = 6 })
    end
    -- sun visor with amber clearance lights
    RBox(paint, 0, 84.8, 120.9, 45.8, 5.4, 1.8, WHITE, { p = 0.2, pitch = -4 })
    for _, lx in ipairs({ -38, -19, 0, 19, 38 }) do RBox(lamp, lx, 90.1, 120.7, 2.7, 0.7, 1.1, AMBER, { p = 0.4, flat = true, segU = 6, segV = 4 }) end
    -- roof light bar + antennas
    SemiLightBar(B, 66, 123.1, 25)
    for _, a in ipairs({ { -38, 60, 26 }, { 36, 62, 26 }, { 20, -12, 22 } }) do
        local zt = (a[2] > 40) and 123.0 or 146.5
        RBox(trim, a[1], a[2], zt + a[3], 0.3, 0.3, a[3], INK, { p = 0.3, segU = 5, segV = 4 })
        RBox(trim, a[1], a[2], zt + 0.8, 1.5, 1.5, 0.9, INK, { p = 0.5, segU = 6, segV = 4 })
    end
    -- rear corner trim strips (dark) + rear face details
    for _, s in ipairs({ 1, -1 }) do RBox(trim, s * 42.5, -31.2, 96, 2.8, 1.3, 46, { 36, 38, 44 }, { p = 0.2 }) end
    RBox(decor, 0, -32.7, 80, 18, 0.2, 26, { 214, 218, 226 }, { p = 0.2, flat = true, segU = 6, segV = 4 })

    -- ---------------------------------------------------------------- interior: dash, seats, floor
    RBox(trim, 0, 86.0, 82.5, 43, 8.0, 3.4, INK, { p = 0.2 })
    RBox(trim, 0, 55.0, 46.3, 42, 38, 0.5, { 44, 46, 52 }, { p = 0.15 })
    for _, sx in ipairs({ -21, 21 }) do
        RBox(trim, sx, 53.5, 58.5, 9, 9, 2.6, { 40, 42, 48 }, { p = 0.3 })
        RBox(trim, sx, 44.5, 70.5, 9, 2.0, 11.5, { 46, 48, 56 }, { p = 0.3 })
    end
    M.Yield()

    -- ---------------------------------------------------------------- chassis: frame rails, fifth wheel, fenders, flaps, tanks, steps
    for _, s in ipairs({ 1, -1 }) do
        RBox(trim, s * 17.5, 4, 39.5, 3.2, 128, 5.0, BLACK, { p = 0.15 })                                -- frame rail (behind the front axle)
        RBox(trim, s * 17.5, 123, 36.5, 3.2, 28, 4.2, BLACK, { p = 0.15 })                               -- front rail stub
        RBox(trim, s * 37.0, -55, 45.6, 14.0, 19.0, 1.7, GREY_D, { p = 0.5 })                              -- rear fenders (over the duals)
        RBox(trim, s * 37.0, -101, 45.6, 14.0, 19.0, 1.7, GREY_D, { p = 0.5 })
        RBox(trim, s * 37.0, -37.0, 43.0, 14.0, 1.0, 5.0, GREY_D, { p = 0.4 })
        RBox(trim, s * 40.8, -124.0, 30.0, 12.5, 0.8, 13.5, BLACK, { p = 0.2 })                           -- mud flap
        RBox(lamp, s * 31.0, -125.4, 36.0, 3.2, 0.8, 4.0, { 160, 22, 26 }, { p = 0.3, flat = true })      -- tail lamp
        -- polished fuel tank + straps
        local tx = s * 37.5
        YTube(trim, tx, 33.0, { { -24, 0 }, { -23.5, 6.0 }, { -22.6, 9.6 }, { -21.4, 11.1 }, { -19.6, 11.5 }, { 25.6, 11.5 }, { 27.4, 11.1 },
                                { 28.6, 9.6 }, { 29.5, 6.0 }, { 30, 0 } }, ALU, 26)
        for _, by in ipairs({ -10, 15 }) do
            YTube(trim, tx, 33.0, { { by - 0.8, 11.5 }, { by - 0.8, 11.9 }, { by + 0.8, 11.9 }, { by + 0.8, 11.5 } }, ALU_D, 26)
        end
        -- aluminium battery box with two diamond-plate steps
        RBox(trim, s * 41.0, 57.5, 30.2, 7.2, 21.5, 6.2, { 186, 190, 198 }, { p = 0.12 })
        RBox(trim, s * 42.5, 57.5, 37.0, 8.4, 21.7, 0.5, { 168, 172, 180 }, { p = 0.15 })
        RBox(trim, s * 42.5, 57.5, 22.0, 8.2, 21.0, 0.7, { 168, 172, 180 }, { p = 0.15 })
        for k = 0, 5 do RBox(trim, s * 42.5, 40 + k * 6.5, 37.5, 7.0, 0.5, 0.18, { 120, 124, 132 }, { p = 0.2, flat = true }) end
    end
    RBox(trim, 0, -62, 47.0, 17, 17, 2.6, { 62, 64, 70 }, { p = 0.4 })                                    -- fifth wheel
    RBox(trim, 0, -62, 44.2, 22, 27, 1.4, BLACK, { p = 0.2 })
    RBox(trim, 0, 20, 34, 42, 2.5, 3.0, BLACK, { p = 0.2 })                                               -- cross-members
    RBox(trim, 0, -118, 32, 40, 2.5, 3.2, BLACK, { p = 0.2 })
    M.Yield()
end

M.Specs.semi = SPEC
M.VARIANT_TO_TYPE.semi_tractor = "semi"
