--[[===========================================================================
    Day and night on tbmg_main_city, flipped by a switch in the hidden room.

    The map is lit for the day.  Night is painted over it: a dark sky with stars and a moon, a cool dim
    colour over everything, dark fog, and the street lamps (and traffic lights) glowing.
    Where the lamps stand comes from sh_tbmg_mapdata.lua, written by the map builder.
===========================================================================--]]

if not CLIENT then return end

local night = 0                 -- 0 = day, 1 = night, in between while it changes
local ours

local function ourMap()
    if ours == nil then ours = game.GetMap() == "tbmg_main_city" end
    return ours
end

hook.Add("Think", "TBMG_DayNight", function()
    if not ourMap() then return end
    local want = GetGlobalBool("tbmg_night", false) and 1 or 0
    if night ~= want then night = math.Approach(night, want, FrameTime() / 3) end
end)

-- ---------------------------------------------------------------- the sky
local stars
local moon = Material("sprites/light_glow02_add")

local function makeStars()
    stars = {}
    for i = 1, 220 do
        local a, up = math.Rand(0, math.pi * 2), math.Rand(0.05, 1)
        local flat = math.sqrt(1 - up * up)
        stars[i] = { at = Vector(math.cos(a) * flat, math.sin(a) * flat, up) * 900, size = math.Rand(5, 12), light = math.random(120, 255) }
    end
end

hook.Add("PostDraw2DSkyBox", "TBMG_DayNight", function()
    if night <= 0 then return end
    if not stars then makeStars() end
    render.OverrideDepthEnable(true, false)
    cam.Start2D()
    surface.SetDrawColor(8, 11, 24, 250 * night)
    surface.DrawRect(0, 0, ScrW(), ScrH())
    cam.End2D()
    cam.Start3D(vector_origin, EyeAngles())
    render.SetMaterial(moon)
    for _, s in ipairs(stars) do
        render.DrawSprite(s.at, s.size, s.size, Color(s.light, s.light, 255, 255 * night))
    end
    render.DrawSprite(Vector(420, 520, 560), 170, 170, Color(200, 215, 255, 255 * night))
    render.DrawSprite(Vector(420, 520, 560), 90, 90, Color(255, 255, 255, 255 * night))
    cam.End3D()
    render.OverrideDepthEnable(false, false)
end)

-- ---------------------------------------------------------------- the colour of the night, and the fog
local mod = {
    ["$pp_colour_addr"] = 0, ["$pp_colour_addg"] = 0, ["$pp_colour_addb"] = 0,
    ["$pp_colour_brightness"] = 0, ["$pp_colour_contrast"] = 1, ["$pp_colour_colour"] = 1,
    ["$pp_colour_mulr"] = 0, ["$pp_colour_mulg"] = 0, ["$pp_colour_mulb"] = 0,
}

hook.Add("RenderScreenspaceEffects", "TBMG_DayNight", function()
    if night <= 0 then return end
    mod["$pp_colour_addb"] = 0.04 * night
    mod["$pp_colour_brightness"] = -0.09 * night
    mod["$pp_colour_contrast"] = 1 - 0.38 * night
    mod["$pp_colour_colour"] = 1 - 0.35 * night
    DrawColorModify(mod)
end)

local function darkFog(scale)
    if night <= 0 then return end
    render.FogMode(MATERIAL_FOG_LINEAR)
    render.FogStart(600 * scale)
    render.FogEnd(9000 * scale)
    render.FogMaxDensity(0.8 * night)
    render.FogColor(8, 11, 22)
    return true
end
hook.Add("SetupWorldFog", "TBMG_DayNight", function() return darkFog(1) end)
hook.Add("SetupSkyboxFog", "TBMG_DayNight", function(scale) return darkFog(scale) end)

-- ---------------------------------------------------------------- street lamps: a glow on every head, real light on the nearest
local glow = Material("sprites/light_glow02_add")

hook.Add("PostDrawTranslucentRenderables", "TBMG_DayNight", function(depth, sky)
    if depth or sky or night <= 0 or not TBMG_MAPDATA then return end
    local eye = EyePos()
    render.SetMaterial(glow)
    local col, pool = Color(255, 214, 150, 255 * night), Color(255, 190, 110, 70 * night)
    for _, at in ipairs(TBMG_MAPDATA.lamps) do
        if eye:DistToSqr(at) < 4500 * 4500 then
            local under = at - Vector(0, 0, 16)                     -- just under the lamp's hood, or it hides the glow
            render.DrawSprite(under, 260, 260, col)
            render.DrawSprite(under, 70, 70, col)
            render.DrawQuadEasy(Vector(at.x, at.y, at.z - 418), vector_up, 620, 620, pool, 0)    -- the pool of light on the ground
        end
    end
end)

timer.Create("TBMG_DayNightLamps", 0.25, 0, function()
    if night <= 0 or not ourMap() or not TBMG_MAPDATA then return end
    local lp = LocalPlayer()
    if not IsValid(lp) then return end
    local eye, near = lp:EyePos(), {}
    for i, at in ipairs(TBMG_MAPDATA.lamps) do
        local d = eye:DistToSqr(at)
        if d < 2200 * 2200 then near[#near + 1] = { i = i, at = at, d = d } end
    end
    table.sort(near, function(a, b) return a.d < b.d end)
    for n = 1, math.min(8, #near) do
        local light = DynamicLight(5000 + near[n].i)
        if light then
            light.pos = near[n].at - Vector(0, 0, 30)
            light.r, light.g, light.b = 255, 200, 130
            light.brightness = 4 * night
            light.Size, light.Decay, light.DieTime = 1000, 0, CurTime() + 0.4
        end
    end
end)
