--[[===========================================================================
    MCPD SWAT kit, all matte black (nothing reflective): loaded plate carrier,
    plain combat helmet with chin strap, MCPD
    patches on both sleeves, elbow and knee pads, duty belt and a drop-leg
    holster. Built on top of cl_tbmg_vest.lua, which hands over its mesh tools
    and draws the result. Shapes are fitted to the metrocop by vest_fit.py.
===========================================================================--]]

TBMG_SWATGEAR = {}

local sin, cos, pi, abs, max, min, floor = math.sin, math.cos, math.pi, math.abs, math.max, math.min, math.floor

-- cloth and kit shades: near black, but far enough apart to read
local CLOTH  = { 33, 34, 38 }
local WEB    = { 55, 57, 63 }
local POUCH  = { 47, 48, 54 }
local FLAP   = { 30, 31, 35 }
local HARD   = { 43, 45, 50 }
local RUBBER = { 20, 20, 22 }
local METAL  = { 72, 76, 84 }
local RED    = { 150, 30, 26 }

local PatchMat

-- the patch artwork, on a material that takes the same lighting tint as the rest of the kit
local function Patch()
    if PatchMat then return PatchMat end
    local art = Material("tbmg/mcpd_patch.png", "smooth mips")
    PatchMat = CreateMaterial("tbmg_mcpd_patch_v1", "UnlitGeneric", {
        ["$basetexture"] = "color/white",
        ["$vertexcolor"] = "1",
        ["$alphatest"]   = "1",
        ["$nocull"]      = "1",
    })
    local tex = art:GetTexture("$basetexture")
    if tex then PatchMat:SetTexture("$basetexture", tex) end
    return PatchMat
end

--- Add the SWAT pieces. `k` is the vest builder's tool box, `Part` adds a piece to a bone,
--- `verts` is the chest mesh being built.
function TBMG_SWATGEAR.Build(k, fit, grow, Part, verts)
    local Vert, Quad, Blob = k.Vert, k.Quad, k.Blob

    --- a short round thing lying along x (1), y (2) or z (3)
    local function Can(out, axis, c, r, half, col, sides)
        sides = sides or 12
        local function P(a, t, rr)
            local u, v = cos(a) * rr, sin(a) * rr
            if axis == 1 then return { c[1] + t, c[2] + u, c[3] + v } end
            if axis == 2 then return { c[1] + u, c[2] + t, c[3] + v } end
            return { c[1] + u, c[2] + v, c[3] + t }
        end
        local function N(a)
            if axis == 1 then return { 0, cos(a), sin(a) } end
            if axis == 2 then return { cos(a), 0, sin(a) } end
            return { cos(a), sin(a), 0 }
        end
        for i = 0, sides - 1 do
            local a, b = 2 * pi * i / sides, 2 * pi * (i + 1) / sides
            Quad(out, Vert(P(a, -half, r), N(a), col), Vert(P(b, -half, r), N(b), col), Vert(P(b, half, r), N(b), col), Vert(P(a, half, r), N(a), col))
            for _, d in ipairs({ -1, 1 }) do
                local n = { axis == 1 and d or 0, axis == 2 and d or 0, axis == 3 and d or 0 }
                Quad(out, Vert(P(0, d * half, 0), n, col), Vert(P(a, d * half, r), n, col), Vert(P(b, d * half, r), n, col), Vert(P(0, d * half, 0), n, col))
            end
        end
    end

    local function Box(out, c, r, col) Blob(out, c, r, col, 0.22, 6, 8) end      -- light: there are many

    -- ------------------------------------------------------------ plate carrier
    for _, z in ipairs({ -6.3, -4.7, 0.4, 1.9 }) do k.Tape(verts, fit, z, z + 0.55, 5.6, 1, grow, WEB) end      -- webbing
    for _, z in ipairs({ -6.0, -4.3, -2.6 }) do k.Tape(verts, fit, z, z + 0.55, 5.4, -1, grow, WEB) end
    local function Front(z, y) return k.SurfaceX(fit, z, y, 1, grow) end

    for _, y in ipairs({ -3.1, 0, 3.1 }) do                                    -- three rifle magazine pouches
        local x = Front(-3.2, y) + 0.6
        Box(verts, { x, y, -3.6 }, { 0.85, 1.35, 2.0 }, POUCH)
        Box(verts, { x + 0.1, y, -1.35 }, { 0.62, 1.0, 0.85 }, RUBBER)          -- magazine standing proud
        Box(verts, { x + 0.1, y, -0.55 }, { 0.68, 1.08, 0.18 }, HARD)
        Box(verts, { x + 0.82, y, -2.4 }, { 0.12, 0.42, 1.35 }, FLAP)           -- pull-tab retainer
        Box(verts, { x + 0.9, y, -3.4 }, { 0.12, 0.5, 0.28 }, WEB)
    end
    local x = Front(1.4, 2.7) + 0.45
    Box(verts, { x, 2.7, 1.2 }, { 0.55, 2.0, 1.15 }, POUCH)                     -- admin pouch
    Box(verts, { x + 0.42, 2.7, 1.55 }, { 0.2, 1.85, 0.55 }, FLAP)
    x = Front(1.4, -2.9) + 0.5
    Box(verts, { x, -2.9, 1.2 }, { 0.6, 1.6, 0.55 }, RUBBER)                    -- tourniquet under its band
    Box(verts, { x + 0.3, -3.6, 1.2 }, { 0.42, 0.22, 0.66 }, RED)
    Box(verts, { x + 0.3, -2.3, 1.2 }, { 0.42, 0.45, 0.66 }, WEB)

    local ry = fit.strapY
    x = Front(5.2, ry) + 0.65
    Box(verts, { x, ry, 4.9 }, { 0.75, 0.95, 1.7 }, RUBBER)                     -- radio on the left strap
    Box(verts, { x + 0.72, ry, 5.6 }, { 0.12, 0.6, 0.35 }, METAL)
    Can(verts, 3, { x, ry + 0.45, 7.9 }, 0.17, 1.4, RUBBER, 8)                  -- aerial
    Can(verts, 3, { x, ry - 0.5, 6.75 }, 0.32, 0.25, HARD, 10)                  -- knob

    local function Side(z) local m = 0 for _, p in ipairs(k.RingAt(fit, z, grow)) do if abs(p[2]) > m then m = abs(p[2]) end end return m end
    local sy = Side(-3.4)
    Box(verts, { 0.6, sy + 0.45, -3.6 }, { 1.7, 0.75, 2.0 }, POUCH)             -- radio / utility pouch, left ribs
    Box(verts, { 0.6, sy + 1.15, -2.3 }, { 1.55, 0.18, 0.55 }, FLAP)
    for _, dx in ipairs({ 0.0, 1.9 }) do                                        -- two flash-bangs, right ribs
        Box(verts, { dx - 0.6, -sy - 0.35, -4.3 }, { 0.9, 0.55, 1.2 }, POUCH)
        Can(verts, 3, { dx - 0.6, -sy - 0.65, -2.6 }, 0.62, 0.95, METAL, 10)
        Can(verts, 3, { dx - 0.6, -sy - 0.65, -1.45 }, 0.34, 0.22, RUBBER, 8)
    end
    local back = k.SurfaceX(fit, -3.4, 0, -1, grow)
    Box(verts, { back - 0.55, 2.6, -4.2 }, { 0.65, 2.1, 2.1 }, POUCH)           -- back panel pouches, low, so SWAT still reads
    Box(verts, { back - 0.55, -2.6, -4.2 }, { 0.65, 2.1, 2.1 }, POUCH)
    Box(verts, { back - 1.15, 2.6, -2.7 }, { 0.14, 1.95, 0.55 }, FLAP)
    Box(verts, { back - 1.15, -2.6, -2.7 }, { 0.14, 1.95, 0.55 }, FLAP)
    Box(verts, { back - 1.2, -2.6, -4.6 }, { 0.12, 0.9, 0.9 }, RED)             -- first aid tag

    --- radius of a limb tube at height z, angle a (0 = forward, pi/2 = the wearer's left)
    local function Round(tube, z, a, lift)
        local rings = tube.rings
        local lo, hi = rings[1], rings[#rings]
        for i = 1, #rings - 1 do
            if z >= rings[i].z and z <= rings[i + 1].z then lo, hi = rings[i], rings[i + 1] break end
        end
        local t = (hi.z > lo.z) and max(0, min(1, (z - lo.z) / (hi.z - lo.z))) or 0
        local n = #lo.r
        local at = (a % (2 * pi)) / (2 * pi) * n
        local i = floor(at)
        local f = at - i
        local function R(ring) return ring.r[i % n + 1] * (1 - f) + ring.r[(i + 1) % n + 1] * f end
        local r = R(lo) + (R(hi) - R(lo)) * t + lift
        return { lo.cx + (hi.cx - lo.cx) * t + cos(a) * r, lo.cy + (hi.cy - lo.cy) * t + sin(a) * r, z }
    end

    -- ------------------------------------------------------------ helmet
    -- a plain matte combat helmet: round shell down over the tops of the ears, low at the back,
    -- a few screws, chin and nape straps
    local head = fit.head
    if head then
        local hat = {}
        local cx, rx, ry2, base, top = head.cx - 0.1, head.rx + 0.34, head.ry + 0.5, head.base, head.top + 0.5
        -- how far the edge sits above or below the brow line, going round from the front
        local EDGE = { { 0, 0.75 }, { 40, 0.6 }, { 65, 0.05 }, { 90, -1.55 }, { 122, -2.05 }, { 155, -2.15 }, { 180, -1.95 } }
        local function Rim(u)
            local d = math.deg(u) % 360
            if d > 180 then d = 360 - d end
            for i = 1, #EDGE - 1 do
                local p, q = EDGE[i], EDGE[i + 1]
                if d <= q[1] then
                    local t = (d - p[1]) / (q[1] - p[1])
                    return base + p[2] + (q[2] - p[2]) * t * t * (3 - 2 * t)
                end
            end
            return base + EDGE[#EDGE][2]
        end
        local function At(u, v, lift)
            local cv = cos(v) ^ 0.6
            local rim = Rim(u)
            return { cx + cos(u) * (rx + lift) * cv, sin(u) * (ry2 + lift) * cv, rim + (top + lift - rim) * sin(v) },
                   { k.Norm(cos(u) * cv / rx, sin(u) * cv / ry2, sin(v) / (top - rim)) }
        end
        local function Shell(u, v, lift, col) local p, n = At(u, v, lift) return Vert(p, n, col) end
        local rows, cols = 10, 36
        local function V0(i) return i == 0 and 0 or 0.09 + (pi / 2 - 0.09) * (i - 1) / (rows - 1) end
        for i = 0, rows - 1 do
            local col, lift0, lift1 = HARD, 0, 0
            if i == 0 then col, lift0, lift1 = RUBBER, 0.14, 0.12 end                                 -- edge trim
            for j = 0, cols - 1 do
                local u0, u1 = 2 * pi * j / cols, 2 * pi * (j + 1) / cols
                Quad(hat, Shell(u0, V0(i), lift0, col), Shell(u1, V0(i), lift0, col), Shell(u1, V0(i + 1), lift1, col), Shell(u0, V0(i + 1), lift1, col))
            end
        end
        for _, s in ipairs({ 1, -1 }) do                                                              -- screws
            for _, at in ipairs({ { 58, 0.3 }, { 100, 0.36 }, { 134, 0.2 } }) do
                Blob(hat, At(math.rad(at[1]) * s, at[2], 0.08), { 0.24, 0.24, 0.24 }, METAL, 0.8, 4, 8)
            end
        end

        local jaw = fit.jaw
        if jaw then
            -- a flat strap lying on the face, along { angle round the head, height } points
            local function Ribbon(path, wide, col)
                local last
                for i = 1, #path - 1 do
                    local p, q = path[i], path[i + 1]
                    for step = (i == 1) and 0 or 1, 6 do
                        local t = step / 6
                        local a, z = p[1] + (q[1] - p[1]) * t, p[2] + (q[2] - p[2]) * t
                        local at
                        if p[3] then                                                                  -- leaving the shell
                            local on = Round(jaw, q[2], math.rad(q[1]), 0.12)
                            at = { p[3][1] + (on[1] - p[3][1]) * t, p[3][2] + (on[2] - p[3][2]) * t, p[3][3] + (on[3] - p[3][3]) * t }
                        else
                            at = Round(jaw, z, math.rad(a), 0.12)
                        end
                        local out = { cos(math.rad(a)), sin(math.rad(a)), 0 }
                        if last then
                            local dx, dy, dz = at[1] - last[1], at[2] - last[2], at[3] - last[3]
                            local sx, sy, sz = k.Norm(out[2] * dz - out[3] * dy, out[3] * dx - out[1] * dz, out[1] * dy - out[2] * dx)
                            local h = wide / 2
                            Quad(hat, Vert({ last[1] + sx * h, last[2] + sy * h, last[3] + sz * h }, out, col),
                                      Vert({ at[1] + sx * h, at[2] + sy * h, at[3] + sz * h }, out, col),
                                      Vert({ at[1] - sx * h, at[2] - sy * h, at[3] - sz * h }, out, col),
                                      Vert({ last[1] - sx * h, last[2] - sy * h, last[3] - sz * h }, out, col))
                        end
                        last = at
                    end
                end
            end
            for _, s in ipairs({ 1, -1 }) do
                local join = { 84 * s, base - 2.9 }
                Ribbon({ { 68 * s, base, At(math.rad(68) * s, 0.04, -0.3) }, { 80 * s, base - 1.5 }, join }, 0.55, WEB)
                Ribbon({ { 120 * s, base - 1.5, At(math.rad(120) * s, 0.04, -0.3) }, { 102 * s, base - 1.9 }, join }, 0.55, WEB)
                Ribbon({ join, { 55 * s, base - 4.0 }, { 24 * s, base - 4.6 }, { 0, base - 4.75 } }, 0.62, WEB)     -- under the chin
                Ribbon({ join, { 130 * s, base - 2.5 }, { 180 * s, base - 2.2 } }, 0.6, WEB)                        -- round the nape
            end
            local nape = Round(jaw, base - 2.2, pi, 0.3)
            Box(hat, nape, { 0.35, 1.55, 0.95 }, FLAP)
            Box(hat, Round(jaw, base - 3.45, math.rad(-72), 0.3), { 0.5, 0.35, 0.55 }, RUBBER)                      -- buckle
            Box(hat, Round(jaw, base - 4.75, 0, 0.2), { 0.35, 0.75, 0.5 }, FLAP)                                    -- chin pad
        end
        Part("Head1", head, hat)
    end

    -- ------------------------------------------------------------ arms and legs
    --- a curved plate on a limb: centre angle, half width, from z0 to z1; `lift(s, t)` shapes it
    local function Plate(out, tube, a, halfA, z0, z1, lift, col, edge)
        local na, nz = 10, 8
        local function P(i, j) local s, t = i / na * 2 - 1, j / nz * 2 - 1
            local p = Round(tube, z0 + (z1 - z0) * j / nz, a + halfA * s, lift(s, t))
            local n = { cos(a + halfA * s), sin(a + halfA * s), t * 0.5 }
            return Vert(p, n, (edge and (abs(s) > 0.75 or abs(t) > 0.75)) and edge or col)
        end
        for i = 0, na - 1 do
            for j = 0, nz - 1 do Quad(out, P(i, j), P(i + 1, j), P(i + 1, j + 1), P(i, j + 1)) end
        end
    end

    local function Strip(out, tube, z0, z1, lift, col) Plate(out, tube, 0, pi, z0, z1, function() return lift end, col) end

    local function Pad(out, tube, a)
        Plate(out, tube, a, 1.15, -2.6, 1.3, function(s, t) return 0.25 + 0.75 * max(0, 1 - s * s) * max(0, 1 - t * t * t * t) end, HARD, RUBBER)
        Strip(out, tube, -2.0, -1.3, 0.12, WEB)
        Strip(out, tube, 0.5, 1.1, 0.12, WEB)
    end

    for _, s in ipairs({ "L", "R" }) do
        if fit["elbow" .. s] then
            local out = {}
            Pad(out, fit["elbow" .. s], pi)
            Part(s .. "_Forearm", fit["elbow" .. s], out)
        end
        if fit["knee" .. s] then
            local out = {}
            Pad(out, fit["knee" .. s], 0)
            Part(s .. "_Calf", fit["knee" .. s], out)
        end
    end

    -- the MCPD patch, wrapped round the outside of each sleeve
    for _, s in ipairs({ "L", "R" }) do
        local arm = fit["arm" .. s]
        if arm then
            local mid = s == "L" and pi / 2 or -pi / 2
            local z0, z1, halfW = -5.5, -0.7, 2.05
            local radius = 3.4
            local halfA = halfW / radius
            local tris, na, nz = {}, 10, 8
            local function P(i, j)
                local a = mid + halfA * (i / na * 2 - 1)
                local p = Round(arm, z0 + (z1 - z0) * j / nz, a, 0.22)
                return { p[1], p[2], p[3], cos(a), sin(a), 0, 255, 255, 255, i / na, 1 - j / nz }
            end
            for i = 0, na - 1 do
                for j = 0, nz - 1 do Quad(tris, P(i, j), P(i + 1, j), P(i + 1, j + 1), P(i, j + 1)) end
            end
            Part(s .. "_UpperArm", arm, tris, nil, Patch())
        end
    end

    -- ------------------------------------------------------------ drop-leg holster
    local thigh = fit.thighR
    if thigh then
        local out, out2 = {}, {}
        local side = -pi / 2                                             -- the outside of the right leg
        Strip(out, thigh, -6.6, -5.7, 0.16, WEB)
        Strip(out, thigh, -10.6, -9.7, 0.16, WEB)
        Plate(out, thigh, side, 0.75, -11.4, -5.0, function() return 0.34 end, FLAP)    -- the panel
        Plate(out, thigh, side, 0.14, -5.0, -3.0, function() return 0.3 end, WEB)       -- up to the belt
        local y = Round(thigh, -8.2, side, 0.34)[2]
        Box(out, { 0.2, y - 0.75, -8.9 }, { 1.45, 0.75, 2.5 }, HARD)                    -- holster shell
        Box(out, { 0.2, y - 1.5, -8.1 }, { 0.5, 0.12, 0.5 }, METAL)                     -- release catch
        Box(out, { 0.2, y - 0.75, -11.5 }, { 1.2, 0.62, 0.3 }, RUBBER)
        Box(out2, { 0.1, y - 0.75, -5.95 }, { 1.35, 0.55, 0.62 }, RUBBER)               -- the pistol: slide
        Box(out2, { -0.75, y - 0.8, -5.0 }, { 0.55, 0.45, 1.15 }, RUBBER)               -- and grip
        Box(out2, { -1.15, y - 0.8, -4.35 }, { 0.16, 0.5, 0.5 }, METAL)
        Part("R_Thigh", thigh, out)
        Part("R_Thigh", thigh, out2, nil, nil, "pistol")
    end

    -- ------------------------------------------------------------ duty belt
    local hips = fit.hips
    if hips then
        local belt = {}
        local z = hips.z
        for _, s in ipairs({ -1, 1 }) do
            Box(belt, { 1.4, s * (hips.side + 0.45), z }, { 1.2, 0.8, 1.6 }, POUCH)      -- belt pouches
            Box(belt, { 1.4, s * (hips.side + 1.15), z + 1.0 }, { 1.1, 0.16, 0.5 }, FLAP)
            Box(belt, { hips.back - 0.4, s * 2.6, z }, { 0.95, 1.8, 1.8 }, POUCH)
        end
        Box(belt, { -1.6, hips.side + 0.7, z - 1.4 }, { 1.6, 1.0, 2.1 }, FLAP)          -- dump pouch
        for i = 0, 2 do                                                                  -- flex cuffs
            Box(belt, { hips.back - 0.9, -4.6 - i * 0.42, z - 0.6 }, { 0.14, 0.14, 2.3 }, RUBBER)
        end
        Part("Pelvis", hips, belt)
    end
end


--- MCPD shoulder patch on both sleeves, and `chevrons` gold chevrons below it (the officer's rank: 1 to 3, or 0 for none)
function TBMG_SWATGEAR.Sleeves(k, fit, Part, chevrons)
    local Quad, Vert = k.Quad, k.Vert
    local GOLD = { 214, 170, 56 }

    local function Round(tube, z, a, lift)
        local rings = tube.rings
        local lo, hi = rings[1], rings[#rings]
        for i = 1, #rings - 1 do
            if z >= rings[i].z and z <= rings[i + 1].z then lo, hi = rings[i], rings[i + 1] break end
        end
        local t = (hi.z > lo.z) and max(0, min(1, (z - lo.z) / (hi.z - lo.z))) or 0
        local n = #lo.r
        local at = (a % (2 * pi)) / (2 * pi) * n
        local i = floor(at)
        local f = at - i
        local function R(ring) return ring.r[i % n + 1] * (1 - f) + ring.r[(i + 1) % n + 1] * f end
        local r = R(lo) + (R(hi) - R(lo)) * t + lift
        return { lo.cx + (hi.cx - lo.cx) * t + cos(a) * r, lo.cy + (hi.cy - lo.cy) * t + sin(a) * r, z }
    end

    for _, s in ipairs({ "L", "R" }) do
        local arm = fit["arm" .. s]
        if arm then
            local mid = s == "L" and pi / 2 or -pi / 2
            local radius = 3.4

            -- the patch
            local z0, z1, halfA = -5.5, -0.7, 2.05 / radius
            local tris, na, nz = {}, 10, 8
            local function P(i, j)
                local a = mid + halfA * (i / na * 2 - 1)
                local p = Round(arm, z0 + (z1 - z0) * j / nz, a, 0.22)
                return { p[1], p[2], p[3], cos(a), sin(a), 0, 255, 255, 255, i / na, 1 - j / nz }
            end
            for i = 0, na - 1 do
                for j = 0, nz - 1 do Quad(tris, P(i, j), P(i + 1, j), P(i + 1, j + 1), P(i, j + 1)) end
            end
            Part(s .. "_UpperArm", arm, tris, nil, Patch())

            -- the rank: gold chevrons pointing up, one under another
            if chevrons and chevrons > 0 then
                local gold = {}
                local steps, wide = 8, 1.7 / radius
                for c = 1, chevrons do
                    local base = -6.3 - (c - 1) * 0.62
                    local function C(i, lift)
                        local t = i / steps * 2 - 1
                        local a = mid + wide * t
                        local z = base + 0.62 * (1 - math.abs(t)) + lift
                        local p = Round(arm, z, a, 0.14)
                        return Vert(p, { cos(a), sin(a), 0 }, GOLD)
                    end
                    for i = 0, steps - 1 do Quad(gold, C(i, 0), C(i + 1, 0), C(i + 1, 0.36), C(i, 0.36)) end
                end
                Part(s .. "_UpperArm", arm, gold)
            end
        end
    end
end
