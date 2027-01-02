--[[===========================================================================
    MCPD — Main City Police Department (Server Logic + Prison System)
    ---------------------------------------------------------------------------
    Handles:
      1. Regular HL2 Metrocop appearance (NO black tint, NO Group Commander,
         NO clumping/escort following — officers stay spread out naturally!)
      2. Half-Life 2 Style 3-Strike Annoyance Escalation:
           - Strike 1 (0*): Instant baton smack without warning -> yells "Move back, right now!"
           - Strike 2 (0*): Yells "Final warning!" -> smacks with baton again
           - Strike 3 (1*, NO combat!): Yells "Hold it right there!" -> opens
             Surrender / Bribe ($5,000) menu!
      3. MCPD Prison Cell System:
           - Shooting at ground = 5 minutes (300s) | Being annoying = 1 hour (3600s)
           - Skybox-safe, ShouldCollide-isolated 3D Prison Cell with bars + Guard!
           - Press E on the Guard for: Bribe ($5,000), Request Prison Food
             (spawns edible `ent_mcpd_food`!), Play Tic-Tac-Toe (win = released!),
             or Never Mind!
      4. Active Combat Wanted Curve (2*+ when shooting an officer), single-at-a-time
         Overwatch PA, deployable/returning Manhacks, & toggleable reinforcements.
===========================================================================--]]

if not SERVER then return end

MCPD_POLICE = MCPD_POLICE or {}
local CONFIG = MCPD_POLICE.Config

-- ============================================================================
-- NETWORK STRINGS & SOUND PRECACHING
-- ============================================================================

util.AddNetworkString("MCPD_WantedUpdate")
util.AddNetworkString("MCPD_SurrenderPrompt")
util.AddNetworkString("MCPD_SurrenderChoice")
util.AddNetworkString("MCPD_PrisonState")
util.AddNetworkString("MCPD_OpenGuardMenu")
util.AddNetworkString("MCPD_PrisonAction")
util.AddNetworkString("MCPD_SixStarAlert")
util.AddNetworkString("MCPD_PullOverState")
util.AddNetworkString("MCPD_FalseReportAlert")
util.AddNetworkString("MCPD_OpenOfficerMenu")
util.AddNetworkString("MCPD_OfficerAction")
util.AddNetworkString("MCPD_SwatSurrenderPrompt")
util.AddNetworkString("MCPD_SwatStandoffState")
util.AddNetworkString("MCPD_SwatSurrenderChoice")

local function PrecacheMCPDSounds()
    if not CONFIG or not CONFIG.Sounds then return end
    for _, v in pairs(CONFIG.Sounds) do
        if istable(v) then
            for _, item in ipairs(v) do
                if isstring(item) then
                    util.PrecacheSound(item)
                elseif istable(item) and item.file then
                    util.PrecacheSound(item.file)
                end
            end
        elseif isstring(v) then
            util.PrecacheSound(v)
        end
    end
    util.PrecacheModel("models/weapons/w_smg1.mdl")
    util.PrecacheModel("models/weapons/w_irifle.mdl")
    util.PrecacheModel("models/weapons/w_pistol.mdl")
    util.PrecacheModel("models/manhack.mdl")
    util.PrecacheModel("models/hunter/plates/plate4x4.mdl")
    for i = 1, 3 do
        local rel = "npc_grigori_brother/mcpd_pullover_" .. i .. ".wav"
        resource.AddSingleFile("sound/" .. rel)
        util.PrecacheSound(rel)
    end
    util.PrecacheModel("models/props_c17/Fence01b.mdl")
    util.PrecacheModel("models/props_vehicles/car004a_physics.mdl")
    util.PrecacheModel("models/props_vehicles/car005a_physics.mdl")
    util.PrecacheModel("models/player/police.mdl")
    util.PrecacheModel("models/combine_helicopter.mdl")
    util.PrecacheModel("models/combine_apc.mdl")
    util.PrecacheModel("models/combine_super_soldier.mdl")
    util.PrecacheSound("ambient/alarms/klaxon1.wav")
    util.PrecacheSound("npc/attack_helicopter/aheli_rotor_loop1.wav")
    util.PrecacheSound("npc/attack_helicopter/aheli_weapon_fire_loop3.wav")
    util.PrecacheSound("npc/attack_helicopter/aheli_charge_up.wav")
    util.PrecacheSound("npc/attack_helicopter/aheli_crash_alert2.wav")
    util.PrecacheSound("ambient/alarms/apc_alarm_loop1.wav")
    util.PrecacheSound("vehicles/apc/apc_cruise_loop3.wav")
    util.PrecacheSound("npc/metropolice/vo/visceratordeployed.wav")
    util.PrecacheSound("npc/metropolice/vo/on1.wav")
    util.PrecacheSound("npc/metropolice/vo/off1.wav")
    util.PrecacheSound("weapons/stunstick/stunstick_fleshhit1.wav")
    util.PrecacheSound("weapons/stunstick/spark1.wav")
    util.PrecacheSound("items/ammo_pickup.wav")
end
PrecacheMCPDSounds()

-- ============================================================================
-- STATE TABLES, WALLET, & HELPERS
-- ============================================================================

local ActiveMCPD             = {} -- [NPC] = state
local ActiveMilitarySoldiers = {} -- [CombineSoldierNPC] = { target = ply, isElite = bool }
local EntityWanted           = {} -- [Player or Hostile NPC] = wantedState
local ImprisonedPlayers      = {} -- [Player] = prisonData
local DeployedManhacks       = {} -- [manhackEnt] = ownerOfficer
local HijackedVehicles       = {} -- [vehEnt] = { target = ply, rank = 1..5, nextEnd = t }
local ActiveSwatStandoffs    = {} -- [Player] = true while MCPD & SWAT hold fire & aim guns
local RecentDeadMCPD         = {} -- { { pos = Vector, expire = t }, ... } to suppress stock tiny health vials
local RecentThrownProps      = {} -- [propEnt] = { thrower = ply, expire = t, hitCops = {} }
local OverwatchBusyUntil     = 0
local SetWantedLevel         -- forward-declared for SurrenderChoice / OfficerAction
local SpawnMilitaryWave      -- forward-declared for Blame Target (6-8*!)
local BreakSwatStandoff      -- forward-declared for PlayerDeath / Release / FireBullets
local StartSwatStandoff      -- forward-declared for Wanted loop

local function SendPullOverState(ply, active, endTime)
    if not IsValid(ply) or not ply:IsPlayer() then return end
    ply:SetNWBool("MCPD_PullOverActive", active == true)
    net.Start("MCPD_PullOverState")
        net.WriteBool(active == true)
        net.WriteFloat(active and (endTime or (CurTime() + 15.0)) or 0)
    net.Send(ply)
end

local function ClearPullOverState(ply)
    if not IsValid(ply) or not ply:IsPlayer() then return end
    local w = EntityWanted[ply]
    if w and w.pullOverActive then
        w.pullOverActive      = false
        w.pullOverEnd         = 0
        w.pullOverStoppedSecs = 0
        SendPullOverState(ply, false, 0)
    end
end

local PEACEFUL_ALLY_CLASSES = {
    npc_citizen    = true,
    npc_alyx       = true,
    npc_barney     = true,
    npc_vortigaunt = true,
    npc_kleiner    = true,
    npc_eli        = true,
    npc_mossman    = true,
    npc_magnusson  = true,
    npc_dog        = true,
    npc_monk       = true,
}

local HOSTILE_MONSTER_CLASSES = {
    npc_zombie           = true,
    npc_zombie_torso     = true,
    npc_fastzombie       = true,
    npc_fastzombie_torso = true,
    npc_poisonzombie     = true,
    npc_zombine          = true,
    npc_headcrab         = true,
    npc_headcrab_fast    = true,
    npc_headcrab_black   = true,
    npc_antlion          = true,
    npc_antlionguard     = true,
    npc_antlion_worker   = true,
    npc_barnacle         = true,
    npc_leech            = true,
}

local INT32_MAX_CASH = 2147483647

local function FmtCash(n)
    if TBMG_FormatMoney then return TBMG_FormatMoney(n) end
    return "$" .. string.Comma(math.floor(tonumber(n) or 0))
end

local function GetPlayerCash(ply)
    if not IsValid(ply) then return 0 end
    if ply.MCPD_Cash == nil then
        local cap = TBMG_GetMaxPocketCash and TBMG_GetMaxPocketCash() or 999999
        ply.MCPD_Cash = math.min(CONFIG.StartingCash or 25000, cap)
    end
    return ply.MCPD_Cash
end

local function GetPlayerBank(ply)
    if not IsValid(ply) or not ply:IsPlayer() then return 0 end
    if TBMG_BANK and TBMG_BANK.GetBankBalance then
        return TBMG_BANK.GetBankBalance(ply)
    end
    return ply:GetNWInt("TBMG_BankBalance", 0)
end

local function SetPlayerCash(ply, amount)
    if not IsValid(ply) then return end
    local cap = TBMG_GetMaxPocketCash and TBMG_GetMaxPocketCash() or 999999
    local clamped = math.Clamp(math.floor(tonumber(amount) or 0), 0, cap)
    ply.MCPD_Cash = clamped
    ply:SetNWInt("MCPD_Cash", math.min(clamped, INT32_MAX_CASH))
    ply:SetNWString("MCPD_CashExact", string.format("%.0f", clamped))
    if TBMG_BANK and TBMG_BANK.RecordPocketCash then
        TBMG_BANK.RecordPocketCash(ply, ply.MCPD_Cash)
    end
end

--- Unified MCPD Police Payment Processor: supports BOTH physical Cash AND instant TBMG-Transfer!
local function ChargeCopPayment(ply, cost, payMethod, note)
    cost = math.max(0, math.floor(tonumber(cost) or 0))
    if payMethod == "tbmg_transfer" then
        if TBMG_BANK and TBMG_BANK.ChargeTBMGTransfer then
            local ok, remBank = TBMG_BANK.ChargeTBMGTransfer(ply, cost, note or "MCPD PAYMENT")
            return ok, remBank, "TBMG-Transfer"
        end
        return false, 0, "TBMG-Transfer"
    end
    local cash = GetPlayerCash(ply)
    if cash < cost then
        return false, cash, "Cash"
    end
    SetPlayerCash(ply, cash - cost)
    return true, GetPlayerCash(ply), "Cash"
end

function MCPD_POLICE.AddPlayerCash(ply, delta)
    if not IsValid(ply) then return 0 end
    local d = tonumber(delta) or 0
    local cur = GetPlayerCash(ply)
    local limitOn = (TBMG_IsPocketLimitEnabled == nil) or TBMG_IsPocketLimitEnabled()
    local cap = TBMG_GetMaxPocketCash and TBMG_GetMaxPocketCash() or 999999
    local rawTarget = cur + d
    SetPlayerCash(ply, rawTarget)
    if limitOn and d > 0 and rawTarget > cap then
        local now = CurTime()
        if now >= (ply.TBMG_NextWalletCapMsg or 0) then
            ply.TBMG_NextWalletCapMsg = now + 4.0
            if TBMG_NotifyMoney then
                TBMG_NotifyMoney(ply, "[TBMG Wallet] Pocket cash limit reached (" .. FmtCash(cap) .. " max)! Deposit extra cash via TBMG-Transfers at a nearby ATM!")
            end
        end
    end
    return GetPlayerCash(ply)
end
MCPD_POLICE.AddCash = MCPD_POLICE.AddPlayerCash

local function NewCrimeLedger()
    return {
        officerKills    = 0,
        civKills        = 0,
        firingAtOfficer = 0,
        shootingWeapon  = 0,
        tomfoolery      = 0,
        civHarass       = 0,
        gunfire         = 0,
        assaultCop      = 0,
        annoying        = 0,
        gunPoint        = 0,
        speeding        = 0,
        grandTheftAuto  = 0,
        falseReport     = 0,
        beingWanted     = 0,
    }
end

local CRIME_DISPLAY_ORDER = {
    { key = "civKills",        label = "Civilian Murder" },
    { key = "officerKills",    label = "Officer Murder" },
    { key = "firingAtOfficer", label = "Firing at an Officer" },
    { key = "shootingWeapon",  label = "Shooting a Weapon" },
    { key = "civHarass",       label = "Assault on a Civilian" },
    { key = "assaultCop",      label = "Assaulting an Officer" },
    { key = "gunfire",         label = "Unlawful Discharge Near Officer" },
    { key = "grandTheftAuto",  label = "Grand Theft Auto" },
    { key = "speeding",        label = "Reckless Speeding" },
    { key = "gunPoint",        label = "Pointing a Gun at an Officer" },
    { key = "annoying",        label = "Harassing an Officer" },
    { key = "tomfoolery",      label = "Tomfoolery" },
    { key = "falseReport",     label = "False Police Report" },
    { key = "beingWanted",     label = "Being Wanted" },
}

local function BuildCrimeRecordList(crimes)
    local out = {}
    if istable(crimes) then
        for _, def in ipairs(CRIME_DISPLAY_ORDER) do
            local cnt = math.floor(tonumber(crimes[def.key]) or 0)
            if cnt > 0 then
                out[#out + 1] = { name = def.label, count = cnt }
            end
        end
    end
    if #out == 0 then
        out[#out + 1] = { name = "Being Wanted", count = 1 }
    end
    return out
end

local function ResetCrimeLedger(w)
    if not w then return end
    w.crimes = NewCrimeLedger()
    w.lastCivHarassCrime = 0
    w.lastAssaultCrime   = 0
    w.lastShootCrimeTime = 0
    w.lastFireAtCopTime  = 0
end

--- Anyone on the force: on-duty players, MCPD units and soldiers, metrocops, guards and the coroner
function MCPD_POLICE.IsPolice(ent)
    if not IsValid(ent) then return false end
    if ent:IsPlayer() then return ent:GetNWBool("MCPD_PlayerOnDuty", false) end
    return ent:GetClass() == "npc_metropolice" or ent.IsMCPDUnit == true or ent.IsMCPDMilitary == true
        or ent.MCPD_IsPrisonGuard == true or ent.IsCoronerOfficer == true or ent.IsDetective == true
end

local function GetWantedState(ent)
    if not IsValid(ent) then return nil end
    local w = EntityWanted[ent]
    if not w then
        w = {
            stars               = 0,
            flashing            = false,
            strikes             = 0,
            lastStrikeTime      = 0,
            bugSeconds          = 0,
            offense             = "annoying",
            surrenderOfficer    = NULL,
            surrenderOpen       = false,
            graceUntil          = 0,
            kills               = 0,
            lastSeenTime        = 0,
            nextOverwatchPA     = 0,
            nextReinforce       = 0,
            crimes              = NewCrimeLedger(),
            lastCivHarassCrime  = 0,
            lastAssaultCrime    = 0,
            swatStandoffActive  = false,
            swatStandoffStart   = 0,
            swatStandoffPos     = nil,
            swatStandoffCop     = NULL,
            swatStandoffLowStar  = false,
            swatSurrenderUsed    = false,
            lastShotAtMcpd       = 0,
            afterSearchUntil     = 0,
            afterSearchPrevStars = 0,
            afterSearchLastPos   = nil,
            afterSearchSpotted   = 0,
            afterSearchNextSweep = 0,
            wantedOriginPos      = nil,
            areaBackupVehicles   = nil,
        }
        EntityWanted[ent] = w
    elseif not w.crimes then
        w.crimes = NewCrimeLedger()
    end
    return w
end

local function RecordCrime(ent, crimeKey, amount)
    local cvTrack = GetConVar("mcpd_track_crime_charges")
    if cvTrack and not cvTrack:GetBool() then return end
    if not IsValid(ent) then return end
    local w = GetWantedState(ent)
    if not w or not w.crimes then return end
    w.crimes[crimeKey] = (w.crimes[crimeKey] or 0) + (amount or 1)
end

local function FormatDurationShort(secs)
    secs = math.max(0, math.floor(secs or 0))
    local hrs = math.floor(secs / 3600)
    local mins = math.floor((secs % 3600) / 60)
    if hrs > 0 and mins > 0 then
        return hrs .. "h " .. mins .. "m"
    elseif hrs > 0 then
        return hrs .. (hrs == 1 and " Hour" or " Hours")
    else
        return math.max(1, mins) .. (mins == 1 and " Minute" or " Minutes")
    end
end

--- Adds up ALL crimes committed during the player's wanted spree!
--- Killing an officer = +1 hour automatically (5 kills for 4* = 5 hours!).
--- Harassing a civilian (+5 hours), gunfire (+1 hour), etc., all stack together!
local function ComputeAccumulatedSentence(ply, fallbackOffense)
    local w = GetWantedState(ply)
    local c = (w and w.crimes) or NewCrimeLedger()

    local total = 0
    local parts = {}

    if (c.officerKills or 0) > 0 then
        local s = c.officerKills * (CONFIG.SentenceOfficerKill or 3600)
        total = total + s
        parts[#parts + 1] = c.officerKills .. "x Officer Homicide (" .. FormatDurationShort(s) .. ")"
    end
    if (c.civHarass or 0) > 0 then
        local s = c.civHarass * (CONFIG.SentenceCivHarass or 18000)
        total = total + s
        parts[#parts + 1] = c.civHarass .. "x Civilian Harassment (" .. FormatDurationShort(s) .. ")"
    end
    if (c.civKills or 0) > 0 then
        local s = c.civKills * (CONFIG.SentenceCivKill or 3600)
        total = total + s
        parts[#parts + 1] = c.civKills .. "x Civilian Homicide (" .. FormatDurationShort(s) .. ")"
    end
    if (c.gunfire or 0) > 0 then
        local s = c.gunfire * (CONFIG.SentenceGunfire or 3600)
        total = total + s
        parts[#parts + 1] = c.gunfire .. "x Unlawful Gunfire (" .. FormatDurationShort(s) .. ")"
    end
    -- Only add Assaulting an Officer if no officer kills already superseded it!
    if (c.assaultCop or 0) > 0 and (c.officerKills or 0) == 0 then
        local s = c.assaultCop * (CONFIG.SentenceAssaultCop or 1800)
        total = total + s
        parts[#parts + 1] = "Assaulting an Officer (" .. FormatDurationShort(s) .. ")"
    end
    if (c.falseReport or 0) > 0 then
        local s = c.falseReport * (CONFIG.SentenceFalseReport or 1800)
        total = total + s
        parts[#parts + 1] = "False Report Warrant (" .. FormatDurationShort(s) .. ")"
    end
    if (c.annoying or 0) > 0 then
        local s = c.annoying * (CONFIG.SentenceAnnoying or 120)
        total = total + s
        parts[#parts + 1] = "Harassing Officer (" .. FormatDurationShort(s) .. ")"
    end
    if (c.gunPoint or 0) > 0 then
        local s = c.gunPoint * (CONFIG.SentenceGunPoint or 600)
        total = total + s
        parts[#parts + 1] = "Pointing a Gun at an Officer (" .. FormatDurationShort(s) .. ")"
    end
    if (c.speeding or 0) > 0 then
        local s = c.speeding * (CONFIG.SentenceAnnoying or 120)
        total = total + s
        parts[#parts + 1] = "Speeding (" .. FormatDurationShort(s) .. ")"
    end

    -- 4-Star / 5-Star floor: at least 5 Hours total sentence when surrendering to SWAT!
    if w and (w.stars or 0) >= 4 then
        local floorSec = CONFIG.Sentence4StarMin or 18000
        if total < floorSec then
            total = floorSec
            if #parts == 0 then
                parts[#parts + 1] = w.stars .. "★ Capital Malcompliance (" .. FormatDurationShort(floorSec) .. ")"
            end
        end
    end

    if total <= 0 then
        if fallbackOffense == "gunfire" then
            return CONFIG.SentenceGunfire or 3600, "Discharging a Weapon (1 Hour)"
        elseif fallbackOffense == "civ_harass" then
            return CONFIG.SentenceCivHarass or 18000, "Harassing an Innocent Civilian (5 Hours)"
        elseif fallbackOffense == "false_report" then
            return CONFIG.SentenceFalseReport or 1800, "False Report: Suspected Officer Homicide (30 Minutes)"
        elseif fallbackOffense == "speeding" then
            return CONFIG.SentenceAnnoying or 120, "Reckless Speeding (2 Minutes)"
        else
            return CONFIG.SentenceAnnoying or 120, "Harassing an Officer (2 Minutes)"
        end
    end

    local summary = table.concat(parts, " + ")
    if #summary > 140 then
        summary = string.sub(summary, 1, 137) .. "..."
    end
    return total, summary .. " — Total: " .. FormatDurationShort(total)
end

local function CountActiveMilitarySoldiers()
    local c = 0
    for npc, _ in pairs(ActiveMilitarySoldiers) do
        if IsValid(npc) and npc:Health() > 0 then
            c = c + 1
        else
            ActiveMilitarySoldiers[npc] = nil
        end
    end
    return c
end

local function CountActiveMCPD()
    local c = 0
    for npc, _ in pairs(ActiveMCPD) do
        if IsValid(npc) and npc:Health() > 0 then
            c = c + 1
        else
            ActiveMCPD[npc] = nil
        end
    end
    local total = c + CountActiveMilitarySoldiers()
    SetGlobalInt("MCPD_ActiveCount", total)
    return total
end

local function HasAnyCombatWanted()
    if MCPD_POLICE.IsCivilWarActive and MCPD_POLICE.IsCivilWarActive() then return true end
    for ent, w in pairs(EntityWanted) do
        if IsValid(ent) and ((w.stars or 0) >= 2 or (not ent:IsPlayer() and (w.stars or 0) >= 1)) then
            return true
        end
    end
    return false
end

local function SyncWantedEntity(ent, soundPath, captionText, isOverwatchPA)
    if not IsValid(ent) then return end
    local w = GetWantedState(ent)
    if not w then return end

    local stars = math.Clamp(w.stars or 0, 0, 8)
    local flashing = (w.flashing == true)

    ent:SetNWInt("MCPD_WantedStars", stars)
    ent:SetNWBool("MCPD_WantedFlashing", flashing)

    local finalSound = soundPath or ""
    local finalCaption = captionText or ""

    if isOverwatchPA and finalSound ~= "" then
        if MCPD_POLICE.IsCivilWarActive and MCPD_POLICE.IsCivilWarActive()
            and finalSound ~= "npc/overwatch/cityvoice/f_protectionresponse_5_spkr.wav"
        then
            -- Civil War Judgment Waiver voice lock: Overwatch ONLY broadcasts Judgment Waiver!
            finalSound = ""
            finalCaption = ""
        else
            local now = CurTime()
            if now < OverwatchBusyUntil then
                finalSound = ""
                finalCaption = ""
            else
                OverwatchBusyUntil = now + (CONFIG.OverwatchMinGlobalGap or 18.0)
            end
        end
    end

    if ent:IsPlayer() then
        net.Start("MCPD_WantedUpdate")
            net.WriteUInt(stars, 4)
            net.WriteBool(flashing)
            net.WriteString(finalSound)
            net.WriteString(finalCaption)
        net.Send(ent)
    elseif finalSound ~= "" then
        local pos = ent:GetPos()
        for _, ply in ipairs(player.GetAll()) do
            if IsValid(ply) and ply:GetPos():DistToSqr(pos) <= (2400 * 2400) then
                local pw = GetWantedState(ply)
                net.Start("MCPD_WantedUpdate")
                    net.WriteUInt(math.Clamp(pw.stars or 0, 0, 8), 4)
                    net.WriteBool(pw.flashing == true)
                    net.WriteString(finalSound)
                    net.WriteString(finalCaption)
                net.Send(ply)
            end
        end
    end
end

local function PickRandom(tbl)
    if not tbl or #tbl == 0 then return nil end
    return tbl[math.random(1, #tbl)]
end

local function PlayOfficerVoice(npc, soundOrList)
    if not IsValid(npc) or npc:Health() <= 0 then return end
    local snd = istable(soundOrList) and PickRandom(soundOrList) or soundOrList
    if not isstring(snd) or snd == "" then return end

    npc:EmitSound("npc/metropolice/vo/on1.wav", 80, 100, 0.75, CHAN_STATIC)
    npc:EmitSound(snd, 95, 100, 1.0, CHAN_AUTO)
    timer.Simple(1.35, function()
        if IsValid(npc) and npc:Health() > 0 then
            npc:EmitSound("npc/metropolice/vo/off1.wav", 78, 100, 0.65, CHAN_STATIC)
        end
    end)
end

-- ============================================================================
-- SAFE ONE-SHOT ANIMATIONS (GUARANTEED LAYER CLEANUP — ZERO FROZEN LEGS!)
-- ============================================================================

local function ClearOfficerAnimLayer(npc, state)
    if not state then return end
    if IsValid(npc) and state.activeLayer and state.activeLayer >= 0 then
        npc:SetLayerBlendIn(state.activeLayer, 0)
        npc:SetLayerBlendOut(state.activeLayer, 0)
        npc:SetLayerWeight(state.activeLayer, 0)
        npc:RemoveLayer(state.activeLayer)
    end
    state.activeLayer = -1
    state.playingAnim = false
    state.animEndTime = 0
end

local function PlayMCPDOneShot(npc, state, seqName, reversed, stopMovement, midDelay, midFn, endFn)
    if not IsValid(npc) or npc:Health() <= 0 or not state then return false end

    ClearOfficerAnimLayer(npc, state)

    local seq = npc:LookupSequence(seqName)
    if not seq or seq < 0 then
        if isfunction(midFn) then midFn() end
        if isfunction(endFn) then endFn() end
        return false
    end

    local dur = npc:SequenceDuration(seq)
    if not dur or dur <= 0.1 then dur = 0.85 end
    dur = math.Clamp(dur, 0.35, 2.2)

    if stopMovement then
        npc:StopMoving()
        npc:ClearSchedule()
    end

    local layer
    if reversed then
        layer = npc:AddGestureSequence(seq, false)
        if layer and layer >= 0 then
            npc:SetLayerLooping(layer, false)
            npc:SetLayerAutokill(layer, false)
            npc:SetLayerBlendIn(layer, 0)
            npc:SetLayerBlendOut(layer, 0)
            npc:SetLayerWeight(layer, 1.0)
            npc:SetLayerCycle(layer, 0.99)
            npc:SetLayerPlaybackRate(layer, -1.0)
        end
    else
        layer = npc:AddGestureSequence(seq, true)
        if layer and layer >= 0 then
            npc:SetLayerLooping(layer, false)
            npc:SetLayerAutokill(layer, true)
            npc:SetLayerBlendIn(layer, 0.08)
            npc:SetLayerBlendOut(layer, 0.12)
            npc:SetLayerWeight(layer, 1.0)
            npc:SetLayerCycle(layer, 0.0)
            npc:SetLayerPlaybackRate(layer, 1.0)
        end
    end

    state.animToken   = (state.animToken or 0) + 1
    local myToken     = state.animToken
    state.activeLayer = layer or -1
    state.playingAnim = true
    state.animEndTime = CurTime() + dur

    if midDelay and isfunction(midFn) then
        timer.Simple(midDelay, function()
            if not IsValid(npc) or npc:Health() <= 0 or ActiveMCPD[npc] ~= state then return end
            if state.animToken ~= myToken then return end
            midFn()
        end)
    end

    timer.Simple(dur + 0.03, function()
        if ActiveMCPD[npc] ~= state or state.animToken ~= myToken then return end
        ClearOfficerAnimLayer(npc, state)
        if isfunction(endFn) and IsValid(npc) and npc:Health() > 0 then
            endFn()
        end
    end)

    return true
end

local function SetMCPDWeapon(npc, state, wepClass, playDrawAnim)
    if not IsValid(npc) or npc:Health() <= 0 or not state then return end
    if state.isSWAT and wepClass == "weapon_smg1" then wepClass = "weapon_mcpd_rifle" end
    -- shot at during a stop: SWAT stay on the pistol until it's all over
    if state.swatSidearm and wepClass == "weapon_mcpd_rifle" then wepClass = "weapon_mcpd_glock" end
    local cur = npc:GetActiveWeapon()
    if state.isParking or state.noGear or npc.MCPD_NoGear then
        if IsValid(cur) then cur:Remove() end
        return
    end
    if wepClass == "" then
        if IsValid(cur) then cur:Remove() end
        return
    end
    if IsValid(cur) and cur:GetClass() == wepClass then return end

    if IsValid(cur) then cur:Remove() end
    local newWep = npc:Give(wepClass)
    if IsValid(newWep) then npc:SelectWeapon(wepClass) end

    if playDrawAnim and not IsValid(npc:GetEnemy()) and not HasAnyCombatWanted() then
        if wepClass == "weapon_mcpd_glock" or wepClass == "weapon_mcpd_taser" or wepClass == "weapon_pistol" then
            if not state.isUndercover then
                PlayMCPDOneShot(npc, state, "drawpistol", false, false)
            end
            npc:EmitSound("items/ammo_pickup.wav", 72, 108, 0.75, CHAN_ITEM)
        elseif wepClass == "weapon_smg1" or wepClass == "weapon_mcpd_rifle" or wepClass == "weapon_mcpd_beanbag" then
            npc:EmitSound("items/ammo_pickup.wav", 76, 98, 0.85, CHAN_ITEM)
        end
    end
end

local function GetEntityStars(ent)
    if not IsValid(ent) then return 0 end
    local w = EntityWanted[ent]
    local s = (w and w.stars) or 0
    if ent:IsNPC() then
        if ent.IsTBMGRPGGang then s = math.max(s, 5)
        elseif ent.IsFleeingChaseSuspect then s = math.max(s, 2) end
    end
    if MCPD_POLICE.IsCivilWarActive and MCPD_POLICE.IsCivilWarActive() then
        s = math.min(s, 4)
    end
    return s
end

local function ApplyMCPDRelationships(npc)
    if not IsValid(npc) then return end

    -- During a Global Apex Threat Emergency Truce, ALL crimes are suspended & every faction unites against the Apex Threat!
    if MCPD_POLICE.IsApexTruceActive and MCPD_POLICE.IsApexTruceActive() then
        local apexTarget = MCPD_POLICE.GetApexCombatTarget and MCPD_POLICE.GetApexCombatTarget() or NULL
        for _, ply in ipairs(player.GetAll()) do
            if IsValid(ply) then
                npc:AddEntityRelationship(ply, D_LI, 99)
                if npc:GetEnemy() == ply then npc:SetEnemy(NULL) end
            end
        end
        for _, other in ipairs(ents.GetAll()) do
            if IsValid(other) and other ~= npc and other:IsNPC() then
                if IsValid(apexTarget) and (other == apexTarget or other == MCPD_POLICE.ActiveApexThreat) then
                    npc:AddEntityRelationship(other, D_HT, 99)
                else
                    npc:AddEntityRelationship(other, D_LI, 99)
                    other:AddEntityRelationship(npc, D_LI, 99)
                    if npc:GetEnemy() == other then npc:SetEnemy(NULL) end
                end
            end
        end
        if IsValid(apexTarget) then
            npc:AddEntityRelationship(apexTarget, D_HT, 99)
            npc:UpdateEnemyMemory(apexTarget, apexTarget:GetPos())
            npc:SetEnemy(apexTarget)
        end
        return
    end

    -- Original Clean Engagement Rules:
    --   • During Civil War: shoot-on-sight lethal force against ALL wanted suspects (zero arrests!)
    --   • 0-1 Star: non-lethal (officers NEVER shoot at 1 Star — arrest/surrender only!)
    --   • 2-8 Stars: officers treat ALL 2+ star suspects as hostile equally (no star-priority ignoring!)
    local isCivilWar = MCPD_POLICE.IsCivilWarActive and MCPD_POLICE.IsCivilWarActive() or false
    -- Class-level baseline so native HL2 npc_metropolice perception stays crisp & instant
    npc:AddRelationship(isCivilWar and "npc_citizen D_HT 99" or "npc_citizen D_LI 90")
    npc:AddRelationship("npc_metropolice D_LI 99")
    npc:AddRelationship("npc_combine_s D_LI 99")

    for _, ply in ipairs(player.GetAll()) do
        if IsValid(ply) then
            if ply:GetNWBool("MCPD_PlayerOnDuty", false) then
                npc:AddEntityRelationship(ply, D_LI, 99)
                if npc:GetEnemy() == ply then npc:SetEnemy(NULL) end
            else
                local s = GetEntityStars(ply)
                local useNonLethal = MCPD_POLICE.ShouldUseNonLethalOn and MCPD_POLICE.ShouldUseNonLethalOn(ply)
                if useNonLethal and not ImprisonedPlayers[ply] then
                    npc:AddEntityRelationship(ply, D_NU, 99)
                    if npc:GetEnemy() == ply then npc:SetEnemy(NULL) end
                elseif ((isCivilWar and s >= 1) or s >= 2) and not ImprisonedPlayers[ply] then
                    npc:AddEntityRelationship(ply, D_HT, 99)
                else
                    npc:AddEntityRelationship(ply, D_LI, 99)
                end
            end
        end
    end

    for _, other in ipairs(ents.GetAll()) do
        if IsValid(other) and other ~= npc and other:IsNPC() then
            local s = GetEntityStars(other)
            local proxyOwner = other.MCPD_WantedProxyOwner
            local proxyStars = IsValid(proxyOwner) and GetEntityStars(proxyOwner) or 0
            if other.IsMCPDUnit or other.IsMCPDMilitary or other.MCPD_Owner or other.MCPD_IsPrisonGuard then
                npc:AddEntityRelationship(other, D_LI, 99)
                other:AddEntityRelationship(npc, D_LI, 99)
            elseif (MCPD_POLICE.ShouldUseNonLethalOn and MCPD_POLICE.ShouldUseNonLethalOn(other)) then
                -- Non-lethal arrest mode active for this wanted humanoid NPC: keep disciplined standoff (no premature lethal shots!)
                npc:AddEntityRelationship(other, D_NU, 99)
                if npc:GetEnemy() == other then npc:SetEnemy(NULL) end
            elseif other.IsTBMGRPGGang or other.IsFleeingChaseSuspect or s >= 1 or proxyStars >= 1 or (other.BG_BullseyeOwner and IsValid(other.BG_BullseyeOwner) and not other.BG_BullseyeOwner.IsDead) then
                -- Wanted NPCs, custom entity proxies, & hostile creature bullseyes (Venus Flytrap, Like Like, Deku Like, Leech, Fire Baba, Barnacles, Hydra) -> shoot on sight!
                npc:AddEntityRelationship(other, D_HT, 99)
                other:AddEntityRelationship(npc, D_HT, 99)
            elseif PEACEFUL_ALLY_CLASSES[other:GetClass()] and not other.IsGrigoriBrotherHostile and not other.IsTBMGRPGGang and not other.IsSketchyGunDealer and not other.IsFleeingChaseSuspect then
                npc:AddEntityRelationship(other, D_LI, 90)
                other:AddEntityRelationship(npc, D_LI, 90)
            elseif HOSTILE_MONSTER_CLASSES[other:GetClass()] then
                npc:AddEntityRelationship(other, D_HT, 99)
                other:AddEntityRelationship(npc, D_HT, 99)
            end
        end
    end
end

-- ============================================================================
-- MCPD PRISON CELL SYSTEM (SKYBOX-SAFE, ISOLATED COLLISION, GUARD, FOOD, TTT!)
-- ============================================================================

local function FindSafePrisonOrigin(fallbackPos)
    local wMins, wMaxs = game.GetWorld():GetModelBounds()
    if not wMins or not wMaxs then
        return fallbackPos + Vector(0, 0, 900)
    end

    local skyCams = ents.FindByClass("sky_camera")
    local pad = 340
    local minX, maxX = wMins.x + pad, wMaxs.x - pad
    local minY, maxY = wMins.y + pad, wMaxs.y - pad
    local minZ, maxZ = wMins.z + 260, wMaxs.z - 260

    local function IsClear(center)
        if not util.IsInWorld(center) or not util.IsInWorld(center + Vector(0, 0, 145)) then return false end
        for _, cam in ipairs(skyCams) do
            if IsValid(cam) and cam:GetPos():DistToSqr(center) < (2400 * 2400) then return false end
        end
        local downTr = util.TraceLine({
            start  = center,
            endpos = center - Vector(0, 0, 680),
            mask   = MASK_SOLID_BRUSHONLY,
        })
        if downTr.Hit and (center.z - downTr.HitPos.z) < 520 then return false end
        local tr = util.TraceHull({
            start  = center + Vector(0, 0, 12),
            endpos = center + Vector(0, 0, 145),
            mins   = Vector(-150, -150, 0),
            maxs   = Vector( 150,  150, 16),
            mask   = MASK_SOLID_BRUSHONLY,
        })
        return (not tr.Hit) and (not tr.StartSolid) and (not tr.AllSolid)
    end

    if maxX > minX and maxY > minY and maxZ > minZ then
        local highZ = Lerp(0.80, minZ, maxZ)
        for _ = 1, 32 do
            local cand = Vector(math.Rand(minX, maxX), math.Rand(minY, maxY), math.Clamp(highZ + math.Rand(-260, 100), minZ, maxZ))
            if IsClear(cand) then return cand end
        end
        for zOff = 800, 2200, 260 do
            local cand = Vector(fallbackPos.x, fallbackPos.y, math.min(fallbackPos.z + zOff, maxZ))
            if IsClear(cand) then return cand end
        end
    end
    return fallbackPos + Vector(0, 0, 24)
end

local function CreatePrisonPart(ownerPly, mdl, pos, ang, mat, col)
    local ent = ents.Create("prop_physics")
    if not IsValid(ent) then return nil end
    ent:SetModel(mdl)
    ent:SetPos(pos)
    ent:SetAngles(ang)
    ent:Spawn()
    ent:Activate()
    if mat then ent:SetMaterial(mat) end
    if col then ent:SetColor(col) end
    ent:SetCustomCollisionCheck(true)
    ent:SetNWBool("MCPD_IsPrisonWall", true)
    ent:SetNWEntity("MCPD_PrisonOwner", ownerPly)
    ent.PhysgunDisabled = true
    ent.DoNotDuplicate  = true
    ent.MCPD_PrisonPart = true

    local phys = ent:GetPhysicsObject()
    if IsValid(phys) then
        phys:EnableMotion(false)
        phys:Sleep()
    end
    return ent
end

local function SyncPrisonState(ply, pData)
    if not IsValid(ply) then return end
    net.Start("MCPD_PrisonState")
        if pData then
            net.WriteBool(true)
            net.WriteFloat(math.max(0, (pData.releaseTime or 0) - CurTime()))
            net.WriteString(pData.reasonText or "MCPD Detention")
            net.WriteInt(GetPlayerCash(ply), 32)
            net.WriteEntity(IsValid(pData.guard) and pData.guard or NULL)
        else
            net.WriteBool(false)
            net.WriteFloat(0)
            net.WriteString("")
            net.WriteInt(GetPlayerCash(ply), 32)
            net.WriteEntity(NULL)
        end
    net.Send(ply)
end

local function ReleaseFromPrison(ply, wasBribeOrWin)
    local pData = ImprisonedPlayers[ply]
    if not pData then return end

    ImprisonedPlayers[ply] = nil

    for _, part in ipairs(pData.parts or {}) do
        if IsValid(part) then part:Remove() end
    end
    if IsValid(pData.guard) then
        pData.guard:Remove()
    end

    if IsValid(ply) then
        ply:SetNWBool("MCPD_InPrison", false)
        ply:SetNWEntity("MCPD_PrisonOwner", NULL)
        ply:CollisionRulesChanged()
        ply.MCPD_WeaponsLocked = false

        if ply:Alive() then
            ply:SetMoveType(MOVETYPE_WALK)
            if pData.returnPos then
                ply:SetPos(pData.returnPos + Vector(0, 0, 8))
            end
            ply:SetVelocity(Vector(0, 0, 0))

            -- Restore full original loadout & ammo!
            ply:StripWeapons()
            ply:RemoveAllAmmo()
            for _, wInfo in ipairs(pData.savedWeapons or {}) do
                local given = ply:Give(wInfo.class, true)
                if IsValid(given) then
                    if wInfo.clip1 and wInfo.clip1 >= 0 then given:SetClip1(wInfo.clip1) end
                    if wInfo.clip2 and wInfo.clip2 >= 0 then given:SetClip2(wInfo.clip2) end
                end
            end
            for ammoId, count in pairs(pData.savedAmmo or {}) do
                ply:SetAmmo(count, ammoId)
            end
            if pData.savedActive and pData.savedActive ~= "" and ply:HasWeapon(pData.savedActive) then
                ply:SelectWeapon(pData.savedActive)
            end
        end

        local w = GetWantedState(ply)
        if w then
            w.stars             = 0
            w.strikes           = 0
            w.whacks = nil
            w.bugSeconds        = 0
            w.surrenderOpen     = false
            w.swatSurrenderUsed = false
            w.graceUntil        = CurTime() + 8.0
            ResetCrimeLedger(w)
        end
        SyncWantedEntity(ply, "", "", false)
        SyncPrisonState(ply, nil)
    end
end

local function SendPlayerToPrison(ply, offense)
    if not IsValid(ply) or not ply:Alive() then return end
    if ImprisonedPlayers[ply] then return end

    local wPrev = GetWantedState(ply)
    local crimeRecord = BuildCrimeRecordList(wPrev and wPrev.crimes)
    local hasMultiCrimes = false
    if wPrev and wPrev.crimes then
        local c = wPrev.crimes
        hasMultiCrimes = (offense == "accumulated")
            or ((wPrev.stars or 0) >= 2)
            or ((c.officerKills or 0) > 0)
            or ((c.civKills or 0) > 0)
            or (((c.civHarass or 0) + (c.gunfire or 0) + (c.annoying or 0) + (c.falseReport or 0)) >= 2)
    end

    local duration, reasonTxt
    if hasMultiCrimes then
        duration, reasonTxt = ComputeAccumulatedSentence(ply, offense)
    elseif offense == "gunfire" then
        duration  = CONFIG.SentenceGunfire or 3600
        reasonTxt = "Discharging a Weapon (1 Hour)"
    elseif offense == "civ_harass" then
        duration  = CONFIG.SentenceCivHarass or 18000
        reasonTxt = "Harassing an Innocent Civilian (5 Hours)"
    elseif offense == "false_report" then
        duration  = CONFIG.SentenceFalseReport or 1800
        reasonTxt = "False Report: Suspected Officer Homicide (30 Minutes)"
    elseif offense == "speeding" then
        duration  = CONFIG.SentenceAnnoying or 120
        reasonTxt = "Reckless Speeding (2 Minutes)"
    elseif offense == "handcuffed" then
        duration  = CONFIG.SentenceAnnoying or 120
        reasonTxt = "Arrested in Handcuffs (2 Minutes)"
    elseif offense == "nonlethal_arrest" then
        duration  = CONFIG.SentenceAnnoying or 120
        reasonTxt = "Arrested by MCPD — Non-Lethal Takedown (2 Minutes)"
    else
        duration  = CONFIG.SentenceAnnoying or 120
        reasonTxt = "Harassing an Officer (2 Minutes)"
    end
    ClearPullOverState(ply)

    -- Snapshot & confiscate weapons during prison stay
    local savedWeapons, savedAmmo = {}, {}
    local activeWep = ply:GetActiveWeapon()
    local savedActive = IsValid(activeWep) and activeWep:GetClass() or ""
    for _, wep in ipairs(ply:GetWeapons()) do
        if IsValid(wep) then
            savedWeapons[#savedWeapons + 1] = { class = wep:GetClass(), clip1 = wep:Clip1(), clip2 = wep:Clip2() }
        end
    end
    for ammoId, cnt in pairs(ply:GetAmmo() or {}) do
        if cnt > 0 then savedAmmo[ammoId] = cnt end
    end

    local cellOrigin = FindSafePrisonOrigin(ply:GetPos())
    local parts = {}

    -- Build clean 3D Prison Cell (floor, ceiling, 3 concrete walls, prison bar gate + guard floor outside!)
    local plate = "models/hunter/plates/plate4x4.mdl" -- ~190 x 190
    local concrete = "phoenix_storms/concrete1"
    local darkWall = Color(145, 150, 158)

    parts[#parts + 1] = CreatePrisonPart(ply, plate, cellOrigin + Vector(0, 0, -2),     Angle(0, 0, 0),   concrete, Color(130, 134, 140)) -- Cell Floor
    parts[#parts + 1] = CreatePrisonPart(ply, plate, cellOrigin + Vector(188, 0, -2),   Angle(0, 0, 0),   concrete, Color(120, 124, 130)) -- Guard Walkway Floor
    parts[#parts + 1] = CreatePrisonPart(ply, plate, cellOrigin + Vector(0, 0, 144),    Angle(0, 0, 0),   concrete, Color(115, 118, 125)) -- Ceiling
    parts[#parts + 1] = CreatePrisonPart(ply, plate, cellOrigin + Vector(188, 0, 144),  Angle(0, 0, 0),   concrete, Color(115, 118, 125)) -- Guard Ceiling
    parts[#parts + 1] = CreatePrisonPart(ply, plate, cellOrigin + Vector(-94, 0, 72),   Angle(90, 0, 0),  concrete, darkWall)             -- Back Wall
    parts[#parts + 1] = CreatePrisonPart(ply, plate, cellOrigin + Vector(0,  94, 72),   Angle(90, 90, 0), concrete, darkWall)             -- Left Wall
    parts[#parts + 1] = CreatePrisonPart(ply, plate, cellOrigin + Vector(0, -94, 72),   Angle(90, 90, 0), concrete, darkWall)             -- Right Wall
    parts[#parts + 1] = CreatePrisonPart(ply, plate, cellOrigin + Vector(280, 0, 72),   Angle(90, 0, 0),  concrete, darkWall)             -- Far Guard Wall
    parts[#parts + 1] = CreatePrisonPart(ply, plate, cellOrigin + Vector(188, 94, 72),  Angle(90, 90, 0), concrete, darkWall)             -- Guard Left Wall
    parts[#parts + 1] = CreatePrisonPart(ply, plate, cellOrigin + Vector(188, -94, 72), Angle(90, 90, 0), concrete, darkWall)             -- Guard Right Wall

    -- Prison Bars separating cell (+X = 94) from the MCPD Guard standing outside!
    parts[#parts + 1] = CreatePrisonPart(ply, "models/props_c17/Fence01b.mdl", cellOrigin + Vector(94, -46, 62), Angle(0, 0, 0), nil, Color(90, 96, 105))
    parts[#parts + 1] = CreatePrisonPart(ply, "models/props_c17/Fence01b.mdl", cellOrigin + Vector(94,  46, 62), Angle(0, 0, 0), nil, Color(90, 96, 105))

    -- Spawn the friendly MCPD Prison Guard standing right outside your cell bars!
    local guard = ents.Create("npc_metropolice")
    if IsValid(guard) then
        guard:SetPos(cellOrigin + Vector(148, 0, 4))
        guard:SetAngles(Angle(0, 180, 0))
        guard:SetKeyValue("weapondrawn", "0")
        guard:SetKeyValue("SquadName", "mcpd_prison_guard")
        guard:Spawn()
        guard:Activate()
        if TBMG_OFFICER_Dress then TBMG_OFFICER_Dress(guard, 1) end
        guard:Give("weapon_stunstick")
        guard:AddEntityRelationship(ply, D_LI, 99)
        guard:SetNPCState(NPC_STATE_IDLE)
        guard:SetMoveType(MOVETYPE_NONE) -- Stands watch right beside your bars
        guard:SetNWBool("MCPD_IsPrisonGuard", true)
        guard:SetNWEntity("MCPD_PrisonOwner", ply)
        guard.MCPD_IsPrisonGuard = true
        guard.MCPD_GuardForPlayer = ply
        guard.DoNotDuplicate = true
    end

    local pData = {
        cellOrigin   = cellOrigin,
        returnPos    = ply:GetPos(),
        releaseTime  = CurTime() + duration,
        reasonText   = reasonTxt,
        crimeRecord  = crimeRecord,
        parts        = parts,
        guard        = guard,
        savedWeapons = savedWeapons,
        savedAmmo    = savedAmmo,
        savedActive  = savedActive,
        lastFoodTime = 0,
    }
    ImprisonedPlayers[ply] = pData

    -- Clear wanted stars & lock player into prison cell cleanly
    local w = GetWantedState(ply)
    if w then
        w.stars              = 0
        w.strikes            = 0
        w.whacks = nil
        w.bugSeconds         = 0
        w.surrenderOpen      = false
        w.swatStandoffActive = false
        w.swatSurrenderUsed  = false
        ResetCrimeLedger(w)
    end
    ActiveSwatStandoffs[ply] = nil
    ply:SetNWBool("MCPD_InSwatStandoff", false)
    SyncWantedEntity(ply, "", "", false)

    ply.MCPD_WeaponsLocked = false
    ply:StripWeapons()
    ply:Give("weapon_fists")
    ply:SelectWeapon("weapon_fists")
    ply.MCPD_WeaponsLocked = true

    ply:SetNWBool("MCPD_InPrison", true)
    ply:SetNWEntity("MCPD_PrisonOwner", ply)
    ply:SetCustomCollisionCheck(true)
    ply:CollisionRulesChanged()
    ply:SetMoveType(MOVETYPE_WALK)
    ply:SetPos(cellOrigin + Vector(0, 0, 10))
    ply:SetEyeAngles(Angle(0, 0, 0)) -- Face the prison bars & guard!

    SyncPrisonState(ply, pData)
end

-- ============================================================================
-- SURRENDER / BRIBE MENU & PRISON GUARD INTERACTION HANDLERS
-- ============================================================================

-- ============================================================================
-- POINTING A GUN AT AN OFFICER: watch it, then the baton, then a $6,000 citation (or prison)
-- ============================================================================

--- who has already had the baton for it: ply -> { hit = true, expire = when it is forgotten }
GunPointCase = GunPointCase or {}

--- the citation popup. Enough money: pay it or go to prison. Not enough: the window goes red and it is prison or the X.
function OpenGunPointCitation(ply, officer, state, w)
    if not IsValid(ply) or not w then return end
    w.surrenderOpen    = true
    w.surrenderOfficer = officer
    w.offense          = "annoying"
    if IsValid(officer) then
        local ang = (ply:GetPos() - officer:GetPos()):Angle()
        officer:SetAngles(Angle(0, ang.y, 0))
        PlayOfficerVoice(officer, CONFIG.Sounds.surrender_voice)
    end
    net.Start("MCPD_SurrenderPrompt")
        net.WriteString("gun_point")
        net.WriteUInt(CONFIG.SentenceGunPoint or 600, 32)
        net.WriteInt(CONFIG.GunPointFine or 6000, 32)
        net.WriteDouble(GetPlayerCash(ply))
        net.WriteDouble(GetPlayerBank(ply))
    net.Send(ply)
    if TBMG_NotifyEvent then
        TBMG_NotifyEvent(ply, "[MCPD] Pointing a gun at an officer is illegal. Citation: $" .. string.Comma(CONFIG.GunPointFine or 6000) .. " or prison. (Closing the window with X makes you 2 stars.)")
    end
end

net.Receive("MCPD_SurrenderChoice", function(_, ply)
    if not IsValid(ply) or not ply:Alive() then return end
    local choice    = net.ReadString()
    local payMethod = net.ReadString()
    if payMethod ~= "tbmg_transfer" then payMethod = "cash" end
    local w = GetWantedState(ply)
    if not w or not w.surrenderOpen then return end

    w.surrenderOpen = false
    local officer = w.surrenderOfficer

    if choice == "pay_breathing" then
        local fine = CONFIG.BreathingFine or 5
        local ok, rem, label = ChargeCopPayment(ply, fine, payMethod, "MCPD BREATHING FINE")
        if not ok then
            -- Fallback gracefully for $5 citation if bank lacked $5
            SetPlayerCash(ply, math.max(0, GetPlayerCash(ply) - fine))
            rem, label = GetPlayerCash(ply), "Cash"
        end
        w.stars             = 0
        w.strikes           = 0
        w.whacks = nil
        w.bugSeconds        = 0
        w.falseReportActive = false
        w.graceUntil        = CurTime() + 10.0
        SyncWantedEntity(ply, "", "", false)
        if IsValid(officer) and officer:Health() > 0 then
            PlayOfficerVoice(officer, CONFIG.Sounds.calm_clear)
        end
        if TBMG_NotifyMoney then TBMG_NotifyMoney(ply, "[MCPD] Paid " .. FmtCash(fine) .. " fine via " .. label .. ". Remaining " .. label .. ": " .. FmtCash(rem)) end

    elseif choice == "pay_gunpoint" then
        local fine = CONFIG.GunPointFine or 6000
        local ok, rem, label = ChargeCopPayment(ply, fine, payMethod, "MCPD CITATION: POINTING A GUN AT AN OFFICER")
        if ok then
            w.stars, w.strikes, w.bugSeconds = 0, 0, 0
            w.falseReportActive = false
            w.graceUntil = CurTime() + 12.0
            SyncWantedEntity(ply, "", "", false)
            if IsValid(officer) and officer:Health() > 0 then PlayOfficerVoice(officer, CONFIG.Sounds.calm_clear) end
            if TBMG_NotifyMoney then TBMG_NotifyMoney(ply, "[MCPD] Paid the " .. FmtCash(fine) .. " citation via " .. label .. ". Remaining " .. label .. ": " .. FmtCash(rem)) end
        else
            if TBMG_NotifyMoney then TBMG_NotifyMoney(ply, "[MCPD] Not enough " .. label .. " (" .. FmtCash(rem) .. " / " .. FmtCash(fine) .. ") for the citation. Off to prison...") end
            w.crimes = w.crimes or NewCrimeLedger()
            w.crimes.gunPoint = (w.crimes.gunPoint or 0) + 1
            SendPlayerToPrison(ply, "annoying")
        end

    elseif choice == "go_prison_gunpoint" then
        w.crimes = w.crimes or NewCrimeLedger()
        w.crimes.gunPoint = (w.crimes.gunPoint or 0) + 1
        w.falseReportActive = false
        SendPlayerToPrison(ply, "annoying")

    elseif choice == "pay_speeding" then
        local fine = CONFIG.SpeedingFine or 250
        local ok, rem, label = ChargeCopPayment(ply, fine, payMethod, "MCPD SPEEDING TICKET")
        if not ok then
            SetPlayerCash(ply, math.max(0, GetPlayerCash(ply) - fine))
            rem, label = GetPlayerCash(ply), "Cash"
        end
        w.stars             = 0
        w.strikes           = 0
        w.whacks = nil
        w.bugSeconds        = 0
        w.falseReportActive = false
        w.graceUntil        = CurTime() + 12.0
        w.nextPullOverRoll  = CurTime() + (CONFIG.PullOverCooldown or 35.0)
        ClearPullOverState(ply)
        SyncWantedEntity(ply, "", "", false)
        if IsValid(officer) and officer:Health() > 0 then
            PlayOfficerVoice(officer, CONFIG.Sounds.calm_clear)
        end
        if TBMG_NotifyMoney then TBMG_NotifyMoney(ply, "[MCPD] Paid " .. FmtCash(fine) .. " speeding ticket via " .. label .. ". Drive safe! Remaining " .. label .. ": " .. FmtCash(rem)) end

    elseif choice == "bribe" then
        local cost = CONFIG.BribeCost or 5000
        local ok, rem, label = ChargeCopPayment(ply, cost, payMethod, "MCPD BRIBE")
        if ok then
            w.stars             = 0
            w.strikes           = 0
            w.whacks = nil
            w.bugSeconds        = 0
            w.falseReportActive = false
            w.graceUntil        = CurTime() + 10.0
            ClearPullOverState(ply)
            SyncWantedEntity(ply, "", "", false)
            if IsValid(officer) and officer:Health() > 0 then
                PlayOfficerVoice(officer, CONFIG.Sounds.calm_clear)
            end
            if TBMG_NotifyMoney then TBMG_NotifyMoney(ply, "[MCPD] Bribed the officer (" .. FmtCash(cost) .. ") via " .. label .. "! Remaining " .. label .. ": " .. FmtCash(rem)) end
        else
            if TBMG_NotifyMoney then TBMG_NotifyMoney(ply, "[MCPD] Not enough " .. label .. " (" .. FmtCash(rem) .. " / " .. FmtCash(cost) .. ") to bribe! Surrendering to MCPD...") end
            SendPlayerToPrison(ply, w.offense or "annoying")
        end

    elseif choice == "surrender" then
        w.falseReportActive = false
        SendPlayerToPrison(ply, w.offense or "annoying")

    elseif choice == "refuse_close" then
        -- Hitting X on "Hold it right there!" popup -> INSTANT 2 STARS! (NEVER while in prison!)
        if ImprisonedPlayers[ply] then return end
        w.falseReportActive = false
        ClearPullOverState(ply)
        if IsValid(officer) and officer:Health() > 0 then
            PlayOfficerVoice(officer, CONFIG.Sounds.officer_shot)
        end
        if TBMG_NotifyEvent then TBMG_NotifyEvent(ply, "[MCPD] You closed the arrest warrant and refused to comply! Instant 2-Star Wanted Level!") end
        if SetWantedLevel then
            SetWantedLevel(ply, math.max(w.stars or 0, 2), false)
        end
    else
        w.graceUntil = CurTime() + 4.0
    end
end)

-- ============================================================================
-- SWAT STANDOFF CEASE-FIRE, AIM-AT-PLAYER LOCK, & SURRENDER DECISION HANDLER
-- ============================================================================

local function LockOfficerIntoStandoffAim(npc, state, ply)
    if not IsValid(npc) or npc:Health() <= 0 or not state or not IsValid(ply) then return end

    -- Ensure officer holds a real gun (never baton!) during the standoff!
    local wep = npc:GetActiveWeapon()
    if not IsValid(wep) or wep:GetClass() == "weapon_stunstick" then
        local aimWep = state.isSWAT and "weapon_smg1" or (state.info.combatWep or "weapon_mcpd_glock")
        SetMCPDWeapon(npc, state, aimWep, false)
    end

    if not state.standoffLocked then
        state.standoffLocked = true
        npc:CapabilitiesRemove(CAP_WEAPON_RANGE_ATTACK1)
        npc:CapabilitiesRemove(CAP_WEAPON_RANGE_ATTACK2)
        npc:CapabilitiesRemove(CAP_WEAPON_MELEE_ATTACK1)
    end

    npc:AddEntityRelationship(ply, D_HT, 99)
    npc:SetEnemy(ply)
    npc:UpdateEnemyMemory(ply, ply:GetPos())
    npc:StopMoving()
    npc:SetSchedule(SCHED_COMBAT_FACE)

    local toPly = ply:WorldSpaceCenter() - npc:EyePos()
    local ang = toPly:Angle()
    npc:SetAngles(Angle(0, ang.y, 0))
    npc:SetPoseParameter("aim_yaw", 0)
    npc:SetPoseParameter("aim_pitch", math.Clamp(math.NormalizeAngle(ang.p), -45, 45))
end

local function RestoreOfficersFromStandoff(ply, resumeHostile)
    local anyOtherStandoff = next(ActiveSwatStandoffs) ~= nil
    for npc, state in pairs(ActiveMCPD) do
        if IsValid(npc) and npc:Health() > 0 then
            if state.standoffLocked and not anyOtherStandoff then
                state.standoffLocked = false
                npc:CapabilitiesAdd(CAP_WEAPON_RANGE_ATTACK1)
                npc:CapabilitiesAdd(CAP_WEAPON_RANGE_ATTACK2)
                npc:CapabilitiesAdd(CAP_WEAPON_MELEE_ATTACK1)
                npc:ClearSchedule()
            end
            if resumeHostile and IsValid(ply) and ply:Alive() and not ImprisonedPlayers[ply] then
                npc:AddEntityRelationship(ply, D_HT, 99)
                npc:UpdateEnemyMemory(ply, ply:GetPos())
                npc:SetEnemy(ply)
            elseif IsValid(ply) and not resumeHostile then
                npc:AddEntityRelationship(ply, D_LI, 99)
                if npc:GetEnemy() == ply then
                    npc:SetEnemy(NULL)
                    npc:ClearSchedule()
                end
            end
        end
    end
end

StartSwatStandoff = function(ply, swatNpc, isLowStar)
    -- STRICT PLAYER-ONLY ARREST GUARD:
    -- SWAT NEVER tries to arrest NPCs, NEVER opens a surrender popup for an NPC's wanted level,
    -- and ONLY attempts a player arrest if that player is genuinely wanted & no Global Apex Truce is active!
    if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() or ImprisonedPlayers[ply] then return end
    if MCPD_POLICE.IsApexTruceActive and MCPD_POLICE.IsApexTruceActive() then return end
    if MCPD_POLICE.IsCivilWarActive and MCPD_POLICE.IsCivilWarActive() then return end
    if IsValid(swatNpc) then
        local en = swatNpc:GetEnemy()
        if IsValid(en) and not en:IsPlayer() then return end
    end
    local w = GetWantedState(ply)
    if not w or w.swatStandoffActive or (w.stars or 0) < 1 then return end

    -- No "would you like to surrender" pop-up: SWAT just go in. They shout once, taser the suspect and move in to
    -- cuff them (the non-lethal arrest in sv_mcpd_nonlethal.lua runs it: taser, close in, handcuff, prison).
    -- Shooting back or getting away still brings the whole force down on them.
    if true then
        w.swatSurrenderUsed = true                              -- one order per wanted run; clears with the stars
        ply.MCPD_SwatTaserUntil = CurTime() + 120
        if IsValid(swatNpc) and swatNpc:Health() > 0 then
            PlayOfficerVoice(swatNpc, CONFIG.Sounds.surrender_voice)
        end
        if TBMG_NotifyEvent then
            TBMG_NotifyEvent(ply, "[MCPD SWAT] \"Taser! Taser! Get on the ground!\" — SWAT is moving in to arrest you. Fire back and they open fire.")
        end
        return
    end

    local now = CurTime()
    w.swatStandoffActive  = true
    w.swatStandoffStart   = now
    w.swatStandoffPos     = ply:GetPos()
    w.swatStandoffCop     = swatNpc
    w.swatStandoffLowStar = (isLowStar == true)
    w.surrenderOfficer    = swatNpc
    w.surrenderOpen       = true

    ActiveSwatStandoffs[ply] = true
    ply:SetNWBool("MCPD_InSwatStandoff", true)

    -- EVERY nearby MCPD & SWAT unit immediately stops firing & aims weapons straight at the suspect!
    local plyPos = ply:GetPos()
    for npc, state in pairs(ActiveMCPD) do
        if IsValid(npc) and npc:Health() > 0 and npc:GetPos():DistToSqr(plyPos) <= (2200 * 2200) then
            LockOfficerIntoStandoffAim(npc, state, ply)
        end
    end
    for mh, _ in pairs(DeployedManhacks) do
        if IsValid(mh) then
            mh:AddEntityRelationship(ply, D_LI, 99)
            if mh:GetEnemy() == ply then mh:SetEnemy(NULL) end
        end
    end

    -- Authentic Metrocop Voice: "Hold it right there! Do not move!"
    if IsValid(swatNpc) and swatNpc:Health() > 0 then
        PlayOfficerVoice(swatNpc, CONFIG.Sounds.surrender_voice)
        timer.Simple(1.05, function()
            if IsValid(swatNpc) and swatNpc:Health() > 0 and ActiveSwatStandoffs[ply] then
                PlayOfficerVoice(swatNpc, CONFIG.Sounds.dont_move)
            end
        end)
    end

    local totalSecs, crimeSummary = ComputeAccumulatedSentence(ply, w.offense)
    local curStars = math.Clamp(w.stars or 4, 1, 8)

    net.Start("MCPD_SwatStandoffState")
        net.WriteBool(true)
        net.WriteBool(isLowStar == true)
    net.Send(ply)

    net.Start("MCPD_SwatSurrenderPrompt")
        net.WriteBool(true)
        net.WriteUInt(math.Clamp(math.floor(totalSecs), 0, 4294967295), 32)
        net.WriteString(crimeSummary)
        net.WriteUInt(curStars, 4)
        net.WriteBool(isLowStar == true)
    net.Send(ply)

    if TBMG_NotifyEvent then TBMG_NotifyEvent(ply, "[MCPD SWAT] \"Hold it right there! Do not move!\" — Don't move so you can surrender, or flee (INSTANT 6 STARS)! Closing [X] = INSTANT 8 STARS!") end
end

BreakSwatStandoff = function(ply, reason)
    if not IsValid(ply) or not ply:IsPlayer() then return end
    local w = GetWantedState(ply)
    if not w or not w.swatStandoffActive then return end

    local wasLowStar = (w.swatStandoffLowStar == true)
    local swatCop    = w.swatStandoffCop

    w.swatStandoffActive  = false
    w.swatStandoffCop     = NULL
    w.swatStandoffPos     = nil
    w.swatStandoffLowStar = false
    w.surrenderOpen       = false

    ActiveSwatStandoffs[ply] = nil
    ply:SetNWBool("MCPD_InSwatStandoff", false)

    net.Start("MCPD_SwatStandoffState")
        net.WriteBool(false)
        net.WriteBool(false)
    net.Send(ply)

    net.Start("MCPD_SwatSurrenderPrompt")
        net.WriteBool(false)
        net.WriteUInt(0, 32)
        net.WriteString("")
        net.WriteUInt(0, 4)
        net.WriteBool(false)
    net.Send(ply)

    if reason == "surrendered" then
        RestoreOfficersFromStandoff(ply, false)
        if TBMG_NotifyEvent then TBMG_NotifyEvent(ply, "[MCPD SWAT] You surrendered to the MCPD SWAT Team! Transporting to MCPD Prison...") end
        SendPlayerToPrison(ply, "accumulated")

    elseif reason == "cleared" or reason == "died" then
        RestoreOfficersFromStandoff(ply, false)

    elseif reason == "refuse_close_x" then
        w.swatSurrenderUsed = true
        RestoreOfficersFromStandoff(ply, true)
        if ImprisonedPlayers[ply] then return end
        if IsValid(swatCop) and swatCop:Health() > 0 then
            PlayOfficerVoice(swatCop, CONFIG.Sounds.officer_shot)
        end
        if TBMG_NotifyEvent then TBMG_NotifyEvent(ply, "[MCPD SWAT] You slammed the [X] button on the SWAT Team! INSTANT 8-STAR CODE OMEGA — TOTAL ANNIHILATION!") end
        if SetWantedLevel then
            SetWantedLevel(ply, 8, false, "Overwatch: Suspect dismissed SWAT arrest warrant [X]! Instant Code 8 Omega — Total Annihilation!", false)
        end

    elseif reason == "refuse_no" then
        w.swatSurrenderUsed = true
        RestoreOfficersFromStandoff(ply, true)
        if IsValid(swatCop) and swatCop:Health() > 0 then
            PlayOfficerVoice(swatCop, CONFIG.Sounds.officer_shot)
        end
        if not wasLowStar then
            if TBMG_NotifyEvent then TBMG_NotifyEvent(ply, "[MCPD SWAT] You refused to surrender to SWAT! INSTANT 6-STAR MILITARY INTERVENTION — OPEN FIRE!") end
            if SetWantedLevel then
                SetWantedLevel(ply, math.max(w.stars or 4, 6), false, "Overwatch: Suspect refused SWAT surrender! Instant Code 6 Military Intervention!", false)
            end
        else
            if TBMG_NotifyEvent then TBMG_NotifyEvent(ply, "[MCPD SWAT] You refused to surrender! SWAT is opening fire!") end
            if SetWantedLevel then
                SetWantedLevel(ply, math.max(w.stars or 2, 2), false)
            end
            AlertEntireMCPDForce(ply)
        end

    elseif reason == "fled" then
        w.swatSurrenderUsed = true
        RestoreOfficersFromStandoff(ply, true)
        if IsValid(swatCop) and swatCop:Health() > 0 then
            PlayOfficerVoice(swatCop, CONFIG.Sounds.officer_shot)
        end
        if not wasLowStar then
            if TBMG_NotifyEvent then TBMG_NotifyEvent(ply, "[MCPD SWAT] You fled instead of holding still! INSTANT 6-STAR WANTED LEVEL — OPEN FIRE!") end
            if SetWantedLevel then
                SetWantedLevel(ply, math.max(w.stars or 4, 6), false, "Overwatch: Suspect fled SWAT standoff! Instant Code 6 Military Intervention!", false)
            end
        else
            if TBMG_NotifyEvent then TBMG_NotifyEvent(ply, "[MCPD SWAT] You fled from SWAT! Officers are opening fire!") end
            AlertEntireMCPDForce(ply)
        end

    elseif reason == "shot_back" then
        w.swatSurrenderUsed = true
        RestoreOfficersFromStandoff(ply, true)
        if IsValid(swatCop) and swatCop:Health() > 0 then
            PlayOfficerVoice(swatCop, CONFIG.Sounds.officer_shot)
        end
        if TBMG_NotifyEvent then TBMG_NotifyEvent(ply, "[MCPD SWAT] Suspect opened fire! SWAT abandoned arrest — ALL UNITS OPEN FIRE!") end
        AlertEntireMCPDForce(ply)
    end
end

net.Receive("MCPD_SwatSurrenderChoice", function(_, ply)
    if not IsValid(ply) or not ply:Alive() then return end
    local choice = net.ReadString()
    local w = GetWantedState(ply)
    if not w or not w.swatStandoffActive then return end

    if choice == "surrender" then
        BreakSwatStandoff(ply, "surrendered")
    elseif choice == "refuse_no" then
        BreakSwatStandoff(ply, "refuse_no")
    elseif choice == "refuse_close_x" then
        BreakSwatStandoff(ply, "refuse_close_x")
    end
end)

-- ============================================================================
-- PRESS 'E' ON ANY MCPD OFFICER (PAY BOUNTY EVEN AT 0* + BLAME PLAYERS/NPCS!)
-- ============================================================================

local function GetCleanNPCDisplayName(ent)
    if not IsValid(ent) then return "Unknown NPC" end
    local nm = ent.PrintName or ent:GetNWString("PrintName", "")
    if nm and nm ~= "" and nm ~= "npc_citizen" and nm ~= "npc_metropolice" then
        return nm
    end
    local cls = ent:GetClass() or "npc"
    local npcList = list.Get("NPC")
    if ent.NPCName and npcList and npcList[ent.NPCName] and npcList[ent.NPCName].Name then
        return npcList[ent.NPCName].Name
    end
    if npcList and npcList[cls] and npcList[cls].Name then
        return npcList[cls].Name
    end
    local pretty = string.gsub(cls, "^npc_", "")
    pretty = string.gsub(pretty, "_", " ")
    return string.upper(string.sub(pretty, 1, 1)) .. string.sub(pretty, 2)
end

local function IsBlameableMapNPC(ent)
    if not IsValid(ent) or not ent:IsNPC() or ent:Health() <= 0 then return false end
    if ent.IsMCPDUnit or ent.IsMCPDMilitary or ent.MCPD_Owner or ent.MCPD_IsPrisonGuard then return false end
    if ent.BG_BullseyeOwner then return false end
    local cls = ent:GetClass()
    if cls == "npc_bullseye" or cls == "npc_manhack" then return false end
    return true
end

local function OpenRegularOfficerMenu(ply, ent)
    if not IsValid(ply) or not ply:Alive() or not IsValid(ent) then return false end
    if ImprisonedPlayers[ply] then return false end
    if not ent.IsMCPDUnit or not ActiveMCPD[ent] or ent.MCPD_IsPrisonGuard then return false end
    if ent:Health() <= 0 then return false end

    local w = GetWantedState(ply)
    if not w then return false end
    if (w.stars or 0) >= 1 then
        local cvPay = GetConVar("mcpd_officer_payoff_enabled")
        if cvPay and not cvPay:GetBool() then return false end
    end

    local now = CurTime()
    if (ply.MCPD_LastOfficerUse or 0) + 0.75 > now then return true end
    ply.MCPD_LastOfficerUse = now

    -- Face the player cleanly
    local ang = (ply:GetPos() - ent:GetPos()):Angle()
    ent:SetAngles(Angle(0, ang.y, 0))

    -- Collect live Players list
    local pList = {}
    for _, p in ipairs(player.GetAll()) do
        if IsValid(p) and p:Alive() then
            pList[#pList + 1] = {
                entIdx = p:EntIndex(),
                name   = p:Nick() .. (p == ply and " (You)" or ""),
                stars  = p:GetNWInt("MCPD_WantedStars", 0),
            }
        end
    end

    -- Collect live non-MCPD NPCs currently on the map (sorted nearest first, up to 48)
    local npcCandidates = {}
    local plyPos = ply:GetPos()
    for _, n in ipairs(ents.GetAll()) do
        if IsBlameableMapNPC(n) then
            local distM = math.floor(n:GetPos():Distance(plyPos) / 40)
            npcCandidates[#npcCandidates + 1] = {
                entIdx = n:EntIndex(),
                name   = GetCleanNPCDisplayName(n),
                dist   = distM,
                stars  = n:GetNWInt("MCPD_WantedStars", 0),
            }
        end
    end
    table.sort(npcCandidates, function(a, b) return a.dist < b.dist end)
    local npcCount = math.min(#npcCandidates, 48)

    net.Start("MCPD_OpenOfficerMenu")
        net.WriteEntity(ent)
        net.WriteDouble(GetPlayerCash(ply))
        net.WriteDouble(GetPlayerBank(ply))
        net.WriteUInt(math.Clamp(w.stars or 0, 0, 8), 4)
        net.WriteBool(w.falseReportActive == true)
        net.WriteBool(ply:GetNWBool("MCPD_PlayerOnDuty", false))
        net.WriteUInt(#pList, 8)
        for _, p in ipairs(pList) do
            net.WriteUInt(p.entIdx, 16)
            net.WriteString(p.name)
            net.WriteUInt(math.Clamp(p.stars, 0, 8), 4)
        end
        net.WriteUInt(npcCount, 8)
        for i = 1, npcCount do
            local n = npcCandidates[i]
            net.WriteUInt(n.entIdx, 16)
            net.WriteString(n.name)
            net.WriteUInt(math.Clamp(n.dist, 0, 65535), 16)
            net.WriteUInt(math.Clamp(n.stars, 0, 8), 4)
        end
    net.Send(ply)
    return true
end

hook.Add("PlayerUse", "MCPD_TalkToRegularOfficer", function(ply, ent)
    OpenRegularOfficerMenu(ply, ent)
end)

-- Source Engine often suppresses PlayerUse on hostile npc_metropolice during combat!
-- This KeyPress [E] fallback guarantees players can ALWAYS press E on an officer to pay off their wanted level!
hook.Add("KeyPress", "MCPD_TalkToOfficerKeyPressFallback", function(ply, key)
    if key ~= IN_USE then return end
    if not IsValid(ply) or not ply:Alive() or ImprisonedPlayers[ply] then return end
    local now = CurTime()
    if (ply.MCPD_LastOfficerUse or 0) + 0.75 > now then return end

    local tr = util.TraceHull({
        start  = ply:EyePos(),
        endpos = ply:EyePos() + ply:GetAimVector() * 140,
        mins   = Vector(-12, -12, -12),
        maxs   = Vector(12, 12, 12),
        filter = ply,
    })
    if IsValid(tr.Entity) and tr.Entity.IsMCPDUnit and ActiveMCPD[tr.Entity] and not tr.Entity.MCPD_IsPrisonGuard then
        OpenRegularOfficerMenu(ply, tr.Entity)
    end
end)

net.Receive("MCPD_OfficerAction", function(_, ply)
    if not IsValid(ply) or not ply:Alive() or ImprisonedPlayers[ply] then return end
    local officer = net.ReadEntity()
    local action  = net.ReadString()
    if not IsValid(officer) or not ActiveMCPD[officer] or officer:Health() <= 0 then return end
    if officer:GetPos():DistToSqr(ply:GetPos()) > (360 * 360) then return end

    local w = GetWantedState(ply)
    if not w then return end

    if action == "pay_bounty" then
        local payMethod = net.ReadString()
        if payMethod ~= "tbmg_transfer" then payMethod = "cash" end

        if (w.stars or 0) >= 1 then
            local cost = CONFIG.BribeCost or 5000
            local ok, rem, label = ChargeCopPayment(ply, cost, payMethod, "MCPD BOUNTY PAYOFF")
            if ok then
                w.falseReportActive = false
                w.surrenderOpen     = false
                w.graceUntil        = CurTime() + 12.0
                ClearPullOverState(ply)
                if SetWantedLevel then SetWantedLevel(ply, 0) end
                PlayOfficerVoice(officer, CONFIG.Sounds.calm_clear)
                if TBMG_NotifyMoney then TBMG_NotifyMoney(ply, "[MCPD] Paid off your bounty (" .. FmtCash(cost) .. ") via " .. label .. "! Record cleared. Remaining " .. label .. ": " .. FmtCash(rem)) end
            else
                if TBMG_NotifyMoney then TBMG_NotifyMoney(ply, "[MCPD] You need " .. FmtCash(cost) .. " in " .. label .. " to pay off your bounty! (Available: " .. FmtCash(rem) .. ")") end
            end
        else
            local tipCost = CONFIG.ZeroStarTipCost or 500
            local ok, rem, label = ChargeCopPayment(ply, tipCost, payMethod, "MCPD DONATION")
            if ok then
                w.strikes    = 0
                w.whacks = nil
                w.bugSeconds = 0
                w.graceUntil = CurTime() + 12.0
                PlayOfficerVoice(officer, CONFIG.Sounds.chuckle)
                if TBMG_NotifyMoney then TBMG_NotifyMoney(ply, "[MCPD] Officer: \"You aren't even wanted... appreciate the " .. FmtCash(tipCost) .. " via " .. label .. " though!\" (" .. label .. " left: " .. FmtCash(rem) .. ")") end
            else
                if TBMG_NotifyMoney then TBMG_NotifyMoney(ply, "[MCPD] You don't have " .. FmtCash(tipCost) .. " in " .. label .. " for a tip — good thing you aren't wanted!") end
            end
        end

    elseif action == "blame_target" then
        local isRandomNPC  = net.ReadBool()
        local targetIdx    = net.ReadUInt(16)
        local desiredStars = math.Clamp(net.ReadUInt(4), 1, 8)
        local rawPay       = tonumber(net.ReadDouble()) or 0
        if rawPay ~= rawPay or rawPay == math.huge or rawPay == -math.huge then return end
        local payAmount    = math.max(0, math.floor(rawPay))
        local payMethod    = net.ReadString()
        if payMethod ~= "tbmg_transfer" then payMethod = "cash" end

        local minCost = desiredStars * (CONFIG.BlameCostPerStar or 500)
        if payAmount < minCost then payAmount = minCost end

        local avail = (payMethod == "tbmg_transfer") and GetPlayerBank(ply) or GetPlayerCash(ply)
        local mLabel = (payMethod == "tbmg_transfer") and "TBMG-Transfer" or "Cash"
        if avail < payAmount then
            if TBMG_NotifyMoney then TBMG_NotifyMoney(ply, "[MCPD] You need at least " .. FmtCash(payAmount) .. " in " .. mLabel .. " to frame someone at " .. desiredStars .. " stars! (Available: " .. FmtCash(avail) .. ")") end
            return
        end

        local targetEnt = NULL
        if isRandomNPC then
            local pool = {}
            for _, n in ipairs(ents.GetAll()) do
                if IsBlameableMapNPC(n) then pool[#pool + 1] = n end
            end
            if #pool > 0 then
                targetEnt = pool[math.random(1, #pool)]
            end
        else
            targetEnt = Entity(targetIdx)
        end

        local validTarget = IsValid(targetEnt) and ((targetEnt:IsPlayer() and targetEnt:Alive()) or IsBlameableMapNPC(targetEnt))
        if not validTarget then
            if TBMG_NotifyEvent then TBMG_NotifyEvent(ply, "[MCPD] That target is no longer valid or alive on the map!") end
            return
        end

        local ok, rem, label = ChargeCopPayment(ply, payAmount, payMethod, "MCPD WARRANT BRIBE")
        if not ok then return end
        PlayOfficerVoice(officer, CONFIG.Sounds.officer_shot)

        local tName = targetEnt:IsPlayer() and targetEnt:Nick() or GetCleanNPCDisplayName(targetEnt)
        if TBMG_NotifyMoney then TBMG_NotifyMoney(ply, "[MCPD] Paid " .. FmtCash(payAmount) .. " via " .. label .. " to frame " .. tName .. " with " .. desiredStars .. "★! (" .. label .. " left: " .. FmtCash(rem) .. ")") end
        if targetEnt:IsPlayer() and targetEnt ~= ply then
            if TBMG_NotifyEvent then TBMG_NotifyEvent(targetEnt, "[MCPD] Someone bribed the MCPD to frame you with " .. desiredStars .. " stars!") end
        end

        if SetWantedLevel then
            SetWantedLevel(targetEnt, desiredStars, desiredStars == 1, "MCPD Dispatch: Framed suspect " .. tName .. " wanted at " .. desiredStars .. " stars!", false)
        end
        if desiredStars >= 6 and SpawnMilitaryWave then
            SpawnMilitaryWave(targetEnt, desiredStars)
        end

    elseif action == "toggle_mcpd_duty" then
        if MCPD_POLICE.SetPlayerOfficerDuty then
            MCPD_POLICE.SetPlayerOfficerDuty(ply, not ply:GetNWBool("MCPD_PlayerOnDuty", false))
        end
    end
end)

hook.Add("PlayerUse", "MCPD_TalkToPrisonGuard", function(ply, ent)
    if not IsValid(ply) or not IsValid(ent) then return end
    if not ent.MCPD_IsPrisonGuard then return end
    local pData = ImprisonedPlayers[ply]
    if not pData or pData.guard ~= ent then return end

    local now = CurTime()
    if (ply.MCPD_LastGuardUse or 0) + 0.6 > now then return end
    ply.MCPD_LastGuardUse = now

    local crimeList = pData.crimeRecord or { { name = "Being Wanted", count = 1 } }
    local cCount = math.min(#crimeList, 64)
    net.Start("MCPD_OpenGuardMenu")
        net.WriteDouble(GetPlayerCash(ply))
        net.WriteDouble(GetPlayerBank(ply))
        net.WriteFloat(math.max(0, (pData.releaseTime or 0) - now))
        net.WriteUInt(cCount, 8)
        for i = 1, cCount do
            net.WriteString(crimeList[i].name or "Crime")
            net.WriteUInt(math.Clamp(crimeList[i].count or 1, 1, 65535), 16)
        end
    net.Send(ply)
end)

net.Receive("MCPD_PrisonAction", function(_, ply)
    if not IsValid(ply) or not ply:Alive() then return end
    local pData = ImprisonedPlayers[ply]
    if not pData then return end

    local action    = net.ReadString()
    local payMethod = net.ReadString()
    if payMethod ~= "tbmg_transfer" then payMethod = "cash" end
    local guard = pData.guard

    if action == "bribe" then
        local cost = CONFIG.BribeCost or 5000
        local ok, rem, label = ChargeCopPayment(ply, cost, payMethod, "MCPD PRISON BRIBE")
        if ok then
            if IsValid(guard) then PlayOfficerVoice(guard, CONFIG.Sounds.calm_clear) end
            if TBMG_NotifyMoney then TBMG_NotifyMoney(ply, "[MCPD Prison] Guard accepted your " .. FmtCash(cost) .. " bribe via " .. label .. "! You're free to go. (" .. label .. " left: " .. FmtCash(rem) .. ")") end
            ReleaseFromPrison(ply, true)
        else
            if TBMG_NotifyMoney then TBMG_NotifyMoney(ply, "[MCPD Prison] You don't have " .. FmtCash(cost) .. " in " .. label .. " (Available: " .. FmtCash(rem) .. ")! Try the other payment method or beat Tic-Tac-Toe!") end
        end
    elseif action == "food" then
        local now = CurTime()
        if now < (pData.lastFoodTime or 0) + 2.5 then return end
        pData.lastFoodTime = now

        local food = ents.Create("ent_mcpd_food")
        if IsValid(food) then
            food:SetPos(pData.cellOrigin + Vector(52, math.Rand(-24, 24), 24))
            food:SetAngles(Angle(0, math.random(0, 360), 0))
            food:Spawn()
            food:Activate()
            food:SetCustomCollisionCheck(true)
            food:SetNWEntity("MCPD_PrisonOwner", ply)
            pData.parts[#pData.parts + 1] = food
            if TBMG_SendGuide then TBMG_SendGuide(ply, "[MCPD Prison] The guard slid a meal into your cell. Press E on it to eat!") end
        end
    elseif action == "ttt_win" then
        if IsValid(guard) then PlayOfficerVoice(guard, CONFIG.Sounds.calm_clear) end
        if TBMG_NotifyEvent then TBMG_NotifyEvent(ply, "[MCPD Prison] You beat the officer at Tic-Tac-Toe! Your sentence has been waived — you're free!") end
        ReleaseFromPrison(ply, true)
    elseif action == "ttt_lose" then
        if IsValid(guard) then PlayOfficerVoice(guard, CONFIG.Sounds.chuckle) end
    end
end)

-- Block noclip, deleting, spawning, & weapon switching while imprisoned!
hook.Add("PlayerNoClip", "MCPD_PrisonNoNoclip", function(ply, desired)
    if desired and IsValid(ply) and ImprisonedPlayers[ply] then return false end
end)

hook.Add("CanProperty", "MCPD_PrisonProtect", function(ply, _, ent)
    if IsValid(ent) and (ent.MCPD_PrisonPart or ent.MCPD_IsPrisonGuard) then return false end
    if IsValid(ply) and ImprisonedPlayers[ply] then return false end
end)

hook.Add("CanTool", "MCPD_PrisonBlockTool", function(ply, tr)
    if tr and IsValid(tr.Entity) and (tr.Entity.MCPD_PrisonPart or tr.Entity.MCPD_IsPrisonGuard) then return false end
    if IsValid(ply) and ImprisonedPlayers[ply] then return false end
end)

hook.Add("CanUndo", "MCPD_PrisonBlockUndo", function(ply)
    if IsValid(ply) and ImprisonedPlayers[ply] then return false end
end)

hook.Add("PhysgunPickup", "MCPD_PrisonBlockPhysgun", function(ply, ent)
    if IsValid(ent) and (ent.MCPD_PrisonPart or ent.MCPD_IsPrisonGuard) then return false end
    if IsValid(ply) and ImprisonedPlayers[ply] then return false end
end)

hook.Add("PlayerSwitchWeapon", "MCPD_PrisonLockWeapons", function(ply, _, newWep)
    if IsValid(ply) and ply.MCPD_WeaponsLocked then
        if not IsValid(newWep) or newWep:GetClass() ~= "weapon_fists" then return true end
    end
end)

-- ============================================================================
-- DEPLOYABLE & RETURNING MANHACKS (STRICTLY 4*-5* + STRICT RETURN TO ORIGINAL OFFICER'S SHOULDER!)
-- ============================================================================

local function TryDeployManhack(npc, state, target, now)
    if not CONFIG.ManhackEnabled then return end
    local cvMH = GetConVar("mcpd_allow_manhacks")
    if cvMH and not cvMH:GetBool() then return end
    if not IsValid(npc) or npc:Health() <= 0 or not state then return end
    if state.playingAnim or state.isJuggernaut or state.isSWAT or state.isAreaGuard or state.isUndercover then return end
    if MCPD_POLICE.IsCivilWarActive and MCPD_POLICE.IsCivilWarActive() then return end
    if not state.hasManhack or IsValid(state.activeManhack) then return end
    if now < (state.nextManhack or 0) then return end
    if not IsValid(target) then return end

    -- STRICTLY restrict Manhacks to 4-Star and 5-Star individuals ONLY (never at 0*-3* or 6*+ or during SWAT standoffs!)
    local tgtStars = GetEntityStars(target)
    if tgtStars ~= 4 and tgtStars ~= 5 then return end
    if target:IsPlayer() and ActiveSwatStandoffs[target] then return end

    state.hasManhack = false
    state.nextManhack = now + (CONFIG.ManhackDeployCooldown or 35.0)
    if TBMG_SYNC then TBMG_SYNC.SetFlag(npc, TBMG_SYNC.F_MCPD_MANHACK, false) end

    PlayOfficerVoice(npc, "npc/metropolice/vo/visceratordeployed.wav")
    local ang = (target:GetPos() - npc:GetPos()):Angle()
    npc:SetAngles(Angle(0, ang.y, 0))

    PlayMCPDOneShot(npc, state, "deploy", false, true, 0.45, function()
        if not IsValid(npc) or npc:Health() <= 0 or ActiveMCPD[npc] ~= state then return end
        local mh = ents.Create("npc_manhack")
        if not IsValid(mh) then
            state.hasManhack = true
            if TBMG_SYNC then TBMG_SYNC.SetFlag(npc, TBMG_SYNC.F_MCPD_MANHACK, true) end
            return
        end

        mh:SetPos(npc:EyePos() + npc:GetForward() * 34 + Vector(0, 0, 8))
        mh:SetAngles(npc:GetAngles())
        mh:SetKeyValue("SquadName", CONFIG.SquadName)
        mh:Spawn()
        mh:Activate()
        mh.MCPD_Owner  = npc
        mh.MCPD_Target = target

        for otherNpc, _ in pairs(ActiveMCPD) do
            if IsValid(otherNpc) then
                mh:AddEntityRelationship(otherNpc, D_LI, 99)
                otherNpc:AddEntityRelationship(mh, D_LI, 99)
            end
        end
        for _, ply in ipairs(player.GetAll()) do
            if IsValid(ply) then
                local ps = GetEntityStars(ply)
                mh:AddEntityRelationship(ply, ((ps == 4 or ps == 5) and not ActiveSwatStandoffs[ply]) and D_HT or D_LI, 99)
            end
        end

        if IsValid(target) then
            mh:AddEntityRelationship(target, D_HT, 99)
            mh:UpdateEnemyMemory(target, target:GetPos())
            mh:SetEnemy(target)
        end

        state.activeManhack = mh
        DeployedManhacks[mh] = npc
    end)
end

local function UpdateDeployedManhacks()
    if not next(DeployedManhacks) then return end
    local now = CurTime()
    local isCivilWar = MCPD_POLICE.IsCivilWarActive and MCPD_POLICE.IsCivilWarActive() or false

    for mh, owner in pairs(DeployedManhacks) do
        if isCivilWar then
            if IsValid(mh) then mh:Remove() end
            DeployedManhacks[mh] = nil
            if IsValid(owner) and ActiveMCPD[owner] then
                ActiveMCPD[owner].activeManhack = nil
                ActiveMCPD[owner].hasManhack = true
                if TBMG_SYNC then TBMG_SYNC.SetFlag(owner, TBMG_SYNC.F_MCPD_MANHACK, true) end
            end
        elseif not IsValid(mh) or mh:Health() <= 0 then
            DeployedManhacks[mh] = nil
            if IsValid(owner) and ActiveMCPD[owner] then ActiveMCPD[owner].activeManhack = nil end
        else
            local tgt = mh.MCPD_Target
            local tgtValid = IsValid(tgt)
                and ((tgt:IsPlayer() and tgt:Alive() and not ImprisonedPlayers[tgt] and not ActiveSwatStandoffs[tgt])
                    or (tgt:IsNPC() and tgt:Health() > 0))
            local tgtStars = tgtValid and GetEntityStars(tgt) or 0
            local stillNeeded = tgtValid and (tgtStars == 4 or tgtStars == 5)

            if not stillNeeded then
                -- Done with 4*-5* suspect -> STRICTLY fly back to its ORIGINAL officer and re-attach onto their shoulder!
                if IsValid(owner) and owner:Health() > 0 and ActiveMCPD[owner] then
                    mh.MCPD_RecallStart = mh.MCPD_RecallStart or now
                    local shoulderPos = owner:EyePos() - Vector(0, 0, 10)
                    local dist = mh:GetPos():Distance(shoulderPos)
                    mh:SetEnemy(NULL)
                    for _, ply in ipairs(player.GetAll()) do
                        if IsValid(ply) then mh:AddEntityRelationship(ply, D_LI, 99) end
                    end

                    if dist <= 92 or (now - mh.MCPD_RecallStart) >= 12.0 then
                        mh:Remove()
                        DeployedManhacks[mh] = nil
                        local state = ActiveMCPD[owner]
                        state.activeManhack = nil
                        state.hasManhack = true
                        if TBMG_SYNC then TBMG_SYNC.SetFlag(owner, TBMG_SYNC.F_MCPD_MANHACK, true) end
                        PlayMCPDOneShot(owner, state, "deploy", true, true)
                        owner:EmitSound("items/ammo_pickup.wav", 75, 115, 0.85, CHAN_ITEM)
                    else
                        local dir = (shoulderPos - mh:GetPos()):GetNormalized()
                        mh:SetVelocity(dir * 290)
                        mh:SetLastPosition(shoulderPos)
                    end
                else
                    -- Original officer is gone -> cleanly despawn/disappear!
                    mh:Remove()
                    DeployedManhacks[mh] = nil
                end
            end
        end
    end
end

-- ============================================================================
-- COMBAT ALERT, TARGET COMMITMENT (NATIVE HL2 METROCOP AI), & REINFORCEMENTS
-- ============================================================================

local function ResolveWantedCombatTarget(ent)
    if not IsValid(ent) then return NULL end
    if not ent:IsPlayer() and not ent:IsNPC() and IsValid(ent._MCPD_WantedBullseye) then
        return ent._MCPD_WantedBullseye
    end
    return ent
end

local function IsLivingHostileTargetForOfficer(npc, ent)
    if not IsValid(npc) or not IsValid(ent) or ent == npc then return false end
    if ent.IsMCPDUnit or ent.IsMCPDMilitary or ent.MCPD_IsPrisonGuard or ent.MCPD_Owner then return false end
    local isCivilWar = MCPD_POLICE.IsCivilWarActive and MCPD_POLICE.IsCivilWarActive() or false

    if ent:IsPlayer() then
        if not ent:Alive() or ImprisonedPlayers[ent] or ActiveSwatStandoffs[ent] or ent:GetNWBool("MCPD_PlayerSurrendering", false) then return false end
        local s = GetEntityStars(ent)
        return (isCivilWar and s >= 1) or (s >= 2)
    end

    if ent:IsNPC() then
        if ent:Health() <= 0 then return false end
        local owner = ent.MCPD_WantedProxyOwner
        if IsValid(owner) then
            return GetEntityStars(owner) >= 1
        end
        if ent.BG_BullseyeOwner and IsValid(ent.BG_BullseyeOwner) then
            return true
        end
        if ent.IsTBMGRPGGang or ent.IsFleeingChaseSuspect then return true end
        if GetEntityStars(ent) >= 1 then return true end
        if isCivilWar and ent:GetClass() == "npc_citizen" then return true end
        if HOSTILE_MONSTER_CLASSES[ent:GetClass()] then return true end
        return npc:Disposition(ent) == D_HT
    end

    return false
end

local function PickBestTargetForOfficer(npc, state)
    if not IsValid(npc) or npc:Health() <= 0 then return NULL, 0 end
    local now = CurTime()
    local npcPos = npc:GetPos()

    -- 1. TARGET COMMITMENT: if the officer ALREADY has a living hostile enemy, STICK WITH IT
    --    so they NEVER twitch/ping-pong between two NPCs! Only switch if target dies or stays unseen.
    local curEnemy = npc:GetEnemy()
    if IsLivingHostileTargetForOfficer(npc, curEnemy) then
        if npc:Visible(curEnemy) then
            if state then state.lastEnemySeenTime = now end
            local starSrc = IsValid(curEnemy.MCPD_WantedProxyOwner) and curEnemy.MCPD_WantedProxyOwner or curEnemy
            return curEnemy, GetEntityStars(starSrc)
        elseif state and (now - (state.lastEnemySeenTime or 0)) < 3.5 then
            -- Keep hunting current enemy around cover unless someone else is visibly right in our face (<= 420u)
            local faceThreat, faceD2 = NULL, 420 * 420
            for ent, w in pairs(EntityWanted) do
                if IsValid(ent) and (w.stars or 0) >= 1 then
                    local tgt = ResolveWantedCombatTarget(ent)
                    if tgt ~= curEnemy and IsLivingHostileTargetForOfficer(npc, tgt) then
                        local d2 = npcPos:DistToSqr(tgt:GetPos())
                        if d2 < faceD2 and npc:Visible(tgt) then
                            faceD2 = d2
                            faceThreat = tgt
                        end
                    end
                end
            end
            if IsValid(faceThreat) then
                state.lastEnemySeenTime = now
                local starSrc = IsValid(faceThreat.MCPD_WantedProxyOwner) and faceThreat.MCPD_WantedProxyOwner or faceThreat
                return faceThreat, GetEntityStars(starSrc)
            end
            local starSrc = IsValid(curEnemy.MCPD_WantedProxyOwner) and curEnemy.MCPD_WantedProxyOwner or curEnemy
            return curEnemy, GetEntityStars(starSrc)
        end
    end

    -- 2. Otherwise pick the NEAREST visible hostile wanted target first, then nearest overall wanted target.
    local bestVis, bestVisD2, bestVisStars = NULL, math.huge, 0
    local bestAny, bestAnyD2, bestAnyStars = NULL, math.huge, 0

    for ent, w in pairs(EntityWanted) do
        if IsValid(ent) and (w.stars or 0) >= 1 then
            local tgt = ResolveWantedCombatTarget(ent)
            if IsLivingHostileTargetForOfficer(npc, tgt) then
                local d2 = npcPos:DistToSqr(tgt:GetPos())
                if d2 < bestVisD2 and npc:Visible(tgt) then
                    bestVis, bestVisD2, bestVisStars = tgt, d2, w.stars or 1
                elseif d2 < bestAnyD2 then
                    bestAny, bestAnyD2, bestAnyStars = tgt, d2, w.stars or 1
                end
            end
        end
    end

    if IsValid(bestVis) then
        if state then state.lastEnemySeenTime = now end
        return bestVis, bestVisStars
    end
    return bestAny, bestAnyStars
end

local function NudgeOfficerTowardTarget(npc, state, target, now, forceChase)
    if not IsValid(npc) or not IsValid(target) or not state or state.playingAnim or state.isAreaGuard or state.isParking or state.standoffLocked then return end
    if npc:Visible(target) then return end -- NEVER interrupt native HL2 combat/cover/firing while enemy is visible!

    local curSched = npc.GetCurrentSchedule and npc:GetCurrentSchedule() or -1
    local isIdle = (curSched == SCHED_IDLE_STAND or curSched == SCHED_ALERT_STAND or curSched == SCHED_IDLE_WANDER or curSched == SCHED_NONE)
    if not isIdle and not forceChase then return end
    if now < (state.nextMoveNudge or 0) then return end

    local pos = target:GetPos()
    local dist2 = npc:GetPos():DistToSqr(pos)
    state.nextMoveNudge = now + 3.8
    npc:UpdateEnemyMemory(target, pos)
    if dist2 <= (950 * 950) then
        npc:SetSchedule(SCHED_CHASE_ENEMY)
    else
        npc:SetLastPosition(pos)
        npc:SetSchedule(SCHED_FORCED_GO_RUN)
    end
end

local function AlertEntireMCPDForce(suspect)
    if not IsValid(suspect) then return end
    if suspect:IsPlayer() and (not suspect:Alive() or ImprisonedPlayers[suspect] or ActiveSwatStandoffs[suspect]) then return end
    if suspect:IsNPC() and suspect:Health() <= 0 then return end

    local combatTarget = ResolveWantedCombatTarget(suspect)
    if not IsValid(combatTarget) then return end
    local pos = combatTarget:GetPos()
    local now = CurTime()

    if MCPD_POLICE.ShouldUseNonLethalOn and MCPD_POLICE.ShouldUseNonLethalOn(suspect) then return end
    for npc, state in pairs(ActiveMCPD) do
        if IsValid(npc) and npc:Health() > 0 and not state.isParking and not state.standoffLocked and not state.nonLethalLocked and not state.tactical then
            npc:AddEntityRelationship(combatTarget, D_HT, 99)
            npc:UpdateEnemyMemory(combatTarget, pos)

            local wep = npc:GetActiveWeapon()
            if not IsValid(wep) or wep:GetClass() == "weapon_stunstick" then
                SetMCPDWeapon(npc, state, state.info.combatWep or "weapon_mcpd_glock", false)
            end

            -- NEVER steal/overwrite an officer's enemy if they are already fighting a living hostile target!
            local curEnemy = npc:GetEnemy()
            if not IsLivingHostileTargetForOfficer(npc, curEnemy) then
                npc:SetEnemy(combatTarget)
                if npc:Visible(combatTarget) then
                    state.lastEnemySeenTime = now
                else
                    NudgeOfficerTowardTarget(npc, state, combatTarget, now, false)
                end
            end
        end
    end
end

local function AlertNearbyMCPD(suspect, radius)
    if not IsValid(suspect) then return end
    if suspect:IsPlayer() and (not suspect:Alive() or ImprisonedPlayers[suspect] or ActiveSwatStandoffs[suspect]) then return end
    if suspect:IsNPC() and suspect:Health() <= 0 then return end

    local combatTarget = ResolveWantedCombatTarget(suspect)
    if not IsValid(combatTarget) then return end
    local pos = combatTarget:GetPos()
    local r2 = radius * radius
    local now = CurTime()

    if MCPD_POLICE.ShouldUseNonLethalOn and MCPD_POLICE.ShouldUseNonLethalOn(suspect) then return end
    for npc, state in pairs(ActiveMCPD) do
        if IsValid(npc) and npc:Health() > 0 and not state.isParking and not state.standoffLocked and not state.nonLethalLocked and not state.tactical then
            npc:AddEntityRelationship(combatTarget, D_HT, 99)
            if npc:GetPos():DistToSqr(pos) <= r2 then
                local wep = npc:GetActiveWeapon()
                if not IsValid(wep) or wep:GetClass() == "weapon_stunstick" then
                    SetMCPDWeapon(npc, state, state.info.combatWep or "weapon_mcpd_glock", false)
                end
                npc:UpdateEnemyMemory(combatTarget, pos)
                local curEnemy = npc:GetEnemy()
                if not IsLivingHostileTargetForOfficer(npc, curEnemy) then
                    npc:SetEnemy(combatTarget)
                    if npc:Visible(combatTarget) then
                        state.lastEnemySeenTime = now
                    else
                        NudgeOfficerTowardTarget(npc, state, combatTarget, now, false)
                    end
                end
            end
        end
    end
end

local InitMCPDUnit

local function FindReinforcementSpawnPos(targetEnt)
    local isVec = isvector(targetEnt)
    if (not isVec) and (not IsValid(targetEnt)) then return nil end
    local center = isVec and targetEnt or targetEnt:GetPos()
    local mins, maxs = Vector(-18, -18, 0), Vector(18, 18, 72)

    -- Collect player eyes & aim directions so reinforcements NEVER pop in visibly in front of the player!
    local viewers = {}
    for _, ply in ipairs(player.GetAll()) do
        if IsValid(ply) and ply:Alive() then
            local fwd = ply:GetAimVector()
            fwd.z = 0
            if fwd:LengthSqr() > 0.001 then fwd:Normalize() else fwd = Vector(1, 0, 0) end
            viewers[#viewers + 1] = { ply = ply, eye = ply:EyePos(), fwd = fwd }
        end
    end

    local minD = math.min(500, CONFIG.ReinforceMinDist or 750)
    local maxD = math.max(1250, CONFIG.ReinforceMaxDist or 1500)
    local bestCorner, bestCornerScore = nil, -math.huge
    local bestBehind, bestBehindScore = nil, -math.huge
    local bestFallback, bestFallbackScore = nil, -math.huge

    for attempt = 1, 36 do
        local ang = math.Rand(0, math.pi * 2)
        -- First half of probes prefer closer "just around the corner" distances so SWAT runs in fast!
        local dist = (attempt <= 20) and math.Rand(minD, math.min(maxD, 1050)) or math.Rand(minD, maxD)
        local probe = center + Vector(math.cos(ang) * dist, math.sin(ang) * dist, 128)

        local groundTr = util.TraceHull({
            start = probe, endpos = probe - Vector(0, 0, 340),
            mins = mins, maxs = maxs, mask = MASK_NPCSOLID_BRUSHONLY,
        })

        if groundTr.Hit and not groundTr.StartSolid and not groundTr.AllSolid then
            local dest = groundTr.HitPos + Vector(0, 0, 6)
            if math.abs(dest.z - center.z) <= 260 then
                local spaceTr = util.TraceHull({
                    start = dest, endpos = dest, mins = mins, maxs = maxs, mask = MASK_NPCSOLID,
                })
                if not spaceTr.Hit then
                    -- Verify at least one open exit direction so units don't spawn trapped inside a closed box
                    local chest = dest + Vector(0, 0, 44)
                    local hasExit = false
                    for _, dir in ipairs({ Vector(1, 0, 0), Vector(-1, 0, 0), Vector(0, 1, 0), Vector(0, -1, 0) }) do
                        local exTr = util.TraceLine({ start = chest, endpos = chest + dir * 88, mask = MASK_NPCSOLID_BRUSHONLY })
                        if not exTr.Hit then hasExit = true break end
                    end
                    if hasExit then
                        local hiddenFromAll = true
                        local behindAll = true
                        local worstDot = -1

                        for _, v in ipairs(viewers) do
                            local toDest = (dest - v.eye)
                            toDest.z = 0
                            local dot = (toDest:LengthSqr() > 1) and toDest:GetNormalized():Dot(v.fwd) or 1
                            if dot > worstDot then worstDot = dot end
                            if dot > -0.20 then behindAll = false end

                            local losTr = util.TraceLine({
                                start  = v.eye,
                                endpos = dest + Vector(0, 0, 54),
                                filter = v.ply,
                                mask   = MASK_SOLID_BRUSHONLY,
                            })
                            if not losTr.Hit then
                                hiddenFromAll = false
                            end
                        end

                        -- Ideal "around the corner" distance is ~720u (close enough to sprint around the corner fast)
                        local distScore = -math.abs(dist - 720) * 0.25 - worstDot * 120
                        if hiddenFromAll and #viewers > 0 then
                            if distScore > bestCornerScore then
                                bestCorner = dest
                                bestCornerScore = distScore
                            end
                        elseif behindAll and #viewers > 0 then
                            local bScore = -math.abs(dist - 880) * 0.20 - worstDot * 160
                            if bScore > bestBehindScore then
                                bestBehind = dest
                                bestBehindScore = bScore
                            end
                        else
                            local fScore = -worstDot * 220 + dist * 0.15
                            if fScore > bestFallbackScore then
                                bestFallback = dest
                                bestFallbackScore = fScore
                            end
                        end
                    end
                end
            end
        end
    end

    return bestCorner or bestBehind or bestFallback
end

local GetVehicleForwardInfo -- forward-declared for roadblock heading fallback
local MCPD_PoliceForceGraceUntil = 0

--- Universal Police Officer check: recognizes ALL MCPD ranks, SWAT, Juggernauts,
--- Area Guards, Undercover Officers, Prison Guards, Combine Military, AND stock HL2 Metrocops!
local function IsAnyPoliceOfficer(ent)
    if not IsValid(ent) then return false end
    if ActiveMCPD[ent] or ent.IsMCPDUnit or (TBMG_SYNC and TBMG_SYNC.IsMCPD(ent)) then return true end
    if ent.MCPD_IsPrisonGuard or ent.IsMCPDMilitary or ActiveMilitarySoldiers[ent] or ent.IsCoronerOfficer or ent.IsDetective then return true end
    return false          -- a normal HL2 metrocop is not MCPD: the mod leaves them alone
end

local function HasAnyActivePoliceForce()
    if MCPD_POLICE.IsCivilWarActive and MCPD_POLICE.IsCivilWarActive() then return true end
    if CurTime() < (MCPD_PoliceForceGraceUntil or 0) then return true end
    if CountActiveMCPD() > 0 or next(HijackedVehicles) ~= nil then return true end
    for _, cr in ipairs(ents.FindByClass("ent_mcpd_cruiser")) do
        if IsValid(cr) and not cr.Dismounted then return true end
    end
    for _, sv in ipairs(ents.FindByClass("ent_mcpd_swat_van")) do
        if IsValid(sv) and not sv.Dismounted then return true end
    end
    for _, sm in ipairs(ents.FindByClass("ent_mcpd_semi")) do
        if IsValid(sm) and not sm.Dismounted and not sm.IsDestroyed then return true end
    end
    for _, apc in ipairs(ents.FindByClass("ent_mcpd_apc")) do
        if IsValid(apc) and not apc.Dying and not apc.IsDead then return true end
    end
    for _, ch in ipairs(ents.FindByClass("ent_mcpd_chopper")) do
        if IsValid(ch) and not ch.Dying and not ch.IsDead then return true end
    end
    return false
end

--- Resolves the Player driving ANY vehicle (stock HL2, Simfphys, Glide, LVS, or stolen TBMG car/van/cruiser/truck)
function MCPD_POLICE.GetVehicleDriverPlayer(ent)
    if not IsValid(ent) then return nil end
    if ent:IsPlayer() then return ent end
    if IsValid(ent.PlayerDriver) and ent.PlayerDriver:IsPlayer() then return ent.PlayerDriver end
    if IsValid(ent.CabOwner) and IsValid(ent.CabOwner.PlayerDriver) then return ent.CabOwner.PlayerDriver end
    if ent.GetDriver then
        local d = ent:GetDriver()
        if IsValid(d) and d:IsPlayer() then return d end
    end
    if ent.GetDriverSeat then
        local s = ent:GetDriverSeat()
        if IsValid(s) and s.GetDriver then
            local d = s:GetDriver()
            if IsValid(d) and d:IsPlayer() then return d end
        end
    end
    if IsValid(ent.DriverSeat) and ent.DriverSeat.GetDriver then
        local d = ent.DriverSeat:GetDriver()
        if IsValid(d) and d:IsPlayer() then return d end
    end
    return nil
end

--- Resolves true vehicle, horizontal driving speed, & velocity vector across ALL GMod vehicles
--- (Stock HL2, Simfphys, LVS, Glide, SCars, custom seats) and NEVER triggers while noclipping!
local function GetPlayerVehicleAndSpeed(ply, now)
    now = now or CurTime()
    if not IsValid(ply) or not ply:IsPlayer() then return false, NULL, 0, Vector(0, 0, 0) end
    if ply:GetMoveType() == MOVETYPE_NOCLIP then return false, NULL, 0, Vector(0, 0, 0) end

    local seat = ply:GetVehicle()
    local rootVeh = NULL
    if ply.GetSimfphys and IsValid(ply:GetSimfphys()) then
        rootVeh = ply:GetSimfphys()
    elseif ply.lvsGetVehicle and IsValid(ply:lvsGetVehicle()) then
        rootVeh = ply:lvsGetVehicle()
    elseif IsValid(ply:GetNWEntity("GlideVehicle", NULL)) then
        rootVeh = ply:GetNWEntity("GlideVehicle", NULL)
    elseif IsValid(seat) then
        rootVeh = seat
        local safety = 0
        while IsValid(rootVeh:GetParent()) and safety < 5 do
            rootVeh = rootVeh:GetParent()
            safety = safety + 1
        end
    end

    local inAnyCar = ply:InVehicle() or IsValid(seat) or IsValid(rootVeh)
    if not inAnyCar then
        ply.MCPD_LastVehPos  = nil
        ply.MCPD_LastVehTime = nil
        local pVel = ply:GetVelocity()
        pVel.z = 0
        return false, NULL, pVel:Length(), pVel
    end

    local bestVec = ply:GetVelocity()
    bestVec.z = 0
    local bestSpd = bestVec:Length()

    local function ConsiderVel(v)
        if not v then return end
        local flat = Vector(v.x, v.y, 0)
        local l = flat:Length()
        if l > bestSpd then
            bestSpd = l
            bestVec = flat
        end
    end

    if IsValid(seat) then ConsiderVel(seat:GetVelocity()) end
    if IsValid(rootVeh) then
        ConsiderVel(rootVeh:GetVelocity())
        local phys = rootVeh:GetPhysicsObject()
        if IsValid(phys) then ConsiderVel(phys:GetVelocity()) end
    end

    -- Position-delta fallback (handles scripted / parented modded cars whose GetVelocity() reports 0!)
    local curPos = IsValid(rootVeh) and rootVeh:GetPos() or ply:GetPos()
    if ply.MCPD_LastVehPos and ply.MCPD_LastVehTime then
        local dt = now - ply.MCPD_LastVehTime
        if dt > 0.05 and dt < 2.0 then
            local deltaVec = Vector(curPos.x - ply.MCPD_LastVehPos.x, curPos.y - ply.MCPD_LastVehPos.y, 0) / dt
            local deltaSpd = deltaVec:Length()
            if deltaSpd < 3500 and deltaSpd > bestSpd then
                bestSpd = deltaSpd
                bestVec = deltaVec
            end
        end
    end
    if (not ply.MCPD_LastVehTime) or (now - ply.MCPD_LastVehTime) >= 0.08 then
        ply.MCPD_LastVehPos  = curPos
        ply.MCPD_LastVehTime = now
    end

    if bestSpd >= 90 then
        ply.MCPD_LastDriveDir  = bestVec:GetNormalized()
        ply.MCPD_LastDriveTime = now
    end

    return true, (IsValid(rootVeh) and rootVeh or seat), bestSpd, bestVec
end

function MCPD_POLICE.GetPlayerVehicleInfo(ply)
    return GetPlayerVehicleAndSpeed(ply, CurTime())
end

local function ResolveTargetDriveForward(targetEnt)
    if not IsValid(targetEnt) then return Vector(1, 0, 0) end
    local now = CurTime()
    if targetEnt:IsPlayer() then
        local _, rootVeh, spd, velVec = GetPlayerVehicleAndSpeed(targetEnt, now)
        if spd >= 90 and velVec:LengthSqr() > 100 then
            return velVec:GetNormalized()
        end
        if targetEnt.MCPD_LastDriveDir and (now - (targetEnt.MCPD_LastDriveTime or 0)) <= 6.5 then
            return targetEnt.MCPD_LastDriveDir
        end
        if IsValid(rootVeh) and GetVehicleForwardInfo then
            local nose = GetVehicleForwardInfo(rootVeh)
            if nose and nose:LengthSqr() > 0.01 then return nose end
        end
        local ef = targetEnt:EyeAngles():Forward()
        ef.z = 0
        if ef:LengthSqr() > 0.01 then ef:Normalize() return ef end
    else
        local vel = targetEnt:GetVelocity()
        vel.z = 0
        if vel:LengthSqr() > 900 then return vel:GetNormalized() end
        local f = targetEnt:GetForward()
        f.z = 0
        if f:LengthSqr() > 0.01 then f:Normalize() return f end
    end
    return Vector(1, 0, 0)
end

local function IsSpotVisibleToAnyPlayer(spot)
    local checkPt = spot + Vector(0, 0, 56)
    for _, ply in ipairs(player.GetAll()) do
        if IsValid(ply) and ply:Alive() then
            local eyePos = ply:EyePos()
            local diff   = checkPt - eyePos
            local d2     = diff:LengthSqr()
            if d2 <= (360 * 360) then return true end
            local dir = diff:GetNormalized()
            local eyeFwd = ply:EyeAngles():Forward()
            if eyeFwd:Dot(dir) > 0.18 then
                local tr = util.TraceLine({
                    start  = eyePos,
                    endpos = checkPt,
                    filter = { ply, ply:GetVehicle() },
                    mask   = MASK_SOLID_BRUSHONLY,
                })
                if not tr.Hit then return true end
            end
        end
    end
    return false
end

local function ComputeNaturalRoadHeading(spawnPos, targetPos)
    local toward = targetPos - spawnPos
    toward.z = 0
    local towardYaw = (toward:LengthSqr() > 4) and toward:Angle().y or 0

    local bestYaw, bestScore = towardYaw, -999
    for _, off in ipairs({ 0, -35, 35, -75, 75, -110, 110, 180 }) do
        local candYaw = towardYaw + off
        local rad = math.rad(candYaw)
        local dir = Vector(math.cos(rad), math.sin(rad), 0)
        local tr = util.TraceHull({
            start  = spawnPos + Vector(0, 0, 38),
            endpos = spawnPos + Vector(0, 0, 38) + dir * 320,
            mins   = Vector(-28, -28, -8),
            maxs   = Vector( 28,  28, 24),
            mask   = MASK_SOLID_BRUSHONLY,
        })
        local score = tr.Fraction * 2.5 + math.cos(math.rad(off)) * 0.9
        if TBMG_TRAFFIC and TBMG_TRAFFIC.ProbeRoadSurface then
            local _, isRoad = TBMG_TRAFFIC.ProbeRoadSurface(spawnPos + dir * 210)
            if isRoad then score = score + 1.6 end
        end
        if score > bestScore then
            bestScore = score
            bestYaw = candYaw
        end
    end
    return bestYaw
end

--- Natural around-the-corner vehicle spawner:
--- Prefers wall-occluded side streets / corners & behind-FOV road spots so backup cruisers pull out
--- naturally from around corners instead of popping into view in front of the player!
--- Returns: dest (Vector or nil), spawnYaw (world heading the cruiser nose should face)
local function FindVehicleSpawnPos(targetEnt, minDist, maxDist, preferBehind)
    if not IsValid(targetEnt) then return nil, 0 end
    local center   = targetEnt:GetPos()
    local driveFwd = ResolveTargetDriveForward(targetEnt)
    local driveYaw = driveFwd:Angle().y
    local eyeFwd   = targetEnt:IsPlayer() and targetEnt:EyeAngles():Forward() or driveFwd
    eyeFwd.z = 0
    if eyeFwd:LengthSqr() > 0.01 then eyeFwd:Normalize() else eyeFwd = driveFwd end
    local eyeYaw   = eyeFwd:Angle().y

    local mins, maxs = Vector(-66, -66, 8), Vector(66, 66, 76)
    local dMin = minDist or 820
    local dMax = maxDist or 1850

    local bestCornerRoad   = nil
    local bestBehindRoad   = nil
    local bestHiddenGround = nil
    local bestAnyGround    = nil

    for attempt = 1, 44 do
        local angDeg
        if attempt <= 20 then
            -- Around-the-corner flanking / side-street angles (both ahead-flank & side intersections!)
            local sideSign = (attempt % 2 == 0) and 1 or -1
            angDeg = driveYaw + sideSign * math.Rand(35, 130)
        elseif preferBehind and attempt <= 34 then
            -- Behind player's view cone so units roll up naturally from behind
            angDeg = eyeYaw + 180 + math.Rand(-65, 65)
        else
            angDeg = math.Rand(0, 360)
        end

        local rad   = math.rad(angDeg)
        local dist  = math.Rand(dMin, dMax)
        local probe = center + Vector(math.cos(rad) * dist, math.sin(rad) * dist, 160)

        if util.IsInWorld(probe) then
            local groundTr = util.TraceHull({
                start = probe, endpos = probe - Vector(0, 0, 400),
                mins = Vector(-34, -34, 0), maxs = Vector(34, 34, 24),
                mask = MASK_SOLID_BRUSHONLY,
            })
            if groundTr.Hit and not groundTr.StartSolid and not groundTr.AllSolid and groundTr.HitNormal.z >= 0.78 then
                local dest = groundTr.HitPos + Vector(0, 0, 12)
                local spaceTr = util.TraceHull({
                    start = dest, endpos = dest,
                    mins = mins, maxs = maxs,
                    mask = MASK_SOLID,
                })
                if not spaceTr.Hit and not spaceTr.StartSolid then
                    local visible = IsSpotVisibleToAnyPlayer(dest)
                    local isRoad  = false
                    if TBMG_TRAFFIC and TBMG_TRAFFIC.ProbeRoadSurface then
                        local _, rd = TBMG_TRAFFIC.ProbeRoadSurface(dest)
                        isRoad = rd == true
                    end

                    -- Check if a solid wall/building sits between player & spot ("around a corner"!)
                    local cornerOccluded = false
                    if targetEnt:IsPlayer() then
                        local losTr = util.TraceLine({
                            start  = targetEnt:EyePos(),
                            endpos = dest + Vector(0, 0, 56),
                            filter = { targetEnt, targetEnt:GetVehicle() },
                            mask   = MASK_SOLID_BRUSHONLY,
                        })
                        cornerOccluded = losTr.Hit == true
                    end

                    if not visible then
                        if cornerOccluded and isRoad then
                            bestCornerRoad = dest
                            break -- Ideal around-the-corner road spawn!
                        elseif isRoad and not bestBehindRoad then
                            bestBehindRoad = dest
                        elseif cornerOccluded and not bestHiddenGround then
                            bestHiddenGround = dest
                        elseif not bestHiddenGround then
                            bestHiddenGround = dest
                        end
                    elseif not bestAnyGround then
                        bestAnyGround = dest
                    end
                end
            end
        end
    end

    local chosen = bestCornerRoad or bestBehindRoad or bestHiddenGround or bestAnyGround or FindReinforcementSpawnPos(targetEnt)
    if not chosen then return nil, 0 end
    local spawnYaw = ComputeNaturalRoadHeading(chosen, center)
    return chosen, spawnYaw
end

--- Finds an open road/ground spot FAR AHEAD ("one mile away": 2,600u - 4,600u strictly ahead, NEVER behind!)
--- of a driving suspect using their true vehicle velocity vector!
--- Returns: dest (Vector or nil), roadblockYaw (sideways angle for +Y nose vehicles), driveFwd (Vector)
local function FindRoadblockAheadPos(targetEnt, customDists)
    if not IsValid(targetEnt) then return nil, 0, Vector(1, 0, 0) end
    local center   = targetEnt:GetPos()
    local driveFwd = ResolveTargetDriveForward(targetEnt)
    local right    = Vector(-driveFwd.y, driveFwd.x, 0)

    local mins, maxs     = Vector(-105, -105, 10), Vector(105, 105, 96)
    local distCandidates = customDists or { 4600, 4000, 3400, 2800, 2200 }
    local sideOffsets    = { 0, -140, 140, -280, 280, -420, 420 }

    local bestRoadPos   = nil
    local bestGroundPos = nil

    for _, d in ipairs(distCandidates) do
        for _, side in ipairs(sideOffsets) do
            local probe = center + driveFwd * d + right * side + Vector(0, 0, 180)
            if util.IsInWorld(probe) then
                local groundTr = util.TraceHull({
                    start = probe, endpos = probe - Vector(0, 0, 480),
                    mins = Vector(-44, -44, 0), maxs = Vector(44, 44, 24),
                    mask = MASK_SOLID_BRUSHONLY,
                })
                if groundTr.Hit and not groundTr.StartSolid and not groundTr.AllSolid and groundTr.HitNormal.z >= 0.80 then
                    local dest = groundTr.HitPos + Vector(0, 0, 14)
                    local toDest = Vector(dest.x - center.x, dest.y - center.y, 0)
                    if toDest:LengthSqr() > 40000 then
                        toDest:Normalize()
                        -- Mathematical guarantee: roadblock is STRICTLY AHEAD (dot >= 0.72), NEVER behind the player!
                        if toDest:Dot(driveFwd) >= 0.72 then
                            local spaceTr = util.TraceHull({
                                start = dest, endpos = dest,
                                mins = mins, maxs = maxs,
                                mask = MASK_SOLID,
                            })
                            if not spaceTr.Hit and not spaceTr.StartSolid then
                                local isRoad = false
                                if TBMG_TRAFFIC and TBMG_TRAFFIC.ProbeRoadSurface then
                                    local _, rd = TBMG_TRAFFIC.ProbeRoadSurface(dest)
                                    isRoad = rd == true
                                end
                                if isRoad then
                                    bestRoadPos = dest
                                    break
                                elseif not bestGroundPos then
                                    bestGroundPos = dest
                                end
                            end
                        end
                    end
                end
            end
        end
        if bestRoadPos then break end
    end

    local chosen = bestRoadPos or bestGroundPos
    if not chosen then return nil, 0, driveFwd end
    -- Sideways yaw: +Y nose models (`models/buggy.mdl` & `models/combine_apc.mdl`) sit perpendicular across driveFwd!
    local roadblockYaw = driveFwd:Angle().y + ((math.random() < 0.5) and 0 or 180)
    return chosen, roadblockYaw, driveFwd
end

--- Checks whether ANY living player can currently see an entity (or is close to it)
local function IsSeenByAnyPlayer(ent)
    if not IsValid(ent) then return false end
    local ePos = ent:WorldSpaceCenter()
    for _, ply in ipairs(player.GetAll()) do
        if IsValid(ply) and ply:Alive() then
            local eyePos = ply:EyePos()
            local diff   = ePos - eyePos
            local d2     = diff:LengthSqr()
            if d2 <= (1150 * 1150) then return true end
            local dir = diff:GetNormalized()
            if ply:GetAimVector():Dot(dir) >= 0.38 then
                local tr = util.TraceLine({
                    start  = eyePos,
                    endpos = ePos,
                    filter = { ply, ply:GetVehicle(), ent },
                    mask   = MASK_SOLID_BRUSHONLY,
                })
                if not tr.Hit then return true end
            end
        end
    end
    return false
end

local function GetMinDistToAnyPlayer(pos)
    local best = math.huge
    for _, ply in ipairs(player.GetAll()) do
        if IsValid(ply) and ply:Alive() then
            local d = ply:GetPos():Distance(pos)
            if d < best then best = d end
        end
    end
    return best
end

--- Anti-Lag Unseen Far-Unit Despawner:
--- Removes distant pursuit choppers, APCs, cruisers, and reinforcement units when NO player is looking at them,
--- preventing laggy piles of units/choppers across the map while protecting active far-ahead roadblocks!
local function PruneDistantUnseenPoliceUnits(now)
    if #player.GetAll() == 0 then return end
    local prunedOfficer = false

    -- 1. Pursuit Hunter-Choppers (prune aggressively when > 2 active so choppers never pile up and lag!)
    local pursuitChoppers = {}
    for _, ch in ipairs(ents.FindByClass("ent_mcpd_chopper")) do
        if IsValid(ch) and not ch.StandalonePatrol and not ch.Dying then
            pursuitChoppers[#pursuitChoppers + 1] = ch
        end
    end
    local chopCount = #pursuitChoppers
    for _, ch in ipairs(pursuitChoppers) do
        local age = now - (ch.SpawnTime or ch:GetCreationTime() or now)
        if age > 10 then
            local minD = GetMinDistToAnyPlayer(ch:GetPos())
            local limit = (chopCount > 2) and 2600 or 3600
            if minD > limit and not IsSeenByAnyPlayer(ch) then
                ch:Remove()
                chopCount = chopCount - 1
            end
        end
    end

    -- 2. Combine APCs (despawn promptly once player leaves the area!)
    for _, apc in ipairs(ents.FindByClass("ent_mcpd_apc")) do
        if IsValid(apc) and not apc.StandalonePatrol and not apc.Dying then
            local age  = now - (apc.RoadblockBorn or apc.SpawnTime or apc:GetCreationTime() or now)
            local minD = GetMinDistToAnyPlayer(apc:GetPos())
            local shouldPrune = false
            if apc.RoadblockMode then
                if (minD > 3800) or (age > 18 and minD > 1550) then
                    shouldPrune = true
                end
            elseif age > 8 and minD > 1950 then
                shouldPrune = true
            end
            if shouldPrune and (minD > 3800 or not IsSeenByAnyPlayer(apc)) then
                apc:Remove()
            end
        end
    end

    -- 3. Auto-Dispatched Pursuit, Roadblock, & Abandoned Police Cruisers (despawn fast once player leaves the area!)
    for _, cr in ipairs(ents.FindByClass("ent_mcpd_cruiser")) do
        if IsValid(cr) and not cr.PatrolMode and not cr.IsGlobalTraffic and not cr.ChasePartnerMode and not IsValid(cr.PlayerDriver) then
            local age  = now - (cr.EmptySince or cr.RoadblockBorn or cr.SpawnTime or cr:GetCreationTime() or now)
            local minD = GetMinDistToAnyPlayer(cr:GetPos())
            local shouldPrune = false
            if cr.Dismounted then
                -- Empty abandoned cop cars vanish promptly as soon as the player leaves that block!
                if (age > 8 and minD > 1300) or (age > 18 and minD > 2200) then
                    shouldPrune = true
                end
            elseif cr.RoadblockMode then
                if (minD > 3600) or (age > 18 and minD > 1450) then
                    shouldPrune = true
                end
            elseif (age > 7 and minD > 1750) or (age > 14 and minD > 2800) then
                shouldPrune = true
            end
            if shouldPrune and (minD > 2800 or not IsSeenByAnyPlayer(cr)) then
                cr:Remove()
            end
        end
    end

    -- 3B. Auto-Dispatched SWAT Vans & Police Transport Vans (despawn fast once player leaves the area!)
    for _, sv in ipairs(ents.FindByClass("ent_mcpd_swat_van")) do
        if IsValid(sv) and not sv.PatrolMode and not sv.IsGlobalTraffic and not IsValid(sv.PlayerDriver) then
            local age  = now - (sv.EmptySince or sv.SpawnTime or sv:GetCreationTime() or now)
            local minD = GetMinDistToAnyPlayer(sv:GetPos())
            local shouldPrune = false
            if sv.Dismounted then
                if (age > 8 and minD > 1350) or (age > 18 and minD > 2200) then
                    shouldPrune = true
                end
            elseif (age > 8 and minD > 1850) or (age > 16 and minD > 2900) then
                shouldPrune = true
            end
            if shouldPrune and (minD > 2900 or not IsSeenByAnyPlayer(sv)) then
                sv:Remove()
            end
        end
    end

    -- 3C. Auto-Dispatched Police Semi Trucks (despawn fast once player leaves the area!)
    for _, sm in ipairs(ents.FindByClass("ent_mcpd_semi")) do
        if IsValid(sm) and not sm.PatrolMode and not sm.IsGlobalTraffic and not IsValid(sm.PlayerDriver) then
            local age  = now - (sm.EmptySince or sm.SpawnTime or sm:GetCreationTime() or now)
            local minD = GetMinDistToAnyPlayer(sm:GetPos())
            local shouldPrune = false
            if sm.Dismounted then
                if (age > 8 and minD > 1450) or (age > 18 and minD > 2300) then
                    shouldPrune = true
                end
            elseif (age > 8 and minD > 1950) or (age > 16 and minD > 3000) then
                shouldPrune = true
            end
            if shouldPrune and (minD > 3000 or not IsSeenByAnyPlayer(sm)) then
                sm:Remove()
            end
        end
    end

    -- 4. Wave-spawned Reinforcement MCPD Officers (never deletes player-placed standalone cops!)
    for npc, _ in pairs(ActiveMCPD) do
        if IsValid(npc) and npc:Health() > 0 and npc.MCPD_IsReinforcement then
            local age  = now - (npc.RoadblockBorn or npc:GetCreationTime() or now)
            local minD = GetMinDistToAnyPlayer(npc:GetPos())
            local limit = npc.MCPD_IsRoadblockUnit and ((age > 32) and 1900 or 6200) or 2400
            if age > 12 and minD > limit and not IsSeenByAnyPlayer(npc) then
                ActiveMCPD[npc] = nil
                npc:Remove()
                prunedOfficer = true
            end
        end
    end

    -- 5. Wave-spawned Combine Military Soldiers
    for sol, _ in pairs(ActiveMilitarySoldiers) do
        if IsValid(sol) and sol:Health() > 0 then
            local age  = now - (sol.RoadblockBorn or sol:GetCreationTime() or now)
            local minD = GetMinDistToAnyPlayer(sol:GetPos())
            local limit = sol.MCPD_IsRoadblockUnit and ((age > 32) and 1900 or 6200) or 2400
            if age > 10 and minD > limit and not IsSeenByAnyPlayer(sol) then
                ActiveMilitarySoldiers[sol] = nil
                sol:Remove()
                prunedOfficer = true
            end
        else
            ActiveMilitarySoldiers[sol] = nil
        end
    end

    if prunedOfficer then CountActiveMCPD() end
end

--- Spawns a classic 2-cruiser + 2-officer MCPD Roadblock sideways across a road (ONLY when driving a vehicle & within cop car limiter)!
local function DeployCruiserRoadblockAt(pos, driveFwd, suspect, isLoopAmbush)
    if MCPD_POLICE.IsCivilWarActive and MCPD_POLICE.IsCivilWarActive() then return false end
    if MCPD_POLICE.WantedSpawnCarsEnabled and not MCPD_POLICE.WantedSpawnCarsEnabled() then return false end
    if not pos or not IsValid(suspect) then return false end
    if suspect:IsPlayer() then
        local inCar = select(1, GetPlayerVehicleAndSpeed(suspect, CurTime()))
        if not inCar then return false end
    end
    if MCPD_POLICE.CanSpawnVehicleType and not MCPD_POLICE.CanSpawnVehicleType("cop_car") then return false end
    local now   = CurTime()
    local fwd   = (driveFwd and driveFwd:LengthSqr() > 0.01) and driveFwd:GetNormalized() or Vector(1, 0, 0)
    local right = Vector(-fwd.y, fwd.x, 0)
    local baseYaw = fwd:Angle().y
    local stars = suspect:IsPlayer() and suspect:GetNWInt("MCPD_WantedStars", 0) or 3
    local spawnedAny = false

    -- Cap active roadblock cruisers per map so they never stack up
    local existingRB = 0
    for _, cr in ipairs(ents.FindByClass("ent_mcpd_cruiser")) do
        if IsValid(cr) and cr.RoadblockMode and not cr.Dismounted then existingRB = existingRB + 1 end
    end
    if existingRB >= 4 then return false end

    for idx, sideSign in ipairs({ -1, 1 }) do
        if MCPD_POLICE.CanSpawnVehicleType and not MCPD_POLICE.CanSpawnVehicleType("cop_car") then break end
        local cand = pos + right * (sideSign * 112)
        local gTr = util.TraceLine({
            start  = cand + Vector(0, 0, 120),
            endpos = cand - Vector(0, 0, 220),
            mask   = MASK_SOLID_BRUSHONLY,
        })
        if gTr.Hit and not gTr.StartSolid then
            local cPos = gTr.HitPos + Vector(0, 0, 22)
            local sTr = util.TraceHull({
                start  = cPos, endpos = cPos,
                mins   = Vector(-62, -62, 0), maxs = Vector(62, 62, 74),
                mask   = MASK_SOLID,
            })
            if not sTr.Hit then
                local cr = ents.Create("ent_mcpd_cruiser")
                if IsValid(cr) then
                    cr.RoadblockMode       = true
                    cr.RoadblockBorn       = now
                    cr.MCPD_AutoDispatched = true
                    cr:SetPos(cPos)
                    -- Slight V-wedge sideways barricade across the road!
                    cr:SetAngles(Angle(0, baseYaw + (sideSign * 16) + ((idx == 2) and 180 or 0), 0))
                    cr:Spawn()
                    cr:Activate()
                    cr:SetPursuitTarget(suspect)
                    cr:SetSirenState(true)
                    spawnedAny = true
                end
            end
        end
    end

    if not spawnedAny then return false end

    -- Spawn 2 armed officers taking cover behind the barricade!
    local rankNum = (stars >= 4) and 5 or 2
    for _, sideSign in ipairs({ -1, 1 }) do
        local oProbe = pos + fwd * 95 + right * (sideSign * 110) + Vector(0, 0, 90)
        local gTr = util.TraceLine({
            start  = oProbe,
            endpos = oProbe - Vector(0, 0, 220),
            mask   = MASK_NPCSOLID_BRUSHONLY,
        })
        if gTr.Hit and not gTr.StartSolid then
            local cop = MCPD_POLICE.SpawnArmedOfficerAt(gTr.HitPos + Vector(0, 0, 6), rankNum, suspect)
            if IsValid(cop) then
                cop.MCPD_IsReinforcement = true
                cop.MCPD_IsRoadblockUnit = true
                cop.RoadblockBorn        = now
            end
        end
    end

    if suspect:IsPlayer() then
        if isLoopAmbush then
            if TBMG_NotifyEvent then TBMG_NotifyEvent(suspect, "[MCPD Dispatch] Suspect is circling the same route — AMBUSH ROADBLOCK deployed on your loop!") end
        else
            if TBMG_NotifyEvent then TBMG_NotifyEvent(suspect, "[MCPD] WARNING: Police roadblock deployed far ahead on your route!") end
        end
    end
    return true
end

--- Circle / Loop Detector:
--- Samples the wanted player's trail every 2.0s (last 60s). If they repeatedly exit & return to the same
--- zone (>= 3 visits), deploys an ambush roadblock directly on their loop path!
local function UpdatePlayerLoopDetection(ply, w, now)
    if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return end
    if (w.stars or 0) < 2 then
        w.loopBreadcrumbs = nil
        return
    end
    if now < (w.nextLoopSample or 0) then return end
    w.nextLoopSample = now + 2.0

    local curPos = ply:GetPos()
    w.loopBreadcrumbs = w.loopBreadcrumbs or {}
    local trail = w.loopBreadcrumbs
    trail[#trail + 1] = { pos = curPos, t = now }
    if #trail > 30 then
        table.remove(trail, 1)
    end
    if #trail < 10 or now < (w.nextLoopRoadblock or 0) then return end

    local function CountZoneRevisits(innerR, outerR)
        local in2, out2 = innerR * innerR, outerR * outerR
        local visits = 0
        local inside = false
        for _, pt in ipairs(trail) do
            if (now - pt.t) <= 60.0 then
                local d2 = pt.pos:DistToSqr(curPos)
                if not inside and d2 <= in2 then
                    inside = true
                    visits = visits + 1
                elseif inside and d2 >= out2 then
                    inside = false
                end
            end
        end
        return visits
    end

    -- Detect BOTH tight donuts (420u/620u) AND city-block laps (750u/1100u)!
    local tightVisits = CountZoneRevisits(420, 620)
    local blockVisits = CountZoneRevisits(750, 1100)
    if tightVisits < 3 and blockVisits < 3 then return end

    -- Find a clean unseen point on their loop (preferring an earlier loop point >= 900u away out of sight!)
    local ambPos, ambFwd = nil, ResolveTargetDriveForward(ply)
    for i = #trail - 3, 1, -1 do
        local pt = trail[i]
        if pt and pt.pos:DistToSqr(curPos) >= (900 * 900) and not IsSpotVisibleToAnyPlayer(pt.pos) then
            local sTr = util.TraceHull({
                start  = pt.pos + Vector(0, 0, 14),
                endpos = pt.pos + Vector(0, 0, 14),
                mins   = Vector(-95, -95, 0),
                maxs   = Vector( 95,  95, 90),
                mask   = MASK_SOLID,
            })
            if not sTr.Hit then
                ambPos = pt.pos
                local nextPt = trail[i + 1]
                if nextPt then
                    local dir = nextPt.pos - pt.pos
                    dir.z = 0
                    if dir:LengthSqr() > 16 then ambFwd = dir:GetNormalized() end
                end
                break
            end
        end
    end

    if not ambPos then
        local rbPos, _, rbFwd = FindRoadblockAheadPos(ply, { 2600, 2000, 1500, 1100 })
        if rbPos then
            ambPos = rbPos
            ambFwd = rbFwd
        end
    end

    if ambPos then
        local ok = DeployCruiserRoadblockAt(ambPos, ambFwd, ply, true)
        if ok then
            w.nextLoopRoadblock = now + 35.0
            w.loopBreadcrumbs   = {}
        end
    end
end

--- Called by MCPD Cruisers when broadcasting the "committing another crime" PA warning:
--- Starts a 5.5s compliance timer; if player doesn't stop, ACTUALLY escalates +1 Wanted Star!
function MCPD_POLICE.TriggerPursuitCrimeWarning(ply, cruiser)
    if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return end
    local w = GetWantedState(ply)
    if not w then return end
    local now = CurTime()
    if (w.stars or 0) < 1 or (w.stars or 0) >= 8 then return end
    if w.crimeWarningActive or now < (w.nextCrimeWarnEscalate or 0) then return end

    if w.stars >= 1 and w.stars < 8 then
        w.crimeWarningActive    = true
        w.crimeWarningEnd       = now + 5.5
        w.nextCrimeWarnEscalate = now + 22.0
        if TBMG_SendNotice then
            TBMG_SendNotice(ply, "[MCPD] Pull over within 5 seconds or your Wanted Level will escalate!", "120,195,255", 3.5)
        end
    end
end

--- Called when a player hijacks an MCPD Cruiser or SWAT Van!
--- Guarantees the player actually becomes 2★ Wanted and starts an active police chase!
function MCPD_POLICE.ReportStolenPoliceVehicle(ply, veh)
    if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return end
    if ply:GetNWBool("MCPD_PlayerOnDuty", false) then return end
    local w = GetWantedState(ply)
    if not w then return end

    MCPD_PoliceForceGraceUntil = CurTime() + 45.0
    SetGlobalBool("MCPD_PoliceForceGrace", true)

    -- Ensure at least one active police unit exists so SetWantedLevel never gets zeroed out
    if CountActiveMCPD() == 0 then
        local sp, sy = FindVehicleSpawnPos(ply, 820, 1650, true)
        if sp then
            local cr = ents.Create("ent_mcpd_cruiser")
            if IsValid(cr) then
                local variants = { "cruiser", "crown_vic", "foot_explorer", "interceptor" }
                cr.InitialVariant = variants[math.random(1, #variants)]
                cr:SetPos(sp + Vector(0, 0, 24))
                cr:SetAngles(Angle(0, (sy or (ply:GetPos() - sp):Angle().y) - 90, 0))
                cr:Spawn()
                cr:Activate()
                cr:SetPursuitTarget(ply)
            end
        end
    end

    RecordCrime(ply, "grandTheftAuto", 1)
    local targetStars = math.max(w.stars or 0, 2)
    SetWantedLevel(ply, targetStars, false, "MCPD: Grand Theft Auto — Suspect stole a police vehicle!", false)
    w.lastSeenTime = CurTime()
    AlertEntireMCPDForce(ply)
    DispatchVehiclePursuit(ply)
end

--- Called when a player CRASHES into a police vehicle OR SHOOTS a police vehicle -> instant 2★ Wanted!
function MCPD_POLICE.ReportPoliceVehicleCrime(ply, veh, reason)
    if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() or ImprisonedPlayers[ply] then return end
    if ply:GetNWBool("MCPD_PlayerOnDuty", false) then return end
    if TBMG_IgnorePlayers and TBMG_IgnorePlayers() then return end
    local now = CurTime()
    if reason == "ram" and now < (ply.MCPD_NextRamCrime or 0) then return end
    if reason == "ram" then ply.MCPD_NextRamCrime = now + 2.5 end

    local w = GetWantedState(ply)
    if not w then return end

    MCPD_PoliceForceGraceUntil = now + 45.0
    SetGlobalBool("MCPD_PoliceForceGrace", true)
    w.surrenderOpen = false
    w.lastShotAtMcpd = now
    w.lastSeenTime = now

    if (now - (w.lastAssaultCrime or 0)) > 10.0 then
        w.lastAssaultCrime = now
        RecordCrime(ply, "assaultCop", 1)
    end

    SetWantedLevel(ply, math.max(w.stars or 0, 2), false)
    AlertEntireMCPDForce(ply)

    if IsValid(veh) and not veh.Dismounted and not IsValid(veh.PlayerDriver) then
        if veh.SetPursuitTarget then veh:SetPursuitTarget(ply) end
        if veh.SetSirenState then veh:SetSirenState(true) end
    end
end

--- Witnessed Crime Report: ONLY grants wanted stars if a living MCPD officer or occupied
--- MCPD vehicle within `maxDist` (default 1450u) has clear line-of-sight to the crime!
function MCPD_POLICE.ReportWitnessedCrime(attacker, targetEnt, desiredStars, reasonText, maxDist)
    if not IsValid(attacker) or not attacker:IsPlayer() or not attacker:Alive() or ImprisonedPlayers[attacker] then return false end
    if attacker:GetNWBool("MCPD_PlayerOnDuty", false) then return false end
    if TBMG_IgnorePlayers and TBMG_IgnorePlayers() then return false end

    local now = CurTime()
    if now < (attacker.MCPD_NextWitnessCrime or 0) then return false end

    local crimePos = IsValid(targetEnt) and targetEnt:WorldSpaceCenter() or attacker:WorldSpaceCenter()
    local attEye   = attacker:EyePos()
    local range    = maxDist or 1450
    local range2   = range * range

    local function HasClearLOS(observerPos, obsEnt)
        local tr1 = util.TraceLine({
            start  = observerPos,
            endpos = attEye,
            filter = { obsEnt, attacker, targetEnt },
            mask   = MASK_SOLID_BRUSHONLY,
        })
        if not tr1.Hit then return true end
        local tr2 = util.TraceLine({
            start  = observerPos,
            endpos = crimePos + Vector(0, 0, 24),
            filter = { obsEnt, attacker, targetEnt },
            mask   = MASK_SOLID_BRUSHONLY,
        })
        return not tr2.Hit
    end

    local witness = nil
    -- 1. Check all living on-foot MCPD units & stock Metrocops
    for npc, _ in pairs(ActiveMCPD) do
        if IsValid(npc) and npc:Health() > 0 then
            if npc:GetPos():DistToSqr(crimePos) <= range2 and HasClearLOS(npc:EyePos(), npc) then
                witness = npc
                break
            end
        end
    end
    -- 2. Check all occupied MCPD vehicles (Cruisers, SWAT/Police Vans, Semi, APC, Chopper)
    if not IsValid(witness) then
        for _, cls in ipairs({ "ent_mcpd_cruiser", "ent_mcpd_swat_van", "ent_mcpd_semi", "ent_mcpd_apc", "ent_mcpd_chopper" }) do
            for _, veh in ipairs(ents.FindByClass(cls)) do
                if IsValid(veh) and not veh.Dismounted and not veh.IsDestroyed and not veh.IsDead and not IsValid(veh.PlayerDriver) then
                    if veh:GetPos():DistToSqr(crimePos) <= range2 and HasClearLOS(veh:WorldSpaceCenter() + Vector(0, 0, 44), veh) then
                        witness = veh
                        break
                    end
                end
            end
            if IsValid(witness) then break end
        end
    end

    if not IsValid(witness) then return false end

    attacker.MCPD_NextWitnessCrime = now + 2.5
    local w = GetWantedState(attacker)
    if not w then return false end

    MCPD_PoliceForceGraceUntil = now + 45.0
    SetGlobalBool("MCPD_PoliceForceGrace", true)
    w.surrenderOpen = false
    w.lastSeenTime  = now
    RecordCrime(attacker, "civHarass", 1)

    SetWantedLevel(attacker, math.max(w.stars or 0, desiredStars or 2), false)
    AlertEntireMCPDForce(attacker)

    if witness.SetPursuitTarget and not witness.IsParkingEnforcement then
        witness:SetPursuitTarget(attacker)
        if witness.SetSirenState then witness:SetSirenState(true) end
    end

    if reasonText and TBMG_NotifyEvent then
        TBMG_NotifyEvent(attacker, reasonText)
    end
    return true
end

-- Track the last player who drove/parked any vehicle so Parking Enforcement knows who to ticket!
hook.Add("PlayerLeaveVehicle", "MCPD_TrackLastParkedDriver", function(ply, veh)
    if not IsValid(ply) or not IsValid(veh) then return end
    local rootVeh = IsValid(veh.TBMG_ParentVehicle) and veh.TBMG_ParentVehicle or veh
    rootVeh.TBMG_LastPlayerDriver = ply
    rootVeh.TBMG_ParkedSince      = CurTime()
end)

--- Finds the nearest stopped/parked player-owned or player-occupied vehicle eligible for a $150 Parking Ticket!
function MCPD_POLICE.FindParkedTicketableVehicle(searchPos, maxDist, ignoreEnt)
    local now = CurTime()
    local bestVeh, bestOwner, bestD2 = nil, nil, (maxDist or 850) ^ 2

    local function ResolveOwner(veh)
        local drv = MCPD_POLICE.GetVehicleDriverPlayer and MCPD_POLICE.GetVehicleDriverPlayer(veh) or nil
        if IsValid(drv) and drv:IsPlayer() and drv:Alive() then return drv end
        if IsValid(veh.TBMG_LastPlayerDriver) and veh.TBMG_LastPlayerDriver:IsPlayer() then
            return veh.TBMG_LastPlayerDriver
        end
        if veh.GetCreator then
            local cr = veh:GetCreator()
            if IsValid(cr) and cr:IsPlayer() then return cr end
        end
        if veh.CPPIGetOwner then
            local ow = veh:CPPIGetOwner()
            if IsValid(ow) and ow:IsPlayer() then return ow end
        end
        return nil
    end

    for _, ent in ipairs(ents.FindInSphere(searchPos, maxDist or 850)) do
        if IsValid(ent) and ent ~= ignoreEnt and not ent:IsWorld() and not ent.IsParkingEnforcement then
            local cls = ent:GetClass()
            local isCustomVeh = (cls == "ent_tbmg_civilian_car" or cls == "ent_tbmg_taxi" or cls == "ent_tbmg_van" or cls == "ent_mcpd_cruiser"
                or cls == "ent_mcpd_swat_van" or cls == "ent_tbmg_truck_driver" or cls == "ent_mcpd_semi")
            local isStockOrModVeh = (ent:IsVehicle() and cls ~= "prop_vehicle_prisoner_pod")
                or ent.IsSimfphyscar or ent.LVS or ent.IsGlideVehicle

            if isStockOrModVeh or (isCustomVeh and (ent.Dismounted or ent.DriverHijacked or IsValid(ent.PlayerDriver) or IsValid(ent.TBMG_LastPlayerDriver))) then
                if now >= (ent.TBMG_NextParkingTicket or 0) then
                    local spd = ent:GetVelocity():Length2D()
                    if spd <= 24 then
                        ent.TBMG_ParkedSince = ent.TBMG_ParkedSince or now
                        if (now - ent.TBMG_ParkedSince) >= 4.5 then
                            local owner = ResolveOwner(ent)
                            if IsValid(owner) then
                                local d2 = ent:GetPos():DistToSqr(searchPos)
                                if d2 < bestD2 then
                                    bestD2    = d2
                                    bestVeh   = ent
                                    bestOwner = owner
                                end
                            end
                        end
                    else
                        ent.TBMG_ParkedSince = nil
                    end
                end
            end
        end
    end

    return bestVeh, bestOwner
end

--- Issues a $150 MCPD Parking Ticket to the vehicle's owner/driver (civil citation — ZERO wanted stars!).
function MCPD_POLICE.IssueParkingTicket(issuerEnt, veh, ownerPly)
    if not IsValid(veh) or not IsValid(ownerPly) or not ownerPly:IsPlayer() then return false end
    local now = CurTime()
    if now < (veh.TBMG_NextParkingTicket or 0) then return false end
    veh.TBMG_NextParkingTicket = now + 60.0

    local fine = 150
    if MCPD_POLICE.AddPlayerCash then
        MCPD_POLICE.AddPlayerCash(ownerPly, -fine)
    end
    if IsValid(issuerEnt) then
        issuerEnt:EmitSound("buttons/button17.wav", 82, 118, 0.9, CHAN_ITEM)
        if issuerEnt:GetClass() == "ent_mcpd_cruiser" then
            issuerEnt:EmitSound("ambient/alarms/klaxon1.wav", 78, 128, 0.42, CHAN_AUTO)
        end
    end
    ownerPly:EmitSound("buttons/button17.wav", 72, 112, 0.75, CHAN_ITEM)

    local remaining = MCPD_POLICE.GetPlayerCash and MCPD_POLICE.GetPlayerCash(ownerPly) or (ownerPly.MCPD_Cash or 0)
    if TBMG_NotifyMoney then
        TBMG_NotifyMoney(ownerPly, "[MCPD Parking Enforcement] Parking ticket issued (-$" .. fine .. ") for illegal parking! Cash left: $" .. string.Comma(remaining))
    end
    if TBMG_SendNotice then
        TBMG_SendNotice(ownerPly, "[MCPD Parking Enforcement] TICKET ISSUED: -$150 (Illegal Parking)", "255,200,55", 3.8)
    end
    return true
end

function MCPD_POLICE.SpawnArmedOfficerAt(pos, rankNum, target, forceNoGear)
    rankNum = math.Clamp(tonumber(rankNum) or 1, 1, 8)
    local info = CONFIG.Ranks[rankNum] or CONFIG.Ranks[1]
    local npc = ents.Create(info.class or "npc_metropolice")
    if not IsValid(npc) then return NULL end

    local isCWNoGear = forceNoGear == true
        or (MCPD_POLICE.IsCivilWarActive and MCPD_POLICE.IsCivilWarActive()
            and MCPD_POLICE.IsCivilWarCopGearEnabled and not MCPD_POLICE.IsCivilWarCopGearEnabled())

    npc:SetPos(pos)
    if IsValid(target) then
        npc:SetAngles(Angle(0, (target:GetPos() - pos):Angle().y, 0))
    end
    if info.model then
        npc:SetModel(info.model)
        npc:SetKeyValue("model", info.model)
    end
    npc:SetKeyValue("mcpd_unit", "1")
    npc:SetKeyValue("mcpd_rank", tostring(rankNum))
    npc:SetKeyValue("SquadName", CONFIG.SquadName)
    if not info.isParking and not isCWNoGear and info.combatWep and info.combatWep ~= "" then
        npc:SetKeyValue("additionalequipment", info.combatWep)
        npc:SetKeyValue("weapondrawn", "1")
    else
        npc:SetKeyValue("weapondrawn", "0")
    end
    if (info.class or "npc_metropolice") == "npc_metropolice" then
        npc:SetKeyValue("manhacks", "0")
    end
    npc:Spawn()
    npc:Activate()
    npc.NPCName = info.key
    if isCWNoGear then
        npc.MCPD_NoGear = true
    end
    InitMCPDUnit(npc, rankNum, (not info.isParking) and (not isCWNoGear))
    if isCWNoGear then
        if npc.StripWeapons then npc:StripWeapons() end
        local aw = npc:GetActiveWeapon()
        if IsValid(aw) then aw:Remove() end
        if ActiveMCPD[npc] then
            ActiveMCPD[npc].noGear = true
            ActiveMCPD[npc].hasManhack = false
        end
    end

    if not info.isParking and IsValid(target) and not ActiveSwatStandoffs[target] then
        local combatTgt = ResolveWantedCombatTarget(target)
        if IsValid(combatTgt) then
            npc:AddEntityRelationship(combatTgt, D_HT, 99)
            npc:UpdateEnemyMemory(combatTgt, combatTgt:GetPos())
            npc:SetEnemy(combatTgt)
            if not npc:Visible(combatTgt) then
                npc:SetLastPosition(combatTgt:GetPos())
                npc:SetSchedule(SCHED_FORCED_GO_RUN)
            end
        end
    end
    return npc
end

local function CountActiveSWAT()
    local c = 0
    for npc, st in pairs(ActiveMCPD) do
        if IsValid(npc) and npc:Health() > 0 and st.isSWAT then
            c = c + 1
        end
    end
    return c
end

local function DeploySwatArrestSquad(suspect, desiredCount)
    if not IsValid(suspect) then return end
    local curSwat = CountActiveSWAT()
    local needed = math.max(0, (desiredCount or 2) - curSwat)
    if needed <= 0 then return end

    -- Pick an out-of-sight around-the-corner anchor so the SWAT squad spawns hidden and sprints around the corner together!
    local anchor = FindReinforcementSpawnPos(suspect)
    local mins, maxs = Vector(-18, -18, 0), Vector(18, 18, 72)
    local offsets = {
        Vector(0, 0, 0),
        Vector(64, 24, 0),
        Vector(-64, 24, 0),
        Vector(24, -64, 0),
        Vector(-24, -64, 0),
    }

    for i = 1, needed do
        local pos = nil
        if anchor then
            local off = offsets[((i - 1) % #offsets) + 1]
            local probe = anchor + off + Vector(0, 0, 48)
            local gTr = util.TraceHull({
                start = probe, endpos = probe - Vector(0, 0, 140),
                mins = mins, maxs = maxs, mask = MASK_NPCSOLID_BRUSHONLY,
            })
            if gTr.Hit and not gTr.StartSolid and not gTr.AllSolid then
                local cand = gTr.HitPos + Vector(0, 0, 6)
                local sTr = util.TraceHull({ start = cand, endpos = cand, mins = mins, maxs = maxs, mask = MASK_NPCSOLID })
                if not sTr.Hit then pos = cand end
            end
        end
        if not pos then
            pos = FindReinforcementSpawnPos(suspect)
        end
        if pos then
            local cop = MCPD_POLICE.SpawnArmedOfficerAt(pos, 5, suspect)
            if IsValid(cop) then
                cop.MCPD_IsReinforcement = true
                cop:UpdateEnemyMemory(suspect, suspect:GetPos())
                if not cop:Visible(suspect) then
                    cop:SetLastPosition(suspect:GetPos())
                    cop:SetSchedule(SCHED_FORCED_GO_RUN)
                end
            end
        end
    end
end

-- ============================================================================
-- VEHICLE PURSUIT: HOP INTO ANY NEARBY VEHICLE OR SPAWN MCPD POLICE CRUISERS!
-- ============================================================================

local function IsSuspectInVehicleOrFast(ply)
    if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return false end
    if ply:GetMoveType() == MOVETYPE_NOCLIP then return false end
    local inCar, _, spd = GetPlayerVehicleAndSpeed(ply, CurTime())
    return inCar or spd >= 470
end

local function CountActivePursuitVehicles(ply)
    local c = 0
    for _, cr in ipairs(ents.FindByClass("ent_mcpd_cruiser")) do
        if IsValid(cr) and not cr.Dismounted and not cr.RoadblockMode and cr:GetPursuitTarget() == ply then
            c = c + 1
        end
    end
    for veh, data in pairs(HijackedVehicles) do
        if IsValid(veh) and data.target == ply then
            c = c + 1
        else
            HijackedVehicles[veh] = nil
        end
    end
    return c
end

local function IsEmergencyVehicle(ent)
    if not IsValid(ent) then return false end
    if ent.ELS_Lights or ent.ELS_Siren or ent.PhotonController or ent.VC_setELSLights
        or ent.SetEMSEnabled or ent.SetSirenMode or ent.SetSirenState or ent.SV_SetSirenState
        or ent.SetEmergencyLights or ent.SetSiren
    then
        return true
    end
    local cls = string.lower(ent:GetClass() or "")
    local mdl = string.lower(ent:GetModel() or "")
    local nm  = string.lower(ent.PrintName or ent:GetNWString("Name", "") or "")
    for _, kw in ipairs({ "police", "cop", "cruiser", "patrol", "interceptor", "charger_pol", "cvpi", "sheriff", "swat", "ems" }) do
        if string.find(cls, kw, 1, true) or string.find(mdl, kw, 1, true) or string.find(nm, kw, 1, true) then
            return true
        end
    end
    return false
end

--- Universally turns flashing police lights & sirens ON/OFF across Photon 1 & 2, VCMod, Simfphys, LVS, Glide, SVMod, SCars, etc.!
local function SetVehicleEmergencyLights(veh, enabled)
    if not IsValid(veh) then return false end
    local usedModELS = false

    -- 1. Photon 2
    if istable(veh.PhotonController) and isfunction(veh.PhotonController.SetChannelMode) then
        pcall(function()
            veh.PhotonController:SetChannelMode("Emergency.Warning", enabled and "MODE3" or "OFF")
            veh.PhotonController:SetChannelMode("Emergency.Siren", enabled and "T1" or "OFF")
        end)
        usedModELS = true
    end

    -- 2. Photon 1 / Photon Legacy
    if isfunction(veh.ELS_Lights) then pcall(veh.ELS_Lights, veh, enabled) usedModELS = true end
    if isfunction(veh.ELS_Siren) then pcall(veh.ELS_Siren, veh, enabled) usedModELS = true end
    if isfunction(veh.ELS_Illum) then pcall(veh.ELS_Illum, veh, enabled) usedModELS = true end
    if veh.Photon_Enabled or veh.ELS_Lights then
        veh:SetNWBool("PhotonLE.CAR_LIGHTS", enabled)
        veh:SetNWBool("PhotonLE.CAR_SIREN", enabled)
        usedModELS = true
    end

    -- 3. VCMod ELS
    if isfunction(veh.VC_setELSLights) then pcall(veh.VC_setELSLights, veh, enabled) usedModELS = true end
    if isfunction(veh.VC_setELSSound) then pcall(veh.VC_setELSSound, veh, enabled) usedModELS = true end
    if isfunction(veh.VC_setHighBeams) then pcall(veh.VC_setHighBeams, veh, enabled) end

    -- 4. Simfphys (Armed / Police / ELS)
    if isfunction(veh.SetEMSEnabled) then pcall(veh.SetEMSEnabled, veh, enabled) usedModELS = true end
    if isfunction(veh.SetLightsEnabled) then pcall(veh.SetLightsEnabled, veh, enabled) end
    if isfunction(veh.SetFogLightsEnabled) then pcall(veh.SetFogLightsEnabled, veh, enabled) end
    if veh.IsSimfphyscar then
        veh:SetNWBool("simfphys_siren", enabled)
        if IsEmergencyVehicle(veh) then usedModELS = true end
    end

    -- 5. LVS (Luna's Vehicle Script)
    if isfunction(veh.SetSirenMode) then pcall(veh.SetSirenMode, veh, enabled and 1 or 0) usedModELS = true end

    -- 6. Glide
    if isfunction(veh.SetSirenState) then pcall(veh.SetSirenState, veh, enabled and 2 or 0) usedModELS = true end
    if isfunction(veh.SetHeadlightState) then pcall(veh.SetHeadlightState, veh, enabled and 2 or 0) end

    -- 7. SVMod
    if isfunction(veh.SV_SetSirenState) then pcall(veh.SV_SetSirenState, veh, enabled and 1 or 0) usedModELS = true end
    if isfunction(veh.SV_SetLightsState) then pcall(veh.SV_SetLightsState, veh, enabled and 1 or 0) end

    -- 8. Generic / SCars / Custom Police Mods
    if isfunction(veh.SetEmergencyLights) then pcall(veh.SetEmergencyLights, veh, enabled) usedModELS = true end
    if isfunction(veh.SetSiren) then pcall(veh.SetSiren, veh, enabled) usedModELS = true end

    return usedModELS
end

--- Detects ANY vehicle's true nose axis so cops NEVER drive sideways!
--- Returns (noseWorldDir, yawOffsetToAddToDesiredYaw)
GetVehicleForwardInfo = function(veh)
    if not IsValid(veh) then return Vector(1, 0, 0), 0 end

    local fwd   = veh:GetForward()
    local right = veh:GetRight()
    local attId = veh:LookupAttachment("vehicle_driver_eyes")
    if attId and attId > 0 then
        local att = veh:GetAttachment(attId)
        if att and att.Ang then
            local eyeFwd = att.Ang:Forward()
            eyeFwd.z = 0
            if eyeFwd:LengthSqr() > 0.01 then
                eyeFwd:Normalize()
                local f2 = Vector(fwd.x, fwd.y, 0):GetNormalized()
                local r2 = Vector(right.x, right.y, 0):GetNormalized()
                if eyeFwd:Dot(-r2) > 0.65 then
                    return -r2, -90 -- Standard HL2/TDM/Photon/Simfphys +Y nose!
                elseif eyeFwd:Dot(r2) > 0.65 then
                    return r2, 90
                elseif eyeFwd:Dot(-f2) > 0.65 then
                    return -f2, 180
                else
                    return f2, 0
                end
            end
        end
    end

    -- Fallback: compare OBB X vs Y dimensions (Source drivable cars have length on Y!)
    local sz = veh:OBBMaxs() - veh:OBBMins()
    if sz and (sz.y or 0) > (sz.x or 0) * 1.12 then
        local nose = -right
        nose.z = 0
        if nose:LengthSqr() > 0.01 then nose:Normalize() end
        return nose, -90
    end

    local nose = fwd
    nose.z = 0
    if nose:LengthSqr() > 0.01 then nose:Normalize() end
    return nose, 0
end

--- Seats a visible MCPD officer model INSIDE the vehicle using the Player Model `drive_jeep` animation (ZERO T-posing!)
local function AttachSeatedOfficerToVehicle(veh)
    if not IsValid(veh) then return NULL end
    local driver = ents.Create("prop_dynamic")
    if not IsValid(driver) then return NULL end

    driver:SetModel("models/player/police.mdl")
    driver:SetSolid(SOLID_NONE)
    driver:SetMoveType(MOVETYPE_NONE)
    driver.DoNotDuplicate = true

    local nose, _ = GetVehicleForwardInfo(veh)
    local attId = veh:LookupAttachment("vehicle_driver_eyes")
    local seatPos, seatAng
    if attId and attId > 0 then
        local att = veh:GetAttachment(attId)
        if att and att.Pos and att.Ang then
            -- Place seated player-model pelvis cleanly below driver_eyes facing straight out the windshield!
            seatPos = att.Pos - veh:GetUp() * 28 - nose * 4
            seatAng = Angle(0, att.Ang.y, 0)
        end
    end

    if not seatPos then
        local center = veh:LocalToWorld(veh:OBBCenter())
        local sideLeft = Vector(-nose.y, nose.x, 0):GetNormalized()
        seatPos = center + sideLeft * 15 - veh:GetUp() * 12 - nose * 4
        seatAng = Angle(0, nose:Angle().y, 0)
    end

    driver:SetPos(seatPos)
    driver:SetAngles(seatAng)
    driver:Spawn()
    driver:Activate()
    driver:SetParent(veh)

    -- Play exact player driving animation (hands up holding the steering wheel!)
    local seq = driver:LookupSequence("drive_jeep")
    if seq < 0 then seq = driver:LookupSequence("drive_airboat") end
    if seq >= 0 then
        driver:ResetSequence(seq)
        driver:SetCycle(0.5)
        driver:SetPlaybackRate(1.0)
    end

    return driver
end

local function FindEmptyVehicleNear(pos, radius, excludeVeh)
    local bestEmerg, bestEmergD2 = nil, radius * radius
    local bestAny, bestAnyD2     = nil, radius * radius
    for _, ent in ipairs(ents.FindInSphere(pos, radius)) do
        if IsValid(ent) and ent ~= excludeVeh and not HijackedVehicles[ent]
            and ent:GetClass() ~= "ent_mcpd_cruiser" and ent:GetClass() ~= "ent_mcpd_suspect_car" and ent:GetClass() ~= "ent_tbmg_civilian_car" and ent:GetClass() ~= "ent_tbmg_taxi"
        then
            local cls = string.lower(ent:GetClass() or "")
            local isVeh = ent:IsVehicle() or ent.IsSimfphyscar or ent.LVS or ent.IsGlideVehicle
                or string.find(cls, "vehicle", 1, true) ~= nil
                or string.find(cls, "simfphys", 1, true) ~= nil
                or string.find(cls, "glide_", 1, true) ~= nil
                or string.find(cls, "lvs_", 1, true) ~= nil
            if isVeh then
                local hasDriver = (ent.GetDriver and IsValid(ent:GetDriver()))
                    or (IsValid(ent.DriverSeat) and ent.DriverSeat.GetDriver and IsValid(ent.DriverSeat:GetDriver()))
                if not hasDriver then
                    local phys = ent:GetPhysicsObject()
                    if IsValid(phys) and phys:IsMotionEnabled() then
                        local d2 = ent:GetPos():DistToSqr(pos)
                        if IsEmergencyVehicle(ent) and d2 < bestEmergD2 then
                            bestEmergD2 = d2
                            bestEmerg = ent
                        elseif d2 < bestAnyD2 then
                            bestAnyD2 = d2
                            bestAny = ent
                        end
                    end
                end
            end
        end
    end
    return bestEmerg or bestAny
end

-- ============================================================================
-- PER-VEHICLE-TYPE LIMITERS & SMART AREA-BASED POLICE VEHICLE DISPATCH RULES!
--   • Cop cars / vans / semis ONLY spawn when:
--       (A) The wanted player is actually driving a vehicle, OR
--       (B) The wanted player left their original wanted area on foot (> 1150u)
--           and backup vehicles haven't arrived at that new area yet — and the
--           moment backup arrives there, they STOP spawning more police cars!
--   • Every vehicle type strictly respects its own adjustable slider cap!
-- ============================================================================

function MCPD_POLICE.CountVehiclesByType(vType)
    local c = 0
    if vType == "cop_car" then
        for _, cr in ipairs(ents.FindByClass("ent_mcpd_cruiser")) do
            if IsValid(cr) and not cr.IsDestroyed and not cr.IsParkingEnforcement then c = c + 1 end
        end
        for veh, _ in pairs(HijackedVehicles) do
            if IsValid(veh) then c = c + 1 else HijackedVehicles[veh] = nil end
        end
    elseif vType == "parking_car" then
        for _, cr in ipairs(ents.FindByClass("ent_mcpd_cruiser")) do
            if IsValid(cr) and not cr.IsDestroyed and cr.IsParkingEnforcement then c = c + 1 end
        end
    elseif vType == "swat_van" then
        for _, sv in ipairs(ents.FindByClass("ent_mcpd_swat_van")) do
            if IsValid(sv) and not sv.IsDestroyed and not sv.IsPoliceVan then c = c + 1 end
        end
    elseif vType == "police_van" then
        for _, sv in ipairs(ents.FindByClass("ent_mcpd_swat_van")) do
            if IsValid(sv) and not sv.IsDestroyed and sv.IsPoliceVan then c = c + 1 end
        end
    elseif vType == "police_semi" then
        for _, sm in ipairs(ents.FindByClass("ent_mcpd_semi")) do
            if IsValid(sm) and not sm.IsDestroyed then c = c + 1 end
        end
    elseif vType == "apc" then
        for _, apc in ipairs(ents.FindByClass("ent_mcpd_apc")) do
            if IsValid(apc) and not apc.Dying and not apc.IsDead then c = c + 1 end
        end
    elseif vType == "chopper" then
        for _, ch in ipairs(ents.FindByClass("ent_mcpd_chopper")) do
            if IsValid(ch) and not ch.Dying and not ch.IsDead then c = c + 1 end
        end
    end
    return c
end

function MCPD_POLICE.GetVehicleTypeCap(vType)
    local cvMap = {
        cop_car     = { "mcpd_max_cop_cars",          2 },
        parking_car = { "mcpd_max_parking_cars",      1 },
        swat_van    = { "mcpd_max_swat_vans",         1 },
        police_van  = { "mcpd_max_police_vans",       1 },
        police_semi = { "mcpd_max_police_semis",      1 },
        apc         = { "mcpd_max_military_apcs",     4 },
        chopper     = { "mcpd_max_military_choppers", 8 },
    }
    local info = cvMap[vType]
    if not info then return 2 end
    local cv = GetConVar(info[1])
    return math.max(0, cv and cv:GetInt() or info[2])
end

function MCPD_POLICE.CanSpawnVehicleType(vType)
    if MCPD_POLICE.IsCivilWarActive and MCPD_POLICE.IsCivilWarActive() then return false end
    local cap = MCPD_POLICE.GetVehicleTypeCap(vType)
    if cap <= 0 then return false end
    return MCPD_POLICE.CountVehiclesByType(vType) < cap
end

function MCPD_POLICE.WantedSpawnCarsEnabled()
    local cv = GetConVar("mcpd_wanted_spawn_cars")
    return cv and cv:GetBool() or false
end

function MCPD_POLICE.ShouldDispatchPoliceVehicles(ply, w)
    if not MCPD_POLICE.WantedSpawnCarsEnabled() then return false, "cars_disabled" end
    if MCPD_POLICE.IsCivilWarActive and MCPD_POLICE.IsCivilWarActive() then return false, "civil_war" end
    if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return false, "invalid" end
    if ply:GetMoveType() == MOVETYPE_NOCLIP then return false, "noclip" end
    w = w or GetWantedState(ply)
    if not w or (w.stars or 0) <= 0 then return false, "not_wanted" end

    local inAnyCar = select(1, GetPlayerVehicleAndSpeed(ply, CurTime()))
    if inAnyCar then
        -- Player IS driving a vehicle -> allow dynamic vehicle pursuit & refresh anchor!
        w.wantedOriginPos    = ply:GetPos()
        w.areaBackupVehicles = nil
        return true, "vehicle_chase"
    end

    -- Player is ON FOOT!
    local plyPos = ply:GetPos()
    if not w.wantedOriginPos then
        w.wantedOriginPos = plyPos
    end

    -- 1. Check if any responding backup vehicle just arrived near the player's new area!
    if istable(w.areaBackupVehicles) then
        local stillEnRoute = false
        for i = #w.areaBackupVehicles, 1, -1 do
            local veh = w.areaBackupVehicles[i]
            if not IsValid(veh) or veh.IsDestroyed then
                table.remove(w.areaBackupVehicles, i)
            else
                local d = veh:GetPos():Distance(plyPos)
                if d <= 680 or (veh.Dismounted and d <= 860) then
                    -- Responding cop car arrived at the new area! Lock this as the new area & STOP spawning more cars!
                    w.wantedOriginPos    = plyPos
                    w.areaBackupVehicles = nil
                    return false, "arrived"
                elseif not veh.Dismounted then
                    stillEnRoute = true
                end
            end
        end
        if stillEnRoute then
            return false, "en_route"
        end
    end

    -- 2. Still inside the original wanted area on foot -> NEVER spawn cop cars!
    local distFromOrigin = plyPos:Distance(w.wantedOriginPos)
    if distFromOrigin < 1150 then
        return false, "on_foot_in_area"
    end

    -- 3. Player walked/ran OUT of the original wanted area (> 1150u) -> dispatch backup vehicle(s) to get there!
    return true, "area_response"
end

local function DispatchVehiclePursuit(ply, reason)
    -- Car chases are STRICTLY player-only (never triggered by NPCs running around!)
    if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return end
    local w = GetWantedState(ply)
    if not reason then
        local allow, r = MCPD_POLICE.ShouldDispatchPoliceVehicles(ply, w)
        if not allow then return end
        reason = r
    end

    local hasAnyCruiser = (#ents.FindByClass("ent_mcpd_cruiser") > 0)
    -- Allow backup vehicles to spawn whenever ANY MCPD officer OR ANY Patrol Cruiser is active!
    if CountActiveMCPD() == 0 and not hasAnyCruiser then return end

    local stars = ply:GetNWInt("MCPD_WantedStars", 0)
    local canCop  = MCPD_POLICE.CanSpawnVehicleType("cop_car")
    local canSwat = (stars >= 4) and MCPD_POLICE.CanSpawnVehicleType("swat_van")
    local canPVan = (stars >= 3) and MCPD_POLICE.CanSpawnVehicleType("police_van")
    local canSemi = (stars >= 5) and MCPD_POLICE.CanSpawnVehicleType("police_semi")

    if not (canCop or canSwat or canPVan or canSemi) then return end

    local function RecordIfAreaResponse(veh)
        if reason == "area_response" and w and IsValid(veh) then
            w.areaBackupVehicles = w.areaBackupVehicles or {}
            w.areaBackupVehicles[#w.areaBackupVehicles + 1] = veh
        end
    end

    local plyVeh = ply:GetVehicle()

    -- Priority 1: Check if any living MCPD officer can hop into an empty vehicle nearby (only if cop_car cap allows!)
    if canCop then
        for npc, state in pairs(ActiveMCPD) do
            if IsValid(npc) and npc:Health() > 0 then
                local nearVeh = FindEmptyVehicleNear(npc:GetPos(), 900, plyVeh)
                if IsValid(nearVeh) then
                    local rank = state.rank or 1
                    ActiveMCPD[npc] = nil
                    npc:Remove() -- Officer hopped into the driver seat!
                    CountActiveMCPD()

                    local driverProp = AttachSeatedOfficerToVehicle(nearVeh)
                    local hasModELS  = SetVehicleEmergencyLights(nearVeh, true)
                    local _, yawOff  = GetVehicleForwardInfo(nearVeh)

                    HijackedVehicles[nearVeh] = {
                        target     = ply,
                        rank       = rank,
                        born       = CurTime(),
                        driverProp = driverProp,
                        hasModELS  = hasModELS,
                        yawOffset  = yawOff,
                    }
                    if not hasModELS then
                        nearVeh:EmitSound("ambient/alarms/apc_alarm_loop1.wav", 90, 108, 0.7, CHAN_STATIC)
                    end
                    RecordIfAreaResponse(nearVeh)
                    if TBMG_NotifyEvent then TBMG_NotifyEvent(ply, "[MCPD] An officer hopped into a nearby vehicle and turned on the pursuit!") end
                    return
                end
            end
        end
    end

    -- Priority 2: Spawn backup Police Vehicle strictly within every per-vehicle-type slider cap!
    local spawnPos, spawnYaw = FindVehicleSpawnPos(ply, 820, 1850, true)
    if not spawnPos then return end
    local faceYaw = spawnYaw or (ply:GetPos() - spawnPos):Angle().y

    -- 5★+: Armored MCPD Police Semi Truck
    if canSemi and math.random() < 0.25 and TBMG_TRAFFIC and TBMG_TRAFFIC.SpawnPoliceSemi then
        local semi = TBMG_TRAFFIC.SpawnPoliceSemi(spawnPos, faceYaw, nil, false)
        if IsValid(semi) then
            semi.PatrolMode          = false
            semi.MCPD_AutoDispatched = true
            semi:SetPursuitTarget(ply)
            semi:SetSirenState(true)
            RecordIfAreaResponse(semi)
            if TBMG_NotifyEvent then TBMG_NotifyEvent(ply, "[MCPD] MCPD Police Semi Truck dispatched to intercept you!") end
            return
        end
    end

    -- 4★+: Armored BearCat SWAT Van
    if canSwat and math.random() < 0.45 and TBMG_TRAFFIC and TBMG_TRAFFIC.SpawnSwatVan then
        local van = TBMG_TRAFFIC.SpawnSwatVan(spawnPos, faceYaw, nil, ply, stars >= 6)
        if IsValid(van) then
            van.PatrolMode          = false
            van.MCPD_AutoDispatched = true
            RecordIfAreaResponse(van)
            if TBMG_NotifyEvent then TBMG_NotifyEvent(ply, stars >= 6 and "[MCPD] Armored Combine Military SWAT Van dispatched to intercept you!" or "[MCPD] Armored MCPD SWAT Van dispatched to intercept you!") end
            return
        end
    end

    -- 3★+: NYPD-Style MCPD Police Transport Van
    if canPVan and math.random() < 0.30 and TBMG_TRAFFIC and TBMG_TRAFFIC.SpawnPoliceVan then
        local pvan = TBMG_TRAFFIC.SpawnPoliceVan(spawnPos, faceYaw, nil, false)
        if IsValid(pvan) then
            pvan.PatrolMode          = false
            pvan.MCPD_AutoDispatched = true
            pvan:SetPursuitTarget(ply)
            pvan:SetSirenState(true)
            RecordIfAreaResponse(pvan)
            if TBMG_NotifyEvent then TBMG_NotifyEvent(ply, "[MCPD] MCPD Police Transport Van responding to your location!") end
            return
        end
    end

    -- Standard Cop Cars (Patrol Cruiser / Crown Vic / Foot Explorer / Street Interceptor)
    if canCop then
        local cruiser = ents.Create("ent_mcpd_cruiser")
        if IsValid(cruiser) then
            local variants = { "cruiser", "crown_vic", "foot_explorer", "interceptor" }
            cruiser.InitialVariant      = variants[math.random(1, #variants)]
            cruiser.MCPD_AutoDispatched = true
            cruiser:SetPos(spawnPos + Vector(0, 0, 24))
            cruiser:SetAngles(Angle(0, faceYaw - 90, 0))
            cruiser:Spawn()
            cruiser:Activate()
            cruiser:SetPursuitTarget(ply)
            RecordIfAreaResponse(cruiser)
            if TBMG_NotifyEvent then TBMG_NotifyEvent(ply, "[MCPD] Backup Police Cruiser pulling out to intercept you!") end
        end
    end
end

local function CleanupHijackedVehicle(veh, data)
    if IsValid(data.driverProp) then data.driverProp:Remove() end
    if IsValid(veh) then
        veh:StopSound("ambient/alarms/apc_alarm_loop1.wav")
        SetVehicleEmergencyLights(veh, false)
        if veh:IsVehicle() and veh.SetThrottle then
            pcall(veh.SetThrottle, veh, 0)
        end
    end
    HijackedVehicles[veh] = nil
end

local function UpdateHijackedVehicles()
    if not next(HijackedVehicles) then return end
    for veh, data in pairs(HijackedVehicles) do
        local tgt = data.target
        local validTgt = IsValid(tgt) and tgt:IsPlayer() and tgt:Alive() and tgt:GetNWInt("MCPD_WantedStars", 0) >= 2
        if not IsValid(veh) or not validTgt then
            CleanupHijackedVehicle(veh, data)
        else
            local pos = veh:GetPos()
            local tgtPos = tgt:GetPos()
            local dist = pos:Distance(tgtPos)
            local tgtFast = IsSuspectInVehicleOrFast(tgt)

            -- If target exited vehicle and officer caught up -> hop out & fight on foot!
            if (not tgtFast and dist <= 300) or dist <= 170 then
                CleanupHijackedVehicle(veh, data)
                local nose = GetVehicleForwardInfo(veh)
                local leftDir = Vector(-nose.y, nose.x, 0):GetNormalized()
                local exitPos = pos + leftDir * 78 + Vector(0, 0, 16)
                MCPD_POLICE.SpawnArmedOfficerAt(exitPos, data.rank or 1, tgt)
            else
                local phys = veh:GetPhysicsObject()
                if IsValid(phys) then
                    phys:Wake()

                    local nose, yawOff = GetVehicleForwardInfo(veh)
                    local desiredDir = (tgtPos - pos)
                    desiredDir.z = 0
                    if desiredDir:LengthSqr() > 1 then desiredDir:Normalize() else desiredDir = nose end

                    -- Keep upright & steer the vehicle's TRUE nose toward target (NEVER sideways!)
                    local ang = veh:GetAngles()
                    local targetEntYaw = desiredDir:Angle().y + yawOff
                    local yawDiff = math.AngleDifference(targetEntYaw, ang.y)
                    phys:SetAngleVelocity(Vector(-ang.r * 2.5, -ang.p * 2.5, math.Clamp(yawDiff * 4.2, -160, 160)))

                    -- Drive strictly along the vehicle's TRUE nose vector!
                    local curVel = phys:GetVelocity()
                    local targetVel = nose * (tgtFast and 680 or 480)
                    local push = Vector(targetVel.x - curVel.x, targetVel.y - curVel.y, 0)
                    phys:ApplyForceCenter(push * phys:GetMass() * 0.42)
                end
            end
        end
    end
end

local function SpawnMCPDReinforcements(suspect, stars)
    local allowWithoutExisting = (stars >= 4) and (not MCPD_POLICE.WantedSpawnCarsEnabled())
    if CountActiveMCPD() == 0 and not allowWithoutExisting then return end
    local cvarEnable = GetConVar("mcpd_reinforcements")
    if not cvarEnable or not cvarEnable:GetBool() then return end

    local cvarMax = GetConVar("mcpd_max_reinforcements")
    local maxActive = cvarMax and cvarMax:GetInt() or 8
    local curActive = CountActiveMCPD()
    if curActive >= maxActive then return end

    local spawnCount = math.min(stars >= 4 and 2 or 1, maxActive - curActive)
    for _ = 1, spawnCount do
        local pos = FindReinforcementSpawnPos(suspect)
        if pos then
            local rankNum
            if stars == 4 or stars == 5 then
                -- Deploy MCPD SWAT Team on foot around the corner at 4*-5*!
                rankNum = (not MCPD_POLICE.WantedSpawnCarsEnabled() or math.random() < 0.78) and 5 or 3
            else
                rankNum = math.random(1, 2)
            end
            local cop = MCPD_POLICE.SpawnArmedOfficerAt(pos, rankNum, suspect)
            if IsValid(cop) then
                cop.MCPD_IsReinforcement = true
                if IsValid(suspect) and not cop:Visible(suspect) then
                    cop:SetLastPosition(suspect:GetPos())
                    cop:SetSchedule(SCHED_FORCED_GO_RUN)
                end
            end
        end
    end
end

-- ============================================================================
-- 6-8 STAR CUSTOM MCPD-ALLIED COMBINE MILITARY (SOLDIERS, APCS, & CHOPPERS!)
-- Zero friendly fire against MCPD! Omniscient pursuit + 1-hour escape timer!
-- ============================================================================

function MCPD_POLICE.SpawnCombineSoldierAt(pos, target, isElite)
    local npc = ents.Create("npc_combine_s")
    if not IsValid(npc) then return NULL end

    local wepClass = isElite and "weapon_ar2" or (math.random() < 0.35 and "weapon_shotgun" or "weapon_ar2")
    npc:SetPos(pos)
    if IsValid(target) then
        npc:SetAngles(Angle(0, (target:GetPos() - pos):Angle().y, 0))
    end
    if isElite then
        npc:SetModel("models/combine_super_soldier.mdl")
        npc:SetKeyValue("model", "models/combine_super_soldier.mdl")
    end
    npc:SetKeyValue("SquadName", CONFIG.SquadName)
    npc:SetKeyValue("additionalequipment", wepClass)
    npc:SetKeyValue("NumGrenades", "4")
    npc:Spawn()
    npc:Activate()

    local hp = isElite and 170 or 120
    npc:SetMaxHealth(hp)
    npc:SetHealth(hp)
    npc:SetCurrentWeaponProficiency(WEAPON_PROFICIENCY_VERY_GOOD)
    npc.IsMCPDMilitary = true
    npc.PrintName = isElite and "Combine Military Elite" or "Combine Military Soldier"
    npc:SetNWBool("IsMCPDMilitary", true)
    npc:SetNWString("PrintName", npc.PrintName)

    -- Strictly ALLIED with ALL MCPD officers, manhacks, guards, and other Combine soldiers!
    for cop, _ in pairs(ActiveMCPD) do
        if IsValid(cop) then
            npc:AddEntityRelationship(cop, D_LI, 99)
            cop:AddEntityRelationship(npc, D_LI, 99)
        end
    end
    for sol, _ in pairs(ActiveMilitarySoldiers) do
        if IsValid(sol) then
            npc:AddEntityRelationship(sol, D_LI, 99)
            sol:AddEntityRelationship(npc, D_LI, 99)
        end
    end
    for mh, _ in pairs(DeployedManhacks) do
        if IsValid(mh) then
            npc:AddEntityRelationship(mh, D_LI, 99)
            mh:AddEntityRelationship(npc, D_LI, 99)
        end
    end

    -- Friendly toward non-wanted players, lethal toward wanted suspect!
    for _, ply in ipairs(player.GetAll()) do
        if IsValid(ply) then
            local pw = EntityWanted[ply]
            npc:AddEntityRelationship(ply, (pw and pw.stars >= 6) and D_HT or D_LI, 99)
        end
    end

    if IsValid(target) then
        npc:AddEntityRelationship(target, D_HT, 99)
        npc:UpdateEnemyMemory(target, target:GetPos())
        npc:SetEnemy(target)
        if not npc:Visible(target) then
            npc:SetLastPosition(target:GetPos())
            npc:SetSchedule(SCHED_FORCED_GO_RUN)
        end
    end

    ActiveMilitarySoldiers[npc] = { target = target, isElite = isElite == true }
    CountActiveMCPD()
    return npc
end

local function FindChopperAirSpawnPos(target)
    if not IsValid(target) then return nil end
    local center = target:GetPos()
    for _ = 1, 10 do
        local ang  = math.Rand(0, math.pi * 2)
        local dist = math.Rand(750, 1450)
        local probeXY = center + Vector(math.cos(ang) * dist, math.sin(ang) * dist, 120)
        local skyTr = util.TraceLine({
            start  = probeXY,
            endpos = probeXY + Vector(0, 0, 820),
            mask   = MASK_SOLID_BRUSHONLY,
        })
        local z = skyTr.Hit and math.max(center.z + 240, skyTr.HitPos.z - 140) or (center.z + 580)
        local cand = Vector(probeXY.x, probeXY.y, z)
        if util.IsInWorld(cand) then return cand end
    end
    return center + Vector(0, 0, 460)
end

local function CountActiveChoppers(target)
    local c = 0
    for _, ent in ipairs(ents.FindByClass("ent_mcpd_chopper")) do
        if IsValid(ent) and not ent.Dying and (not target or ent:GetPursuitTarget() == target) then
            c = c + 1
        end
    end
    return c
end

local function CountActiveAPCs(target)
    local c = 0
    for _, ent in ipairs(ents.FindByClass("ent_mcpd_apc")) do
        if IsValid(ent) and not ent.Dying and (not target or ent:GetPursuitTarget() == target) then
            c = c + 1
        end
    end
    return c
end

SpawnMilitaryWave = function(suspect, stars)
    local alive = IsValid(suspect) and ((suspect:IsPlayer() and suspect:Alive()) or (suspect:IsNPC() and suspect:Health() > 0))
    if not alive then return end

    local cvMaxSol  = GetConVar("mcpd_max_military_soldiers")
    local cvMaxChop = GetConVar("mcpd_max_military_choppers")
    local cvMaxAPC  = GetConVar("mcpd_max_military_apcs")

    local capSoldiers = cvMaxSol  and cvMaxSol:GetInt()  or 24
    local capChoppers = cvMaxChop and cvMaxChop:GetInt() or 8
    local capAPCs     = cvMaxAPC  and cvMaxAPC:GetInt()  or 4

    -- Scale active caps by 6* / 7* / 8* (8* unleashes full Code Omega swarm!)
    local maxSol  = (stars >= 8) and capSoldiers or ((stars == 7) and math.min(capSoldiers, 14) or math.min(capSoldiers, 8))
    local maxChop = (stars >= 8) and capChoppers or ((stars == 7) and math.min(capChoppers, 4)  or math.min(capChoppers, 2))
    local maxAPC  = (stars >= 8) and capAPCs     or ((stars == 7) and math.min(capAPCs, 2)      or math.min(capAPCs, 1))

    -- 1. 6*-7*: NO Combine Soldiers! Send heavy waves of MCPD SWAT + lots of MCPD Police Officers around the corner!
    --    8* ONLY: Send specifically Combine Elites!
    if stars >= 8 then
        local curSol = CountActiveMilitarySoldiers()
        local toSpawnSol = math.min(4, math.max(0, maxSol - curSol))
        for _ = 1, toSpawnSol do
            local pos = FindReinforcementSpawnPos(suspect)
            if pos then
                MCPD_POLICE.SpawnCombineSoldierAt(pos, suspect, true)
            end
        end
    else
        local cvMaxReinf = GetConVar("mcpd_max_reinforcements")
        local baseCap = cvMaxReinf and cvMaxReinf:GetInt() or 8
        local heavyCap = math.max(baseCap, (stars == 7) and 18 or 14)
        local curMCPD = CountActiveMCPD()
        local waveBatch = (stars == 7) and 5 or 4
        local toSpawn = math.min(waveBatch, math.max(0, heavyCap - curMCPD))
        for i = 1, toSpawn do
            local pos = FindReinforcementSpawnPos(suspect)
            if pos then
                -- Heavy mix: more SWAT (Rank 5) + lots of MCPD Police Officers (Ranks 1-3)!
                local rankNum = (i <= 2 or math.random() < 0.55) and 5 or math.random(1, 3)
                local cop = MCPD_POLICE.SpawnArmedOfficerAt(pos, rankNum, suspect)
                if IsValid(cop) then
                    cop.MCPD_IsReinforcement = true
                    cop:UpdateEnemyMemory(suspect, suspect:GetPos())
                    if not cop:Visible(suspect) then
                        cop:SetLastPosition(suspect:GetPos())
                        cop:SetSchedule(SCHED_FORCED_GO_RUN)
                    end
                end
            end
        end
    end

    -- 2. Spawn Custom Combine APC Roadblock (`ent_mcpd_apc`) FAR AHEAD ONLY when wanted cars are enabled & suspect IS IN A VEHICLE!
    -- NEVER spawns while wanted cars are off or player is on foot, and strictly respects `mcpd_max_military_apcs`!
    local inVehicle = suspect:IsPlayer() and select(1, GetPlayerVehicleAndSpeed(suspect, CurTime()))
    local curAPC = CountActiveAPCs(suspect)
    local allowAPCRoadblock = MCPD_POLICE.WantedSpawnCarsEnabled() and inVehicle and (maxAPC > 0) and MCPD_POLICE.CanSpawnVehicleType("apc")
    if allowAPCRoadblock and curAPC < maxAPC then
        local apcPos, roadblockYaw, driveFwd = FindRoadblockAheadPos(suspect)
        if apcPos then
            local now = CurTime()
            local apc = ents.Create("ent_mcpd_apc")
            if IsValid(apc) then
                apc.StandalonePatrol = false
                apc.RoadblockMode    = true
                apc.RoadblockBorn    = now
                apc:SetPos(apcPos + Vector(0, 0, 16))
                apc:SetAngles(Angle(0, roadblockYaw, 0))
                apc:Spawn()
                apc:Activate()
                apc:SetPursuitTarget(suspect)
                -- Place 2 flanking guards: Combine Elites ONLY at 8*, MCPD SWAT at 6*-7*!
                local rbRight = Vector(-driveFwd.y, driveFwd.x, 0)
                for _, sSign in ipairs({ -1, 1 }) do
                    local sProbe = apcPos + driveFwd * 95 + rbRight * (sSign * 115) + Vector(0, 0, 90)
                    local sTr = util.TraceLine({ start = sProbe, endpos = sProbe - Vector(0, 0, 220), mask = MASK_NPCSOLID_BRUSHONLY })
                    if sTr.Hit and not sTr.StartSolid then
                        local guardPos = sTr.HitPos + Vector(0, 0, 6)
                        local sol = (stars >= 8)
                            and MCPD_POLICE.SpawnCombineSoldierAt(guardPos, suspect, true)
                            or MCPD_POLICE.SpawnArmedOfficerAt(guardPos, 5, suspect)
                        if IsValid(sol) then
                            sol.MCPD_IsRoadblockUnit = true
                            sol.RoadblockBorn        = now
                        end
                    end
                end
                if suspect:IsPlayer() then
                    if TBMG_NotifyEvent then TBMG_NotifyEvent(suspect, "[MCPD] WARNING: Heavy APC Roadblock deployed far ahead across your route!") end
                end
            end
        end
    end

    -- 3. Spawn Custom MCPD-Allied Combine Hunter-Choppers (`ent_mcpd_chopper`) with Red/Blue ground lights & gun spotlight!
    local curChop = CountActiveChoppers(suspect)
    local chopBatch = (stars >= 8) and 2 or 1
    local toSpawnChop = math.min(chopBatch, math.max(0, maxChop - curChop))
    for _ = 1, toSpawnChop do
        local airPos = FindChopperAirSpawnPos(suspect)
        if airPos then
            local chop = ents.Create("ent_mcpd_chopper")
            if IsValid(chop) then
                chop.StandalonePatrol = false
                chop:SetPos(airPos)
                chop:SetAngles(Angle(0, (suspect:GetPos() - airPos):Angle().y, 0))
                chop:Spawn()
                chop:Activate()
                chop:SetPursuitTarget(suspect)
            end
        end
    end

    -- 4. Deploy a killable 200-HP Minigun MCPD Juggernaut alongside heavy 6-8* waves!
    if math.random() < ((stars >= 8) and 0.65 or ((stars == 7) and 0.55 or 0.40)) then
        local jPos = FindReinforcementSpawnPos(suspect)
        if jPos then
            local jInfo = CONFIG.Ranks[4]
            local jugg = ents.Create("npc_combine_s")
            if IsValid(jugg) and jInfo then
                jugg:SetPos(jPos)
                jugg:SetAngles(Angle(0, (suspect:GetPos() - jPos):Angle().y, 0))
                jugg:SetModel(jInfo.model)
                jugg:SetKeyValue("model", jInfo.model)
                jugg:SetKeyValue("mcpd_unit", "1")
                jugg:SetKeyValue("mcpd_rank", "4")
                jugg:SetKeyValue("SquadName", CONFIG.SquadName)
                jugg:SetKeyValue("additionalequipment", jInfo.combatWep)
                jugg:Spawn()
                jugg:Activate()
                jugg.NPCName = jInfo.key
                jugg.MCPD_IsReinforcement = true
                InitMCPDUnit(jugg, 4, true)
                jugg:AddEntityRelationship(suspect, D_HT, 99)
                jugg:UpdateEnemyMemory(suspect, suspect:GetPos())
                jugg:SetEnemy(suspect)
                if not jugg:Visible(suspect) then
                    jugg:SetLastPosition(suspect:GetPos())
                    jugg:SetSchedule(SCHED_FORCED_GO_RUN)
                end
            end
        end
    end
end

local function AlertMilitaryOmniscient(suspect)
    if not IsValid(suspect) then return end
    local combatTarget = ResolveWantedCombatTarget(suspect)
    if not IsValid(combatTarget) then return end
    local pos = combatTarget:GetPos()
    local now = CurTime()
    -- Omniscient memory update: every MCPD officer & Combine Soldier knows suspect's position
    -- WITHOUT cancelling active shooting, cover-taking, or target commitment!
    if MCPD_POLICE.ShouldUseNonLethalOn and MCPD_POLICE.ShouldUseNonLethalOn(suspect) then return end
    for npc, state in pairs(ActiveMCPD) do
        if IsValid(npc) and npc:Health() > 0 and not state.isParking and not state.standoffLocked and not state.nonLethalLocked and not state.tactical then
            local wep = npc:GetActiveWeapon()
            if not IsValid(wep) or wep:GetClass() == "weapon_stunstick" then
                SetMCPDWeapon(npc, state, state.info.combatWep or "weapon_mcpd_glock", false)
            end
            npc:AddEntityRelationship(combatTarget, D_HT, 99)
            npc:UpdateEnemyMemory(combatTarget, pos)
            local curEn = npc:GetEnemy()
            if not IsLivingHostileTargetForOfficer(npc, curEn) then
                npc:SetEnemy(combatTarget)
                NudgeOfficerTowardTarget(npc, state, combatTarget, now, false)
            end
        end
    end
    for sol, solState in pairs(ActiveMilitarySoldiers) do
        if IsValid(sol) and sol:Health() > 0 then
            sol:AddEntityRelationship(combatTarget, D_HT, 99)
            sol:UpdateEnemyMemory(combatTarget, pos)
            local curEn = sol:GetEnemy()
            if not IsLivingHostileTargetForOfficer(sol, curEn) then
                sol:SetEnemy(combatTarget)
                if not sol:Visible(combatTarget) and now >= (solState.nextMoveNudge or 0) then
                    local cs = sol.GetCurrentSchedule and sol:GetCurrentSchedule() or -1
                    if cs == SCHED_IDLE_STAND or cs == SCHED_ALERT_STAND or cs == SCHED_NONE then
                        solState.nextMoveNudge = now + 3.8
                        sol:SetLastPosition(pos)
                        sol:SetSchedule(SCHED_FORCED_GO_RUN)
                    end
                end
            end
        else
            ActiveMilitarySoldiers[sol] = nil
        end
    end
end

local function CleanupMilitarySoldiersForTarget(target)
    local anyOther6Star = false
    for ent, w in pairs(EntityWanted) do
        if IsValid(ent) and ent ~= target and ent:IsPlayer() and ent:Alive() and (w.stars or 0) >= 6 then
            anyOther6Star = true
            break
        end
    end
    if not anyOther6Star then
        for sol, _ in pairs(ActiveMilitarySoldiers) do
            if IsValid(sol) then sol:Remove() end
        end
        ActiveMilitarySoldiers = {}
        CountActiveMCPD()
    end
end

local function GetMaxWantedStars()
    if MCPD_POLICE.IsCivilWarActive and MCPD_POLICE.IsCivilWarActive() then return 4 end
    local cv = GetConVar("mcpd_max_wanted_stars")
    return math.Clamp(cv and cv:GetInt() or 8, 1, 8)
end

local function IsAfterSearchesEnabled()
    local cv = GetConVar("mcpd_after_searches")
    return (not cv) or cv:GetBool()
end

local function GetAfterSearchDuration()
    local cv = GetConVar("mcpd_after_search_duration")
    return math.Clamp(cv and cv:GetFloat() or 45.0, 10.0, 180.0)
end

local function GetEscapeDuration(stars)
    if stars >= 6 then
        local cv = GetConVar("mcpd_escape_time_military")
        return math.Clamp(cv and cv:GetFloat() or (CONFIG.EscapeClearTimeMilitary or 75.0), 20.0, 3600.0)
    elseif stars >= 3 then
        local cv = GetConVar("mcpd_escape_time_high")
        return math.Clamp(cv and cv:GetFloat() or (CONFIG.EscapeClearTimeHigh or 48.0), 12.0, 180.0)
    elseif stars == 2 then
        local cv = GetConVar("mcpd_escape_time_low")
        return math.Clamp(cv and cv:GetFloat() or (CONFIG.EscapeClearTimeLow or 28.0), 8.0, 120.0)
    else
        local cv = GetConVar("mcpd_escape_time_low")
        local low = cv and cv:GetFloat() or (CONFIG.EscapeClearTimeLow or 28.0)
        return math.Clamp(math.min(CONFIG.EscapeClearTime1Star or 18.0, low), 8.0, 120.0)
    end
end

local function ClearAfterSearchState(ent, w)
    if w then
        w.afterSearchUntil     = 0
        w.afterSearchPrevStars = 0
        w.afterSearchLastPos   = nil
        w.afterSearchSpotted   = 0
    end
    if IsValid(ent) then
        ent:SetNWFloat("MCPD_AfterSearchUntil", 0)
        ent:SetNWInt("MCPD_AfterSearchStars", 0)
    end
end

cvars.AddChangeCallback("mcpd_max_wanted_stars", function(_, _, newVal)
    local cap = math.Clamp(tonumber(newVal) or 8, 1, 8)
    for ent, w in pairs(EntityWanted) do
        if IsValid(ent) and (w.stars or 0) > cap then
            SetWantedLevel(ent, cap, w.flashing == true, "", true)
        end
    end
end, "MCPD_ClampWantedToMaxStars")

cvars.AddChangeCallback("mcpd_after_searches", function(_, _, newVal)
    if tonumber(newVal) == 0 then
        for ent, w in pairs(EntityWanted) do
            if IsValid(ent) and (w.afterSearchUntil or 0) > 0 then
                ClearAfterSearchState(ent, w)
            end
        end
    end
end, "MCPD_ToggleAfterSearches")

SetWantedLevel = function(ent, newStars, isFlashing, customCaption, skipOverwatch, wasNaturalEscape, bypassPoliceCheck)
    if not IsValid(ent) then return end
    if MCPD_POLICE.IsPolice(ent) then      -- police can never be wanted: they are all on the same side
        newStars = 0
    end
    local w = GetWantedState(ent)
    if not w then return end

    local civilWar = MCPD_POLICE.IsCivilWarActive and MCPD_POLICE.IsCivilWarActive() or false

    -- Emergency Truce: all player & regular NPC crimes are revoked — EXCEPT the Hydra Boss itself stays 2★ Wanted (shoot-on-sight)!
    local isHydraTarget = ent.IsHydraBoss or (ent.BG_BullseyeOwner and IsValid(ent.BG_BullseyeOwner) and ent.BG_BullseyeOwner.IsHydraBoss)
    if newStars > 0 and not isHydraTarget and MCPD_POLICE.IsApexTruceActive and MCPD_POLICE.IsApexTruceActive() then
        newStars = 0
    end
    if newStars > 0 and not isHydraTarget and not bypassPoliceCheck and not civilWar and not HasAnyActivePoliceForce() then newStars = 0 end

    local maxStars = GetMaxWantedStars()
    newStars = math.Clamp(newStars, 0, maxStars)
    if civilWar then
        skipOverwatch = true -- Overwatch ONLY speaks Judgment Waiver during Civil War!
    end
    local prevStars = w.stars
    local now = CurTime()

    w.stars = newStars
    w.flashing = (isFlashing == true) and (newStars > 0) or false
    if newStars > 0 then
        ClearAfterSearchState(ent, w)
        if prevStars == 0 and ent:IsPlayer() then
            -- Record original wanted area so cop cars do NOT spawn while player stays on foot in this area!
            w.wantedOriginPos    = ent:GetPos()
            w.areaBackupVehicles = nil
            RecordCrime(ent, "beingWanted", 1)
        end
    end
    if newStars == 0 or newStars >= 2 then
        w.falseReportActive = false
        if ent:IsPlayer() then ClearPullOverState(ent) end
    end

    if newStars == 0 then
        if ent:IsPlayer() and w.swatStandoffActive then
            BreakSwatStandoff(ent, "cleared")
        end
        w.strikes            = 0
        w.whacks = nil
        w.bugSeconds         = 0
        w.surrenderOpen      = false
        w.swatSurrenderUsed  = false
        w.crimeWarningActive = false
        w.loopBreadcrumbs    = nil
        w.kills              = 0
        w.wantedOriginPos    = nil
        w.areaBackupVehicles = nil
        ResetCrimeLedger(w)

        -- Natural Escape! Trigger G-Man's $50,000 6-Star Escape mission + optional GTA 6 After Search!
        if wasNaturalEscape and ent:IsPlayer() and ent:Alive() and prevStars > 0 then
            if TBMG_Figures and TBMG_Figures.OnPlayerEscapedWanted then
                TBMG_Figures.OnPlayerEscapedWanted(ent, prevStars)
            end
            if IsAfterSearchesEnabled() and HasAnyActivePoliceForce() then
                local dur = GetAfterSearchDuration()
                w.afterSearchUntil     = now + dur
                w.afterSearchPrevStars = math.Clamp(prevStars, 1, maxStars)
                w.afterSearchLastPos   = ent:GetPos()
                w.afterSearchSpotted   = 0
                w.afterSearchNextSweep = now + 1.0
                ent:SetNWFloat("MCPD_AfterSearchUntil", w.afterSearchUntil)
                ent:SetNWInt("MCPD_AfterSearchStars", w.afterSearchPrevStars)
                if TBMG_NotifyEvent then
                    TBMG_NotifyEvent(ent, "[MCPD] Wanted level lost — police are still patrolling the area searching for you! Stay out of sight!")
                end
            else
                ClearAfterSearchState(ent, w)
            end
        else
            ClearAfterSearchState(ent, w)
        end

        local stillCombatWanted = HasAnyCombatWanted()
        local clearProxy = ent._MCPD_WantedBullseye
        for npc, state in pairs(ActiveMCPD) do
            if IsValid(npc) and npc:Health() > 0 then
                if ent:IsPlayer() then
                    npc:AddEntityRelationship(ent, D_LI, 99)
                elseif ent:IsNPC() and PEACEFUL_ALLY_CLASSES[ent:GetClass()] and not ent.IsTBMGRPGGang and not ent.IsSketchyGunDealer and not ent.IsFleeingChaseSuspect and not ent.IsGrigoriBrotherHostile then
                    npc:AddEntityRelationship(ent, D_LI, 90)
                    ent:AddEntityRelationship(npc, D_LI, 90)
                    if ent:GetEnemy() == npc then
                        ent:SetEnemy(NULL)
                        ent:ClearSchedule()
                    end
                end
                local curEn = npc:GetEnemy()
                if curEn == ent or (IsValid(clearProxy) and curEn == clearProxy) then
                    npc:SetEnemy(NULL)
                    npc:ClearSchedule()
                end
                if not stillCombatWanted then
                    ClearOfficerAnimLayer(npc, state)
                    if state.isJuggernaut or state.isSWAT then
                        SetMCPDWeapon(npc, state, state.info.patrolWep or state.info.combatWep or "weapon_smg1", false)
                    elseif state.isUndercover then
                        SetMCPDWeapon(npc, state, "", false) -- Holsters pistol back on hip cleanly!
                    else
                        -- Regular / Guard officers return to empty hands or custom MCPD Glock patrol (NEVER holding baton!)
                        local calmWep = (math.random() < 0.45) and "weapon_mcpd_glock" or ""
                        state.patrolStanceWep = calmWep
                        SetMCPDWeapon(npc, state, calmWep, false)
                    end
                end
            end
        end

        if prevStars >= 6 then
            CleanupMilitarySoldiersForTarget(ent)
        end

        local playClear = (not civilWar) and (prevStars >= 2 and CountActiveMCPD() > 0)
        SyncWantedEntity(
            ent,
            playClear and CONFIG.Sounds.overwatch_clear or "",
            playClear and "Overwatch: Socio-stabilization restored." or "",
            playClear
        )
        if IsValid(ent._MCPD_WantedBullseye) then
            ent._MCPD_WantedBullseye:Remove()
            ent._MCPD_WantedBullseye = nil
        end
        ent._MCPD_CustomWanted = nil
        if not ent:IsPlayer() then EntityWanted[ent] = nil end
        return
    end

    w.lastSeenTime = now

    local paSound = ""
    local labelInfo = CONFIG.StarLabels[newStars]
    local caption = customCaption or (labelInfo and labelInfo.caption or "")
    local isOverwatch = false

    if not skipOverwatch and newStars >= 2 and newStars > prevStars then
        isOverwatch = true
        if newStars == 2 then paSound = CONFIG.Sounds.overwatch_level2
        elseif newStars == 3 then paSound = CONFIG.Sounds.overwatch_level3
        elseif newStars == 4 then paSound = CONFIG.Sounds.overwatch_level4
        elseif newStars >= 5 then paSound = CONFIG.Sounds.overwatch_level5 end
        w.nextOverwatchPA = now + math.Rand(CONFIG.OverwatchChatterMin, CONFIG.OverwatchChatterMax)
        if newStars >= 3 and (w.nextReinforce or 0) <= now then w.nextReinforce = now + 8.0 end
    end

    -- When ANY Civilian, Criminal, or Sketchy Gun Dealer becomes wanted (2*+), immediately arm them so they SHOOT BACK at MCPD!
    if newStars >= 2 and ent:IsNPC() and ent:GetClass() == "npc_citizen" and not ent.IsMCPDUnit and not ent.IsTBMGRPGGang and ent.TBMG_Gang ~= "blue" then
        if ent.IsTBMGCriminal then
            if TBMG_SYNC then TBMG_SYNC.SetFlag(ent, TBMG_SYNC.F_CROWBAR, false) end
        end
        ent:CapabilitiesAdd(CAP_WEAPON_RANGE_ATTACK1)
        ent:CapabilitiesAdd(CAP_MOVE_SHOOT)
        local desiredGun = (ent.IsSketchyGunDealer or ent.IsTBMGCriminal) and "weapon_smg1" or "weapon_pistol"
        local curWep = ent:GetActiveWeapon()
        local curCls = IsValid(curWep) and curWep:GetClass() or ""
        local hasFirearm = (curCls == "weapon_pistol" or curCls == "weapon_smg1" or curCls == "weapon_shotgun"
            or curCls == "weapon_ar2" or curCls == "weapon_357" or curCls == "weapon_rpg" or curCls == "weapon_annabelle")
        if not hasFirearm then
            ent:Give(desiredGun)
            ent:SelectWeapon(desiredGun)
        end
        ent:SetCurrentWeaponProficiency(ent.IsSketchyGunDealer and WEAPON_PROFICIENCY_GOOD or WEAPON_PROFICIENCY_AVERAGE)
        ent:AddRelationship("npc_metropolice D_HT 99")
        local nearestCop, bestD2 = nil, math.huge
        for cop, _ in pairs(ActiveMCPD) do
            if IsValid(cop) and cop:Health() > 0 then
                ent:AddEntityRelationship(cop, D_HT, 99)
                ent:UpdateEnemyMemory(cop, cop:GetPos())
                local d2 = cop:GetPos():DistToSqr(ent:GetPos())
                if d2 < bestD2 then bestD2 = d2 nearestCop = cop end
            end
        end
        if IsValid(nearestCop) and not IsValid(ent:GetEnemy()) then
            ent:SetEnemy(nearestCop)
        end
    end

    if newStars == 2 then
        AlertNearbyMCPD(ent, CONFIG.LocalResponseRadius)
    elseif newStars >= 3 and newStars < 6 then
        AlertEntireMCPDForce(ent)
        -- Immediately deploy an MCPD SWAT Arrest Squad upon reaching 4* or 5* (NEVER during Civil War — lethal force only!)
        if not civilWar and ent:IsPlayer() and (newStars == 4 or newStars == 5) and prevStars < 4 then
            DeploySwatArrestSquad(ent, 5)          -- a full team: breacher, two left, two right
            if TBMG_NotifyEvent then TBMG_NotifyEvent(ent, "[MCPD] 4-STAR SWAT DEPLOYED! MCPD SWAT Team is moving in — this will be your LAST chance to surrender!") end
        end
    elseif newStars >= 6 then
        if ent:IsPlayer() and w.swatStandoffActive then
            BreakSwatStandoff(ent, "cleared")
        end
        AlertMilitaryOmniscient(ent)
        if ent:IsPlayer() and prevStars < 6 then
            -- Dramatic 6-Star Heavy MCPD Escalation Popup + Instant First Wave!
            net.Start("MCPD_SixStarAlert")
            net.Send(ent)
            if TBMG_NotifyEvent then TBMG_NotifyEvent(ent, "[MCPD] YOU HAVE REACHED 6 STARS! Massive MCPD SWAT teams, police swarms, and Minigun Juggernauts are hunting you (Combine Elites deploy at 8★) — break line of sight to escape!") end
            w.nextMilitaryWave = now + 10.0
            SpawnMilitaryWave(ent, newStars)
        elseif ent:IsPlayer() and newStars > prevStars then
            if newStars >= 8 and TBMG_NotifyEvent then
                TBMG_NotifyEvent(ent, "[MCPD] CODE OMEGA (8 STARS)! Combine Elite soldiers have been deployed to terminate you!")
            end
            w.nextMilitaryWave = now + 4.0
            SpawnMilitaryWave(ent, newStars)
        end
    end

    SyncWantedEntity(ent, paSound, caption, isOverwatch)
end

--- Locks a hostile NPC (e.g. 5* RPG Gang Member, 3* Sketchy Gun Dealer, or 2* Hydra Boss) to desired stars!
function MCPD_POLICE.ForceNPCStars(npc, stars, customCaption, skipOverwatch)
    if not IsValid(npc) or not npc:IsNPC() or npc:Health() <= 0 or MCPD_POLICE.IsPolice(npc) then return end
    local isHydraTarget = npc.BG_BullseyeOwner and IsValid(npc.BG_BullseyeOwner) and npc.BG_BullseyeOwner.IsHydraBoss
    if (not isHydraTarget) and CountActiveMCPD() == 0 then return end

    stars = math.Clamp(tonumber(stars) or 3, 1, 8)
    local w = GetWantedState(npc)
    if not w then return end
    if w.stars < stars then
        SetWantedLevel(npc, stars, false, customCaption or ("Overwatch: Code " .. stars .. " hostile suspect sighted!"), skipOverwatch == true)
    else
        w.lastSeenTime = CurTime()
        if stars >= 3 then
            AlertEntireMCPDForce(npc)
        else
            AlertNearbyMCPD(npc, CONFIG.LocalResponseRadius)
        end
    end
end

--- Instantly locks an RPG Gang Member (or hostile NPC) to 5 stars whenever MCPD exists!
function MCPD_POLICE.ForceNPCFiveStars(npc)
    MCPD_POLICE.ForceNPCStars(npc, 5, "Overwatch: Code 5 — RPG Gang Member sighted! Lethal force authorized!")
end

--- Makes ANY Wild Creature, Anomaly, or Custom SENT Entity Wanted (spawns an invisible bullseye proxy so MCPD locks on & shoots relentlessly!)
function MCPD_POLICE.ForceEntityStars(ent, stars, customCaption, skipOverwatch)
    if not IsValid(ent) or ent.IsDead then return end
    if ent:IsPlayer() then return end
    if ent:IsNPC() then
        MCPD_POLICE.ForceNPCStars(ent, stars, customCaption, skipOverwatch)
        return
    end
    if CountActiveMCPD() == 0 then return end

    stars = math.Clamp(tonumber(stars) or 3, 1, 8)
    ent._MCPD_CustomWanted = true
    ent.MCPD_LethalForceAuthorized = true

    -- Ensure a valid combat bullseye proxy exists so stock HL2 npc_metropolice can aim & shoot it!
    if not IsValid(ent.Bullseye) and not IsValid(ent._MCPD_WantedBullseye) then
        local bull = ents.Create("npc_bullseye")
        if IsValid(bull) then
            bull:SetPos(ent:WorldSpaceCenter())
            bull:SetKeyValue("spawnflags", "131072")
            bull:SetKeyValue("health", "99999")
            bull:Spawn()
            bull:Activate()
            bull:SetSolid(SOLID_BBOX)
            bull:SetCollisionBounds(Vector(-18, -18, -18), Vector(18, 18, 24))
            bull:SetCollisionGroup(COLLISION_GROUP_WEAPON)
            bull:SetNoDraw(true)
            bull:SetHealth(99999)
            bull:SetMaxHealth(99999)
            bull.MCPD_WantedProxyOwner = ent
            bull.BG_BullseyeOwner      = ent
            bull.DoNotDuplicate        = true
            ent._MCPD_WantedBullseye   = bull
        end
    elseif IsValid(ent.Bullseye) then
        ent.Bullseye.MCPD_WantedProxyOwner = ent
        ent._MCPD_WantedBullseye = ent.Bullseye
    end

    local w = GetWantedState(ent)
    if not w then return end
    if (w.stars or 0) < stars then
        SetWantedLevel(ent, stars, false, customCaption or ("Overwatch: Code " .. stars .. " — Hostile creature/anomaly sighted! Lethal force authorized!"), skipOverwatch == true)
    else
        w.lastSeenTime = CurTime()
        AlertNearbyMCPD(ent, CONFIG.LocalResponseRadius)
    end
end

-- Forward gunfire hitting a wanted creature's proxy bullseye straight into the creature entity!
hook.Add("EntityTakeDamage", "MCPD_WantedProxyForwardDamage", function(target, dmginfo)
    if not IsValid(target) then return end
    local owner = target.MCPD_WantedProxyOwner
    if not IsValid(owner) or owner == target or owner.IsDead then return end
    if target.BG_BullseyeOwner == owner and owner.IsGiantBarnacle then return end -- Already forwarded by sv_barnacle_giant.lua!
    if dmginfo:GetDamage() <= 0 then return end
    if owner.TakeDamageInfo then
        owner:TakeDamageInfo(dmginfo)
    end
    target:SetHealth(99999)
end)

-- Immediate ceasefire when a player raises their hands with the Surrender SWEP!
function MCPD_POLICE.OnPlayerRaisedHands(ply)
    if not IsValid(ply) or not ply:IsPlayer() then return end
    for npc, state in pairs(ActiveMCPD) do
        if IsValid(npc) and npc:Health() > 0 then
            if npc:GetEnemy() == ply then
                npc:SetEnemy(NULL)
                npc:ClearEnemyMemory()
                npc:ClearSchedule()
            end
            npc:AddEntityRelationship(ply, D_LI, 99)
        end
    end
end

--- Spawns a linked 2-vehicle high-speed chase pair (Fleeing Suspect Car + Pursuing MCPD Cruiser)!
function MCPD_POLICE.SpawnFleeingChasePair(originPos, yaw, spawnerPly)
    local fwd = Angle(0, yaw or 0, 0):Forward()
    local right = Angle(0, yaw or 0, 0):Right()

    -- Find a clean rear spot for the pursuing police cruiser (~255u behind, or side fallback if blocked)
    local carPos = originPos + Vector(0, 0, 28)
    local copPos = originPos - fwd * 255 + Vector(0, 0, 28)
    local rearTr = util.TraceHull({
        start  = carPos + Vector(0, 0, 24),
        endpos = copPos + Vector(0, 0, 24),
        mins   = Vector(-42, -42, -16),
        maxs   = Vector(42, 42, 48),
        mask   = MASK_SOLID_BRUSHONLY,
    })
    if rearTr.Hit then
        -- Try pushing suspect car forward instead so cruiser fits cleanly behind
        local fwdPos = originPos + fwd * 230 + Vector(0, 0, 28)
        local fwdTr = util.TraceHull({
            start  = carPos + Vector(0, 0, 24),
            endpos = fwdPos + Vector(0, 0, 24),
            mins   = Vector(-42, -42, -16),
            maxs   = Vector(42, 42, 48),
            mask   = MASK_SOLID_BRUSHONLY,
        })
        if not fwdTr.Hit then
            copPos = carPos
            carPos = fwdPos
        else
            copPos = carPos + right * 140
        end
    end

    local suspectCar = ents.Create("ent_mcpd_suspect_car")
    local cruiser    = ents.Create("ent_mcpd_cruiser")
    if not IsValid(suspectCar) or not IsValid(cruiser) then
        if IsValid(suspectCar) then suspectCar:Remove() end
        if IsValid(cruiser) then cruiser:Remove() end
        return
    end

    suspectCar:SetPos(carPos)
    suspectCar:SetAngles(Angle(0, (yaw or 0) - 90, 0))
    suspectCar:Spawn()
    suspectCar:Activate()

    cruiser:SetPos(copPos)
    cruiser:SetAngles(Angle(0, (carPos - copPos):Angle().y - 90, 0))
    cruiser.ChasePartnerMode = true
    cruiser:Spawn()
    cruiser:Activate()
    cruiser:SetPursuitTarget(suspectCar)

    suspectCar:SetChaserCruiser(cruiser)

    if IsValid(spawnerPly) and spawnerPly:IsPlayer() then
        undo.Create("Fleeing Suspect Vehicle Chase")
            undo.AddEntity(suspectCar)
            undo.AddEntity(cruiser)
            undo.SetPlayer(spawnerPly)
        undo.Finish()
        if TBMG_NotifyEvent then TBMG_NotifyEvent(spawnerPly, "[MCPD] High-speed pursuit spawned: Fleeing Suspect Car + Pursuing MCPD Cruiser!") end
    end
end

--- Spawns a patrolling MCPD Police Cruiser that cruises the map and activates sirens on threats!
function MCPD_POLICE.SpawnPatrolCruiser(originPos, yaw, spawnerPly, variant)
    local cruiser = ents.Create("ent_mcpd_cruiser")
    if not IsValid(cruiser) then return NULL end

    local vKey = variant or "cruiser"
    local vNames = {
        cruiser          = "MCPD Patrol Cruiser",
        crown_vic        = "MCPD Crown Vic",
        foot_explorer    = "MCPD Foot Explorer",
        interceptor      = "MCPD Street Interceptor",
        pink_interceptor = "MCPD Pink Interceptor",
        parking_enforce  = "MCPD Parking Enforcement",
    }
    local label = vNames[vKey] or "MCPD Patrol Cruiser"

    cruiser.InitialVariant = vKey
    cruiser:SetPos(originPos + Vector(0, 0, 28))
    cruiser:SetAngles(Angle(0, (yaw or 0) - 90, 0))
    cruiser.PatrolMode = true
    cruiser:Spawn()
    cruiser:Activate()

    if IsValid(spawnerPly) and spawnerPly:IsPlayer() then
        undo.Create(label)
            undo.AddEntity(cruiser)
            undo.SetPlayer(spawnerPly)
        undo.Finish()
        if TBMG_NotifyEvent then TBMG_NotifyEvent(spawnerPly, "[MCPD] " .. label .. " deployed!") end
    end
    return cruiser
end

--- Spawns a standalone patrolling MCPD Combine APC from the NPC Spawnmenu!
function MCPD_POLICE.SpawnStandaloneAPC(originPos, yaw, spawnerPly)
    local apc = ents.Create("ent_mcpd_apc")
    if not IsValid(apc) then return NULL end

    apc.StandalonePatrol = true
    apc:SetPos(originPos + Vector(0, 0, 24))
    apc:SetAngles(Angle(0, (yaw or 0) - 90, 0))
    apc:Spawn()
    apc:Activate()

    if IsValid(spawnerPly) and spawnerPly:IsPlayer() then
        undo.Create("MCPD Combine APC")
            undo.AddEntity(apc)
            undo.SetPlayer(spawnerPly)
        undo.Finish()
        if TBMG_NotifyEvent then TBMG_NotifyEvent(spawnerPly, "[MCPD] Combine APC deployed! It will patrol calmly and engage wanted threats.") end
    end
    return apc
end

--- Spawns a standalone orbiting MCPD Combine Chopper from the NPC Spawnmenu!
function MCPD_POLICE.SpawnStandaloneChopper(originPos, yaw, spawnerPly)
    local chop = ents.Create("ent_mcpd_chopper")
    if not IsValid(chop) then return NULL end

    chop.StandalonePatrol = true
    chop:SetPos(originPos + Vector(0, 0, 64))
    chop:SetAngles(Angle(0, yaw or 0, 0))
    chop:Spawn()
    chop:Activate()

    if IsValid(spawnerPly) and spawnerPly:IsPlayer() then
        undo.Create("MCPD Combine Chopper")
            undo.AddEntity(chop)
            undo.SetPlayer(spawnerPly)
        undo.Finish()
        if TBMG_NotifyEvent then TBMG_NotifyEvent(spawnerPly, "[MCPD] Combine Hunter-Chopper deployed! It will patrol the skies and sweep its spotlight.") end
    end
    return chop
end

--- Executes a clean baton smack: pulls baton out of nowhere ONLY for the strike, then immediately puts it away!
local function DoBatonSmack(officer, oState, ply, afterVoice)
    if not IsValid(officer) or officer:Health() <= 0 or not oState or not IsValid(ply) then return end
    if not oState.isUndercover then
        SetMCPDWeapon(officer, oState, "weapon_stunstick", false)
    end
    local ang = (ply:GetPos() - officer:GetPos()):Angle()
    officer:SetAngles(Angle(0, ang.y, 0))

    PlayMCPDOneShot(officer, oState, "swing", false, true, 0.22, function()
        if not IsValid(ply) or not IsValid(officer) then return end
        officer:EmitSound("weapons/stunstick/stunstick_fleshhit1.wav", 86, math.random(95, 105), 1.0, CHAN_WEAPON)
        officer:EmitSound("weapons/stunstick/spark1.wav", 82, 100, 0.9, CHAN_AUTO)
        local pushDir = (ply:GetPos() - officer:GetPos())
        pushDir.z = 0
        if pushDir:LengthSqr() > 1 then
            pushDir:Normalize()
            ply:SetVelocity(pushDir * 270 + Vector(0, 0, 125))
        end
        if ply:Health() > 10 then
            local dmg = DamageInfo()
            dmg:SetDamage(8)
            dmg:SetAttacker(officer)
            dmg:SetInflictor(officer)
            dmg:SetDamageType(DMG_CLUB)
            ply:TakeDamageInfo(dmg)
        end
        if afterVoice then
            PlayOfficerVoice(officer, afterVoice)
        end
        -- Immediately stow the baton back away right after whacking (unless actively in a beatdown!)
        timer.Simple(0.85, function()
            if not IsValid(officer) or officer:Health() <= 0 or ActiveMCPD[officer] ~= oState then return end
            if oState.batonBeatdown or HasAnyCombatWanted() or IsValid(officer:GetEnemy()) then return end
            local w = officer:GetActiveWeapon()
            if IsValid(w) and w:GetClass() == "weapon_stunstick" then
                SetMCPDWeapon(officer, oState, oState.patrolStanceWep or "", false)
            end
        end)
    end)
end

--- HL2 3-Strike Annoyance Handler:
---   Strike 1 (0*): Baton smack without warning -> yells "Move back, right now!"
---   Strike 2 (0*): Yells "Final warning!" -> smacks with baton again
---   Strike 3 (1*, NO combat!): Opens Bribe ($5,000) / Surrender popup!
local function ApplyOfficerStrike(ply, officer, offenseType)
    if MCPD_POLICE.IsCivilWarActive and MCPD_POLICE.IsCivilWarActive() then return end
    if CountActiveMCPD() == 0 then return end
    if not IsValid(ply) or not ply:Alive() or ImprisonedPlayers[ply] then return end
    if ply:GetNWBool("MCPD_PlayerOnDuty", false) then return end
    if not IsValid(officer) or officer:Health() <= 0 then return end
    local oState = ActiveMCPD[officer]
    if not oState then return end

    local w = GetWantedState(ply)
    local now = CurTime()
    if w.stars >= 2 or w.surrenderOpen or now < (w.graceUntil or 0) then return end

    -- Being a pest: THIS officer keeps count. Fifteen baton whacks, then they have had it and open fire.
    -- (no citation; on-duty police never get here, so they are never whacked)
    if offenseType == "annoying" then
        local limit = CONFIG.AnnoyWhacks or 15
        w.whacks = w.whacks or setmetatable({}, { __mode = "k" })
        local mine = w.whacks[officer] or { n = 0, last = 0 }
        w.whacks[officer] = mine
        if now - mine.last >= (CONFIG.AnnoyForgetSeconds or 120.0) then mine.n = 0 end
        if now - mine.last < (CONFIG.WhackCooldown or 1.1) then return end
        mine.n, mine.last = mine.n + 1, now

        if mine.n < limit then
            if mine.n == limit - 1 then PlayOfficerVoice(officer, CONFIG.Sounds.strike2_voice) end
            DoBatonSmack(officer, oState, ply, (mine.n % 4 == 1) and CONFIG.Sounds.strike1_voice or nil)
            return
        end

        DoBatonSmack(officer, oState, ply, nil)
        w.whacks[officer] = nil
        w.offense = "annoying"
        PlayOfficerVoice(officer, CONFIG.Sounds.thats_it)
        RecordCrime(ply, "annoying", 1)
        SetWantedLevel(ply, 2, true, "MCPD Officer: THAT'S IT! Open fire!", true)
        officer:AddEntityRelationship(ply, D_HT, 99)
        officer:SetEnemy(ply)
        officer:UpdateEnemyMemory(ply, ply:GetPos())
        return
    end

    if now < (w.lastStrikeTime or 0) + 2.4 then return end

    w.lastStrikeTime = now
    w.strikes = (w.strikes or 0) + 1
    if offenseType == "gunfire" then
        w.offense = "gunfire"
    elseif w.strikes == 1 then
        w.offense = "annoying"
    end

    if w.strikes == 1 then
        -- Strike 1: NO stars yet! Smacks with baton without warning, THEN yells "Move back, right now!"
        DoBatonSmack(officer, oState, ply, CONFIG.Sounds.strike1_voice)

    elseif w.strikes == 2 then
        -- Strike 2: STILL NO stars! Yells "Final warning!" and smacks again!
        PlayOfficerVoice(officer, CONFIG.Sounds.strike2_voice)
        DoBatonSmack(officer, oState, ply, nil)

    else
        -- Strike 3 (gunfire / hurting a civilian): 1 Star, NO combat, citation popup
        local finalOffense = w.offense or "annoying"

        w.surrenderOfficer = officer
        w.surrenderOpen    = true

        local ang = (ply:GetPos() - officer:GetPos()):Angle()
        officer:SetAngles(Angle(0, ang.y, 0))
        PlayOfficerVoice(officer, CONFIG.Sounds.surrender_voice)

        local dur, cost, cap
        if finalOffense == "breathing" then
            dur  = 0
            cost = CONFIG.BreathingFine or 5
            cap  = "MCPD Officer: Citation — Breathing too closely ($5 fine)!"
        elseif finalOffense == "gunfire" then
            dur  = CONFIG.SentenceGunfire or 3600
            cost = CONFIG.BribeCost or 5000
            cap  = "MCPD Officer: Hold it right there! Discharging a weapon!"
        elseif finalOffense == "civ_harass" then
            dur  = CONFIG.SentenceCivHarass or 18000
            cost = CONFIG.BribeCost or 5000
            cap  = "MCPD Officer: Citation — Harassing an innocent civilian!"
        else
            dur  = CONFIG.SentenceAnnoying or 120
            cost = CONFIG.BribeCost or 5000
            cap  = "MCPD Officer: Hold it right there! Harassing an officer!"
        end

        SetWantedLevel(ply, 1, true, cap, true)

        if finalOffense == "gunfire" then
            RecordCrime(ply, "gunfire", 1)
        elseif finalOffense == "civ_harass" then
            if (now - (w.lastCivHarassCrime or 0)) > 8.0 then
                w.lastCivHarassCrime = now
                RecordCrime(ply, "civHarass", 1)
            end
        elseif finalOffense == "annoying" then
            RecordCrime(ply, "annoying", 1)
        end

        net.Start("MCPD_SurrenderPrompt")
            net.WriteString(finalOffense)
            net.WriteUInt(math.Clamp(dur, 0, 4294967295), 32)
            net.WriteInt(cost, 32)
            net.WriteDouble(GetPlayerCash(ply))
            net.WriteDouble(GetPlayerBank(ply))
        net.Send(ply)
    end
end

--- Called by Sketchy Snitch, 5% random civilian callers, OR real civilian crime witnesses!
---   • Works for BOTH Players AND NPCs — civilians always report the ACTUAL criminal (never blaming a player for an NPC's crime!)
---   • Random / Snitch calls: uses a random silly neighborhood accusation -> 1★ (pay off before 2★!)
---   • Real Witnessed Crimes: reports what the suspect actually did (gunfire/nuisance = 1★, killing a civilian/officer = 2★+!)
function MCPD_POLICE.ReportSnitchCrime(suspect, crimePos, snitchNpc, isRandomCall, customClaim, desiredStars, isRealCrime)
    if CountActiveMCPD() == 0 then return end
    if not IsValid(suspect) then return end
    local isPly = suspect:IsPlayer()
    if isPly and (not suspect:Alive() or ImprisonedPlayers[suspect] or suspect:GetNWBool("MCPD_PlayerOnDuty", false)) then return end
    if (not isPly) and ((suspect:IsNPC() and suspect:Health() <= 0) or IsAnyPoliceOfficer(suspect) or suspect:GetClass() == "npc_metropolice") then return end

    local claim = customClaim
    if not claim or claim == "" then
        local pool = TBMG_CIVILIANS and TBMG_CIVILIANS.Config and TBMG_CIVILIANS.Config.RandomFalseClaims
        if istable(pool) and #pool > 0 then
            claim = pool[math.random(1, #pool)]
        else
            claim = "Walking too fast in their neighborhood!"
        end
    end

    local targetStars = math.Clamp(tonumber(desiredStars) or 1, 1, 5)
    local now = CurTime()
    local w = GetWantedState(suspect)
    if not w then return end

    -- NPC Suspect: directly make THAT NPC wanted (never arrest-popup, never blame any player!)
    if not isPly then
        w.lastSeenTime = now
        local npcStars = math.max(w.stars or 0, math.max(2, targetStars))
        local npcName  = GetCleanNPCDisplayName(suspect)
        SetWantedLevel(suspect, npcStars, false, "MCPD Dispatch: Civilian witness reported " .. npcName .. " for: " .. claim, false)
        if MCPD_POLICE.BroadcastPoliceRadio then
            MCPD_POLICE.BroadcastPoliceRadio(
                "Hey, a civilian just reported " .. npcName .. " in the area (" .. claim .. ") — units responding!",
                "10-32 civilian witness report on " .. npcName .. " (" .. claim .. ") — nearest 10-8 units respond Code-3!",
                "npc/metropolice/vo/possiblelevel3civilprivacyviolator.wav"
            )
        end
        AlertNearbyMCPD(suspect, CONFIG.LocalResponseRadius or 1800)
        local searchPos = crimePos or suspect:GetPos()
        for npc, state in pairs(ActiveMCPD) do
            if IsValid(npc) and npc:Health() > 0 and not state.isParking and not state.isAreaGuard and npc:GetPos():DistToSqr(searchPos) <= (2400 * 2400) then
                npc:AddEntityRelationship(suspect, D_HT, 99)
                npc:UpdateEnemyMemory(suspect, suspect:GetPos())
                if not state.playingAnim and not IsValid(npc:GetEnemy()) then
                    npc:SetEnemy(suspect)
                    npc:SetLastPosition(searchPos + Vector(math.Rand(-50, 50), math.Rand(-50, 50), 0))
                    npc:SetSchedule(SCHED_FORCED_GO_RUN)
                end
            end
        end
        return
    end

    local ply = suspect
    if isRealCrime and targetStars >= 2 then
        w.lastSeenTime = now
        local lowerClaim = string.lower(claim or "")
        if string.find(lowerClaim, "murder", 1, true) or string.find(lowerClaim, "kill", 1, true) then
            RecordCrime(ply, "civKills", 1)
        else
            RecordCrime(ply, "civHarass", 1)
        end
        SetWantedLevel(ply, math.max(w.stars or 0, targetStars), false, "MCPD Dispatch: Civilian witness reported " .. claim, false)
        if TBMG_NotifyEvent then
            TBMG_NotifyEvent(ply, "[MCPD] A civilian witness reported you to an officer for: \"" .. claim .. "\" (" .. math.max(w.stars or 0, targetStars) .. " Stars!)")
        end
    elseif w.stars < 2 then
        w.offense             = isRealCrime and "witness_crime" or "false_report"
        w.falseReportActive   = true
        w.falseReportDeadline = now + (CONFIG.FalseReportGraceSeconds or 26.0)
        w.lastSeenTime        = now
        RecordCrime(ply, isRealCrime and "civHarass" or "tomfoolery", 1)
        local titleStr = isRealCrime and "CIVILIAN WITNESS REPORT FILED!" or "FALSE POLICE REPORT FILED AGAINST YOU!"
        local capPrefix = isRealCrime and "MCPD Dispatch: Civilian reported suspect for: " or "MCPD Dispatch: Neighborhood complaint filed — "
        SetWantedLevel(ply, 1, true, capPrefix .. claim, true)

        net.Start("MCPD_FalseReportAlert")
            net.WriteFloat(w.falseReportDeadline)
            net.WriteString(claim)
            net.WriteString(titleStr)
        net.Send(ply)

        if TBMG_NotifyEvent then
            if isRealCrime then
                TBMG_NotifyEvent(ply, "[MCPD] A civilian witness reported you for: \"" .. claim .. "\" Go to an MCPD officer and press [E] to pay it off before 2 Stars!")
            else
                TBMG_NotifyEvent(ply, "[MCPD] A civilian filed a complaint accusing you of: \"" .. claim .. "\" Press [E] on the nearest officer to clear it before 2 Stars!")
            end
        end
    end

    -- Dispatch nearby MCPD officers to run straight to `crimePos`!
    local searchPos = crimePos or ply:GetPos()
    for npc, state in pairs(ActiveMCPD) do
        if IsValid(npc) and npc:Health() > 0 and not state.isParking and not state.isAreaGuard and npc:GetPos():DistToSqr(searchPos) <= (2400 * 2400) then
            if not state.playingAnim and not IsValid(npc:GetEnemy()) then
                npc:SetLastPosition(searchPos + Vector(math.Rand(-50, 50), math.Rand(-50, 50), 0))
                npc:SetSchedule(SCHED_FORCED_GO_RUN)
            end
        end
    end
end

-- ============================================================================
-- INSTANCE INITIALIZATION & CLEANUP (REGULAR HL2 METROCOP — NO BLACK TINT!)
-- ============================================================================

InitMCPDUnit = function(npc, rankNum, startArmed)
    if not IsValid(npc) then return end
    if ActiveMCPD[npc] then return end

    rankNum = math.Clamp(tonumber(rankNum) or 1, 1, 8)
    local info = CONFIG.Ranks[rankNum] or CONFIG.Ranks[1]
    local isJugg       = (info.isJuggernaut == true)
    local isSWAT       = (info.isSWAT == true)
    local isAreaGuard  = (info.isAreaGuard == true)
    local isUndercover = (info.isUndercover == true)
    local isParking    = (info.isParking == true)

    npc.IsMCPDUnit           = true
    npc.IsMCPDJuggernaut     = isJugg
    npc.IsMCPDSWAT           = isSWAT
    npc.IsMCPDAreaGuard      = isAreaGuard
    npc.IsMCPDUndercover     = isUndercover
    npc.IsMCPDParkingOfficer = isParking
    npc.MCPDRank             = rankNum
    npc.PrintName            = info.name
    npc.NPCName              = info.key

    local isNoGear   = (npc.MCPD_NoGear == true)
    local hasManhack = (not isNoGear) and (not isJugg) and (not isSWAT) and (not isAreaGuard) and (not isUndercover) and (not isParking)

    npc:SetName(info.name)
    if TBMG_GiveNameTag then TBMG_GiveNameTag(npc) end
    if TBMG_SYNC then
        local S = TBMG_SYNC
        local flags = S.F_MCPD_UNIT
        if isJugg       then flags = bit.bor(flags, S.F_MCPD_JUGG) end
        if isSWAT       then flags = bit.bor(flags, S.F_MCPD_SWAT) end
        if isAreaGuard  then flags = bit.bor(flags, S.F_MCPD_AREAGUARD) end
        if isUndercover then flags = bit.bor(flags, S.F_MCPD_UNDERCOVER) end
        if isParking    then flags = bit.bor(flags, S.F_MCPD_PARKING) end
        if isNoGear     then flags = bit.bor(flags, S.F_MCPD_NOGEAR) end
        if hasManhack   then flags = bit.bor(flags, S.F_MCPD_MANHACK) end
        S.SetEntity(npc, { flags = flags, rank = rankNum })
    end

    if isJugg then
        -- Towering dark ballistic-steel police juggernaut frame!
        npc:SetModelScale(1.18, 0)
        npc:SetColor(Color(44, 50, 64))
    elseif isSWAT then
        -- Matte black SWAT uniform, nothing reflective!
        npc:SetColor(Color(255, 255, 255))
        TBMG_SWAT_Dress(npc)
    elseif isUndercover then
        -- Plainclothes civilian look (random male citizen variant if default) + pistol combat capabilities!
        npc:SetColor(Color(255, 255, 255))
        npc:CapabilitiesAdd(CAP_WEAPON_RANGE_ATTACK1)
        npc:CapabilitiesAdd(CAP_MOVE_SHOOT)
    else
        -- Patrol officers, area guards, parking officers, and vestless (MCPD_NoGear) units: baked dark blue MCPD uniforms
        npc:SetColor(Color(255, 255, 255))
        if TBMG_OFFICER_Dress then
            local variant = isNoGear and "nogear" or (isParking and "parking" or rankNum)
            TBMG_OFFICER_Dress(npc, variant)
        end
    end

    npc:SetMaxHealth(info.health)
    npc:SetHealth(info.health)
    npc:SetKeyValue("SquadName", CONFIG.SquadName)
    if npc:GetClass() == "npc_metropolice" then
        npc:SetKeyValue("manhacks", "0")
    end
    -- Restore full native HL2 Metrocop tactical combat capabilities (strafing, crouching behind cover, squad flanking!)
    if not isParking then
        npc:CapabilitiesAdd(CAP_WEAPON_RANGE_ATTACK1)
        npc:CapabilitiesAdd(CAP_MOVE_SHOOT)
        npc:CapabilitiesAdd(CAP_DUCK)
        npc:CapabilitiesAdd(CAP_SQUAD)
    end

    local guardYaw = npc:GetAngles().y
    local guardFwd = Angle(0, guardYaw, 0):Forward()

    local state = {
        rank           = rankNum,
        info           = info,
        isJuggernaut   = isJugg,
        isSWAT         = isSWAT,
        isAreaGuard    = isAreaGuard,
        isUndercover   = isUndercover,
        isParking      = isParking,
        noGear         = isNoGear,
        hasManhack     = hasManhack,
        activeManhack  = nil,
        nextManhack         = CurTime() + 5.0,
        nextSwatSwap        = CurTime() + 3.5,
        nextPatrolWepRoll   = CurTime() + math.Rand(10.0, 20.0),
        nextParkingTick     = CurTime() + 1.5,
        patrolStanceWep     = (not isJugg and not isSWAT and not isUndercover and not isAreaGuard and not isParking and math.random() < 0.42) and "weapon_mcpd_glock" or "",
        standoffLocked      = false,
        nonLethalLocked     = false,
        activeLayer    = -1,
        playingAnim    = false,
        animEndTime    = 0,
        animToken      = 0,
        -- Area Guard stationary post anchor & facing direction (outward from guarded doorway!)
        guardPostPos   = npc:GetPos(),
        guardPostYaw   = guardYaw,
        guardPostFwd   = guardFwd,
        guardWarnings  = {},
        -- Non-wanted Baton Beatdown state (for prop-throwing harassment!)
        batonBeatdown  = nil,
        -- Creature search coordinates reported by civilians
        creatureSearchPos   = nil,
        creatureSearchUntil = 0,
    }
    ActiveMCPD[npc] = state

    local wantCombat = isJugg or isSWAT or startArmed or HasAnyCombatWanted()
    if isUndercover and not wantCombat then
        -- Undercover officer walks 100% unarmed on patrol (ONLY his holstered hip pistol shows on client!)
        local w0 = npc:GetActiveWeapon()
        if IsValid(w0) then w0:Remove() end
    elseif isJugg or isSWAT or wantCombat then
        local spawnWep = info.combatWep or "weapon_mcpd_glock"
        if spawnWep ~= "" then
            SetMCPDWeapon(npc, state, spawnWep, false)
        end
    else
        -- Patrolling regular/guard officers walk empty-handed OR on pistol patrol (NEVER holding baton!)
        SetMCPDWeapon(npc, state, state.patrolStanceWep or "", false)
    end

    if isAreaGuard then
        -- Area Guard stands strictly locked to his doorway/post facing outward!
        npc:StopMoving()
        npc:ClearSchedule()
        npc:SetAngles(Angle(0, guardYaw, 0))
    end

    if not wantCombat and not isJugg and not isSWAT then
        timer.Simple(0.1, function()
            if IsValid(npc) and npc:Health() > 0 and ActiveMCPD[npc] == state and not HasAnyCombatWanted() and not IsValid(npc:GetEnemy()) then
                local w = npc:GetActiveWeapon()
                if isUndercover then
                    if IsValid(w) then w:Remove() end
                else
                    SetMCPDWeapon(npc, state, state.patrolStanceWep or "", false)
                end
            end
        end)
    end

    -- Authentic HL2 tactical accuracy: GOOD for officers/SWAT (SWAT's dodge-friendly scatter applies ONLY against Players in EntityFireBullets!)
    npc:SetCurrentWeaponProficiency(isJugg and WEAPON_PROFICIENCY_VERY_GOOD or WEAPON_PROFICIENCY_GOOD)
    ApplyMCPDRelationships(npc)
    CountActiveMCPD()

    -- Any living RPG Gang Members (5*) & Sketchy Gun Dealers (3*) immediately get wanted when MCPD exists!
    for _, cit in ipairs(ents.FindByClass("npc_citizen")) do
        if IsValid(cit) and cit:Health() > 0 then
            if cit.IsTBMGRPGGang then
                npc:AddEntityRelationship(cit, D_HT, 99)
                cit:AddEntityRelationship(npc, D_HT, 99)
                MCPD_POLICE.ForceNPCFiveStars(cit)
            elseif cit.IsSketchyGunDealer then
                cit:AddEntityRelationship(npc, D_HT, 99)
                MCPD_POLICE.ForceNPCStars(cit, 3, "Overwatch: Code 3 — Illegal Sketchy Gun Dealer sighted!")
            end
        end
    end
end

hook.Add("EntityKeyValue", "MCPD_TagKeyValue", function(ent, key, value)
    if key == "mcpd_unit" and value == "1" then
        ent.IsMCPDUnit = true
    elseif key == "mcpd_rank" then
        local r = tonumber(value)
        if r then
            ent.MCPDRank = math.Clamp(r, 1, 8)
        end
    end
end)

hook.Add("PlayerSpawnedNPC", "MCPD_PlayerSpawnedNPC", function(_, ent)
    if not IsValid(ent) then return end
    local rankInfo = ent.NPCName and MCPD_POLICE.RankByKey[ent.NPCName] or nil
    if rankInfo then
        InitMCPDUnit(ent, rankInfo.rank, false)
    elseif ent.IsMCPDUnit then
        InitMCPDUnit(ent, ent.MCPDRank or 1, false)
    end
end)

hook.Add("OnEntityCreated", "MCPD_FallbackInitUnit", function(ent)
    if not IsValid(ent) then return end
    timer.Simple(0, function()
        if not IsValid(ent) or ActiveMCPD[ent] then return end
        local rankInfo = ent.NPCName and MCPD_POLICE.RankByKey[ent.NPCName] or nil
        if rankInfo then
            InitMCPDUnit(ent, rankInfo.rank, false)
        elseif ent.IsMCPDUnit then
            InitMCPDUnit(ent, ent.MCPDRank or 1, false)
        end
    end)
end)

hook.Add("PlayerInitialSpawn", "MCPD_PlayerJoinInit", function(ply)
    timer.Simple(1.0, function()
        if not IsValid(ply) then return end
        local restored = TBMG_BANK and TBMG_BANK.SyncPlayerFromLedger and TBMG_BANK.SyncPlayerFromLedger(ply, true) or false
        if not restored then
            SetPlayerCash(ply, CONFIG.StartingCash or 25000)
        end
        GetWantedState(ply)
        SyncWantedEntity(ply, "", "", false)
        for npc, _ in pairs(ActiveMCPD) do
            if IsValid(npc) then npc:AddEntityRelationship(ply, D_LI, 99) end
        end
    end)
end)

hook.Add("PlayerDeath", "MCPD_ClearWantedOnDeath", function(ply)
    if not IsValid(ply) then return end
    ClearPullOverState(ply)
    if ActiveSwatStandoffs[ply] then BreakSwatStandoff(ply, "died") end
    if ImprisonedPlayers[ply] then ReleaseFromPrison(ply, false) end
    if EntityWanted[ply] and EntityWanted[ply].stars > 0 then SetWantedLevel(ply, 0) end
end)

hook.Add("PlayerDisconnected", "MCPD_CleanupPlayerState", function(ply)
    if ActiveSwatStandoffs[ply] then BreakSwatStandoff(ply, "cleared") end
    if ImprisonedPlayers[ply] then ReleaseFromPrison(ply, false) end
    EntityWanted[ply] = nil
end)

hook.Add("EntityRemoved", "MCPD_CleanupNPC", function(ent)
    local wasForce = (ActiveMCPD[ent] ~= nil) or (ActiveMilitarySoldiers[ent] ~= nil)
    if ActiveMCPD[ent] then ActiveMCPD[ent] = nil end
    if ActiveMilitarySoldiers[ent] then ActiveMilitarySoldiers[ent] = nil end
    if DeployedManhacks[ent] then DeployedManhacks[ent] = nil end
    if EntityWanted[ent] then EntityWanted[ent] = nil end
    if wasForce then
        timer.Simple(0, function()
            if MCPD_POLICE.IsCivilWarActive and MCPD_POLICE.IsCivilWarActive() then return end
            if not HasAnyActivePoliceForce() then
                for targetEnt, w in pairs(EntityWanted) do
                    if IsValid(targetEnt) and w.stars > 0 then SetWantedLevel(targetEnt, 0) end
                end
            end
        end)
    end
end)

concommand.Add("mcpd_clear_wanted", function(ply)
    if not IsValid(ply) then return end
    ClearPullOverState(ply)
    if ActiveSwatStandoffs[ply] then BreakSwatStandoff(ply, "cleared") end
    if ImprisonedPlayers[ply] then ReleaseFromPrison(ply, true) end
    SetWantedLevel(ply, 0)
end)

concommand.Add("mcpd_set_stars", function(ply, _, args)
    if not IsValid(ply) then return end
    local targetStars = math.Clamp(tonumber(args[1] or "0") or 0, 0, 8)
    if targetStars > 0 and CountActiveMCPD() == 0 then
        -- Spawn 1 officer nearby if none exist so testing stars works immediately!
        local pos = FindReinforcementSpawnPos(ply) or (ply:GetPos() + ply:GetForward() * 320 + Vector(0, 0, 12))
        MCPD_POLICE.SpawnArmedOfficerAt(pos, 1, ply)
    end
    SetWantedLevel(ply, targetStars, false)
end)

-- ============================================================================
-- GUNFIRE NEAR OFFICERS (STRIKE), SHOOTING OFFICERS (2*+), & KILL ESCALATION
-- ============================================================================

hook.Add("EntityFireBullets", "MCPD_DetectNearbyGunfire", function(attacker, bulletData)
    if CountActiveMCPD() == 0 then return end
    if not IsValid(attacker) then return end

    -- Hard Cease-Fire Guarantee: MCPD & SWAT NEVER fire stray rounds during an active SWAT standoff!
    if (attacker.IsMCPDUnit or attacker.IsMCPDMilitary) and next(ActiveSwatStandoffs) then
        local enemy = attacker.GetEnemy and attacker:GetEnemy() or NULL
        if IsValid(enemy) and ActiveSwatStandoffs[enemy] then
            return false
        end
    end

    -- Fair SWAT Aim Rebalance: dodge-friendly spray applies ONLY against Players (against armed NPC rebels/creatures SWAT shoots accurately!)
    if attacker.IsMCPDSWAT and istable(bulletData) then
        local en = attacker.GetEnemy and attacker:GetEnemy() or NULL
        if IsValid(en) and en:IsPlayer() then
            local cone = CONFIG.SwatSpreadCone or 0.145
            bulletData.Spread = Vector(cone, cone, 0)
            if bulletData.Dir and math.random() < (CONFIG.SwatMissScatterChance or 0.62) then
                local dirAng = bulletData.Dir:Angle()
                local yawSign = (math.random() < 0.5) and -1 or 1
                local pitchSign = (math.random() < 0.5) and -1 or 1
                dirAng.y = dirAng.y + yawSign * math.Rand(4.5, 8.8)
                dirAng.p = dirAng.p + pitchSign * math.Rand(2.2, 5.2)
                bulletData.Dir = dirAng:Forward()
            end
            return true
        end
    end

    -- Self-Defense Tracking: if an NPC fires bullets at a Player, mark that NPC as an aggressor so player can legally defend themselves!
    if attacker:IsNPC() and not attacker.IsMCPDUnit and not attacker.IsMCPDMilitary then
        local en = attacker:GetEnemy()
        if IsValid(en) and en:IsPlayer() then
            attacker.MCPD_AttackedPlayers = attacker.MCPD_AttackedPlayers or {}
            attacker.MCPD_AttackedPlayers[en] = CurTime() + 90.0
        end
        return
    end

    if not attacker:IsPlayer() or ImprisonedPlayers[attacker] then return end

    local wAtk = GetWantedState(attacker)
    if wAtk then
        local nowShot = CurTime()
        wAtk.lastShotAtMcpd = nowShot
        -- After being wanted: shooting a weapon & firing at an officer are BOTH logged as crimes (NO extra stars!)
        if (wAtk.stars or 0) >= 1 then
            if nowShot >= (wAtk.lastShootCrimeTime or 0) + 0.55 then
                wAtk.lastShootCrimeTime = nowShot
                RecordCrime(attacker, "shootingWeapon", 1)
            end
            if nowShot >= (wAtk.lastFireAtCopTime or 0) + 0.55 and istable(bulletData) and bulletData.Dir then
                local trCop = util.TraceHull({
                    start  = attacker:GetShootPos(),
                    endpos = attacker:GetShootPos() + bulletData.Dir * 2200,
                    mins   = Vector(-22, -22, -22),
                    maxs   = Vector(22, 22, 22),
                    filter = attacker,
                })
                if IsValid(trCop.Entity) and IsAnyPoliceOfficer(trCop.Entity) then
                    wAtk.lastFireAtCopTime = nowShot
                    RecordCrime(attacker, "firingAtOfficer", 1)
                end
            end
        end
        -- If player opens fire during a SWAT Standoff -> SWAT immediately abandons arrest & opens fire!
        if wAtk.swatStandoffActive then
            BreakSwatStandoff(attacker, "shot_back")
            return
        end
    end

    -- Close-Proximity Gunfire Rule ONLY (~72u = 1 character laying down! Shooting in an open field/distant air is 100% IGNORED!).
    -- ONLY firing RIGHT NEXT TO an officer (<= 72u horizontal, same floor, clear LOS, and NOT during a Global Apex Truce):
    --   1st time: Officer yells "Final warning!" (0 stars)
    --   Keep shooting right next to them (after brief 1.6s grace): 2 Stars!
    if MCPD_POLICE.IsApexTruceActive and MCPD_POLICE.IsApexTruceActive() then return end
    local plyPos = attacker:GetPos()
    local closeR = CONFIG.GunfireTroubleRadius or 72
    local r2 = closeR * closeR
    local nearestOfficer, nearestD2 = nil, r2

    for npc, _ in pairs(ActiveMCPD) do
        if IsValid(npc) and npc:Health() > 0 then
            local np = npc:GetPos()
            local dx, dy = np.x - plyPos.x, np.y - plyPos.y
            local hd2 = dx * dx + dy * dy
            if hd2 <= nearestD2 and math.abs(np.z - plyPos.z) <= 56 and npc:Visible(attacker) then
                nearestD2 = hd2
                nearestOfficer = npc
            end
        end
    end

    if IsValid(nearestOfficer) then
        timer.Simple(0.06, function()
            if not IsValid(attacker) or not attacker:Alive() or not IsValid(nearestOfficer) or nearestOfficer:Health() <= 0 then return end
            local w = GetWantedState(attacker)
            if not w or w.stars >= 2 then return end
            local now = CurTime()
            if now < (w.closeGunGrace or 0) then return end

            local oState = ActiveMCPD[nearestOfficer]
            if now < (w.closeGunWarnedUntil or 0) then
                -- Ignored the "Final warning!" and kept shooting right next to the officer -> 2 Stars!
                w.closeGunWarnedUntil = 0
                w.closeGunGrace = now + 2.0
                PlayOfficerVoice(nearestOfficer, CONFIG.Sounds.officer_shot)
                if TBMG_NotifyEvent then TBMG_NotifyEvent(attacker, "[MCPD] You ignored the officer's final warning and kept firing! 2 Stars!") end
                SetWantedLevel(attacker, 2, false)
            else
                -- First discharge right next to an officer -> yell "Final warning!" (NO stars yet, NO permanent baton!)
                w.closeGunWarnedUntil = now + 18.0
                w.closeGunGrace = now + 1.6
                local ang = (attacker:GetPos() - nearestOfficer:GetPos()):Angle()
                nearestOfficer:SetAngles(Angle(0, ang.y, 0))
                PlayOfficerVoice(nearestOfficer, CONFIG.Sounds.strike2_voice)
                if TBMG_NotifyEvent then TBMG_NotifyEvent(attacker, "[MCPD Officer] Final warning! Stop firing your weapon next to me!") end
            end
        end)
    end
end)

-- ============================================================================
-- SELF-DEFENSE HELPER + IMMEDIATE ZERO-HOSTILITY CITIZEN SPAWN GUARD + PROP-THROW TRACKER
-- ============================================================================

local function IsSelfDefenseAgainst(ply, civ)
    if not IsValid(ply) or not IsValid(civ) then return false end
    if civ.MCPD_AttackedPlayers and (civ.MCPD_AttackedPlayers[ply] or 0) >= CurTime() then
        return true
    end
    if civ.IsNPC and civ:IsNPC() then
        if civ:GetEnemy() == ply or civ:Disposition(ply) == D_HT then
            return true
        end
    end
    return false
end

--- Immediately neutralizes stock HL2 citizen-vs-metrocop hatred on frame 0 so spawning a civilian
--- NEVER causes a brief fake fight before relationships refresh!
hook.Add("OnEntityCreated", "MCPD_InstantCalmCitizenOnSpawn", function(ent)
    if not IsValid(ent) then return end
    if ent:GetClass() == "npc_citizen" then
        timer.Simple(0, function()
            if not IsValid(ent) or ent:Health() <= 0 then return end
            if MCPD_POLICE.IsCivilWarActive and MCPD_POLICE.IsCivilWarActive() then return end
            if ent.IsTBMGRPGGang or ent.IsMCPDUnit then return end
            if GetEntityStars(ent) >= 2 then return end
            for cop, _ in pairs(ActiveMCPD) do
                if IsValid(cop) and cop:Health() > 0 then
                    ent:AddEntityRelationship(cop, D_LI, 99)
                    cop:AddEntityRelationship(ent, D_LI, 99)
                    if ent:GetEnemy() == cop then ent:SetEnemy(NULL) end
                    if cop:GetEnemy() == ent then cop:SetEnemy(NULL) end
                end
            end
        end)
    end
end)

--- Triggers HL2 "Pick up that can!" Baton Beatdown (ZERO wanted stars!) when player throws an object at an officer.
--- Throws 1-5: Raises baton, chases player down, smacks 2-3 times, then gives up & yells "Move along!"
--- 6th throw (5 more times): Immediately pulls out a gun and gives 3 Stars!
local function HandlePropThrownAtOfficer(ply, officer, prop)
    if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() or ImprisonedPlayers[ply] then return end
    if not IsValid(officer) or officer:Health() <= 0 or not ActiveMCPD[officer] then return end
    local w = GetWantedState(ply)
    if not w or w.stars >= 2 then return end

    local now = CurTime()
    if now < (w.lastPropThrowReact or 0) + 1.4 then return end
    w.lastPropThrowReact = now

    if now > (w.propThrowDecay or 0) then
        w.propThrowCount = 0
    end
    w.propThrowCount = (w.propThrowCount or 0) + 1
    w.propThrowDecay = now + 90.0
    RecordCrime(ply, "tomfoolery", 1)

    local oState = ActiveMCPD[officer]

    if w.propThrowCount >= 6 then
        -- Threw objects 5 MORE times after the first -> Officer loses it, pulls gun & gives 3 Stars!
        w.propThrowCount = 0
        oState.batonBeatdown = nil
        SetMCPDWeapon(officer, oState, oState.info.combatWep or "weapon_mcpd_glock", true)
        PlayOfficerVoice(officer, CONFIG.Sounds.officer_shot)
        if TBMG_NotifyEvent then TBMG_NotifyEvent(ply, "[MCPD Officer] That's it! You're done! (3 Stars for repeated assault on an officer!)") end
        SetWantedLevel(ply, 3, false)
    else
        -- Throws 1-5: Raise baton, chase down & beat up 2-3 times WITHOUT wanted stars, then give up!
        if not oState.isJuggernaut and not oState.isSWAT and not oState.isUndercover then
            SetMCPDWeapon(officer, oState, "weapon_stunstick", false)
        end
        PlayOfficerVoice(officer, CONFIG.Sounds.strike1_voice)
        oState.batonBeatdown = {
            target   = ply,
            hitsLeft = math.random(2, 3),
            expire   = now + 11.0,
            nextHit  = now + 0.35,
        }
        officer:SetLastPosition(ply:GetPos())
        officer:SetSchedule(SCHED_FORCED_GO_RUN)
    end
end

local function MarkPropThrownByPlayer(ply, ent)
    if not IsValid(ply) or not ply:IsPlayer() or not IsValid(ent) then return end
    if ent:IsPlayer() or ent:IsNPC() then return end
    RecentThrownProps[ent] = {
        thrower = ply,
        expire  = CurTime() + 3.2,
        hitCops = {},
    }
end

hook.Add("PhysgunDrop",         "MCPD_TrackThrownProp_Phys",  MarkPropThrownByPlayer)
hook.Add("GravGunPunt",         "MCPD_TrackThrownProp_Punt",  MarkPropThrownByPlayer)
hook.Add("GravGunOnDropped",    "MCPD_TrackThrownProp_Grav",  MarkPropThrownByPlayer)
hook.Add("OnPlayerPhysicsDrop", "MCPD_TrackThrownProp_Use",   MarkPropThrownByPlayer)

--- Returns true ONLY for explosive/blast damage (used by Bulletproof MCPD Juggernaut!)
local function IsExplosiveDamage(dmginfo)
    if not dmginfo then return false end
    if dmginfo:IsExplosionDamage() or dmginfo:IsDamageType(DMG_BLAST) or dmginfo:IsDamageType(DMG_BLAST_SURFACE) then
        return true
    end
    local inf = dmginfo:GetInflictor()
    if IsValid(inf) then
        local cls = string.lower(inf:GetClass() or "")
        for _, kw in ipairs({ "rpg", "missile", "rocket", "grenade", "explos", "bomb", "satchel", "slam", "tripmine", "c4", "mortar" }) do
            if string.find(cls, kw, 1, true) then return true end
        end
    end
    return false
end

hook.Add("EntityTakeDamage", "MCPD_AntiCheapVehicleCrush", function(target, dmginfo)
    if not IsValid(target) or not target:IsPlayer() then return end
    local atk = dmginfo:GetAttacker()
    local inf = dmginfo:GetInflictor()
    local isMCPDVeh = (IsValid(atk) and (atk:GetClass() == "ent_mcpd_apc" or atk:GetClass() == "ent_mcpd_cruiser"))
        or (IsValid(inf) and (inf:GetClass() == "ent_mcpd_apc" or inf:GetClass() == "ent_mcpd_cruiser"))
    if isMCPDVeh and (dmginfo:IsDamageType(DMG_CRUSH) or dmginfo:IsDamageType(DMG_VEHICLE)) then
        -- Prevent instant cheap Source physics crush kills from MCPD APCs / Cruisers!
        dmginfo:SetDamage(math.min(dmginfo:GetDamage(), 14))
        local veh = (IsValid(inf) and (inf:GetClass() == "ent_mcpd_apc" or inf:GetClass() == "ent_mcpd_cruiser")) and inf or atk
        if IsValid(veh) then
            local away = (target:GetPos() - veh:GetPos())
            away.z = 0
            if away:LengthSqr() > 1 then away:Normalize() else away = Vector(1, 0, 0) end
            target:SetVelocity(away * 220 + Vector(0, 0, 140))
        end
    end
end)

--- Strictly resolves who ACTUALLY caused damage or a kill!
--- NEVER blames a Player for an NPC's kill, an NPC's projectile/explosion, a player-spawned
--- NPC/NextBot/custom creature, or a physics prop knocked into an officer by an NPC!
local PLAYER_PROJECTILE_CLASSES = {
    rpg_missile       = true,
    grenade_ar2       = true,
    npc_grenade_frag  = true,
    crossbow_bolt     = true,
    prop_combine_ball = true,
    npc_satchel       = true,
    npc_tripmine      = true,
    env_explosion     = true,
}

local function ResolveTrueCriminalAttacker(attacker, inflictor, dmginfo)
    local inf = IsValid(inflictor) and inflictor or (dmginfo and dmginfo:GetInflictor() or NULL)

    -- 1. If inflictor itself is an NPC, NextBot, or owned by an NPC/NextBot -> ALWAYS blame that NPC, NEVER a Player!
    if IsValid(inf) then
        if inf:IsNPC() or inf:IsNextBot() then
            return inf
        end
        if inf.BG_BullseyeOwner and IsValid(inf.BG_BullseyeOwner) then
            return IsValid(inf.BG_BullseyeOwner.Bullseye) and inf.BG_BullseyeOwner.Bullseye or inf.BG_BullseyeOwner
        end
        if IsValid(inf.Bullseye) then
            return inf.Bullseye
        end
        local infOwner = inf.GetOwner and inf:GetOwner() or NULL
        if IsValid(infOwner) and (infOwner:IsNPC() or infOwner:IsNextBot()) then
            return infOwner
        end
    end

    -- 2. If attacker is an NPC or NextBot -> blame that exact NPC/NextBot!
    if IsValid(attacker) then
        if attacker:IsNPC() or attacker:IsNextBot() then
            return attacker
        end
        if attacker.BG_BullseyeOwner and IsValid(attacker.BG_BullseyeOwner) then
            return IsValid(attacker.BG_BullseyeOwner.Bullseye) and attacker.BG_BullseyeOwner.Bullseye or attacker.BG_BullseyeOwner
        end
        if IsValid(attacker.Bullseye) then
            return attacker.Bullseye
        end
        if not attacker:IsPlayer() and not attacker:IsWorld() then
            local attOwner = attacker.GetOwner and attacker:GetOwner() or NULL
            if IsValid(attOwner) and (attOwner:IsNPC() or attOwner:IsNextBot()) then
                return attOwner
            end
            -- an ambient car nobody is driving (traffic) is nobody's crime: never the car, never a player
            if TBMG_RIOT and TBMG_RIOT.TrafficClasses and TBMG_RIOT.TrafficClasses[attacker:GetClass()] and not IsValid(attacker.PlayerDriver) then
                return NULL
            end
            -- If attacker is a vehicle, ONLY blame a player who is actively driving it right now!
            if attacker:IsVehicle() or IsValid(attacker.PlayerDriver) then
                local drv = MCPD_POLICE.GetVehicleDriverPlayer and MCPD_POLICE.GetVehicleDriverPlayer(attacker) or attacker.PlayerDriver
                if IsValid(drv) and drv:IsPlayer() and drv:Alive() then
                    return drv
                end
                return NULL
            end
            -- Never resolve GetCreator()/CPPIGetOwner() to a Player!
            return attacker
        end
    end

    -- 3. Strict Player guard: verify the Player genuinely caused this damage (NOT a spawned NPC, prop bumped by an NPC, or NPC explosion!)
    if IsValid(attacker) and attacker:IsPlayer() then
        if IsValid(inf) and inf ~= attacker then
            local infCls = inf:GetClass()
            -- Physics prop / ragdoll: ONLY blame player if they genuinely threw it recently (RecentThrownProps)!
            if infCls == "prop_physics" or infCls == "prop_physics_multiplayer" or infCls == "prop_ragdoll" or infCls == "prop_dynamic" then
                if RecentThrownProps[inf] and RecentThrownProps[inf].thrower == attacker then
                    return attacker
                end
                return NULL
            end
            -- Vehicle: ONLY blame player if they are actually driving it right now!
            if inf:IsVehicle() or inf.PlayerDriver ~= nil then
                local drv = MCPD_POLICE.GetVehicleDriverPlayer and MCPD_POLICE.GetVehicleDriverPlayer(inf) or inf.PlayerDriver
                if drv == attacker then
                    return attacker
                end
                return NULL
            end
            -- Player weapon or genuine player-owned projectile -> legitimate player attack!
            if inf:IsWeapon() then
                local wepOwner = inf:GetOwner()
                if IsValid(wepOwner) and wepOwner ~= attacker then
                    return (wepOwner:IsNPC() or wepOwner:IsNextBot()) and wepOwner or NULL
                end
                return attacker
            end
            if PLAYER_PROJECTILE_CLASSES[infCls] then
                local pOwner = inf:GetOwner()
                if IsValid(pOwner) and pOwner ~= attacker then
                    return (pOwner:IsNPC() or pOwner:IsNextBot()) and pOwner or NULL
                end
                return attacker
            end
            -- Unknown custom entity/turret/creature spawned by player -> NEVER blame the player!
            return NULL
        end
        return attacker
    end

    return NULL
end
MCPD_POLICE.ResolveTrueCriminalAttacker = ResolveTrueCriminalAttacker

hook.Add("EntityTakeDamage", "MCPD_OfficerDamaged", function(target, dmginfo)
    if not next(ActiveMCPD) or not IsValid(target) then return end

    local rawAttacker = dmginfo:GetAttacker()
    local rawInf      = dmginfo:GetInflictor()
    local attacker    = ResolveTrueCriminalAttacker(rawAttacker, rawInf, dmginfo)
    if not IsValid(attacker) then return end

    -- Self-Defense Recording: whenever ANY civilian/NPC attacks a Player, allow legal self-defense against them!
    if target:IsPlayer() and attacker:IsNPC() and not attacker.IsMCPDUnit and not attacker.IsMCPDMilitary then
        attacker.MCPD_AttackedPlayers = attacker.MCPD_AttackedPlayers or {}
        attacker.MCPD_AttackedPlayers[target] = CurTime() + 90.0
    end

    -- Shooting an innocent civilian (`npc_citizen`): IGNORED if legal SELF-DEFENSE, if target is WANTED/CRIMINAL,
    -- OR if attacker is an ON-DUTY MCPD officer (on-duty fire is governed exclusively by MCPD ROE rules!).
    -- Also skip Undercover MCPD Officers (they use `npc_citizen` class!)
    if target:GetClass() == "npc_citizen" and not target.IsMCPDUnit and target.TBMGCivType ~= "sketchy_snitch"
        and not target.IsTBMGRPGGang and not target.IsSketchyGunDealer and not target.IsTBMGCriminal and not target.IsFleeingChaseSuspect
        and not target.MCPD_LethalForceAuthorized and not target.MCPD_RandomWantedSpawn and not target.MCPD_HostileTrapCriminal
        and (target:GetNWInt("MCPD_WantedStars", 0) <= 0)
        and attacker:IsPlayer() and attacker:Alive() and not ImprisonedPlayers[attacker]
        and not attacker:GetNWBool("MCPD_PlayerOnDuty", false)
        and not IsSelfDefenseAgainst(attacker, target)
    then
        local now = CurTime()
        local wCiv = GetWantedState(attacker)
        if wCiv and (now - (wCiv.lastCivHarassCrime or 0)) > 8.0 then
            wCiv.lastCivHarassCrime = now
            RecordCrime(attacker, "civHarass", 1)
        end
        if now >= (attacker.MCPD_NextCivCheck or 0) then
            attacker.MCPD_NextCivCheck = now + 2.5
            if math.random() < 0.35 then
                local pos = target:GetPos()
                local nearestCop, nearestD2 = nil, 1500 * 1500
                for npc, _ in pairs(ActiveMCPD) do
                    if IsValid(npc) and npc:Health() > 0 then
                        local d2 = npc:GetPos():DistToSqr(pos)
                        if d2 < nearestD2 then
                            nearestD2 = d2
                            nearestCop = npc
                        end
                    end
                end
                if IsValid(nearestCop) then
                    local w = GetWantedState(attacker)
                    if w and w.stars < 2 and not w.surrenderOpen then
                        nearestCop:SetLastPosition(attacker:GetPos())
                        nearestCop:SetSchedule(SCHED_FORCED_GO_RUN)
                        w.offense = "civ_harass"
                        w.strikes = 2 -- Immediately issues the 5-hour Harassing an Innocent Civilian citation!
                        ApplyOfficerStrike(attacker, nearestCop, "civ_harass")
                    end
                end
            end
        end
        return
    end

    -- SWAT Assault Rifle punch (fair 1.15x damage paired with wide spray aim)
    if attacker.IsMCPDSWAT and dmginfo:IsBulletDamage() then
        local sw = attacker.GetActiveWeapon and attacker:GetActiveWeapon() or NULL
        if IsValid(sw) and sw:GetClass() == "weapon_mcpd_rifle" then
            dmginfo:ScaleDamage(CONFIG.SwatRifleDamageMult or 1.15)
        end
    end

    -- Strictly block any friendly fire between MCPD officers and Custom Combine Military!
    if (target.IsMCPDUnit or target.IsMCPDMilitary or target.MCPD_IsPrisonGuard)
        and (attacker.IsMCPDUnit or attacker.IsMCPDMilitary or attacker.MCPD_Owner or attacker.MCPD_IsPrisonGuard)
    then
        if target:IsNPC() and attacker:IsNPC() then
            target:AddEntityRelationship(attacker, D_LI, 99)
            attacker:AddEntityRelationship(target, D_LI, 99)
        end
        dmginfo:SetDamage(0)
        return true
    end

    -- MCPD ranks, SWAT, Juggernauts, Area Guards, Prison Guards and Military (never stock metrocops)
    if not IsAnyPoliceOfficer(target) then return end
    MCPD_PoliceForceGraceUntil = CurTime() + 45.0
    SetGlobalBool("MCPD_PoliceForceGrace", true)

    -- Thrown physics prop hitting a calm MCPD Officer -> non-wanted Baton Beatdown (NOT instant 2* shooting)!
    -- ONLY blames a Player if the prop is genuinely tracked in RecentThrownProps (NEVER when an NPC knocks a prop!)
    local inf = dmginfo:GetInflictor()
    local isPropHit = dmginfo:IsDamageType(DMG_CRUSH) or (IsValid(inf) and (inf:GetClass() == "prop_physics" or inf:GetClass() == "prop_physics_multiplayer" or inf:GetClass() == "prop_ragdoll"))
    if isPropHit then
        local thrower = (IsValid(inf) and RecentThrownProps[inf] and RecentThrownProps[inf].thrower) or nil
        if IsValid(thrower) and thrower:IsPlayer() and not thrower:GetNWBool("MCPD_PlayerOnDuty", false) then
            local wt = GetWantedState(thrower)
            if wt and wt.stars < 2 then
                HandlePropThrownAtOfficer(thrower, target, inf)
                dmginfo:SetDamage(0)
                return true
            end
        elseif attacker:IsPlayer() then
            -- Random physics crush not thrown by player (or on-duty officer) -> do NOT falsely trigger civilian beatdown!
            return
        end
    end

    -- On-duty MCPD players are handled exclusively by MCPD ROE (friendly-fire warnings + instant firing on officer kill)!
    local isOnDutyPlyAttacker = attacker:IsPlayer() and attacker:GetNWBool("MCPD_PlayerOnDuty", false)
    if (not isOnDutyPlyAttacker) and (attacker:IsPlayer() or attacker:IsNPC() or attacker:IsNextBot()) then
        local w = GetWantedState(attacker)
        if attacker:IsPlayer() then
            local nowDmg = CurTime()
            w.lastShotAtMcpd = nowDmg
            if dmginfo:IsBulletDamage() then
                if nowDmg >= (w.lastFireAtCopTime or 0) + 0.55 then
                    w.lastFireAtCopTime = nowDmg
                    RecordCrime(attacker, "firingAtOfficer", 1)
                end
            elseif (nowDmg - (w.lastAssaultCrime or 0)) > 12.0 then
                w.lastAssaultCrime = nowDmg
                RecordCrime(attacker, "assaultCop", 1)
            end
            if w.swatStandoffActive then
                BreakSwatStandoff(attacker, "shot_back")
            end
        end
        w.surrenderOpen = false
        local targetStars = math.max(w.stars, 2)
        if not target.IsMCPDJuggernaut then
            PlayOfficerVoice(target, CONFIG.Sounds.officer_shot)
        end
        SetWantedLevel(attacker, targetStars, false)
    end

    -- MCPD Juggernauts are killable (200 HP) — play metallic spark feedback on bullet hits without blocking damage!
    if target.IsMCPDJuggernaut and dmginfo:IsBulletDamage() then
        local hitPos = dmginfo:GetDamagePosition()
        if not hitPos or hitPos:LengthSqr() < 1 then hitPos = target:WorldSpaceCenter() end
        local ed = EffectData()
        ed:SetOrigin(hitPos)
        ed:SetNormal(VectorRand())
        util.Effect("MetalSpark", ed, true, true)
    end
end)

-- ============================================================================
-- MCPD, SWAT, & JUGGERNAUT DEATH LOOT DROPS
-- Full Medkits (`item_healthkit`, NO tiny vials!), Usable Armor Batteries
-- (`item_battery`), Juggernaut 5+ Batteries, & Full 9mm Ammo Boxes!
-- ============================================================================

local function DropMCPDPickup(entClass, origin)
    local item = ents.Create(entClass)
    if not IsValid(item) then return NULL end
    local offset = Vector(math.Rand(-24, 24), math.Rand(-24, 24), 22)
    item:SetPos(origin + offset)
    item:SetAngles(Angle(0, math.random(0, 360), 0))
    item:Spawn()
    item:Activate()
    item.MCPD_LootDrop = true

    local phys = item:GetPhysicsObject()
    if IsValid(phys) then
        phys:Wake()
        phys:SetVelocity(Vector(math.Rand(-95, 95), math.Rand(-95, 95), math.Rand(75, 135)))
    end

    local life = (CONFIG.DeathDrops and CONFIG.DeathDrops.DespawnSeconds) or 90.0
    timer.Simple(life, function()
        if IsValid(item) then item:Remove() end
    end)
    return item
end

local function SpawnMCPDDeathDrops(victimPos, isJugg, isSWAT)
    local drops = CONFIG.DeathDrops or {}

    if isJugg then
        -- Juggernaut: GUARANTEED 5 usable armor batteries every time + 50% bonus of 2 or 5 more + Full Medkit!
        local baseBat = drops.JuggBaseBatteries or 5
        local bonusBat = 0
        if math.random() < (drops.JuggBonusChance or 0.50) then
            bonusBat = (math.random() < 0.50) and 2 or 5
        end
        for _ = 1, (baseBat + bonusBat) do
            DropMCPDPickup("item_battery", victimPos)
        end
        DropMCPDPickup("item_healthkit", victimPos)

    elseif isSWAT then
        -- MCPD SWAT: Full Medkit + 2 Usable Armor Batteries + Full 9mm Ammo Box + 50% Rifle/SMG Ammo Box!
        DropMCPDPickup("item_healthkit", victimPos)
        for _ = 1, (drops.SwatBatteries or 2) do
            DropMCPDPickup("item_battery", victimPos)
        end
        DropMCPDPickup("item_ammo_pistol_large", victimPos)
        if math.random() < 0.50 then
            DropMCPDPickup("item_ammo_smg1_large", victimPos)
        end

    else
        -- Regular MCPD Officer / Corporal / Sergeant:
        -- 1x Full Medkit (NEVER tiny health vial!) + 1x Usable Armor Battery (rare 30% chance for 2nd)
        -- + 50% chance for a full large 9mm ammo box from their pocket!
        DropMCPDPickup("item_healthkit", victimPos)
        DropMCPDPickup("item_battery", victimPos)
        if math.random() < (drops.OfficerSecondBatChance or 0.30) then
            DropMCPDPickup("item_battery", victimPos)
        end
        if math.random() < (drops.OfficerAmmoBoxChance or 0.50) then
            DropMCPDPickup("item_ammo_pistol_large", victimPos)
        end
    end
end

-- Suppress stock HL2 Metrocop tiny `item_healthvial` drops so ONLY our full `item_healthkit` drops!
hook.Add("OnEntityCreated", "MCPD_SuppressTinyHealthVials", function(ent)
    if not IsValid(ent) or ent:GetClass() ~= "item_healthvial" then return end
    if #RecentDeadMCPD == 0 then return end
    timer.Simple(0, function()
        if not IsValid(ent) or ent.MCPD_LootDrop then return end
        local now = CurTime()
        local pos = ent:GetPos()
        for i = #RecentDeadMCPD, 1, -1 do
            local rec = RecentDeadMCPD[i]
            if now > rec.expire then
                table.remove(RecentDeadMCPD, i)
            elseif pos:DistToSqr(rec.pos) <= (88 * 88) then
                ent:Remove()
                return
            end
        end
    end)
end)

hook.Add("OnNPCKilled", "MCPD_OfficerKilledEscalation", function(victim, rawAttacker, inflictor)
    if not IsValid(victim) then return end

    -- Strictly resolve who ACTUALLY killed the victim (NEVER blame a Player for an NPC's kill!)
    local attacker = ResolveTrueCriminalAttacker(rawAttacker, inflictor, nil)

    if DeployedManhacks[victim] then
        local owner = DeployedManhacks[victim]
        DeployedManhacks[victim] = nil
        if IsValid(owner) and ActiveMCPD[owner] then ActiveMCPD[owner].activeManhack = nil end
    end

    local killedWantedStars = (EntityWanted[victim] and EntityWanted[victim].stars) or victim:GetNWInt("MCPD_WantedStars", 0) or 0
    if EntityWanted[victim] then
        victim:SetNWInt("MCPD_WantedStars", 0)
        victim:SetNWBool("MCPD_WantedFlashing", false)
        EntityWanted[victim] = nil
    end

    -- On-Duty MCPD Officer duty bounty bonus for neutralizing wanted NPCs/Criminals!
    if IsValid(attacker) and attacker:IsPlayer() and attacker:GetNWBool("MCPD_PlayerOnDuty", false) then
        if not victim.IsMCPDUnit and not victim.IsMCPDMilitary and not victim.MCPD_IsPrisonGuard then
            if killedWantedStars >= 1 or victim.IsTBMGCriminal or victim.IsTBMGRPGGang or victim.IsFleeingChaseSuspect then
                local pay = math.Clamp(math.max(1, killedWantedStars) * 250, 250, 1500)
                MCPD_POLICE.AddPlayerCash(attacker, pay)
                if TBMG_NotifyMoney then
                    TBMG_NotifyMoney(attacker, "[MCPD Duty Bonus] Neutralized wanted suspect! +$" .. string.Comma(pay))
                end
            end
        end
    end

    -- Hitman Witness Rule + SELF-DEFENSE LAW:
    -- Killing an innocent civilian ONLY gets a Player wanted if an MCPD officer SEES it AND it was NOT self-defense!
    -- If a non-police NPC murders an innocent civilian in front of an officer, THAT NPC gets 2 Stars (never the Player!).
    if victim:GetClass() == "npc_citizen" and not victim.IsMCPDUnit and not victim.IsTBMGRPGGang and not victim.IsSketchyGunDealer and not victim.IsTBMGCriminal and not victim.IsFleeingChaseSuspect and IsValid(attacker) and not IsAnyPoliceOfficer(attacker) then
        if attacker:IsPlayer() then
            if not attacker:Alive() or ImprisonedPlayers[attacker] or attacker:GetNWBool("MCPD_PlayerOnDuty", false) then return end
            if IsSelfDefenseAgainst(attacker, victim) then
                return -- Legal self-defense: officers do NOT care!
            end
        elseif not (attacker:IsNPC() or attacker:IsNextBot()) then
            return
        elseif attacker:IsNPC() and attacker:Health() <= 0 then
            return
        end

        local sawKill = false
        local vPos = victim:GetPos()
        for npc, _ in pairs(ActiveMCPD) do
            if IsValid(npc) and npc:Health() > 0 and npc:GetPos():DistToSqr(vPos) <= (1150 * 1150) then
                if npc:Visible(victim) or npc:Visible(attacker) then
                    sawKill = true
                    PlayOfficerVoice(npc, CONFIG.Sounds.officer_shot)
                    break
                end
            end
        end
        local w = GetWantedState(attacker)
        if sawKill then
            if attacker:IsPlayer() then
                RecordCrime(attacker, "civKills", 1)
                local civK = (w and w.crimes and w.crimes.civKills) or 1
                local targetCivStars = 2 -- Instant 2 stars for killing a civilian in front of an officer!
                if civK >= 10 then
                    targetCivStars = 5
                elseif civK >= 6 then
                    targetCivStars = 4
                elseif civK >= 3 then
                    targetCivStars = 3
                end
                SetWantedLevel(attacker, math.max(w.stars, targetCivStars), false)
            else
                SetWantedLevel(attacker, math.max(w.stars or 0, 2), false)
            end
        elseif attacker:IsPlayer() and w and (w.stars or 0) >= 1 then
            -- Already wanted -> still log Civilian Murder on their rap sheet!
            RecordCrime(attacker, "civKills", 1)
        end
        return
    end

    local officerState = ActiveMCPD[victim]
    local wasOfficer   = officerState ~= nil
    local wasMilitary  = ActiveMilitarySoldiers[victim] ~= nil
    local wasAnyPolice = wasOfficer or wasMilitary or IsAnyPoliceOfficer(victim)
    if not wasAnyPolice then return end

    local victimPos = victim:GetPos()
    local wasJugg   = victim.IsMCPDJuggernaut == true or (officerState and officerState.isJuggernaut == true)
    local wasSWAT   = victim.IsMCPDSWAT == true or (officerState and officerState.isSWAT == true)

    if wasOfficer then
        if TBMG_SYNC then TBMG_SYNC.SetFlag(victim, TBMG_SYNC.F_MCPD_DEAD, true) end
        ActiveMCPD[victim] = nil

        -- Suppress tiny stock health vials & spawn full MCPD / SWAT / Juggernaut drops!
        RecentDeadMCPD[#RecentDeadMCPD + 1] = { pos = victimPos, expire = CurTime() + 0.4 }
        SpawnMCPDDeathDrops(victimPos, wasJugg, wasSWAT)
    end
    if wasMilitary then
        ActiveMilitarySoldiers[victim] = nil
    end

    -- Killing ANY police officer (even the FINAL officer sitting around!) ALWAYS counts as a serious crime
    -- and keeps the wanted level & dispatch grace window active so backup responds!
    local validKiller = IsValid(attacker) and (attacker:IsPlayer() or attacker:IsNPC() or attacker:IsNextBot()) and not IsAnyPoliceOfficer(attacker)
    if validKiller then
        MCPD_PoliceForceGraceUntil = CurTime() + 45.0
        SetGlobalBool("MCPD_PoliceForceGrace", true)
    end

    if not HasAnyActivePoliceForce() then
        for ent, w in pairs(EntityWanted) do
            if IsValid(ent) and w.stars > 0 then SetWantedLevel(ent, 0) end
        end
        return
    end

    if wasOfficer or wasAnyPolice then
        for npc, _ in pairs(ActiveMCPD) do
            if IsValid(npc) and npc:Health() > 0 and npc:GetPos():DistToSqr(victimPos) <= (900 * 900) then
                PlayOfficerVoice(npc, CONFIG.Sounds.officer_down)
                break
            end
        end
    end

    if validKiller then
        local w = GetWantedState(attacker)
        w.kills = (w.kills or 0) + 1
        if attacker:IsPlayer() then
            RecordCrime(attacker, "officerKills", 1)
        end

        local newStars = math.max(w.stars, 2)
        if attacker:IsPlayer() and w.kills >= (CONFIG.KillsFor8Stars or 30) then
            newStars = 8
        elseif attacker:IsPlayer() and w.kills >= (CONFIG.KillsFor7Stars or 20) then
            newStars = math.max(newStars, 7)
        elseif attacker:IsPlayer() and w.kills >= (CONFIG.KillsFor6Stars or 12) then
            newStars = math.max(newStars, 6)
        elseif w.kills >= CONFIG.KillsFor5Stars then
            newStars = math.max(newStars, 5)
        elseif w.kills >= CONFIG.KillsFor4Stars then
            newStars = math.max(newStars, 4)
        elseif w.kills >= CONFIG.KillsFor3Stars then
            newStars = math.max(newStars, 3)
        end

        SetWantedLevel(attacker, newStars, false)

        -- If the player just killed the LAST officer on the map, dispatch backup (cop car ONLY if driving or left original area + within limiter; otherwise foot officer!)
        if attacker:IsPlayer() and attacker:Alive() and CountActiveMCPD() == 0 then
            local cvReinf = GetConVar("mcpd_reinforcements")
            if (not cvReinf) or cvReinf:GetBool() then
                local allowVeh, vehReason = MCPD_POLICE.ShouldDispatchPoliceVehicles(attacker, w)
                local sp, sy = nil, nil
                if allowVeh and MCPD_POLICE.CanSpawnVehicleType("cop_car") then
                    sp, sy = FindVehicleSpawnPos(attacker, 850, 1750, true)
                end
                if sp then
                    local cr = ents.Create("ent_mcpd_cruiser")
                    if IsValid(cr) then
                        local variants = { "cruiser", "crown_vic", "foot_explorer", "interceptor" }
                        cr.InitialVariant      = variants[math.random(1, #variants)]
                        cr.MCPD_AutoDispatched = true
                        cr:SetPos(sp + Vector(0, 0, 24))
                        cr:SetAngles(Angle(0, (sy or (attacker:GetPos() - sp):Angle().y) - 90, 0))
                        cr:Spawn()
                        cr:Activate()
                        cr:SetPursuitTarget(attacker)
                        if vehReason == "area_response" and w then
                            w.areaBackupVehicles = w.areaBackupVehicles or {}
                            w.areaBackupVehicles[#w.areaBackupVehicles + 1] = cr
                        end
                    end
                else
                    local footPos = FindReinforcementSpawnPos(attacker)
                    if footPos then
                        MCPD_POLICE.SpawnArmedOfficerAt(footPos, math.random(1, 3), attacker)
                    end
                end
            end
        end
    end
end)

-- ============================================================================
-- MASTER WANTED, ANNOYANCE, & PRISON SENTENCE LOOP (NO ESCORT CLUMPING!)
-- ============================================================================

local function UpdateWantedAndPrison(now)
    -- 1. Tick Imprisoned Players (sentence countdown + cell confinement!)
    for ply, pData in pairs(ImprisonedPlayers) do
        if not IsValid(ply) or not ply:Alive() then
            ReleaseFromPrison(ply, false)
            continue
        end
        if now >= (pData.releaseTime or 0) then
            if TBMG_NotifyEvent then TBMG_NotifyEvent(ply, "[MCPD Prison] Your sentence is complete! You have been released.") end
            ReleaseFromPrison(ply, false)
            continue
        end
        if ply:GetMoveType() == MOVETYPE_NOCLIP then
            ply:SetMoveType(MOVETYPE_WALK)
        end
        local c = pData.cellOrigin
        local p = ply:GetPos()
        if math.abs(p.x - c.x) > 105 or math.abs(p.y - c.y) > 105 or p.z < c.z - 25 or p.z > c.z + 155 then
            ply:SetPos(c + Vector(0, 0, 10))
        end
    end

    -- 2. Strict Zero-MCPD Guard (counts on-foot MCPD + active Cruisers, APCs, Choppers, Metrocops, & dispatch grace!)
    SetGlobalBool("MCPD_PoliceForceGrace", now < (MCPD_PoliceForceGraceUntil or 0))
    if not HasAnyActivePoliceForce() then
        for ent, w in pairs(EntityWanted) do
            if IsValid(ent) then
                if ent:IsPlayer() then ClearPullOverState(ent) end
                if w.stars > 0 then SetWantedLevel(ent, 0) end
            end
        end
        return
    end

    for _, ply in ipairs(player.GetAll()) do
        if IsValid(ply) and ply:Alive() then GetWantedState(ply) end
    end

    local isCivilWar = MCPD_POLICE.IsCivilWarActive and MCPD_POLICE.IsCivilWarActive() or false

    for ent, w in pairs(EntityWanted) do
        local isCustomWanted = IsValid(ent) and (not ent:IsPlayer() and not ent:IsNPC()) and ent._MCPD_CustomWanted == true
        local alive = IsValid(ent) and (
            (ent:IsPlayer() and ent:Alive())
            or (ent:IsNPC() and ent:Health() > 0)
            or (isCustomWanted and not ent.IsDead and (ent:GetMaxHealth() <= 0 or ent:Health() > 0))
        )
        if not alive then
            if IsValid(ent) and IsValid(ent._MCPD_WantedBullseye) then
                ent._MCPD_WantedBullseye:Remove()
                ent._MCPD_WantedBullseye = nil
            end
            if IsValid(ent) and not ent:IsPlayer() then
                ent:SetNWInt("MCPD_WantedStars", 0)
                ent:SetNWBool("MCPD_WantedFlashing", false)
                ent._MCPD_CustomWanted = nil
            end
            if not IsValid(ent) or not ent:IsPlayer() then EntityWanted[ent] = nil end
            continue
        end
        if isCivilWar and (w.stars or 0) > 4 then
            SetWantedLevel(ent, 4, false, "", true, false, true)
            continue
        end
        if ent:IsPlayer() and (ImprisonedPlayers[ent] or (TBMG_IgnorePlayers and TBMG_IgnorePlayers())) then continue end

        local pos = ent:GetPos()
        local nearestOfficer, nearestDist = nil, math.huge
        local anySees = false

        for npc, _ in pairs(ActiveMCPD) do
            if IsValid(npc) and npc:Health() > 0 then
                local d = npc:GetPos():Distance(pos)
                if d < nearestDist then
                    nearestDist = d
                    nearestOfficer = npc
                end
                local hiddenInBush = ent:IsPlayer() and ent:GetNWBool("TBMG_HiddenInBush", false)
                    and not (ent.TBMG_BushExposedBy and ent.TBMG_BushExposedBy[npc])
                if (not hiddenInBush) and d <= 1800 and npc:Visible(ent) then anySees = true end
            end
        end

        -- MCPD Cruisers, APCs, Choppers, & Hijacked Police Cars count as full police officers for visual pursuit tracking!
        if not anySees then
            local hiddenInBush = ent:IsPlayer() and ent:GetNWBool("TBMG_HiddenInBush", false)
            if not hiddenInBush then
                local eyeTarget = ent:WorldSpaceCenter()
                local function CheckPoliceVehicleLOS(veh, maxRange)
                    if not IsValid(veh) then return false end
                    if veh:GetPos():DistToSqr(pos) > (maxRange * maxRange) then return false end
                    local tr = util.TraceLine({
                        start  = veh:GetPos() + Vector(0, 0, 68),
                        endpos = eyeTarget,
                        filter = { veh, ent, ent:IsPlayer() and ent:GetVehicle() or NULL },
                        mask   = MASK_SOLID_BRUSHONLY,
                    })
                    return not tr.Hit
                end

                for _, cr in ipairs(ents.FindByClass("ent_mcpd_cruiser")) do
                    if IsValid(cr) and not cr.Dismounted and not IsValid(cr.PlayerDriver) and CheckPoliceVehicleLOS(cr, 2500) then
                        anySees = true
                        break
                    end
                end
                if not anySees then
                    for _, sv in ipairs(ents.FindByClass("ent_mcpd_swat_van")) do
                        if IsValid(sv) and not sv.Dismounted and not IsValid(sv.PlayerDriver) and CheckPoliceVehicleLOS(sv, 2500) then
                            anySees = true
                            break
                        end
                    end
                end
                if not anySees then
                    for _, apc in ipairs(ents.FindByClass("ent_mcpd_apc")) do
                        if IsValid(apc) and not apc.IsDead and CheckPoliceVehicleLOS(apc, 2600) then
                            anySees = true
                            break
                        end
                    end
                end
                if not anySees then
                    for _, ch in ipairs(ents.FindByClass("ent_mcpd_chopper")) do
                        if IsValid(ch) and not ch.IsDead and CheckPoliceVehicleLOS(ch, 3400) then
                            anySees = true
                            break
                        end
                    end
                end
                if not anySees then
                    for hVeh, _ in pairs(HijackedVehicles) do
                        if IsValid(hVeh) and CheckPoliceVehicleLOS(hVeh, 2500) then
                            anySees = true
                            break
                        end
                    end
                end
            end
        end

        -- 0 Stars: Strike decay, GTA 6-Style After Searches, annoyance check, AND Random Speeding Traffic Stops
        if w.stars == 0 then
            if ent:IsPlayer() then
                -- GTA 6-Style "After Searches": after losing your wanted stars, police actively patrol
                -- and look for you; getting recognized re-ignites your wanted level!
                if (w.afterSearchUntil or 0) > 0 then
                    if not IsAfterSearchesEnabled() or not HasAnyActivePoliceForce() then
                        ClearAfterSearchState(ent, w)
                    elseif now >= w.afterSearchUntil then
                        ClearAfterSearchState(ent, w)
                        if TBMG_NotifyEvent then
                            TBMG_NotifyEvent(ent, "[MCPD] Police called off the search — you are completely clear!")
                        end
                    else
                        -- Keep nearby calm officers actively patrolling/sweeping around last known area!
                        if now >= (w.afterSearchNextSweep or 0) then
                            w.afterSearchNextSweep = now + 3.5
                            local searchOrigin = w.afterSearchLastPos or pos
                            for npc, st in pairs(ActiveMCPD) do
                                if IsValid(npc) and npc:Health() > 0 and not st.tactical and not IsValid(npc:GetEnemy()) then
                                    if npc:GetPos():DistToSqr(searchOrigin) <= (2400 * 2400) then
                                        local ang = math.Rand(0, math.pi * 2)
                                        local rad = math.Rand(140, 620)
                                        local sweepPt = searchOrigin + Vector(math.cos(ang) * rad, math.sin(ang) * rad, 0)
                                        npc:SetLastPosition(sweepPt)
                                        npc:SetSchedule(SCHED_FORCED_GO)
                                    end
                                end
                            end
                        end

                        -- Recognition check: if hiding in a Normal Bush, searching cops walk right past!
                        local hiddenInBush = ent:GetNWBool("TBMG_HiddenInBush", false)
                        local spottedByCop = nil
                        local closeSpot    = false
                        if not hiddenInBush then
                            for npc, _ in pairs(ActiveMCPD) do
                                if IsValid(npc) and npc:Health() > 0 then
                                    local d2 = npc:GetPos():DistToSqr(pos)
                                    if d2 <= (740 * 740) and npc:Visible(ent) then
                                        local toPly = (pos - npc:GetPos())
                                        toPly.z = 0
                                        local dist = toPly:Length()
                                        local facing = (dist < 240) or (dist > 1 and npc:GetForward():Dot(toPly / dist) > 0.15)
                                        if facing then
                                            spottedByCop = npc
                                            if dist < 240 then closeSpot = true end
                                            break
                                        end
                                    end
                                end
                            end
                            -- Also check patrolling MCPD cruisers within recognition range!
                            if not spottedByCop then
                                for _, cr in ipairs(ents.FindByClass("ent_mcpd_cruiser")) do
                                    if IsValid(cr) and not cr.Dismounted and not IsValid(cr.PlayerDriver) then
                                        local d2 = cr:GetPos():DistToSqr(pos)
                                        if d2 <= (820 * 820) then
                                            local tr = util.TraceLine({
                                                start  = cr:GetPos() + Vector(0, 0, 68),
                                                endpos = ent:EyePos(),
                                                filter = { cr, ent, ent:GetVehicle() or NULL },
                                                mask   = MASK_SOLID_BRUSHONLY,
                                            })
                                            if not tr.Hit then
                                                spottedByCop = cr
                                                if d2 <= (320 * 320) then closeSpot = true end
                                                break
                                            end
                                        end
                                    end
                                end
                            end
                        end

                        if spottedByCop then
                            w.afterSearchSpotted = (w.afterSearchSpotted or 0) + (closeSpot and 1.0 or 0.5)
                            w.afterSearchLastPos = pos
                            if w.afterSearchSpotted >= 1.0 then
                                local prevSt = w.afterSearchPrevStars or 2
                                local resumeStars = (prevSt <= 1) and 1 or math.Clamp(math.max(2, prevSt - 1), 1, GetMaxWantedStars())
                                ClearAfterSearchState(ent, w)
                                if IsValid(spottedByCop) and spottedByCop:IsNPC() then
                                    PlayOfficerVoice(spottedByCop, CONFIG.Sounds.looking_trouble)
                                end
                                SetWantedLevel(ent, resumeStars, false, "MCPD: Suspect recognized during After Search! Pursuit resumed!", false)
                                if TBMG_NotifyEvent then
                                    TBMG_NotifyEvent(ent, "[MCPD] A patrolling officer spotted you during the After Search! Pursuit resumed (" .. resumeStars .. "★)!")
                                end
                                continue
                            end
                        else
                            w.afterSearchSpotted = math.max(0, (w.afterSearchSpotted or 0) - 0.35)
                        end
                    end
                end

                if ent:GetNWBool("MCPD_PlayerOnDuty", false) then
                    w.strikes    = 0
                    w.whacks = nil
                    w.bugSeconds = 0
                    if w.pullOverActive then ClearPullOverState(ent) end
                    continue
                end

                if (w.strikes or 0) > 0 and (now - (w.lastStrikeTime or 0)) >= (CONFIG.StrikeDecaySeconds or 28.0) then
                    w.strikes = 0
                end

                if IsValid(nearestOfficer) and nearestDist <= (CONFIG.BugBumpRadius or 54) and now >= (w.graceUntil or 0) then
                    w.bugSeconds = (w.bugSeconds or 0) + 0.5
                    if w.bugSeconds >= (CONFIG.BugTriggerSeconds or 4.5) then
                        w.bugSeconds = 0
                        ApplyOfficerStrike(ent, nearestOfficer, "annoying")
                    end
                else
                    w.bugSeconds = math.max(0, (w.bugSeconds or 0) - 0.75)
                end

                -- Speeding Traffic Stop (15s countdown -> stop completely OR instant 6 Stars!)
                -- Works in ANY vehicle (stock HL2, Simfphys, LVS, Glide, SCars, modded cars) and NEVER while noclipping/on foot!
                local cvPullOver = GetConVar("mcpd_speeding_pullovers")
                local pullOverEnabled = (not isCivilWar) and ((not cvPullOver) or cvPullOver:GetBool())
                local inAnyCar, _, curSpeed = GetPlayerVehicleAndSpeed(ent, now)

                if w.pullOverActive then
                    if curSpeed <= 38 then
                        w.pullOverStoppedSecs = (w.pullOverStoppedSecs or 0) + 0.5
                        if w.pullOverStoppedSecs >= 1.0 then
                            -- Pulled over in time! Issue minor $250 speeding citation!
                            ClearPullOverState(ent)
                            w.nextPullOverRoll = now + (CONFIG.PullOverCooldown or 35.0)
                            w.offense          = "speeding"
                            w.surrenderOpen    = true
                            w.surrenderOfficer = nearestOfficer
                            if IsValid(nearestOfficer) then PlayOfficerVoice(nearestOfficer, CONFIG.Sounds.surrender_voice) end
                            net.Start("MCPD_SurrenderPrompt")
                                net.WriteString("speeding")
                                net.WriteUInt(CONFIG.SentenceAnnoying or 120, 32)
                                net.WriteInt(CONFIG.SpeedingFine or 250, 32)
                                net.WriteDouble(GetPlayerCash(ent))
                                net.WriteDouble(GetPlayerBank(ent))
                            net.Send(ent)
                            if TBMG_NotifyEvent then TBMG_NotifyEvent(ent, "[MCPD] You pulled over in time! Pay the $" .. (CONFIG.SpeedingFine or 250) .. " speeding fine (closing with X escalates to 2 Stars!).") end
                        end
                    else
                        w.pullOverStoppedSecs = 0
                    end

                    if w.pullOverActive and now >= (w.pullOverEnd or 0) then
                        -- FAILED TO PULL OVER WITHIN 15 SECONDS -> INSTANT 6 STARS WITHOUT WARNING!
                        ClearPullOverState(ent)
                        w.nextPullOverRoll = now + (CONFIG.PullOverCooldown or 35.0)
                        if CountActiveMCPD() == 0 then
                            local sp = FindReinforcementSpawnPos(ent) or (ent:GetPos() - ent:GetForward() * 350 + Vector(0, 0, 16))
                            MCPD_POLICE.SpawnArmedOfficerAt(sp, 2, ent)
                        end
                        SetWantedLevel(ent, 6, false, "Overwatch: Suspect failed to pull over! Instant Code 6 Military Intervention!", false)
                        continue
                    end
                elseif pullOverEnabled and not w.surrenderOpen and now >= (w.graceUntil or 0) and now >= (w.nextPullOverRoll or 0) then
                    -- Speeding violations ONLY apply when actually driving ANY car (NEVER on foot or while noclipping!)
                    -- And ONLY when an MCPD officer or MCPD Patrol Cruiser can actually see you speeding!
                    -- speed is nobody's business: the police only care if you BRAKE CHECK one of their cars (twice)
                    local speeding = false
                    local ride = ent:InVehicle() and ent:GetVehicle()
                    local vel = IsValid(ride) and (IsValid(ride.TBMG_ParentVehicle) and ride.TBMG_ParentVehicle or ride):GetVelocity()
                    if vel and inAnyCar then
                        local last = w.lastVel
                        if last and last:Length2D() > 250 and last:Length2D() - vel:Length2D() > 170 then
                            local way = last:GetNormalized()
                            for _, cr in ipairs(ents.FindByClass("ent_mcpd_cruiser")) do
                                local rel = IsValid(cr) and (cr:GetPos() - ent:GetPos())
                                if rel and rel:Length2D() < 430 and rel:GetNormalized():Dot(way) < -0.8 and cr:GetVelocity():Dot(way) > 120 then
                                    -- not if there was something in front to brake for
                                    local tr = util.TraceHull({ start = ent:GetPos() + Vector(0, 0, 40), endpos = ent:GetPos() + Vector(0, 0, 40) + way * 320,
                                        mins = Vector(-24, -24, 0), maxs = Vector(24, 24, 24), filter = { ent, ride, ride.TBMG_ParentVehicle }, mask = MASK_SOLID })
                                    if not tr.Hit then
                                        if now - (w.lastBrakeCheck or 0) > 20 then w.brakeChecks = 0 end
                                        w.lastBrakeCheck, w.brakeChecks = now, (w.brakeChecks or 0) + 1
                                        if w.brakeChecks >= 2 then speeding, w.brakeChecks = true, 0 end
                                        break
                                    end
                                end
                            end
                        end
                        w.lastVel = vel
                    else
                        w.lastVel = nil
                    end
                    if speeding then
                        w.nextPullOverRoll = now + 2.5
                        if true then
                            local dur = CONFIG.PullOverSeconds or 15.0
                            w.pullOverActive      = true
                            w.pullOverEnd         = now + dur
                            w.pullOverStoppedSecs = 0
                            SendPullOverState(ent, true, w.pullOverEnd)
                            if TBMG_NotifyEvent then TBMG_NotifyEvent(ent, "[MCPD] TRAFFIC STOP! Brake checking a police car! You have " .. math.floor(dur) .. " seconds to pull over (stop completely) or you will automatically become a wanted suspect!") end

                            -- Dispatch/activate a siren cruiser right behind the speeding player!
                            local assignedCruiser = false
                            for _, cr in ipairs(ents.FindByClass("ent_mcpd_cruiser")) do
                                if IsValid(cr) and not cr.Dismounted and cr.PatrolMode and not IsValid(cr:GetPursuitTarget()) then
                                    cr.PullOverMode = true
                                    cr:SetPursuitTarget(ent)
                                    cr:SetSirenState(true)
                                    assignedCruiser = true
                                    break
                                end
                            end
                            if not assignedCruiser and MCPD_POLICE.WantedSpawnCarsEnabled() and MCPD_POLICE.CanSpawnVehicleType("cop_car") then
                                local sp, sy = FindVehicleSpawnPos(ent, 780, 1550, true)
                                if sp then
                                    local cr = ents.Create("ent_mcpd_cruiser")
                                    if IsValid(cr) then
                                        cr:SetPos(sp + Vector(0, 0, 24))
                                        cr:SetAngles(Angle(0, (sy or (ent:GetPos() - sp):Angle().y) - 90, 0))
                                        cr.PullOverMode        = true
                                        cr.MCPD_AutoDispatched = true
                                        cr:Spawn()
                                        cr:Activate()
                                        cr:SetPursuitTarget(ent)
                                    end
                                end
                            end
                        end
                    end
                end
            end

        -- 1 Star (GTA 5 Search / Surrender state / False Police Report / Spawned SWAT 1* Arrest!)
        elseif w.stars == 1 then
            if ent:IsPlayer() and w.crimeWarningActive then
                local _, _, curSpd1 = GetPlayerVehicleAndSpeed(ent, now)
                if curSpd1 <= 45 then
                    w.crimeWarningActive = false
                elseif now >= (w.crimeWarningEnd or 0) then
                    w.crimeWarningActive = false
                    if TBMG_NotifyEvent then TBMG_NotifyEvent(ent, "[MCPD] You ignored the police order to pull over — WANTED LEVEL ESCALATED TO 2 STARS!") end
                    SetWantedLevel(ent, 2, false, "MCPD: Suspect refused order to pull over — escalating to 2 Stars!", false)
                    continue
                end
            end
            -- Active SWAT Standoff at 1* (keep units aiming & detect fleeing!)
            if ent:IsPlayer() and w.swatStandoffActive then
                w.lastSeenTime = now
                local plyPos = ent:GetPos()
                local anySwatAlive = false
                for npc, state in pairs(ActiveMCPD) do
                    if IsValid(npc) and npc:Health() > 0 and npc:GetPos():DistToSqr(plyPos) <= (2200 * 2200) then
                        LockOfficerIntoStandoffAim(npc, state, ent)
                        if state.isSWAT then anySwatAlive = true end
                    end
                end
                if not anySwatAlive then
                    BreakSwatStandoff(ent, "shot_back")
                    continue
                end
                local grace = CONFIG.SwatStandoffGrace or 1.4
                local fleeR = CONFIG.SwatFleeDist or 240
                if (now - (w.swatStandoffStart or now)) >= grace
                    and w.swatStandoffPos
                    and plyPos:DistToSqr(w.swatStandoffPos) > (fleeR * fleeR)
                then
                    BreakSwatStandoff(ent, "fled")
                    continue
                end
                continue
            end

            if anySees then
                w.lastSeenTime = now
                if w.flashing and not w.surrenderOpen and not w.falseReportActive then
                    w.flashing = false
                    SyncWantedEntity(ent)
                end

                -- Spawned SWAT Officer can directly arrest you at 1 Star too!
                if ent:IsPlayer() and not w.falseReportActive and not w.surrenderOpen and not w.swatSurrenderUsed then
                    local r2 = (CONFIG.SwatLowStarArrestRadius or 260) * (CONFIG.SwatLowStarArrestRadius or 260)
                    for npc, state in pairs(ActiveMCPD) do
                        if IsValid(npc) and npc:Health() > 0 and state.isSWAT and npc:GetPos():DistToSqr(pos) <= r2 and npc:Visible(ent) then
                            StartSwatStandoff(ent, npc, true)
                            break
                        end
                    end
                end

                -- False Police Report: officer runs up & says "Hold it right there!" -> "YOU ARE NOW WANTED" popup!
                if w.falseReportActive and ent:IsPlayer() and not w.surrenderOpen then
                    if IsValid(nearestOfficer) and nearestDist <= 165 and nearestOfficer:Visible(ent) then
                        w.surrenderOfficer = nearestOfficer
                        w.surrenderOpen    = true
                        local ang = (ent:GetPos() - nearestOfficer:GetPos()):Angle()
                        nearestOfficer:SetAngles(Angle(0, ang.y, 0))
                        PlayOfficerVoice(nearestOfficer, CONFIG.Sounds.surrender_voice)

                        net.Start("MCPD_SurrenderPrompt")
                            net.WriteString("false_report")
                            net.WriteUInt(CONFIG.SentenceFalseReport or 1800, 32)
                            net.WriteInt(CONFIG.BribeCost or 5000, 32)
                            net.WriteDouble(GetPlayerCash(ent))
                            net.WriteDouble(GetPlayerBank(ent))
                        net.Send(ent)
                    elseif now >= (w.falseReportDeadline or 0) then
                        -- Failed to bribe an officer in time -> escalates straight to 2 Stars!
                        w.falseReportActive = false
                        if TBMG_NotifyEvent then TBMG_NotifyEvent(ent, "[MCPD] You didn't clear the false police report in time! Officers are opening fire (2 Stars)!") end
                        SetWantedLevel(ent, 2, false)
                        continue
                    end
                end
            else
                local searchLimit = GetEscapeDuration(1)
                local unseen1 = now - (w.lastSeenTime or now)
                if not w.surrenderOpen and unseen1 >= 3.0 and not w.flashing then
                    w.flashing = true
                    SyncWantedEntity(ent)
                end
                if not w.surrenderOpen and unseen1 >= searchLimit then
                    w.falseReportActive = false
                    SetWantedLevel(ent, 0, false, "", false, true)
                    if ent:IsPlayer() then
                        if TBMG_NotifyEvent then TBMG_NotifyEvent(ent, "[MCPD] Officers lost sight of you and gave up the search.") end
                    end
                end
            end

        -- 2 to 8 Stars (Active Combat Wanted + 4*-5* SWAT Surrender Standoff + 6-8* Combine Military!)
        elseif w.stars >= 2 then
            -- Active SWAT Standoff Loop (all MCPD & SWAT hold fire & aim guns; fleeing = INSTANT 6*!)
            if ent:IsPlayer() and w.swatStandoffActive then
                w.lastSeenTime = now
                local plyPos = ent:GetPos()
                local anySwatAlive = false
                for npc, state in pairs(ActiveMCPD) do
                    if IsValid(npc) and npc:Health() > 0 and npc:GetPos():DistToSqr(plyPos) <= (2200 * 2200) then
                        LockOfficerIntoStandoffAim(npc, state, ent)
                        if state.isSWAT then anySwatAlive = true end
                    end
                end

                if not anySwatAlive then
                    BreakSwatStandoff(ent, "shot_back")
                    continue
                end

                local grace = CONFIG.SwatStandoffGrace or 1.4
                local fleeR = CONFIG.SwatFleeDist or 240
                if (now - (w.swatStandoffStart or now)) >= grace
                    and w.swatStandoffPos
                    and plyPos:DistToSqr(w.swatStandoffPos) > (fleeR * fleeR)
                then
                    BreakSwatStandoff(ent, "fled")
                    continue
                end
                continue
            end

            -- Check if an MCPD SWAT Officer can initiate a Surrender Standoff!
            --   • 4*-5*: Last chance to surrender (auto-deployed SWAT within 520u + LOS)
            --   • 2*: Spawned SWAT can also arrest you within 260u + LOS if you stop shooting!
            if not isCivilWar and ent:IsPlayer() and not w.swatSurrenderUsed and not w.surrenderOpen
                and (w.stars == 4 or w.stars == 5 or w.stars == 2)
            then
                local isLowStar = (w.stars == 2)
                local triggerDist = isLowStar and (CONFIG.SwatLowStarArrestRadius or 260) or (CONFIG.SwatStandoffRadius or 520)
                local triggerD2 = triggerDist * triggerDist
                local quietEnough = (not isLowStar) or ((now - (w.lastShotAtMcpd or 0)) >= 3.0)

                if quietEnough then
                    local closestSwat, closestD2 = nil, triggerD2
                    for npc, state in pairs(ActiveMCPD) do
                        if IsValid(npc) and npc:Health() > 0 and state.isSWAT then
                            local d2 = npc:GetPos():DistToSqr(pos)
                            if d2 <= closestD2 and npc:Visible(ent) then
                                closestD2 = d2
                                closestSwat = npc
                            end
                        end
                    end
                    if IsValid(closestSwat) then
                        StartSwatStandoff(ent, closestSwat, isLowStar)
                        continue
                    end
                end
            end

            -- Hiding inside a Normal Bush breaks distant line-of-sight unless a unit is right next to the bush!
            if anySees and ent:IsPlayer() and ent:GetNWBool("TBMG_HiddenInBush", false) then
                if nearestDist > 125 then
                    anySees = false
                end
            end

            -- Also check if any Combine Soldier sees the target
            if not anySees and not (ent:IsPlayer() and ent:GetNWBool("TBMG_HiddenInBush", false)) then
                for sol, _ in pairs(ActiveMilitarySoldiers) do
                    if IsValid(sol) and sol:Health() > 0 and sol:GetPos():DistToSqr(pos) <= (2200 * 2200) and sol:Visible(ent) then
                        anySees = true
                        break
                    end
                end
            end

            if anySees or isCivilWar then
                w.lastSeenTime = now
                if w.flashing then
                    w.flashing = false
                    SyncWantedEntity(ent)
                end
                if w.stars >= 6 then
                    AlertMilitaryOmniscient(ent)
                end
                -- NOTE: 2*-5* & Civil War officer target assignment is handled ONCE per officer
                -- in UpdateMCPDOfficerCombatAI(now) so officers commit cleanly like native HL2 Metrocops
                -- and NEVER ping-pong when multiple/all NPCs are wanted!
            else
                local unseenTime  = now - (w.lastSeenTime or now)
                local escapeLimit = GetEscapeDuration(w.stars)

                -- Flash stars as soon as police lose sight for 3.5+ seconds (identifying that you are escaping!)
                if unseenTime >= 3.5 and not w.flashing then
                    w.flashing = true
                    SyncWantedEntity(ent)
                end

                if w.stars >= 6 then
                    -- Keep hunting last known area briefly, then stop omniscient wallhack so hiding & escaping works!
                    if unseenTime < 6.0 then
                        AlertMilitaryOmniscient(ent)
                    end
                    if unseenTime >= escapeLimit then
                        SetWantedLevel(ent, 0, false, "", false, true)
                        continue
                    end
                elseif not ent.IsTBMGRPGGang and not ent.IsSketchyGunDealer then
                    if unseenTime >= escapeLimit then
                        SetWantedLevel(ent, 0, false, "", false, true)
                        continue
                    end
                end
            end

            if not isCivilWar and now >= (w.nextOverwatchPA or 0) and now >= OverwatchBusyUntil then
                w.nextOverwatchPA = now + math.Rand(CONFIG.OverwatchChatterMin, CONFIG.OverwatchChatterMax)
                local pool = (w.stars >= 4) and CONFIG.Sounds.overwatch_chatter_high or CONFIG.Sounds.overwatch_chatter_low
                local line = PickRandom(pool)
                if line then SyncWantedEntity(ent, line.file, line.caption, true) end
            end

            if not isCivilWar and w.stars >= 3 and now >= (w.nextReinforce or 0) then
                w.nextReinforce = now + ((w.stars >= 5) and 11.0 or CONFIG.ReinforceInterval)
                if (now - (w.lastSeenTime or now)) < 12.0 then
                    SpawnMCPDReinforcements(ent, w.stars)
                end
            end

            -- 6*-8* Relentless Escalating Combine Military Waves (pauses fresh spawns while you're hidden & escaping!)
            if w.stars >= 6 and now >= (w.nextMilitaryWave or 0) then
                local waveGap = (w.stars >= 8) and 4.5 or ((w.stars == 7) and 9.0 or 14.0)
                w.nextMilitaryWave = now + waveGap
                if (now - (w.lastSeenTime or now)) < 10.0 then
                    SpawnMilitaryWave(ent, w.stars)
                end
            end

            -- Universal Vehicle / High-Speed Chase + Backup Police Car Dispatch!
            -- Fires reliably whether you're driving a car OR running outdoors at 3*+ with patrol cruisers active!
            if ent:IsPlayer() then
                local inAnyCar, _, curSpd = GetPlayerVehicleAndSpeed(ent, now)

                -- PA "committing another crime" compliance timer -> actually escalates +1 Wanted Star if ignored!
                if w.crimeWarningActive then
                    if curSpd <= 45 then
                        w.crimeWarningActive = false
                    elseif now >= (w.crimeWarningEnd or 0) then
                        w.crimeWarningActive = false
                        if (w.stars or 0) >= 1 and (w.stars or 0) < 8 then
                            local nextStars = math.min(8, w.stars + 1)
                            if TBMG_NotifyEvent then TBMG_NotifyEvent(ent, "[MCPD] You ignored the police order to pull over — WANTED LEVEL ESCALATED TO " .. nextStars .. " STARS!") end
                            SetWantedLevel(ent, nextStars, false, "MCPD: Suspect refused order to pull over — escalating to " .. nextStars .. " Stars!", false)
                            continue
                        end
                    end
                end

                -- Circle / Loop Detection -> deploys an ambush roadblock if player keeps circling the same area!
                UpdatePlayerLoopDetection(ent, w, now)

                -- Far-Ahead MCPD Cruiser Roadblocks at 3*-5* when suspect is fleeing in a vehicle!
                if not isCivilWar and w.stars >= 3 and w.stars <= 5 and inAnyCar and curSpd >= 260 and now >= (w.nextCruiserRoadblock or 0) then
                    local rbPos, _, rbFwd = FindRoadblockAheadPos(ent)
                    if rbPos and DeployCruiserRoadblockAt(rbPos, rbFwd, ent, false) then
                        w.nextCruiserRoadblock = now + 30.0
                    else
                        w.nextCruiserRoadblock = now + 8.0
                    end
                end

                -- Smart Police Vehicle Dispatch:
                --   • Driving ANY vehicle -> dynamic vehicle pursuit (within per-vehicle limiters!)
                --   • On foot in original wanted area -> NO cop cars spawn!
                --   • On foot AFTER leaving original wanted area (> 1150u) -> spawn backup car(s) to get there, then STOP once they arrive!
                local allowVehDispatch, dispatchReason = MCPD_POLICE.ShouldDispatchPoliceVehicles(ent, w)
                if allowVehDispatch then
                    if now >= (w.nextVehicleChase or 0) then
                        w.nextVehicleChase = now + ((dispatchReason == "vehicle_chase") and 5.5 or 10.0)
                        DispatchVehiclePursuit(ent, dispatchReason)
                    end
                end
            end
        end
    end
end

--- Single Per-Officer Native HL2 Metrocop Combat Coordinator (0.5s tick):
---   • Runs ONCE per living officer (O(Officers), NOT O(Wanted * Officers)!)
---   • Preserves native HL2 npc_metropolice combat AI: taking cover, crouching, peeking,
---     strafing, burst-firing, reloading, and squad flanking!
---   • Strict target commitment: if an officer already has a living hostile target in sight,
---     NEVER steals or overwrites their enemy — zero twitching between multiple wanted NPCs!
local function UpdateMCPDOfficerCombatAI(now)
    if not next(ActiveMCPD) then return end
    if MCPD_POLICE.IsApexTruceActive and MCPD_POLICE.IsApexTruceActive() then return end

    local anyCombatWanted = HasAnyCombatWanted()
    if not anyCombatWanted then return end

    for npc, state in pairs(ActiveMCPD) do
        if IsValid(npc) and npc:Health() > 0 and not state.isParking and not state.standoffLocked and not state.nonLethalLocked and not state.tactical and not state.batonBeatdown then
            local curEnemy = npc:GetEnemy()
            local chosen, chosenStars = PickBestTargetForOfficer(npc, state)

            if IsValid(chosen) and not (MCPD_POLICE.ShouldUseNonLethalOn and MCPD_POLICE.ShouldUseNonLethalOn(chosen)) then
                -- Ensure real combat weapon is equipped ONCE (no mid-fight swap or draw-anim freeze!)
                local curWep = npc:GetActiveWeapon()
                if not IsValid(curWep) or curWep:GetClass() == "weapon_stunstick" or curWep:GetClass() == "weapon_mcpd_taser" or curWep:GetClass() == "weapon_mcpd_beanbag" then
                    SetMCPDWeapon(npc, state, state.info.combatWep or "weapon_mcpd_glock", false)
                end

                local chosenPos = chosen:GetPos()
                npc:AddEntityRelationship(chosen, D_HT, 99)
                npc:UpdateEnemyMemory(chosen, chosenPos)

                -- Only call SetEnemy when switching away from a dead/invalid/stale target!
                if curEnemy ~= chosen then
                    npc:SetEnemy(chosen)
                end

                if npc:Visible(chosen) then
                    state.lastEnemySeenTime = now
                    -- Let stock HL2 npc_metropolice combat AI aim, strafe, duck, and fire freely!
                    -- Optional manhack deploy at medium range when not locked in a close duel.
                    if chosenStars >= 4 and not state.playingAnim then
                        local d2 = npc:GetPos():DistToSqr(chosenPos)
                        if d2 >= (320 * 320) and d2 <= (950 * 950) and math.random() < 0.08 then
                            TryDeployManhack(npc, state, chosen, now)
                        end
                    end
                else
                    -- Target is out of sight -> gently nudge ONLY when officer is idle/alert (never cancel cover/reload/flank!)
                    NudgeOfficerTowardTarget(npc, state, chosen, now, false)
                end
            end
        end
    end
end

local GROUND_PICKUP_WEPS = {
    weapon_smg1       = true,
    weapon_shotgun    = true,
    weapon_ar2        = true,
    weapon_357        = true,
    weapon_pistol     = true,
    weapon_mcpd_rifle = true,
    weapon_mcpd_glock = true,
}

local function TryPickupGroundWeapon(npc, state, now)
    if state.noGear or state.isParking or state.isJuggernaut or state.isSWAT or state.isUndercover or state.isAreaGuard then return false end
    if now < (state.nextGroundScan or 0) then return false end
    state.nextGroundScan = now + 1.5

    local curWep = npc:GetActiveWeapon()
    local curCls = IsValid(curWep) and curWep:GetClass() or ""
    for _, ent in ipairs(ents.FindInSphere(npc:GetPos(), 115)) do
        if IsValid(ent) and ent:IsWeapon() and not IsValid(ent:GetOwner()) then
            local cls = ent:GetClass()
            if GROUND_PICKUP_WEPS[cls] and cls ~= curCls and cls ~= state.pickedUpWep then
                ent:Remove()
                state.pickedUpWep = cls
                state.patrolStanceWep = cls
                SetMCPDWeapon(npc, state, cls, true)
                return true
            end
        end
    end
    return false
end

--- Authentic MCPD Weapon Management:
---   • In Combat: regular officers (Officer / Corporal / Sergeant / Undercover / Area Guard) mostly carry
---     only their MCPD Glock (`weapon_mcpd_glock`), unless they pick up a gun off the ground or rarely
---     switch to an alternate weapon. SWAT uses rifle/SMG, Juggernaut uses Pulse Rifle (`weapon_ar2`).
---   • Calm Patrol (Regular Officers):
---       - Alternates between empty-handed patrol ("") and Glock patrol ("weapon_mcpd_glock") — or keeps
---         any firearm picked up from the ground. Batons are pulled out only to whack, then hidden again.
local function UpdateSwatWeaponSwitching(now)
    if not next(ActiveMCPD) then return end
    local combatWanted = HasAnyCombatWanted()

    for npc, state in pairs(ActiveMCPD) do
        if IsValid(npc) and npc:Health() > 0 and not state.isParking and not state.isJuggernaut and not state.standoffLocked and not state.nonLethalLocked and not state.tactical and not state.playingAnim and not state.batonBeatdown then
            TryPickupGroundWeapon(npc, state, now)

            local enemy = npc:GetEnemy()
            local hasLiveEnemy = IsValid(enemy) and ((enemy:IsPlayer() and enemy:Alive()) or (enemy:IsNPC() and enemy:Health() > 0))

            if hasLiveEnemy or combatWanted then
                -- Ensure combat firearm is out if unarmed or holding baton — NEVER delete/swap an active gun mid-firefight!
                local curWep = npc:GetActiveWeapon()
                local curCls = IsValid(curWep) and curWep:GetClass() or ""
                if curCls == "" or curCls == "weapon_stunstick" or curCls == "weapon_mcpd_taser" or curCls == "weapon_mcpd_beanbag" then
                    local chosen = state.pickedUpWep or state.info.combatWep or "weapon_mcpd_glock"
                    if not state.isSWAT and not state.isUndercover and not state.isAreaGuard and not state.pickedUpWep then
                        if state.randomAltWep == nil then
                            -- Rare random switch (~10% chance) to an SMG; 90% stay Glock-only
                            state.randomAltWep = (math.random() < 0.10) and "weapon_smg1" or false
                        end
                        if state.randomAltWep then
                            chosen = state.randomAltWep
                        end
                    end
                    SetMCPDWeapon(npc, state, chosen, false)
                end
            elseif not state.isSWAT then
                if state.isUndercover or state.isAreaGuard then
                    -- Undercover & Area Guards keep hands empty when calm (Undercover shows hip holster; Guard pulls baton only to smack!)
                    local curWep = npc:GetActiveWeapon()
                    if IsValid(curWep) then curWep:Remove() end
                elseif now >= (state.nextPatrolWepRoll or 0) then
                    -- Regular patrolling officers mostly walk with their Glock or empty hands (or keep a ground-pickup gun)
                    state.nextPatrolWepRoll = now + math.Rand(14.0, 26.0)
                    local defaultWep = state.pickedUpWep or "weapon_mcpd_glock"
                    local nextStance = (math.random() < 0.55) and defaultWep or ""
                    state.patrolStanceWep = nextStance
                    SetMCPDWeapon(npc, state, nextStance, nextStance ~= "")
                else
                    local curWep = npc:GetActiveWeapon()
                    if IsValid(curWep) and (curWep:GetClass() == "weapon_stunstick" or curWep:GetClass() == "weapon_mcpd_taser" or curWep:GetClass() == "weapon_mcpd_beanbag") then
                        SetMCPDWeapon(npc, state, state.patrolStanceWep or "", false)
                    end
                end
            elseif state.swatSidearm then
                state.swatSidearm = nil                       -- calm again: the rifle comes back out
                SetMCPDWeapon(npc, state, state.info.patrolWep or "weapon_smg1", false)
            end
        end
    end
end

--- Called by Civilians who spot a Barnacle / Like Like and run over to report it to uniformed MCPD officers!
function MCPD_POLICE.ReportCreatureSighting(spotPos, creatureEnt, creatureName, civEnt, alertedCop)
    if not spotPos or not next(ActiveMCPD) then return end
    local now = CurTime()

    -- Immediately flag the reported creature/anomaly Wanted so MCPD actually commits & shoots it until dead!
    if IsValid(creatureEnt) and not creatureEnt.IsDead then
        local cStars = (creatureEnt:GetClass() == "ent_barnacle_hydra") and 4 or 3
        MCPD_POLICE.ForceEntityStars(creatureEnt, cStars, "Overwatch: Code " .. cStars .. " — " .. tostring(creatureName or "Hostile Creature") .. " reported! Engage!", false)
    end

    -- Find up to 3 nearest uniformed non-guard MCPD officers to search & clear the reported area!
    local candidates = {}
    for npc, state in pairs(ActiveMCPD) do
        if IsValid(npc) and npc:Health() > 0 and not state.isAreaGuard and not state.standoffLocked then
            local d2 = npc:GetPos():DistToSqr(spotPos)
            if d2 <= (3200 * 3200) then
                candidates[#candidates + 1] = { npc = npc, state = state, d2 = d2 }
            end
        end
    end
    table.sort(candidates, function(a, b) return a.d2 < b.d2 end)

    local dispatched = 0
    for i = 1, math.min(3, #candidates) do
        local c = candidates[i]
        local npc, state = c.npc, c.state
        state.creatureSearchPos   = spotPos
        state.creatureSearchUntil = now + 24.0
        SetMCPDWeapon(npc, state, state.info.combatWep or "weapon_mcpd_glock", false)
        if not state.playingAnim then
            -- Move to a safe perimeter ~380u from the reported creature (never walking straight into its jaws!)
            local away = (npc:GetPos() - spotPos)
            away.z = 0
            if away:LengthSqr() > 4 then away:Normalize() else away = Vector(1, 0, 0) end
            npc:SetLastPosition(spotPos + away * 380)
            npc:SetSchedule(SCHED_FORCED_GO_RUN)
        end
        dispatched = dispatched + 1
    end

    if dispatched > 0 then
        local talkCop = IsValid(alertedCop) and alertedCop or (candidates[1] and candidates[1].npc)
        if IsValid(talkCop) then
            PlayOfficerVoice(talkCop, "npc/metropolice/vo/investigating10-103.wav")
        end
    end
end

local CREATURE_SAFE_DIST = {
    ent_barnacle_hydra         = 610, -- Safely outside Hydra's massive 540u triple-head grab range!
    ent_barnacle_plant         = 360, -- Well outside 240u lunge!
    ent_tbmg_venus_flytrap     = 315, -- Safely outside Venus Flytrap's extended 265u zig-zag lunge!
    ent_tbmg_giant_frog        = 320, -- Safely outside Giant Bullfrog's quick red tongue snatch!
    ent_tbmg_big_furry         = 330, -- Safely outside Big Furry's lunge & swallow reach!
    ent_tbmg_highland_worm     = 520, -- Safely outside colossal Highland Worm's Canyon/Cliff Crunch & Leap!
    ent_tbmg_queen_bee         = 340, -- Safely outside Queen Bee's Royal Slam & Hive Grab!
    ent_tbmg_killer_bee        = 265, -- Engage Spear-wielding Killer Bee royal guards!
    ent_tbmg_ouroboros         = 540, -- Safely outside colossal Ouroboros's Fierce Embrace & Tail-Maw Lunge!
    ent_tbmg_delta             = 210, -- Engage crawling Delta slugs!
    ent_tbmg_lambda            = 285, -- Stay outside Lambda's slime spit & close devour!
    ent_tbmg_worm              = 325, -- Stay outside burrowing Worm's tongue lash!
    ent_tbmg_honey_worm        = 285, -- Watch for Honey Worm counter-lunge!
    ent_tbmg_honey_bee         = 240, -- Engage buzzing Honey Bee swarms!
    ent_tbmg_harpy             = 320, -- Track swooping Harpies!
    ent_tbmg_queen_harpy       = 395, -- Stand off against Queen Harpy feather volleys!
    ent_tbmg_lamia             = 320, -- Outside Lamia's slither charge & tail whip!
    ent_tbmg_lamia_mage        = 395, -- Stay mobile against Lamia Mage's grab spell!
    ent_tbmg_arachne           = 375, -- Stay clear of Arachne's high-speed web shot!
    ent_tbmg_lizardman         = 305, -- Break Lizardman's shield from range!
    ent_tbmg_lizardman_general = 365, -- Heavy standoff against Lizardman General!
    ent_tbmg_salamander        = 350, -- Outside Salamander's belly slide & tail whip!
    ent_tbmg_cybele            = 385, -- Keep distance from Cybele's poison venom & glide drop!
    ent_tbmg_dryad             = 345, -- Outside Dryad's 3-ring mud eruption!
    ent_tbmg_undine            = 405, -- Wide standoff against Undine's ground wave barrage!
    ent_tbmg_hungry_housewife  = 480, -- Safely outside The Hungry Housewife's giant hand sweep & fist slam!
    ent_tbmg_civilian_gobbler  = 255, -- Safely outside Civilian Gobbler grab/bite reach!
    ent_zelda_firebaba         = 295, -- Outside Fire Baba's chomp reach!
    ent_zelda_firebaba_head    = 255, -- Outside detached head leap reach!
    ent_tbmg_furry_hostile     = 290, -- Safely outside Hostile Furry lunge jaws!
    ent_tbmg_suspicious_plant  = 240, -- Engage Suspicious Bush!
    ent_tbmg_suspicious_flower = 320, -- Engage Suspicious Flower when transformed!
    ent_tbmg_headcrab_dumb     = 210, -- Engage Dumb Headcrab!
    ent_tbmg_headcrab_smart    = 225, -- Engage Smart Headcrab!
    ent_tbmg_black_figure      = 340, -- Engage Black Figure anomaly!
    ent_tbmg_missing_figure    = 340, -- Engage Missing Figure anomaly!
    ent_zelda_likelike         = 295, -- Well outside grab & strong vacuum!
    ent_zelda_ceiling_likelike = 295, -- Horizontal standoff outside 175u ceiling grab zone!
    ent_zelda_dekulike         = 225, -- Safe shooting distance from Deku Like!
    ent_barnacle_sand          = 270, -- Safe distance from erupting sand ambush!
    npc_barnacle               = 190, -- Horizontal standoff outside hanging tongue!
    npc_leech                  = 170, -- Shoot hostile leeches on sight!
}

--- Smart MCPD Officer Behavior Tick:
---   1. Prop-Throw Baton Beatdown chase (2-3 smacks, ZERO wanted stars, then gives up & yells "Move along!")
---   2. Stationary MCPD Area Guard doorway enforcement (STRICT same-floor `|dz| <= 56` + LOS so walking underneath NEVER triggers!)
---   3. Pointing a firearm at a calm officer -> turns & yells "Move along!"
---   4. Creature Hostility & Instinctive Stand-Back Shooting (backs off instead of walking into Barnacles / Like Likes!)
local NON_FIREARM_FOR_AIM = {
    gmod_tool = true, gmod_camera = true, weapon_physgun = true, weapon_physcannon = true,
    weapon_medkit = true, weapon_fists = true, weapon_crowbar = true, weapon_stunstick = true,
    weapon_bugbait = true, weapon_frag = true, weapon_slam = true, none = true,
}

local function IsPlyHoldingGun(ply)
    if not IsValid(ply) or not ply:Alive() then return false end
    local wep = ply:GetActiveWeapon()
    if not IsValid(wep) then return false end
    local cls = string.lower(wep:GetClass() or "")
    if cls == "" or NON_FIREARM_FOR_AIM[cls] then return false end
    local ht = string.lower(wep.GetHoldType and (wep:GetHoldType() or "") or "")
    if ht == "normal" or ht == "melee" or ht == "melee2" or ht == "fist" or ht == "knife" or ht == "camera" or ht == "slam" or ht == "grenade" then
        return false
    end
    return true
end

local function UpdateThrownPropContacts(now)
    if not next(RecentThrownProps) then return end
    for prop, data in pairs(RecentThrownProps) do
        if not IsValid(prop) or not IsValid(data.thrower) or now >= data.expire then
            RecentThrownProps[prop] = nil
        else
            local spd2 = prop:GetVelocity():LengthSqr()
            if spd2 >= (75 * 75) then
                local pPos = prop:WorldSpaceCenter()
                for cop, _ in pairs(ActiveMCPD) do
                    if IsValid(cop) and cop:Health() > 0 and not data.hitCops[cop] then
                        if cop:WorldSpaceCenter():DistToSqr(pPos) <= (52 * 52) then
                            data.hitCops[cop] = true
                            HandlePropThrownAtOfficer(data.thrower, cop, prop)
                        end
                    end
                end
            end
        end
    end
end

-- ============================================================================
-- CALM PERSONAL-SPACE HELPERS (stored on MCPD_POLICE to stay under the LuaJIT local limit)
-- ============================================================================

--- Walks/runs an NPC 180-280u directly away from fromPos onto verified clear, level ground.
--- Returns true when a move was issued.
function MCPD_POLICE.StepNPCAwayFrom(npc, fromPos, minDist, maxDist, run)
    if not IsValid(npc) or not npc:IsNPC() or npc:Health() <= 0 or not isvector(fromPos) then return false end
    local pos  = npc:GetPos()
    local away = pos - fromPos
    away.z = 0
    if away:LengthSqr() < 4 then
        away = -npc:GetForward()
        away.z = 0
    end
    if away:LengthSqr() < 0.01 then away = Vector(1, 0, 0) end
    away:Normalize()

    local baseYaw = away:Angle().y
    local minD    = minDist or 180
    local want    = math.Rand(minD, maxDist or 260)
    for _, off in ipairs({ 0, 35, -35, 70, -70, 110, -110 }) do
        local dir   = Angle(0, baseYaw + off, 0):Forward()
        local start = pos + Vector(0, 0, 20)
        local tr = util.TraceHull({
            start  = start,
            endpos = start + dir * want,
            mins   = Vector(-15, -15, 0),
            maxs   = Vector( 15,  15, 56),
            filter = npc,
            mask   = MASK_NPCSOLID,
        })
        local reach = want * tr.Fraction - 20
        if not tr.StartSolid and reach >= minD * 0.6 then
            local goal = pos + dir * reach
            local gtr = util.TraceLine({
                start  = goal + Vector(0, 0, 40),
                endpos = goal - Vector(0, 0, 90),
                mask   = MASK_NPCSOLID_BRUSHONLY,
            })
            if gtr.Hit and not gtr.StartSolid and gtr.HitNormal.z >= 0.7 and math.abs(gtr.HitPos.z - pos.z) <= 48 then
                npc:SetLastPosition(gtr.HitPos + Vector(0, 0, 4))
                npc:SetSchedule(run and SCHED_FORCED_GO_RUN or SCHED_FORCED_GO)
                return true
            end
        end
    end
    return false
end

--- Point `buffer` units short of toPos along the fromPos->toPos line (nil when already that close).
function MCPD_POLICE.GetStopShortPos(fromPos, toPos, buffer)
    if not isvector(fromPos) or not isvector(toPos) then return nil end
    local d = toPos - fromPos
    d.z = 0
    local len = d:Length()
    local buf = buffer or 110
    if len <= buf + 30 then return nil end
    return toPos - d * (buf / len)
end

--- Calm, idle, task-free officer standing nose-to-nose with a peaceful citizen for >1.4s steps back
--- and moves on, instead of HL2's native look-target behavior leaving him staring at them forever.
function MCPD_POLICE.UpdateOfficerPersonalSpace(npc, state, now, npcPos)
    if state.isAreaGuard or state.isParking or state.playingAnim or state.batonBeatdown
       or state.standoffLocked or state.nonLethalLocked or state.tactical then return end
    if npc.TBMG_InvestigatingBody or npc.IsCoronerOfficer or npc.IsDetective then return end
    if state.creatureSearchPos and now < (state.creatureSearchUntil or 0) then return end
    if IsValid(npc:GetEnemy()) or (npc.IsMoving and npc:IsMoving()) then
        state.personalSpaceSince = nil
        return
    end
    if now < (state.nextPersonalSpace or 0) then return end

    local push, crowd = Vector(0, 0, 0), 0
    for _, ent in ipairs(ents.FindInSphere(npcPos, 125)) do
        if ent ~= npc and IsValid(ent) and ent:IsNPC() and ent:GetClass() == "npc_citizen" and ent:Health() > 0
           and not ent.IsMCPDUnit and not ent.MCPD_CivAssistBusy and not ent.TBMG_RunningToReportBody
           and GetEntityStars(ent) <= 0 then
            local ePos = ent:GetPos()
            if math.abs(ePos.z - npcPos.z) <= 72 then
                local away = npcPos - ePos
                away.z = 0
                if away:LengthSqr() > 1 then away:Normalize() else away = -npc:GetForward() end
                push:Add(away)
                crowd = crowd + 1
            end
        end
    end

    if crowd == 0 then
        state.personalSpaceSince = nil
        return
    end
    state.personalSpaceSince = state.personalSpaceSince or now
    if now - state.personalSpaceSince < 1.4 then return end

    state.personalSpaceSince = nil
    state.nextPersonalSpace  = now + 5.0
    if push:LengthSqr() < 0.01 then push = -npc:GetForward() end
    push.z = 0
    push:Normalize()
    if not MCPD_POLICE.StepNPCAwayFrom(npc, npcPos - push * 50, 180, 260, false) then
        npc:SetSchedule(SCHED_IDLE_WANDER)
    end
end

local function UpdateSmartOfficerBehaviors(now)
    if not next(ActiveMCPD) then return end

    -- Gather live creatures & anomalies once per tick so officers flag them WANTED and shoot relentlessly!
    local creatures = {}
    for cls, safeDist in pairs(CREATURE_SAFE_DIST) do
        for _, ent in ipairs(ents.FindByClass(cls)) do
            if IsValid(ent) and not ent.IsDead and ((cls ~= "npc_barnacle" and cls ~= "npc_leech") or ent:Health() > 0) then
                -- Suspicious Flower ONLY triggers NPC hostility when transformed into its monster form!
                if cls == "ent_tbmg_suspicious_flower" and (not ent.GetIsTransformed or not ent:GetIsTransformed()) then
                    continue
                end
                if IsValid(ent._MCPD_WantedBullseye) and ent._MCPD_WantedBullseye ~= ent.Bullseye then
                    ent._MCPD_WantedBullseye:SetPos(ent:WorldSpaceCenter())
                end
                local targetEnt = ent.Bullseye or ent._MCPD_WantedBullseye
                    or (ent.GetTongueExposed and ent:GetTongueExposed() and ent.TongueBullseye)
                    or ((cls == "npc_barnacle" or cls == "npc_leech") and ent) or nil
                creatures[#creatures + 1] = { ent = ent, cls = cls, safeDist = safeDist, target = targetEnt, pos = ent:GetPos() }
            end
        end
    end

    -- Peaceful Arrest / Ceasefire check for any Wanted Player holding their hands up (`weapon_mcpd_surrender`)!
    for _, ply in ipairs(player.GetAll()) do
        if IsValid(ply) and ply:Alive() and not ImprisonedPlayers[ply] and ply:GetNWBool("MCPD_PlayerSurrendering", false) then
            local pw = EntityWanted[ply]
            if pw and (pw.stars or 0) >= 1 and not (MCPD_POLICE.ShouldUseNonLethalOn and MCPD_POLICE.ShouldUseNonLethalOn(ply)) then
                local pPos = ply:GetPos()
                local closestCop, closestD2 = nil, 900 * 900
                for cop, st in pairs(ActiveMCPD) do
                    if IsValid(cop) and cop:Health() > 0 and not st.isParking then
                        if cop:GetEnemy() == ply then
                            cop:SetEnemy(NULL)
                            cop:ClearEnemyMemory()
                        end
                        cop:AddEntityRelationship(ply, D_LI, 99)
                        local d2 = cop:GetPos():DistToSqr(pPos)
                        if d2 < closestD2 then
                            closestD2 = d2
                            closestCop = cop
                        end
                    end
                end
                if IsValid(closestCop) then
                    if closestD2 <= (145 * 145) then
                        -- Officer reached the surrendering player -> peacefully detain/arrest!
                        ply:SetNWBool("MCPD_PlayerSurrendering", false)
                        if MCPD_POLICE.SendPlayerToPrison then
                            MCPD_POLICE.SendPlayerToPrison(ply, 120, "Peaceful Surrender")
                        elseif SendToPrison then
                            SendToPrison(ply, 120)
                        end
                    else
                        closestCop:SetLastPosition(pPos)
                        closestCop:SetSchedule(SCHED_FORCED_GO)
                    end
                end
            end
        end
    end

    for npc, state in pairs(ActiveMCPD) do
        if not IsValid(npc) or npc:Health() <= 0 or state.standoffLocked or state.nonLethalLocked or state.tactical then continue end
        local npcPos = npc:GetPos()

        -- 0. Unarmed MCPD Parking Enforcement Officer (Rank 8): inspects stopped/parked cars & writes $150 tickets!
        if state.isParking then
            local curW = npc:GetActiveWeapon()
            if IsValid(curW) then curW:Remove() end
            if now >= (state.nextParkingTick or 0) then
                state.nextParkingTick = now + 1.25
                local pv, po = MCPD_POLICE.FindParkedTicketableVehicle(npcPos, 720, npc)
                if IsValid(pv) and IsValid(po) then
                    local d2 = npcPos:DistToSqr(pv:GetPos())
                    if d2 <= (175 * 175) then
                        npc:SetAngles(Angle(0, (pv:GetPos() - npcPos):Angle().y, 0))
                        npc:StopMoving()
                        MCPD_POLICE.IssueParkingTicket(npc, pv, po)
                    else
                        npc:SetLastPosition(pv:GetPos())
                        npc:SetSchedule(SCHED_FORCED_GO)
                    end
                end
            end
            continue
        end

        -- 1. Non-Wanted Baton Beatdown Chase (for throwing props at an officer!)
        if state.batonBeatdown then
            local bd = state.batonBeatdown
            local tgt = bd.target
            local wt = IsValid(tgt) and GetWantedState(tgt) or nil
            if not IsValid(tgt) or not tgt:Alive() or ImprisonedPlayers[tgt] or (wt and wt.stars >= 2) or now >= bd.expire or bd.hitsLeft <= 0 then
                state.batonBeatdown = nil
                if IsValid(tgt) and tgt:Alive() and (not wt or wt.stars < 2) then
                    PlayOfficerVoice(npc, CONFIG.Sounds.move_along or CONFIG.Sounds.calm_clear)
                    if TBMG_NotifyEvent then TBMG_NotifyEvent(tgt, "[MCPD Officer] Move along! Don't throw things at an officer again!") end
                end
                if not HasAnyCombatWanted() then
                    SetMCPDWeapon(npc, state, (state.isUndercover or state.isAreaGuard) and "" or (state.patrolStanceWep or ""), false)
                end
                npc:ClearSchedule()
            else
                local d2 = npcPos:DistToSqr(tgt:GetPos())
                if d2 <= (86 * 86) and now >= bd.nextHit then
                    bd.nextHit = now + 1.15
                    bd.hitsLeft = bd.hitsLeft - 1
                    DoBatonSmack(npc, state, tgt, nil)
                elseif d2 > (72 * 72) and not state.playingAnim then
                    npc:SetLastPosition(tgt:GetPos())
                    npc:SetSchedule(SCHED_FORCED_GO_RUN)
                end
            end
            continue
        end

        -- 2. Stationary HL2 Doorway MCPD Area Guard Enforcement:
        --    • Stands STRICTLY locked at his spawn post/doorway (NEVER wanders away!)
        --    • Same-floor ONLY (`|dz| <= 56` + clear LOS -> walking underneath on a lower floor NEVER triggers!)
        --    • Approaching his doorway -> pulls baton, yells "Move along!" and smacks/shoves you back!
        --    • Pushing past him behind his guard plane OR refusing after 3 baton shoves -> draws gun & 2 Stars!
        if state.isAreaGuard and state.guardPostPos then
            local postPos = state.guardPostPos
            local postFwd = state.guardPostFwd or Vector(1, 0, 0)
            local guardSawTrespass = false

            for _, ply in ipairs(player.GetAll()) do
                if IsValid(ply) and ply:Alive() and not ImprisonedPlayers[ply] then
                    local w = GetWantedState(ply)
                    if w and w.stars < 2 then
                        local plyPos = ply:GetPos()
                        local zDiff  = math.abs(plyPos.z - postPos.z)
                        local diffXY = Vector(plyPos.x - postPos.x, plyPos.y - postPos.y, 0)
                        local hDist  = diffXY:Length()

                        -- STRICT SAME-FLOOR CHECK (`zDiff <= 56`) + CLEAR LINE OF SIGHT!
                        if zDiff <= 56 and hDist <= 220 and npc:Visible(ply) then
                            local wallTr = util.TraceLine({
                                start  = npc:EyePos(),
                                endpos = ply:EyePos(),
                                filter = { npc, ply },
                                mask   = MASK_SOLID_BRUSHONLY,
                            })
                            if not wallTr.Hit then
                                local forwardDot    = diffXY:Dot(postFwd)
                                local crossedBehind = (forwardDot < -20 and hDist <= 210)
                                local inShoveZone   = (hDist <= 118)
                                local inWarnZone    = (hDist <= 155)

                                if crossedBehind or inWarnZone then
                                    guardSawTrespass = true
                                    local gw = state.guardWarnings[ply] or { shoves = 0, lastShove = 0, lastWarn = 0, behindSecs = 0 }
                                    state.guardWarnings[ply] = gw

                                    local faceAng = (plyPos - npcPos):Angle()
                                    npc:SetAngles(Angle(0, faceAng.y, 0))

                                    if crossedBehind then
                                        gw.behindSecs = gw.behindSecs + 0.5
                                        if gw.behindSecs >= 0.8 then
                                            -- Slipped right past him into the guarded room/building -> 2 Stars!
                                            state.guardWarnings[ply] = nil
                                            SetMCPDWeapon(npc, state, state.info.combatWep or "weapon_mcpd_glock", true)
                                            PlayOfficerVoice(npc, CONFIG.Sounds.surrender_voice)
                                            if TBMG_NotifyEvent then TBMG_NotifyEvent(ply, "[MCPD Area Guard] Restricted area breached! 2 Stars!") end
                                            SetWantedLevel(ply, 2, false)
                                        elseif now >= (gw.lastShove or 0) + 1.4 then
                                            gw.lastShove = now
                                            DoBatonSmack(npc, state, ply, CONFIG.Sounds.strike1_voice)
                                            if TBMG_NotifyEvent then TBMG_NotifyEvent(ply, "[MCPD Area Guard] Get back! You cannot pass!") end
                                        end
                                    elseif inShoveZone and now >= (gw.lastShove or 0) + 1.8 then
                                        gw.lastShove = now
                                        gw.shoves = gw.shoves + 1
                                        if gw.shoves >= 3 then
                                            -- Refused to back off after 3 baton shoves -> draws gun & 2 Stars!
                                            state.guardWarnings[ply] = nil
                                            SetMCPDWeapon(npc, state, state.info.combatWep or "weapon_mcpd_glock", true)
                                            PlayOfficerVoice(npc, CONFIG.Sounds.surrender_voice)
                                            if TBMG_NotifyEvent then TBMG_NotifyEvent(ply, "[MCPD Area Guard] You refused to move along! 2 Stars!") end
                                            SetWantedLevel(ply, 2, false)
                                        elseif gw.shoves == 2 then
                                            DoBatonSmack(npc, state, ply, CONFIG.Sounds.strike2_voice)
                                            if TBMG_NotifyEvent then TBMG_NotifyEvent(ply, "[MCPD Area Guard] Final warning! Move back!") end
                                        else
                                            DoBatonSmack(npc, state, ply, CONFIG.Sounds.move_along or CONFIG.Sounds.strike1_voice)
                                            if TBMG_NotifyEvent then TBMG_NotifyEvent(ply, "[MCPD Area Guard] Move along! Stay out of this area!") end
                                        end
                                    elseif inWarnZone and now >= (gw.lastWarn or 0) + 3.8 then
                                        gw.lastWarn = now
                                        PlayOfficerVoice(npc, CONFIG.Sounds.move_along or CONFIG.Sounds.strike1_voice)
                                        if TBMG_NotifyEvent then TBMG_NotifyEvent(ply, "[MCPD Area Guard] Move along! This section is restricted.") end
                                    end
                                else
                                    state.guardWarnings[ply] = nil
                                end
                            end
                        else
                            state.guardWarnings[ply] = nil
                        end
                    end
                end
            end

            -- Strictly hold doorway post (NEVER wanders off away from his guarded area!)
            if not HasAnyCombatWanted() and not IsValid(npc:GetEnemy()) and not state.playingAnim then
                if npcPos:DistToSqr(postPos) > (32 * 32) then
                    npc:SetLastPosition(postPos)
                    npc:SetSchedule(SCHED_FORCED_GO)
                else
                    npc:StopMoving()
                    npc:ClearSchedule()
                    if not guardSawTrespass then
                        npc:SetAngles(Angle(0, state.guardPostYaw or 0, 0))
                    end
                end
            end
        end

        -- 3a. An officer who has had enough runs over to the player with the baton and hits them with it
        local rush = state.gunRush
        if rush then
            local tgt = rush.ply
            if not (IsValid(tgt) and tgt:Alive()) or now > rush.untilT or HasAnyCombatWanted() then
                state.gunRush = nil
            elseif npcPos:Distance(tgt:GetPos()) <= 100 then
                state.gunRush = nil
                npc:StopMoving()
                DoBatonSmack(npc, state, tgt, nil)
                local case = GunPointCase[tgt]
                if case then case.hit = true case.expire = now + 240 end
                if TBMG_NotifyEvent then TBMG_NotifyEvent(tgt, "[MCPD Officer] Don't point that at an officer. Do it again and it's a $" .. string.Comma(CONFIG.GunPointFine or 6000) .. " citation.") end
            else
                npc:SetLastPosition(tgt:GetPos())
                npc:SetSchedule(SCHED_FORCED_GO_RUN)
            end
        end

        -- 3. Calm Officer Gun-Pointing Reaction ("Move along!" when player aims a firearm right at them!)
        if not HasAnyCombatWanted() and not IsValid(npc:GetEnemy()) and not state.playingAnim then
            state.gunAimWarn = state.gunAimWarn or {}
            for _, ply in ipairs(player.GetAll()) do
                if IsValid(ply) and ply:Alive() and not ImprisonedPlayers[ply] then
                    local w = GetWantedState(ply)
                    if w and w.stars < 2 and IsPlyHoldingGun(ply) then
                        local d2 = npc:WorldSpaceCenter():DistToSqr(ply:EyePos())
                        local aimed = false
                        if d2 <= (420 * 420) and math.abs(ply:GetPos().z - npcPos.z) <= 95 then
                            local tr = ply:GetEyeTrace()
                            if tr and tr.Entity == npc then
                                aimed = true
                            else
                                local toCop = (npc:WorldSpaceCenter() - ply:EyePos()):GetNormalized()
                                if ply:GetAimVector():Dot(toCop) >= 0.975 and npc:Visible(ply) then
                                    aimed = true
                                end
                            end
                        end
                        if aimed then
                            local rec = state.gunAimWarn[ply] or { secs = 0, lastSay = 0 }
                            state.gunAimWarn[ply] = rec
                            rec.secs = rec.secs + 0.5
                            local onDuty = ply:GetNWBool("MCPD_PlayerOnDuty", false)
                            local case = GunPointCase[ply]
                            if case and now > case.expire then case, GunPointCase[ply] = nil, nil end
                            if not onDuty and case and case.hit and rec.secs >= 4.0 and not w.surrenderOpen then
                                -- they were hit with the baton for this and are doing it again: the citation
                                GunPointCase[ply] = nil
                                rec.secs = 0
                                OpenGunPointCitation(ply, npc, state, w)
                            elseif not onDuty and not case and rec.secs >= 6.0 and not state.gunRush then
                                -- "That's it. I've had enough of you!" and over he comes with the baton
                                GunPointCase[ply] = { expire = now + 240 }
                                state.gunRush = { ply = ply, untilT = now + 7 }
                                rec.secs, rec.lastSay = 0, now
                                PlayOfficerVoice(npc, CONFIG.Sounds.thats_it)
                                SetMCPDWeapon(npc, state, "weapon_stunstick", false)
                                npc:SetLastPosition(ply:GetPos())
                                npc:SetSchedule(SCHED_FORCED_GO_RUN)
                                if TBMG_NotifyEvent then TBMG_NotifyEvent(ply, "[MCPD Officer] That's it. I've had enough of you!") end
                            elseif rec.secs >= 1.0 and now >= (rec.lastSay or 0) + 8.5 then
                                rec.lastSay = now
                                local faceAng = (ply:GetPos() - npcPos):Angle()
                                npc:SetAngles(Angle(0, faceAng.y, 0))
                                if onDuty then
                                    -- one of their own: just "Watch it."
                                    PlayOfficerVoice(npc, CONFIG.Sounds.watch_it)
                                    if TBMG_NotifyEvent then TBMG_NotifyEvent(ply, "[MCPD Officer] Watch it.") end
                                else
                                    -- a civilian: "Watch it." and then "Move along."
                                    PlayOfficerVoice(npc, CONFIG.Sounds.watch_it)
                                    local along = (rec.secs >= 3.5) and CONFIG.Sounds.strike2_voice or (CONFIG.Sounds.move_along or CONFIG.Sounds.strike1_voice)
                                    timer.Simple(1.1, function()
                                        if IsValid(npc) and npc:Health() > 0 then PlayOfficerVoice(npc, along) end
                                    end)
                                    if TBMG_NotifyEvent then TBMG_NotifyEvent(ply, "[MCPD Officer] Watch it. Move along.") end
                                end
                            end
                        elseif state.gunAimWarn[ply] then
                            state.gunAimWarn[ply].secs = math.max(0, state.gunAimWarn[ply].secs - 0.5)
                        end
                    end
                end
            end
        end

        -- 4. Smart Creature Hostility & Instinctive Back-Off Shooting (Venus Flytrap, Like Like, Deku Like, Leech, Fire Baba, Barnacles!)
        local nearestCr, nearestCrDist = nil, 1400
        for _, cr in ipairs(creatures) do
            local horizDist = Vector(cr.pos.x - npcPos.x, cr.pos.y - npcPos.y, 0):Length()
            if horizDist < nearestCrDist then
                if IsValid(cr.target) then
                    npc:AddEntityRelationship(cr.target, D_HT, 99)
                end
                local canSee = (IsValid(cr.target) and npc:Visible(cr.target)) or npc:Visible(cr.ent)
                if horizDist <= cr.safeDist or canSee then
                    nearestCrDist = horizDist
                    nearestCr = cr
                end
            end
        end

        if nearestCr then
            -- Skip if this officer is currently swallowed/being eaten inside a creature!
            if npc:GetNWBool("BG_Swallowed", false) then continue end

            -- Automatically mark any spotted creature/anomaly Wanted so MCPD commits until it's neutralized!
            if (nearestCr.ent:GetNWInt("MCPD_WantedStars", 0) or 0) <= 0 and MCPD_POLICE.ForceEntityStars then
                local cStars = (nearestCr.cls == "ent_barnacle_hydra") and 4 or 3
                MCPD_POLICE.ForceEntityStars(nearestCr.ent, cStars, nil, true)
                nearestCr.target = nearestCr.ent.Bullseye or nearestCr.ent._MCPD_WantedBullseye or nearestCr.target
            end

            -- Immediately draw combat gun (unless spawned unarmed/without gear during Civil War!)
            if not state.noGear then
                local wep = npc:GetActiveWeapon()
                if not IsValid(wep) or wep:GetClass() == "weapon_stunstick" then
                    SetMCPDWeapon(npc, state, state.pickedUpWep or state.info.combatWep or "weapon_mcpd_glock", false)
                end
            end
            local curEn = npc:GetEnemy()
            local busyInCloserGunfight = IsLivingHostileTargetForOfficer(npc, curEn) and curEn ~= nearestCr.target
                and npc:Visible(curEn) and npcPos:DistToSqr(curEn:GetPos()) < (nearestCrDist * nearestCrDist)

            if IsValid(nearestCr.target) then
                npc:AddEntityRelationship(nearestCr.target, D_HT, 99)
                npc:UpdateEnemyMemory(nearestCr.target, nearestCr.target:GetPos())
                if not busyInCloserGunfight then
                    npc:SetEnemy(nearestCr.target)
                end
            end

            -- INSTINCTIVE BACK-OFF & STAND-AND-FIRE:
            -- Back away ONLY while actually inside the creature's grab radius; once outside, actively fire!
            if nearestCrDist < nearestCr.safeDist and not state.playingAnim then
                local away = Vector(npcPos.x - nearestCr.pos.x, npcPos.y - nearestCr.pos.y, 0)
                if away:LengthSqr() > 4 then away:Normalize() else away = -npc:GetForward() end
                local safeSpot = nearestCr.pos + away * (nearestCr.safeDist + 95)
                npc:SetLastPosition(safeSpot)
                npc:SetSchedule(SCHED_FORCED_GO_RUN)
            elseif not state.noGear and not busyInCloserGunfight and IsValid(nearestCr.target) and not state.playingAnim and (npc:Visible(nearestCr.target) or npc:Visible(nearestCr.ent)) then
                local curSched = npc.GetCurrentSchedule and npc:GetCurrentSchedule() or -1
                if curSched ~= SCHED_RANGE_ATTACK1 and curSched ~= SCHED_RELOAD then
                    npc:StopMoving()
                    npc:SetAngles(Angle(0, (nearestCr.target:GetPos() - npcPos):Angle().y, 0))
                    npc:SetSchedule(SCHED_RANGE_ATTACK1)
                end
            end
        elseif state.creatureSearchPos and now < (state.creatureSearchUntil or 0) and not state.playingAnim then
            -- Investigating a civilian-reported creature area!
            if npcPos:DistToSqr(state.creatureSearchPos) <= (380 * 380) then
                state.creatureSearchPos = nil -- Reached search area cleanly!
            end
        end

        -- 5. Calm personal-space separation from peaceful citizens (no nose-to-nose staring!)
        if not nearestCr then
            MCPD_POLICE.UpdateOfficerPersonalSpace(npc, state, now, npcPos)
        end
    end
end

-- ============================================================================
-- GLOBAL EMERGENCY TRUCE & UNIVERSAL FACTION ALLIANCE
--   1. Hydra Plant Barnacle Boss (`ent_barnacle_hydra`): ALWAYS triggers Global
--      Emergency Truce no matter what!
--   2. High-Kill Non-Listed / Random NPCs (e.g. Father Brother or any third-party
--      NPC with >= 4 kills in 90s): ONLY triggers when "Global Feature"
--      (`tbmg_global_truce_feature`, default OFF = 0) is enabled in TBMG Settings!
-- ============================================================================

local ApexKillLedger = {} -- [ent] = { times = { t1, t2, ... } }
MCPD_POLICE.ActiveApexThreat = NULL
local LastApexBroadcastName = ""

local function GetNiceEntityLabel(ent)
    if not IsValid(ent) then return "Unknown Threat" end
    if ent:GetClass() == "ent_barnacle_hydra" then return "Hydra Plant Barnacle" end
    local nw = ent:GetNWString("PrintName", "")
    if nw ~= "" then return nw end
    if isstring(ent.PrintName) and ent.PrintName ~= "" then return ent.PrintName end
    local cls = ent:GetClass() or "Unknown Entity"
    cls = string.gsub(cls, "^npc_", "")
    cls = string.gsub(cls, "^ent_", "")
    cls = string.gsub(cls, "_", " ")
    return string.upper(string.sub(cls, 1, 1)) .. string.sub(cls, 2)
end

local function IsLivingApexCandidate(ent)
    if not IsValid(ent) then return false end
    if ent:IsPlayer() or ent:IsWorld() then return false end
    if ent.IsDead or ent.Dying then return false end
    if ent.IsMCPDUnit or ent.IsMCPDMilitary or ent.MCPD_IsPrisonGuard or ent.BG_BullseyeOwner then return false end
    if ent:GetClass() == "ent_barnacle_hydra" then
        return (not ent:GetBossDead()) and ent:GetBossHP() > 0
    end
    if ent:IsNPC() or ent:IsNextBot() then
        return ent:Health() > 0
    end
    if ent.Health and ent:Health() > 0 then
        return true
    end
    return false
end

local function ResolveApexCombatTarget(threat)
    if not IsValid(threat) then return NULL end
    if IsValid(threat.Bullseye) then return threat.Bullseye end
    return threat
end

function MCPD_POLICE.IsApexTruceActive()
    local threat = MCPD_POLICE.ActiveApexThreat
    if not IsValid(threat) or not IsLivingApexCandidate(threat) then return false end
    if threat:GetClass() == "ent_barnacle_hydra" then return true end
    local cvGlobal = GetConVar("tbmg_global_truce_feature")
    return cvGlobal and cvGlobal:GetBool() or false
end

function MCPD_POLICE.GetApexThreat()
    if MCPD_POLICE.IsApexTruceActive() then
        return MCPD_POLICE.ActiveApexThreat
    end
    return NULL
end

function MCPD_POLICE.GetApexCombatTarget()
    if MCPD_POLICE.IsApexTruceActive() then
        return ResolveApexCombatTarget(MCPD_POLICE.ActiveApexThreat)
    end
    return NULL
end

local function RecordApexKill(attacker, victim)
    local cvGlobal = GetConVar("tbmg_global_truce_feature")
    if not (cvGlobal and cvGlobal:GetBool()) then return end
    if not IsValid(attacker) or attacker == victim then return end
    if attacker:IsPlayer() or attacker:IsWorld() then return end
    if attacker.BG_BullseyeOwner and IsValid(attacker.BG_BullseyeOwner) then
        attacker = attacker.BG_BullseyeOwner
    elseif (not attacker:IsNPC()) and (not attacker:IsNextBot()) and IsValid(attacker:GetOwner()) and not attacker:GetOwner():IsPlayer() then
        attacker = attacker:GetOwner()
    end
    if not IsLivingApexCandidate(attacker) then return end

    local now = CurTime()
    local rec = ApexKillLedger[attacker]
    if not rec then
        rec = { times = {} }
        ApexKillLedger[attacker] = rec
    end
    rec.times[#rec.times + 1] = now
end

hook.Add("OnNPCKilled", "MCPD_ApexKillTracker_NPC", function(victim, attacker, inflictor)
    if IsValid(attacker) and not attacker:IsWorld() then
        RecordApexKill(attacker, victim)
    elseif IsValid(inflictor) and not inflictor:IsWorld() then
        RecordApexKill(inflictor, victim)
    end
end)

hook.Add("PlayerDeath", "MCPD_ApexKillTracker_Ply", function(victim, inflictor, attacker)
    if IsValid(attacker) and not attacker:IsWorld() then
        RecordApexKill(attacker, victim)
    elseif IsValid(inflictor) and not inflictor:IsWorld() then
        RecordApexKill(inflictor, victim)
    end
end)

local function BroadcastAllChat(msg)
    for _, ply in ipairs(player.GetAll()) do
        if IsValid(ply) and TBMG_NotifyEvent then TBMG_NotifyEvent(ply, msg) end
    end
end

local function RevokeAllActiveCrimesForTruce()
    for _, ply in ipairs(player.GetAll()) do
        if IsValid(ply) then
            ClearPullOverState(ply)
            if ActiveSwatStandoffs[ply] then BreakSwatStandoff(ply, "cleared") end
            local w = EntityWanted[ply]
            if w and (w.stars > 0 or w.strikes > 0 or w.falseReportActive) then
                SetWantedLevel(ply, 0, false, "", true)
            end
        end
    end
    for ent, w in pairs(EntityWanted) do
        local isHydraTarget = IsValid(ent) and (ent.IsHydraBoss or (ent.BG_BullseyeOwner and IsValid(ent.BG_BullseyeOwner) and ent.BG_BullseyeOwner.IsHydraBoss))
        if IsValid(ent) and (not ent:IsPlayer()) and (not isHydraTarget) and w.stars > 0 then
            SetWantedLevel(ent, 0, false, "", true)
        end
    end
end

local function EnforceGlobalApexAlliance(threat, now)
    local combatTarget = ResolveApexCombatTarget(threat)
    if not IsValid(combatTarget) then return end
    local threatPos = threat:GetPos()
    local isHydra = (threat:GetClass() == "ent_barnacle_hydra")

    -- Collect all living non-threat NPCs across the map (any mod or stock HL2!)
    local allies = {}
    for _, ent in ipairs(ents.GetAll()) do
        if IsValid(ent) and ent ~= threat and ent ~= combatTarget and ent:IsNPC() and ent:Health() > 0 then
            local cls = ent:GetClass()
            if cls ~= "npc_bullseye" and cls ~= "npc_barnacle" and not ent.BG_BullseyeOwner and not ent.MCPD_IsPrisonGuard then
                allies[#allies + 1] = ent
            end
        end
    end

    local players = player.GetAll()

    for _, npc in ipairs(allies) do
        -- Make every NPC peaceful toward players during the truce!
        for _, ply in ipairs(players) do
            if IsValid(ply) then
                npc:AddEntityRelationship(ply, D_LI, 99)
                if npc:GetEnemy() == ply then npc:SetEnemy(NULL) end
            end
        end

        -- Make all NPCs drop their rivalries with each other!
        for _, other in ipairs(allies) do
            if other ~= npc then
                npc:AddEntityRelationship(other, D_LI, 99)
                if npc:GetEnemy() == other then npc:SetEnemy(NULL) end
            end
        end

        -- Focus ALL firepower onto the Apex Threat!
        if combatTarget:IsNPC() or combatTarget:IsNextBot() or combatTarget:IsPlayer() then
            npc:AddEntityRelationship(combatTarget, D_HT, 99)
            npc:UpdateEnemyMemory(combatTarget, combatTarget:GetPos())
            if npc:GetEnemy() ~= combatTarget then
                npc:SetEnemy(combatTarget)
            end
        end

        -- Ensure MCPD officers switch to ranged guns (SMG/Pistol) and stay outside Hydra's 540u grab reach — then OPEN FIRE!
        local oState = ActiveMCPD[npc]
        local d = npc:GetPos():Distance(threatPos)
        if oState and not oState.playingAnim then
            local curWep = npc:GetActiveWeapon()
            if not IsValid(curWep) or curWep:GetClass() == "weapon_stunstick" then
                SetMCPDWeapon(npc, oState, oState.pickedUpWep or oState.info.combatWep or "weapon_mcpd_glock", false)
            end
            if isHydra and d < 600 then
                local away = npc:GetPos() - threatPos
                away.z = 0
                if away:LengthSqr() > 4 then away:Normalize() else away = -npc:GetForward() end
                npc:SetLastPosition(threatPos + away * 690)
                npc:SetSchedule(SCHED_FORCED_GO_RUN)
            elseif d > 1350 and d <= 4200 then
                local toward = threatPos - npc:GetPos()
                toward.z = 0
                if toward:LengthSqr() > 4 then toward:Normalize() end
                npc:SetLastPosition(threatPos - toward * 760)
                npc:SetSchedule(SCHED_FORCED_GO_RUN)
            elseif npc:Visible(combatTarget) then
                local curSched = npc.GetCurrentSchedule and npc:GetCurrentSchedule() or -1
                if curSched == SCHED_FORCED_GO_RUN or curSched == SCHED_IDLE_STAND or curSched == SCHED_ALERT_STAND then
                    npc:StopMoving()
                    npc:SetSchedule(SCHED_RANGE_ATTACK1)
                end
            end
        elseif d > 1350 and d <= 4200 then
            local curSched = npc.GetCurrentSchedule and npc:GetCurrentSchedule() or -1
            if curSched ~= SCHED_FORCED_GO_RUN and curSched ~= SCHED_RANGE_ATTACK1 then
                local toward = threatPos - npc:GetPos()
                toward.z = 0
                if toward:LengthSqr() > 4 then toward:Normalize() end
                npc:SetLastPosition(threatPos - toward * 740)
                npc:SetSchedule(SCHED_FORCED_GO_RUN)
            end
        elseif npc:Visible(combatTarget) then
            local w = npc:GetActiveWeapon()
            if IsValid(w) and w:GetClass() ~= "weapon_stunstick" and w:GetClass() ~= "weapon_crowbar" then
                local curSched = npc.GetCurrentSchedule and npc:GetCurrentSchedule() or -1
                if curSched == SCHED_FORCED_GO_RUN or curSched == SCHED_IDLE_STAND or curSched == SCHED_ALERT_STAND then
                    npc:StopMoving()
                    npc:SetSchedule(SCHED_RANGE_ATTACK1)
                end
            end
        end
    end
end

local nextApexCheck = 0
local function UpdateGlobalApexThreat(now)
    if now < nextApexCheck then return end
    nextApexCheck = now + 1.0

    -- 1. Priority 1: Hydra Plant Barnacle Boss ALWAYS triggers Global Emergency Truce no matter what!
    local chosenThreat = NULL
    for _, hydra in ipairs(ents.FindByClass("ent_barnacle_hydra")) do
        if IsLivingApexCandidate(hydra) then
            chosenThreat = hydra
            break
        end
    end

    -- 2. Priority 2: Random high-kill NPCs (>= 4 kills in 90s) ONLY trigger when "Global Feature" (`tbmg_global_truce_feature`) is ON (default OFF)!
    local cvGlobal = GetConVar("tbmg_global_truce_feature")
    local globalRandomOn = cvGlobal and cvGlobal:GetBool() or false
    if not IsValid(chosenThreat) and globalRandomOn then
        local bestEnt, bestKills, secondKills = NULL, 0, 0
        for ent, rec in pairs(ApexKillLedger) do
            if not IsLivingApexCandidate(ent) then
                ApexKillLedger[ent] = nil
            else
                local fresh = {}
                for _, t in ipairs(rec.times) do
                    if (now - t) <= 90.0 then fresh[#fresh + 1] = t end
                end
                rec.times = fresh
                local cnt = #fresh
                if cnt == 0 then
                    ApexKillLedger[ent] = nil
                elseif cnt > bestKills then
                    secondKills = bestKills
                    bestKills   = cnt
                    bestEnt     = ent
                elseif cnt > secondKills then
                    secondKills = cnt
                end
            end
        end
        if IsValid(bestEnt) and bestKills >= 4 and bestKills > secondKills then
            chosenThreat = bestEnt
        end
    elseif not globalRandomOn and next(ApexKillLedger) then
        ApexKillLedger = {}
    end

    local prevThreat = MCPD_POLICE.ActiveApexThreat
    if IsValid(chosenThreat) then
        local isNew = (chosenThreat ~= prevThreat)
        MCPD_POLICE.ActiveApexThreat = chosenThreat
        local tName = GetNiceEntityLabel(chosenThreat)
        SetGlobalBool("MCPD_ApexTruceActive", true)
        SetGlobalString("MCPD_ApexThreatName", tName)
        SetGlobalBool("MCPD_ApexIsHydra", chosenThreat:GetClass() == "ent_barnacle_hydra")

        RevokeAllActiveCrimesForTruce()
        EnforceGlobalApexAlliance(chosenThreat, now)

        if isNew then
            LastApexBroadcastName = tName
            BroadcastAllChat("[EMERGENCY TRUCE] ALL CRIMES REVOKED! Every faction & NPC on the map has united to eliminate: " .. tName .. "!")
        end
    else
        if IsValid(prevThreat) or GetGlobalBool("MCPD_ApexTruceActive", false) then
            MCPD_POLICE.ActiveApexThreat = NULL
            SetGlobalBool("MCPD_ApexTruceActive", false)
            SetGlobalString("MCPD_ApexThreatName", "")
            SetGlobalBool("MCPD_ApexIsHydra", false)
            if LastApexBroadcastName ~= "" then
                BroadcastAllChat("[EMERGENCY TRUCE ENDED] " .. LastApexBroadcastName .. " has been eliminated! Normal city law resumes.")
                LastApexBroadcastName = ""
            end
        end
    end
end

local nextWantedTick  = 0
local nextVehicleTick = 0
local nextRelTick     = 0
local nextPruneTick   = 0

hook.Add("Think", "MCPD_MainThink", function()
    if TBMG_IsAIDisabled and TBMG_IsAIDisabled() then return end
    local now = CurTime()

    if now >= nextVehicleTick then
        nextVehicleTick = now + 0.08
        UpdateHijackedVehicles()
        UpdateThrownPropContacts(now)
    end

    if now >= nextWantedTick then
        nextWantedTick = now + 0.5
        UpdateGlobalApexThreat(now)
        UpdateWantedAndPrison(now)
        UpdateMCPDOfficerCombatAI(now)
        UpdateSwatWeaponSwitching(now)
        UpdateDeployedManhacks()
        UpdateSmartOfficerBehaviors(now)
    end

    if now >= nextPruneTick then
        nextPruneTick = now + 2.5
        PruneDistantUnseenPoliceUnits(now)
    end

    if next(ActiveMCPD) and now >= nextRelTick then
        nextRelTick = now + 3.5
        for npc, state in pairs(ActiveMCPD) do
            if IsValid(npc) and npc:Health() > 0 then
                ApplyMCPDRelationships(npc)
                -- Keep any newly-refreshed officers locked in cease-fire aim if a standoff is active!
                for stPly, _ in pairs(ActiveSwatStandoffs) do
                    if IsValid(stPly) and stPly:Alive() and npc:GetPos():DistToSqr(stPly:GetPos()) <= (2200 * 2200) then
                        LockOfficerIntoStandoffAim(npc, state, stPly)
                        break
                    end
                end
                if state.playingAnim and now > (state.animEndTime or 0) + 0.25 then
                    ClearOfficerAnimLayer(npc, state)
                end
            else
                ActiveMCPD[npc] = nil
            end
        end
    end
end)

-- ============================================================================
-- TBMG CONTEXT MENU QUICK-ACTION COMMANDS (Cash, Stars, Cleanup, Quick Spawn)
-- ============================================================================

concommand.Add("tbmg_give_cash", function(ply, cmd, args)
    if not (TBMG_IsServerOwner and TBMG_IsServerOwner(ply)) then return end
    local amt = math.Clamp(math.floor(tonumber(args[1]) or 5000), 1, 1000000000000)
    local before = GetPlayerCash(ply)
    MCPD_POLICE.AddPlayerCash(ply, amt)
    local after = GetPlayerCash(ply)
    local added = math.max(0, after - before)
    if TBMG_NotifyMoney then
        local limitOn = (TBMG_IsPocketLimitEnabled == nil) or TBMG_IsPocketLimitEnabled()
        local cap = TBMG_GetMaxPocketCash and TBMG_GetMaxPocketCash() or 999999
        local capStr = limitOn and (" / " .. FmtCash(cap) .. " max") or " (Unlimited)"
        TBMG_NotifyMoney(ply, "[TBMG] Added " .. FmtCash(added) .. " (Pocket: " .. FmtCash(after) .. capStr .. ")")
    end
end)

concommand.Add("tbmg_set_stars", function(ply, cmd, args)
    if not (TBMG_IsServerOwner and TBMG_IsServerOwner(ply)) then return end
    local st = math.Clamp(tonumber(args[1]) or 2, 0, GetMaxWantedStars())
    if st > 0 and not HasAnyActivePoliceForce() then
        local sp, sy = FindVehicleSpawnPos(ply, 820, 1650, true)
        if sp then
            local cr = ents.Create("ent_mcpd_cruiser")
            if IsValid(cr) then
                cr:SetPos(sp + Vector(0, 0, 24))
                cr:SetAngles(Angle(0, (sy or (ply:GetPos() - sp):Angle().y) - 90, 0))
                cr:Spawn()
                cr:Activate()
                cr:SetPursuitTarget(ply)
            end
        end
    end
    SetWantedLevel(ply, st, false, "", false)
end)

concommand.Add("tbmg_cleanup_creatures", function(ply)
    if IsValid(ply) and not (TBMG_IsServerOwner and TBMG_IsServerOwner(ply)) then return end
    local classes = {
        "ent_barnacle_hydra", "ent_barnacle_plant", "ent_barnacle_sand",
        "ent_zelda_likelike", "ent_zelda_ceiling_likelike", "ent_zelda_dekulike",
        "ent_zelda_firebaba", "ent_zelda_firebaba_head",
        "ent_tbmg_venus_flytrap", "ent_tbmg_carnivorous_plant", "ent_tbmg_stalk_plant", "ent_tbmg_carnivorous_platform", "ent_tbmg_juniper", "ent_tbmg_suspicious_plant", "ent_tbmg_suspicious_flower",
        "ent_tbmg_furry", "ent_tbmg_furry_hostile", "ent_tbmg_big_furry", "ent_tbmg_giant_frog", "ent_tbmg_civilian_gobbler", "ent_tbmg_headcrab_dumb", "ent_tbmg_headcrab_smart",
        "ent_tbmg_highland_worm", "ent_tbmg_queen_bee", "ent_tbmg_killer_bee", "ent_tbmg_ouroboros",
        "ent_tbmg_delta", "ent_tbmg_lambda", "ent_tbmg_worm", "ent_tbmg_honey_worm",
        "ent_tbmg_honey_bee", "ent_tbmg_harpy", "ent_tbmg_queen_harpy",
        "ent_tbmg_lamia", "ent_tbmg_lamia_mage", "ent_tbmg_arachne",
        "ent_tbmg_lizardman", "ent_tbmg_lizardman_general",
        "ent_tbmg_salamander", "ent_tbmg_cybele", "ent_tbmg_dryad", "ent_tbmg_undine",
        "ent_tbmg_hungry_housewife",
        "ent_tbmg_echidna_proj",
    }
    local n = 0
    for _, cls in ipairs(classes) do
        for _, ent in ipairs(ents.FindByClass(cls)) do
            if IsValid(ent) then ent:Remove() n = n + 1 end
        end
    end
    if IsValid(ply) and TBMG_NotifyAdmin then
        TBMG_NotifyAdmin(ply, "[TBMG] Removed " .. n .. " custom creatures.")
    end
end)

concommand.Add("tbmg_cleanup_vehicles", function(ply)
    if IsValid(ply) and not (TBMG_IsServerOwner and TBMG_IsServerOwner(ply)) then return end
    local classes = {
        "ent_mcpd_cruiser", "ent_mcpd_swat_van", "ent_mcpd_semi", "ent_mcpd_suspect_car",
        "ent_mcpd_apc", "ent_mcpd_chopper", "ent_tbmg_civilian_car", "ent_tbmg_taxi",
        "ent_tbmg_van", "ent_tbmg_ambulance", "ent_tbmg_firetruck",
        "ent_tbmg_truck_driver", "ent_tbmg_truck_trailer",
    }
    local n = 0
    for _, cls in ipairs(classes) do
        for _, ent in ipairs(ents.FindByClass(cls)) do
            if IsValid(ent) then ent:Remove() n = n + 1 end
        end
    end
    if IsValid(ply) and TBMG_NotifyAdmin then
        TBMG_NotifyAdmin(ply, "[TBMG] Removed " .. n .. " TBMG vehicles.")
    end
end)

concommand.Add("tbmg_spawn_truck_near", function(ply)
    if not (TBMG_IsServerOwner and TBMG_IsServerOwner(ply)) then return end
    if TBMG_TRAFFIC and TBMG_TRAFFIC.SpawnTruckDriver then
        local pos, yaw = TBMG_TRAFFIC.FindTrafficSpawnTransform(true)
        if not pos then
            pos = ply:GetPos() + ply:GetForward() * 480 + Vector(0, 0, 24)
            yaw = ply:EyeAngles().y
        end
        TBMG_TRAFFIC.SpawnTruckDriver(pos, yaw, ply, false)
    end
end)

-- ============================================================================
-- PUBLIC SERVER API EXPORTS (FOR MCPD TERMINAL & CIVIL WAR ENGINE)
-- ============================================================================

function MCPD_POLICE.SetWantedLevel(ent, newStars, isFlashing, customCaption, skipOverwatch, wasNaturalEscape, bypassPoliceCheck)
    return SetWantedLevel(ent, newStars, isFlashing, customCaption, skipOverwatch, wasNaturalEscape, bypassPoliceCheck)
end

function MCPD_POLICE.GetEntityStars(ent)
    return GetEntityStars(ent)
end

function MCPD_POLICE.GetEntityWantedTable()
    return EntityWanted
end

function MCPD_POLICE.GetActiveMCPDTable()
    return ActiveMCPD
end

function MCPD_POLICE.GetImprisonedTable()
    return ImprisonedPlayers
end

function MCPD_POLICE.ReleaseFromPrison(ply, wasBribeOrWin)
    return ReleaseFromPrison(ply, wasBribeOrWin)
end

function MCPD_POLICE.SendPlayerToPrison(ply, offense)
    return SendPlayerToPrison(ply, offense)
end

function MCPD_POLICE.CountActiveMCPD()
    return CountActiveMCPD()
end

function MCPD_POLICE.AlertEntireForce(suspect)
    return AlertEntireMCPDForce(suspect)
end

function MCPD_POLICE.AlertNearbyForce(suspect, radius)
    return AlertNearbyMCPD(suspect, radius)
end

function MCPD_POLICE.FindReinforcementSpawnPos(targetEnt)
    return FindReinforcementSpawnPos(targetEnt)
end

function MCPD_POLICE.BreakAllSwatStandoffs()
    for ply, _ in pairs(ActiveSwatStandoffs) do
        if IsValid(ply) then
            BreakSwatStandoff(ply, "cleared")
        end
    end
    for ent, w in pairs(EntityWanted) do
        if IsValid(ent) and w then
            w.surrenderOpen     = false
            w.falseReportActive = false
            w.swatStandoffActive = false
            if ent:IsPlayer() then
                ClearPullOverState(ent)
            end
        end
    end
end

function MCPD_POLICE.ApplyAllMCPDRelationships()
    for npc, _ in pairs(ActiveMCPD) do
        if IsValid(npc) and npc:Health() > 0 then
            ApplyMCPDRelationships(npc)
        end
    end
end

function MCPD_POLICE.DespawnAllReinforcements()
    local removed = 0
    for npc, _ in pairs(ActiveMCPD) do
        if IsValid(npc) and (npc.MCPD_IsReinforcement or npc.MCPD_IsCivilWarSpawn) then
            npc:Remove()
            ActiveMCPD[npc] = nil
            removed = removed + 1
        end
    end
    for sol, _ in pairs(ActiveMilitarySoldiers) do
        if IsValid(sol) then
            sol:Remove()
            ActiveMilitarySoldiers[sol] = nil
            removed = removed + 1
        end
    end
    CountActiveMCPD()
    return removed
end

function MCPD_POLICE.ClearAllWanted(silent)
    local cleared = 0
    local toClear = {}
    for ent, w in pairs(EntityWanted) do
        if IsValid(ent) and (w.stars or 0) > 0 then
            toClear[#toClear + 1] = ent
        end
    end
    for _, ent in ipairs(toClear) do
        SetWantedLevel(ent, 0, false, "", silent == true, false, true)
        cleared = cleared + 1
    end
    return cleared
end

function MCPD_POLICE.ClearPlayerWanted(ply, silent)
    if not IsValid(ply) then return false end
    local w = EntityWanted[ply]
    local hadWanted = (w and (w.stars or 0) > 0) or (AfterSearchPlayers and AfterSearchPlayers[ply])
    if not hadWanted then return false end
    SetWantedLevel(ply, 0, false, "", silent == true, false, true)
    return true
end

function MCPD_POLICE.GetCleanEntityName(ent)
    if not IsValid(ent) then return "Unknown" end
    if ent:IsPlayer() then return ent:Nick() end
    if GetCleanNPCDisplayName and ent:IsNPC() then
        return GetCleanNPCDisplayName(ent)
    end
    return ent.PrintName or ent:GetClass()
end

function MCPD_POLICE.GetPlayerCash(ply)
    return GetPlayerCash(ply)
end

function MCPD_POLICE.GetPlayerBank(ply)
    return GetPlayerBank(ply)
end

function MCPD_POLICE.ChargeCopPayment(ply, cost, payMethod, note)
    return ChargeCopPayment(ply, cost, payMethod, note)
end

function MCPD_POLICE.GetBountyPayoffCost(ply)
    return CONFIG.BribeCost or 5000
end

MCPD_POLICE.PlayOneShot = function(...) return PlayMCPDOneShot(...) end

function MCPD_POLICE.SetMCPDWeapon(npc, state, wepClass, playDrawAnim)
    return SetMCPDWeapon(npc, state, wepClass, playDrawAnim)
end

function MCPD_POLICE.PlayOfficerVoice(npc, soundPath)
    return PlayOfficerVoice(npc, soundPath)
end

function MCPD_POLICE.ClearOfficerAnimLayer(npc, state)
    return ClearOfficerAnimLayer(npc, state)
end
