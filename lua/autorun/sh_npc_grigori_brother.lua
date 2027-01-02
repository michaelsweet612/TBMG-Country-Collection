--[[===========================================================================
    npc_grigori_brother — Shared Configuration & Spawnmenu Registration
    ---------------------------------------------------------------------------
    Part of "TbMg's Country Collection".
    Completely separate custom alternate NPC based on npc_monk.
    Does NOT overwrite or alter stock Father Grigori (npc_monk).

    EDITING GUIDE:
      - Change `Model` below to swap to a custom model later.
      - Toggle `TopHatEnabled` or change `TopHatModel` for his avatar's top hat.
      - Edit any `.wav` filename or closed-caption line in `VoiceLines` below.
      - Each voice entry supports:
          * `captions = { { delay = 0, duration = 4.5, text = "..." }, ... }`
          * OR a simple single `caption = "..."` string (auto-uses `duration`).
          * `lipsync = "..."` (10 Hz amplitude digits 0-9 driving facial flexes).
===========================================================================--]]

if SERVER then AddCSLuaFile() end

NPC_GRIGORI_BROTHER = NPC_GRIGORI_BROTHER or {}

-- ============================================================================
-- MASTER CONFIGURATION TABLE
-- ============================================================================
local CONFIG = {
    -- Official internal keys, Spawnmenu category, and clean in-game / killfeed names
    Category        = "TbMg's Country Collection",
    OfficialName    = "npc_grigori_brother",
    DisplayName     = "Father Brother Friendly",
    FriendlyName    = "Father Brother Friendly",
    HostileClassKey = "npc_grigori_brother_hostile",
    HostileName     = "Father Brother Hostile",

    -- Join-game chat message
    JoinMessage = "Your TbMg's Country Collection is installed! Enjoy our add-on!",

    -- Swap this single path later if you make a custom model
    Model = "models/monk.mdl",

    -- Avatar Top Hat (built-in Garry's Mod model — zero external addons required)
    TopHatEnabled = true,
    TopHatModel   = "models/player/items/humans/top_hat.mdl",

    -- Dance model & animations (built-in GMod Father Grigori playermodel with dance taunts)
    DanceModel = "models/player/monk.mdl",
    DanceSequences = {
        "taunt_dance",
        "taunt_muscle",
        "taunt_robot",
        "taunt_cheer",
    },

    -- Personal Weapon Inventory & Multi-Weapon Loadout
    -- Starts with SPAS-12, 9mm Pistol, .357 Revolver, and on-demand Gunship/Heavy RPG.
    -- Also picks up dropped or player-given weapons (AR2, SMG, Crossbow, Annabelle, etc.) into inventory!
    PrimaryWeapon        = "weapon_shotgun",
    SecondaryWeapon      = "weapon_pistol",
    RevolverWeapon       = "weapon_357",
    HeavyWeapon          = "weapon_rpg",
    DefaultWeapon        = "weapon_shotgun",
    PistolSwitchDist     = 1000, -- Switch to .357 Revolver / 9mm Pistol (or collected long-range gun) beyond this
    ShotgunSwitchDist    = 750,  -- Switch back to SPAS-12 shotgun when enemy closes within this
    WeaponSwapDuration   = 0.65, -- Real Metro Police drawpistol animation transition duration (seconds)
    WeaponSwapCooldown   = 3.2,  -- Minimum seconds between weapon swaps
    RPGFireCooldown      = 3.6,  -- Seconds between launched rockets against Gunships/Helicopters/Striders
    GroundPickupRadius   = 260,  -- Distance to scan & pick up dropped NPC-usable weapons into inventory

    -- Close-range SPAS-12 double-blast (enhanced Father Grigori close-quarters punch)
    DoubleBlastDist     = 450,   -- Fire double-blast when enemy is within this distance
    DoubleBlastCooldown = 1.6,   -- Cooldown between close-range double-blasts

    -- Combine Grenade Throwing (uses real Combine Soldier grenThrow animation)
    GrenadeThrowEnabled    = true,
    GrenadeThrowMinEnemies = 2,     -- Throw a frag grenade when 2+ enemies are clustered in front
    GrenadeThrowMinDist    = 300,   -- Minimum distance to toss a grenade safely
    GrenadeThrowMaxDist    = 1050,  -- Maximum grenade throw distance
    GrenadeThrowCooldown   = 14.0,  -- Seconds between grenade throws

    -- 10x Enhanced Threat Scanning, Auto-Patrol, Wall-Corner Pursuit, & Wall-Licking
    ThreatScanInterval  = 0.40,  -- Fast 360-degree threat scan interval (seconds)
    ThreatScanRadius    = 2600,  -- Extended sight & awareness radius (units)
    WallPursuitMaxDist  = 1500,  -- Max distance to actively push around walls after spotted threats
    WallPursuitDuration = 12.0,  -- Seconds to keep pursuing a threat that ducked behind cover
    WallLickDetectDist  = 150,   -- Distance to detect a nearby wall for monologue_5 licking routine
    PatrolEnabled       = true,  -- Automatically patrol & scan area when idle (independent / hostile)
    PatrolInterval      = 7.5,   -- Seconds between idle patrol waypoints
    PatrolRadius        = 420,   -- Idle patrol wander radius around anchor position

    -- Sound subfolder relative to sound/
    SoundFolder = "npc_grigori_brother/",

    -- Closed Caption appearance (native gui.AddCaption markup)
    CaptionSpeaker = "Father's Brother",
    CaptionColor   = "255,220,130", -- Warm gold text in GMod's closed-caption box
    CaptionRadius  = 1100,          -- Proximity range (units) so captions stay local instead of cross-map

    -- Audio playback settings (80 dB = natural spatial shout/speech proximity, NOT audible across the whole map!)
    VoiceSoundLevel = 80,
    VoicePitch      = 100,
    VoiceVolume     = 1.0,

    -- Prompt & E-Key Command Menu Settings
    SpawnPromptText  = "Father's Brother is asking if he can follow you and help you.",
    AllowUseMenu     = true, -- Pressing E opens the "Make this NPC do..." command menu
    NoticePlayerDist = 175,  -- How close (units) player must stand next to him to trigger notice prompt
    NoticePlayerTime = 60.0, -- Exact 1 minute of standing next to him before he turns around & asks

    -- Categories considered General Non-Grenade "Dangerous Things" (fire, fast incoming objects)
    -- Kept strictly separate from grenade_danger, explosive_danger, and bullet_under_fire!
    DangerCategories = {
        "fire_danger",
    },

    -- Snappy, Non-Overlapping Cooldowns (seconds)
    GlobalMinLineGap           = 1.0,   -- Minimum pause between non-critical lines so speech never overlaps
    PerClipCooldown            = 75.0,  -- Prevents repeating the exact same clip back-to-back
    BetrayalHitThreshold       = 10,    -- Rounds from a player before Friendly brother permanently turns hostile ONLY to that player
    PlayerShotSequenceCooldown = 600.0, -- 10-minute cooldown for the player-shot explanation line
    PlayerShotMadCooldown      = 7.0,   -- Snappy warning cooldown when player shoots him (shots 1-9)
    HorribleAimCooldown        = 14.0,  -- Cooldown for roasting player's horrible accuracy
    PointingGunCooldown        = 12.0,  -- Cooldown for warning player not to aim a gun at him
    CatchingUpCooldown         = 16.0,  -- Cooldown for "Wait for me, Gordon! Slow down!" when sprinting to catch up
    InjuryCooldown             = 7.5,   -- Snappy hitgroup injury reactions (head/hand/leg/general)
    UnknownBulletCooldown      = 10.0,  -- Cooldown for unknown shooter bullet reaction
    GroundBulletCooldown       = 10.0,  -- Cooldown for bullet hitting ground right next to him
    UnderFireCooldown          = 16.0,  -- Cooldown for active firefight bullet reactions
    PainCooldown               = 10.0,  -- Cooldown for general combat hit reaction
    HazardCooldown             = 8.5,   -- Cooldown for fire / incoming danger reactions
    GrenadeCooldown            = 6.5,   -- Cooldown for live grenade warning
    GrenadeAftermathDelay      = 1.2,   -- Seconds after grenade explodes to speak aftermath line
    ReloadReminderCooldown     = 35.0,  -- Cooldown for reminding player to reload
    NpcRespondCooldown         = 18.0,  -- Cooldown for snapping back when another NPC talks
    PostCombatDelay            = 5.0,   -- Quiet seconds after combat ends before relief/escape line
    PostCombatCooldown         = 45.0,  -- Cooldown for post-combat relief / Combine escape lines
    StuckSpeakCooldown         = 28.0,  -- Cooldown for asking player for help when stuck
    ImpatientMinIdleTime       = 30.0,  -- Seconds player stands still before he gets impatient
    ImpatientCooldown          = 35.0,  -- Cooldown between impatient lines
    PlayerMissingDelay         = 35.0,  -- Seconds out of sight before wondering where player is
    PlayerLongAbsenceDelay     = 75.0,  -- Seconds out of sight for "Where have you been" reunion

    -- Monologuing (Primary idle behavior) & Short-Term NPC Memory (2-3 minutes)
    MemoryScanInterval  = 2.0,  -- Seconds between nearby NPC sight scans
    MemoryScanRadius    = 1400, -- Max sight distance to record NPCs
    MemoryDuration      = 180,  -- Remember seen NPCs for 180 seconds (3 minutes)
    BanterMinInterval   = 18.0, -- Minimum seconds between idle monologues / memory jokes
    BanterMaxInterval   = 34.0, -- Maximum seconds between idle monologues / memory jokes
    CombatTauntCooldown = 20.0, -- Cooldown between combat taunts / hostile jokes

    -- Bullet Detection Distances (Source units)
    BulletImpactRadius = 220,  -- Bullet hit near him
    BulletWhizRadius   = 125,  -- Bullet passing close to him
    ShooterFOVCos      = 0.25, -- Dot product threshold (~75 deg half-angle) to count as "seen"

    -- Permanent Follower Tuning
    FollowTickInterval   = 0.55, -- Follower logic update interval
    FollowWalkDist       = 190,  -- Start walking closer beyond this distance
    FollowRunDist        = 380,  -- Start running to catch up beyond this distance
    FollowCombatPullDist = 1600, -- Pull out of combat if player gets this far away
    FollowCatchupDist    = 2200, -- Smoothly relocate near player if separated beyond this distance
    StuckSpeakSeconds    = 5.0,  -- Seconds stuck before asking player for help
    StuckRelocateSeconds = 13.0, -- Seconds still stuck before smooth catch-up relocation

    -- ========================================================================
    -- VOICE LINES, CLOSED CAPTIONS, & LIP-SYNC ENVELOPES (ALL 66 CLIPS)
    -- Every .wav file inside sound/npc_grigori_brother/ is listed below.
    -- ========================================================================
    VoiceLines = {
        -- 1. Spawn / Follow Question Prompt
        spawn_prompt = {
            {
                file = "wants_help_question.wav",
                lipsync = "000000499999750310000597658666464332010000001696641332200000155400006278868585026549669414012111000000896989999976774776015629988867272031444000000576856887939878773420000000000003754100000000000256331000000000000000000000000000000000000000000000000000000000000000000000000000000000000",
                duration = 28.49,
                captions = {
                    { delay = 0.0,  duration = 5.5, text = "Yes! You've decided to come closer. I needed you for something." },
                    { delay = 5.5,  duration = 5.0, text = "Well, I kinda need to ask you a question, player." },
                    { delay = 10.5, duration = 6.5, text = "Since you're the only one around here, I really have a question for you, and I've been thinking about it for a long time." },
                    { delay = 17.5, duration = 5.5, text = "So... can I help you?" },
                },
            },
        },

        -- 2. Follow Accepted (Player clicks YES / FOLLOW ME NOW)
        follow_accepted = {
            {
                file = "accepting_help.wav",
                lipsync = "000000029975689539987777687937622696559596205638410000000000000266200000000000000000069798463100000",
                duration = 9.85,
                captions = {
                    { delay = 0.0, duration = 5.5, text = "Ah, great! You decided for me to help you! Well, don't worry, I'll follow you." },
                    { delay = 5.5, duration = 4.3, text = "Come on, let's go! Lead the way, Gordon." },
                },
            },
        },

        -- 3. Follow Declined (Player clicks NO)
        follow_declined = {
            {
                file = "refuse_help.wav",
                lipsync = "00000165554220020645210000099887856674003321022100000005700001533000000483300684100000000000000000000000077672884784079868977599655210000000036687665440510058897726654110000891899889887643201004987987362523300655000007764434000000897987735430000000352542001984412200001699998637049687858861003405565333300000000000000616666503501000000000",
                duration = 33.78,
                captions = {
                    { delay = 0.0,  duration = 5.0, text = "Ah... I see, Gordon. So you decided not for me to come with you." },
                    { delay = 5.0,  duration = 4.5, text = "Well, don't worry. It's okay, I understand." },
                    { delay = 9.5,  duration = 7.0, text = "It's a complicated situation you're in. Makes sense why you wouldn't want me—you probably want me still alive." },
                    { delay = 16.5, duration = 9.5, text = "Well, come to me, Gordon, when you need me. I'll be around here somewhere, just roaming around, waiting for you to come back, my friend." },
                    { delay = 26.0, duration = 7.5, text = "And while you're at it, go find my brother! I need him! That son of a bitch!" },
                },
            },
        },

        -- 4. Idle Monologues (Primary Idle Activity When Nothing Is Happening — 10 Clips)
        monologue = {
            {
                file = "monologue_1.wav",
                lipsync = "0003456556554546662104465232120000121000000000057977472667995987749855343200002453555000767798967668765848780122453676778785489688593764212300000018860007267749740065799986321000000000047778775654521000379457987927874076764757397000000889650084967956750423420000036410000000000000189309999878630000000000000002000000",
                duration = 31.56,
                captions = {
                    { delay = 0.0,  duration = 5.0, text = "The rise of the times where I just... talk." },
                    { delay = 5.0,  duration = 5.5, text = "I remember Dr. Evil McGee was an evil villain, and he said: Hehehehe!" },
                    { delay = 10.5, duration = 5.5, text = "'It's time to shoot innocent people for no reason!' Well, that's what he said—but you know what I say?" },
                    { delay = 16.0, duration = 7.5, text = "I don't believe in doing that. Unless the evil version of me probably decided would do it." },
                    { delay = 23.5, duration = 7.5, text = "To-dood! That's a word, totally—figured that out right now. Good boy." },
                },
            },
            {
                file = "monologue_2.wav",
                lipsync = "000025443043327950002764200575044201000000023422650059997499999959759589657685000007898637468960647878714637770000028928959788654549699896764598588888653588598750100000000000000000000178978452200000000000000797403323730000000000000000000000000017764000000000000004643000000000000000000000000000000",
                duration = 29.66,
                captions = {
                    { delay = 0.0,  duration = 5.0, text = "Ah, Mr. Freeman... I love him. I'm actually romantically in a relationship with him right currently." },
                    { delay = 5.0,  duration = 8.0, text = "Secretly, I kind of want to kiss him and make out in bed with him. Like I'm being very honest, I'm not gonna lie, I kinda really like him." },
                    { delay = 13.0, duration = 6.5, text = "...But now that I think about it..." },
                    { delay = 19.5, duration = 9.5, text = "Ew, that's gross, man! That's kinda gross, man. I'm gonna move on." },
                },
            },
            {
                file = "monologue_3.wav",
                lipsync = "00000079876651100554627471548896996432340000007556640004967880673892768996752100000000000000000000000000000",
                duration = 10.67,
                captions = {
                    { delay = 0.0, duration = 5.0, text = "Hmm... I wish I could kiss the player and own him personally." },
                    { delay = 5.0, duration = 5.5, text = "But those are bad thoughts and I should probably move on from that." },
                },
            },
            {
                file = "monologue_4.wav",
                lipsync = "00000000000445620005996076627885664011000000387217579687897571420000000000000299765627174332330000008898789995578745444546878634622000000000000000633200000000000000006686999858516301775531000000000",
                duration = 19.65,
                captions = {
                    { delay = 0.0,  duration = 7.0, text = "You know, I always think the player is a good boy. Don't ask questions, but I always did think that." },
                    { delay = 7.0,  duration = 7.0, text = "You know, if I could personally own him, we would have a romantic relationship with him currently at this current second." },
                    { delay = 14.0, duration = 5.5, text = "But no... he's gotta be a little bitch sometimes." },
                },
            },
            {
                file = "monologue_5.wav",
                lipsync = "0000000000000000069889994979978697998253020010000078787500003232412110000000300007987654201000100100053625765100015257576975035698838578763440200000000000004023555300000007976500420010000000000000000070788977793798317766431000000000000",
                duration = 23.41,
                captions = {
                    { delay = 0.0,  duration = 5.5, text = "Hmm, I wonder what these walls taste like. Let me try it out..." },
                    { delay = 5.5,  duration = 4.5, text = "*licks wall* Hmm..." },
                    { delay = 10.0, duration = 9.0, text = "They taste horrible! Absolutely horrible! They taste like dry depression and sad lives being killed." },
                    { delay = 19.0, duration = 4.4, text = "Well, time to move on to the next wall for no reason!" },
                },
            },
            {
                file = "monologue_6.wav",
                lipsync = "00000000000065442324044442200000000017897902093891989899898384727899783972668967483727139764131300000864757620029997976757677776700476979668640100000000000000698848874644774544300343211000000000",
                duration = 19.31,
                captions = {
                    { delay = 0.0,  duration = 6.5, text = "Hmm, I just thought about something. I wonder what would one bullet take to kill one person..." },
                    { delay = 6.5,  duration = 8.5, text = "...but would the bullet also kill another person with the same bullet, and would it have the capability of the 400-caliber bullet?" },
                    { delay = 15.0, duration = 4.3, text = "You know what, I'm being stupid. I don't know what I'm fucking doing." },
                },
            },
            {
                file = "monologue_7.wav",
                lipsync = "000000042602555500003344100000077788474300000000000000000000000799964662122000000077519987352000000000000004564100000000000000000000000000084000976771089850057788345300000069699970799501487388986537847748998775524320200000084874874540000000000",
                duration = 24.28,
                captions = {
                    { delay = 0.0,  duration = 6.5, text = "I just thought about reloading. But why did I think about that? Maybe I'm just being stupid..." },
                    { delay = 6.5,  duration = 7.0, text = "But maybe... but maybe..." },
                    { delay = 13.5, duration = 4.0, text = "Wait—wait a second, hold up! WE'RE BEING ATTACKED!" },
                    { delay = 17.5, duration = 6.7, text = "Wait, no—I'm just thinking about the skibidi toilet dream that I had like two hours ago. I'm being stupid, I guess." },
                },
            },
            {
                file = "monologue_8.wav",
                lipsync = "00000007675976530000001596978385873567820047897505769606622000000000000006956778305200000",
                duration = 8.88,
                captions = {
                    { delay = 0.0, duration = 8.88, text = "I just realized that there's an opening in front of me, and I just breathed it in. It must taste weird, does it?" },
                },
            },
            {
                file = "monologue_9.wav",
                lipsync = "010004783676055650007768576884006461710007950029997978717997857066565020000000000057789767868596999402899988866252100000177386389677458876735414514200000000000000007875667855587666600047466311000000000",
                duration = 20.02,
                captions = {
                    { delay = 0.0,  duration = 4.5, text = "I looked around for you—there's no enemies, we're good." },
                    { delay = 4.5,  duration = 6.5, text = "The room on your left and right are probably fine, but I don't know about this open field, man—I've been worried about it ever since." },
                    { delay = 11.0, duration = 4.5, text = "And I still dream about that cheese we had last night." },
                    { delay = 15.5, duration = 4.5, text = "And I'm not talking about my freaking brother—I absolutely despise him." },
                },
            },
            {
                file = "monologue_10.wav",
                lipsync = "00000000000002065562585301699988456764004777867656797699378862200000000000000000200",
                duration = 8.22,
                captions = {
                    { delay = 0.0, duration = 8.22, text = "The air is clean, the water is blue... I wonder what we can do with the green water." },
                },
            },
        },

        -- 5. Seeing or Remembering Stock Father Grigori (npc_monk)
        react_monk = {
            {
                file = "react_monk_1.wav",
                lipsync = "00000000048763101000000000095385410122000000038995000493667663100369889681898464705231230000036895376229767657673630000000000000006989949959779546469433300000000002243554426585879810552003310000000000000",
                duration = 20.25,
                captions = {
                    { delay = 0.0,  duration = 5.0, text = "Ah, Mr. Freeman! My brother over here... um, he's kinda nice." },
                    { delay = 5.0,  duration = 5.0, text = "He doesn't talk that much—he talks repeatedly, constantly." },
                    { delay = 10.0, duration = 4.0, text = "Why the hell did you put me with this man?" },
                    { delay = 14.0, duration = 6.2, text = "You know, I moved away from this man for a specific reason. And I still don't understand why you put me next to him." },
                },
            },
            {
                file = "react_monk_2.wav",
                lipsync = "0000006779595765446600000576535799704312220000001699399696200000000000008678468998527848961301000000000178888379981364764100000000000000000996998758410357546878978676534210000000000000000405300000543104300120000000000006887673421000000000",
                duration = 23.79,
                captions = {
                    { delay = 0.0,  duration = 6.0, text = "This is supposed to be my brother? Ah, hell, fuck him! Jeez, he's weird." },
                    { delay = 6.0,  duration = 6.5, text = "You could've put me anywhere else and you gotta put me with this guy? Something wrong with you, man, something wrong with you." },
                    { delay = 12.5, duration = 6.0, text = "I'm gonna crash out at you in bed personally..." },
                    { delay = 18.5, duration = 5.3, text = "...and touch the guts personally. Hehehe!" },
                },
            },
        },

        -- 6. Specific NPC Reactions (Metro Police, Barnacle, Civilian, Zombies, NPC Reply)
        react_metrocop = {
            {
                file = "react_metrocop.wav",
                lipsync = "0000000000000009946555466000088866668489799014837944554300001012000",
                duration = 6.70,
                captions = {
                    { delay = 0.0, duration = 6.70, text = "MCPD! We gotta get the heck out of here! They're coming for us!" },
                },
            },
        },

        react_gunship = {
            {
                file = "react_gunship.wav",
                lipsync = "0035364787675530000684853185198997998825310000",
                duration = 4.50,
                captions = {
                    { delay = 0.0, duration = 4.50, text = "It's a gunship! Get the fuck down, everyone!" },
                },
            },
        },

        react_manhacks = {
            {
                file = "react_manhacks.wav",
                lipsync = "00000514567777980000688676979998885210002954866541000000000000000000",
                duration = 6.72,
                captions = {
                    { delay = 0.0, duration = 6.72, text = "It's the kibblings—or also called the Manhacks! They're coming!" },
                },
            },
        },

        react_headcrab = {
            {
                file = "react_headcrab.wav",
                lipsync = "000004795579877630100000057775989875200000000049567567752100000000000000000",
                duration = 7.42,
                captions = {
                    { delay = 0.0, duration = 7.42, text = "HEADCRABS! INCOMING! Open fire, everyone!" },
                },
            },
        },

        catching_up = {
            {
                file = "catching_up.wav",
                lipsync = "004426786989905888966575134530000549755321000000",
                duration = 4.71,
                captions = {
                    { delay = 0.0, duration = 4.71, text = "Wait for me, Gordon! You're running a little too fast! Slow down!" },
                },
            },
        },

        react_barnacle = {
            {
                file = "react_barnacle.wav",
                lipsync = "0000000476466730055655313200000672342420000063867395886866200037685991877300008984076244000274554000004552267670008750554221231000004650000000588954745892888654233200000069989999971632000000000027625445824653000000000004200000009999999875589899416386958824501131000000589994748667965756673200655156234200104776776658874433320000000000000042000000000",
                duration = 34.86,
                captions = {
                    { delay = 0.0,  duration = 5.5, text = "Ah, Gordon, that's a barnacle! Watch out!" },
                    { delay = 5.5,  duration = 5.5, text = "If they grab you, they'll tickle your buns—in bed, personally!" },
                    { delay = 11.0, duration = 7.5, text = "And, um, Thomas McGee most likely got injured by one of those, so you wanna watch out, man." },
                    { delay = 18.5, duration = 7.5, text = "So get the fuck down! And don't tickle their buns, because their buns are ticklish." },
                    { delay = 26.0, duration = 8.8, text = "And they will touch your buns personally in bed—and I've seen it happen multiple times!" },
                },
            },
        },

        react_civilian = {
            {
                file = "react_civilian.wav",
                lipsync = "000000388567999927787656774376949676716110000000000000899977267408485623121000000000998165000000000000000000000000000",
                duration = 11.65,
                captions = {
                    { delay = 0.0, duration = 5.5, text = "Ah, it's a fellow Resistance member! Finally, something that isn't hostile for once." },
                    { delay = 5.5, duration = 6.1, text = "Oh right, I forgot—these people are stupid, and they don't think." },
                },
            },
        },

        respond_npc = {
            {
                file = "respond_npc.wav",
                lipsync = "00000000000000799973335600000380642310000000000000000000",
                duration = 5.53,
                captions = {
                    { delay = 0.0, duration = 5.53, text = "What did you just say to me? Shut the fuck up, man!" },
                },
            },
        },

        joke_zombies = {
            {
                file = "joke_zombies.wav",
                lipsync = "002456663064739999400789971049888847985463587116330000886735654238264430000000000054979531065677198966763200000000047457630005999947716862107965021001540574876788646400006650537674102445400007698777660000000",
                duration = 20.70,
                captions = {
                    { delay = 0.0,  duration = 7.5, text = "Ah! It's a zombie! Don't worry, since I have military marine aim, I'll take them down with special bullets." },
                    { delay = 7.5,  duration = 4.0, text = "And don't worry, I think they're the 400-caliber version." },
                    { delay = 11.5, duration = 4.0, text = "Now come, come my friends, come!" },
                    { delay = 15.5, duration = 5.2, text = "Since I'll take you down with my... my pickling gun! Hehehe!" },
                },
            },
        },

        -- 7. Hostile Jokes & Combat Taunts
        hostile_jokes = {
            {
                file = "joke_hostiles.wav",
                lipsync = "000000885897522784770530100000032228978223330000003999554410000001810071003000485959761004645356534788574779969994410006667630188676586442000",
                duration = 14.04,
                captions = {
                    { delay = 0.0, duration = 6.5, text = "My friend, we need to look carefully. If there's any hostiles, you know what to do." },
                    { delay = 6.5, duration = 7.5, text = "And don't worry—I have skibidi powers and tiny toes. That means I'm way better than him!" },
                },
            },
        },

        combat_taunt = {
            {
                file = "talk_hostiles.wav",
                lipsync = "0000003561189988544631423324865464452000045525553200000000000000068877000677662773644431200694985057910697984076686899851344100000665800061874413432000798776786208989796520000000",
                duration = 17.71,
                captions = {
                    { delay = 0.0,  duration = 5.5, text = "Yes, yes my friend, come closer... so I can shoot you!" },
                    { delay = 5.5,  duration = 6.5, text = "Well, I'm still thinking about it. I don't know, I might consider, but I don't know, my friend." },
                    { delay = 12.0, duration = 5.7, text = "Quick, keep going, my friend! Go without me, you don't need me!" },
                },
            },
        },

        -- 8. Two-Part Player-Shot-Him Sequence (10-Minute Cooldown) + Repeat Mad Line
        combat_pain = {
            {
                file = "hostile_action.wav",
                lipsync = "0100007599757259910988356545437557997957641344100005736888754224100000937618763323100000095366201000000000000000000000000000000",
                duration = 12.70,
                captions = {
                    { delay = 0.0, duration = 6.0, text = "You little asshole! You just decided to shoot the wrong person, my friend! The wrong person!" },
                    { delay = 6.0, duration = 6.5, text = "Open fire, everyone! He's hostile!" },
                },
            },
        },

        player_shot_followup = {
            {
                file = "player_shot_followup.wav",
                lipsync = "00000000000089889710006654331000000000065788525535456300000001000000425634424632653215006316546332123200000000000000000000006664076453001100000000098768888524533433000004356563330000000000006768624020000000000000566898986647756564264003542762004645740000356567899999999999999978752000000000000000",
                duration = 29.51,
                captions = {
                    { delay = 0.0,  duration = 5.5, text = "You know, you might have shot me. I would love to shoot you down..." },
                    { delay = 5.5,  duration = 6.0, text = "...but surprisingly I don't feel like it. That's why I didn't shoot you down." },
                    { delay = 11.5, duration = 6.5, text = "I just yelled that, um, you know, so everyone would shoot you down, but it sadly did not work." },
                    { delay = 18.0, duration = 6.0, text = "I think they like you too much. I think they're in a romantic relationship with you—in bed, personally!" },
                    { delay = 24.0, duration = 5.5, text = "YEEEAAAHHH!" },
                },
            },
        },

        mad_player_shooting = {
            {
                file = "mad_player_shooting.wav",
                lipsync = "0000000000009998828985953560275975865466100021000000000",
                duration = 5.42,
                captions = {
                    { delay = 0.0, duration = 5.42, text = "Man, I wish you would stop freaking shooting at me!" },
                },
            },
            {
                file = "player_shooting_me_1.wav",
                lipsync = "000000479830000000004576623693420004417406957376634300022556874005677246742520693000000009832400000000000000000047575306674586423573200404899999999998877789950000012188787787797888997700052205875555578640045205762577520007423566300000",
                duration = 23.36,
                captions = {
                    { delay = 0.0,  duration = 9.5, text = "Ah! Okay, seriously, can you stop freaking shooting at me before I put a bullet in you instead? Thank you!" },
                    { delay = 11.0, duration = 7.2, text = "Here, I'll make your audio sound worse—AAAAAHHHH! HAHAHAHA!" },
                    { delay = 18.2, duration = 5.1, text = "There, was that loud? Are you satisfied, stupid player?" },
                },
            },
            {
                file = "player_shooting_me_2.wav",
                lipsync = "0000000000000079642000000005724408436453988789860000000000046982463536636543403332000000000000000000135400000002553456730334440000789624030006796479639898860220000455454103603457798204697359854699983000",
                duration = 20.16,
                captions = {
                    { delay = 0.0,  duration = 5.5, text = "Ah! I wish you would stop freaking shooting at me!" },
                    { delay = 5.5,  duration = 5.2, text = "I'm gonna fucking shoot you and see how you freaking like it! Huh?" },
                    { delay = 10.8, duration = 9.3, text = "Ooh, you know how tempting it is for me to just release my nano-bullets?! Kill him! Just kill him! Make him pay!" },
                },
            },
        },

        -- 9. Hitgroup-Specific Injury Reactions (Head, Hand/Arm, Leg, General)
        injury_head = {
            {
                file = "injury_head.wav",
                lipsync = "000000000000009975535646617522243000000899898498856684000099566620000000000000000000",
                duration = 8.37,
                captions = {
                    { delay = 0.0, duration = 4.0, text = "Ah! I just took a bullet to the head!" },
                    { delay = 4.0, duration = 4.3, text = "I don't know how I'm still alive, man. This is wild." },
                },
            },
        },

        injury_hand = {
            {
                file = "injury_hand.wav",
                lipsync = "000006669579940055867759877544100000004889416999625965410000000000000007997765778558652038468776640000",
                duration = 10.20,
                captions = {
                    { delay = 0.0, duration = 5.5, text = "Ow, ow, ow! They just shot me in the hand! I think—I don't know, I might be injured." },
                    { delay = 5.5, duration = 4.7, text = "Oh wow, I'm being shot at. Get down!" },
                },
            },
        },

        injury_leg = {
            {
                file = "injury_leg.wav",
                lipsync = "0000000475121677620015616400638665771064886763000000002474030002320000000000067679599899899862100",
                duration = 9.67,
                captions = {
                    { delay = 0.0, duration = 5.0, text = "Fuck! Ah, fuck! They fucking shot me in the fucking leg!" },
                    { delay = 5.0, duration = 4.6, text = "Fuck! Shit! Aaargh!" },
                },
            },
        },

        injury_general = {
            {
                file = "injury_general_1.wav",
                lipsync = "0000009734267605947977752769766540000000039949531000000000000000000",
                duration = 6.70,
                captions = {
                    { delay = 0.0, duration = 6.70, text = "Fuck! I just fucking took a fucking round! Careful, man!" },
                },
            },
            {
                file = "injury_general_2.wav",
                lipsync = "00000017775000000187032000000000059987478885001200000000759999697700000000000004787769752111000000097955310000000000000000",
                duration = 12.12,
                captions = {
                    { delay = 0.0, duration = 5.0, text = "Ah, fuck! Jesus, man!" },
                    { delay = 5.0, duration = 7.1, text = "These fucking assholes are shooting at me—that's all I know!" },
                },
            },
        },

        -- 10. Post-Combat Relief & Combine Escape
        escaped_combine = {
            {
                file = "escaped_combine.wav",
                lipsync = "00000000000000000189779999986796383567510000000000000079983120000000000387345511000000000000000000",
                duration = 9.78,
                captions = {
                    { delay = 0.0, duration = 5.0, text = "Oh jeez, man, I think we escaped the Combine." },
                    { delay = 5.0, duration = 4.7, text = "But I'm not certain, so keep looking." },
                },
            },
        },

        relieved_player_alive = {
            {
                file = "relieved_player_alive.wav",
                lipsync = "00000000003985456689699943477959888364753200000000000000",
                duration = 5.57,
                captions = {
                    { delay = 0.0, duration = 5.57, text = "Ah, it's the player, guys! He's okay—I thought he died!" },
                },
            },
        },

        -- 11. Idle / Patrol / Memory Inquiry About Hostiles
        ask_hostiles = {
            {
                file = "ask_hostiles_1.wav",
                lipsync = "00000000698740000000432320000000686879986599652005674387533000000000000031000",
                duration = 7.68,
                captions = {
                    { delay = 0.0, duration = 7.68, text = "Well, Gordon... have you seen any enemies? 'Cause I'd like to know, man." },
                },
            },
            {
                file = "ask_hostiles_2.wav",
                lipsync = "0000000000045554569998875200000000000007975332000000003100000000000029996958776232000000",
                duration = 8.73,
                captions = {
                    { delay = 0.0, duration = 8.73, text = "Have you seen any enemies? Come on, man, keep looking. We don't want them sneaking up on us." },
                },
            },
        },

        -- 12. Bullet Reactions (Unknown Shooter, Ground Impact, Sky/Overhead, Active Firefight)
        bullet_unknown = {
            {
                file = "bullet_unknown.wav",
                lipsync = "000000000019063400000000098954755210000000000000000008866100000000000000006898642737400369399667510000000000000000000000000000000",
                duration = 12.83,
                captions = {
                    { delay = 0.0, duration = 5.0, text = "What the heck? Who just shot right next to me?" },
                    { delay = 5.0, duration = 7.5, text = "I think we're being shot at! Everyone be careful, I think someone's shooting at us!" },
                },
            },
        },

        bullet_ground = {
            {
                file = "bullet_ground.wav",
                lipsync = "0000495779999999854300000075874756759662000000000000020000088637776400000000000000",
                duration = 8.15,
                captions = {
                    { delay = 0.0, duration = 4.5, text = "Whoa, whoa, whoa! A bullet just hit the ground next to me!" },
                    { delay = 4.5, duration = 3.6, text = "Guys, we gotta be more careful!" },
                },
            },
        },

        bullet_sky = {
            {
                file = "bullet_sky.wav",
                lipsync = "000000000000988999985784366650002054446432596485404500059085066057874000047865773800156265510100287685669464310000000000",
                duration = 11.93,
                captions = {
                    { delay = 0.0, duration = 6.5, text = "They're shooting at us from the sky! They're coming for us! Quickly, my friend, get the fuck down!" },
                    { delay = 6.5, duration = 5.4, text = "Because if you don't, you get shot—it only takes one bullet!" },
                },
            },
        },

        bullet_under_fire = {
            {
                file = "bullet_under_fire.wav",
                lipsync = "000000006305367377897823101555319506564100063675775100068476841999949999994388600008254667767625056576210000000000000000000000000571000056653420000000014877436205576588847674456300000969800000079466985744322230000",
                duration = 21.30,
                captions = {
                    { delay = 0.0,  duration = 4.5, text = "They're fucking shooting at us! Get the fuck down!" },
                    { delay = 4.5,  duration = 7.5, text = "And don't worry, since I have military marine aim, I'll take them down with my special bullets!" },
                    { delay = 12.0, duration = 9.0, text = "And don't worry, they're like—I think the 400-caliber rounds version. It doesn't fucking matter, just take them down!" },
                },
            },
            {
                file = "react_bullets_1.wav",
                lipsync = "00000001776743257888875540230020024025356552264232100005655224236522200000477620042466435523313143032134022210000240431530343100035779964002899988999840089999999888000",
                duration = 16.68,
                captions = {
                    { delay = 0.0, duration = 7.2, text = "Whoa, whoa! It seems like somebody decided to use TBMG forces!" },
                    { delay = 7.2, duration = 9.4, text = "Well, it's time to defend yourself, my friends! Defend yourself! Hurry! HOOO! HOOO!" },
                },
            },
            {
                file = "react_bullets_2.wav",
                lipsync = "00000007998898758888888872002000200320203405456364422220230200000003235378855878300000469807875306477778757884304730000065998983550066883865567524550000074577994000000367398743002000004466443203689965769999865888998000349974656569585868697888979990000000000",
                duration = 25.62,
                captions = {
                    { delay = 0.0,  duration = 6.5, text = "Whoa, whoa, whoa! It seems like my enemies decided to shoot at me!" },
                    { delay = 6.5,  duration = 6.0, text = "Well, you people know what to do—SHOOT BACK! He's resisting!" },
                    { delay = 12.5, duration = 6.5, text = "And don't worry, you always gotta confirm it, man. If you don't, he gets away with it!" },
                    { delay = 19.0, duration = 6.5, text = "And I learned it a long time ago! Hehehehe!" },
                },
            },
        },

        -- 13. Live Grenade Danger Warning & Aftermath
        grenade_danger = {
            {
                file = "react_grenade.wav",
                lipsync = "000036899998578630000008779674675300041121000000000001000000000000",
                duration = 6.60,
                captions = {
                    { delay = 0.0, duration = 6.60, text = "Beware, my friend! The grenade is coming! Get down!" },
                },
            },
        },

        grenade_aftermath = {
            {
                file = "grenade_aftermath.wav",
                lipsync = "00000000000000006824678400008674342415110003999706212200000064345552000038278499972073112000000044510000000000473736466500062308649997818542000005333010000000000000000000000017769987731000000",
                duration = 19.03,
                captions = {
                    { delay = 0.0,  duration = 6.0, text = "Mr. Freeman, you need to be careful! You almost hurt yourself." },
                    { delay = 6.0,  duration = 5.0, text = "That grenade could have killed you, my friend. It could have." },
                    { delay = 11.0, duration = 5.0, text = "Now take some cover—I'll kill whoever threw that!" },
                    { delay = 16.0, duration = 3.0, text = "And BEWARE!" },
                },
            },
        },

        -- 13b. Incoming Explosive Devices (Grenades, Satchels, Rockets, & Explosions ONLY)
        explosive_danger = {
            {
                file = "react_danger_2.wav",
                lipsync = "0000000000000069999999532002540233300000132243355342067235796330004674226975300000000",
                duration = 8.49,
                captions = {
                    { delay = 0.0, duration = 8.49, text = "Whoa! Watch out! It's an incoming explosive device! Get out of the way!" },
                },
            },
            {
                file = "react_danger_3.wav",
                lipsync = "000068778888977556643300000033022222221069502334300000002334336677743522142233000275457340037824720000333646000089543331002236443200320674300000000245558474970000486999300002998289881100000000000023365529792999810000000",
                duration = 21.87,
                captions = {
                    { delay = 0.0,  duration = 6.5, text = "Whoa! That seems like an explosive device! You might want to blow away from it..." },
                    { delay = 6.5,  duration = 7.8, text = "...because it might blow you up—personally! Like a little BOOM! It's gone! He's dead!" },
                    { delay = 14.5, duration = 7.3, text = "That was supposed to be a joke. You're supposed to laugh! LAUGH, DAMN IT! That's supposed to be fucking funny!" },
                },
            },
        },

        -- 14. Fire, Incoming Objects, & General Non-Grenade Hazards
        fire_danger = {
            {
                file = "react_danger.wav",
                lipsync = "0000000000029563866687000068587770778976959930029708988730000000000000000000",
                duration = 7.54,
                captions = {
                    { delay = 0.0, duration = 7.54, text = "There's an incoming object coming super quickly! Get down!" },
                },
            },
            {
                file = "react_danger_joke.wav",
                lipsync = "000567755648969306708998773000000000001996799968735334131000044765311000000",
                duration = 7.43,
                captions = {
                    { delay = 0.0, duration = 3.5, text = "Get out of the way, Gordon! It's coming!" },
                    { delay = 3.5, duration = 3.9, text = "And it's releasing it in bed! Hehehe!" },
                },
            },
        },

        -- 15. Player Reload Reminder
        reload_reminder = {
            {
                file = "remind_reload.wav",
                lipsync = "0000000577765464312331000001995779653222100000028973786436202214000003776410000000000009787854443000000757735010000000699926396652000000000000000878957777971100",
                duration = 16.00,
                captions = {
                    { delay = 0.0,  duration = 7.5, text = "Ah, Mr. Freeman! You need to reload your weapon! I'm just reminding you, friend, since I like you." },
                    { delay = 7.5,  duration = 5.5, text = "Not in a romantic way, you son of a bitch! Mind your own fucking business!" },
                    { delay = 13.0, duration = 3.0, text = "And I'm way better than you!" },
                },
            },
        },

        -- 16. Idle / Impatient With Player
        idle_impatient = {
            {
                file = "impatient.wav",
                lipsync = "000000000098820000299733796420589951698975601000000000000000000000054867767598754864889889686642000000000003550000072697653000000099990057998505321100000",
                duration = 15.24,
                captions = {
                    { delay = 0.0,  duration = 6.0, text = "My friend, I've been thinking about something." },
                    { delay = 6.0,  duration = 5.0, text = "If there's nothing to do around here, then why are we sitting around?" },
                    { delay = 11.0, duration = 4.2, text = "Come on, it's time to move, man! React to something!" },
                },
            },
            {
                file = "impatient_2.wav",
                lipsync = "003456521375756653100007999765767997742462566100075705775005210000000000000000000000000000000",
                duration = 9.26,
                captions = {
                    { delay = 0.0, duration = 9.26, text = "Oh my freaking god! Will you just hurry the fuck up so we can finally get moving?!" },
                },
            },
            {
                file = "hurry_up.wav",
                lipsync = "0000000799898987777552000000000000",
                duration = 3.40,
                captions = {
                    { delay = 0.0, duration = 3.40, text = "Come on, man, I don't got all day!" },
                },
            },
            {
                file = "impatient_crashout.wav",
                lipsync = "0000699989986778566647741000178785589427589866132100000000000000000000049879699896389353010000000000048877676700005676730004534796745534322000002675666552100079405411288387421000000000000000000000000000000",
                duration = 20.45,
                captions = {
                    { delay = 0.0,  duration = 6.2, text = "Come on, Gordon, we don't got all day! If we sit around, the Combine will find us." },
                    { delay = 6.5,  duration = 7.2, text = "You're seriously gonna still sit there? Come on, man, I'm waiting. I know you're still sitting there." },
                    { delay = 13.8, duration = 6.4, text = "Lazy ass—keep the fuck moving!" },
                },
            },
        },

        -- 17. NPC Stuck Notification
        npc_stuck = {
            {
                file = "npc_stuck.wav",
                lipsync = "000000000097331100000000000049765033500000007976763000000000006769979988634201010006899520088868662996520012100000007719641100000000999842400000000210000000000002210000002843100000000000010000000000",
                duration = 19.78,
                captions = {
                    { delay = 0.0,  duration = 5.5, text = "Mr. Freeman! I need your attention! Come over here!" },
                    { delay = 5.5,  duration = 9.5, text = "I seem to be a little stuck. Um, it would be nice if you, you know, pick me up and get me unstuck, man?" },
                    { delay = 15.0, duration = 4.5, text = "Um... please don't hurt me." },
                },
            },
        },

        -- 18. Player Missing / Reunited
        player_missing = {
            {
                file = "wonders_where_player.wav",
                lipsync = "00000000049975098996748809809966431000000000000049989641420000000000000000001965763212100000000000002341000001774821238430001441000000568514542010000098531897000258000210000000000",
                duration = 17.82,
                captions = {
                    { delay = 0.0,  duration = 6.5, text = "Well, man, I haven't seen a single player around here in a while. I wonder if he's okay." },
                    { delay = 6.5,  duration = 4.0, text = "Well, I'm still looking for him." },
                    { delay = 10.5, duration = 7.3, text = "Well, I hope he hasn't betrayed me and joined the Combine. It would be horrible if he did." },
                },
            },
        },

        player_found = {
            {
                file = "spots_player.wav",
                lipsync = "000000000008987504000000086999996356551000218765320000000000000000002784203775531000035630000029949986111000007887334430002564163141032000000000033000000000002982040055976220000000000000069877000488522100000005699897588510000000000000678202984855899889605796676141850000100000000000000000000000000000000000",
                duration = 30.55,
                captions = {
                    { delay = 0.0,  duration = 6.0, text = "Well... I wonder where this man is. I'm still thinking about him." },
                    { delay = 6.0,  duration = 5.0, text = "Ah! There you are! Finally! I was wondering where you were." },
                    { delay = 11.0, duration = 8.0, text = "Don't worry, Gordon, I was just up here somewhere, in this void that we're in." },
                    { delay = 19.0, duration = 5.0, text = "Well, don't worry about me, I'm only here for you." },
                    { delay = 24.0, duration = 6.5, text = "Now, where's this Combine or enemies we're looking for, friend?" },
                },
            },
            {
                file = "spots_player_2.wav",
                lipsync = "0001642325778634754328765495422499864553669899810000475262244032101020232322366300025634335201057355554028835545356530000000000392377333677400299658862672200000",
                duration = 15.94,
                captions = {
                    { delay = 0.0,  duration = 5.8, text = "Ah, Mr. Freeman, you're back! Oh, I haven't seen you in a while." },
                    { delay = 5.8,  duration = 5.4, text = "I was starting to think you were dead, Mr. Freeman. It's okay, at least you're here—that's the only thing that matters." },
                    { delay = 11.4, duration = 4.5, text = "But Jesus, man, you gotta be more careful!" },
                },
            },
        },

        player_long_absence = {
            {
                file = "where_have_you_been.wav",
                lipsync = "000001773320000000000000420566763532200001000000016988737884056770005786978878499999029988344031000098897549873310000000000994999999594774678552007685653442000000006663000299878736651123000000046898755367726967145642000192000792701000000000003939175306403300000006553785451661795789798568846401552221200000",
                duration = 30.51,
                captions = {
                    { delay = 0.0,  duration = 6.0, text = "Well, Gordon, it's been a long time since I've seen you." },
                    { delay = 6.0,  duration = 6.0, text = "You've disappeared—I haven't found you in 38 minutes! Where the hell did you go?" },
                    { delay = 12.0, duration = 5.0, text = "I was starting to worry this was a simulation, but maybe I am." },
                    { delay = 17.0, duration = 6.5, text = "You know, we don't have all time, Gordon. The Combine will find us if you take too long, so watch yourself!" },
                    { delay = 23.5, duration = 7.0, text = "Conflicting with the inspires is the one who fires! Hahaha!" },
                },
            },
        },

        -- 19. Roasting the Player's Horrible Aim
        player_horrible_aim = {
            {
                file = "horrible_aim_1.wav",
                lipsync = "0000599889748236652044404233520320000382059979973101840780026520052687500000000000000",
                duration = 8.47,
                captions = {
                    { delay = 0.0, duration = 4.0, text = "Oh my god, you have to be the most stupidest person I've ever seen!" },
                    { delay = 4.0, duration = 4.4, text = "Just hit him already! He's point blank, you idiot!" },
                },
            },
            {
                file = "horrible_aim_2.wav",
                lipsync = "000789815443164851004055432533321120000003797420003456865314454624200000045862000005665767554444234222222010077673000012333320420222333789840005444400023200124333462443002331444300003996999000374128946899702899399555400",
                duration = 21.85,
                captions = {
                    { delay = 0.0,  duration = 6.8, text = "Are you freaking stupid? He's literally right there in front of you! How in the world are you missing?" },
                    { delay = 7.0,  duration = 7.0, text = "I don't know, but I'm gonna start thinking that you're stupid." },
                    { delay = 14.0, duration = 7.8, text = "So I'm gonna need to start thinking that you're better, or you might—you might kill him! So keep aiming the right direction!" },
                },
            },
            {
                file = "horrible_aim_3.wav",
                lipsync = "000000000000000598975720536666400000078642332330000058423413442122022000006553255043044153322000000034025897969788360000000490289989995200000000000000000000000",
                duration = 15.87,
                captions = {
                    { delay = 0.0, duration = 9.5, text = "Are you this stupid, man? I am sitting here watching you shoot at this person—or entity, or foreign creature—with horrible accuracy!" },
                    { delay = 9.5, duration = 6.3, text = "Just kill them already!" },
                },
            },
        },

        -- 20. Warning the Player for Pointing a Gun at Him
        player_aiming_at_me = {
            {
                file = "player_pointing_gun.wav",
                lipsync = "000000038979989999455334043033000044452342430000064395555322000058583434643555450545344554374440000000000034422",
                duration = 11.09,
                captions = {
                    { delay = 0.0, duration = 5.4, text = "Whoa, whoa, whoa! Don't aim that gun at me, or I might have to shoot you! I'm just joking, I won't." },
                    { delay = 5.5, duration = 5.5, text = "But seriously, I don't think I like the feeling of you pointing a gun at me." },
                },
            },
        },
    },
}

NPC_GRIGORI_BROTHER.Config = CONFIG

-- ============================================================================
-- SHARED HELPERS
-- ============================================================================

--- Returns true ONLY for npc_grigori_brother instances (Friendly or Hostile, never stock npc_monk).
function NPC_GRIGORI_BROTHER.IsBrother(ent)
    if not IsValid(ent) then return false end
    return ent.IsGrigoriBrother == true or ent:GetNWBool("IsGrigoriBrother", false) == true
end

--- Returns true ONLY for Hostile (Combine faction) npc_grigori_brother instances.
function NPC_GRIGORI_BROTHER.IsHostile(ent)
    if not IsValid(ent) then return false end
    return ent.IsGrigoriBrotherHostile == true or ent:GetNWBool("IsGrigoriBrotherHostile", false) == true
end

--- Resolves a voice line entry into a full sound path relative to sound/.
function NPC_GRIGORI_BROTHER.GetSoundPath(lineEntry)
    if not lineEntry or not lineEntry.file then return nil end
    return CONFIG.SoundFolder .. lineEntry.file
end

-- ============================================================================
-- SPAWNMENU REGISTRATION
-- Registers BOTH Friendly and Hostile variants inside the dedicated
-- "TbMg's Country Collection" category without touching stock npc_monk.
-- ============================================================================

-- 1. Friendly Variant (Default Father Grigori / Resistance-allied faction)
list.Set("NPC", CONFIG.OfficialName, {
    Name = CONFIG.FriendlyName,
    Class = "npc_monk",
    Model = CONFIG.Model,
    Weapons = { CONFIG.PrimaryWeapon },
    Category = CONFIG.Category,
    SubCategory = "1. Father Brother",
    IconOverride = "entities/tbmg_father_friendly.png",
    KeyValues = {
        grigori_brother = "1",
        grigori_brother_hostile = "0",
    },
})

-- 2. Hostile Variant (Combine Overwatch faction — hostile to Players & Resistance)
list.Set("NPC", CONFIG.HostileClassKey, {
    Name = CONFIG.HostileName,
    Class = "npc_monk",
    Model = CONFIG.Model,
    Weapons = { CONFIG.PrimaryWeapon },
    Category = CONFIG.Category,
    SubCategory = "1. Father Brother",
    IconOverride = "entities/tbmg_father_hostile.png",
    KeyValues = {
        grigori_brother = "1",
        grigori_brother_hostile = "1",
        SquadName = "overwatch",
    },
})

if CLIENT then
    language.Add(CONFIG.OfficialName, CONFIG.FriendlyName)
    language.Add(CONFIG.HostileClassKey, CONFIG.HostileName)
end
