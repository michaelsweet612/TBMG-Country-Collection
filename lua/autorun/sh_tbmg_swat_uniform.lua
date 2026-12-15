--[[ MCPD uniforms painted on the metrocop's own body:
       SWAT     matte black      (materials/models/tbmg/people/swat_police, made by tools/people/swat.py)
       officers dark blue        (materials/models/tbmg/people/mcpd_police, made by tools/people/officer.py)
     The patch, rank chevrons and badge are drawn on top by cl_tbmg_vest.lua. ]]

if SERVER then AddCSLuaFile() end

local SHEET = "models/tbmg/people/swat_police"
local BLUE  = "models/tbmg/people/mcpd_police"

local function Dress(ent, sheet)
    for i, m in ipairs(ent:GetMaterials()) do
        if string.find(string.lower(m), "metrocop_sheet", 1, true) then ent:SetSubMaterial(i - 1, sheet) end
    end
end

function TBMG_SWAT_Dress(ent) Dress(ent, SHEET) end

--- patrol officers, guards and parking officers wear dark blue
function TBMG_OFFICER_Dress(ent) Dress(ent, BLUE) end

-- bodies keep the uniform on
local function DressBody(owner, ragdoll)
    if not (IsValid(owner) and IsValid(ragdoll)) then return end
    if owner:GetNWBool("MCPD_IsSWAT", false) then
        TBMG_SWAT_Dress(ragdoll)
    elseif owner:GetNWBool("IsMCPDUnit", false) and not (owner:GetNWBool("MCPD_IsJuggernaut", false)
        or owner:GetNWBool("MCPD_IsUndercover", false) or owner:GetNWBool("TBMG_Riot", false)) then
        TBMG_OFFICER_Dress(ragdoll)
    end
end
hook.Add("CreateEntityRagdoll", "TBMG_SWAT_Uniform", DressBody)
hook.Add("CreateClientsideRagdoll", "TBMG_SWAT_Uniform", DressBody)
