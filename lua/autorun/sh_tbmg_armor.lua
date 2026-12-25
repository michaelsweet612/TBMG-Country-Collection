--[[===========================================================================
    "Suit 2": a second armour bar that comes from wearing armour.
    Spawn one from the Entities tab (Armor: Light, Medium, Medium II, Heavy or
    Juggernaut), walk up and press E. You wear it (it shows on you) and the
    SUIT 2 box appears next to SUIT on the HUD, full. It soaks up damage before
    your normal suit does. When it's used up it breaks, falls off you, and the
    box goes away.
    Heavier armour has more in it: 100, 150, 200, 300 and 2000 (Juggernaut).
===========================================================================--]]

if SERVER then AddCSLuaFile() end

TBMG_ARMOR = TBMG_ARMOR or {}
local A = TBMG_ARMOR

A.ABSORB  = 0.9                   -- how much of each hit the armour takes; you feel the other tenth

-- tier -> the entity you pick up, how much it holds, and which gear it looks like (cl_tbmg_vest.lua)
A.VESTS = {
    light      = { class = "ent_tbmg_armor_light",      label = "Light Armor",      max = 100,  style = "civilian" },
    medium     = { class = "ent_tbmg_armor_medium",     label = "Medium Armor",     max = 150,  style = "officer" },
    medium2    = { class = "ent_tbmg_armor_medium2",    label = "Medium Armor II",  max = 200,  style = "plate" },
    heavy      = { class = "ent_tbmg_armor_heavy",      label = "Heavy Armor",      max = 300,  style = "heavy" },
    juggernaut = { class = "ent_tbmg_armor_juggernaut", label = "Juggernaut Armor", max = 2000, health = 1000, absorb = 1.0, soakAll = true, style = "juggernaut" },
}

--- how much a full set of this tier holds
function A.MaxOf(tier)
    local v = A.VESTS[tier]
    return v and v.max or 100
end

--- how much Suit 2 somebody has left (0 when they are not wearing a vest)
function A.Get(ply)
    if not (IsValid(ply) and TBMG_SYNC) then return 0 end
    local val = TBMG_SYNC.GetSuit2(ply)
    return val
end

--- which tier they are wearing ("" for none)
function A.Style(ply)
    if not (IsValid(ply) and TBMG_SYNC) then return "" end
    local _, _, style = TBMG_SYNC.GetSuit2(ply)
    return style
end

--- how much their armour held when it was new
function A.Max(ply)
    if not (IsValid(ply) and TBMG_SYNC) then return 100 end
    local _, maxVal = TBMG_SYNC.GetSuit2(ply)
    return maxVal
end
