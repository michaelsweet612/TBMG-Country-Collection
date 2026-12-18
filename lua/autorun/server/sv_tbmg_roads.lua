--[[===========================================================================
    Roads for the cars to drive: lanes they follow exactly, always on the right.

    Found       by itself from the map (sv_tbmg_roadfind.lua), with every junction
                joined; cars pick a way at random.
    Added       if the finder misses a road: !road starts and stops recording
                while you drive it (also in the C menu). A recorded line only goes
                the way you drove it. Saved per map in data/tbmg_roads/<map>.txt

    The cars' own "feel their way" autopilot is still there for places without a
    road, for getting round something that blocks one, and for the last stretch
    to a suspect or a patient.
===========================================================================--]]

if not SERVER then return end

util.AddNetworkString("TBMG_Roads")
util.AddNetworkString("TBMG_RoadLive")
util.AddNetworkString("TBMG_Hint")

TBMG_ROADS = TBMG_ROADS or {}
local R = TBMG_ROADS

local STEP, BEND_STEP = 80, 40      -- a point every so often, closer together in bends
R.CityLimit     = 437               -- 40 km/h in map units a second
R.HighwaySpeed  = 2187              -- 200 km/h
local CITY_BRAKE, FAST_BRAKE = 200, 650
local JOIN       = 200              -- lines this close make a junction
local MAX_POINTS = 8000
local CELL       = 256

R.Roads = R.Roads or {}             -- recorded by hand: { { Vector, ... }, ... } in the direction they were driven
R.Auto  = R.Auto or { lanes = {}, links = {} }        -- found from the map
local function AutoOn() local cv = GetConVar("tbmg_roads_auto") return not cv or cv:GetBool() end
local nodes, grid, turnCount = {}, {}, 0
local recording = {}                -- [ply] = { pts = {} }
local showing   = {}                -- [ply] = true

local floor, sqrt, abs, max, min = math.floor, math.sqrt, math.abs, math.max, math.min

local function Flat(a, b) local dx, dy = b.x - a.x, b.y - a.y return sqrt(dx * dx + dy * dy) end
local function Unit(dx, dy) local l = sqrt(dx * dx + dy * dy) if l < 1e-6 then return 1, 0 end return dx / l, dy / l end
local function AngleOff(ax, ay, bx, by) return math.deg(math.acos(math.Clamp(ax * bx + ay * by, -1, 1))) end
local function Cross(ax, ay, bx, by) return ax * by - ay * bx end          -- above 0: b is to the left of a

local function Open(a, b)           -- nothing solid of the map between two places
    return not util.TraceLine({ start = a + Vector(0, 0, 40), endpos = b + Vector(0, 0, 40), mask = MASK_SOLID_BRUSHONLY }).Hit
end

-- ============================================================================
-- THE ROAD NETWORK
-- ============================================================================

local function ForNear(pos, radius, fn)
    local n = math.ceil(radius / CELL)
    local cx, cy = floor(pos.x / CELL), floor(pos.y / CELL)
    for x = cx - n, cx + n do
        local column = grid[x]
        if column then
            for y = cy - n, cy + n do
                local cell = column[y]
                if cell then
                    for _, node in ipairs(cell) do
                        local d = Flat(pos, node.pos)
                        if d <= radius then fn(node, d) end
                    end
                end
            end
        end
    end
end

local function Ahead(node, dist)
    local from = node.s
    while node.next and node.s - from < dist do node = nodes[node.next] end
    return node
end

local function Behind(node, dist)
    local from = node.s
    while node.prev and from - node.s < dist do node = nodes[node.prev] end
    return node
end

--- points along a curve leaving `a` the way it points and arriving at `b` the way that points
local function Curve(a, b, c1, c2)
    local out = {}
    local steps = math.Clamp(math.ceil(Flat(a.pos, b.pos) / 50), 4, 14)
    for i = 1, steps do
        local t = i / steps
        local u = 1 - t
        out[#out + 1] = a.pos * (u * u * u) + c1 * (3 * u * u * t) + c2 * (3 * u * t * t) + b.pos * (t * t * t)
    end
    return out
end

local function CurveOpen(from, pts)
    local last = from
    for _, p in ipairs(pts) do
        if not Open(last, p) then return false end
        last = p
    end
    return true
end

local function AddEdge(from, to, via, kind)
    for _, t in ipairs(from.turns) do
        if t.to == to.id or abs(nodes[t.to].s - to.s) < 200 and nodes[t.to].road == to.road then return end
    end
    if not CurveOpen(from.pos, via) then return end
    from.turns[#from.turns + 1] = { to = to.id, via = via, kind = kind }
    turnCount = turnCount + 1
end

--- the curve from the end of one lane into the start of another, round the corner where they would meet
local function Corner(from, to, uturn)
    local k1, k2
    if uturn then
        k1 = 240                                        -- swing wide: a car cannot turn on the spot
        k2 = k1
    else
        local vx, vy = to.pos.x - from.pos.x, to.pos.y - from.pos.y
        local reach = Flat(from.pos, to.pos) * 0.4
        k1, k2 = reach, reach
        local den = Cross(from.dx, from.dy, -to.dx, -to.dy)
        if abs(den) > 0.2 then
            local t = Cross(vx, vy, -to.dx, -to.dy) / den
            local u = Cross(from.dx, from.dy, vx, vy) / den
            if t > 20 and u > 20 and t < 700 and u < 700 then k1, k2 = t * 0.62, u * 0.62 end
        end
    end
    local c1 = from.pos + Vector(from.dx, from.dy, 0) * k1
    local c2 = to.pos - Vector(to.dx, to.dy, 0) * k2
    return Curve(from, to, c1, c2)
end

--- a left or right turn from the line through `a` onto the line through `b`
local function AddTurn(a, b)
    local from, to = Behind(a, 180), Ahead(b, 220)
    local off = AngleOff(from.dx, from.dy, to.dx, to.dy)
    if off < 40 or off > 140 then return end
    local vx, vy = to.pos.x - from.pos.x, to.pos.y - from.pos.y
    if vx * from.dx + vy * from.dy < 60 or vx * vx + vy * vy > 650 * 650 then return end
    -- where the two lanes would meet: the curve bends round that corner
    local den = Cross(from.dx, from.dy, -to.dx, -to.dy)
    local reach = Flat(from.pos, to.pos) * 0.5
    local t1, t2 = reach, reach
    if abs(den) > 0.1 then
        local t = Cross(vx, vy, -to.dx, -to.dy) / den
        local u = Cross(from.dx, from.dy, vx, vy) / den
        if t > 20 and u > 20 and t < 600 and u < 600 then t1, t2 = t * 0.62, u * 0.62 end
    end
    local c1 = from.pos + Vector(from.dx, from.dy, 0) * t1
    local c2 = to.pos - Vector(to.dx, to.dy, 0) * t2
    AddEdge(from, to, Curve(from, to, c1, c2), Cross(from.dx, from.dy, to.dx, to.dy) > 0 and 1 or 2)
end

function R.Build()
    nodes, grid, turnCount = {}, {}, 0
    local roads = {}
    local all, autoCount = {}, #R.Auto.lanes
    for _, lane in ipairs(R.Auto.lanes) do all[#all + 1] = lane end
    for _, road in ipairs(R.Roads) do all[#all + 1] = road end
    for r, pts in ipairs(all) do
        local ids, s = {}, 0
        for i, p in ipairs(pts) do
            if i > 1 then s = s + Flat(pts[i - 1], p) end
            local a, b = pts[max(i - 1, 1)], pts[min(i + 1, #pts)]
            local dx, dy = Unit(b.x - a.x, b.y - a.y)
            local node = { pos = p, dx = dx, dy = dy, road = r, s = s, turns = {}, id = #nodes + 1, auto = r <= autoCount, hw = pts.hw }
            nodes[node.id] = node
            ids[i] = node.id
            local gx, gy = floor(p.x / CELL), floor(p.y / CELL)
            grid[gx] = grid[gx] or {}
            grid[gx][gy] = grid[gx][gy] or {}
            table.insert(grid[gx][gy], node)
        end
        for i = 1, #ids do nodes[ids[i]].next, nodes[ids[i]].prev = ids[i + 1], ids[i - 1] end
        roads[r] = ids
    end

    -- where one line meets another: find the closest point of each meeting, and allow a turn there
    for r, ids in ipairs(roads) do
        local meet = {}
        for i, id in ipairs(ids) do
            local a, best = nodes[id], {}
            ForNear(a.pos, JOIN, function(b, d)
                if abs(b.pos.z - a.pos.z) > 90 or (b.road == r and abs(b.s - a.s) < 900) or (a.auto and b.auto) then return end
                if not best[b.road] or d < best[b.road].d then best[b.road] = { d = d, b = b } end
            end)
            for road, c in pairs(best) do
                local m = meet[road]
                if m and i - m.last > 3 then AddTurn(m.a, m.b) m = nil end
                if not m then
                    meet[road] = { d = c.d, a = a, b = c.b, last = i }
                else
                    m.last = i
                    if c.d < m.d then m.d, m.a, m.b = c.d, a, c.b end
                end
            end
        end
        for _, m in pairs(meet) do AddTurn(m.a, m.b) end
    end

    -- where a line ends: carry on into the nearest one going our way, or failing that turn round
    for r, ids in ipairs(roads) do
        local e = nodes[ids[#ids]]
        if e and r > autoCount then
            local on, back, onScore, backScore = nil, nil, 1e9, 1e9
            ForNear(e.pos, 500, function(b, d)
                if abs(b.pos.z - e.pos.z) > 90 or (b.road == e.road and abs(b.s - e.s) < 900) then return end
                local off = AngleOff(e.dx, e.dy, b.dx, b.dy)
                if off < 100 and d <= 340 then
                    local score = d + off * 2
                    if score < onScore and b.next then on, onScore = b, score end
                elseif off >= 100 and d < backScore and b.next then
                    back, backScore = b, d
                end
            end)
            local to = on and Ahead(on, 160) or back and Ahead(back, 40)
            if to then
                local k = on and min(200, Flat(e.pos, to.pos) * 0.4) or 230
                local c1 = e.pos + Vector(e.dx, e.dy, 0) * k
                local c2 = to.pos - Vector(to.dx, to.dy, 0) * k
                local off = AngleOff(e.dx, e.dy, to.dx, to.dy)
                AddEdge(e, to, Curve(e, to, c1, c2), off < 40 and 0 or (Cross(e.dx, e.dy, to.dx, to.dy) > 0 and 1 or 2))
                if off > 140 and Flat(e.pos, to.pos) < 330 and e.turns[#e.turns] then e.turns[#e.turns].threePoint = true end
            end
        end
    end

    -- the finder knows which lanes meet at each junction: join exactly those
    local goesOn = {}
    for _, link in ipairs(R.Auto.links) do if not link.uturn then goesOn[link[1]] = true end end
    for r = 1, autoCount do
        if not goesOn[r] then for _, id in ipairs(roads[r] or {}) do nodes[id].deadEnd = true end end
    end
    for _, link in ipairs(R.Auto.links) do
        local a, b = roads[link[1]], roads[link[2]]
        if a and b then
            local e, to = nodes[a[#a]], nodes[b[1]]
            local off = AngleOff(e.dx, e.dy, to.dx, to.dy)
            e.turns[#e.turns + 1] = { to = to.id, via = Corner(e, to, link.uturn), junction = link.junction,
                threePoint = link.uturn and Flat(e.pos, to.pos) < 330 or nil,
                kind = off < 40 and 0 or (Cross(e.dx, e.dy, to.dx, to.dy) > 0 and 1 or 2) }
            turnCount = turnCount + 1
        end
    end

    -- junctions: which lanes arrive (sv_tbmg_signals.lua puts lights on the busy ones)
    R.Junctions = {}
    for _, link in ipairs(R.Auto.links) do
        local a = roads[link[1]]
        if link.junction and a then
            local e = nodes[a[#a]]
            local j = R.Junctions[link.junction]
            if not j then j = { id = link.junction, approaches = {}, seen = {}, x = 0, y = 0, z = e.pos.z } R.Junctions[link.junction] = j end
            if not j.seen[e.id] then
                j.seen[e.id] = true
                j.approaches[#j.approaches + 1] = { pos = e.pos, dx = e.dx, dy = e.dy, hw = e.hw }
                j.x, j.y = j.x + e.pos.x, j.y + e.pos.y
                if e.hw then j.highway = true end
            end
        end
    end
    for _, j in pairs(R.Junctions) do
        j.x, j.y = j.x / #j.approaches, j.y / #j.approaches
    end
    hook.Run("TBMG_RoadsBuilt")
end

function R.HasRoads() return #nodes > 0 end
function R.Stats() return #R.Auto.lanes + #R.Roads, #nodes, turnCount end

--- a place on a road between `near` and `far` from here, and the way it goes
function R.RandomSpot(here, near, far)
    for _ = 1, 40 do
        local node = nodes[math.random(1, max(1, #nodes))]
        if node and node.next then
            local d = Flat(here, node.pos)
            if d >= near and d <= far then
                return node.pos, math.deg(math.atan2(node.dy, node.dx))
            end
        end
    end
    return nil
end

-- ============================================================================
-- FINDING THE WAY (for police, ambulances and so on with somewhere to be)
-- ============================================================================

local function Nearest(pos, radius)
    local best, bestD
    ForNear(pos, radius, function(n, d) if not bestD or d < bestD then best, bestD = n, d end end)
    return best, bestD
end

--- is this spot on a highway? (for somebody driving: they may do 200 km/h there)
function R.OnHighway(pos)
    local n = Nearest(pos, 420)
    return n ~= nil and n.hw == true and abs(n.pos.z - pos.z) < 150
end

--- which way to go at each junction to get from node `start` to the road nearest `goal`
function R.Route(start, goal)
    local target = Nearest(goal, 1500)
    if not target or not nodes[start] then return nil end
    local heap, size = {}, 0
    local function push(f, id)
        size = size + 1
        local i = size
        while i > 1 do
            local p = floor(i / 2)
            if heap[p][1] <= f then break end
            heap[i], i = heap[p], p
        end
        heap[i] = { f, id }
    end
    local function pop()
        local top, last = heap[1], heap[size]
        heap[size] = nil
        size = size - 1
        if size > 0 then
            local i = 1
            while i * 2 <= size do
                local c = i * 2
                if c < size and heap[c + 1][1] < heap[c][1] then c = c + 1 end
                if heap[c][1] >= last[1] then break end
                heap[i], i = heap[c], c
            end
            heap[i] = last
        end
        return top[2]
    end
    local cost, came, done = { [start] = 0 }, {}, {}
    push(Flat(nodes[start].pos, target.pos), start)
    local looked = 0
    while size > 0 and looked < 6000 do
        local id = pop()
        if id == target.id then
            local plan = {}
            while came[id] do
                plan[came[id].from] = came[id].edge
                id = came[id].from
            end
            return plan, target
        end
        if not done[id] then
            done[id] = true
            looked = looked + 1
            local n = nodes[id]
            local function try(to, edge, extra)
                local c = cost[id] + Flat(n.pos, nodes[to].pos) + extra
                if not cost[to] or c < cost[to] then
                    cost[to], came[to] = c, { from = id, edge = edge }
                    push(c + Flat(nodes[to].pos, target.pos), to)
                end
            end
            if n.next then try(n.next, { to = n.next }, 0) end
            for _, t in ipairs(n.turns) do try(t.to, t, 60) end
        end
    end
    return nil
end

-- ============================================================================
-- DRIVING A ROAD
-- ============================================================================

--- which way to go from node n: straight on is likeliest, unless a route says otherwise
local function Choose(n, rp)
    local planned = rp.plan and rp.plan[n.id]
    if planned then return planned end
    local list, total = {}, 0
    if n.next then list[1], total = { { to = n.next }, 2 }, 2 end
    if rp.skip <= 0 or not n.next then
        for _, t in ipairs(n.turns) do
            local w = (not n.next and t.kind == 0) and 2 or 1          -- at a junction, straight on is likelier
            if nodes[t.to].deadEnd then w = 0.05 end                   -- not much point driving into a dead end
            list[#list + 1] = { t, w }
            total = total + w
        end
    end
    if total == 0 then return nil end
    local pick = math.random() * total
    for _, c in ipairs(list) do
        pick = pick - c[2]
        if pick <= 0 then return c[1] end
    end
    return list[#list][1]
end

local function Push(rp, pos, kind, junction, hw, from)
    local last = rp.q[#rp.q]
    local len = last and Flat(last.pos, pos) or 0
    if last and len < 4 then return end
    rp.q[#rp.q + 1] = { pos = pos, kind = kind, len = len, junction = junction, hw = hw, from = from }
    rp.len = rp.len + len
end

local function Extend(rp, want)
    local guard = 0
    while rp.len < want and guard < 60 and not rp.turnRound do
        guard = guard + 1
        local e = nodes[rp.tail]
        local c = Choose(e, rp)
        if not c then break end
        if c.threePoint then
            rp.turnRound = c.to                       -- drive to the end of the lane, then turn in the road
            break
        end
        if c.via then
            local hw = e.hw and nodes[c.to].hw or nil
            for _, p in ipairs(c.via) do Push(rp, p, c.kind, c.junction, hw, e) end
            rp.skip = 4                     -- no turning again straight out of a turn
        else
            Push(rp, nodes[c.to].pos, 0, nil, nodes[c.to].hw)
            rp.skip = rp.skip - 1
        end
        rp.tail = c.to
    end
end

local function Acquire(pos, nose)
    local best, bestScore
    ForNear(pos, 600, function(n, d)
        if not n.next or abs(n.pos.z - pos.z) > 160 then return end
        local dot = n.dx * nose.x + n.dy * nose.y
        if dot < 0.1 then return end
        local score = d + 400 * (1 - dot)
        if (not bestScore or score < bestScore) and Open(pos, n.pos) then best, bestScore = n, score end
    end)
    if not best then return nil end
    local rp = { q = {}, len = 0, tail = best.id, skip = 0, stamp = nodes }
    Push(rp, best.pos, 0, nil, best.hw)
    Extend(rp, 200)
    return rp
end

--- where we are along the queue: drops what is behind, returns the nearest point on it and how far off we are
local function Project(rp, pos)
    while true do
        local a, b = rp.q[1].pos, rp.q[2] and rp.q[2].pos
        if not b then return a, Flat(pos, a) end
        local dx, dy = b.x - a.x, b.y - a.y
        local t = ((pos.x - a.x) * dx + (pos.y - a.y) * dy) / max(1, dx * dx + dy * dy)
        if t >= 1 and rp.q[3] then
            rp.len = rp.len - rp.q[2].len
            table.remove(rp.q, 1)
        else
            t = math.Clamp(t, 0, 1)
            local p = a + (b - a) * t
            return p, Flat(pos, p)
        end
    end
end

local function PointAt(rp, from, dist)
    local last = from
    for i = 2, #rp.q do
        local p = rp.q[i].pos
        local d = Flat(last, p)
        if d >= dist then return last + (p - last) * (dist / max(d, 1)) end
        dist, last = dist - d, p
    end
    return last
end

-- One car at a time in a junction: whoever gets there first goes, the others stop short and wait.
local claims = {}

--- how far to the next junction on our way (0 when we are in it), and the point that starts it
local function NextJunction(rp, reach)
    local along = 0
    for i = 2, #rp.q do
        if rp.q[i].junction then return along, rp.q[i] end
        along = along + rp.q[i].len
        if along > reach then break end
    end
    return nil
end

local driving = setmetatable({}, { __mode = "k" })          -- who is on the roads just now
R.Driving = driving

--- is anything coming along the highway towards this junction?
local function HighwayBusy(ent, j, now)
    local junction = R.Junctions and R.Junctions[j]
    if not junction then return false end
    for car, t in pairs(driving) do
        if car ~= ent and IsValid(car) and now - t < 1 and car.TBMG_Highway then
            local p = car:GetPos()
            local dx, dy = junction.x - p.x, junction.y - p.y
            local d = dx * dx + dy * dy
            if d < 2600 * 2600 then
                local v = car:GetVelocity()
                if car.CurSpeed then v = car:GetForward() * car.CurSpeed end
                if v.x * dx + v.y * dy > 0 and d > 100 * 100 then return true end       -- and still on its way in
            end
        end
    end
    return false
end

--- may we go on?  Returns nil, or how far short of the junction we are and must stop
local function JunctionWait(ent, rp, pos, now, absSpd, opts, onFast)
    local far, point = NextJunction(rp, max(500, absSpd * absSpd / (2 * FAST_BRAKE) + 400))
    local j = point and point.junction
    local mine = ent.RP_Junction
    if mine and mine ~= j and claims[mine] and claims[mine].ent == ent then claims[mine] = nil end      -- we are through
    ent.RP_Junction = nil
    if not j then return nil end
    local from = point.from
    -- on the highway you go straight through: it is for those joining to wait
    if onFast and point.kind == 0 then return nil end
    if from and TBMG_SIGNALS and not opts.brushOnly and not opts.isEmergency and far > 20 then
        local state = TBMG_SIGNALS.State(j, from.dx, from.dy, ent)
        if state then
            local reckless = ent.TBMG_Reckless and (ent.RP_RunLight == j or (ent.RP_RunLight ~= -j and math.random() < 0.4))
            ent.RP_RunLight = reckless and j or -j
            local stops = state == "red" or (state == "yellow" and far > absSpd * absSpd / (2 * 320) + 30)
            if stops and not reckless then return far end
            if stops and far < 60 then ent.TBMG_RanRed = now end
            if (point.kind or 0) ~= 1 then return nil end           -- only those turning left take turns on green
        end
    end
    if far > 320 then return nil end
    local joining = R.Junctions and R.Junctions[j] and R.Junctions[j].highway and not (from and from.hw)
    if joining and far > 20 and HighwayBusy(ent, j, now) then return far end
    if ent.TBMG_Reckless and math.random() < 0.02 then ent.TBMG_CutOff = now return nil end     -- barges in
    local c = claims[j]
    local taken = c and c.ent ~= ent and IsValid(c.ent) and c.ent.RP_Junction == j and now < c.until_
        and c.ent:GetPos():DistToSqr(pos) < 900 * 900
    if taken then return far end
    if not c or c.ent ~= ent then claims[j] = { ent = ent, until_ = now + 9 } end
    ent.RP_Junction = j
    return nil
end

--- the fastest we may go now, given the bends coming (and the end of the line, if that's near)
local function BendSpeed(rp, from, cruise, fast, slow)
    local brake = fast and FAST_BRAKE or CITY_BRAKE
    local reach = fast and max(900, cruise * cruise / (2 * brake) + 500) or 700
    local limit, along = cruise, 0
    local prev, hx, hy = from, nil, nil
    local turn, over = 0, 0
    for i = 2, #rp.q do
        local p = rp.q[i].pos
        local d = Flat(prev, p)
        if d > 8 then
            local nx, ny = Unit(p.x - prev.x, p.y - prev.y)
            if hx then
                -- how sharply the line bends, over the last hundred units or so
                turn = turn * max(0, 1 - d / 140) + math.rad(AngleOff(hx, hy, nx, ny))
                over = min(140, over + d)
                local k = turn / max(over, 80)
                if k > 0.0004 then
                    local bend = max(95, sqrt((fast and 250 or 190) / k))
                    limit = min(limit, sqrt(bend * bend + 2 * brake * max(0, along - 40)))
                end
            end
            hx, hy, prev, along = nx, ny, p, along + d
            if fast and not rp.q[i].hw then limit = min(limit, sqrt(slow * slow + 2 * brake * along)) end
        end
        if along > reach then break end
    end
    local n = nodes[rp.tail]
    if rp.turnRound or (not n.next and #n.turns == 0) then limit = min(limit, sqrt(2 * brake * max(0, along - 40)) + 25) end
    return limit, along
end

local function TurnSignal(rp)
    local along = 0
    for i = 2, #rp.q do
        along = along + rp.q[i].len
        if along > 380 then return 0 end
        if (rp.q[i].kind or 0) > 0 then return rp.q[i].kind end
    end
    return 0
end

local function Yield(ent, now, seconds)        -- give the wheel to the feel-your-way autopilot for a bit
    ent.RP, ent.RP_YieldUntil, ent.RP_Blocked, ent.RP_Stuck = nil, now + seconds, nil, nil
    ent.AP_CachedPlan = nil
    return nil
end

--- Turning round where there is no room to do it in one go: forwards to the left, back to the right,
--- then on into the other lane.
local function ThreePoint(ent, pos, nose, now)
    local t = ent.RP_Turn
    local turned = AngleOff(t.fx, t.fy, nose.x, nose.y)
    local gone = Flat(t.from, pos)
    if t.phase == 1 and (turned >= 75 or gone > 170 or now - t.since > 4) then
        t.phase, t.from, t.since = 2, pos, now
    elseif t.phase == 2 and (turned >= 135 or gone > 170 or now - t.since > 4) then
        t.phase, t.since = 3, now
    end
    if t.phase == 3 then return nil end
    local back = t.phase == 2
    return { steer = back and -1 or 1, targetSpeed = back and -85 or 95, isReversing = back, isBraking = false,
             forcedSignal = 1, redLightStop = false, clearFrac = 1, shouldHonk = false }
end

--- Returns a drive command following the roads, or nil to leave it to the ordinary autopilot.
function R.Drive(ent, pos, nose, absSpd, prof, opts, cruise, filter, redStop, redDist)
    ent.RP_Seek, ent.TBMG_Highway = nil, nil
    if #nodes == 0 then return nil end
    local now = CurTime()
    driving[ent] = now
    if now < (ent.RP_YieldUntil or 0) then return nil end

    local stop = ent.TBMG_Stopping
    if stop and not IsValid(stop.car) then stop = nil end
    local goal = stop and stop.car:GetPos() or (not opts.isFleeing and opts.goalPos) or nil
    if not stop and goal and pos:DistToSqr(goal) < 900 * 900 then ent.RP = nil return nil end     -- the last stretch

    if ent.RP_Turn then
        local cmd = ThreePoint(ent, pos, nose, now)
        if cmd then return cmd end
        local to = nodes[ent.RP_Turn.to]
        ent.RP_Turn = nil
        if to then
            ent.RP = { q = {}, len = 0, tail = to.id, skip = 0, stamp = nodes }
            Push(ent.RP, to.pos, 0)
            Extend(ent.RP, 200)
        end
    end

    local rp = ent.RP
    if rp and rp.stamp ~= nodes then rp = nil end                  -- the roads were changed
    local here, off
    if rp then
        here, off = Project(rp, pos)
        if off > 380 then rp = nil end
    end
    if not rp then
        rp = Acquire(pos, nose)
        ent.RP = rp
        if not rp then
            local n, d = Nearest(pos, 2500)
            if n and d > 250 then ent.RP_Seek = n.pos end          -- wander over towards it
            return nil
        end
        here, off = Project(rp, pos)
    end

    if goal and not (stop and pos:DistToSqr(goal) < 700 * 700) then
        if now >= (rp.nextRoute or 0) or not rp.goal or rp.goal:DistToSqr(goal) > 500 * 500 then
            rp.nextRoute, rp.goal = now + 4, goal
            rp.plan = R.Route(rp.tail, goal)
        end
        if not rp.plan and not stop then return nil end
    else
        rp.plan = nil
    end

    local fast = rp.q[1] and rp.q[1].hw or (rp.q[2] and rp.q[2].hw) or false
    local slow = cruise                                              -- what we would do in town
    if ent.TBMG_Reckless then slow = slow * 1.4 end
    if stop then slow = math.max(slow, 620) end                       -- catching up with somebody
    if fast then cruise = R.HighwaySpeed * (ent.AP_SpeedHabit or 1) else cruise = slow end
    if fast then ent.TBMG_Highway = true end
    Extend(rp, fast and max(950, absSpd * absSpd / (2 * FAST_BRAKE) + 900) or 950)
    if rp.turnRound and rp.len - Flat(rp.q[1].pos, here) < 70 and absSpd < 130 then
        local n = nodes[rp.tail]
        ent.RP_Turn = { phase = 1, to = rp.turnRound, fx = n.dx, fy = n.dy, from = pos, since = now }
        ent.RP = nil
        return ThreePoint(ent, pos, nose, now)
    end
    if #rp.q < 2 then
        if rp.turnRound then                       -- creep up to the end of the lane
            local n = nodes[rp.tail]
            Push(rp, n.pos + Vector(n.dx, n.dy, 0) * 60, 0)
        end
        if #rp.q < 2 then return Yield(ent, now, 6) end
    end

    local nextX, nextY = Unit(rp.q[2].pos.x - rp.q[1].pos.x, rp.q[2].pos.y - rp.q[1].pos.y)
    if nextX * nose.x + nextY * nose.y < -0.5 then return Yield(ent, now, 3) end      -- facing the wrong way: turn about

    -- steer: the arc that reaches a point a little way up the road, turned into wheel angle
    local look = math.Clamp(105 + absSpd * 0.42, 115, fast and 950 or 320)
    if (prof.halfL or 100) > 130 then look = look + 50 end
    local aim = PointAt(rp, here, look)
    local round = R.Detour                 -- a hole in the road (sv_tbmg_places.lua): keep to the other side of it
    if round and aim.x > round.x0 and aim.x < round.x1 and aim.y > round.y0 and aim.y < round.y1 then
        aim = Vector(aim.x, round.y, aim.z)
    end
    local ax, ay = aim.x - pos.x, aim.y - pos.y
    local dist = max(40, sqrt(ax * ax + ay * ay))
    ax, ay = ax / dist, ay / dist
    local sinA = Cross(nose.x, nose.y, ax, ay)
    if nose.x * ax + nose.y * ay < 0 then sinA = sinA >= 0 and 1 or -1 end
    local dyn = TBMG_TRAFFIC.GetDyn(ent)
    local steer = math.Clamp(math.atan(2 * sinA * dyn.L / dist) / math.rad(dyn.maxDeg), -1, 1)

    local speed, remaining = BendSpeed(rp, here, cruise, fast, slow)
    local braking, honk = false, false

    -- anything in the way, looking along the road itself rather than straight ahead (the map's own walls
    -- are not in the way: you drove this line)
    local ram = opts.brushOnly == true
    if not ram then
        if now >= (rp.nextLook or 0) then
            rp.nextLook = now + 0.1
            local gap, hit = 1e9, nil
            local from, travelled = pos, 0
            local reaches = { 170, 190 + min(200, absSpd * 0.45) }
            if fast then
                local need = absSpd * absSpd / (2 * FAST_BRAKE) + 300 - 380
                while need > 0 do reaches[#reaches + 1] = min(550, need) need = need - 550 end
            end
            for _, reach in ipairs(reaches) do
                local to = PointAt(rp, here, travelled + reach)
                local d = to - from
                d.z = 0
                local len = d:Length2D()
                if len > 20 then
                    d:Normalize()
                    local clear, obj, struck = TBMG_AUTOPILOT.Sweep(from, d, len - (travelled == 0 and prof.halfL or 0), prof,
                        filter, MASK_SOLID, 0.72)
                    if struck and IsValid(obj) and not obj:IsWorld() then
                        gap, hit = travelled + max(0, clear), obj
                        break
                    end
                end
                travelled, from = travelled + reach, to
            end
            rp.gap, rp.hit = gap, hit
        end
        local hit = IsValid(rp.hit) and rp.hit or nil
        -- two of us each waiting for the other at a junction: one goes
        if hit and hit.RP_WaitFor == ent and ent:EntIndex() < hit:EntIndex() and rp.gap > 30 then hit = nil end
        ent.RP_WaitFor = nil
        if hit then
            local v = hit:GetVelocity()
            if hit.CurSpeed then v = hit:GetForward() * hit.CurSpeed end
            local lead = max(0, v.x * nose.x + v.y * nose.y)                 -- how fast they are going our way
            local safe = sqrt(lead * lead + 2 * (fast and FAST_BRAKE or 260) * max(0, rp.gap - (fast and 90 or 34)))
            if safe < speed then
                speed = safe
                braking = safe < absSpd - 25
                if safe < 25 then ent.RP_WaitFor = hit end
            end
            local moving = hit:GetVelocity():Length2D() > 30
            if speed < 20 and not moving and not redStop then
                ent.RP_Blocked = ent.RP_Blocked or now
                honk = now - ent.RP_Blocked > 1.5
                -- another driver on the road is queueing, not parked: give it much longer before going round
                if now - ent.RP_Blocked > (hit.RP and 16 or 7) then return Yield(ent, now, 7) end
            else
                ent.RP_Blocked = nil
            end
        else
            ent.RP_Blocked = nil
        end
        if not fast and not opts.ignoreTrafficYield and TBMG_TRAFFIC.ComputeTrafficFollowSpeed then
            local cap, brake = TBMG_TRAFFIC.ComputeTrafficFollowSpeed(ent, pos, nose, cruise)
            if cap and not (ent.RP_WaitFor == nil and hit == nil and rp.hit and cap < 20) then
                speed, braking = min(speed, cap), braking or brake
            end
        end
    end

    local short = not ram and JunctionWait(ent, rp, pos, now, absSpd, opts, fast)
    if short then
        local stop = sqrt(2 * (fast and FAST_BRAKE or 230) * max(0, short - 60))
        if stop < speed then speed, braking = stop, stop < absSpd - 20 end
    end

    if redStop and redDist then
        if redDist <= 210 then speed, braking = 0, true
        elseif redDist <= 450 then
            speed = min(speed, 40 + sqrt(2 * 230 * (redDist - 210)))
            braking = speed < absSpd - 20
        end
    end

    -- wedged on something we didn't see: let the other autopilot back out  (waiting our turn is not wedged)
    if speed > 80 and absSpd < 18 then
        ent.RP_Stuck = ent.RP_Stuck or now
        if now - ent.RP_Stuck > 3 then return Yield(ent, now, 5) end
    else
        ent.RP_Stuck = nil
    end
    if remaining < 90 and speed < 20 and #nodes[rp.tail].turns == 0 and not nodes[rp.tail].next then
        ent.RP_End = ent.RP_End or now
        if now - ent.RP_End > 2 then ent.RP_End = nil return Yield(ent, now, 8) end   -- a dead end
    else
        ent.RP_End = nil
    end

    if stop then
        if ent.SetSirenActive then ent:SetSirenActive(true) end       -- cars pull over for this
        local d = pos:Distance(stop.car:GetPos())
        local theirs = stop.car:GetVelocity():Length2D()
        if d < 300 and theirs < 40 then speed, braking = 0, true                         -- pull up behind
        elseif d < 450 then speed = min(speed, theirs + 90) end
        if speed < 1 then ent.RP_Stuck, ent.RP_Blocked = nil, nil end
    end

    return {
        steer        = steer,
        targetSpeed  = max(0, speed),
        isReversing  = false,
        isBraking    = braking or speed < absSpd - 42,
        forcedSignal = TurnSignal(rp),
        redLightStop = redStop == true,
        clearFrac    = math.Clamp((rp.gap or 1e9) / 400, 0, 1),
        shouldHonk   = honk,
    }
end

-- ============================================================================
-- SAVING
-- ============================================================================

local function Path() return "tbmg_roads/" .. game.GetMap() .. ".txt" end

function R.Save()
    file.CreateDir("tbmg_roads")
    local out = {}
    for i, road in ipairs(R.Roads) do
        local flat = {}
        for _, p in ipairs(road) do
            flat[#flat + 1] = math.Round(p.x)
            flat[#flat + 1] = math.Round(p.y)
            flat[#flat + 1] = math.Round(p.z)
        end
        out[i] = flat
    end
    file.Write(Path(), util.TableToJSON({ roads = out }))
end

function R.Load()
    R.Roads, R.Auto = {}, { lanes = {}, links = {} }
    if AutoOn() and TBMG_ROADFIND then
        local ok, lanes, links, note = pcall(TBMG_ROADFIND.Find, game.GetMap())
        if ok and lanes then
            R.Auto = { lanes = lanes, links = links }
            print("[TBMG] Roads found: " .. #lanes .. " lanes (" .. tostring(note) .. ")")
        else
            print("[TBMG] Road finding failed: " .. tostring(lanes))
        end
    end
    local data = file.Exists(Path(), "DATA") and util.JSONToTable(file.Read(Path(), "DATA") or "")
    if istable(data) and istable(data.roads) then
        for _, flat in ipairs(data.roads) do
            local road = {}
            for i = 1, #flat - 2, 3 do road[#road + 1] = Vector(flat[i], flat[i + 1], flat[i + 2]) end
            if #road >= 2 then R.Roads[#R.Roads + 1] = road end
        end
    end
    R.Build()
end

hook.Add("InitPostEntity", "TBMG_Roads_Load", R.Load)
timer.Simple(1, function() if #nodes == 0 then R.Load() end end)
cvars.AddChangeCallback("tbmg_roads_auto", function() R.Load() end, "TBMG_Roads")

-- ============================================================================
-- RECORDING AND THE CONTROLS
-- ============================================================================

local function Hint(ply, text)
    if not IsValid(ply) then return end
    net.Start("TBMG_Hint")
    net.WriteString(text)
    net.Send(ply)
end

local function Allowed(ply) return not IsValid(ply) or game.SinglePlayer() or ply:IsAdmin() end

--- send the whole network to someone who is looking at it
local function SendRoads(ply)
    if not IsValid(ply) then return end
    local data = { roads = {}, turns = {} }
    if showing[ply] then
        local function pack(list, pts)
            local flat = {}
            for _, p in ipairs(pts) do
                flat[#flat + 1], flat[#flat + 2], flat[#flat + 3] = math.Round(p.x), math.Round(p.y), math.Round(p.z)
            end
            list[#list + 1] = flat
        end
        for _, road in ipairs(R.Auto.lanes) do pack(data.roads, road) end
        for _, road in ipairs(R.Roads) do pack(data.roads, road) end
        for _, n in ipairs(nodes) do
            for _, t in ipairs(n.turns) do
                local pts = { n.pos }
                for _, p in ipairs(t.via) do pts[#pts + 1] = p end
                pack(data.turns, pts)
            end
        end
    end
    local body = util.Compress(util.TableToJSON(data))
    local size, parts = #body, math.ceil(#body / 30000)
    for i = 1, parts do
        local chunk = string.sub(body, (i - 1) * 30000 + 1, min(size, i * 30000))
        net.Start("TBMG_Roads")
        net.WriteUInt(i, 8)
        net.WriteUInt(parts, 8)
        net.WriteUInt(#chunk, 16)
        net.WriteData(chunk, #chunk)
        net.Send(ply)
    end
end

local function Live(ply, state, p, metres)
    net.Start("TBMG_RoadLive")
    net.WriteUInt(state, 2)            -- 0 stopped, 1 recording, 2 a new point, 3 a new line starts
    if state == 2 then net.WriteVector(p) end
    net.WriteUInt(math.Clamp(floor(metres or 0), 0, 1000000), 20)
    net.Send(ply)
end

--- where the person is driving, or nil when they aren't
local function DrivingPos(ply)
    if not ply:InVehicle() then return nil end
    local seat = ply:GetVehicle()
    if not IsValid(seat) then return nil end
    local veh = IsValid(seat.TBMG_ParentVehicle) and seat.TBMG_ParentVehicle or seat
    return veh:GetPos()
end

local function EndLine(rec)
    if rec.pts and #rec.pts >= 4 then R.Roads[#R.Roads + 1] = rec.pts end
    rec.pts, rec.hx = {}, nil
end

local function Sample(ply, rec)
    local pos = DrivingPos(ply)
    if not pos then
        if #rec.pts > 0 then EndLine(rec) Live(ply, 3, nil, rec.length / 39.37) end
        return
    end
    local last = rec.pts[#rec.pts]
    if last then
        local d = Flat(last, pos)
        if d > 500 then EndLine(rec) Live(ply, 3, nil, rec.length / 39.37) last = nil      -- moved by magic: a new line
        elseif d < BEND_STEP then return
        else
            local hx, hy = Unit(pos.x - last.x, pos.y - last.y)
            if rec.hx then
                local bend = AngleOff(hx, hy, rec.hx, rec.hy)
                if bend > 115 then return end                       -- backing up: not part of the road
                if d < STEP and bend < 10 then return end
            elseif d < STEP then
                return
            end
            rec.hx, rec.hy = hx, hy
            rec.length = rec.length + d
        end
    end
    local total = 0
    for _, road in ipairs(R.Roads) do total = total + #road end
    if total + #rec.pts >= MAX_POINTS then
        R.Toggle(ply)
        Hint(ply, "Road paths are full for this map. Undo or delete some.")
        return
    end
    rec.pts[#rec.pts + 1] = pos
    Live(ply, 2, pos, rec.length / 39.37)
end

function R.Toggle(ply)
    if not (IsValid(ply) and Allowed(ply)) then return end
    local rec = recording[ply]
    if rec then
        recording[ply] = nil
        EndLine(rec)
        R.Build()
        R.Save()
        Live(ply, 0)
        SendRoads(ply)
        local roads, _, turns = R.Stats()
        Hint(ply, "Saved. " .. roads .. " road lines, " .. turns .. " turns. Traffic now follows them.")
    else
        recording[ply] = { pts = {}, length = 0 }
        showing[ply] = true
        SendRoads(ply)
        Live(ply, 1)
        Hint(ply, "Recording roads. Get in a car and drive in your lane. Type !road to stop.")
    end
end

function R.Command(ply, what, extra)
    if not Allowed(ply) then Hint(ply, "Only an admin can change the road paths.") return end
    if what == "" or what == "record" or what == "stop" then
        if what ~= "stop" or recording[ply] then R.Toggle(ply) end
    elseif what == "show" then
        showing[ply] = not showing[ply] or nil
        SendRoads(ply)
        local roads, _, turns = R.Stats()
        Hint(ply, showing[ply] and ("Showing " .. roads .. " road lines and " .. turns .. " turns.") or "Road lines hidden.")
    elseif what == "undo" then
        table.remove(R.Roads)
        R.Build()
        R.Save()
        SendRoads(ply)
        Hint(ply, "Removed the last road line. " .. #R.Roads .. " left.")
    elseif what == "find" then
        R.Load()
        local roads, _, turns = R.Stats()
        SendRoads(ply)
        Hint(ply, "Looked again: " .. roads .. " lanes, " .. turns .. " joins.")
    elseif what == "clear" then
        if extra ~= "yes" then Hint(ply, "To delete the roads you recorded on this map, type: !road clear yes") return end
        R.Roads = {}
        R.Build()
        R.Save()
        SendRoads(ply)
        Hint(ply, "The roads you recorded on this map are deleted.")
    else
        Hint(ply, "!road show, !road (record a missing road), !road undo, !road clear, !road find")
    end
end

hook.Add("PlayerSay", "TBMG_Roads_Chat", function(ply, text)
    local words = string.Explode(" ", string.lower(string.Trim(text)))
    if words[1] ~= "!road" and words[1] ~= "!roads" then return end
    R.Command(ply, words[2] or "", words[3])
    return ""
end)

concommand.Add("tbmg_road", function(ply, _, args)
    if not IsValid(ply) then return end
    R.Command(ply, string.lower(args[1] or ""), args[2])
end)

timer.Create("TBMG_Roads_Record", 0.05, 0, function()
    for ply, rec in pairs(recording) do
        if IsValid(ply) then
            Sample(ply, rec)
        else
            recording[ply] = nil
            EndLine(rec)
            R.Build()
            R.Save()
        end
    end
end)
