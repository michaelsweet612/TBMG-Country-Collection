include("shared.lua")

-- Paints the rooms of TBMG_INSIDES with the living walls of autorun/sh_tbmg_flesh.lua.
-- Unlit, so it looks the same on every map; built once for each visit.

local I = TBMG_INSIDES
local sin, cos, min, max, abs, floor, pi = math.sin, math.cos, math.min, math.max, math.abs, math.floor, math.pi

local Flesh = CreateMaterial("tbmg_dragon_flesh_v1", "UnlitGeneric", { ["$basetexture"] = "color/white", ["$vertexcolor"] = "1", ["$nocull"] = "1" })
local STRANDS = {          -- mucus, well above a shrunken head
    { from = Vector(52, -58, -152), to = Vector(90, -78, -196), sag = 24, width = 2.4, drip = true },
    { from = Vector(150, 40, -150), to = Vector(196, 62, -192), sag = 30, width = 2.0, drip = true },
    { from = Vector(116, -10, -146), to = Vector(140, 22, -150), sag = 44, width = 1.8, drip = true },
    { from = Vector(34, 62, -160), to = Vector(14, 22, -172), sag = 20, width = 2.2, drip = false },
}

local Wet = CreateMaterial("tbmg_dragon_wet_v1", "UnlitGeneric", { ["$basetexture"] = "color/white", ["$vertexcolor"] = "1",
    ["$vertexalpha"] = "1", ["$translucent"] = "1", ["$nocull"] = "1" })
local Glow = Material("sprites/light_glow02_add")

local function Hash(a, b)
    local v = sin(a * 12.9898 + b * 78.233) * 43758.5453
    return v - floor(v)
end

local function Tri(out, a, b, c)
    out[#out + 1] = a
    out[#out + 1] = b
    out[#out + 1] = c
end

--- a rumpled sheet: corner o, edges du and dv, pushed along n; colour (r, g, b) darkens in the folds
local function Sheet(out, o, du, dv, nu, nv, n, amp, ridge, r, g, b)
    local flat = abs(n.z) > 0.5 and 3 or (abs(n.x) > 0.5 and 1 or 2)
    local function P(i, j)
        local u, v = i / nu, j / nv
        local edge = min(1, min(u, 1 - u, v, 1 - v) * 7)                  -- meets the next sheet flat
        local h = (ridge(u, v) + (Hash(i, j) - 0.5) * 0.35) * amp * edge
        local p = o + du * u + dv * v + n * h
        local proud = math.Clamp(ridge(u, v) * 0.5 + 0.5, 0, 1)
        local k = (0.66 + 0.46 * proud + (Hash(i + 3, j + 9) - 0.5) * 0.10) * (0.55 + 0.45 * edge)
        return { x = p.x, y = p.y, z = p.z, u = (flat == 1 and p.y or p.x) / 46, v = (flat == 3 and p.y or p.z) / 46,
            r = min(255, r * k * 1.14), g = min(255, g * k * 1.1), b = min(255, b * k * 1.1),
            shine = proud ^ 3 * edge * (0.35 + 0.65 * Hash(i + 7, j + 2)) }
    end
    for i = 0, nu - 1 do
        for j = 0, nv - 1 do
            local a, b2, c, d = P(i, j), P(i + 1, j), P(i + 1, j + 1), P(i, j + 1)
            Tri(out, a, b2, c)
            Tri(out, a, c, d)
        end
    end
end

--- a rounded, curved thing from base to tip: radius(t) along it, bowed by `bend`, shaded softly
local function Horn(out, base, tip, bend, radius, shade)
    local rings, sides = 7, 10
    local d = (tip - base):GetNormalized()
    local side = d:Cross(Vector(0.31, 0.95, 0.12)):GetNormalized()
    local up = d:Cross(side)
    local function V(i, k)
        local t, a = i / rings, k / sides * pi * 2
        local n = side * cos(a) + up * sin(a)
        local p = base + (tip - base) * t + bend * sin(t * pi) + n * radius(t)
        local light = 0.72 + 0.28 * math.Clamp(n.z * 0.6 - n.x * 0.5 + 0.4, 0, 1) + max(0, -n.x * 0.6 + n.z * 0.5) ^ 6 * 0.3
        local r, g, b = shade(t)
        return { p.x, p.y, p.z, min(255, r * light), min(255, g * light), min(255, b * light), 255 }
    end
    for i = 0, rings - 1 do
        for k = 0, sides - 1 do
            local a, b, c, e = V(i, k), V(i, k + 1), V(i + 1, k + 1), V(i + 1, k)
            Tri(out, a, b, c)
            Tri(out, a, c, e)
        end
    end
end

--- ivory, warm and gummy at the root
local function Ivory(t)
    local k = math.Clamp(t / 0.35, 0, 1)
    return 214 + 34 * k, 150 + 90 * k, 140 + 80 * k
end

local X, Y, Z = Vector(1, 0, 0), Vector(0, 1, 0), Vector(0, 0, 1)

--- floor, ceiling and four walls of a room; `skip` names walls left out
local function Room(out, room, amp, ridge, floorAmp, wall, roof, ground, skip)
    local a, b = room.mins, room.maxs
    local w, d, h = b.x - a.x, b.y - a.y, b.z - a.z
    local function N(len) return max(4, floor(len / 4)) end
    Sheet(out, a, X * w, Y * d, N(w), N(d), Z, floorAmp, ridge, ground[1], ground[2], ground[3])
    Sheet(out, a + Z * h, X * w, Y * d, N(w), N(d), -Z, amp, ridge, roof[1], roof[2], roof[3])
    Sheet(out, a, X * w, Z * h, N(w), N(h), Y, amp, ridge, wall[1], wall[2], wall[3])
    Sheet(out, a + Y * d, X * w, Z * h, N(w), N(h), -Y, amp, ridge, wall[1], wall[2], wall[3])
    if not (skip and skip.front) then Sheet(out, a, Y * d, Z * h, N(d), N(h), X, amp, ridge, wall[1], wall[2], wall[3]) end
    Sheet(out, a + X * w, Y * d, Z * h, N(d), N(h), -X, amp, ridge, wall[1], wall[2], wall[3])
end

--- the mouth and the gut: rumpled walls, textured; `bone` gets the teeth and the dark way down
local function BuildSoft(bone)
    local out = {}

    -- mouth: a broad tongue underfoot and teeth down both sides (its walls are a chamber, see Mouth)
    Sheet(out, Vector(6, -18, 1.3), X * 92, Y * 36, 24, 14, Z, 1.6, function(u, v) return 1 - abs(v - 0.5) * 2.6 end, 236, 126, 146)
    for x = 8, 104, 11 do
        for _, s in ipairs({ -1, 1 }) do
            local tall = 8 + Hash(x, s) * 4
            local function Taper(t) return 3.7 * (1 - t ^ 1.7) + 0.12 end
            Horn(bone, Vector(x, s * 34, -1), Vector(x + 1.5, s * 31.5, tall), Vector(0, s * 1.8, 0), Taper, Ivory)
            Horn(bone, Vector(x + 5, s * 34, 49), Vector(x + 3.5, s * 31, 46 - tall), Vector(0, s * 1.8, 0), Taper, Ivory)
        end
    end
    -- the little bell hanging over the way down
    Horn(bone, Vector(103, 0, 52), Vector(102, 0, 30), Vector(0, 0, 0),
        function(t) return 1.6 + 2.6 * math.Clamp((t - 0.45) / 0.3, 0, 1) * math.Clamp((1 - t) / 0.2, 0, 1) end,
        function() return 222, 92, 108 end)
    return out
end

--- the mouth is a rounded chamber too, its throat puckered at the back
local function Mouth()
    local m = I.Mouth
    local w = m.maxs.x - m.mins.x
    return {
        rx = w / 2 + 14, ry = m.maxs.y + 9, floor = m.mins.z, mid = 22, top = 63, p = 5, fold = 3.5, folds = 21,
        floorFold = 0.7, seed = 2, tint = { 214, 92, 108 }, lamps = { { -44, 0, 38 }, { 26, 16, 40 } },
        gates = { { 1, 0, -0.12, 0.34, 30 } },
    }, Vector(w / 2, 0, 0)
end

--- the stomach is a real chamber, round the box you can walk in
local function Belly()
    local s = I.Stomach
    local w, d = s.maxs.x - s.mins.x, s.maxs.y - s.mins.y
    local z = s.mins.z
    return {
        rx = w / 2 + 18, ry = d / 2 + 18, floor = z, mid = z + 48, top = z + 138, p = 8, fold = 8, folds = 15,
        floorFold = 1.2, seed = 9, tint = { 226, 106, 114 }, lamps = { { -20, -30, z + 100 }, { 60, 40, z + 60 } },
        gates = { { -0.72, 0, 0.70, 0.30, 40 },          -- where you slid in
                  { 1, 0, -0.22, 0.24, 34 } },           -- the far way out
    }, Vector(s.mins.x + w / 2, 0, 0)
end

--- the see-through part: the daylight at the front of the mouth
local function BuildWet()
    local m = I.Mouth
    local a, b = m.mins.y, m.maxs.y
    local function V(y, z) return { 0.4, y, z, 255, 255, 255, 250 } end
    return { V(a, 0), V(b, 0), V(b, m.maxs.z), V(a, 0), V(b, m.maxs.z), V(a, m.maxs.z) }
end

local function Bake(tris, mat)
    local made, n = {}, #tris / 3
    -- a mesh holds at most 65535 vertices
    for start = 0, n - 1, 20000 do
        local count = min(20000, n - start)
        local m = Mesh(mat)
        mesh.Begin(m, MATERIAL_TRIANGLES, count)
        for i = start * 3 + 1, (start + count) * 3 do
            local p = tris[i]
            mesh.Position(Vector(p[1], p[2], p[3]))
            mesh.Color(p[4], p[5], p[6], p[7])
            mesh.TexCoord(0, 0, 0)
            mesh.AdvanceVertex()
        end
        mesh.End()
        made[#made + 1] = m
    end
    return made
end

-- half-eaten snacks, all of them enormous from down here
local SNACKS = {
    { "models/props_junk/watermelon01.mdl", 62, -46, 7, 1.0 },
    { "models/food/burger.mdl", 110, 52, 0, 1.6 },
    { "models/food/hotdog.mdl", 150, -58, 2, 1.6 },
    { "models/props_junk/popcan01a.mdl", 96, -18, 4, 1.4 },
    { "models/props_junk/garbage_takeoutcarton001a.mdl", 172, 30, 6, 1.0 },
    { "models/props_junk/garbage_milkcarton002a.mdl", 48, 58, 5, 1.0 },
    { "models/props_junk/garbage_glassbottle003a.mdl", 132, 8, 4, 1.1 },
    { "models/props_junk/watermelon01.mdl", 190, -40, 7, 0.8 },
    { "models/food/burger.mdl", 70, 20, 0, 1.2 },
    { "models/food/hotdog.mdl", 118, 74, 2, 1.4 },
}

function ENT:Initialize()
    self:SetRenderBounds(Vector(-30, -240, -790), Vector(600, 240, 80))
end

function ENT:Build()
    local bone = {}
    self.Soft = TBMG_FLESH.Bake(BuildSoft(bone))
    local shape, middle = Belly()
    self.Belly = TBMG_FLESH.Bake(TBMG_FLESH.Chamber(shape))
    self.Middle = middle
    local lips, centre = Mouth()
    self.Jaws = TBMG_FLESH.Bake(TBMG_FLESH.Chamber(lips))
    self.JawsAt = centre
    self.Solid_ = Bake(bone, Flesh)
    self.Wet_ = Bake(BuildWet(), Wet)
    self.Snacks = {}
    for k, s in ipairs(SNACKS) do
        local prop = ClientsideModel(s[1], RENDERGROUP_OPAQUE)
        if IsValid(prop) then
            prop:SetNoDraw(true)
            prop:SetModelScale(s[5], 0)
            prop:SetPos(self:GetPos() + Vector(s[2], s[3], I.Stomach.mins.z + s[4]))
            prop:SetAngles(Angle(Hash(k, 1) * 30 - 15, Hash(k, 2) * 360, Hash(k, 3) * 30 - 15))
            self.Snacks[#self.Snacks + 1] = prop
        end
    end
end

-- ropes of mucus, one in a few corridors, found once
local MUCUS
local function Mucus()
    if MUCUS then return MUCUS end
    MUCUS = {}
    local M = TBMG_MAZE
    for k = 0, M.LEVELS - 1 do
        for j = 0, M.D - 1 do
            for i = 0, M.W - 1 do
                if M.IsOpen(k, i, j) and (i * 7 + j * 13 + k * 5) % 4 == 0 then
                    local c = M.Center(k, i, j)
                    local top = c + Vector(((i * 3) % 5 - 2) * 3, ((j * 5) % 5 - 2) * 3, M.HEIGHT - 4)
                    MUCUS[#MUCUS + 1] = { from = top, to = top + Vector(((i + j) % 3 - 1) * 4, 0, -11 - (i + k) % 6), sag = 3 + (i + j) % 4,
                        width = 0.9, drip = (i + j) % 3 == 0, at = top }
                end
            end
        end
    end
    return MUCUS
end

--- the long way round: the surface (worked out a little each frame the first time), glowing lifts, mucus, the light
function ENT:DrawMaze(pos, lp, now)
    local X = TBMG_INTESTINE
    X.Start()
    if not X.Done then
        X.Pump(0.006)
        return
    end
    local m = Matrix()
    m:Translate(pos)
    for _, baked in pairs(X.Done) do TBMG_FLESH.Draw(baked, m, now) end

    local near = {}
    local eye = lp:GetPos() - pos
    for _, s in ipairs(Mucus()) do
        if s.at:DistToSqr(eye) < 260 * 260 then near[#near + 1] = s end
    end
    TBMG_FLESH.Strands(pos, near, now)

    -- the lifts: a warm glow and a stream of motes carried along
    render.SetMaterial(Glow)
    for n, l in ipairs(TBMG_MAZE.Lifts) do
        local a, b = TBMG_MAZE.Center(l.from[1], l.from[2], l.from[3]), TBMG_MAZE.Center(l.to[1], l.to[2], l.to[3])
        local lo = Vector(a.x, a.y, a.z + 10)
        if lo:DistToSqr(eye) < 520 * 520 then
            local pulse = 0.8 + 0.2 * sin(now * 3 + n)
            local up = b.z > a.z
            local col = up and Color(150, 215, 255) or Color(255, 176, 120)
            render.DrawSprite(pos + lo + Vector(0, 0, 8), 34 * pulse, 34 * pulse, col)
            for k = 0, 7 do
                local t = (now * 0.7 + k / 8) % 1
                local z = a.z + 10 + (b.z - a.z) * t
                render.DrawSprite(pos + Vector(a.x + sin(k * 2 + now) * 5, a.y + cos(k * 3 + now) * 5, z), 5, 5, col)
            end
        end
    end
end

function ENT:Draw()
    local lp = LocalPlayer()
    if not IsValid(lp) or lp:GetPos():DistToSqr(self:GetPos()) > 1500 * 1500 then return end
    if not self.Solid_ then self:Build() end

    local now, pos = CurTime(), self:GetPos()
    local m = Matrix()
    m:Translate(pos)
    local belly = Matrix()
    belly:Translate(pos + self.Middle)
    TBMG_FLESH.Draw(self.Soft, m, now)
    TBMG_FLESH.Draw(self.Belly, belly, now)
    local jaws = Matrix()
    jaws:Translate(pos + self.JawsAt)
    TBMG_FLESH.Draw(self.Jaws, jaws, now)

    render.SetMaterial(Flesh)
    cam.PushModelMatrix(m)
    for _, part in ipairs(self.Solid_) do part:Draw() end
    cam.PopModelMatrix()

    render.SetColorModulation(0.92, 0.82, 0.72)
    for _, prop in ipairs(self.Snacks) do
        if IsValid(prop) then prop:DrawModel() end
    end
    render.SetColorModulation(1, 1, 1)

    local floorZ = I.Stomach.mins.z
    local mid = pos + self.Middle + Vector(0, 0, floorZ + 1.6)
    TBMG_FLESH.Pool(mid, 108, 90, now, 0)
    TBMG_FLESH.Bubbles(mid, 96, 80, now, 16, 0)
    TBMG_FLESH.Strands(pos, STRANDS, now)

    render.SetMaterial(Wet)
    cam.PushModelMatrix(m)
    for _, part in ipairs(self.Wet_) do part:Draw() end
    cam.PopModelMatrix()

    self:DrawMaze(pos, lp, now)

    -- the light at the end, and daylight past her teeth
    local out = pos + I.MazeOut + Vector(0, 0, 14)
    local pulse = 1 + sin(CurTime() * 4) * 0.15
    render.SetMaterial(Glow)
    render.DrawSprite(out, 46 * pulse, 46 * pulse, Color(255, 250, 220))
    for k = 1, 9 do
        local t = (CurTime() * 0.6 + k / 9) % 1
        local a = k * 2.4 + CurTime()
        render.DrawSprite(out + Vector(cos(a) * 9, sin(a) * 9, t * 22 - 10), 5 * (1 - t), 5 * (1 - t), Color(255, 240, 160))
    end
    render.DrawSprite(self:GetPos() + Vector(3, 0, 24), 90, 70, Color(235, 245, 255, 150))
end

function ENT:OnRemove()
    TBMG_FLESH.Destroy(self.Soft)
    TBMG_FLESH.Destroy(self.Belly)
    TBMG_FLESH.Destroy(self.Jaws)
    for _, list_ in ipairs({ self.Solid_ or {}, self.Wet_ or {} }) do
        for _, part in ipairs(list_) do part:Destroy() end
    end
    for _, prop in ipairs(self.Snacks or {}) do
        if IsValid(prop) then prop:Remove() end
    end
    self.Solid_, self.Wet_, self.Snacks, self.Soft, self.Belly, self.Jaws = nil, nil, nil, nil, nil, nil
end

-- ------------------------------------------------------------------ being small

net.Receive("TBMG_Juniper_Tiny", function()
    local on, lp = net.ReadBool(), LocalPlayer()
    if not IsValid(lp) then return end
    if on then
        lp:SetHull(Vector(-3.2, -3.2, 0), Vector(3.2, 3.2, 14.4))
        lp:SetHullDuck(Vector(-3.2, -3.2, 0), Vector(3.2, 3.2, 7.2))
    else
        lp:ResetHull()
    end
end)

--- the view down her throat while you slide
hook.Add("HUDPaint", "TBMG_Juniper_Swallow", function()
    local lp = LocalPlayer()
    if not (IsValid(lp) and lp:GetNWBool("TBMG_InDragon", false)) then return end
    for _, tour in ipairs(ents.FindByClass("ent_tbmg_dragon_insides")) do
        if tour:GetVisitor() == lp and tour:GetRide() > 0 then
            local t = CurTime() - tour:GetRideStart()
            local w, h = ScrW(), ScrH()
            local fade = math.Clamp(min(t / 0.3, (2.2 - t) / 0.4), 0, 1)
            surface.SetDrawColor(92, 18, 34, 235 * fade)
            surface.DrawRect(0, 0, w, h)
            for k = 0, 9 do
                local r = ((k / 10 + t * 0.9) % 1) ^ 2 * w * 0.85
                surface.DrawCircle(w / 2 + sin(t * 3 + k) * 26, h / 2 + cos(t * 2.3 + k) * 18, r, 226, 112, 128, 255 * fade)
                surface.DrawCircle(w / 2 + sin(t * 3 + k) * 26, h / 2 + cos(t * 2.3 + k) * 18, r + 3, 226, 112, 128, 190 * fade)
            end
        end
    end
end)

-- walls are close when you are small
hook.Add("CalcView", "TBMG_Juniper_Tiny", function(ply, pos, angles, fov)
    if not ply:GetNWBool("TBMG_InDragon", false) then return end
    return { origin = pos, angles = angles, fov = fov, znear = 1 }
end)
