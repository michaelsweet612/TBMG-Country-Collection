--[[ MCPD SWAT wear a matte black uniform painted on the metrocop's own body
     (materials/models/tbmg/people/swat_police, made by tools/people/swat.py). ]]

if SERVER then AddCSLuaFile() end

local SHEET = "models/tbmg/people/swat_police"

function TBMG_SWAT_Dress(ent)
    for i, m in ipairs(ent:GetMaterials()) do
        if string.find(string.lower(m), "metrocop_sheet", 1, true) then ent:SetSubMaterial(i - 1, SHEET) end
    end
end

-- bodies keep the uniform on
local function DressBody(owner, ragdoll)
    if IsValid(owner) and IsValid(ragdoll) and owner:GetNWBool("MCPD_IsSWAT", false) then TBMG_SWAT_Dress(ragdoll) end
end
hook.Add("CreateEntityRagdoll", "TBMG_SWAT_Uniform", DressBody)
hook.Add("CreateClientsideRagdoll", "TBMG_SWAT_Uniform", DressBody)
