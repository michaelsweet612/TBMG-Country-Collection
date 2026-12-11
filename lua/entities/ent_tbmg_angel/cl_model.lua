--[[===========================================================================
    Angel — From-Scratch Sculpted Model (client only)
    ---------------------------------------------------------------------------
    Part of "TbMg's Country Collection".

    Built ONCE, then shared by every Angel on the client:
      • Head, nose, torso & paws are sculpted as smooth signed-distance shapes
        (skull + cheeks + snout + jaw + fluffy cheek tufts all blended into ONE
        seamless surface), then cast into a mesh with soft ambient occlusion.
      • Eyes, eyebrows & smile lines are wrapped exactly onto the face surface.
      • Ears, hair locks, glasses, tongue, limbs & tail are smooth lofts.
    Colors are sampled straight from the Angel reference portrait.

    TBMG_ANGEL_MODEL.Build() -> { Head = {IMesh...}, EyesOpen = {...}, ... }
    TBMG_ANGEL_MODEL.EAR_*    -> ear mount pose used by cl_init.lua Draw()
===========================================================================--]]

TBMG_ANGEL_MODEL = TBMG_ANGEL_MODEL or {}
local M = TBMG_ANGEL_MODEL

local sqrt, abs, min, max = math.sqrt, math.abs, math.min, math.max
local sin, cos, pi, floor = math.sin, math.cos, math.pi, math.floor

-- Ear mount (head-local), mirrored by side in Draw()
M.EAR_X, M.EAR_Y, M.EAR_Z = -1.3, 5.2, 5.2
M.EAR_YAW, M.EAR_ROLL     = 14, 22
-- Where a caught prop sits in the mouth (head-local)
M.MOUTH_HOLD = { 12.8, 0, -6.2 }

-- ============================================================================
-- PALETTE (sampled from the reference portrait)
-- ============================================================================
local PAL = {
    furCyan    = {  40, 172, 212 },
    furSky     = {  96, 214, 240 },
    furBright  = { 112, 226, 244 },
    furDeep    = {  14, 100, 140 },
    furNavy    = {  14,  52, 104 },
    hairTop    = { 134, 232, 248 },
    hairMid    = {  44, 178, 218 },
    hairRoot   = {  14, 100, 144 },
    earMid     = {  22, 100, 152 },
    earNavy    = {  14,  46,  96 },
    earInner   = { 236, 224, 222 },
    earInnerSh = { 182, 152, 154 },
    white      = { 244, 237, 236 },
    whiteSh    = { 206, 194, 202 },
    ink        = {  16,  20,  28 },
    mouth      = {  38,  10,  20 },
    teeth      = { 248, 244, 238 },
    nose       = {  16,  34,  62 },
    noseHi     = { 128, 158, 190 },
    nostril    = {   6,   8,  16 },
    sclera     = { 247, 243, 243 },
    scleraSh   = { 210, 202, 212 },
    irisRing   = {  16,  48, 112 },
    iris       = {  42, 116, 190 },
    irisGlow   = { 112, 220, 255 },
    pupil      = {  10,  12,  18 },
    tongue     = { 222, 110, 116 },
    tongueHi   = { 242, 146, 150 },
    tongueSh   = { 150,  52,  66 },
    glasses    = {  30,  56, 188 },
    glassesHi  = {  84, 120, 236 },
    glassesEdge= {  20,  34, 130 },
    pin        = { 192, 214, 246 },
    pawPad     = {  40,  44,  66 },
    vest       = {  20,  30,  54 },
    vestStrap  = {  36,  48,  74 },
    gold       = { 248, 204,  62 },
    holster    = {  18,  22,  28 },
    gunMetal   = {  48,  54,  66 },
    lens       = { 176, 224, 250 },
}
M.PAL = PAL

-- ============================================================================
-- SMALL MATH HELPERS
-- ============================================================================
local function Clamp01(t) if t < 0 then return 0 elseif t > 1 then return 1 end return t end
local function Smooth(e0, e1, x) local t = Clamp01((x - e0) / (e1 - e0)) return t * t * (3 - 2 * t) end
local function Mix(a, b, t)
    if t <= 0 then return a elseif t >= 1 then return b end
    return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t }
end
local function Norm3(x, y, z)
    local l = sqrt(x * x + y * y + z * z)
    if l < 1e-9 then return 0, 0, 1 end
    return x / l, y / l, z / l
end
local function Cross(ax, ay, az, bx, by, bz) return ay * bz - az * by, az * bx - ax * bz, ax * by - ay * bx end

-- ============================================================================
-- SHADING (baked into vertex colors: key + fill + rim + specular + AO)
-- ============================================================================
local LKX, LKY, LKZ = Norm3(0.55, 0.25, 0.78)
local LFX, LFY, LFZ = Norm3(-0.62, -0.40, 0.35)
local HX, HY, HZ    = Norm3(LKX + 0.78, LKY + 0.14, LKZ + 0.34)

local function MakeVert(x, y, z, nx, ny, nz, col, spec, ao, alpha)
    local d1  = (nx * LKX + ny * LKY + nz * LKZ) * 0.5 + 0.5
    local hl  = d1 ^ 1.2
    local d2  = max(0, nx * LFX + ny * LFY + nz * LFZ) * 0.20
    local rim = (1 - abs(nx)) ^ 2.2 * 0.12
    local s   = 0
    if spec and spec > 0 then
        s = max(0, nx * HX + ny * HY + nz * HZ) ^ 18 * spec
    end
    local occ = 0.60 + 0.40 * (ao or 1)
    local mul = (0.50 + hl * 0.52 + d2 + rim) * occ
    local r = floor(min(255, max(0, col[1] * mul + s * 230 + rim * 10)))
    local g = floor(min(255, max(0, col[2] * mul + s * 238 + rim * 16)))
    local b = floor(min(255, max(0, col[3] * mul + s * 250 + rim * 20)))
    return { x, y, z, nx, ny, nz, r, g, b, alpha or 255 }
end

local function Tri(buf, a, b, c)
    local n = #buf
    buf[n + 1], buf[n + 2], buf[n + 3] = a, b, c
end
local function Quad(buf, a, b, c, d)
    Tri(buf, a, b, c)
    Tri(buf, a, c, d)
end

-- Compiles a vertex buffer into one or more IMeshes (<= 60000 verts each)
local function Compile(buf)
    local list, total, i = {}, #buf, 1
    while i <= total do
        local cnt = min(60000, total - i + 1)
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
    end
    return list
end

-- ============================================================================
-- SIGNED-DISTANCE SCULPTING
-- ============================================================================
local SDF = {}

function SDF.Ell(x, y, z, cx, cy, cz, rx, ry, rz)
    local px, py, pz = (x - cx) / rx, (y - cy) / ry, (z - cz) / rz
    local k0 = sqrt(px * px + py * py + pz * pz)
    local qx, qy, qz = px / rx, py / ry, pz / rz
    local k1 = sqrt(qx * qx + qy * qy + qz * qz)
    if k1 < 1e-9 then return -min(rx, ry, rz) end
    return k0 * (k0 - 1) / k1
end

-- Round cone (capsule with different end radii), precomputed for speed
function SDF.Cone(ax, ay, az, bx, by, bz, r1, r2)
    local c = { ax = ax, ay = ay, az = az, bx = bx - ax, by = by - ay, bz = bz - az, r1 = r1, r2 = r2 }
    c.l2  = c.bx * c.bx + c.by * c.by + c.bz * c.bz
    c.rr  = r1 - r2
    c.a2  = c.l2 - c.rr * c.rr
    c.il2 = 1 / c.l2
    c.cx, c.cy, c.cz = (ax + bx) * 0.5, (ay + by) * 0.5, (az + bz) * 0.5
    c.R   = sqrt(c.l2) * 0.5 + max(r1, r2)
    return c
end

function SDF.ConeD(c, x, y, z)
    local pax, pay, paz = x - c.ax, y - c.ay, z - c.az
    local yy = pax * c.bx + pay * c.by + paz * c.bz
    local zz = yy - c.l2
    local wx = pax * c.l2 - c.bx * yy
    local wy = pay * c.l2 - c.by * yy
    local wz = paz * c.l2 - c.bz * yy
    local x2 = wx * wx + wy * wy + wz * wz
    local y2 = yy * yy * c.l2
    local z2 = zz * zz * c.l2
    local rr = c.rr
    local k  = (rr >= 0 and 1 or -1) * rr * rr * x2
    if (zz >= 0 and 1 or -1) * c.a2 * z2 > k then return sqrt(x2 + z2) * c.il2 - c.r2 end
    if (yy >= 0 and 1 or -1) * c.a2 * y2 < k then return sqrt(x2 + y2) * c.il2 - c.r1 end
    return (sqrt(max(0, x2 * c.a2 * c.il2)) + yy * rr) * c.il2 - c.r1
end

-- 0..1 position of a point along the cone axis (root -> tip)
function SDF.ConeT(c, x, y, z)
    return Clamp01(((x - c.ax) * c.bx + (y - c.ay) * c.by + (z - c.az) * c.bz) * c.il2)
end

function SDF.Smin(a, b, k)
    local h = max(k - abs(a - b), 0) / k
    return min(a, b) - h * h * k * 0.25
end

function SDF.Smax(a, b, k)
    return -SDF.Smin(-a, -b, k)
end

-- Adds a list of tuft cones to a distance (cheap bounding-sphere skip)
function SDF.AddTufts(d, tufts, x, y, z, k)
    for i = 1, #tufts do
        local c = tufts[i]
        local bx, by, bz = x - c.cx, y - c.cy, z - c.cz
        if sqrt(bx * bx + by * by + bz * bz) - c.R < d + k then
            d = SDF.Smin(d, SDF.ConeD(c, x, y, z), k)
        end
    end
    return d
end

-- Nearest tuft to a point (for coloring)
function SDF.NearestTuft(tufts, x, y, z)
    local best, bestD = nil, 1e9
    for i = 1, #tufts do
        local c = tufts[i]
        local bx, by, bz = x - c.cx, y - c.cy, z - c.cz
        if sqrt(bx * bx + by * by + bz * bz) - c.R < bestD then
            local d = SDF.ConeD(c, x, y, z)
            if d < bestD then best, bestD = c, d end
        end
    end
    return best, bestD
end

-- March inward along a ray from far outside until the surface is hit (star-shaped casting)
function SDF.Cast(f, cx, cy, cz, dx, dy, dz, rmax)
    local r, prevR = rmax, rmax
    for _ = 1, 220 do
        local d = f(cx + dx * r, cy + dy * r, cz + dz * r)
        if d < 0 then
            local inR, outR = r, prevR
            for _ = 1, 12 do
                local mid = (inR + outR) * 0.5
                if f(cx + dx * mid, cy + dy * mid, cz + dz * mid) < 0 then inR = mid else outR = mid end
            end
            return (inR + outR) * 0.5
        end
        if d < 0.003 then return r end
        prevR = r
        r = r - max(d * 0.85, 0.03)
        if r <= 0 then return 0 end
    end
    return r
end

function SDF.Normal(f, x, y, z)
    local e = 0.015
    local gx = f(x + e, y, z) - f(x - e, y, z)
    local gy = f(x, y + e, z) - f(x, y - e, z)
    local gz = f(x, y, z + e) - f(x, y, z - e)
    return Norm3(gx, gy, gz)
end

function SDF.AO(f, x, y, z, nx, ny, nz, s)
    local occ = 0
    for _, h in ipairs({ 0.45 * s, 1.1 * s, 2.0 * s }) do
        occ = occ + max(0, h - f(x + nx * h, y + ny * h, z + nz * h)) / h
    end
    return Clamp01(1 - occ * 0.55)
end

-- Casts a star-shaped SDF into a smooth closed mesh.
--   axis "x": poles at front/back (dense around the face)   axis "z": poles at top/bottom
function SDF.Mesh(buf, f, colorFn, cx, cy, cz, nTheta, nPhi, rmax, axis, spec, aoScale)
    local rows = {}
    for i = 0, nPhi do
        local phi = (i / nPhi) * pi
        local sp, cp = sin(phi), cos(phi)
        local row = {}
        for j = 0, nTheta - 1 do
            local th = (j / nTheta) * pi * 2
            local dx, dy, dz
            if axis == "z" then
                dx, dy, dz = sp * cos(th), sp * sin(th), cp
            else
                dx, dy, dz = cp, sp * cos(th), sp * sin(th)
            end
            local r = SDF.Cast(f, cx, cy, cz, dx, dy, dz, rmax)
            local px, py, pz = cx + dx * r, cy + dy * r, cz + dz * r
            local nx, ny, nz = SDF.Normal(f, px, py, pz)
            local ao = aoScale and SDF.AO(f, px, py, pz, nx, ny, nz, aoScale) or 1
            local col, sp2, flat = colorFn(px, py, pz, nx, ny, nz)
            if flat then
                local v = MakeVert(px, py, pz, 0.6, 0, 0.8, col, 0, 1, 255)
                v[4], v[5], v[6] = nx, ny, nz
                row[j] = v
            else
                row[j] = MakeVert(px, py, pz, nx, ny, nz, col, sp2 or spec, ao, 255)
            end
        end
        rows[i] = row
    end
    for i = 0, nPhi - 1 do
        local r1, r2 = rows[i], rows[i + 1]
        for j = 0, nTheta - 1 do
            local j2 = (j + 1) % nTheta
            Quad(buf, r1[j], r1[j2], r2[j2], r2[j])
        end
    end
end

-- ============================================================================
-- LOFT / TUBE HELPERS
-- ============================================================================

-- rings: { c = {x,y,z}, u = {x,y,z}, v = {x,y,z}, ru, rv, deform = fn(ca,sa)->ou,ov, col = fn(ca,sa)->color | color }
local function Loft(buf, rings, sides, capStart, capEnd, spec, alpha)
    local P = {}
    for ri = 1, #rings do
        local rg = rings[ri]
        local c, u, v = rg.c, rg.u, rg.v
        local row = {}
        for si = 0, sides do
            local a = (si / sides) * pi * 2
            local ca, sa = cos(a), sin(a)
            local ou, ov = ca * rg.ru, sa * rg.rv
            if rg.deform then ou, ov = rg.deform(ca, sa, ou, ov) end
            local px = c[1] + u[1] * ou + v[1] * ov
            local py = c[2] + u[2] * ou + v[2] * ov
            local pz = c[3] + u[3] * ou + v[3] * ov
            local gu, gv = ca / max(rg.ru, 0.05), sa / max(rg.rv, 0.05)
            local nx, ny, nz = Norm3(u[1] * gu + v[1] * gv, u[2] * gu + v[2] * gv, u[3] * gu + v[3] * gv)
            if rg.nb then nx, ny, nz = Norm3(nx + rg.nb[1], ny + rg.nb[2], nz + rg.nb[3]) end
            local col = rg.col
            if type(col) == "function" then col = col(ca, sa, ri, #rings) end
            row[si] = MakeVert(px, py, pz, nx, ny, nz, col, spec, rg.ao, alpha)
        end
        P[ri] = row
    end
    for ri = 1, #rings - 1 do
        for si = 0, sides - 1 do
            Quad(buf, P[ri][si], P[ri][si + 1], P[ri + 1][si + 1], P[ri + 1][si])
        end
    end
    local function Cap(ri, other)
        local c = rings[ri].c
        local o = rings[other].c
        local nx, ny, nz = Norm3(c[1] - o[1], c[2] - o[2], c[3] - o[3])
        local col = P[ri][0]
        local cv = { c[1], c[2], c[3], nx, ny, nz, col[7], col[8], col[9], col[10] }
        for si = 0, sides - 1 do
            Tri(buf, cv, P[ri][si + 1], P[ri][si])
        end
    end
    if capStart and #rings >= 2 then Cap(1, 2) end
    if capEnd and #rings >= 2 then Cap(#rings, #rings - 1) end
end

-- Catmull-Rom resample of control points
local function Spline(ctrl, per)
    local out = {}
    local n = #ctrl
    for i = 1, n - 1 do
        local p0 = ctrl[max(1, i - 1)]
        local p1 = ctrl[i]
        local p2 = ctrl[i + 1]
        local p3 = ctrl[min(n, i + 2)]
        for s = 0, per - 1 do
            local t = s / per
            local t2, t3 = t * t, t * t * t
            local pt = {}
            for k = 1, 3 do
                pt[k] = 0.5 * ((2 * p1[k]) + (-p0[k] + p2[k]) * t + (2 * p0[k] - 5 * p1[k] + 4 * p2[k] - p3[k]) * t2 + (-p0[k] + 3 * p1[k] - 3 * p2[k] + p3[k]) * t3)
            end
            out[#out + 1] = pt
        end
    end
    out[#out + 1] = { ctrl[n][1], ctrl[n][2], ctrl[n][3] }
    return out
end

-- Tapered curved fur lock / tuft along a spline (elliptical cross-section)
--   up = reference "thickness" direction; w0 = half-width at root, t0 = half-thickness at root
local function Lock(buf, ctrl, w0, t0, up, cRoot, cMid, cTip, spec, per, sides, taperPow, nb)
    local pts = Spline(ctrl, per or 4)
    local n = #pts
    local rings = {}
    for i = 1, n do
        local t = (i - 1) / (n - 1)
        local a = pts[max(1, i - 1)]
        local b = pts[min(n, i + 1)]
        local tx, ty, tz = Norm3(b[1] - a[1], b[2] - a[2], b[3] - a[3])
        local sx, sy, sz = Cross(tx, ty, tz, up[1], up[2], up[3])
        if sx * sx + sy * sy + sz * sz < 1e-6 then sx, sy, sz = 0, 1, 0 end
        sx, sy, sz = Norm3(sx, sy, sz)
        local ux, uy, uz = Norm3(Cross(sx, sy, sz, tx, ty, tz))
        local taper = 1 - t ^ (taperPow or 1.6)
        local bulge = 0.88 + 0.24 * sin(min(1, t * 1.6) * pi * 0.5)
        local col = (t < 0.45) and Mix(cRoot, cMid, t / 0.45) or Mix(cMid, cTip, (t - 0.45) / 0.55)
        rings[i] = {
            c = pts[i], u = { sx, sy, sz }, v = { ux, uy, uz },
            ru = max(0.03, w0 * taper * bulge), rv = max(0.03, t0 * taper * bulge),
            col = col, nb = nb,
        }
    end
    Loft(buf, rings, sides or 9, true, true, spec or 0.10, 255)
end

-- UV ellipsoid (teeth, toes, badge, hinge blocks...)
local function Ellipsoid(buf, cx, cy, cz, rx, ry, rz, segU, segV, colFn, spec)
    local G = {}
    for iv = 0, segV do
        local ph = (iv / segV - 0.5) * pi
        local cp, sp = cos(ph), sin(ph)
        G[iv] = {}
        for iu = 0, segU do
            local th = (iu / segU) * pi * 2
            local ct, st = cos(th), sin(th)
            local lx, ly, lz = cp * ct * rx, cp * st * ry, sp * rz
            local nx, ny, nz = Norm3(cp * ct / rx, cp * st / ry, sp / rz)
            local col = type(colFn) == "function" and colFn(lx, ly, lz) or colFn
            G[iv][iu] = MakeVert(cx + lx, cy + ly, cz + lz, nx, ny, nz, col, spec, 1, 255)
        end
    end
    for iv = 0, segV - 1 do
        for iu = 0, segU - 1 do
            Quad(buf, G[iv][iu], G[iv][iu + 1], G[iv + 1][iu + 1], G[iv + 1][iu])
        end
    end
end

-- ============================================================================
-- HEAD (one seamless sculpt: skull, brow, cheeks, snout, chin, open jaw, fluff)
-- ============================================================================
local HEAD_CX, HEAD_CY, HEAD_CZ = 1.5, 0, -0.6

local HeadTufts = {}
local function HeadTuft(ax, ay, az, bx, by, bz, r1, tag)
    local c = SDF.Cone(ax, ay, az, bx, by, bz, r1, 0.10)
    c.tag = tag
    HeadTufts[#HeadTufts + 1] = c
end
-- (+Y side only; mirrored by evaluating with |y|)
-- Inner snow-white cheek ruff, fanning out & down like the portrait
HeadTuft(3.7, 6.2, -2.0,   2.6, 10.6, -3.5,  1.60, "white")
HeadTuft(4.0, 5.9, -3.4,   3.2,  9.9, -5.7,  1.50, "white")
HeadTuft(4.5, 5.0, -4.7,   3.9,  7.9, -7.4,  1.35, "white")
HeadTuft(5.6, 3.6, -6.4,   5.1,  5.2, -9.0,  1.15, "white")
HeadTuft(3.0, 6.6, -0.8,   2.0, 10.2, -1.6,  1.25, "white")
-- Outer turquoise cheek & temple fringe
HeadTuft(1.2, 6.9, -0.2,   0.0, 11.3, -0.8,  1.55, "cyan")
HeadTuft(0.4, 7.0, -2.0,  -0.8, 11.0, -3.8,  1.50, "cyan")
HeadTuft(1.2, 7.0,  2.4,  -0.2,  9.9,  2.8,  1.25, "sky")
HeadTuft(-1.2, 6.6, -3.2, -2.2, 10.0, -5.8,  1.45, "deep")
HeadTuft(-2.8, 5.8, -3.8, -4.2,  7.6, -6.8,  1.45, "deep")
HeadTuft(-0.6, 6.8,  0.6, -1.8, 10.4,  0.2,  1.30, "cyan")
-- Chin / throat fluff
HeadTuft(6.6, 1.3, -7.4,   5.6,  1.9, -9.6,  1.10, "white")
HeadTuft(6.9, 0.0, -7.6,   6.1,  0.0, -9.9,  1.15, "white")

local HeadMuzzle = SDF.Cone(5.8, 0, -1.2, 12.1, 0, -3.10, 3.85, 2.20)

local function HeadCarve(x, y, z)
    return SDF.Ell(x, y, z - y * y * 0.10, 10.6, 0, -6.05, 4.6, 3.55, 1.02)
end

local function HeadBase(x, y, z)
    local ay = abs(y)
    local d = SDF.Ell(x, y, z, -0.2, 0, 1.0, 7.9, 8.2, 7.6)                     -- cranium
    d = SDF.Smin(d, SDF.Ell(x, y, z, 3.8, 0, 2.6, 4.8, 6.4, 3.8), 2.5)          -- brow / forehead
    d = SDF.Smin(d, SDF.Ell(x, ay, z, 3.5, 4.4, -2.6, 4.9, 4.5, 4.3), 2.5)      -- full cheeks
    d = SDF.Smin(d, SDF.ConeD(HeadMuzzle, x, y / 1.18, z), 2.0)                 -- broad snout
    d = SDF.Smin(d, SDF.Ell(x, y, z, 6.3, 0, -6.4, 3.7, 3.6, 2.5), 1.8)         -- chin mass
    d = SDF.Smin(d, SDF.Ell(x, y, z, 8.9, 0, -7.45, 4.0, 2.9, 1.40), 1.0)        -- lower jaw
    return d
end

local function HeadSDF(x, y, z)
    local d = HeadBase(x, y, z)
    d = SDF.AddTufts(d, HeadTufts, x, abs(y), z, 0.75)
    return SDF.Smax(d, -HeadCarve(x, y, z), 0.30)                               -- open smiling mouth
end
M.HeadSDF = HeadSDF

local function HeadMarkings(x, ay, z, nx, ny, nz)
    -- Cyan stripe: forehead -> between the eyes (narrowest) -> along the top of the snout to the nose
    if x > 5.6 then
        local w = 2.10 - (x - 5.6) * 0.11
        if nz > 0.34 and ay < w then
            return Mix(PAL.furCyan, PAL.furBright, Clamp01((x - 5.6) / 6.0) * 0.85)
        end
    elseif x > 2.0 then
        local w = 1.15 + abs(z - 1.9) * 0.32
        if z > -0.8 and ay < w then
            return Mix(PAL.furCyan, PAL.furSky, 0.25)
        end
    end
    -- Large white eye patches
    local ex, ez = (ay - 4.25) / 3.40, (z - 1.70) / 3.20
    local eyeD = ex * ex + ez * ez
    if x > 2.4 and eyeD < 1.0 then
        return Mix(PAL.white, PAL.furCyan, Smooth(0.80, 1.0, eyeD))
    end
    -- White muzzle sides, cheeks, chin & throat
    local cheekTop = -0.45 - max(0, ay - 5.3) * 0.50
    if x > 2.1 and z < cheekTop then
        return Mix(PAL.white, PAL.whiteSh, Clamp01((-z - 4.8) / 4.0) * 0.45)
    end
    if x > 4.8 and ay > 1.35 and z < 0.2 - (x - 4.8) * 0.12 then
        return PAL.white
    end
    if z < -5.2 and x > -1.0 then
        return PAL.white
    end
    -- Turquoise fur: brighter crown, deeper toward the back & underside
    local c = Mix(PAL.furDeep, PAL.furCyan, Clamp01((z + 6.5) / 7.0))
    if z > 3.0 then c = Mix(c, PAL.furSky, Clamp01((z - 3.0) / 6.0) * 0.50) end
    return c
end

local function HeadColor(x, y, z, nx, ny, nz)
    local ay = abs(y)
    if x > 6.0 and HeadCarve(x, y, z) < 0.16 then
        return PAL.mouth, 0, true
    end
    local base = HeadBase(x, y, z)
    local tuft, td = SDF.NearestTuft(HeadTufts, x, ay, z)
    if tuft and td < base then
        local t = SDF.ConeT(tuft, x, ay, z)
        if tuft.tag == "white" then
            return Mix(PAL.white, PAL.whiteSh, t * 0.30)
        elseif tuft.tag == "cyan" then
            return Mix(PAL.furCyan, PAL.furSky, t * 0.85)
        elseif tuft.tag == "sky" then
            return Mix(PAL.furSky, PAL.furBright, t)
        else
            return Mix(PAL.furDeep, PAL.furCyan, t)
        end
    end
    return HeadMarkings(x, ay, z, nx, ny, nz)
end

-- Projects a point onto the head surface (ray from the head center)
local function OnHead(tx, ty, tz)
    local dx, dy, dz = Norm3(tx - HEAD_CX, ty - HEAD_CY, tz - HEAD_CZ)
    local r = SDF.Cast(HeadSDF, HEAD_CX, HEAD_CY, HEAD_CZ, dx, dy, dz, 18)
    local px, py, pz = HEAD_CX + dx * r, HEAD_CY + dy * r, HEAD_CZ + dz * r
    local nx, ny, nz = SDF.Normal(HeadSDF, px, py, pz)
    return px, py, pz, nx, ny, nz
end

-- Flat ribbon painted onto the head surface (eyebrows, smile lines, philtrum)
local function HeadRibbon(buf, ctrl, halfW, col, off, per)
    local pts = Spline(ctrl, per or 6)
    local n = #pts
    local S = {}
    for i = 1, n do
        local px, py, pz, nx, ny, nz = OnHead(pts[i][1], pts[i][2], pts[i][3])
        S[i] = { px, py, pz, nx, ny, nz }
    end
    local L, R = {}, {}
    for i = 1, n do
        local a, b = S[max(1, i - 1)], S[min(n, i + 1)]
        local tx, ty, tz = Norm3(b[1] - a[1], b[2] - a[2], b[3] - a[3])
        local s = S[i]
        local lx, ly, lz = Norm3(Cross(s[4], s[5], s[6], tx, ty, tz))
        local t = (i - 1) / (n - 1)
        -- piecewise-linear width over the control points
        local wf = t * (#halfW - 1) + 1
        local wi = floor(wf)
        local w = halfW[min(#halfW, wi)] + (halfW[min(#halfW, wi + 1)] - halfW[min(#halfW, wi)]) * (wf - wi)
        local ox, oy, oz = s[1] + s[4] * off, s[2] + s[5] * off, s[3] + s[6] * off
        L[i] = MakeVert(ox + lx * w, oy + ly * w, oz + lz * w, s[4], s[5], s[6], col, 0.05, 1, 255)
        R[i] = MakeVert(ox - lx * w, oy - ly * w, oz - lz * w, s[4], s[5], s[6], col, 0.05, 1, 255)
    end
    for i = 1, n - 1 do
        Quad(buf, L[i], L[i + 1], R[i + 1], R[i])
    end
end

-- ----------------------------------------------------------------------------
-- NOSE: big glossy dark-navy wolf nose with carved nostrils
-- ----------------------------------------------------------------------------
local NOSE_CX, NOSE_CY, NOSE_CZ = 13.95, 0, -2.50

local function NoseNostril(x, ay, z)
    return SDF.Ell(x, ay, z, 15.48, 0.95, -2.95, 0.60, 0.50, 0.40)
end

local function NoseSDF(x, y, z)
    local ay = abs(y)
    -- heart-shaped taper: narrower toward the bottom
    local taper = 1 + max(0, -(z + 2.35)) * 0.38
    local d = SDF.Ell(x, ay * taper, z, 13.95, 0, -2.60, 1.95, 2.62, 1.80)
    d = SDF.Smin(d, SDF.Ell(x, y, z, 13.0, 0, -1.70, 1.5, 1.95, 1.10), 0.6)
    return SDF.Smax(d, -NoseNostril(x, ay, z), 0.28)
end

local function NoseColor(x, y, z, nx, ny, nz)
    if NoseNostril(x, abs(y), z) < 0.16 then return PAL.nostril, 0.2 end
    local hi = Smooth(0.35, 0.95, nz) * Smooth(12.9, 14.3, x)
    return Mix(PAL.nose, PAL.noseHi, hi * 0.85), 0.75
end

-- ----------------------------------------------------------------------------
-- HAIR: big swept turquoise crest (tall spikes on his right, swooping to his left)
-- ----------------------------------------------------------------------------
local HAIR_LOCKS = {
    -- Big base volume under the strands: { ctrl points, half-width, half-thickness, up, root, mid, tip }
    { { { 2.8, -1.0, 7.0 }, { 4.4, 0.6, 9.4 }, { 5.0, 3.0, 10.4 }, { 4.6, 5.6, 10.6 }, { 3.6, 7.6, 11.4 } }, 2.20, 1.60, { 0, 0, 1 }, PAL.hairRoot, PAL.hairMid, PAL.hairTop },
    { { { 1.2, -0.6, 7.4 }, { 2.4, 1.2, 10.2 }, { 2.6, 3.6, 11.4 }, { 2.0, 6.0, 11.8 }, { 1.2, 7.8, 12.8 } }, 2.10, 1.50, { 0, 0, 1 }, PAL.hairRoot, PAL.furCyan, PAL.hairMid },
    { { { 3.8, -0.2, 6.4 }, { 5.6, 1.5, 7.8 }, { 6.2, 3.8, 8.2 }, { 5.8, 6.2, 8.4 }, { 4.8, 8.0, 9.4 } }, 1.80, 1.25, { 0, 0, 1 }, PAL.hairRoot, PAL.hairMid, PAL.hairTop },
    { { { 0.4, -2.0, 7.0 }, { 0.8, -2.6, 9.6 }, { 1.4, -2.6, 11.6 } }, 2.20, 1.40, { 1, 0, 0 }, PAL.hairRoot, PAL.furCyan, PAL.hairMid },
    { { { -3.6, 0.2, 6.4 }, { -5.2, 0.9, 7.6 }, { -6.6, 1.7, 7.0 } }, 2.10, 1.30, { 0, 1, 0 }, PAL.furDeep, PAL.furCyan, PAL.furSky },
    { { { -3.0, -2.8, 6.4 }, { -4.6, -4.0, 7.0 }, { -5.6, -5.2, 6.0 } }, 1.90, 1.20, { 0, 1, 0 }, PAL.furDeep, PAL.furCyan, PAL.furSky },
    { { { -3.0, 2.8, 6.4 }, { -4.4, 4.2, 7.2 }, { -5.2, 5.6, 6.4 } }, 1.90, 1.20, { 0, 1, 0 }, PAL.furDeep, PAL.furCyan, PAL.furSky },
}

local function Hash(i, k)
    local h = sin(i * 12.9898 + k * 78.233) * 43758.5453
    return h - floor(h)
end

-- Tousled mop of thin strands: upright spikes on Angel's right (-Y), sweeping over to
-- his left (+Y) with tips flicking up, exactly like the reference crest.
local function HairStrands(buf, onHead)
    local n = 46
    for i = 1, n do
        local rx = -2.6 + Hash(i, 1) * 8.0
        local ry = -4.8 + Hash(i, 2) * 8.6
        local sx, sy, sz, nx, ny, nz = onHead(rx, ry, 14)
        if sz > 4.5 then
            local root = { sx - nx * 0.7, sy - ny * 0.7, sz - nz * 0.7 }
            local sw = 0.18 + 0.82 * Clamp01((ry + 3.6) / 7.0) ^ 1.15   -- mostly upright on his right, full swoop on his left
            local len = 5.0 + Hash(i, 3) * 3.8 - sw * 0.4
            local fwd = 0.25 + Clamp01((rx - 1.0) / 4.0) * 1.0    -- front strands lean over the forehead
            local function P(fu, fs, fz)
                return { root[1] + fwd * fu, root[2] - (1 - sw) * 0.35 * fu + sw * fs * len, root[3] + fz * len }
            end
            local ctrl = {
                root,
                P(0.9, 0.12, 0.38 - 0.08 * sw),
                P(1.5, 0.48, 0.70 - 0.24 * sw),
                P(1.9, 0.80, 0.98 - 0.30 * sw),
            }
            local w = 0.80 + Hash(i, 4) * 0.55
            local ux, uy, uz = Norm3(1 - sw, 0, sw)
            local shade = Hash(i, 5)
            local cMid = (shade < 0.35) and PAL.furCyan or ((shade < 0.75) and PAL.hairMid or PAL.furSky)
            local cTip = (shade < 0.5) and PAL.hairTop or PAL.furBright
            Lock(buf, ctrl, w, w * 0.55, { ux, uy, uz }, PAL.hairRoot, cMid, cTip, 0.18, 4, 8, 1.45)
        end
    end
end

local function BuildHead()
    local buf = {}
    SDF.Mesh(buf, HeadSDF, HeadColor, HEAD_CX, HEAD_CY, HEAD_CZ, 104, 84, 18, "x", 0.05, 0.9)
    SDF.Mesh(buf, NoseSDF, NoseColor, NOSE_CX, NOSE_CY, NOSE_CZ, 48, 36, 5, "x", 0.75, nil)

    for _, s in ipairs({ 1, -1 }) do
        -- Thick dark arched eyebrows
        HeadRibbon(buf, {
            { 9.0, s * 1.65, 4.75 }, { 9.0, s * 3.25, 5.70 }, { 8.4, s * 4.95, 5.65 }, { 7.4, s * 6.35, 4.75 },
        }, { 0.38, 0.62, 0.56, 0.16 }, PAL.ink, 0.07, 8)
        -- Smile line curling up from each mouth corner into the cheek
        HeadRibbon(buf, {
            { 9.6, s * 3.35, -4.95 }, { 8.6, s * 4.05, -4.15 }, { 7.6, s * 4.70, -3.20 }, { 6.8, s * 5.10, -2.40 },
        }, { 0.17, 0.15, 0.12, 0.03 }, PAL.ink, 0.05, 6)
    end
    -- Philtrum groove from the nose to the upper lip
    HeadRibbon(buf, { { 15.2, 0, -4.05 }, { 14.6, 0, -4.40 }, { 14.0, 0, -4.70 } }, { 0.10, 0.09, 0.05 }, PAL.ink, 0.04, 4)

    -- Small neat upper teeth tucked just inside the upper lip, plus small canines
    for _, ay in ipairs({ 0.55, 0.98, 1.38, 1.76, 2.12, 2.45 }) do
        for _, s in ipairs({ 1, -1 }) do
            Ellipsoid(buf, 12.85 - ay * ay * 0.36, s * ay, -5.10 + ay * ay * 0.10, 0.17, 0.19, 0.22, 8, 6, PAL.teeth, 0.30)
        end
    end
    for _, ay in ipairs({ 1.55, 1.95 }) do
        for _, s in ipairs({ 1, -1 }) do
            Ellipsoid(buf, 12.30 - ay * ay * 0.36, s * ay, -6.95 + ay * ay * 0.10, 0.15, 0.17, 0.19, 8, 6, PAL.teeth, 0.30)
        end
    end
    for _, s in ipairs({ 1, -1 }) do
        Lock(buf, { { 10.70, s * 2.75, -4.30 }, { 10.77, s * 2.72, -4.75 }, { 10.70, s * 2.68, -5.10 } }, 0.21, 0.19, { 1, 0, 0 }, PAL.teeth, PAL.teeth, PAL.teeth, 0.35, 3, 8, 1.2)
        Lock(buf, { { 11.05, s * 2.30, -6.95 }, { 11.12, s * 2.27, -6.52 }, { 11.05, s * 2.23, -6.20 } }, 0.19, 0.17, { 1, 0, 0 }, PAL.teeth, PAL.teeth, PAL.teeth, 0.35, 3, 8, 1.2)
    end

    for _, L in ipairs(HAIR_LOCKS) do
        Lock(buf, L[1], L[2], L[3], L[4], L[5], L[6], L[7], 0.16, 5, 10, 1.55)
    end
    HairStrands(buf, OnHead)
    return Compile(buf)
end

-- ----------------------------------------------------------------------------
-- EYES: big glossy sky-blue anime eyes wrapped onto the face
-- ----------------------------------------------------------------------------
local EYE_TARGET = { 8.6, 4.05, 1.85 }

local function EyeFrame(side)
    local px, py, pz, nx, ny, nz = OnHead(EYE_TARGET[1], side * EYE_TARGET[2], EYE_TARGET[3])
    -- up = world Z flattened onto the surface, right = up x normal (points toward +Y)
    local ux, uy, uz = Norm3(-nx * nz, -ny * nz, 1 - nz * nz)
    local rx, ry, rz = Cross(ux, uy, uz, nx, ny, nz)
    return { { px, py, pz }, { rx, ry, rz }, { ux, uy, uz } }
end

-- Disc layer projected onto the head: center offset (oa, ob), radii (ra, rb), lift off the surface
local function EyeDisc(buf, F, oa, ob, ra, rb, off, colFn, spec)
    local P, Rt, U = F[1], F[2], F[3]
    local segs, ringsN = 30, 3
    local grid = {}
    for ri = 0, ringsN do
        local rt = ri / ringsN
        grid[ri] = {}
        for si = 0, segs do
            local a = (si / segs) * pi * 2
            local ca, sa = cos(a), sin(a)
            local da, db = oa + ca * ra * rt, ob + sa * rb * rt
            local tx = P[1] + Rt[1] * da + U[1] * db
            local ty = P[2] + Rt[2] * da + U[2] * db
            local tz = P[3] + Rt[3] * da + U[3] * db
            local sx, sy, sz, nx, ny, nz = OnHead(tx + (tx - HEAD_CX) * 0.05, ty + (ty - HEAD_CY) * 0.05, tz + (tz - HEAD_CZ) * 0.05)
            local col = type(colFn) == "function" and colFn(rt, ca, sa) or colFn
            grid[ri][si] = MakeVert(sx + nx * off, sy + ny * off, sz + nz * off, nx, ny, nz, col, spec, 1, 255)
        end
    end
    for ri = 0, ringsN - 1 do
        for si = 0, segs - 1 do
            Quad(buf, grid[ri][si], grid[ri][si + 1], grid[ri + 1][si + 1], grid[ri + 1][si])
        end
    end
end

-- Arc band projected onto the head (lash line, closed "^" eyes)
local function EyeArc(buf, F, oa, ob, ra, rb, a0, a1, thick, off, col)
    local P, Rt, U = F[1], F[2], F[3]
    local segs = 20
    local inner, outer = {}, {}
    for si = 0, segs do
        local a = a0 + (a1 - a0) * (si / segs)
        local ca, sa = cos(a), sin(a)
        local taper = sin((si / segs) * pi) * 0.75 + 0.25
        for k = 1, 2 do
            local scale = (k == 1) and 1 or (1 + thick * taper / rb)
            local da, db = oa + ca * ra * scale, ob + sa * rb * scale
            local tx = P[1] + Rt[1] * da + U[1] * db
            local ty = P[2] + Rt[2] * da + U[2] * db
            local tz = P[3] + Rt[3] * da + U[3] * db
            local sx, sy, sz, nx, ny, nz = OnHead(tx, ty, tz)
            local v = MakeVert(sx + nx * off, sy + ny * off, sz + nz * off, nx, ny, nz, col, 0.08, 1, 255)
            if k == 1 then inner[si] = v else outer[si] = v end
        end
    end
    for si = 0, segs - 1 do
        Quad(buf, inner[si], inner[si + 1], outer[si + 1], outer[si])
    end
end

local function BuildEyesOpen()
    local buf = {}
    for _, s in ipairs({ 1, -1 }) do
        local F = EyeFrame(s)
        local gx = -s * 0.12
        EyeDisc(buf, F, 0, 0.08, 2.42, 2.58, 0.035, PAL.ink, 0.05)
        EyeDisc(buf, F, 0, 0.00, 2.22, 2.38, 0.07, function(rt, ca, sa)
            return Mix(PAL.sclera, PAL.scleraSh, max(0, sa) * rt * 0.55)
        end, 0.12)
        EyeDisc(buf, F, gx, -0.02, 1.90, 2.02, 0.105, PAL.irisRing, 0.30)
        EyeDisc(buf, F, gx, -0.04, 1.66, 1.78, 0.125, function(rt, ca, sa)
            return Mix(PAL.iris, PAL.irisGlow, max(0, -sa) * rt * 0.95)
        end, 0.40)
        EyeDisc(buf, F, gx, 0.08, 1.12, 1.22, 0.15, PAL.pupil, 0.55)
        EyeDisc(buf, F, gx - 0.62, 0.66, 0.52, 0.56, 0.175, PAL.sclera, 0.9)
        EyeDisc(buf, F, gx + 0.62, -0.70, 0.22, 0.22, 0.175, PAL.sclera, 0.9)
        EyeDisc(buf, F, gx - 0.12, 1.12, 0.13, 0.13, 0.175, PAL.sclera, 0.9)
        -- Thick upper lash line
        EyeArc(buf, F, 0, 0.06, 2.30, 2.46, pi * 0.08, pi * 0.92, 0.32, 0.09, PAL.ink)
    end
    return Compile(buf)
end

local function BuildEyesClosed()
    local buf = {}
    for _, s in ipairs({ 1, -1 }) do
        local F = EyeFrame(s)
        EyeArc(buf, F, 0, -0.55, 1.95, 1.25, pi * 0.12, pi * 0.88, 0.36, 0.09, PAL.ink)
    end
    return Compile(buf)
end

-- ----------------------------------------------------------------------------
-- TONGUE: big wide coral-pink tongue hanging out over the lower lip
-- ----------------------------------------------------------------------------
local function BuildTongue()
    local buf = {}
    local ctrl = { { 8.6, 0, -6.30 }, { 10.6, 0, -6.45 }, { 12.30, 0, -6.75 }, { 13.10, 0, -7.65 }, { 13.30, 0, -8.80 }, { 13.05, 0, -9.65 } }
    local widths = { 1.45, 1.85, 2.10, 2.25, 2.15, 1.55 }
    local pts = Spline(ctrl, 4)
    local n = #pts
    local rings = {}
    for i = 1, n do
        local t = (i - 1) / (n - 1)
        local a, b = pts[max(1, i - 1)], pts[min(n, i + 1)]
        local tx, _, tz = Norm3(b[1] - a[1], 0, b[3] - a[3])
        local wf = t * (#widths - 1) + 1
        local wi = floor(wf)
        local w = widths[min(#widths, wi)] + (widths[min(#widths, wi + 1)] - widths[min(#widths, wi)]) * (wf - wi)
        local endRound = (t > 0.86) and sqrt(max(0.02, 1 - ((t - 0.86) / 0.14) ^ 2)) or 1
        rings[i] = {
            c = pts[i], u = { 0, 1, 0 }, v = { -tz, 0, tx },
            ru = w * endRound, rv = 0.42 * endRound,
            deform = function(ca, sa, ou, ov)
                -- flatter top with a soft center groove
                if sa > 0 then ov = ov * (0.75 + 0.25 * abs(ca)) - 0.10 * (1 - abs(ca)) ^ 4 end
                return ou, ov
            end,
            col = function(ca, sa)
                if sa < -0.2 then return PAL.tongueSh end
                local groove = (1 - abs(ca)) ^ 8
                return Mix(Mix(PAL.tongue, PAL.tongueHi, Clamp01((t - 0.3) * 1.2) * 0.6), PAL.tongueSh, groove * 0.55)
            end,
        }
    end
    Loft(buf, rings, 22, true, true, 0.42, 255)
    return Compile(buf)
end

-- ----------------------------------------------------------------------------
-- EARS: tall broad leaf-shaped wolf ears (cyan back, navy rims & tips, pink inside)
-- ----------------------------------------------------------------------------
local function BuildEar(side)
    local buf = {}
    local H = 14.6
    local function W(t) return 4.05 * (1 - t) ^ 0.74 + 0.08 end
    local function D(t) return 2.45 * (1 - t) ^ 0.85 + 0.08 end
    local function X(t) return -sin(t * pi * 0.70) * 0.95 + t * 0.80 end
    local function Y(t) return side * t * 1.9 end
    local rings = {}
    local steps = 16
    for i = 0, steps do
        local t = i / steps
        rings[#rings + 1] = {
            c = { X(t), Y(t), t * H }, u = { 0, 1, 0 }, v = { 1, 0, 0 },
            ru = W(t), rv = D(t),
            deform = function(ca, sa, ou, ov)
                -- hollow concave scoop on the front face
                if sa > 0.10 and abs(ca) < 0.80 and t > 0.04 and t < 0.92 then
                    ov = ov - (1 - (ca / 0.80) ^ 2) * sin(t * pi) * 1.35
                end
                return ou, ov
            end,
            col = function(ca, sa)
                local lateral = ca * side
                if sa > 0.10 and t < 0.92 then
                    if lateral > 0.76 then
                        return Mix(PAL.earMid, PAL.earNavy, Clamp01(t * 1.5))
                    elseif lateral < -0.60 then
                        return Mix(PAL.furCyan, PAL.earNavy, Clamp01((t - 0.2) / 0.6))
                    end
                    if t > 0.16 and t < 0.84 and abs(ca) < 0.55 then
                        return Mix(PAL.earInner, PAL.earInnerSh, sin(((t - 0.16) / 0.68) * pi) * 0.80)
                    end
                    return PAL.earInner
                end
                local edge = Clamp01((abs(ca) - 0.70) / 0.30)
                local base
                if t < 0.55 then
                    base = Mix(PAL.furCyan, PAL.earMid, t / 0.55 * 0.5)
                else
                    base = Mix(Mix(PAL.furCyan, PAL.earMid, 0.5), PAL.earNavy, (t - 0.55) / 0.45)
                end
                return Mix(base, PAL.earNavy, edge * 0.7)
            end,
        }
    end
    Loft(buf, rings, 20, true, true, 0.09, 255)

    -- Soft wispy inner-ear fur lying across the lower scoop
    for k = 0, 10 do
        local tz = 0.5 + k * 0.62
        local t = tz / H
        local w, xc, yc = W(t), X(t), Y(t)
        local lean = (k % 2 == 0) and 0.12 or -0.05
        Lock(buf, {
            { xc + 0.70, yc - side * w * 0.66, tz },
            { xc + 0.38, yc - side * w * (0.20 - lean), tz + 0.9 },
            { xc + 0.26, yc + side * w * (0.18 + lean), tz + 2.0 },
        }, 0.34, 0.10, { 1, 0, 0 }, PAL.white, PAL.earInner, PAL.earInner, 0.03, 3, 6, 1.4)
    end
    -- Cyan fur blending the base into the head
    Lock(buf, { { 0.2, side * 2.4, 0.4 }, { 0.0, side * 3.6, 1.6 }, { -0.3, side * 4.2, 2.9 } }, 1.10, 0.75, { 1, 0, 0 }, PAL.furCyan, PAL.furSky, PAL.earMid, 0.06, 3, 8)
    Lock(buf, { { -1.0, side * -0.6, 0.3 }, { -1.3, side * 0.2, 1.9 }, { -1.2, side * 0.7, 3.4 } }, 1.40, 0.80, { 1, 0, 0 }, PAL.furDeep, PAL.furCyan, PAL.furCyan, 0.06, 3, 8)
    return Compile(buf)
end

-- ----------------------------------------------------------------------------
-- GLASSES: thick flat glossy royal-blue rectangles, straight bridge, hinge blocks
-- ----------------------------------------------------------------------------
local function FlatBar(buf, pts, faceW, depth, closed, faceN, hiAboveZ)
    local count = #pts
    local rings = {}
    for i = 1, count do
        local prev = pts[(i == 1) and (closed and count or 1) or (i - 1)]
        local nxt  = pts[(i == count) and (closed and 1 or count) or (i + 1)]
        local tx, ty, tz = Norm3(nxt[1] - prev[1], nxt[2] - prev[2], nxt[3] - prev[3])
        local ix, iy, iz = Cross(tx, ty, tz, faceN[1], faceN[2], faceN[3])
        if ix * ix + iy * iy + iz * iz < 1e-6 then ix, iy, iz = 0, 0, 1 end
        ix, iy, iz = Norm3(ix, iy, iz)
        local isHi = hiAboveZ and pts[i][3] > hiAboveZ
        rings[i] = {
            c = pts[i], u = { ix, iy, iz }, v = faceN, ru = faceW, rv = depth,
            deform = function(ca, sa)
                return (ca >= 0 and 1 or -1) * abs(ca) ^ 0.30 * faceW, (sa >= 0 and 1 or -1) * abs(sa) ^ 0.30 * depth
            end,
            col = function(ca, sa)
                if sa > 0.45 then return isHi and Mix(PAL.glasses, PAL.glassesHi, 0.55) or PAL.glasses end
                return PAL.glassesEdge
            end,
        }
    end
    if closed then rings[#rings + 1] = rings[1] end
    Loft(buf, rings, 16, not closed, not closed, 0.62, 255)
end

local function BuildGlasses()
    local frame, lens = {}, {}
    local LENS_Z, HALF_H, INNER_W = 1.45, 2.18, 3.30
    local innerTop = {}
    for _, side in ipairs({ 1, -1 }) do
        local nx, ny, nz = Norm3(0.95, side * 0.30, -0.14)
        local ux, uy = Norm3(-ny, nx, 0)
        ux, uy = ux * side, uy * side
        local vx, vy, vz = Cross(nx, ny, nz, ux, uy, 0)
        vx, vy, vz = Norm3(vx * side, vy * side, vz * side)
        local C = { 9.55, side * 4.40, LENS_Z }
        local function LP(s, h)
            local wrap = 0.032 * s * s
            return { C[1] + ux * s + vx * h - nx * wrap, C[2] + uy * s + vy * h - ny * wrap, C[3] + vz * h - nz * wrap }
        end
        local loop = {}
        local segs = 44
        for i = 0, segs - 1 do
            local a = (i / segs) * pi * 2
            local ca, sa = cos(a), sin(a)
            local hN = (sa >= 0 and 1 or -1) * abs(sa) ^ 0.30
            local sW = (ca >= 0) and (3.62 + 0.16 * hN) or INNER_W
            loop[#loop + 1] = LP((ca >= 0 and 1 or -1) * abs(ca) ^ 0.30 * sW, hN * HALF_H)
        end
        FlatBar(frame, loop, 0.46, 0.28, true, { nx, ny, nz }, LENS_Z + HALF_H * 0.6)

        -- tinted lens + diagonal glare
        local back = 0.08
        local ctr = MakeVert(C[1] - nx * back, C[2] - ny * back, C[3] - nz * back, nx, ny, nz, PAL.lens, 0.35, 1, 34)
        for i = 1, #loop do
            local p1, p2 = loop[i], loop[(i % #loop) + 1]
            Tri(lens, ctr,
                MakeVert(p1[1] - nx * back, p1[2] - ny * back, p1[3] - nz * back, nx, ny, nz, PAL.lens, 0.35, 1, 30),
                MakeVert(p2[1] - nx * back, p2[2] - ny * back, p2[3] - nz * back, nx, ny, nz, PAL.lens, 0.35, 1, 30))
        end
        local g = { LP(1.45, 1.55), LP(2.30, 1.55), LP(1.05, -0.35), LP(0.25, -0.35) }
        local gv = {}
        for i = 1, 4 do gv[i] = MakeVert(g[i][1] - nx * 0.05, g[i][2] - ny * 0.05, g[i][3] - nz * 0.05, nx, ny, nz, PAL.sclera, 0.2, 1, 88) end
        Quad(lens, gv[1], gv[2], gv[3], gv[4])

        -- hinge block + pin + temple arm
        local hp = LP(3.86, HALF_H - 0.45)
        local hinge = { hp[1] - nx * 0.15, hp[2] - ny * 0.15, hp[3] - nz * 0.15 }
        Ellipsoid(frame, hinge[1], hinge[2], hinge[3], 0.62, 0.50, 0.66, 10, 8, function(_, _, z)
            return (z > 0.15) and Mix(PAL.glasses, PAL.glassesHi, 0.5) or PAL.glasses
        end, 0.55)
        Ellipsoid(frame, hinge[1] - 0.10, hinge[2] + side * 0.48, hinge[3] + 0.02, 0.24, 0.10, 0.15, 8, 6, PAL.pin, 0.85)
        FlatBar(frame, {
            hinge,
            { 6.2, side * 8.45, hinge[3] + 0.05 },
            { 2.2, side * 8.80, hinge[3] + 0.10 },
            { -2.4, side * 8.15, hinge[3] - 0.25 },
        }, 0.34, 0.16, false, { 0, side, 0 })

        innerTop[side] = LP(-INNER_W + 0.05, HALF_H - 0.55)
    end
    local a, b = innerTop[-1], innerTop[1]
    local mid = { (a[1] + b[1]) * 0.5 + 0.30, 0, (a[3] + b[3]) * 0.5 + 0.05 }
    FlatBar(frame, { a, mid, b }, 0.37, 0.24, false, { 1, 0, 0 }, -99)
    return Compile(frame), Compile(lens)
end

-- ============================================================================
-- BODY
-- ============================================================================
local TorsoTufts = {}
local function TorsoTuft(ax, ay, az, bx, by, bz, r1, tag)
    local c = SDF.Cone(ax, ay, az, bx, by, bz, r1, 0.12)
    c.tag = tag
    TorsoTufts[#TorsoTufts + 1] = c
end
-- Soft full chest volume (the individual fur locks are added as lofts in BuildTorso)
TorsoTuft(4.8, 0.0, 11.6,  6.4, 0.0,  6.0, 2.6, "white")
-- Turquoise shoulder & collar fluff
TorsoTuft(1.2, 6.0, 11.4,  1.4, 9.2,  9.6, 1.7, "cyan")
TorsoTuft(-0.8, 6.2, 10.8, -1.2, 9.4, 8.6, 1.6, "deep")
TorsoTuft(-3.6, 3.6, 11.6, -5.2, 4.6, 9.4, 1.6, "deep")

local function TorsoBase(x, y, z)
    local ay = abs(y)
    local d = SDF.Ell(x, y, z, 0.6, 0, 6.0, 6.4, 7.9, 6.8)                      -- chest / rib cage
    d = SDF.Smin(d, SDF.Ell(x, y, z, 0.2, 0, -2.6, 5.0, 5.9, 6.0), 3.0)        -- waist
    d = SDF.Smin(d, SDF.Ell(x, y, z, -0.2, 0, -8.4, 5.7, 6.8, 4.6), 3.0)       -- hips
    d = SDF.Smin(d, SDF.Ell(x, ay, z, -0.2, 6.6, 9.2, 4.2, 3.8, 3.6), 2.5)     -- shoulders
    d = SDF.Smin(d, SDF.Ell(x, y, z, 0.4, 0, 11.6, 4.0, 4.3, 2.6), 2.0)        -- neck base
    return d
end

local function TorsoSDF(x, y, z)
    return SDF.AddTufts(TorsoBase(x, y, z), TorsoTufts, x, abs(y), z, 0.8)
end

local function TorsoColor(x, y, z, nx, ny, nz)
    local ay = abs(y)
    local base = TorsoBase(x, y, z)
    local tuft, td = SDF.NearestTuft(TorsoTufts, x, ay, z)
    if tuft and td < base then
        local t = SDF.ConeT(tuft, x, ay, z)
        if tuft.tag == "white" then return Mix(PAL.white, PAL.whiteSh, t * 0.30) end
        if tuft.tag == "cyan" then return Mix(PAL.furCyan, PAL.furSky, t * 0.8) end
        return Mix(PAL.furDeep, PAL.furCyan, t)
    end
    -- White chest & belly blaze
    local halfW = (z > 2) and (4.6 + (z - 2) * 0.12) or max(2.4, 4.6 + (z - 2) * 0.22)
    if x > 1.2 and ay < halfW and z > -9.5 then
        return Mix(PAL.white, PAL.furCyan, Smooth(halfW - 0.9, halfW, ay))
    end
    local c = Mix(PAL.furDeep, PAL.furCyan, Clamp01((x + 5.5) / 6.0))
    return Mix(c, PAL.furSky, Clamp01((z - 6) / 8) * 0.25)
end

local function BuildTorso()
    local buf = {}
    SDF.Mesh(buf, TorsoSDF, TorsoColor, 0.3, 0, 1.0, 80, 72, 17, "z", 0.05, 1.2)

    -- Layered fluffy white chest fur locks flowing downward (staggered rows)
    local rowsDef = {
        { z = 12.2, ys = { -4.9, -3.3, -1.65, 0, 1.65, 3.3, 4.9 }, w = 1.15, len = 3.8 },
        { z = 10.6, ys = { -4.1, -2.45, -0.8, 0.8, 2.45, 4.1 }, w = 1.15, len = 3.9 },
        { z = 8.9,  ys = { -4.4, -2.9, -1.45, 0, 1.45, 2.9, 4.4 }, w = 1.10, len = 3.6 },
        { z = 7.2,  ys = { -3.5, -2.1, -0.7, 0.7, 2.1, 3.5 }, w = 1.05, len = 3.4 },
        { z = 5.5,  ys = { -2.6, -1.3, 0, 1.3, 2.6 }, w = 1.00, len = 3.1 },
        { z = 3.9,  ys = { -1.6, 0, 1.6 }, w = 0.95, len = 2.8 },
    }
    for ri, row in ipairs(rowsDef) do
        for _, y in ipairs(row.ys) do
            local dx, dy, dz = Norm3(1, y * 0.05, 0)
            local r = SDF.Cast(TorsoSDF, 0.3, y, row.z, dx, 0, 0, 14)
            local sx = 0.3 + r
            local spread = y * 0.10
            local h = sin(ri * 12.9898 + y * 78.233) * 43758.5453
            h = h - floor(h)                                         -- deterministic 0..1 jitter
            local wob = (h - 0.5) * 0.9
            local len = row.len * (0.80 + h * 0.40)
            Lock(buf, {
                { sx - 0.50, y, row.z + 0.4 },
                { sx + 0.25, y + spread * 0.6 + wob * 0.4, row.z - len * 0.45 },
                { sx + 0.10, y + spread + wob, row.z - len },
            }, row.w * (0.9 + h * 0.2), 0.40, { 1, 0, 0 }, PAL.white, PAL.white, PAL.white, 0.03, 4, 8, 1.5, { 2.2, 0, 0.4 })
        end
    end
    -- Turquoise collar locks sweeping off the shoulders
    for _, s in ipairs({ 1, -1 }) do
        for _, d in ipairs({ { 2.2, 5.6, 12.0, 8.6 }, { 0.4, 6.6, 11.6, 9.6 }, { -1.8, 6.4, 11.2, 9.2 }, { 1.4, 8.2, 10.4, 7.6 }, { -0.8, 8.6, 9.8, 7.2 }, { -3.4, 5.4, 11.4, 9.0 } }) do
            Lock(buf, {
                { d[1], s * d[2], d[3] },
                { d[1] + 0.2, s * (d[2] + 1.8), d[3] - 1.2 },
                { d[1] + 0.1, s * (d[2] + 3.0), d[4] - 1.0 },
            }, 1.50, 0.60, { 1, 0, 0 }, PAL.furCyan, PAL.furCyan, PAL.furSky, 0.05, 4, 8, 1.35)
        end
    end
    return Compile(buf)
end

-- Tapered limb with soft fur clumping; z runs 0 -> -10
local function BuildLimb(colTop, colBot, rTop, rMid, rBot, fluff)
    local buf = {}
    local prof = {
        { 0.0, rTop * 0.92, 0.0 }, { -2.2, rTop, 0.1 }, { -5.5, rMid, 0.45 }, { -8.6, rBot * 1.05, 0.9 }, { -10.0, rBot * 0.85, 1.0 },
    }
    local rings = {}
    for i, p in ipairs(prof) do
        local col = Mix(colTop, colBot, p[3])
        local z = p[1]
        rings[i] = {
            c = { 0, 0, z }, u = { 1, 0, 0 }, v = { 0, 1, 0 }, ru = p[2], rv = p[2] * 0.96,
            deform = function(ca, sa, ou, ov)
                local a = math.atan2(sa, ca)
                local k = 1 + (fluff or 0.06) * sin(a * 6 + z * 0.9) * ((i > 1 and i < #prof) and 1 or 0.3)
                return ou * k, ov * k
            end,
            col = col,
        }
    end
    Loft(buf, rings, 18, true, true, 0.05, 255)
    return Compile(buf)
end

local function PawSDF(x, y, z)
    local d = SDF.Ell(x, y, z, 1.5, 0, 1.3, 3.3, 2.7, 1.5)
    for _, t in ipairs({ { 3.9, -1.85, 0.88 }, { 4.6, -0.64, 0.96 }, { 4.6, 0.64, 0.96 }, { 3.9, 1.85, 0.88 } }) do
        d = SDF.Smin(d, SDF.Ell(x, y, z, t[1], t[2], 1.05, 1.42, t[3], 1.02), 0.45)
    end
    return d
end

local function BuildPaw()
    local buf = {}
    SDF.Mesh(buf, PawSDF, function(x, y, z, nx, ny, nz)
        if nz < -0.55 then return PAL.pawPad, 0.15 end
        return PAL.white
    end, 2.0, 0, 1.2, 40, 30, 7, "x", 0.04, 0.5)
    return Compile(buf)
end

-- Plush tail segment along -X with fur clumping
local function BuildTailSeg(colA, colB, rA, rB, tipTaper)
    local buf = {}
    local prof = tipTaper
        and { { 0.5, rA * 0.95, 0 }, { -1.4, rA * 1.02, 0.25 }, { -3.4, rA * 0.82, 0.55 }, { -5.0, rA * 0.45, 0.85 }, { -5.9, rB, 1 } }
        or  { { 0.5, rA * 0.92, 0 }, { -1.4, rA + (rB - rA) * 0.4, 0.3 }, { -3.6, rA + (rB - rA) * 0.8, 0.65 }, { -5.8, rB, 1 } }
    local rings = {}
    for i, p in ipairs(prof) do
        local x = p[1]
        rings[i] = {
            c = { x, 0, 0 }, u = { 0, 1, 0 }, v = { 0, 0, 1 }, ru = p[2], rv = p[2],
            deform = function(ca, sa, ou, ov)
                local a = math.atan2(sa, ca)
                local k = 1 + 0.10 * sin(a * 7 + x * 1.3)
                return ou * k, ov * k
            end,
            col = Mix(colA, colB, p[3]),
        }
    end
    Loft(buf, rings, 18, true, true, 0.06, 255)
    return Compile(buf)
end

local function BuildNeck()
    local buf = {}
    local rings = {}
    local prof = { { 0, 3.6 }, { -2.5, 3.75 }, { -5.5, 3.95 }, { -8.6, 4.4 }, { -10.0, 4.0 } }
    for i, p in ipairs(prof) do
        local z = p[1]
        rings[i] = {
            c = { 0, 0, z }, u = { 1, 0, 0 }, v = { 0, 1, 0 }, ru = p[2], rv = p[2] * 1.04,
            deform = function(ca, sa, ou, ov)
                local k = 1 + 0.07 * sin(math.atan2(sa, ca) * 7 + z)
                return ou * k, ov * k
            end,
            col = function(ca, sa)
                if ca > 0.20 then return Mix(PAL.furCyan, PAL.white, Smooth(0.20, 0.50, ca)) end
                return Mix(PAL.furCyan, PAL.furDeep, Clamp01(-ca) * 0.5)
            end,
        }
    end
    Loft(buf, rings, 20, true, true, 0.05, 255)
    -- Fluffy neck ruff: white down the throat, turquoise around the sides & back
    for i = 0, 13 do
        local a = (i / 14) * pi * 2
        local ca, sa = cos(a), sin(a)
        for _, z in ipairs({ -2.6, -5.6 }) do
            local r0 = 3.6
            local col = (ca > 0.25) and PAL.white or ((ca > -0.2) and PAL.furSky or PAL.furCyan)
            local colTip = (ca > 0.25) and PAL.white or PAL.furSky
            Lock(buf, {
                { ca * r0 * 0.8, sa * r0 * 0.8, z + 0.6 },
                { ca * (r0 + 1.0), sa * (r0 + 1.0), z - 1.4 },
                { ca * (r0 + 1.5), sa * (r0 + 1.6), z - 3.4 },
            }, 1.25, 0.45, { ca, sa, 0 }, col, col, colTip, 0.04, 3, 8, 1.5)
        end
    end
    return Compile(buf)
end

local function BuildBelly()
    local buf = {}
    Ellipsoid(buf, 0, 0, 0, 5.6, 5.8, 5.8, 18, 14, function(_, _, z)
        return (z < -1.5) and PAL.whiteSh or PAL.white
    end, 0.04)
    return Compile(buf)
end

local function BuildVest()
    local buf = {}
    local rings = {}
    for i, p in ipairs({ { -4.2, 6.2, 7.2, PAL.vest }, { 1.5, 7.0, 8.0, PAL.vest }, { 6.6, 8.0, 8.9, PAL.vest }, { 9.4, 7.0, 7.6, PAL.vestStrap } }) do
        rings[i] = { c = { 0.5, 0, p[1] }, u = { 1, 0, 0 }, v = { 0, 1, 0 }, ru = p[2], rv = p[3], col = p[4] }
    end
    Loft(buf, rings, 20, true, true, 0.14, 255)
    for _, s in ipairs({ 1, -1 }) do
        Lock(buf, { { 3.4, s * 4.9, 8.6 }, { 0.4, s * 5.3, 12.4 }, { -3.2, s * 4.9, 8.6 } }, 1.45, 0.65, { 0, 1, 0 }, PAL.vestStrap, PAL.vestStrap, PAL.vestStrap, 0.12, 4, 8, 50)
    end
    Ellipsoid(buf, 8.15, 3.6, 4.8, 0.48, 1.32, 1.62, 12, 10, PAL.gold, 0.62)
    return Compile(buf)
end

local function BuildHolster()
    local buf = {}
    Loft(buf, {
        { c = { 0, 0, 1.2 }, u = { 1, 0, 0 }, v = { 0, 1, 0 }, ru = 4.4, rv = 4.4, col = PAL.vestStrap },
        { c = { 0, 0, -1.2 }, u = { 1, 0, 0 }, v = { 0, 1, 0 }, ru = 4.3, rv = 4.3, col = PAL.vestStrap },
    }, 14, true, true, 0.12, 255)
    Ellipsoid(buf, 0.4, -4.7, -0.5, 2.1, 1.35, 3.6, 12, 10, PAL.holster, 0.18)
    Lock(buf, { { 0.4, -4.8, 2.2 }, { -1.4, -4.9, 4.4 }, { -2.6, -4.9, 5.2 } }, 1.0, 0.65, { 0, 1, 0 }, PAL.gunMetal, PAL.holster, PAL.gunMetal, 0.25, 3, 8, 50)
    return Compile(buf)
end

-- ============================================================================
-- BUILD EVERYTHING (once per client)
-- ============================================================================
function M.Build()
    local frame, lens = BuildGlasses()
    return {
        Head       = BuildHead(),
        EyesOpen   = BuildEyesOpen(),
        EyesClosed = BuildEyesClosed(),
        Tongue     = BuildTongue(),
        EarL       = BuildEar(1),
        EarR       = BuildEar(-1),
        GlassFrame = frame,
        GlassLens  = lens,
        Torso      = BuildTorso(),
        Neck       = BuildNeck(),
        UpperArm   = BuildLimb(PAL.furCyan, PAL.furCyan, 2.75, 2.45, 2.15, 0.07),
        ForeArm    = BuildLimb(PAL.furCyan, PAL.white, 2.15, 1.95, 1.75, 0.06),
        Thigh      = BuildLimb(PAL.furCyan, PAL.furCyan, 3.85, 3.35, 2.55, 0.07),
        Shin       = BuildLimb(PAL.furCyan, PAL.white, 2.55, 2.15, 1.75, 0.06),
        Hock       = BuildLimb(PAL.white, PAL.white, 1.75, 1.55, 1.45, 0.04),
        Paw        = BuildPaw(),
        TailBase   = BuildTailSeg(PAL.furCyan, PAL.furSky, 2.8, 3.8, false),
        TailMid    = BuildTailSeg(PAL.furSky, PAL.furCyan, 3.8, 4.2, false),
        TailTip    = BuildTailSeg(PAL.white, PAL.white, 3.9, 0.30, true),
        BellyBulge = BuildBelly(),
        Vest       = BuildVest(),
        Holster    = BuildHolster(),
    }
end
