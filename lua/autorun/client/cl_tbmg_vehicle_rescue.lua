--[[===========================================================================
    TBMG Emergency Vehicle Details (client only)
    ---------------------------------------------------------------------------
    Detail builders for the coroner van, the Type III ambulance and the fire
    engine.  The body shells come from cl_tbmg_vehicle_mesh.lua (same loft as
    every other vehicle); everything here sits ON that shell: compartment doors,
    windows, steps, ladders, grilles, bumpers, lights and stripes.  Wall items are
    placed from the same body outline (Meta), so nothing can float in mid-air.

    Load order: this file loads right after cl_tbmg_vehicle_mesh.lua (alphabetical).
===========================================================================--]]

if not CLIENT then return end

local M = TBMG_VEHMESH
if not (M and M.H and M.BUILD) then return end
local H, BUILD = M.H, M.BUILD

local RBox, V, Tri, Quad, C = H.RBox, H.V, H.Tri, H.Quad, H.C
local Meta, SidePath, SideRibbon, Seam, Handle, ArcBand = H.Meta, H.SidePath, H.SideRibbon, H.Seam, H.Handle, H.ArcBand
local Mirror, LightBar, Antenna, Plate = H.Mirror, H.LightBar, H.Antenna, H.Plate
local floor, pi, cos, sin = math.floor, math.pi, math.cos, math.sin

local AMBER  = { 246, 160, 28 }
local CHROME = { 206, 210, 218 }
local STEEL  = { 168, 172, 180 }
local ALU    = { 188, 192, 200 }
local ALU_D  = { 112, 116, 124 }
local GREY_D = { 72, 76, 84 }
local RED    = { 214, 24, 30 }
local LIME   = { 226, 232, 52 }
local GOLD   = { 232, 182, 56 }
local WHITE  = { 236, 238, 244 }
local LED_R, LED_W = { 255, 34, 34 }, { 226, 232, 246 }
local HEAD   = { 236, 240, 248 }

-- ---------------------------------------------------------------------------- helpers
-- Flat rectangle lying on the side wall (side s = +1 right / -1 left). The wall x is read at both ends, so it follows the body.
local function WallRect(buf, sp, s, ya, yb, z0, z1, col, lift)
    lift = lift or 0.12
    local xa, xb = s * (Meta(sp, ya).hw + lift), s * (Meta(sp, yb).hw + lift)
    local a, b = V(xa, ya, z0, s, 0, 0, col, 255, true), V(xb, yb, z0, s, 0, 0, col, 255, true)
    local c, d = V(xb, yb, z1, s, 0, 0, col, 255, true), V(xa, ya, z1, s, 0, 0, col, 255, true)
    if s > 0 then Quad(buf, a, b, c, d) else Quad(buf, a, d, c, b) end
end

-- Thin outline (door seam / window gasket) around a rectangle on the wall; ya < yb
local function WallFrame(buf, sp, s, ya, yb, z0, z1, t, col, lift)
    WallRect(buf, sp, s, ya, yb, z1 - t, z1, col, lift)
    WallRect(buf, sp, s, ya, yb, z0, z0 + t, col, lift)
    WallRect(buf, sp, s, ya, ya + t, z0, z1, col, lift)
    WallRect(buf, sp, s, yb - t, yb, z0, z1, col, lift)
end

-- One wall item (small box) placed on the wall at (y, z); off = distance in front of the wall
local function OnWall(buf, sp, s, y, z, hx, hy, hz, col, off, opts)
    RBox(buf, s * (Meta(sp, y).hw + (off or 0.5)), y, z, hx, hy, hz, col, opts or { p = 0.3, segU = 6, segV = 4 })
end

-- Reflective chevron band on a flat rear face (plane y, facing -Y); bands point up like the real marking
local function RearChevrons(buf, y, xHalf, zBase, rise, th, n, colA, colB)
    for k = 0, n - 1 do
        local col = (k % 2 == 0) and colA or colB
        local z0 = zBase + k * th
        for _, s in ipairs({ -1, 1 }) do
            local a, b = V(s * xHalf, y, z0, 0, -1, 0, col, 255, true), V(0, y, z0 + rise, 0, -1, 0, col, 255, true)
            local c, d = V(0, y, z0 + rise + th, 0, -1, 0, col, 255, true), V(s * xHalf, y, z0 + th, 0, -1, 0, col, 255, true)
            Quad(buf, a, b, c, d)
        end
    end
end

-- Aluminium ladder lying along Y (rails + rungs)
local function Ladder(buf, x, ya, yb, z, w, step)
    local cy = (ya + yb) * 0.5
    for _, s in ipairs({ -1, 1 }) do RBox(buf, x + s * w * 0.5, cy, z, 0.55, (yb - ya) * 0.5, 1.2, ALU, { p = 0.3, segU = 5, segV = 3 }) end
    local n = floor((yb - ya) / step)
    for i = 0, n do RBox(buf, x, ya + i * step, z - 0.2, w * 0.5, 0.45, 0.45, STEEL, { p = 0.4, segU = 5, segV = 3 }) end
end

-- Axle beam, differential and frame rails under the body (they show between the wheels)
local function Underbody(B, sp, y1c, y0c, zr)
    for _, w in ipairs(sp.wheels) do
        RBox(B.trim, 0, w.y, w.z, w.x - 2.5, 1.9, 1.9, C.ink, { p = 0.8, segU = 8, segV = 5 })
    end
    for _, s in ipairs({ 1, -1 }) do
        RBox(B.trim, s * 21, (y1c + y0c) * 0.5, zr, 1.6, (y1c - y0c) * 0.5, 2.6, C.ink, { p = 0.3, segU = 6, segV = 4 })
    end
end

-- Round bar / pipe from a to b along axis "x", "y" or "z"; (c1, c2) = the two other center coordinates in x,y,z order
local function Tube(buf, axis, a, b, c1, c2, r, col, segs)
    segs = segs or 10
    local function P(t, ca, sa, cap)
        local n1, n2, na = ca, sa, 0
        if cap then n1, n2, na = 0, 0, cap end
        if axis == "x" then return V(t, c1 + r * ca, c2 + r * sa, na, n1, n2, col, 255) end
        if axis == "y" then return V(c1 + r * ca, t, c2 + r * sa, n1, na, n2, col, 255) end
        return V(c1 + r * ca, c2 + r * sa, t, n1, n2, na, col, 255)
    end
    local dir = (b >= a) and 1 or -1
    for k = 0, segs - 1 do
        local t0, t1 = (k / segs) * pi * 2, ((k + 1) / segs) * pi * 2
        local c0, s0, c3, s3 = cos(t0), sin(t0), cos(t1), sin(t1)
        Quad(buf, P(a, c0, s0), P(a, c3, s3), P(b, c3, s3), P(b, c0, s0))
        Tri(buf, P(a, 0, 0, -dir), P(a, c3, s3, -dir), P(a, c0, s0, -dir))
        Tri(buf, P(b, 0, 0, dir), P(b, c0, s0, dir), P(b, c3, s3, dir))
    end
end

-- Roll-up compartment door (aluminium slats) on the side wall; ya < yb
local function RollDoor(B, sp, s, ya, yb, z0, z1)
    local buf = B.decor
    WallRect(buf, sp, s, ya, yb, z0, z1, C.gasket, 0.12)
    WallRect(buf, sp, s, ya + 0.8, yb - 0.8, z0 + 0.8, z1 - 0.8, ALU, 0.26)
    local n = floor((z1 - z0 - 4) / 3.0)
    for k = 1, n do
        local z = z0 + 2.6 + k * (z1 - z0 - 3.4) / (n + 1)
        WallRect(buf, sp, s, ya + 0.8, yb - 0.8, z - 0.16, z + 0.16, ALU_D, 0.40)
    end
    WallRect(buf, sp, s, ya + 0.8, yb - 0.8, z0 + 0.8, z0 + 2.6, STEEL, 0.40)
    OnWall(B.trim, sp, s, (ya + yb) * 0.5, z0 + 1.8, 0.5, 4.0, 0.55, CHROME, 0.8)
end

-- Pump operator panel: gauges, colored valve pulls and chrome hose connections; ya < yb
local function PumpPanel(B, sp, s, ya, yb, z0, z1)
    local decor, trim = B.decor, B.trim
    WallRect(decor, sp, s, ya, yb, z0, z1, C.gasket, 0.12)
    WallRect(decor, sp, s, ya + 0.8, yb - 0.8, z0 + 0.8, z1 - 0.8, STEEL, 0.26)
    local ym = (ya + yb) * 0.5
    local xw = Meta(sp, ym).hw
    local function Round(dy, z, r, out, col) Tube(trim, "x", s * (xw + 0.1), s * (xw + out), ym + dy, z, r, col, 14) end
    for _, g in ipairs({ { -4.6, z1 - 5.6, 3.4 }, { 4.6, z1 - 5.6, 3.4 }, { -13, z1 - 5.0, 2.2 }, { 13, z1 - 5.0, 2.2 } }) do
        Round(g[1], g[2], g[3], 0.9, C.black)
        Round(g[1], g[2], g[3] * 0.80, 1.1, WHITE)
        OnWall(trim, sp, s, ym + g[1], g[2] + g[3] * 0.25, 0.1, 0.25, g[3] * 0.40, RED, 1.2, { p = 0.2, flat = true, segU = 4, segV = 3 })
    end
    for i, col in ipairs({ RED, GOLD, C.blue, WHITE, RED }) do
        local dy = (i - 3) * 6.6
        OnWall(trim, sp, s, ym + dy, z0 + 15.0, 0.4, 2.2, 0.9, col, 0.6, { p = 0.2, flat = true, segU = 6, segV = 4 })
        Round(dy, z0 + 12.6, 0.8, 2.6, CHROME)
    end
    Round(0, z0 + 6.2, 3.8, 3.0, CHROME)
    Round(0, z0 + 6.2, 2.7, 3.2, GREY_D)
    for _, dy in ipairs({ -11.5, 11.5 }) do
        Round(dy, z0 + 6.2, 2.5, 3.0, CHROME)
        Round(dy, z0 + 6.2, 1.6, 3.2, RED)
    end
end

-- Lowest height at which a door seam may start at y (above the wheel arch, if there is one)
local function SeamZ(sp, y)
    local m = Meta(sp, y)
    return m.zA and (m.zA + 1) or (sp.z0 + 6)
end

-- ============================================================================
-- CORONER VAN  (dark full-size cargo van: sliding door, blank cargo area, amber roof flashers)
-- ============================================================================
BUILD.coroner = function(B, sp, variant)
    local trim, decor, lamp = B.trim, B.decor, B.lamp
    local y1, y0, hw = sp.y1, sp.y0, sp.hw
    -- front end: body-colored bumper over a black valance, chrome-framed grille, tall headlights, amber corner lamps
    RBox(B.paint, 0, y1 - 2.0, 22.0, hw * 0.94, 4.2, 3.8, C.white, { p = 0.28 })
    RBox(trim, 0, y1 - 0.8, 15.6, hw * 0.80, 3.2, 1.8, C.ink, { p = 0.3 })
    RBox(trim, 0, y1 + 0.15, 42.0, 22.5, 1.3, 6.4, CHROME, { p = 0.25, flat = true })
    RBox(trim, 0, y1 + 0.5, 42.0, 21.5, 1.3, 5.6, C.ink, { p = 0.25, flat = true })
    for k = -1, 1 do RBox(trim, 0, y1 + 1.1, 42.0 + k * 2.3, 20.5, 0.3, 0.3, CHROME, { p = 0.3, flat = true, segU = 6, segV = 4 }) end
    RBox(trim, 0, y1 + 1.4, 42.0, 3.0, 0.4, 2.0, STEEL, { p = 0.8, flat = true })
    for _, s in ipairs({ 1, -1 }) do
        RBox(trim, s * 28.2, y1 + 0.0, 38.5, 5.4, 1.2, 5.0, C.ink, { p = 0.25, flat = true })
        RBox(lamp, s * 28.2, y1 + 0.5, 38.5, 4.2, 1.2, 4.0, HEAD, { p = 0.3, flat = true })
        RBox(lamp, s * 33.5, y1 - 0.4, 27.8, 4.4, 1.3, 1.5, AMBER, { p = 0.3, flat = true })
        RBox(lamp, s * (hw - 2.6), y0 - 0.2, 53.0, 2.1, 1.5, 6.0, C.tail, { p = 0.3, flat = true })
        RBox(lamp, s * (hw - 2.6), y0 - 0.2, 43.4, 2.1, 1.5, 3.0, AMBER, { p = 0.3, flat = true })
        RBox(lamp, s * (hw - 2.6), y0 - 0.3, 37.0, 2.1, 1.3, 1.6, HEAD, { p = 0.3, flat = true })
    end
    Plate(trim, 0, y1 + 0.3, 21.2, 6.2)
    Plate(trim, 0, y0 - 0.15, 36.0, 6.2)
    Mirror(trim, sp, 54, 63.5, C.black, true)
    -- doors: front doors both sides; sliding side door on the right, with its rail
    for _, y in ipairs({ 56, 12 }) do Seam(decor, sp, y, SeamZ(sp, y), 52) end
    WallFrame(decor, sp, 1, -36, 12, sp.z0 + 6, 62, 0.4, C.gasket, 0.09)
    WallRect(decor, sp, 1, -36, 12, 63.5, 64.6, C.gasket, 0.09)
    Handle(trim, sp, 18, 46.5, C.black, 3.0)
    OnWall(trim, sp, 1, 7.5, 46.0, 0.6, 3.4, 0.8, C.black, 0.55)
    OnWall(trim, sp, -1, 7.5, 46.0, 0.6, 3.0, 0.8, C.black, 0.55)
    -- belt stripe (gold) and lower trim (silver)
    SideRibbon(decor, sp, -106, 90, 47.0, 0.9, GOLD)
    SideRibbon(decor, sp, -96, 40, 28.5, 1.0, ALU)
    -- amber roof flashers, roof vent, antenna
    LightBar(B, sp, 28, 21, { L = { 255, 170, 20 }, R = { 255, 170, 20 }, C = { 255, 226, 150 } })
    local tz = M.TopZ(sp, -50)
    RBox(trim, 0, -50, tz + 1.6, 8, 10, 1.6, GREY_D, { p = 0.4 })
    Antenna(trim, sp, 24, -82, 10)
    -- rear doors: center seam, blacked-out windows, step bumper
    RBox(decor, 0, y0 - 0.18, 56, 0.22, 0.12, 34, C.gasket, { p = 0.3, flat = true, segU = 4, segV = 4 })
    for _, s in ipairs({ -1, 1 }) do RBox(decor, s * 16.5, y0 - 0.2, 72, 11.5, 0.1, 12.0, C.glassTint, { p = 0.2, flat = true, segU = 12, segV = 8 }) end
    RBox(lamp, 0, y0 - 0.2, 86.4, 5.0, 1.1, 0.9, C.tail, { p = 0.3, flat = true, segU = 6, segV = 4 })
    RBox(trim, 0, y0 + 2.0, 23.5, hw * 0.92, 3.4, 3.0, C.black, { p = 0.28 })
end

-- ============================================================================
-- TYPE III AMBULANCE  (van cab + wider box module, rear duals)
-- ============================================================================
BUILD.ambulance = function(B, sp, variant)
    local trim, decor, lamp = B.trim, B.decor, B.lamp
    local y1, y0, hw, hwB = sp.y1, sp.y0, sp.hw, sp.hwBox
    local R, L = 1, -1
    local FLAT = { p = 0.3, flat = true, segU = 6, segV = 4 }
    -- ---- front: chrome bumper, grille, headlights, amber turn lamps, grille LEDs
    RBox(trim, 0, y1 - 1.8, 22.5, hw * 0.94, 4.4, 3.6, CHROME, { p = 0.28 })
    RBox(trim, 0, y1 - 0.8, 16.0, hw * 0.82, 3.2, 1.8, C.ink, { p = 0.3 })
    RBox(trim, 0, y1 + 0.15, 38.5, 17.5, 1.3, 5.6, CHROME, { p = 0.25, flat = true })
    RBox(trim, 0, y1 + 0.5, 38.5, 16.5, 1.3, 4.8, C.ink, { p = 0.25, flat = true })
    for k = -1, 1 do RBox(trim, 0, y1 + 1.0, 38.5 + k * 2.0, 15.6, 0.3, 0.28, STEEL, FLAT) end
    for _, s in ipairs({ 1, -1 }) do
        RBox(trim, s * 27.0, y1 + 0.0, 38.5, 6.2, 1.2, 4.4, CHROME, { p = 0.3, flat = true })
        RBox(lamp, s * 27.0, y1 + 0.55, 38.5, 5.0, 1.2, 3.4, HEAD, FLAT)
        RBox(lamp, s * 27.0, y1 + 0.4, 31.4, 5.0, 1.3, 1.2, AMBER, FLAT)
        RBox(B.strobeA, s * 14, y1 + 1.5, 39.4, 2.6, 0.7, 1.1, s > 0 and LED_R or LED_W, FLAT)
    end
    Plate(trim, 0, y1 + 0.3, 22.4, 5.8)
    -- ---- cab: mirrors, door seams, handles, steps, red belt stripe
    Mirror(trim, sp, 54, 65.5, C.black, true)
    for _, y in ipairs({ 52, 10 }) do Seam(decor, sp, y, SeamZ(sp, y), 51) end
    Handle(trim, sp, 15, 45.5, CHROME, 3.6)
    for _, s in ipairs({ 1, -1 }) do RBox(trim, s * (hw + 2.0), 31, 22.6, 2.4, 14, 0.7, CHROME, { p = 0.2 }) end
    SidePath(decor, sp, { { 92, 41, 0.1 }, { 82, 41, 2.1 }, { 6, 41, 2.1 } }, RED)
    -- ---- box module: stripes, doors, windows, lights
    SideRibbon(decor, sp, 0, -123, 41.0, 2.1, RED)
    SideRibbon(decor, sp, 0, -123, 94.0, 0.8, RED)
    -- both sides: full-height front door with a window, and a low compartment behind the rear wheels
    for _, s in ipairs({ R, L }) do
        WallFrame(decor, sp, s, -52, -8, 27, 92, 0.45, C.gasket, 0.16)
        WallRect(decor, sp, s, -44, -16, 63, 88, C.glassTint, 0.14)
        WallFrame(decor, sp, s, -44.9, -15.1, 62.1, 88.9, 0.9, C.gasket, 0.26)
        OnWall(trim, sp, s, -48.5, 54, 0.7, 0.9, 4.6, CHROME, 0.7)
        WallFrame(decor, sp, s, -120, -97, 27, 62, 0.45, C.gasket, 0.16)
        OnWall(trim, sp, s, -100, 54, 0.7, 0.9, 3.0, CHROME, 0.7)
    end
    RBox(trim, hwB + 2.2, -30, 21.6, 2.8, 18.5, 0.7, CHROME, { p = 0.2 })
    -- warning lights: flashing red/white modules on the upper edge, steady amber markers low
    for _, s in ipairs({ 1, -1 }) do
        for _, y in ipairs({ -3, -122 }) do OnWall(B.strobeA, sp, s, y, 97, 0.6, 2.4, 1.4, LED_R, 0.5, FLAT) end
        for _, y in ipairs({ -40, -84 }) do OnWall(B.strobeA, sp, s, y, 97, 0.6, 2.4, 1.4, LED_W, 0.5, FLAT) end
        for _, y in ipairs({ -6, -118 }) do OnWall(lamp, sp, s, y, 26.5, 0.5, 1.7, 0.8, AMBER, 0.4, FLAT) end
        OnWall(trim, sp, s, 24, 33, 0.5, 2.0, 0.8, AMBER, 0.2, FLAT)                       -- cab fender marker
    end
    -- box front: red LED pods above the cab roof
    for _, s in ipairs({ 1, -1 }) do RBox(B.strobeA, s * 30, 4.6, 100, 5.5, 0.7, 1.4, LED_R, FLAT) end
    -- ---- roof: cab light bar, A/C pod, vent, rear strobes, antenna
    LightBar(B, sp, 22, 24, { L = LED_R, R = LED_R, C = LED_W })
    local tz = M.TopZ(sp, -40)
    RBox(trim, 0, -34, tz + 2.0, 14, 15, 2.0, WHITE, { p = 0.4 })
    RBox(trim, 0, -86, tz + 1.2, 9, 9, 1.2, WHITE, { p = 0.4 })
    for _, s in ipairs({ 1, -1 }) do RBox(B.strobeA, s * 16, y0 + 6.5, tz + 0.9, 6.5, 1.4, 0.9, LED_R, FLAT) end
    Antenna(trim, sp, 28, -100, 11)
    -- ---- rear: double doors, windows, chevrons, tail stacks, step bumper, plate, mud flaps
    RBox(decor, 0, y0 - 0.18, 57.5, 0.22, 0.12, 30.5, C.gasket, { p = 0.3, flat = true, segU = 4, segV = 4 })
    for _, s in ipairs({ -1, 1 }) do
        RBox(decor, s * 18, y0 - 0.2, 74, 12.0, 0.1, 12.5, C.glassTint, { p = 0.2, flat = true, segU = 12, segV = 8 })
        RBox(trim, s * 4.0, y0 - 0.8, 56, 0.9, 0.6, 5.0, CHROME, { p = 0.3, segU = 6, segV = 4 })
        RBox(trim, s * 38.4, y0 - 0.1, 62, 3.5, 0.9, 17.5, C.black, { p = 0.25, flat = true })
        RBox(lamp, s * 38.4, y0 - 0.8, 71.0, 2.7, 0.9, 6.6, C.tail, FLAT)
        RBox(lamp, s * 38.4, y0 - 0.8, 59.2, 2.7, 0.9, 4.0, AMBER, FLAT)
        RBox(lamp, s * 38.4, y0 - 0.8, 50.0, 2.7, 0.9, 4.0, HEAD, FLAT)
        RBox(trim, s * 36.6, -95.5, 14.0, 8.4, 0.5, 5.5, C.black, { p = 0.2 })
    end
    RBox(lamp, 0, y0 - 0.2, 99, 8, 1.3, 1.0, C.tail, FLAT)
    RearChevrons(decor, y0 - 0.12, 40, 27, 7, 3.0, 4, RED, WHITE)
    Plate(trim, 24, y0 - 0.3, 33, 5.6)
    RBox(trim, 0, y0 + 2.4, 21.5, hwB * 0.92, 3.8, 1.2, CHROME, { p = 0.2 })
    RBox(trim, 0, y0 + 1.0, 18.0, hwB * 0.86, 2.2, 1.6, C.black, { p = 0.25 })
    -- ---- wheel flares and the chassis you can see between the wheels
    ArcBand(trim, sp, sp.wheels[1], 3.0, 0.9, C.black)
    ArcBand(trim, sp, sp.wheels[2], 3.0, 0.9, C.black)
    Underbody(B, sp, 44, -112, 15.5)
    RBox(trim, -30, -30, 15.2, 7.5, 24, 5.0, { 62, 66, 74 }, { p = 0.7 })                  -- fuel tank
end

-- ============================================================================
-- RESCUE ENGINE  (crew cab + equipment body: roll-up doors, pump panel, roof ladders)
-- ============================================================================
BUILD.fire = function(B, sp, variant)
    local trim, decor, lamp = B.trim, B.decor, B.lamp
    local y1, y0, hw, hwB = sp.y1, sp.y0, sp.hw, sp.hwBox
    local FLAT = { p = 0.3, flat = true, segU = 6, segV = 4 }
    -- ---- front: deep chrome bumper with a siren, chrome grille, headlights, amber turn lamps, LED pair
    RBox(trim, 0, y1 - 1.6, 25.0, hw * 0.95, 5.4, 4.0, CHROME, { p = 0.24 })
    RBox(trim, 0, y1 - 1.0, 18.6, hw * 0.84, 3.2, 1.9, C.ink, { p = 0.3 })
    Tube(trim, "y", y1 + 3.0, y1 + 6.2, -16, 25.6, 3.2, CHROME, 14)
    Tube(trim, "y", y1 + 6.2, y1 + 6.4, -16, 25.6, 2.4, C.ink, 14)
    for _, s in ipairs({ 1, -1 }) do RBox(trim, s * 29, y1 + 3.9, 23.4, 1.1, 1.0, 1.3, RED, { p = 0.6 }) end
    Plate(trim, 0, y1 + 3.7, 25, 6)
    RBox(trim, 0, y1 + 0.15, 38, 13.4, 1.3, 6.8, CHROME, { p = 0.22, flat = true })
    RBox(trim, 0, y1 + 0.5, 38, 12.2, 1.3, 5.8, C.ink, { p = 0.22, flat = true })
    for k = -2, 2 do RBox(trim, 0, y1 + 1.5, 38 + k * 2.1, 11.8, 0.4, 0.45, CHROME, FLAT) end
    for _, s in ipairs({ 1, -1 }) do
        RBox(trim, s * 25.8, y1 + 0.0, 38, 6.4, 1.2, 6.0, CHROME, { p = 0.25, flat = true })
        RBox(lamp, s * 25.8, y1 + 0.55, 39.8, 5.2, 1.2, 3.4, HEAD, FLAT)
        RBox(lamp, s * 25.8, y1 + 0.5, 34.2, 5.2, 1.2, 1.2, AMBER, FLAT)
        RBox(B.strobeA, s * 16.4, y1 + 0.6, 39.0, 1.9, 0.9, 2.2, s > 0 and LED_R or LED_W, FLAT)
    end
    -- ---- crew cab: tall mirrors, four doors, handles, steps, grab rails
    for _, s in ipairs({ 1, -1 }) do
        RBox(trim, s * (hw + 6.2), 51, 69, 2.6, 1.3, 6.8, C.black, { p = 0.3 })
        RBox(decor, s * (hw + 6.2), 49.7, 69, 2.2, 0.15, 6.2, { 120, 130, 144 }, FLAT)
        for _, z in ipairs({ 63.4, 74.6 }) do Tube(trim, "x", s * (hw - 5), s * (hw + 5), 51, z, 0.5, C.black, 6) end
        RBox(trim, s * (hw + 1.6), 23, 22.0, 2.8, 18.0, 0.8, CHROME, { p = 0.2 })
        for _, y in ipairs({ 35, 5 }) do Tube(trim, "z", 30, 54, s * (hw + 1.6), y, 0.5, CHROME, 8) end
    end
    for _, y in ipairs({ 60, 33.6, 3.8 }) do Seam(decor, sp, y, SeamZ(sp, y), 51.4) end
    Handle(trim, sp, 39.5, 51.6, CHROME, 2.6)
    Handle(trim, sp, 9.5, 51.6, CHROME, 2.6)
    -- ---- reflective stripe (white + gold) along cab and body, above the wheel arches
    SidePath(decor, sp, { { 88, 47, 0.1 }, { 80, 47, 1.6 }, { 3.6, 47, 1.6 } }, WHITE)
    SideRibbon(decor, sp, 0, -126, 47.0, 1.6, WHITE)
    SideRibbon(decor, sp, 80, 3.6, 44.5, 0.45, GOLD)
    SideRibbon(decor, sp, 0, -126, 44.5, 0.45, GOLD)
    -- ---- equipment body: roll-up doors; the pump panel replaces the middle door on the driver side
    for _, s in ipairs({ 1, -1 }) do
        RollDoor(B, sp, s, -44, -6, 51, 80)
        if s > 0 then RollDoor(B, sp, s, -88, -48, 51, 80) else PumpPanel(B, sp, s, -88, -48, 51, 80) end
        RollDoor(B, sp, s, -125, -92, 51, 80)
        RollDoor(B, sp, s, -50, -6, 26, 42)
        RollDoor(B, sp, s, -125, -104.5, 26, 42)
        for _, y in ipairs({ -4, -122 }) do OnWall(B.strobeA, sp, s, y, 86, 0.6, 2.6, 1.5, LED_R, 0.5, FLAT) end
        RBox(B.strobeA, s * 22, y0 - 0.4, 88.6, 4.6, 0.8, 1.4, s > 0 and LED_R or LED_W, FLAT)
    end
    -- ---- roof: light bar and air horns on the cab; ladders and suction hose on the body
    LightBar(B, sp, 26, 24, { modules = 9, L = LED_R, R = LED_R, C = LED_W })
    local cz, tz = M.TopZ(sp, 36), M.TopZ(sp, -60)
    for _, s in ipairs({ 1, -1 }) do
        Tube(trim, "y", 22, 35, s * 28.6, cz + 1.3, 0.9, CHROME, 10)
        Tube(trim, "y", 35, 37.4, s * 28.6, cz + 1.3, 1.6, CHROME, 12)
        Ladder(trim, s * 21, -122, -8, tz + 3.4, 11, 9.5)
    end
    for _, y in ipairs({ -112, -65, -18 }) do RBox(trim, 0, y, tz + 1.1, 30, 1.0, 1.1, GREY_D, { p = 0.25, segU = 6, segV = 4 }) end
    Tube(trim, "y", -116, -14, 0, tz + 4.8, 3.0, { 46, 48, 54 }, 12)
    for _, y in ipairs({ -118, -12 }) do Tube(trim, "y", y - 2.4, y + 2.4, 0, tz + 4.8, 3.5, CHROME, 12) end
    Antenna(trim, sp, -20, 10, 10)
    -- ---- rear: chevrons, lamp stacks, grab rails, step, third light, plate
    RearChevrons(decor, y0 - 0.15, 42, 28, 7, 3.2, 5, RED, LIME)
    for _, s in ipairs({ 1, -1 }) do
        RBox(trim, s * 37.6, y0 - 0.1, 68, 3.6, 0.9, 17.5, C.black, { p = 0.25, flat = true })
        RBox(lamp, s * 37.6, y0 - 0.8, 77.0, 2.8, 0.9, 6.6, C.tail, FLAT)
        RBox(lamp, s * 37.6, y0 - 0.8, 65.2, 2.8, 0.9, 4.0, AMBER, FLAT)
        RBox(lamp, s * 37.6, y0 - 0.8, 56.0, 2.8, 0.9, 4.0, HEAD, FLAT)
        Tube(trim, "z", 30, 62, s * 30, y0 - 2.6, 0.7, CHROME, 8)
        for _, z in ipairs({ 31, 61 }) do Tube(trim, "y", y0 - 2.6, y0, s * 30, z, 0.6, CHROME, 6) end
        RBox(trim, s * 38, -101.8, 14.0, 7.0, 0.5, 6.4, C.black, { p = 0.2 })
    end
    RBox(lamp, 0, y0 - 0.4, 88.6, 7, 0.8, 1.0, C.tail, FLAT)
    Plate(trim, 0, y0 - 0.3, 55, 6)
    RBox(trim, 0, y0 - 1.0, 24.0, hwB * 0.90, 6.0, 1.2, CHROME, { p = 0.18 })
    RBox(trim, 0, y0 + 1.2, 20.6, hwB * 0.85, 3.0, 2.2, C.black, { p = 0.25 })
    -- ---- wheel flares and chassis
    ArcBand(trim, sp, sp.wheels[1], 2.0, 0.9, C.black)
    ArcBand(trim, sp, sp.wheels[2], 2.0, 0.9, C.black)
    Underbody(B, sp, 56, -118, 16.4)
    Tube(trim, "y", -46, -8, -32, 15.0, 6.2, { 62, 66, 74 }, 14)
end

-- ============================================================================
-- LAMP POSITIONS for the glow sprites (TBMG_JEEP_BODY.DrawLights): they match the lamps built above
-- strobes = { x, y, z, white } : body warning lights that flash with the siren
-- ============================================================================
local function Hints(key, h) for k, v in pairs(h) do M.Specs[key][k] = v end end

Hints("coroner", {
    headX = 28.2, headZ = 38.5, tailX = 41.4, tailZ = 53, revX = 41.4, revZ = 37, thirdZ = 86.4, grilleZ = 41,
    turnXF = 33.5, turnZF = 27.8, turnXR = 41.4, turnZR = 43.4,
})
Hints("ambulance", {
    headX = 27.0, headZ = 38.5, tailX = 38.4, tailZ = 71, revX = 38.4, revZ = 50, thirdZ = 99, grilleZ = 38.4,
    turnXF = 27.0, turnZF = 31.4, turnXR = 38.4, turnZR = 59.2,
    strobes = { { 48.6, -3, 97 }, { -48.6, -3, 97 }, { 47, -122, 97 }, { -47, -122, 97 }, { 48.6, -40, 97, true }, { -48.6, -40, 97, true }, { 30, 6, 100 }, { -30, 6, 100 } },
})
Hints("fire", {
    headX = 25.8, headZ = 39.8, tailX = 37.6, tailZ = 77, revX = 37.6, revZ = 56, thirdZ = 88.6, grilleZ = 38,
    turnXF = 25.8, turnZF = 34.2, turnXR = 37.6, turnZR = 65.2,
    strobes = { { 48.6, -4, 86 }, { -48.6, -4, 86 }, { 48.6, -122, 86 }, { -48.6, -122, 86 }, { 22, -134, 88.6 }, { -22, -134, 88.6, true } },
})
