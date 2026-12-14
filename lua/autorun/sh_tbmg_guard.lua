--[[===========================================================================
    TBMG armored trucks and their security guards
    ---------------------------------------------------------------------------
    Non-commercial: a plain truck, privately owned, driven by a civilian.
    Commercial: a company truck (TBMG Bank, Blink's or Lumis) driven by an armed
    security guard in that company's uniform (painted by tools/people/guard.py).
    A guard defends the truck: hijack it, shoot it up or shoot him, and he fights.
===========================================================================--]]

AddCSLuaFile()

TBMG_ARMORED = {                                  -- [vehicle model] = what it is
    armored_truck  = { name = "Armored Truck (Non-Commercial)" },
    armored_tbmg   = { name = "TBMG Bank Truck (Commercial)", company = "tbmg",   firm = "TBMG Bank" },
    armored_blinks = { name = "Blink's Truck (Commercial)",   company = "blinks", firm = "Blink's" },
    armored_lumis  = { name = "Lumis Truck (Commercial)",     company = "lumis",  firm = "Lumis" },
}

TBMG_GUARD = TBMG_GUARD or {}
TBMG_GUARD.Models = { "male_02", "male_04", "male_06", "male_08", "male_09", "female_02", "female_04" }

function TBMG_GUARD.RandomTruck()
    local keys = { "armored_tbmg", "armored_blinks", "armored_lumis" }
    return keys[math.random(1, #keys)]
end

--- Put a company's uniform on a citizen or player-model body
function TBMG_GUARD.Dress(ent, company)
    local sex = string.find(string.lower(ent:GetModel() or ""), "female", 1, true) and "female" or "male"
    for i, mat in ipairs(ent:GetMaterials()) do
        local name = string.lower(mat)
        if string.find(name, "citizen_sheet", 1, true) or string.find(name, "players_sheet", 1, true) then
            ent:SetSubMaterial(i - 1, "models/tbmg/people/guard_" .. company .. "_" .. sex)
        end
    end
end

if CLIENT then return end

local COPS = { "npc_metropolice", "npc_combine_s" }

--- A guard on foot. `name` is one of TBMG_GUARD.Models.
function TBMG_GUARD.Spawn(pos, yaw, company, name)
    local npc = ents.Create("npc_citizen")
    if not IsValid(npc) then return NULL end
    name = name or TBMG_GUARD.Models[math.random(1, #TBMG_GUARD.Models)]
    npc:SetPos(pos)
    npc:SetAngles(Angle(0, yaw or 0, 0))
    npc:SetModel("models/humans/group03/" .. name .. ".mdl")
    npc:SetKeyValue("citizentype", "4")          -- "unique": keeps the model it is given
    npc:SetKeyValue("spawnflags", "1048576")     -- doesn't tag along with players
    npc:Spawn()
    npc:Activate()
    TBMG_GUARD.Dress(npc, company)
    npc:SetHealth(160)
    npc:SetMaxHealth(160)
    npc:Give("weapon_pistol")
    npc:SetCurrentWeaponProficiency(WEAPON_PROFICIENCY_GOOD)

    local info = TBMG_ARMORED["armored_" .. company]
    npc.IsSecurityGuard, npc.TBMGCompany = true, company
    npc.PrintName = (info and info.firm or "Bank") .. " Security Guard"
    npc:SetNWString("PrintName", npc.PrintName)
    for _, class in ipairs(COPS) do npc:AddRelationship(class .. " D_LI 99") end     -- on the same side as the law
    for _, cop in ipairs(ents.FindByClass("npc_metropolice")) do
        if not TBMG_IsStockCop(cop) then cop:AddEntityRelationship(npc, D_LI, 99) end
    end
    return npc
end

--- Somebody has done something to the guard or the truck
function TBMG_GUARD.Alert(npc, attacker)
    if not IsValid(npc) or not IsValid(attacker) or attacker == npc then return end
    if not (attacker:IsPlayer() or attacker:IsNPC()) then return end
    npc:AddEntityRelationship(attacker, D_HT, 99)
    npc:SetEnemy(attacker)
    npc:UpdateEnemyMemory(attacker, attacker:GetPos())
    npc:SetSchedule(SCHED_COMBAT_FACE)
end

hook.Add("EntityTakeDamage", "TBMG_GuardFightsBack", function(ent, dmg)
    if ent.IsSecurityGuard then
        local who = dmg:GetAttacker()
        if IsValid(who) and who.IsSecurityGuard then return end
        TBMG_GUARD.Alert(ent, who)
    end
end)

hook.Add("CreateEntityRagdoll", "TBMG_GuardRagdoll", function(owner, rag)     -- still in uniform when down
    if IsValid(owner) and IsValid(rag) and owner.IsSecurityGuard then TBMG_GUARD.Dress(rag, owner.TBMGCompany) end
end)
