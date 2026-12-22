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
    if not IsValid(ent) or not sheet or sheet == "" then return end
    for i, m in ipairs(ent:GetMaterials()) do
        if string.find(string.lower(m), "metrocop_sheet", 1, true) then
            local slot = i - 1
            if ent:GetSubMaterial(slot) ~= sheet then
                ent:SetSubMaterial(slot, sheet)
            end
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

local function ResolveUnitSheet(ent)
    if not IsValid(ent) then return nil end
    local S = TBMG_SYNC
    local isSWAT = (S and S.HasFlag(ent, S.F_MCPD_SWAT)) or ent.IsMCPDSWAT == true
    if isSWAT then return SHEET end
    local isUnit = (S and S.HasFlag(ent, S.F_MCPD_UNIT)) or ent.IsMCPDUnit == true
    if not isUnit then return nil end
    local skip = (S and (S.HasFlag(ent, S.F_MCPD_JUGG) or S.HasFlag(ent, S.F_MCPD_UNDERCOVER) or S.HasFlag(ent, S.F_RIOT)))
        or ent.IsMCPDJuggernaut == true or ent.IsMCPDUndercover == true or ent.TBMG_Riot == true
    if skip then return nil end
    return ResolveOfficerSheet(ent)
end

function TBMG_SWAT_Dress(ent)
    Dress(ent, SHEET)
    if SERVER and IsValid(ent) then
        timer.Simple(0.05, function()
            if IsValid(ent) then Dress(ent, SHEET) end
        end)
    end
end

--- Patrol officers, area guards, parking officers, and vestless (MCPD_NoGear) officers.
--- Applies the matching baked texture via SetSubMaterial so Source replicates it natively in SP & MP.
function TBMG_OFFICER_Dress(ent, variant)
    local sheet = ResolveOfficerSheet(ent, variant)
    Dress(ent, sheet)
    if SERVER and IsValid(ent) then
        timer.Simple(0.05, function()
            if IsValid(ent) then Dress(ent, sheet) end
        end)
    end
end

--- Client-side safety net: enforces the synced baked uniform on living MCPD units if a sub-material
--- override was delayed, dropped, or reset while spawning many officers at once.
function TBMG_EnforceOfficerUniform(ent)
    local sheet = ResolveUnitSheet(ent)
    if sheet then Dress(ent, sheet) end
end

if CLIENT then
    timer.Create("TBMG_EnforceOfficerUniforms", 1.5, 0, function()
        if not TBMG_SYNC then return end
        for _, ent in ipairs(ents.FindByClass("npc_metropolice")) do
            if IsValid(ent) and not ent:IsDormant() then
                TBMG_EnforceOfficerUniform(ent)
            end
        end
    end)
end

-- Bodies keep the exact uniform + baked vest/rank texture on death
local function DressBody(owner, ragdoll)
    if not (IsValid(owner) and IsValid(ragdoll)) then return end
    local sheet = ResolveUnitSheet(owner)
    if sheet then Dress(ragdoll, sheet) end
end
hook.Add("CreateEntityRagdoll", "TBMG_SWAT_Uniform", DressBody)
hook.Add("CreateClientsideRagdoll", "TBMG_SWAT_Uniform", DressBody)
