-- ============================================================================
-- Angel is a scripted entity, not a real NPC, so every creature that hunts
-- "players and NPCs" used to walk straight past him. These helpers let the
-- creatures count him as prey, and let Angel find out who has hold of him.
-- ============================================================================

-- Creatures that keep their victim in their own mouth (the rest use stomachs)
local MOUTH_HOLDERS = {
    "ent_tbmg_venus_flytrap",
    "ent_tbmg_carnivorous_plant",
    "ent_tbmg_stalk_plant",
    "ent_tbmg_carnivorous_platform",
    "ent_zelda_dekulike",
    "ent_zelda_firebaba",
    "ent_zelda_firebaba_head",
    "ent_zelda_likelike",
}

-- Use in place of ent:IsNPC() wherever a creature looks for, holds or spits out food
function TBMG_IsNPC(ent)
    if not IsValid(ent) then return false end
    if ent:IsNPC() then return true end
    return ent.IsAngelWolf == true
        and not ent.IsDead
        and CurTime() >= (ent.PreyImmuneUntil or 0) -- just escaped
        and not IsValid(ent.HeldByGun)              -- on the physgun
        and not IsValid(ent.VoluntaryStomach)       -- keeping his owner company
end

-- Returns the creature holding this entity, and whether it can be punched free yet
function TBMG_FindHolder(ent)
    if BARNACLE_GIANT and BARNACLE_GIANT.IsNPCSwallowed(ent) then
        return BARNACLE_GIANT.GetNPCHolder(ent)
    end
    for _, class in ipairs(MOUTH_HOLDERS) do
        for _, creature in ipairs(ents.FindByClass(class)) do
            if creature.TrappedEnt == ent or creature.Victim == ent then
                return creature, true
            end
        end
    end
end
