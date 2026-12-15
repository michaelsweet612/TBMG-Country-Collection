--[[===========================================================================
    The long way through Juniper, laid out like the real thing. Everything here
    is plain data, built the same way on the server (which walls it in) and on
    every client (which paints it), from one fixed seed.

    Six floors, top to bottom:
      0  the large intestine across the top (transverse colon, with its pouches)
      1  small intestine, first loops (duodenum)      you come in here, from the stomach
      2  small intestine (jejunum)
      3  small intestine (jejunum)
      4  small intestine (ileum), ending at the valve into the cecum
      5  the sigmoid colon's S bends, and the way out
    Between floors you are carried by peristalsis: up the long right side
    (ascending colon) to the top, then down the left (descending colon) to the
    bottom. The small intestine floors are real mazes: one way through, lots of
    dead ends. Cells are 32 units: a visitor is a fifth of a person.
===========================================================================--]]

if SERVER then AddCSLuaFile() end

TBMG_MAZE = TBMG_MAZE or {}
local M = TBMG_MAZE

M.CELL, M.W, M.D, M.LEVELS = 32, 17, 13, 6
M.HEIGHT = 34                                   -- open height of a corridor
M.PITCH  = 56                                   -- floor to floor
M.SLAB   = 22                                   -- what is between two floors
M.ORIGIN = Vector(0, -208, -430)                -- corner of the grid; z is the floor of floor 0
M.ZONES  = { [0] = "colon", "duodenum", "jejunum", "jejunum", "ileum", "sigmoid" }

local seed
local function Rand(n)
    seed = (seed * 16807) % 2147483647
    return seed % n + 1
end

local function Cell(i, j) return i + j * M.W end

local function Dig(open, i, j) open[Cell(i, j)] = true end

--- open every cell on the straight lines of a polyline given as { {i, j}, {i, j}, ... }
local function Trail(open, points)
    for n = 1, #points - 1 do
        local a, b = points[n], points[n + 1]
        local di, dj = (b[1] > a[1] and 1) or (b[1] < a[1] and -1) or 0, (b[2] > a[2] and 1) or (b[2] < a[2] and -1) or 0
        local i, j = a[1], a[2]
        Dig(open, i, j)
        while i ~= b[1] or j ~= b[2] do
            i, j = i + di, j + dj
            Dig(open, i, j)
        end
    end
end

--- a perfect maze over the lattice of nodes (odd cells), from a node; returns depth and parent of every node reached
local function Carve(open, from, blocked)
    local NW, ND = (M.W - 1) / 2, (M.D - 1) / 2
    local depth, parent = {}, {}
    local function Key(a, b) return a + b * NW end
    local stack = { from }
    depth[Key(from[1], from[2])] = 0
    Dig(open, from[1] * 2 + 1, from[2] * 2 + 1)
    while #stack > 0 do
        local at = stack[#stack]
        local options = {}
        for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
            local a, b = at[1] + d[1], at[2] + d[2]
            if a >= 0 and a < NW and b >= 0 and b < ND and not depth[Key(a, b)] and not blocked[Key(a, b)] then
                options[#options + 1] = { a, b, d }
            end
        end
        if #options == 0 then
            stack[#stack] = nil
        else
            local o = options[Rand(#options)]
            Dig(open, at[1] * 2 + 1 + o[3][1], at[2] * 2 + 1 + o[3][2])
            Dig(open, o[1] * 2 + 1, o[2] * 2 + 1)
            depth[Key(o[1], o[2])] = depth[Key(at[1], at[2])] + 1
            parent[Key(o[1], o[2])] = at
            stack[#stack + 1] = { o[1], o[2] }
        end
    end
    return depth, NW
end

local function Farthest(depth, NW)
    local best, node = -1, nil
    for key, d in pairs(depth) do
        if d > best or (d == best and key < node) then best, node = d, key end
    end
    return node % NW, math.floor(node / NW), best
end

local function Build()
    local W, D = M.W, M.D
    local NW = (W - 1) / 2
    local levels = {}
    for k = 0, M.LEVELS - 1 do levels[k] = {} end
    local lifts = {}
    local ASC, DESC = { 7, 5 }, { 0, 0 }                     -- nodes the two long shafts pass through
    local blocked = {}
    blocked[DESC[1] + DESC[2] * NW] = true
    blocked[ASC[1] + ASC[2] * NW] = true

    seed = 20260612
    local start = { 0, 3 }                                    -- node where you arrive from the stomach
    local entry = { start[1], start[2] }
    local lengths = {}
    for k = 1, 4 do
        local open, depth, tries
        for attempt = 1, 40 do
            open = {}
            local mask = {}
            for key in pairs(blocked) do mask[key] = true end
            if k == 4 then mask[ASC[1] + ASC[2] * NW] = nil end    -- the way out of this floor
            depth = Carve(open, start, mask)
            tries = attempt
            if k == 4 then
                if (depth[ASC[1] + ASC[2] * NW] or 0) >= 24 then break end
            else
                local _, _, best = Farthest(depth, NW)
                if best >= 24 then break end
            end
        end
        levels[k] = open
        local a, b, len
        if k == 4 then a, b, len = ASC[1], ASC[2], depth[ASC[1] + ASC[2] * NW]
        else a, b, len = Farthest(depth, NW) end
        lengths[k] = len
        if k < 4 then
            lifts[#lifts + 1] = { from = { k, a * 2 + 1, b * 2 + 1 }, to = { k + 1, a * 2 + 1, b * 2 + 1 } }
            start = { a, b }
        else
            lifts[#lifts + 1] = { from = { 4, a * 2 + 1, b * 2 + 1 }, to = { 0, a * 2 + 1, b * 2 + 1 } }
        end
    end

    -- floor 0: across the top and down the left, with a pouch every other step
    local top = levels[0]
    Trail(top, { { 15, 11 }, { 1, 11 }, { 1, 1 } })
    for _, i in ipairs({ 3, 5, 9, 11, 13 }) do Dig(top, i, 10) end
    for _, j in ipairs({ 3, 5, 7, 9 }) do Dig(top, 2, j) end
    lifts[#lifts + 1] = { from = { 0, 1, 1 }, to = { 5, 1, 1 } }

    -- floor 5: the sigmoid's S bends, then the end
    Trail(levels[5], { { 1, 1 }, { 13, 1 }, { 13, 5 }, { 3, 5 }, { 3, 9 }, { 15, 9 } })

    M.Open = levels
    M.Lifts = lifts
    M.Start = { level = 1, i = entry[1] * 2 + 1, j = entry[2] * 2 + 1 }
    M.Exit = { level = 5, i = 15, j = 9 }
    M.PathNodes = lengths
end
Build()

-- ------------------------------------------------------------------ places

function M.FloorZ(level) return M.ORIGIN.z - level * M.PITCH end

function M.IsOpen(level, i, j)
    if i < 0 or j < 0 or i >= M.W or j >= M.D or level < 0 or level >= M.LEVELS then return false end
    return M.Open[level][Cell(i, j)] == true
end

--- the middle of a cell, on its floor, in the tour's own space
function M.Center(level, i, j)
    return Vector(M.ORIGIN.x + (i + 0.5) * M.CELL, M.ORIGIN.y + (j + 0.5) * M.CELL, M.FloorZ(level))
end

--- which floor a height belongs to
function M.LevelAt(z)
    return math.floor((M.FloorZ(0) + M.PITCH - z) / M.PITCH)
end

function M.CellAt(x, y)
    return math.floor((x - M.ORIGIN.x) / M.CELL), math.floor((y - M.ORIGIN.y) / M.CELL)
end

--- 0 runs along x, 1 along y, 3 a bend or a junction
function M.Axis(level, i, j)
    local x = M.IsOpen(level, i - 1, j) or M.IsOpen(level, i + 1, j)
    local y = M.IsOpen(level, i, j - 1) or M.IsOpen(level, i, j + 1)
    if x and not y then return 0 end
    if y and not x then return 1 end
    return 3
end

function M.ZoneAt(level, i, j)
    if level == 5 and i >= 12 and j >= 9 then return "rectum" end
    if level == 4 then
        local a = M.Lifts[4]
        if a and math.abs(i - a.from[2]) + math.abs(j - a.from[3]) <= 5 then return "cecum" end
    end
    return M.ZONES[level]
end

--- every lift from this floor, if any
function M.LiftAt(level, i, j)
    for _, l in ipairs(M.Lifts) do
        if l.from[1] == level and l.from[2] == i and l.from[3] == j then return l end
    end
end

-- ------------------------------------------------------------------ walls

--- boxes { mins, maxs } that keep a visitor in: floor and ceiling slabs, and the solid cells merged into blocks
function M.Boxes()
    if M.Walls then return M.Walls end
    local out = {}
    local W, D, C = M.W, M.D, M.CELL
    local o = M.ORIGIN
    for k = 0, M.LEVELS - 1 do
        local z = M.FloorZ(k)
        out[#out + 1] = { Vector(o.x - 8, o.y - 8, z - M.SLAB), Vector(o.x + W * C + 8, o.y + D * C + 8, z) }
        local done = {}
        for j = 0, D - 1 do
            for i = 0, W - 1 do
                if not M.IsOpen(k, i, j) and not done[Cell(i, j)] then
                    local i2 = i
                    while i2 + 1 < W and not M.IsOpen(k, i2 + 1, j) and not done[Cell(i2 + 1, j)] do i2 = i2 + 1 end
                    local j2 = j
                    local ok = true
                    while ok and j2 + 1 < D do
                        for a = i, i2 do
                            if M.IsOpen(k, a, j2 + 1) or done[Cell(a, j2 + 1)] then ok = false break end
                        end
                        if ok then j2 = j2 + 1 end
                    end
                    for b = j, j2 do for a = i, i2 do done[Cell(a, b)] = true end end
                    out[#out + 1] = { Vector(o.x + i * C, o.y + j * C, z), Vector(o.x + (i2 + 1) * C, o.y + (j2 + 1) * C, z + M.HEIGHT) }
                end
            end
        end
    end
    local z0 = M.FloorZ(0)
    out[#out + 1] = { Vector(o.x - 8, o.y - 8, z0 + M.HEIGHT), Vector(o.x + W * C + 8, o.y + D * C + 8, z0 + M.PITCH) }
    M.Walls = out
    return out
end
