# Settings Reference

All 153 console variables, taken from the code. Most are also in [Settings and Commands](Settings) menus, where you don't have to type them.

Type the name in the console followed by a value, for example `tbmg_traffic_max 8`.

## Background systems

| Variable | Starts as | What it does |
|---|---|---|
| `tbmg_bg_civ_assist` | `1` | Civilians helping police. Civilians reacting to and helping with arrests. |
| `tbmg_bg_cleanup` | `1` | Cleanup crews. Crews sent to clear wrecks and bodies. |
| `tbmg_bg_detective` | `1` | Detective jobs. Detectives working cases. |
| `tbmg_bg_dot` | `1` | Road crews (DOT). DOT trucks being sent out to jobs, and workers looking for work. |
| `tbmg_bg_emergency` | `1` | Ambulance, fire and coroner dispatch. Emergency services answering things on their own. |
| `tbmg_bg_figures` | `0` | Black figure and task director. The figure's director and the task poll. |
| `tbmg_bg_gear` | `1` | Officer gear visuals. Vests, holsters, slung rifles and riot shields on officers (client drawing). |
| `tbmg_bg_market` | `1` | Bitcoin market. The coin price moving every few seconds. |
| `tbmg_bg_open_carry` | `1` | Open carry walking about. Armed civilians strutting about. |
| `tbmg_bg_parked` | `0` | Parked car suspension. Keeps parked cars sitting on springs; one check per car, every tick. |
| `tbmg_bg_police_chatter` | `0` | Police radio chatter and body reports. Ambient radio calls, and officers scanning for bodies. |
| `tbmg_bg_traffic` | `0` | Ambient traffic. Cars that fill the roads by themselves (also see tbmg_traffic_mode). |
| `tbmg_bg_vehicle_damage` | `1` | Vehicle damage checks. Smoking, fires and wear on every car. |
| `tbmg_bg_wanted` | `1` | Random wanted people. Wanted suspects turning up on their own. |

## Police

| Variable | Starts as | What it does |
|---|---|---|
| `mcpd_after_search_duration` | `45` | Seconds police actively search for you after losing your wanted stars (default 45). |
| `mcpd_after_searches` | `1` | After Searches: police keep patrolling and looking for you after you lose your wanted stars (1 = on [default], 0 = off). |
| `mcpd_allow_manhacks` | `1` | Allow MCPD officers to deploy manhacks during normal policing (Civil War NEVER spawns manhacks; 1 = on [default], 0 = off). |
| `mcpd_civil_war_auto` | `1` | Automatically start a Civil War (Judgment Waiver) when more than 15 wanted individuals exist on the map (1 = on, 0 = off). |
| `mcpd_civil_war_cop_gear` | `1` | MCPD Terminal Only: Civil War officers spawn WITH gear & weapons (1 = WITH gear [default], 0 = WITHOUT gear/items). |
| `mcpd_civil_war_police_cap` | `12` | Maximum active MCPD foot units continuously respawned during a Civil War (4-24, default 12). |
| `mcpd_escape_time_high` | `48` | Seconds out of sight to escape 3-5 wanted stars (default 48). |
| `mcpd_escape_time_low` | `28` | Seconds out of sight to escape 1-2 wanted stars (default 28). |
| `mcpd_escape_time_military` | `75` | Seconds out of sight to escape 6-8 wanted stars (default 75). |
| `mcpd_max_cop_cars` | `2` | Maximum active MCPD cop cars / cruisers / Crown Vics / Foot Explorers / Interceptors allowed to auto-spawn (0 = disabled). |
| `mcpd_max_military_apcs` | `4` | Max simultaneous Custom Combine APCs spawned at 6-8 stars. |
| `mcpd_max_military_choppers` | `8` | Max simultaneous Custom Combine Choppers spawned at 6-8 stars (0 = disabled). |
| `mcpd_max_military_soldiers` | `24` | Max simultaneous Combine Soldiers/Elites spawned at 6-8 stars (replaced relentlessly until death). |
| `mcpd_max_parking_cars` | `1` | Maximum active MCPD Parking Enforcement Cars allowed to auto-spawn (0 = disabled). |
| `mcpd_max_police_semis` | `1` | Maximum active MCPD Police Semi Trucks allowed to auto-spawn (0 = disabled). |
| `mcpd_max_police_vans` | `1` | Maximum active MCPD Police Transport Vans allowed to auto-spawn (0 = disabled). |
| `mcpd_max_reinforcements` | `8` | Maximum total active MCPD officers allowed when spawning reinforcements. |
| `mcpd_max_swat_vans` | `1` | Maximum active MCPD BearCat SWAT Vans allowed to auto-spawn (0 = disabled). |
| `mcpd_max_wanted_stars` | `8` | Maximum wanted stars players/NPCs are allowed to reach (1-8, default 8). |
| `mcpd_officer_payoff_enabled` | `1` | Allow pressing [E] on living MCPD officers to pay off your wanted level while wanted (1 = on [default], 0 = off). |
| `mcpd_police_stop_criminals` | `1` | Police immediately open fire on Criminals caught stealing from players (1 = on [default], 0 = off). |
| `mcpd_random_wanted_max` | `3` | Maximum simultaneous auto-spawned random wanted suspects (1-10, default 3). |
| `mcpd_random_wanted_spawns` | `0` | Automatically spawn random wanted suspects around the map when fewer than cap exist (0 = off [default], 1 = on). |
| `mcpd_reinforcements` | `1` | Enable MCPD reinforcements when a suspect reaches 3+ wanted stars (1 = on, 0 = off). |
| `mcpd_speeding_pullovers` | `1` | Enable random MCPD speeding traffic stops with 15s pull-over countdown (1 = on, 0 = off). |
| `mcpd_stop_bail_seconds` | `50` | Seconds a wanted player must stay stopped before police bail out to shoot (default 50). |
| `mcpd_track_crime_charges` | `1` | Track detailed crime charges for the Prison Guard 'What was my crimes?' rap sheet (1 = on [default], 0 = off). |
| `mcpd_ttt_difficulty` | `medium` | Prison Guard Tic-Tac-Toe AI difficulty: easy, medium, hard, impossible. |
| `tbmg_mcpd_auto_backup` | `0` | Player Police (Default OFF): Automatically radio for MCPD backup when you get shot at while on duty. |
| `tbmg_mcpd_auto_report_bodies` | `0` | Player Police (Default OFF): Automatically report dead bodies you walk near while on duty as an MCPD officer. |
| `tbmg_mcpd_backup_eta` | `15` | Target MCPD backup arrival ETA in seconds (adjusts how far away backup units spawn, default 15). |
| `tbmg_mcpd_ballistic` | `1` | Send the MCPD ballistic shield team after somebody with 5 or more stars (1 = on [default], 0 = off). |
| `tbmg_mcpd_civ_ask_player` | `1` | Player Police (Default ON): Civilians run up to on-duty players asking for assistance with a Yes/No popup. |
| `tbmg_mcpd_civ_help_cops` | `1` | Random chance for a Good Samaritan civilian to pull a gun and help officers fight a criminal ([E] to thank or tip $200). |
| `tbmg_mcpd_civ_side_criminals` | `1` | Random chance for nearby civilians to randomly help a criminal during a shootout and shoot at cops/players. |
| `tbmg_mcpd_civ_traps` | `1` | Player Police (Default ON): Civilians can randomly ambush on-duty officers, lure them with fake reports to rob/shoot them, or offer bribes (Lethal Force Authorized). |
| `tbmg_mcpd_nonlethal_arrest_npcs` | `0` | Try to use non-lethal to arrest NPCs (0 = off [default: shoot first], 1 = on: 1-2 star surrender standoff then Taser / Beanbag then Handcuff arrest). |
| `tbmg_mcpd_nonlethal_arrest_players` | `0` | Try to use non-lethal to arrest Players (0 = off [default: shoot first], 1 = on: 2-star surrender standoff then Taser / Beanbag then 5x [SPACE] resist then Handcuffs then BUSTED then Prison). |
| `tbmg_mcpd_radio_codes` | `0` | Police radio chatter style: 0 = Normal English without codes (default), 1 = Proper Police Radio 10-Codes (e.g. '10-4, I'm 10-8 ready for service'). |
| `tbmg_mcpd_radio_volume` | `40` | MCPD Police Radio voice chatter volume (0% = Off, 40% = Default, 100% = Max). |
| `tbmg_mcpd_roe_punishments` | `1` | The dispatcher will crash out at you for not following your ROE. |
| `tbmg_mcpd_suspect_surrender` | `1` | Wanted criminals & suspects have a chance to raise their hands and surrender ([E] to arrest, lethal force still authorized). |
| `tbmg_sketchy_police_aggro` | `1` | MCPD officers automatically flag Sketchy Gun & Shop Dealers on sight (1 = on [default], 0 = off). |
| `tbmg_swat_always_arrest` | `0` | SWAT use beanbag shotguns and arrest wanted players at any wanted level (0 = off [default], 1 = on). |
| `tbmg_swat_tactics` | `1` | SWAT aim around corners and stack up to breach doors when they know where you are. |

## Creatures

| Variable | Starts as | What it does |
|---|---|---|
| `barnacle_acid_spit` | `1` | Allow Plant Barnacle to spit HL2 Antlion acid at distant targets (1 = on, 0 = off). |
| `barnacle_can_miss` | `1` | Allow Plant Barnacle to miss lunges based on eat chances (1 = on, 0 = off). |
| `barnacle_chew_damage` | `5` | Damage dealt to swallowed players per chew. |
| `barnacle_eat_npcs` | `1` | Allow Plant Barnacle to hunt & eat other NPCs/enemies (1 = on, 0 = off). |
| `barnacle_lock_weapons` | `1` | Confiscate weapons & lock weapon_fists while swallowed (1 = on, 0 = off). |
| `barnacle_npc_explore_stomach` | `1` | Allow swallowed NPCs to walk around and explore inside the stomach (1 = on, 0 = off). |
| `barnacle_punches_escape` | `15` | Internal fists punches required to force a spit-out. |
| `hydra_acid_waves` | `1` | Enable Hydra Boss expanding jump-over circular acid waves when enraged. |
| `hydra_auto_wanted` | `1` | Automatically mark Hydra Boss 2-Star Wanted and trigger Global Emergency Truce. |
| `hydra_boss_health` | `10000` | Hydra Plant Barnacle boss max health (default 10000). |
| `hydra_enrage_enabled` | `1` | Enable Hydra Boss enraged phase (triple acid, no close eating, circular waves). |
| `hydra_enrage_percent` | `50` | Hydra Boss health percentage that triggers Enraged phase (default 50%). |
| `hydra_glowing_eyes` | `1` | Render glowing yellow eyes on all three Hydra Boss heads. |
| `hydra_grab_range` | `540` | Hydra Boss grab and lunge reach in units (default 540). |
| `hydra_npc_digest_damage` | `10` | Rapid NPC digestion damage per tick inside Hydra Boss (players unaffected). |
| `hydra_npc_digest_interval` | `0.45` | Seconds between rapid NPC digestion ticks inside Hydra Boss. |
| `hydra_stomach_capacity` | `90` | Maximum victims Hydra Boss stomach can hold at once (default 90). |
| `hydra_wave_damage` | `18` | Damage dealt by Hydra Boss circular acid waves if not jumped over. |
| `hydra_wave_interval` | `3.5` | Seconds between Hydra Boss circular acid shockwaves. |
| `tbmg_angel_can_eat_player` | `0` | Angel: Allow Angel to eat the player (0 = off [default], 1 = on; linked to hunger & Extra Features then Get Eaten). |
| `tbmg_angel_follow` | `1` | Angel: Allow Angel to follow owner player once told to follow via [E] (1 = on, 0 = off). |
| `tbmg_angel_headpat_cutscene` | `1` | Angel: Enable first-person animated arm/hand head-pat cutscene when looking at Angel's head and pressing [E]. |
| `tbmg_angel_hunger` | `0` | Angel: Enable hunger system (0 = off [default], 1 = on; only exists when Angel can eat the player). |
| `tbmg_angel_mcpd_mode` | `1` | Angel: Automatically wear MCPD vest & leg holster when owner is On Duty and hunt/eat wanted suspects. |
| `tbmg_angel_play_catch` | `1` | Angel: Sprint on all fours to catch thrown props and live frag grenades in his mouth and bring them back. |
| `tbmg_angel_quadruped` | `1` | Angel: Drop onto all fours to sprint fast when catching up, fetching, or hunting suspects (1 = on, 0 = off). |
| `tbmg_angel_teleport` | `1` | Angel: Auto-teleport to owner player when following and left behind or lost (1 = on, 0 = off). |
| `tbmg_black_figure_autospawn` | `1` | Automatically spawn The Black Figure to stalk you from a distance (1 = on [default], 0 = off). |
| `tbmg_black_figure_glitch_chat` | `0` | Allow creepy glitchy red error messages (e.g. ERROR 7) in chat (0 = off [default], 1 = on). |
| `tbmg_global_eating` | `0` | This turns off the ability for all entities to eat the player. (0 = off [default], 1 = on) |
| `tbmg_global_truce_feature` | `0` | Global Feature: Enable Global Emergency Truce uniting all factions against the Hydra Plant Barnacle Boss (0 = off [default], 1 = on). |
| `tbmg_missing_figure_autospawn` | `0` | Automatically spawn The Missing Figure (0 = off [default], 1 = on). |
| `tbmg_show_escape_hints` | `1` | Show orange/red HUD escape & weak-point prompts (Venus Flytrap, Barnacles, Hostile Furry, Ceiling Like Like). (1 = on, 0 = off) |
| `tbmg_the_g_autospawn` | `0` | Automatically spawn The G-Man (0 = off [default, manual spawn only], 1 = on). |

## Civilians, gangs and money

| Variable | Starts as | What it does |
|---|---|---|
| `tbmg_bitcoin_notifications` | `1` | Show Bitcoin (TBMG Coin) civilian whale buy/sell notifications (1 = on [default], 0 = off). |
| `tbmg_bitcoin_uncapped` | `1` | Allow uncapped Bitcoin (TBMG Coin) price growth from whale deposits (1 = uncapped [default], 0 = $1M cap). |
| `tbmg_civ_bitcoin_trades` | `1` | Allow civilians & Rich Civilians to buy/sell Bitcoin at ATMs and phones (1 = on [default], 0 = off). |
| `tbmg_civ_construction_build` | `1` | Allow Construction Workers to automatically build prop structures (1 = on [default], 0 = off). |
| `tbmg_civ_friendly_greetings` | `1` | Allow friendly civilians to randomly greet nearby players (1 = on [default], 0 = off). |
| `tbmg_civ_hotdog_errands` | `1` | Allow civilians to line up at Hot Dog Stands, buy, and eat hot dogs (1 = on [default], 0 = off). |
| `tbmg_civ_open_carry` | `1` | Civilians now and then pull out a gun and open carry it around the area. It is legal and they never fire it (1 = on [default], 0 = off). |
| `tbmg_civ_random_call_cops` | `0` | Rare 5% chance civilians randomly call MCPD on you for silly neighborhood accusations (0 = off [default], 1 = on). |
| `tbmg_civ_report_assault` | `1` | Civilians report witnessed civilian assaults (1 = on [default], 0 = off). |
| `tbmg_civ_report_civ_murder` | `1` | Civilians report witnessed civilian murders (1 = on [default], 0 = off). |
| `tbmg_civ_report_cop_murder` | `1` | Civilians report witnessed MCPD officer murders (1 = on [default], 0 = off). |
| `tbmg_civ_report_creatures` | `1` | Allow civilians to report hostile creatures/monsters to MCPD officers (1 = on [default], 0 = off). |
| `tbmg_civ_report_gunfire` | `0` | Civilians report witnessed gunshots / firing a weapon (0 = off [default], 1 = on). |
| `tbmg_civ_witness_reports` | `1` | Master switch: civilians report real witnessed crimes to MCPD officers (1 = on [default], 0 = off). |
| `tbmg_crim_random_crimes` | `1` | Allow Criminals to commit random crimes like shooting at police or mugging civilians (1 = on [default], 0 = off). |
| `tbmg_crim_rob_players` | `1` | Allow Criminals to sneak behind and rob/pickpocket players (1 = on [default], 0 = off). |
| `tbmg_crim_steal_amount` | `15` | Cash amount a Criminal steals when pickpocketing a player (default $15). |
| `tbmg_gang_red_shootouts` | `1` | The Red Gang sometimes starts shootouts with the MCPD or the Green Gang for no reason (1 = on [default], 0 = off). |
| `tbmg_max_pocket_cash` | `999999` | Maximum cash a player can hold in their physical pocket when pocket limit is ON (default $999,999; deposit extra via TBMG-Transfers at a Bank ATM!). |
| `tbmg_npc_ammo_drops` | `1` | Killed NPCs drop weapons and ammunition pickups on death (1 = ON [default], 0 = OFF). |
| `tbmg_npc_cash_drops` | `1` | Killed NPCs have a random chance to drop floating spinning green cash bricks (1 = ON [default], 0 = OFF). |
| `tbmg_pocket_cash_limit_enabled` | `1` | Enable physical pocket cash limit (1 = ON [default, capped by tbmg_max_pocket_cash], 0 = OFF [unlimited cash in physical pockets]). |
| `tbmg_rich_civ_million_drop` | `1` | Rich Civilians automatically deposit $1,000,000 into killer's bank account on death (1 = on [default], 0 = off). |
| `tbmg_shops_free` | `0` | Free Sandbox Shopping mode: all Gun & Prop Shop Dealer items cost $0 (0 = off [default], 1 = on). |

## Traffic and roads

| Variable | Starts as | What it does |
|---|---|---|
| `tbmg_autopilot_traffic_lights` | `1` | Enable AI vehicles stopping at detected red traffic lights and auto-learning fake static lights (1 = on [default], 0 = off). |
| `tbmg_headlight_dark` | `0.06` | TBMG vehicles switch their headlights on when the light around them is under this (0 = never) |
| `tbmg_hud_compact` | `0` | TBMG speedometer: 1 = small version |
| `tbmg_roads_auto` | `1` | TBMG cars find the map's roads by themselves (1 = on, 0 = off). |
| `tbmg_signals` | `1` | TBMG traffic lights (0 = off, 1 = on TbMg maps, 2 = on every map with roads). |
| `tbmg_speed_kmh` | `1` | TBMG speed and distance: 1 = kilometers, 0 = miles |
| `tbmg_traffic_max` | `6` | Maximum active Global Traffic vehicles on the map (2-14). |
| `tbmg_traffic_mode` | `off` | Global Traffic mode: off, both (Police & Civilians), civilians (Civilians Only), or police (Police Only). Works best on Big City. |
| `tbmg_traffic_trucks` | `1` | Allow TBMG Truck Driver semis (with killable drivers) in Global Traffic (1 = on, 0 = off). |
| `tbmg_traffic_vans` | `1` | Allow Civilian Vans in Global Traffic (1 = on, 0 = off). |

## Emergency services and road crews

| Variable | Starts as | What it does |
|---|---|---|
| `tbmg_coroner_enabled` | `1` | Auto-dispatch The Coroner MCPD Van when EMS cannot save a casualty (1 = on [default], 0 = off). |
| `tbmg_coroner_max_vans` | `2` | Maximum active auto-dispatched MCPD Coroner Vans (0-6, default 2). |
| `tbmg_detective_enabled` | `1` | A detective investigates dead bodies before The Coroner is called (1 = on [default], 0 = off). |
| `tbmg_dot_cleanup` | `1` | DOT trucks haul away destroyed vehicles (1 = on [default], 0 = off). |
| `tbmg_dot_drag_big` | `1` | The DOT heavy wrecker drags away big road props (1 = on [default], 0 = off). |
| `tbmg_dot_drag_size` | `90` | A prop longer than this counts as big (60-400, 90 is about person height). |
| `tbmg_dot_drag_wild` | `0` | Wild mode: the wrecker drags EVERY road prop through the city, glitching, then it vanishes (0 = off [default]). |
| `tbmg_dot_litter` | `1` | DOT crews clear away props players leave on the road (1 = on [default], 0 = off). |
| `tbmg_dot_litter_wait` | `12` | Seconds a prop lies on the road before DOT is called (5-120). |
| `tbmg_ems_enabled` | `1` | Enable Witness then MCPD then EMS Ambulance body dispatch & movable dead NPC ragdolls (1 = on [default], 0 = off). |
| `tbmg_ems_keep_ragdoll_time` | `120` | Seconds to keep dead humanoid ragdolls before auto-cleanup (20-300, default 120). |
| `tbmg_ems_max_ambulances` | `2` | Maximum active auto-dispatched EMS Ambulances (0-6, default 2). |
| `tbmg_ems_revive_chance` | `0.18` | Chance (0.0-1.0, default 0.18 = 18%) that EMS Paramedics successfully revive a dead body. |
| `tbmg_fire_dispatch_enabled` | `1` | Auto-dispatch Fire Trucks & Firefighters to extinguish active fires (1 = on [default], 0 = off). |
| `tbmg_fire_max_trucks` | `2` | Maximum active auto-dispatched Fire Trucks (0-6, default 2). |

## Messages, captions and other

| Variable | Starts as | What it does |
|---|---|---|
| `tbmg_all_notifications` | `1` | Master switch for ALL TBMG chat & alert notifications (1 = on [default], 0 = off). |
| `tbmg_auto_give_surrender` | `1` | Auto-give the Surrender weapon to all players on spawn so they can raise their hands to make MCPD cease fire (1 = on [default], 0 = off). |
| `tbmg_c4_alerts_police` | `1` | Detonating C4 explosives alerts nearby MCPD officers (1 = on [default], 0 = off). |
| `tbmg_captions_creatures` | `1` | Show Closed Captions for creature & vehicle sound effects only, never chat (1 = on [default], 0 = off). |
| `tbmg_captions_dialogue` | `1` | Show Closed Captions for spoken NPC audio/voice lines only, never chat (1 = on [default], 0 = off). |
| `tbmg_captions_guns` | `1` | Show Closed Captions for gunfire, reloads and weapon gear (1 = on [default], 0 = off). |
| `tbmg_chat_admin` | `1` | Show settings/cleanup confirmation messages in Chat (1 = on [default], 0 = off). |
| `tbmg_chat_events` | `0` | Show gameplay event & police status messages in Chat (0 = off [default], 1 = on). |
| `tbmg_chat_guides` | `0` | Show gameplay guides, controls, and escape tips in Chat (0 = off [default], 1 = on). |
| `tbmg_chat_money` | `1` | Show money gains, purchases, fines, and rewards in Chat (1 = on [default], 0 = off). |
| `tbmg_show_guides` | `0` | Alias for gameplay guides in Chat (0 = off [default], 1 = on). |
