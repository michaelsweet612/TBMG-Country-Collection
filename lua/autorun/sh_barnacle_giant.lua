--[[===========================================================================
    Plant Barnacle — Shared Config, ConVars, Collision Isolation, & Hold-C Menu
    ---------------------------------------------------------------------------
    Part of "TbMg's Country Collection" (bundled inside npc_grigori_brother).
    Leaves stock HL2 ceiling npc_barnacle 100% untouched!

    Features:
      - Custom floor-mounted Long-Neck Plant Barnacle (`ent_barnacle_plant`)
      - Eats up to 2 large prey (Players / NPCs) OR 15 Headcrabs at once
      - 30% eat chance on Players, 50% eat chance on NPCs (missed lunges retract!)
      - Reuses native HL2 Antlion Worker acid spit (`grenade_spit`) at range
      - Teleports eaten players into a skybox-safe 3D RED fleshy bumpy stomach
        filled with dark bubbling stomach acid (isolated via ShouldCollide!)
      - Hold 'C' right-click "Barnacle Options" + Context Menu settings icon
===========================================================================--]]

if SERVER then AddCSLuaFile() end

BARNACLE_GIANT = BARNACLE_GIANT or {}

-- ============================================================================
-- REPLICATED SETTINGS CONVARS (Editable via Hold-C Context Menu & Q Utilities)
-- ============================================================================

CreateConVar("tbmg_global_eating",      "0",  bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "This turns off the ability for all entities to eat the player. (0 = off [default], 1 = on)", 0, 1)
CreateConVar("tbmg_captions_dialogue",  "1",  bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Show Closed Captions for spoken NPC audio/voice lines only — never chat (1 = on [default], 0 = off).", 0, 1)
CreateConVar("tbmg_captions_creatures", "1",  bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Show Closed Captions for creature & vehicle sound effects only — never chat (1 = on [default], 0 = off).", 0, 1)
CreateConVar("tbmg_chat_money",         "1",  bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Show money gains, purchases, fines, and rewards in Chat (1 = on [default], 0 = off).", 0, 1)
CreateConVar("tbmg_chat_guides",        "0",  bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Show gameplay guides, controls, and escape tips in Chat (0 = off [default], 1 = on).", 0, 1)
CreateConVar("tbmg_chat_events",        "0",  bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Show gameplay event & police status messages in Chat (0 = off [default], 1 = on).", 0, 1)
CreateConVar("tbmg_chat_admin",         "1",  bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Show settings/cleanup confirmation messages in Chat (1 = on [default], 0 = off).", 0, 1)
CreateConVar("tbmg_all_notifications",     "1",  bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Master switch for ALL TBMG chat & alert notifications (1 = on [default], 0 = off).", 0, 1)
CreateConVar("tbmg_bitcoin_notifications", "1",  bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Show Bitcoin (TBMG Coin) civilian whale buy/sell notifications (1 = on [default], 0 = off).", 0, 1)
CreateConVar("tbmg_bitcoin_uncapped",      "1",  bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Allow uncapped Bitcoin (TBMG Coin) price growth from whale deposits (1 = uncapped [default], 0 = $1M cap).", 0, 1)
CreateConVar("mcpd_allow_manhacks",        "1",  bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Allow MCPD officers to deploy manhacks during normal policing (Civil War NEVER spawns manhacks; 1 = on [default], 0 = off).", 0, 1)
CreateConVar("mcpd_police_stop_criminals", "1",  bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Police immediately open fire on Criminals caught stealing from players (1 = on [default], 0 = off).", 0, 1)
CreateConVar("mcpd_officer_payoff_enabled","1",  bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Allow pressing [E] on living MCPD officers to pay off your wanted level while wanted (1 = on [default], 0 = off).", 0, 1)
CreateConVar("mcpd_track_crime_charges",   "1",  bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Track detailed crime charges for the Prison Guard 'What was my crimes?' rap sheet (1 = on [default], 0 = off).", 0, 1)
CreateConVar("tbmg_show_escape_hints",  "1",  bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Show orange/red HUD escape & weak-point prompts (Venus Flytrap, Barnacles, Hostile Furry, Ceiling Like Like). (1 = on, 0 = off)", 0, 1)
CreateConVar("tbmg_show_guides",        "0",  bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Alias for gameplay guides in Chat (0 = off [default], 1 = on).", 0, 1)
CreateConVar("mcpd_stop_bail_seconds",  "50", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Seconds a wanted player must stay stopped before police bail out to shoot (default 50).", 5, 120)
CreateConVar("tbmg_traffic_trucks",     "1",  bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Allow TBMG Truck Driver semis (with killable drivers) in Global Traffic (1 = on, 0 = off).", 0, 1)
CreateConVar("tbmg_traffic_vans",       "1",  bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Allow Civilian Vans in Global Traffic (1 = on, 0 = off).", 0, 1)
CreateConVar("tbmg_signals",            "1",  bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "TBMG traffic lights (0 = off, 1 = on TbMg maps, 2 = on every map with roads).", 0, 2)
CreateConVar("tbmg_roads_auto",         "1",  bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "TBMG cars find the map's roads by themselves (1 = on, 0 = off).", 0, 1)
CreateConVar("tbmg_autopilot_traffic_lights", "1", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Enable AI vehicles stopping at detected red traffic lights and auto-learning fake static lights (1 = on [default], 0 = off).", 0, 1)
CreateConVar("tbmg_pocket_cash_limit_enabled", "1",      bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Enable physical pocket cash limit (1 = ON [default, capped by tbmg_max_pocket_cash], 0 = OFF [unlimited cash in physical pockets]).", 0, 1)
CreateConVar("tbmg_max_pocket_cash",           "999999", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Maximum cash a player can hold in their physical pocket when pocket limit is ON (default $999,999; deposit extra via TBMG-Transfers at a Bank ATM!).", 1000, 999999999)
CreateConVar("tbmg_npc_cash_drops",            "1",      bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Killed NPCs have a GTA-style random chance to drop floating spinning green cash bricks (1 = ON [default], 0 = OFF).", 0, 1)
CreateConVar("tbmg_npc_ammo_drops",            "1",      bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Killed NPCs drop weapons and ammunition pickups on death (1 = ON [default], 0 = OFF).", 0, 1)
CreateConVar("tbmg_black_figure_autospawn",   "1",  bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Automatically spawn The Black Figure to stalk you from a distance (1 = on [default], 0 = off).", 0, 1)
CreateConVar("tbmg_black_figure_glitch_chat", "0",  bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Allow creepy glitchy red error messages (e.g. ERROR 7) in chat (0 = off [default], 1 = on).", 0, 1)
CreateConVar("tbmg_missing_figure_autospawn", "0",  bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Automatically spawn The Missing Figure (0 = off [default], 1 = on).", 0, 1)
CreateConVar("tbmg_the_g_autospawn",          "0",  bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Automatically spawn The G-Man (0 = off [default — manual spawn only], 1 = on).", 0, 1)
CreateConVar("barnacle_eat_npcs",       "1",  bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Allow Plant Barnacle to hunt & eat other NPCs/enemies (1 = on, 0 = off).")
CreateConVar("barnacle_acid_spit",      "1",  bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Allow Plant Barnacle to spit HL2 Antlion acid at distant targets (1 = on, 0 = off).")
CreateConVar("barnacle_can_miss",       "1",  bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Allow Plant Barnacle to miss lunges based on eat chances (1 = on, 0 = off).")
CreateConVar("barnacle_lock_weapons",   "1",  bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Confiscate weapons & lock weapon_fists while swallowed (1 = on, 0 = off).")
CreateConVar("barnacle_chew_damage",    "5",  bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Damage dealt to swallowed players per chew.", 1, 50)
CreateConVar("barnacle_punches_escape", "15", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Internal fists punches required to force a spit-out.", 3, 40)
CreateConVar("barnacle_npc_explore_stomach", "1", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Allow swallowed NPCs to walk around and explore inside the stomach (1 = on, 0 = off).")

-- Hydra Plant Barnacle Boss ConVars (All Editable Live in Hold-C -> TBMG Settings!)
CreateConVar("hydra_boss_health",         "10000", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Hydra Plant Barnacle boss max health (default 10000).", 500, 50000)
CreateConVar("hydra_enrage_enabled",      "1",     bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Enable Hydra Boss enraged phase (triple acid, no close eating, circular waves).", 0, 1)
CreateConVar("hydra_enrage_percent",      "50",    bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Hydra Boss health percentage that triggers Enraged phase (default 50%).", 10, 90)
CreateConVar("hydra_acid_waves",          "1",     bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Enable Hydra Boss expanding jump-over circular acid waves when enraged.", 0, 1)
CreateConVar("hydra_wave_interval",       "3.5",   bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Seconds between Hydra Boss circular acid shockwaves.", 1.0, 12.0)
CreateConVar("hydra_wave_damage",         "18",    bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Damage dealt by Hydra Boss circular acid waves if not jumped over.", 1, 100)
CreateConVar("hydra_grab_range",          "540",   bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Hydra Boss grab and lunge reach in units (default 540).", 180, 950)
CreateConVar("hydra_stomach_capacity",    "90",    bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Maximum victims Hydra Boss stomach can hold at once (default 90).", 2, 150)
CreateConVar("hydra_npc_digest_damage",   "10",    bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Rapid NPC digestion damage per tick inside Hydra Boss (players unaffected).", 1, 100)
CreateConVar("hydra_npc_digest_interval", "0.45",  bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Seconds between rapid NPC digestion ticks inside Hydra Boss.", 0.15, 5.0)
CreateConVar("hydra_auto_wanted",         "1",     bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Automatically mark Hydra Boss 2-Star Wanted and trigger Global Emergency Truce.", 0, 1)
CreateConVar("hydra_glowing_eyes",        "1",     bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Render glowing yellow eyes on all three Hydra Boss heads.", 0, 1)

-- ============================================================================
-- MASTER CONFIGURATION TABLE
-- ============================================================================

local CONFIG = {
    Category = "TbMg's Country Collection",

    -- Long-Neck Plant Barnacle Tuning
    PlantHealth          = 450,
    PlantHeadScale       = 1.85,
    PlantLungeRange      = 240,  -- Normal close ambush lunge range
    PlantAcidMinRange    = 255,  -- Spits native HL2 Antlion `grenade_spit` beyond lunge range!
    PlantAcidMaxRange    = 980,
    PlantAcidCooldownMin = 3.2,
    PlantAcidCooldownMax = 4.6,

    -- Exact Capture Chances & Capacity (70% grab / 30% miss on players; never whiffs point-blank!)
    PlayerEatChance      = 0.70, -- 70% grab chance (30% miss & retract)
    NPCEatChance         = 0.80, -- 80% grab chance on NPCs (20% miss)
    HeadcrabEatChance    = 0.90, -- 90% grab chance on Headcrabs
    PointBlankNoMissDist = 125,  -- Standing/crouching right next to it -> never whiffs!
    MaxLargeCapacity     = 2,    -- Max 2 Players / NPCs at once
    MaxHeadcrabCapacity  = 15,   -- Max 15 Headcrabs at once

    -- Procedural Neck Animation Timings
    PlantCoilDuration    = 0.35,
    PlantLungeDuration   = 0.28,
    PlantRetractDuration = 0.55,
    PlantSwallowDuration = 0.85,

    -- Shared Chew / Struggle Escape Tuning
    ChewDamage            = 5,    -- Exact 5 damage per chew (Plant Barnacle)
    SandPunchResetSeconds = 12.0, -- Sand Barnacle ONLY: 12s without top-zone punch resets punches to 0!
    NPCChewDamage         = 28,   -- NPC digestion chew damage
    ChewAnimDuration     = 1.4,  -- Active chewing animation duration
    ChewPauseSeconds     = 5.0,  -- Stops chewing for 5 seconds between chews
    PunchesToEscape      = 15,
    PunchCooldown        = 0.30,
    EscapeImmunityTime   = 3.8,

    -- Verified Built-In HL2 Sounds
    Sounds = {
        tongue_grab = {
            "npc/barnacle/barnacle_tongue_pull1.wav",
            "npc/barnacle/barnacle_tongue_pull2.wav",
            "npc/barnacle/barnacle_tongue_pull3.wav",
        },
        gulp = {
            "npc/barnacle/barnacle_gulp1.wav",
            "npc/barnacle/barnacle_gulp2.wav",
        },
        crunch = {
            "npc/barnacle/barnacle_crunch2.wav",
            "npc/barnacle/barnacle_crunch3.wav",
        },
        digest = {
            "npc/barnacle/barnacle_digesting1.wav",
            "npc/barnacle/barnacle_digesting2.wav",
        },
        bark = {
            "npc/barnacle/barnacle_bark1.wav",
            "npc/barnacle/barnacle_bark2.wav",
        },
        die = {
            "npc/barnacle/barnacle_die1.wav",
            "npc/barnacle/barnacle_die2.wav",
        },
        acid_spit = {
            "npc/antlion/attack_single1.wav",
            "npc/antlion/attack_single2.wav",
            "npc/antlion/attack_single3.wav",
        },
        punch_flesh = {
            "physics/flesh/flesh_squishy_impact_hard1.wav",
            "physics/flesh/flesh_squishy_impact_hard2.wav",
            "physics/flesh/flesh_squishy_impact_hard3.wav",
            "physics/flesh/flesh_squishy_impact_hard4.wav",
        },
        heartbeat   = "player/heartbeat1.wav",
        explode     = "ambient/explosions/explode_4.wav",
        acid_loop   = "ambient/levels/canals/toxic_slime_loop1.wav",
        acid_gurgle = {
            "ambient/levels/canals/toxic_slime_gurgle2.wav",
            "ambient/levels/canals/toxic_slime_gurgle3.wav",
            "ambient/levels/canals/toxic_slime_gurgle4.wav",
            "ambient/levels/canals/toxic_slime_gurgle5.wav",
            "ambient/levels/canals/toxic_slime_gurgle6.wav",
        },
        acid_sizzle = {
            "ambient/levels/canals/toxic_slime_sizzle1.wav",
            "ambient/levels/canals/toxic_slime_sizzle2.wav",
            "ambient/levels/canals/toxic_slime_sizzle3.wav",
            "ambient/levels/canals/toxic_slime_sizzle4.wav",
        },
        water_splash = {
            "ambient/water/water_splash1.wav",
            "ambient/water/water_splash2.wav",
            "ambient/water/water_splash3.wav",
        },
    },

    BoneGibModels = {
        "models/gibs/hgibs.mdl",
        "models/gibs/hgibs_rib.mdl",
        "models/gibs/hgibs_scapula.mdl",
        "models/gibs/hgibs_spine.mdl",
    },
}

BARNACLE_GIANT.Config = CONFIG

function BARNACLE_GIANT.IsPlayerEatingEnabled()
    local cv = GetConVar("tbmg_global_eating")
    return cv and cv:GetBool() or false
end

function BARNACLE_GIANT.ShowDialogueCaptions()
    local cv = GetConVar("tbmg_captions_dialogue")
    return (not cv) or cv:GetBool()
end

function BARNACLE_GIANT.ShowCreatureCaptions()
    local cv = GetConVar("tbmg_captions_creatures")
    return (not cv) or cv:GetBool()
end

function BARNACLE_GIANT.ShowEscapeHints()
    local cv = GetConVar("tbmg_show_escape_hints")
    return (not cv) or cv:GetBool()
end

function BARNACLE_GIANT.ShowGuides()
    local cv1 = GetConVar("tbmg_chat_guides")
    local cv2 = GetConVar("tbmg_show_guides")
    return (cv1 and cv1:GetBool()) or (cv2 and cv2:GetBool()) or false
end

--- Global Source Engine AI ConVar checks respected by ALL custom TBMG NPCs, Creatures & AI Vehicles!
function TBMG_IsAIDisabled()
    local cv = GetConVar("ai_disabled")
    return cv and cv:GetBool() or false
end

function TBMG_IgnorePlayers()
    local cv = GetConVar("ai_ignoreplayers")
    return cv and cv:GetBool() or false
end

local TBMG_UNLIMITED_CASH_CAP = 1000000000000000 -- $1,000,000,000,000,000 (1 quadrillion exact IEEE-754 integer!)

function TBMG_IsPocketLimitEnabled()
    local cv = GetConVar("tbmg_pocket_cash_limit_enabled")
    if not cv then return true end
    return cv:GetBool()
end

function TBMG_GetConfiguredPocketLimit()
    local cv = GetConVar("tbmg_max_pocket_cash")
    return math.Clamp(cv and cv:GetInt() or 999999, 1000, 999999999)
end

function TBMG_GetMaxPocketCash()
    if not TBMG_IsPocketLimitEnabled() then
        return TBMG_UNLIMITED_CASH_CAP
    end
    return TBMG_GetConfiguredPocketLimit()
end

--- Safe large-number currency formatter (handles values up to $1 quadrillion cleanly without scientific notation!)
function TBMG_FormatMoney(val)
    local n = math.floor(tonumber(val) or 0)
    local neg = (n < 0)
    n = math.abs(n)
    local s = string.format("%.0f", n)
    local out = string.reverse(s):gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
    return (neg and "-$" or "$") .. out
end

function TBMG_GetPlayerPocketExact(ply)
    if not IsValid(ply) then return 0 end
    if SERVER and ply.MCPD_Cash ~= nil then return math.floor(ply.MCPD_Cash) end
    local exact = ply:GetNWString("MCPD_CashExact", "")
    if exact ~= "" then
        local num = tonumber(exact)
        if num then return math.floor(num) end
    end
    return ply:GetNWInt("MCPD_Cash", 25000)
end

function TBMG_GetPlayerBankExact(ply)
    if not IsValid(ply) then return 0 end
    if SERVER and TBMG_BANK and TBMG_BANK.GetBankBalance then
        return TBMG_BANK.GetBankBalance(ply)
    end
    local exact = ply:GetNWString("TBMG_BankExact", "")
    if exact ~= "" then
        local num = tonumber(exact)
        if num then return math.floor(num) end
    end
    return ply:GetNWInt("TBMG_BankBalance", 0)
end

function TBMG_GetPlayerPayWatchExact(ply)
    if not IsValid(ply) then return 0 end
    if SERVER and TBMG_BANK and TBMG_BANK.GetPayWatchBalance then
        return TBMG_BANK.GetPayWatchBalance(ply)
    end
    local exact = ply:GetNWString("TBMG_PayWatchExact", "")
    if exact ~= "" then
        local num = tonumber(exact)
        if num then return math.floor(num) end
    end
    return ply:GetNWInt("TBMG_PayWatchBalance", 0)
end

function TBMG_GetPlayerCoinExact(ply)
    if not IsValid(ply) then return 0 end
    if SERVER and TBMG_BANK and TBMG_BANK.GetCoinBalance then
        return TBMG_BANK.GetCoinBalance(ply)
    end
    local exact = ply:GetNWString("TBMG_CoinExact", "")
    if exact ~= "" then
        local num = tonumber(exact)
        if num then return math.Round(num, 4) end
    end
    return 0
end

--- Strict Server Owner check (Singleplayer, Listen Server Host, or SuperAdmin ONLY!)
function TBMG_IsServerOwner(ply)
    if game.SinglePlayer() then return true end
    if not IsValid(ply) or not ply:IsPlayer() then return false end
    if SERVER then
        if ply.IsListenServerHost and ply:IsListenServerHost() then return true end
        return ply:IsSuperAdmin()
    else
        if ply:GetNWBool("TBMG_IsServerOwner", false) then return true end
        return ply:IsSuperAdmin()
    end
end

--- Complete whitelist of all TBMG Settings ConVars persisted to `data/tbmg_country_settings.json`
TBMG_SAVED_CONVARS = {
    ai_disabled                   = true,
    ai_ignoreplayers              = true,
    tbmg_global_truce_feature     = true,
    mcpd_reinforcements           = true,
    mcpd_speeding_pullovers       = true,
    mcpd_stop_bail_seconds        = true,
    mcpd_max_wanted_stars         = true,
    mcpd_after_searches           = true,
    mcpd_after_search_duration    = true,
    mcpd_escape_time_low          = true,
    mcpd_escape_time_high         = true,
    mcpd_escape_time_military     = true,
    mcpd_max_reinforcements       = true,
    mcpd_wanted_spawn_cars        = true,
    tbmg_minigun_player_damage    = true,
    tbmg_minigun_npc_damage       = true,
    tbmg_lockpick_minigame        = true,
    mcpd_max_cop_cars             = true,
    mcpd_max_swat_vans            = true,
    mcpd_max_police_vans          = true,
    mcpd_max_police_semis         = true,
    mcpd_max_parking_cars         = true,
    mcpd_max_military_soldiers    = true,
    mcpd_max_military_choppers    = true,
    mcpd_max_military_apcs        = true,
    mcpd_ttt_difficulty           = true,
    mcpd_civil_war_auto           = true,
    mcpd_civil_war_police_cap     = true,
    mcpd_civil_war_cop_gear       = true,
    barnacle_acid_spit            = true,
    barnacle_can_miss             = true,
    hydra_boss_health             = true,
    hydra_enrage_enabled          = true,
    hydra_enrage_percent          = true,
    hydra_acid_waves              = true,
    hydra_wave_interval           = true,
    hydra_wave_damage             = true,
    hydra_grab_range              = true,
    hydra_auto_wanted             = true,
    hydra_glowing_eyes            = true,
    tbmg_civ_random_call_cops     = true,
    tbmg_civ_witness_reports      = true,
    tbmg_civ_report_gunfire       = true,
    tbmg_civ_report_assault       = true,
    tbmg_civ_report_civ_murder    = true,
    tbmg_civ_report_cop_murder    = true,
    tbmg_crim_rob_players         = true,
    tbmg_crim_random_crimes       = true,
    tbmg_crim_steal_amount        = true,
    tbmg_civ_hotdog_errands       = true,
    tbmg_civ_bitcoin_trades       = true,
    tbmg_rich_civ_million_drop    = true,
    tbmg_civ_report_creatures     = true,
    tbmg_civ_construction_build   = true,
    tbmg_civ_friendly_greetings   = true,
    tbmg_civ_open_carry           = true,
    tbmg_gang_red_shootouts       = true,
    tbmg_mcpd_ballistic           = true,
    tbmg_sketchy_police_aggro     = true,
    tbmg_shops_free               = true,
    tbmg_c4_alerts_police         = true,
    tbmg_bitcoin_uncapped         = true,
    mcpd_allow_manhacks           = true,
    mcpd_police_stop_criminals    = true,
    mcpd_officer_payoff_enabled   = true,
    mcpd_track_crime_charges      = true,
    tbmg_traffic_mode             = true,
    tbmg_traffic_max              = true,
    tbmg_traffic_trucks           = true,
    tbmg_traffic_vans             = true,
    tbmg_roads_auto               = true,
    tbmg_signals                  = true,
    tbmg_autopilot_traffic_lights = true,
    mcpd_random_wanted_spawns     = true,
    mcpd_random_wanted_max        = true,
    tbmg_mcpd_roe_punishments     = true,
    tbmg_mcpd_backup_eta          = true,
    tbmg_mcpd_radio_codes         = true,
    tbmg_mcpd_auto_backup         = true,
    tbmg_mcpd_auto_report_bodies  = true,
    tbmg_mcpd_civ_ask_player      = true,
    tbmg_mcpd_civ_traps           = true,
    tbmg_auto_give_surrender      = true,
    tbmg_mcpd_suspect_surrender   = true,
    tbmg_mcpd_civ_side_criminals        = true,
    tbmg_mcpd_civ_help_cops             = true,
    tbmg_mcpd_nonlethal_arrest_players  = true,
    tbmg_swat_always_arrest             = true,
    tbmg_dot_cleanup                    = true,
    tbmg_dot_litter                     = true,
    tbmg_dot_litter_wait                = true,
    tbmg_dot_drag_big                   = true,
    tbmg_dot_drag_size                  = true,
    tbmg_dot_drag_wild                  = true,
    tbmg_mcpd_nonlethal_arrest_npcs     = true,
    tbmg_angel_follow             = true,
    tbmg_angel_teleport           = true,
    tbmg_angel_quadruped          = true,
    tbmg_angel_hunger             = true,
    tbmg_angel_can_eat_player     = true,
    tbmg_angel_eat_defaults_v2    = true,
    tbmg_angel_mcpd_mode          = true,
    tbmg_angel_play_catch         = true,
    tbmg_angel_headpat_cutscene   = true,
    tbmg_ems_enabled              = true,
    tbmg_ems_revive_chance        = true,
    tbmg_coroner_enabled          = true,
    tbmg_detective_enabled        = true,
    tbmg_coroner_max_vans         = true,
    tbmg_fire_dispatch_enabled    = true,
    tbmg_ems_max_ambulances       = true,
    tbmg_fire_max_trucks          = true,
    tbmg_ems_keep_ragdoll_time    = true,
    tbmg_pocket_cash_limit_enabled = true,
    tbmg_max_pocket_cash          = true,
    tbmg_npc_cash_drops           = true,
    tbmg_npc_ammo_drops           = true,
    tbmg_captions_dialogue        = true,
    tbmg_captions_creatures       = true,
    tbmg_captions_guns            = true,
    tbmg_chat_money               = true,
    tbmg_chat_guides              = true,
    tbmg_chat_events              = true,
    tbmg_chat_admin               = true,
    tbmg_all_notifications        = true,
    tbmg_bitcoin_notifications    = true,
    tbmg_show_escape_hints        = true,
    tbmg_black_figure_autospawn   = true,
    tbmg_black_figure_glitch_chat = true,
    tbmg_missing_figure_autospawn = true,
    tbmg_the_g_autospawn          = true,
    tbmg_global_eating            = true,
    barnacle_eat_npcs             = true,
    barnacle_lock_weapons         = true,
    barnacle_npc_explore_stomach  = true,
    barnacle_chew_damage          = true,
    barnacle_punches_escape       = true,
    hydra_stomach_capacity        = true,
    hydra_npc_digest_damage       = true,
    hydra_npc_digest_interval     = true,
}

--- Strictly Separated TBMG Chat Routers (Closed Captions are ONLY for real audio/SFX, NEVER tips or chat!)
if SERVER then
    local function AllNotifsEnabled()
        local cvAll = GetConVar("tbmg_all_notifications")
        return (not cvAll) or cvAll:GetBool()
    end

    -- Money gains, purchases, fines, rewards -> Chat ONLY (default ON, toggleable in Context Menu)
    function TBMG_NotifyMoney(ply, text)
        if not text or text == "" or not AllNotifsEnabled() then return end
        local cv = GetConVar("tbmg_chat_money")
        if cv and not cv:GetBool() then return end
        if IsValid(ply) and ply:IsPlayer() then
            ply:ChatPrint(text)
        end
    end

    -- Gameplay guides, vehicle controls, escape instructions -> Chat ONLY (default OFF, NEVER Closed Captions!)
    util.AddNetworkString("TBMG_Hint")
    function TBMG_SendGuide(ply, text)
        if not text or text == "" or not AllNotifsEnabled() then return end
        if not BARNACLE_GIANT.ShowGuides() then return end
        if IsValid(ply) and ply:IsPlayer() then
            -- shown as one of the game's own hints (the lightbulb in the corner), not in chat
            net.Start("TBMG_Hint")
            net.WriteString(text)
            net.Send(ply)
        end
    end

    -- Misc gameplay events/alerts (police status, traps, escapes) -> Chat ONLY when enabled (default OFF, NEVER Closed Captions!)
    function TBMG_NotifyEvent(ply, text)
        if not text or text == "" or not AllNotifsEnabled() then return end
        local cv = GetConVar("tbmg_chat_events")
        if not cv or not cv:GetBool() then return end
        if IsValid(ply) and ply:IsPlayer() then
            ply:ChatPrint(text)
        end
    end

    -- Menu/button/cleanup confirmations -> Chat ONLY (default ON, toggleable in Context Menu)
    function TBMG_NotifyAdmin(ply, text)
        if not text or text == "" or not AllNotifsEnabled() then return end
        local cv = GetConVar("tbmg_chat_admin")
        if cv and not cv:GetBool() then return end
        if IsValid(ply) and ply:IsPlayer() then
            ply:ChatPrint(text)
        end
    end

    -- Legacy alias -> routes safely to Events (never Closed Captions!)
    function TBMG_SendNotice(ply, text)
        TBMG_NotifyEvent(ply, text)
    end
end

function BARNACLE_GIANT.PickRandom(tbl)
    if not tbl or #tbl == 0 then return nil end
    return tbl[math.random(1, #tbl)]
end

function BARNACLE_GIANT.IsHeadcrabClass(cls)
    return cls == "npc_headcrab" or cls == "npc_headcrab_fast" or cls == "npc_headcrab_black" or cls == "npc_headcrab_poison"
end

-- ============================================================================
-- SHARED STOMACH WALL COLLISION ISOLATION (ZERO OUTSIDE INTERFERENCE!)
-- ONLY players/NPCs swallowed inside THAT specific stomach collide with its walls!
-- ============================================================================

hook.Add("ShouldCollide", "BarnacleGiant_StomachWallIsolation", function(ent1, ent2)
    if not IsValid(ent1) or not IsValid(ent2) then return end

    -- Prevent Angel & a swallowed player from EVER colliding or getting stuck inside each other inside a stomach!
    local c1, c2 = ent1:GetClass(), ent2:GetClass()
    local isA1 = (c1 == "ent_tbmg_angel" or c1 == "ent_tbmg_angel_police")
    local isA2 = (c2 == "ent_tbmg_angel" or c2 == "ent_tbmg_angel_police")
    if (isA1 and ent2:IsPlayer()) or (isA2 and ent1:IsPlayer()) then
        local angel = isA1 and ent1 or ent2
        local ply   = isA1 and ent2 or ent1
        local aStom = angel:GetNWEntity("BG_ActiveStomach", NULL)
        if IsValid(aStom) and ply:GetNWEntity("BG_ActiveStomach", NULL) == aStom then
            return false
        end
    end

    local wall, other = nil, nil
    if ent1:GetNWBool("BG_IsStomachWall", false) then
        wall, other = ent1, ent2
    elseif ent2:GetNWBool("BG_IsStomachWall", false) then
        wall, other = ent2, ent1
    else
        return
    end

    local ownerStomach = wall:GetNWEntity("BG_StomachOwner", NULL)
    if not IsValid(ownerStomach) then return false end

    -- Only collide with entities currently inside THIS exact stomach!
    if other:GetNWEntity("BG_ActiveStomach", NULL) == ownerStomach then
        return true
    end
    return false
end)

-- ============================================================================
-- HOLD 'C' CONTEXT MENU RIGHT-CLICK PROPERTIES ON PLANT BARNACLE
-- ============================================================================

properties.Add("barnacle_giant_menu", {
    MenuLabel = "Plant Barnacle Options",
    Order     = 500,
    MenuIcon  = "icon16/tbmg_logo.png",

    Filter = function(self, ent, ply)
        if not IsValid(ent) or (ent:GetClass() ~= "ent_barnacle_plant" and ent:GetClass() ~= "ent_barnacle_sand" and ent:GetClass() ~= "ent_barnacle_hydra") then return false end
        if IsValid(ply) and ply:GetNWBool("BG_Swallowed", false) then return false end
        if not gamemode.Call("CanProperty", ply, "barnacle_giant_menu", ent) then return false end
        return true
    end,

    MenuOpen = function(self, option, ent, tr)
        local sub = option:AddSubMenu()

        local function AddToggle(label, optKey, currentVal)
            local item = sub:AddOption(label .. (currentVal and "  [ON]" or "  [OFF]"), function()
                self:MsgStart()
                    net.WriteEntity(ent)
                    net.WriteString(optKey)
                self:MsgEnd()
            end)
            item:SetIcon(currentVal and "icon16/tick.png" or "icon16/cross.png")
        end

        AddToggle("Eat Other NPCs / Enemies", "toggle_eat_npcs", ent:GetNWBool("BG_OptEatNPCs", true))
        AddToggle("Spit HL2 Antlion Acid (Far Targets)", "toggle_acid_spit", ent:GetNWBool("BG_OptAcidSpit", true))
        AddToggle("Chance to Miss Lunge", "toggle_can_miss", ent:GetNWBool("BG_OptCanMiss", true))

        sub:AddSpacer()

        local cvLock = GetConVar("barnacle_lock_weapons")
        AddToggle("Global: Lock Weapons When Eaten", "toggle_lock_weapons", cvLock and cvLock:GetBool() or false)

        local cvExplore = GetConVar("barnacle_npc_explore_stomach")
        AddToggle("Global: Swallowed NPCs Explore Stomach", "toggle_npc_explore", cvExplore and cvExplore:GetBool() or false)

        if ent:GetClass() == "ent_barnacle_hydra" then
            sub:AddSpacer()
            local cvEnrage = GetConVar("hydra_enrage_enabled")
            AddToggle("Boss: Enraged Phase (50% HP)", "toggle_hydra_enrage", cvEnrage and cvEnrage:GetBool() or false)
            local cvWaves = GetConVar("hydra_acid_waves")
            AddToggle("Boss: Jump-Over Acid Waves", "toggle_hydra_waves", cvWaves and cvWaves:GetBool() or false)
            local cvEyes = GetConVar("hydra_glowing_eyes")
            AddToggle("Boss: Glowing Yellow Eyes", "toggle_hydra_eyes", cvEyes and cvEyes:GetBool() or false)
        end

        sub:AddSpacer()

        local spitItem = sub:AddOption("Spit Out Everyone Inside Now", function()
            self:MsgStart()
                net.WriteEntity(ent)
                net.WriteString("spit_out_now")
            self:MsgEnd()
        end)
        spitItem:SetIcon("icon16/arrow_out.png")
    end,

    Action = function() end,

    Receive = function(self, length, ply)
        local ent = net.ReadEntity()
        local cmd = net.ReadString()
        if not self:Filter(ent, ply) then return end

        if cmd == "toggle_eat_npcs" then
            ent:SetNWBool("BG_OptEatNPCs", not ent:GetNWBool("BG_OptEatNPCs", true))
        elseif cmd == "toggle_acid_spit" then
            ent:SetNWBool("BG_OptAcidSpit", not ent:GetNWBool("BG_OptAcidSpit", true))
        elseif cmd == "toggle_can_miss" then
            ent:SetNWBool("BG_OptCanMiss", not ent:GetNWBool("BG_OptCanMiss", true))
        elseif cmd == "toggle_lock_weapons" then
            local cv = GetConVar("barnacle_lock_weapons")
            if cv then RunConsoleCommand("barnacle_lock_weapons", cv:GetBool() and "0" or "1") end
        elseif cmd == "toggle_npc_explore" then
            local cv = GetConVar("barnacle_npc_explore_stomach")
            if cv then RunConsoleCommand("barnacle_npc_explore_stomach", cv:GetBool() and "0" or "1") end
        elseif cmd == "toggle_hydra_enrage" then
            local cv = GetConVar("hydra_enrage_enabled")
            if cv then RunConsoleCommand("hydra_enrage_enabled", cv:GetBool() and "0" or "1") end
        elseif cmd == "toggle_hydra_waves" then
            local cv = GetConVar("hydra_acid_waves")
            if cv then RunConsoleCommand("hydra_acid_waves", cv:GetBool() and "0" or "1") end
        elseif cmd == "toggle_hydra_eyes" then
            local cv = GetConVar("hydra_glowing_eyes")
            if cv then RunConsoleCommand("hydra_glowing_eyes", cv:GetBool() and "0" or "1") end
        elseif cmd == "spit_out_now" then
            if ent.ForceSpitOutAll then
                ent:ForceSpitOutAll()
            end
        end
    end,
})

-- ============================================================================
-- SPAWNMENU REGISTRATION (Q -> NPCs -> TbMg's Country Collection)
-- Category: "5. Wild Creatures & Anomalies"
-- ============================================================================

list.Set("NPC", "barnacle_hydra", {
    Name         = "Hydra Plant Barnacle",
    Class        = "ent_barnacle_hydra",
    Category     = CONFIG.Category,
    SubCategory  = "5. Wild Creatures & Anomalies",
    OnFloor      = true,
    NoDrop       = true,
    Offset       = 0,
    Health       = 10000,
    IconOverride = "entities/tbmg_barnacle_hydra.png",
})

list.Set("NPC", "barnacle_plant", {
    Name         = "Plant Barnacle",
    Class        = "ent_barnacle_plant",
    Category     = CONFIG.Category,
    SubCategory  = "5. Wild Creatures & Anomalies",
    OnFloor      = true,
    NoDrop       = true,
    Offset       = 0,
    Health       = CONFIG.PlantHealth,
    IconOverride = "entities/tbmg_barnacle_plant.png",
})

list.Set("NPC", "barnacle_sand", {
    Name         = "Sand Barnacle",
    Class        = "ent_barnacle_sand",
    Category     = CONFIG.Category,
    SubCategory  = "5. Wild Creatures & Anomalies",
    OnFloor      = true,
    NoDrop       = true,
    Offset       = 0,
    Health       = 500,
    IconOverride = "entities/tbmg_barnacle_sand.png",
})

list.Set("NPC", "zelda_likelike", {
    Name         = "Like Like",
    Class        = "ent_zelda_likelike",
    Category     = CONFIG.Category,
    SubCategory  = "5. Wild Creatures & Anomalies",
    OnFloor      = true,
    NoDrop       = true,
    Offset       = 0,
    Health       = 280,
    IconOverride = "entities/tbmg_likelike.png",
})

-- Strictly Ceiling-Only (just like stock HL2 Barnacle — OnCeiling = true, NO OnFloor!)
list.Set("NPC", "zelda_ceiling_likelike", {
    Name         = "Ceiling Like Like",
    Class        = "ent_zelda_ceiling_likelike",
    Category     = CONFIG.Category,
    SubCategory  = "5. Wild Creatures & Anomalies",
    OnCeiling    = true,
    NoDrop       = true,
    Offset       = -2,
    Health       = 999999,
    IconOverride = "entities/tbmg_ceiling_likelike.png",
})

list.Set("NPC", "zelda_dekulike", {
    Name         = "Deku Like",
    Class        = "ent_zelda_dekulike",
    Category     = CONFIG.Category,
    SubCategory  = "5. Wild Creatures & Anomalies",
    OnFloor      = true,
    NoDrop       = true,
    Offset       = 0,
    Health       = 200,
    IconOverride = "entities/tbmg_likelike.png",
})

list.Set("NPC", "zelda_firebaba", {
    Name         = "Fire Baba",
    Class        = "ent_zelda_firebaba",
    Category     = CONFIG.Category,
    SubCategory  = "5. Wild Creatures & Anomalies",
    OnFloor      = true,
    NoDrop       = true,
    Offset       = 0,
    Health       = 360,
    IconOverride = "entities/tbmg_venus_flytrap.png",
})

list.Set("NPC", "zelda_firebaba_head", {
    Name         = "Fire Baba Head (No Stem)",
    Class        = "ent_zelda_firebaba_head",
    Category     = CONFIG.Category,
    SubCategory  = "5. Wild Creatures & Anomalies",
    OnFloor      = true,
    NoDrop       = true,
    Offset       = 0,
    Health       = 220,
    IconOverride = "entities/tbmg_venus_flytrap.png",
})

list.Set("NPC", "tbmg_headcrab_dumb", {
    Name         = "Dumb Headcrab",
    Class        = "ent_tbmg_headcrab_dumb",
    Category     = CONFIG.Category,
    SubCategory  = "5. Wild Creatures & Anomalies",
    OnFloor      = true,
    Offset       = 0,
    Health       = 25,
    IconOverride = "entities/tbmg_dumb_headcrab.png",
})

list.Set("NPC", "tbmg_headcrab_smart", {
    Name         = "Smart Headcrab",
    Class        = "ent_tbmg_headcrab_smart",
    Category     = CONFIG.Category,
    SubCategory  = "5. Wild Creatures & Anomalies",
    OnFloor      = true,
    Offset       = 0,
    Health       = 55,
    IconOverride = "entities/tbmg_smart_headcrab.png",
})

list.Set("NPC", "tbmg_normal_plant", {
    Name         = "Normal Bush",
    Class        = "ent_tbmg_normal_plant",
    Category     = CONFIG.Category,
    SubCategory  = "5. Wild Creatures & Anomalies",
    OnFloor      = true,
    NoDrop       = true,
    Offset       = 0,
    Health       = 100,
    IconOverride = "entities/tbmg_normal_plant.png",
})

list.Set("NPC", "tbmg_suspicious_plant", {
    Name         = "Suspicious Bush",
    Class        = "ent_tbmg_suspicious_plant",
    Category     = CONFIG.Category,
    SubCategory  = "5. Wild Creatures & Anomalies",
    OnFloor      = true,
    NoDrop       = true,
    Offset       = 0,
    Health       = 360,
    IconOverride = "entities/tbmg_suspicious_plant.png",
})

list.Set("NPC", "tbmg_suspicious_flower", {
    Name         = "Suspicious Flower",
    Class        = "ent_tbmg_suspicious_flower",
    Category     = CONFIG.Category,
    SubCategory  = "5. Wild Creatures & Anomalies",
    OnFloor      = true,
    NoDrop       = true,
    Offset       = 0,
    Health       = 420,
    IconOverride = "entities/tbmg_suspicious_flower.png",
})

list.Set("NPC", "tbmg_venus_flytrap", {
    Name         = "Venus Flytrap",
    Class        = "ent_tbmg_venus_flytrap",
    Category     = CONFIG.Category,
    SubCategory  = "5. Wild Creatures & Anomalies",
    OnFloor      = true,
    NoDrop       = true,
    Offset       = 0,
    Health       = 380,
    IconOverride = "entities/tbmg_venus_flytrap.png",
})

list.Set("NPC", "tbmg_giant_frog", {
    Name         = "Giant Frog",
    Class        = "ent_tbmg_giant_frog",
    Category     = CONFIG.Category,
    SubCategory  = "5. Wild Creatures & Anomalies",
    OnFloor      = true,
    NoDrop       = true,
    Offset       = 0,
    Health       = 550,
    IconOverride = "entities/tbmg_giant_frog.png",
})

list.Set("NPC", "tbmg_carnivorous_plant", {
    Name         = "Carnivorous Plant",
    Class        = "ent_tbmg_carnivorous_plant",
    Category     = CONFIG.Category,
    SubCategory  = "5. Wild Creatures & Anomalies",
    OnFloor      = true,
    NoDrop       = true,
    Offset       = 0,
    Health       = 360,
    IconOverride = "entities/tbmg_carnivorous_plant.png",
})

list.Set("NPC", "tbmg_stalk_plant", {
    Name         = "Carnivorous Stalk",
    Class        = "ent_tbmg_stalk_plant",
    Category     = CONFIG.Category,
    SubCategory  = "5. Wild Creatures & Anomalies",
    OnFloor      = true,
    NoDrop       = true,
    Offset       = 0,
    Health       = 300,
    IconOverride = "entities/tbmg_stalk_plant.png",
})

list.Set("NPC", "tbmg_carnivorous_platform", {
    Name         = "Carnivorous Platform",
    Class        = "ent_tbmg_carnivorous_platform",
    Category     = CONFIG.Category,
    SubCategory  = "5. Wild Creatures & Anomalies",
    NoDrop       = true,
    Offset       = 56,          -- it hangs above where you point
    Health       = 360,
    IconOverride = "entities/tbmg_carnivorous_platform.png",
})

list.Set("NPC", "tbmg_juniper", {
    Name         = "Juniper the Dragon",
    Class        = "ent_tbmg_juniper",
    Category     = CONFIG.Category,
    SubCategory  = "6. Furries",
    OnFloor      = true,
    NoDrop       = true,
    Offset       = 0,
    Health       = 800,
    IconOverride = "entities/tbmg_juniper.png",
})

list.Set("NPC", "tbmg_black_figure", {
    Name         = "The Black Figure",
    Class        = "ent_tbmg_black_figure",
    Category     = CONFIG.Category,
    SubCategory  = "5. Wild Creatures & Anomalies",
    OnFloor      = true,
    Offset       = 0,
    Health       = 100,
    IconOverride = "entities/tbmg_black_figure.png",
})

list.Set("NPC", "tbmg_missing_figure", {
    Name         = "The Missing Figure",
    Class        = "ent_tbmg_missing_figure",
    Category     = CONFIG.Category,
    SubCategory  = "5. Wild Creatures & Anomalies",
    OnFloor      = true,
    Offset       = 0,
    Health       = 100,
    IconOverride = "entities/tbmg_missing_figure.png",
})

list.Set("NPC", "tbmg_the_g", {
    Name         = "The G-Man",
    Class        = "ent_tbmg_the_g",
    Category     = CONFIG.Category,
    SubCategory  = "5. Wild Creatures & Anomalies",
    OnFloor      = true,
    Offset       = 0,
    Health       = 100,
    IconOverride = "entities/tbmg_the_g.png",
})

list.Set("NPC", "tbmg_highland_worm", {
    Name         = "Highland Worm (Boss)",
    Class        = "ent_tbmg_highland_worm",
    Category     = CONFIG.Category,
    SubCategory  = "5. Wild Creatures & Anomalies",
    OnFloor      = true,
    NoDrop       = true,
    Offset       = 0,
    Health       = 1000,
    IconOverride = "entities/tbmg_highland_worm.png",
})

list.Set("NPC", "tbmg_queen_bee", {
    Name         = "Queen Bee (Boss)",
    Class        = "ent_tbmg_queen_bee",
    Category     = CONFIG.Category,
    SubCategory  = "5. Wild Creatures & Anomalies",
    OnFloor      = false,
    Offset       = 42,
    Health       = 1200,
    IconOverride = "entities/tbmg_queen_bee.png",
})

list.Set("NPC", "tbmg_killer_bee", {
    Name         = "Killer Bee",
    Class        = "ent_tbmg_killer_bee",
    Category     = CONFIG.Category,
    SubCategory  = "5. Wild Creatures & Anomalies",
    OnFloor      = false,
    Offset       = 50,
    Health       = 135,
    IconOverride = "entities/tbmg_killer_bee.png",
})

list.Set("NPC", "tbmg_ouroboros", {
    Name         = "Ouroboros (Final Boss)",
    Class        = "ent_tbmg_ouroboros",
    Category     = CONFIG.Category,
    SubCategory  = "5. Wild Creatures & Anomalies",
    OnFloor      = true,
    NoDrop       = true,
    Offset       = 0,
    Health       = 1800,
    IconOverride = "entities/tbmg_ouroboros.png",
})

list.Set("NPC", "tbmg_delta", {
    Name         = "Delta",
    Class        = "ent_tbmg_delta",
    Category     = CONFIG.Category,
    SubCategory  = "5. Wild Creatures & Anomalies",
    OnFloor      = true,
    NoDrop       = true,
    Offset       = 0,
    Health       = 70,
    IconOverride = "entities/tbmg_delta.png",
})

list.Set("NPC", "tbmg_lambda", {
    Name         = "Lambda",
    Class        = "ent_tbmg_lambda",
    Category     = CONFIG.Category,
    SubCategory  = "5. Wild Creatures & Anomalies",
    OnFloor      = true,
    NoDrop       = true,
    Offset       = 0,
    Health       = 90,
    IconOverride = "entities/tbmg_lambda.png",
})

list.Set("NPC", "tbmg_worm", {
    Name         = "Worm",
    Class        = "ent_tbmg_worm",
    Category     = CONFIG.Category,
    SubCategory  = "5. Wild Creatures & Anomalies",
    OnFloor      = true,
    NoDrop       = true,
    Offset       = 0,
    Health       = 280,
    IconOverride = "entities/tbmg_worm.png",
})

list.Set("NPC", "tbmg_honey_worm", {
    Name         = "Honey Worm",
    Class        = "ent_tbmg_honey_worm",
    Category     = CONFIG.Category,
    SubCategory  = "5. Wild Creatures & Anomalies",
    OnFloor      = true,
    NoDrop       = true,
    Offset       = 0,
    Health       = 210,
    IconOverride = "entities/tbmg_honey_worm.png",
})

list.Set("NPC", "tbmg_honey_bee", {
    Name         = "Honey Bee",
    Class        = "ent_tbmg_honey_bee",
    Category     = CONFIG.Category,
    SubCategory  = "5. Wild Creatures & Anomalies",
    OnFloor      = false,
    Offset       = 44,
    Health       = 65,
    IconOverride = "entities/tbmg_honey_bee.png",
})

list.Set("NPC", "tbmg_harpy", {
    Name         = "Harpy",
    Class        = "ent_tbmg_harpy",
    Category     = CONFIG.Category,
    SubCategory  = "5. Wild Creatures & Anomalies",
    OnFloor      = false,
    Offset       = 52,
    Health       = 140,
    IconOverride = "entities/tbmg_harpy.png",
})

list.Set("NPC", "tbmg_queen_harpy", {
    Name         = "Queen Harpy",
    Class        = "ent_tbmg_queen_harpy",
    Category     = CONFIG.Category,
    SubCategory  = "5. Wild Creatures & Anomalies",
    OnFloor      = false,
    Offset       = 72,
    Health       = 360,
    IconOverride = "entities/tbmg_queen_harpy.png",
})

list.Set("NPC", "tbmg_lamia", {
    Name         = "Lamia",
    Class        = "ent_tbmg_lamia",
    Category     = CONFIG.Category,
    SubCategory  = "5. Wild Creatures & Anomalies",
    OnFloor      = true,
    NoDrop       = true,
    Offset       = 0,
    Health       = 260,
    IconOverride = "entities/tbmg_lamia.png",
})

list.Set("NPC", "tbmg_lamia_mage", {
    Name         = "Lamia Mage",
    Class        = "ent_tbmg_lamia_mage",
    Category     = CONFIG.Category,
    SubCategory  = "5. Wild Creatures & Anomalies",
    OnFloor      = true,
    NoDrop       = true,
    Offset       = 0,
    Health       = 320,
    IconOverride = "entities/tbmg_lamia_mage.png",
})

list.Set("NPC", "tbmg_arachne", {
    Name         = "Arachne",
    Class        = "ent_tbmg_arachne",
    Category     = CONFIG.Category,
    SubCategory  = "5. Wild Creatures & Anomalies",
    OnFloor      = true,
    NoDrop       = true,
    Offset       = 0,
    Health       = 310,
    IconOverride = "entities/tbmg_arachne.png",
})

list.Set("NPC", "tbmg_lizardman", {
    Name         = "Lizardman",
    Class        = "ent_tbmg_lizardman",
    Category     = CONFIG.Category,
    SubCategory  = "5. Wild Creatures & Anomalies",
    OnFloor      = true,
    NoDrop       = true,
    Offset       = 0,
    Health       = 250,
    IconOverride = "entities/tbmg_lizardman.png",
})

list.Set("NPC", "tbmg_lizardman_general", {
    Name         = "Lizardman General",
    Class        = "ent_tbmg_lizardman_general",
    Category     = CONFIG.Category,
    SubCategory  = "5. Wild Creatures & Anomalies",
    OnFloor      = true,
    NoDrop       = true,
    Offset       = 0,
    Health       = 520,
    IconOverride = "entities/tbmg_lizardman_general.png",
})

list.Set("NPC", "tbmg_salamander", {
    Name         = "Salamander",
    Class        = "ent_tbmg_salamander",
    Category     = CONFIG.Category,
    SubCategory  = "5. Wild Creatures & Anomalies",
    OnFloor      = true,
    NoDrop       = true,
    Offset       = 0,
    Health       = 460,
    IconOverride = "entities/tbmg_salamander.png",
})

list.Set("NPC", "tbmg_cybele", {
    Name         = "Cybele",
    Class        = "ent_tbmg_cybele",
    Category     = CONFIG.Category,
    SubCategory  = "5. Wild Creatures & Anomalies",
    OnFloor      = true,
    NoDrop       = true,
    Offset       = 0,
    Health       = 380,
    IconOverride = "entities/tbmg_cybele.png",
})

list.Set("NPC", "tbmg_dryad", {
    Name         = "Dryad",
    Class        = "ent_tbmg_dryad",
    Category     = CONFIG.Category,
    SubCategory  = "5. Wild Creatures & Anomalies",
    OnFloor      = true,
    NoDrop       = true,
    Offset       = 0,
    Health       = 280,
    IconOverride = "entities/tbmg_dryad.png",
})

list.Set("NPC", "tbmg_undine", {
    Name         = "Undine",
    Class        = "ent_tbmg_undine",
    Category     = CONFIG.Category,
    SubCategory  = "5. Wild Creatures & Anomalies",
    OnFloor      = true,
    NoDrop       = true,
    Offset       = 0,
    Health       = 340,
    IconOverride = "entities/tbmg_undine.png",
})

list.Set("NPC", "tbmg_hungry_housewife", {
    Name         = "The Hungry Housewife",
    Class        = "ent_tbmg_hungry_housewife",
    Category     = CONFIG.Category,
    SubCategory  = "5. Wild Creatures & Anomalies",
    OnFloor      = true,
    NoDrop       = true,
    Offset       = 0,
    Health       = 1400,
    IconOverride = "entities/tbmg_hungry_housewife.png",
})

if SERVER then
    -- Guarantee EVERY floor plant/creature snaps cleanly onto the ground RIGHT AFTER Sandbox's
    -- TryFixPropPosition() runs (prevents GMod's upward fixupProp trace from EVER burying plants)!
    local function EnsureFloorSnapAfterSpawn(ply, ent)
        if not IsValid(ent) then return end
        if ent.SnapToFloor then
            ent:SnapToFloor()
            timer.Simple(0, function()
                if IsValid(ent) and not ent.IsDead and ent.SnapToFloor then
                    ent:SnapToFloor()
                end
            end)
        end
    end
    hook.Add("PlayerSpawnedNPC",  "TBMG_PlantsSnapToFloorNPC",  EnsureFloorSnapAfterSpawn)
    hook.Add("PlayerSpawnedSENT", "TBMG_PlantsSnapToFloorSENT", EnsureFloorSnapAfterSpawn)
end

if CLIENT then
    language.Add("barnacle_hydra",             "Hydra Plant Barnacle")
    language.Add("ent_barnacle_hydra",         "Hydra Plant Barnacle")
    language.Add("barnacle_plant",             "Plant Barnacle")
    language.Add("ent_barnacle_plant",         "Plant Barnacle")
    language.Add("barnacle_sand",              "Sand Barnacle")
    language.Add("ent_barnacle_sand",          "Sand Barnacle")
    language.Add("zelda_likelike",             "Like Like")
    language.Add("ent_zelda_likelike",         "Like Like")
    language.Add("zelda_ceiling_likelike",     "Ceiling Like Like")
    language.Add("ent_zelda_ceiling_likelike", "Ceiling Like Like")
    language.Add("zelda_dekulike",             "Deku Like")
    language.Add("ent_zelda_dekulike",         "Deku Like")
    language.Add("zelda_firebaba",             "Fire Baba")
    language.Add("ent_zelda_firebaba",         "Fire Baba")
    language.Add("zelda_firebaba_head",        "Fire Baba Head (No Stem)")
    language.Add("ent_zelda_firebaba_head",    "Fire Baba Head (No Stem)")
    language.Add("tbmg_headcrab_dumb",         "Dumb Headcrab")
    language.Add("ent_tbmg_headcrab_dumb",     "Dumb Headcrab")
    language.Add("tbmg_headcrab_smart",        "Smart Headcrab")
    language.Add("ent_tbmg_headcrab_smart",    "Smart Headcrab")
    language.Add("tbmg_normal_plant",          "Normal Bush")
    language.Add("ent_tbmg_normal_plant",      "Normal Bush")
    language.Add("tbmg_suspicious_plant",      "Suspicious Bush")
    language.Add("ent_tbmg_suspicious_plant",  "Suspicious Bush")
    language.Add("tbmg_suspicious_flower",     "Suspicious Flower")
    language.Add("ent_tbmg_suspicious_flower", "Suspicious Flower")
    language.Add("tbmg_venus_flytrap",         "Venus Flytrap")
    language.Add("ent_tbmg_venus_flytrap",     "Venus Flytrap")
    language.Add("tbmg_giant_frog",            "Giant Frog")
    language.Add("ent_tbmg_giant_frog",        "Giant Frog")
    language.Add("tbmg_carnivorous_plant",     "Carnivorous Plant")
    language.Add("ent_tbmg_carnivorous_plant", "Carnivorous Plant")
    language.Add("tbmg_stalk_plant",           "Carnivorous Stalk")
    language.Add("tbmg_carnivorous_platform",  "Carnivorous Platform")
    language.Add("ent_tbmg_carnivorous_platform", "Carnivorous Platform")
    language.Add("ent_tbmg_stalk_plant",       "Carnivorous Stalk")
    language.Add("tbmg_juniper",               "Juniper the Dragon")
    language.Add("ent_tbmg_juniper",           "Juniper the Dragon")
    language.Add("tbmg_black_figure",          "The Black Figure")
    language.Add("ent_tbmg_black_figure",      "The Black Figure")
    language.Add("tbmg_missing_figure",        "The Missing Figure")
    language.Add("ent_tbmg_missing_figure",    "The Missing Figure")
    language.Add("tbmg_the_g",                 "The G-Man")
    language.Add("ent_tbmg_the_g",             "The G-Man")
    language.Add("tbmg_highland_worm",         "Highland Worm")
    language.Add("ent_tbmg_highland_worm",     "Highland Worm")
    language.Add("tbmg_queen_bee",             "Queen Bee")
    language.Add("ent_tbmg_queen_bee",         "Queen Bee")
    language.Add("tbmg_killer_bee",            "Killer Bee")
    language.Add("ent_tbmg_killer_bee",        "Killer Bee")
    language.Add("tbmg_ouroboros",             "Ouroboros")
    language.Add("ent_tbmg_ouroboros",         "Ouroboros")
    language.Add("tbmg_delta",                 "Delta")
    language.Add("ent_tbmg_delta",             "Delta")
    language.Add("tbmg_lambda",                "Lambda")
    language.Add("ent_tbmg_lambda",            "Lambda")
    language.Add("tbmg_worm",                  "Worm")
    language.Add("ent_tbmg_worm",              "Worm")
    language.Add("tbmg_honey_worm",            "Honey Worm")
    language.Add("ent_tbmg_honey_worm",        "Honey Worm")
    language.Add("tbmg_honey_bee",             "Honey Bee")
    language.Add("ent_tbmg_honey_bee",         "Honey Bee")
    language.Add("tbmg_harpy",                 "Harpy")
    language.Add("ent_tbmg_harpy",             "Harpy")
    language.Add("tbmg_queen_harpy",           "Queen Harpy")
    language.Add("ent_tbmg_queen_harpy",       "Queen Harpy")
    language.Add("tbmg_lamia",                 "Lamia")
    language.Add("ent_tbmg_lamia",             "Lamia")
    language.Add("tbmg_lamia_mage",            "Lamia Mage")
    language.Add("ent_tbmg_lamia_mage",        "Lamia Mage")
    language.Add("tbmg_arachne",               "Arachne")
    language.Add("ent_tbmg_arachne",           "Arachne")
    language.Add("tbmg_lizardman",             "Lizardman")
    language.Add("ent_tbmg_lizardman",         "Lizardman")
    language.Add("tbmg_lizardman_general",     "Lizardman General")
    language.Add("ent_tbmg_lizardman_general", "Lizardman General")
    language.Add("tbmg_salamander",            "Salamander")
    language.Add("ent_tbmg_salamander",        "Salamander")
    language.Add("tbmg_cybele",                "Cybele")
    language.Add("ent_tbmg_cybele",            "Cybele")
    language.Add("tbmg_dryad",                 "Dryad")
    language.Add("ent_tbmg_dryad",             "Dryad")
    language.Add("tbmg_undine",                "Undine")
    language.Add("ent_tbmg_undine",            "Undine")
    language.Add("tbmg_hungry_housewife",      "The Hungry Housewife")
    language.Add("ent_tbmg_hungry_housewife",  "The Hungry Housewife")
end
