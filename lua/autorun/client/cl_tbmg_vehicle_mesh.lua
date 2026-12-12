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
    local mul = (0.80 + 0.20 * d ^ 0.8) * (ao or 1)
    if nz < -0.25 then mul = mul * 0.80 end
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
    local yaw = math.rad(opts.yaw or 0)
    local cyw, syw = cos(yaw), sin(yaw)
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
            -- yaw rotation about the Z axis through the box center
            local x3, y3 = x * cyw - y2 * syw, x * syw + y2 * cyw
            local nx3, ny3 = nx * cyw - ny2 * syw, nx * syw + ny2 * cyw
            G[iv][iu] = V(cx + x3, cy + y3, cz + z2, nx3, ny3, nz2, col, opts.a, opts.flat)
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
-- WHEELS: tire + rim meshes (axle along X; right-side wheels face +X, left side is mirrored)
-- ============================================================================
local function Revolve(buf, prof, segs, sgn, flat)
    local rows = {}
    for i, p in ipairs(prof) do
        rows[i] = {}
        for k = 0, segs do
            local a = (k / segs) * pi * 2
            local ca, sa = cos(a), sin(a)
            local r = p.r + (p.lug and p.lug(a) or 0)
            rows[i][k] = V(sgn * p.x, r * ca, r * sa, sgn * p.nx, p.nr * ca, p.nr * sa, p.col, 255, flat)
        end
    end
    for i = 1, #prof - 1 do
        for k = 0, segs - 1 do
            Quad(buf, rows[i][k], rows[i][k + 1], rows[i + 1][k + 1], rows[i + 1][k])
        end
    end
end

-- Flat annulus / disc in the wheel plane at axle position x
local function Disc(buf, sgn, x, r0, r1, col, segs)
    Revolve(buf, { { x = x, r = r0, nx = 1, nr = 0, col = col }, { x = x, r = r1, nx = 1, nr = 0, col = col } }, segs or 36, sgn, true)
end

-- Curved tapered spoke from radius r0..r1 at angle phi (rad); w0/w1 = widths; curl = angle swept along the spoke
local function Spoke(buf, sgn, x, r0, r1, phi, w0, w1, curl, col)
    local n, prev = 6, nil
    for i = 0, n do
        local t = i / n
        local r = Lerp(r0, r1, t)
        local ph = phi + curl * t
        local w = Lerp(w0, w1, t) * 0.5
        local cxp, cyp = cos(ph), sin(ph)
        local tx, ty = -sin(ph), cos(ph)
        local a = V(sgn * x, r * cxp - tx * w, r * cyp - ty * w, sgn, 0, 0, col, 255, true)
        local b = V(sgn * x, r * cxp + tx * w, r * cyp + ty * w, sgn, 0, 0, col, 255, true)
        if prev then Quad(buf, prev[1], prev[2], b, a) end
        prev = { a, b }
    end
end

local TIRE, TREAD = { 34, 34, 37 }, { 26, 26, 28 }

local function BuildWheel(style, tr, tw, sgn)
    local spin, static = {}, {}
    local rimR = tr * 0.60
    local xf = tw * 0.80
    local segs = 40
    local lug = nil
    if style == "offroad" then lug = function(a) return (sin(a * 24) > 0.15) and 0.0 or -1.1 end end
    local sw = rimR + 0.42 * (tr - rimR)
    Revolve(spin, {
        { x = -0.92 * tw, r = rimR,        nx = -0.5, nr = -0.8, col = TIRE },
        { x = -1.00 * tw, r = sw,          nx = -1,   nr = 0,    col = TIRE },
        { x = -0.90 * tw, r = tr * 0.975,  nx = -0.6, nr = 0.8,  col = TIRE },
        { x = -0.62 * tw, r = tr,          nx = 0,    nr = 1,    col = TREAD, lug = lug },
        { x =  0.62 * tw, r = tr,          nx = 0,    nr = 1,    col = TREAD, lug = lug },
        { x =  0.90 * tw, r = tr * 0.975,  nx = 0.6,  nr = 0.8,  col = TIRE },
        { x =  1.00 * tw, r = sw,          nx = 1,    nr = 0,    col = TIRE },
        { x =  0.92 * tw, r = rimR,        nx = 0.5,  nr = -0.8, col = TIRE },
    }, segs, sgn, false)
    -- rim barrel (seen through the spokes)
    Revolve(spin, {
        { x = -0.85 * tw, r = rimR * 0.97, nx = 0, nr = 1, col = { 20, 20, 22 } },
        { x = xf,         r = rimR * 0.97, nx = 0, nr = 1, col = { 20, 20, 22 } },
    }, segs, sgn, true)

    if style == "steel" or style == "offroad" then
        Disc(spin, sgn, xf, 0, rimR * 0.97, { 22, 22, 24 })
        Disc(spin, sgn, xf + 0.2, rimR * 0.93, rimR, { 54, 56, 60 })
        Revolve(spin, {
            { x = xf, r = 0, nx = 1, nr = 0, col = { 150, 154, 162 } },
            { x = xf + 1.0, r = rimR * 0.14, nx = 1, nr = 0.3, col = { 176, 180, 188 } },
            { x = xf + 1.1, r = rimR * 0.27, nx = 1, nr = 0.6, col = { 120, 124, 132 } },
        }, 20, sgn, true)
        for k = 0, 4 do
            local a = (k / 5) * pi * 2
            RBox(spin, sgn * (xf + 0.4), rimR * 0.44 * cos(a), rimR * 0.44 * sin(a), 0.55, 0.62, 0.62, { 176, 178, 184 }, { p = 0.5, flat = true, segU = 6, segV = 4 })
            Spoke(spin, sgn, xf + 0.12, rimR * 0.56, rimR * 0.80, a + pi / 5, 1.7, 1.7, 0, { 10, 10, 12 })
        end
    elseif style == "spoke5" then
        Disc(spin, sgn, xf - 2.2, rimR * 0.18, rimR * 0.82, { 96, 98, 104 })           -- brake rotor
        Disc(spin, sgn, xf - 1.0, 0, rimR * 0.98, { 10, 10, 12 })
        for k = 0, 4 do
            local phi = (k / 5) * pi * 2
            for _, off in ipairs({ -0.10, 0.10 }) do
                Spoke(spin, sgn, xf, rimR * 0.17, rimR * 0.97, phi + off, 2.4, 3.8, 0.34 * (off > 0 and 1 or 0.7), { 26, 26, 30 })
            end
        end
        Disc(spin, sgn, xf + 0.15, rimR * 0.93, rimR, { 40, 40, 44 })
        Disc(spin, sgn, xf + 0.4, 0, rimR * 0.20, { 30, 30, 34 })
        Disc(spin, sgn, xf + 0.5, 0, rimR * 0.09, { 74, 76, 82 })
    elseif style == "lambo" then
        Disc(spin, sgn, xf - 2.4, rimR * 0.18, rimR * 0.84, { 100, 102, 108 })         -- rotor
        Disc(spin, sgn, xf - 1.0, 0, rimR * 0.98, { 8, 10, 18 })
        for k = 0, 4 do
            local phi = (k / 5) * pi * 2
            for _, off in ipairs({ -0.15, 0.15 }) do
                local cu = 0.30 * (off > 0 and 1 or 0.8)
                Spoke(spin, sgn, xf - 0.05, rimR * 0.17, rimR * 0.97, phi + off, 3.4, 4.2, cu, { 58, 120, 255 })
                Spoke(spin, sgn, xf + 0.08, rimR * 0.20, rimR * 0.95, phi + off, 2.0, 2.8, cu, { 14, 24, 66 })
            end
        end
        Disc(spin, sgn, xf + 0.15, rimR * 0.94, rimR, { 22, 34, 90 })
        Disc(spin, sgn, xf + 0.5, 0, rimR * 0.18, { 28, 40, 96 })
        Disc(spin, sgn, xf + 0.7, 0, rimR * 0.08, { 214, 172, 52 })
        RBox(static, sgn * (xf - 1.9), 0, -rimR * 0.58, 1.3, 3.2, 4.6, { 218, 172, 40 }, { p = 0.3 })   -- gold brake caliper
    elseif style == "chrome" then
        Disc(spin, sgn, xf, rimR * 0.62, rimR * 0.98, { 188, 192, 200 })
        Disc(spin, sgn, xf + 0.1, rimR * 0.28, rimR * 0.62, { 142, 146, 154 })
        Disc(spin, sgn, xf + 0.2, 0, rimR * 0.28, { 208, 212, 218 })
        Revolve(spin, {
            { x = xf, r = 0, nx = 1, nr = 0, col = { 232, 236, 242 } },
            { x = xf + 1.8, r = rimR * 0.16, nx = 1, nr = 0.3, col = { 244, 246, 250 } },
            { x = xf + 2.0, r = rimR * 0.30, nx = 1, nr = 0.7, col = { 160, 164, 172 } },
        }, 24, sgn, true)
        for k = 0, 9 do
            local a = (k / 10) * pi * 2
            RBox(spin, sgn * (xf + 0.5), rimR * 0.46 * cos(a), rimR * 0.46 * sin(a), 0.6, 0.7, 0.7, { 236, 238, 244 }, { p = 0.5, flat = true, segU = 6, segV = 4 })
            Spoke(spin, sgn, xf + 0.25, rimR * 0.64, rimR * 0.86, a + pi / 10, 1.9, 1.9, 0, { 30, 32, 36 })
        end
    end
    return { spin = Compile(spin), static = Compile(static) }
end

-- ============================================================================
-- BODY SPECIFICATIONS (entity space; +X right, +Y nose, +Z up)
-- ============================================================================
local SPECS = {}

local function Finish(sp)
    sp.wheel = sp.wheel or { style = "steel", tr = 15.5, tw = 4.7 }
    sp.taper = sp.taper or 0.30
    for _, w in ipairs(sp.wheels) do
        w.tr = w.tr or sp.wheel.tr
        w.R = w.tr + (sp.archGap or 2.3)
        local hwEff = (sp.hwBox and sp.boxY and w.y < sp.boxY) and sp.hwBox or sp.hw
        w.inX = max(hwEff - (w.x - sp.wheel.tw) + 0.4, 6)
    end
    return sp
end

-- ---- generic civilian / getaway sedan (unchanged look) ----
SPECS.sedan = Finish({
    key = "sedan", y0 = -106, y1 = 106, hw = 42.0, z0 = 15, rsSlab = 3.6, crown = 1.4,
    deck = { { -106, 46.6 }, { -100, 49.6 }, { -86, 50.4 }, { -62, 50.2 }, { -56, 48.5 }, { -40, 46.5 }, { 30, 46.0 }, { 50, 46.2 }, { 80, 45.6 }, { 98, 43.8 }, { 106, 40.5 } },
    cab = { yWB = 30, yWT = 3, yRT = -30, yRB = -56, roof = 70.0, cwT = 31, rr = 6.5, pFrac = 0.45 },
    sideWin = { { -9, 19 }, { -45, -13 } },
    wheels = { { x = 36.4, y = 64, z = 16.0, R = 18.8, front = true }, { x = 36.4, y = -64, z = 16.0, R = 18.8 } },
    wheel = { style = "steel", tr = 16.0, tw = 4.7 },
    mirror = { y = 20, z = 52 }, lightY = -14,
})

-- ---- Ford Crown Victoria police interceptor (police / crown_vic / parking_enforce) ----
SPECS.crown = Finish({
    key = "crown", y0 = -106, y1 = 106, hw = 41.5, z0 = 14, rsSlab = 3.4, crown = 1.2, taper = 0.26,
    deck = { { -106, 44.5 }, { -101, 47.6 }, { -90, 48.6 }, { -76, 48.4 }, { -62, 47.6 }, { -20, 46.8 }, { 16, 47 }, { 34, 46.4 }, { 58, 45.2 }, { 82, 43.4 }, { 98, 41.2 }, { 106, 38.5 } },
    cab = { yWB = 20, yWT = -8, yRT = -54, yRB = -82, roof = 68.5, cwT = 30, rr = 6.5, pFrac = 0.42 },
    sideWin = { { -14, 16 }, { -50, -18 } },
    wheels = { { x = 35.6, y = 64, z = 16.2, R = 18.5, front = true }, { x = 35.6, y = -52, z = 16.2, R = 18.5 } },
    wheel = { style = "steel", tr = 16.2, tw = 4.7 },
    mirror = { y = 15, z = 54 }, lightY = -10,
})

-- ---- Ford Police Interceptor Utility (foot_explorer) ----
SPECS.explorer = Finish({
    key = "explorer", y0 = -106, y1 = 106, hw = 44, z0 = 17, rsSlab = 3.6, crown = 1.4, taper = 0.24, blackPillar = true,
    deck = { { -106, 52 }, { -102, 57 }, { -60, 58 }, { 26, 58 }, { 44, 56.5 }, { 62, 55 }, { 84, 52.5 }, { 98, 47.5 }, { 106, 42 } },
    cab = { yWB = 30, yWT = 3, yRT = -84, yRB = -103, roof = 80, cwT = 33, rr = 7, pFrac = 0.40 },
    sideWin = { { -12, 22 }, { -52, -16 }, { -86, -56 } },
    wheels = { { x = 37.8, y = 64, z = 18.0, R = 20.3, front = true }, { x = 37.8, y = -56, z = 18.0, R = 20.3 } },
    wheel = { style = "steel", tr = 18.0, tw = 5.2 },
    mirror = { y = 22, z = 63 }, lightY = -6,
})

-- ---- Dodge Charger widebody (pink_interceptor) ----
SPECS.charger = Finish({
    key = "charger", y0 = -106, y1 = 106, hw = 41.0, z0 = 13, rsSlab = 3.4, crown = 1.8, taper = 0.34,
    flare = { { y = 64, amt = 2.2, len = 26 }, { y = -60, amt = 2.6, len = 26 } },
    deck = { { -106, 49.5 }, { -98, 52 }, { -86, 51.5 }, { -62, 49.6 }, { -30, 48.6 }, { 0, 48 }, { 22, 47 }, { 44, 45.8 }, { 66, 43.4 }, { 86, 40 }, { 98, 36.5 }, { 106, 33.5 } },
    cab = { yWB = 40, yWT = 8, yRT = -44, yRB = -86, roof = 68, cwT = 29, rr = 6.5, pFrac = 0.42 },
    sideWin = { { -12, 22 }, { -50, -16 }, { -66, -52 } },
    wheels = { { x = 35.2, y = 64, z = 16.8, R = 19.1, front = true }, { x = 35.2, y = -60, z = 16.8, R = 19.1 } },
    wheel = { style = "spoke5", tr = 16.8, tw = 5.2 },
    mirror = { y = 24, z = 55 }, lightY = -12,
})

-- ---- Lamborghini-style street interceptor (interceptor) ----
SPECS.lambo = Finish({
    key = "lambo", y0 = -106, y1 = 106, hw = 42.5, z0 = 9.5, rsSlab = 5, crown = 1.4, taper = 0.30,
    flare = { { y = -62, amt = 1.6, len = 30 } },
    deck = { { -106, 43 }, { -98, 45.5 }, { -82, 47 }, { -60, 46 }, { -30, 44 }, { 0, 42.5 }, { 30, 42 }, { 50, 41.5 }, { 66, 41 }, { 82, 38 }, { 96, 33 }, { 106, 30 } },
    cab = { yWB = 36, yWT = 0, yRT = -22, yRB = -74, roof = 57, cwT = 26, rr = 7, pFrac = 0.40, rearGlass = false },
    sideWin = { { -18, 22 } },
    wheels = { { x = 35.4, y = 63, z = 15.6, R = 17.4, front = true }, { x = 35.4, y = -60, z = 15.6, R = 17.4 } },
    wheel = { style = "lambo", tr = 15.6, tw = 5.8 },
    mirror = { y = 16, z = 47 }, lightY = -6,
})

-- ---- Van family (Chevy Express style cab ahead of a tall box) ----
local function MakeVan(o)
    local hw = o.hw or 45
    local box = o.boxRoof or 88
    local belt = o.belt or 52
    local by = o.boxY or -9
    local ht = o.hoodTop or 51.5
    local wy1, wy2 = o.wheelY1 or 66, o.wheelY2 or -68
    local y0 = o.y0 or -108
    return Finish({
        key = o.key, archGap = o.archGap, endLen = o.endLen, endLenF = o.endLenF, endLenR = o.endLenR, taperR = o.taperR,
        y0 = y0, y1 = o.y1 or 106, hw = hw, hwBox = o.hwBox, boxStep = o.boxStep, z0 = o.z0 or 17, rsSlab = o.rsSlab or 6, crown = o.crown or 1.2, taper = o.taper or 0.30,
        blackPillar = o.blackPillar, flare = o.flare,
        roofCab = o.roofCab or box, boxY = by, boxRoof = box, belt = belt,
        deck = o.deck or { { y0, box - 1 }, { by - 2, box - 1 }, { by, belt }, { 50, belt }, { o.yWB or 60, ht }, { 84, ht - 1.5 }, { 100, ht - 5 }, { o.y1 or 106, ht - 9 } },
        cab = { yWB = o.yWB or 60, yWT = o.yWT or 38, yRT = y0 + 4, yRB = y0, roof = o.roofCab or box, cwT = hw - (o.roofInset or 9), rr = o.rr or 7, pFrac = o.pFrac or 0.40 },
        sideWin = o.sideWin or { { -6, 46 } },
        wheels = o.wheelList or { { x = o.wX or 39.2, y = wy1, z = o.wZ or 17, R = o.archR or 19.6, front = true }, { x = o.wX or 39.2, y = wy2, z = o.wZ or 17, R = o.archR or 19.6 } },
        wheel = o.wheel or { style = "steel", tr = (o.wZ or 17), tw = o.tw or 4.9 },
        mirror = o.mirror or { y = 52, z = 62 }, lightY = o.lightY or 32,
    })
end

SPECS.van      = MakeVan({ key = "van" })
SPECS.coroner  = MakeVan({ key = "coroner", y0 = -112, hw = 44, boxRoof = 94, roofCab = 94, belt = 55, hoodTop = 52.5, yWB = 66, yWT = 42, rsSlab = 6.5, rr = 8, roofInset = 8,
    endLenF = 14, taper = 0.2, endLenR = 8, taperR = 0.09, sideWin = { { 14, 53 } }, boxY = -9, mirror = { y = 54, z = 64 }, wheel = { style = "steel", tr = 17, tw = 4.9 } })
-- Type III ambulance: van cab + wider box module on dual rear wheels
SPECS.ambulance = MakeVan({ key = "ambulance", y0 = -126, hw = 42, hwBox = 47.5, boxY = 4, boxStep = 2.5, boxRoof = 108, roofCab = 84, belt = 52, hoodTop = 52, yWB = 62, yWT = 41,
    rsSlab = 6.5, rr = 7, roofInset = 9, z0 = 19, crown = 1.0, endLenF = 13, taper = 0.2, endLenR = 7, taperR = 0.07, sideWin = { { 10, 50 } },
    wheel = { style = "steel", tr = 17.5, tw = 4.4 }, mirror = { y = 54, z = 65.5 },
    wheelList = { { x = 34.4, y = 64, z = 17.5, front = true }, { x = 32.2, y = -74, z = 17.5 }, { x = 41.0, y = -74, z = 17.5 } } })
-- Crew-cab rescue engine: conventional cab + wide equipment body with roll-up doors
SPECS.fire = MakeVan({ key = "fire", y0 = -132, y1 = 108, hw = 45.5, hwBox = 47.5, boxY = 3, boxStep = 2.5, boxRoof = 97, roofCab = 93, belt = 57, hoodTop = 57, yWB = 66, yWT = 42,
    rsSlab = 5, rr = 7, roofInset = 8, z0 = 20, crown = 0.8, endLenF = 12, taper = 0.16, endLenR = 6, taperR = 0.05, sideWin = { { 38, 58 }, { 8, 32 } },
    wheel = { style = "steel", tr = 20.5, tw = 5.6 }, mirror = { y = 56, z = 68 },
    wheelList = { { x = 38.8, y = 68, z = 20.5, front = true }, { x = 38.8, y = -78, z = 20.5 } } })

-- Chevrolet Express police transport van (police_van)
SPECS.expvan = MakeVan({ key = "expvan", endLen = 12, hw = 44.5, boxRoof = 88, roofCab = 88, belt = 58, hoodTop = 57, yWB = 62, yWT = 30, rr = 8, roofInset = 8.5, rsSlab = 4.5,
    wheelY1 = 68, wheelY2 = -58, wX = 38.8, wZ = 17.5, archR = 20.0, tw = 5.0, taper = 0.30,
    deck = { { -108, 87 }, { -12, 87 }, { -10, 58 }, { 46, 58 }, { 62, 57.4 }, { 84, 55.5 }, { 98, 53 }, { 106, 49 } },
    sideWin = { { 14, 49 } }, wheel = { style = "steel", tr = 17.5, tw = 5.0 } })

-- Lenco-style armored SWAT truck (swat_van)
SPECS.bearcat = MakeVan({ key = "bearcat", archGap = 3.2, endLen = 9, hw = 46, boxRoof = 104, roofCab = 102, belt = 78, hoodTop = 70, yWB = 70, yWT = 38, z0 = 22, rsSlab = 2.6,
    wheelY1 = 56, wheelY2 = -62, wX = 36.0, wZ = 22, archR = 25, tw = 7.4, roofInset = 11, rr = 4, pFrac = 0.70, taper = 0.07, blackPillar = true,
    deck = { { -108, 103 }, { -14, 103 }, { -12, 78 }, { 44, 78 }, { 54, 72 }, { 62, 70.5 }, { 96, 70 }, { 102, 69 }, { 106, 62 } },
    sideWin = { { 2, 40 } }, wheel = { style = "offroad", tr = 22, tw = 7.4 },
    mirror = { y = 44, z = 76 }, lightY = 40 })

local VARIANT_TO_TYPE = {
    police = "crown", crown_vic = "crown", parking_enforce = "crown", foot_explorer = "explorer",
    pink_interceptor = "charger", interceptor = "lambo",
    suspect = "sedan", civilian = "sedan",
    van = "van", police_van = "expvan", coroner_van = "coroner", ambulance = "ambulance", fire_truck = "fire", swat_van = "bearcat",
}

function M.Spec(variant)
    local t = VARIANT_TO_TYPE[variant]
    return t and SPECS[t] or nil
end
M.Specs = SPECS
M.VARIANT_TO_TYPE = VARIANT_TO_TYPE


-- ============================================================================
-- DECAL LAYOUTS (world units). Every anchor is checked by the build tests to lie on flat body wall
-- ============================================================================
SPECS.sedan.dec    = { scale = 0.125, z = 33.5, shieldY = 13, shieldS = 15, shieldZ = 33.5, mcpdY = -12, mcpdZ = 33.5, stackY = -37, stackZ = 33.5, fenderY = 52, fenderZ = 38, hoodY = 80, rearZ = 39, word = "CONTAIN" }
SPECS.crown.dec = { scale = 0.15, shieldS = 15.9, shieldY = 39.6, shieldZ = 31.6, mcpdY = 10.0, mcpdZ = 31.6, mcpdK = 1.04, stackY = -26.5, stackZ = 33.6, stackK = 0.86, fenderY = 71, fenderZ = 37.5, fenderK = 1.0, rearZ = 40, word = "CONTAINMENT" }
SPECS.explorer.dec = { scale = 0.15, shieldS = 14.8, shieldY = 23.9, shieldZ = 39.3, mcpdY = 0.8, mcpdZ = 41.9, mcpdK = 0.80, mcpdFont = "TBMG_MCPD_Impact", stackY = -31, stackZ = 44.9, stackK = 0.9, stackP = 31, fenderY = 58, fenderZ = 47.9, fenderK = 1.0, hoodY = 76, rearZ = 54, word = "CONTAINMENT" }
SPECS.charger.dec = { scale = 0.15, shieldS = 16.3, shieldY = 28.5, shieldZ = 30.4, mcpdY = 1.3, mcpdZ = 31.2, mcpdK = 0.94, mcpdFont = "TBMG_MCPD_Impact", stackY = -34.2, stackZ = 34.6, stackK = 0.86, fenderY = 50.5, fenderZ = 37.4, fenderK = 0.74, noHood = true, rearZ = 40.1, word = "CONTAIN", quarterShield = { y = -76, z = 40, s = 6 } }
SPECS.lambo.dec = { scale = 0.12, shieldS = 13.9, shieldY = 27.7, shieldZ = 28.8, mcpdY = 4.6, mcpdZ = 34.4, mcpdK = 0.92, stackY = 5.2, stackZ = 26.4, stackK = 0.78, stackLines = { "CONTAIN PROSECUTION", "RESISTING" }, stackP = 27, fenderText = "TBMG", fenderY = 47, fenderZ = 34.2, fenderK = 1.05, hoodY = 84, hoodText = "POLICE", hoodScale = 0.115, rearZ = 40, word = "CONTAIN" }
SPECS.expvan.dec = { scale = 0.15, shieldS = 26.2, shieldY = 31.4, shieldZ = 41.0, mcpdY = -8, mcpdZ = 40.7, mcpdK = 0.98, mcpdFont = "TBMG_MCPD_Impact", stackY = -39.2, stackZ = 42.2, stackK = 0.87, stackP = 37, fenderY = 65, fenderZ = 48.6, fenderK = 0.83, hoodY = 90, hoodText = "POLICE", rearZ = 55, word = "CONTAIN" }
SPECS.bearcat.dec = { scale = 0.16, shieldS = 24.4, shieldY = 6.4, shieldZ = 47.9, mcpdY = -26.6, mcpdZ = 50.8, mcpdK = 1.02, mcpdFont = "TBMG_MCPD_Impact", stackY = -27.7, stackZ = 37.6, stackK = 0.79, stackP = 31, swatY = -66, swatZ = 65.2, swatK = 0.68, plateY = -88, plateZ = 54.0, plateK = 0.92, word = "CONTAIN", noHood = true, rearZ = 74 }
SPECS.ambulance.dec = { scale = 0.145, crossY = -30, crossZ = 52.6, crossS = 15, textY = -86, textZ = 80, subZ = 69.5, hoodY = 84, frontY = 4.6, frontZ = 96.6, rearZ = 93, rearStarZ = 54, rearStarS = 12 }
SPECS.fire.dec      = { scale = 0.145, titleY = -64, titleZ = 85.8, unitY = 19.5, unitZ = 36.5, hoodY = 86, rearZ = 76 }
SPECS.coroner.dec   = { scale = 0.135, shieldY = 33, shieldS = 14, shieldZ = 37.5, textY = -69, textZ = 67, subZ = 59, hoodY = 84, rearZ = 46 }
SPECS.van.dec       = { scale = 0.135, z = 50, hoodY = 84, rearZ = 60 }



-- lamp heights used by TBMG_JEEP_BODY.DrawLights (head / tail glow sprites and the grille strobes)
for key, v in pairs({
    sedan = { 34, 36, 33 }, crown = { 32.6, 42, 32.4 }, explorer = { 41.6, 52, 38.2 }, charger = { 28, 44.6, 28.4 },
    lambo = { 26.5, 41.4, 19 }, van = { 38, 46, 36 }, coroner = { 38.5, 50, 42 }, ambulance = { 38.5, 70, 38.4 }, fire = { 38, 42, 38 },
    expvan = { 36.8, 52, 41.2 }, bearcat = { 44, 60, 44 },
}) do
    local sp = SPECS[key]
    sp.headZ, sp.tailZ, sp.grilleZ = v[1], v[2], v[3]
end
-- ============================================================================
-- OUTLINE (cross-section at a station) — constant topology so stations loft cleanly
-- ============================================================================
local N_A, N_B, N_C, N_D, N_E, N_F, N_G = 3, 3, 6, 4, 8, 4, 4
local SEG_A, SEG_B, SEG_C, SEG_D, SEG_E, SEG_F, SEG_G = 1, 2, 3, 4, 5, 6, 7

-- Plan-view taper (rounded nose/tail) and bottom lift near the ends
local function EndFactor(sp, y)
    local LF, LR = sp.endLenF or sp.endLen or 22, sp.endLenR or sp.endLen or 22
    local dF, dR = sp.y1 - y, y - sp.y0
    local fF = (dF < LF) and (1 - dF / LF) ^ 2.0 or 0
    local fR = (dR < LR) and (1 - dR / LR) ^ 2.0 or 0
    return max(fF, fR), fF, fR
end

-- Station metadata (belt line, roof height, arch cut...)
local function Meta(sp, y)
    local m = {}
    local f, fF, fR = EndFactor(sp, y)
    local hwBase = sp.hw
    if sp.hwBox and sp.boxY then hwBase = Lerp(sp.hw, sp.hwBox, Clamp01((sp.boxY - y) / (sp.boxStep or 2.5))) end   -- box module wider than the cab
    m.hw = hwBase * (1 - (sp.taper or 0.30) * fF - (sp.taperR or sp.taper or 0.30) * fR)
    if sp.flare then
        for _, fl in ipairs(sp.flare) do
            local q = (y - fl.y) / fl.len
            m.hw = m.hw + fl.amt * math.exp(-q * q)
        end
    end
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
    if (y > c.yWT + 1.0 and y < c.yWB - 3.0) or (c.rearGlass ~= false and y > c.yRB + 3.0 and y < c.yRT - 1.0) then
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
            elseif sp.blackPillar and seg == SEG_E and (METAS[s].T - METAS[s].belt) > 8 then
                col, flat = C.gasket, true      -- blacked-out pillars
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
        local cr, cg, cb = cv[7], cv[8], cv[9]          -- one flat shade across the whole end face (no gradient fan)
        for i = 1, RING do
            local i2 = (i % RING) + 1
            local a, b = PV[s][i], PV[s][i2]
            local fa = { a[1], a[2], a[3], 0, sgn, 0, cr, cg, cb, 255 }
            local fb = { b[1], b[2], b[3], 0, sgn, 0, cr, cg, cb, 255 }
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
M.WallOK = WallOK

-- Polyline stripe on both side walls. pts = { {y, z, halfHeight}, ... } (heights interpolate; tips taper to a point)
local function SidePath(buf, sp, pts, col, lift)
    lift = lift or 0.10
    for i = 1, #pts - 1 do
        local a, b = pts[i], pts[i + 1]
        local n = max(1, floor(abs(b[1] - a[1]) / 2.0 + 0.5))
        for k = 0, n - 1 do
            local t0, t1 = k / n, (k + 1) / n
            local ya, yb = Lerp(a[1], b[1], t0), Lerp(a[1], b[1], t1)
            local za, zb = Lerp(a[2], b[2], t0), Lerp(a[2], b[2], t1)
            local ha, hb = Lerp(a[3], b[3], t0), Lerp(a[3], b[3], t1)
            local ok = WallOK(sp, ya, za - ha) and WallOK(sp, ya, za + ha) and WallOK(sp, yb, zb - hb) and WallOK(sp, yb, zb + hb)
            if ok then
                local ma, mb = Meta(sp, ya), Meta(sp, yb)
                for _, s in ipairs({ 1, -1 }) do
                    local v1 = V(s * (ma.hw + lift), ya, za - ha, s, 0, 0, col, 255, true)
                    local v2 = V(s * (mb.hw + lift), yb, zb - hb, s, 0, 0, col, 255, true)
                    local v3 = V(s * (mb.hw + lift), yb, zb + hb, s, 0, 0, col, 255, true)
                    local v4 = V(s * (ma.hw + lift), ya, za + ha, s, 0, 0, col, 255, true)
                    if s > 0 then Quad(buf, v1, v2, v3, v4) else Quad(buf, v1, v4, v3, v2) end
                end
            end
        end
    end
end

local function SideRibbon(buf, sp, ya, yb, z, h, col, lift)
    SidePath(buf, sp, { { ya, z, h }, { yb, z, h } }, col, lift)
end

-- vertical door seam line at y
local function Seam(buf, sp, y, zlo, zhi)
    local m = Meta(sp, y)
    local zl = max(zlo, m.z0 + 5)
    local zh = min(zhi, m.belt - m.rs - 0.4)
    for _, s in ipairs({ 1, -1 }) do
        WallPanel(buf, s, s * (m.hw + 0.09), y - 0.2, y + 0.2, zl, zh, C.gasket, true)
    end
end

local function Handle(buf, sp, y, z, col, len)
    local m = Meta(sp, y)
    for _, s in ipairs({ 1, -1 }) do
        RBox(buf, s * (m.hw + 0.55), y, z, 0.6, len or 3.4, 0.75, col, { p = 0.3, segU = 6, segV = 4 })
    end
end

-- Raised black cladding band hugging a wheel arch (vertical legs down to the sill + semicircle over the wheel)
local function ArcBand(buf, sp, w, bw, lift, col)
    local R = w.R + 0.15
    local rc = R + bw * 0.5
    local pts = {}
    local zb = sp.z0 + 5.0
    local z = zb
    while z < w.z do pts[#pts + 1] = { w.y + rc, z } z = z + 2.5 end
    for k = 0, 28 do
        local a = (k / 28) * pi
        pts[#pts + 1] = { w.y + rc * cos(a), w.z + rc * sin(a) }
    end
    z = w.z
    while z > zb do pts[#pts + 1] = { w.y - rc, z } z = z - 2.5 end
    local N = #pts
    local inn, out = {}, {}
    for i = 1, N do
        local p0, p1 = pts[max(i - 1, 1)], pts[min(i + 1, N)]
        local ty, tz = p1[1] - p0[1], p1[2] - p0[2]
        local l = sqrt(ty * ty + tz * tz)
        if l < 1e-6 then ty, tz, l = 0, 1, 1 end
        local ny, nz = tz / l, -ty / l
        inn[i] = { pts[i][1] - ny * bw * 0.5, pts[i][2] - nz * bw * 0.5 }
        out[i] = { pts[i][1] + ny * bw * 0.5, pts[i][2] + nz * bw * 0.5 }
    end
    local dark = { col[1] * 0.7, col[2] * 0.7, col[3] * 0.7 }
    for i = 1, N - 1 do
        local a1, a2, b1, b2 = inn[i], inn[i + 1], out[i], out[i + 1]
        local m1, m2 = Meta(sp, pts[i][1]), Meta(sp, pts[i + 1][1])
        for _, s in ipairs({ 1, -1 }) do
            local function P(q, m, h) return V(s * (m.hw + h), q[1], q[2], s, 0, 0, col, 255, true) end
            local function W(q, m, h) return V(s * (m.hw + h), q[1], q[2], s, 0, 0, dark, 255, true) end
            local top = { P(a1, m1, lift), P(a2, m2, lift), P(b2, m2, lift), P(b1, m1, lift) }
            if s > 0 then Quad(buf, top[1], top[2], top[3], top[4]) else Quad(buf, top[1], top[4], top[3], top[2]) end
            -- inner and outer edge walls give the band real thickness
            local i1, i2 = W(a1, m1, 0.05), W(a2, m2, 0.05)
            local o1, o2 = W(b1, m1, 0.05), W(b2, m2, 0.05)
            Quad(buf, i1, i2, top[2], top[1])
            Quad(buf, o1, o2, top[3], top[4])
        end
    end
end

-- Flat patch lying on the hood / roof / trunk top (|x| must stay inside the flat crown)
local function TopPatch(buf, sp, ya, yb, xa, xb, col, lift)
    lift = lift or 0.12
    local y = ya
    while y < yb - 1e-6 do
        local y2 = min(y + 2.5, yb)
        local z1, z2 = Meta(sp, y).Tc + lift, Meta(sp, y2).Tc + lift
        local a, b = V(xa, y, z1, 0, 0, 1, col, 255, true), V(xb, y, z1, 0, 0, 1, col, 255, true)
        local c, d = V(xb, y2, z2, 0, 0, 1, col, 255, true), V(xa, y2, z2, 0, 0, 1, col, 255, true)
        Quad(buf, a, b, c, d)
        y = y2
    end
end

-- Top-surface height at station y (center of hood / roof / trunk)
function M.TopZ(sp, y) return Meta(sp, y).Tc end

-- ============================================================================
-- ACCESSORIES
-- ============================================================================
local function Mirror(buf, sp, y, z, col, big)
    local m = Meta(sp, y)
    local s1 = big and 1.35 or 1.0
    for _, s in ipairs({ 1, -1 }) do
        RBox(buf, s * (m.hw + 3.4 * s1), y - 1.5, z, 2.0 * s1, 3.0 * s1, 4.0 * s1, col, { p = 0.4, yaw = -s * 8 })
        RBox(buf, s * (m.hw + 1.0), y + 0.5, z - 1.8 * s1, 1.6, 1.4, 0.9, col, { p = 0.4, segU = 6, segV = 4 })
    end
end

-- round black spotlight on the driver-side A-pillar
local function Spotlight(buf, sp, y, z)
    local m = Meta(sp, y)
    RBox(buf, -(m.hw - 2.2), y, z, 2.4, 2.6, 2.4, C.black, { p = 0.9, segU = 10, segV = 8 })
    RBox(buf, -(m.hw - 3.4), y - 1.2, z - 2.2, 0.8, 0.8, 1.8, C.black, { p = 0.4, segU = 5, segV = 4 })
end

-- Black push bar / bull bar frame in front of the bumper
local function PushBar(buf, sp, o)
    local yF = o.y or (sp.y1 + 5)
    local hwd, zlo, zhi, t, dep = o.halfW, o.zLo, o.zHi, o.t or 1.5, o.depth or 8
    local zm = (zlo + zhi) * 0.5
    local up = o.upright or hwd * 0.62
    for _, s in ipairs({ 1, -1 }) do
        RBox(buf, s * up, yF, zm, t * 1.1, t, (zhi - zlo) * 0.5, C.black, { p = 0.45 })               -- front uprights
        RBox(buf, s * hwd, yF - dep * 0.5, zhi - t * 0.5, t, dep * 0.5, t, C.black, { p = 0.4 })       -- side wings (top)
        RBox(buf, s * hwd, yF - dep * 0.5, zlo + t * 0.5, t, dep * 0.5, t, C.black, { p = 0.4 })       -- side wings (bottom)
        RBox(buf, s * hwd, yF - dep, zm, t, t, (zhi - zlo) * 0.5, C.black, { p = 0.4 })               -- rear posts
    end
    for _, zz in ipairs(o.bars or { zhi - t * 0.5, zm, zlo + t * 0.5 }) do
        RBox(buf, 0, yF, zz, hwd, t * 0.9, t * 0.9, C.black, { p = 0.4 })
    end
end

-- Modular roof light bar: left = blue, middle = clear, right = red (each group flashes separately)
local function LightBar(B, sp, y, halfW, o)
    o = o or {}
    local z = M.TopZ(sp, y)
    B.lb = { y = y, z = z + 3.6, hx = halfW * 0.5 }
    local n = o.modules or 6
    local mw = halfW * 2 / n
    RBox(B.trim, 0, y, z + 1.5, halfW + 1.0, 4.8, 1.5, C.ink, { p = 0.3 })
    for _, s in ipairs({ -1, 1 }) do RBox(B.trim, s * halfW * 0.78, y, z + 0.35, 2.4, 3.8, 0.7, C.ink, { p = 0.3 }) end
    local dz = z + 3.4
    for i = 1, n do
        local cx = -halfW + mw * (i - 0.5)
        local grp = (i <= n / 3) and "L" or ((i > 2 * n / 3) and "R" or "C")
        local col = (grp == "L") and (o.L or { 20, 64, 255 }) or ((grp == "R") and (o.R or { 255, 34, 34 }) or (o.C or { 226, 232, 246 }))
        RBox(B[grp], cx, y, dz, mw * 0.47, 4.0, 1.9, col, { p = 0.45, flat = true, segU = 8, segV = 5 })
    end
end

local function Antenna(buf, sp, x, y, h)
    local z = M.TopZ(sp, y)
    h = h or 8.0
    RBox(buf, x, y, z + h, 0.28, 0.28, h, C.ink, { p = 0.3, segU = 5, segV = 4 })
    RBox(buf, x, y, z + 0.5, 1.2, 1.2, 0.8, C.ink, { p = 0.4, segU = 6, segV = 4 })
end

-- ============================================================================
-- VARIANT BUILDERS (everything is derived from the spec + the shared body outline)
-- ============================================================================
local BUILD = {}
local BLUE, GOLD, AMBER = C.blue, { 232, 182, 56 }, { 246, 160, 28 }
local CHROME2 = { 206, 210, 218 }

local function Plate(buf, x, y, z, w)
    RBox(buf, x, y, z, w or 6.2, 0.5, 2.8, C.plate, { p = 0.3, flat = true })
end

-- front/rear body-colored bumpers (paint layer => tinted with the body color)
local function Bumpers(B, sp, zF, hzF, zR, hzR, wF, wR)
    RBox(B.paint, 0, sp.y1 - 2.4, zF, wF or sp.hw * 0.9, 3.8, hzF, C.white, { p = 0.26 })
    RBox(B.paint, 0, sp.y0 + 2.4, zR, wR or sp.hw * 0.9, 3.6, hzR, C.white, { p = 0.26 })
end

-- ------------------------------------------------------------------ Ford Crown Victoria
BUILD.crown = function(B, sp, variant)
    local trim, decor, lamp = B.trim, B.decor, B.lamp
    local parking = (variant == "parking_enforce")
    local y1, y0, hw = sp.y1, sp.y0, sp.hw
    -- front end: white bumper, black valance, chrome-framed black grille with Ford oval
    Bumpers(B, sp, 22.5, 5.4, 22.5, 5.6)
    RBox(trim, 0, y1 - 1.0, 15.8, hw * 0.74, 3.2, 1.9, C.ink, { p = 0.3 })
    RBox(trim, 0, y1 + 0.15, 32.4, 17.5, 1.3, 4.0, C.chrome, { p = 0.25, flat = true })
    RBox(trim, 0, y1 + 0.45, 32.4, 16.4, 1.3, 3.2, C.ink, { p = 0.25, flat = true })
    for k = -1, 1 do RBox(trim, 0, y1 + 1.0, 32.4 + k * 2.1, 15.6, 0.3, 0.3, CHROME2, { p = 0.3, flat = true, segU = 6, segV = 4 }) end
    RBox(trim, 0, y1 + 1.2, 32.4, 3.3, 0.4, 2.2, CHROME2, { p = 0.5, flat = true })
    RBox(trim, 0, y1 + 1.4, 32.4, 2.6, 0.4, 1.6, { 22, 52, 146 }, { p = 0.5, flat = true })
    for _, s in ipairs({ 1, -1 }) do
        RBox(lamp, s * 27.8, y1 + 0.2, 32.6, 8.2, 1.6, 3.4, { 232, 238, 248 }, { p = 0.3, flat = true })     -- headlight
        RBox(lamp, s * 27.8, y1 + 0.5, 32.6, 4.2, 1.2, 1.6, { 150, 160, 176 }, { p = 0.4, flat = true })     -- reflector
        RBox(lamp, s * 37.2, y1 - 1.4, 31.6, 3.2, 3.0, 2.8, AMBER, { p = 0.3, flat = true, yaw = s * 28 })   -- amber turn signal
        RBox(lamp, s * 25.0, y0 - 0.2, 42.0, 11.0, 1.4, 3.0, C.tail, { p = 0.3, flat = true })               -- tail lamp
        RBox(lamp, s * 12.5, y0 - 0.2, 42.0, 2.6, 1.3, 2.2, { 236, 238, 244 }, { p = 0.3, flat = true })     -- reverse lamp
    end
    Plate(trim, 0, y1 + 0.2, 21.8, 5.8)
    Plate(trim, 0, y0 - 0.15, 33.5, 6.2)
    -- side hardware
    Mirror(trim, sp, 15, 55.2, C.black)
    Spotlight(trim, sp, 17.5, 57.2)
    for _, y in ipairs({ 40, -13, -50 }) do Seam(decor, sp, y, sp.z0 + 6, 46) end
    Handle(trim, sp, -6, 47.2, C.black, 3.0)
    Handle(trim, sp, -43, 47.2, C.black, 3.0)
    -- NYPD-style blue stripes
    SidePath(decor, sp, { { 94, 36.6, 0.15 }, { 88, 36.7, 0.5 }, { 82.5, 36.8, 0.75 } }, BLUE)
    SidePath(decor, sp, { { 60, 37.2, 1.1 }, { 54, 37.8, 1.4 }, { 46, 38.6, 1.8 }, { 38, 39.6, 2.1 }, { 30, 40.6, 2.1 }, { 22, 41.3, 2.1 }, { -80, 41.3, 2.1 }, { -92, 40.9, 1.6 }, { -102, 40.2, 0.1 } }, BLUE)
    SidePath(decor, sp, { { 46, 22.0, 0.1 }, { 32, 22.0, 1.9 }, { -30, 22.0, 1.9 }, { -34, 22.0, 0.3 } }, parking and AMBER or BLUE)
    SidePath(decor, sp, { { -72, 22.0, 0.3 }, { -76, 22.0, 1.9 }, { -92, 22.0, 1.9 }, { -102, 22.0, 0.1 } }, parking and AMBER or BLUE)
    -- roof light bar, antennas, push bar
    LightBar(B, sp, -10, 25.5, { R = parking and { 255, 170, 20 } or { 255, 34, 34 } })
    Antenna(trim, sp, 24, -90, 9); Antenna(trim, sp, -24, -92, 8)
    if not parking then PushBar(trim, sp, { halfW = 22, zLo = 17.5, zHi = 38.5, t = 1.5, depth = 7.5, y = y1 + 5.2 }) end
end

-- ------------------------------------------------------------------ Ford Police Interceptor Utility
BUILD.explorer = function(B, sp, variant)
    local trim, decor, lamp = B.trim, B.decor, B.lamp
    local y1, y0, hw = sp.y1, sp.y0, sp.hw
    Bumpers(B, sp, 25, 6.0, 25, 6.0)
    RBox(trim, 0, y1 - 0.6, 18.4, hw * 0.78, 3.6, 1.7, C.ink, { p = 0.3 })
    -- big black mesh grille + Ford oval, low intake with amber lights
    RBox(trim, 0, y1 + 0.2, 38.2, 21.5, 1.4, 5.8, C.chrome, { p = 0.25, flat = true })
    RBox(trim, 0, y1 + 0.55, 38.2, 20.4, 1.4, 5.0, C.ink, { p = 0.25, flat = true })
    for k = -2, 2 do RBox(trim, 0, y1 + 1.1, 38.2 + k * 1.9, 19.4, 0.3, 0.25, { 80, 84, 92 }, { p = 0.3, flat = true, segU = 6, segV = 4 }) end
    RBox(trim, 0, y1 + 1.3, 38.2, 3.4, 0.4, 2.1, { 22, 52, 146 }, { p = 0.5, flat = true })
    RBox(trim, 0, y1 + 0.3, 27.8, 17.5, 1.4, 2.4, C.ink, { p = 0.3, flat = true })
    for _, s in ipairs({ 1, -1 }) do
        RBox(lamp, s * 32.5, y1 - 0.6, 41.6, 11.0, 1.8, 2.6, { 38, 42, 52 }, { p = 0.3, flat = true, yaw = s * 12 })     -- smoked LED headlight
        RBox(lamp, s * 33.5, y1 - 0.3, 41.0, 8.0, 0.5, 0.7, { 226, 236, 255 }, { p = 0.3, flat = true, yaw = s * 12 })   -- LED strip
        RBox(lamp, s * 33.5, y1 + 0.1, 29.2, 7.5, 1.4, 1.6, { 236, 240, 246 }, { p = 0.3, flat = true })                 -- fog/amber unit
        RBox(lamp, s * 38.6, y1 - 1.8, 34.6, 3.0, 2.6, 1.6, AMBER, { p = 0.3, flat = true, yaw = s * 30 })
        RBox(lamp, s * (hw * 0.80), y0 - 0.2, 52, 2.6, 1.5, 7.2, C.tail, { p = 0.3, flat = true })                      -- vertical tail lamp
    end
    Plate(trim, 0, y1 + 0.3, 24.2, 6.2)
    Plate(trim, 0, y0 - 0.15, 36.5, 6.2)
    -- black cladding: wheel arches + rocker
    for _, w in ipairs(sp.wheels) do ArcBand(trim, sp, w, 3.4, 1.0, C.black) end
    SideRibbon(trim, sp, -34, 43, 25.0, 3.2, C.black, 0.55)
    -- side hardware
    Mirror(trim, sp, 22, 64, C.black, true)
    Spotlight(trim, sp, 24, 66)
    for _, y in ipairs({ 26, -14, -52 }) do Seam(decor, sp, y, sp.z0 + 8, 52) end
    Handle(trim, sp, 2, 52.2, C.black, 3.6); Handle(trim, sp, -40, 52.2, C.black, 3.6)
    -- stripes
    SidePath(decor, sp, { { 84, 45.4, 0.15 }, { 76, 45.9, 0.7 }, { 69.5, 46.3, 0.95 } }, BLUE)
    SidePath(decor, sp, { { 47, 49.0, 1.4 }, { 40, 50.4, 1.45 }, { 26, 52.0, 1.45 }, { -70, 52.4, 1.45 }, { -90, 52.2, 1.2 }, { -102, 51.6, 0.15 } }, BLUE)
    SidePath(decor, sp, { { 34, 31.6, 0.1 }, { 14, 31.0, 1.1 }, { -38, 31.0, 1.1 }, { -41, 31.0, 0.2 } }, BLUE)
    -- light bar (long), roof rails, antennas, push bar
    LightBar(B, sp, 4, 27, { modules = 8 })
    local tz = M.TopZ(sp, -50)
    for _, s in ipairs({ 1, -1 }) do RBox(trim, s * 24, -48, tz + 1.0, 0.9, 32, 0.9, C.ink, { p = 0.3 }) end
    Antenna(trim, sp, 22, -88, 7); Antenna(trim, sp, -22, -88, 7)
    PushBar(trim, sp, { halfW = 25, zLo = 19, zHi = 46, t = 2.0, depth = 9, y = y1 + 5.0, upright = 17, bars = { 44, 32, 21 } })
end

-- ------------------------------------------------------------------ Dodge Charger (pink)
BUILD.charger = function(B, sp, variant)
    local trim, decor, lamp = B.trim, B.decor, B.lamp
    local y1, y0, hw = sp.y1, sp.y0, sp.hw
    Bumpers(B, sp, 22, 5.6, 22, 5.8, hw * 0.92, hw * 0.92)
    -- low black intakes + small upper grille slot + splitter
    RBox(trim, 0, y1 - 0.8, 15.0, hw * 0.78, 3.4, 1.4, C.ink, { p = 0.3 })
    for _, s in ipairs({ 1, -1 }) do
        RBox(trim, s * 22, y1 + 0.2, 21.4, 11.5, 1.3, 4.0, C.ink, { p = 0.3, flat = true })
        for k = -1, 1 do RBox(trim, s * 22, y1 + 0.9, 21.4 + k * 1.6, 10.6, 0.25, 0.22, { 56, 58, 64 }, { p = 0.3, flat = true, segU = 6, segV = 4 }) end
        RBox(lamp, s * 29.6, y1 - 3.6, 28.0, 10.0, 1.8, 1.45, { 30, 34, 42 }, { p = 0.3, flat = true, yaw = s * 18 })   -- slim smoked headlight
        RBox(lamp, s * 30.4, y1 - 3.3, 29.6, 8.6, 0.5, 0.45, { 226, 236, 255 }, { p = 0.3, flat = true, yaw = s * 18 })
        RBox(lamp, s * 38.4, y1 - 9.0, 22.0, 0.5, 2.4, 1.3, AMBER, { p = 0.3, flat = true })
    end
    RBox(trim, 0, y1 + 0.25, 28.4, 13.5, 1.3, 2.3, C.ink, { p = 0.3, flat = true })
    for k = -1, 1 do RBox(trim, 0, y1 + 0.95, 28.4 + k * 1.2, 12.6, 0.25, 0.2, { 56, 58, 64 }, { p = 0.3, flat = true, segU = 6, segV = 4 }) end
    -- black hood vent (driver side) with slats
    local hx, hy = -9.5, 74
    TopPatch(trim, sp, hy - 7.5, hy + 7.5, hx - 5.0, hx + 5.0, C.ink, 0.35)
    for k = -2, 2 do TopPatch(trim, sp, hy + k * 3.0 - 0.35, hy + k * 3.0 + 0.35, hx - 4.4, hx + 4.4, { 64, 66, 74 }, 0.55) end
    -- full-width LED tail lamp + small lip spoiler + plate
    RBox(lamp, 0, y0 - 0.2, 44.6, hw * 0.74, 1.4, 1.2, C.tail, { p = 0.3, flat = true })
    for _, s in ipairs({ 1, -1 }) do RBox(lamp, s * 33.0, y0 - 0.4, 42.0, 5.5, 1.4, 2.2, C.tail, { p = 0.3, flat = true, yaw = s * 18 }) end
    Plate(trim, 0, y0 - 0.15, 34.0, 6.2)
    local tz = M.TopZ(sp, -92)
    RBox(B.paint, 0, -98, tz + 1.8, 22, 4.2, 1.1, C.white, { p = 0.3, pitch = 6 })
    -- mirrors in body color, black spotlight ball
    Mirror(B.paint, sp, 24, 55.6, C.white, false)
    Spotlight(trim, sp, 27, 56.6)
    for _, y in ipairs({ 30, -14, -52 }) do Seam(decor, sp, y, sp.z0 + 6, 45) end
    Handle(trim, sp, 0, 44.6, B.bodyHandle or { 214, 150, 176 }, 3.2)
    Handle(trim, sp, -38, 44.6, B.bodyHandle or { 214, 150, 176 }, 3.2)
    -- blue stripes with gold pinstripes (matches the pink Charger photo)
    SidePath(decor, sp, { { 96, 34.6, 0.15 }, { 86, 35.0, 0.7 }, { 74, 35.5, 1.0 } }, BLUE)
    SidePath(decor, sp, { { 52, 37.6, 1.5 }, { 44, 38.8, 2.0 }, { 36, 40.0, 2.0 }, { 24, 42.2, 2.0 }, { -80, 42.4, 2.0 }, { -92, 42.0, 1.4 }, { -100, 41.0, 0.2 } }, BLUE)
    SidePath(decor, sp, { { 94, 32.9, 0.1 }, { 86, 33.3, 0.3 }, { 74, 33.8, 0.35 } }, GOLD)
    SidePath(decor, sp, { { 52, 35.2, 0.35 }, { 44, 36.4, 0.35 }, { 36, 37.6, 0.35 }, { 24, 39.7, 0.35 }, { -80, 39.7, 0.35 }, { -92, 39.3, 0.3 }, { -100, 38.4, 0.1 } }, GOLD)
    SidePath(decor, sp, { { 37, 22.5, 0.1 }, { 26, 22.5, 1.2 }, { -39, 22.5, 1.2 }, { -42, 22.5, 0.2 } }, BLUE)
    SidePath(decor, sp, { { 35, 24.5, 0.1 }, { 26, 24.5, 0.35 }, { -39, 24.5, 0.35 }, { -41, 24.5, 0.1 } }, GOLD)
    -- pink pinstriped wheels are black 5-spoke; roof bar, antennas, push bar
    LightBar(B, sp, -12, 24)
    Antenna(trim, sp, 20, -84, 12); Antenna(trim, sp, -20, -86, 12)
    PushBar(trim, sp, { halfW = 21, zLo = 17, zHi = 36, t = 1.5, depth = 8, y = y1 + 4.6, bars = { 34, 26, 18 } })
    -- Kirby plushie on the dash (easter egg from the photo)
    RBox(trim, -9, 21, 54, 3.0, 3.0, 3.0, C.plush, { p = 0.9, flat = true })
    RBox(trim, -10.2, 23.6, 54.6, 0.5, 0.4, 0.8, { 20, 20, 30 }, { p = 0.6, flat = true, segU = 5, segV = 4 })
    RBox(trim, -7.8, 23.6, 54.6, 0.5, 0.4, 0.8, { 20, 20, 30 }, { p = 0.6, flat = true, segU = 5, segV = 4 })
end

-- ------------------------------------------------------------------ Lamborghini-style street interceptor
BUILD.lambo = function(B, sp, variant)
    local trim, decor, lamp = B.trim, B.decor, B.lamp
    local y1, y0, hw = sp.y1, sp.y0, sp.hw
    -- low black front intakes + splitter, angular headlights, plate
    RBox(trim, 0, y1 - 2.0, 11.4, hw * 0.88, 5.0, 1.1, C.ink, { p = 0.3 })
    for _, s in ipairs({ 1, -1 }) do
        RBox(trim, s * 21, y1 + 0.15, 19.0, 15.0, 1.3, 4.4, C.ink, { p = 0.25, flat = true })
        for k = -2, 2 do RBox(trim, s * 21, y1 + 0.8, 19.0 + k * 1.4, 14.0, 0.25, 0.2, { 62, 64, 72 }, { p = 0.3, flat = true, segU = 6, segV = 4 }) end
        RBox(lamp, s * 29.0, y1 - 5.5, 26.5, 9.0, 1.7, 1.3, { 34, 38, 48 }, { p = 0.3, flat = true, yaw = s * 28 })
        RBox(lamp, s * 29.6, y1 - 5.2, 27.7, 7.4, 0.5, 0.4, { 226, 236, 255 }, { p = 0.3, flat = true, yaw = s * 28 })
        RBox(lamp, s * 27.6, y0 - 0.3, 41.4, 8.0, 1.5, 1.7, C.tail, { p = 0.3, flat = true, yaw = s * 12 })     -- Y-shaped tail lamps (two bars)
        RBox(lamp, s * 21.0, y0 - 0.3, 40.2, 4.5, 1.5, 1.0, C.tail, { p = 0.3, flat = true, yaw = s * -10 })
        RBox(lamp, s * 38.4, y1 - 14, 19.6, 0.5, 3.0, 1.0, AMBER, { p = 0.3, flat = true })                      -- orange side marker
    end
    Plate(trim, 0, y1 + 0.2, 17.6, 6.0)
    Plate(trim, 0, y0 - 0.15, 30.0, 6.0)
    -- side intake: one big black scoop behind the door (slanted top edge) with thin white fins,
    -- plus the silver nitrous pipe along the sill and two canisters in front of the rear wheel
    local SILVER = { 196, 200, 208 }
    for _, s in ipairs({ 1, -1 }) do
        for k = 0, 9 do
            local ya, yb = -13 - k * 3.1, -13 - (k + 1) * 3.1
            local m = Meta(sp, (ya + yb) * 0.5)
            WallPanel(trim, s, s * (m.hw + 0.15), yb, ya, 26.5, 41.0 - k * 0.5, C.ink, true)
        end
        for k = 0, 2 do SideRibbon(trim, sp, -16, -40, 30.0 + k * 3.6, 0.28, { 232, 236, 244 }, 0.55) end
        RBox(trim, s * (hw + 2.0), 5, 17.5, 2.8, 27, 2.8, SILVER, { p = 0.85 })
        RBox(trim, s * (hw + 2.0), 32.6, 17.5, 2.0, 1.2, 2.0, { 150, 156, 166 }, { p = 0.8 })
        for _, cy in ipairs({ -27, -34 }) do RBox(trim, s * (hw + 1.8), cy, 22.0, 2.2, 2.2, 5.2, { 206, 210, 218 }, { p = 0.85 }) end
    end
    SideRibbon(trim, sp, -34, 46, sp.z0 + 4.8, 1.8, C.ink, 0.4)
    Mirror(B.paint, sp, 14, 47.4, C.white, false)
    for _, y in ipairs({ 24, -20 }) do Seam(decor, sp, y, sp.z0 + 6, 38) end
    -- thin light-blue pinstripes tracing the body lines (as in the photo)
    local PIN = { 96, 176, 226 }
    SidePath(decor, sp, { { 98, 24.8, 0.3 }, { 80, 27.0, 0.3 }, { 60, 29.5, 0.3 }, { 44, 30.4, 0.3 }, { 30, 31.6, 0.3 } }, PIN)
    SidePath(decor, sp, { { 22, 36.5, 0.28 }, { 0, 37.2, 0.28 }, { -30, 38.2, 0.28 }, { -52, 39.0, 0.28 } }, PIN)
    -- big rear wing + bar + antennas + push bar
    local tz = M.TopZ(sp, -96)
    for _, s in ipairs({ 1, -1 }) do RBox(trim, s * 16, -96, tz + 4.2, 1.2, 4.0, 4.4, C.black, { p = 0.3 }) end
    RBox(trim, 0, -98, tz + 8.4, 31, 8.0, 0.9, C.black, { p = 0.25, pitch = 4 })
    LightBar(B, sp, -4, 21)
    for k, x in ipairs({ 9, -9, 20, -20, 1 }) do Antenna(trim, sp, x, -26 - k * 8, 9 + (k % 3) * 2) end
    PushBar(trim, sp, { halfW = 22, zLo = 11, zHi = 31, t = 1.4, depth = 6, y = y1 + 4.4, bars = { 30, 21, 13.5 } })
end

-- ------------------------------------------------------------------ Chevrolet Express police van
BUILD.expvan = function(B, sp, variant)
    local trim, decor, lamp = B.trim, B.decor, B.lamp
    local y1, y0, hw = sp.y1, sp.y0, sp.hw
    -- big black bumper + valance, black grille slots, square headlights, wide amber turn lamps
    RBox(trim, 0, y1 - 1.6, 22.0, hw * 0.93, 5.0, 4.6, C.black, { p = 0.28 })
    RBox(trim, 0, y1 - 0.4, 15.8, hw * 0.80, 3.4, 1.8, C.ink, { p = 0.3 })
    RBox(trim, 0, y1 + 0.25, 41.2, 18.5, 1.3, 2.6, C.ink, { p = 0.25, flat = true })
    for k = -1, 1 do RBox(trim, 0, y1 + 0.9, 41.2 + k * 1.6, 17.2, 0.25, 0.22, { 70, 74, 82 }, { p = 0.3, flat = true, segU = 6, segV = 4 }) end
    for _, s in ipairs({ 1, -1 }) do
        RBox(trim, s * 25.5, y1 + 0.1, 33.5, 18.0, 1.3, 7.2, C.black, { p = 0.25, flat = true })                   -- black headlight surround
        RBox(lamp, s * 30.0, y1 + 0.6, 36.8, 3.6, 1.2, 3.0, { 236, 240, 248 }, { p = 0.3, flat = true })           -- headlight
        RBox(lamp, s * 22.5, y1 + 0.7, 29.6, 11.0, 1.2, 2.3, AMBER, { p = 0.3, flat = true })                      -- wide amber turn lamp
        RBox(lamp, s * (hw - 2.2), y0 - 0.2, 52, 2.2, 1.5, 8.5, C.tail, { p = 0.3, flat = true })                  -- tall tail lamps
    end
    Plate(trim, 0, y1 + 0.3, 21.0, 6.2)
    -- tall push bar
    PushBar(trim, sp, { halfW = 20, zLo = 18, zHi = 48, t = 2.0, depth = 8, y = y1 + 5.4, upright = 14, bars = { 46, 34, 22 } })
    -- big black mirrors on arms
    for _, s in ipairs({ 1, -1 }) do
        local m = Meta(sp, 54)
        RBox(trim, s * (m.hw + 4.6), 52, 68, 2.2, 3.2, 6.2, C.black, { p = 0.4 })
        RBox(trim, s * (m.hw + 1.4), 56, 69.5, 3.2, 0.9, 0.9, C.black, { p = 0.4 })
        RBox(trim, s * (m.hw + 1.4), 56, 62.5, 3.2, 0.9, 0.9, C.black, { p = 0.4 })
    end
    Seam(decor, sp, 54, sp.z0 + 6, 55); Seam(decor, sp, 12, sp.z0 + 6, 55)
    Handle(trim, sp, 16, 51, C.black, 1.6)
    -- stripes (match the van photo): upper stripe sweeps up from the fender, lower stripe on door + panel
    SidePath(decor, sp, { { 89, 47.6, 0.1 }, { 82, 48.0, 0.9 }, { 75, 48.3, 1.3 } }, BLUE)
    SidePath(decor, sp, { { 55, 49.6, 1.3 }, { 30, 51.0, 1.3 }, { 12, 52.2, 1.3 }, { -98, 52.2, 1.3 } }, BLUE)
    SidePath(decor, sp, { { 47, 28.7, 0.1 }, { 36, 28.7, 1.2 }, { -36, 28.7, 1.2 }, { -38, 28.7, 0.2 } }, BLUE)
    SidePath(decor, sp, { { -76, 33.0, 0.2 }, { -79, 33.0, 1.2 }, { -98, 33.0, 1.2 }, { -101, 33.0, 0.2 } }, BLUE)
    -- rear doors: windows + seam + plate
    RBox(decor, 0, y0 - 0.18, 50, 0.22, 0.12, 36, C.gasket, { p = 0.3, flat = true, segU = 4, segV = 4 })
    for _, s in ipairs({ -1, 1 }) do RBox(decor, s * 17, y0 - 0.2, 70, 12, 0.1, 9.5, C.glassTint, { p = 0.25, flat = true, segU = 6, segV = 4 }) end
    Plate(trim, 20, y0 - 0.3, 38.5, 5.2)
    LightBar(B, sp, 42, 24)
    Antenna(trim, sp, -30, 20, 8)
    RBox(B.paint, 0, y0 + 2.2, 24, hw * 0.9, 3.4, 3.2, C.black, { p = 0.28, flat = true })
end

-- ------------------------------------------------------------------ Lenco-style armored SWAT truck
BUILD.bearcat = function(B, sp, variant)
    local trim, decor, lamp = B.trim, B.decor, B.lamp
    local y1, y0, hw = sp.y1, sp.y0, sp.hw
    -- armored front: black grille (vertical slats), caged headlights, big bumper, fog lights, plate
    RBox(trim, 0, y1 - 1.8, 28.0, hw * 0.92, 5.0, 6.0, C.black, { p = 0.2 })
    RBox(trim, 0, y1 - 0.6, 21.0, hw * 0.74, 3.8, 1.6, C.ink, { p = 0.2 })
    RBox(trim, -16, y1 + 0.2, 44.0, 14.0, 1.3, 6.4, C.ink, { p = 0.2, flat = true })
    for k = -5, 5 do RBox(trim, -16 + k * 2.6, y1 + 0.8, 44.0, 0.5, 0.4, 6.0, { 52, 54, 62 }, { p = 0.3, flat = true, segU = 4, segV = 4 }) end
    for _, s in ipairs({ 1, -1 }) do
        RBox(trim, s * 34.0, y1 + 0.2, 43.0, 6.2, 1.4, 6.8, C.ink, { p = 0.25, flat = true })                     -- cage
        RBox(lamp, s * 34.0, y1 + 0.9, 46.0, 3.4, 0.8, 2.8, { 236, 240, 248 }, { p = 0.3, flat = true })
        RBox(lamp, s * 34.0, y1 + 0.9, 39.4, 3.4, 0.8, 2.2, { 236, 240, 248 }, { p = 0.3, flat = true })
        RBox(lamp, s * 38.6, y1 + 0.5, 43.0, 1.2, 1.0, 6.2, AMBER, { p = 0.3, flat = true })
        RBox(lamp, s * 24.0, y1 + 0.2, 27.5, 2.0, 1.4, 2.0, { 236, 240, 248 }, { p = 0.8, flat = true })
        RBox(lamp, s * 36.0, y0 - 0.2, 60, 2.6, 1.5, 3.0, { 120, 14, 16 }, { p = 0.3, flat = true })
    end
    Plate(trim, 0, y1 + 0.3, 27.0, 6.4)
    -- big push bar with integrated light bar and strobes
    PushBar(trim, sp, { halfW = 31, zLo = 22, zHi = 56, t = 2.6, depth = 8, y = y1 + 6.0, upright = 20, bars = { 54, 44, 30 } })
    RBox(trim, 0, y1 + 7.0, 57.5, 14, 1.6, 1.4, C.ink, { p = 0.3 })
    RBox(B.R, 12, y1 + 7.9, 57.8, 2.4, 0.5, 0.7, { 255, 34, 34 }, { p = 0.3, flat = true })
    RBox(B.L, -12, y1 + 7.9, 57.8, 2.4, 0.5, 0.7, { 20, 64, 255 }, { p = 0.3, flat = true })
    -- angular raised hood center + vent, thick fender flares
    local ty = 80
    RBox(B.paint, 0, ty, M.TopZ(sp, ty) + 1.6, 17, 18, 2.3, C.white, { p = 0.14 })
    TopPatch(trim, sp, ty + 10, ty + 15, -9, -1, C.ink, 0.45)
    for k = 0, 3 do TopPatch(trim, sp, ty + 10.6 + k * 1.2, ty + 11.1 + k * 1.2, -8.4, -1.6, { 70, 72, 80 }, 0.6) end
    for _, w in ipairs(sp.wheels) do ArcBand(B.paint, sp, w, 6.5, 2.4, C.white) end
    -- side: mirrors, door window frame, door handle + armor details, gun-port windows
    for _, s in ipairs({ 1, -1 }) do
        local m = Meta(sp, 46)
        RBox(trim, s * (m.hw + 6.0), 44, 77, 2.4, 3.4, 8.4, C.black, { p = 0.3 })
        RBox(trim, s * (m.hw + 6.9), 44, 70.5, 0.5, 0.6, 0.6, AMBER, { p = 0.3, flat = true })
        RBox(trim, s * (m.hw + 2.0), 47, 75, 4.4, 1.0, 1.0, C.black, { p = 0.3 })
        -- steel running board with steps
        RBox(trim, s * (hw + 3.2), -8, 25.5, 3.6, 30, 0.9, { 188, 192, 200 }, { p = 0.2 })
        for _, sy in ipairs({ 12, -26 }) do RBox(trim, s * (hw + 1.6), sy, 21.5, 1.4, 1.6, 3.6, C.black, { p = 0.3 }) end
    end
    for _, y in ipairs({ -12, -34, -58, -82 }) do
        local m = Meta(sp, y)
        for _, s in ipairs({ 1, -1 }) do
            WallPanel(decor, s, s * (m.hw + 0.12), y - 6.5, y + 6.5, 86.5, 96.5, C.ink, true)               -- gun-port window
            WallPanel(decor, s, s * (m.hw + 0.20), y - 5.4, y + 5.4, 87.7, 95.3, { 40, 46, 58 }, true)
        end
    end
    for _, y in ipairs({ 4, -46 }) do Handle(trim, sp, y, 56, C.black, 2.4) end
    Seam(decor, sp, 42, sp.z0 + 8, 76); Seam(decor, sp, -12, sp.z0 + 8, 96)
    -- roof: light bar + flood lights, cupola, long roof rails, antennas
    LightBar(B, sp, 38, 24)
    local tz = M.TopZ(sp, 38)
    for _, s in ipairs({ 1, -1 }) do RBox(trim, s * 28.0, 38, tz + 3.6, 2.2, 2.4, 2.4, C.black, { p = 0.25 }) end
    local cz = M.TopZ(sp, -22)
    RBox(trim, 0, -22, cz + 3.0, 17, 17, 3.0, C.black, { p = 0.55 })
    RBox(trim, 0, -22, cz + 6.2, 13.5, 13.5, 0.9, { 52, 54, 60 }, { p = 0.5 })
    for _, s in ipairs({ 1, -1 }) do RBox(trim, s * 36, -50, cz + 1.4, 0.9, 52, 0.9, C.black, { p = 0.3 }) end
    Antenna(trim, sp, 30, -86, 10)
    -- rear: double-door seam, step bumper, plate
    RBox(decor, 0, y0 - 0.2, 60, 0.22, 0.12, 30, C.gasket, { p = 0.3, flat = true, segU = 4, segV = 4 })
    RBox(B.paint, 0, y0 + 2.0, 24, hw * 0.88, 3.2, 3.0, C.black, { p = 0.28, flat = true })
    Plate(trim, 24, y0 - 0.3, 34, 5.6)
end

-- ------------------------------------------------------------------ generic builders for the remaining vehicles
local function Generic(B, sp, variant)
    local trim, decor, lamp = B.trim, B.decor, B.lamp
    local y1, y0, hw = sp.y1, sp.y0, sp.hw
    local isSedan = (sp.key == "sedan")
    Bumpers(B, sp, isSedan and 23.5 or 22, 4.6, isSedan and 23.5 or 22, 4.6)
    RBox(trim, 0, y1 - 0.8, isSedan and 16.5 or 16, hw * 0.74, 3.2, 1.6, C.ink, { p = 0.3 })
    local gz = isSedan and 33 or 36
    RBox(trim, 0, y1 + 0.15, gz, 16, 1.4, 3.6, C.ink, { p = 0.25, flat = true })
    for k = -1, 1 do RBox(trim, 0, y1 + 0.9, gz + k * 2.1, 15, 0.3, 0.28, C.steel, { p = 0.3, flat = true, segU = 6, segV = 4 }) end
    for _, s in ipairs({ 1, -1 }) do
        RBox(lamp, s * hw * 0.64, y1 + 0.2, isSedan and 34 or 38, 5.8, 1.6, 3.1, C.headlight, { p = 0.3, flat = true })
        RBox(lamp, s * (hw * 0.64 + 9), y1 + 0.2, (isSedan and 34 or 38) - 0.6, 2.4, 1.4, 1.8, C.amber, { p = 0.3, flat = true })
        RBox(lamp, s * hw * 0.62, y0 - 0.2, isSedan and 36 or 46, 6.4, 1.5, 3.2, C.tail, { p = 0.3, flat = true })
    end
    Plate(trim, 0, y0 - 0.15, isSedan and 27.5 or 36, 6.2)
    Mirror(trim, sp, sp.mirror.y, sp.mirror.z, C.black)
    for _, y in ipairs(isSedan and { 22, -10, -45 } or { 46, -8 }) do Seam(decor, sp, y, sp.z0 + 6, sp.belt and sp.belt - 3 or 46) end
    Handle(trim, sp, isSedan and 4 or 14, isSedan and 41 or 44, isSedan and C.chrome or C.black, 3.2)
    if variant == "suspect" and isSedan then
        TopPatch(trim, sp, -34, 4, -3, 3, C.ink, 0.12)
    end
    -- belt molding
    if isSedan then SideRibbon(decor, sp, -84, 84, 31, 0.5, C.black) end
end

BUILD.sedan = Generic
BUILD.van = Generic

BUILD.coroner = function(B, sp, variant)
    Generic(B, sp, variant)
    SideRibbon(B.decor, sp, -100, 40, 47, 0.9, GOLD)
    SideRibbon(B.decor, sp, -90, 26, 28.5, 1.0, { 190, 194, 202 })
    LightBar(B, sp, sp.lightY, 21, { L = { 255, 170, 20 }, R = { 255, 170, 20 } })
end

BUILD.ambulance = function(B, sp, variant)
    Generic(B, sp, variant)
    local trim, decor = B.trim, B.decor
    SideRibbon(decor, sp, -104, -12, 44, 2.4, C.red)
    SideRibbon(decor, sp, -104, -12, 34.5, 0.9, C.red)
    SideRibbon(decor, sp, -104, -12, sp.boxRoof - 12, 1.0, C.red)
    LightBar(B, sp, sp.lightY + 8, 22, { L = { 255, 34, 34 }, R = { 255, 34, 34 } })
    for _, y in ipairs({ -100, -18 }) do
        for _, s in ipairs({ 1, -1 }) do RBox(B.strobeA, s * (sp.hw - 1.4), y, sp.boxRoof - 3.4, 0.9, 2.2, 1.5, { 255, 30, 30 }, { p = 0.4, flat = true }) end
    end
    local tz = M.TopZ(sp, -60)
    RBox(trim, 0, -60, tz + 2.2, 9, 7, 2.2, C.white, { p = 0.4 })
    RBox(B.paint, 0, sp.y0 + 0.6, 21, sp.hw * 0.9, 3.2, 0.9, { 200, 204, 210 }, { p = 0.3 })
end

BUILD.fire = function(B, sp, variant)
    Generic(B, sp, variant)
    local trim, decor = B.trim, B.decor
    SideRibbon(decor, sp, -104, 60, sp.boxRoof - 49, 1.8, C.white)
    SideRibbon(decor, sp, -104, 60, sp.boxRoof - 53, 0.8, GOLD)
    for _, by in ipairs({ -22, -52, -82 }) do
        for _, s in ipairs({ 1, -1 }) do
            local m = Meta(sp, by)
            RBox(decor, s * (m.hw + 0.3), by, 62, 0.35, 12, 11.5, { 178, 182, 190 }, { p = 0.2, flat = true, segU = 6, segV = 4 })
            RBox(decor, s * (m.hw + 0.6), by, 62, 0.25, 10.5, 0.6, { 70, 72, 78 }, { p = 0.2, flat = true, segU = 6, segV = 4 })
        end
    end
    LightBar(B, sp, sp.lightY + 4, 26, { L = { 255, 34, 34 }, R = { 255, 34, 34 } })
    local tz = M.TopZ(sp, -50)
    for _, s in ipairs({ 1, -1 }) do RBox(trim, s * 18, -52, tz + 1.2, 1.0, 46, 1.0, C.steel, { p = 0.25 }) end
    for ly = -92, -12, 14 do RBox(trim, 0, ly, tz + 1.2, 18, 0.7, 0.7, C.steel, { p = 0.25 }) end
    RBox(B.paint, 0, sp.y1 + 0.2, 21, sp.hw * 0.95, 4.2, 4.2, { 210, 214, 222 }, { p = 0.28 })
end

-- ============================================================================
-- BUILD + CACHE
-- ============================================================================
M.BUILD = BUILD
M.H = { RBox = RBox, V = V, Tri = Tri, Quad = Quad, WallPanel = WallPanel, Revolve = Revolve, C = C, Curve = Curve, Smooth = Smooth, Lerp = Lerp, Norm3 = Norm3, Cross = Cross,
    -- surface-attached helpers (used by the emergency-vehicle detail builders in cl_tbmg_vehicle_rescue.lua)
    SidePath = SidePath, SideRibbon = SideRibbon, Seam = Seam, Handle = Handle, ArcBand = ArcBand, TopPatch = TopPatch, Mirror = Mirror,
    Spotlight = Spotlight, PushBar = PushBar, LightBar = LightBar, Antenna = Antenna, Plate = Plate, Meta = Meta, WallOK = WallOK, Generic = Generic }

local function NewBufs()
    return { paint = {}, glass = {}, liner = {}, trim = {}, decor = {}, lamp = {}, L = {}, C = {}, R = {}, strobeA = {} }
end

local WHEEL_CACHE = {}
local function GetWheelSet(sp)
    local w = sp.wheel
    local key = w.style .. "_" .. w.tr .. "_" .. w.tw
    if not WHEEL_CACHE[key] then
        WHEEL_CACHE[key] = { R = BuildWheel(w.style, w.tr, w.tw, 1), L = BuildWheel(w.style, w.tr, w.tw, -1) }
    end
    return WHEEL_CACHE[key]
end

local function BuildVariant(variant)
    local sp = SPECS[VARIANT_TO_TYPE[variant]]
    local B = NewBufs()
    if not sp.custom then B.paint, B.glass, B.liner = BuildBody(sp) end   -- custom specs (semi tractor ...) assemble their own shell
    M.Yield()
    local fn = BUILD[sp.key] or Generic
    fn(B, sp, variant)
    M.Yield()
    local out = { sp = sp, variant = variant, lb = B.lb, wheels = GetWheelSet(sp) }
    for _, k in ipairs({ "paint", "glass", "liner", "trim", "decor", "lamp", "L", "C", "R", "strobeA" }) do
        out[k] = Compile(B[k])
    end
    return out
end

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
local PaintMat = CreateMaterial("tbmg_veh_paint_v2", "UnlitGeneric", {
    ["$basetexture"] = "color/white", ["$vertexcolor"] = "1", ["$nocull"] = "1",
})
local GlassMat = CreateMaterial("tbmg_veh_glass_v2", "UnlitGeneric", {
    ["$basetexture"] = "color/white", ["$vertexcolor"] = "1", ["$vertexalpha"] = "1", ["$translucent"] = "1", ["$nocull"] = "1",
})

local function DrawList(list)
    for i = 1, #list do list[i]:Draw() end
end

local function EntityMatrix(ent, sp)
    local m = Matrix()
    m:SetTranslation(ent:GetPos())
    m:SetAngles(ent:GetAngles())
    if sp and sp.yawOff then m:Rotate(Angle(0, sp.yawOff, 0)) end
    return m
end

local function LightTint(ent)
    local lc = render.GetLightColor(ent:GetPos() + Vector(0, 0, 44))
    return max(Clamp01(0.62 + lc.x * 0.50), 0.58), max(Clamp01(0.62 + lc.y * 0.50), 0.58), max(Clamp01(0.64 + lc.z * 0.50), 0.60)
end

-- Spinning, steering tire + rim meshes at the real wheel positions of this body
function M.DrawWheels(ent, vm, steerDeg, spinDeg)
    local tr, tg, tb = LightTint(ent)
    render.SetMaterial(PaintMat)
    render.SetColorModulation(tr, tg, tb)
    for _, w in ipairs(vm.sp.wheels) do
        for _, side in ipairs({ 1, -1 }) do
            local set = (side > 0) and vm.wheels.R or vm.wheels.L
            local m = EntityMatrix(ent, vm.sp)
            m:Translate(Vector(side * w.x, w.y, w.z))
            if w.front then m:Rotate(Angle(0, steerDeg or 0, 0)) end
            local st = Matrix()
            st:SetTranslation(m:GetTranslation())
            st:SetAngles(m:GetAngles())
            m:Rotate(Angle(0, 0, -(spinDeg or 0)))
            cam.PushModelMatrix(m)
                DrawList(set.spin)
            cam.PopModelMatrix()
            if set.static and set.static[1] then
                cam.PushModelMatrix(st)
                    DrawList(set.static)
                cam.PopModelMatrix()
            end
        end
    end
    render.SetColorModulation(1, 1, 1)
end

-- Opaque body layers
function M.Draw(ent, vm, variant, r, g, b, sirenOn)
    local tr, tg, tb = LightTint(ent)
    local now = CurTime()
    local flash = (floor(now * 8.5) % 2 == 0)
    local lvL = sirenOn and ((not flash) and 1.0 or 0.22) or 0.5
    local lvR = sirenOn and (flash and 1.0 or 0.22) or 0.5

    cam.PushModelMatrix(EntityMatrix(ent, vm.sp))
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

-- Translucent windows (drawn after the opaque body)
function M.DrawGlass(ent, vm)
    cam.PushModelMatrix(EntityMatrix(ent, vm.sp))
    render.SetMaterial(GlassMat)
    render.SetColorModulation(1, 1, 1)
    DrawList(vm.glass)
    cam.PopModelMatrix()
end
