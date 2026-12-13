--[[===========================================================================
    Paints one advert from a number (the seed): which of the ads, what colours,
    which Garry's Mod character is in it and what on earth they are doing:
      right  pointing at the thing being advertised
      wrong  pointing at something else entirely, off in the background
      self   pointing at themselves
      flex   just flexing

    The characters and things are the real game models, photographed once each
    into a render target ("Picture") and then drawn flat on the poster.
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

-- who turns up: the "avatar" on the poster
A.People = {
    "models/kleiner.mdl", "models/barney.mdl", "models/alyx.mdl", "models/breen.mdl", "models/monk.mdl",
    "models/gman_high.mdl", "models/mossman.mdl", "models/eli.mdl", "models/odessa.mdl", "models/police.mdl",
    "models/combine_soldier.mdl", "models/humans/group01/male_07.mdl", "models/humans/group01/female_02.mdl",
    "models/humans/group03/male_05.mdl", "models/player/skeleton.mdl", "models/player/charple.mdl",
}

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

local function OvalPts(x, y, rx, ry)
    local pts = {}
    for i = 0, 19 do
        local t = i / 20 * pi * 2
        pts[#pts + 1] = { x = x + cos(t) * rx, y = y + sin(t) * ry }
    end
    return pts
end

-- ============================================================================
-- PICTURES: a game model, posed, photographed into a render target
-- ============================================================================
local SIZE, SLOTS = 512, 48
local slots, wanted, byKey, clock = {}, {}, {}, 0

local function Turn(v, axis, ang)                       -- v turned about a unit axis (radians, right handed)
    local c, s = cos(ang), sin(ang)
    return v * c + axis:Cross(v) * s + axis * (axis:Dot(v) * (1 - c))
end

local function Below(mdl, bone)                         -- the bone and everything hanging off it
    local out = { bone }
    for i = bone + 1, mdl:GetBoneCount() - 1 do
        local p = mdl:GetBoneParent(i)
        while p > bone do p = mdl:GetBoneParent(p) end
        if p == bone then out[#out + 1] = i end
    end
    return out
end

--- Swing the limb starting at `bone` so that it points along `dir` (the next joint being `child`)
function A.Aim(mdl, bone, child, dir)
    local m, c = mdl:GetBoneMatrix(bone), mdl:GetBoneMatrix(child)
    if not m or not c then return false end
    local pivot = m:GetTranslation()
    local now = (c:GetTranslation() - pivot):GetNormalized()
    local axis = now:Cross(dir)
    local len = axis:Length()
    if len < 0.001 then return true end
    axis = axis / len
    local ang = math.acos(math.Clamp(now:Dot(dir), -1, 1))
    for _, b in ipairs(Below(mdl, bone)) do
        local mx = mdl:GetBoneMatrix(b)
        if mx then
            local a = mx:GetAngles()
            a:RotateAroundAxis(axis, math.deg(ang))
            mx:SetTranslation(pivot + Turn(mx:GetTranslation() - pivot, axis, ang))
            mx:SetAngles(a)
            mdl:SetBoneMatrix(b, mx)
        end
    end
    return true
end

-- Arm directions in the character's own space (+X toward the viewer, +Y their left = right of the picture)
-- aim = { y, z } of the thing pointed at, as seen on the poster
function A.ArmPose(pose, aim)
    if pose == "flex" then
        return { L = { Vector(0.1, 1, 0.05), Vector(0.15, -0.1, 1) }, R = { Vector(0.1, -1, 0.05), Vector(0.15, 0.1, 1) } }
    elseif pose == "self" then
        return { R = { Vector(0.5, -0.45, -0.75), Vector(0.25, 0.75, 0.6) } }
    elseif pose == "right" or pose == "wrong" then
        local side = aim.y >= 0 and "L" or "R"
        local d = Vector(0.3, aim.y, aim.z):GetNormalized()
        return { [side] = { d, d } }
    end
    return {}
end

local function PoseArms(mdl, arms)
    for side, dirs in pairs(arms) do
        local up, fore, hand = mdl:LookupBone("ValveBiped.Bip01_" .. side .. "_UpperArm"),
            mdl:LookupBone("ValveBiped.Bip01_" .. side .. "_Forearm"), mdl:LookupBone("ValveBiped.Bip01_" .. side .. "_Hand")
        if up and fore and hand then
            A.Aim(mdl, up, fore, dirs[1]:GetNormalized())
            A.Aim(mdl, fore, hand, dirs[2]:GetNormalized())
        end
    end
end

local function Model(path)
    local mdl = ClientsideModel(path, RENDERGROUP_OTHER)
    if not IsValid(mdl) then return end
    mdl:SetNoDraw(true)
    mdl:SetPos(vector_origin)
    mdl:SetAngles(angle_zero)
    return mdl
end

-- where the camera stands for a person (knees up) and for a thing (all of it, from a little above)
local function Shot(spec, mdl)
    if spec.person then
        local look = Vector(0, 0, 50)
        return look + Vector(230, 0, 8), Angle(2, 180, 0), 19
    end
    local mins, maxs = mdl:GetModelRenderBounds()
    local centre, radius = (mins + maxs) / 2, (maxs - mins):Length() / 2
    local ang = Angle(18, 215, 0)
    return centre - ang:Forward() * (radius / math.sin(rad(14))), ang, 28
end

local function Photograph(spec, rt)
    local mdl = Model(spec.path)
    if not mdl then return false end
    if spec.skin then mdl:SetSkin(spec.skin) end
    if spec.person then
        local seq = mdl:LookupSequence("idle_subtle")
        if not seq or seq < 0 then seq = mdl:LookupSequence("lineidle01") end
        if not seq or seq < 0 then seq = mdl:LookupSequence("idle_all_01") end
        if seq and seq >= 0 then mdl:ResetSequence(seq) end
        mdl:SetCycle(0)
        mdl:AddCallback("BuildBonePositions", function(m) PoseArms(m, spec.arms) end)
    else
        mdl:SetAngles(Angle(spec.pitch or 0, spec.turn or 0, 0))
    end
    mdl:InvalidateBoneCache()
    mdl:SetupBones()
    local pos, ang, fov = Shot(spec, mdl)

    render.PushRenderTarget(rt)
    render.Clear(0, 0, 0, 0, true, true)
    cam.Start3D(pos, ang, fov, 0, 0, SIZE, SIZE, 4, 4000)
        render.SetWriteDepthToDestAlpha(false)
        render.OverrideAlphaWriteEnable(true, true)
        render.SuppressEngineLighting(true)
        render.ResetModelLighting(0.45, 0.45, 0.48)
        render.SetModelLighting(BOX_FRONT, 1.05, 1.02, 0.98)
        render.SetModelLighting(BOX_TOP, 1.0, 1.0, 1.0)
        render.SetModelLighting(BOX_RIGHT, 0.7, 0.7, 0.72)
        render.SetColorModulation(1, 1, 1)
        render.SetBlend(1)
        mdl:DrawModel()
        render.SuppressEngineLighting(false)
        render.OverrideAlphaWriteEnable(false)
        render.SetWriteDepthToDestAlpha(true)
    cam.End3D()
    render.PopRenderTarget()
    mdl:Remove()
    return true
end

local function Slot(i)
    local s = slots[i]
    if s then return s end
    local rt = GetRenderTarget("tbmg_ad_picture_" .. i, SIZE, SIZE)
    s = { rt = rt, used = 0, mat = CreateMaterial("tbmg_ad_picture_mat_" .. i, "UnlitGeneric", {
        ["$basetexture"] = rt:GetName(), ["$translucent"] = 1, ["$vertexalpha"] = 1, ["$vertexcolor"] = 1 }) }
    slots[i] = s
    return s
end

--- The material showing `spec`, or nil until its picture has been taken (next frame or so)
function A.Picture(spec)
    clock = clock + 1
    local s = byKey[spec.key]
    if s then
        s.used = clock
        return s.mat
    end
    wanted[spec.key] = spec
end

-- render targets may only be drawn into between frames, one picture each frame is plenty
hook.Add("PreRender", "TBMG_Ads_Photograph", function()
    local key, spec = next(wanted)
    if not key then return end
    wanted[key] = nil
    if byKey[key] then return end
    local best
    for i = 1, SLOTS do
        if not slots[i] then best = i break end
        if not best or slots[i].used < slots[best].used then best = i end
    end
    local s = Slot(best)
    if s.key then byKey[s.key] = nil end
    if Photograph(spec, s.rt) then
        s.key, s.used, byKey[key] = key, clock, s
    else
        s.key = nil
    end
end)

--- Draw a picture centred at x, y, with a cut-out sticker rim
local function Stick(spec, x, y, size, rim)
    local mat = A.Picture(spec)
    if not mat then return end
    surface.SetMaterial(mat)
    local e = max(size / 90, 3)
    surface.SetDrawColor(rim.r, rim.g, rim.b, 255)
    for _, o in ipairs({ { -e, 0 }, { e, 0 }, { 0, -e }, { 0, e } }) do
        surface.DrawTexturedRect(x - size / 2 + o[1], y - size / 2 + o[2], size, size)
    end
    surface.SetDrawColor(255, 255, 255, 255)
    surface.DrawTexturedRect(x - size / 2, y - size / 2, size, size)
end

local function ThingSpec(name)
    local p = A.Props[name] or A.Props.error
    return { key = "thing_" .. name, path = p[1], skin = p.skin, pitch = p.pitch, turn = p.turn }
end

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
local THING_NAMES = {}
for name in pairs(A.Props) do THING_NAMES[#THING_NAMES + 1] = name end
table.sort(THING_NAMES)
local made = {}

function A.Recipe(seed)
    if made[seed] then return made[seed] end
    local R = Rng(seed)
    local i = R(#A.List)
    local ad = A.List[i]
    local r = {
        index = i, thing = ad[1], text = ad[2], pose = POSES[R(#POSES)],
        palette = PALETTES[R(#PALETTES)], footer = A.Footers[R(#A.Footers)],
        person = A.People[R(#A.People)],
        onRight = R(2) == 1, backdrop = R(3),
    }
    -- the thing that has nothing to do with anything (the seagull turns up a lot)
    repeat r.wrong = R(4) == 1 and "seagull" or THING_NAMES[R(#THING_NAMES)] until r.wrong ~= r.thing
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
    local function Side(x) if r.onRight then return w - x end return x end
    local man = wide and 290 or 380                                    -- size of the character's picture
    local manX, manY = Side(wide and 140 or 210), h - 50 - man / 2
    local mainX, mainY, mainSize, farX, farY, farSize
    if wide then
        mainX, mainY, mainSize = Side(390), h - 150, 190
        farX, farY, farSize = Side(w - 95), 100, 150
    else
        mainX, mainY, mainSize = w / 2 + (r.onRight and -40 or 40), h - 190, 260
        farX, farY, farSize = Side(w - 150), h - 200, 190
    end

    Background(r, w, h, mainX, mainY)

    local rim = r.palette.rim
    if r.pose == "wrong" then Stick(ThingSpec(r.wrong), farX, farY, farSize, rim) end
    Stick(ThingSpec(r.thing), mainX, mainY, mainSize, rim)

    -- which way the arm goes: from the character's shoulder to the thing, to the nearest sixth of a turn or so
    local tx, ty = mainX, mainY
    if r.pose == "wrong" then tx, ty = farX, farY end
    local aim
    if r.pose == "right" or r.pose == "wrong" then
        local dx, dy = tx - manX, (manY - man * 0.12) - ty
        local lift = math.Clamp(math.floor(math.atan(dy / max(math.abs(dx), 1)) / rad(15) + 0.5), -3, 3)
        aim = { y = (dx >= 0 and 1 or -1) * cos(rad(lift * 15)), z = sin(rad(lift * 15)), step = lift, side = dx >= 0 and 1 or -1 }
    end
    local key = r.person .. "_" .. r.pose .. (aim and ("_" .. aim.side .. "_" .. aim.step) or "")
    Stick({ key = key, path = r.person, person = true, arms = A.ArmPose(r.pose, aim) }, manX, manY, man, rim)

    if wide then
        local from, to = 500, w - (r.pose == "wrong" and 200 or 40)
        Headline(r, Side((from + to) / 2), 8, to - from, h - 66)
    else
        Headline(r, w / 2, 10, w - 70, 230)
    end

    local p = r.palette
    draw.SimpleText(r.footer, "TBMG_Ad_Foot", w / 2, h - 25, p.ink, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end
