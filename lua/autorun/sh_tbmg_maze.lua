--[[===========================================================================
    The long way through Juniper, laid out like the real thing: ONE winding tube
    from the stomach to the way out. No branches and no dead ends: it only ever
    goes one way, A to B. Everything here is plain data, built the same way on the
    server (which walls it in) and on every client (which paints it), from one
    fixed seed.

    Six floors, top to bottom:
      0  the large intestine across the top (transverse colon)
      1  small intestine, first coils (duodenum)      you come in here, from the stomach
      2  small intestine (jejunum)
      3  small intestine (jejunum)
      4  small intestine (ileum), ending at the valve into the cecum
      5  the sigmoid colon's winding, and the way out
    Between floors you are carried by peristalsis: down a short shaft between the
    small intestine floors, then up the long right side (ascending colon) to the
    top, and down the long left side (descending colon) to the bottom.
    Each floor is one long coil (a random loop through the whole floor that it
    follows for most of the way), so it twists and doubles back past itself but
    never branches. Cells are 32 units: a visitor is a fifth of a person.
===========================================================================--]]

if SERVER then AddCSLuaFile() end

TBMG_MAZE = TBMG_MAZE or {}
local M = TBMG_MAZE

M.CELL, M.W, M.D, M.LEVELS = 32, 21, 13, 6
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

-- the coils live on a lattice of 8 x 6 nodes: node (a, b) is the cell (3 + 2a, 1 + 2b), with a wall cell between neighbours
local NW, ND = 8, 6
local function NodeCell(a, b) return 3 + 2 * a, 1 + 2 * b end

--- a random loop that passes through every node of the lattice once (walked round a random tree), as a list of {a, b}
local function Loop()
    local CW, CD = NW / 2, ND / 2
    local east, south, seen = {}, {}, {}
    local function C(x, y) return x + y * CW end
    local stack = { { Rand(CW) - 1, Rand(CD) - 1 } }
    seen[C(stack[1][1], stack[1][2])] = true
    while #stack > 0 do
        local at = stack[#stack]
        local opts = {}
        for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
            local x, y = at[1] + d[1], at[2] + d[2]
            if x >= 0 and x < CW and y >= 0 and y < CD and not seen[C(x, y)] then opts[#opts + 1] = { x, y, d } end
        end
        if #opts == 0 then
            stack[#stack] = nil
        else
            local o = opts[Rand(#opts)]
            seen[C(o[1], o[2])] = true
            if o[3][1] == 1 then east[C(at[1], at[2])] = true
            elseif o[3][1] == -1 then east[C(o[1], o[2])] = true
            elseif o[3][2] == 1 then south[C(at[1], at[2])] = true
            else south[C(o[1], o[2])] = true end
            stack[#stack + 1] = { o[1], o[2] }
        end
    end
    -- the loop is the outline of that tree, drawn on a lattice twice as fine
    local adj = {}
    local function Id(x, y) return x + y * NW end
    local function Link(x1, y1, x2, y2)
        local a, b = Id(x1, y1), Id(x2, y2)
        adj[a] = adj[a] or {}
        adj[b] = adj[b] or {}
        adj[a][#adj[a] + 1] = b
        adj[b][#adj[b] + 1] = a
    end
    for cy = 0, CD - 1 do
        for cx = 0, CW - 1 do
            local x0, y0 = cx * 2, cy * 2
            local northTree = cy > 0 and south[C(cx, cy - 1)]
            local westTree = cx > 0 and east[C(cx - 1, cy)]
            if not northTree then Link(x0, y0, x0 + 1, y0) end
            if not south[C(cx, cy)] then Link(x0, y0 + 1, x0 + 1, y0 + 1) end
            if not westTree then Link(x0, y0, x0, y0 + 1) end
            if not east[C(cx, cy)] then Link(x0 + 1, y0, x0 + 1, y0 + 1) end
            if east[C(cx, cy)] then
                Link(x0 + 1, y0, x0 + 2, y0)
                Link(x0 + 1, y0 + 1, x0 + 2, y0 + 1)
            end
            if south[C(cx, cy)] then
                Link(x0, y0 + 1, x0, y0 + 2)
                Link(x0 + 1, y0 + 1, x0 + 1, y0 + 2)
            end
        end
    end
    local out, prev, at = {}, nil, 0
    repeat
        out[#out + 1] = { at % NW, math.floor(at / NW) }
        local nxt = adj[at][1] ~= prev and adj[at][1] or adj[at][2]
        prev, at = at, nxt
    until at == 0 or #out > NW * ND
    return out
end

--- Follow a loop from node `from` for between `lo` and `hi` nodes and stop where `ok(a, b)` allows: the winding path from A to B.
--- Returns the list of nodes, or nil.
local function Coil(from, ok, lo, hi)
    for _ = 1, 60 do
        local loop = Loop()
        if #loop == NW * ND then
            local at
            for n, node in ipairs(loop) do if node[1] == from[1] and node[2] == from[2] then at = n end end
            local dirs = Rand(2) == 1 and { 1, -1 } or { -1, 1 }
            for _, dir in ipairs(dirs) do
                local options = {}
                for len = lo, hi do
                    local node = loop[(at - 1 + dir * len) % #loop + 1]
                    if ok(node[1], node[2]) then options[#options + 1] = len end
                end
                if #options > 0 then
                    local len = options[Rand(#options)]
                    local path = {}
                    for k = 0, len do path[#path + 1] = loop[(at - 1 + dir * k) % #loop + 1] end
                    return path
                end
            end
        end
    end
end

--- open the cells of a coil (and the passages between its nodes)
local function Lay(open, path)
    for n, node in ipairs(path) do
        local i, j = NodeCell(node[1], node[2])
        Dig(open, i, j)
        if n > 1 then
            local pi, pj = NodeCell(path[n - 1][1], path[n - 1][2])
            Dig(open, (i + pi) / 2, (j + pj) / 2)
        end
    end
end

local function Build()
    local levels = {}
    for k = 0, M.LEVELS - 1 do levels[k] = {} end
    local lifts = {}
    seed = 20260614

    local function Any() return true end
    local start = { 0, 3 }                                    -- where you arrive from the stomach
    local entry = { start[1], start[2] }
    local ends = {}
    local coils = {}
    -- floors 1-3: a long coil, then down a short shaft to the next floor
    for k = 1, 3 do
        local path = Coil(start, Any, 34, 44)
        coils[k] = path
        Lay(levels[k], path)
        local e = path[#path]
        local i, j = NodeCell(e[1], e[2])
        lifts[#lifts + 1] = { from = { k, i, j }, to = { k + 1, i, j } }
        start = { e[1], e[2] }
    end
    -- floor 4: ends on the right-hand edge, at the valve and the foot of the long shaft up the right side
    local path4 = Coil(start, function(a) return a == NW - 1 end, 20, 46)
    coils[4] = path4
    Lay(levels[4], path4)
    local e4 = path4[#path4]
    local ri, rj = NodeCell(e4[1], e4[2])
    Dig(levels[4], ri + 1, rj)
    Dig(levels[4], ri + 2, rj)
    lifts[#lifts + 1] = { from = { 4, ri + 2, rj }, to = { 0, ri + 2, rj } }

    -- floor 0: in at the right, across the top, out at the left to the long shaft down the left side
    local s0 = { e4[1], e4[2] }
    Dig(levels[0], ri + 2, rj)
    Dig(levels[0], ri + 1, rj)
    local path0 = Coil(s0, function(a) return a == 0 end, 20, 46)
    coils[0] = path0
    Lay(levels[0], path0)
    local e0 = path0[#path0]
    local li, lj = NodeCell(e0[1], e0[2])
    Dig(levels[0], li - 1, lj)
    Dig(levels[0], li - 2, lj)
    lifts[#lifts + 1] = { from = { 0, li - 2, lj }, to = { 5, li - 2, lj } }

    -- floor 5: the sigmoid's winding, and the way out
    Dig(levels[5], li - 2, lj)
    Dig(levels[5], li - 1, lj)
    local path5 = Coil({ e0[1], e0[2] }, Any, 26, 40)
    coils[5] = path5
    Lay(levels[5], path5)
    local e5 = path5[#path5]
    local xi, xj = NodeCell(e5[1], e5[2])

    M.Open = levels
    M.Lifts = lifts
    M.Coils = coils
    M.Start = { level = 1, i = NodeCell(entry[1], entry[2]), j = select(2, NodeCell(entry[1], entry[2])) }
    M.Exit = { level = 5, i = xi, j = xj }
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
    if level == 5 and M.Exit and math.abs(i - M.Exit.i) + math.abs(j - M.Exit.j) <= 8 then return "rectum" end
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
