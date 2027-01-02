--[[ The addon's kill-feed icons (drawn by tools/icons/killicons.py).

     bite     teeth closing on somebody: the creatures that chew you but never swallow you
     digest   somebody shut in a rippling sac: swallowed, and left in there too long
     guns     the addon's own weapons ]]

if SERVER then
    AddCSLuaFile()

    --- What a digestion death is credited to, so the kill feed shows the stomach and not the
    --- creature's bite. The creature itself stays the attacker.
    function TBMG_DigestMark(captor)
        local mark = ents.Create("tbmg_kill_digest")
        if not IsValid(mark) then return captor end
        mark:Spawn()
        SafeRemoveEntityDelayed(mark, 1)
        return mark
    end
    return
end

local ORANGE = Color(235, 25, 25, 255)          -- kill icons are red

local function Icon(class, name)
    killicon.Add(class, "tbmg/killicons/" .. name, ORANGE)
end

for _, class in ipairs({
    "ent_barnacle_hydra", "ent_barnacle_plant", "ent_barnacle_sand",
    "ent_tbmg_angel", "ent_tbmg_carnivorous_plant", "ent_tbmg_carnivorous_platform", "ent_tbmg_civilian_gobbler", "ent_tbmg_furry_hostile",
    "ent_tbmg_headcrab_smart", "ent_tbmg_suspicious_flower", "ent_tbmg_suspicious_plant", "ent_tbmg_venus_flytrap", "ent_tbmg_giant_frog", "ent_tbmg_big_furry",
    "ent_tbmg_highland_worm", "ent_tbmg_queen_bee", "ent_tbmg_killer_bee", "ent_tbmg_ouroboros",
    "ent_tbmg_delta", "ent_tbmg_lambda", "ent_tbmg_worm", "ent_tbmg_honey_worm",
    "ent_tbmg_honey_bee", "ent_tbmg_harpy", "ent_tbmg_queen_harpy",
    "ent_tbmg_lamia", "ent_tbmg_lamia_mage", "ent_tbmg_arachne",
    "ent_tbmg_lizardman", "ent_tbmg_lizardman_general",
    "ent_tbmg_salamander", "ent_tbmg_cybele", "ent_tbmg_dryad", "ent_tbmg_undine",
    "ent_tbmg_hungry_housewife",
    "ent_zelda_ceiling_likelike", "ent_zelda_dekulike", "ent_zelda_firebaba", "ent_zelda_firebaba_head",
    "ent_zelda_likelike",
}) do
    Icon(class, "bite")
end

Icon("tbmg_kill_digest", "digest")
Icon("ent_tbmg_echidna_proj", "bite")

Icon("weapon_mcpd_glock", "glock")
Icon("weapon_mcpd_rifle", "rifle")
Icon("weapon_mcpd_beanbag", "beanbag")
Icon("weapon_mcpd_taser", "taser")
Icon("weapon_tbmg_ultra_minigun", "minigun")
Icon("weapon_tbmg_4blaster", "fourblaster")
Icon("ent_tbmg_4blaster_rocket", "fourblaster")
Icon("weapon_tbmg_big_grenade", "biggrenade")
Icon("ent_tbmg_big_grenade", "biggrenade")
Icon("weapon_tbmg_c4", "c4")
Icon("ent_tbmg_c4", "c4")
Icon("weapon_tbmg_breaching_shotgun", "breachshotgun")
Icon("weapon_tbmg_battering_ram", "batteringram")
Icon("weapon_tbmg_grenade50", "grenade50")
Icon("ent_tbmg_grenade50", "grenade50")
Icon("weapon_tbmg_fireworks", "fireworks")
Icon("ent_tbmg_firework", "fireworks")

-- every vehicle we made: somebody being hit by a car
for _, class in ipairs({
    "ent_mcpd_apc", "ent_mcpd_chopper", "ent_mcpd_cruiser", "ent_mcpd_semi", "ent_mcpd_suspect_car", "ent_mcpd_swat_van",
    "ent_tbmg_ambulance", "ent_tbmg_civilian_car", "ent_tbmg_coroner_van", "ent_tbmg_detective_car", "ent_tbmg_dot_cleaner",
    "ent_tbmg_dot_truck", "ent_tbmg_firetruck", "ent_tbmg_taxi", "ent_tbmg_truck_driver", "ent_tbmg_truck_trailer", "ent_tbmg_van",
}) do
    Icon(class, "car")
end
