--[[===========================================================================
    Officer names, warnings, excuses and Dispatch lines. EDIT THIS FILE to add
    more. Used by sv_mcpd_names.lua, sv_mcpd_roe_commands.lua, cl_mcpd_roe_ui.lua
    and tools/mcpd_roe_dispatch.py (Python reads this same file, so the two
    can't drift apart). Keep it one plain table: text, numbers and lists only.
===========================================================================--]]

if SERVER then AddCSLuaFile() end

TBMG_ROE = {
    -- ----------------------------------------------------------- officer names
    RareChance   = 1,       -- % chance of a RareNames name, used as it is
    SuffixChance = 15,      -- % chance of a Roman numeral on a normal name
    Suffixes     = { "III", "IV", "V" },

    Prefixes = {
        -- classics
        "Tax Evasion", "Microwave",
        -- appliances and random objects
        "Toaster Oven", "Air Fryer", "Ceiling Fan", "Drywall", "Forklift Certified", "Leaf Blower", "Wet Concrete",
        "Extension Cord", "Parking Cone", "Lawn Chair", "Vending Machine", "Shopping Cart", "Dishwasher",
        "Traffic Cone", "Space Heater",
        -- bribes, taxes, rule breakers
        "Cash Only", "Bribe Taker", "Four Hundred Dollar", "Tax Write-Off", "Ghost Tax", "Spectator Tax",
        "Warning Four", "Friendly Fire", "Pocket Reach", "Zero Aim", "Jaywalker Hunter", "Misclick",
        -- TBMG lore
        "299 Dollar Hotdog", "One Cent Discount", "TBMG Coin", "Free Tier Respawn", "Definitely Not IA",
        "Internal Affairs Ghost", "Fake Static", "Loud Music Hater", "Big Chair", "Hollow Ketchup",
        "Beef Trigger", "Rocket",
        -- random household & hardware nonsense
        "Soggy Cardboard", "Ceiling Tile", "Wobbly Table", "Carpet Sample", "Loose Doorknob",
        "Garage Opener", "Blender Lid", "Unplugged Router", "Broken Escalator", "Squeaky Wheel",
        "Plywood Sheet", "Garden Hose", "Step Ladder", "Duct Tape", "Zip Tie",
        "Screen Door", "Window Blinds", "Pool Noodle", "Folding Chair", "Shopping Receipt",
        -- chaotic food & snack nonsense
        "Lukewarm Soup", "Mystery Meatball", "Gas Station Sushi", "Burnt Toast", "Extra Pickles",
        "Stale Crouton", "Warm Mayonnaise", "Emergency Bagel", "Suspicious Meatloaf", "Floor Pretzel",
        "Crunchy Water", "Half Eaten Taco", "Soggy Waffle", "Cold Fries", "Free Refill",
        -- pure unhinged nonsense & street absurdities
        "Sideways Brick", "Leftover WiFi", "Expired Coupon", "Bluetooth Toaster", "Haunted Printer",
        "Check Engine Light", "Low Battery", "Speed Bump", "Pothole Inspector", "Parking Ticket",
        "Unpaid Toll", "Plastic Fork", "Rubber Duck", "Traffic Light", "Wet Floor Sign",
        "Fire Hydrant", "Dumpster Fire", "Cardboard Box", "Lost Luggage", "Missing Texture",
    },

    Surnames = {
        { name = "McGee",    weight = 40 },
        { name = "McDougal", weight = 10 },
        { name = "Jenkins",  weight = 10 },
        { name = "Trigger",  weight = 10 },
        { name = "Ketchup",  weight = 10 },
        { name = "Watch",    weight = 10 },
        { name = "Guy",      weight = 10 },
    },

    RareNames = {
        "Officer Officer", "Normal Guy", "Richie McGee VI (Undercover)", "Tonko McGee",
        "Internal Affairs (Real?)", "[NAMETAG MISSING]",
        "Error 404 McGee", "Chief Microwave", "Definitely A Civilian",
        "Three Raccoons In A Vest", "Forgot My Badge",
    },

    -- ---------------------------------------------------------------- warnings
    MaxWarnings        = 5,
    OfficerHitCooldown = 1.5,   -- seconds, so one shotgun blast is one warning
    PopupSeconds       = 24,    -- ignoring the pop-up or closing it gets you fired

    -- {officer_name} and {warnings} are filled in
    OfficerHit = {
        "HOLD YOUR FIRE! You just clipped {officer_name}! Internal Affairs is on my back, you better watch yourself! ({warnings}/5)",
        "Are you serious?! You just shot {officer_name}! Internal Affairs is gonna have my head for this! ({warnings}/5)",
        "Watch your aim! {officer_name} is bleeding because of you! If Internal Affairs finds out, we're BOTH done! ({warnings}/5)",
    },

    OfficerKilled = {
        "CODE RED! You just killed {officer_name}! You're FIRED! All units, 5-STAR WARRANT, take this rogue officer down NOW!",
    },

    Fired = "THAT'S IT!! YOU'RE DONE!! BADGE REVOKED!! ALL UNITS — ROGUE EX-OFFICER ARMED AND DANGEROUS! 5-STAR PRIORITY APPREHENSION!!",

    -- ----------------------------------------------------- civilian shootings
    RepeatPenalty = 15,     -- % lost each time the same excuse is used again in a row
    MinChance     = 5,

    -- chance = % that Dispatch believes it. The first 12 get the keys 1-9, 0, - and =.
    Excuses = {
        { text = "Suspect was reaching for their pocket",  chance = 60 },
        { text = "Suspect looked armed",                   chance = 60 },
        { text = "Caught in crossfire",                    chance = 60 },
        { text = "Suspect fired first",                    chance = 60 },
        { text = "Pulled out a piece of paper too fast",   chance = 45 },
        { text = "Citizen was walking funny",              chance = 45 },
        { text = "Blasting loud Rocket McGee music",       chance = 45,
          clear = "Fair enough, loud Rocket McGee music is basically a war crime anyway. Cleared." },
        { text = "Neighbor paid $4K to report them",       chance = 45 },
        { text = "Complained about $299 hot dogs",         chance = 45 },
        { text = "Misclick",                               chance = 5 },
        { text = "I was bored",                            chance = 5 },
        { text = "Trying to rank up",                      chance = 5 },
    },

    Cleared = {
        "Alright, fine. Writing it up as justified. Stay sharp.",
        "Okay, I'm buying it. This time. Keep that thing holstered around civilians.",
        "Fine. Cleared. But Internal Affairs is going to want your bodycam.",
    },

    ClearedRadioCodes = {
        "10-4 officer, logging it as justified use of force. Watch your fire.",
        "10-4, cleared with Internal Affairs. Resume 10-8 and keep that weapon secured.",
    },

    Failed = {
        "Yeah right, I'm not buying that! Internal Affairs is breathing down my neck! That's warning {warnings}/5!",
        "That is the worst excuse I have EVER heard! Internal Affairs will eat me alive! Warning {warnings}/5!",
        "NO. Do you know what Internal Affairs does to dispatchers?! That's warning {warnings}/5!",
    },

    FailedRepeat = {
        "You used that exact same excuse two minutes ago! Stop lying to me! Warning {warnings}/5!",
        "AGAIN with that one?! I've got it written down five times! Warning {warnings}/5!",
    },

    IgnoredPopup = "DID YOU JUST HANG UP ON DISPATCH?! Automatic final warning!",
}
