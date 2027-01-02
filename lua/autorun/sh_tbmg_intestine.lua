--[[===========================================================================
    Paints the long way through Juniper (sh_tbmg_maze.lua) as one smooth, wet
    surface: the corridors are rounded boxes, the lifts are round shafts, and
    surface nets turns that into triangles with baked shading. Client only; it is
    worked out a little each frame so there is no hitch, then kept for every visit.
===========================================================================--]]

if SERVER then AddCSLuaFile() return end
if not CLIENT then return end

TBMG_INTESTINE = TBMG_INTESTINE or {}
local X = TBMG_INTESTINE

local sin, cos, sqrt, abs, floor, ceil, max, min, atan2 = math.sin, math.cos, math.sqrt, math.abs, math.floor, math.ceil, math.max, math.min, math.atan2

local VOXEL = 8                       -- units between samples of the surface
local ROUND = 7                       -- how soft the corners are
local SHAFT = 11                      -- half width of a lift shaft

-- colour of each part (the textures are light and neutral; this is the hue)
local TINT = {
    duodenum = { 238, 160, 104 }, jejunum = { 232, 100, 96 }, ileum = { 228, 134, 122 },
    cecum = { 176, 156, 92 }, colon = { 168, 146, 96 }, sigmoid = { 176, 122, 94 }, rectum = { 214, 82, 84 },
}
local WALL = { duodenum = "ileum", jejunum = "ileum", ileum = "ileum", cecum = "colon", colon = "colon", sigmoid = "colon", rectum = "colon" }

local function Boxes()
    local M = TBMG_MAZE
    local C = M.CELL
    local table_ = {}
    for k = 0, M.LEVELS - 1 do
        local z = M.FloorZ(k) + M.HEIGHT / 2
        local level = {}
        for j = 0, M.D - 1 do
            for i = 0, M.W - 1 do
                if M.IsOpen(k, i, j) then
                    local cx, cy = M.ORIGIN.x + (i + 0.5) * C, M.ORIGIN.y + (j + 0.5) * C
                    local x0 = cx - C / 2 - (M.IsOpen(k, i - 1, j) and C / 2 or 0)
                    local x1 = cx + C / 2 + (M.IsOpen(k, i + 1, j) and C / 2 or 0)
                    local y0 = cy - C / 2 - (M.IsOpen(k, i, j - 1) and C / 2 or 0)
                    local y1 = cy + C / 2 + (M.IsOpen(k, i, j + 1) and C / 2 or 0)
                    level[i + j * M.W] = { (x0 + x1) / 2, (y0 + y1) / 2, z, (x1 - x0) / 2, (y1 - y0) / 2, M.HEIGHT / 2 }
                end
            end
        end
        table_[k] = level
    end
    local shafts = {}
    for _, l in ipairs(M.Lifts) do
        local a, b = M.Center(l.from[1], l.from[2], l.from[3]), M.Center(l.to[1], l.to[2], l.to[3])
        local z0, z1 = min(a.z, b.z) + M.HEIGHT / 2, max(a.z, b.z) + M.HEIGHT / 2
        shafts[#shafts + 1] = { a.x, a.y, (z0 + z1) / 2, SHAFT, SHAFT, (z1 - z0) / 2 }
    end
    return table_, shafts
end

local function RoundBox(px, py, pz, b)
    local qx, qy, qz = abs(px - b[1]) - (b[4] - ROUND), abs(py - b[2]) - (b[5] - ROUND), abs(pz - b[3]) - (b[6] - ROUND)
    local mx, my, mz = max(qx, 0), max(qy, 0), max(qz, 0)
    return sqrt(mx * mx + my * my + mz * mz) + min(max(qx, max(qy, qz)), 0) - ROUND
end

--- Work out the whole surface. `pause` (optional) is called now and then so the caller can spread the work over frames.
--- Returns { [wall texture name] = list of triangles (vertex tables) }
function X.Generate(pause)
    local M, F = TBMG_MAZE, TBMG_FLESH
    local boxes, shafts = Boxes()
    local C = M.CELL
    local ox, oy = M.ORIGIN.x, M.ORIGIN.y

    local function Field(x, y, z)
        local best = 1e9
        local k0 = M.LevelAt(z)
        local ci, cj = floor((x - ox) / C), floor((y - oy) / C)
        for k = k0 - 1, k0 do
            local level = boxes[k]
            if level then
                for j = cj - 1, cj + 1 do
                    if j >= 0 and j < M.D then
                        for i = ci - 1, ci + 1 do
                            local b = i >= 0 and i < M.W and level[i + j * M.W]
                            if b then
                                local d = RoundBox(x, y, z, b)
                                if d < best then best = d end
                            end
                        end
                    end
                end
            end
        end
        for n = 1, #shafts do
            local s = shafts[n]
            if abs(x - s[1]) < 30 and abs(y - s[2]) < 30 then
                local d = RoundBox(x, y, z, s)
                if d < best then best = d end
            end
        end
        return best
    end

    local lo = { ox - 16, oy - 16, M.FloorZ(M.LEVELS - 1) - M.SLAB - 8 }
    local hi = { ox + M.W * C + 16, oy + M.D * C + 16, M.FloorZ(0) + M.PITCH + 8 }
    local NX, NY, NZ = ceil((hi[1] - lo[1]) / VOXEL) + 1, ceil((hi[2] - lo[2]) / VOXEL) + 1, ceil((hi[3] - lo[3]) / VOXEL) + 1
    local plane = NX * NY

    -- the field at every sample
    local Fv = {}
    for iz = 0, NZ - 1 do
        local z = lo[3] + iz * VOXEL
        for iy = 0, NY - 1 do
            local y = lo[2] + iy * VOXEL
            local base = iz * plane + iy * NX
            for ix = 0, NX - 1 do
                Fv[base + ix] = Field(lo[1] + ix * VOXEL, y, z)
            end
        end
        if pause and iz % 3 == 0 then pause() end
    end

    -- one vertex in every cell the surface passes through
    local EDGES = { { 0, 1 }, { 2, 3 }, { 4, 5 }, { 6, 7 }, { 0, 2 }, { 1, 3 }, { 4, 6 }, { 5, 7 }, { 0, 4 }, { 1, 5 }, { 2, 6 }, { 3, 7 } }
    local OFF = { { 0, 0, 0 }, { 1, 0, 0 }, { 0, 1, 0 }, { 1, 1, 0 }, { 0, 0, 1 }, { 1, 0, 1 }, { 0, 1, 1 }, { 1, 1, 1 } }
    local vertex = {}
    for iz = 0, NZ - 2 do
        for iy = 0, NY - 2 do
            for ix = 0, NX - 2 do
                local base = iz * plane + iy * NX + ix
                local f = {
                    Fv[base], Fv[base + 1], Fv[base + NX], Fv[base + NX + 1],
                    Fv[base + plane], Fv[base + plane + 1], Fv[base + plane + NX], Fv[base + plane + NX + 1],
                }
                local inside = 0
                for c = 1, 8 do if f[c] < 0 then inside = inside + 1 end end
                if inside > 0 and inside < 8 then
                    local sx, sy, sz, n = 0, 0, 0, 0
                    for e = 1, 12 do
                        local a, b = EDGES[e][1] + 1, EDGES[e][2] + 1
                        local fa, fb = f[a], f[b]
                        if (fa < 0) ~= (fb < 0) then
                            local t = fa / (fa - fb)
                            local oa, ob = OFF[a], OFF[b]
                            sx = sx + oa[1] + (ob[1] - oa[1]) * t
                            sy = sy + oa[2] + (ob[2] - oa[2]) * t
                            sz = sz + oa[3] + (ob[3] - oa[3]) * t
                            n = n + 1
                        end
                    end
                    vertex[base] = { lo[1] + (ix + sx / n) * VOXEL, lo[2] + (iy + sy / n) * VOXEL, lo[3] + (iz + sz / n) * VOXEL }
                end
            end
        end
        if pause and iz % 4 == 0 then pause() end
    end

    -- light and paint a vertex once, when it is first needed
    local function Dress(v)
        local x, y, z = v[1], v[2], v[3]
        local e = 1.5
        local gx = Field(x + e, y, z) - Field(x - e, y, z)
        local gy = Field(x, y + e, z) - Field(x, y - e, z)
        local gz = Field(x, y, z + e) - Field(x, y, z - e)
        local l = sqrt(gx * gx + gy * gy + gz * gz)
        if l < 1e-6 then gx, gy, gz, l = 0, 0, 1, 1 end
        local nx, ny, nz = -gx / l, -gy / l, -gz / l                       -- into the corridor
        local open = -Field(x + nx * 7, y + ny * 7, z + nz * 7)
        local ao = max(0.35, min(1, open / 7)) ^ 1.4

        local qx, qy, qz = x + nx * 4, y + ny * 4, z + nz * 4
        local level = M.LevelAt(qz)
        local ci, cj = floor((qx - ox) / C), floor((qy - oy) / C)
        local isOpen = M.IsOpen(level, ci, cj)
        local axis = isOpen and M.Axis(level, ci, cj) or 2
        local zone = isOpen and M.ZoneAt(level, ci, cj) or ((level == 0 or level == 5) and M.ZONES[level] or "colon")
        if not isOpen and level >= 1 and level <= 4 then zone = M.ZONES[level] end

        local u, w
        local anx, any, anz = abs(nx), abs(ny), abs(nz)
        if axis == 0 and anx < 0.75 then u, w = x, (any > anz) and z or y                    -- along the corridor
        elseif axis == 1 and any < 0.75 then u, w = y, (anx > anz) and z or x
        elseif axis == 2 and anz < 0.75 then u, w = z, (anx > any) and y or x
        elseif anx >= any and anx >= anz then u, w = y, z                                    -- an end wall, a bend, a junction
        elseif any >= anz then u, w = x, z
        else u, w = x, y end

        local tint = TINT[zone] or TINT.jejunum
        local blotch = F.Noise(x / 26, y / 26, z / 26 + 3)
        local floorK = nz > 0.5 and 1 or (nz < -0.5 and 0.8 or 0.9)
        local k = ao * floorK * (0.78 + 0.4 * blotch)
        local shine = max(0, min(1, (F.Noise(x / 11, y / 11, z / 11 + 9) - 0.42) * 2.4)) * (0.35 + 0.65 * ao)
        v.out = {
            x = x, y = y, z = z, u = u / 46, v = w / 46,
            r = min(255, tint[1] * k), g = min(255, tint[2] * k * (0.9 + 0.1 * ao)), b = min(255, tint[3] * k * 0.96),
            shine = shine, wall = WALL[zone] or "ileum",
        }
    end

    local out = {}
    local function Quad(a, b, c, d)
        if not (a and b and c and d) then return end
        for _, v in ipairs({ a, b, c, d }) do if not v.out then Dress(v) end end
        local wall = a.out.wall
        local list = out[wall]
        if not list then list = {} out[wall] = list end
        list[#list + 1] = a.out list[#list + 1] = b.out list[#list + 1] = c.out
        list[#list + 1] = a.out list[#list + 1] = c.out list[#list + 1] = d.out
    end

    -- a quad across every edge the surface cuts
    for iz = 1, NZ - 2 do
        for iy = 1, NY - 2 do
            for ix = 1, NX - 2 do
                local base = iz * plane + iy * NX + ix
                local f0 = Fv[base]
                local inside = f0 < 0
                if (Fv[base + 1] < 0) ~= inside and ix < NX - 1 then                       -- along x
                    Quad(vertex[base - NX - plane], vertex[base - plane], vertex[base], vertex[base - NX])
                end
                if (Fv[base + NX] < 0) ~= inside then                                      -- along y
                    Quad(vertex[base - 1 - plane], vertex[base - 1], vertex[base], vertex[base - plane])
                end
                if (Fv[base + plane] < 0) ~= inside then                                   -- along z
                    Quad(vertex[base - 1 - NX], vertex[base - NX], vertex[base], vertex[base - 1])
                end
            end
        end
        if pause and iz % 4 == 0 then pause() end
    end
    return out
end

-- ------------------------------------------------------------------ doing it a little at a time

--- start it (once); then call X.Pump every frame until X.Done is set
function X.Start()
    if X.Co or X.Done then return end
    X.Co = coroutine.create(function()
        return X.Generate(function() coroutine.yield() end)
    end)
end

function X.Pump(seconds)
    if X.Done or not X.Co then return X.Done end
    local stop = SysTime() + seconds
    repeat
        local ok, result = coroutine.resume(X.Co)
        if not ok then ErrorNoHalt("[Juniper] could not build her intestines: " .. tostring(result) .. "\n") X.Co = nil X.Done = {} return X.Done end
        if coroutine.status(X.Co) == "dead" then
            X.Triangles = result
            X.Co = nil
            X.Baked = {}
            for wall, tris in pairs(result) do X.Baked[wall] = TBMG_FLESH.Bake(tris, wall) end
            X.Done = X.Baked
            return X.Done
        end
    until SysTime() >= stop
end
