--[[===========================================================================
    "Suit 2": a second armour bar that comes from wearing a vest.
    Spawn an Armor: MCPD Vest or Armor: Civilian Vest (Entities tab), walk up and
    press E. You wear it (it shows on you) and the SUIT 2 box appears next to
    SUIT on the HUD at 100. It soaks up damage before your normal suit does. When
    it's used up it breaks, falls off you, and the box goes away.
===========================================================================--]]

if SERVER then AddCSLuaFile() end

TBMG_ARMOR = TBMG_ARMOR or {}
local A = TBMG_ARMOR

A.MAX     = 100
A.ABSORB  = 0.8                   -- how much of each hit the vest takes (the same share the HL2 suit takes)

-- style key (the gear in cl_tbmg_vest.lua) -> the entity you pick up
A.VESTS = {
    officer  = { class = "ent_tbmg_armor_mcpd",     label = "MCPD Vest" },
    civilian = { class = "ent_tbmg_armor_civilian", label = "Civilian Vest" },
}

--- how much Suit 2 somebody has left (0 when they are not wearing a vest)
function A.Get(ply)
    if not IsValid(ply) then return 0 end
    return ply:GetNWInt("TBMG_Suit2", 0)
end

function A.Style(ply)
    return IsValid(ply) and ply:GetNWString("TBMG_Suit2Style", "") or ""
end
