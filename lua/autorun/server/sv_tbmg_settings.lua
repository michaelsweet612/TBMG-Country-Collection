--[[===========================================================================
    TBMG Settings Persistence & Server-Owner-Only Access Control
    ---------------------------------------------------------------------------
    Saves every setting chosen by the server owner in Hold-C -> "TBMG Settings"
    to `garrysmod/data/tbmg_country_settings.json` and restores it automatically
    whenever the map restarts or the owner leaves and rejoins!

    ONLY the server owner (Singleplayer / Listen Server Host / SuperAdmin)
    can modify TBMG Settings or execute owner panel actions.
===========================================================================--]]

if not SERVER then return end

util.AddNetworkString("TBMG_OwnerSetConVar")

local SETTINGS_FILE = "tbmg_country_settings.json"
local IsLoadingSettings = false

local function SaveAllSettings()
    if IsLoadingSettings then return end
    if not istable(TBMG_SAVED_CONVARS) then return end

    local snapshot = { _version = 2 }
    for cvarName, allowed in pairs(TBMG_SAVED_CONVARS) do
        if allowed then
            local cv = GetConVar(cvarName)
            if cv then
                snapshot[cvarName] = cv:GetString()
            end
        end
    end

    file.Write(SETTINGS_FILE, util.TableToJSON(snapshot, true))
end

local function ScheduleSaveSettings()
    if IsLoadingSettings then return end
    timer.Create("TBMG_DebouncedSettingsSave", 0.25, 1, SaveAllSettings)
end

local function LoadSavedSettings()
    if not file.Exists(SETTINGS_FILE, "DATA") then return end
    local raw = file.Read(SETTINGS_FILE, "DATA")
    if not raw or raw == "" then return end

    local parsed = util.JSONToTable(raw)
    if not istable(parsed) then return end

    -- One-time upgrade from v1 default pocket limit ($50,000) to the new $999,999 default!
    local needsResave = false
    if (tonumber(parsed._version) or 1) < 2 then
        if tostring(parsed.tbmg_max_pocket_cash) == "50000" then
            parsed.tbmg_max_pocket_cash = "999999"
        end
        needsResave = true
    end

    IsLoadingSettings = true
    for cvarName, val in pairs(parsed) do
        if TBMG_SAVED_CONVARS and TBMG_SAVED_CONVARS[cvarName] and GetConVar(cvarName) then
            RunConsoleCommand(cvarName, tostring(val))
        end
    end
    timer.Simple(0.35, function()
        IsLoadingSettings = false
        if needsResave then SaveAllSettings() end
    end)
end

-- Load saved owner settings as soon as all autorun ConVars have registered!
timer.Simple(0.2, LoadSavedSettings)
hook.Add("InitPostEntity", "TBMG_LoadSavedSettings", function()
    timer.Simple(0.25, LoadSavedSettings)
end)

-- Auto-save whenever any TBMG Settings ConVar changes!
timer.Simple(0.5, function()
    if not istable(TBMG_SAVED_CONVARS) then return end
    for cvarName, allowed in pairs(TBMG_SAVED_CONVARS) do
        if allowed then
            cvars.AddChangeCallback(cvarName, function()
                ScheduleSaveSettings()
            end, "TBMG_AutoSave_" .. cvarName)
        end
    end
end)

-- Sync server-owner status cleanly to clients (IsListenServerHost is server-only!)
local function SyncOwnerFlag(ply)
    if not IsValid(ply) then return end
    local isOwner = TBMG_IsServerOwner and TBMG_IsServerOwner(ply) or false
    ply:SetNWBool("TBMG_IsServerOwner", isOwner)
end

hook.Add("PlayerInitialSpawn", "TBMG_SyncServerOwnerFlag", function(ply)
    SyncOwnerFlag(ply)
    timer.Simple(1.0, function() SyncOwnerFlag(ply) end)
    timer.Simple(3.0, function() SyncOwnerFlag(ply) end)
end)

-- Strictly server-owner-only ConVar setter from the TBMG Settings UI!
net.Receive("TBMG_OwnerSetConVar", function(_, ply)
    if not (TBMG_IsServerOwner and TBMG_IsServerOwner(ply)) then return end
    local cvarName = net.ReadString()
    local valStr   = net.ReadString()
    if not cvarName or not (TBMG_SAVED_CONVARS and TBMG_SAVED_CONVARS[cvarName]) then return end
    if not GetConVar(cvarName) then return end

    -- Keep value string clean & bounded
    valStr = string.sub(tostring(valStr or ""), 1, 32)
    RunConsoleCommand(cvarName, valStr)
    ScheduleSaveSettings()
end)
