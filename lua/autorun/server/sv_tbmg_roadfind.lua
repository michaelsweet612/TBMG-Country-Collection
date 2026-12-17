--[[===========================================================================
    Finds the roads of a map by itself, so the cars can drive them.

    1. Reads the map file and keeps the flat surfaces that look like road
       (asphalt, street, pavement, cobbles; never sidewalks or roofs).
    2. Paints them on a grid and thins that down to the middle line of each road.
    3. Lays a lane along the RIGHT side of that line for each direction.
    4. Joins the lanes at every junction, and turns them round at dead ends.

    The result is used by sv_tbmg_roads.lua.
===========================================================================--]]

if not SERVER then return end

TBMG_ROADFIND = TBMG_ROADFIND or {}
local F = TBMG_ROADFIND

local CELL = 32                  -- grid square, in map units
local STEP_UP = 40               -- squares this close in height are the same road (ramps), else one is above the other
local floor, sqrt, abs, max, min = math.floor, math.sqrt, math.abs, math.max, math.min
local byte, sub = string.byte, string.sub

local ROAD = { "road", "asphalt", "street", "highway", "pavement", "tarmac", "blacktop", "freeway", "cobble", "stonefloor006a" }
local NOT_ROAD = { "sidewalk", "roof", "ceiling", "wall", "curb", "kerb", "tools/" }

function F.IsRoadName(name)
    name = string.lower(name)
    for _, k in ipairs(NOT_ROAD) do if string.find(name, k, 1, true) then return false end end
    for _, k in ipairs(ROAD) do if string.find(name, k, 1, true) then return true end end
    return false
end

-- ============================================================================
-- READING THE MAP FILE
-- ============================================================================

local function u16(s, o) local a, b = byte(s, o + 1, o + 2) return a + b * 256 end
local function i16(s, o) local v = u16(s, o) return v >= 32768 and v - 65536 or v end
local function i32(s, o)
    local a, b, c, d = byte(s, o + 1, o + 4)
    local v = a + b * 256 + c * 65536 + d * 16777216
    return v >= 2147483648 and v - 4294967296 or v
end
local function f32(s, o)
    local a, b, c, d = byte(s, o + 1, o + 4)
    local sign = d >= 128 and -1 or 1
    local e = (d % 128) * 2 + floor(c / 128)
    local m = (c % 128) * 65536 + b * 256 + a
    if e == 0 then return sign * m * 2 ^ -149 end
    if e == 255 then return 0 end
    return sign * (1 + m / 8388608) * 2 ^ (e - 127)
end

local function le(v, n)
    local out = {}
    for i = 1, n do out[i] = string.char(v % 256) v = floor(v / 256) end
    return table.concat(out)
end

--- the flat road polygons of the map: { { x1, y1, x2, y2, ..., z = height }, ... }
function F.ReadRoadFaces(map)
    local f = file.Open("maps/" .. map .. ".bsp", "rb", "GAME")
    if not f then return nil, "map file not readable" end
    local head = f:Read(8 + 64 * 16)
    if not head or sub(head, 1, 4) ~= "VBSP" then f:Close() return nil, "not a map file" end

    local function lump(i)
        local at = 8 + i * 16
        local off, len = i32(head, at), i32(head, at + 4)
        if len <= 0 then return "" end
        f:Seek(off)
        local data = f:Read(len)
        if data and sub(data, 1, 4) == "LZMA" then            -- some maps are packed tight
            local size, packed = i32(data, 4), i32(data, 8)
            data = util.Decompress(sub(data, 13, 17) .. le(size, 8) .. sub(data, 18, 17 + packed))
        end
        return data or ""
    end

    local planes, texdata, verts, texinfo = lump(1), lump(2), lump(3), lump(6)
    local faces, edges, surfedges, models = lump(7), lump(12), lump(13), lump(14)
    local strdata, strtab = lump(43), lump(44)
    f:Close()
    if #faces == 0 or #models < 48 then return nil, "no faces" end

    local roadTex, fast = {}, {}
    local function isRoad(ti)
        local known = roadTex[ti]
        if known == nil then
            local td = i32(texinfo, ti * 72 + 68)
            local nameId = i32(texdata, td * 32 + 12)
            local at = i32(strtab, nameId * 4)
            local stop = string.find(strdata, "\0", at + 1, true)
            local name = sub(strdata, at + 1, (stop or at + 1) - 1)
            known = F.IsRoadName(name)
            name = string.lower(name)
            fast[ti] = string.find(name, "highway", 1, true) ~= nil or string.find(name, "freeway", 1, true) ~= nil
            roadTex[ti] = known
        end
        return known
    end

    local out = {}
    local first, count = i32(models, 40), i32(models, 44)      -- the world itself, not doors and the like
    for fi = first, first + count - 1 do
        local o = fi * 56
        local ti = i16(faces, o + 10)
        if ti >= 0 and isRoad(ti) then
            local plane, side = u16(faces, o), byte(faces, o + 2 + 1)
            local nz = f32(planes, plane * 20 + 8) * (side ~= 0 and -1 or 1)
            if nz > 0.85 then
                local firstEdge, n = i32(faces, o + 4), i16(faces, o + 8)
                local poly, z = {}, 0
                for k = firstEdge, firstEdge + n - 1 do
                    local e = i32(surfedges, k * 4)
                    local v = u16(edges, abs(e) * 4 + (e >= 0 and 0 or 2))
                    poly[#poly + 1] = f32(verts, v * 12)
                    poly[#poly + 1] = f32(verts, v * 12 + 4)
                    z = z + f32(verts, v * 12 + 8)
                end
                if n >= 3 then
                    poly.hw = fast[ti]
                    poly.z = z / n
                    local pz = f32(planes, plane * 20 + 8)
                    poly.sx, poly.sy = -f32(planes, plane * 20) / pz, -f32(planes, plane * 20 + 4) / pz     -- rise per unit east / north
                    poly.base = f32(planes, plane * 20 + 12) / pz
                    out[#out + 1] = poly
                end
            end
        end
    end
    return out
end

-- ============================================================================
-- THE GRID
--   One entry per road square. A bridge over a road gives two entries in the same place, which are
--   not neighbours; a ramp's squares are, step by step.
-- ============================================================================

local function Inside(poly, x, y)
    local inside, n = false, #poly
    local jx, jy = poly[n - 1], poly[n]
    for i = 1, n, 2 do
        local ix, iy = poly[i], poly[i + 1]
        if (iy > y) ~= (jy > y) and x < (jx - ix) * (y - iy) / (jy - iy) + ix then inside = not inside end
        jx, jy = ix, iy
    end
    return inside
end

-- the eight ways, clockwise from north
local DX = { 0, 1, 1, 1, 0, -1, -1, -1 }
local DY = { 1, 1, 0, -1, -1, -1, 0, 1 }

--- returns the grid: x, y, z of every square and nb[(k - 1) * 8 + dir] = the square that way (or false)
local function Paint(polys)
    local at, gx, gy, gz, fast = {}, {}, {}, {}, {}
    local count = 0
    for _, p in ipairs(polys) do
        local x0, x1, y0, y1 = 1e9, -1e9, 1e9, -1e9
        for i = 1, #p, 2 do
            x0, x1 = min(x0, p[i]), max(x1, p[i])
            y0, y1 = min(y0, p[i + 1]), max(y1, p[i + 1])
        end
        for ix = floor(x0 / CELL), floor(x1 / CELL) do
            for iy = floor(y0 / CELL), floor(y1 / CELL) do
                local x, y = (ix + 0.5) * CELL, (iy + 0.5) * CELL
                if Inside(p, x, y) then
                    local z = p.base and (p.base + p.sx * x + p.sy * y) or p.z
                    local key = (ix + 2048) + (iy + 2048) * 4096
                    local here = at[key]
                    if not here then here = {} at[key] = here end
                    local same
                    for _, k in ipairs(here) do if abs(gz[k] - z) <= 24 then same = k break end end
                    if not same then
                        count = count + 1
                        here[#here + 1] = count
                        gx[count], gy[count], gz[count] = ix, iy, z
                        same = count
                    end
                    if p.hw then fast[same] = true end
                end
            end
        end
    end
    local nb = {}
    for k = 1, count do
        for d = 1, 8 do
            local here = at[(gx[k] + DX[d] + 2048) + (gy[k] + DY[d] + 2048) * 4096]
            local best, gap = false, STEP_UP
            if here then
                for _, n in ipairs(here) do
                    local g = abs(gz[n] - gz[k])
                    if g <= gap then best, gap = n, g end
                end
            end
            nb[(k - 1) * 8 + d] = best
        end
    end
    local grid = { count = count, x = {}, y = {}, z = gz, nb = nb, fast = fast }
    for k = 1, count do grid.x[k], grid.y[k] = (gx[k] + 0.5) * CELL, (gy[k] + 0.5) * CELL end
    return grid
end

local function N(grid, k, d) return grid.nb[(k - 1) * 8 + d] end

--- the squares of patches big enough to be road (not a doorstep or a bit of roof)
local function Patches(grid, atLeast)
    local seen, keep = {}, {}
    for start = 1, grid.count do
        if not seen[start] then
            local list, i = { start }, 1
            seen[start] = true
            while list[i] do
                local k = list[i]
                i = i + 1
                for d = 1, 8 do
                    local n = N(grid, k, d)
                    if n and not seen[n] then seen[n] = true list[#list + 1] = n end
                end
            end
            if #list >= atLeast then for _, k in ipairs(list) do keep[#keep + 1] = k end end
        end
    end
    return keep
end

--- how many squares each square is from the edge of the road
local function EdgeDistance(grid, cells)
    local dist, list = {}, {}
    for _, k in ipairs(cells) do
        if not (N(grid, k, 1) and N(grid, k, 3) and N(grid, k, 5) and N(grid, k, 7)) then
            dist[k] = 1
            list[#list + 1] = k
        end
    end
    local i = 1
    while list[i] do
        local k = list[i]
        i = i + 1
        for d = 1, 8 do
            local n = N(grid, k, d)
            if n and not dist[n] then dist[n] = dist[k] + 1 list[#list + 1] = n end
        end
    end
    return dist
end

--- wear the road down to a one square wide middle line (Zhang-Suen thinning)
local function Thin(grid, cells)
    local on, live, nb = {}, {}, grid.nb
    for _, k in ipairs(cells) do on[k] = true live[#live + 1] = k end
    local changed = true
    while changed do
        changed = false
        for step = 1, 2 do
            local gone = {}
            for _, k in ipairs(live) do
                if on[k] then
                    local at = (k - 1) * 8
                    local p2, p3, p4, p5 = on[nb[at + 1]], on[nb[at + 2]], on[nb[at + 3]], on[nb[at + 4]]
                    local p6, p7, p8, p9 = on[nb[at + 5]], on[nb[at + 6]], on[nb[at + 7]], on[nb[at + 8]]
                    local b = (p2 and 1 or 0) + (p3 and 1 or 0) + (p4 and 1 or 0) + (p5 and 1 or 0)
                        + (p6 and 1 or 0) + (p7 and 1 or 0) + (p8 and 1 or 0) + (p9 and 1 or 0)
                    if b >= 2 and b <= 6 then
                        local a = ((not p2 and p3) and 1 or 0) + ((not p3 and p4) and 1 or 0) + ((not p4 and p5) and 1 or 0)
                            + ((not p5 and p6) and 1 or 0) + ((not p6 and p7) and 1 or 0) + ((not p7 and p8) and 1 or 0)
                            + ((not p8 and p9) and 1 or 0) + ((not p9 and p2) and 1 or 0)
                        if a == 1 then
                            if step == 1 then
                                if not (p2 and p4 and p6) and not (p4 and p6 and p8) then gone[#gone + 1] = k end
                            elseif not (p2 and p4 and p8) and not (p2 and p6 and p8) then
                                gone[#gone + 1] = k
                            end
                        end
                    end
                end
            end
            for _, k in ipairs(gone) do on[k] = nil changed = true end
        end
        local left = {}
        for _, k in ipairs(live) do if on[k] then left[#left + 1] = k end end
        live = left
    end
    return on, live
end

--- How many separate arms leave a square of the middle line
local function Arms(grid, on, k)
    local n, prev = 0, on[N(grid, k, 8)]
    for d = 1, 8 do
        local cur = on[N(grid, k, d)]
        if cur and not prev then n = n + 1 end
        prev = cur
    end
    return n
end

-- ============================================================================
-- THE MIDDLE LINE AS JUNCTIONS AND STRETCHES
-- ============================================================================

local function Graph(grid, on, cells)
    local nodes, nodeOf = {}, {}
    local function NewNode(members)
        local node = { x = 0, y = 0, cells = members, edges = {} }
        for _, k in ipairs(members) do
            node.x, node.y, nodeOf[k] = node.x + grid.x[k], node.y + grid.y[k], node
        end
        node.x, node.y = node.x / #members, node.y / #members
        nodes[#nodes + 1] = node
        return node
    end

    -- junctions (three arms or more) and ends
    for _, k in ipairs(cells) do
        if not nodeOf[k] then
            local arms = Arms(grid, on, k)
            if arms >= 3 then
                local list, i, mine = { k }, 1, { [k] = true }
                while list[i] do
                    for d = 1, 8 do
                        local n = N(grid, list[i], d)
                        if n and on[n] and not mine[n] and not nodeOf[n] and Arms(grid, on, n) >= 3 then
                            mine[n] = true
                            list[#list + 1] = n
                        end
                    end
                    i = i + 1
                end
                NewNode(list)
            elseif arms == 1 then
                local count = 0
                for d = 1, 8 do if on[N(grid, k, d)] then count = count + 1 end end
                if count <= 2 then NewNode({ k }) end
            end
        end
    end

    local edges, walked = {}, {}
    local ORDER = { 1, 3, 5, 7, 2, 4, 6, 8 }                    -- straight neighbours first
    local function Walk(node, from, first)
        local path, prev, k = { from }, from, first
        while k and not nodeOf[k] and not walked[k] do
            walked[k] = true
            path[#path + 1] = k
            local nextK
            for d = 1, 8 do                                     -- reaching a junction comes first
                local n = N(grid, k, d)
                if n and on[n] and n ~= prev and nodeOf[n] and not (nodeOf[n] == node and #path < 4) then nextK = n break end
            end
            if not nextK then
                for _, d in ipairs(ORDER) do
                    local n = N(grid, k, d)
                    if n and on[n] and n ~= prev and not walked[n] and not nodeOf[n] then nextK = n break end
                end
            end
            prev, k = k, nextK
        end
        if not (k and nodeOf[k]) then
            if #path < 3 then return end
            k = path[#path]
            NewNode({ k })
            path[#path] = nil
        end
        path[#path + 1] = k
        local edge = { a = node, b = nodeOf[k], path = path }
        edges[#edges + 1] = edge
        node.edges[#node.edges + 1] = edge
        if edge.b ~= node then edge.b.edges[#edge.b.edges + 1] = edge else node.edges[#node.edges + 1] = edge end
    end

    local function From(node)
        for _, k in ipairs(node.cells) do
            for d = 1, 8 do
                local n = N(grid, k, d)
                if n and on[n] and not nodeOf[n] and not walked[n] then Walk(node, k, n) end
            end
        end
    end
    local i = 1
    while nodes[i] do From(nodes[i]) i = i + 1 end

    -- ring roads with no junction at all
    for _, k in ipairs(cells) do
        if not walked[k] and not nodeOf[k] and Arms(grid, on, k) == 2 then
            local node = NewNode({ k })
            From(node)
        end
    end
    return nodes, edges
end

--- is this stretch of the middle line mostly highway?
local function Fast(grid, path)
    local n = 0
    for _, k in ipairs(path) do if grid.fast[k] then n = n + 1 end end
    return n > #path * 0.5
end

local function Length(grid, path)
    local len = 0
    for i = 2, #path do
        local dx, dy = grid.x[path[i]] - grid.x[path[i - 1]], grid.y[path[i]] - grid.y[path[i - 1]]
        len = len + sqrt(dx * dx + dy * dy)
    end
    return len
end

local function HalfWidth(path, dist)
    local list = {}
    for i = 1, #path do list[#list + 1] = dist[path[i]] or 1 end
    table.sort(list)
    return (list[floor(#list / 2) + 1] - 0.5) * CELL
end

--- drop the whiskers thinning leaves at corners, and make one junction of junctions that sit together
local function Tidy(grid, nodes, edges, dist)
    local function degree(n)
        local c = 0
        for _, e in ipairs(n.edges) do if not e.dead then c = c + 1 end end
        return c
    end
    for _, e in ipairs(edges) do
        e.len, e.w = Length(grid, e.path), HalfWidth(e.path, dist)
    end
    local function reach(n)                              -- how big the junction is: its widest road
        local w = 0
        for _, e in ipairs(n.edges) do if not e.dead then w = max(w, e.w) end end
        return w
    end
    for _, e in ipairs(edges) do                         -- whiskers
        local da, db = degree(e.a), degree(e.b)
        local tip, joint = nil, nil
        if da == 1 and db >= 3 then tip, joint = e.a, e.b elseif db == 1 and da >= 3 then tip, joint = e.b, e.a end
        if tip and e.len < reach(joint) * 1.7 + 80 then e.dead = true end
    end

    local parent = {}
    local function root(n) while parent[n] do n = parent[n] end return n end
    for _, e in ipairs(edges) do
        if not e.dead and e.a ~= e.b and degree(e.a) >= 3 and degree(e.b) >= 3 and e.len < max(reach(e.a), reach(e.b)) * 1.6 + 64 then
            local a, b = root(e.a), root(e.b)
            if a ~= b then parent[b] = a end
            e.dead = true
        end
    end
    local sum = {}
    for _, n in ipairs(nodes) do
        local r = root(n)
        sum[r] = sum[r] or { x = 0, y = 0, c = 0, w = 0 }
        local s = sum[r]
        s.x, s.y, s.c, s.w = s.x + n.x, s.y + n.y, s.c + 1, max(s.w, reach(n))
    end
    for r, s in pairs(sum) do r.x, r.y, r.w = s.x / s.c, s.y / s.c, s.w end
    for _, e in ipairs(edges) do
        if not e.dead then e.a, e.b = root(e.a), root(e.b) end
    end
end

-- ============================================================================
-- LANES
-- ============================================================================

--- the middle of a stretch as smooth points with heights, every 80 units
local function Smooth(edge, grid)
    local raw = {}
    for i, k in ipairs(edge.path) do raw[i] = { grid.x[k], grid.y[k], grid.z[k] } end
    local smooth = {}
    for i = 1, #raw do
        local reach = min(6, i - 1, #raw - i)
        local x, y = 0, 0
        for j = i - reach, i + reach do x, y = x + raw[j][1], y + raw[j][2] end
        local n = reach * 2 + 1
        smooth[i] = { x / n, y / n, raw[i][3] }
    end
    local out, since = { smooth[1] }, 0
    for i = 2, #smooth do
        local a, b = smooth[i - 1], smooth[i]
        since = since + sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2)
        if since >= 80 then out[#out + 1] = b since = 0 end
    end
    if since > 24 or #out < 2 then out[#out + 1] = smooth[#smooth] else out[#out] = smooth[#smooth] end
    return out
end

--- the middle line moved to the right of the way of travel, with the ends cut back from the junctions
local function Lane(mid, offset, cutStart, cutEnd)
    local along, total = { 0 }, 0
    for i = 2, #mid do
        total = total + sqrt((mid[i][1] - mid[i - 1][1]) ^ 2 + (mid[i][2] - mid[i - 1][2]) ^ 2)
        along[i] = total
    end
    if total < cutStart + cutEnd + 60 then
        local share = max(0, total - 60) / max(1, cutStart + cutEnd)
        cutStart, cutEnd = cutStart * share, cutEnd * share
    end
    local function at(s)
        local i = 2
        while i < #mid and along[i] < s do i = i + 1 end
        local a, b = mid[i - 1], mid[i]
        local t = math.Clamp((s - along[i - 1]) / max(1, along[i] - along[i - 1]), 0, 1)
        return a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t
    end
    local stations = { cutStart }
    for i = 1, #mid do
        if along[i] > cutStart + 30 and along[i] < total - cutEnd - 30 then stations[#stations + 1] = along[i] end
    end
    stations[#stations + 1] = total - cutEnd
    local out = {}
    for _, s in ipairs(stations) do
        local x, y, z = at(s)
        local x0, y0 = at(max(0, s - 60))
        local x1, y1 = at(min(total, s + 60))
        local dx, dy = x1 - x0, y1 - y0
        local l = sqrt(dx * dx + dy * dy)
        if l > 1 then
            dx, dy = dx / l, dy / l
            out[#out + 1] = Vector(x + dy * offset, y - dx * offset, z + 1)      -- (dy, -dx) is to the right
        end
    end
    return out
end

--- does this lane drive against a one-way mark beside it?
local function WrongWay(lane, marks)
    for _, m in ipairs(marks) do
        local best, at = 240 * 240, nil
        for i = 2, #lane do
            local p = lane[i]
            local d = (p.x - m.x) ^ 2 + (p.y - m.y) ^ 2
            if d < best and abs(p.z - m.z) < 100 then best, at = d, i end
        end
        if at then
            local a, b = lane[at - 1], lane[at]
            local dx, dy = b.x - a.x, b.y - a.y
            local l = sqrt(dx * dx + dy * dy)
            if l > 1 and (dx * m.dx + dy * m.dy) / l < -0.5 then return true end
        end
    end
    return false
end

--- Turns road polygons into lanes and the joins between them.
--- oneway = { { x, y, z, dx, dy }, ... }: places where traffic only goes the way (dx, dy)
function F.Lanes(polys, oneway)
    local grid = Paint(polys)
    local patches = Patches(grid, 120)
    local dist = EdgeDistance(grid, patches)
    local on, cells = Thin(grid, patches)
    local nodes, edges = Graph(grid, on, cells)
    Tidy(grid, nodes, edges, dist)

    local degree = {}
    for _, e in ipairs(edges) do
        if not e.dead and e.w >= 60 and e.w <= 560 and e.len > 160 then
            e.use = true
            degree[e.a] = (degree[e.a] or 0) + 1
            degree[e.b] = (degree[e.b] or 0) + 1
        end
    end

    -- a few metres of "road" on its own (a yard, a parking bay) is not somewhere to drive round
    local group, total = {}, {}
    local function root(n) while group[n] do n = group[n] end return n end
    for _, e in ipairs(edges) do
        if e.use then
            local a, b = root(e.a), root(e.b)
            if a ~= b then group[b] = a total[a] = (total[a] or 0) + (total[b] or 0) total[b] = nil end
            total[a] = (total[a] or 0) + e.len
        end
    end
    for _, e in ipairs(edges) do
        if e.use and (total[root(e.a)] or 0) < 1500 then e.use = false end
    end
    degree = {}
    for _, e in ipairs(edges) do
        if e.use then degree[e.a] = (degree[e.a] or 0) + 1 degree[e.b] = (degree[e.b] or 0) + 1 end
    end

    local lanes, ins, outs = {}, {}, {}
    local function add(list, key, value) list[key] = list[key] or {} table.insert(list[key], value) end
    for _, e in ipairs(edges) do
        if e.use then
            local mid = Smooth(e, grid)
            mid[1], mid[#mid] = { e.a.x, e.a.y, mid[1][3] }, { e.b.x, e.b.y, mid[#mid][3] }
            local offset = math.Clamp(e.w * 0.48, 40, 190)
            local function cut(n) return degree[n] >= 3 and (n.w or e.w) + 30 or (degree[n] == 2 and 20 or 110) end
            local back = {}
            for i = #mid, 1, -1 do back[#back + 1] = mid[i] end
            local forward = Lane(mid, offset, cut(e.a), cut(e.b))
            local reverse = Lane(back, offset, cut(e.b), cut(e.a))
            if #forward >= 2 and #reverse >= 2 then
                local hw = Fast(grid, e.path)
                local function keep(lane, from, to)
                    if oneway and WrongWay(lane, oneway) then return end
                    lane.hw = hw
                    lanes[#lanes + 1] = lane
                    add(outs, from, { lane = #lanes, edge = e }) add(ins, to, { lane = #lanes, edge = e })
                end
                keep(forward, e.a, e.b)
                keep(reverse, e.b, e.a)
            end
        end
    end

    local links, junction = {}, 0
    for node, arriving in pairs(ins) do
        local busy = degree[node] >= 3
        if busy then junction = junction + 1 end
        for _, i in ipairs(arriving) do
            local any = false
            for _, o in ipairs(outs[node] or {}) do
                if o.edge ~= i.edge then
                    -- no doubling back: at a slip or a fork, only joins a car could actually steer round
                    local a, b = lanes[i.lane], lanes[o.lane]
                    local ax, ay = a[#a].x - a[#a - 1].x, a[#a].y - a[#a - 1].y
                    local bx, by = b[2].x - b[1].x, b[2].y - b[1].y
                    local dot = (ax * bx + ay * by) / max(1, sqrt((ax * ax + ay * ay) * (bx * bx + by * by)))
                    if dot > -0.55 then links[#links + 1] = { i.lane, o.lane, junction = busy and junction or nil } any = true end
                end
            end
            if not any then                                     -- a dead end: turn round
                for _, o in ipairs(outs[node] or {}) do
                    if o.edge == i.edge and o.lane ~= i.lane then links[#links + 1] = { i.lane, o.lane, uturn = true } break end
                end
            end
        end
    end
    -- on one-way roads there is no turning round, so a lane left hanging where a slip road joins is
    -- joined to whichever lane carries on ahead of it
    if oneway and #oneway > 0 then
        local leads = {}
        for _, l in ipairs(links) do leads[l[1]] = true end
        for i, a in ipairs(lanes) do
            if not leads[i] then
                local e, d = a[#a], a[#a] - a[#a - 1]
                d.z = 0
                d:Normalize()
                local best, nearest = nil, 900
                for j, b in ipairs(lanes) do
                    local to = b[1] - e
                    local far = to:Length2D()
                    if j ~= i and far < nearest and abs(to.z) < 100 and (far < 40 or (to.x * d.x + to.y * d.y) / far > 0.5) then
                        local bx, by = b[2].x - b[1].x, b[2].y - b[1].y
                        if (bx * d.x + by * d.y) / max(1, sqrt(bx * bx + by * by)) > 0.5 then best, nearest = j, far end
                    end
                end
                if best then links[#links + 1] = { i, best } end
            end
        end
    end
    return lanes, links
end

function F.Find(map)
    local polys, why = F.ReadRoadFaces(map)
    if not polys then return {}, {}, why end
    -- a map says which roads only go one way with info_target entities named tbmg_oneway, pointing that way
    local oneway = {}
    for _, e in ipairs(ents.FindByName("tbmg_oneway")) do
        local pos, dir = e:GetPos(), e:GetAngles():Forward()
        oneway[#oneway + 1] = { x = pos.x, y = pos.y, z = pos.z, dx = dir.x, dy = dir.y }
    end
    local a, b = ents.FindByName("tbmg_roadfill_a")[1], ents.FindByName("tbmg_roadfill_b")[1]
    if IsValid(a) and IsValid(b) then
        local p, q = a:GetPos(), b:GetPos()
        polys[#polys + 1] = { p.x, p.y, p.x, q.y, q.x, q.y, q.x, p.y, z = p.z, sx = 0, sy = 0, base = p.z, hw = false }
    end
    local lanes, links = F.Lanes(polys, oneway)
    return lanes, links, #polys .. " road surfaces"
end
