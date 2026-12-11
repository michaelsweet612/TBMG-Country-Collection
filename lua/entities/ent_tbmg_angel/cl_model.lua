--[[===========================================================================
    Angel — From-Scratch Sculpted Model (client only)
    ---------------------------------------------------------------------------
    Part of "TbMg's Country Collection".

    Matches the Angel reference art (portrait + full body). Built once, then
    shared by every Angel on the client:
      • Head, torso, neck, limbs, paws & tail are sculpted as smooth signed-
        distance shapes (muscles, fluffy fur tufts & markings blended into ONE
        seamless surface per part), then cast into meshes with soft ambient
        occlusion baked into the vertex colors.
      • Eyes, eyebrows & smile lines are wrapped exactly onto the face surface.
      • Ears, hair, fingers, claws, glasses & tongue are smooth lofts.
      • Fur parts carry UVs for a tiling fur-strand detail texture
        (materials/tbmg/angel_fur.png) that runs along the fur's flow.
      • Can be built incrementally inside a coroutine (M.Yield) so the game
        never freezes while the model is being made.

    TBMG_ANGEL_MODEL.Build() -> { PartName = { fur = {IMesh...}, plain = {IMesh...} }, ... }
    TBMG_ANGEL_MODEL.SKEL    -> skeleton / pose constants used by cl_init.lua Draw()
===========================================================================--]]

TBMG_ANGEL_MODEL = TBMG_ANGEL_MODEL or {}
local M = TBMG_ANGEL_MODEL

local sqrt, abs, min, max = math.sqrt, math.abs, math.min, math.max
local sin, cos, pi, floor = math.sin, math.cos, math.pi, math.floor
local atan2 = math.atan2

-- Ear mount (head-local), mirrored by side in Draw()
M.EAR_X, M.EAR_Y, M.EAR_Z = -1.3, 5.2, 5.2
M.EAR_YAW, M.EAR_ROLL     = 14, 22
-- Where a caught prop sits in the mouth (head-local)
M.MOUTH_HOLD = { 12.8, 0, -6.2 }

-- Skeleton & pose constants (proportions measured from the full-body reference)
M.SKEL = {
    TORSO_Z          = 43.1,   -- standing torso pivot height (feet exactly on the ground)
    TORSO_Z_SIT      = 14.2,
    TORSO_X_SIT      = -3.5,
    TORSO_PITCH_SIT  = -6,
    TORSO_Z_QUAD     = 24.7,
    TORSO_X_QUAD     = -1.0,
    TORSO_PITCH_QUAD = 95,

    HEAD_SCALE       = 0.82,   -- head size vs body (full-body reference proportions)
    NECK_BASE        = { 0.4, 0, 16.0 },
    NECK_PITCH_QUAD  = -52,
    HEAD_ATTACH      = { 0.8, 0, 10.2 },

    SHOULDER         = { 0.4, 8.6, 13.8 },
    SHOULDER_Q       = { 1.6, 6.8, 13.8 },
    UPPER_ARM        = 11.6,
    FOREARM          = 10.3,
    HAND_PITCH       = 80,
    HAND_ROLL        = -90,
    HAND_PITCH_Q     = 0,
    Q_SHOULDER       = -110,
    Q_ELBOW          = 46,

    HIP              = { -0.4, 4.9, -10.6 },
    THIGH            = 13.0,
    SHIN             = 9.8,
    HOCK             = 7.4,
    FOOT_TOE_OUT     = 8,
    SIT_THIGH        = -124,
    SIT_KNEE         = 145,
    SIT_HOCK         = -117,
    Q_THIGH          = -140,
    Q_KNEE           = 92,
    Q_HOCK           = -70,

    TAIL_ROOT        = { -5.0, 0, -10.4 },
    TAIL_STEP        = 5.4,
    TAIL_PITCH       = -55,
    TAIL_PITCH_SIT   = 18,
    TAIL_PITCH_Q     = -58,
    TAIL_DP          = { 14, 26, 30, 26, 18 },
    TAIL_YAW         = -60,     -- idle tail sweeps out to his left like the reference

    BELLY            = { 4.6, 0, -3.0 },
    HOLSTER_Z        = -5.4,
    VEST_TEXT_FRONT  = { 6.40, 0, 1.8 },
    VEST_TEXT_BACK   = { -5.60, 0, 1.8 },
}

-- Fur detail texture: one repeat every FUR_TILE units; vertex colors are boosted to
-- cancel the texture's average darkening (its mean brightness is ~0.931).
M.FUR_TEXTURE = "tbmg/angel_fur.png"
local FUR_TILE = 4.2
local FUR_GAIN = 1 / 0.931
local FACE_UV  = { 0.9775, 0.6963 }   -- smooth, bright spot of the fur texture used on the face

-- ============================================================================
-- PALETTE (sampled from the reference art)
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
    pad        = {  42,  62, 127 },
    padHi      = {  76, 100, 170 },
    claw       = {  30,  42,  86 },
    clawHi     = {  80, 102, 160 },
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

-- Deterministic 0..1 hash (so every client builds the exact same fur)
local function Hash(i, k)
    local h = sin(i * 12.9898 + k * 78.233) * 43758.5453
    return h - floor(h)
end

-- Piecewise-linear lookup in a { {key, value}, ... } table sorted by ascending key
local function Curve(tbl, k)
    if k <= tbl[1][1] then return tbl[1][2] end
    for i = 2, #tbl do
        local a, b = tbl[i - 1], tbl[i]
        if k <= b[1] then
            return a[2] + (b[2] - a[2]) * ((k - a[1]) / (b[1] - a[1]))
        end
    end
    return tbl[#tbl][2]
end

-- Cooperative build: when running inside M._co, give the frame back once the budget is used
function M.Yield()
    local co = M._co
    if co and coroutine.running() == co and SysTime() > (M._deadline or 0) then
        coroutine.yield()
    end
end

-- ============================================================================
-- SHADING (baked into vertex colors: key + fill + rim + specular + AO)
-- ============================================================================
local LKX, LKY, LKZ = Norm3(0.55, 0.25, 0.78)
local LFX, LFY, LFZ = Norm3(-0.62, -0.40, 0.35)
local HX, HY, HZ    = Norm3(LKX + 0.78, LKY + 0.14, LKZ + 0.34)

-- Vertex record: { x, y, z, nx, ny, nz, r, g, b, a, u, v }
local function MakeVert(x, y, z, nx, ny, nz, col, spec, ao, alpha, u, v)
    local d1  = (nx * LKX + ny * LKY + nz * LKZ) * 0.5 + 0.5
    local hl  = d1 ^ 1.2
    local d2  = max(0, nx * LFX + ny * LFY + nz * LFZ) * 0.20
    local rim = (1 - abs(nx)) ^ 2.2 * 0.12
    local s   = 0
    if spec and spec > 0 then
        s = max(0, nx * HX + ny * HY + nz * HZ) ^ 18 * spec
    end
    local occ = 0.60 + 0.40 * (ao or 1)
    local mul = (0.58 + hl * 0.47 + d2 + rim) * occ
    local r = floor(min(255, max(0, col[1] * mul + s * 230 + rim * 10)))
    local g = floor(min(255, max(0, col[2] * mul + s * 238 + rim * 16)))
    local b = floor(min(255, max(0, col[3] * mul + s * 250 + rim * 20)))
    return { x, y, z, nx, ny, nz, r, g, b, alpha or 255, u or 0, v or 0 }
end

local function Tri(buf, a, b, c)
    local n = #buf
    buf[n + 1], buf[n + 2], buf[n + 3] = a, b, c
end
local function Quad(buf, a, b, c, d)
    Tri(buf, a, b, c)
    Tri(buf, a, c, d)
end

-- Compiles a vertex buffer into IMesh chunks (<= 30000 verts each). gain brightens colors
-- (used for fur parts to cancel the detail texture's darkening).
local function Compile(buf, gain)
    gain = gain or 1
    local list, total, i = {}, #buf, 1
    while i <= total do
        local cnt = min(30000, total - i + 1)
        local m = Mesh()
        mesh.Begin(m, MATERIAL_TRIANGLES, floor(cnt / 3))
        for k = i, i + cnt - 1 do
            local v = buf[k]
            mesh.Position(Vector(v[1], v[2], v[3]))
            mesh.Normal(Vector(v[4], v[5], v[6]))
            mesh.TexCoord(0, v[11] or 0, v[12] or 0)
            mesh.Color(min(255, floor(v[7] * gain)), min(255, floor(v[8] * gain)), min(255, floor(v[9] * gain)), v[10])
            mesh.AdvanceVertex()
        end
        mesh.End()
        list[#list + 1] = m
        i = i + cnt
        M.Yield()
    end
    return list
end

-- A model part = fur meshes (drawn with the fur detail texture) + plain meshes
local function NewPart() return { fur = {}, plain = {} } end
local function CompilePart(P) return { fur = Compile(P.fur, FUR_GAIN), plain = Compile(P.plain, 1) } end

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
--   axis "x": poles at front/back (fur flows front -> back)   axis "z": poles top/bottom (fur flows downward)
--   repU / repV: fur texture repeats around / along the part
function SDF.Mesh(buf, f, colorFn, cx, cy, cz, nTheta, nPhi, rmax, axis, spec, aoScale, repU, repV, faceFade)
    repU, repV = repU or 0, repV or 0
    local rows = {}
    for i = 0, nPhi do
        local phi = (i / nPhi) * pi
        local sp, cp = sin(phi), cos(phi)
        local row = {}
        local vv = (i / nPhi) * repV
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
            local uu = (j / nTheta) * repU
            local vvv = vv
            if faceFade then
                -- near the front pole (the face) blend toward one smooth bright texel: no streaks on the muzzle
                local t = Smooth(faceFade[1], faceFade[2], i / nPhi)
                uu  = FACE_UV[1] + (uu - FACE_UV[1]) * t
                vvv = FACE_UV[2] + (vv - FACE_UV[2]) * t
            end
            if flat then
                local v = MakeVert(px, py, pz, 0.6, 0, 0.8, col, 0, 1, 255, uu, vvv)
                v[4], v[5], v[6] = nx, ny, nz
                row[j] = v
            else
                row[j] = MakeVert(px, py, pz, nx, ny, nz, col, sp2 or spec, ao, 255, uu, vvv)
            end
        end
        local c = row[0]
        local seamU = repU
        if faceFade then seamU = FACE_UV[1] + (repU - FACE_UV[1]) * Smooth(faceFade[1], faceFade[2], i / nPhi) end
        row[nTheta] = { c[1], c[2], c[3], c[4], c[5], c[6], c[7], c[8], c[9], c[10], seamU, c[12] }
        rows[i] = row
        M.Yield()
    end
    for i = 0, nPhi - 1 do
        local r1, r2 = rows[i], rows[i + 1]
        for j = 0, nTheta - 1 do
            Quad(buf, r1[j], r1[j + 1], r2[j + 1], r2[j])
        end
    end
end

-- Tuft list helpers shared by every fluffy part
local function AddTuft(list, ax, ay, az, bx, by, bz, r1, tag, r2)
    local c = SDF.Cone(ax, ay, az, bx, by, bz, r1, r2 or 0.10)
    c.tag = tag
    list[#list + 1] = c
    return c
end

local function TuftColor(c, x, y, z)
    local t = SDF.ConeT(c, x, y, z)
    local tag = c.tag
    if tag == "white" then
        return Mix(PAL.white, PAL.whiteSh, 0.08 + t * 0.30)
    elseif tag == "cyan" then
        return Mix(PAL.furCyan, PAL.furSky, t * 0.85)
    elseif tag == "sky" then
        return Mix(PAL.furSky, PAL.furBright, t)
    elseif tag == "deep" then
        return Mix(PAL.furDeep, PAL.furCyan, t)
    end
    return PAL.furCyan
end

-- Base distance + tufts (mirror = evaluate tufts with |y| for left/right symmetric parts)
local function SDFPart(base, tufts, mirror, k)
    return function(x, y, z)
        return SDF.AddTufts(base(x, y, z), tufts, x, mirror and abs(y) or y, z, k or 0.7)
    end
end

-- Color: points on a tuft take the tuft's color, everything else uses markings()
local function PartColor(base, tufts, mirror, markings)
    return function(x, y, z, nx, ny, nz)
        local yy = mirror and abs(y) or y
        local t, td = SDF.NearestTuft(tufts, x, yy, z)
        if t and td < base(x, y, z) then
            return TuftColor(t, x, yy, z)
        end
        return markings(x, y, z, nx, ny, nz)
    end
end

-- Snow-white fur that cools to soft lavender-grey on surfaces facing away from the light
local function WhiteFur(nx, ny, nz)
    return Mix(PAL.white, PAL.whiteSh, Clamp01(0.15 - nx * 0.45 - nz * 0.35) * 0.75)
end

-- Turquoise body fur with gentle painterly tone variation (front/top lighter, back/under deeper)
local function CyanFur(nx, ny, nz)
    local c = Mix(PAL.furDeep, PAL.furCyan, Clamp01(0.62 + nx * 0.32 + nz * 0.20 - abs(ny) * 0.22))
    return Mix(c, PAL.furSky, Clamp01(nz * 0.55 + nx * 0.25 - 0.15) * 0.40)
end

-- ============================================================================
-- LOFT / TUBE HELPERS
-- ============================================================================

-- rings: { c = {x,y,z}, u = {x,y,z}, v = {x,y,z}, ru, rv, deform = fn(ca,sa,ou,ov)->ou,ov, col = fn(ca,sa,ri,n) | color }
-- repU / tileLen: fur texture repeats around the tube / units per repeat along it
local function Loft(buf, rings, sides, capStart, capEnd, spec, alpha, repU, tileLen)
    repU = repU or 0
    local P = {}
    local vAcc, prevC = 0, nil
    for ri = 1, #rings do
        local rg = rings[ri]
        local c, u, v = rg.c, rg.u, rg.v
        if tileLen and prevC then
            vAcc = vAcc + sqrt((c[1] - prevC[1]) ^ 2 + (c[2] - prevC[2]) ^ 2 + (c[3] - prevC[3]) ^ 2) / tileLen
        end
        prevC = c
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
            row[si] = MakeVert(px, py, pz, nx, ny, nz, col, spec, rg.ao, alpha, (si / sides) * repU, vAcc)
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
        local cv = { c[1], c[2], c[3], nx, ny, nz, col[7], col[8], col[9], col[10], col[11], col[12] }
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

-- Tapered curved fur lock / finger / claw along a spline (elliptical cross-section)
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
    local repU = max(1, floor(2 * pi * w0 / FUR_TILE + 0.5))
    Loft(buf, rings, sides or 9, true, true, spec or 0.10, 255, repU, FUR_TILE)
end

-- UV ellipsoid (teeth, pads, badge, hinge blocks...)
local function Ellipsoid(buf, cx, cy, cz, rx, ry, rz, segU, segV, colFn, spec, repU, repV)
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
            G[iv][iu] = MakeVert(cx + lx, cy + ly, cz + lz, nx, ny, nz, col, spec, 1, 255, (iu / segU) * (repU or 0), (iv / segV) * (repV or 0))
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
-- Back-of-head mane flowing down toward the nape
HeadTuft(-5.8, 2.6,  2.0,  -8.4,  3.2, -1.8,  1.60, "deep")
HeadTuft(-6.4, 0.0,  1.0,  -8.8,  0.0, -2.6,  1.70, "deep")
HeadTuft(-4.6, 4.6,  3.6,  -7.0,  5.6,  0.6,  1.50, "cyan")
HeadTuft(-6.8, 1.4, -2.2,  -8.4,  1.8, -5.8,  1.50, "deep")
HeadTuft(-3.2, 5.8,  5.6,  -5.6,  6.8,  3.2,  1.35, "cyan")
-- Chin / throat fluff
HeadTuft(6.6, 1.3, -7.4,   5.6,  1.9, -9.6,  1.10, "white")
HeadTuft(6.9, 0.0, -7.6,   6.1,  0.0, -9.9,  1.15, "white")

local HeadMuzzle = SDF.Cone(5.8, 0, -1.2, 12.1, 0, -3.10, 3.85, 2.20)

-- Which mouth is being sculpted: closed smile (default) or open & panting
local HEAD_MOUTH_OPEN = false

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
    if HEAD_MOUTH_OPEN then
        d = SDF.Smin(d, SDF.Ell(x, y, z, 8.9, 0, -7.45, 4.0, 2.9, 1.40), 1.0)    -- lower jaw (open)
    else
        d = SDF.Smin(d, SDF.Ell(x, y, z, 9.2, 0, -6.15, 3.9, 2.7, 1.35), 1.4)    -- lower jaw (closed)
    end
    return d
end

local function HeadSDF(x, y, z)
    local d = HeadBase(x, y, z)
    d = SDF.AddTufts(d, HeadTufts, x, abs(y), z, 0.75)
    if HEAD_MOUTH_OPEN then
        d = SDF.Smax(d, -HeadCarve(x, y, z), 0.30)                              -- open smiling mouth
    end
    return d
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
        if z < 1.7 then return PAL.white end   -- below the eyes stays pure white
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
    local carve = HEAD_MOUTH_OPEN and x > 6.0 and HeadCarve(x, y, z) or 99
    if carve < 0.16 or (z < -5.6 and carve < 0.55) then   -- mouth interior + dark lower lip rim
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

local NOSTRIL = SDF.Cone(15.62, 0.58, -2.72, 15.22, 1.30, -3.18, 0.34, 0.20)

local function NoseNostril(x, ay, z)
    return SDF.ConeD(NOSTRIL, x, ay, z)
end

local function NoseSDF(x, y, z)
    local ay = abs(y)
    -- heart-shaped taper: narrower toward the bottom
    local taper = 1 + max(0, -(z + 2.35)) * 0.38
    local d = SDF.Ell(x, ay * taper, z, 13.95, 0, -2.60, 1.95, 2.62, 1.80)
    d = SDF.Smin(d, SDF.Ell(x, y, z, 13.0, 0, -1.70, 1.5, 1.95, 1.10), 0.6)
    return SDF.Smax(d, -NoseNostril(x, ay, z), 0.12)
end

local function NoseColor(x, y, z, nx, ny, nz)
    local nd = NoseNostril(x, abs(y), z)
    if nd < 0.05 then return PAL.nostril, 0.1 end
    if nd < 0.25 then return Mix(PAL.nostril, PAL.nose, (nd - 0.05) / 0.20), 0.4 end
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
}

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

-- Fur flowing back over the crown and down the back of the head
local function BackHair(buf, onHead)
    for i = 1, 26 do
        local rx = -6.4 + Hash(i, 11) * 5.4
        local ry = -5.0 + Hash(i, 12) * 10.0
        local sx, sy, sz, nx, ny, nz = onHead(rx, ry, 12)
        if sz > 2.5 then
            local root = { sx - nx * 0.6, sy - ny * 0.6, sz - nz * 0.6 }
            local len = 3.6 + Hash(i, 13) * 2.4
            local fy = ry * 0.10
            local ctrl = {
                root,
                { root[1] - len * 0.35, root[2] + fy, root[3] + len * 0.22 },
                { root[1] - len * 0.72, root[2] + fy * 1.8, root[3] + len * 0.05 },
                { root[1] - len * 0.95, root[2] + fy * 2.4, root[3] - len * 0.35 },
            }
            local shade = Hash(i, 14)
            Lock(buf, ctrl, 1.0 + shade * 0.4, 0.55, { 0, 0, 1 }, PAL.furDeep,
                (shade < 0.5) and PAL.furCyan or PAL.hairMid, (shade < 0.5) and PAL.furSky or PAL.hairTop, 0.12, 4, 8, 1.5)
        end
    end
end

local function BuildHead(open)
    HEAD_MOUTH_OPEN = open
    local P = NewPart()
    SDF.Mesh(P.fur, HeadSDF, HeadColor, HEAD_CX, HEAD_CY, HEAD_CZ, 104, 84, 18, "x", 0.05, 0.9, 13, 7, { 0.20, 0.42 })
    SDF.Mesh(P.plain, NoseSDF, NoseColor, NOSE_CX, NOSE_CY, NOSE_CZ, 48, 36, 5, "x", 0.75, nil)
    local buf = P.plain   -- brows, mouth lines & teeth carry no fur texture

    for _, s in ipairs({ 1, -1 }) do
        -- Thick dark arched eyebrows
        HeadRibbon(buf, {
            { 9.0, s * 1.65, 4.75 }, { 9.0, s * 3.25, 5.70 }, { 8.4, s * 4.95, 5.65 }, { 7.4, s * 6.35, 4.75 },
        }, { 0.38, 0.62, 0.56, 0.16 }, PAL.ink, 0.07, 8)
        if open then
            -- Smile line curling up from each mouth corner into the cheek
            HeadRibbon(buf, {
                { 9.6, s * 3.35, -4.95 }, { 8.6, s * 4.05, -4.15 }, { 7.6, s * 4.70, -3.20 }, { 6.8, s * 5.10, -2.40 },
            }, { 0.17, 0.15, 0.12, 0.03 }, PAL.ink, 0.05, 6)
        else
            -- Closed, gentle smiling mouth line curving up into the cheeks
            HeadRibbon(buf, {
                { 13.6, 0, -5.30 }, { 12.7, s * 1.30, -5.35 }, { 11.3, s * 2.50, -5.10 },
                { 9.9, s * 3.30, -4.60 }, { 8.8, s * 3.90, -3.90 }, { 8.0, s * 4.30, -3.15 },
            }, { 0.13, 0.15, 0.15, 0.12, 0.08, 0.02 }, PAL.ink, 0.05, 6)
        end
    end
    -- Philtrum groove from the nose down to the upper lip
    if open then
        HeadRibbon(buf, { { 15.2, 0, -4.05 }, { 14.6, 0, -4.40 }, { 14.0, 0, -4.70 } }, { 0.10, 0.09, 0.05 }, PAL.ink, 0.04, 4)
    else
        HeadRibbon(buf, { { 15.0, 0, -4.30 }, { 14.4, 0, -4.80 }, { 13.7, 0, -5.25 } }, { 0.09, 0.09, 0.07 }, PAL.ink, 0.04, 4)
    end

    if open then
        -- A neat row of small upper teeth and two short canines (no spiky lower row)
        for _, ay in ipairs({ 0.62, 1.10, 1.56, 2.00 }) do
            for _, s in ipairs({ 1, -1 }) do
                Ellipsoid(buf, 12.85 - ay * ay * 0.36, s * ay, -5.12 + ay * ay * 0.10, 0.16, 0.19, 0.18, 8, 6, PAL.teeth, 0.25)
            end
        end
        for _, s in ipairs({ 1, -1 }) do
            Lock(buf, { { 10.95, s * 2.60, -4.45 }, { 11.00, s * 2.58, -4.75 }, { 10.95, s * 2.55, -5.00 } }, 0.17, 0.15, { 1, 0, 0 }, PAL.teeth, PAL.teeth, PAL.teeth, 0.30, 3, 8, 1.2)
        end
    end
    HEAD_MOUTH_OPEN = false
    return CompilePart(P)
end

-- Hair crest + back-of-head fur (shared by both mouth versions)
local function BuildHair()
    local P = NewPart()
    for _, L in ipairs(HAIR_LOCKS) do
        Lock(P.fur, L[1], L[2], L[3], L[4], L[5], L[6], L[7], 0.16, 5, 10, 1.55)
    end
    HairStrands(P.fur, OnHead)
    BackHair(P.fur, OnHead)
    return CompilePart(P)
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
    return { fur = {}, plain = Compile(buf) }
end

local function BuildEyesClosed()
    local buf = {}
    for _, s in ipairs({ 1, -1 }) do
        local F = EyeFrame(s)
        EyeArc(buf, F, 0, -0.55, 1.95, 1.25, pi * 0.12, pi * 0.88, 0.36, 0.09, PAL.ink)
    end
    return { fur = {}, plain = Compile(buf) }
end

-- ----------------------------------------------------------------------------
-- TONGUE: big wide coral-pink tongue hanging out over the lower lip
-- ----------------------------------------------------------------------------
local function BuildTongue()
    local buf = {}
    -- Little tongue tip poking out between the closed, smiling lips ("blep")
    local ctrl = { { 12.0, 0, -5.25 }, { 13.25, 0, -5.38 }, { 13.95, 0, -5.80 }, { 14.05, 0, -6.55 }, { 13.75, 0, -7.25 } }
    local widths = { 0.95, 1.10, 1.22, 1.20, 0.92 }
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
            ru = w * endRound, rv = 0.34 * endRound,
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
    return { fur = {}, plain = Compile(buf) }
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
    Loft(buf, rings, 20, true, true, 0.09, 255, 3, FUR_TILE)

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
    return { fur = Compile(buf, FUR_GAIN), plain = {} }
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
    return { fur = {}, plain = Compile(frame) }, { fur = {}, plain = Compile(lens) }
end

-- ============================================================================
-- BODY (full-body reference: slim athletic build, white front blaze, white
-- forearms/hands/feet, navy pads & claws, big two-tone plume tail)
-- ============================================================================
local BODY = {}

-- ----------------------------------------------------------------------------
-- TORSO: chest & abs, white front blaze, spiky white chest ruff, fluffy flanks,
-- shoulders & tail root, white groin fluff
-- ----------------------------------------------------------------------------
local TORSO_TUFTS = {}
for _, y in ipairs({ 0, 1.5, 3.0, 4.4 }) do
    AddTuft(TORSO_TUFTS, 4.0, y, 13.2, 6.3, y * 1.14, 7.4 + y * 0.32, 1.6, "white")
end
for _, y in ipairs({ 0.75, 2.25, 3.8 }) do
    AddTuft(TORSO_TUFTS, 4.7, y, 11.0, 6.6, y * 1.12, 5.9 + y * 0.34, 1.45, "white")
end
AddTuft(TORSO_TUFTS, 5.0, 0, 9.6, 6.3, 0, 3.8, 1.35, "white")
AddTuft(TORSO_TUFTS, 5.2, 1.4, 8.6, 6.4, 1.7, 3.6, 1.1, "white")
AddTuft(TORSO_TUFTS, -0.6, 6.4, 3.5, -1.0, 7.5, 0.6, 1.2, "cyan")
AddTuft(TORSO_TUFTS, -0.2, 5.6, -1.2, -0.6, 6.6, -4.0, 1.1, "cyan")
AddTuft(TORSO_TUFTS, -0.4, 6.2, -5.2, -0.8, 7.3, -8.0, 1.15, "deep")
AddTuft(TORSO_TUFTS, 0.2, 8.4, 12.8, 0.0, 10.4, 11.2, 1.3, "cyan")
AddTuft(TORSO_TUFTS, -1.8, 8.0, 12.4, -2.4, 9.8, 10.6, 1.2, "deep")
AddTuft(TORSO_TUFTS, 2.4, 0, -12.8, 2.1, 0, -16.8, 1.7, "white")
AddTuft(TORSO_TUFTS, 2.0, 1.5, -12.6, 1.7, 2.1, -15.8, 1.3, "white")
AddTuft(TORSO_TUFTS, -4.6, 0, -9.6, -6.2, 0, -11.6, 1.3, "deep")
AddTuft(TORSO_TUFTS, -4.2, 0, 12.2, -5.0, 0, 8.4, 1.5, "deep")
AddTuft(TORSO_TUFTS, -4.4, 1.8, 10.4, -5.0, 2.2, 6.6, 1.3, "deep")
AddTuft(TORSO_TUFTS, -4.6, 0, 7.4, -5.1, 0, 3.6, 1.3, "deep")

local TORSO_ABS_Z = { 3.0, 0.8, -1.4 }

-- The upper torso is sculpted in compact coordinates and stretched 1.25x above the waist,
-- giving the longer chest of the full-body reference (distances stay conservative).
local function TorsoZ(z)
    if z > 4 then return 4 + (z - 4) / 1.25 end
    return z
end

local function TorsoBase(x, y, z)
    local ay = abs(y)
    local d = SDF.Ell(x, y, z, 0.4, 0, 6.6, 5.0, 7.6, 7.4)                       -- rib cage
    d = SDF.Smin(d, SDF.Ell(x, ay, z, 3.0, 3.3, 8.6, 2.5, 3.5, 2.6), 1.6)        -- pecs
    d = SDF.Smin(d, SDF.Ell(x, ay, z, -1.2, 5.0, 6.6, 3.6, 3.4, 5.2), 2.0)       -- lats
    d = SDF.Smin(d, SDF.Ell(x, ay, z, -0.2, 7.3, 10.6, 3.4, 3.2, 3.0), 2.4)      -- shoulder caps
    d = SDF.Smin(d, SDF.Ell(x, y, z, -0.6, 0, 12.4, 3.8, 5.0, 2.7), 2.4)         -- trapezius
    d = SDF.Smin(d, SDF.Ell(x, y, z, 0.3, 0, 13.6, 3.4, 3.8, 2.2), 1.8)          -- neck base
    d = SDF.Smin(d, SDF.Ell(x, y, z, 0.4, 0, -2.6, 4.2, 4.9, 6.2), 3.0)          -- abdomen
    d = SDF.Smin(d, SDF.Ell(x, ay, z, 0.0, 4.0, -3.2, 3.0, 1.7, 4.2), 2.2)       -- obliques
    for i = 1, #TORSO_ABS_Z do
        d = SDF.Smin(d, SDF.Ell(x, ay, z, 4.05, 1.25, TORSO_ABS_Z[i], 0.8, 1.15, 1.0), 0.8)
    end
    d = SDF.Smin(d, SDF.Ell(x, y, z, -0.2, 0, -8.8, 4.9, 6.6, 4.6), 3.0)         -- pelvis
    d = SDF.Smin(d, SDF.Ell(x, ay, z, -3.2, 2.7, -10.0, 2.9, 3.2, 3.2), 2.0)     -- glutes
    d = SDF.Smin(d, SDF.Ell(x, y, z, 2.0, 0, -11.8, 2.4, 2.8, 2.4), 1.8)         -- groin
    d = SDF.Smin(d, SDF.Ell(x, ay, z, -0.2, 4.6, -10.4, 3.2, 2.6, 3.2), 2.0)     -- hip joints
    return SDF.Smax(d, -SDF.Ell(x, y, z, 4.45, 0, -4.4, 0.35, 0.28, 0.42), 0.2) -- navel
end

-- White front blaze half-width by height (throat -> chest -> belly -> groin), from the reference
local TORSO_WHITE = { { -15, 2.6 }, { -12, 3.8 }, { -9, 4.4 }, { -6, 4.4 }, { -3, 4.3 }, { 0, 4.5 }, { 3, 5.0 }, { 6, 6.4 }, { 9, 6.6 }, { 12, 4.9 }, { 13.6, 3.4 }, { 16, 2.6 } }

local function TorsoMarkings(x, y, z, nx, ny, nz)
    local ay = abs(y)
    local halfW = Curve(TORSO_WHITE, z) + 0.35 * sin(z * 2.9) + 0.22 * sin(z * 6.1 + 1.3)
    local frontX = (z < -9) and -1.6 or 0.9
    if x > frontX and ay < halfW then
        return Mix(WhiteFur(nx, ny, nz), PAL.whiteSh, Smooth(halfW - 0.6, halfW, ay) * 0.22)
    end
    return CyanFur(nx, ny, nz)
end

function BODY.Torso()
    local P = NewPart()
    local f = SDFPart(TorsoBase, TORSO_TUFTS, true, 1.0)
    local colorFn = PartColor(TorsoBase, TORSO_TUFTS, true, TorsoMarkings)
    SDF.Mesh(P.fur, function(x, y, z) return f(x, y, TorsoZ(z)) end,
        function(x, y, z, nx, ny, nz) return colorFn(x, y, TorsoZ(z), nx, ny, nz) end,
        0.4, 0, 1.4, 84, 84, 23, "z", 0.05, 0.75, 10, 9)
    return CompilePart(P)
end

-- ----------------------------------------------------------------------------
-- NECK: thick column, white throat with fluffy ruff, turquoise sides & nape
-- ----------------------------------------------------------------------------
local NECK_TUFTS = {}
for _, y in ipairs({ 0, 1.4, 2.6 }) do
    AddTuft(NECK_TUFTS, 3.4, y, 5.6, 4.7, y * 1.1, 1.2, 1.3, "white")
end
AddTuft(NECK_TUFTS, 0.8, 3.5, 5.2, 1.0, 5.6, 1.6, 1.4, "cyan")
AddTuft(NECK_TUFTS, -1.6, 3.2, 5.6, -2.2, 5.2, 2.0, 1.35, "deep")
AddTuft(NECK_TUFTS, -3.2, 0, 6.2, -4.6, 0, 2.6, 1.4, "deep")
local NECK_COL = SDF.Cone(0.3, 0, -0.8, 0.9, 0, 9.6, 4.3, 3.5)

local function NeckBase(x, y, z)
    local d = SDF.ConeD(NECK_COL, x, y, z)
    return SDF.Smin(d, SDF.Ell(x, y, z, 2.4, 0, 3.6, 2.2, 3.0, 3.8), 1.5)
end

local function NeckMarkings(x, y, z, nx, ny, nz)
    if x > 0.9 and abs(y) < 2.9 + 0.3 * sin(z * 3.1) then return WhiteFur(nx, ny, nz) end
    return CyanFur(nx, ny, nz)
end

function BODY.Neck()
    local P = NewPart()
    SDF.Mesh(P.fur, SDFPart(NeckBase, NECK_TUFTS, true, 0.7), PartColor(NeckBase, NECK_TUFTS, true, NeckMarkings),
        0.6, 0, 4.4, 48, 40, 11, "z", 0.05, 0.9, 7, 3)
    return CompilePart(P)
end

-- ----------------------------------------------------------------------------
-- ARMS: turquoise upper arm with fluffy elbow tufts; forearm turns white below
-- the elbow (jagged fur line) with a soft wrist fluff
-- ----------------------------------------------------------------------------
local UARM_TUFTS = {}
AddTuft(UARM_TUFTS, -1.4, 0, -8.4, -3.1, 0, -11.3, 1.25, "cyan")
AddTuft(UARM_TUFTS, -1.2, 1.1, -7.6, -2.6, 1.8, -10.2, 1.0, "cyan")
local UARM_BONE = SDF.Cone(0, 0, -0.5, 0, 0, -11.0, 2.65, 1.95)

local function UArmBase(x, y, z)
    local d = SDF.ConeD(UARM_BONE, x, y, z)
    d = SDF.Smin(d, SDF.Ell(x, y, z, 0.2, 0, -2.6, 2.7, 2.8, 3.0), 2.5)          -- deltoid
    d = SDF.Smin(d, SDF.Ell(x, y, z, 0.8, 0, -6.0, 2.2, 2.2, 3.2), 2.5)          -- biceps
    return SDF.Smin(d, SDF.Ell(x, y, z, -0.6, 0, -5.6, 2.2, 2.3, 3.4), 2.5)      -- triceps
end

function BODY.UpperArm()
    local P = NewPart()
    SDF.Mesh(P.fur, SDFPart(UArmBase, UARM_TUFTS, true, 0.6),
        PartColor(UArmBase, UARM_TUFTS, true, function(x, y, z, nx, ny, nz) return CyanFur(nx, ny, nz) end),
        0, 0, -5.9, 40, 44, 10.5, "z", 0.05, 0.8, 5, 3)
    return CompilePart(P)
end

local FARM_TUFTS = {}
AddTuft(FARM_TUFTS, 0.2, 1.4, -8.5, 0.2, 2.2, -10.4, 0.8, "white")
AddTuft(FARM_TUFTS, -1.2, 0, -8.7, -1.9, 0, -10.5, 0.8, "white")

local FARM_BONE = SDF.Cone(0, 0, -0.5, 0, 0, -9.8, 2.0, 1.6)

local function FArmBase(x, y, z)
    local d = SDF.ConeD(FARM_BONE, x, y, z)
    return SDF.Smin(d, SDF.Ell(x, y, z, 0.35, 0, -3.0, 2.1, 2.1, 3.0), 2.5)      -- forearm muscle
end

local function FArmMarkings(x, y, z, nx, ny, nz)
    local zb = -1.3 + 0.50 * sin(atan2(y, x) * 5)
    return Mix(WhiteFur(nx, ny, nz), CyanFur(nx, ny, nz), Smooth(zb - 0.3, zb + 0.3, z))
end

function BODY.ForeArm()
    local P = NewPart()
    SDF.Mesh(P.fur, SDFPart(FArmBase, FARM_TUFTS, true, 0.5), PartColor(FArmBase, FARM_TUFTS, true, FArmMarkings),
        0, 0, -5.2, 36, 44, 9.5, "z", 0.05, 0.7, 4, 3)
    return CompilePart(P)
end

-- ----------------------------------------------------------------------------
-- HANDS: white paw-hands — palm, three fingers & a thumb, navy trilobed palm pad,
-- fingertip pads & curved navy claws. Fingers along +X, palm faces -Z.
--   ts = which side (+Y / -Y) the thumb is on (mirrored for the two hands)
-- ----------------------------------------------------------------------------
local function PalmBase(x, y, z)
    local d = SDF.Ell(x, y, z, 2.0, 0, 0, 2.35, 2.25, 1.15)
    d = SDF.Smin(d, SDF.Ell(x, y, z, 0.2, 0, 0.1, 1.55, 1.75, 1.25), 1.0)
    return SDF.Smin(d, SDF.Ell(x, y, z, 3.6, 0, 0.05, 0.9, 2.15, 0.95), 0.8)
end

function BODY.Hand(ts)
    local P = NewPart()
    SDF.Mesh(P.fur, PalmBase, function(x, y, z, nx, ny, nz)
        return (nz < -0.45) and Mix(PAL.white, PAL.whiteSh, 0.30) or WhiteFur(nx, ny, nz)
    end, 1.8, 0, 0, 36, 26, 6, "x", 0.04, 0.6, 3, 2)

    local digits = {
        { b = { 3.55, ts * 1.45, -0.05 }, len = 1.00, r = 0.64 },
        { b = { 3.70, 0.00, 0.00 },       len = 1.10, r = 0.68 },
        { b = { 3.55, -ts * 1.45, -0.05 }, len = 0.88, r = 0.62 },
        { b = { 1.50, ts * 1.85, -0.35 }, len = 0.86, r = 0.70, thumb = true },
    }
    for _, d in ipairs(digits) do
        local b = d.b
        local m, t
        if d.thumb then
            m = { b[1] + 1.15, b[2] + ts * 0.75, b[3] - 0.50 }
            t = { b[1] + 2.25, b[2] + ts * 1.05, b[3] - 1.00 }
        else
            m = { b[1] + 1.7 * d.len, b[2] * 1.06, b[3] - 0.35 }
            t = { b[1] + 3.0 * d.len, b[2] * 1.10, b[3] - 0.95 }
        end
        Lock(P.fur, { b, m, t }, d.r, d.r * 0.92, { 0, 0, 1 }, PAL.white, PAL.white, PAL.white, 0.05, 4, 10, 6)
        local dx, dy, dz = Norm3(t[1] - m[1], t[2] - m[2], t[3] - m[3])
        -- fingertip pad (palm side)
        Ellipsoid(P.plain, t[1] - dx * 0.35, t[2] - dy * 0.35, t[3] - 0.42, 0.58, 0.46, 0.28, 10, 8, PAL.pad, 0.45)
        -- curved navy claw growing from the top of the fingertip
        Lock(P.plain, {
            { t[1] + dx * 0.15, t[2] + dy * 0.15, t[3] + 0.30 },
            { t[1] + dx * 0.75, t[2] + dy * 0.75, t[3] + 0.06 },
            { t[1] + dx * 1.20, t[2] + dy * 1.20, t[3] - 0.45 },
        }, 0.27, 0.22, { 0, 0, 1 }, PAL.claw, PAL.claw, PAL.clawHi, 0.6, 3, 8, 1.3)
    end
    -- trilobed palm pad
    Ellipsoid(P.plain, 2.55, ts * 0.85, -1.00, 0.92, 0.85, 0.32, 12, 8, PAL.pad, 0.45)
    Ellipsoid(P.plain, 2.55, -ts * 0.85, -1.00, 0.92, 0.85, 0.32, 12, 8, PAL.pad, 0.45)
    Ellipsoid(P.plain, 1.50, 0, -1.02, 0.95, 1.05, 0.32, 12, 8, PAL.pad, 0.45)
    return CompilePart(P)
end

-- ----------------------------------------------------------------------------
-- LEGS: thick turquoise thighs with white inner-thigh fur & long white fluff,
-- calves, metatarsus, and big white four-toed feet with navy soles & claws
-- ----------------------------------------------------------------------------
function BODY.Thigh(s)
    local tufts = {}
    AddTuft(tufts, -3.0, 0, -5.2, -4.2, 0, -8.8, 1.4, "deep")
    AddTuft(tufts, -2.6, s * 1.8, -7.8, -3.5, s * 2.4, -10.8, 1.2, "cyan")
    AddTuft(tufts, 0.0, s * 3.3, -2.8, -0.3, s * 4.3, -6.4, 1.3, "cyan")
    AddTuft(tufts, 0.6, -s * 3.0, -3.2, 0.4, -s * 3.6, -11.0, 1.6, "white")
    AddTuft(tufts, -0.8, -s * 3.0, -4.0, -1.0, -s * 3.5, -10.2, 1.4, "white")
    local bone = SDF.Cone(0, 0, -0.6, 0.5, 0, -12.2, 3.4, 2.45)
    local function base(x, y, z)
        local d = SDF.ConeD(bone, x, y, z)
        d = SDF.Smin(d, SDF.Ell(x, y, z, 1.0, 0, -4.8, 3.6, 3.5, 5.0), 3.0)      -- quadriceps
        d = SDF.Smin(d, SDF.Ell(x, y, z, -1.0, 0, -5.4, 3.4, 3.4, 5.0), 3.0)     -- hamstring
        return SDF.Smin(d, SDF.Ell(x, y, z, 0, s * 0.5, -4.4, 3.0, 3.1, 4.6), 3.0) -- outer thigh
    end
    local function markings(x, y, z, nx, ny, nz)
        if -y * s > 1.5 + 0.35 * sin(z * 2.5) and x < 2.2 + 0.4 * sin(z * 1.7) and z > -9.0 + 0.6 * sin(x * 2.0) then
            return WhiteFur(nx, ny, nz)
        end
        return CyanFur(nx, ny, nz)
    end
    local P = NewPart()
    SDF.Mesh(P.fur, SDFPart(base, tufts, false, 0.7), PartColor(base, tufts, false, markings),
        0.2, 0, -6.2, 48, 48, 12, "z", 0.05, 0.9, 6, 4)
    return CompilePart(P)
end

local SHIN_TUFTS = {}
AddTuft(SHIN_TUFTS, -2.5, 0, -2.6, -3.5, 0, -5.4, 1.1, "deep")
local SHIN_BONE = SDF.Cone(0.3, 0, -0.4, 0, 0, -9.2, 2.45, 2.05)

local function ShinBase(x, y, z)
    local d = SDF.ConeD(SHIN_BONE, x, y, z)
    return SDF.Smin(d, SDF.Ell(x, y, z, -1.0, 0, -3.2, 2.4, 2.3, 3.4), 2.5)      -- calf
end

function BODY.Shin()
    local P = NewPart()
    SDF.Mesh(P.fur, SDFPart(ShinBase, SHIN_TUFTS, true, 0.6),
        PartColor(ShinBase, SHIN_TUFTS, true, function(x, y, z, nx, ny, nz) return CyanFur(nx, ny, nz) end),
        0, 0, -4.8, 36, 40, 9, "z", 0.05, 0.8, 4, 3)
    return CompilePart(P)
end

local HOCK_TUFTS = {}
AddTuft(HOCK_TUFTS, -1.6, 0, -0.4, -2.4, 0, -2.4, 0.9, "deep")
local HOCK_BONE = SDF.Cone(0, 0, -0.3, 0.3, 0, -7.0, 2.05, 1.95)

local function HockBase(x, y, z)
    return SDF.ConeD(HOCK_BONE, x, y, z)
end

function BODY.Hock()
    local P = NewPart()
    SDF.Mesh(P.fur, SDFPart(HockBase, HOCK_TUFTS, true, 0.5),
        PartColor(HockBase, HOCK_TUFTS, true, function(x, y, z, nx, ny, nz) return CyanFur(nx, ny, nz) end),
        0.2, 0, -3.7, 32, 32, 7, "z", 0.05, 0.7, 3, 2)
    return CompilePart(P)
end

-- Foot: origin at the ankle, toes along +X, flat sole at z = -3.3
local FOOT_TOES = { { 4.9, 1.2, -2.0, 2.0, 1.2, 1.35 }, { 4.2, 3.05, -2.25, 1.75, 1.0, 1.1 } }

local function FootBase(x, y, z)
    local ay = abs(y)
    local d = SDF.Ell(x, y, z, 1.5, 0, -1.6, 3.5, 3.0, 1.8)                      -- foot body
    d = SDF.Smin(d, SDF.Ell(x, y, z, -1.3, 0, -1.9, 1.9, 2.2, 1.45), 1.2)        -- heel
    d = SDF.Smin(d, SDF.Ell(x, y, z, 0, 0, -0.2, 1.8, 1.95, 1.6), 1.2)           -- ankle
    for i = 1, #FOOT_TOES do
        local t = FOOT_TOES[i]
        d = SDF.Smin(d, SDF.Ell(x, ay, z, t[1], t[2], t[3], t[4], t[5], t[6]), 0.35)
    end
    return SDF.Smax(d, -3.3 - z, 0.3)                                            -- flat sole
end

local function FootColor(x, y, z, nx, ny, nz)
    if nz < -0.72 then return PAL.pad, 0.25 end
    local jag = 0.45 * sin(y * 3.1) + 0.25 * sin(y * 7.3 + 1.1)
    local cyan = Smooth(1.0 + jag, 0.6 + jag, x) * Smooth(-2.5 + jag * 0.5, -2.0 + jag * 0.5, z)
    return Mix(WhiteFur(nx, ny, nz), CyanFur(nx, ny, nz), cyan)
end

function BODY.Foot()
    local P = NewPart()
    SDF.Mesh(P.fur, FootBase, FootColor, 1.8, 0, -1.7, 48, 36, 9, "x", 0.05, 0.6, 5, 3)
    for i = 1, #FOOT_TOES do
        local t = FOOT_TOES[i]
        local tipX = t[1] + t[4] * 0.92
        for _, s in ipairs({ 1, -1 }) do
            local y = s * t[2]
            Lock(P.plain, {
                { tipX - 0.35, y, t[3] + 0.20 },
                { tipX + 0.40, y, t[3] - 0.45 },
                { tipX + 0.62, y, -3.22 },
            }, 0.36, 0.30, { 0, 0, 1 }, PAL.claw, PAL.claw, PAL.clawHi, 0.6, 3, 8, 1.3)
        end
    end
    return CompilePart(P)
end

-- ----------------------------------------------------------------------------
-- TAIL: five plush segments forming one big brush — cyan base, white tip and a
-- white underside fringe, layered fur tufts flowing toward the tip
-- ----------------------------------------------------------------------------
local TAIL_R   = { { 0, 2.4 }, { 3, 3.3 }, { 7, 4.4 }, { 11, 5.0 }, { 15, 5.2 }, { 19, 4.7 }, { 23, 3.4 }, { 26, 1.6 }, { 27.4, 0.2 } }
local TAIL_LEN = 27.4

function BODY.TailSeg(k)
    local step = M.SKEL.TAIL_STEP
    local s0 = (k - 1) * step
    local s1 = min(TAIL_LEN, k * step + ((k < 5) and 1.6 or 0))
    local sa = max(0, s0 - 0.8)

    local cones = {}
    local n = max(2, floor((s1 - sa) / 1.6 + 0.5))
    for i = 0, n - 1 do
        local a = sa + (s1 - sa) * (i / n)
        local b = sa + (s1 - sa) * ((i + 1) / n)
        cones[#cones + 1] = SDF.Cone(-(a - s0), 0, 0, -(b - s0), 0, 0, max(0.15, Curve(TAIL_R, a) * 0.80), max(0.12, Curve(TAIL_R, b) * 0.80))
    end

    local tufts = {}
    for row = 0, 2 do
        local sb = s0 + 0.5 + row * 1.8
        if sb < TAIL_LEN - 1.0 then
            local rb = Curve(TAIL_R, sb)
            local st = min(TAIL_LEN, sb + 4.2)
            local rt = Curve(TAIL_R, st)
            for j = 0, 7 do
                local a = (j / 8) * pi * 2 + k * 0.45 + row * 0.39
                local a2 = a + 0.20
                local out = 1.06 + 0.10 * Hash(k * 31 + row * 7 + j, 3)
                AddTuft(tufts, -(sb - s0), cos(a) * rb * 0.55, sin(a) * rb * 0.55,
                    -(st - s0), cos(a2) * rt * out, sin(a2) * rt * out, 0.27 * rb + 0.40, "tail")
            end
        end
    end

    local function base(x, y, z)
        local d = SDF.ConeD(cones[1], x, y, z)
        for i = 2, #cones do
            d = SDF.Smin(d, SDF.ConeD(cones[i], x, y, z), 1.2)
        end
        return d
    end

    local function color(x, y, z, nx, ny, nz)
        local s = s0 - x
        local r = max(0.3, Curve(TAIL_R, s))
        local a = atan2(z, y)
        local whiteTip = s > 15.8 + 1.4 * sin(a * 3 + s * 0.7)
        local whiteUnder = (z < -0.42 * r) and (s > 9.0 + 1.0 * sin(s * 2.1 + a))
        if whiteTip or whiteUnder then
            return WhiteFur(nx, ny, nz)
        end
        local c = Mix(PAL.furDeep, PAL.furCyan, Clamp01(0.45 + 0.30 * (z / r + 1) + nx * 0.1))
        if s > 13 then c = Mix(c, PAL.furSky, Clamp01((s - 13) / 4) * 0.25) end
        return c
    end

    local P = NewPart()
    SDF.Mesh(P.fur, SDFPart(base, tufts, false, 0.5), color, -step * 0.5, 0, 0, 52, 44, 14, "x", 0.05, 0.8, 8, 3)
    return CompilePart(P)
end

-- ----------------------------------------------------------------------------
-- EXTRAS: belly bulge, MCPD K-9 vest & drop-leg holster (fitted to the new torso)
-- ----------------------------------------------------------------------------
function BODY.Belly()
    local P = NewPart()
    Ellipsoid(P.fur, 0, 0, 0, 5.6, 5.8, 5.8, 20, 16, function(_, _, z)
        return (z < -1.5) and PAL.whiteSh or PAL.white
    end, 0.04, 8, 4)
    return CompilePart(P)
end

function BODY.Vest()
    local P = NewPart()
    local rings = {}
    for i, p in ipairs({ { -6.0, 5.3, 6.5 }, { -1.0, 5.0, 6.3 }, { 4.0, 6.5, 7.9 }, { 9.8, 7.0, 8.2 }, { 13.3, 5.7, 7.3 } }) do
        rings[i] = { c = { 0.4, 0, p[1] }, u = { 1, 0, 0 }, v = { 0, 1, 0 }, ru = p[2], rv = p[3], col = (i == 5) and PAL.vestStrap or PAL.vest }
    end
    Loft(P.plain, rings, 24, true, true, 0.14, 255)
    for _, s in ipairs({ 1, -1 }) do
        Lock(P.plain, { { 3.6, s * 5.2, 12.0 }, { 0.4, s * 5.6, 17.4 }, { -3.6, s * 5.2, 12.0 } }, 1.45, 0.65, { 0, 1, 0 }, PAL.vestStrap, PAL.vestStrap, PAL.vestStrap, 0.12, 4, 8, 50)
    end
    Ellipsoid(P.plain, 7.25, 3.4, 6.8, 0.48, 1.32, 1.62, 12, 10, PAL.gold, 0.62)
    return CompilePart(P)
end

function BODY.Holster()
    local P = NewPart()
    Loft(P.plain, {
        { c = { 0, 0, 1.2 }, u = { 1, 0, 0 }, v = { 0, 1, 0 }, ru = 4.6, rv = 4.6, col = PAL.vestStrap },
        { c = { 0, 0, -1.2 }, u = { 1, 0, 0 }, v = { 0, 1, 0 }, ru = 4.5, rv = 4.5, col = PAL.vestStrap },
    }, 16, true, true, 0.12, 255)
    Ellipsoid(P.plain, 0.4, -4.9, -0.5, 2.1, 1.35, 3.6, 12, 10, PAL.holster, 0.18)
    Lock(P.plain, { { 0.4, -5.0, 2.2 }, { -1.4, -5.1, 4.4 }, { -2.6, -5.1, 5.2 } }, 1.0, 0.65, { 0, 1, 0 }, PAL.gunMetal, PAL.holster, PAL.gunMetal, 0.25, 3, 8, 50)
    return CompilePart(P)
end

-- ============================================================================
-- BUILD EVERYTHING (once per client; safe to run inside a coroutine)
-- ============================================================================
M.HAND_THUMB_L = -1
M.HAND_THUMB_R = 1

function M.Build()
    local frame, lens = BuildGlasses()
    local meshes = {
        Head       = BuildHead(false),
        Hair       = BuildHair(),
        EyesOpen   = BuildEyesOpen(),
        EyesClosed = BuildEyesClosed(),
        Tongue     = BuildTongue(),
        EarL       = BuildEar(1),
        EarR       = BuildEar(-1),
        GlassFrame = frame,
        GlassLens  = lens,
        Torso      = BODY.Torso(),
        Neck       = BODY.Neck(),
        UpperArm   = BODY.UpperArm(),
        ForeArm    = BODY.ForeArm(),
        HandL      = BODY.Hand(M.HAND_THUMB_L),
        HandR      = BODY.Hand(M.HAND_THUMB_R),
        ThighL     = BODY.Thigh(1),
        ThighR     = BODY.Thigh(-1),
        Shin       = BODY.Shin(),
        Hock       = BODY.Hock(),
        Foot       = BODY.Foot(),
        BellyBulge = BODY.Belly(),
        Vest       = BODY.Vest(),
        Holster    = BODY.Holster(),
    }
    for k = 1, 5 do
        meshes["Tail" .. k] = BODY.TailSeg(k)
    end
    return meshes
end
