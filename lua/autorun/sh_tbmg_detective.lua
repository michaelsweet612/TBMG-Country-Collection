--[[===========================================================================
    TBMG detective: who he is and what he wears
    ---------------------------------------------------------------------------
    An ordinary civilian in a plain bulletproof vest, with a holstered gun and a
    badge on his duty belt (painted by tools/people/detective.py). He drives the
    unmarked white car (ent_tbmg_detective_car). What he does at a scene is in
    autorun/server/sv_tbmg_detective.lua.
===========================================================================--]]

AddCSLuaFile()

TBMG_DETECTIVE = TBMG_DETECTIVE or {}
TBMG_DETECTIVE.Models = { "male_02", "male_04", "male_07", "female_02" }

CreateConVar("tbmg_detective_enabled", "1", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED),
    "A detective investigates dead bodies before The Coroner is called (1 = on [default], 0 = off).")

--- Put the vest, belt, holster and badge on a civilian or seated player-model body
function TBMG_DETECTIVE.Dress(ent)
    local name = string.match(string.lower(ent:GetModel() or ""), "([%w_]+)%.mdl$")
    if not table.HasValue(TBMG_DETECTIVE.Models, name) then return end
    for i, mat in ipairs(ent:GetMaterials()) do
        local low = string.lower(mat)
        if string.find(low, "citizen_sheet", 1, true) or string.find(low, "players_sheet", 1, true) then
            ent:SetSubMaterial(i - 1, "models/tbmg/people/detective_" .. name)
        end
    end
end

if CLIENT then
    language.Add("ent_tbmg_detective_car", "Detective Car")
end
