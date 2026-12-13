--[[===========================================================================
    TbMg gear for people, in the same style as Angel's MCPD vest: smooth shells
    with the shading baked in, shoulder straps and white lettering.
      officer  black MCPD vest, yellow badge, random name tag or unit number
      parking  blue and yellow MCPD parking vest
      swat     MCPD plate carrier, ammo pouches, shoulder and belt gear
      dot      orange DOT vest
      builder  orange safety vest and hard hat
      ems      lime EMS vest and red trauma backpack
      fire     fire helmet and breathing set (the coat and trousers are painted on the body)
    Every shape comes from cl_tbmg_vest_fit.lua, measured off the real models.
===========================================================================--]]

TBMG_VEST = TBMG_VEST or {}
local V = TBMG_VEST

local sqrt, abs, max, min, floor = math.sqrt, math.abs, math.max, math.min, math.floor
local sin, cos, pi = math.sin, math.cos, math.pi

surface.CreateFont("TBMG_Vest_Font", { font = "Roboto", size = 34, weight = 900, antialias = true })

local Mat = CreateMaterial("tbmg_vest_v1", "UnlitGeneric", {
    ["$basetexture"] = "color/white",
    ["$vertexcolor"] = "1",
    ["$nocull"]      = "1",
})

local WHITE_INK, BADGE = Color(242, 248, 255), { 248, 204, 62 }
local TAG_BACK, TAG_INK = Color(206, 212, 220), Color(14, 16, 22)

V.STYLES = {
    officer = {
        body = { 20, 21, 25 }, trim = { 40, 42, 50 }, stripe = { 20, 21, 25 }, strap = { 32, 34, 41 }, plain = true,
        front = "MCPD", back = "MCPD", ink = WHITE_INK, frontScale = 0.095, backScale = 0.12,
        badge = BADGE, nameTag = true,
    },
    parking = {
        body = { 24, 46, 104 }, trim = { 40, 66, 132 }, stripe = { 232, 236, 60 }, strap = { 40, 66, 132 },
        front = "MCPD", back = "PARKING", ink = WHITE_INK, frontScale = 0.085, backScale = 0.085,
        badge = BADGE, nameTag = true,
    },
    swat = {
        body = { 34, 40, 52 }, trim = { 22, 26, 36 }, stripe = { 56, 66, 86 }, strap = { 30, 36, 48 }, thick = 0.45,
        front = "SWAT", back = "SWAT", ink = WHITE_INK, frontScale = 0.085, backScale = 0.13,
        pouches = true, shoulders = true, hips = true, blue = { 46, 144, 245 },
    },
    dot = {
        body = { 236, 104, 14 }, trim = { 160, 66, 10 }, stripe = { 222, 240, 96 }, strap = { 222, 240, 96 },
        front = "DOT", back = "DOT", ink = Color(30, 26, 22), frontScale = 0.095, backScale = 0.15,
    },
    builder = {
        body = { 244, 112, 16 }, trim = { 168, 70, 10 }, stripe = { 250, 236, 70 }, strap = { 250, 236, 70 },
        hat = { 250, 200, 20 },
    },
    ems = {
        body = { 204, 232, 44 }, trim = { 70, 84, 40 }, stripe = { 218, 224, 232 }, strap = { 218, 224, 232 },
        front = "EMS", ink = Color(20, 30, 78), frontScale = 0.11,
        backpack = { 196, 30, 36 },
    },
    fire = {
        coat = true, helmet = { 240, 190, 22 }, shield = { 176, 26, 30 }, strap = { 26, 26, 30 }, tank = { 186, 192, 202 },
        ink = WHITE_INK,
    },
}

-- heights (vest space): bottom hem, two reflective stripes, chest, collar
local BANDS = {
    { -8.0, -7.2, "trim" }, { -7.2, -6.0, "body" }, { -6.0, -4.4, "stripe" }, { -4.4, -2.4, "body" },
    { -2.4, -0.8, "stripe" }, { -0.8, 2, "body" }, { 2, 4, "body" }, { 4, 6, "body" }, { 6, 7.8, "body" },
    { 7.8, 9, "trim" },
}

-- ============================================================================
-- MESH PIECES (vest space: x out of the front, y the wearer's left, z up)
-- ============================================================================

-- same key + fill + rim light as Angel's model
local function Norm(x, y, z) local l = sqrt(x * x + y * y + z * z) if l < 1e-6 then return 1, 0, 0 end return x / l, y / l, z / l end
local LKX, LKY, LKZ = Norm(0.55, 0.25, 0.78)
local LFX, LFY, LFZ = Norm(-0.62, -0.40, 0.35)

local function Vert(p, n, col)
    local d1  = (n[1] * LKX + n[2] * LKY + n[3] * LKZ) * 0.5 + 0.5
    local d2  = max(0, n[1] * LFX + n[2] * LFY + n[3] * LFZ) * 0.20
    local rim = (1 - min(1, abs(n[1]))) ^ 2.2 * 0.12
    local mul = 0.62 + d1 ^ 1.2 * 0.45 + d2 + rim
    return { p[1], p[2], p[3], n[1], n[2], n[3],
             floor(min(255, col[1] * mul + rim * 10)), floor(min(255, col[2] * mul + rim * 16)), floor(min(255, col[3] * mul + rim * 20)) }
end

local function Tri(out, a, b, c) out[#out + 1], out[#out + 2], out[#out + 3] = a, b, c end
local function Quad(out, a, b, c, d) Tri(out, a, b, c) Tri(out, a, c, d) end

-- outline of the chest at height z: centre and the distances from it, going round
local function RingAt(fit, z, grow)
    local rings = fit.rings
    local a, b = rings[1], rings[#rings]
    for i = 1, #rings - 1 do
        if z >= rings[i].z and z <= rings[i + 1].z then a, b = rings[i], rings[i + 1] break end
    end
    local t = (b.z > a.z) and math.Clamp((z - a.z) / (b.z - a.z), 0, 1) or 0
    local cx = a.cx + (b.cx - a.cx) * t
    local pts, n = {}, #a.r
    for i = 1, n do
        local ang = (i - 1) / n * pi * 2
        local r = a.r[i] + (b.r[i] - a.r[i]) * t + grow
        pts[i] = { cx + cos(ang) * r, sin(ang) * r, z }
    end
    return pts, cx
end

-- where the front (sign 1) or back (sign -1) of the chest is at side offset y
local function SurfaceX(fit, z, y, sign, grow)
    local pts, cx = RingAt(fit, z, grow)
    local x = cx
    for i = 1, #pts do
        local a, b = pts[i], pts[i % #pts + 1]
        if (a[1] - cx) * sign > 0 and (a[2] - y) * (b[2] - y) <= 0 and a[2] ~= b[2] then
            local hit = a[1] + (b[1] - a[1]) * (y - a[2]) / (b[2] - a[2])
            if (hit - x) * sign > 0 then x = hit end
        end
    end
    return x
end

-- the outline joined between two heights (also used for the shoulder pads)
local function Band(out, lo, hi, c0x, c0y, c1x, c1y, col)
    local n = #lo
    local function Side(ring, i, cx, cy)
        local prev, nxt = ring[(i - 2) % n + 1], ring[i % n + 1]
        local nx, ny = Norm(nxt[2] - prev[2], -(nxt[1] - prev[1]), 0)
        if nx * (ring[i][1] - cx) + ny * (ring[i][2] - cy) < 0 then nx, ny = -nx, -ny end
        return Vert(ring[i], { nx, ny, 0 }, col)
    end
    for i = 1, n do
        local j = i % n + 1
        Quad(out, Side(lo, i, c0x, c0y), Side(lo, j, c0x, c0y), Side(hi, j, c1x, c1y), Side(hi, i, c1x, c1y))
    end
end

-- a rounded box: e = 1 is an egg, smaller is boxier
local function Blob(out, c, r, col, e)
    local function P(a, p) local v = abs(a) ^ p if a < 0 then return -v end return v end
    local rows, cols = 10, 16
    local grid = {}
    for i = 0, rows do
        local v = -pi / 2 + pi * i / rows
        grid[i] = {}
        for j = 0, cols do
            local u = -pi + 2 * pi * j / cols
            local cv, sv, cu, su = cos(v), sin(v), cos(u), sin(u)
            local pos = { c[1] + r[1] * P(cv, e) * P(cu, e), c[2] + r[2] * P(cv, e) * P(su, e), c[3] + r[3] * P(sv, e) }
            local nx, ny, nz = Norm(P(cv, 2 - e) * P(cu, 2 - e) / r[1], P(cv, 2 - e) * P(su, 2 - e) / r[2], P(sv, 2 - e) / r[3])
            grid[i][j] = Vert(pos, { nx, ny, nz }, col)
        end
    end
    for i = 0, rows - 1 do
        for j = 0, cols - 1 do Quad(out, grid[i][j], grid[i][j + 1], grid[i + 1][j + 1], grid[i + 1][j]) end
    end
end

-- a flat tape lying on the front (sign 1) or back of the chest
local function Tape(out, fit, z0, z1, halfWidth, sign, grow, col)
    local last
    for k = 0, 8 do
        local y = -halfWidth + halfWidth * 2 * k / 8
        local a = Vert({ SurfaceX(fit, z0, y, sign, grow) + 0.3 * sign, y, z0 }, { sign, 0, 0 }, col)
        local b = Vert({ SurfaceX(fit, z1, y, sign, grow) + 0.3 * sign, y, z1 }, { sign, 0, 0 }, col)
        if last then Quad(out, last[1], a, b, last[2]) end
        last = { a, b }
    end
end

-- path points are { x, height under the inner edge, middle, outer edge }
local function Strap(out, fit, side, col)
    local path, y, w, t = fit.strap, fit.strapY * side, fit.strapWidth, 0.3
    for i = 1, #path - 1 do
        local a, b = path[i], path[i + 1]
        local dx, dz = b[1] - a[1], b[3] - a[3]
        local nx, _, nz = Norm(dz, 0, -dx)                      -- away from the shoulder
        if nz < 0 and abs(nz) > abs(nx) then nx, nz = -nx, -nz end
        local n = { nx, 0, nz }
        local function P(q, k, lift) return { q[1] + nx * lift, y + (k - 3) * w * side, q[k] + nz * lift } end
        for k = 2, 3 do
            Quad(out, Vert(P(a, k, t), n, col), Vert(P(a, k + 1, t), n, col), Vert(P(b, k + 1, t), n, col), Vert(P(b, k, t), n, col))
        end
        for _, k in ipairs({ 2, 4 }) do
            local en = { 0, (k - 3) * side, 0 }
            Quad(out, Vert(P(a, k, -0.3), en, col), Vert(P(a, k, t), en, col), Vert(P(b, k, t), en, col), Vert(P(b, k, -0.3), en, col))
        end
    end
end

local function Badge(out, fit, grow, col)
    local y = fit.strapY * 0.8
    local x = SurfaceX(fit, 5.9, y, 1, grow)
    local shape = { { 0, 1.7 }, { 1.25, 1.1 }, { 1.0, -0.7 }, { 0, -1.6 }, { -1.0, -0.7 }, { -1.25, 1.1 } }
    local tip = Vert({ x + 0.75, y, 5.9 }, { 1, 0, 0 }, col)
    for i = 1, #shape do
        local a, b = shape[i], shape[i % #shape + 1]
        local va = Vert({ x + 0.25, y + a[1], 5.9 + a[2] }, { Norm(0.6, a[1] * 0.4, a[2] * 0.4) }, col)
        local vb = Vert({ x + 0.25, y + b[1], 5.9 + b[2] }, { Norm(0.6, b[1] * 0.4, b[2] * 0.4) }, col)
        Tri(out, tip, va, vb)
    end
end

-- a hard hat: dome, brim (longer over the eyes) and a ridge over the top
local function HardHat(out, head, col)
    local cx, rx, ry, base, rise = head.cx, head.rx, head.ry, head.base, head.top - head.base + 0.9
    local cols = 24
    local function Dome(i, j)
        local v, u = (pi / 2) * i / 8, 2 * pi * j / cols
        local x, y, z = cos(v) * cos(u), cos(v) * sin(u), sin(v)
        return Vert({ cx + x * rx, y * ry, base + z * rise }, { Norm(x / rx, y / ry, z / rise) }, col)
    end
    local rim = { col[1] * 0.86, col[2] * 0.86, col[3] * 0.86 }
    local function Brim(j, out_)
        local u = 2 * pi * j / cols
        local reach = out_ and (0.75 + max(0, cos(u)) ^ 3 * 1.6) or -0.1
        return Vert({ cx + cos(u) * (rx + reach), sin(u) * (ry + reach), base - (out_ and 0.25 or 0) }, { 0, 0, 1 }, rim)
    end
    for j = 0, cols - 1 do
        for i = 0, 7 do Quad(out, Dome(i, j), Dome(i, j + 1), Dome(i + 1, j + 1), Dome(i + 1, j)) end
        Quad(out, Brim(j, false), Brim(j, true), Brim(j + 1, true), Brim(j + 1, false))
    end
    local ridge = { min(255, col[1] * 1.08), min(255, col[2] * 1.08), col[3] }
    local function Ridge(k, y)
        local t = pi * (0.08 + 0.84 * k / 14)
        local x, z = cos(t), sin(t)
        return Vert({ cx + x * (rx + 0.35), y, base + z * (rise + 0.4) }, { Norm(x / rx, 0, z / rise) }, ridge)
    end
    for k = 0, 13 do Quad(out, Ridge(k, -0.6), Ridge(k, 0.6), Ridge(k + 1, 0.6), Ridge(k + 1, -0.6)) end
end

-- a round tank standing upright, with domed ends
local function Tank(out, cx, z0, z1, r, col)
    local cols, levels = 18, {}
    for i = 0, 4 do levels[#levels + 1] = { z0 - cos(i / 4 * pi / 2) * r * 0.6, sin(i / 4 * pi / 2), -cos(i / 4 * pi / 2) } end
    for i = 0, 4 do levels[#levels + 1] = { z1 + sin(i / 4 * pi / 2) * r * 0.6, cos(i / 4 * pi / 2), sin(i / 4 * pi / 2) } end
    local function P(l, j)
        local u = j / cols * pi * 2
        return Vert({ cx + cos(u) * r * l[2], sin(u) * r * l[2], l[1] }, { Norm(cos(u) * l[2], sin(u) * l[2], l[3]) }, col)
    end
    for i = 1, #levels - 1 do
        for j = 0, cols - 1 do Quad(out, P(levels[i], j), P(levels[i], j + 1), P(levels[i + 1], j + 1), P(levels[i + 1], j)) end
    end
end

-- an American fire helmet: ribbed dome, wide brim sloping into a long tail, leather front shield
local function FireHelmet(out, head, col, shield)
    local cx, rx, ry = head.cx, head.rx + 0.15, head.ry + 0.2
    local base, rise = head.base - 0.3, head.top - head.base + 1.5
    local dark = { col[1] * 0.8, col[2] * 0.8, col[3] * 0.8 }
    local function At(v, u, lift, c)
        local x, y, z = cos(v) * cos(u), cos(v) * sin(u), sin(v)
        return Vert({ cx + x * (rx + lift), y * (ry + lift), base + z * (rise + lift) }, { Norm(x / rx, y / ry, z / rise) }, c)
    end
    local cols = 32
    for j = 0, cols - 1 do
        local a, b = 2 * pi * j / cols, 2 * pi * (j + 1) / cols
        for i = 0, 7 do
            local v0, v1 = (pi / 2) * i / 8, (pi / 2) * (i + 1) / 8
            Quad(out, At(v0, a, 0, col), At(v0, b, 0, col), At(v1, b, 0, col), At(v1, a, 0, col))
        end
        Quad(out, At(0.04, a, 0.14, dark), At(0.04, b, 0.14, dark), At(0.2, b, 0.14, dark), At(0.2, a, 0.14, dark))  -- hat band
    end
    -- the combs over the crown: a big one front to back, smaller ones between
    for k = 0, 7 do
        local u, half = k * pi / 4, (k % 4 == 0) and 0.13 or 0.07
        local lift = (k % 4 == 0) and 0.55 or 0.3
        for i = 1, 7 do
            local v0, v1 = (pi / 2) * i / 8, (pi / 2) * (i + 1) / 8
            local w0, w1 = half / max(cos(v0), 0.3), half / max(cos(v1), 0.3)
            Quad(out, At(v0, u - w0, lift, col), At(v0, u + w0, lift, col), At(v1, u + w1, lift, col), At(v1, u - w1, lift, col))
            for _, s in ipairs({ -1, 1 }) do
                Quad(out, At(v0, u + w0 * s, 0, dark), At(v0, u + w0 * s, lift, dark), At(v1, u + w1 * s, lift, dark), At(v1, u + w1 * s, 0, dark))
            end
        end
    end
    -- brim: short over the eyes, wide at the sides, long tail down the back of the neck
    local function Brim(u, out_, drop)
        local c = cos(u)
        local tail = max(0, -c) ^ 2
        local reach = out_ and (1.0 + max(0, c) * 0.3 + tail * 2.5) or -0.15
        local z = base - (out_ and (0.35 + tail * 1.9) or 0) - drop
        return Vert({ cx + c * (rx + reach), sin(u) * (ry + reach), z }, { Norm(c * 0.2, sin(u) * 0.2, 1) }, drop > 0 and dark or col)
    end
    for j = 0, cols - 1 do
        local a, b = 2 * pi * j / cols, 2 * pi * (j + 1) / cols
        Quad(out, Brim(a, false, 0), Brim(a, true, 0), Brim(b, true, 0), Brim(b, false, 0))
        Quad(out, Brim(a, false, 0.3), Brim(b, false, 0.3), Brim(b, true, 0.3), Brim(a, true, 0.3))
        Quad(out, Brim(a, true, 0), Brim(a, true, 0.3), Brim(b, true, 0.3), Brim(b, true, 0))
    end
    -- reflective marks round the back and sides
    local lime = { 214, 240, 60 }
    for _, u in ipairs({ 0.3, 0.5, 0.7, 1.3, 1.5, 1.7 }) do
        Quad(out, At(0.24, u * pi - 0.13, 0.12, lime), At(0.24, u * pi + 0.13, 0.12, lime),
                  At(0.5, u * pi + 0.1, 0.12, lime), At(0.5, u * pi - 0.1, 0.12, lime))
    end
    -- front shield, held by a brass eagle
    local x, z = cx + rx + 0.55, base + 1.9
    local shape = { { -1.6, 1.5 }, { 1.6, 1.5 }, { 1.95, 0 }, { 0, -1.9 }, { -1.95, 0 } }
    local mid = Vert({ x, 0, z }, { 1, 0, 0 }, shield)
    for i = 1, #shape do
        local a, b = shape[i], shape[i % #shape + 1]
        Tri(out, mid, Vert({ x - 0.15, a[1], z + a[2] }, { 1, 0, 0 }, shield), Vert({ x - 0.15, b[1], z + b[2] }, { 1, 0, 0 }, shield))
    end
    Blob(out, { x - 0.5, 0, z + 2.0 }, { 0.55, 0.55, 0.75 }, { 214, 170, 56 }, 0.8)
    return x + 0.12, z
end

local function ShoulderPad(out, arm, body, blue)
    local rings = {}
    for i, ring in ipairs(arm.rings) do
        local pts, n = {}, #ring.r
        for k = 1, n do
            local a = (k - 1) / n * pi * 2
            pts[k] = { ring.cx + cos(a) * ring.r[k], ring.cy + sin(a) * ring.r[k], ring.z }
        end
        rings[i] = { pts = pts, cx = ring.cx, cy = ring.cy }
    end
    for i = 1, #rings - 1 do
        local a, b = rings[i], rings[i + 1]
        Band(out, a.pts, b.pts, a.cx, a.cy, b.cx, b.cy, i == 1 and blue or body)
    end
end

local function Compile(verts)
    local m = Mesh()
    mesh.Begin(m, MATERIAL_TRIANGLES, floor(#verts / 3))
    for _, v in ipairs(verts) do
        mesh.Position(Vector(v[1], v[2], v[3]))
        mesh.Normal(Vector(v[4], v[5], v[6]))
        mesh.TexCoord(0, 0, 0)
        mesh.Color(v[7], v[8], v[9], 255)
        mesh.AdvanceVertex()
    end
    mesh.End()
    return m
end

-- ============================================================================
-- PUTTING A SET OF GEAR TOGETHER
-- ============================================================================

local cache = {}

function V.Build(style, shape)
    local id = style .. "/" .. shape
    if cache[id] then return cache[id] end
    local st, fit = V.STYLES[style], TBMG_VEST_FIT[shape]
    local grow = st.thick or 0
    local parts = {}

    local function Part(bone, frame, verts, texts)
        parts[#parts + 1] = { bone = "ValveBiped.Bip01_" .. bone, fwd = frame and Vector(frame.fwd[1], frame.fwd[2], frame.fwd[3]) or Vector(0, 1, 0),
                              up = frame and Vector(frame.up[1], frame.up[2], frame.up[3]) or Vector(1, 0, 0), mesh = Compile(verts), texts = texts or {} }
    end

    -- chest
    local verts = {}
    for _, band in ipairs(st.coat and {} or BANDS) do
        local key = (st.plain and band[3] == "stripe") and "body" or band[3]
        local extra = grow + (key == "body" and 0 or 0.12)
        local lo, c0 = RingAt(fit, band[1], extra)
        local hi, c1 = RingAt(fit, band[2], extra)
        Band(verts, lo, hi, c0, 0, c1, 0, st[key])
    end
    Strap(verts, fit, 1, st.strap)
    Strap(verts, fit, -1, st.strap)
    local tankText
    if st.coat then
        local back = SurfaceX(fit, 2, 0, -1, grow) + 0.9                                 -- snug on the upper back
        local black, r = st.strap, 2.55
        Blob(verts, { back - 0.2, 0, 0.6 }, { 1.1, 4.0, 7.0 }, black, 0.3)                        -- back frame, against the coat
        Tank(verts, back - 3.1, -3.6, 6.4, r, st.tank)
        Tank(verts, back - 3.1, -0.4, 0.4, r + 0.2, black)                                          -- tank band
        Tank(verts, back - 3.1, 4.4, 5.2, r + 0.2, black)
        Blob(verts, { back - 3.1, 0, -5.9 }, { 0.9, 0.9, 1.1 }, { 40, 40, 44 }, 0.6)              -- valve
        Blob(verts, { back - 3.1, -1.3, -6.2 }, { 1.0, 0.7, 1.0 }, { 204, 36, 30 }, 0.8)          -- hand wheel
        Tape(verts, fit, -6.6, -5.2, 5.0, 1, grow, black)                                          -- waist belt
        Tape(verts, fit, 2.2, 3.0, fit.strapY, 1, grow, black)                                     -- chest strap
        Blob(verts, { SurfaceX(fit, -5.9, 0, 1, grow) + 0.55, 0, -5.9 }, { 0.45, 1.4, 1.0 }, { 190, 196, 204 }, 0.3)
        Blob(verts, { SurfaceX(fit, 2.6, 0, 1, grow) + 0.5, 0, 2.6 }, { 0.35, 0.8, 0.65 }, { 190, 196, 204 }, 0.3)
        local y = fit.strapY * 0.75                                                                  -- radio on the left strap
        local x = SurfaceX(fit, 5.0, y, 1, grow) + 0.75
        Blob(verts, { x, y, 4.9 }, { 0.75, 0.95, 1.7 }, { 20, 22, 28 }, 0.35)
        Blob(verts, { x, y + 0.45, 7.9 }, { 0.18, 0.18, 1.4 }, { 16, 16, 20 }, 0.6)
        tankText = back - 3.1 - r - 0.25
    end
    if st.badge then Badge(verts, fit, grow, st.badge) end

    if st.blue then
        Tape(verts, fit, 0.6, 1.5, 3.6, 1, grow, st.blue)
        Tape(verts, fit, -0.5, 0.4, 4.4, -1, grow, st.blue)
    end
    if st.pouches then
        for _, y in ipairs({ -3.4, 0, 3.4 }) do
            local x = SurfaceX(fit, -3.2, y, 1, grow) + 0.55
            Blob(verts, { x, y, -3.3 }, { 0.85, 1.45, 2.1 }, { 26, 30, 42 }, 0.35)
            Blob(verts, { x + 0.15, y, -1.5 }, { 0.95, 1.55, 0.55 }, { 58, 68, 88 }, 0.4)
        end
        local y = -fit.strapY * 0.85                                -- radio and aerial
        local x = SurfaceX(fit, 5.4, y, 1, grow) + 0.6
        Blob(verts, { x, y, 5.2 }, { 0.8, 1.0, 1.7 }, { 18, 20, 26 }, 0.35)
        Blob(verts, { x, y - 0.5, 8.2 }, { 0.18, 0.18, 1.5 }, { 16, 16, 20 }, 0.6)
    end
    if st.backpack then
        local back = SurfaceX(fit, 2, 0, -1, grow) + 0.6              -- snug against the vest
        local red = st.backpack
        Blob(verts, { back - 1.9, 0, 2.2 }, { 2.4, 5.0, 6.2 }, red, 0.45)
        Blob(verts, { back - 3.9, 0, -0.9 }, { 1.0, 3.8, 2.4 }, { red[1] * 0.82, red[2] * 0.82, red[3] * 0.82 }, 0.4)
        Blob(verts, { back - 4.25, 0, 4.7 }, { 0.3, 3.1, 3.1 }, { 236, 240, 244 }, 0.25)
        Blob(verts, { back - 4.65, 0, 4.7 }, { 0.2, 2.4, 0.8 }, { 214, 24, 30 }, 0.2)
        Blob(verts, { back - 4.65, 0, 4.7 }, { 0.2, 0.8, 2.4 }, { 214, 24, 30 }, 0.2)
    end

    -- lettering sits just off the fullest part of the chest
    local texts = {}
    local function Flat(sign)
        local best
        for z = 2.0, 4.6, 0.5 do
            for _, y in ipairs({ -3, 0, 3 }) do
                local x = SurfaceX(fit, z, y, sign, grow)
                if not best or x * sign > best * sign then best = x end
            end
        end
        return best + 0.25 * sign
    end
    if tankText then texts[#texts + 1] = { text = "MCFD", pos = Vector(tankText, 0, 2.4), ang = Angle(0, -90, 90), scale = 0.052 } end
    if st.front then texts[#texts + 1] = { text = st.front, pos = Vector(Flat(1), 0, 2.8), ang = Angle(0, 90, 90), scale = st.frontScale } end
    if st.back then texts[#texts + 1] = { text = st.back, pos = Vector(Flat(-1), 0, 2.8), ang = Angle(0, -90, 90), scale = st.backScale } end
    if st.nameTag then
        local y = -fit.strapY * 0.8                                  -- the wearer's right
        local best
        for z = 4.6, 7.2, 0.4 do
            for dy = -2.4, 2.4, 1.2 do
                local x = SurfaceX(fit, z, y + dy, 1, grow)
                if not best or x > best then best = x end
            end
        end
        texts[#texts + 1] = { nameTag = true, pos = Vector(best + 0.3, y, 5.9), ang = Angle(0, 90, 90) }
    end
    Part("Spine2", nil, verts, texts)

    if st.hat and fit.head then
        local hat = {}
        HardHat(hat, fit.head, st.hat)
        Part("Head1", fit.head, hat)
    end
    if st.helmet and fit.head then
        local hat = {}
        local x, z = FireHelmet(hat, fit.head, st.helmet, st.shield)
        Part("Head1", fit.head, hat, { { unit = true, pos = Vector(x, 0, z + 0.2), ang = Angle(0, 90, 90), scale = 0.055 } })
    end
    if st.shoulders and fit.armL then
        for _, side in ipairs({ "L", "R" }) do
            local pad = {}
            ShoulderPad(pad, fit["arm" .. side], st.body, st.blue)
            Part(side .. "_UpperArm", fit["arm" .. side], pad)
        end
    end
    if st.hips and fit.hips then
        local belt, hips = {}, fit.hips
        for _, side in ipairs({ -1, 1 }) do
            Blob(belt, { 0.6, side * (hips.side + 0.5), hips.z }, { 1.7, 0.95, 1.9 }, { 24, 28, 38 }, 0.35)
            Blob(belt, { hips.back - 0.4, side * 2.6, hips.z }, { 0.95, 1.8, 1.8 }, { 24, 28, 38 }, 0.35)
        end
        Part("Pelvis", hips, belt)
    end

    cache[id] = { parts = parts, style = st }
    return cache[id]
end

function V.ShapeFor(model)
    model = string.lower(model or "")
    if string.find(model, "police", 1, true) then return "police" end
    local female = string.find(model, "female", 1, true) ~= nil
    if string.find(model, "group03", 1, true) then return female and "rebel_female" or "rebel_male" end
    return female and "female" or "male"
end

-- ============================================================================
-- DRAWING
-- ============================================================================

local function BoneOf(ent, name)
    local bone = ent:LookupBone(name)
    local m = bone and ent:GetBoneMatrix(bone)
    if m and m:GetTranslation():LengthSqr() > 1 then return m:GetTranslation(), m:GetAngles() end
end

local function NameTag(label)
    if label == "" then return end
    local first, last = string.match(label, "^(.-)\n(.*)$")
    local lines = first and { first, last } or { label }
    surface.SetFont("TBMG_Vest_Font")
    local wide = 1
    for _, line in ipairs(lines) do wide = max(wide, (surface.GetTextSize(line))) end
    return lines, wide
end

--- Draws a set of gear on a person. getBone and fullBright are for the spawn-menu icons.
function V.Wear(ent, styleKey, getBone, fullBright)
    if not TBMG_VEST_FIT then return end
    local built = V.Build(styleKey, V.ShapeFor(ent:GetModel()))
    local st = built.style
    getBone = getBone or BoneOf
    for _, part in ipairs(built.parts) do
        local pos, boneAng = getBone(ent, part.bone)
        if pos then
            local fwd = LocalToWorld(part.fwd, angle_zero, vector_origin, boneAng)
            local up = LocalToWorld(part.up, angle_zero, vector_origin, boneAng)
            local ang = fwd:AngleEx(up)

            local r, g, b = 1, 1, 1
            if not fullBright then
                local light = render.GetLightColor(pos)
                r, g, b = math.Clamp(0.55 + light.x * 0.6, 0.5, 1.1), math.Clamp(0.55 + light.y * 0.6, 0.5, 1.1), math.Clamp(0.56 + light.z * 0.6, 0.5, 1.1)
            end
            render.MaterialOverride(nil)
            render.SetColorModulation(r, g, b)
            local mtx = Matrix()
            mtx:Translate(pos)
            mtx:Rotate(ang)
            cam.PushModelMatrix(mtx)
                render.SetMaterial(Mat)
                part.mesh:Draw()
            cam.PopModelMatrix()
            render.SetColorModulation(1, 1, 1)

            for _, t in ipairs(part.texts) do
                local tPos, tAng = LocalToWorld(t.pos, t.ang, pos, ang)
                if t.nameTag then
                    local lines, wide = NameTag(ent:GetNWString("MCPD_NameTag", ""))
                    if lines then
                        local half = #lines * 17
                        cam.Start3D2D(tPos, tAng, min(0.042, 6.0 / (wide + 14)))
                            draw.RoundedBox(6, -wide / 2 - 7, -half - 2, wide + 14, half * 2 + 4, TAG_BACK)
                            for i, line in ipairs(lines) do
                                draw.SimpleText(line, "TBMG_Vest_Font", 0, -half + 17 + (i - 1) * 34, TAG_INK, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                            end
                        cam.End3D2D()
                    end
                else
                    local label = t.text
                    if t.unit then label = "E" .. (math.abs(ent.EntIndex and ent:EntIndex() or 0) % 30 + 1) end     -- engine number
                    cam.Start3D2D(tPos, tAng, t.scale)
                        draw.SimpleText(label, "TBMG_Vest_Font", 0, 0, st.ink, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                    cam.End3D2D()
                end
            end
        end
    end
end

-- who wears what
local function OfficerStyle(npc)
    if not npc:GetNWBool("IsMCPDUnit", false) or npc:GetNWBool("MCPD_NoGear", false) then return end
    if npc:GetNWBool("MCPD_IsParkingOfficer", false) then return "parking" end
    if npc:GetNWBool("MCPD_IsSWAT", false) then return "swat" end
    if npc:GetNWBool("MCPD_IsJuggernaut", false) or npc:GetNWBool("MCPD_IsUndercover", false) then return end
    return "officer"
end

local function CitizenStyle(npc)
    if npc:GetNWBool("TBMG_DOTWorker", false) then return "dot" end
    if npc:GetNWBool("TBMG_IsConstructionWorker", false) then return "builder" end
    if npc:GetNWBool("TBMG_IsEMSParamedic", false) then return "ems" end
    if npc:GetNWBool("TBMG_IsFirefighter", false) then return "fire" end
end

local wearers = {}
timer.Create("TBMG_Vest_Wearers", 0.5, 0, function()
    local list = {}
    for class, pick in pairs({ npc_metropolice = OfficerStyle, npc_citizen = CitizenStyle }) do
        for _, npc in ipairs(ents.FindByClass(class)) do
            local style = pick(npc)
            if style then list[#list + 1] = { npc, style } end
        end
    end
    wearers = list
end)

hook.Add("PostDrawOpaqueRenderables", "TBMG_Vests", function(_, sky)
    if sky then return end
    local eye = EyePos()
    for _, w in ipairs(wearers) do
        local npc = w[1]
        if IsValid(npc) and not npc:IsDormant() and not npc:GetNoDraw() and npc:GetNWBool("MCPD_Alive", true)
           and npc:GetPos():DistToSqr(eye) < 9000000 then
            V.Wear(npc, w[2])
        end
    end
end)
