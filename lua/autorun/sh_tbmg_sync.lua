--[[===========================================================================
    TBMG Unified Entity State Sync (Singleplayer & Multiplayer)
    ---------------------------------------------------------------------------
    Replaces legacy Entity:SetNW* flags/fields with one lightweight, delta-only
    net sync system that behaves identically in singleplayer and multiplayer:
      - All boolean role/gear/civilian/emergency flags packed into one 32-bit
        integer bitmask per entity (zero per-flag string keys).
      - Compact optional fields sent only when non-default or changed.
      - Per-tick coalesced delta broadcasts + EntityRemoved cleanup + full
        chunked snapshot for joining players (including off-PVS entities).
      - Entity-index recycling safety via per-entity reset bit on new entries.
===========================================================================--]]

if SERVER then AddCSLuaFile() end

TBMG_SYNC = TBMG_SYNC or {}
local S = TBMG_SYNC

-- ============================================================================
-- BITFLAG CONSTANTS (bits 0..28 — strictly non-negative in 32-bit LuaJIT bit)
-- ============================================================================

S.F_MCPD_UNIT       = bit.lshift(1, 0)
S.F_MCPD_SWAT       = bit.lshift(1, 1)
S.F_MCPD_JUGG       = bit.lshift(1, 2)
S.F_MCPD_AREAGUARD  = bit.lshift(1, 3)
S.F_MCPD_UNDERCOVER = bit.lshift(1, 4)
S.F_MCPD_PARKING    = bit.lshift(1, 5)
S.F_MCPD_NOGEAR     = bit.lshift(1, 6)
S.F_MCPD_DEAD       = bit.lshift(1, 7)  -- inverted Alive: 0 = alive, 1 = dead
S.F_MCPD_MANHACK    = bit.lshift(1, 8)
S.F_RIOT            = bit.lshift(1, 9)
S.F_BALLISTIC       = bit.lshift(1, 10)
S.F_AIMING          = bit.lshift(1, 11)
S.F_CIVILIAN        = bit.lshift(1, 12)
S.F_RPG_GANG        = bit.lshift(1, 13)
S.F_CRIMINAL        = bit.lshift(1, 14)
S.F_CROWBAR         = bit.lshift(1, 15)
S.F_GUN_DEALER      = bit.lshift(1, 16)
S.F_PROP_SHOP       = bit.lshift(1, 17)
S.F_SKETCHY_DEALER  = bit.lshift(1, 18)
S.F_BUILDER         = bit.lshift(1, 19)
S.F_RICH_CIV        = bit.lshift(1, 20)
S.F_BRICK_PHONE     = bit.lshift(1, 21)
S.F_DOT_WORKER      = bit.lshift(1, 22)
S.F_EMS             = bit.lshift(1, 23)
S.F_FIREFIGHTER     = bit.lshift(1, 24)
S.F_CORONER         = bit.lshift(1, 25)
S.F_SPRAYING_WATER  = bit.lshift(1, 26)
S.F_MEDIC_KNEELING  = bit.lshift(1, 27)
S.F_MEDIC_CPR       = bit.lshift(1, 28)

-- Field presence bits inside each delta / snapshot record (UInt(8))
local K_FLAGS   = bit.lshift(1, 0)
local K_RANK    = bit.lshift(1, 1)
local K_GANG    = bit.lshift(1, 2)
local K_SUIT2   = bit.lshift(1, 3)
local K_STEER   = bit.lshift(1, 4)
local K_AIMAT   = bit.lshift(1, 5)
local K_CIVTYPE = bit.lshift(1, 6)
local K_NAME    = bit.lshift(1, 7)

-- Compact enums (avoid sending repetitive strings across the wire)
local GANG_TO_ID = { [""] = 0, red = 1, green = 2, blue = 3 }
local ID_TO_GANG = { [0] = "", [1] = "red", [2] = "green", [3] = "blue" }

local SUIT2_TO_ID = { [""] = 0, light = 1, medium = 2, medium2 = 3, heavy = 4, juggernaut = 5 }
local ID_TO_SUIT2 = { [0] = "", [1] = "light", [2] = "medium", [3] = "medium2", [4] = "heavy", [5] = "juggernaut" }

local CIV_LIST = {
    "regular",
    "normal_gun_dealer",
    "sketchy_gun_dealer",
    "rpg_gang",
    "construction",
    "rich",
    "criminal",
    "sketchy_snitch",
    "sketchy_civ",
    "shop_normal",
    "shop_sketchy",
    "shop_detonate",
    "shop_computer",
    "hotdog_vendor",
    "gang_red",
    "gang_green",
    "gang_blue",
}
local CIV_TO_ID, ID_TO_CIV = { [""] = 0 }, { [0] = "" }
for i, id in ipairs(CIV_LIST) do
    CIV_TO_ID[id] = i
    ID_TO_CIV[i] = id
end

local CIV_DISPLAY = {
    regular            = { name = "Civilian",              key = "tbmg_regular_civilian" },
    normal_gun_dealer  = { name = "Normal Gun Dealer",     key = "tbmg_normal_gun_dealer" },
    sketchy_gun_dealer = { name = "Sketchy Gun Dealer",    key = "tbmg_sketchy_gun_dealer" },
    rpg_gang           = { name = "RPG Gang Member",       key = "tbmg_rpg_gang" },
    construction       = { name = "Construction Worker",   key = "tbmg_construction_worker" },
    rich               = { name = "Rich Civilian",         key = "tbmg_rich_civilian" },
    criminal           = { name = "Criminal",              key = "tbmg_criminal" },
    sketchy_snitch     = { name = "Sketchy Snitch",        key = "tbmg_sketchy_snitch" },
    sketchy_civ        = { name = "Sketchy Civilian",      key = "tbmg_sketchy_civilian" },
    shop_normal        = { name = "Normal Shop Dealer",    key = "tbmg_shop_normal" },
    shop_sketchy       = { name = "Sketchy Shop Dealer",   key = "tbmg_shop_sketchy" },
    shop_detonate      = { name = "Detonate Shop Dealer",  key = "tbmg_shop_detonate" },
    shop_computer      = { name = "Computer Shop Dealer",  key = "tbmg_shop_computer" },
    hotdog_vendor      = { name = "Hot Dog Vendor",        key = "ent_tbmg_hotdog_vendor" },
    gang_red           = { name = "Red Gang Member",       key = "tbmg_gang_red" },
    gang_green         = { name = "Green Gang Member",     key = "tbmg_gang_green" },
    gang_blue          = { name = "Blue Gang Member",      key = "tbmg_gang_blue" },
}

-- Local replicated state table: entIndex (number) -> record
S.State = S.State or {}
local State = S.State

-- ============================================================================
-- SHARED READ HELPERS (identical on SERVER & CLIENT, works off-PVS by entIndex)
-- ============================================================================

local function GetRec(entOrIdx)
    if isnumber(entOrIdx) then return State[entOrIdx] end
    if not IsValid(entOrIdx) then return nil end
    local idx = entOrIdx:EntIndex()
    if idx <= 0 then return nil end
    return State[idx]
end

function S.GetState(entOrIdx)
    return GetRec(entOrIdx)
end

function S.GetFlags(entOrIdx)
    local rec = GetRec(entOrIdx)
    return rec and rec.flags or 0
end

function S.HasFlag(entOrIdx, flagBit)
    local rec = GetRec(entOrIdx)
    return rec ~= nil and bit.band(rec.flags or 0, flagBit) ~= 0
end

function S.IsMCPD(entOrIdx)
    return S.HasFlag(entOrIdx, S.F_MCPD_UNIT)
end

function S.IsAlive(entOrIdx)
    return not S.HasFlag(entOrIdx, S.F_MCPD_DEAD)
end

function S.GetRank(entOrIdx, default)
    local rec = GetRec(entOrIdx)
    if rec and rec.rank and rec.rank > 0 then return rec.rank end
    return default or 1
end

function S.GetGang(entOrIdx)
    local rec = GetRec(entOrIdx)
    return rec and ID_TO_GANG[rec.gang or 0] or ""
end

function S.GetSuit2(entOrIdx)
    local rec = GetRec(entOrIdx)
    if not rec then return 0, 100, "" end
    local val = rec.suit2 or 0
    local maxVal = rec.suit2Max or 0
    local style = ID_TO_SUIT2[rec.suit2Style or 0] or ""
    return val, maxVal > 0 and maxVal or 100, style
end

function S.GetSteer(entOrIdx)
    local rec = GetRec(entOrIdx)
    return rec and rec.steer or 0
end

function S.GetAimAt(entOrIdx)
    local rec = GetRec(entOrIdx)
    return rec and rec.aimAt or nil
end

function S.GetCivType(entOrIdx)
    local rec = GetRec(entOrIdx)
    return rec and ID_TO_CIV[rec.civType or 0] or ""
end

function S.GetCivDisplay(typeId)
    return CIV_DISPLAY[typeId or ""]
end

function S.GetName(entOrIdx)
    local rec = GetRec(entOrIdx)
    return rec and rec.name or ""
end

-- ============================================================================
-- WIRE SERIALIZATION HELPERS (shared bit layout)
-- ============================================================================

local function WriteRecord(idx, rec, mask, isReset)
    net.WriteUInt(idx, 13)
    net.WriteBool(isReset == true)
    net.WriteUInt(mask, 8)
    if bit.band(mask, K_FLAGS) ~= 0 then
        net.WriteUInt(rec.flags or 0, 32)
    end
    if bit.band(mask, K_RANK) ~= 0 then
        net.WriteUInt(math.Clamp(rec.rank or 0, 0, 15), 4)
    end
    if bit.band(mask, K_GANG) ~= 0 then
        net.WriteUInt(rec.gang or 0, 2)
    end
    if bit.band(mask, K_SUIT2) ~= 0 then
        net.WriteUInt(math.Clamp(rec.suit2 or 0, 0, 16383), 14)
        net.WriteUInt(math.Clamp(rec.suit2Max or 0, 0, 16383), 14)
        net.WriteUInt(rec.suit2Style or 0, 3)
    end
    if bit.band(mask, K_STEER) ~= 0 then
        local q = math.Clamp(math.Round((rec.steer or 0) * 127), -127, 127)
        net.WriteInt(q, 9)
    end
    if bit.band(mask, K_AIMAT) ~= 0 then
        net.WriteVector(rec.aimAt or vector_origin)
    end
    if bit.band(mask, K_CIVTYPE) ~= 0 then
        net.WriteUInt(rec.civType or 0, 5)
    end
    if bit.band(mask, K_NAME) ~= 0 then
        net.WriteString(rec.name or "")
    end
end

local function ReadRecordInto(targetTable)
    local idx = net.ReadUInt(13)
    local isReset = net.ReadBool()
    local mask = net.ReadUInt(8)
    local rec = targetTable[idx]
    if isReset or not rec then
        rec = { flags = 0, rank = 0, gang = 0, suit2 = 0, suit2Max = 0, suit2Style = 0, steer = 0, civType = 0 }
        targetTable[idx] = rec
    end
    if bit.band(mask, K_FLAGS) ~= 0 then
        rec.flags = net.ReadUInt(32)
    end
    if bit.band(mask, K_RANK) ~= 0 then
        rec.rank = net.ReadUInt(4)
    end
    if bit.band(mask, K_GANG) ~= 0 then
        rec.gang = net.ReadUInt(2)
    end
    if bit.band(mask, K_SUIT2) ~= 0 then
        rec.suit2 = net.ReadUInt(14)
        rec.suit2Max = net.ReadUInt(14)
        rec.suit2Style = net.ReadUInt(3)
    end
    if bit.band(mask, K_STEER) ~= 0 then
        rec.steer = net.ReadInt(9) / 127
    end
    if bit.band(mask, K_AIMAT) ~= 0 then
        rec.aimAt = net.ReadVector()
    end
    if bit.band(mask, K_CIVTYPE) ~= 0 then
        rec.civType = net.ReadUInt(5)
    end
    if bit.band(mask, K_NAME) ~= 0 then
        rec.name = net.ReadString()
    end
    return idx, rec
end

-- ============================================================================
-- SERVER: STATE MUTATION, DELTA BATCHING, REMOVAL CLEANUP & JOIN SNAPSHOT
-- ============================================================================

if SERVER then
    util.AddNetworkString("TBMG_Sync_Delta")
    util.AddNetworkString("TBMG_Sync_Snap")
    util.AddNetworkString("TBMG_Sync_Req")

    local Dirty = {}       -- entIndex -> { mask = number, reset = bool }
    local Removed = {}     -- entIndex -> true
    local HasDirty = false
    local HasRemoved = false
    local SentSnap = {}    -- ply -> true

    local function EnsureRec(ent)
        if not IsValid(ent) then return nil, nil end
        local idx = ent:EntIndex()
        if idx <= 0 then return nil, nil end
        local rec = State[idx]
        if rec and rec.ent ~= ent then
            -- Entity index recycled before previous remove flushed: start fresh
            rec = nil
        end
        if not rec then
            rec = { ent = ent, flags = 0, rank = 0, gang = 0, suit2 = 0, suit2Max = 0, suit2Style = 0, steer = 0, civType = 0 }
            State[idx] = rec
            Removed[idx] = nil
            Dirty[idx] = { mask = 0, reset = true }
            HasDirty = true
        end
        return idx, rec
    end

    local function MarkDirty(idx, fieldBit)
        local d = Dirty[idx]
        if not d then
            d = { mask = fieldBit, reset = false }
            Dirty[idx] = d
        else
            d.mask = bit.bor(d.mask, fieldBit)
        end
        HasDirty = true
    end

    --- Replace the entire flag bitmask for an entity (only networks if changed).
    function S.SetFlags(ent, flags)
        flags = flags or 0
        local existing = IsValid(ent) and State[ent:EntIndex()]
        if not existing and flags == 0 then return end
        local idx, rec = EnsureRec(ent)
        if not idx then return end
        if rec.flags ~= flags then
            rec.flags = flags
            MarkDirty(idx, K_FLAGS)
        end
    end

    --- Set or clear one or more bits in an entity's bitmask (no-op if unchanged or false on untracked entity).
    function S.SetFlag(ent, flagBit, enabled)
        local isOn = (enabled == true)
        local existing = IsValid(ent) and State[ent:EntIndex()]
        if not isOn and (not existing or existing.ent ~= ent) then return end
        local idx, rec = EnsureRec(ent)
        if not idx then return end
        local nextFlags = isOn and bit.bor(rec.flags, flagBit) or bit.band(rec.flags, bit.bnot(flagBit))
        if nextFlags ~= rec.flags then
            rec.flags = nextFlags
            MarkDirty(idx, K_FLAGS)
        end
    end

    --- Batch-set an entity's initial/updated state in one call (zero redundant deltas).
    function S.SetEntity(ent, fields)
        if not fields then return end
        local idx, rec = EnsureRec(ent)
        if not idx then return end

        if fields.flags ~= nil and rec.flags ~= fields.flags then
            rec.flags = fields.flags
            MarkDirty(idx, K_FLAGS)
        end
        if fields.rank ~= nil then
            local r = math.Clamp(tonumber(fields.rank) or 0, 0, 15)
            if rec.rank ~= r then
                rec.rank = r
                MarkDirty(idx, K_RANK)
            end
        end
        if fields.gang ~= nil then
            local gid = GANG_TO_ID[fields.gang] or 0
            if rec.gang ~= gid then
                rec.gang = gid
                MarkDirty(idx, K_GANG)
            end
        end
        if fields.civType ~= nil then
            local cid = CIV_TO_ID[fields.civType] or 0
            if rec.civType ~= cid then
                rec.civType = cid
                MarkDirty(idx, K_CIVTYPE)
            end
        end
        if fields.name ~= nil then
            local nm = tostring(fields.name)
            if (rec.name or "") ~= nm then
                rec.name = nm
                MarkDirty(idx, K_NAME)
            end
        end
    end

    function S.SetRank(ent, rank)
        local r = math.Clamp(tonumber(rank) or 0, 0, 15)
        local idx, rec = EnsureRec(ent)
        if not idx then return end
        if rec.rank ~= r then
            rec.rank = r
            MarkDirty(idx, K_RANK)
        end
    end

    function S.SetGang(ent, colour)
        local gid = GANG_TO_ID[colour or ""] or 0
        local existing = IsValid(ent) and State[ent:EntIndex()]
        if gid == 0 and (not existing or existing.ent ~= ent) then return end
        local idx, rec = EnsureRec(ent)
        if not idx then return end
        if rec.gang ~= gid then
            rec.gang = gid
            MarkDirty(idx, K_GANG)
        end
    end

    function S.SetSuit2(ply, val, maxVal, style)
        val = math.Clamp(math.ceil(tonumber(val) or 0), 0, 16383)
        maxVal = math.Clamp(math.ceil(tonumber(maxVal) or 0), 0, 16383)
        local sid = SUIT2_TO_ID[style or ""] or 0
        local existing = IsValid(ply) and State[ply:EntIndex()]
        if val == 0 and maxVal == 0 and sid == 0 and (not existing or existing.ent ~= ply) then return end
        local idx, rec = EnsureRec(ply)
        if not idx then return end
        if rec.suit2 ~= val or rec.suit2Max ~= maxVal or rec.suit2Style ~= sid then
            rec.suit2 = val
            rec.suit2Max = maxVal
            rec.suit2Style = sid
            MarkDirty(idx, K_SUIT2)
        end
    end

    --- Update vehicle steering with deadzone (> 0.02 change, or snapping cleanly to 0).
    function S.SetSteer(ent, steer)
        steer = math.Clamp(tonumber(steer) or 0, -1, 1)
        if math.abs(steer) < 0.005 then steer = 0 end
        local existing = IsValid(ent) and State[ent:EntIndex()]
        if steer == 0 and (not existing or existing.ent ~= ent or (existing.steer or 0) == 0) then return end
        local idx, rec = EnsureRec(ent)
        if not idx then return end
        local last = rec.steer or 0
        if (steer == 0 and last ~= 0) or math.abs(steer - last) > 0.02 then
            rec.steer = steer
            MarkDirty(idx, K_STEER)
        end
    end

    --- Update officer aim state/target with meaningful movement threshold (DistToSqr > 64).
    function S.SetAim(ent, aiming, aimAt)
        local isAim = (aiming == true)
        local existing = IsValid(ent) and State[ent:EntIndex()]
        if not isAim and (not existing or existing.ent ~= ent) then return end
        local idx, rec = EnsureRec(ent)
        if not idx then return end
        local nextFlags = isAim and bit.bor(rec.flags, S.F_AIMING) or bit.band(rec.flags, bit.bnot(S.F_AIMING))
        if nextFlags ~= rec.flags then
            rec.flags = nextFlags
            MarkDirty(idx, K_FLAGS)
        end
        if isAim and aimAt then
            local prev = rec.aimAt
            if not prev or prev:DistToSqr(aimAt) > 64 then
                rec.aimAt = Vector(aimAt.x, aimAt.y, aimAt.z)
                MarkDirty(idx, K_AIMAT)
            end
        elseif not isAim then
            rec.aimAt = nil
        end
    end

    local function FullMaskFor(rec)
        local mask = 0
        if (rec.flags or 0) ~= 0 then mask = bit.bor(mask, K_FLAGS) end
        if (rec.rank or 0) ~= 0 then mask = bit.bor(mask, K_RANK) end
        if (rec.gang or 0) ~= 0 then mask = bit.bor(mask, K_GANG) end
        if (rec.suit2 or 0) ~= 0 or (rec.suit2Max or 0) ~= 0 or (rec.suit2Style or 0) ~= 0 then
            mask = bit.bor(mask, K_SUIT2)
        end
        if (rec.steer or 0) ~= 0 then mask = bit.bor(mask, K_STEER) end
        if rec.aimAt and bit.band(rec.flags or 0, S.F_AIMING) ~= 0 then
            mask = bit.bor(mask, K_AIMAT)
        end
        if (rec.civType or 0) ~= 0 then mask = bit.bor(mask, K_CIVTYPE) end
        if rec.name and rec.name ~= "" then mask = bit.bor(mask, K_NAME) end
        return mask
    end

    local MAX_PER_PACKET = 96

    local function FlushDeltas()
        if not HasDirty and not HasRemoved then return end

        local remList = {}
        if HasRemoved then
            for idx in pairs(Removed) do
                remList[#remList + 1] = idx
                Removed[idx] = nil
            end
            HasRemoved = false
        end

        local updList = {}
        if HasDirty then
            for idx, d in pairs(Dirty) do
                local rec = State[idx]
                if rec and IsValid(rec.ent) and d.mask ~= 0 then
                    updList[#updList + 1] = { idx = idx, rec = rec, mask = d.mask, reset = d.reset }
                end
                Dirty[idx] = nil
            end
            HasDirty = false
        end

        if #remList == 0 and #updList == 0 then return end

        -- Send removals + updates in bounded chunks so we never risk exceeding 64KB
        local rOff, uOff = 1, 1
        while rOff <= #remList or uOff <= #updList do
            local rEnd = math.min(#remList, rOff + MAX_PER_PACKET - 1)
            local rCount = rOff <= #remList and (rEnd - rOff + 1) or 0
            local uEnd = math.min(#updList, uOff + MAX_PER_PACKET - 1)
            local uCount = uOff <= #updList and (uEnd - uOff + 1) or 0

            net.Start("TBMG_Sync_Delta")
                net.WriteUInt(rCount, 12)
                for i = rOff, rEnd do
                    net.WriteUInt(remList[i], 13)
                end
                net.WriteUInt(uCount, 12)
                for i = uOff, uEnd do
                    local u = updList[i]
                    WriteRecord(u.idx, u.rec, u.mask, u.reset)
                end
            net.Broadcast()

            rOff = rEnd + 1
            uOff = uEnd + 1
        end
    end

    hook.Add("Tick", "TBMG_Sync_Flush", FlushDeltas)

    hook.Add("EntityRemoved", "TBMG_Sync_Cleanup", function(ent)
        if not IsValid(ent) then return end
        local idx = ent:EntIndex()
        local rec = State[idx]
        if rec and rec.ent == ent then
            State[idx] = nil
            Dirty[idx] = nil
            Removed[idx] = true
            HasRemoved = true
        end
    end)

    local function SendSnapshotTo(ply)
        if not IsValid(ply) or ply:IsBot() then return end
        SentSnap[ply] = true

        -- Prune any dead entries and collect live records
        local list = {}
        for idx, rec in pairs(State) do
            if IsValid(rec.ent) then
                local mask = FullMaskFor(rec)
                if mask ~= 0 then
                    list[#list + 1] = { idx = idx, rec = rec, mask = mask }
                end
            else
                State[idx] = nil
                Dirty[idx] = nil
            end
        end

        if #list == 0 then
            net.Start("TBMG_Sync_Snap")
                net.WriteBool(true)
                net.WriteUInt(0, 12)
            net.Send(ply)
            return
        end

        local off = 1
        while off <= #list do
            local fin = math.min(#list, off + MAX_PER_PACKET - 1)
            local count = fin - off + 1
            net.Start("TBMG_Sync_Snap")
                net.WriteBool(off == 1)
                net.WriteUInt(count, 12)
                for i = off, fin do
                    local item = list[i]
                    WriteRecord(item.idx, item.rec, item.mask, true)
                end
            net.Send(ply)
            off = fin + 1
        end
    end

    net.Receive("TBMG_Sync_Req", function(_, ply)
        if not IsValid(ply) then return end
        SendSnapshotTo(ply)
    end)

    hook.Add("PlayerInitialSpawn", "TBMG_Sync_JoinSnap", function(ply)
        -- Fallback in case client InitPostEntity handshake is delayed; deduplicated via SentSnap
        timer.Simple(1.0, function()
            if IsValid(ply) and not SentSnap[ply] then
                SendSnapshotTo(ply)
            end
        end)
    end)

    hook.Add("PlayerDisconnected", "TBMG_Sync_PlyCleanup", function(ply)
        SentSnap[ply] = nil
    end)

else
    -- ============================================================================
    -- CLIENT: APPLY SNAPSHOTS & DELTAS, SYNC ENTITY DISPLAY FIELDS, CLEANUP
    -- ============================================================================

    local function ApplyDisplayMetadata(idx, rec)
        local ent = Entity(idx)
        if not IsValid(ent) then return end
        if bit.band(rec.flags or 0, S.F_MCPD_UNIT) ~= 0 then
            local rank = (rec.rank and rec.rank > 0) and rec.rank or 1
            local ranks = MCPD_POLICE and MCPD_POLICE.Config and MCPD_POLICE.Config.Ranks
            local info = ranks and (ranks[rank] or ranks[1])
            ent.IsMCPDUnit = true
            ent.MCPDRank = rank
            if rec.name and rec.name ~= "" then
                ent.PrintName = rec.name
            elseif info then
                ent.PrintName = info.name
                ent.NPCName = info.key
            end
            if TBMG_EnforceOfficerUniform then
                TBMG_EnforceOfficerUniform(ent)
            end
        elseif (rec.civType or 0) > 0 then
            local info = CIV_DISPLAY[ID_TO_CIV[rec.civType] or ""]
            if info then
                ent.PrintName = (rec.name and rec.name ~= "") and rec.name or info.name
                ent.NPCName = info.key
            end
        elseif rec.name and rec.name ~= "" then
            ent.PrintName = rec.name
        end
    end

    net.Receive("TBMG_Sync_Delta", function()
        local rCount = net.ReadUInt(12)
        for _ = 1, rCount do
            local idx = net.ReadUInt(13)
            State[idx] = nil
        end
        local uCount = net.ReadUInt(12)
        for _ = 1, uCount do
            local idx, rec = ReadRecordInto(State)
            ApplyDisplayMetadata(idx, rec)
        end
    end)

    net.Receive("TBMG_Sync_Snap", function()
        local clearAll = net.ReadBool()
        if clearAll then
            for k in pairs(State) do State[k] = nil end
        end
        local count = net.ReadUInt(12)
        for _ = 1, count do
            local idx, rec = ReadRecordInto(State)
            ApplyDisplayMetadata(idx, rec)
        end
    end)

    hook.Add("OnEntityCreated", "TBMG_Sync_ApplyOnCreate", function(ent)
        if not IsValid(ent) then return end
        local idx = ent:EntIndex()
        local rec = idx > 0 and State[idx]
        if rec then
            ApplyDisplayMetadata(idx, rec)
        end
    end)

    -- Client state cleanup is driven authoritatively by server EntityRemoved -> TBMG_Sync_Delta
    -- (client-side EntityRemoved also fires when entities merely leave PVS in multiplayer, so
    -- preserving State[idx] until server removal keeps off-PVS HUD/radar state intact).

    hook.Add("InitPostEntity", "TBMG_Sync_RequestSnap", function()
        net.Start("TBMG_Sync_Req")
        net.SendToServer()
    end)
end
