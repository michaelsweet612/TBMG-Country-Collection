--[[===========================================================================
    What the switches in the hidden room look and sound like: snow, rain and chaos.
    The server says which are on (sv_tbmg_secretroom.lua).
===========================================================================--]]

if not CLIENT then return end

local emitter
local nextDrop, nextSky, open = 0, 0, false
local loops = {}

local SOUNDS = {
    rain  = { path = "ambient/weather/rumble_rain_nowind.wav", volume = 0.6 },
    chaos = { path = "ambient/alarms/citadel_alert_loop2.wav", volume = 0.35 },
}

local function sound(name, on)
    local playing = loops[name]
    if on and not playing and IsValid(LocalPlayer()) then
        playing = CreateSound(LocalPlayer(), SOUNDS[name].path)
        playing:PlayEx(SOUNDS[name].volume, 100)
        loops[name] = playing
    elseif not on and playing then
        playing:FadeOut(1.5)
        loops[name] = nil
    end
end

local function underSky(pos)
    return util.TraceLine({ start = pos, endpos = pos + Vector(0, 0, 8000), mask = MASK_SOLID_BRUSHONLY }).HitSky
end

local function flake(part)
    part:SetDieTime(0)
end

local function drop(kind, eye)
    local pos = eye + Vector(math.Rand(-650, 650), math.Rand(-650, 650), math.Rand(120, 380))
    if not underSky(pos) then return end           -- none indoors, under bridges or underground
    if kind == "rain" then
        local p = emitter:Add("particle/water/waterdrop_001a", pos)
        if not p then return end
        p:SetVelocity(Vector(40, 0, -900))
        p:SetDieTime(0.9)
        p:SetStartAlpha(150)
        p:SetEndAlpha(150)
        p:SetStartSize(1)
        p:SetEndSize(1)
        p:SetStartLength(22)
        p:SetEndLength(22)
        p:SetColor(190, 200, 215)
        p:SetCollide(true)
        p:SetCollideCallback(flake)
    else
        local p = emitter:Add("particle/snow", pos)
        if not p then return end
        p:SetVelocity(Vector(math.Rand(-30, 30), math.Rand(-30, 30), math.Rand(-95, -55)))
        p:SetDieTime(7)
        p:SetStartAlpha(230)
        p:SetEndAlpha(230)
        local size = math.Rand(1.2, 2.6)
        p:SetStartSize(size)
        p:SetEndSize(size)
        p:SetColor(245, 248, 255)
        p:SetCollide(true)
    end
end

hook.Add("Think", "TBMG_Weather", function()
    local rain, snow = GetGlobalBool("tbmg_rain"), GetGlobalBool("tbmg_snow")
    local now = CurTime()
    if now >= nextSky then
        nextSky = now + 0.5
        open = underSky(EyePos())
    end
    sound("rain", rain and open)
    sound("chaos", GetGlobalBool("tbmg_chaos"))

    if not (rain or snow) then
        if emitter then emitter:Finish() emitter = nil end
        return
    end
    if now < nextDrop then return end
    nextDrop = now + 0.03
    local eye = EyePos()
    emitter = emitter or ParticleEmitter(eye)
    if not emitter then return end
    emitter:SetPos(eye)
    if rain then for _ = 1, 18 do drop("rain", eye) end end
    if snow then for _ = 1, 8 do drop("snow", eye) end end
end)

-- the air itself changes
local function weatherFog()
    if GetGlobalBool("tbmg_chaos") then return Color(150, 62, 40), 600, 9000, 0.75 end
    if GetGlobalBool("tbmg_snow") then return Color(205, 210, 218), 300, 7000, 0.7 end
    if GetGlobalBool("tbmg_rain") then return Color(96, 104, 116), 500, 9000, 0.65 end
end

local function setFog(scale)
    local colour, near, far, most = weatherFog()
    if not colour then return end
    render.FogMode(MATERIAL_FOG_LINEAR)
    render.FogStart(near * scale)
    render.FogEnd(far * scale)
    render.FogMaxDensity(most)
    render.FogColor(colour.r, colour.g, colour.b)
    return true
end

hook.Add("SetupWorldFog", "TBMG_Weather", function() return setFog(1) end)
hook.Add("SetupSkyboxFog", "TBMG_Weather", function(scale) return setFog(scale) end)
