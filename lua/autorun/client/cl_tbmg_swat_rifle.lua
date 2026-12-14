--[[===========================================================================
    MCPD SWAT Rifle model, built in code: a short AR carbine with a railed
    handguard, curved magazine, holographic sight with flip magnifier, laser box,
    weapon light, suppressor and collapsible stock. +X is the muzzle, +Z is up, +Y is the gun's left side.
    Used by weapon_mcpd_rifle (hands and world) and the rifle slung on SWAT backs.
===========================================================================--]]

if not CLIENT then return end

TBMG_SWATGUN = TBMG_SWATGUN or {}

-- name        r    g    b   shine
local ANOD   = { 50,  53,  60, 0.24 }
local RAIL   = { 44,  47,  54, 0.34 }
local POLY   = { 37,  38,  43, 0.10 }
local RUBBER = { 25,  25,  27, 0.03 }
local STEEL  = { 84,  89,  99, 0.55 }
local MAGCOL = { 43,  45,  51, 0.22 }
local DARK   = { 17,  18,  21, 0.06 }
local BORE   = {  5,   5,   6, 0.00 }
local TAN    = { 92,  80,  58, 0.12 }
local RED    = { 235, 45,  35, 0, glow = true }
local WHITE  = { 225, 228, 232, 0, glow = true }
local LENS   = { 185, 222, 255, 0, glow = true }
local HOLO   = { 255, 60,  40, 0, glow = true }
local LABEL  = { 232, 190, 40, 0, glow = true }
local INK    = {  20, 18,  12, 0, glow = true }

local sqrt, min, max, cos, sin, pi = math.sqrt, math.min, math.max, math.cos, math.sin, math.pi

local function Norm(x, y, z)
    local l = sqrt(x * x + y * y + z * z)
    if l < 1e-6 then return 0, 0, 1 end
    return x / l, y / l, z / l
end

local L1x, L1y, L1z = Norm(0.30, 0.50, 0.82)     -- key light
local L2x, L2y, L2z = Norm(-0.25, -0.80, 0.30)   -- fill from the other side
local Hx, Hy, Hz    = Norm(-0.10, 0.55, 0.83)    -- where the shine sits

local tris      -- flat list: x, y, z, nx, ny, nz, r, g, b  (3 vertices per triangle)

local function Vert(p, nx, ny, nz, col, tone)
    local r, g, b = col[1], col[2], col[3]
    if not col.glow then
        local k = (0.52 + 0.78 * max(0, nx * L1x + ny * L1y + nz * L1z) + 0.34 * max(0, nx * L2x + ny * L2y + nz * L2z)) * tone
        local s = max(0, nx * Hx + ny * Hy + nz * Hz) ^ 12 * col[4] * 120
        r, g, b = min(255, r * k + s), min(255, g * k + s), min(255, b * k + s * 1.08)
    end
    local n = #tris
    tris[n + 1], tris[n + 2], tris[n + 3] = p[1], p[2], p[3]
    tris[n + 4], tris[n + 5], tris[n + 6] = nx, ny, nz
    tris[n + 7], tris[n + 8], tris[n + 9] = r, g, b
end

local function Tri(a, b, c, nx, ny, nz, col, ta, tb, tc)
    Vert(a, nx, ny, nz, col, ta or 1)
    Vert(b, nx, ny, nz, col, tb or 1)
    Vert(c, nx, ny, nz, col, tc or 1)
end

local function Quad(a, b, c, d, nx, ny, nz, col)
    Tri(a, b, c, nx, ny, nz, col)
    Tri(a, c, d, nx, ny, nz, col)
end

-- ---------------------------------------------------------------- shapes

-- ear clipping, for side outlines that bend inwards
local function Cut(pts)
    local idx, out = {}, {}
    for i = 1, #pts do idx[i] = i end
    local function cross(a, b, c) return (b[1] - a[1]) * (c[2] - a[2]) - (b[2] - a[2]) * (c[1] - a[1]) end
    local guard = 0
    while #idx > 3 and guard < 400 do
        guard = guard + 1
        local cut = false
        for i = 1, #idx do
            local ia, ib, ic = idx[(i - 2) % #idx + 1], idx[i], idx[i % #idx + 1]
            local a, b, c = pts[ia], pts[ib], pts[ic]
            if cross(a, b, c) > 1e-9 then
                local clear = true
                for _, j in ipairs(idx) do
                    local p = pts[j]
                    if j ~= ia and j ~= ib and j ~= ic and cross(a, b, p) >= 0 and cross(b, c, p) >= 0 and cross(c, a, p) >= 0 then
                        clear = false
                        break
                    end
                end
                if clear then
                    out[#out + 1] = { ia, ib, ic }
                    table.remove(idx, i)
                    cut = true
                    break
                end
            end
        end
        if not cut then break end
    end
    if #idx == 3 then out[#out + 1] = { idx[1], idx[2], idx[3] } end
    return out
end

--- A side outline { x,z, x,z, ... } made solid from y0 to y1, with bevelled edges
local function Prism(flat, y0, y1, col, bevel)
    local pts = {}
    for i = 1, #flat, 2 do pts[#pts + 1] = { flat[i], flat[i + 1] } end
    local area = 0
    for i = 1, #pts do
        local a, b = pts[i], pts[i % #pts + 1]
        area = area + a[1] * b[2] - b[1] * a[2]
    end
    if area < 0 then
        local rev = {}
        for i = #pts, 1, -1 do rev[#rev + 1] = pts[i] end
        pts = rev
    end

    local n = #pts
    local edge = {}      -- outward normal of each edge in the x/z plane
    for i = 1, n do
        local a, b = pts[i], pts[i % n + 1]
        local x, _, z = Norm(b[2] - a[2], 0, a[1] - b[1])
        edge[i] = { x, z }
    end

    bevel = min(bevel or 0.12, (y1 - y0) * 0.45)
    local inset = {}
    for i = 1, n do
        local p, q = edge[(i - 2) % n + 1], edge[i]
        local d = max(0.35, 1 + p[1] * q[1] + p[2] * q[2])
        inset[i] = { pts[i][1] - bevel * (p[1] + q[1]) / d, pts[i][2] - bevel * (p[2] + q[2]) / d }
    end

    local lo, hi = 1e9, -1e9
    for i = 1, n do lo, hi = min(lo, pts[i][2]), max(hi, pts[i][2]) end
    local function tone(z) return 0.92 + 0.16 * (z - lo) / max(0.01, hi - lo) end

    for _, t in ipairs(Cut(inset)) do
        local a, b, c = inset[t[1]], inset[t[2]], inset[t[3]]
        for _, side in ipairs({ { y1, 1 }, { y0, -1 } }) do
            local y, s = side[1], side[2]
            Tri({ a[1], y, a[2] }, { b[1], y, b[2] }, { c[1], y, c[2] }, 0, s, 0, col, tone(a[2]), tone(b[2]), tone(c[2]))
        end
    end

    for i = 1, n do
        local j = i % n + 1
        local a, b, ai, bi = pts[i], pts[j], inset[i], inset[j]
        local ex, ez = edge[i][1], edge[i][2]
        Quad({ a[1], y0 + bevel, a[2] }, { b[1], y0 + bevel, b[2] }, { b[1], y1 - bevel, b[2] }, { a[1], y1 - bevel, a[2] }, ex, 0, ez, col)
        local nx, ny, nz = Norm(ex, 1, ez)
        Quad({ a[1], y1 - bevel, a[2] }, { b[1], y1 - bevel, b[2] }, { bi[1], y1, bi[2] }, { ai[1], y1, ai[2] }, nx, ny, nz, col)
        nx, ny, nz = Norm(ex, -1, ez)
        Quad({ a[1], y0 + bevel, a[2] }, { b[1], y0 + bevel, b[2] }, { bi[1], y0, bi[2] }, { ai[1], y0, ai[2] }, nx, ny, nz, col)
    end
end

local function Box(x0, x1, y0, y1, z0, z1, col, bevel)
    Prism({ x0, z0, x1, z0, x1, z1, x0, z1 }, y0, y1, col, bevel or 0.07)
end

--- A tube. axis 1 = along the barrel, 2 = sideways, 3 = up and down.
local function Cyl(axis, from, to, u, v, r0, r1, sides, col, turn)
    local function P(t, a, r)
        local c, s = cos(a) * r, sin(a) * r
        if axis == 1 then return { t, u + c, v + s } end
        if axis == 2 then return { u + c, t, v + s } end
        return { u + c, v + s, t }
    end
    local function N(a, slope)
        local c, s = cos(a), sin(a)
        if axis == 1 then return Norm(slope, c, s) end
        if axis == 2 then return Norm(c, slope, s) end
        return Norm(c, s, slope)
    end
    local slope = (r0 - r1) / max(0.01, to - from)
    for i = 0, sides - 1 do
        local a, b = (turn or 0) + 2 * pi * i / sides, (turn or 0) + 2 * pi * (i + 1) / sides
        local nx, ny, nz = N((a + b) * 0.5, slope)
        if sides > 9 then
            local ax, ay, az = N(a, slope)
            local bx, by, bz = N(b, slope)
            local p, q, s, t = P(from, a, r0), P(from, b, r0), P(to, b, r1), P(to, a, r1)
            Vert(p, ax, ay, az, col, 1) Vert(q, bx, by, bz, col, 1) Vert(s, bx, by, bz, col, 1)
            Vert(p, ax, ay, az, col, 1) Vert(s, bx, by, bz, col, 1) Vert(t, ax, ay, az, col, 1)
        else
            Quad(P(from, a, r0), P(from, b, r0), P(to, b, r1), P(to, a, r1), nx, ny, nz, col)
        end
        for _, cap in ipairs({ { from, r0, -1 }, { to, r1, 1 } }) do
            local at, r, d = cap[1], cap[2], cap[3]
            local mx, my, mz = 0, 0, 0
            if axis == 1 then mx = d elseif axis == 2 then my = d else mz = d end
            Tri(P(at, 0, 0), P(at, a, r), P(at, b, r), mx, my, mz, col)
        end
    end
end

-- ---------------------------------------------------------------- stencil

-- each stroke is x1, y1, x2, y2 in a letter 2 wide and 4 tall
local LETTERS = {
    M = { { 0, 0, 0, 4 }, { 0, 4, 1, 2 }, { 1, 2, 2, 4 }, { 2, 4, 2, 0 } },
    C = { { 2, 4, 0, 4 }, { 0, 4, 0, 0 }, { 0, 0, 2, 0 } },
    P = { { 0, 0, 0, 4 }, { 0, 4, 2, 4 }, { 2, 4, 2, 2 }, { 2, 2, 0, 2 } },
    D = { { 0, 0, 0, 4 }, { 0, 4, 1.4, 4 }, { 1.4, 4, 2, 3 }, { 2, 3, 2, 1 }, { 2, 1, 1.4, 0 }, { 1.4, 0, 0, 0 } },
    T = { { 0, 4, 2, 4 }, { 1, 4, 1, 0 } },
    B = { { 0, 0, 0, 4 }, { 0, 4, 1.6, 4 }, { 1.6, 4, 1.6, 2 }, { 0, 2, 2, 2 }, { 2, 2, 2, 0 }, { 2, 0, 0, 0 } },
    G = { { 2, 4, 0, 4 }, { 0, 4, 0, 0 }, { 0, 0, 2, 0 }, { 2, 0, 2, 2 }, { 2, 2, 1, 2 } },
    O = { { 0, 0, 0, 4 }, { 0, 4, 2, 4 }, { 2, 4, 2, 0 }, { 2, 0, 0, 0 } },
    F = { { 0, 0, 0, 4 }, { 0, 4, 2, 4 }, { 0, 2, 1.4, 2 } },
    N = { { 0, 0, 0, 4 }, { 0, 4, 2, 0 }, { 2, 0, 2, 4 } },
}

--- lettering flat on one side of the gun (side 1 = left, -1 = right), starting at x
local function Stencil(text, x, y, z, size, side, col)
    local u = size / 4
    side, col = side or 1, col or WHITE
    for i = 1, #text do
        for _, l in ipairs(LETTERS[text:sub(i, i)] or {}) do
            local ax, az = x - side * ((i - 1) * 3 * u + l[1] * u), z + l[2] * u
            local bx, bz = x - side * ((i - 1) * 3 * u + l[3] * u), z + l[4] * u
            local dx, _, dz = Norm(bx - ax, 0, bz - az)
            local px, pz, ex, ez = -dz * u * 0.28, dx * u * 0.28, dx * u * 0.2, dz * u * 0.2
            Quad({ ax - ex + px, y, az - ez + pz }, { bx + ex + px, y, bz + ez + pz },
                 { bx + ex - px, y, bz + ez - pz }, { ax - ex - px, y, az - ez - pz }, 0, side, 0, col)
        end
    end
end

-- ---------------------------------------------------------------- the rifle

local function Rail(x0, x1, z)
    Box(x0, x1, -0.50, 0.50, z, z + 0.28, RAIL, 0.05)
    local x = x0 + 0.12
    while x + 0.36 <= x1 do
        Prism({ x, z + 0.28, x + 0.36, z + 0.28, x + 0.32, z + 0.56, x + 0.04, z + 0.56 }, -0.62, 0.62, RAIL, 0.09)
        x = x + 0.62
    end
end

local function Receivers()
    -- upper
    Prism({ -16.0, 0.0, -1.5, 0.0, -1.5, 1.72, -15.3, 1.72, -16.0, 1.25 }, -1.04, 1.04, ANOD, 0.3)
    Rail(-15.6, -1.5, 1.70)
    -- lower, with the flared magazine well
    Prism({ -16.2, 0.05, -16.2, -1.15, -15.4, -1.72, -8.4, -1.72, -8.3, -3.25, -7.9, -3.55, -3.35, -3.55, -3.0, -3.05,
            -3.25, -1.0, -2.3, 0.05 }, -0.92, 0.92, ANOD, 0.2)
    Prism({ -8.5, -3.15, -3.05, -3.0, -3.2, -3.75, -8.1, -3.75 }, -1.0, 1.0, ANOD, 0.14)      -- well lip
    Box(-16.0, -1.6, -0.98, 0.98, -0.06, 0.06, DARK, 0.02)                                     -- the seam
    Stencil("MCPD", -3.9, 0.93, -2.55, 0.8, 1)
    for _, p in ipairs({ { -15.1, -0.55 }, { -11.0, -0.55 }, { -3.9, -0.55 } }) do
        Cyl(2, -1.12, 1.12, p[1], p[2], 0.21, 0.21, 10, STEEL)                                 -- takedown pins
        Cyl(2, -1.14, 1.14, p[1], p[2], 0.09, 0.09, 8, DARK)
    end

    -- right side: ejection port, open dust cover, brass deflector, forward assist
    Box(-9.7, -5.7, -1.08, -0.98, 0.34, 1.38, BORE, 0.02)
    Box(-9.3, -6.1, -1.11, -1.00, 0.60, 1.08, STEEL, 0.03)
    Box(-7.4, -7.0, -1.13, -1.00, 0.66, 1.02, DARK, 0.02)
    Prism({ -9.8, 0.30, -5.6, 0.30, -5.8, -0.22, -9.6, -0.22 }, -1.22, -1.04, ANOD, 0.05)
    Cyl(1, -9.9, -5.5, -1.14, 0.32, 0.09, 0.09, 8, STEEL)
    Prism({ -11.0, 0.25, -9.8, 0.25, -9.8, 1.35, -10.3, 1.45 }, -1.48, -1.0, ANOD, 0.14)
    Cyl(1, -12.8, -11.3, -1.14, 0.90, 0.36, 0.36, 10, ANOD)
    Cyl(1, -13.15, -12.8, -1.14, 0.90, 0.42, 0.42, 10, STEEL)
    Cyl(2, -1.20, -0.9, -7.9, -1.10, 0.34, 0.34, 10, STEEL)                                    -- mag release

    -- left side: selector with its two marks, bolt catch
    Cyl(2, 0.88, 1.08, -12.4, -0.72, 0.40, 0.40, 12, STEEL)
    Prism({ -12.55, -0.56, -11.0, -0.80, -11.0, -1.02, -12.55, -0.92 }, 1.02, 1.18, STEEL, 0.05)
    Box(-12.55, -12.3, 0.90, 0.95, -0.22, 0.02, WHITE, 0.01)
    Box(-11.25, -11.0, 0.90, 0.95, -0.60, -0.36, RED, 0.01)
    Prism({ -8.25, 0.15, -7.45, 0.15, -7.35, -0.5, -7.6, -1.25, -8.05, -1.25, -8.0, -0.5 }, 0.90, 1.12, STEEL, 0.06)

    -- charging handle
    Box(-16.7, -15.5, -0.55, 0.55, 1.32, 1.70, ANOD, 0.08)
    Box(-17.0, -16.4, -1.18, 1.18, 1.34, 1.72, ANOD, 0.12)
    for _, y in ipairs({ -1.0, -0.72, 0.72, 1.0 }) do Box(-17.06, -16.99, y - 0.07, y + 0.07, 1.36, 1.70, DARK, 0.01) end
end

local function Controls()
    -- trigger guard and trigger
    Prism({ -12.2, -3.02, -8.35, -2.90, -8.35, -3.22, -12.1, -3.34 }, -0.32, 0.32, ANOD, 0.08)
    Box(-8.62, -8.30, -0.32, 0.32, -3.10, -1.65, ANOD, 0.08)
    Prism({ -10.55, -1.65, -9.95, -1.65, -10.05, -2.35, -9.75, -2.92, -10.12, -3.0, -10.5, -2.4 }, -0.17, 0.17, STEEL, 0.05)

    -- pistol grip
    Prism({ -14.9, -1.45, -11.35, -1.55, -11.55, -2.35, -11.95, -2.95, -11.85, -3.4, -12.3, -4.0, -12.25, -4.5,
            -12.95, -6.35, -13.3, -6.65, -15.35, -6.25, -15.15, -5.45, -14.35, -3.3, -14.3, -2.25 }, -0.72, 0.72, POLY, 0.28)
    for row = 0, 7 do
        local z, x = -2.9 - row * 0.4, -13.75 - row * 0.13
        for k = 0, 2 do
            Box(x + k * 0.46, x + k * 0.46 + 0.24, -0.76, 0.76, z, z + 0.2, RUBBER, 0.03)
        end
    end
    Prism({ -15.45, -6.2, -13.25, -6.62, -13.3, -6.95, -15.5, -6.52 }, -0.76, 0.76, RUBBER, 0.1)
end

local function Magazine()
    local steps, back, front = 9, {}, {}
    for i = 0, steps do
        local z = -3.2 - i * 0.60
        local bend = 0.024 * i * i
        back[i + 1] = { -7.75 + bend, z + i * 0.02 }
        front[i + 1] = { -3.95 + bend * 1.16, z + i * 0.09 }
    end
    local outline = {}
    for i = 1, #back do outline[#outline + 1] = back[i][1] outline[#outline + 1] = back[i][2] end
    for i = #front, 1, -1 do outline[#outline + 1] = front[i][1] outline[#outline + 1] = front[i][2] end
    Prism(outline, -0.62, 0.62, MAGCOL, 0.2)
    -- pressed ribs down both sides
    for _, f in ipairs({ 0.22, 0.50, 0.78 }) do
        for i = 2, steps - 1 do
            local ax = back[i][1] + (front[i][1] - back[i][1]) * f
            local az = back[i][2] + (front[i][2] - back[i][2]) * f
            local bx = back[i + 1][1] + (front[i + 1][1] - back[i + 1][1]) * f
            local bz = back[i + 1][2] + (front[i + 1][2] - back[i + 1][2]) * f
            Prism({ ax - 0.13, az, ax + 0.13, az, bx + 0.13, bz, bx - 0.13, bz }, -0.71, 0.71, MAGCOL, 0.07)
        end
    end
    local b, f = back[#back], front[#front]
    Prism({ b[1] - 0.22, b[2] + 0.12, f[1] + 0.22, f[2] + 0.12, f[1] + 0.15, f[2] - 0.45, b[1] - 0.12, b[2] - 0.45 }, -0.76, 0.76, POLY, 0.16)
end

local function Stock()
    Cyl(1, -22.6, -16.0, 0, 0.72, 0.60, 0.60, 16, ANOD)                          -- buffer tube
    Cyl(1, -16.75, -16.15, 0, 0.72, 0.86, 0.86, 12, STEEL)                        -- castle nut
    Cyl(1, -16.2, -15.95, 0, 0.72, 0.95, 0.95, 12, DARK)
    Prism({ -24.3, 1.6, -18.9, 1.6, -18.3, 1.15, -18.3, 0.05, -19.8, -0.25, -21.0, -0.8, -23.3, -2.95, -24.3, -2.95 },
          -0.84, 0.84, POLY, 0.3)
    Prism({ -23.2, -2.0, -21.5, -0.62, -23.2, -0.35 }, -0.87, 0.87, DARK, 0.04)    -- cut-out
    Box(-23.6, -19.6, -0.92, 0.92, 0.55, 0.78, POLY, 0.08)                         -- side ledge
    Prism({ -21.2, -0.55, -19.35, -0.05, -19.55, -0.65, -20.85, -1.05 }, -0.4, 0.4, RUBBER, 0.1)   -- length lever
    Cyl(2, -0.94, 0.94, -23.1, 0.15, 0.30, 0.30, 10, STEEL)                        -- sling socket
    Cyl(2, -0.96, 0.96, -23.1, 0.15, 0.17, 0.17, 8, BORE)
    Prism({ -25.0, 1.75, -24.25, 1.7, -24.25, -3.05, -25.0, -3.1, -25.25, -0.7 }, -0.95, 0.95, RUBBER, 0.22)
    for z = -2.7, 1.3, 0.5 do Box(-25.34, -25.1, -0.82, 0.82, z, z + 0.24, RUBBER, 0.05) end
    Cyl(2, -1.12, -0.85, -16.05, -0.85, 0.34, 0.34, 10, STEEL)                     -- rear sling loop
end

local function Front()
    Cyl(1, -1.55, -0.85, 0, 0.52, 1.50, 1.50, 14, STEEL)                          -- barrel nut
    Cyl(1, -0.9, 9.2, 0, 0.52, 1.36, 1.36, 8, ANOD, pi / 8)                       -- eight sided handguard
    Cyl(1, 9.2, 9.5, 0, 0.52, 1.36, 1.18, 8, DARK, pi / 8)
    Rail(-1.5, 9.2, 1.70)
    for _, x in ipairs({ 0.1, 2.45, 4.8, 7.15 }) do
        for _, s in ipairs({ -1, 1 }) do
            Box(x, x + 1.55, min(s * 1.22, s * 1.285), max(s * 1.22, s * 1.285), 0.28, 0.76, BORE, 0.02)
        end
        Box(x, x + 1.55, -0.24, 0.24, -0.765, -0.69, BORE, 0.02)
    end

    -- barrel, gas block, flash hider
    Cyl(1, 9.4, 13.6, 0, 0.52, 0.42, 0.42, 14, STEEL)
    Box(10.1, 11.2, -0.56, 0.56, 0.05, 1.45, ANOD, 0.14)
    Cyl(1, 10.3, 11.0, 0, 1.30, 0.20, 0.20, 8, DARK)
    Cyl(1, 13.4, 13.95, 0, 0.52, 0.60, 0.60, 12, STEEL)
    Cyl(1, 13.95, 16.55, 0, 0.52, 0.56, 0.56, 12, ANOD)
    for _, x in ipairs({ 14.35, 15.55 }) do
        Box(x, x + 0.75, -0.60, 0.60, 0.40, 0.66, BORE, 0.02)
        Box(x, x + 0.75, -0.13, 0.13, -0.08, 1.12, BORE, 0.02)
    end
    Cyl(1, 16.55, 17.0, 0, 0.52, 0.66, 0.60, 12, STEEL)
    Cyl(1, 17.0, 17.03, 0, 0.52, 0.30, 0.30, 12, BORE)

    -- angled foregrip
    Prism({ 1.9, -0.6, 7.3, -0.6, 6.9, -1.05, 5.4, -1.25, 3.4, -2.55, 2.5, -2.7, 2.15, -2.45 }, -0.62, 0.62, POLY, 0.24)
    for i = 0, 3 do Box(3.6 + i * 0.5, 3.82 + i * 0.5, -0.66, 0.66, -1.42 + i * 0.12, -1.0 + i * 0.12, RUBBER, 0.03) end

    -- weapon light on the right, clear of the support hand
    Box(5.9, 7.5, -1.62, -1.15, 0.22, 0.86, RAIL, 0.1)
    Cyl(1, 4.9, 5.35, -1.95, 0.52, 0.50, 0.50, 12, DARK)
    Cyl(1, 5.35, 8.5, -1.95, 0.52, 0.44, 0.44, 14, ANOD)
    for _, x in ipairs({ 5.6, 5.95, 6.3 }) do Cyl(1, x, x + 0.18, -1.95, 0.52, 0.49, 0.49, 14, DARK) end
    Cyl(1, 8.5, 9.0, -1.95, 0.52, 0.44, 0.64, 14, ANOD)
    Cyl(1, 9.0, 9.9, -1.95, 0.52, 0.64, 0.64, 14, ANOD)
    Cyl(1, 9.9, 9.94, -1.95, 0.52, 0.50, 0.50, 14, LENS)

    -- laser box on top
    Box(3.4, 6.9, -0.80, 0.80, 2.24, 3.18, TAN, 0.22)
    Box(3.9, 6.3, -0.55, 0.55, 3.14, 3.34, TAN, 0.1)
    for _, y in ipairs({ -0.38, 0.38 }) do
        Cyl(1, 6.88, 7.1, y, 2.70, 0.30, 0.30, 12, DARK)
        Cyl(1, 7.1, 7.13, y, 2.70, 0.18, 0.18, 10, y > 0 and RED or LENS)
    end
    Cyl(2, 0.78, 1.02, 4.5, 2.72, 0.34, 0.34, 10, DARK)
    Cyl(3, 3.3, 3.42, 4.4, 0.0, 0.26, 0.26, 10, DARK)

    -- folded front sight
    Box(7.5, 9.1, -0.66, 0.66, 2.24, 2.56, ANOD, 0.08)
    Prism({ 7.6, 2.56, 8.95, 2.56, 8.7, 2.84, 7.9, 2.84 }, -0.34, 0.34, ANOD, 0.08)
end

--- a tunnel along the barrel: `outer` and `inner` are matching { y, z } outlines
local function Hood(x0, x1, outer, inner, col)
    for i = 1, #outer - 1 do
        local a, b, c, d = outer[i], outer[i + 1], inner[i], inner[i + 1]
        local _, ny, nz = Norm(0, b[2] - a[2], a[1] - b[1])
        if ny * a[1] + nz * (a[2] - 4.1) < 0 then ny, nz = -ny, -nz end
        Quad({ x0, a[1], a[2] }, { x0, b[1], b[2] }, { x1, b[1], b[2] }, { x1, a[1], a[2] }, 0, ny, nz, col)
        Quad({ x0, c[1], c[2] }, { x0, d[1], d[2] }, { x1, d[1], d[2] }, { x1, c[1], c[2] }, 0, -ny * 0.6, -nz * 0.6, DARK)
        Quad({ x0, a[1], a[2] }, { x0, b[1], b[2] }, { x0, d[1], d[2] }, { x0, c[1], c[2] }, -1, 0, 0, col)
        Quad({ x1, a[1], a[2] }, { x1, b[1], b[2] }, { x1, d[1], d[2] }, { x1, c[1], c[2] }, 1, 0, 0, col)
    end
end

--- a cross-head screw facing back towards the shooter
local function Screw(x, y, z)
    Cyl(1, x - 0.07, x, y, z, 0.13, 0.13, 10, STEEL)
    Box(x - 0.09, x - 0.07, y - 0.09, y + 0.09, z - 0.022, z + 0.022, BORE, 0.005)
    Box(x - 0.09, x - 0.07, y - 0.022, y + 0.022, z - 0.09, z + 0.09, BORE, 0.005)
end

--- the holographic sight: rounded hood, buttons under the window, screws, battery box, labels
local function Sights()
    -- base clamped to the rail, with its row of screws and the quick-release lever
    Prism({ -11.1, 2.24, -5.0, 2.24, -5.0, 2.62, -5.5, 2.86, -11.1, 2.86 }, -0.86, 0.86, ANOD, 0.12)
    for _, side in ipairs({ -1, 1 }) do
        for _, x in ipairs({ -10.3, -8.4, -6.5 }) do
            Cyl(2, side * 0.84, side * 0.94, x, 2.48, 0.17, 0.17, 8, STEEL)
            Cyl(2, side * 0.93, side * 0.96, x, 2.48, 0.07, 0.07, 6, BORE)
        end
    end
    Prism({ -9.9, 2.3, -7.3, 2.3, -7.1, 2.62, -9.7, 2.7 }, 0.9, 1.1, STEEL, 0.06)

    -- the control block at the back: two arrow buttons and the round cap between them
    Prism({ -10.9, 2.82, -9.0, 2.82, -9.0, 3.42, -10.6, 3.42, -10.9, 3.2 }, -1.08, 1.08, POLY, 0.14)
    for _, side in ipairs({ 1, -1 }) do
        local y = side * 0.55
        Box(-11.0, -10.86, y - 0.3, y + 0.3, 2.9, 3.22, RUBBER, 0.05)
        local tip, root = side > 0 and 2.96 or 3.16, side > 0 and 3.14 or 2.98      -- down on the left, up on the right
        Tri({ -11.012, y - 0.15, root }, { -11.012, y + 0.15, root }, { -11.012, y, tip }, -1, 0, 0, WHITE)
        Screw(-10.9, side * 0.96, 2.95)
        Screw(-10.6, side * 0.96, 3.3)
    end
    Cyl(1, -11.08, -10.86, 0, 3.06, 0.19, 0.19, 12, RUBBER)

    -- the hood round the window
    local outer = { { 1.1, 3.4 }, { 1.12, 4.5 }, { 1.02, 4.84 }, { 0.76, 5.04 }, { -0.76, 5.04 }, { -1.02, 4.84 }, { -1.12, 4.5 }, { -1.1, 3.4 } }
    local inner = { { 0.84, 3.52 }, { 0.84, 4.46 }, { 0.78, 4.64 }, { 0.6, 4.74 }, { -0.6, 4.74 }, { -0.78, 4.64 }, { -0.84, 4.46 }, { -0.84, 3.52 } }
    Hood(-10.2, -7.1, outer, inner, ANOD)
    Box(-10.2, -7.1, -1.1, 1.1, 3.36, 3.54, ANOD, 0.04)
    for _, side in ipairs({ -1, 1 }) do
        for _, x in ipairs({ -9.7, -7.6 }) do Cyl(2, side * 1.08, side * 1.17, x, 3.72, 0.13, 0.13, 8, STEEL) end
    end

    -- battery box across the front, with its cap
    Box(-7.2, -5.6, -0.96, 0.96, 2.82, 3.5, ANOD, 0.2)
    Cyl(2, -1.02, 1.02, -5.75, 3.1, 0.58, 0.58, 16, ANOD)
    Cyl(2, 1.02, 1.3, -5.75, 3.1, 0.5, 0.5, 16, STEEL)
    Cyl(2, 1.3, 1.34, -5.75, 3.1, 0.3, 0.3, 10, DARK)

    -- the maker's mark (our own brand), the laser warning label and OFF / ON
    for _, side in ipairs({ -1, 1 }) do
        local y = side * 1.135
        local from = side > 0 and -7.5 or -9.9
        Stencil("TBMG", from, y, 4.05, 0.38, side)
        local x0 = side > 0 and -8.75 or -9.95
        Box(x0, x0 + 1.3, y - 0.002, y + 0.002, 3.93, 3.97, WHITE, 0.0005)
        Box(x0, x0 + 1.3, y - 0.002, y + 0.002, 4.53, 4.57, WHITE, 0.0005)
    end
    Box(-9.2, -7.5, -1.15, -1.09, 2.9, 3.36, LABEL, 0.01)
    Tri({ -7.95, -1.16, 2.96 }, { -7.55, -1.16, 2.96 }, { -7.75, -1.16, 3.31 }, 0, -1, 0, INK)
    Tri({ -7.86, -1.164, 3.01 }, { -7.64, -1.164, 3.01 }, { -7.75, -1.164, 3.2 }, 0, -1, 0, LABEL)
    for i, w in ipairs({ 0.95, 0.75, 0.9 }) do Box(-9.1, -9.1 + w, -1.163, -1.158, 3.28 - i * 0.12, 3.33 - i * 0.12, INK, 0.0005) end
    Stencil("OFF", -9.25, 1.085, 3.0, 0.26, 1)
    Stencil("ON", -10.15, 1.085, 3.0, 0.26, 1)

    -- the magnifier's foot on the rail (the magnifier itself swings on it, see Magnifier)
    Box(-13.3, -12.2, -0.66, 0.66, 2.24, 2.72, ANOD, 0.1)
    Box(-13.05, -12.45, -1.05, -0.5, 2.5, 3.35, ANOD, 0.14)
    Cyl(1, -13.5, -12.0, -0.9, 3.06, 0.2, 0.2, 10, STEEL)
    -- folded rear sight
    Box(-15.6, -14.4, -0.66, 0.66, 2.24, 2.56, ANOD, 0.08)
    Prism({ -15.45, 2.56, -14.5, 2.56, -14.75, 2.86, -15.3, 2.86 }, -0.40, 0.40, ANOD, 0.08)
    Cyl(2, 0.64, 0.84, -14.7, 2.40, 0.22, 0.22, 8, STEEL)
end

--- 3x magnifier, flipped out to the right so the window stays clear. It turns about the hinge to sit
--- behind the sight (see TBMG_SWATGUN.FlipMatrix).
local function Magnifier()
    Box(-13.0, -12.5, -1.5, -0.9, 3.0, 3.6, ANOD, 0.1)
    local my, mz = -2.1, 3.7
    Cyl(1, -13.1, -12.4, my, mz, 0.92, 0.92, 8, ANOD, pi / 8)
    Cyl(1, -13.9, -13.1, my, mz, 0.98, 0.86, 16, ANOD)
    Cyl(1, -14.25, -13.9, my, mz, 0.98, 0.98, 16, RUBBER)
    Cyl(1, -14.27, -14.25, my, mz, 0.6, 0.6, 16, BORE)
    Cyl(1, -12.4, -11.55, my, mz, 0.86, 0.94, 16, ANOD)
    Cyl(1, -11.55, -11.45, my, mz, 0.94, 0.94, 16, DARK)
    Cyl(1, -11.45, -11.43, my, mz, 0.66, 0.66, 16, BORE)
end

--- what SWAT hang on the front end besides the light and laser
local function Extras()
    -- suppressor over the flash hider
    Cyl(1, 14.2, 14.8, 0, 0.52, 0.66, 0.84, 16, STEEL)
    Cyl(1, 14.8, 21.2, 0, 0.52, 0.84, 0.84, 16, ANOD)
    for _, x in ipairs({ 15.0, 15.28, 15.56, 20.5, 20.78 }) do Cyl(1, x, x + 0.14, 0, 0.52, 0.88, 0.88, 16, DARK) end
    Cyl(1, 21.2, 21.55, 0, 0.52, 0.84, 0.72, 16, STEEL)
    Cyl(1, 21.55, 21.57, 0, 0.52, 0.3, 0.3, 12, BORE)
    -- pressure switch for the light, on the right of the handguard, and its cable
    Box(2.6, 4.2, -1.52, -1.3, 0.3, 0.74, RUBBER, 0.07)
    Box(4.15, 4.95, -1.48, -1.38, 0.47, 0.57, BORE, 0.02)
    -- quick-detach sling swivel by the muzzle end
    Cyl(2, -1.5, -1.3, 8.3, 0.05, 0.3, 0.3, 10, STEEL)
    Prism({ 7.95, -0.15, 8.65, -0.15, 8.55, -0.95, 8.05, -0.95 }, -1.62, -1.46, STEEL, 0.05)
end

local function Reticle()
    local x = -10.0
    local function Bit(y0, y1, z0, z1)
        Quad({ x, y0, z0 }, { x, y1, z0 }, { x, y1, z1 }, { x, y0, z1 }, -1, 0, 0, HOLO)
    end
    Bit(-0.055, 0.055, 4.07, 4.18)                     -- dot
    for i = 0, 23 do
        local a, b = 2 * pi * i / 24, 2 * pi * (i + 1) / 24
        Quad({ x, cos(a) * 0.40, 4.125 + sin(a) * 0.40 }, { x, cos(b) * 0.40, 4.125 + sin(b) * 0.40 },
             { x, cos(b) * 0.47, 4.125 + sin(b) * 0.47 }, { x, cos(a) * 0.47, 4.125 + sin(a) * 0.47 }, -1, 0, 0, HOLO)
    end
    Bit(-0.028, 0.028, 4.55, 4.68) Bit(-0.028, 0.028, 3.57, 3.70)
    Bit(-0.62, -0.47, 4.10, 4.155) Bit(0.47, 0.62, 4.10, 4.155)
end

--- Solid triangles, then the see-through ones (sight glass), as flat number lists.
--- The third and fourth results are where the magazine and the magnifier start in the solid list
--- (each is drawn on its own; the magazine comes last).
function TBMG_SWATGUN.Triangles()
    tris = {}
    Receivers() Controls() Stock() Front() Sights() Extras() Reticle()
    local scopeFirst = #tris + 1
    Magnifier()
    local magFirst = #tris + 1
    Magazine()
    local solid = tris
    tris = {}
    Quad({ -9.95, -0.84, 3.54 }, { -9.95, 0.84, 3.54 }, { -9.95, 0.84, 4.72 }, { -9.95, -0.84, 4.72 }, -1, 0, 0,
         { 120, 170, 210, 0, glow = true })
    local glass = tris
    tris = nil
    return solid, glass, magFirst, scopeFirst
end

-- ---------------------------------------------------------------- drawing
local GunMat = CreateMaterial("tbmg_swat_rifle_v2", "UnlitGeneric", {
    ["$basetexture"] = "color/white",
    ["$vertexcolor"] = "1",
    ["$nocull"]      = "1",
})
local GlassMat = CreateMaterial("tbmg_swat_rifle_glass_v2", "UnlitGeneric", {
    ["$basetexture"] = "color/white",
    ["$vertexcolor"] = "1",
    ["$vertexalpha"] = "1",
    ["$translucent"] = "1",
    ["$nocull"]      = "1",
})

local solidMesh, magMesh, glassMesh, scopeMesh

-- where the rifle sits on the two hands that can carry it
TBMG_SWATGUN.WM_SCALE = 0.92
function TBMG_SWATGUN.HandMatrix()                     -- on the right hand bone, seen from outside
    local m = Matrix()
    m:Translate(Vector(15.41, -1.12, -1.89))    -- the pistol grip sits in the palm, not out past the fingers
    m:Rotate(Angle(-11, 2, 180))
    m:Scale(Vector(0.92, 0.92, 0.92))
    return m
end
function TBMG_SWATGUN.ViewMatrix()                     -- on the gun bone of the first-person model
    return Matrix({ { 0, 1, 0, 0 }, { 0, 0, 1, 0 }, { 1, 0, 0, 0 }, { 0, 0, 0, 1 } })
end

--- the magnifier's swing: 0 = out to the right, 1 = behind the sight
TBMG_SWATGUN.HINGE, TBMG_SWATGUN.SWING = { 0, -0.9, 3.06 }, -102
function TBMG_SWATGUN.FlipMatrix(flip)
    local h = TBMG_SWATGUN.HINGE
    local m = Matrix()
    m:Translate(Vector(h[1], h[2], h[3]))
    m:Rotate(Angle(0, 0, TBMG_SWATGUN.SWING * flip))
    m:Translate(Vector(-h[1], -h[2], -h[3]))
    return m
end

--- where the eye looks down the sight, in the rifle's own space, and how far behind it
TBMG_SWATGUN.SIGHT, TBMG_SWATGUN.EYE = { -10.0, 0, 4.125 }, 11

--- the small jump back after a shot
function TBMG_SWATGUN.Kick(wep, matrix)
    local kick = math.max(0, 0.07 - (CurTime() - wep:GetNWFloat("TBMG_Kick", 0))) * 18
    if kick > 0 then
        local back = Matrix()
        back:SetTranslation(Vector(-kick, 0, 0))
        return matrix * back
    end
    return matrix
end

local function Upload(list, material, alpha)
    local m = Mesh(material)
    mesh.Begin(m, MATERIAL_TRIANGLES, #list / 27)
    for i = 1, #list, 9 do
        mesh.Position(Vector(list[i], list[i + 1], list[i + 2]))
        mesh.Normal(Vector(list[i + 3], list[i + 4], list[i + 5]))
        mesh.TexCoord(0, 0, 0)
        mesh.Color(list[i + 6], list[i + 7], list[i + 8], alpha)
        mesh.AdvanceVertex()
    end
    mesh.End()
    return m
end

--- Draw the rifle with its grip space placed by `matrix`.
--- mag: nil = magazine in place, false = none, or { x, y, z } it has moved by.
function TBMG_SWATGUN.Draw(matrix, mag, flip)
    if not solidMesh then
        local solid, glass, magFirst, scopeFirst = TBMG_SWATGUN.Triangles()
        local body, clip, scope = {}, {}, {}
        for i = 1, #solid do
            if i < scopeFirst then body[#body + 1] = solid[i]
            elseif i < magFirst then scope[#scope + 1] = solid[i]
            else clip[#clip + 1] = solid[i] end
        end
        solidMesh = Upload(body, GunMat, 255)
        scopeMesh = Upload(scope, GunMat, 255)
        magMesh = Upload(clip, GunMat, 255)
        glassMesh = Upload(glass, GlassMat, 34)
    end
    local light = render.GetLightColor(matrix:GetTranslation())
    render.SetColorModulation(math.Clamp(0.55 + light.x, 0.55, 1.35), math.Clamp(0.55 + light.y, 0.55, 1.35), math.Clamp(0.57 + light.z, 0.57, 1.35))
    cam.PushModelMatrix(matrix)
        render.SetMaterial(GunMat)
        solidMesh:Draw()
        if mag == nil then magMesh:Draw() end
        if not flip or flip <= 0 then scopeMesh:Draw() end
        render.SetMaterial(GlassMat)
        glassMesh:Draw()
    cam.PopModelMatrix()
    if flip and flip > 0 then
        cam.PushModelMatrix(matrix * TBMG_SWATGUN.FlipMatrix(flip))
            render.SetMaterial(GunMat)
            scopeMesh:Draw()
        cam.PopModelMatrix()
    end
    if mag then
        local moved = Matrix()
        moved:SetTranslation(Vector(mag[1], mag[2], mag[3]))
        cam.PushModelMatrix(matrix * moved)
            render.SetMaterial(GunMat)
            magMesh:Draw()
        cam.PopModelMatrix()
    end
    render.SetColorModulation(1, 1, 1)
end
