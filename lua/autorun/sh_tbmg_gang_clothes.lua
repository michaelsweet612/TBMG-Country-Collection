--[[ Each gang wears its own color, painted on the citizens' own clothing sheet
     (materials/models/tbmg/people/gang_<colour>_<sex>, made by tools/people/gang.py). ]]

if SERVER then AddCSLuaFile() end

function TBMG_GANG_Dress(ent, colour)
    local sex = string.find(string.lower(ent:GetModel() or ""), "female", 1, true) and "female" or "male"
    for i, m in ipairs(ent:GetMaterials()) do
        if string.find(string.lower(m), "citizen_sheet", 1, true) then
            ent:SetSubMaterial(i - 1, "models/tbmg/people/gang_" .. colour .. "_" .. sex)
        end
    end
end

-- bodies keep their colors on
local function DressBody(owner, ragdoll)
    if not (IsValid(owner) and IsValid(ragdoll)) then return end
    local colour = (TBMG_SYNC and TBMG_SYNC.GetGang(owner)) or owner.TBMG_Gang or ""
    if colour ~= "" then TBMG_GANG_Dress(ragdoll, colour) end
end
hook.Add("CreateEntityRagdoll", "TBMG_Gang_Clothes", DressBody)
hook.Add("CreateClientsideRagdoll", "TBMG_Gang_Clothes", DressBody)
