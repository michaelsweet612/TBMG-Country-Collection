include("shared.lua")

-- ============================================================================
-- A great flytrap pad: two round lobes joined down the middle, long red thorns
-- round the rim. Open, it lies flat on the ground; shut, the lobes stand up into
-- a fat olive pod with the thorns laced together over the seam.
-- Vertex coloured, in the plant's own frame: x along the hinge, y across it.
-- The open and shut shapes are built once; only the moving moments are rebuilt.
-- ============================================================================

local OPEN, WARN, SNAP, HOLD, OPENING, EMPTY, DEAD = 0, 1, 2, 3, 4, 5, 6

local Mat = CreateMaterial("tbmg_carnivorous_plant_v2", "UnlitGeneric", {
    ["$basetexture"] = "color/white",
    ["$vertexcolor"] = "1",
    ["$nocull"]      = "1",
})

local R        = 92                  -- radius lying open
local SHUT_LEN = 56                  -- half length of the pod along the hinge
local SHUT_W   = 44                  -- how far each lobe bulges
local SHUT_H   = 108
local COLS, ROWS = 32, 11            -- round the rim, hinge to rim
local SPIKES   = 15                  -- on each lobe

local sin, cos, sqrt, max, min, pi = math.sin, math.cos, math.sqrt, math.max, math.min, math.pi
local atan2, abs, floor = math.atan2, math.abs, math.floor

local SUN = { 0.35, 0.25, 0.9 }

local function lerp(t, a, b) return a + (b - a) * t end

--- the same "random" number every time for the same pair
local function Hash(a, b)
    local v = sin(a * 12.9898 + b * 78.233) * 43758.5453
    return v - floor(v)
end

--- one point of a lobe: side s (+1 / -1), u round the rim (-1..1), v hinge to rim (0..1), c = how shut
local function LeafPoint(s, u, v, c)
    local phi = u * pi / 2
    local sp, cp = sin(phi), max(0, cos(phi))
    -- open: a half disc, with a notch where the two lobes part at each end
    local ox = lerp(v ^ 0.7, R * 0.70 * u, R * 0.95 * sp)
    local oy = s * (0.3 + R * v * (0.09 + 0.91 * cp ^ 0.75))
    local oz = 3 + 10 * v ^ 3 - 1.0 * max(0, 1 - v * 6)
    if c <= 0 then return ox, oy, oz end
    -- shut: half an egg, its rim meeting the other lobe's down the middle
    local x = SHUT_LEN * sp * lerp(v, 0.74, 1) + SHUT_LEN * 0.16 * sp * sin(pi * v)
    local y = s * (1 + SHUT_W * sin(pi * (0.11 + 0.83 * v)) * cp ^ 0.55)
    local z = 2 + SHUT_H * cp ^ 0.5 * v ^ 0.85
    -- swing up round the hinge
    local ay, az = s * oy, s * y
    local r = lerp(c, sqrt(ay * ay + oz * oz), sqrt(az * az + z * z))
    local th = lerp(c, atan2(oz, ay), atan2(z, az))
    return lerp(c, ox, x), s * r * cos(th), r * sin(th)
end

local function Shade(nx, ny, nz)
    local d = nx * SUN[1] + ny * SUN[2] + nz * SUN[3]
    return 0.60 + 0.40 * abs(d)
end

local function Tri(out, a, b, c)
    out[#out + 1] = a
    out[#out + 1] = b
    out[#out + 1] = c
end

local function V(x, y, z, r, g, b, shade)
    return { x, y, z, min(255, r * shade), min(255, g * shade), min(255, b * shade) }
end

-- inside of a lobe, hinge to rim: { v, r, g, b }
local INNER = {
    { 0.00, 92, 70, 28 }, { 0.10, 140, 112, 42 }, { 0.45, 166, 134, 52 }, { 0.68, 158, 130, 46 },
    { 0.78, 188, 126, 44 }, { 0.86, 140, 52, 28 }, { 0.93, 172, 96, 40 }, { 1.00, 128, 32, 22 },
}
-- outside
local OUTER = {
    { 0.00, 44, 50, 20 }, { 0.35, 74, 88, 30 }, { 0.70, 98, 104, 34 }, { 0.80, 112, 66, 28 }, { 1.00, 128, 28, 24 },
}

local function Ramp(t, v)
    for k = 2, #t do
        local b = t[k]
        if v <= b[1] then
            local a = t[k - 1]
            local f = (v - a[1]) / (b[1] - a[1])
            return lerp(f, a[2], b[2]), lerp(f, a[3], b[3]), lerp(f, a[4], b[4])
        end
    end
    local b = t[#t]
    return b[2], b[3], b[4]
end

--- the points of a lobe and which way each faces (toward the inside of the trap)
local function Surface(s, c)
    local pts, nrm = {}, {}
    for i = 0, COLS do
        local u = -1 + 2 * i / COLS
        pts[i] = {}
        for j = 0, ROWS do
            local v = j / ROWS
            local x, y, z = LeafPoint(s, u, v, c)
            -- creases running out from the middle, flattening out as it swells shut
            z = z + (1 - c) * sin(i * 2.4 + Hash(i, 3) * 2) * 1.5 * v
            pts[i][j] = { x, y, z }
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
            nrm[i][j] = { nx / len, ny / len, nz / len }
        end
    end
    return pts, nrm
end

local function Leaf(out, s, c, bulge)
    local pts, nrm = Surface(s, c)

    if bulge and bulge.s == s then                                      -- a fist or a foot from inside
        for i = 0, COLS do
            local u = -1 + 2 * i / COLS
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
            local shade = Shade(n[1], n[2], n[3]) * (0.90 + 0.20 * Hash(i + surface * 40, j))
            if inner then
                local r, g, b = Ramp(INNER, v)
                if i % 4 == 2 and v < 0.8 then r, g, b = r * 0.74, g * 0.68, b * 0.72 end       -- veins
                return V(p[1], p[2], p[3], r, g, b, shade)
            end
            local r, g, b = Ramp(OUTER, v)
            local spot = Hash(i, j * 7)
            if spot > 0.78 then r, g, b = r * 0.55, g * 0.55, b * 0.6                            -- blotches
            elseif spot < 0.10 then r, g, b = r * 1.35, g * 1.2, b end
            return V(p[1] - n[1] * 3.2, p[2] - n[2] * 3.2, p[3] - n[3] * 3.2, r, g, b, shade)
        end
        for i = 0, COLS - 1 do
            for j = 0, ROWS - 1 do
                local a, b, d, e = P(i, j), P(i + 1, j), P(i + 1, j + 1), P(i, j + 1)
                Tri(out, a, b, d)
                Tri(out, a, d, e)
            end
        end
    end

    -- the fat red lip round the rim
    local function Lip(i, k)
        local p, q, n = pts[i][ROWS], pts[i][ROWS - 1], nrm[i][ROWS]
        local ex, ey, ez = p[1] - q[1], p[2] - q[2], p[3] - q[3]
        local l = max(1e-6, sqrt(ex * ex + ey * ey + ez * ez))
        ex, ey, ez = ex / l, ey / l, ez / l
        local lift, out_ = ({ 2.4, 0.6, -3.6 })[k], ({ -0.5, 3.8, -0.5 })[k]
        local col = ({ { 152, 44, 28 }, { 168, 56, 30 }, { 86, 26, 20 } })[k]
        return V(p[1] + n[1] * lift + ex * out_, p[2] + n[2] * lift + ey * out_, p[3] + n[3] * lift + ez * out_,
            col[1], col[2], col[3], Shade(n[1], n[2], n[3]))
    end
    for i = 0, COLS - 1 do
        for k = 1, 2 do
            local a, b, d, e = Lip(i, k), Lip(i + 1, k), Lip(i + 1, k + 1), Lip(i, k + 1)
            Tri(out, a, b, d)
            Tri(out, a, d, e)
        end
    end
end

--- a thorn from p: a thick root heading along d, then a thinner end bending toward e
local function Thorn(out, px, py, pz, dx, dy, dz, ex, ey, ez, len, rad)
    local l = sqrt(dx * dx + dy * dy + dz * dz)
    dx, dy, dz = dx / l, dy / l, dz / l
    l = sqrt(ex * ex + ey * ey + ez * ez)
    ex, ey, ez = ex / l, ey / l, ez / l
    local ax, ay, az = -dy, dx, 0                                       -- any two directions across it
    if ax * ax + ay * ay < 1e-4 then ax, ay, az = 1, 0, 0 end
    l = sqrt(ax * ax + ay * ay + az * az)
    ax, ay, az = ax / l, ay / l, az / l
    local bx, by, bz = dy * az - dz * ay, dz * ax - dx * az, dx * ay - dy * ax
    local mx, my, mz = px + dx * len * 0.55, py + dy * len * 0.55, pz + dz * len * 0.55
    local tx, ty, tz = mx + ex * len * 0.45, my + ey * len * 0.45, mz + ez * len * 0.45
    local function Ring(k, cx, cy, cz, rr, r, g, b)
        local t = k / 5 * pi * 2
        local nx, ny, nz = ax * cos(t) + bx * sin(t), ay * cos(t) + by * sin(t), az * cos(t) + bz * sin(t)
        return V(cx + nx * rr, cy + ny * rr, cz + nz * rr, r, g, b, Shade(nx, ny, nz))
    end
    local tip = V(tx, ty, tz, 176, 120, 66, 1)
    for k = 0, 4 do
        local a, b = Ring(k, px, py, pz, rad, 96, 24, 20), Ring(k + 1, px, py, pz, rad, 96, 24, 20)
        local c, d = Ring(k + 1, mx, my, mz, rad * 0.55, 156, 42, 28), Ring(k, mx, my, mz, rad * 0.55, 156, 42, 28)
        Tri(out, a, b, c)
        Tri(out, a, c, d)
        Tri(out, d, c, tip)
    end
end

--- `shake` (0..1) is the warning: the thorns round the mouth twitch and curl in before it shuts
local function Teeth(out, s, c, shake)
    local now = shake and CurTime() or 0
    for k = 0, SPIKES - 1 do
        -- the two lobes' thorns are staggered so they lace together
        local u = -1 + 2 * (k + (s > 0 and 0.30 or 0.70)) / SPIKES
        u = u * 0.95
        local x, y, z = LeafPoint(s, u, 0.99, c)
        local phi = u * pi / 2
        local len = (42 - 8 * abs(u) ^ 3) * (0.86 + 0.28 * Hash(k, s)) * (1 + 0.45 * c)   -- reaching further once shut
        -- open: straight out from the rim, lifting at the end
        local ox, oy, oz = sin(phi) * 0.9, s * cos(phi), 0.48
        -- shut: across the seam to the other side, splayed along the pod's curve
        local sx, sy, sz = sin(phi) * 0.62, -s * 0.78, cos(phi) * 0.52
        local dx, dy, dz = lerp(c, ox, sx), lerp(c, oy, sy), lerp(c, oz, sz)
        local ex, ey, ez = lerp(c, ox * 0.6, sx), lerp(c, oy * 0.6, sy), lerp(c, 0.95, sz - 0.34)
        if shake then
            local quiver = sin(now * 38 + k * 2.6 + s) * shake
            local curl = shake * (0.55 + 0.45 * sin(now * 17 + k * 1.3))
            dx, dy, dz = dx + cos(phi) * quiver * 0.45, dy - s * curl * 0.45, dz + curl * 0.6
            ex, ey, ez = ex - sin(phi) * curl * 0.7, ey - s * curl * 0.9 + quiver * 0.6, ez + quiver * 0.4
        end
        Thorn(out, x, y, z, dx, dy, dz, ex, ey, ez, len, 3.5)
    end
    for k = -1, 1 do                                                   -- the trigger hairs inside
        local x, y, z = LeafPoint(s, k * 0.4, 0.5 + (k == 0 and 0.1 or 0), c)
        Thorn(out, x, y, z, 0, -s * c, 1 - c * 0.8, 0, -s * c, 1 - c * 0.8, 10, 1.1)
    end
end

--- one small dry leaf: a flat diamond at (x, y, z), turned by a and tipped by t
local function Fleck(out, x, y, z, a, t, size, k)
    local ca, sa, ct, st = cos(a), sin(a), cos(t), sin(t)
    local function P(f, w) return V(x + ca * f * ct - sa * w, y + sa * f * ct + ca * w, z + f * st, 176 + 40 * k, 150 + 30 * k, 34, 0.95) end
    local nose, tail, l, r = P(size, 0), P(-size, 0), P(0, size * 0.42), P(0, -size * 0.42)
    Tri(out, nose, l, tail)
    Tri(out, nose, tail, r)
end

--- fallen leaves lying on the open pad
local function Litter(out, c)
    if c > 0.4 then return end
    for k = 1, 14 do
        local s = k % 2 == 0 and 1 or -1
        local x, y, z = LeafPoint(s, Hash(k, 1) * 1.6 - 0.8, 0.15 + Hash(k, 2) * 0.65, c)
        Fleck(out, x, y, z + 2.2, Hash(k, 3) * 6.3, 0, 2.6 + Hash(k, 4) * 2.4, Hash(k, 5))
    end
end

--- the knuckle of root the lobes hinge on, sitting in the soil
local function Base(out)
    local N = 12
    local function P(i, ring)
        local a = i / N * pi * 2
        local rx, ry, z = 0, 0, 1.4
        if ring == 1 then rx, ry, z = 46, 10, 0.8 elseif ring == 2 then rx, ry, z = 62, 18, -0.5 end
        local k = 1 - ring * 0.2
        return V(cos(a) * rx, sin(a) * ry, z, 84 * k, 66 * k, 30 * k, 1)
    end
    for i = 0, N - 1 do
        Tri(out, P(i, 0), P(i, 1), P(i + 1, 1))
        Tri(out, P(i, 1), P(i, 2), P(i + 1, 2))
        Tri(out, P(i, 1), P(i + 1, 2), P(i + 1, 1))
    end
end

--- every triangle of the plant, `c` shut (0..1), with an optional punch bulge
local function BuildPlant(c, bulge, shake, bare)
    local out = {}
    if not bare then Base(out) end
    for s = -1, 1, 2 do
        Leaf(out, s, c, bulge)
        Teeth(out, s, c, shake)
    end
    Litter(out, c)
    return out
end

--- the leaves thrown up by the snap, `t` seconds after it
local function Burst(t)
    local out = {}
    for k = 1, 22 do
        local a, out_ = Hash(k, 11) * 6.3, 30 + Hash(k, 12) * 90
        local up = 150 + Hash(k, 13) * 130
        local z = 40 + up * t - 190 * t * t
        if z > 2 then
            Fleck(out, cos(a) * (24 + out_ * t), sin(a) * (24 + out_ * t), z, a + t * 7 * (Hash(k, 14) - 0.5),
                sin(t * 9 + k) * 1.2, 3 + Hash(k, 15) * 2.5, Hash(k, 16))
        end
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

-- the plant on a stalk wears the same two lobes as its head
ENT.Mat, ENT.Emit = Mat, Emit
function ENT.BuildLobes(c, bulge, shake)
    local out = {}
    for s = -1, 1, 2 do
        Leaf(out, s, c, bulge)
        Teeth(out, s, c, shake)
    end
    return out
end
ENT.Flecks = Burst

local CACHE = {}                     -- [0] lying open, [1] shut (+2 without soil); shared by every plant
local function Cached(c, bare)
    local key = c + (bare and 2 or 0)
    if not CACHE[key] then
        local tris = BuildPlant(c, nil, nil, bare)
        local m = Mesh()
        mesh.Begin(m, MATERIAL_TRIANGLES, #tris / 3)
        Emit(tris)
        mesh.End()
        CACHE[key] = m
    end
    return CACHE[key]
end

function ENT:Initialize()
    self:SetRenderBounds(Vector(-160, -160, -10), Vector(160, 160, 220))
end

--- how shut it is now, and how it is shaking
function ENT:Pose(now)
    local state = self:GetTrapState()
    local elapsed = now - self:GetStateStart()
    local c, jx, jy, sq, tall = 0, 0, 0, 1, 1
    if state == SNAP then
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
    self.LastHeadPos = pos + Vector(0, 0, 58)
    self.CamDist = 215

    local bulge
    local age = now - self:GetLastBumpTime()
    if state == HOLD and age >= 0 and age < 0.22 then
        local seq = self:GetBumpSeq()
        bulge = { s = seq % 2 == 0 and 1 or -1, u = ((seq * 37) % 11) / 11 - 0.45, v = 0.35 + ((seq * 53) % 7) / 16,
                  k = 1 - age / 0.22 }
        jx, jy = jx + math.Rand(-1.5, 1.5), jy + math.Rand(-1.5, 1.5)
    end

    local m = Matrix()
    m:Translate(pos + Vector(jx, jy, 0))
    m:Rotate(ang)
    local size = self.DrawScale or 1
    m:Scale(Vector(sq * size, sq * size, tall * size))

    local lc = render.GetLightColor(pos + Vector(0, 0, 24))
    local dead = state == DEAD and 0.45 or 1
    render.SetColorModulation(math.Clamp(0.34 + lc.x * 1.15, 0.34, 1.2) * dead,
                              math.Clamp(0.34 + lc.y * 1.15, 0.34, 1.2) * dead,
                              math.Clamp(0.34 + lc.z * 1.15, 0.34, 1.2) * dead)
    render.SetMaterial(Mat)
    cam.PushModelMatrix(m)
    local shake
    if state == WARN then shake = 0.45 + 0.55 * min(1, (now - self:GetStateStart()) / 0.6) end
    if bulge or shake or (c > 0 and c < 1) then
        local tris = BuildPlant(c, bulge, shake, self.NoSoil)
        mesh.Begin(MATERIAL_TRIANGLES, #tris / 3)
        Emit(tris)
        mesh.End()
    else
        Cached(c >= 1 and 1 or 0, self.NoSoil):Draw()
    end
    local since = now - self:GetStateStart()
    if (state == HOLD or state == EMPTY) and since < 1.3 then
        local tris = Burst(since)
        if #tris > 0 then
            mesh.Begin(MATERIAL_TRIANGLES, #tris / 3)
            Emit(tris)
            mesh.End()
        end
    end
    cam.PopModelMatrix()
    render.SetColorModulation(1, 1, 1)
end
