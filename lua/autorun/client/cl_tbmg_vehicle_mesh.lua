--[[===========================================================================
    TBMG Vehicle Bodies — sculpted meshes (client only)
    ---------------------------------------------------------------------------
    Replaces the old stack-of-stretched-cubes vehicle bodies with real lofted
    car shells:
      • One continuous body shell per vehicle type: rounded nose/tail, hood,
        windshield, roof, tumblehome, door sills, true wheel arches with dark
        liners, window openings (translucent tinted glass + black gaskets).
      • Everything that sits ON the body (stripes, door seams, handles, text and
        badge anchors) is computed from the same body outline, so nothing can
        ever float in mid-air.
      • Paint layer is tinted per vehicle at draw time (civilian colors, police
        white, SWAT black ...); trim / lights / glass keep their own colors.

    Local vehicle space (same as models/buggy.mdl):  +X right, +Y nose, +Z up.

    TBMG_VEHMESH.Get(variant)  -> built model or nil (builds in the background)
    TBMG_VEHMESH.Draw(ent, vm, variant, r, g, b, sirenOn)
    TBMG_VEHMESH.Spec(variant) -> dimension table used by the livery code
===========================================================================--]]

if not CLIENT then return end

TBMG_VEHMESH = TBMG_VEHMESH or {}
local M = TBMG_VEHMESH

local sqrt, abs, min, max = math.sqrt, math.abs, math.min, math.max
local sin, cos, pi, floor, atan2 = math.sin, math.cos, math.pi, math.floor, math.atan2

-- ============================================================================
-- SMALL HELPERS
-- ============================================================================
local function Clamp01(t) if t < 0 then return 0 elseif t > 1 then return 1 end return t end
local function Lerp(a, b, t) return a + (b - a) * t end
local function Smooth(t) t = Clamp01(t) return t * t * (3 - 2 * t) end
local function Norm3(x, y, z)
    local l = sqrt(x * x + y * y + z * z)
    if l < 1e-9 then return 0, 0, 1 end
    return x / l, y / l, z / l
end
local function Cross(ax, ay, az, bx, by, bz) return ay * bz - az * by, az * bx - ax * bz, ax * by - ay * bx end
local function SPow(v, e) if v < 0 then return -((-v) ^ e) end return v ^ e end

-- Piecewise-linear lookup; tbl = { {key, value}, ... } sorted by ascending key
local function Curve(tbl, k)
    if k <= tbl[1][1] then return tbl[1][2] end
    for i = 2, #tbl do
        local a, b = tbl[i - 1], tbl[i]
        if k <= b[1] then return a[2] + (b[2] - a[2]) * ((k - a[1]) / (b[1] - a[1])) end
    end
    return tbl[#tbl][2]
end

function M.Yield()
    local co = M._co
    if co and coroutine.running() == co and SysTime() > (M._deadline or 0) then coroutine.yield() end
end

-- ============================================================================
-- COLORS
-- ============================================================================
local C = {
    white = { 255, 255, 255 }, ink = { 18, 20, 24 }, black = { 28, 30, 34 }, steel = { 150, 154, 162 },
    chrome = { 196, 200, 208 }, glassTint = { 22, 30, 42 }, gasket = { 14, 15, 18 }, liner = { 38, 40, 46 }, linerTop = { 58, 60, 66 },
    headlight = { 238, 244, 255 }, tail = { 190, 24, 28 }, amber = { 246, 158, 24 },
    blue = { 14, 82, 198 }, gold = { 236, 194, 62 }, red = { 214, 24, 30 },
    swatBlue = { 34, 140, 255 }, plush = { 250, 158, 198 }, plate = { 226, 226, 214 },
}

-- ============================================================================
-- MESH BUFFERS  (vertex = { x,y,z, nx,ny,nz, r,g,b,a })
-- ============================================================================
local LX, LY, LZ = Norm3(0.18, 0.10, 1.0)

-- Baked soft shading: mostly sky-lit (so heading changes don't swing the look), darker underneath
local function Shade(col, nx, ny, nz, ao)
    local d = max(0, nx * LX + ny * LY + nz * LZ)
    local mul = (0.60 + 0.40 * d ^ 0.8) * (ao or 1)
    if nz < -0.25 then mul = mul * 0.78 end
    return min(255, col[1] * mul), min(255, col[2] * mul), min(255, col[3] * mul)
end

local function V(x, y, z, nx, ny, nz, col, a, flat)
    local r, g, b
    if flat then r, g, b = col[1], col[2], col[3] else r, g, b = Shade(col, nx, ny, nz) end
    return { x, y, z, nx, ny, nz, floor(r), floor(g), floor(b), a or 255 }
end

local function Tri(buf, a, b, c) local n = #buf buf[n + 1], buf[n + 2], buf[n + 3] = a, b, c end
local function Quad(buf, a, b, c, d) Tri(buf, a, b, c) Tri(buf, a, c, d) end

local function Compile(buf)
    local list, total, i = {}, #buf, 1
    while i <= total do
        local cnt = min(30000, total - i + 1)
        local m = Mesh()
        mesh.Begin(m, MATERIAL_TRIANGLES, floor(cnt / 3))
        for k = i, i + cnt - 1 do
            local v = buf[k]
            mesh.Position(Vector(v[1], v[2], v[3]))
            mesh.Normal(Vector(v[4], v[5], v[6]))
            mesh.TexCoord(0, 0, 0)
            mesh.Color(v[7], v[8], v[9], v[10])
            mesh.AdvanceVertex()
        end
        mesh.End()
        list[#list + 1] = m
        i = i + cnt
        M.Yield()
    end
    return list
end

-- Rounded box (superellipsoid). opts: p (roundness 0.18 boxy .. 1 ellipsoid), pitch (deg about X), flat (unshaded)
local function RBox(buf, cx, cy, cz, hx, hy, hz, col, opts)
    opts = opts or {}
    local p = opts.p or 0.22
    local pitch = math.rad(opts.pitch or 0)
    local cpch, spch = cos(pitch), sin(pitch)
    local segU, segV = opts.segU or 10, opts.segV or 7
    local G = {}
    for iv = 0, segV do
        local ph = (iv / segV - 0.5) * pi
        local cp, sp = cos(ph), sin(ph)
        G[iv] = {}
        for iu = 0, segU do
            local th = (iu / segU) * pi * 2
            local ct, st = cos(th), sin(th)
            local x = hx * SPow(cp, p) * SPow(ct, p)
            local y = hy * SPow(cp, p) * SPow(st, p)
            local z = hz * SPow(sp, p)
            local nx = SPow(cp, 2 - p) * SPow(ct, 2 - p) / hx
            local ny = SPow(cp, 2 - p) * SPow(st, 2 - p) / hy
            local nz = SPow(sp, 2 - p) / hz
            nx, ny, nz = Norm3(nx, ny, nz)
            -- pitch rotation about the X axis through the box center
            local y2, z2 = y * cpch - z * spch, y * spch + z * cpch
            local ny2, nz2 = ny * cpch - nz * spch, ny * spch + nz * cpch
            G[iv][iu] = V(cx + x, cy + y2, cz + z2, nx, ny2, nz2, col, opts.a, opts.flat)
        end
    end
    for iv = 0, segV - 1 do
        for iu = 0, segU - 1 do
            Quad(buf, G[iv][iu], G[iv][iu + 1], G[iv + 1][iu + 1], G[iv + 1][iu])
        end
    end
end

-- Thin flat panel on a vertical wall (x = const), facing outward side s (+1 right / -1 left)
local function WallPanel(buf, s, x, y0, y1, z0, z1, col, flat)
    local nx = s
    local a, b, c, d = V(x, y0, z0, nx, 0, 0, col, 255, flat), V(x, y1, z0, nx, 0, 0, col, 255, flat),
                       V(x, y1, z1, nx, 0, 0, col, 255, flat), V(x, y0, z1, nx, 0, 0, col, 255, flat)
    if s > 0 then Quad(buf, a, b, c, d) else Quad(buf, a, d, c, b) end
end

-- ============================================================================
-- BODY SPECIFICATIONS (entity space)
-- ============================================================================
local SPECS = {}

local function Finish(sp)
    -- derive arch liner depth from the wheel/tire geometry
    for _, w in ipairs(sp.wheels) do
        w.inX = max(sp.hw - (w.x - sp.tireHalf) + 0.4, 6)
    end
    return sp
end

SPECS.sedan = Finish({
    key = "sedan", y0 = -106, y1 = 106, hw = 42.4, z0 = 15.5, rsSlab = 4.2, crown = 1.4, tireHalf = 4.7,
    deck = { { -106, 46.6 }, { -100, 49.6 }, { -86, 50.4 }, { -62, 50.2 }, { -56, 48.5 }, { -40, 46.5 }, { 30, 46.0 }, { 50, 46.2 }, { 80, 45.6 }, { 98, 43.8 }, { 106, 40.5 } },
    cab = { yWB = 30, yWT = 3, yRT = -30, yRB = -56, roof = 70.0, cwT = 31, rr = 6.5, pFrac = 0.45 },
    sideWin = { { -9, 19 }, { -45, -13 } },
    wheels = { { x = 36.5, y = 64, z = 16.0, R = 19.0 }, { x = 36.5, y = -64, z = 16.0, R = 19.0 } },
    decalZ = 33.5, doorY0 = 22, seams = { 22, -10, -45 }, stripeZ = 38.3, lowStripeZ = 23.6,
    handleZ = 41, handleY = { 4, -26 }, mirror = { y = 20, z = 52 },
    lightY = -14, headZ = 34, tailZ = 36, bumperZ = 23.5, grilleZ = 33,
})

SPECS.suv = Finish({
    key = "suv", y0 = -106, y1 = 106, hw = 44.7, z0 = 18, rsSlab = 4.6, crown = 1.4, tireHalf = 5.0,
    deck = { { -106, 50.0 }, { -100, 55.0 }, { -40, 55.4 }, { 30, 55.4 }, { 62, 54.8 }, { 84, 52.5 }, { 98, 46.5 }, { 106, 41.0 } },
    cab = { yWB = 32, yWT = 6, yRT = -88, yRB = -100, roof = 80.0, cwT = 33.5, rr = 7, pFrac = 0.45 },
    sideWin = { { -12, 24 }, { -53, -17 }, { -93, -57 } },
    wheels = { { x = 39.2, y = 64, z = 17.5, R = 20.4 }, { x = 39.2, y = -64, z = 17.5, R = 20.4 } },
    decalZ = 38.0, doorY0 = 24, seams = { 24, -14, -54 }, stripeZ = 43.0, lowStripeZ = 26.0,
    handleZ = 48.5, handleY = { 4, -34 }, mirror = { y = 22, z = 60 },
    lightY = -4, headZ = 42, tailZ = 49, bumperZ = 27, grilleZ = 40,
})

-- Van-family generator: cab ahead of a tall cargo box.  o = overrides
local function MakeVan(o)
    local hw = o.hw or 45
    local box = o.boxRoof or 88
    local belt = o.belt or 52
    local by = o.boxY or -9
    return Finish({
        key = o.key, y0 = -108, y1 = o.y1 or 106, hw = hw, z0 = o.z0 or 17, rsSlab = o.rsSlab or 6, crown = 1.2,
        tireHalf = o.tireHalf or 4.9, roofCab = o.roofCab or box, boxY = by, boxRoof = box, belt = belt,
        deck = { { -108, box - 1 }, { by - 2, box - 1 }, { by, belt }, { 50, belt }, { o.yWB or 60, o.hoodTop or 51.5 }, { 84, (o.hoodTop or 51.5) - 1.5 }, { 100, (o.hoodTop or 51.5) - 5 }, { o.y1 or 106, (o.hoodTop or 51.5) - 9 } },
        cab = { yWB = o.yWB or 60, yWT = o.yWT or 38, yRT = -104, yRB = -108, roof = o.roofCab or box, cwT = hw - (o.roofInset or 9), rr = o.rr or 7, pFrac = o.pFrac or 0.40 },
        sideWin = o.sideWin or { { -6, 46 } },
        wheels = { { x = o.wX or 39.2, y = 66, z = o.wZ or 17, R = o.archR or 19.6 }, { x = o.wX or 39.2, y = -68, z = o.wZ or 17, R = o.archR or 19.6 } },
        decalZ = o.decalZ or 40.5, stripeZ = o.stripeZ or 54, lowStripeZ = o.lowStripeZ or 29, seams = o.seams or { 46, -8 },
        handleZ = 50, handleY = { 14 }, mirror = { y = 52, z = 62 }, lightY = o.lightY or 32, headZ = 38, tailZ = 46, bumperZ = 22, grilleZ = 34,
        hoodTop = o.hoodTop or 51.5,
    })
end

SPECS.van      = MakeVan({ key = "van" })
SPECS.coroner  = MakeVan({ key = "coroner" })
SPECS.police_van = MakeVan({ key = "police_van" })
SPECS.ambulance = MakeVan({ key = "ambulance", boxRoof = 96, roofCab = 87, hw = 45, stripeZ = 44, lowStripeZ = 34.5, lightY = 32, decalZ = 62, yWT = 40, boxY = -9 })
SPECS.fire = MakeVan({ key = "fire", boxRoof = 94, roofCab = 88, hw = 46, tireHalf = 5.4, wX = 39.2, wZ = 18.8, archR = 21.8, z0 = 18, boxY = -6,
    stripeZ = 45, lowStripeZ = 41, decalZ = 66, yWT = 40, hoodTop = 53 })
SPECS.swat = MakeVan({ key = "swat", hw = 46, boxRoof = 92, roofCab = 90, belt = 62, hoodTop = 60, yWB = 50, yWT = 38, z0 = 22, rsSlab = 5,
    tireHalf = 5.4, wX = 39.2, wZ = 18.8, archR = 21.8, roofInset = 11, pillar = 14, sideWin = { { 2, 40 } }, decalZ = 46, stripeZ = 54, lowStripeZ = 30, boxY = -14, rr = 5, pFrac = 0.78 })

local VARIANT_TO_TYPE = {
    police = "sedan", crown_vic = "sedan", interceptor = "sedan", pink_interceptor = "sedan", parking_enforce = "sedan",
    suspect = "sedan", civilian = "sedan", foot_explorer = "suv",
    van = "van", police_van = "police_van", coroner_van = "coroner", ambulance = "ambulance", fire_truck = "fire", swat_van = "swat",
}

SPECS.sedan.dec = { scale = 0.125, z = 33.5, shieldY = 13, shieldS = 15, shieldZ = 33.5, mcpdY = -12, stackY = -37, fenderY = 52, fenderZ = 38, hoodY = 80, rearZ = 39 }
SPECS.suv.dec = { scale = 0.135, z = 37, shieldY = 12, shieldS = 16, shieldZ = 37, mcpdY = -10, stackY = -32, fenderY = 54, fenderZ = 44, hoodY = 78, rearZ = 50 }
SPECS.police_van.dec = { scale = 0.145, z = 44, shieldY = 13, shieldS = 16, shieldZ = 41, mcpdY = -36, stackY = -82, hoodY = 84, rearZ = 60 }
SPECS.swat.dec = { scale = 0.145, z = 56, shieldY = 13, shieldS = 16, shieldZ = 50, mcpdY = -40, stackY = -76, hoodY = 86, rearZ = 62 }
SPECS.ambulance.dec = { scale = 0.145, z = 66, crossY = -30, crossZ = 66, crossS = 20, textY = -72, textZ = 70, subZ = 62, hoodY = 84, rearZ = 66 }
SPECS.fire.dec = { scale = 0.12, z = 76, titleY = -52, titleZ = 83, subZ = 77, hoodY = 84, rearZ = 66 }
SPECS.coroner.dec = { scale = 0.135, z = 64, shieldY = -30, shieldS = 16, shieldZ = 66, textY = -72, textZ = 70, subZ = 62, hoodY = 84, rearZ = 60 }
SPECS.van.dec = { scale = 0.135, z = 50, hoodY = 84, rearZ = 60 }

function M.Spec(variant)
    local t = VARIANT_TO_TYPE[variant]
    return t and SPECS[t] or nil
end

-- ============================================================================
-- OUTLINE (cross-section at a station) — constant topology so stations loft cleanly
-- ============================================================================
local N_A, N_B, N_C, N_D, N_E, N_F, N_G = 3, 3, 6, 4, 8, 4, 4
local SEG_A, SEG_B, SEG_C, SEG_D, SEG_E, SEG_F, SEG_G = 1, 2, 3, 4, 5, 6, 7

-- Plan-view taper (rounded nose/tail) and bottom lift near the ends
local function EndFactor(sp, y)
    local d = min(sp.y1 - y, y - sp.y0)
    if d >= 22 then return 0 end
    return (1 - d / 22) ^ 2.0
end

-- Station metadata (belt line, roof height, arch cut...)
local function Meta(sp, y)
    local m = {}
    local f = EndFactor(sp, y)
    m.hw = sp.hw * (1 - 0.30 * f)
    m.z0 = sp.z0 + 5.5 * f
    m.belt = Curve(sp.deck, y)
    local c = sp.cab
    local k = 0
    if y < c.yWB and y > c.yRB then
        if y > c.yWT then k = (c.yWB - y) / (c.yWB - c.yWT)
        elseif y < c.yRT then k = (y - c.yRB) / (c.yRT - c.yRB)
        else k = 1 end
    end
    m.cabK = Smooth(k * 1.0) * 0.0 + k          -- linear windshield / rear window slope
    m.T = m.belt + (c.roof - m.belt) * m.cabK
    if m.T < m.belt then m.T = m.belt end
    m.Tc = m.T + sp.crown
    m.rs = Lerp(sp.rsSlab, 2.5, m.cabK)
    m.rr = Lerp(1.6, c.rr, m.cabK)
    m.cwT = Lerp(m.hw * 0.52, min(c.cwT, m.hw - 6), m.cabK)
    -- wheel arch
    m.zA = nil
    m.archIn = 0
    for _, w in ipairs(sp.wheels) do
        local d = abs(y - w.y)
        if d < w.R then
            local za = w.z + sqrt(w.R * w.R - d * d)
            if not m.zA or za > m.zA then m.zA, m.archIn = za, w.inX end
        end
    end
    return m
end
M.Meta = Meta

local function Outline(sp, y)
    local m = Meta(sp, y)
    local X, Z, SEG, FR = {}, {}, {}, {}
    local function add(x, z, seg, fr) local n = #X + 1 X[n], Z[n], SEG[n], FR[n] = x, z, seg, fr or 0 end
    local hw, z0, belt, rs, rb = m.hw, m.z0, m.belt, m.rs, 3.5
    local arch = m.zA ~= nil
    local ai = arch and m.archIn or 0
    -- A: underside (center -> corner)
    for k = 0, N_A - 1 do add((hw - rb - ai * 0) * k / (N_A - 1), z0, SEG_A) end
    X[N_A] = hw - rb - (arch and ai or 0)
    for k = 1, N_A - 1 do X[k] = (hw - rb - (arch and ai or 0)) * (k - 1) / (N_A - 1) end
    -- B: lower corner arc
    for k = 1, N_B do
        local a = -pi / 2 + (k / N_B) * (pi / 2)
        add(hw - rb - (arch and ai or 0) + rb * cos(a), z0 + rb + rb * sin(a), SEG_B, k / N_B)
    end
    -- C: side wall (with wheel-arch ledge)
    local zLo, zHi = z0 + rb, belt - rs
    local zA = arch and max(zLo + 2, min(m.zA, zHi - 3)) or (zLo + zHi) * 0.5
    local xi = hw - (arch and ai or 0)
    add(xi, Lerp(zLo, zA, 1 / 3), SEG_C, 0.0)
    add(xi, Lerp(zLo, zA, 2 / 3), SEG_C, 0.0)
    add(xi, zA, SEG_C, 0.0)
    add(hw, zA, SEG_C, 0.0)
    add(hw, Lerp(zA, zHi, 0.5), SEG_C, 0.0)
    add(hw, zHi, SEG_C, 0.0)
    -- D: shoulder arc (rounded top edge of the side wall)
    for k = 1, N_D do
        local a = (k / N_D) * (pi / 2)
        add(hw - rs + rs * cos(a), zHi + rs * sin(a), SEG_D, k / N_D)
    end
    -- E: glass band / slanted top toward the roof edge
    local px, pz = m.cwT, m.Tc - m.rr
    local sx, sz = hw - rs, belt
    if pz < sz then pz = sz end
    for k = 1, N_E do
        local t = k / N_E
        add(Lerp(sx, px, t), Lerp(sz, pz, t), SEG_E, t)
    end
    -- F: roof-edge arc
    for k = 1, N_F do
        local a = (k / N_F) * (pi / 2)
        add(px - m.rr + m.rr * cos(a), pz + (m.Tc - pz) * sin(a), SEG_F, k / N_F)
    end
    -- G: roof / hood center
    local gx = px - m.rr
    for k = 1, N_G do
        local t = k / N_G
        add(gx * (1 - t), m.Tc, SEG_G, t)
    end
    return X, Z, SEG, FR, m
end

local P_HALF = N_A + N_B + N_C + N_D + N_E + N_F + N_G   -- 32
local RING = 2 * (P_HALF - 1)                           -- 62

-- ============================================================================
-- BODY SHELL
-- ============================================================================
local function GlassVert(sp, y, x, z, seg, fr, m)
    local c = sp.cab
    if seg < SEG_E then return false end
    local ax = abs(x)
    -- side windows (slanted glass band), only where a real greenhouse exists
    if seg == SEG_E and (m.T - m.belt) > 8 and fr > 0.16 then
        for _, span in ipairs(sp.sideWin) do
            if y > span[1] and y < span[2] then return true end
        end
    end
    -- windshield / rear window across the top surface
    if (y > c.yWT + 1.0 and y < c.yWB - 3.0) or (y > c.yRB + 3.0 and y < c.yRT - 1.0) then
        if z > m.belt + 2.5 and (seg > SEG_E or fr >= (c.pFrac or 0.42)) then return true end
    end
    return false
end

local function BuildBody(sp)
    local ys = {}
    local step = 1.25
    local y = sp.y0
    while y < sp.y1 - 0.01 do ys[#ys + 1] = y y = y + step end
    ys[#ys + 1] = sp.y1
    local S = #ys

    local P, SEGS, FRS, METAS = {}, {}, {}, {}
    for s = 1, S do
        local X, Z, SEG, FR, m = Outline(sp, ys[s])
        local row, segr, frr = {}, {}, {}
        for i = 1, P_HALF do row[i] = { X[i], ys[s], Z[i] } segr[i] = SEG[i] frr[i] = FR[i] end
        -- mirror (skip the two center points)
        for i = P_HALF - 1, 2, -1 do
            local k = P_HALF + (P_HALF - i)
            row[k] = { -X[i], ys[s], Z[i] }
            segr[k] = SEG[i]
            frr[k] = FR[i]
        end
        P[s], SEGS[s], FRS[s], METAS[s] = row, segr, frr, m
        if s % 12 == 0 then M.Yield() end
    end

    -- vertex normals from the grid
    local NRM = {}
    for s = 1, S do
        NRM[s] = {}
        local a, b = P[max(s - 1, 1)], P[min(s + 1, S)]
        for i = 1, RING do
            local c, d = P[s][(i % RING) + 1], P[s][((i - 2) % RING) + 1]
            local t1x, t1y, t1z = b[i][1] - a[i][1], b[i][2] - a[i][2], b[i][3] - a[i][3]
            local t2x, t2y, t2z = c[1] - d[1], c[2] - d[2], c[3] - d[3]
            local nx, ny, nz = Cross(t1x, t1y, t1z, t2x, t2y, t2z)
            local pt = P[s][i]
            local zc = (METAS[s].z0 + METAS[s].Tc) * 0.5
            local rx, rz = pt[1], pt[3] - zc
            if nx * rx + nz * rz < 0 then nx, ny, nz = -nx, -ny, -nz end
            if nx * nx + ny * ny + nz * nz < 1e-8 then nx, ny, nz = rx, 0, rz end
            NRM[s][i] = { Norm3(nx, ny, nz) }
        end
        if s % 10 == 0 then M.Yield() end
    end

    -- glass classification (per vertex, per quad)
    local GV = {}
    for s = 1, S do
        GV[s] = {}
        for i = 1, RING do
            local pt = P[s][i]
            GV[s][i] = GlassVert(sp, ys[s], pt[1], pt[3], SEGS[s][i], FRS[s][i], METAS[s])
        end
    end
    local function QuadGlass(s, i)
        local i2 = (i % RING) + 1
        return GV[s][i] and GV[s][i2] and GV[s + 1][i] and GV[s + 1][i2]
    end
    local nearGlass = {}
    for s = 1, S do nearGlass[s] = {} end
    for s = 1, S - 1 do
        for i = 1, RING do
            if QuadGlass(s, i) then
                local i2 = (i % RING) + 1
                nearGlass[s][i], nearGlass[s][i2], nearGlass[s + 1][i], nearGlass[s + 1][i2] = true, true, true, true
            end
        end
    end

    -- vertices
    local PV, GVTX = {}, {}
    for s = 1, S do
        PV[s], GVTX[s] = {}, {}
        for i = 1, RING do
            local pt, n = P[s][i], NRM[s][i]
            local seg = SEGS[s][i]
            local col = C.white
            local ao = 1
            local flat = false
            if seg == SEG_A then
                col, flat = C.ink, true
            elseif METAS[s].zA and (seg == SEG_B or (seg == SEG_C and abs(pt[1]) < METAS[s].hw - 0.3)) then
                col, flat = C.ink, true         -- dark wheel-well liner
            elseif nearGlass[s][i] then
                col, flat = C.gasket, true      -- black window gasket
            end
            PV[s][i] = V(pt[1], pt[2], pt[3], n[1], n[2], n[3], col, 255, flat)
            GVTX[s][i] = V(pt[1], pt[2], pt[3], n[1], n[2], n[3], C.glassTint, 92, false)
        end
        if s % 10 == 0 then M.Yield() end
    end

    local LV = {}
    for s = 1, S do
        LV[s] = {}
        for i = 1, RING do
            local pt, n = P[s][i], NRM[s][i]
            local top = (SEGS[s][i] >= SEG_F) and C.linerTop or C.liner
            LV[s][i] = V(pt[1] - n[1] * 0.9, pt[2] - n[2] * 0.9, pt[3] - n[3] * 0.9, -n[1], -n[2], -n[3], top, 255, true)
        end
        if s % 10 == 0 then M.Yield() end
    end
    local liner = {}
    local paint, glass = {}, {}
    for s = 1, S - 1 do
        for i = 1, RING do
            local i2 = (i % RING) + 1
            if not QuadGlass(s, i) then
                Quad(liner, LV[s][i], LV[s][i2], LV[s + 1][i2], LV[s + 1][i])
            end
            if QuadGlass(s, i) then
                Quad(glass, GVTX[s][i], GVTX[s][i2], GVTX[s + 1][i2], GVTX[s + 1][i])
            else
                Quad(paint, PV[s][i], PV[s][i2], PV[s + 1][i2], PV[s + 1][i])
            end
        end
    end
    -- end caps
    for _, e in ipairs({ { 1, -1 }, { S, 1 } }) do
        local s, sgn = e[1], e[2]
        local mt = METAS[s]
        local cz = (mt.z0 + mt.Tc) * 0.5
        local cv = V(0, ys[s], cz, 0, sgn, 0, C.white, 255, false)
        for i = 1, RING do
            local i2 = (i % RING) + 1
            local a, b = PV[s][i], PV[s][i2]
            local fa = { a[1], a[2], a[3], 0, sgn, 0, a[7], a[8], a[9], 255 }
            local fb = { b[1], b[2], b[3], 0, sgn, 0, b[7], b[8], b[9], 255 }
            if sgn > 0 then Tri(paint, cv, fa, fb) else Tri(paint, cv, fb, fa) end
        end
    end
    return paint, glass, liner
end

-- ============================================================================
-- SURFACE-ATTACHED DECORATION (all derived from the same outline => never floats)
-- ============================================================================

-- is (y,z) on the flat vertical side wall (not in an arch, not on the rounded shoulder)?
local function WallOK(sp, y, z)
    local m = Meta(sp, y)
    local lo = m.z0 + 3.5 + 1.0
    if m.zA then lo = max(lo, m.zA + 1.0) end
    return z >= lo and z <= m.belt - m.rs - 0.6, m
end

-- horizontal ribbon along the side walls at height z (half height h), from ya to yb
local function SideRibbon(buf, sp, ya, yb, z, h, col, lift)
    lift = lift or 0.10
    local y = ya
    while y < yb do
        local y2 = min(y + 2.0, yb)
        local ok1, m1 = WallOK(sp, y, z - h)
        local ok2, m2 = WallOK(sp, y, z + h)
        local ok3, m3 = WallOK(sp, y2, z - h)
        local ok4, m4 = WallOK(sp, y2, z + h)
        if ok1 and ok2 and ok3 and ok4 then
            for _, s in ipairs({ 1, -1 }) do
                local a = V(s * (m1.hw + lift), y, z - h, s, 0, 0, col, 255, true)
                local b = V(s * (m3.hw + lift), y2, z - h, s, 0, 0, col, 255, true)
                local c = V(s * (m4.hw + lift), y2, z + h, s, 0, 0, col, 255, true)
                local d = V(s * (m2.hw + lift), y, z + h, s, 0, 0, col, 255, true)
                if s > 0 then Quad(buf, a, b, c, d) else Quad(buf, a, d, c, b) end
            end
        end
        y = y2
    end
end

-- vertical door seam line at y
local function Seam(buf, sp, y, zlo, zhi)
    local m = Meta(sp, y)
    local zl = max(zlo, m.z0 + 5)
    local zh = min(zhi, m.belt - m.rs - 0.4)
    for _, s in ipairs({ 1, -1 }) do
        WallPanel(buf, s, s * (m.hw + 0.09), y - 0.22, y + 0.22, zl, zh, C.gasket, true)
    end
end

local function Handle(buf, sp, y, z, col)
    local m = Meta(sp, y)
    for _, s in ipairs({ 1, -1 }) do
        RBox(buf, s * (m.hw + 0.5), y, z, 0.6, 3.4, 0.8, col, { p = 0.3, segU = 6, segV = 4 })
    end
end

-- Top-surface height at station y (center of hood / roof / trunk)
function M.TopZ(sp, y) return Meta(sp, y).Tc end

-- ============================================================================
-- ACCESSORIES
-- ============================================================================
local function Mirrors(buf, sp, col)
    local mm = sp.mirror
    local m = Meta(sp, mm.y)
    for _, s in ipairs({ 1, -1 }) do
        RBox(buf, s * (m.hw + 2.6), mm.y, mm.z, 2.2, 2.6, 3.6, col, { p = 0.4 })
        RBox(buf, s * (m.hw + 0.7), mm.y, mm.z - 1.2, 1.4, 1.2, 0.8, col, { p = 0.4, segU = 6, segV = 4 })
    end
end

local function Lamps(buf, sp, v, tailCol)
    local y1, y0 = sp.y1 + 0.2, sp.y0 - 0.2
    local hx = (sp.key == "sedan") and 6.0 or 5.6
    local hz = (sp.key == "sedan") and 3.0 or 3.4
    local hxs = sp.hw * 0.64
    for _, s in ipairs({ 1, -1 }) do
        RBox(buf, s * hxs, y1, sp.headZ, hx, 1.6, hz, C.headlight, { p = 0.3, flat = true })
        RBox(buf, s * (hxs + (hx + 3.2)), y1 + 0.2, sp.headZ - 0.6, 2.4, 1.4, 1.8, C.amber, { p = 0.3, flat = true })
        RBox(buf, s * (sp.hw * 0.62), y0, sp.tailZ, 6.4, 1.5, hz + 0.2, tailCol or C.tail, { p = 0.3, flat = true })
    end
    RBox(buf, 0, y0 - 0.15, sp.tailZ - 8.5, 6.4, 0.5, 2.6, C.plate, { p = 0.3, flat = true })
end

local function Grille(buf, sp, wide, col)
    local y1 = sp.y1 + 0.1
    RBox(buf, 0, y1, sp.grilleZ, wide, 1.4, 3.8, col or C.ink, { p = 0.25, flat = true })
    for k = -1, 1 do
        RBox(buf, 0, y1 + 0.9, sp.grilleZ + k * 2.2, wide * 0.92, 0.35, 0.28, C.steel, { p = 0.3, flat = true, segU = 6, segV = 4 })
    end
end

local function Bumpers(paintBuf, trimBuf, sp, paintFront, trimCol)
    local hwB = sp.hw * 0.90
    local z = sp.bumperZ
    -- front: slim lip + lower splitter; rear: wide bar
    RBox(paintBuf, 0, sp.y1 - 3.2, z, hwB, 4.0, 4.2, C.white, { p = 0.28 })
    RBox(paintBuf, 0, sp.y0 + 3.2, z, hwB, 3.8, 4.2, C.white, { p = 0.28 })
    RBox(trimBuf, 0, sp.y1 - 3.4, z - 5.2, hwB * 0.86, 3.0, 1.2, trimCol or C.ink, { p = 0.3 })
    RBox(trimBuf, 0, sp.y0 + 3.4, z - 5.2, hwB * 0.86, 3.0, 1.2, trimCol or C.ink, { p = 0.3 })
end

local function PushBar(buf, sp, z)
    local y = sp.y1 + 3
    for _, s in ipairs({ 1, -1 }) do
        RBox(buf, s * sp.hw * 0.34, y, z, 1.3, 1.5, 7.0, C.black, { p = 0.3 })
    end
    RBox(buf, 0, y + 0.8, z + 6.2, sp.hw * 0.36, 1.5, 1.2, C.black, { p = 0.3 })
    RBox(buf, 0, y + 0.8, z - 6.2, sp.hw * 0.36, 1.5, 1.2, C.black, { p = 0.3 })
end

-- Light bar: returns three buffers (left / center / right) so each can flash on its own
local function LightBar(bufs, base, sp, y, halfW, col)
    local z = M.TopZ(sp, y)
    bufs.lb = { y = y, z = z + 3.0, hx = halfW * 0.5 }
    RBox(base, 0, y, z + 1.0, halfW, 4.4, 1.2, C.ink, { p = 0.3 })
    local domeZ = z + 2.9
    RBox(bufs.L, -halfW * 0.5, y, domeZ, halfW * 0.46, 3.8, 1.9, col.L, { p = 0.5, flat = true })
    RBox(bufs.C, 0, y, domeZ, halfW * 0.14, 3.8, 1.9, col.C or C.white, { p = 0.5, flat = true })
    RBox(bufs.R, halfW * 0.5, y, domeZ, halfW * 0.46, 3.8, 1.9, col.R, { p = 0.5, flat = true })
end

local function Antenna(buf, sp, x, y)
    local z = M.TopZ(sp, y)
    RBox(buf, x, y, z + 7, 0.28, 0.28, 8.0, C.ink, { p = 0.3, segU = 5, segV = 4 })
    RBox(buf, x, y, z + 0.4, 1.1, 1.1, 0.7, C.ink, { p = 0.4, segU = 6, segV = 4 })
end

-- ============================================================================
-- VARIANT BUILD
-- ============================================================================
local function NewBufs() return { paint = {}, glass = {}, liner = {}, trim = {}, decor = {}, lamp = {}, L = {}, C = {}, R = {}, strobeA = {}, strobeB = {} } end

local function BuildVariant(variant)
    local typ = VARIANT_TO_TYPE[variant]
    local sp = SPECS[typ]
    local B = NewBufs()
    B.paint, B.glass, B.liner = BuildBody(sp)
    M.Yield()

    local isCop = (variant == "police" or variant == "crown_vic" or variant == "interceptor" or variant == "pink_interceptor"
        or variant == "parking_enforce" or variant == "foot_explorer" or variant == "police_van" or variant == "swat_van")
    local trim, decor = B.trim, B.decor
    local key = sp.key

    -- generic body trim
    Lamps(B.lamp, sp, variant, (variant == "swat_van") and { 120, 14, 16 } or nil)
    Mirrors(trim, sp, isCop and C.black or C.black)
    Bumpers(B.paint, trim, sp, true, C.ink)
    for _, hy in ipairs(sp.handleY) do Handle(trim, sp, hy, sp.handleZ, isCop and C.ink or C.chrome) end
    for _, y in ipairs(sp.seams) do Seam(decor, sp, y, sp.z0 + 6, sp.handleZ + 12) end

    local isSedan = (key == "sedan")
    if isSedan then
        if variant == "crown_vic" or variant == "police" then
            Grille(trim, sp, 17, C.ink)
        elseif variant == "interceptor" or variant == "pink_interceptor" then
            Grille(trim, sp, 21, C.ink)
            RBox(trim, 0, sp.y1 - 2, 16.4, sp.hw * 0.78, 2.4, 0.7, C.ink, { p = 0.3 })    -- chin splitter
        else
            Grille(trim, sp, 17, C.steel)
        end
    elseif key == "suv" then
        Grille(trim, sp, 20, C.ink)
        RBox(trim, 0, sp.y1 - 3, 20.5, sp.hw * 0.62, 2.6, 0.8, C.steel, { p = 0.3 })       -- skid plate
    else
        Grille(trim, sp, (key == "swat") and 26 or 24, C.ink)
    end

    -- ======================= police-family livery + equipment =======================
    local stripeBlue = C.blue
    local stripe2 = (variant == "pink_interceptor") and C.gold or ((variant == "parking_enforce") and C.amber or C.blue)

    if variant == "police" or variant == "crown_vic" or variant == "interceptor" or variant == "pink_interceptor" or variant == "parking_enforce" then
        SideRibbon(decor, sp, -84, 84, sp.stripeZ, 1.25, stripeBlue)
        SideRibbon(decor, sp, -44, 40, sp.lowStripeZ, 1.05, (variant == "parking_enforce") and C.amber or stripeBlue)
        if variant == "pink_interceptor" then
            SideRibbon(decor, sp, -84, 84, sp.stripeZ - 2.6, 0.45, C.gold)
        end
        -- roof light bar
        local colors = { L = { 20, 64, 255 }, R = (variant == "parking_enforce") and { 255, 170, 20 } or { 255, 34, 34 } }
        LightBar(B, trim, sp, sp.lightY, (variant == "crown_vic") and 23 or 21, colors)
        Antenna(trim, sp, 26, -86); Antenna(trim, sp, -26, -88)
        if variant ~= "parking_enforce" then PushBar(trim, sp, sp.bumperZ + 6) end
        -- A-pillar spotlight
        local mt = Meta(sp, 22)
        RBox(trim, -(mt.hw - 1.5), 22, mt.belt + 5.5, 1.6, 2.0, 1.6, C.black, { p = 0.5 })
        if variant == "interceptor" or variant == "pink_interceptor" then
            local pc = (variant == "pink_interceptor") and C.white or C.ink
            local tz = M.TopZ(sp, -92)
            for _, s in ipairs({ 1, -1 }) do RBox(B.paint, s * 24, -94, tz + 2.4, 1.2, 1.4, 3.0, pc, { p = 0.3 }) end
            RBox(B.paint, 0, -95, tz + 5.4, 28, 5.5, 0.9, pc, { p = 0.3, pitch = -6 })
            if variant == "pink_interceptor" then      -- dash plushie (easter egg)
                RBox(trim, -7, 21, 52.5, 2.6, 2.6, 2.6, C.plush, { p = 0.9, flat = true })
            end
        end
    elseif variant == "foot_explorer" then
        SideRibbon(decor, sp, -88, 84, sp.stripeZ, 1.3, stripeBlue)
        SideRibbon(decor, sp, -44, 44, sp.lowStripeZ, 1.1, stripeBlue)
        LightBar(B, trim, sp, sp.lightY, 20, { L = { 20, 64, 255 }, R = { 255, 34, 34 } })
        PushBar(trim, sp, sp.bumperZ + 8)
        local tz = M.TopZ(sp, -60)
        for _, s in ipairs({ 1, -1 }) do
            RBox(trim, s * 24, -42, tz + 0.9, 0.9, 30, 0.9, C.ink, { p = 0.3 })        -- roof rails
        end
    elseif variant == "police_van" then
        SideRibbon(decor, sp, -100, 40, sp.stripeZ, 1.9, stripeBlue)
        SideRibbon(decor, sp, -90, 26, sp.lowStripeZ, 1.8, stripeBlue)
        LightBar(B, trim, sp, sp.lightY, 21, { L = { 20, 64, 255 }, R = { 255, 34, 34 } })
        PushBar(trim, sp, 34)
        Antenna(trim, sp, -26, -20)
    elseif variant == "swat_van" then
        LightBar(B, trim, sp, sp.lightY + 2, 22, { L = { 20, 64, 255 }, R = { 255, 34, 34 } })
        PushBar(trim, sp, 36)
        -- armored gun-slit windows on the troop bay
        for _, y in ipairs({ -30, -62 }) do
            SideRibbon(decor, sp, y - 7, y + 7, 74, 1.7, C.ink, 0.12)
            SideRibbon(decor, sp, y - 3.5, y + 3.5, 62, 1.5, C.black, 0.12)
        end
        -- roof turret cupola + rails
        local tz = M.TopZ(sp, -34)
        RBox(trim, 0, -34, tz + 4, 11, 11, 4.5, C.black, { p = 0.55 })
        RBox(trim, 0, -34, tz + 8.6, 8, 8, 1.6, { 60, 62, 68 }, { p = 0.5 })
        for _, s in ipairs({ 1, -1 }) do RBox(trim, s * 26, -50, tz + 0.9, 0.9, 40, 0.9, C.black, { p = 0.3 }) end
        -- steel running boards
        for _, s in ipairs({ 1, -1 }) do RBox(trim, s * (sp.hw + 1.4), -6, 22, 2.6, 30, 0.8, C.steel, { p = 0.25 }) end
    elseif variant == "ambulance" then
        SideRibbon(decor, sp, -104, -12, sp.stripeZ, 2.4, C.red)
        SideRibbon(decor, sp, -104, -12, sp.lowStripeZ, 0.9, C.red)
        SideRibbon(decor, sp, -104, -12, sp.boxRoof - 12, 1.0, C.red)
        LightBar(B, trim, sp, sp.lightY + 8, 22, { L = { 255, 34, 34 }, R = { 255, 34, 34 }, C = { 255, 255, 255 } })
        for _, y in ipairs({ -100, -18 }) do
            for _, s in ipairs({ 1, -1 }) do RBox(B.strobeA, s * (sp.hw - 1.4), y, sp.boxRoof - 3.4, 0.9, 2.2, 1.5, { 255, 30, 30 }, { p = 0.4, flat = true }) end
        end
        local tz = M.TopZ(sp, -60)
        RBox(trim, 0, -60, tz + 2.2, 9, 7, 2.2, C.white, { p = 0.4 })                    -- roof vent
        RBox(B.paint, 0, sp.y0 + 0.6, 21, sp.hw * 0.9, 3.2, 0.9, { 200, 204, 210 }, { p = 0.3 })   -- step bumper
    elseif variant == "fire_truck" then
        SideRibbon(decor, sp, -104, 60, sp.stripeZ, 1.8, C.white)
        SideRibbon(decor, sp, -104, 60, sp.lowStripeZ, 0.8, C.gold)
        for _, by in ipairs({ -22, -52, -82 }) do
            for _, s in ipairs({ 1, -1 }) do
                local m = Meta(sp, by)
                RBox(decor, s * (m.hw + 0.3), by, 62, 0.35, 12, 11.5, { 178, 182, 190 }, { p = 0.2, flat = true, segU = 6, segV = 4 })
                RBox(decor, s * (m.hw + 0.6), by, 62, 0.25, 10.5, 0.6, { 70, 72, 78 }, { p = 0.2, flat = true, segU = 6, segV = 4 })
            end
        end
        LightBar(B, trim, sp, sp.lightY + 4, 26, { L = { 255, 34, 34 }, R = { 255, 34, 34 }, C = { 255, 255, 255 } })
        local tz = M.TopZ(sp, -50)
        for _, s in ipairs({ 1, -1 }) do RBox(trim, s * 18, -52, tz + 1.2, 1.0, 46, 1.0, C.steel, { p = 0.25 }) end
        for ly = -92, -12, 14 do RBox(trim, 0, ly, tz + 1.2, 18, 0.7, 0.7, C.steel, { p = 0.25 }) end
        RBox(B.paint, 0, sp.y1 + 0.2, 21, sp.hw * 0.95, 4.2, 4.2, { 210, 214, 222 }, { p = 0.28 })   -- chrome bumper
    elseif variant == "coroner_van" then
        SideRibbon(decor, sp, -100, 40, 47, 0.9, C.gold)
        SideRibbon(decor, sp, -90, 26, 28.5, 1.0, { 190, 194, 202 })
        LightBar(B, trim, sp, sp.lightY, 21, { L = { 255, 170, 20 }, R = { 255, 170, 20 }, C = { 255, 255, 255 } })
    end

    -- rear door seams for the vans (swing doors) and tailgate line
    if sp.key ~= "sedan" and sp.key ~= "suv" then
        RBox(decor, 0, sp.y0 - 0.18, (sp.boxRoof + sp.z0) * 0.5 + 4, 0.22, 0.12, (sp.boxRoof - sp.z0) * 0.5 - 8, C.gasket, { p = 0.3, flat = true, segU = 4, segV = 4 })
        for _, s in ipairs({ -1, 1 }) do
            RBox(decor, s * 15.5, sp.y0 - 0.2, sp.boxRoof - 16, 11, 0.1, 5, C.glassTint, { p = 0.25, flat = true, segU = 6, segV = 4 })
        end
    end

    local out = { sp = sp, variant = variant, lb = B.lb }
    for _, k in ipairs({ "paint", "glass", "liner", "trim", "decor", "lamp", "L", "C", "R", "strobeA" }) do
        out[k] = Compile(B[k])
    end
    return out
end

-- ============================================================================
-- BACKGROUND BUILD + CACHE
-- ============================================================================
local CACHE, FAILED, CO = {}, {}, {}

function M.Ready(variant) return CACHE[variant] end

function M.Get(variant)
    if CACHE[variant] then return CACHE[variant] end
    if FAILED[variant] or not VARIANT_TO_TYPE[variant] then return nil end
    local co = CO[variant]
    if not co then
        co = coroutine.create(BuildVariant)
        CO[variant] = co
    end
    M._co = co
    M._deadline = SysTime() + 0.008
    local ok, res = coroutine.resume(co, variant)
    M._co = nil
    if not ok then
        FAILED[variant] = true
        ErrorNoHalt("[Vehicles] mesh build failed for " .. tostring(variant) .. ": " .. tostring(res) .. "\n")
        return nil
    end
    if coroutine.status(co) == "dead" then
        CACHE[variant] = res
        CO[variant] = nil
        return res
    end
    return nil
end

-- ============================================================================
-- DRAW
-- ============================================================================
local PaintMat = CreateMaterial("tbmg_veh_paint_v1", "UnlitGeneric", {
    ["$basetexture"] = "color/white", ["$vertexcolor"] = "1", ["$nocull"] = "1",
})
local GlassMat = CreateMaterial("tbmg_veh_glass_v1", "UnlitGeneric", {
    ["$basetexture"] = "color/white", ["$vertexcolor"] = "1", ["$vertexalpha"] = "1", ["$translucent"] = "1", ["$nocull"] = "1",
})

local function DrawList(list)
    for i = 1, #list do list[i]:Draw() end
end

local function EntityMatrix(ent)
    local m = Matrix()
    m:SetTranslation(ent:GetPos())
    m:SetAngles(ent:GetAngles())
    return m
end

-- Draws the opaque layers (call from the entity's normal draw pass)
function M.Draw(ent, vm, variant, r, g, b, sirenOn)
    local lc = render.GetLightColor(ent:GetPos() + Vector(0, 0, 44))
    local tr = Clamp01(0.62 + lc.x * 0.50)
    local tg = Clamp01(0.62 + lc.y * 0.50)
    local tb = Clamp01(0.64 + lc.z * 0.50)
    tr, tg, tb = max(tr, 0.58), max(tg, 0.58), max(tb, 0.6)

    local now = CurTime()
    local flash = (floor(now * 8.5) % 2 == 0)
    local lvL = sirenOn and ((not flash) and 1.0 or 0.22) or 0.5
    local lvR = sirenOn and (flash and 1.0 or 0.22) or 0.5

    cam.PushModelMatrix(EntityMatrix(ent))
    render.MaterialOverride(nil)
    render.SetMaterial(PaintMat)
    render.SetColorModulation(r * tr * 1.04, g * tg * 1.04, b * tb * 1.04)
    DrawList(vm.paint)
    render.SetColorModulation(tr, tg, tb)
    DrawList(vm.liner)
    DrawList(vm.trim)
    DrawList(vm.decor)
    render.SetColorModulation(1, 1, 1)
    DrawList(vm.lamp)
    render.SetColorModulation(lvL, lvL, lvL)
    DrawList(vm.L)
    render.SetColorModulation(lvR, lvR, lvR)
    DrawList(vm.R)
    local lvC = sirenOn and 1.0 or 0.55
    render.SetColorModulation(lvC, lvC, lvC)
    DrawList(vm.C)
    local lvS = sirenOn and (flash and 1.0 or 0.25) or 0.4
    render.SetColorModulation(lvS, lvS, lvS)
    DrawList(vm.strobeA)
    render.SetColorModulation(1, 1, 1)
    cam.PopModelMatrix()
end

-- Translucent windows (call from the translucent pass, after the opaque body)
function M.DrawGlass(ent, vm)
    cam.PushModelMatrix(EntityMatrix(ent))
    render.SetMaterial(GlassMat)
    render.SetColorModulation(1, 1, 1)
    DrawList(vm.glass)
    cam.PopModelMatrix()
end
