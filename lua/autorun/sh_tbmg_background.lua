--[[===========================================================================
    Background systems: everything this mod does by itself, with nothing of
    yours spawned (ambient traffic, random wanted people, emergency dispatch,
    road crews, the bitcoin market...). Each has a switch in Hold-C -> TBMG
    Settings -> "Background systems", saved with the other settings. Most are on
    to begin with; ambient traffic, parked car suspension, police radio chatter
    and the black figure director start off.
===========================================================================--]]

if SERVER then AddCSLuaFile() end

TBMG_BG = TBMG_BG or {}
local B = TBMG_BG

--- { key, label, what it is, starts on? }; the console variable is tbmg_bg_<key>
B.List = {
    { "traffic",        "Ambient traffic",                       "Cars that fill the roads by themselves (also see tbmg_traffic_mode).", false },
    { "parked",         "Parked car suspension",                 "Keeps parked cars sitting on springs; one check per car, every tick.", false },
    { "wanted",         "Random wanted people",                  "Wanted suspects turning up on their own." },
    { "police_chatter", "Police radio chatter and body reports", "Ambient radio calls, and officers scanning for bodies.", false },
    { "emergency",      "Ambulance, fire and coroner dispatch",  "Emergency services answering things on their own." },
    { "figures",        "Black figure and task director",        "The figure's director and the task poll.", false },
    { "dot",            "Road crews (DOT)",                      "DOT trucks being sent out to jobs, and workers looking for work." },
    { "cleanup",        "Cleanup crews",                         "Crews sent to clear wrecks and bodies." },
    { "detective",      "Detective jobs",                        "Detectives working cases." },
    { "market",         "Bitcoin market",                        "The coin price moving every few seconds." },
    { "vehicle_damage", "Vehicle damage checks",                 "Smoking, fires and wear on every car." },
    { "civ_assist",     "Civilians helping police",              "Civilians reacting to and helping with arrests." },
    { "open_carry",     "Open carry walking about",              "Armed civilians strutting about." },
    { "gear",           "Officer gear visuals",                  "Vests, holsters, slung rifles and riot shields on officers (client drawing)." },
}

B.CV = B.CV or {}
TBMG_SAVED_CONVARS = TBMG_SAVED_CONVARS or {}
for _, item in ipairs(B.List) do
    local name = "tbmg_bg_" .. item[1]
    B.CV[item[1]] = GetConVar(name) or CreateConVar(name, item[4] == false and "0" or "1", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), item[2])
    TBMG_SAVED_CONVARS[name] = true
end

--- is this background system on? (anything unknown counts as on)
function B.On(key)
    local cv = B.CV[key]
    return cv == nil or cv:GetBool()
end

if SERVER then
    local function SetAll(ply, on)
        if IsValid(ply) and not (TBMG_IsServerOwner and TBMG_IsServerOwner(ply)) then return end
        for _, item in ipairs(B.List) do RunConsoleCommand("tbmg_bg_" .. item[1], on and "1" or "0") end
        local who = IsValid(ply) and ply or nil
        local text = "[TBMG] All background systems are " .. (on and "ON" or "OFF") .. "."
        if who then who:ChatPrint(text) else print(text) end
    end
    concommand.Add("tbmg_background_off", function(ply) SetAll(ply, false) end)
    concommand.Add("tbmg_background_on", function(ply) SetAll(ply, true) end)
end
