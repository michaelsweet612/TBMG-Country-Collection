--[[===========================================================================
    MCPD name tags. Every officer gets a silly one when they report for duty.
    cl_tbmg_vest.lua draws it, Dispatch calls them by it. The name lists and
    odds are in sh_tbmg_roe_config.lua.
===========================================================================--]]

local named = {}    -- officer -> name, so two on the street don't match

local function Surname()
    local total = 0
    for _, s in ipairs(TBMG_ROE.Surnames) do total = total + s.weight end
    local roll = math.random() * total
    for _, s in ipairs(TBMG_ROE.Surnames) do
        roll = roll - s.weight
        if roll <= 0 then return s.name end
    end
    return TBMG_ROE.Surnames[1].name
end

local function Pick(list) return list[math.random(#list)] end

-- returns the name, and the same name on the two lines the vest shows
local function Roll()
    if math.random(100) <= TBMG_ROE.RareChance then
        local name = Pick(TBMG_ROE.RareNames)
        local first, last = string.match(name, "^(.+) (%(.+%))$")
        if not first then first, last = string.match(name, "^(%S+) (.+)$") end
        return name, first and (first .. "\n" .. last) or name
    end
    local first, last = Pick(TBMG_ROE.Prefixes), Surname()
    if math.random(100) <= TBMG_ROE.SuffixChance then last = last .. " " .. Pick(TBMG_ROE.Suffixes) end
    return first .. " " .. last, first .. "\n" .. last
end

local units = {}     -- the numbers already on somebody's vest

--- what goes on the name tape: a short first name in capitals, or UNIT and a number when the name is too long
local function VestName(tag)
    local first = string.match(tag or "", "^[^\n]*") or ""
    if #first > 0 and #first <= 8 and not string.find(first, " ", 1, true) then return string.upper(first) end
    for _ = 1, 40 do
        local n = math.random(100, 999)
        if not units[n] then units[n] = true return "UNIT " .. n end
    end
    return "UNIT " .. math.random(100, 999)
end
TBMG_VestName = VestName

local function Taken(name)
    for ent, other in pairs(named) do
        if not IsValid(ent) then
            named[ent] = nil
        elseif other == name then
            return true
        end
    end
    return false
end

function TBMG_GiveNameTag(npc)
    if not IsValid(npc) or npc:GetNWString("MCPD_OfficerName", "") ~= "" then return end
    local name, tag = Roll()
    for _ = 1, 20 do
        if not Taken(name) then break end
        name, tag = Roll()
    end
    named[npc] = name
    npc:SetNWString("MCPD_OfficerName", name)
    npc:SetNWString("MCPD_NameTag", tag)
    npc:SetNWString("MCPD_VestName", VestName(tag))
end

--- What Dispatch calls this officer. Detectives and coroners get named here the first time.
function TBMG_OfficerName(ent)
    if not IsValid(ent) then return "a fellow officer" end
    if ent:IsPlayer() then return "Officer " .. ent:Nick() end
    TBMG_GiveNameTag(ent)
    return ent:GetNWString("MCPD_OfficerName", "a fellow officer")
end
