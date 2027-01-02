--[[===========================================================================
    MCPD — Main City Police Department (Shared Config & Spawnmenu Registration)
    ---------------------------------------------------------------------------
    Part of "TbMg's Country Collection".
    Completely separate from stock npc_metropolice (stock Metro Police remain
    100% untouched).

    Ranks (Regular HL2 Metrocop uniform + 1 / 2 / 3 gold rank stripes on arms,
           Rank 4 Minigun Juggernaut, & Rank 5 Custom Tactical MCPD SWAT):
      1. MCPD Officer    (100 HP, 1 stripe)
      2. MCPD Corporal   (100 HP, 2 stripes)
      3. MCPD Sergeant   (100 HP, 3 stripes)
      4. MCPD Juggernaut (200 HP, Killable, Ultra Minigun)
      5. MCPD SWAT Officer (180 HP, Tactical Armor Vest, Assault Rifle + Pistol)
===========================================================================--]]

if SERVER then AddCSLuaFile() end

MCPD_POLICE = MCPD_POLICE or {}

-- ============================================================================
-- REPLICATED SETTINGS CONVARS (Editable inside Hold-C -> TBMG Settings)
-- ============================================================================

CreateConVar("mcpd_reinforcements",        "1",      bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Enable MCPD reinforcements when a suspect reaches 3+ wanted stars (1 = on, 0 = off).")
CreateConVar("mcpd_speeding_pullovers",    "1",      bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Enable random MCPD speeding traffic stops with 15s pull-over countdown (1 = on, 0 = off).")
CreateConVar("mcpd_max_wanted_stars",      "8",      bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Maximum wanted stars players/NPCs are allowed to reach (1-8, default 8).", 1, 8)
CreateConVar("mcpd_after_searches",        "1",      bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "GTA 6-style After Searches: police keep patrolling and looking for you after you lose your wanted stars (1 = on [default], 0 = off).", 0, 1)
CreateConVar("mcpd_after_search_duration", "45",     bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Seconds police actively search for you after losing your wanted stars (default 45).", 10, 180)
CreateConVar("mcpd_escape_time_low",       "28",     bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Seconds out of sight to escape 1-2 wanted stars (default 28).", 8, 120)
CreateConVar("mcpd_escape_time_high",      "48",     bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Seconds out of sight to escape 3-5 wanted stars (default 48).", 12, 180)
CreateConVar("mcpd_escape_time_military",  "75",     bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Seconds out of sight to escape 6-8 wanted stars (default 75).", 20, 3600)
CreateConVar("mcpd_max_reinforcements",    "8",      bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Maximum total active MCPD officers allowed when spawning reinforcements.", 2, 20)
CreateConVar("mcpd_wanted_spawn_cars",     "0",      bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Allow the wanted system to auto-spawn police cars, SWAT vans, semis, and APC roadblocks (0 = off [default: SWAT & officers spawn around the corner on foot], 1 = on).", 0, 1)
CreateConVar("mcpd_max_cop_cars",          "2",      bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Maximum active MCPD cop cars / cruisers / Crown Vics / Foot Explorers / Interceptors allowed to auto-spawn (0 = disabled).", 0, 12)
CreateConVar("mcpd_max_swat_vans",         "1",      bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Maximum active MCPD BearCat SWAT Vans allowed to auto-spawn (0 = disabled).", 0, 8)
CreateConVar("mcpd_max_police_vans",       "1",      bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Maximum active MCPD Police Transport Vans allowed to auto-spawn (0 = disabled).", 0, 8)
CreateConVar("mcpd_max_police_semis",      "1",      bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Maximum active MCPD Police Semi Trucks allowed to auto-spawn (0 = disabled).", 0, 6)
CreateConVar("mcpd_max_parking_cars",      "1",      bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Maximum active MCPD Parking Enforcement Cars allowed to auto-spawn (0 = disabled).", 0, 6)
CreateConVar("mcpd_max_military_soldiers", "24",     bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Max simultaneous Combine Soldiers/Elites spawned at 6-8 stars (replaced relentlessly until death).", 4, 80)
CreateConVar("mcpd_max_military_choppers", "8",      bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Max simultaneous Custom Combine Choppers spawned at 6-8 stars (0 = disabled).", 0, 20)
CreateConVar("mcpd_max_military_apcs",     "4",      bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Max simultaneous Custom Combine APCs spawned at 6-8 stars.", 0, 10)
CreateConVar("mcpd_ttt_difficulty",        "medium", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Prison Guard Tic-Tac-Toe AI difficulty: easy, medium, hard, impossible.")
CreateConVar("mcpd_civil_war_auto",        "1",      bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Automatically start a Civil War (Judgment Waiver) when more than 15 wanted individuals exist on the map (1 = on, 0 = off).", 0, 1)
CreateConVar("mcpd_civil_war_police_cap",  "12",     bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Maximum active MCPD foot units continuously respawned during a Civil War (4-24, default 12).", 4, 24)
CreateConVar("mcpd_random_wanted_spawns",  "0",      bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Automatically spawn random wanted suspects around the map when fewer than cap exist (0 = off [default], 1 = on).", 0, 1)
CreateConVar("mcpd_random_wanted_max",     "3",      bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Maximum simultaneous auto-spawned random wanted suspects (1-10, default 3).", 1, 10)
CreateConVar("tbmg_mcpd_roe_punishments",  "1",      bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "The dispatcher will crash out at you for not following your ROE.", 0, 1)
CreateConVar("tbmg_mcpd_backup_eta",       "15",     bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Target MCPD backup arrival ETA in seconds (adjusts how far away backup units spawn, default 15).", 3, 60)
CreateConVar("tbmg_mcpd_radio_codes",      "0",      bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Police radio chatter style: 0 = Normal English without codes (default), 1 = Proper Police Radio 10-Codes (e.g. '10-4, I'm 10-8 ready for service').", 0, 1)
CreateConVar("tbmg_mcpd_auto_backup",      "0",      bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Player Police (Default OFF): Automatically radio for MCPD backup when you get shot at while on duty.", 0, 1)
CreateConVar("tbmg_mcpd_auto_report_bodies", "0",    bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Player Police (Default OFF): Automatically report dead bodies you walk near while on duty as an MCPD officer.", 0, 1)
CreateConVar("tbmg_mcpd_civ_ask_player",   "1",      bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Player Police (Default ON): Civilians run up to on-duty players asking for assistance with a Yes/No popup.", 0, 1)

--- what a beanbag or taser shot can hit: an officer's never touches a fellow officer
function TBMG_ShotFilter(owner, wep)
    local officer = IsValid(owner) and owner:IsNPC() and (owner.IsMCPDUnit or (TBMG_SYNC and TBMG_SYNC.IsMCPD(owner)))
    return function(e)
        if e == owner or e == wep then return false end
        return not (officer and MCPD_POLICE and MCPD_POLICE.IsPolice and MCPD_POLICE.IsPolice(e))
    end
end

--- A plain Half-Life 2 Metro Police officer, not one of the addon's police. The mod keeps its hands off them.
function TBMG_IsStockCop(ent)
    return IsValid(ent) and ent:GetClass() == "npc_metropolice"
        and not (ent.IsMCPDUnit or ent.IsMCPDMilitary or ent.MCPD_IsPrisonGuard or ent.IsCoronerOfficer
                 or ent.IsDetective or (TBMG_SYNC and TBMG_SYNC.IsMCPD(ent)))
end
CreateConVar("tbmg_mcpd_civ_traps",           "1", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Player Police (Default ON): Civilians can randomly ambush on-duty officers, lure them with fake reports to rob/shoot them, or offer bribes (Lethal Force Authorized).", 0, 1)
CreateConVar("tbmg_auto_give_surrender",      "1", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Auto-give the Surrender weapon to all players on spawn so they can raise their hands to make MCPD cease fire (1 = on [default], 0 = off).", 0, 1)
CreateConVar("tbmg_mcpd_suspect_surrender",   "1", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Wanted criminals & suspects have a chance to raise their hands and surrender ([E] to arrest, lethal force still authorized).", 0, 1)
CreateConVar("tbmg_mcpd_civ_side_criminals",  "1", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Random chance for nearby civilians to randomly help a criminal during a shootout and shoot at cops/players.", 0, 1)
CreateConVar("tbmg_mcpd_civ_help_cops",       "1", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Random chance for a Good Samaritan civilian to pull a gun and help officers fight a criminal ([E] to thank or tip $200).", 0, 1)
CreateConVar("tbmg_mcpd_nonlethal_arrest_players", "0", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Try to use non-lethal to arrest Players (0 = off [default: shoot first], 1 = on: 2-star surrender standoff -> Taser / Beanbag -> 5x [SPACE] resist -> Handcuffs -> BUSTED -> Prison).", 0, 1)
CreateConVar("tbmg_swat_always_arrest", "0", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "SWAT use beanbag shotguns and arrest wanted players at any wanted level (0 = off [default], 1 = on).", 0, 1)
CreateConVar("tbmg_mcpd_nonlethal_arrest_npcs",    "0", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Try to use non-lethal to arrest NPCs (0 = off [default: shoot first], 1 = on: 1-2 star surrender standoff -> Taser / Beanbag -> Handcuff arrest).", 0, 1)

-- Dedicated Angel Companion & MCPD K-9 ConVars (Hold-C -> TBMG Settings -> Angel)
CreateConVar("tbmg_angel_follow",             "1", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Angel: Allow Angel to follow owner player once told to follow via [E] (1 = on, 0 = off).", 0, 1)
CreateConVar("tbmg_angel_teleport",           "1", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Angel: Auto-teleport to owner player when following and left behind or lost (1 = on, 0 = off).", 0, 1)
CreateConVar("tbmg_angel_quadruped",          "1", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Angel: Drop onto all fours to sprint fast when catching up, fetching, or hunting suspects (1 = on, 0 = off).", 0, 1)
CreateConVar("tbmg_angel_hunger",             "0", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Angel: Enable hunger system (0 = off [default], 1 = on; only exists when Angel can eat the player).", 0, 1)
CreateConVar("tbmg_angel_can_eat_player",     "0", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Angel: Allow Angel to eat the player (0 = off [default], 1 = on; linked to hunger & Extra Features -> Get Eaten).", 0, 1)
CreateConVar("tbmg_angel_eat_defaults_v2",    "0", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Internal one-time migration flag resetting legacy Angel hunger/eat defaults to OFF.", 0, 1)
CreateConVar("tbmg_angel_mcpd_mode",          "1", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Angel: Automatically wear MCPD vest & leg holster when owner is On Duty and hunt/eat wanted suspects.", 0, 1)
CreateConVar("tbmg_angel_play_catch",         "1", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Angel: Sprint on all fours to catch thrown props and live frag grenades in his mouth and bring them back.", 0, 1)
CreateConVar("tbmg_angel_headpat_cutscene",   "1", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Angel: Enable first-person animated arm/hand head-pat cutscene when looking at Angel's head and pressing [E].", 0, 1)

if SERVER then
    hook.Add("InitPostEntity", "TBMG_Angel_ApplyEatDefaultsV2", function()
        timer.Simple(1.5, function()
            local cvMig = GetConVar("tbmg_angel_eat_defaults_v2")
            if cvMig and not cvMig:GetBool() then
                RunConsoleCommand("tbmg_angel_can_eat_player", "0")
                RunConsoleCommand("tbmg_angel_hunger", "0")
                RunConsoleCommand("tbmg_angel_eat_defaults_v2", "1")
                if TBMG_SaveSettingsToDisk then
                    timer.Simple(0.25, function() TBMG_SaveSettingsToDisk() end)
                end
            end
        end)
    end)
end

function MCPD_POLICE.UseRadioCodes()
    local cv = GetConVar("tbmg_mcpd_radio_codes")
    return cv and cv:GetBool() or false
end

function MCPD_POLICE.RadioText(normalText, codeText)
    if MCPD_POLICE.UseRadioCodes() then
        return codeText or normalText
    end
    return normalText or codeText
end
CreateConVar("tbmg_global_truce_feature",  "0",      bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Global Feature: Enable Global Emergency Truce uniting all factions against the Hydra Plant Barnacle Boss (0 = off [default], 1 = on).")
CreateConVar("tbmg_traffic_mode",          "off",    bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Global Traffic mode: off, both (Police & Civilians), civilians (Civilians Only), or police (Police Only). Works best on Big City.")
CreateConVar("tbmg_traffic_max",           "6",      bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Maximum active Global Traffic vehicles on the map (2-14).", 2, 14)

-- ============================================================================
-- MASTER CONFIGURATION TABLE
-- ============================================================================
local CONFIG = {
    Category   = "TbMg's Country Collection",
    Department = "Main City Police Department",
    ShortName  = "MCPD",
    SquadName  = "mcpd_main_city_police",

    -- Ranks 1-3 (Regular HL2 Metrocop + arm rank stripes), Rank 4 Juggernaut, & Rank 5 Custom SWAT!
    Ranks = {
        [1] = {
            key       = "mcpd_officer",
            name      = "MCPD Officer",
            rank      = 1,
            health    = 51 ,
            stripes   = 1,
            patrolWep = "weapon_stunstick",
            combatWep = "weapon_mcpd_glock",
            weapons   = { "weapon_stunstick", "weapon_mcpd_glock", "weapon_mcpd_taser", "weapon_mcpd_beanbag" },
            icon      = "entities/tbmg_mcpd_officer.png",
        },
        [2] = {
            key       = "mcpd_corporal",
            name      = "MCPD Corporal",
            rank      = 2,
            health    = 51 ,
            stripes   = 2,
            patrolWep = "weapon_stunstick",
            combatWep = "weapon_mcpd_glock",
            weapons   = { "weapon_stunstick", "weapon_mcpd_glock", "weapon_mcpd_taser", "weapon_mcpd_beanbag", "weapon_smg1" },
            icon      = "entities/tbmg_mcpd_corporal.png",
        },
        [3] = {
            key       = "mcpd_sergeant",
            name      = "MCPD Sergeant",
            rank      = 3,
            health    = 51 ,
            stripes   = 3,
            patrolWep = "weapon_stunstick",
            combatWep = "weapon_mcpd_glock",
            weapons   = { "weapon_mcpd_glock", "weapon_stunstick", "weapon_mcpd_taser", "weapon_mcpd_beanbag", "weapon_smg1" },
            icon      = "entities/tbmg_mcpd_sergeant.png",
        },
        [4] = {
            key          = "mcpd_juggernaut",
            name         = "MCPD Juggernaut",
            rank         = 4,
            health       = 200,
            stripes      = 3,
            isJuggernaut = true,
            class        = "npc_combine_s",
            model        = "models/combine_super_soldier.mdl",
            patrolWep    = "weapon_tbmg_ultra_minigun",
            combatWep    = "weapon_tbmg_ultra_minigun",
            weapons      = { "weapon_tbmg_ultra_minigun", "weapon_ar2", "weapon_shotgun" },
            icon         = "entities/tbmg_mcpd_juggernaut.png",
        },
        [5] = {
            key          = "mcpd_swat",
            name         = "MCPD SWAT Officer",
            rank         = 5,
            health       = 100,
            stripes      = 3,
            isSWAT       = true,
            class        = "npc_metropolice",
            patrolWep    = "weapon_smg1",
            combatWep    = "weapon_smg1",
            secondaryWep = "weapon_mcpd_glock",
            weapons      = { "weapon_smg1", "weapon_mcpd_glock", "weapon_mcpd_beanbag" },
            icon         = "entities/tbmg_mcpd_swat.png",
        },
        [6] = {
            rank         = 6,
            key          = "mcpd_area_guard",
            name         = "MCPD Area Guard",
            short        = "Area Guard",
            class        = "npc_metropolice",
            isAreaGuard  = true,
            health       = 115,
            patrolWep    = "",
            combatWep    = "weapon_mcpd_glock",
            weapons      = { "weapon_mcpd_glock", "weapon_smg1" },
            icon         = "entities/tbmg_mcpd_guard.png",
        },
        [7] = {
            rank         = 7,
            key          = "mcpd_undercover",
            name         = "MCPD Undercover Officer",
            short        = "Undercover",
            class        = "npc_citizen",
            model        = "models/humans/group01/male_07.mdl",
            isUndercover = true,
            health       = 105,
            patrolWep    = "",
            combatWep    = "weapon_mcpd_glock",
            weapons      = {},
            icon         = "entities/tbmg_mcpd_undercover.png",
        },
        [8] = {
            rank         = 8,
            key          = "mcpd_parking_officer",
            name         = "MCPD Parking Enforcement",
            short        = "Parking Officer",
            class        = "npc_metropolice",
            isParking    = true,
            health       = 100,
            patrolWep    = "",
            combatWep    = "",
            weapons      = {},
            icon         = "entities/tbmg_mcpd_parking_officer.png",
        },
    },

    -- 3-Strike HL2 Warning & Prison Sentence Tuning
    -- Strike 1 (0*): Instant baton smack + "Move back, right now!"
    -- Strike 2 (0*): "Final warning!" + baton smack again
    -- Strike 3 (1*, NO combat): Surrender / Bribe ($5,000) popup!
    BugBumpRadius           = 54,     -- Must physically get right in their face to annoy them
    BugTriggerSeconds       = 1.0,    -- Seconds of actively bugging them per whack
    AnnoyWhacks             = 15,     -- whacks from one officer before that officer opens fire
    WhackCooldown           = 1.1,    -- seconds between whacks
    AnnoyForgetSeconds      = 120.0,  -- an officer forgets after you leave them alone this long
    StrikeDecaySeconds      = 28.0,   -- Strikes reset cleanly if you leave them alone
    GunfireTroubleRadius    = 72,     -- Only shooting RIGHT NEXT TO an officer (~1 character length laying down) triggers a warning (distant shooting ignored!)
    BribeCost               = 5000,   -- $5,000 to bribe officer
    BreathingFine           = 5,      -- $5 ticket ONLY for breathing too closely (no prison!)
    SpeedingFine            = 250,    -- $250 speeding ticket if you pull over within 15 seconds
    ZeroStarTipCost         = 500,    -- $500 donation if you pay off a 0* non-existent bounty
    BlameCostPerStar        = 500,    -- Minimum $500 per star when framing a Player or NPC
    PullOverSeconds         = 15.0,   -- 15s to pull over or INSTANT 6 STARS!
    PullOverSpeedVeh        = 420,    -- Speeding threshold in vehicle
    PullOverSpeedFoot       = 520,    -- Speeding threshold moving fast / modded ride
    PullOverCooldown        = 35.0,   -- Cooldown between random traffic stops
    FalseReportGraceSeconds = 26.0,   -- Time to run up & bribe an officer before 2* escalation
    StartingCash            = 25000,  -- Built-in TBMG wallet starting balance
    GunPointFine            = 6000,   -- $6,000 citation for pointing a gun at an officer (or prison)
    SentenceGunPoint        = 600,    -- 10 minutes if they can't or won't pay
    SentenceAnnoying        = 120,    -- 2 minutes (120s) for harassing an officer
    SentenceGunfire         = 3600,   -- 1 hour (3600s) for discharging a weapon
    SentenceCivHarass       = 18000,  -- 5 hours (18000s) for harassing/shooting an innocent civilian
    SentenceFalseReport     = 1800,   -- 30 minutes (1800s) if surrendering to a false report
    SentenceOfficerKill     = 3600,   -- 1 hour (3600s) added automatically per killed officer!
    SentenceCivKill         = 3600,   -- 1 hour (3600s) added per witnessed civilian murder
    SentenceAssaultCop      = 1800,   -- 30 minutes (1800s) for assaulting/shooting an officer
    Sentence4StarMin        = 18000,  -- 5 hours (18000s) minimum sentence when surrendering at 4*-5*!

    -- SWAT Standoff & Arrest Tuning (4*-5* Last Chance + 1*-2* Arrests)
    SwatStandoffRadius      = 520,    -- Distance where SWAT initiates a 4*-5* cease-fire standoff
    SwatLowStarArrestRadius = 260,    -- Distance where spawned SWAT initiates a 2* arrest
    SwatFleeDist            = 240,    -- Moving further than this during standoff = fleeing -> INSTANT 6*!
    SwatStandoffGrace       = 1.4,    -- Brief momentum settle time before flee check begins
    SwatWeaponSwapCooldown  = 5.5,    -- Seconds between SWAT tactical Rifle <-> Pistol swaps

    -- Fair SWAT Accuracy Tuning
    SwatSpreadCone          = 0.145,  -- Wide fair spray cone so SWAT doesn't have unfair aimbot marine aim
    SwatMissScatterChance   = 0.62,   -- 62% of SWAT shots scatter slightly off-target so players can escape!
    SwatRifleDamageMult     = 1.15,   -- Fair SWAT rifle punch (down from 1.65x)

    -- MCPD, SWAT, & Juggernaut Death Drops (Full Medkits, Usable Batteries, & 9mm Ammo Boxes!)
    DeathDrops = {
        DespawnSeconds          = 90.0, -- Clean up unpicked drops after 90s
        OfficerSecondBatChance  = 0.30, -- Primarily 1 usable battery, rare 30% chance for a 2nd
        OfficerAmmoBoxChance    = 0.50, -- 50% of Metrocops drop a full large 9mm ammo box
        JuggBaseBatteries       = 5,    -- Juggernauts ALWAYS drop 5 usable batteries
        JuggBonusChance         = 0.50, -- 50% chance for bonus 2 or 5 extra usable batteries
        SwatBatteries           = 2,    -- SWAT drops 2 usable batteries + full medkit + 9mm ammo box
    },

    -- Active Combat Wanted Curve & GTA 5 Lose-Wanted Search Timers (8-Star System!)
    LocalResponseRadius     = 1200,
    EscapeClearTime1Star    = 18.0,   -- GTA 5 style: lose 1* search quickly if unseen!
    EscapeClearTimeLow      = 28.0,   -- Lose 2* by staying hidden out of sight
    EscapeClearTimeHigh     = 48.0,   -- Lose 3*-5* by staying hidden out of sight
    EscapeClearTimeMilitary = 75.0,   -- 6*-8*: tough but escapable (configurable in Wanted System!)
    KillsFor3Stars          = 2,
    KillsFor4Stars          = 5,
    KillsFor5Stars          = 8,
    KillsFor6Stars          = 10,     -- Military Intervention!
    KillsFor7Stars          = 16,     -- Heavy Military Assault!
    KillsFor8Stars          = 24,     -- Code Omega — Total Annihilation!

    -- Single-At-A-Time Overwatch PA Chatter
    OverwatchMinGlobalGap   = 18.0,
    OverwatchChatterMin     = 26.0,
    OverwatchChatterMax     = 38.0,

    -- Deployable / Returning Manhack Tuning
    ManhackDeployCooldown   = 35.0,
    ManhackEnabled          = true,

    -- Reinforcements (3*+, controlled by `mcpd_reinforcements` ConVar)
    ReinforceInterval       = 20.0,
    ReinforceMinDist        = 750,
    ReinforceMaxDist        = 1500,

    -- Verified Built-In HL2 Metrocop & Combine Overwatch Voice Lines
    Sounds = {
        strike1_voice   = "npc/metropolice/vo/movebackrightnow.wav",
        strike2_voice   = "npc/metropolice/vo/finalwarning.wav",
        surrender_voice = "npc/metropolice/vo/holditrightthere.wav",
        dont_move       = "npc/metropolice/vo/dontmove.wav",
        move_along      = "npc/metropolice/vo/movealong.wav",
        watch_it        = "npc/metropolice/vo/watchit.wav",
        thats_it        = "npc_grigori_brother/mcpd_thatsit.wav",           -- custom: "That's it. I've had enough of you!"
        get_out         = "npc/metropolice/vo/getoutofhere.wav",
        calm_clear      = "npc/metropolice/vo/allrightyoucango.wav",
        chuckle         = "npc/metropolice/vo/chuckle.wav",
        looking_trouble = "npc/metropolice/vo/lookingfortrouble.wav",

        officer_shot = {
            "npc/metropolice/vo/shotsfiredhostilemalignants.wav",
            "npc/metropolice/vo/11-99officerneedsassistance.wav",
            "npc/metropolice/vo/allunitsrespondcode3.wav",
        },
        officer_down = {
            "npc/metropolice/vo/officerdowncode3tomy10-20.wav",
            "npc/metropolice/vo/officerdowniam10-99.wav",
        },
        overwatch_level2 = "npc/overwatch/cityvoice/f_sociolevel1_4_spkr.wav",
        overwatch_level3 = "npc/overwatch/cityvoice/f_protectionresponse_1_spkr.wav",
        overwatch_level4 = "npc/overwatch/cityvoice/f_capitalmalcompliance_spkr.wav",
        overwatch_level5 = "npc/overwatch/cityvoice/f_ceaseevasionlevelfive_spkr.wav",
        overwatch_clear  = "npc/overwatch/radiovoice/sociostabilizationrestored.wav",

        overwatch_chatter_low = {
            { file = "npc/overwatch/cityvoice/f_localunrest_spkr.wav",       caption = "Overwatch: Alert community ground protection units: local unrest structure detected." },
            { file = "npc/overwatch/cityvoice/f_unrestprocedure1_spkr.wav",  caption = "Overwatch: Attention residents: miscount detected in your block. Cooperation with your Civil Protection team permits full ration reward." },
            { file = "npc/overwatch/cityvoice/f_anticivil1_5_spkr.wav",      caption = "Overwatch: You are charged with anti-civil activity level one. Protection unit prosecution code: duty, sword, operate." },
            { file = "npc/overwatch/cityvoice/f_evasionbehavior_2_spkr.wav", caption = "Overwatch: Attention please: evasion behavior consistent with malcompliant defendant. Ground protection team, alert." },
        },
        overwatch_chatter_high = {
            { file = "npc/overwatch/cityvoice/f_anticitizenreport_spkr.wav",     caption = "Overwatch: Attention ground units: anti-citizen reported in this community. Code: lock, cauterize, stabilize." },
            { file = "npc/overwatch/cityvoice/f_protectionresponse_4_spkr.wav",  caption = "Overwatch: Attention all ground protection teams: autonomous judgment is now in effect." },
            { file = "npc/overwatch/cityvoice/f_protectionresponse_5_spkr.wav",  caption = "Overwatch: Attention all ground protection teams: judgment waiver now in effect. Capital prosecution is discretionary." },
            { file = "npc/overwatch/cityvoice/f_citizenshiprevoked_6_spkr.wav",  caption = "Overwatch: Individual, you are convicted of multi-anti-civil violations. Implicit citizenship revoked." },
            { file = "npc/overwatch/cityvoice/f_ceaseevasionlevelfive_spkr.wav", caption = "Overwatch: Individual, you are now charged with socio-endangerment level five. Cease evasion immediately; receive your verdict." },
        },
    },

    StarLabels = {
        [1] = { title = "SURRENDER TO MCPD",               caption = "MCPD Officer: Hold it right there! Surrender or pay the fine!" },
        [2] = { title = "SOCIO-ENDANGERMENT LEVEL 1",      caption = "Overwatch: Individual, you are charged with socio-endangerment level one." },
        [3] = { title = "ALL MCPD UNITS RESPONDING",       caption = "Overwatch: Attention protection team—all MCPD units respond and reinforce!" },
        [4] = { title = "SWAT DEPLOYED — CAPITAL MALCOMPLIANCE", caption = "Overwatch: Code 4! MCPD SWAT team deployed — final chance to surrender or face Military Intervention!" },
        [5] = { title = "SWAT STANDOFF — LEVEL 5",               caption = "Overwatch: Code 5! Cease evasion immediately — SWAT offers your last chance to surrender!" },
        [6] = { title = "MILITARY INTERVENTION",           caption = "Overwatch: Code 6! Combine Military forces, APCs, and Hunter-Choppers deployed. Permanent pursuit authorized!" },
        [7] = { title = "HEAVY MILITARY ASSAULT",          caption = "Overwatch: Code 7! Combine Elites and air wing converging on suspect coordinates!" },
        [8] = { title = "CODE OMEGA — TOTAL ANNIHILATION", caption = "Overwatch: Code 8 Omega! Deploy all remaining Combine military forces and Hunter-Chopper squadrons until target is terminated!" },
    },
}

MCPD_POLICE.Config = CONFIG

MCPD_POLICE.RankByKey = {}
for rankNum, info in pairs(CONFIG.Ranks) do
    MCPD_POLICE.RankByKey[info.key] = info
end

-- ============================================================================
-- SHARED PRISON WALL COLLISION ISOLATION (ZERO OUTSIDE INTERFERENCE!)
-- ============================================================================

hook.Add("ShouldCollide", "MCPD_PrisonWallIsolation", function(ent1, ent2)
    if not IsValid(ent1) or not IsValid(ent2) then return end

    local wall, other = nil, nil
    if ent1:GetNWBool("MCPD_IsPrisonWall", false) then
        wall, other = ent1, ent2
    elseif ent2:GetNWBool("MCPD_IsPrisonWall", false) then
        wall, other = ent2, ent1
    else
        return
    end

    local ownerPly = wall:GetNWEntity("MCPD_PrisonOwner", NULL)
    if not IsValid(ownerPly) then return false end

    if other == ownerPly or other:GetNWEntity("MCPD_PrisonOwner", NULL) == ownerPly or other:GetClass() == "ent_mcpd_food" then
        return true
    end
    return false
end)

-- ============================================================================
-- SHARED HELPERS & SPAWNMENU REGISTRATION (RANKS 1-5)
-- ============================================================================

function MCPD_POLICE.IsMCPD(ent)
    if not IsValid(ent) then return false end
    return ent.IsMCPDUnit == true or (TBMG_SYNC and TBMG_SYNC.IsMCPD(ent)) == true
end

function MCPD_POLICE.IsSWAT(ent)
    if not IsValid(ent) then return false end
    return ent.IsMCPDSWAT == true or (TBMG_SYNC and TBMG_SYNC.HasFlag(ent, TBMG_SYNC.F_MCPD_SWAT)) == true
end

function MCPD_POLICE.GetRank(ent)
    if not IsValid(ent) then return 0 end
    return ent.MCPDRank or (TBMG_SYNC and TBMG_SYNC.GetRank(ent, 0)) or 0
end

function MCPD_POLICE.IsCivilWarActive()
    return GetGlobalBool("MCPD_CivilWarActive", false)
end

-- a whole line of shields at once (sv_tbmg_riot.lua makes the officers)
list.Set("NPC", "tbmg_riot_line", {
    Name         = "MCPD Riot Control (Shield Line)",
    Class        = "ent_tbmg_riot_line",
    Category     = CONFIG.Category,
    SubCategory  = "4. MCPD",
    OnFloor      = true,
    NoDrop       = true,
    Offset       = 0,
    IconOverride = "entities/tbmg_riot_line.png",
})
if CLIENT then
    language.Add("tbmg_riot_line", "MCPD Riot Control")
    language.Add("ent_tbmg_riot_line", "MCPD Riot Control")
end

for rankNum = 1, 8 do
    local info = CONFIG.Ranks[rankNum]
    local entry = {
        Name         = info.name,
        Class        = info.class or "npc_metropolice",
        Category     = CONFIG.Category,
        SubCategory  = "4. MCPD",
        Weapons      = info.weapons,
        Health       = info.health,
        IconOverride = info.icon or "entities/tbmg_mcpd_officer.png",
        KeyValues    = {
            mcpd_unit   = "1",
            mcpd_rank   = tostring(rankNum),
            weapondrawn = (info.isJuggernaut or info.isSWAT) and "1" or "0",
            SquadName   = CONFIG.SquadName,
        },
    }
    if info.model then
        entry.Model = info.model
    end
    list.Set("NPC", info.key, entry)

    if CLIENT then
        language.Add(info.key, info.name)
    end
end
