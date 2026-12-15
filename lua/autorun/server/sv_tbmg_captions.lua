--[[===========================================================================
    Closed captions for the addon's own sounds: its guns and gear, its police
    voices, and its creatures whose noises had no caption of their own. The
    game's own guns and sounds already have captions, so they are left alone.

    One place listens to every sound the server plays and names the ones it
    knows, so a new gun or gadget is captioned as soon as it makes a noise.
    Creature captions written by the creatures themselves come first.

    Seen with Closed Captions on (game Options > Audio), and switched by the
    addon's three caption settings: guns, creatures & effects, spoken lines.
===========================================================================--]]

TBMG_CAPTIONS = TBMG_CAPTIONS or {}
local C = TBMG_CAPTIONS

local CV_GUNS = CreateConVar("tbmg_captions_guns", "1", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED),
    "Show Closed Captions for gunfire, reloads and weapon gear (1 = on [default], 0 = off).", 0, 1)

-- the addon's own guns: the only ones that get gun captions
local GUNS = {
    weapon_mcpd_glock = "Glock", weapon_mcpd_rifle = "SWAT rifle", weapon_mcpd_beanbag = "Beanbag shotgun",
    weapon_mcpd_taser = "Taser",
}

local SHOT = {
    weapon_mcpd_glock = "[Glock gunshot]", weapon_mcpd_rifle = "[SWAT rifle gunfire]",
    weapon_mcpd_beanbag = "[Beanbag shotgun blast]",
}

-- who hears each kind, how far away, how often at most, in what color, and which setting turns it off
local KINDS = {
    shot    = { radius = 2600, gap = 2.0, dur = 2.0, color = "255,190,110", cv = "tbmg_captions_guns" },
    gear    = { radius = 550,  gap = 2.0, dur = 2.0, color = "255,215,140", cv = "tbmg_captions_guns" },
    hit     = { radius = 700,  gap = 2.0, dur = 1.8, color = "255,170,140", cv = "tbmg_captions_guns" },
    boom    = { radius = 4000, gap = 2.0, dur = 2.8, color = "255,140,100", cv = "tbmg_captions_creatures" },
    sfx     = { radius = 1000, gap = 3.0, dur = 2.2, color = "200,220,255", cv = "tbmg_captions_creatures" },
    voice   = { radius = 900,  gap = 2.5, dur = 2.8, color = "150,200,255", cv = "tbmg_captions_dialogue" },
    monster = { radius = 1100, gap = 3.0, dur = 2.2, color = "175,235,140", cv = "tbmg_captions_creatures" },
}

-- { part of the sound's file name (a Lua pattern), what to say (%s = the gun), kind }; the first match wins
local RULES = {
    { "weapons/shotgun/shotgun_dbl_fire", "[Double shotgun blast]", "shot" },
    { "weapons/shotgun/shotgun_fire", "[%s blast]", "shot", "Shotgun" },
    { "weapons/shotgun/shotgun_cock", "[%s pump racks]", "gear", "Shotgun" },
    { "weapons/shotgun/shotgun_reload", "[A shell clicks into the %s]", "gear", "shotgun" },
    { "weapons/pistol/pistol_fire3", "[Taser cartridge pops]", "shot" },
    { "weapons/pistol/pistol_fire", "[%s gunshot]", "shot", "Pistol" },
    { "weapons/357/357_fire", "[Revolver BANG]", "shot" },
    { "weapons/ar2/ar2_altfire", "[Energy orb launches]", "shot" },
    { "weapons/ar2/.*fire", "[%s gunfire]", "shot", "Rifle" },
    { "weapons/smg1/.*fire", "[%s gunfire]", "shot", "SMG" },
    { "weapons/smg1/smg1_burst", "[SMG burst]", "shot" },
    { "weapons/rpg/rocketfire", "[Rocket launches: WHOOSH]", "shot" },
    { "weapons/rpg/rocket1", "[Rocket roaring]", "shot" },
    { "weapons/crossbow/fire", "[Crossbow fires a bolt]", "shot" },
    { "weapons/grenade/tick", "[Grenade ticking]", "gear" },
    { "weapons/slam/throw", "[Something thrown]", "gear" },
    { "weapons/c4/c4_beep", "[C4 beeping]", "sfx" },
    { "weapons/explode", "[Explosion]", "boom" },
    { "ambient/explosions/", "[Explosion]", "boom" },
    { "weapons/.*empty", "[%s clicks: empty]", "gear", "Gun" },
    { "weapons/.*clipout", "[%s magazine slides out]", "gear", "Gun" },
    { "weapons/.*clipin", "[%s magazine clicks in]", "gear", "Gun" },
    { "weapons/.*reload", "[%s reloading]", "gear", "Gun" },
    { "weapons/smg1/switch_", "[%s selector clicks]", "gear", "Gun" },
    { "weapons/stunstick/stunstick_fleshhit", "[Baton THWACK]", "hit" },
    { "weapons/stunstick/spark", "[Electricity crackling]", "gear" },
    { "weapons/stunstick/", "[Stun baton hums]", "gear" },
    { "weapons/crowbar/crowbar_impact", "[Crowbar CLANK]", "hit" },
    { "weapons/iceaxe/iceaxe_swing", "[Swoosh]", "gear" },
    { "weapons/crowbar/", "[Swoosh]", "gear" },
    { "metal_solid_impact_bullet", "[Rounds clang off a shield]", "hit" },
    { "flesh_impact_bullet", "[Bullet thuds into someone]", "hit" },
    { "metal_chainlink_impact_soft", "[Taser wires snap loose]", "gear" },
    { "metal_chainlink_impact_hard", "[Chains and cuffs clink]", "gear" },
    { "items/flashlight", "[Flashlight clicks]", "gear" },
    { "body_medium_impact_hard", "[Heavy thud]", "sfx" },
    { "boulder_impact", "[The ground shakes]", "sfx" },
    { "ambient/alarms/klaxon", "[Alarm klaxon]", "sfx" },
    { "ambient/alarms/apc_alarm", "[Police siren wailing]", "sfx" },
    { "vehicles/.*skid", "[Tires screeching]", "sfx" },
    { "doors/.*_open", "[Door opens]", "sfx" },
    { "doors/.*_close", "[Door slams]", "sfx" },
    { "doors/doormove", "[Heavy door grinding]", "sfx" },
    { "balloon_pop", "[POP!]", "sfx" },
    { "items/medshot", "[Medicine hisses in]", "sfx" },
    { "items/smallmedkit", "[Medical kit used]", "sfx" },
    { "items/suitchargeok", "[Charging chime]", "sfx" },
    { "ambient/fire/ignite", "[Flames catch]", "sfx" },
    { "ambient/fire/mtov_flame", "[Fire roaring]", "sfx" },
    { "ambient/water/water_splash", "[Splash]", "sfx" },
    { "ambient/water/drip", "[Dripping]", "sfx" },
    { "ambient/water/water_spray", "[Water spraying]", "sfx" },
    { "ambient/machines/teleport", "[Teleport whoosh]", "sfx" },
    { "ambient/energy/zap", "[Electric ZAP]", "sfx" },
    { "hl1/fvox/flatline", "[Heart monitor flatlines]", "sfx" },
    { "physics/glass/.*break", "[Glass shatters]", "sfx" },
    { "physics/wood/wood_panel_break", "[Wood splinters]", "sfx" },
    { "buttons/combine_button", "[Console beeps]", "sfx" },
    -- people
    { "vo/npc/female01/pain", "[Woman cries out in pain]", "voice" },
    { "vo/npc/female01/ow", "[Woman: \"Ow!\"]", "voice" },
    { "vo/npc/male01/pain", "[Man cries out in pain]", "voice" },
    { "vo/npc/male01/ow", "[Man: \"Ow!\"]", "voice" },
    { "vo/npc/male01/gethellout", "Man: \"Get the hell out of here!\"", "voice" },
    { "npc/metropolice/pain", "[Officer grunts in pain]", "voice" },
}

-- what the officers' radio lines say
local COP = {
    on1 = "[Police radio clicks on]", on2 = "[Police radio clicks on]", off1 = "[Police radio clicks off]",
    off2 = "[Police radio clicks off]", copy = "Officer: \"Copy.\"", ten4 = "Officer: \"Ten-four.\"",
    holdit = "Officer: \"Hold it!\"", holditrightthere = "Officer: \"Hold it right there!\"", dontmove = "Officer: \"Don't move!\"",
    freeze = "Officer: \"Freeze!\"", finalwarning = "Officer: \"Final warning!\"", getdown = "Officer: \"Get down!\"",
    apply = "Officer: \"Apply.\"", isolate = "Officer: \"Isolate!\"", restrict = "Officer: \"Restrict!\"",
    movebackrightnow = "Officer: \"Move back, right now!\"", movealong = "Officer: \"Move along.\"",
    getoutofhere = "Officer: \"Get out of here.\"", watchit = "Officer: \"Watch it!\"", what = "Officer: \"What?\"",
    lookingfortrouble = "Officer: \"Looking for trouble?\"", allrightyoucango = "Officer: \"Alright, you can go.\"",
    chuckle = "[Officer chuckles]", officerneedshelp = "Officer: \"Officer needs help!\"",
    ["11-99officerneedsassistance"] = "Officer: \"11-99, officer needs assistance!\"",
    ["investigating10-103"] = "Officer: \"Investigating a 10-103.\"",
    shotsfiredhostilemalignants = "Officer: \"Shots fired, hostiles!\"", allunitsrespondcode3 = "Officer: \"All units, respond code 3!\"",
    ["officerdowncode3tomy10-20"] = "Officer: \"Officer down! Code 3 to my 10-20!\"",
    ["officerdowniam10-99"] = "Officer: \"Officer down, I am 10-99!\"", backmeupimout = "Officer: \"Back me up, I'm out!\"",
    suspectisbleeding = "Officer: \"Suspect is bleeding.\"", inposition = "Officer: \"In position.\"",
    breakhisdoor = "Officer: \"Break his door!\"", allunitsmovein = "Officer: \"All units, move in!\"",
    destroythatcover = "Officer: \"Destroy that cover!\"", readytoamputate = "Officer: \"Ready to amputate.\"",
    visceratordeployed = "Officer: \"Viscerator deployed.\"", ["unitis10-8standingby"] = "Officer: \"Unit is 10-8, standing by.\"",
    ["dispatchineed10-78"] = "Officer: \"Dispatch, I need a 10-78!\"", ["clearno647no10-107"] = "Officer: \"Clear. No 647, no 10-107.\"",
    possiblelevel3civilprivacyviolator = "Officer: \"Possible level 3 civil privacy violator.\"",
}

-- noises the addon's creatures make: { part of the file name, what they are doing }
local MONSTER = {
    { "npc/barnacle/barnacle_crunch", "chomps" }, { "npc/barnacle/barnacle_gulp", "gulps" },
    { "npc/barnacle/barnacle_bark", "gurgles and growls" }, { "npc/barnacle/barnacle_die", "lets out a dying gurgle" },
    { "npc/barnacle/barnacle_tongue", "stretches" }, { "npc/barnacle/barnacle_digesting", "slurps" },
    { "npc/barnacle/barnacle_pull", "pulls" }, { "npc/antlion_guard/antlion_guard_die", "goes down" },
    { "npc/antlion_guard/", "growls" }, { "npc/headcrab/attack", "lunges" }, { "npc/headcrab/headbite", "bites" },
    { "npc/headcrab/pain", "squeals" }, { "npc/headcrab/die", "dies" }, { "npc/fast_zombie/", "screeches" },
    { "npc/antlion/digup", "bursts out of the ground" }, { "npc/antlion/digdown", "burrows away" },
    { "npc/antlion/attack", "chitters" }, { "npc/dog/", "whirs" },
}

--- send `text` to everybody near `pos` who has not just been told the same thing
function C.Say(text, kindName, pos, quiet)
    local kind = KINDS[kindName]
    if not kind then return end
    local cv = kind.cv == "tbmg_captions_guns" and CV_GUNS or GetConVar(kind.cv)
    if cv and not cv:GetBool() then return end

    local now, to = CurTime(), {}
    for _, ply in ipairs(player.GetAll()) do
        if IsValid(ply) and (not pos or ply:GetPos():DistToSqr(pos) <= kind.radius * kind.radius)
            and not (quiet and now - (ply.TBMG_ExplicitCaption or 0) < 0.5) then
            ply.TBMG_Heard = ply.TBMG_Heard or {}
            if now >= (ply.TBMG_Heard[text] or 0) then
                ply.TBMG_Heard[text] = now + kind.gap
                to[#to + 1] = ply
            end
        end
    end
    if #to == 0 then return end
    net.Start("BarnacleGiant_Caption")           -- the client prints any caption sent this way
    net.WriteString(text)
    net.WriteFloat(kind.dur)
    net.WriteString(kind.color)
    net.Send(to)
end

--- the gun `ent` is, or is holding
local function GunOf(ent)
    if not IsValid(ent) then return nil end
    if ent:IsWeapon() then return ent end
    local wep = ent.GetActiveWeapon and ent:GetActiveWeapon()
    if IsValid(wep) then return wep end
    return nil
end

local OUR_CLASSES = { "^weapon_mcpd_", "^weapon_tbmg_", "^ent_tbmg_", "^ent_mcpd_", "^ent_zelda_", "^ent_barnacle", "^ent_angel", "^tbmg_" }

local function OurClass(ent)
    local class = ent:GetClass()
    for _, pattern in ipairs(OUR_CLASSES) do
        if string.find(class, pattern) then return true end
    end
    return false
end

--- is this the addon's own thing making the noise: its entity, its police, or somebody with its gun
local function Ours(ent)
    if not IsValid(ent) then return false end
    if OurClass(ent) or ent.IsMCPDUnit or ent.TBMG_Riot or ent.TBMG_Ballistic or ent:GetNWBool("TBMG_Cuffed", false) then return true end
    local wep = GunOf(ent)
    return wep ~= nil and OurClass(wep)
end
C.Ours = Ours

--- what a creature is called, or nil if `ent` is not one of the addon's
local function CreatureName(ent)
    if not IsValid(ent) or ent:IsPlayer() or string.sub(ent:GetClass(), 1, 4) ~= "ent_" then return nil end
    local name = ent.CaptionName or ent.PrintName
    if isstring(name) and name ~= "" then return name end
    return "Creature"
end

local cache = {}                               -- file name -> what it matched, or false
local function Match(sound)
    local found = cache[sound]
    if found ~= nil then return found end
    found = false
    local cop = string.match(sound, "npc/metropolice/vo/([%w%-]+)%.")
    if cop then
        local line = COP[cop] or COP[(string.gsub(cop, "%d$", ""))]
        if line then found = { text = line, kind = "voice" } end
    end
    if not found then
        for _, rule in ipairs(MONSTER) do
            if string.find(sound, rule[1], 1, true) then found = { verb = rule[2], kind = "monster" } break end
        end
    end
    if not found then
        for _, rule in ipairs(RULES) do
            if string.find(sound, rule[1]) then found = { text = rule[2], kind = rule[3], gun = rule[4] } break end
        end
    end
    cache[sound] = found
    return found
end
C.Match = Match

hook.Add("EntityEmitSound", "TBMG_Captions", function(data)
    if not data or (data.Volume or 1) <= 0.05 then return end
    local sound = data.SoundName
    if not sound then return end
    -- the game's own sounds are played by script name ("Weapon_Pistol.Reload") and have captions already
    local asked = data.OriginalSoundName
    if asked and not string.find(asked, "[/\\]") then return end
    sound = string.lower(string.gsub(sound, "\\", "/"))
    local hit = Match(sound)
    if not hit then return end

    local ent = data.Entity
    -- only our own: a gun sound needs one of our guns; players are otherwise ours (the addon played it on them)
    if not Ours(ent) and not (IsValid(ent) and ent:IsPlayer() and not string.find(sound, "weapons/", 1, true)) then return end
    local pos = data.Pos or (IsValid(ent) and ent:GetPos()) or nil

    if hit.kind == "monster" then
        local name = CreatureName(ent)
        if not name then return end
        -- a moment later, so the creature's own caption (if it has one for this) goes first
        timer.Simple(0.05, function() C.Say("[" .. name .. " " .. hit.verb .. "]", "monster", pos, true) end)
        return
    end

    local text = hit.text
    if hit.gun then
        local wep = GunOf(ent)
        local class = wep and wep:GetClass()
        local name = class and GUNS[class]
        if not name then name = hit.gun end
        if class == "weapon_mcpd_taser" then text = string.gsub(text, "magazine", "cartridge") end
        text = string.format(text, name)
    end
    C.Say(text, hit.kind, pos)
end)

-- gunfire from the addon's guns, by the weapon that fired
hook.Add("EntityFireBullets", "TBMG_Captions_Gunfire", function(ent, data)
    local wep = GunOf(ent)
    local text = wep and SHOT[wep:GetClass()]
    if not text then return end
    C.Say(text, "shot", data and data.Src or ent:GetPos())
end)
