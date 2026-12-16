--[[ The dashboard while you drive a TBMG vehicle: three round dials (revs and gear, speed, fuel).
     Tap C to see the controls, tap C twice for the small version.
     Every tank is full for now; fuel starts to matter when gas stations arrive (TBMG_FuelLevel). ]]

if not CLIENT then return end

--- How full this vehicle's tank is (0..1). Unlimited until gas stations are added.
function TBMG_FuelLevel(veh)
    return 1
end

local Compact = CreateClientConVar("tbmg_hud_compact", "0", true, false, "TBMG speedometer: 1 = small version")
local UseKm                     -- made by cl_tbmg_jeep_body.lua

local FACE   = Color(24, 19, 15, 205)
local RIM    = Color(158, 148, 138, 215)
local TICK   = Color(240, 240, 240, 230)
local WARM   = Color(232, 180, 80, 230)
local RED    = Color(225, 40, 30, 235)
local NEEDLE = Color(255, 201, 8)
local WHITE  = Color(255, 255, 255)
local BEAM   = Color(44, 122, 255)
local OFF    = Color(120, 112, 104, 120)
local PILL   = Color(52, 37, 26, 250)

-- ---- shapes -------------------------------------------------------------------------------
local function Poly(pts, col)
    local area = 0
    for i = 1, #pts do
        local a, b = pts[i], pts[i % #pts + 1]
        area = area + a.x * b.y - b.x * a.y
    end
    if area < 0 then                                -- DrawPoly only shows clockwise shapes
        local back = {}
        for i = #pts, 1, -1 do back[#back + 1] = pts[i] end
        pts = back
    end
    draw.NoTexture()
    surface.SetDrawColor(col.r, col.g, col.b, col.a or 255)
    surface.DrawPoly(pts)
end

--- a point `r` out from the middle at `deg` (0 = right, 90 = up)
local function At(cx, cy, r, deg)
    local a = math.rad(deg)
    return { x = cx + math.cos(a) * r, y = cy - math.sin(a) * r }
end

local function Disc(cx, cy, r, col)
    local pts = {}
    for i = 0, 47 do pts[#pts + 1] = At(cx, cy, r, -i * 7.5) end
    Poly(pts, col)
end

local function Ring(cx, cy, r, w, col)
    for i = 0, 71 do
        local a, b = i * 5, i * 5 + 5.4
        Poly({ At(cx, cy, r, a), At(cx, cy, r, b), At(cx, cy, r - w, b), At(cx, cy, r - w, a) }, col)
    end
end

local function Tick(cx, cy, deg, r0, r1, w, col)
    local side = At(0, 0, w / 2, deg + 90)
    local a, b = At(cx, cy, r0, deg), At(cx, cy, r1, deg)
    Poly({ { x = a.x + side.x, y = a.y + side.y }, { x = b.x + side.x, y = b.y + side.y },
           { x = b.x - side.x, y = b.y - side.y }, { x = a.x - side.x, y = a.y - side.y } }, col)
end

local function Needle(cx, cy, deg, len, s)
    local side = At(0, 0, 3.6 * s, deg + 90)
    local tip, tail = At(cx, cy, len, deg), At(cx, cy, 14 * s, deg + 180)
    Poly({ { x = tail.x + side.x, y = tail.y + side.y }, tip, { x = tail.x - side.x, y = tail.y - side.y } }, NEEDLE)
    Disc(cx, cy, 11 * s, NEEDLE)
    Disc(cx, cy, 5 * s, Color(30, 22, 12))
end

local fonts = {}
local function Font(size, weight)
    size = math.max(9, math.Round(size))
    local name = "TBMG_Dash_" .. size .. "_" .. weight
    if not fonts[name] then
        surface.CreateFont(name, { font = "Roboto", size = size, weight = weight, antialias = true })
        fonts[name] = true
    end
    return name
end

local function Label(text, x, y, size, weight, col)
    draw.SimpleText(text, Font(size, weight), x, y, col, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

-- ---- what the needles show ----------------------------------------------------------------
local GEARS = { 0, 140, 300, 500, 760, 1100, 1600, 2300 }   -- speed (units a second) where each gear starts

local function GearAndRevs(speed, reversing)
    if reversing then return "R", 0.9 + math.Clamp(speed / 300, 0, 1) * 4 end
    local g = 1
    while g < #GEARS - 1 and speed >= GEARS[g + 1] do g = g + 1 end
    local lo, hi = GEARS[g], GEARS[g + 1]
    local from = g == 1 and 0.9 or 2.6                       -- revs drop back after each change up
    return tostring(g), from + math.Clamp((speed - lo) / (hi - lo), 0, 1) * (6.3 - from)
end

local function Headlight(x, y, s, col)
    local pts = { { x = x, y = y - 12 * s } }
    for i = 0, 10 do pts[#pts + 1] = At(x, y, 12 * s, 90 + i * 18) end
    Poly(pts, col)
    surface.SetDrawColor(col.r, col.g, col.b, col.a or 255)
    for i = 0, 3 do surface.DrawRect(x + 5 * s, y - 11 * s + i * 6.4 * s, 14 * s, math.max(2, 3 * s)) end
end

local function Pump(x, y, s, col)
    surface.SetDrawColor(col.r, col.g, col.b, col.a or 255)
    surface.DrawRect(x - 13 * s, y - 16 * s, 18 * s, 32 * s)
    surface.DrawRect(x - 16 * s, y + 15 * s, 24 * s, 4 * s)
    surface.DrawRect(x + 5 * s, y - 2 * s, 8 * s, 3 * s)
    surface.DrawRect(x + 10 * s, y - 10 * s, 3 * s, 22 * s)
    surface.DrawRect(x + 7 * s, y - 16 * s, 6 * s, 7 * s)
    surface.SetDrawColor(FACE.r, FACE.g, FACE.b, 255)
    surface.DrawRect(x - 9 * s, y - 12 * s, 10 * s, 9 * s)
end

-- ---- the three dials. X, Y turn picture coordinates (767 x 316, as designed) into screen ones
local function Cluster(veh, s, right, bottom)
    local function X(x) return right - (738 - x) * s end
    local function Y(y) return bottom - (316 - y) * s end

    local speedU = veh.GetCabSpeed and math.abs(veh:GetCabSpeed()) or veh:GetVelocity():Length2D()
    local gear, revs = GearAndRevs(speedU, veh:GetNWBool("TBMG_Reversing", false))
    veh.TBMG_Revs = Lerp(math.min(1, FrameTime() * 8), veh.TBMG_Revs or revs, revs)

    -- revs and gear (left)
    local cx, cy = X(196), Y(252)
    Disc(cx, cy, 128 * s, FACE)
    Ring(cx, cy, 128 * s, 7 * s, RIM)
    for i = 0, 40 do
        local v = i / 5
        local col = v >= 7 and RED or v >= 5.6 and WARM or TICK
        Tick(cx, cy, 208 - v * 18.25, (i % 5 == 0 and 101 or 109) * s, 117 * s, (i % 5 == 0 and 3 or 1.5) * s, col)
    end
    for v = 0, 8 do
        local p = At(cx, cy, 87 * s, 208 - v * 18.25)
        Label(tostring(v), p.x, p.y, 21 * s, 300, WHITE)
    end
    Label(gear, X(200), Y(212), 66 * s, 900, Color(225, 225, 225))
    Label("AUTO", X(187), Y(288), 19 * s, 800, WHITE)
    Needle(cx, cy, 208 - veh.TBMG_Revs * 18.25, 108 * s, s)

    -- fuel (right)
    local fx, fy = X(608), Y(248)
    local fuel = math.Clamp(TBMG_FuelLevel(veh), 0, 1)
    Disc(fx, fy, 128 * s, FACE)
    Ring(fx, fy, 128 * s, 7 * s, RIM)
    for i = 0, 32 do
        local v = i / 32
        local col = v <= 0.13 and RED or v <= 0.25 and WARM or TICK
        Tick(fx, fy, -32 + v * 150, (i % 8 == 0 and 101 or 109) * s, 117 * s, (i % 8 == 0 and 3 or 1.5) * s, col)
    end
    for _, m in ipairs({ { "E", 0 }, { "1/2", 0.5 }, { "F", 1 } }) do
        local p = At(fx, fy, 87 * s, -32 + m[2] * 150)
        Label(m[1], p.x, p.y, 21 * s, 300, WHITE)
    end
    Pump(X(598), Y(212), s, Color(232, 232, 232))
    Needle(fx, fy, -32 + fuel * 150, 108 * s, s)

    -- speed (middle, in front)
    UseKm = UseKm or GetConVar("tbmg_speed_kmh")
    local km = not UseKm or UseKm:GetBool()
    local top, step = km and 220 or 140, km and 20 or 10
    local shown = speedU * (km and 0.09144 or 0.0568)
    local mx, my = X(399), Y(239)
    Disc(mx, my, 169 * s, FACE)
    Ring(mx, my, 169 * s, 8 * s, RIM)
    for i = 0, top / step * 5 do
        local v = i * step / 5
        local col = v >= top * 0.86 and WARM or TICK
        Tick(mx, my, 195 - v / top * 210, (i % 5 == 0 and 141 or 149) * s, 157 * s, (i % 5 == 0 and 3 or 1.5) * s, col)
    end
    for v = 0, top, step do
        local p = At(mx, my, 122 * s, 195 - v / top * 210)
        Label(tostring(v), p.x, p.y, 25 * s, 300, WHITE)
    end
    local lights = TBMG_JEEP_BODY and TBMG_JEEP_BODY.IsDark and TBMG_JEEP_BODY.IsDark(veh)
    Headlight(X(422), Y(162), s, lights and BEAM or OFF)
    veh.TBMG_Needle = Lerp(math.min(1, FrameTime() * 10), veh.TBMG_Needle or shown, shown)
    Needle(mx, my, 195 - math.Clamp(veh.TBMG_Needle / top, 0, 1.03) * 210, 144 * s, s)
    Label(TBMG_SpeedText and TBMG_SpeedText(speedU) or "", X(399), Y(268), 31 * s, 900, WHITE)

    -- the two keys
    for _, b in ipairs({ { 262, 396, "CONTROLS  [C]" }, { 430, 536, "COMPACT [CC]" } }) do
        draw.RoundedBox(math.floor(12 * s), X(b[1]) - 2, Y(290) - 2, (b[2] - b[1]) * s + 4, 23 * s + 4, RIM)
        draw.RoundedBox(math.floor(11 * s), X(b[1]), Y(290), (b[2] - b[1]) * s, 23 * s, PILL)
        Label(b[3], X((b[1] + b[2]) / 2), Y(301.5), 16 * s, 800, WHITE)
    end
end

local CONTROLS = {
    { "W", "Drive" }, { "S", "Brake, then reverse" }, { "A / D", "Steer" }, { "SPACE", "Handbrake" },
    { "SHIFT", "Boost" }, { "R or LEFT CLICK", "Horn / siren" }, { "E", "Get out" },
    { "C", "Show or hide this" }, { "C twice", "Small or big speedometer" },
}

local function ControlsBox(s, right, above)
    local w, row = 330 * s, 24 * s
    local h = #CONTROLS * row + 44 * s
    local x, y = right - w, above - h
    draw.RoundedBox(8, x, y, w, h, Color(24, 19, 15, 230))
    Label("CONTROLS", x + w / 2, y + 18 * s, 21 * s, 900, NEEDLE)
    for i, c in ipairs(CONTROLS) do
        local ly = y + 36 * s + (i - 0.5) * row
        draw.SimpleText(c[1], Font(17 * s, 900), x + 14 * s, ly, WHITE, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        draw.SimpleText(c[2], Font(17 * s, 500), x + w - 14 * s, ly, WHITE, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
    end
end

-- ---- in game ------------------------------------------------------------------------------
--- the vehicle you are DRIVING (taxi riders get the meter instead)
local function Driving()
    local ply = LocalPlayer()
    if not IsValid(ply) or not ply:InVehicle() then return nil end
    local seat = ply:GetVehicle()
    if not IsValid(seat) or not seat:GetNWBool("TBMG_IsTBMGSeat", false) or seat:GetNWBool("TBMG_IsTaxiSeat", false) then return nil end
    local veh = seat:GetNWEntity("TBMG_ParentVehicle")
    return IsValid(veh) and veh or nil
end

local DOUBLE = 0.3
local showControls, wasDown, lastTap, waiting = false, false, -10, nil

hook.Add("Think", "TBMG_Speedo_Keys", function()
    if not Driving() then showControls, wasDown, waiting = false, false, nil return end
    local down = input.IsKeyDown(KEY_C) and not IsValid(vgui.GetKeyboardFocus()) and not gui.IsGameUIVisible()
    local now = RealTime()
    if down and not wasDown then
        if now - lastTap <= DOUBLE then                       -- twice: the small one
            waiting, lastTap = nil, -10
            RunConsoleCommand("tbmg_hud_compact", Compact:GetBool() and "0" or "1")
        else
            waiting, lastTap = now + DOUBLE, now
        end
    end
    wasDown = down
    if waiting and now >= waiting then                        -- it was a single tap: the controls
        waiting = nil
        showControls = not showControls
    end
end)

-- C is for the speedometer while you drive, so it does not open the context menu
hook.Add("ContextMenuOpen", "TBMG_Speedo_NoContextMenu", function()
    if Driving() and input.IsKeyDown(KEY_C) then return false end
end)

hook.Add("HUDPaint", "TBMG_VehicleDriverHUD", function()
    local veh = Driving()
    if not veh then return end
    local base = ScrH() / 1080
    local s = base * (Compact:GetBool() and 0.48 or 0.82)
    Cluster(veh, s, ScrW() - 16 * base, ScrH())
    if showControls then ControlsBox(math.max(base, 0.75), ScrW() - 16 * base, ScrH() - 340 * s) end
end)
