--[[===========================================================================
    The things that work in TbMg City:

      the fountain and its button, the manhole covers, the officers' gate at the police department,
      the bank vault's alarm, the road by the bank (blow it open and cars use the other side), a driver
      who sometimes pulls into the gas station, the hot dog machine, and the frights at the Haunted Mansion.

    The map marks where everything is with named entities (tools/map/*.py).
===========================================================================--]]

if not SERVER then return end

util.AddNetworkString("tbmg_ghost_stare")
util.AddNetworkString("tbmg_mansion_keypad_open")
util.AddNetworkString("tbmg_mansion_keypad_code")
util.AddNetworkString("tbmg_mansion_keypad_result")

TBMG_PLACES = TBMG_PLACES or {}
local P = TBMG_PLACES

local ours
local function ourMap()
    if ours == nil then ours = string.StartWith(game.GetMap(), "tbmg_main_city") end
    return ours
end
if not ourMap() then return end                  -- nothing here runs on any other map

local function mark(name)
    local e = ents.FindByName(name)[1]
    return IsValid(e) and e or nil
end

local function markPos(name)
    local e = mark(name)
    return e and e:GetPos() or nil
end

local function within(pos, a, b)
    return pos.x >= math.min(a.x, b.x) and pos.x <= math.max(a.x, b.x)
        and pos.y >= math.min(a.y, b.y) and pos.y <= math.max(a.y, b.y)
        and pos.z >= math.min(a.z, b.z) and pos.z <= math.max(a.z, b.z)
end

-- ============================================================================
-- SETTING UP (and starting over when the map is cleaned)
-- ============================================================================
local function setup()
    if not ourMap() then return end
    P.Scared, P.VaultOpen, P.Ghost, P.GhostRest = false, false, nil, 0
    if timer.Exists("TBMG_Haunt") then timer.UnPause("TBMG_Haunt") end        -- the scare can happen once more
    P.Manholes = {}
    P.GateState = {}                                                          -- manual lever gates start CLOSED (down)
    P.LeverAnim = {}
    SetGlobalBool("tbmg_fountain", false)
    SetGlobalFloat("tbmg_alarm_until", 0)
    SetGlobalInt("tbmg_haunt_round", GetGlobalInt("tbmg_haunt_round", 0) + 1)
    for _, pair in ipairs({ { "tbmg_fountain_pos", "tbmg_fountain" }, { "tbmg_vault_pos", "tbmg_vault" },
            { "tbmg_haunt_a", "tbmg_haunt_a" }, { "tbmg_haunt_b", "tbmg_haunt_b" },
            { "tbmg_blood_a", "tbmg_blood_a" }, { "tbmg_blood_b", "tbmg_blood_b" },
            { "tbmg_bath_a", "tbmg_bath_a" }, { "tbmg_bath_b", "tbmg_bath_b" },
            { "tbmg_ritual_a", "tbmg_ritual_a" }, { "tbmg_ritual_b", "tbmg_ritual_b" }, { "tbmg_ritual_spot", "tbmg_ritual_spot" } }) do
        SetGlobalVector(pair[1], markPos(pair[2]) or vector_origin)
    end
end

hook.Add("InitPostEntity", "TBMG_Places", function() timer.Simple(1, setup) end)
hook.Add("PostCleanupMap", "TBMG_Places", function()
    P.Visitor = nil
    timer.Simple(0.2, setup)
end)

-- ============================================================================
-- MANHOLE COVERS: up a little way, then across
-- ============================================================================
local LIFT, SLIDE = 9, 104

local function moveManhole(ent)
    local m = P.Manholes[ent]
    if not m then
        m = { home = ent:GetPos(), t = 0, want = 0 }
        P.Manholes[ent] = m
    end
    m.want = m.want == 0 and 1 or 0
    ent:EmitSound("doors/door_metal_gate_move1.wav", 75, 70)
end

hook.Add("Think", "TBMG_Manholes", function()
    if not P.Manholes then return end
    for ent, m in pairs(P.Manholes) do
        if not IsValid(ent) then
            P.Manholes[ent] = nil
        elseif m.t ~= m.want then
            m.t = math.Approach(m.t, m.want, FrameTime() / 1.6)
            local up = math.min(1, m.t / 0.25)                       -- the first quarter lifts, the rest slides
            local across = math.Clamp((m.t - 0.25) / 0.75, 0, 1)
            ent:SetPos(m.home + Vector(across * SLIDE, 0, up * LIFT))
            if m.t == m.want then ent:EmitSound("doors/door_metal_thin_close2.wav", 70, 70) end
        end
    end
end)

-- ============================================================================
-- PRESSING THINGS
-- ============================================================================
local function officer(ent)
    if not IsValid(ent) then return false end
    if ent:IsPlayer() then
        return MCPD_POLICE ~= nil and MCPD_POLICE.IsPlayerOnDuty ~= nil and MCPD_POLICE.IsPlayerOnDuty(ent)
    end
    if MCPD_POLICE and MCPD_POLICE.IsMCPD and MCPD_POLICE.IsMCPD(ent) then return true end
    return string.StartWith(ent:GetClass(), "ent_mcpd_cruiser") or string.StartWith(ent:GetClass(), "ent_mcpd_swat_van")
end

local dogs = {}

local function serveHotdog(button)
    local at = markPos("tbmg_hotdog_tray")
    if not at then return end
    for i = #dogs, 1, -1 do
        if not IsValid(dogs[i]) then table.remove(dogs, i) end
    end
    if #dogs >= 4 then table.remove(dogs, 1):Remove() end              -- never a pile of them
    local dog = ents.Create("ent_tbmg_hotdog")
    if not IsValid(dog) then return end
    dog:SetPos(at)
    dog:Spawn()
    dogs[#dogs + 1] = dog
    button:EmitSound("buttons/button14.wav", 70)
end

-- ============================================================================
-- MANUAL LEVER-OPERATED GATES (DOWN = CLOSED, UP = OPEN)
-- ============================================================================
local function toggleLeverGate(gateName, srcEnt)
    P.GateState = P.GateState or {}
    P.LeverAnim = P.LeverAnim or {}
    local isOpen = not (P.GateState[gateName] == true)
    P.GateState[gateName] = isOpen
    local cmd = isOpen and "Open" or "Close"
    for _, leaf in ipairs(ents.FindByName(gateName)) do
        if IsValid(leaf) then leaf:Fire(cmd) end
    end
    if IsValid(srcEnt) then
        srcEnt:EmitSound(isOpen and "buttons/lever1.wav" or "buttons/lever7.wav", 75, 95)
    end
    -- Animate every lever prop linked to this gate: UP (-45 pitch) = OPEN, DOWN (+45 pitch) = CLOSED
    local prefix = "tbmg_lever_prop_" .. gateName .. "_"
    for i = 1, 4 do
        for _, prop in ipairs(ents.FindByName(prefix .. i)) do
            if IsValid(prop) then
                local ang = prop:GetAngles()
                P.LeverAnim[prop] = { targetPitch = isOpen and -45 or 45, yaw = ang.y, roll = ang.r }
            end
        end
    end
end

hook.Add("Think", "TBMG_GateLevers", function()
    if not P.LeverAnim then return end
    for prop, st in pairs(P.LeverAnim) do
        if not IsValid(prop) then
            P.LeverAnim[prop] = nil
        else
            local ang = prop:GetAngles()
            local nextPitch = math.Approach(ang.p, st.targetPitch, FrameTime() * 260)
            prop:SetAngles(Angle(nextPitch, st.yaw, st.roll))
            if nextPitch == st.targetPitch then P.LeverAnim[prop] = nil end
        end
    end
end)

hook.Add("PlayerUse", "TBMG_Places", function(ply, ent)
    if not ourMap() or not IsValid(ent) then return end
    local name = ent:GetName() or ""
    local leverGate = string.match(name, "^tbmg_lever_btn_(.+)_%d+$")
        or string.match(name, "^tbmg_lever_prop_(.+)_%d+$")
    local manhole = string.StartWith(name, "tbmg_manhole_")
    if name == "tbmg_mansion_keypad" then
        local now = CurTime()
        if (ply.TBMG_NextKeypad or 0) > now then return end
        ply.TBMG_NextKeypad = now + 0.6
        ent:EmitSound("buttons/button15.wav", 65, 110)
        net.Start("tbmg_mansion_keypad_open")
        net.Send(ply)
        return
    end
    if not manhole and not leverGate and name ~= "tbmg_fountain_button" and name ~= "tbmg_vault_button" and name ~= "tbmg_hotdog_button" then return end
    local now = CurTime()
    if (ent.TBMG_NextUse or 0) > now then
        ent.TBMG_NextUse = now + (manhole and 0.5 or 0.3)            -- holding E does it once
        if name == "tbmg_vault_button" then return false end
        return
    end
    ent.TBMG_NextUse = now + (manhole and 1.7 or leverGate and 0.8 or name == "tbmg_vault_button" and 3 or name == "tbmg_hotdog_button" and 1.5 or 0.6)

    if leverGate then
        toggleLeverGate(leverGate, ent)
    elseif manhole then
        moveManhole(ent)
    elseif name == "tbmg_hotdog_button" then
        serveHotdog(ent)
    elseif name == "tbmg_fountain_button" then
        SetGlobalBool("tbmg_fountain", not GetGlobalBool("tbmg_fountain", false))
        ent:EmitSound("buttons/button9.wav", 75)
    else
        P.VaultOpen = not P.VaultOpen
        ent:EmitSound("doors/door_metal_gate_move1.wav", 80, 55)
        if P.VaultOpen and not officer(ply) then
            SetGlobalFloat("tbmg_alarm_until", CurTime() + 25)
        end
    end
end)

-- ============================================================================
-- THE OFFICERS' GATES (MCPD + MAIN COUNTRY SHERIFF DEPARTMENT)
-- ============================================================================
timer.Create("TBMG_PoliceGate", 0.6, 0, function()
    if not ourMap() then return end
    for _, pair in ipairs({
        { "tbmg_police_gate_at", "tbmg_police_gate" },
        { "tbmg_sheriff_gate_at", "tbmg_sheriff_gate" },
    }) do
        local at = markPos(pair[1])
        local gate = mark(pair[2])
        if at and gate then
            local near = false
            for _, e in ipairs(ents.FindInSphere(at, 330)) do
                if officer(e) then near = true break end
            end
            if near ~= (gate.TBMG_Open == true) then
                gate.TBMG_Open = near
                gate:Fire(near and "Open" or "Close")
            end
        end
    end
end)

-- ============================================================================
-- THE ROAD BY THE BANK: while it is broken the lane cars drive round the hole
-- ============================================================================
timer.Create("TBMG_BrokenRoad", 1, 0, function()
    if not ourMap() or not TBMG_ROADS then return end
    local a, b, to = markPos("tbmg_detour_a"), markPos("tbmg_detour_b"), markPos("tbmg_detour_to")
    if not (a and b and to) then TBMG_ROADS.Detour = nil return end
    if #ents.FindByName("tbmg_road_chunk") < 6 then
        TBMG_ROADS.Detour = { x0 = a.x, y0 = a.y, x1 = b.x, y1 = b.y, y = to.y }
    else
        TBMG_ROADS.Detour = nil
    end
end)

-- ============================================================================
-- A DRIVER PULLS INTO THE GAS STATION, SITS A COUPLE OF MINUTES AND GOES
-- ============================================================================
local RIDE = Vector(0, 0, 22)
local DRIVE_SPEED = 170
local WAIT_AT = 6                -- the marker by the pumps

local function trafficOn()
    local mode = GetConVar("tbmg_traffic_mode")
    local bg = GetConVar("tbmg_bg_traffic")
    return (mode and mode:GetString() ~= "off") or (bg and bg:GetBool())
end

local function path()
    local pts = {}
    for i = 1, 20 do
        local at = markPos(string.format("tbmg_gas_%02d", i))
        if not at then break end
        pts[#pts + 1] = at + RIDE
    end
    return pts
end

local function let_go(v)
    if IsValid(v.car) then
        local phys = v.car:GetPhysicsObject()
        if IsValid(phys) then
            phys:EnableMotion(true)
            phys:Wake()
        end
    end
    P.Visitor = nil
end

function P.SendVisitor()
    local pts = path()
    if #pts < WAIT_AT or not TBMG_TRAFFIC or not TBMG_TRAFFIC.SpawnCivilianCar then return false end
    local car = TBMG_TRAFFIC.SpawnCivilianCar(pts[1] - RIDE, (pts[2] - pts[1]):Angle().y, nil, false)
    if not IsValid(car) then return false end
    car.BailedOut = true                     -- its own driving stays out of this
    local phys = car:GetPhysicsObject()
    if IsValid(phys) then phys:EnableMotion(false) end
    car:SetPos(pts[1])
    P.Visitor = { car = car, pts = pts, i = 1, health = car:Health() }
    return true
end

timer.Create("TBMG_GasVisit", 45, 0, function()
    if not ourMap() or P.Visitor or not trafficOn() or math.random() > 0.35 then return end
    P.SendVisitor()
end)

hook.Add("Think", "TBMG_GasVisit", function()
    local v = P.Visitor
    if not v then return end
    local car = v.car
    if not IsValid(car) then P.Visitor = nil return end
    if IsValid(car.PlayerDriver) or car:Health() < v.health then let_go(v) return end
    if v.waitUntil then
        if CurTime() < v.waitUntil then return end
        v.waitUntil = nil
    end
    local to = v.pts[v.i + 1]
    if not to then
        car:Remove()
        P.Visitor = nil
        return
    end
    local pos = car:GetPos()
    local dir = to - pos
    local left = dir:Length()
    if left > 1 then
        dir:Normalize()
        local yaw = Angle(0, dir:Angle().y - 90, 0)             -- the model's nose points along +Y
        -- wait while somebody or something is in the way
        local nose = pos + dir * 90
        for _, e in ipairs(ents.FindInSphere(nose, 45)) do
            if e ~= car and (e:IsPlayer() or e:IsNPC() or e:IsVehicle()) then return end
        end
        car:SetPos(pos + dir * math.min(left, DRIVE_SPEED * FrameTime()))
        car:SetAngles(LerpAngle(math.min(1, FrameTime() * 4), car:GetAngles(), yaw))
    else
        v.i = v.i + 1
        if v.i == WAIT_AT then v.waitUntil = CurTime() + math.Rand(90, 150) end
    end
end)

-- ============================================================================
-- THE HAUNTED MANSION
-- ============================================================================
local function scare()
    local door, peek = markPos("tbmg_haunt_door"), mark("tbmg_haunt_peek")
    if not door then return end
    -- his laugh, slowed right down, from all round the hall
    for i, pitch in ipairs({ 62, 55 }) do
        sound.Play("vo/ravenholm/madlaugh0" .. (i + 1) .. ".wav", door + Vector(0, 0, 40), 110, pitch, 1)
    end
    if not peek then return end
    local out = peek:GetPos()
    local yaw = math.Round(peek:GetAngles().y)
    local hidden = out + Vector(-70, 0, 0)
    local bones = ents.Create("prop_dynamic")
    if not IsValid(bones) then return end
    bones:SetModel("models/player/skeleton.mdl")
    bones:SetPos(hidden)
    bones:SetAngles(Angle(0, yaw, 0))
    bones:SetKeyValue("DisableBoneFollowers", "1")          -- only there to be seen
    bones:Spawn()
    local start = CurTime() + 0.25
    hook.Add("Think", bones, function()
        local t = CurTime() - start
        if t > 0.75 then bones:Remove() return end
        local f = math.Clamp(t < 0.45 and t / 0.12 or (0.75 - t) / 0.12, 0, 1)
        bones:SetPos(LerpVector(f, hidden, out))
    end)
end

timer.Create("TBMG_Haunt", 0.15, 0, function()
    if P.Scared then timer.Pause("TBMG_Haunt") return end              -- done for this round: stop looking
    local door = markPos("tbmg_haunt_door")
    if not door then return end
    for _, ply in ipairs(player.GetAll()) do
        local d = ply:GetPos() - door
        if ply:Alive() and ply:GetMoveType() ~= MOVETYPE_NOCLIP and math.abs(d.x) < 150 and d.y > -60 and d.y < 130 and math.abs(d.z) < 90 then
            P.Scared = true
            scare()
            return
        end
    end
end)

net.Receive("tbmg_ghost_stare", function(_, ply)
    if not ourMap() or not IsValid(ply) or not ply:Alive() then return end
    if ply:GetMoveType() == MOVETYPE_NOCLIP then return end
    local now = CurTime()
    if now < (ply.TBMG_NextGhostStare or 0) then return end
    if IsValid(P.Ghost) or now < (P.GhostRest or 0) then return end
    local a, b, spot = markPos("tbmg_ritual_a"), markPos("tbmg_ritual_b"), markPos("tbmg_ritual_spot")
    if not (a and b and spot) then return end
    local plyPos = ply:GetPos()
    if not within(plyPos, a, b) or plyPos:DistToSqr(spot) > (450 * 450) then return end
    ply.TBMG_NextGhostStare = now + 20
    local ghost = ents.Create("ent_tbmg_ghost")
    if not IsValid(ghost) then return end
    ghost:SetPos(spot - Vector(0, 0, 24))
    ghost.Target = ply
    ghost:Spawn()
    P.Ghost = ghost
    P.GhostRest = now + 90
end)

-- ============================================================================
-- RICH MANSION FRONT GATE KEYPAD
-- ============================================================================
local MANSION_KEYPAD_CODE = "2007"

net.Receive("tbmg_mansion_keypad_code", function(_, ply)
    if not ourMap() or not IsValid(ply) or not ply:Alive() then return end
    local now = CurTime()
    if (ply.TBMG_NextKeypadSubmit or 0) > now then return end
    ply.TBMG_NextKeypadSubmit = now + 0.4
    local pad = mark("tbmg_mansion_keypad")
    if not IsValid(pad) or ply:GetPos():DistToSqr(pad:WorldSpaceCenter()) > (220 * 220) then return end
    local entered = string.sub(tostring(net.ReadString() or ""), 1, 8)
    local ok = (entered == MANSION_KEYPAD_CODE)
    if ok then
        pad:EmitSound("buttons/button9.wav", 75, 110)
        toggleLeverGate("tbmg_gate_front", pad)
    else
        pad:EmitSound("buttons/button10.wav", 75, 95)
    end
    net.Start("tbmg_mansion_keypad_result")
    net.WriteBool(ok)
    net.Send(ply)
end)
