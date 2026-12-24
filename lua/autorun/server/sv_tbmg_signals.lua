--[[ Traffic lights that count the cars: they stay green one way until the other way has a queue.
     Which junctions there are comes from the road finder (sv_tbmg_roads.lua). ]]

if not SERVER then return end

TBMG_SIGNALS = TBMG_SIGNALS or {}
local S = TBMG_SIGNALS

local GREEN, YELLOW, RED = 0, 1, 2
local MIN_GREEN, MAX_GREEN = 5, 15          -- seconds, when somebody is waiting the other way
local lights = {}                           -- [junction id] = { phase, stage, since, posts }
local stops = {}                            -- [junction id] = which way stops: 1 EW, 2 NS, 3 all-way (4-way stop)

--- "1": only on our own maps, "2": on any map with roads, "0": off
local function Enabled()
    local cv = GetConVar("tbmg_signals")
    local mode = cv and cv:GetInt() or 1
    return mode == 2 or (mode == 1 and string.StartWith(game.GetMap(), "tbmg_"))
end

local function PhaseOf(dx, dy) return math.abs(dx) >= math.abs(dy) and 1 or 2 end       -- east-west, or north-south

--- the colour facing a driver coming the way (dx, dy), or nil where there are no lights
function S.State(j, dx, dy, ent)
    local stop = stops[j]
    if stop then
        if (stop ~= 3 and PhaseOf(dx, dy) ~= stop) or not IsValid(ent) then return nil end
        -- stand a moment at the line, then take a turn like at any junction
        local now = CurTime()
        if ent.TBMG_StopAt == j and now > ent.TBMG_StopTill and now - ent.TBMG_StopTill < 8 then return nil end
        if (ent.TBMG_StopAt ~= j or now - ent.TBMG_StopTill >= 8) and ent:GetVelocity():Length2D() < 40 then
            ent.TBMG_StopAt, ent.TBMG_StopTill = j, now + 1.2
        end
        return "red"
    end
    local l = lights[j]
    if not l then return nil end
    if PhaseOf(dx, dy) ~= l.phase or l.stage == RED then return "red" end
    return l.stage == YELLOW and "yellow" or "green"
end

--- on tbmg_main_city the lights are part of the map: only say which way is green (cl_tbmg_signals.lua draws the lamps)
local function BuiltIn() return game.GetMap() == "tbmg_main_city" and TBMG_MAPDATA ~= nil end

local function Show(l)
    if l.index then SetGlobalInt("tbmg_sig_" .. l.index, l.phase * 4 + l.stage) end
    for _, post in ipairs(l.posts) do
        if IsValid(post.ent) then
            local state = (post.phase == l.phase) and l.stage or RED
            if post.ent:GetNWInt("State", -1) ~= state then post.ent:SetNWInt("State", state) end
        end
    end
end

local function Clear()
    if BuiltIn() then
        for i = 1, #TBMG_MAPDATA.signals do SetGlobalInt("tbmg_sig_" .. i, 0) end
    end
    for _, l in pairs(lights) do
        for _, post in ipairs(l.posts) do SafeRemoveEntity(post.ent) end
    end
    lights, stops = {}, {}
end

--- put a set of lights on every junction of three or more roads
function S.Place()
    Clear()
    if not (Enabled() and TBMG_ROADS and TBMG_ROADS.Junctions) then return end
    if BuiltIn() then
        for _, sign in ipairs(TBMG_MAPDATA.stops or {}) do                  -- each STOP sign, at the junction it stands by
            local bestDist, bestId = 520 * 520, nil
            for id, j in pairs(TBMG_ROADS.Junctions) do
                local d = (j.x - sign.x) ^ 2 + (j.y - sign.y) ^ 2
                if d < bestDist and not j.highway then bestDist, bestId = d, id end
            end
            if bestId then
                if stops[bestId] and stops[bestId] ~= sign.phase then
                    stops[bestId] = 3                                        -- both EW and NS stop signs = 4-way stop
                else
                    stops[bestId] = sign.phase
                end
            end
        end
        for index, spot in ipairs(TBMG_MAPDATA.signals) do
            local best, bestDist, bestId = nil, 500 * 500, nil
            for id, j in pairs(TBMG_ROADS.Junctions) do
                local d = (j.x - spot.x) ^ 2 + (j.y - spot.y) ^ 2
                if d < bestDist and not j.highway then best, bestDist, bestId = j, d, id end
            end
            if best then
                local l = { phase = math.random(1, 2), stage = GREEN, since = CurTime() - math.random() * 4, posts = {},
                            index = index, x = best.x, y = best.y, z = best.z, approaches = best.approaches }
                lights[bestId] = l
                Show(l)
            end
        end
        return
    end
    for id, j in pairs(TBMG_ROADS.Junctions) do
        local ways = {}
        for _, a in ipairs(j.approaches) do ways[PhaseOf(a.dx, a.dy)] = true end
        if not j.highway and #j.approaches >= 3 and ways[1] and ways[2] then
            local l = { phase = math.random(1, 2), stage = GREEN, since = CurTime() - math.random() * 4, posts = {}, x = j.x, y = j.y, z = j.z, approaches = j.approaches }
            for _, a in ipairs(j.approaches) do
                -- on the pavement to the right of the lane, just before the junction
                local at = a.pos + Vector(a.dy, -a.dx, 0) * 180 - Vector(a.dx, a.dy, 0) * 20
                local tr = util.TraceLine({ start = at + Vector(0, 0, 120), endpos = at - Vector(0, 0, 120), mask = MASK_SOLID_BRUSHONLY })
                local ent = ents.Create("ent_tbmg_signal")
                if IsValid(ent) then
                    ent:SetPos(tr.Hit and tr.HitPos or at)
                    ent:SetAngles(Angle(0, math.deg(math.atan2(a.dy, a.dx)), 0))
                    ent:Spawn()
                    l.posts[#l.posts + 1] = { ent = ent, phase = PhaseOf(a.dx, a.dy) }
                end
            end
            lights[id] = l
            Show(l)
        end
    end
end

--- how many vehicles are queued at the stop lines, each way
local function Waiting(l, cars)
    local n = { 0, 0 }
    for _, p in ipairs(cars) do
        for _, a in ipairs(l.approaches) do
            local rx, ry = p.x - a.pos.x, p.y - a.pos.y
            local before = -(rx * a.dx + ry * a.dy)                    -- how far short of the line
            if before > -40 and before < 800 and math.abs(rx * a.dy - ry * a.dx) < 130 and math.abs(p.z - a.pos.z) < 120 then
                local phase = PhaseOf(a.dx, a.dy)
                n[phase] = n[phase] + 1
                break
            end
        end
    end
    return n
end

timer.Create("TBMG_Signals", 0.25, 0, function()
    if not next(lights) then return end
    local now = CurTime()
    local cars = {}
    if TBMG_ROADS and TBMG_ROADS.Driving then
        for car, t in pairs(TBMG_ROADS.Driving) do
            if IsValid(car) and now - t < 1.5 then cars[#cars + 1] = car:GetPos() end
        end
    end
    local players = player.GetAll()
    for _, ply in ipairs(players) do
        if ply:InVehicle() then cars[#cars + 1] = ply:GetPos() end
    end
    for _, l in pairs(lights) do
        local n = Waiting(l, cars)
        local mine, other = n[l.phase], n[3 - l.phase]
        local held = now - l.since
        if l.stage == GREEN then
            if other > 0 and held >= MIN_GREEN and (mine == 0 or held >= MAX_GREEN or other >= mine + 2) then
                l.stage, l.since = YELLOW, now
                Show(l)
            end
        elseif l.stage == YELLOW then
            if held >= 2.4 then l.stage, l.since = RED, now Show(l) end
        elseif held >= 1.2 then
            l.phase, l.stage, l.since = 3 - l.phase, GREEN, now
            Show(l)
        end
    end
end)

hook.Add("TBMG_RoadsBuilt", "TBMG_Signals", function() timer.Create("TBMG_Signals_Place", 1, 1, S.Place) end)
hook.Add("PostCleanupMap", "TBMG_Signals", function() timer.Create("TBMG_Signals_Place", 1, 1, S.Place) end)
cvars.AddChangeCallback("tbmg_signals", function() S.Place() end, "TBMG_Signals")
