--[[===========================================================================
    TBMG Civilians, RPG Gang, Vehicles, & The Furry — Shared Config & Icons
    ---------------------------------------------------------------------------
    Part of "TbMg's Country Collection" (bundled inside npc_grigori_brother).
    Stock `npc_citizen` and `npc_metropolice` remain 100% untouched!
===========================================================================--]]

if SERVER then AddCSLuaFile() end

TBMG_CIVILIANS = TBMG_CIVILIANS or {}

CreateConVar("tbmg_civ_random_call_cops", "0", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Rare 5% chance civilians randomly call MCPD on you for silly neighborhood accusations (0 = off [default], 1 = on).")
CreateConVar("tbmg_civ_witness_reports", "1", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Master switch: civilians report real witnessed crimes to MCPD officers (1 = on [default], 0 = off).")
CreateConVar("tbmg_civ_report_gunfire", "0", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Civilians report witnessed gunshots / firing a weapon (0 = off [default], 1 = on).")
CreateConVar("tbmg_civ_report_assault", "1", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Civilians report witnessed civilian assaults (1 = on [default], 0 = off).")
CreateConVar("tbmg_civ_report_civ_murder", "1", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Civilians report witnessed civilian murders (1 = on [default], 0 = off).")
CreateConVar("tbmg_civ_report_cop_murder", "1", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Civilians report witnessed MCPD officer murders (1 = on [default], 0 = off).")
CreateConVar("tbmg_crim_rob_players",      "1", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Allow Criminals to sneak behind and rob/pickpocket players (1 = on [default], 0 = off).")
CreateConVar("tbmg_crim_random_crimes",    "1", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Allow Criminals to commit random crimes like shooting at police or mugging civilians (1 = on [default], 0 = off).")
CreateConVar("tbmg_crim_steal_amount",     "15", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Cash amount a Criminal steals when pickpocketing a player (default $15).", 1, 500)
CreateConVar("tbmg_civ_hotdog_errands",    "1", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Allow civilians to line up at Hot Dog Stands, buy, and eat hot dogs (1 = on [default], 0 = off).")
CreateConVar("tbmg_civ_bitcoin_trades",    "1", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Allow civilians & Rich Civilians to buy/sell Bitcoin at ATMs and phones (1 = on [default], 0 = off).")
CreateConVar("tbmg_rich_civ_million_drop", "1", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Rich Civilians automatically deposit $1,000,000 into killer's bank account on death (1 = on [default], 0 = off).")
CreateConVar("tbmg_civ_report_creatures",  "1", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Allow civilians to report hostile creatures/monsters to MCPD officers (1 = on [default], 0 = off).")
CreateConVar("tbmg_civ_construction_build","1", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Allow Construction Workers to automatically build prop structures (1 = on [default], 0 = off).")
CreateConVar("tbmg_civ_friendly_greetings","1", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Allow friendly civilians to randomly greet nearby players (1 = on [default], 0 = off).")
CreateConVar("tbmg_sketchy_police_aggro",  "1", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "MCPD officers automatically flag Sketchy Gun & Shop Dealers on sight (1 = on [default], 0 = off).")
CreateConVar("tbmg_shops_free",            "0", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Free Sandbox Shopping mode: all Gun & Prop Shop Dealer items cost $0 (0 = off [default], 1 = on).")
CreateConVar("tbmg_c4_alerts_police",      "1", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Detonating C4 explosives alerts nearby MCPD officers (1 = on [default], 0 = off).")

local ALL_CITIZEN_MODELS = {
    "models/humans/group01/male_01.mdl",
    "models/humans/group01/male_02.mdl",
    "models/humans/group01/male_03.mdl",
    "models/humans/group01/male_04.mdl",
    "models/humans/group01/male_05.mdl",
    "models/humans/group01/male_06.mdl",
    "models/humans/group01/male_07.mdl",
    "models/humans/group01/male_08.mdl",
    "models/humans/group01/male_09.mdl",
    "models/humans/group02/male_02.mdl",
    "models/humans/group02/male_04.mdl",
    "models/humans/group02/male_06.mdl",
    "models/humans/group02/male_08.mdl",
    "models/humans/group01/female_01.mdl",
    "models/humans/group01/female_02.mdl",
    "models/humans/group01/female_03.mdl",
    "models/humans/group01/female_04.mdl",
    "models/humans/group01/female_06.mdl",
    "models/humans/group01/female_07.mdl",
    "models/humans/group02/female_01.mdl",
    "models/humans/group02/female_03.mdl",
    "models/humans/group02/female_06.mdl",
}

local ALL_REBEL_MODELS = {
    "models/humans/group03/male_01.mdl",
    "models/humans/group03/male_02.mdl",
    "models/humans/group03/male_03.mdl",
    "models/humans/group03/male_04.mdl",
    "models/humans/group03/male_05.mdl",
    "models/humans/group03/male_06.mdl",
    "models/humans/group03/male_07.mdl",
    "models/humans/group03/male_08.mdl",
    "models/humans/group03/male_09.mdl",
    "models/humans/group03/female_01.mdl",
    "models/humans/group03/female_02.mdl",
    "models/humans/group03/female_03.mdl",
    "models/humans/group03/female_04.mdl",
    "models/humans/group03/female_06.mdl",
    "models/humans/group03/female_07.mdl",
}

local CONFIG = {
    Category = "TbMg's Country Collection",

    AllCitizenModels = ALL_CITIZEN_MODELS,
    AllRebelModels   = ALL_REBEL_MODELS,

    Entries = {
        { key = "tbmg_gun_dealer",            name = "Normal Gun Dealer",               typeId = "gun_dealer",         subCat = "2. Gun Dealers",  models = ALL_CITIZEN_MODELS, health = 120, citizentype = "1", icon = "entities/tbmg_gun_dealer.png" },
        { key = "tbmg_sketchy_gun_dealer",    name = "Sketchy Gun Dealer",              typeId = "sketchy_gun_dealer", subCat = "2. Gun Dealers",  models = ALL_REBEL_MODELS,   health = 140, citizentype = "3", weapon = "weapon_357", icon = "entities/tbmg_sketchy_gun_dealer.png" },
        { key = "tbmg_shop_dealer",           name = "Normal Shop Dealer",              typeId = "shop_normal",        subCat = "2B. Shop Dealers", models = ALL_CITIZEN_MODELS, health = 120, citizentype = "1", icon = "entities/tbmg_shop_dealer.png" },
        { key = "tbmg_computer_shop",         name = "Computer Shop Dealer",            typeId = "shop_computer",      subCat = "2B. Shop Dealers", models = ALL_CITIZEN_MODELS, health = 120, citizentype = "1", icon = "entities/tbmg_computer_shop.png" },
        { key = "tbmg_detonate_shop",         name = "Detonate Shop Dealer",            typeId = "shop_detonate",      subCat = "2B. Shop Dealers", models = ALL_CITIZEN_MODELS, health = 130, citizentype = "1", icon = "entities/tbmg_detonate_shop.png" },
        { key = "tbmg_sketchy_shop",          name = "Sketchy Shop Dealer",             typeId = "shop_sketchy",       subCat = "2B. Shop Dealers", models = ALL_REBEL_MODELS,   health = 140, citizentype = "3", icon = "entities/tbmg_sketchy_shop.png" },
        { key = "tbmg_regular_civilian",      name = "Regular Civilian",                typeId = "regular",            subCat = "3. Civilians",   models = ALL_CITIZEN_MODELS, health = 100, citizentype = "1", icon = "entities/tbmg_regular_civilian.png" },
        { key = "tbmg_rich_civilian",         name = "Rich Civilian",                   typeId = "rich_civilian",      subCat = "3. Civilians",   models = ALL_CITIZEN_MODELS, health = 100, citizentype = "1", icon = "entities/tbmg_rich_civilian.png" },
        { key = "tbmg_construction_worker",   name = "Construction Worker",             typeId = "construction_worker", subCat = "3. Civilians",  models = ALL_CITIZEN_MODELS, health = 115, citizentype = "1", icon = "entities/tbmg_construction_worker.png" },
        { key = "tbmg_sketchy_civilian",      name = "Sketchy Civilian",                typeId = "sketchy_money",      subCat = "3. Civilians",   models = ALL_CITIZEN_MODELS, health = 100, citizentype = "1", icon = "entities/tbmg_sketchy_civilian.png" },
        { key = "tbmg_sketchy_snitch",        name = "Sketchy Snitch",                  typeId = "sketchy_snitch",     subCat = "3. Civilians",   models = ALL_CITIZEN_MODELS, health = 100, citizentype = "1", icon = "entities/tbmg_sketchy_snitch.png" },
        { key = "tbmg_criminal",              name = "Criminal",                        typeId = "criminal",           subCat = "3. Civilians",   models = ALL_REBEL_MODELS,   health = 125, citizentype = "3", icon = "entities/tbmg_criminal.png" },
        { key = "tbmg_rpg_gang",              name = "RPG Gang Member",                 typeId = "rpg_gang",           subCat = "3. Civilians",   models = ALL_REBEL_MODELS,   health = 150, citizentype = "3", weapon = "weapon_rpg", icon = "entities/tbmg_rpg_gang.png" },
        { key = "tbmg_gang_red",   name = "Red Gang Member",   typeId = "gang_red",   subCat = "3B. Gangs", models = ALL_CITIZEN_MODELS, health = 120, citizentype = "1", icon = "entities/tbmg_gang_red.png" },
        { key = "tbmg_gang_green", name = "Green Gang Member", typeId = "gang_green", subCat = "3B. Gangs", models = ALL_CITIZEN_MODELS, health = 120, citizentype = "1", icon = "entities/tbmg_gang_green.png" },
        { key = "tbmg_gang_blue",  name = "Blue Gang Member",  typeId = "gang_blue",  subCat = "3B. Gangs", models = ALL_CITIZEN_MODELS, health = 100, citizentype = "1", icon = "entities/tbmg_gang_blue.png" },
        { key = "tbmg_civilian_car",          name = "Civilian Car",                    typeId = "civilian_car",       subCat = "3C. Civilian Vehicles",   models = ALL_CITIZEN_MODELS, health = 220, citizentype = "1", icon = "entities/tbmg_civilian_car.png" },
        { key = "tbmg_civilian_van",          name = "Civilian Van",                    typeId = "civilian_van",       subCat = "3C. Civilian Vehicles",   models = ALL_CITIZEN_MODELS, health = 280, citizentype = "1", icon = "entities/tbmg_civilian_van.png" },
        { key = "tbmg_armored_truck",         name = "Armored Truck (Non-Commercial)", typeId = "armored_truck",     subCat = "3C. Civilian Vehicles",   models = ALL_CITIZEN_MODELS, health = 1400, citizentype = "1", icon = "entities/tbmg_armored_truck.png" },
        { key = "tbmg_armored_tbmg",         name = "TBMG Bank Truck (Commercial, with guard)", typeId = "armored_tbmg",     subCat = "3C. Civilian Vehicles",   models = ALL_CITIZEN_MODELS, health = 1400, citizentype = "1", icon = "entities/tbmg_armored_tbmg.png" },
        { key = "tbmg_armored_blinks",         name = "Blink's Truck (Commercial, with guard)", typeId = "armored_blinks",     subCat = "3C. Civilian Vehicles",   models = ALL_CITIZEN_MODELS, health = 1400, citizentype = "1", icon = "entities/tbmg_armored_blinks.png" },
        { key = "tbmg_armored_lumis",         name = "Lumis Truck (Commercial, with guard)", typeId = "armored_lumis",     subCat = "3C. Civilian Vehicles",   models = ALL_CITIZEN_MODELS, health = 1400, citizentype = "1", icon = "entities/tbmg_armored_lumis.png" },
        { key = "tbmg_opt_sedan",   name = "Optimized NPC Vehicle: Sedan",        typeId = "opt_sedan",  subCat = "3D. Optimized NPC Vehicles", models = ALL_CITIZEN_MODELS, health = 220, citizentype = "1", icon = "entities/tbmg_civilian_car.png" },
        { key = "tbmg_opt_crown",   name = "Optimized NPC Vehicle: Crown Victoria", typeId = "opt_crown", subCat = "3D. Optimized NPC Vehicles", models = ALL_CITIZEN_MODELS, health = 220, citizentype = "1", icon = "entities/tbmg_crown_civ.png" },
        { key = "tbmg_opt_pickup",  name = "Optimized NPC Vehicle: Pickup",       typeId = "opt_pickup", subCat = "3D. Optimized NPC Vehicles", models = ALL_CITIZEN_MODELS, health = 220, citizentype = "1", icon = "entities/tbmg_f150.png" },
        { key = "tbmg_opt_van",     name = "Optimized NPC Vehicle: Van",          typeId = "opt_van",    subCat = "3D. Optimized NPC Vehicles", models = ALL_CITIZEN_MODELS, health = 280, citizentype = "1", icon = "entities/tbmg_civilian_van.png" },
        { key = "tbmg_security_guard",         name = "Bank Security Guard", typeId = "security_guard",     subCat = "3. Civilians",   models = ALL_CITIZEN_MODELS, health = 160, citizentype = "1", icon = "entities/tbmg_security_guard.png" },
        { key = "tbmg_hotdog_stand",          name = "Hot Dog Stand",                   typeId = "hotdog_stand",       subCat = "3. Civilians",   models = ALL_CITIZEN_MODELS, health = 120, citizentype = "1", icon = "entities/tbmg_hotdog_stand.png" },
        { key = "tbmg_bank_atm",              name = "Bank ATM",                        typeId = "bank_atm",           subCat = "3. Civilians",   models = ALL_CITIZEN_MODELS, health = 500, citizentype = "1", icon = "entities/tbmg_atm.png" },
        { key = "tbmg_truck_driver",          name = "Aggressive Truck Driver",         typeId = "truck_driver",          subCat = "3C. Civilian Vehicles",   models = ALL_CITIZEN_MODELS, health = 900, citizentype = "1", icon = "entities/tbmg_truck_driver.png" },
        { key = "tbmg_truck_driver_peaceful", name = "Peaceful Truck Driver",           typeId = "truck_driver_peaceful", subCat = "3C. Civilian Vehicles",   models = ALL_CITIZEN_MODELS, health = 900, citizentype = "1", icon = "entities/tbmg_truck_driver_peaceful.png" },
        { key = "tbmg_pickup_driver_f150", name = "Pickup Driver (Focus A-250)", typeId = "pickup_f150", subCat = "3C. Civilian Vehicles", models = ALL_CITIZEN_MODELS, health = 220, citizentype = "1", icon = "entities/tbmg_f150.png" },
        { key = "tbmg_pickup_driver_rancher", name = "Pickup Driver (TbMg Rancher)", typeId = "pickup_rancher", subCat = "3C. Civilian Vehicles", models = ALL_CITIZEN_MODELS, health = 220, citizentype = "1", icon = "entities/tbmg_rancher.png" },
        { key = "tbmg_tanker_driver", name = "Fuel Tanker Driver", typeId = "tanker_driver", subCat = "3C. Civilian Vehicles", models = ALL_CITIZEN_MODELS, health = 900, citizentype = "1", icon = "entities/tbmg_tanker.png" },
        { key = "tbmg_mcpd_patrol_cruiser",   name = "MCPD Patrol Cruiser",             typeId = "patrol_cruiser",   subCat = "4B. MCPD Vehicles", models = { "models/police.mdl" }, health = 340, class = "npc_metropolice", icon = "entities/tbmg_mcpd_patrol_cruiser.png" },
        { key = "tbmg_mcpd_crown_vic",        name = "MCPD Crown Vic",                  typeId = "crown_vic",        subCat = "4B. MCPD Vehicles", models = { "models/police.mdl" }, health = 380, class = "npc_metropolice", icon = "entities/tbmg_mcpd_crown_vic.png" },
        { key = "tbmg_mcpd_foot_explorer",    name = "MCPD Foot Explorer",              typeId = "foot_explorer",    subCat = "4B. MCPD Vehicles", models = { "models/police.mdl" }, health = 440, class = "npc_metropolice", icon = "entities/tbmg_mcpd_foot_explorer.png" },
        { key = "tbmg_mcpd_interceptor",      name = "MCPD Street Interceptor",         typeId = "interceptor",      subCat = "4B. MCPD Vehicles", models = { "models/police.mdl" }, health = 350, class = "npc_metropolice", icon = "entities/tbmg_mcpd_interceptor.png" },
        { key = "tbmg_mcpd_pink_interceptor", name = "MCPD Pink Interceptor",           typeId = "pink_interceptor", subCat = "4B. MCPD Vehicles", models = { "models/police.mdl" }, health = 360, class = "npc_metropolice", icon = "entities/tbmg_mcpd_pink_interceptor.png" },
        { key = "tbmg_mcpd_police_van",       name = "MCPD Police Van",                 typeId = "police_van",       subCat = "4B. MCPD Vehicles", models = { "models/police.mdl" }, health = 460, class = "npc_metropolice", icon = "entities/tbmg_mcpd_police_van.png" },
        { key = "tbmg_mcpd_swat_van",         name = "MCPD SWAT Van",                   typeId = "swat_van",         subCat = "4B. MCPD Vehicles", models = { "models/police.mdl" }, health = 620, class = "npc_metropolice", icon = "entities/tbmg_mcpd_swat_van.png" },
        { key = "tbmg_mcpd_semi",             name = "MCPD Police Semi Truck",          typeId = "mcpd_semi",        subCat = "4B. MCPD Vehicles", models = { "models/police.mdl" }, health = 1200, class = "npc_metropolice", icon = "entities/tbmg_mcpd_semi.png" },
        { key = "tbmg_mcpd_parking_car",      name = "MCPD Parking Enforcement",        typeId = "parking_enforce",  subCat = "4B. MCPD Vehicles", models = { "models/police.mdl" }, health = 290, class = "npc_metropolice", icon = "entities/tbmg_mcpd_parking_car.png" },
        { key = "tbmg_mcpd_apc",              name = "MCPD Combine APC",                typeId = "standalone_apc",   subCat = "4B. MCPD Vehicles", models = { "models/police.mdl" }, health = 750, class = "npc_metropolice", icon = "entities/tbmg_mcpd_apc.png" },
        { key = "tbmg_mcpd_chopper",          name = "MCPD Combine Chopper",            typeId = "standalone_chop",  subCat = "4B. MCPD Vehicles", models = { "models/police.mdl" }, health = 1200, class = "npc_metropolice", icon = "entities/tbmg_mcpd_chopper.png" },
        { key = "tbmg_fleeing_suspect_chase", name = "Fleeing Suspect (Vehicle Chase)", typeId = "fleeing_chase",    subCat = "4B. MCPD Vehicles", models = ALL_CITIZEN_MODELS, health = 100, citizentype = "1", icon = "entities/tbmg_fleeing_chase.png" },
    },

    GoodBoyReward = 5,

    -- Licensed Normal Gun Dealer vs. Illegal Sketchy Gun Dealer Shop Catalogs (uses TBMG / MCPD Cash!)
    GunShopItems = {
        normal = {
            { id = "pistol",   name = "9mm Pistol (+54 Rounds)",        price = 250,  kind = "weapon", class = "weapon_pistol",  ammoType = "Pistol",    ammoAmt = 54 },
            { id = "357",      name = ".357 Magnum Revolver (+18)",     price = 650,  kind = "weapon", class = "weapon_357",     ammoType = "357",       ammoAmt = 18 },
            { id = "smg",      name = "MP7 Submachine Gun (+135)",      price = 900,  kind = "weapon", class = "weapon_smg1",    ammoType = "SMG1",      ammoAmt = 135 },
            { id = "shotgun",  name = "SPAS-12 Shotgun (+24 Shells)",   price = 1200, kind = "weapon", class = "weapon_shotgun", ammoType = "Buckshot",  ammoAmt = 24 },
            { id = "medkit",   name = "Full Medkit (+50 HP)",           price = 150,  kind = "health", amount = 50 },
            { id = "battery",  name = "Suit Armor Battery (+30 Armor)", price = 120,  kind = "armor",  amount = 30 },
            { id = "ammo_9mm", name = "Full 9mm Ammo Box (+100)",       price = 100,  kind = "ammo",   ammoType = "Pistol",      ammoAmt = 100 },
        },
        sketchy = {
            { id = "ar2",      name = "AR2 Pulse Rifle (+90 Pulse)",    price = 1600, kind = "weapon", class = "weapon_ar2",      ammoType = "AR2",          ammoAmt = 90 },
            { id = "crossbow", name = "Rebar Crossbow (+10 Bolts)",     price = 1400, kind = "weapon", class = "weapon_crossbow", ammoType = "XBowBolt",     ammoAmt = 10 },
            { id = "rpg",      name = "RPG Rocket Launcher (+4)",       price = 2800, kind = "weapon", class = "weapon_rpg",      ammoType = "RPG_Round",    ammoAmt = 4 },
            { id = "frags",    name = "Frag Grenade Pack (+3 Frags)",   price = 600,  kind = "weapon", class = "weapon_frag",     ammoType = "Grenade",      ammoAmt = 3 },
            { id = "slams",    name = "S.L.A.M. Explosives (+2)",       price = 750,  kind = "weapon", class = "weapon_slam",     ammoType = "slam",         ammoAmt = 2 },
            { id = "full_arm", name = "Stolen SWAT Armor Fill (100%)",  price = 250,  kind = "armor",  amount = 100 },
            { id = "ammo_all", name = "Contraband Heavy Ammo Crate",    price = 450,  kind = "ammo_bundle" },
        },
    },

    -- Prop & Contraband Shop Dealers (Normal General Store / Computer Shop / Detonate-Only Shop / Sketchy Illegal Shop!)
    PropShopMeta = {
        shop_normal = {
            title    = "Normal Shop Dealer — General Store (Sells Everything!)",
            greeting = "Shopkeeper: \"Welcome in! PCs, furniture, tools, snacks — we sell a little bit of everything!\"",
            accent   = Color(34, 108, 158),
            hover    = Color(48, 142, 206),
            header   = Color(135, 220, 255),
        },
        shop_computer = {
            title    = "Computer Shop Dealer — PCs, Keyboards & Tech Hardware",
            greeting = "Tech Clerk: \"Building a dream rig? Grab towers, monitors, keyboards, and full server racks!\"",
            accent   = Color(36, 98, 148),
            hover    = Color(56, 136, 202),
            header   = Color(110, 232, 255),
        },
        shop_detonate = {
            title    = "Detonate Shop Dealer — Explosives & Detonatable Props ONLY!",
            greeting = "Demo Clerk: \"Strictly booms here! Barrels, propane, nitro canisters, mines & C4!\"",
            accent   = Color(172, 82, 24),
            hover    = Color(218, 108, 34),
            header   = Color(255, 198, 92),
        },
        shop_sketchy = {
            title    = "Sketchy Shop Dealer — Illegal Contraband & Criminal Gear",
            greeting = "Sketchy Dealer: \"Keep your voice down... C4, breach kits, stolen armor & wanted erasers. Cash only!\"",
            accent   = Color(138, 34, 38),
            hover    = Color(184, 48, 54),
            header   = Color(255, 130, 130),
        },
    },

    PropShopItems = {
        shop_normal = {
            { id = "gen_pc",        name = "Desktop PC Tower",                   price = 350,  kind = "prop",   model = "models/props_lab/harddrive02.mdl" },
            { id = "gen_monitor",   name = "CRT Computer Monitor",               price = 220,  kind = "prop",   model = "models/props_lab/monitor01a.mdl" },
            { id = "gen_keyboard",  name = "Computer Keyboard",                  price = 65,   kind = "prop",   model = "models/props_c17/computer01_keyboard.mdl" },
            { id = "gen_desk",      name = "Office Desk",                        price = 240,  kind = "prop",   model = "models/props_combine/breendesk.mdl" },
            { id = "gen_chair",     name = "Rolling Office Chair",               price = 110,  kind = "prop",   model = "models/props_c17/chair_office01a.mdl" },
            { id = "gen_tv",        name = "Television Set",                     price = 300,  kind = "prop",   model = "models/props_c17/tv_monitor01.mdl" },
            { id = "gen_couch",     name = "Living Room Couch",                  price = 280,  kind = "prop",   model = "models/props_c17/FurnitureCouch001a.mdl" },
            { id = "gen_vending",   name = "Soda Vending Machine",               price = 450,  kind = "prop",   model = "models/props_interiors/VendingMachineSoda01a.mdl" },
            { id = "gen_cabinet",   name = "Metal Filing Cabinet",               price = 95,   kind = "prop",   model = "models/props_lab/filecabinet02.mdl" },
            { id = "gen_crate",     name = "Wooden Supply Crate",                price = 45,   kind = "prop",   model = "models/props_junk/wood_crate001a.mdl" },
            { id = "gen_radio",     name = "Citizen Radio",                      price = 120,  kind = "prop",   model = "models/props_lab/citizenradio.mdl" },
            { id = "gen_lamp",      name = "Desk Lamp",                          price = 55,   kind = "prop",   model = "models/props_lab/desklamp01.mdl" },
            { id = "gen_cone",      name = "Traffic Cone",                       price = 30,   kind = "prop",   model = "models/props_junk/TrafficCone001a.mdl" },
            { id = "gen_melon",     name = "Fresh Watermelon",                   price = 25,   kind = "prop",   model = "models/props_junk/watermelon01.mdl" },
            { id = "gen_mug",       name = "Coffee Mug",                         price = 15,   kind = "prop",   model = "models/props_junk/garbage_coffeemug001a.mdl" },
            { id = "gen_medkit",    name = "First Aid Medkit (+50 HP)",          price = 150,  kind = "health", amount = 50 },
            { id = "gen_crowbar",   name = "Utility Crowbar Tool",               price = 125,  kind = "weapon", class = "weapon_crowbar" },
        },
        shop_computer = {
            { id = "pc_tower",      name = "Desktop Gaming PC Tower",            price = 450,  kind = "prop",   model = "models/props_lab/harddrive02.mdl" },
            { id = "pc_compact",    name = "Compact Workstation Tower",          price = 320,  kind = "prop",   model = "models/props_lab/harddrive01.mdl" },
            { id = "pc_mon1",       name = "Classic CRT Monitor",                price = 200,  kind = "prop",   model = "models/props_lab/monitor01a.mdl" },
            { id = "pc_mon2",       name = "Dual-Screen Monitor Rig",            price = 280,  kind = "prop",   model = "models/props_lab/monitor02.mdl" },
            { id = "pc_keyboard",   name = "Mechanical Keyboard",                price = 75,   kind = "prop",   model = "models/props_c17/computer01_keyboard.mdl" },
            { id = "pc_servers",    name = "Enterprise Mainframe Server Rack",   price = 1200, kind = "prop",   model = "models/props_lab/servers.mdl" },
            { id = "pc_cart",       name = "Rolling Tech & Oscilloscope Cart",   price = 680,  kind = "prop",   model = "models/props_lab/reciever_cart.mdl" },
            { id = "pc_recv1",      name = "Studio Audio Receiver",              price = 190,  kind = "prop",   model = "models/props_lab/reciever01a.mdl" },
            { id = "pc_recv2",      name = "Mini Signal Processor",              price = 160,  kind = "prop",   model = "models/props_lab/reciever01b.mdl" },
            { id = "pc_secbank",    name = "Security Monitor Console Bank",      price = 850,  kind = "prop",   model = "models/props_lab/securitybank.mdl" },
            { id = "pc_desk",       name = "Executive Computer Desk",            price = 260,  kind = "prop",   model = "models/props_combine/breendesk.mdl" },
            { id = "pc_chair",      name = "Ergonomic Office Chair",             price = 120,  kind = "prop",   model = "models/props_c17/chair_office01a.mdl" },
            { id = "pc_lamp",       name = "LED Desk Lamp",                      price = 55,   kind = "prop",   model = "models/props_lab/desklamp01.mdl" },
            { id = "pc_psu",        name = "Backup Power Supply Box",            price = 140,  kind = "prop",   model = "models/props_lab/powerbox02b.mdl" },
        },
        shop_detonate = {
            { id = "det_barrel",    name = "Red Explosive Oil Barrel",           price = 120,  kind = "prop",   model = "models/props_c17/oildrum001_explosive.mdl" },
            { id = "det_propane",   name = "Pressurized Propane Tank",           price = 160,  kind = "prop",   model = "models/props_junk/propane_tank001a.mdl" },
            { id = "det_gascan",    name = "Explosive Red Gas Can",              price = 95,   kind = "prop",   model = "models/props_junk/gascan001a.mdl" },
            { id = "det_can1",      name = "High-Pressure Fuel Canister",        price = 130,  kind = "prop",   model = "models/props_c17/canister01a.mdl" },
            { id = "det_can2",      name = "Volatile Nitro Canister",            price = 150,  kind = "prop",   model = "models/props_c17/canister02a.mdl" },
            { id = "det_canpro",    name = "Heavy Propane Canister",             price = 210,  kind = "prop",   model = "models/props_c17/canister_propane01a.mdl" },
            { id = "det_c4",        name = "C4 Explosive Charge ([E] to Arm!)",  price = 450,  kind = "entity", class = "ent_tbmg_c4", count = 1 },
            { id = "det_mine",      name = "Combine Proximity Hopper Mine",      price = 320,  kind = "entity", class = "combine_mine", count = 1 },
            { id = "det_slam",      name = "S.L.A.M. Detonator Pack (+3)",       price = 550,  kind = "weapon", class = "weapon_slam", ammoType = "slam", ammoAmt = 3 },
            { id = "det_frag",      name = "Frag Grenade Pack (+3)",             price = 420,  kind = "weapon", class = "weapon_frag", ammoType = "Grenade", ammoAmt = 3 },
        },
        shop_sketchy = {
            { id = "sk_c4",         name = "Plantable C4 Charge ([E] 5s Timer)", price = 500,  kind = "entity", class = "ent_tbmg_c4", count = 1 },
            { id = "sk_c4_3",       name = "Heist Breach C4 Bundle (x3 C4!)",    price = 1350, kind = "entity", class = "ent_tbmg_c4", count = 3 },
            { id = "sk_crowbar",    name = "Burglar's Crowbar",                  price = 100,  kind = "weapon", class = "weapon_crowbar" },
            { id = "sk_slam",       name = "S.L.A.M. Tripmine & Satchels (+4)",  price = 600,  kind = "weapon", class = "weapon_slam", ammoType = "slam", ammoAmt = 4 },
            { id = "sk_frag",       name = "Black-Market Frag Stash (+4)",       price = 550,  kind = "weapon", class = "weapon_frag", ammoType = "Grenade", ammoAmt = 4 },
            { id = "sk_mine",       name = "Stolen Combine Hopper Mine",         price = 300,  kind = "entity", class = "combine_mine", count = 1 },
            { id = "sk_barrel",     name = "Contraband Explosive Barrel",        price = 110,  kind = "prop",   model = "models/props_c17/oildrum001_explosive.mdl" },
            { id = "sk_armor",      name = "Stolen SWAT Kevlar Armor (+100)",    price = 250,  kind = "armor",  amount = 100 },
            { id = "sk_erase_want", name = "Fake ID & Bribe Kit (Clear Wanted!)",price = 2500, kind = "clear_wanted" },
            { id = "sk_briefcase",  name = "Heist Getaway Cash Briefcase Prop",  price = 200,  kind = "prop",   model = "models/props_c17/BriefCase001a.mdl" },
            { id = "sk_burner",     name = "Illegal Hacker Security Console",    price = 650,  kind = "prop",   model = "models/props_lab/securitybank.mdl" },
        },
    },

    VoicePrefix = {
        male   = "vo/npc/male01/",
        female = "vo/npc/female01/",
    },

    VoiceClips = {
        snitch_help   = { "help01.wav", "civilprotection01.wav", "cps01.wav" },
        greet         = { "hi01.wav", "hi02.wav" },
        sketchy_win   = { "fantastic01.wav", "yeah02.wav" },
        sketchy_fail  = { "no01.wav", "ohno.wav" },
        civ_defend    = { "watchout.wav", "startle01.wav", "gethellout.wav" },
        gang_battle   = { "civilprotection01.wav", "cps01.wav", "gethellout.wav", "watchout.wav" },
        -- Classic HL2 citizen banter while waiting in line at the Hot Dog Stand
        -- (includes "Sometimes I dream about cheese", "I could eat a horse", "Joining Civil Protection for a decent meal", etc.)
        hotdog_queue  = {
            "question06.wav", "question09.wav", "question17.wav", "question19.wav",
            "question23.wav", "question27.wav", "question28.wav", "question10.wav",
            "answer05.wav", "answer20.wav", "answer25.wav", "answer32.wav",
            "hi01.wav", "hi02.wav",
        },
    },

    RandomFalseClaims = {
        "Walking too fast in their neighborhood!",
        "Being a public nuisance on their block!",
        "Breathing too loudly near their property!",
        "Running on the sidewalk without a jogging license!",
        "Looking suspiciously at a streetlamp!",
        "Jaywalking without a neighborhood permit!",
        "Loitering with an unlicensed attitude!",
        "Staring too intensely at their groceries!",
        "Disturbing the peace by standing menacingly on the corner!",
        "Refusing to say hello back in their neighborhood!",
    },
}

TBMG_CIVILIANS.Config = CONFIG

TBMG_CIVILIANS.EntryByKey = {}
for _, info in ipairs(CONFIG.Entries) do
    TBMG_CIVILIANS.EntryByKey[info.key] = info
end

-- ============================================================================
-- SPAWNMENU REGISTRATION (Q -> NPCs -> TbMg's Country Collection)
-- ============================================================================

for _, info in ipairs(CONFIG.Entries) do
    local entry = {
        Name         = info.name,
        Class        = info.class or "npc_citizen",
        Model        = info.models, -- Automatically picks a random Male or Female model every spawn!
        Category     = CONFIG.Category,
        SubCategory  = info.subCat or "3. Civilians",
        Health       = info.health,
        IconOverride = info.icon or "entities/tbmg_regular_civilian.png",
        KeyValues    = {
            tbmg_civ_type      = info.typeId,
            tbmg_fleeing_chase = (info.typeId == "fleeing_chase") and "1" or "0",
            tbmg_patrol_cruise = (info.typeId == "patrol_cruiser") and "1" or "0",
            tbmg_spawn_apc     = (info.typeId == "standalone_apc") and "1" or "0",
            tbmg_spawn_chopper = (info.typeId == "standalone_chop") and "1" or "0",
            tbmg_civilian_car  = (info.typeId == "civilian_car") and "1" or "0",
            tbmg_civilian_van  = (info.typeId == "civilian_van") and "1" or "0",
            tbmg_hotdog_stand  = (info.typeId == "hotdog_stand") and "1" or "0",
            tbmg_swat_van      = (info.typeId == "swat_van") and "1" or "0",
            tbmg_truck_driver          = (info.typeId == "truck_driver") and "1" or "0",
            tbmg_truck_driver_peaceful = (info.typeId == "truck_driver_peaceful") and "1" or "0",
            citizentype        = info.citizentype or "1",
        },
    }
    if info.weapon then
        entry.Weapons = { info.weapon }
    end

    list.Set("NPC", info.key, entry)

    if CLIENT then
        language.Add(info.key, info.name)
    end
end

-- Scratch-Built Custom NPCs: "The Furry", "Hostile Furry", & "Angel" (under 6. Furries!)
list.Set("NPC", "tbmg_furry", {
    Name         = "The Furry",
    Class        = "ent_tbmg_furry",
    Category     = CONFIG.Category,
    SubCategory  = "6. Furries",
    OnFloor      = true,
    Offset       = 0,
    Health       = 150,
    IconOverride = "entities/tbmg_furry.png",
})

list.Set("NPC", "tbmg_furry_hostile", {
    Name         = "Hostile Furry",
    Class        = "ent_tbmg_furry_hostile",
    Category     = CONFIG.Category,
    SubCategory  = "6. Furries",
    OnFloor      = true,
    Offset       = 0,
    Health       = 340,
    IconOverride = "entities/tbmg_furry_hostile.png",
})

list.Set("NPC", "tbmg_big_furry", {
    Name         = "The Big Furry",
    Class        = "ent_tbmg_big_furry",
    Category     = CONFIG.Category,
    SubCategory  = "6. Furries",
    OnFloor      = true,
    Offset       = 0,
    Health       = 5000,
    IconOverride = "entities/tbmg_big_furry.png",
})

list.Set("NPC", "tbmg_angel", {
    Name         = "Angel",
    Class        = "ent_tbmg_angel",
    Category     = CONFIG.Category,
    SubCategory  = "6. Furries",
    OnFloor      = true,
    Offset       = 0,
    Health       = 450,
    IconOverride = "entities/tbmg_angel.png",
})

list.Set("NPC", "tbmg_angel_police", {
    Name         = "Angel (MCPD K-9)",
    Class        = "ent_tbmg_angel_police",
    Category     = CONFIG.Category,
    SubCategory  = "6. Furries",
    OnFloor      = true,
    Offset       = 0,
    Health       = 550,
    IconOverride = "entities/tbmg_angel_police.png",
})

list.Set("NPC", "tbmg_civilian_gobbler", {
    Name         = "Civilian Gobbler",
    Class        = "ent_tbmg_civilian_gobbler",
    Category     = CONFIG.Category,
    SubCategory  = "5. Wild Creatures & Anomalies",
    OnFloor      = true,
    Offset       = 0,
    Health       = 500,
    IconOverride = "entities/tbmg_civilian_gobbler.png",
})

-- Hold-C Right-Click Context Menu for The Furry!
properties.Add("tbmg_furry_menu", {
    MenuLabel = "The Furry Options",
    Order     = 510,
    MenuIcon  = "icon16/tbmg_logo.png",

    Filter = function(self, ent, ply)
        if not IsValid(ent) or ent:GetClass() ~= "ent_tbmg_furry" then return false end
        if not gamemode.Call("CanProperty", ply, "tbmg_furry_menu", ent) then return false end
        return true
    end,

    MenuOpen = function(self, option, ent)
        local sub = option:AddSubMenu()
        local function AddCmd(label, cmd, icon)
            local item = sub:AddOption(label, function()
                self:MsgStart()
                    net.WriteEntity(ent)
                    net.WriteString(cmd)
                self:MsgEnd()
            end)
            if icon then item:SetIcon(icon) end
        end

        AddCmd("Call Me a Good Boy!",             "good_boy",    "icon16/heart.png")
        AddCmd(ent:GetIsFollowing() and "Tell To Stay" or "Follow Me!", "toggle_follow", "icon16/user_go.png")
        AddCmd("Trigger Zoomies!",                "zoomies",     "icon16/lightning.png")
        AddCmd("Drop Good Boy Treat",             "drop_treat",  "icon16/coins.png")
        AddCmd("Cycle Fursuit Color Theme",       "cycle_theme", "icon16/palette.png")
    end,

    Action = function() end,

    Receive = function(self, _, ply)
        local ent = net.ReadEntity()
        local cmd = net.ReadString()
        if not self:Filter(ent, ply) then return end

        if cmd == "good_boy" and ent.PraiseGoodBoy then
            ent:PraiseGoodBoy(ply, false)
        elseif cmd == "toggle_follow" and ent.ToggleFollow then
            ent:ToggleFollow(ply)
        elseif cmd == "zoomies" and ent.TriggerZoomies then
            ent:TriggerZoomies(6.5)
        elseif cmd == "drop_treat" and ent.DropGoodBoyTreat then
            ent:DropGoodBoyTreat(ply)
        elseif cmd == "cycle_theme" then
            local nextTheme = (ent:GetFurTheme() % 5) + 1
            ent:SetFurTheme(nextTheme)
            ent:SetHopStart(CurTime())
        end
    end,
})

-- Hold-C Right-Click Context Menu for Angel & Police Angel!
properties.Add("tbmg_angel_menu", {
    MenuLabel = "Angel Companion Options",
    Order     = 511,
    MenuIcon  = "icon16/tbmg_logo.png",

    Filter = function(self, ent, ply)
        if not IsValid(ent) then return false end
        local cls = ent:GetClass()
        if cls ~= "ent_tbmg_angel" and cls ~= "ent_tbmg_angel_police" then return false end
        if not gamemode.Call("CanProperty", ply, "tbmg_angel_menu", ent) then return false end
        return true
    end,

    MenuOpen = function(self, option, ent)
        local sub = option:AddSubMenu()
        local function AddCmd(parentMenu, label, cmd, icon)
            local item = parentMenu:AddOption(label, function()
                self:MsgStart()
                    net.WriteEntity(ent)
                    net.WriteString(cmd)
                self:MsgEnd()
            end)
            if icon then item:SetIcon(icon) end
        end

        local isFollowing = ent.GetIsFollowing and ent:GetIsFollowing() or false
        AddCmd(sub, isFollowing and "Stop Following (Wait Here)" or "Follow Me!", "toggle_follow", "icon16/user_go.png")
        AddCmd(sub, ent:GetIsSitting() and "Stand Up" or "Sit Down",               "toggle_sit",    "icon16/control_pause_blue.png")
        AddCmd(sub, "Teleport Angel To Me",                                         "teleport_me",   "icon16/lightning.png")

        sub:AddSpacer()
        local extraSub, extraParent = sub:AddSubMenu("Extra Features")
        if IsValid(extraParent) then extraParent:SetIcon("icon16/star.png") end
        AddCmd(extraSub, "Pat Him",   "pat_head",   "icon16/heart.png")
        AddCmd(extraSub, "Feed Him",  "feed_angel", "icon16/cake.png")
        AddCmd(extraSub, "Get Eaten", "get_eaten",  "icon16/exclamation.png")
    end,

    Action = function() end,

    Receive = function(self, _, ply)
        local ent = net.ReadEntity()
        local cmd = net.ReadString()
        if not self:Filter(ent, ply) then return end

        if cmd == "pat_head" and ent.StartHeadPat then
            ent:StartHeadPat(ply)
        elseif cmd == "feed_angel" and ent.FeedAngel then
            ent:FeedAngel(50, ply)
        elseif cmd == "get_eaten" and ent.RequestEatOwner then
            ent:RequestEatOwner(ply)
        elseif cmd == "toggle_follow" and ent.ToggleFollow then
            ent:ToggleFollow(ply)
        elseif cmd == "toggle_sit" then
            local nextSit = not ent:GetIsSitting()
            ent:SetIsSitting(nextSit)
            if ent.NotifyOwner then
                ent:NotifyOwner(ply, nextSit and "[Angel] *sits down obediently* I'll wait right here!" or "[Angel] *hops up!* Ready when you are!")
            end
        elseif cmd == "teleport_me" and ent.TeleportToOwner then
            ent:TeleportToOwner(ply)
        end
    end,
})

if CLIENT then
    language.Add("tbmg_furry",             "The Furry")
    language.Add("ent_tbmg_furry",         "The Furry")
    language.Add("tbmg_furry_hostile",        "Hostile Furry")
    language.Add("ent_tbmg_furry_hostile",    "Hostile Furry")
    language.Add("tbmg_big_furry",            "The Big Furry")
    language.Add("ent_tbmg_big_furry",        "The Big Furry")
    language.Add("tbmg_angel",                "Angel")
    language.Add("ent_tbmg_angel",            "Angel")
    language.Add("tbmg_angel_police",         "Angel (MCPD K-9)")
    language.Add("ent_tbmg_angel_police",     "Angel (MCPD K-9)")
    language.Add("tbmg_civilian_gobbler",     "Civilian Gobbler")
    language.Add("ent_tbmg_civilian_gobbler", "Civilian Gobbler")
end
