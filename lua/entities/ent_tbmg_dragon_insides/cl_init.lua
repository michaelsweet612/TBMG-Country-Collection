include("shared.lua")

-- Paints the rooms of TBMG_INSIDES. Vertex coloured and unlit, so it looks the same
-- on every map; built once for each visit.

local I = TBMG_INSIDES
local sin, cos, min, max, abs, floor, pi = math.sin, math.cos, math.min, math.max, math.abs, math.floor, math.pi

local Flesh = CreateMaterial("tbmg_dragon_flesh_v1", "UnlitGeneric", { ["$basetexture"] = "color/white", ["$vertexcolor"] = "1", ["$nocull"] = "1" })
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
local function Sheet(out, o, du, dv, nu, nv, n, amp, ridge, r, g, b, alpha)
    local function P(i, j)
        local u, v = i / nu, j / nv
        local edge = min(1, min(u, 1 - u, v, 1 - v) * 7)                  -- meets the next sheet flat
        local h = (ridge(u, v) + (Hash(i, j) - 0.5) * 0.35) * amp * edge
        local p = o + du * u + dv * v + n * h
        local k = 0.72 + 0.28 * math.Clamp(ridge(u, v) * 0.5 + 0.5, 0, 1) + (Hash(i + 3, j + 9) - 0.5) * 0.10
        return { p.x, p.y, p.z, min(255, r * k), min(255, g * k), min(255, b * k), alpha or 255 }
    end
    for i = 0, nu - 1 do
        for j = 0, nv - 1 do
            local a, b2, c, d = P(i, j), P(i + 1, j), P(i + 1, j + 1), P(i, j + 1)
            Tri(out, a, b2, c)
            Tri(out, a, c, d)
        end
    end
end

local function Cone(out, base, tip, rad, r, g, b)
    local d = (tip - base):GetNormalized()
    local side = d:Cross(Vector(0.3, 0.9, 0.1)):GetNormalized()
    local up = d:Cross(side)
    local function V(p, k) return { p.x, p.y, p.z, r * k, g * k, b * k, 255 } end
    for i = 0, 5 do
        local a, a2 = i / 6 * pi * 2, (i + 1) / 6 * pi * 2
        Tri(out, V(base + (side * cos(a) + up * sin(a)) * rad, 0.75 + 0.2 * cos(a)),
            V(base + (side * cos(a2) + up * sin(a2)) * rad, 0.75 + 0.2 * cos(a2)), V(tip, 1))
    end
end

local function Disc(out, c, ay, az, ry, rz, r, g, b)
    local function V(p, k) return { p.x, p.y, p.z, r * k, g * k, b * k, 255 } end
    for i = 0, 19 do
        local a, a2 = i / 20 * pi * 2, (i + 1) / 20 * pi * 2
        Tri(out, V(c, 0.3), V(c + ay * (cos(a) * ry) + az * (sin(a) * rz), 1), V(c + ay * (cos(a2) * ry) + az * (sin(a2) * rz), 1))
    end
end

local X, Y, Z = Vector(1, 0, 0), Vector(0, 1, 0), Vector(0, 0, 1)

--- floor, ceiling and four walls of a room; `skip` names walls left out
local function Room(out, room, amp, ridge, floorAmp, wall, roof, ground, skip)
    local a, b = room.mins, room.maxs
    local w, d, h = b.x - a.x, b.y - a.y, b.z - a.z
    local function N(len) return max(4, floor(len / 7)) end
    Sheet(out, a, X * w, Y * d, N(w), N(d), Z, floorAmp, ridge, ground[1], ground[2], ground[3])
    Sheet(out, a + Z * h, X * w, Y * d, N(w), N(d), -Z, amp, ridge, roof[1], roof[2], roof[3])
    Sheet(out, a, X * w, Z * h, N(w), N(h), Y, amp, ridge, wall[1], wall[2], wall[3])
    Sheet(out, a + Y * d, X * w, Z * h, N(w), N(h), -Y, amp, ridge, wall[1], wall[2], wall[3])
    if not (skip and skip.front) then Sheet(out, a, Y * d, Z * h, N(d), N(h), X, amp, ridge, wall[1], wall[2], wall[3]) end
    Sheet(out, a + X * w, Y * d, Z * h, N(d), N(h), -X, amp, ridge, wall[1], wall[2], wall[3])
end

local function BuildSolid()
    local out = {}

    -- mouth: a soft tongue underfoot, a ridged palate, teeth down both sides
    local m = I.Mouth
    Room(out, m, 3, function(u, v) return sin(u * pi * 16) * 0.6 end, 1.1, { 170, 62, 78 }, { 190, 88, 100 }, { 222, 108, 128 }, { front = true })
    Sheet(out, Vector(6, -18, 1.3), X * 92, Y * 36, 16, 8, Z, 1.6, function(u, v) return 1 - abs(v - 0.5) * 2.6 end, 236, 126, 146)
    for x = 8, 104, 11 do
        for _, s in ipairs({ -1, 1 }) do
            local tall = 8 + Hash(x, s) * 4
            Cone(out, Vector(x, s * 33, 0), Vector(x + 1, s * 30, tall), 3.6, 250, 244, 228)
            Cone(out, Vector(x + 5, s * 33, 46), Vector(x + 4, s * 30, 46 - tall), 3.6, 250, 244, 228)
        end
    end
    -- the way down, and the little bell hanging over it
    Disc(out, Vector(110.5, 0, 14), Y, Z, 17, 15, 96, 14, 30)
    Cone(out, Vector(104, 0, 46), Vector(104, 0, 29), 4, 214, 80, 100)

    -- stomach: deep folds
    local s = I.Stomach
    Room(out, s, 9, function(u, v) return sin(v * pi * 13 + sin(u * 9) * 1.6) end, 1.2, { 176, 78, 96 }, { 150, 58, 80 }, { 188, 92, 108 })
    Disc(out, Vector(229, 0, s.mins.z + 20), Y, Z, 30, 22, 112, 28, 50)                     -- the far way out

    -- the long way round: tight ringed folds, the middle block included
    local g = I.Gut
    Room(out, g, 4, function(u, v) return sin(u * pi * 24) end, 0.8, { 204, 112, 124 }, { 188, 96, 110 }, { 216, 128, 138 })
    local k = I.Block
    local w, d, h = k.maxs.x - k.mins.x, k.maxs.y - k.mins.y, k.maxs.z - k.mins.z
    local ring = function(u, v) return sin(u * pi * 20) end
    Sheet(out, k.mins, X * w, Z * h, 40, 6, -Y, 4, ring, 204, 112, 124)
    Sheet(out, k.mins + Y * d, X * w, Z * h, 40, 6, Y, 4, ring, 204, 112, 124)
    Sheet(out, k.mins + X * w, Y * d, Z * h, 30, 6, X, 4, ring, 204, 112, 124)
    Sheet(out, k.mins, Y * d, Z * h, 30, 6, -X, 4, ring, 204, 112, 124)
    return out
end

--- the see-through parts: pools in the stomach, and the daylight at the front of the mouth
local function BuildWet()
    local out = {}
    local s = I.Stomach
    Sheet(out, Vector(70, -88, s.mins.z + 1.6), X * 120, Y * 64, 20, 10, Z, 0.8, function(u, v) return sin(u * 22) * sin(v * 17) end, 190, 214, 90, 150)
    Sheet(out, Vector(40, 34, s.mins.z + 1.6), X * 90, Y * 56, 14, 9, Z, 0.8, function(u, v) return sin(u * 19) * sin(v * 23) end, 190, 214, 90, 150)
    local m = I.Mouth
    Sheet(out, Vector(0.4, m.mins.y, 0), Y * (m.maxs.y - m.mins.y), Z * m.maxs.z, 2, 2, X, 0, function() return 1 end, 255, 255, 255, 250)
    return out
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
    self:SetRenderBounds(Vector(-20, -120, -560), Vector(260, 170, 70))
end

function ENT:Build()
    self.Solid_ = Bake(BuildSolid(), Flesh)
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

function ENT:Draw()
    local lp = LocalPlayer()
    if not IsValid(lp) or lp:GetPos():DistToSqr(self:GetPos()) > 900 * 900 then return end
    if not self.Solid_ then self:Build() end

    local m = Matrix()
    m:Translate(self:GetPos())
    render.SetMaterial(Flesh)
    cam.PushModelMatrix(m)
    for _, part in ipairs(self.Solid_) do part:Draw() end
    cam.PopModelMatrix()

    render.SetColorModulation(0.92, 0.82, 0.72)
    for _, prop in ipairs(self.Snacks) do
        if IsValid(prop) then prop:DrawModel() end
    end
    render.SetColorModulation(1, 1, 1)

    render.SetMaterial(Wet)
    cam.PushModelMatrix(m)
    for _, part in ipairs(self.Wet_) do part:Draw() end
    cam.PopModelMatrix()

    -- the light at the end, and daylight past her teeth
    local out = self:GetPos() + I.GutEnd + Vector(0, 0, 10)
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
    for _, list_ in ipairs({ self.Solid_ or {}, self.Wet_ or {} }) do
        for _, part in ipairs(list_) do part:Destroy() end
    end
    for _, prop in ipairs(self.Snacks or {}) do
        if IsValid(prop) then prop:Remove() end
    end
    self.Solid_, self.Wet_, self.Snacks = nil, nil, nil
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
