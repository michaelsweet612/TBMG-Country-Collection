--[[===========================================================================
    TBMG route planner (server)
    ---------------------------------------------------------------------------
    Finds a drivable route between two points on ANY map, with no navmesh.
    The map is explored as a grid: a square is drivable if there is flat-enough
    ground with room for a car, and two squares are joined if a car-sized sweep
    between them is clear. Road textures are preferred over grass. Squares are
    remembered, so later trips are planned much faster.

        TBMG_NAV.Plan(fromPos, toPos, function(points, reached) ... end)

    points = smoothed list of ground positions (nil if the start is unusable),
    reached = false when the route only gets as close as a car can.
===========================================================================--]]

if not SERVER then return end

TBMG_NAV = TBMG_NAV or {}

local CELL       = 128
local MAX_EXPAND = 45000
local BUDGET     = 0.004      -- seconds of planning per server frame

local columns   = {}          -- "ix:iy" -> { node, ... } (one per height level)
local penalties = {}          -- "ix:iy" -> { untilTime, extraCost }
local queue     = {}

local function SolidMapOnly(e)
    return string.sub(e:GetClass(), 1, 5) == "func_"      -- map walls and doors, not props or cars
end

local function Ground(x, y, zTop, zBot)
    return util.TraceLine({ start = Vector(x, y, zTop), endpos = Vector(x, y, zBot), mask = MASK_SOLID_BRUSHONLY, filter = SolidMapOnly })
end

local function Box(from, to, half, height)
    return util.TraceHull({ start = from, endpos = to, mins = Vector(-half, -half, 0), maxs = Vector(half, half, height),
        mask = MASK_SOLID_BRUSHONLY, filter = SolidMapOnly })
end

local function IsWet(p)
    return bit.band(util.PointContents(p + Vector(0, 0, 10)), CONTENTS_WATER) ~= 0
end

local function IsRoad(p)
    if not (TBMG_TRAFFIC and TBMG_TRAFFIC.ProbeRoadSurface) then return false end
    local _, road = TBMG_TRAFFIC.ProbeRoadSurface(p)
    return road == true
end

-- Ground position near (x, y) where a car fits, or nil
local function FitCar(x, y, fromZ)
    local offsets = { { 0, 0 }, { 40, 0 }, { -40, 0 }, { 0, 40 }, { 0, -40 } }
    for _, o in ipairs(offsets) do
        local tr = Ground(x + o[1], y + o[2], fromZ + 72, fromZ - 130)
        if tr.Hit and not tr.StartSolid and not tr.HitSky and tr.HitNormal.z >= 0.8 then
            local p = tr.HitPos
            local room = Box(p + Vector(0, 0, 26), p + Vector(0, 0, 27), 44, 50)
            if not room.Hit and not room.StartSolid and not IsWet(p) then return p end
        end
    end
    return nil
end

local AROUND = {}
for i = 0, 7 do AROUND[#AROUND + 1] = Vector(math.cos(i * math.pi / 4), math.sin(i * math.pi / 4), 0) end

local function GetNode(ix, iy, fromZ)
    local key = ix .. ":" .. iy
    local col = columns[key]
    if not col then col = {} columns[key] = col end
    for _, n in ipairs(col) do
        if math.abs(n.z - fromZ) < 64 then return n.pos and n or nil end
    end

    local p = FitCar(ix * CELL, iy * CELL, fromZ)
    if not p then
        col[#col + 1] = { z = fromZ }          -- remember that nothing fits here
        return nil
    end
    for _, n in ipairs(col) do
        if n.pos and math.abs(n.z - p.z) < 48 then return n end
    end

    -- Squares hugging walls cost more, so routes stay towards the middle of the street
    local walls = 0
    for _, d in ipairs(AROUND) do
        local tr = util.TraceLine({ start = p + Vector(0, 0, 34), endpos = p + Vector(0, 0, 34) + d * 140, mask = MASK_SOLID_BRUSHONLY, filter = SolidMapOnly })
        if tr.Hit then walls = walls + (1 - tr.Fraction) end
    end

    local node = { pos = p, z = p.z, ix = ix, iy = iy, key = key, road = IsRoad(p), walls = walls, links = {} }
    col[#col + 1] = node
    return node
end

-- Can a car drive straight from a to b? (half = half the width of the corridor to check)
local function CanDrive(a, b, half)
    local flat = math.sqrt((b.x - a.x) ^ 2 + (b.y - a.y) ^ 2)
    if math.abs(b.z - a.z) > flat * 0.6 + 4 then return false end
    local tr = Box(a + Vector(0, 0, 26), b + Vector(0, 0, 26), half or 40, 44)
    if tr.Hit or tr.StartSolid then return false end
    local mid = (a + b) * 0.5
    local g = Ground(mid.x, mid.y, mid.z + 60, mid.z - 60)
    return g.Hit and math.abs(g.HitPos.z - mid.z) <= 30
end
TBMG_NAV.CanDrive = CanDrive

-- ------------------------------------------------------------------ A*
local function HeapPush(h, f, v)
    local i = #h + 1
    h[i] = { f, v }
    while i > 1 do
        local p = math.floor(i / 2)
        if h[p][1] <= h[i][1] then break end
        h[p], h[i] = h[i], h[p]
        i = p
    end
end

local function HeapPop(h)
    local top = h[1]
    local last = table.remove(h)
    if #h > 0 then
        h[1] = last
        local i = 1
        while true do
            local l, r, best = i * 2, i * 2 + 1, i
            if h[l] and h[l][1] < h[best][1] then best = l end
            if h[r] and h[r][1] < h[best][1] then best = r end
            if best == i then break end
            h[i], h[best] = h[best], h[i]
            i = best
        end
    end
    return top[2]
end

local function Flat(a, b)
    return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2)
end

local STEPS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }

local function StartNode(pos)
    local tr = Ground(pos.x, pos.y, pos.z + 80, pos.z - 400)
    local z = tr.Hit and tr.HitPos.z or pos.z
    local bx, by = math.floor(pos.x / CELL + 0.5), math.floor(pos.y / CELL + 0.5)
    local best, bestD = nil, math.huge
    for dx = -1, 1 do
        for dy = -1, 1 do
            local n = GetNode(bx + dx, by + dy, z)
            if n and Flat(n.pos, pos) < bestD then best, bestD = n, Flat(n.pos, pos) end
        end
    end
    return best
end

local function NearestDrivable(goal)
    local bx, by = math.floor(goal.x / CELL + 0.5), math.floor(goal.y / CELL + 0.5)
    for ring = 0, 7 do
        local best, bestD = nil, math.huge
        for dx = -ring, ring do
            for dy = -ring, ring do
                if math.max(math.abs(dx), math.abs(dy)) == ring then
                    local n = GetNode(bx + dx, by + dy, goal.z)
                    if n and Flat(n.pos, goal) < bestD then best, bestD = n, Flat(n.pos, goal) end
                end
            end
        end
        if best then return best.pos end
    end
    return goal
end

local function Search(job)
    local start = StartNode(job.from)
    if not start then return nil, false end
    local goal = NearestDrivable(job.to)
    job.target = goal
    local exact = Flat(goal, job.to) <= 160

    local open, g, parent, closed = {}, { [start] = 0 }, {}, {}
    local best, bestH = start, Flat(start.pos, goal)
    HeapPush(open, bestH, start)
    local expanded, reached, improvedAt = 0, false, 0

    while open[1] and expanded < MAX_EXPAND do
        local cur = HeapPop(open)
        if not closed[cur] then
            closed[cur] = true
            expanded = expanded + 1

            local h = Flat(cur.pos, goal)
            if h < bestH then
                if h < bestH - 64 then improvedAt = expanded end
                best, bestH = cur, h
            end
            if h <= 140 and math.abs(cur.z - goal.z) < 220 then best, reached = cur, exact break end
            if bestH < 700 and expanded - improvedAt > 2500 then break end     -- walled off: settle for closest

            for _, s in ipairs(STEPS) do
                local n = GetNode(cur.ix + s[1], cur.iy + s[2], cur.z)
                if n and not closed[n] then
                    local ok = cur.links[n]
                    if ok == nil then
                        ok = CanDrive(cur.pos, n.pos)
                        cur.links[n] = ok
                        n.links[cur] = ok
                    end
                    if ok then
                        local cost = cur.pos:Distance(n.pos) * (n.road and 1 or 1.6) * (1 + n.walls * 0.55)
                        local pen = penalties[n.key]
                        if pen and pen[1] > CurTime() then cost = cost + pen[2] end
                        local tentative = g[cur] + cost
                        if tentative < (g[n] or math.huge) then
                            g[n] = tentative
                            parent[n] = cur
                            HeapPush(open, tentative + Flat(n.pos, goal) * 1.15, n)
                        end
                    end
                end
            end

            if expanded % 16 == 0 and SysTime() > job.deadline then coroutine.yield() end
        end
    end

    local chain = {}
    local n = best
    while n do
        table.insert(chain, 1, n)
        n = parent[n]
    end
    return chain, reached
end

-- ------------------------------------------------------------------ tidy up the grid zig-zags
-- Nudge the line sideways, away from whichever wall is closer
local function KeepClear(pts, job)
    for _ = 1, 3 do
        local out = { pts[1] }
        for k = 2, #pts - 1 do
            local p = pts[k]
            local dir = pts[k + 1] - pts[k - 1]
            dir.z = 0
            dir:Normalize()
            local side = Vector(-dir.y, dir.x, 0)
            local function Room(d)
                local from = p + Vector(0, 0, 34)
                return util.TraceLine({ start = from, endpos = from + d * 170, mask = MASK_SOLID_BRUSHONLY, filter = SolidMapOnly }).Fraction * 170
            end
            local left, right = Room(side), Room(side * -1)
            if left < 150 or right < 150 then p = p + side * math.Clamp((left - right) * 0.5, -48, 48) end
            out[k] = p
            if k % 24 == 0 and SysTime() > job.deadline then coroutine.yield() end
        end
        out[#pts] = pts[#pts]
        for k = 2, #out - 1 do out[k] = out[k - 1] * 0.25 + out[k] * 0.5 + out[k + 1] * 0.25 end
        pts = out
    end
    return pts
end

local function StraightOk(a, b, needRoad)
    local len = a:Distance(b)
    local steps = math.max(1, math.ceil(len / 128))
    local prev = a
    for i = 1, steps do
        local p = LerpVector(i / steps, a, b)
        local tr = Ground(p.x, p.y, p.z + 60, p.z - 90)
        if not tr.Hit or tr.StartSolid then return false end
        p = tr.HitPos
        if not CanDrive(prev, p, 84) or (needRoad and not IsRoad(p)) then return false end
        prev = p
    end
    return true
end

local function Smooth(chain, job)
    local corners = { chain[1].pos }
    local i = 1
    while i < #chain do
        local j = math.min(#chain, i + 9)
        while j > i + 1 do
            local road = true
            for k = i, j do road = road and chain[k].road end
            if StraightOk(chain[i].pos, chain[j].pos, road) then break end
            j = j - 1
        end
        corners[#corners + 1] = chain[j].pos
        i = j
        if SysTime() > job.deadline then coroutine.yield() end
    end

    -- Evenly spaced points, then round the corners off
    local pts = { corners[1] }
    for c = 2, #corners do
        local a, b = corners[c - 1], corners[c]
        local steps = math.max(1, math.ceil(a:Distance(b) / 80))
        for s = 1, steps do pts[#pts + 1] = LerpVector(s / steps, a, b) end
    end
    for _ = 1, 4 do
        local out = { pts[1] }
        for k = 2, #pts - 1 do out[k] = pts[k - 1] * 0.25 + pts[k] * 0.5 + pts[k + 1] * 0.25 end
        out[#pts] = pts[#pts]
        pts = out
    end
    return KeepClear(pts, job)
end

local function Run(job)
    local chain, reached = Search(job)
    if not chain then return nil, false end
    local pts = Smooth(chain, job)
    if reached and CanDrive(pts[#pts], job.target) then pts[#pts + 1] = job.target end
    return pts, reached
end

function TBMG_NAV.Plan(from, to, callback)
    local job = { from = from, to = to, callback = callback }
    job.co = coroutine.create(function() return Run(job) end)
    queue[#queue + 1] = job
    return job
end

--- Makes routes avoid a spot for a while (used when a car got stuck there)
function TBMG_NAV.Avoid(pos, seconds, cost)
    local bx, by = math.floor(pos.x / CELL + 0.5), math.floor(pos.y / CELL + 0.5)
    penalties[bx .. ":" .. by] = { CurTime() + (seconds or 60), cost or 900 }
end

hook.Add("Think", "TBMG_NavPlanner", function()
    local job = queue[1]
    if not job then return end
    job.deadline = SysTime() + BUDGET
    local ok, pts, reached = coroutine.resume(job.co)
    if not ok then
        ErrorNoHalt("[TBMG_NAV] " .. tostring(pts) .. "\n")
        table.remove(queue, 1)
        job.callback(nil, false)
    elseif coroutine.status(job.co) == "dead" then
        table.remove(queue, 1)
        job.callback(pts, reached)
    end
end)

hook.Add("PostCleanupMap", "TBMG_NavForget", function()
    columns, penalties, queue = {}, {}, {}
end)

--- A distance written the way this player has chosen (kilometers or miles)
function TBMG_DistanceFor(ply, units)
    local km = not (IsValid(ply) and ply.GetInfoNum) or ply:GetInfoNum("tbmg_speed_kmh", 1) ~= 0
    if km then return math.floor(units * 0.0254) .. " m" end
    return math.floor(units / 12) .. " ft"
end
