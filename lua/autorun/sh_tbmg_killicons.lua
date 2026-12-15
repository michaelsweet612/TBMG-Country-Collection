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

local ORANGE = Color(255, 80, 0, 255)          -- the game's own kill icon color

local function Icon(class, name)
    killicon.Add(class, "tbmg/killicons/" .. name, ORANGE)
end

for _, class in ipairs({
    "ent_barnacle_hydra", "ent_barnacle_plant", "ent_barnacle_sand",
    "ent_tbmg_angel", "ent_tbmg_carnivorous_plant", "ent_tbmg_carnivorous_platform", "ent_tbmg_civilian_gobbler", "ent_tbmg_furry_hostile",
    "ent_tbmg_headcrab_smart", "ent_tbmg_suspicious_flower", "ent_tbmg_suspicious_plant", "ent_tbmg_venus_flytrap",
    "ent_zelda_ceiling_likelike", "ent_zelda_dekulike", "ent_zelda_firebaba", "ent_zelda_firebaba_head",
    "ent_zelda_likelike",
}) do
    Icon(class, "bite")
end

Icon("tbmg_kill_digest", "digest")

Icon("weapon_mcpd_glock", "glock")
Icon("weapon_mcpd_rifle", "rifle")
Icon("weapon_mcpd_beanbag", "beanbag")
Icon("weapon_mcpd_taser", "taser")
Icon("weapon_tbmg_grenade50", "grenade50")
Icon("ent_tbmg_grenade50", "grenade50")
