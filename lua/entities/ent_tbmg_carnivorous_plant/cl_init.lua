include("shared.lua")

-- ============================================================================
-- Two great leaves hinged along the middle, spikes round the rim. Open, they lie
-- flat on the ground; shut, they stand up into a pod taller than a person.
-- Vertex coloured, in the plant's own frame: x along the hinge, y across it.
-- The open and shut shapes are built once; only the moving moments are rebuilt.
-- ============================================================================

local OPEN, WARN, SNAP, HOLD, OPENING, EMPTY, DEAD = 0, 1, 2, 3, 4, 5, 6

local Mat = CreateMaterial("tbmg_carnivorous_plant_v1", "UnlitGeneric", {
    ["$basetexture"] = "color/white",
    ["$vertexcolor"] = "1",
    ["$nocull"]      = "1",
})

local R        = 72                  -- radius lying open
local SHUT_LEN = 48                  -- half length of the pod along the hinge
local SHUT_W   = 36                  -- how far each leaf bulges
local SHUT_H   = 112
local COLS, ROWS = 18, 8             -- along the hinge, hinge to rim
local SPIKES   = 13                  -- on each leaf

local sin, cos, sqrt, max, min, pi = math.sin, math.cos, math.sqrt, math.max, math.min, math.pi
local atan2 = math.atan2

local SUN = { 0.35, 0.25, 0.9 }

local function lerp(t, a, b) return a + (b - a) * t end

--- one point of a leaf: side s (+1 / -1), u along the hinge (-1..1), v hinge to rim (0..1), c = how shut
local function LeafPoint(s, u, v, c)
    local half = sqrt(max(0, 1 - u * u))
    local ox, oy, oz = R * u, s * (1.5 + R * v * half), 2 + 8 * v * v
    if c <= 0 then return ox, oy, oz end
    local x = SHUT_LEN * u * (1 - 0.08 * v)
    local y = s * (1 + SHUT_W * sin(pi * v * 0.95) * half ^ 0.7)
    local z = 2 + SHUT_H * v * half ^ 0.55
    -- swing up round the hinge
    local ay, az = s * oy, s * y
    local r = lerp(c, sqrt(ay * ay + oz * oz), sqrt(az * az + z * z))
    local th = lerp(c, atan2(oz, ay), atan2(z, az))
    return lerp(c, ox, x), s * r * cos(th), r * sin(th)
end

local function Shade(nx, ny, nz)
    local d = nx * SUN[1] + ny * SUN[2] + nz * SUN[3]
    return 0.62 + 0.38 * math.abs(d)
end

local function Tri(out, a, b, c)
    out[#out + 1] = a
    out[#out + 1] = b
    out[#out + 1] = c
end

local function V(x, y, z, r, g, b, shade)
    return { x, y, z, min(255, r * shade), min(255, g * shade), min(255, b * shade) }
end

--- inside: rose-red at the hinge warming to gold-green at the lip
local function InnerColour(v)
    if v < 0.55 then
        local t = v / 0.55
        return lerp(t, 118, 178), lerp(t, 22, 58), lerp(t, 34, 40)
    end
    local t = min(1, (v - 0.55) / 0.35)
    return lerp(t, 178, 150), lerp(t, 58, 152), lerp(t, 40, 46)
end

local function Leaf(out, s, c, bulge)
    local pts, nrm = {}, {}
    for i = 0, COLS do
        -- closer columns toward the ends, so the outline stays round
        local u = -cos(pi * i / COLS)
        pts[i] = {}
        for j = 0, ROWS do
            local v = j / ROWS
            pts[i][j] = { LeafPoint(s, u, v, c) }
        end
    end
    for i = 0, COLS do
        nrm[i] = {}
        for j = 0, ROWS do
            local a, b = pts[max(0, i - 1)][j], pts[min(COLS, i + 1)][j]
            local d, e = pts[i][max(0, j - 1)], pts[i][min(ROWS, j + 1)]
            local ux, uy, uz = b[1] - a[1], b[2] - a[2], b[3] - a[3]
            local vx, vy, vz = e[1] - d[1], e[2] - d[2], e[3] - d[3]
            local nx, ny, nz = s * (uy * vz - uz * vy), s * (uz * vx - ux * vz), s * (ux * vy - uy * vx)
            local len = sqrt(nx * nx + ny * ny + nz * nz)
            if len < 1e-6 then nx, ny, nz, len = 0, -s * c, 1 - c, 1 end
            nrm[i][j] = { nx / len, ny / len, nz / len }                -- toward the inside of the trap
        end
    end

    if bulge and bulge.s == s then                                      -- a fist or a foot from inside
        for i = 0, COLS do
            local u = -cos(pi * i / COLS)
            for j = 0, ROWS do
                local v = j / ROWS
                local d = (u - bulge.u) ^ 2 + (v - bulge.v) ^ 2
                local push = bulge.k * 17 * math.exp(-d / 0.05)
                local p, n = pts[i][j], nrm[i][j]
                p[1], p[2], p[3] = p[1] - n[1] * push, p[2] - n[2] * push, p[3] - n[3] * push
            end
        end
    end

    for surface = 1, 2 do
        local inner = surface == 1
        local function P(i, j)
            local p, n = pts[i][j], nrm[i][j]
            local v = j / ROWS
            local r, g, b
            if inner then
                r, g, b = InnerColour(v)
                if i % 3 == 0 and j < ROWS then r, g, b = r * 0.78, g * 0.74, b * 0.78 end   -- veins
                return V(p[1], p[2], p[3], r, g, b, Shade(n[1], n[2], n[3]))
            end
            r, g, b = lerp(v, 58, 104), lerp(v, 86, 128), lerp(v, 32, 40)
            if i % 3 == 0 then r, g, b = r * 0.8, g * 0.8, b * 0.8 end
            return V(p[1] - n[1] * 2.6, p[2] - n[2] * 2.6, p[3] - n[3] * 2.6, r, g, b, Shade(n[1], n[2], n[3]))
        end
        for i = 0, COLS - 1 do
            for j = 0, ROWS - 1 do
                local a, b, d, e = P(i, j), P(i + 1, j), P(i + 1, j + 1), P(i, j + 1)
                Tri(out, a, b, d)
                Tri(out, a, d, e)
            end
        end
    end
end

--- a tapering spike from p along d
local function Spike(out, px, py, pz, dx, dy, dz, len, rad, base, tip)
    local l = sqrt(dx * dx + dy * dy + dz * dz)
    dx, dy, dz = dx / l, dy / l, dz / l
    local ax, ay, az = -dy, dx, 0                                       -- any two directions across it
    if ax * ax + ay * ay < 1e-4 then ax, ay, az = 1, 0, 0 end
    l = sqrt(ax * ax + ay * ay + az * az)
    ax, ay, az = ax / l, ay / l, az / l
    local bx, by, bz = dy * az - dz * ay, dz * ax - dx * az, dx * ay - dy * ax
    local top = V(px + dx * len, py + dy * len, pz + dz * len, tip[1], tip[2], tip[3], 1)
    local function Ring(k)
        local t = k / 5 * pi * 2
        local nx, ny, nz = ax * cos(t) + bx * sin(t), ay * cos(t) + by * sin(t), az * cos(t) + bz * sin(t)
        return V(px + nx * rad, py + ny * rad, pz + nz * rad, base[1], base[2], base[3], Shade(nx, ny, nz))
    end
    for k = 0, 4 do Tri(out, Ring(k), Ring(k + 1), top) end
end

local SPIKE_BASE, SPIKE_TIP = { 112, 30, 30 }, { 222, 178, 120 }
local HAIR_BASE, HAIR_TIP = { 188, 90, 70 }, { 245, 215, 170 }

local function Teeth(out, s, c)
    for k = 0, SPIKES - 1 do
        -- the two leaves' spikes are staggered so they lace together
        local t = pi * (k + (s > 0 and 0.32 or 0.68)) / SPIKES
        local u = -cos(t)
        local x, y, z = LeafPoint(s, u, 0.985, c)
        local ox, oy, oz = x / R * 0.9, s * sin(t) * 0.9, 0.55        -- open: out and up
        local sx, sy, sz = u * 0.25, -s * 0.8, 0.62                    -- shut: across the top
        Spike(out, x, y, z, lerp(c, ox, sx), lerp(c, oy, sy), lerp(c, oz, sz), 23 - 6 * math.abs(u) ^ 3, 2.7, SPIKE_BASE, SPIKE_TIP)
    end
    for k = -1, 1 do                                                   -- the trigger hairs inside
        local x, y, z = LeafPoint(s, k * 0.36, 0.5 + (k == 0 and 0.1 or 0), c)
        Spike(out, x, y, z, 0, -s * c, 1 - c * 0.8, 9, 1.0, HAIR_BASE, HAIR_TIP)
    end
end

--- the small leaves it grows out of
local function Rosette(out)
    for k = 0, 8 do
        local a = k / 9 * pi * 2 + 0.2
        local ca, sa = cos(a), sin(a)
        local long = 92 + 9 * (k % 3)
        local function P(d, w, z, g)
            return V(ca * d - sa * w, sa * d + ca * w, z, 46 + g * 0.3, 74 + g, 30, 1)
        end
        local root, l, r, mid, tip = P(0, 0, 1.6, 0), P(long * 0.62, 13, 0.8, 12), P(long * 0.62, -13, 0.8, 12),
            P(long * 0.62, 0, 2.8, 30), P(long, 0, 1.4, 22)
        Tri(out, root, l, mid)
        Tri(out, root, mid, r)
        Tri(out, mid, l, tip)
        Tri(out, mid, tip, r)
    end
end

--- the thick root the two leaves hinge on, sitting in the soil
local function Base(out)
    local N = 12
    local function P(i, ring)
        local a = i / N * pi * 2
        local rx, ry, z = 0, 0, 7
        if ring == 1 then rx, ry, z = 40, 9, 4.5 elseif ring == 2 then rx, ry, z = 52, 15, -0.5 end
        local k = 1 - ring * 0.2
        return V(cos(a) * rx, sin(a) * ry, z, 74 * k, 96 * k, 34 * k, 1)
    end
    for i = 0, N - 1 do
        Tri(out, P(i, 0), P(i, 1), P(i + 1, 1))
        Tri(out, P(i, 1), P(i, 2), P(i + 1, 2))
        Tri(out, P(i, 1), P(i + 1, 2), P(i + 1, 1))
    end
end

--- every triangle of the plant, `c` shut (0..1), with an optional punch bulge
local function BuildPlant(c, bulge)
    local out = {}
    Rosette(out)
    Base(out)
    for s = -1, 1, 2 do
        Leaf(out, s, c, bulge)
        Teeth(out, s, c)
    end
    return out
end

local TMP = Vector()
local function Emit(tris)
    for i = 1, #tris do
        local p = tris[i]
        TMP:SetUnpacked(p[1], p[2], p[3])
        mesh.Position(TMP)
        mesh.Color(p[4], p[5], p[6], 255)
        mesh.TexCoord(0, 0, 0)
        mesh.AdvanceVertex()
    end
end

local CACHE = {}                     -- [0] lying open, [1] shut; shared by every plant
local function Cached(c)
    if not CACHE[c] then
        local tris = BuildPlant(c)
        local m = Mesh()
        mesh.Begin(m, MATERIAL_TRIANGLES, #tris / 3)
        Emit(tris)
        mesh.End()
        CACHE[c] = m
    end
    return CACHE[c]
end

function ENT:Initialize()
    self:SetRenderBounds(Vector(-120, -120, -10), Vector(120, 120, 150))
end

--- how shut it is now, and how it is shaking
function ENT:Pose(now)
    local state = self:GetTrapState()
    local elapsed = now - self:GetStateStart()
    local c, jx, jy, sq, tall = 0, 0, 0, 1, 1
    if state == WARN then                                   -- the warning tremble, stronger as it goes
        local k = 0.6 + min(1, elapsed / 0.8)
        jx, jy = sin(now * 71) * 1.7 * k, cos(now * 57) * 1.7 * k
        sq = 1 + sin(now * 49) * 0.014 * k
    elseif state == SNAP then
        local t = min(1, elapsed / 0.2)
        c = t * t
    elseif state == HOLD then                               -- chewing
        c = 1
        local chew = max(0, sin(now * 5.5)) ^ 2
        sq, tall = 1 - chew * 0.05, 1 + chew * 0.025
    elseif state == EMPTY then
        c = 1
    elseif state == OPENING then
        local t = 1 - min(1, elapsed / 1.1)
        c = t * t * (3 - 2 * t)
    end
    return c, jx, jy, sq, tall
end

function ENT:Draw()
    local now = CurTime()
    local state = self:GetTrapState()
    local c, jx, jy, sq, tall = self:Pose(now)
    local pos, ang = self:GetPos(), self:GetAngles()

    -- the camera of whoever is inside looks here (see the Venus Flytrap's view)
    self.LastHeadPos = pos + Vector(0, 0, 52)

    local bulge
    local age = now - self:GetLastBumpTime()
    if state == HOLD and age >= 0 and age < 0.22 then
        local seq = self:GetBumpSeq()
        bulge = { s = seq % 2 == 0 and 1 or -1, u = ((seq * 37) % 11) / 11 - 0.45, v = 0.3 + ((seq * 53) % 7) / 14,
                  k = 1 - age / 0.22 }
        jx, jy = jx + math.Rand(-1.5, 1.5), jy + math.Rand(-1.5, 1.5)
    end

    local m = Matrix()
    m:Translate(pos + Vector(jx, jy, 0))
    m:Rotate(ang)
    m:Scale(Vector(sq, sq, tall))

    local lc = render.GetLightColor(pos + Vector(0, 0, 24))
    local dead = state == DEAD and 0.45 or 1
    render.SetColorModulation(math.Clamp(0.34 + lc.x * 1.15, 0.34, 1.2) * dead,
                              math.Clamp(0.34 + lc.y * 1.15, 0.34, 1.2) * dead,
                              math.Clamp(0.34 + lc.z * 1.15, 0.34, 1.2) * dead)
    render.SetMaterial(Mat)
    cam.PushModelMatrix(m)
    if bulge or (c > 0 and c < 1) then
        local tris = BuildPlant(c, bulge)
        mesh.Begin(MATERIAL_TRIANGLES, #tris / 3)
        Emit(tris)
        mesh.End()
    else
        Cached(c >= 1 and 1 or 0):Draw()
    end
    cam.PopModelMatrix()
    render.SetColorModulation(1, 1, 1)
end
