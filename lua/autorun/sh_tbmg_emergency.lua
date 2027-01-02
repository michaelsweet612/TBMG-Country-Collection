--[[===========================================================================
    TBMG Emergency Services (EMS Paramedics, Ambulance, Firefighters, Fire Truck)
    ---------------------------------------------------------------------------
    Shared ConVars & Spawnmenu Registration under:
      Q -> NPCs -> TbMg's Country Collection -> 4C. Emergency Services (EMS & Fire)
===========================================================================--]]

if SERVER then AddCSLuaFile() end

TBMG_EMERGENCY = TBMG_EMERGENCY or {}

CreateConVar("tbmg_ems_enabled",           "1",    bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Enable Witness -> MCPD -> EMS Ambulance body dispatch & movable dead NPC ragdolls (1 = on [default], 0 = off).")
CreateConVar("tbmg_ems_revive_chance",     "0.18", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Chance (0.0-1.0, default 0.18 = 18%) that EMS Paramedics successfully revive a dead body.", 0, 1)
CreateConVar("tbmg_coroner_enabled",       "1",    bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Auto-dispatch The Coroner MCPD Van when EMS cannot save a casualty (1 = on [default], 0 = off).")
CreateConVar("tbmg_coroner_max_vans",      "2",    bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Maximum active auto-dispatched MCPD Coroner Vans (0-6, default 2).", 0, 6)
CreateConVar("tbmg_fire_dispatch_enabled", "1",    bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Auto-dispatch Fire Trucks & Firefighters to extinguish active fires (1 = on [default], 0 = off).")
CreateConVar("tbmg_ems_max_ambulances",    "2",    bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Maximum active auto-dispatched EMS Ambulances (0-6, default 2).", 0, 6)
CreateConVar("tbmg_fire_max_trucks",       "2",    bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Maximum active auto-dispatched Fire Trucks (0-6, default 2).", 0, 6)
CreateConVar("tbmg_ems_keep_ragdoll_time", "120",  bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Seconds to keep dead humanoid ragdolls before auto-cleanup (20-300, default 120).", 20, 300)

local MEDIC_MODELS = {
    "models/humans/group03m/male_01.mdl",
    "models/humans/group03m/male_02.mdl",
    "models/humans/group03m/male_04.mdl",
    "models/humans/group03m/male_06.mdl",
    "models/humans/group03m/male_07.mdl",
    "models/humans/group03m/male_09.mdl",
    "models/humans/group03m/female_01.mdl",
    "models/humans/group03m/female_03.mdl",
    "models/humans/group03m/female_06.mdl",
}

local FIREFIGHTER_MODELS = {
    "models/humans/group03/male_02.mdl",
    "models/humans/group03/male_04.mdl",
    "models/humans/group03/male_06.mdl",
    "models/humans/group03/male_08.mdl",
    "models/humans/group03/male_09.mdl",
    "models/humans/group03/female_02.mdl",
    "models/humans/group03/female_04.mdl",
}

TBMG_EMERGENCY.MedicModels       = MEDIC_MODELS
TBMG_EMERGENCY.FirefighterModels = FIREFIGHTER_MODELS

--- Turnout coat, trousers, boots and gloves: our painted version of the rebels' clothing
--- (materials/models/tbmg/people, made by tools/people/turnout.py).
function TBMG_EMERGENCY.DressFirefighter(ent)
    local sex = string.find(string.lower(ent:GetModel() or ""), "female", 1, true) and "female" or "male"
    for i, mat in ipairs(ent:GetMaterials()) do
        if string.find(string.lower(mat), "citizen_sheet", 1, true) then
            ent:SetSubMaterial(i - 1, "models/tbmg/people/turnout_" .. sex)
        end
    end
end

if SERVER then
    -- a fallen firefighter keeps the gear on
    hook.Add("CreateEntityRagdoll", "TBMG_FirefighterRagdoll", function(owner, rag)
        if IsValid(owner) and IsValid(rag) and owner.IsFirefighter then TBMG_EMERGENCY.DressFirefighter(rag) end
    end)
end

local EMERGENCY_NPCS = {
    {
        key         = "tbmg_ems_paramedic",
        name        = "EMS Paramedic",
        typeId      = "ems_paramedic",
        models      = MEDIC_MODELS,
        health      = 120,
        citizentype = "3",
        icon        = "entities/tbmg_ems_paramedic.png",
    },
    {
        key         = "tbmg_ems_ambulance",
        name        = "EMS Ambulance",
        typeId      = "ems_ambulance",
        models      = MEDIC_MODELS,
        health      = 420,
        citizentype = "3",
        icon        = "entities/tbmg_ems_ambulance.png",
    },
    {
        key         = "tbmg_firefighter",
        name        = "Firefighter",
        typeId      = "firefighter",
        models      = FIREFIGHTER_MODELS,
        health      = 150,
        citizentype = "3",
        icon        = "entities/tbmg_firefighter.png",
    },
    {
        key         = "tbmg_fire_truck",
        name        = "Fire Truck",
        typeId      = "fire_truck",
        models      = FIREFIGHTER_MODELS,
        health      = 650,
        citizentype = "3",
        icon        = "entities/tbmg_fire_truck.png",
    },
    {
        key         = "tbmg_coroner_van",
        name        = "The Coroner (MCPD Van)",
        typeId      = "coroner_van",
        class       = "npc_metropolice",
        models      = "models/police.mdl",
        health      = 440,
        citizentype = nil,
        icon        = "entities/tbmg_coroner_van.png",
    },
    {
        key         = "tbmg_coroner_officer",
        name        = "MCPD Coroner Officer",
        typeId      = "coroner_officer",
        class       = "npc_metropolice",
        models      = "models/police.mdl",
        health      = 120,
        citizentype = nil,
        icon        = "entities/tbmg_coroner_officer.png",
    },
    {
        key         = "tbmg_detective",
        name        = "Detective",
        typeId      = "detective",
        models      = "models/humans/group01/male_07.mdl",
        health      = 130,
        citizentype = "4",
        icon        = "entities/tbmg_detective.png",
    },
    {
        key         = "tbmg_detective_car",
        name        = "Detective Car (Unmarked)",
        typeId      = "detective_car",
        models      = "models/humans/group01/male_07.mdl",
        health      = 440,
        citizentype = "4",
        icon        = "entities/tbmg_detective_car.png",
    },
}

for _, info in ipairs(EMERGENCY_NPCS) do
    local kv = { tbmg_emerg_type = info.typeId }
    if info.citizentype then
        kv.citizentype = info.citizentype
    end
    list.Set("NPC", info.key, {
        Name         = info.name,
        Class        = info.class or "npc_citizen",
        Model        = info.models,
        Category     = "TbMg's Country Collection",
        SubCategory  = "4C. Emergency Services (EMS & Fire)",
        Health       = info.health,
        IconOverride = info.icon,
        KeyValues    = kv,
    })

    if CLIENT then
        language.Add(info.key, info.name)
    end
end

if CLIENT then
    language.Add("ent_tbmg_ambulance",   "EMS Ambulance")
    language.Add("ent_tbmg_firetruck",   "Fire Truck")
    language.Add("ent_tbmg_coroner_van", "The Coroner")
end
