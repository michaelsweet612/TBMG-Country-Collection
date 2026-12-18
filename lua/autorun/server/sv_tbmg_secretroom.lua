--[[===========================================================================
    The hidden orange room under TbMg City.

    Nobody can walk there: you have to fly down through the ground. Inside are five
    switches, all off until somebody finds them:

      traffic  cars fill the roads by themselves
      snow     it snows
      rain     it rains
      chaos    the city comes apart: monsters, fires, blasts, suspects and a gunship
      night    turns the day into night (cl_tbmg_daynight.lua paints it)

    The room itself is built by tools/map/secret.py.
===========================================================================--]]

if not SERVER then return end

TBMG_SECRET = TBMG_SECRET or {}
local S = TBMG_SECRET

local NAMES = { "traffic", "snow", "rain", "chaos", "night" }
local MAX_CHAOS = 14            -- the most monsters and burning things at once, so it stays playable

S.On = S.On or {}
local made = {}                 -- everything chaos has spawned, so that switching off takes it away

local function ourMap() return string.StartWith(game.GetMap(), "tbmg_main_city") end

local function lamps(name)
    for _, e in ipairs(ents.FindByName("tbmg_lamp_" .. name .. "_green")) do e:Fire(S.On[name] and "Enable" or "Disable") end
    for _, e in ipairs(ents.FindByName("tbmg_lamp_" .. name .. "_red")) do e:Fire(S.On[name] and "Disable" or "Enable") end
end

-- ============================================================================
-- CHAOS
-- ============================================================================

local function alive()
    for i = #made, 1, -1 do
        if not IsValid(made[i]) then table.remove(made, i) end
    end
    return #made
end

--- an open spot of ground under the sky, somewhere around a player
local function spotNear(ply, nearest, furthest)
    for _ = 1, 24 do
        local a, r = math.Rand(0, math.pi * 2), math.Rand(nearest, furthest)
        local above = Vector(ply:GetPos().x + math.cos(a) * r, ply:GetPos().y + math.sin(a) * r, 1700)
        local tr = util.TraceLine({ start = above, endpos = above - Vector(0, 0, 2100), mask = MASK_SOLID })
        if tr.Hit and tr.HitWorld and not tr.StartSolid and tr.HitNormal.z > 0.9 and tr.HitPos.z < 40 and tr.HitPos.z > -360
            and util.IsInWorld(tr.HitPos + Vector(0, 0, 40)) then
            return tr.HitPos
        end
    end
end

local function keep(ent, seconds)
    made[#made + 1] = ent
    ent:CallOnRemove("TBMG_Chaos", function() end)
    if seconds then SafeRemoveEntityDelayed(ent, seconds) end
    return ent
end

local function spawn(class, pos, seconds)
    local ent = ents.Create(class)
    if not IsValid(ent) then return end
    ent:SetPos(pos)
    ent:SetAngles(Angle(0, math.random(0, 359), 0))
    ent:SetKeyValue("spawnflags", "512")          -- bodies fade away
    ent:Spawn()
    ent:Activate()
    return keep(ent, seconds)
end

local function blast(pos)
    local data = EffectData()
    data:SetOrigin(pos + Vector(0, 0, 30))
    util.Effect("Explosion", data, true, true)
    util.ScreenShake(pos, 7, 40, 1.4, 2200)
end

local EVENTS = {
    function(pos)                                             -- a pack of the dead
        local kind = table.Random({ "npc_zombie", "npc_zombie", "npc_fastzombie" })
        for i = 1, 3 do spawn(kind, pos + Vector(i * 50 - 100, 0, 10), 90) end
    end,
    function(pos)                                             -- it is raining headcrabs
        for i = 1, 4 do spawn("npc_headcrab", pos + Vector(math.random(-120, 120), math.random(-120, 120), 420 + i * 40), 60) end
    end,
    function(pos)                                             -- manhacks
        for i = 1, 3 do spawn("npc_manhack", pos + Vector(i * 40, 0, 120), 60) end
    end,
    function(pos) blast(pos) end,
    function(pos)                                             -- something catches fire
        blast(pos)
        local crate = ents.Create("prop_physics")
        if not IsValid(crate) then return end
        crate:SetModel("models/props_junk/wood_crate002a.mdl")
        crate:SetPos(pos + Vector(0, 0, 30))
        crate:Spawn()
        crate:Ignite(30)
        keep(crate, 30)
    end,
    function()                                                -- somebody the police want
        if MCPD_POLICE and MCPD_POLICE.SpawnRandomWantedPerson then
            local suspect = MCPD_POLICE.SpawnRandomWantedPerson(nil)
            if IsValid(suspect) then keep(suspect, 120) end
        end
    end,
}

local function chaosTick()
    local players = player.GetAll()
    if #players == 0 or (TBMG_IsAIDisabled and TBMG_IsAIDisabled()) then return end
    local ply = players[math.random(#players)]
    local pos = spotNear(ply, 500, 1600)
    if not pos then return end
    if alive() >= MAX_CHAOS then blast(pos) return end
    EVENTS[math.random(#EVENTS)](pos)
    if not IsValid(S.Gunship) and math.random() < 0.12 then
        S.Gunship = spawn("npc_combinegunship", Vector(ply:GetPos().x, ply:GetPos().y, 1800), 75)
    end
end

local function stopChaos()
    timer.Remove("TBMG_Chaos")
    for _, e in ipairs(made) do
        if IsValid(e) then e:Remove() end
    end
    made = {}
end

-- ============================================================================
-- THE SWITCHES
-- ============================================================================

local APPLY = {
    traffic = function(on)
        RunConsoleCommand("tbmg_bg_traffic", on and "1" or "0")
        RunConsoleCommand("tbmg_traffic_mode", on and "both" or "off")
        if not on and TBMG_TRAFFIC and TBMG_TRAFFIC.ClearAllTraffic then TBMG_TRAFFIC.ClearAllTraffic() end
    end,
    snow = function(on) SetGlobalBool("tbmg_snow", on) end,
    rain = function(on) SetGlobalBool("tbmg_rain", on) end,
    night = function(on) SetGlobalBool("tbmg_night", on) end,
    chaos = function(on)
        SetGlobalBool("tbmg_chaos", on)
        stopChaos()
        if on then timer.Create("TBMG_Chaos", 3.5, 0, chaosTick) end
    end,
}

function S.Set(name, on)
    if not APPLY[name] then return end
    S.On[name] = on and true or false
    APPLY[name](S.On[name])
    lamps(name)
end

--- everything off: how the map always starts
function S.Reset()
    if not ourMap() then return end
    for _, name in ipairs(NAMES) do S.Set(name, false) end
end

hook.Add("InitPostEntity", "TBMG_SecretRoom", function() timer.Simple(1, S.Reset) end)
hook.Add("PostCleanupMap", "TBMG_SecretRoom", function() timer.Simple(0.5, S.Reset) end)

hook.Add("PlayerUse", "TBMG_SecretRoom", function(ply, ent)
    local name = string.match(ent:GetName() or "", "^tbmg_sw_(%a+)$")
    if not name or not ourMap() then return end
    if (ent.TBMG_NextUse or 0) > CurTime() then
        ent.TBMG_NextUse = CurTime() + 0.3          -- holding E flips it once
        return false
    end
    ent.TBMG_NextUse = CurTime() + 0.6
    if TBMG_IsServerOwner and not TBMG_IsServerOwner(ply) then
        ply:ChatPrint("Only the server owner can use these switches.")
        return false
    end
    S.Set(name, not S.On[name])
    ent:EmitSound(S.On[name] and "buttons/button17.wav" or "buttons/button10.wav", 75)
    ply:ChatPrint(string.upper(name) .. (S.On[name] and ": ON" or ": OFF"))
    return false
end)
