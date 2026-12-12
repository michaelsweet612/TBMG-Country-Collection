--[[===========================================================================
    Paints one advert from a number (the seed): which of the ads, what colours,
    what the man is wearing and what on earth he is doing:
      right  pointing at the thing being advertised
      wrong  pointing at something else entirely, off in the background
      self   pointing at himself
      flex   just flexing
===========================================================================--]]

TBMG_ADS = TBMG_ADS or {}
local A = TBMG_ADS

local sin, cos, pi, sqrt = math.sin, math.cos, math.pi, math.sqrt
local floor, max, min, rad = math.floor, math.max, math.min, math.rad

surface.CreateFont("TBMG_Ad_Big", { font = "Impact", size = 104, weight = 500, antialias = true })
surface.CreateFont("TBMG_Ad_Mid", { font = "Impact", size = 76, weight = 500, antialias = true })
surface.CreateFont("TBMG_Ad_Low", { font = "Impact", size = 54, weight = 500, antialias = true })
surface.CreateFont("TBMG_Ad_Foot", { font = "Roboto", size = 34, weight = 800, antialias = true })
local LINE_HEIGHT = { TBMG_Ad_Big = 100, TBMG_Ad_Mid = 76, TBMG_Ad_Low = 56 }

local function C(r, g, b) return Color(r, g, b) end

local PALETTES = {
    { top = C(255, 214, 10), low = C(255, 160, 20), ink = C(30, 20, 60), rim = C(255, 250, 225) },
    { top = C(40, 190, 230), low = C(20, 110, 200), ink = C(255, 255, 255), rim = C(12, 30, 70) },
    { top = C(240, 70, 130), low = C(160, 30, 110), ink = C(255, 245, 120), rim = C(60, 10, 40) },
    { top = C(120, 210, 70), low = C(40, 140, 80), ink = C(255, 255, 255), rim = C(10, 50, 25) },
    { top = C(250, 245, 230), low = C(230, 220, 195), ink = C(200, 30, 30), rim = C(255, 255, 255) },
    { top = C(150, 90, 220), low = C(80, 40, 150), ink = C(160, 255, 230), rim = C(30, 10, 60) },
    { top = C(255, 120, 60), low = C(210, 50, 40), ink = C(255, 252, 235), rim = C(70, 15, 10) },
    { top = C(40, 44, 60), low = C(16, 18, 28), ink = C(255, 220, 60), rim = C(0, 0, 0) },
}
local SKINS = { C(255, 214, 180), C(234, 180, 140), C(198, 140, 100), C(150, 100, 70), C(105, 70, 52) }
local SHIRTS = { C(230, 60, 60), C(60, 120, 230), C(70, 180, 90), C(250, 190, 40), C(150, 80, 200), C(240, 240, 240), C(40, 40, 48), C(255, 120, 180) }
local PANTS = { C(50, 70, 120), C(60, 60, 66), C(140, 105, 70), C(90, 30, 40), C(30, 90, 80) }
local HAIRS = { C(30, 22, 18), C(100, 60, 30), C(230, 190, 90), C(180, 70, 30), C(170, 170, 175), C(70, 200, 230) }

local INK = C(24, 20, 30)
local WHITE, BLACK = C(255, 255, 255), C(20, 20, 24)

-- ============================================================================
-- SHAPES (canvas pixels, y down). Everything gets a cartoon outline.
-- ============================================================================
local LINE = 5

local function Fill(pts, col)
    local area = 0
    for i = 1, #pts do
        local a, b = pts[i], pts[i % #pts + 1]
        area = area + a.x * b.y - b.x * a.y
    end
    if area < 0 then
        local back = {}
        for i = #pts, 1, -1 do back[#back + 1] = pts[i] end
        pts = back
    end
    draw.NoTexture()
    surface.SetDrawColor(col.r, col.g, col.b, col.a or 255)
    surface.DrawPoly(pts)
end

local function OvalPts(x, y, rx, ry, rot)
    local pts, c, s = {}, cos(rad(rot or 0)), sin(rad(rot or 0))
    for i = 0, 19 do
        local t = i / 20 * pi * 2
        local px, py = cos(t) * rx, sin(t) * ry
        pts[#pts + 1] = { x = x + px * c - py * s, y = y + px * s + py * c }
    end
    return pts
end

local function Oval(x, y, rx, ry, col, rot, plain)
    if not plain then Fill(OvalPts(x, y, rx + LINE, ry + LINE, rot), INK) end
    Fill(OvalPts(x, y, rx, ry, rot), col)
end

-- a thick line with round ends
local function CapsulePts(x1, y1, x2, y2, r)
    local a = math.atan2(y2 - y1, x2 - x1)
    local pts = {}
    for i = 0, 8 do
        local t = a - pi / 2 + pi * i / 8
        pts[#pts + 1] = { x = x2 + cos(t) * r, y = y2 + sin(t) * r }
    end
    for i = 0, 8 do
        local t = a + pi / 2 + pi * i / 8
        pts[#pts + 1] = { x = x1 + cos(t) * r, y = y1 + sin(t) * r }
    end
    return pts
end

local function Limb(x1, y1, x2, y2, r, col, plain)
    if not plain then Fill(CapsulePts(x1, y1, x2, y2, r + LINE), INK) end
    Fill(CapsulePts(x1, y1, x2, y2, r), col)
end

-- a convex shape from x,y pairs
local function Shape(flat, col, plain)
    local pts = {}
    for i = 1, #flat, 2 do pts[#pts + 1] = { x = flat[i], y = flat[i + 1] } end
    if not plain then
        for i = 1, #pts do
            local a, b = pts[i], pts[i % #pts + 1]
            Fill(CapsulePts(a.x, a.y, b.x, b.y, LINE), INK)
        end
    end
    Fill(pts, col)
end

-- ============================================================================
-- THE THINGS (drawn in a 200 x 200 box round (x, y), scaled by s)
-- ============================================================================
local THINGS = {}

local function Frame(x, y, s)
    local function X(v) return x + v * s end
    local function Y(v) return y + v * s end
    local function O(px, py, rx, ry, col, rot, plain) Oval(X(px), Y(py), rx * s, ry * s, col, rot, plain) end
    local function L(x1, y1, x2, y2, r, col, plain) Limb(X(x1), Y(y1), X(x2), Y(y2), r * s, col, plain) end
    local function P(flat, col, plain)
        local out = {}
        for i = 1, #flat, 2 do out[i], out[i + 1] = X(flat[i]), Y(flat[i + 1]) end
        Shape(out, col, plain)
    end
    local function B(px, py, w, h, col, plain) P({ px, py, px + w, py, px + w, py + h, px, py + h }, col, plain) end
    return O, L, P, B
end

function THINGS.water(O, L, P, B)
    P({ -52, -80, 52, -80, 40, 82, -40, 82 }, C(225, 240, 250))
    P({ -46, -30, 46, -30, 38, 76, -38, 76 }, C(60, 170, 240), true)
    O(0, -80, 52, 10, C(240, 250, 255)) O(-10, 20, 8, 8, C(190, 230, 255), 0, true) O(14, 48, 5, 5, C(190, 230, 255), 0, true)
    L(-30, -62, -24, 20, 4, WHITE, true)
end

function THINGS.bed(O, L, P, B)
    B(-96, -20, 18, 84, C(140, 90, 55)) B(80, 10, 16, 54, C(140, 90, 55))
    B(-80, 16, 162, 30, C(240, 240, 248)) B(-30, 6, 112, 36, C(70, 130, 220)) O(-54, 6, 28, 15, WHITE)
end

function THINGS.fish(O, L, P, B)
    P({ 40, 0, 96, -44, 82, 0, 96, 44 }, C(250, 120, 40))
    O(-10, 0, 68, 42, C(255, 150, 50)) P({ -20, -40, 26, -68, 30, -36 }, C(250, 120, 40))
    O(-48, -10, 14, 14, WHITE) O(-50, -10, 6, 6, BLACK, 0, true) L(-74, 12, -58, 14, 4, INK, true)
    L(-16, -20, -8, 18, 3, C(215, 105, 30), true) L(8, -22, 16, 18, 3, C(215, 105, 30), true)
end

function THINGS.toaster(O, L, P, B)
    O(-32, -46, 24, 30, C(214, 150, 80)) O(34, -52, 24, 30, C(214, 150, 80))
    P({ -82, -30, -60, -44, 60, -44, 82, -30, 82, 66, -82, 66 }, C(196, 202, 212))
    L(-52, -34, -12, -34, 6, INK, true) L(14, -34, 54, -34, 6, INK, true)
    L(90, -4, 90, 14, 9, BLACK) O(30, 30, 11, 11, C(230, 60, 60)) B(-70, 70, 20, 10, BLACK) B(50, 70, 20, 10, BLACK)
    L(-62, -12, -62, 40, 5, WHITE, true)
end

function THINGS.cheese(O, L, P, B)
    P({ -90, 6, 60, -58, 90, 6 }, C(255, 222, 90))
    P({ -90, 6, 90, 6, 90, 60, -90, 60 }, C(250, 200, 50))
    O(-44, 30, 14, 12, C(214, 160, 30)) O(30, 22, 10, 10, C(214, 160, 30)) O(58, 44, 13, 11, C(214, 160, 30)) O(28, -20, 14, 8, C(224, 180, 50))
end

function THINGS.banana(O, L, P, B)
    local pts = { -76, -44, -58, 6, -22, 40, 24, 46, 68, 22, 84, -10 }
    for i = 1, #pts - 3, 2 do L(pts[i], pts[i + 1], pts[i + 2], pts[i + 3], 27, INK, true) end          -- one outline round the whole curve
    for i = 1, #pts - 3, 2 do L(pts[i], pts[i + 1], pts[i + 2], pts[i + 3], 22, C(255, 222, 50), true) end
    L(-80, -56, -76, -46, 9, C(110, 80, 30)) L(86, -12, 90, -24, 7, C(110, 80, 30))
end

function THINGS.sock(O, L, P, B)
    L(-14, -66, -10, 24, 30, C(240, 240, 245)) L(-10, 30, 54, 56, 28, C(240, 240, 245))
    L(-12, -10, -10, 24, 26, C(240, 240, 245), true)
    B(-46, -80, 64, 26, C(230, 60, 60)) L(-38, -34, 14, -34, 7, C(60, 120, 230), true)
    O(56, 58, 20, 20, C(230, 60, 60), 0, true)
end

function THINGS.chair(O, L, P, B)
    local wood, dark = C(176, 112, 60), C(140, 86, 46)
    B(-52, -84, 16, 100, wood) B(36, -84, 16, 100, wood) B(-40, -76, 80, 22, dark) B(-40, -40, 80, 18, dark)
    B(-48, 30, 12, 58, dark) B(36, 30, 12, 58, dark) B(-60, 10, 120, 24, wood)
end

function THINGS.duck(O, L, P, B)
    O(8, 24, 68, 46, C(255, 218, 50)) P({ 56, 0, 96, -18, 74, 36 }, C(255, 218, 50))
    O(-36, -34, 38, 38, C(255, 225, 70)) O(-76, -26, 26, 12, C(250, 140, 30))
    O(-42, -46, 10, 10, WHITE) O(-44, -46, 5, 5, BLACK, 0, true) O(20, 24, 32, 22, C(240, 196, 30))
    L(-10, 70, -16, 84, 7, C(250, 140, 30)) L(26, 70, 30, 84, 7, C(250, 140, 30))
end

function THINGS.egg(O, L, P, B)
    O(0, 8, 58, 76, C(255, 246, 228)) O(-20, -30, 10, 18, WHITE, 25, true)
    O(-16, 4, 7, 9, BLACK, 0, true) O(20, 4, 7, 9, BLACK, 0, true) L(-10, 34, 14, 34, 4, INK, true)
end

function THINGS.phone(O, L, P, B)
    local red = C(220, 50, 50)
    P({ -70, 0, 70, 0, 88, 66, -88, 66 }, red) O(0, 34, 30, 24, WHITE) O(0, 34, 8, 8, BLACK, 0, true)
    for i = 0, 5 do O(cos(i) * 18, 34 + sin(i) * 14, 3, 3, BLACK, 0, true) end
    L(-58, -34, 58, -34, 17, red) O(-66, -22, 28, 22, red) O(66, -22, 28, 22, red)
end

function THINGS.car(O, L, P, B)
    local body = C(60, 140, 230)
    P({ -46, -52, 34, -52, 62, -10, -70, -10 }, body)
    P({ -38, -42, -6, -42, -6, -14, -54, -14 }, C(200, 235, 255)) P({ 4, -42, 28, -42, 46, -14, 4, -14 }, C(200, 235, 255))
    P({ -94, -12, 90, -12, 96, 36, -96, 36 }, body)
    O(-54, 38, 26, 26, BLACK) O(-54, 38, 11, 11, C(200, 200, 210)) O(54, 38, 26, 26, BLACK) O(54, 38, 11, 11, C(200, 200, 210))
    O(-84, 6, 8, 10, C(255, 240, 150))
end

function THINGS.cat(O, L, P, B)
    local fur = C(240, 160, 70)
    P({ -70, -20, -62, -88, -14, -52 }, fur) P({ 70, -20, 62, -88, 14, -52 }, fur)
    O(0, 6, 76, 66, fur)
    O(-28, -8, 17, 19, WHITE) O(28, -8, 17, 19, WHITE) O(-28, -6, 6, 15, BLACK, 0, true) O(28, -6, 6, 15, BLACK, 0, true)
    P({ -10, 22, 10, 22, 0, 34 }, C(235, 110, 130))
    L(-26, 36, -88, 28, 2, INK, true) L(-26, 44, -86, 52, 2, INK, true) L(26, 36, 88, 28, 2, INK, true) L(26, 44, 86, 52, 2, INK, true)
    L(0, 36, -10, 48, 3, INK, true) L(0, 36, 10, 48, 3, INK, true)
end

function THINGS.rock(O, L, P, B)
    P({ -88, 56, -70, -4, -30, -44, 34, -36, 78, 6, 92, 56 }, C(140, 140, 150))
    P({ -30, -44, 34, -36, 4, -8 }, C(172, 172, 184), true)
    O(-16, 18, 12, 12, WHITE) O(26, 18, 12, 12, WHITE) O(-13, 20, 5, 5, BLACK, 0, true) O(23, 20, 5, 5, BLACK, 0, true)
end

function THINGS.pizza(O, L, P, B)
    P({ -76, -46, 76, -46, 0, 88 }, C(255, 200, 70))
    L(-76, -52, 76, -52, 18, C(206, 130, 60))
    O(-30, -20, 17, 17, C(200, 50, 40)) O(30, -14, 17, 17, C(200, 50, 40)) O(0, 28, 15, 15, C(200, 50, 40))
end

function THINGS.potato(O, L, P, B)
    O(0, 4, 84, 58, C(200, 156, 94), -14)
    O(-44, 14, 5, 4, C(130, 95, 55), 0, true) O(40, -18, 6, 4, C(130, 95, 55), 0, true) O(30, 30, 4, 4, C(130, 95, 55), 0, true)
    O(-18, -8, 11, 11, WHITE) O(18, -12, 11, 11, WHITE) O(-16, -7, 5, 5, BLACK, 0, true) O(16, -11, 5, 5, BLACK, 0, true)
    L(-12, 18, 16, 14, 4, INK, true)
end

function THINGS.lamp(O, L, P, B)
    L(0, -10, 0, 70, 7, C(120, 120, 130)) O(0, 76, 46, 13, C(90, 90, 100))
    P({ -40, -74, 40, -74, 66, -4, -66, -4 }, C(255, 210, 90))
    P({ -30, -62, -6, -62, -20, -16, -48, -16 }, C(255, 236, 170), true)
end

function THINGS.toilet(O, L, P, B)
    B(-10, -80, 74, 80, C(240, 244, 248)) B(-16, -90, 86, 16, C(225, 230, 238))
    O(-14, 6, 62, 18, WHITE) P({ -76, 6, 48, 6, 26, 50, -48, 50 }, C(240, 244, 248))
    P({ -36, 46, 20, 46, 30, 86, -44, 86 }, C(225, 230, 238)) O(-14, 6, 46, 10, C(120, 195, 240))
    L(40, -66, 56, -66, 4, C(180, 185, 195))
end

function THINGS.spoon(O, L, P, B)
    local steel = C(200, 206, 216)
    L(8, -4, 62, 78, 13, steel) O(-28, -46, 42, 54, steel, -34) O(-30, -48, 26, 38, C(232, 238, 246), -34, true)
end

function THINGS.hat(O, L, P, B)
    O(0, 46, 96, 20, C(50, 40, 70))
    P({ -52, -66, 52, -66, 60, 44, -60, 44 }, C(62, 50, 88)) O(0, -66, 52, 13, C(80, 66, 110))
    P({ -57, 10, 57, 10, 60, 36, -60, 36 }, C(230, 60, 90), true)
end

function THINGS.shoe(O, L, P, B)
    local red = C(225, 55, 55)
    P({ -84, -44, -30, -44, -16, -4, -90, 40 }, red)
    P({ -90, -4, 20, -4, 88, 22, 92, 46, -90, 46 }, red)
    B(-94, 40, 190, 20, WHITE) L(-34, -18, -4, -2, 4, WHITE, true) L(-44, -4, -16, 8, 4, WHITE, true) O(-58, 16, 16, 16, WHITE, 0, true)
end

function THINGS.cactus(O, L, P, B)
    local green = C(60, 165, 90)
    L(0, -60, 0, 56, 26, green) L(-22, 8, -56, 8, 14, green) L(-56, 8, -56, -32, 14, green)
    L(22, -10, 56, -10, 14, green) L(56, -10, 56, -46, 14, green) L(0, -60, 0, 56, 22, green, true)
    P({ -46, 52, 46, 52, 34, 90, -34, 90 }, C(196, 110, 70))
    for i = -2, 2 do O(i % 2 * 10 - 5, i * 22, 2, 2, WHITE, 0, true) end
end

function THINGS.donut(O, L, P, B)
    O(0, 0, 82, 72, C(214, 150, 80)) O(0, -8, 74, 60, C(255, 130, 180)) O(0, -4, 26, 20, C(250, 240, 220))
    local bits = { -48, -30, C(80, 200, 255), -10, -46, C(255, 230, 60), 40, -34, WHITE, 52, 0, C(90, 220, 110), -54, 8, C(255, 230, 60), 26, 26, C(80, 200, 255), -28, 28, WHITE }
    for i = 1, #bits, 3 do L(bits[i], bits[i + 1], bits[i] + 11, bits[i + 1] + 5, 4, bits[i + 2], true) end
end

function THINGS.brick(O, L, P, B)
    P({ -90, -18, -60, -48, 92, -48, 62, -18 }, C(206, 96, 70))
    P({ 62, -18, 92, -48, 92, 20, 62, 50 }, C(140, 56, 42))
    B(-90, -18, 152, 68, C(178, 72, 52))
    O(-52, -33, 12, 6, C(120, 46, 36)) O(-4, -33, 12, 6, C(120, 46, 36)) O(44, -33, 12, 6, C(120, 46, 36))
end

function THINGS.key(O, L, P, B)
    local gold = C(250, 196, 50)
    L(-10, 0, 82, 0, 12, gold) B(52, 6, 14, 30, gold) B(76, 6, 12, 22, gold) O(-48, 0, 44, 44, gold) O(-52, 0, 18, 18, C(90, 60, 20))
end

function THINGS.clock(O, L, P, B)
    O(-52, -62, 26, 20, C(230, 60, 60), -40) O(52, -62, 26, 20, C(230, 60, 60), 40)
    L(-44, 62, -60, 84, 7, BLACK) L(44, 62, 60, 84, 7, BLACK)
    O(0, 4, 74, 74, C(230, 60, 60)) O(0, 4, 58, 58, WHITE)
    for i = 0, 11 do O(cos(i / 12 * pi * 2) * 46, 4 + sin(i / 12 * pi * 2) * 46, 3, 3, BLACK, 0, true) end
    L(0, 4, 0, -32, 5, BLACK, true) L(0, 4, 28, 18, 5, BLACK, true) O(0, 4, 7, 7, BLACK, 0, true)
end

function THINGS.bucket(O, L, P, B)
    local arc = { -68, -36, -46, -78, 0, -94, 46, -78, 68, -36 }
    for i = 1, #arc - 3, 2 do L(arc[i], arc[i + 1], arc[i + 2], arc[i + 3], 5, C(120, 120, 130)) end
    P({ -68, -36, 68, -36, 48, 82, -48, 82 }, C(80, 160, 220)) O(0, -36, 68, 14, C(50, 110, 170))
    L(-60, 10, 60, 10, 5, C(60, 130, 190), true)
end

function THINGS.balloon(O, L, P, B)
    L(0, 26, -14, 56, 2, INK, true) L(-14, 56, 8, 92, 2, INK, true)
    O(0, -30, 56, 66, C(235, 60, 70)) P({ -10, 44, 10, 44, 0, 30 }, C(235, 60, 70)) O(-22, -54, 10, 20, C(255, 170, 170), 28, true)
end

function THINGS.mug(O, L, P, B)
    O(56, 14, 30, 34, WHITE) O(52, 14, 14, 18, C(200, 205, 215))
    B(-58, -40, 112, 116, WHITE) O(-2, -40, 56, 14, C(120, 76, 44))
    L(-28, -62, -18, -92, 5, C(230, 235, 245), true) L(6, -58, 16, -90, 5, C(230, 235, 245), true)
    O(-20, 16, 7, 9, BLACK, 0, true) O(18, 16, 7, 9, BLACK, 0, true) L(-16, 44, 14, 44, 4, INK, true)
end

function THINGS.moon(O, L, P, B)
    O(0, 0, 80, 80, C(240, 236, 200))
    O(-32, -26, 18, 16, C(212, 206, 168), 0, true) O(30, 20, 24, 22, C(212, 206, 168), 0, true) O(-20, 40, 11, 10, C(212, 206, 168), 0, true)
    O(36, -38, 9, 9, C(212, 206, 168), 0, true) O(-20, -2, 6, 8, BLACK, 0, true) O(14, -4, 6, 8, BLACK, 0, true)
end

function THINGS.pickle(O, L, P, B)
    L(-44, 56, 40, -52, 34, C(110, 160, 50))
    local bumps = { -40, 36, -10, 34, -4, 4, 28, 0, 22, -34, 48, -40, -30, 60 }
    for i = 1, #bumps, 2 do O(bumps[i], bumps[i + 1], 6, 6, C(80, 125, 35), 0, true) end
    O(0, -22, 9, 9, WHITE) O(20, -4, 9, 9, WHITE) O(2, -21, 4, 4, BLACK, 0, true) O(22, -3, 4, 4, BLACK, 0, true)
end

function THINGS.door(O, L, P, B)
    B(-60, -94, 120, 186, C(120, 74, 40)) B(-48, -82, 96, 174, C(186, 120, 66))
    B(-32, -66, 64, 58, C(160, 100, 54)) B(-32, 8, 64, 66, C(160, 100, 54)) O(30, 0, 9, 9, C(250, 196, 50))
end

function THINGS.tooth(O, L, P, B)
    local white = C(250, 250, 242)
    L(-34, 0, -28, 68, 20, white) L(34, 0, 28, 68, 20, white) O(0, -22, 62, 52, white)
    O(-20, -22, 7, 9, BLACK, 0, true) O(20, -22, 7, 9, BLACK, 0, true) L(-16, 6, 16, 6, 4, INK, true)
    O(-36, -46, 10, 14, WHITE, 30, true)
end

function THINGS.leaf(O, L, P, B)
    P({ -88, 40, -50, -32, 14, -62, 90, -60, 62, 14, 4, 56 }, C(90, 190, 70))
    L(-92, 50, 70, -46, 4, C(50, 120, 40), true)
    L(-30, 14, -36, -26, 3, C(50, 120, 40), true) L(2, -6, 46, 2, 3, C(50, 120, 40), true) L(20, -18, 16, -48, 3, C(50, 120, 40), true)
end

function THINGS.bread(O, L, P, B)
    local crust = C(196, 128, 60)
    O(-34, -30, 46, 36, crust) O(34, -30, 46, 36, crust) B(-72, -28, 144, 98, crust)
    B(-56, -24, 112, 80, C(250, 222, 160), true) O(-28, -28, 30, 24, C(250, 222, 160), 0, true) O(28, -28, 30, 24, C(250, 222, 160), 0, true)
end

function THINGS.soap(O, L, P, B)
    P({ -82, 10, -62, -14, 62, -14, 82, 10, 82, 46, 62, 68, -62, 68, -82, 46 }, C(255, 150, 190))
    L(-42, 28, 42, 28, 8, C(255, 195, 218), true)
    O(-40, -44, 22, 22, C(225, 245, 255)) O(2, -64, 15, 15, C(225, 245, 255)) O(36, -40, 26, 26, C(225, 245, 255))
end

A.Things = THINGS
local THING_NAMES = {}
for name in pairs(THINGS) do THING_NAMES[#THING_NAMES + 1] = name end
table.sort(THING_NAMES)

local function Thing(name, x, y, size)
    local O, L, P, B = Frame(x, y, size / 200)
    LINE = max(3, size / 45)
    ;(THINGS[name] or THINGS.fish)(O, L, P, B)
end

-- ============================================================================
-- THE MAN (feet at x,y; k = size; tx,ty = what he points at)
-- ============================================================================
local function Man(x, y, k, look, pose, tx, ty)
    local function X(v) return x + v * k end
    local function Y(v) return y + v * k end
    local function L(x1, y1, x2, y2, r, col, plain) Limb(X(x1), Y(y1), X(x2), Y(y2), r * k, col, plain) end
    local function O(px, py, rx, ry, col, rot, plain) Oval(X(px), Y(py), rx * k, ry * k, col, rot, plain) end
    LINE = max(3, 5 * k)

    local skin, shirt = look.skin, look.shirt
    -- legs and shoes
    L(-18, -108, -28, -14, 15, look.pants) L(18, -108, 28, -14, 15, look.pants)
    O(-36, -8, 24, 12, BLACK) O(36, -8, 24, 12, BLACK)

    local toRight = tx >= x
    local side = toRight and 1 or -1
    local function Arm(s, ex, ey, hx, hy)
        L(s * 40, -196, ex, ey, 15, shirt)
        L(ex, ey, hx, hy, 11, skin)
        O(hx, hy, 14, 14, skin)
    end

    -- torso and neck
    L(0, -206, 0, -222, 13, skin)
    Shape({ X(-48), Y(-210), X(-30), Y(-216), X(30), Y(-216), X(48), Y(-210), X(32), Y(-104), X(-32), Y(-104) }, shirt)

    if pose == "flex" then
        for _, s in ipairs({ -1, 1 }) do
            Arm(s, s * 98, -190, s * 86, -256)
            O(s * 70, -200, 24, 21, shirt, 0, true)
        end
    elseif pose == "self" then
        Arm(-1, -84, -156, -38, -112)                                  -- hand on hip
        Arm(1, 92, -148, 40, -166)
        L(38, -170, 14, -180, 5, skin)                                 -- thumb of blame
    else
        local sx, sy = X(side * 40), Y(-196)
        local dx, dy = tx - sx, ty - sy
        local d = max(1, sqrt(dx * dx + dy * dy))
        dx, dy = dx / d, dy / d
        local ex, ey = side * 40 + dx * 56, -196 + dy * 56
        local hx, hy = side * 40 + dx * 112, -196 + dy * 112
        Arm(-side, -side * 82, -156, -side * 40, -112)
        Arm(side, ex, ey, hx, hy)
        L(hx + dx * 8, hy + dy * 8, hx + dx * 36, hy + dy * 36, 6, skin)
    end

    -- head
    O(-40, -256, 9, 12, skin) O(40, -256, 9, 12, skin)
    O(0, -258, 40, 44, skin)
    local hair = look.hair
    if look.style == 2 then                                            -- curls
        for i = -2, 2 do O(i * 17, -296 + math.abs(i) * 6, 14, 14, hair) end
    elseif look.style == 3 then                                        -- spikes
        for i = -2, 1 do Shape({ X(i * 18), Y(-294), X(i * 18 + 9), Y(-330), X(i * 18 + 18), Y(-294) }, hair) end
    elseif look.style == 4 then                                        -- cap
        O(0, -290, 40, 20, look.pants) L(side * 10, -288, side * 58, -284, 6, look.pants)
    elseif look.style == 5 then                                        -- flat top
        Shape({ X(-38), Y(-288), X(-34), Y(-316), X(34), Y(-316), X(38), Y(-288) }, hair)
    elseif look.style == 6 then                                        -- moustache and one hair
        L(0, -300, 8, -322, 2, hair, true)
    end
    local gaze = (pose == "self" or pose == "flex") and 0 or side * 4
    for _, s in ipairs({ -1, 1 }) do
        O(s * 15, -264, 10, 12, WHITE)
        O(s * 15 + gaze, -262, 5, 6, BLACK, 0, true)
        L(s * 7, -284 - (s > 0 and 4 or 0), s * 25, -282, 3, INK, true)
    end
    O(0, -234, 20, 12, C(120, 30, 40))
    Shape({ X(-18), Y(-243), X(18), Y(-243), X(14), Y(-236), X(-14), Y(-236) }, WHITE, true)
    if look.style == 6 then L(-18, -245, 18, -245, 6, hair) end
end

-- ============================================================================
-- PUTTING ONE TOGETHER
-- ============================================================================

-- the same seed gives the same advert to everyone
local function Rng(seed)
    local v = seed % 2147483646 + 1
    local function Next(n)
        v = (v * 48271) % 2147483647
        return floor(v / 2147483647 * n) + 1
    end
    Next(2) Next(2) Next(2)
    return Next
end

local POSES = { "right", "wrong", "self", "flex" }
local made = {}

function A.Recipe(seed)
    if made[seed] then return made[seed] end
    local R = Rng(seed)
    local i = R(#A.List)
    local ad = A.List[i]
    local r = {
        index = i, thing = ad[1], text = ad[2], pose = POSES[R(#POSES)],
        palette = PALETTES[R(#PALETTES)], footer = A.Footers[R(#A.Footers)],
        look = { skin = SKINS[R(#SKINS)], shirt = SHIRTS[R(#SHIRTS)], pants = PANTS[R(#PANTS)], hair = HAIRS[R(#HAIRS)], style = R(6) },
        onRight = R(2) == 1, backdrop = R(3),
    }
    -- the thing that has nothing to do with anything (fish turn up a lot)
    repeat r.wrong = R(4) == 1 and "fish" or THING_NAMES[R(#THING_NAMES)] until r.wrong ~= r.thing
    made[seed] = r
    return r
end

local function Wrap(text, font, width)
    surface.SetFont(font)
    local lines, line = {}, ""
    for word in string.gmatch(text, "%S+") do
        local try = line == "" and word or (line .. " " .. word)
        if line ~= "" and surface.GetTextSize(try) > width then
            lines[#lines + 1], line = line, word
        else
            line = try
        end
    end
    lines[#lines + 1] = line
    return lines
end

-- biggest lettering that fits the box
local function Headline(r, x, y, width, height)
    local font, lines
    for _, f in ipairs({ "TBMG_Ad_Big", "TBMG_Ad_Mid", "TBMG_Ad_Low" }) do
        font, lines = f, Wrap(r.text, f, width)
        local wide = 0
        for _, l in ipairs(lines) do wide = max(wide, (surface.GetTextSize(l))) end
        if wide <= width and #lines * LINE_HEIGHT[f] <= height then break end
    end
    local step = LINE_HEIGHT[font]
    local top = y + (height - #lines * step) / 2 + step / 2
    local p = r.palette
    for i, l in ipairs(lines) do
        local ly = top + (i - 1) * step
        for _, o in ipairs({ { 6, 7 }, { -3, 0 }, { 3, 0 }, { 0, -3 }, { 0, 3 } }) do
            draw.SimpleText(l, font, x + o[1], ly + o[2], p.rim, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
        draw.SimpleText(l, font, x, ly, p.ink, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end
end

local function Background(r, w, h, cx, cy)
    local p = r.palette
    surface.SetDrawColor(p.top.r, p.top.g, p.top.b, 255)
    surface.DrawRect(0, 0, w, h)
    local soft = Color(p.low.r, p.low.g, p.low.b, 255)
    if r.backdrop == 1 then                                            -- sunburst
        local reach = min(cy, h - cy, cx, w - cx)
        for i = 0, 11 do
            local a, b = i / 12 * pi * 2, (i + 0.5) / 12 * pi * 2
            Fill({ { x = cx, y = cy }, { x = cx + cos(a) * reach, y = cy + sin(a) * reach }, { x = cx + cos(b) * reach, y = cy + sin(b) * reach } }, soft)
        end
    elseif r.backdrop == 2 then                                        -- stripes
        for x = 0, w - h * 0.4 - 80, 190 do
            Fill({ { x = x + h * 0.4, y = 0 }, { x = x + h * 0.4 + 80, y = 0 }, { x = x + 80, y = h }, { x = x, y = h } }, soft)
        end
    else                                                               -- polka dots
        for row = 0, 3 do
            for col = 0, floor(w / 170) - 1 do
                Fill(OvalPts(90 + col * 170 + (row % 2) * 60, h * (0.14 + row * 0.22), 26, 26), soft)
            end
        end
    end
    surface.SetDrawColor(p.rim.r, p.rim.g, p.rim.b, 255)
    surface.DrawRect(0, h - 50, w, 50)
end

--- Paints advert number `seed` over 0,0 - w,h of the current 2D canvas.
--- Made for 1200 x 600 (billboard) and 1350 x 350 (trailer side).
function A.Paint(seed, w, h)
    local r = A.Recipe(seed)
    local wide = w / h > 3
    local k = wide and 0.86 or 1                                       -- size of the man (330 tall at 1)
    local function Side(x) if r.onRight then return w - x end return x end
    local manX, floorY = Side(wide and 120 or 190), h - 56
    local mainX, mainY, mainSize, farX, farY, farSize
    if wide then
        mainX, mainY, mainSize = Side(385), h - 150, 200
        farX, farY, farSize = Side(w - 100), 88, 130
    else
        mainX, mainY, mainSize = w / 2 + (r.onRight and -20 or 20), h - 190, 250
        farX, farY, farSize = Side(w - 140), h - 215, 160
    end

    Background(r, w, h, mainX, mainY)

    if r.pose == "wrong" then
        Thing(r.wrong, farX, farY, farSize)
    end
    Thing(r.thing, mainX, mainY, mainSize)

    local tx, ty = mainX, mainY
    if r.pose == "wrong" then tx, ty = farX, farY end
    Man(manX, floorY, k, r.look, r.pose, tx, ty)

    if wide then
        local from, to = 520, w - (r.pose == "wrong" and 190 or 40)
        Headline(r, Side((from + to) / 2), 8, to - from, h - 66)
    else
        Headline(r, w / 2, 10, w - 70, 230)
    end

    local p = r.palette
    draw.SimpleText(r.footer, "TBMG_Ad_Foot", w / 2, h - 25, p.ink, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end
