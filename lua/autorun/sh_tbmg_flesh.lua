--[[===========================================================================
    The living walls inside Juniper: a folded, wet stomach lining with sphincters,
    an acid pool, bubbles and hanging mucus. The shape is plain maths here (so it
    can be checked outside the game); the drawing is client only.
    Textures: tools/dragon/flesh.py.
===========================================================================--]]

if SERVER then AddCSLuaFile() end

TBMG_FLESH = TBMG_FLESH or {}
local F = TBMG_FLESH

local sin, cos, sqrt, abs, floor, max, min, pi = math.sin, math.cos, math.sqrt, math.abs, math.floor, math.max, math.min, math.pi
local atan2, acos = math.atan2, math.acos

local function clamp(v, a, b) return v < a and a or v > b and b or v end
local function smooth(t) t = clamp(t, 0, 1) return t * t * (3 - 2 * t) end

local function Hash(i, j, k)
    local v = sin(i * 127.1 + j * 311.7 + k * 74.7) * 43758.5453
    return v - floor(v)
end
F.Hash = Hash

local function Noise(x, y, z)
    local i, j, k = floor(x), floor(y), floor(z)
    local fx, fy, fz = smooth(x - i), smooth(y - j), smooth(z - k)
    local function L(a, b, t) return a + (b - a) * t end
    return L(L(L(Hash(i, j, k), Hash(i + 1, j, k), fx), L(Hash(i, j + 1, k), Hash(i + 1, j + 1, k), fx), fy),
        L(L(Hash(i, j, k + 1), Hash(i + 1, j, k + 1), fx), L(Hash(i, j + 1, k + 1), Hash(i + 1, j + 1, k + 1), fx), fy), fz)
end
F.Noise = Noise

local function Norm(x, y, z)
    local l = sqrt(x * x + y * y + z * z)
    if l < 1e-9 then return 0, 0, 1 end
    return x / l, y / l, z / l
end

--[[ One chamber, as a list of triangles of vertices {x, y, z, u, v, r, g, b, shine}.

    o = { rx, ry,            half sizes of the walls at their widest
          floor, top,        heights of the floor and the highest point
          mid,               height of the widest ring
          p,                 how square the walls are (2 round, 8 nearly a box)
          fold, folds,       depth of the wall folds, and how many run round
          floorFold,         height of the folds underfoot
          gates = { { dx, dy, dz, size, depth } },     sphincters: a puckered ring round a dark way out
          tint = { r, g, b }, lamps = { { x, y, z } }, seed, around, up, out }  ]]
function F.Chamber(o)
    local around, ups, outs = o.around or 128, o.up or 56, o.out or 14
    local p, mid, seed = o.p or 2.6, o.mid, o.seed or 1
    local rz = o.top - mid
    local gates = {}
    for _, g in ipairs(o.gates or {}) do
        local dx, dy, dz = Norm(g[1], g[2], g[3])
        local ax, ay, az = Norm(-dy, dx, 0)
        gates[#gates + 1] = { dx, dy, dz, g[4], g[5], ax, ay, az, dy * az - dz * ay, dz * ax - dx * az, dx * ay - dy * ax }
    end

    --- distance from the middle to the smooth wall along a unit direction
    local function Radius(dx, dy, dz)
        return (abs(dx / o.rx) ^ p + abs(dy / o.ry) ^ p + abs(dz / rz) ^ p) ^ (-1 / p)
    end

    --- how far round (dir) stands proud: folds running the length of her, lumps, and the gates
    local function Relief(x, y, z, dx, dy, dz)
        local a = atan2(dz, dy)
        local wander = Noise(x / 38 + seed, y / 38, z / 38) * 5.5 + Noise(x / 15, y / 15 + seed, z / 15) * 1.6
        local wave = abs(sin(a * (o.folds or 11) * 0.5 + wander))
        local h = sqrt(wave)                                            -- round ridges, tight creases
        -- the folds gather and fade toward the two ends
        local ends = 1 - smooth((abs(dx) - 0.72) / 0.28) * 0.7
        local rise = h * (o.fold or 10) * ends * (0.65 + 0.7 * Noise(x / 26, y / 26, z / 26 + seed))
            + (Noise(x / 9, y / 9, z / 9) - 0.5) * 3.2
        local dark, hole = 0, 0
        for _, g in ipairs(gates) do
            local c = clamp(dx * g[1] + dy * g[2] + dz * g[3], -1, 1)
            local ang = acos(c)
            if ang < g[4] * 1.9 then
                local q = ang / g[4]
                local round = atan2(dx * g[9] + dy * g[10] + dz * g[11], dx * g[6] + dy * g[7] + dz * g[8])
                local calm = smooth((q - 1.0) / 0.9)                    -- the folds stop at the muscle ring
                rise = rise * calm
                rise = rise + math.exp(-((q - 0.92) / 0.30) ^ 2) * (9 + 3.2 * abs(sin(round * 7 + Noise(dx * 9, dy * 9, dz * 9) * 2)))
                if q < 0.9 then
                    local deep = smooth((0.9 - q) / 0.75)
                    rise = rise - deep * g[5] + abs(sin(round * 9)) * 4 * (1 - deep) * deep * 4
                    dark = max(dark, deep)
                    hole = max(hole, deep)
                end
                h = max(h, calm)
            end
        end
        return rise, h, dark, hole
    end

    local rows, cols = {}, around
    local function Vert(x, y, z, u, v, crease, dark, floory)
        return { x = x, y = y, z = z, u = u, v = v, crease = crease, dark = dark, floory = floory }
    end

    local base = {}                                     -- where the wall meets the floor, per column
    for j = 0, cols do
        local th = (j % cols) / cols * pi * 2
        local lo, hi = -pi / 2 + 0.001, 0
        for _ = 1, 26 do
            local m = (lo + hi) / 2
            local r = Radius(cos(m) * cos(th), cos(m) * sin(th), sin(m))
            if mid + sin(m) * r < o.floor then lo = m else hi = m end
        end
        base[j] = hi
    end

    -- the floor, from the middle outwards
    for i = 0, outs do
        local row = {}
        for j = 0, cols do
            local th = (j % cols) / cols * pi * 2
            local phi = base[j]
            local r = Radius(cos(phi) * cos(th), cos(phi) * sin(th), sin(phi)) * cos(phi)
            local k = i / outs
            local x, y = cos(th) * r * k, sin(th) * r * k
            local wave = abs(sin(y * 0.13 + Noise(x / 34, y / 34, seed) * 5))
            local h = sqrt(wave)
            local rim = smooth((k - 0.80) / 0.20)
            local z = o.floor - 1 + h * (o.floorFold or 3) + Noise(x / 8, y / 8, 3) * 1.1 + rim * rim * (o.fold or 10) * 0.55
            row[j] = Vert(x * (1 - rim * 0.05), y * (1 - rim * 0.05), z, x / 96, y / 96, h, rim * 0.35, true)
        end
        rows[#rows + 1] = row
    end
    local floorRows = #rows

    -- the walls, up to the top
    for i = 0, ups do
        local row = {}
        local t = i / ups
        for j = 0, cols do
            local th = (j % cols) / cols * pi * 2
            local phi = base[j] + (pi / 2 - base[j]) * t
            local dx, dy, dz = cos(phi) * cos(th), cos(phi) * sin(th), sin(phi)
            local r = Radius(dx, dy, dz)
            local sx, sy, sz = dx * r, dy * r, mid + dz * r
            local rise, h, dark, hole = Relief(sx, sy, sz, dx, dy, dz)
            local foot = smooth(t / 0.10)
            rise = rise * foot + (1 - foot) * (o.fold or 10) * 0.55
            -- push in along the surface's own normal, so folds stand off flat walls squarely
            local nx, ny, nz = Norm(dx * abs(dx / o.rx) ^ (p - 2) / o.rx, dy * abs(dy / o.ry) ^ (p - 2) / o.ry,
                dz * abs(dz / rz) ^ (p - 2) / rz)
            if nx * nx + ny * ny + nz * nz < 0.5 then nx, ny, nz = dx, dy, dz end
            local pole = smooth((t - 0.93) / 0.07)
            rise = rise * (1 - pole * 0.6)
            local x, y, z = sx - nx * rise, sy - ny * rise, sz - nz * rise
            row[j] = Vert(x, y, max(z, o.floor - 1), j / cols * 7, sz / 80 - t * 0.4, h, dark, false)
            row[j].hole = hole
        end
        rows[#rows + 1] = row
    end

    -- light it: the slope of each point from its neighbours
    local tint, lamps = o.tint or { 224, 112, 122 }, o.lamps or { { 10, -18, mid + 30 } }
    for i, row in ipairs(rows) do
        local firstOfWall = i == floorRows + 1
        for j = 0, cols do
            local a, b = row[(j - 1) % cols], row[(j + 1) % cols]
            local c = rows[(i > 1 and not firstOfWall) and i - 1 or i][j]
            local d = rows[(i < #rows and i ~= floorRows) and i + 1 or i][j]
            local ux, uy, uz = b.x - a.x, b.y - a.y, b.z - a.z
            local vx, vy, vz = d.x - c.x, d.y - c.y, d.z - c.z
            local v = row[j]
            local nx, ny, nz = Norm(uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx)
            local tx, ty, tz = -v.x, -v.y, mid - v.z                  -- turn it to face into the room
            if v.floory then tx, ty, tz = 0, 0, 1 end
            if nx * tx + ny * ty + nz * tz < 0 then nx, ny, nz = -nx, -ny, -nz end

            local light, shine = 0, 0
            local wx, wy, wz = Norm(-v.x, -v.y, mid + 8 - v.z)          -- toward somebody's eye
            for _, lamp in ipairs(lamps) do
                local lx, ly, lz = Norm(lamp[1] - v.x, lamp[2] - v.y, lamp[3] - v.z)
                local lambert = nx * lx + ny * ly + nz * lz
                light = light + max(0, lambert * 0.6 + 0.4)
                local hx, hy, hz = Norm(lx + wx, ly + wy, lz + wz)
                shine = shine + max(0, nx * hx + ny * hy + nz * hz) ^ 28
            end
            light = light / #lamps
            local crease = v.crease or 1
            local k = (0.30 + 0.80 * light) * (0.48 + 0.52 * crease) * (1 - 0.92 * (v.dark or 0))
            local blotch = Noise(v.x / 31, v.y / 31, v.z / 31 + 5)
            v.r = clamp(tint[1] * k * (0.94 + blotch * 0.16), 0, 255)
            v.g = clamp(tint[2] * k * (0.80 + crease * 0.24 + blotch * 0.10), 0, 255)
            v.b = clamp(tint[3] * k * (0.86 + crease * 0.16), 0, 255)
            v.shine = clamp(shine / #lamps * 1.5 * (0.35 + 0.65 * crease) * (1 - (v.dark or 0)), 0, 1)
        end
    end

    -- round the top the texture is laid flat from above, or it would streak into the middle
    local capFrom = floorRows + 1 + floor(ups * 0.70)
    local ring = {}
    for j = 0, cols do
        local v = rows[capFrom][j]
        local copy = {}
        for key, value in pairs(v) do copy[key] = value end
        copy.u, copy.v = v.x / 84, v.y / 84
        ring[j] = copy
    end
    for i = capFrom + 1, #rows do
        for j = 0, cols do
            local v = rows[i][j]
            v.u, v.v = v.x / 84, v.y / 84
        end
    end

    local tris = {}
    for i = 1, #rows - 1 do
        if i ~= floorRows then
            local lo, hi = i == capFrom and ring or rows[i], rows[i + 1]
            for j = 0, cols - 1 do
                tris[#tris + 1] = lo[j] tris[#tris + 1] = lo[j + 1] tris[#tris + 1] = hi[j + 1]
                tris[#tris + 1] = lo[j] tris[#tris + 1] = hi[j + 1] tris[#tris + 1] = hi[j]
            end
        end
    end
    return tris
end

-- her stomach, when you have been swallowed (matches the box ent_angel_stomach walls in)
F.COMBAT = {
    rx = 122, ry = 98, floor = 0, mid = 54, top = 166, p = 2.7, fold = 12, folds = 13, floorFold = 3.2, seed = 4,
    tint = { 232, 108, 112 }, lamps = { { 12, -20, 96 }, { -62, 30, 60 } },
    gates = { { -0.80, 0.20, 0.56, 0.34, 46 },          -- where you came down
              { 0.94, 0.30, 0.16, 0.26, 34 } },         -- the way on
}

-- ============================================================================ drawing
if not CLIENT then return end

local mats
function F.Materials()
    if mats then return mats end
    local function Make(name, extra)
        local params = { ["$basetexture"] = "tbmg/dragon/" .. name, ["$vertexcolor"] = "1", ["$nocull"] = "1" }
        for k, v in pairs(extra or {}) do params[k] = v end
        return CreateMaterial("tbmg_flesh_" .. name .. "_v2", "UnlitGeneric", params)
    end
    mats = {
        wall = Make("mucosa"),
        ileum = Make("ileum"),
        colon = Make("colon"),
        gloss = Make("gloss", { ["$additive"] = "1" }),
        acid = Make("acid", { ["$translucent"] = "1", ["$vertexalpha"] = "1" }),
        slime = Make("slime", { ["$translucent"] = "1", ["$vertexalpha"] = "1" }),
    }
    return mats
end

local function Build(tris, mat, shine)
    local made = {}
    for start = 0, #tris / 3 - 1, 10000 do
        local count = min(10000, #tris / 3 - start)
        local m = Mesh(mat)
        mesh.Begin(m, MATERIAL_TRIANGLES, count)
        for i = start * 3 + 1, (start + count) * 3 do
            local v = tris[i]
            mesh.Position(Vector(v.x, v.y, v.z))
            if shine then
                local s = floor(v.shine * 255)
                mesh.TexCoord(0, v.u * 1.7 + 0.31, v.v * 1.7 + 0.53)
                mesh.Color(s, s, s, 255)
            else
                mesh.TexCoord(0, v.u, v.v)
                mesh.Color(floor(v.r), floor(v.g), floor(v.b), 255)
            end
            mesh.AdvanceVertex()
        end
        mesh.End()
        made[#made + 1] = m
    end
    return made
end

--- meshes for a triangle list: the lining (of the named texture: mucosa, ileum, colon) and its shine
function F.Bake(tris, name)
    local m = F.Materials()
    return { wall = Build(tris, m[name or "wall"]), gloss = Build(tris, m.gloss, true), name = name or "wall" }
end

function F.Destroy(baked)
    if not baked then return end
    for key, list_ in pairs(baked) do
        if type(list_) == "table" then
            for _, part in ipairs(list_) do part:Destroy() end
        end
    end
end

local scroll = Matrix()

--- draw a baked lining under `matrix`; the shine creeps over it
function F.Draw(baked, matrix, now)
    local m = F.Materials()
    cam.PushModelMatrix(matrix)
    render.SetMaterial(m[baked.name or "wall"])
    for _, part in ipairs(baked.wall) do part:Draw() end
    scroll:Identity()
    scroll:SetTranslation(Vector(sin(now * 0.31) * 0.04, now * 0.012, 0))
    m.gloss:SetMatrix("$basetexturetransform", scroll)
    render.SetMaterial(m.gloss)
    for _, part in ipairs(baked.gloss) do part:Draw() end
    cam.PopModelMatrix()
end

--- the pool: two slow layers of bile with froth, heaving gently
function F.Pool(center, rx, ry, now, stir)
    local m = F.Materials()
    render.SetMaterial(m.acid)
    local NA, NR = 36, 6
    for layer = 1, 2 do
        local du, dv = now * 0.021 * (layer == 1 and 1 or -0.7), now * 0.013
        local lift = (layer - 1) * 0.7
        local alpha = layer == 1 and 205 or 110
        local function V(i, k)
            local a, f = i / NA * pi * 2, k / NR
            local x, y = cos(a) * rx * f, sin(a) * ry * f
            local z = lift + sin(x * 0.09 + now * (1.7 + stir)) * sin(y * 0.11 - now * 1.3) * (0.7 + stir) * (1 - f * f)
            mesh.Position(Vector(center.x + x, center.y + y, center.z + z))
            mesh.TexCoord(0, x / (layer == 1 and 90 or 58) + du, y / (layer == 1 and 90 or 58) + dv)
            local shade = 255 - 70 * f
            mesh.Color(shade, shade, shade, floor(alpha * (1 - smooth((f - 0.86) / 0.14) * 0.6)))
            mesh.AdvanceVertex()
        end
        mesh.Begin(MATERIAL_TRIANGLES, NA * NR * 2)
        for i = 0, NA - 1 do
            for k = 0, NR - 1 do
                V(i, k) V(i + 1, k) V(i + 1, k + 1)
                V(i, k) V(i + 1, k + 1) V(i, k + 1)
            end
        end
        mesh.End()
    end
end

local bubble = Material("sprites/light_glow02_add")

--- froth popping on the surface
function F.Bubbles(center, rx, ry, now, count, stir)
    render.SetMaterial(bubble)
    for k = 1, count do
        local speed = (0.45 + Hash(k, 1, 0) * 0.8) * (1 + stir)
        local turn = now * speed / 2.2 + Hash(k, 2, 0)
        local n, t = floor(turn), turn % 1
        local a, f = Hash(k, n, 1) * pi * 2, sqrt(Hash(k, n, 2)) * 0.9
        local size = (2 + Hash(k, n, 3) * 6) * smooth(t / 0.7) * (t < 0.92 and 1 or 1.6)
        local alpha = t < 0.92 and 130 or floor(130 * (1 - (t - 0.92) / 0.08))
        render.DrawSprite(Vector(center.x + cos(a) * rx * f, center.y + sin(a) * ry * f, center.z + 1.5 + size * 0.22),
            size, size, Color(236, 232, 150, alpha))
    end
end

--- ropes of mucus sagging from the roof, each letting a drop go now and then
function F.Strands(base, list_, now)
    local m = F.Materials()
    render.SetMaterial(m.slime)
    for k, s in ipairs(list_) do
        local top, low = base + s.from, base + s.to
        local sway = Vector(sin(now * 0.7 + k) * 2.2, cos(now * 0.6 + k * 2) * 2.2, 0)
        local n = 9
        render.StartBeam(n)
        for i = 0, n - 1 do
            local f = i / (n - 1)
            local at = LerpVector(f, top, low) + sway * sin(f * pi)
            at.z = at.z - sin(f * pi) * s.sag
            render.AddBeam(at, s.width * (1.25 - sin(f * pi) * 0.7), f * 2, Color(255, 245, 240, 215))
        end
        render.EndBeam()
        if s.drip then
            local t = (now * 0.42 + Hash(k, 5, 5)) % 1
            local from = LerpVector(0.5, top, low) + sway - Vector(0, 0, s.sag)
            if t < 0.62 then                                             -- the bead swelling, then letting go
                render.DrawBeam(from, from - Vector(0, 0, 2 + t * 9), s.width * (0.7 + t), 0, 1, Color(255, 248, 244, 230))
            else
                local d = (t - 0.62) / 0.38
                local z = max(base.z + 3, from.z - 7 - d * d * (from.z - base.z))
                local at = Vector(from.x, from.y, z)
                render.DrawBeam(at + Vector(0, 0, 4), at - Vector(0, 0, 2), s.width * 0.9, 0, 1, Color(255, 248, 244, 230))
            end
        end
    end
end
