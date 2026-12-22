--[[ MCPD uniforms baked onto the metrocop's own body texture (replicated natively via SetSubMaterial):
       SWAT             matte black     (materials/models/tbmg/people/swat_police,    tools/people/swat.py)
       officer (vestless) dark blue     (materials/models/tbmg/people/mcpd_police,    tools/people/officer.py)
       officer rank 1-3 dark blue+vest  (materials/models/tbmg/people/mcpd_officer_N, tools/people/officer.py)
       parking officer  blue+hi-vis vest(materials/models/tbmg/people/mcpd_parking,   tools/people/officer.py) ]]

if SERVER then AddCSLuaFile() end

local SHEET      = "models/tbmg/people/swat_police"
local BLUE_PLAIN = "models/tbmg/people/mcpd_police"
local PARKING    = "models/tbmg/people/mcpd_parking"
local RANKS      = {
    [1] = "models/tbmg/people/mcpd_officer_1",
    [2] = "models/tbmg/people/mcpd_officer_2",
    [3] = "models/tbmg/people/mcpd_officer_3",
}

local function Dress(ent, sheet)
    if not IsValid(ent) then return end
    for i, m in ipairs(ent:GetMaterials()) do
        if string.find(string.lower(m), "metrocop_sheet", 1, true) then
            ent:SetSubMaterial(i - 1, sheet)
        end
    end
end

local function ResolveOfficerSheet(ent, variant)
    if variant == "nogear" or variant == "plain" then return BLUE_PLAIN end
    if variant == "parking" then return PARKING end
    if variant == 2 or variant == "officer2" then return RANKS[2] end
    if variant == 3 or variant == "officer3" then return RANKS[3] end
    if variant == 1 or variant == "officer" then return RANKS[1] end

    local S = TBMG_SYNC
    if IsValid(ent) then
        local noGear = ent.MCPD_NoGear == true or (S and S.HasFlag(ent, S.F_MCPD_NOGEAR))
        if noGear then return BLUE_PLAIN end
        local isParking = ent.IsMCPDParkingOfficer == true or (S and S.HasFlag(ent, S.F_MCPD_PARKING))
        if isParking then return PARKING end
        local rank = ent.MCPDRank or (S and S.GetRank(ent, 1)) or 1
        return RANKS[rank] or RANKS[1]
    end
    return RANKS[1]
end

function TBMG_SWAT_Dress(ent) Dress(ent, SHEET) end

--- Patrol officers, area guards, parking officers, and vestless (MCPD_NoGear) officers.
--- Applies the matching baked texture via SetSubMaterial so Source replicates it natively in SP & MP.
function TBMG_OFFICER_Dress(ent, variant)
    Dress(ent, ResolveOfficerSheet(ent, variant))
end

-- Bodies keep the exact uniform + baked vest/rank texture on death
local function DressBody(owner, ragdoll)
    if not (IsValid(owner) and IsValid(ragdoll)) then return end
    local S = TBMG_SYNC
    local isSWAT = (S and S.HasFlag(owner, S.F_MCPD_SWAT)) or owner.IsMCPDSWAT == true
    if isSWAT then
        TBMG_SWAT_Dress(ragdoll)
        return
    end
    local isUnit = (S and S.HasFlag(owner, S.F_MCPD_UNIT)) or owner.IsMCPDUnit == true
    local skip = (S and (S.HasFlag(owner, S.F_MCPD_JUGG) or S.HasFlag(owner, S.F_MCPD_UNDERCOVER) or S.HasFlag(owner, S.F_RIOT)))
        or owner.IsMCPDJuggernaut == true or owner.IsMCPDUndercover == true or owner.TBMG_Riot == true
    if isUnit and not skip then
        Dress(ragdoll, ResolveOfficerSheet(owner))
    end
end
hook.Add("CreateEntityRagdoll", "TBMG_SWAT_Uniform", DressBody)
hook.Add("CreateClientsideRagdoll", "TBMG_SWAT_Uniform", DressBody)
