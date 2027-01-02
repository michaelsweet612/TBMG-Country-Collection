--[[===========================================================================
    MCPD Command Terminal & Civil War ("Judgment Waiver") Server Engine
    ---------------------------------------------------------------------------
    Part of "TbMg's Country Collection".

    1. Admin-Restricted MCPD Terminal backend:
       • Full searchable map database covering EVERY Player, stock/modded NPC,
         TBMG Civilian/Gang/Police unit, AND all TBMG Custom Scripted Creatures
         (Venus Flytrap, Deku Like, Fire Baba, Like Like, Ceiling Like Like,
         Furries, Giant Barnacle, Hydra Boss, Sand Barnacle, Headcrabs, etc.).
       • 100% FREE wanted level assignment & warrant clearing (no fees).
       • Automatic `npc_bullseye` target proxy for wanted custom SENT creatures
         so MCPD officers genuinely aim, pursue, and shoot them down!
       • Tactical unit spawner/despawner, Overwatch PA Console, Prison Manager,
         and City Peace Reset controls.
    2. Civil War ("Judgment Waiver") System:
       • Starts manually from MCPD Terminal OR automatically when > 15 wanted
         individuals exist simultaneously (toggleable in Hold-C TBMG Settings).
       • Top-of-screen banner + Overwatch voice locked strictly to
         `f_protectionresponse_5_spkr.wav` ("Judgment waiver now in effect").
       • Permanently locks & caps ALL civilians and players at 4 Stars.
       • Zero cop cars spawn (pursuits, roadblocks, and traffic suppressed).
       • Lethal shoot-on-sight only (zero arrests, surrenders, or standoffs).
       • Civilians automatically receive guns without warning and team up
         together against the police.
       • Continuous on-foot MCPD officer & SWAT respawning until ended manually
         at a terminal OR automatically once all wanted targets are gone!
===========================================================================--]]

if not SERVER then return end

MCPD_POLICE = MCPD_POLICE or {}

util.AddNetworkString("MCPD_Terminal_Open")
util.AddNetworkString("MCPD_Terminal_RequestList")
util.AddNetworkString("MCPD_Terminal_Snapshot")
util.AddNetworkString("MCPD_Terminal_Action")
util.AddNetworkString("MCPD_CivilWarState")
util.AddNetworkString("MCPD_Terminal_BroadcastPA")

local JUDGMENT_WAIVER_SND = "npc/overwatch/cityvoice/f_protectionresponse_5_spkr.wav"
local JUDGMENT_WAIVER_CAP = "Overwatch: Attention all ground protection teams: judgment waiver now in effect. Capital prosecution is discretionary."
local SOCIO_RESTORED_SND  = "npc/overwatch/radiovoice/sociostabilizationrestored.wav"
local SOCIO_RESTORED_CAP  = "Overwatch: Socio-stabilization restored."

-- ============================================================================
-- OVERWATCH PA CONSOLE CATALOG (STOCK HL2 AUDIO)
-- ============================================================================

local OVERWATCH_PA_PRESETS = {
    judgment_waiver = {
        sound   = JUDGMENT_WAIVER_SND,
        caption = JUDGMENT_WAIVER_CAP,
    },
    autonomous_judgment = {
        sound   = "npc/overwatch/cityvoice/f_protectionresponse_4_spkr.wav",
        caption = "Overwatch: Attention all ground protection teams: autonomous judgment is now in effect.",
    },
    local_unrest = {
        sound   = "npc/overwatch/cityvoice/f_localunrest_spkr.wav",
        caption = "Overwatch: Alert community ground protection units: local unrest structure detected.",
    },
    anticitizen = {
        sound   = "npc/overwatch/cityvoice/f_anticitizenreport_spkr.wav",
        caption = "Overwatch: Attention ground units: anti-citizen reported in this community. Code: lock, cauterize, stabilize.",
    },
    capital_malcompliance = {
        sound   = "npc/overwatch/cityvoice/f_capitalmalcompliance_spkr.wav",
        caption = "Overwatch: Individual: you are charged with capital malcompliance. Anti-citizen status approved.",
    },
    socio_endangerment = {
        sound   = "npc/overwatch/cityvoice/f_ceaseevasionlevelfive_spkr.wav",
        caption = "Overwatch: Individual: you are charged with socio-endangerment level five. Cease evasion immediately.",
    },
    socio_restored = {
        sound   = SOCIO_RESTORED_SND,
        caption = SOCIO_RESTORED_CAP,
    },
}

-- ============================================================================
-- CLEAN DISPLAY NAMES FOR CUSTOM TBMG SCRIPTED CREATURES & ENTITIES
-- ============================================================================

local TBMG_CREATURE_LABELS = {
    ent_tbmg_venus_flytrap     = "Venus Flytrap",
    ent_tbmg_giant_frog        = "Giant Bullfrog",
    ent_tbmg_big_furry         = "Big Furry",
    ent_tbmg_civilian_gobbler  = "Civilian Gobbler",
    ent_tbmg_highland_worm     = "Highland Worm (Boss)",
    ent_tbmg_queen_bee         = "Queen Bee (Boss)",
    ent_tbmg_killer_bee        = "Killer Bee",
    ent_tbmg_ouroboros         = "Ouroboros (Final Boss)",
    ent_tbmg_delta             = "Delta",
    ent_tbmg_lambda            = "Lambda",
    ent_tbmg_worm              = "Worm",
    ent_tbmg_honey_worm        = "Honey Worm",
    ent_tbmg_honey_bee         = "Honey Bee",
    ent_tbmg_harpy             = "Harpy",
    ent_tbmg_queen_harpy       = "Queen Harpy",
    ent_tbmg_lamia             = "Lamia",
    ent_tbmg_lamia_mage        = "Lamia Mage",
    ent_tbmg_arachne           = "Arachne",
    ent_tbmg_lizardman         = "Lizardman",
    ent_tbmg_lizardman_general = "Lizardman General",
    ent_tbmg_salamander        = "Salamander",
    ent_tbmg_cybele            = "Cybele",
    ent_tbmg_dryad             = "Dryad",
    ent_tbmg_undine            = "Undine",
    ent_tbmg_hungry_housewife  = "The Hungry Housewife",
    ent_tbmg_carnivorous_plant = "Carnivorous Plant",
    ent_tbmg_stalk_plant = "Carnivorous Stalk",
    ent_tbmg_carnivorous_platform = "Carnivorous Platform",
    ent_tbmg_juniper = "Juniper the Dragon",
    ent_zelda_dekulike         = "Deku Like",
    ent_zelda_firebaba         = "Fire Baba",
    ent_zelda_firebaba_head    = "Fire Baba (Detached Head)",
    ent_zelda_likelike         = "Like Like",
    ent_zelda_ceiling_likelike = "Ceiling Like Like",
    ent_barnacle_plant         = "Giant Barnacle Plant",
    ent_barnacle_hydra         = "Hydra Plant Boss",
    ent_barnacle_sand          = "Sand Barnacle",
    ent_tbmg_furry             = "The Furry",
    ent_tbmg_furry_hostile     = "Hostile Furry",
    ent_tbmg_headcrab_dumb     = "Dumb Headcrab",
    ent_tbmg_headcrab_smart    = "Smart Headcrab",
    ent_tbmg_suspicious_plant  = "Suspicious Bush",
    ent_tbmg_suspicious_flower = "Suspicious Flower",
    ent_tbmg_normal_plant      = "Normal Bush",
    ent_tbmg_the_g             = "The G",
    ent_tbmg_black_figure      = "Black Figure",
    ent_tbmg_missing_figure    = "Missing Figure",
}

-- Civil War Cop Gear Toggle (MCPD TERMINAL ONLY — intentionally NOT exposed in Hold-C Context Menu!)
CreateConVar("mcpd_civil_war_cop_gear", "1", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "MCPD Terminal Only: Civil War officers spawn WITH gear & weapons (1 = WITH gear [default], 0 = WITHOUT gear/items).", 0, 1)

function MCPD_POLICE.IsCivilWarCopGearEnabled()
    local cv = GetConVar("mcpd_civil_war_cop_gear")
    return (not cv) or cv:GetBool()
end

SetGlobalBool("MCPD_CivilWarCopGear", MCPD_POLICE.IsCivilWarCopGearEnabled())
cvars.AddChangeCallback("mcpd_civil_war_cop_gear", function(_, _, newVal)
    SetGlobalBool("MCPD_CivilWarCopGear", tonumber(newVal) ~= 0)
end, "MCPD_SyncCivilWarCopGear")

local TBMG_VEHICLE_LABELS = {
    ent_tbmg_truck_driver  = "TBMG Truck Driver",
    ent_tbmg_van           = "Civilian Van",
    ent_tbmg_civilian_car  = "Civilian Car",
    ent_tbmg_taxi          = "Taxi",
    ent_mcpd_suspect_car   = "Fleeing Suspect Car",
    ent_mcpd_cruiser       = "MCPD Patrol Cruiser",
    ent_mcpd_swat_van      = "MCPD SWAT Van",
    ent_mcpd_semi          = "MCPD Police Semi",
    ent_mcpd_apc           = "MCPD Combine APC",
    ent_mcpd_chopper       = "MCPD Combine Chopper",
}

-- ============================================================================
-- ADMIN ACCESS CHECK
-- ============================================================================

function MCPD_POLICE.IsTerminalAdmin(ply)
    if not IsValid(ply) or not ply:IsPlayer() then return false end
    if ply:IsAdmin() or ply:IsSuperAdmin() then return true end
    if TBMG_IsServerOwner and TBMG_IsServerOwner(ply) then return true end
    if MCPD_POLICE.IsPlayerOnDuty and MCPD_POLICE.IsPlayerOnDuty(ply) then return true end
    return false
end

-- ============================================================================
-- CUSTOM SCRIPTED ENTITY TARGET PROXY (ALLOWS MCPD TO SHOOT CUSTOM CREATURES!)
-- ============================================================================

local function EnsureCustomWantedBullseye(ent)
    if not IsValid(ent) or ent:IsPlayer() or ent:IsNPC() then return nil end
    -- Reuse the creature's native damage-forwarding Bullseye if it already has one!
    if IsValid(ent.Bullseye) then
        ent.Bullseye.MCPD_WantedProxyOwner = ent
        ent._MCPD_CustomWanted = true
        return ent.Bullseye
    end
    if IsValid(ent._MCPD_WantedBullseye) then
        return ent._MCPD_WantedBullseye
    end

    local bull = ents.Create("npc_bullseye")
    if not IsValid(bull) then return nil end

    local center = ent:WorldSpaceCenter()
    if center == vector_origin then center = ent:GetPos() + Vector(0, 0, 32) end
    bull:SetPos(center)
    bull:SetKeyValue("health", "999999")
    bull:SetKeyValue("minangle", "360")
    bull:SetKeyValue("mindist", "0")
    bull:SetKeyValue("spawnflags", "65536")
    bull:Spawn()
    bull:Activate()
    bull:SetParent(ent)
    bull:SetSolid(SOLID_BBOX)
    bull:SetCollisionBounds(Vector(-24, -24, -20), Vector(24, 24, 30))
    bull:SetCollisionGroup(COLLISION_GROUP_WEAPON)
    bull:SetNoDraw(true)
    bull.MCPD_WantedProxyOwner = ent
    bull.MCPD_IsProxyBullseye  = true

    ent._MCPD_WantedBullseye = bull
    ent._MCPD_CustomWanted   = true
    return bull
end

local function CleanupCustomWantedBullseye(ent)
    if not IsValid(ent) then return end
    if IsValid(ent._MCPD_WantedBullseye) then
        ent._MCPD_WantedBullseye:Remove()
        ent._MCPD_WantedBullseye = nil
    end
    ent._MCPD_CustomWanted = nil
end

hook.Add("EntityTakeDamage", "MCPD_CustomWantedProxyDamage", function(target, dmginfo)
    if not IsValid(target) or not target.MCPD_IsProxyBullseye then return end
    local owner = target.MCPD_WantedProxyOwner
    if not IsValid(owner) or owner.IsDead then
        target:Remove()
        return true
    end
    -- Forward police gunfire / blast damage directly into the custom scripted creature!
    local fwd = DamageInfo()
    fwd:SetDamage(math.max(1, dmginfo:GetDamage()))
    fwd:SetDamageType(dmginfo:GetDamageType())
    if IsValid(dmginfo:GetAttacker()) then fwd:SetAttacker(dmginfo:GetAttacker()) end
    if IsValid(dmginfo:GetInflictor()) then fwd:SetInflictor(dmginfo:GetInflictor()) end
    fwd:SetDamagePosition(dmginfo:GetDamagePosition())
    fwd:SetDamageForce(dmginfo:GetDamageForce())
    owner:TakeDamageInfo(fwd)

    -- Keep bullseye alive so officers keep shooting until the owner entity itself dies!
    target:SetHealth(999999)
    return true
end)

hook.Add("EntityRemoved", "MCPD_CustomWantedProxyCleanup", function(ent)
    if not IsValid(ent) then return end
    if IsValid(ent._MCPD_WantedBullseye) then
        ent._MCPD_WantedBullseye:Remove()
        ent._MCPD_WantedBullseye = nil
    end
end)

-- ============================================================================
-- ENTITY CLASSIFICATION & FULL MAP DATABASE SCANNER
-- ============================================================================

local function IsLivingCustomCreature(ent)
    if not IsValid(ent) or ent:IsPlayer() or ent:IsNPC() then return false end
    local cls = ent:GetClass()
    if TBMG_CREATURE_LABELS[cls] then
        if ent.IsDead then return false end
        if ent:GetMaxHealth() > 0 and ent:Health() <= 0 then return false end
        return true
    end
    if ent:IsNextBot() and ent:Health() > 0 then
        return true
    end
    return false
end

local function IsLivingTBMGVehicle(ent)
    if not IsValid(ent) or ent:IsPlayer() or ent:IsNPC() then return false end
    local cls = ent:GetClass()
    if TBMG_VEHICLE_LABELS[cls] and not ent.IsDestroyed and not ent.IsDead then
        return true
    end
    return false
end

local function IsScanableTarget(ent)
    if not IsValid(ent) then return false end
    if ent.MCPD_IsProxyBullseye or ent.BG_BullseyeOwner then return false end
    local cls = ent:GetClass()
    if cls == "npc_bullseye" then return false end

    if ent:IsPlayer() then
        return ent:Alive()
    end
    if ent:IsNPC() then
        return ent:Health() > 0
    end
    if IsLivingCustomCreature(ent) then
        return true
    end
    if IsLivingTBMGVehicle(ent) then
        return true
    end
    return false
end

local function ClassifyTarget(ent)
    local cls = ent:GetClass()
    if ent:IsPlayer() then
        return "player", ent:Nick()
    end
    if ent:IsNPC() then
        if ent.IsMCPDUnit or ent.IsMCPDMilitary or ent.MCPD_IsPrisonGuard then
            local name = (MCPD_POLICE.GetCleanEntityName and MCPD_POLICE.GetCleanEntityName(ent)) or cls
            -- server-side officer name for the terminal roster
            local full = ent.MCPD_OfficerName or ""
            if full ~= "" then name = name .. ": " .. full end
            return "police", name
        end
        local name = (MCPD_POLICE.GetCleanEntityName and MCPD_POLICE.GetCleanEntityName(ent)) or cls
        return "npc", name
    end
    if TBMG_CREATURE_LABELS[cls] then
        return "tbmg_creature", TBMG_CREATURE_LABELS[cls]
    end
    if ent:IsNextBot() then
        return "tbmg_creature", ent.PrintName or cls
    end
    if TBMG_VEHICLE_LABELS[cls] then
        return "vehicle", TBMG_VEHICLE_LABELS[cls]
    end
    return "other", ent.PrintName or cls
end

local function SetEntityWantedFree(ent, stars)
    if not IsValid(ent) or not IsScanableTarget(ent) then return false end
    if ent.IsMCPDUnit or ent.IsMCPDMilitary or ent.MCPD_IsPrisonGuard then return false end

    local civilWar = MCPD_POLICE.IsCivilWarActive and MCPD_POLICE.IsCivilWarActive() or false
    local maxCap = civilWar and 4 or 8
    stars = math.Clamp(math.floor(tonumber(stars) or 0), 0, maxCap)

    if not ent:IsPlayer() and not ent:IsNPC() then
        if stars > 0 then
            EnsureCustomWantedBullseye(ent)
        else
            CleanupCustomWantedBullseye(ent)
        end
    end

    if MCPD_POLICE.SetWantedLevel then
        MCPD_POLICE.SetWantedLevel(ent, stars, false, "", civilWar, false, true)
    end
    if stars > 0 and MCPD_POLICE.ApplyAllMCPDRelationships then
        MCPD_POLICE.ApplyAllMCPDRelationships()
    end
    return true
end

-- ============================================================================
-- CIVIL WAR ("JUDGMENT WAIVER") STATE MACHINE
-- ============================================================================

local CivilWarStartTime     = 0
local CivilWarNextOverwatch = 0
local CivilWarNextRespawn   = 0
local CivilWarHadNPCWanted  = false
local CivilWarNextSync      = 0
local CivilWarPermanent     = false

SetGlobalBool("MCPD_CivilWarPermanent", false)

function MCPD_POLICE.IsCivilWarPermanent()
    return GetGlobalBool("MCPD_CivilWarPermanent", false)
end

local function CountLivingWantedBreakdown()
    local totalWanted = 0
    local npcWanted   = 0
    local seen        = {}

    local wt = MCPD_POLICE.GetEntityWantedTable and MCPD_POLICE.GetEntityWantedTable() or {}
    for ent, w in pairs(wt) do
        if IsValid(ent) and (w.stars or 0) >= 1 and IsScanableTarget(ent) then
            if not (ent.IsMCPDUnit or ent.IsMCPDMilitary or ent.MCPD_IsPrisonGuard) then
                seen[ent] = true
                totalWanted = totalWanted + 1
                if not ent:IsPlayer() then
                    npcWanted = npcWanted + 1
                end
            end
        end
    end

    -- Also catch any NPC/entity flagged wanted via NWInt or innate RPG Gang status
    for _, ent in ipairs(ents.GetAll()) do
        if IsValid(ent) and not seen[ent] and IsScanableTarget(ent) then
            if not (ent.IsMCPDUnit or ent.IsMCPDMilitary or ent.MCPD_IsPrisonGuard) then
                local st = ent:GetNWInt("MCPD_WantedStars", 0)
                if st >= 1 then
                    seen[ent] = true
                    totalWanted = totalWanted + 1
                    if not ent:IsPlayer() then
                        npcWanted = npcWanted + 1
                    end
                end
            end
        end
    end

    return totalWanted, npcWanted
end

local function CountActiveMCPDFoot()
    local tbl = MCPD_POLICE.GetActiveMCPDTable and MCPD_POLICE.GetActiveMCPDTable() or {}
    local c = 0
    for npc, _ in pairs(tbl) do
        if IsValid(npc) and npc:Health() > 0 then
            c = c + 1
        end
    end
    return c
end

local function IsCivilianForCivilWar(ent)
    if not IsValid(ent) or not ent:IsNPC() or ent:Health() <= 0 then return false end
    if ent.IsMCPDUnit or ent.IsMCPDMilitary or ent.MCPD_IsPrisonGuard or ent.MCPD_IsProxyBullseye then return false end
    local cls = ent:GetClass()
    return cls == "npc_citizen" or cls == "npc_alyx" or cls == "npc_barney"
        or ent.IsTBMGCivilian or ent.IsSketchyGunDealer or ent.IsTBMGRPGGang
        or ent.IsGrigoriBrother or ent.IsGrigoriBrotherHostile
end

local function PickCivilWarFocusTarget()
    local targets = {}
    for _, ply in ipairs(player.GetAll()) do
        if IsValid(ply) and ply:Alive() then
            targets[#targets + 1] = ply
        end
    end
    for _, ent in ipairs(ents.GetAll()) do
        if IsValid(ent) and ent:IsNPC() and ent:Health() > 0 and not ent.IsMCPDUnit and not ent.IsMCPDMilitary then
            if ent:GetNWInt("MCPD_WantedStars", 0) >= 1 then
                targets[#targets + 1] = ent
            end
        end
    end
    if #targets == 0 then return nil end
    return targets[math.random(1, #targets)]
end

local function SpawnCivilWarFootUnits(countToSpawn)
    if not MCPD_POLICE.SpawnArmedOfficerAt then return 0 end
    local spawned = 0
    -- Mix of Patrol Corporals (2), Sergeants (3), and Tactical SWAT (5) — STRICTLY ON FOOT, ZERO COP CARS!
    local rankPool = { 2, 3, 3, 5, 5 }

    for _ = 1, countToSpawn do
        local focus = PickCivilWarFocusTarget()
        if not IsValid(focus) then break end

        local sp = MCPD_POLICE.FindReinforcementSpawnPos and MCPD_POLICE.FindReinforcementSpawnPos(focus) or nil
        if not sp then
            -- Fallback ring around the focus target
            for attempt = 1, 8 do
                local ang = math.Rand(0, math.pi * 2)
                local dist = math.Rand(620, 1250)
                local cand = focus:GetPos() + Vector(math.cos(ang) * dist, math.sin(ang) * dist, 120)
                local tr = util.TraceLine({
                    start  = cand,
                    endpos = cand - Vector(0, 0, 320),
                    mask   = MASK_NPCSOLID_BRUSHONLY,
                })
                if tr.Hit and not tr.StartSolid then
                    sp = tr.HitPos + Vector(0, 0, 8)
                    break
                end
            end
        end

        if sp then
            local rankNum = rankPool[math.random(1, #rankPool)]
            local noGear = not MCPD_POLICE.IsCivilWarCopGearEnabled()
            local cop = MCPD_POLICE.SpawnArmedOfficerAt(sp, rankNum, focus, noGear)
            if IsValid(cop) then
                cop.MCPD_IsCivilWarSpawn = true
                cop.MCPD_IsReinforcement = true
                spawned = spawned + 1
            end
        end
    end
    if spawned > 0 and MCPD_POLICE.CountActiveMCPD then
        MCPD_POLICE.CountActiveMCPD()
    end
    return spawned
end

local function BroadcastCivilWarNet(active, soundPath, captionText, reason, isRepeat)
    net.Start("MCPD_CivilWarState")
        net.WriteBool(active == true)
        net.WriteBool(isRepeat == true)
        net.WriteString(soundPath or "")
        net.WriteString(captionText or "")
        net.WriteString(reason or "")
    net.Broadcast()
end

function MCPD_POLICE.StartCivilWar(reason, initiatorPly, isPermanent)
    local wantPerm = (isPermanent == true)
    if MCPD_POLICE.IsCivilWarActive() then
        -- Allow upgrading an already-running Temporary Civil War straight into Permanent mode!
        if wantPerm and not CivilWarPermanent then
            CivilWarPermanent = true
            SetGlobalBool("MCPD_CivilWarPermanent", true)
            SetGlobalString("MCPD_CivilWarReason", tostring(reason or "manual_permanent"))
            for _, ply in ipairs(player.GetAll()) do
                if IsValid(ply) and TBMG_NotifyEvent then
                    TBMG_NotifyEvent(ply, "[MCPD] CIVIL WAR UPGRADED TO PERMANENT MODE — CIVIL WAR WILL NEVER END UNTIL STOPPED AT AN MCPD TERMINAL!")
                end
            end
            return true
        end
        return false
    end

    -- Cancel any active Apex Emergency Truce or SWAT Surrender Standoffs
    if MCPD_POLICE.EndEmergencyTruce and MCPD_POLICE.IsApexTruceActive and MCPD_POLICE.IsApexTruceActive() then
        MCPD_POLICE.EndEmergencyTruce()
    end
    if MCPD_POLICE.BreakAllSwatStandoffs then
        MCPD_POLICE.BreakAllSwatStandoffs()
    end

    local now = CurTime()
    CivilWarStartTime     = now
    CivilWarNextOverwatch = now + 38.0
    CivilWarNextRespawn   = now + 1.5
    CivilWarHadNPCWanted  = false
    CivilWarPermanent     = wantPerm

    SetGlobalBool("MCPD_CivilWarActive", true)
    SetGlobalBool("MCPD_CivilWarPermanent", CivilWarPermanent)
    SetGlobalFloat("MCPD_CivilWarStartTime", now)
    SetGlobalString("MCPD_CivilWarReason", tostring(reason or (CivilWarPermanent and "manual_permanent" or "manual")))

    -- Ensure an active foot-police presence immediately (NO cop cars!)
    local livePolice = CountActiveMCPDFoot()
    if livePolice < 4 then
        SpawnCivilWarFootUnits(4 - livePolice)
    end

    -- Trigger EVERYONE (all players + all living civilians/citizens + any already-wanted entities) to PERMANENT 4 STARS!
    for _, ply in ipairs(player.GetAll()) do
        if IsValid(ply) and ply:Alive() then
            if MCPD_POLICE.ReleaseFromPrison and MCPD_POLICE.GetImprisonedTable and MCPD_POLICE.GetImprisonedTable()[ply] then
                MCPD_POLICE.ReleaseFromPrison(ply, true)
            end
            if MCPD_POLICE.SetWantedLevel then
                MCPD_POLICE.SetWantedLevel(ply, 4, false, "", true, false, true)
            end
        end
    end

    local CIVIL_WAR_HOSTILE_CREATURES = {
        ent_tbmg_venus_flytrap     = true,
        ent_tbmg_giant_frog        = true,
        ent_tbmg_big_furry         = true,
        ent_tbmg_civilian_gobbler  = true,
        ent_tbmg_highland_worm     = true,
        ent_tbmg_queen_bee         = true,
        ent_tbmg_killer_bee        = true,
        ent_tbmg_ouroboros         = true,
        ent_tbmg_delta             = true,
        ent_tbmg_lambda            = true,
        ent_tbmg_worm              = true,
        ent_tbmg_honey_worm        = true,
        ent_tbmg_honey_bee         = true,
        ent_tbmg_harpy             = true,
        ent_tbmg_queen_harpy       = true,
        ent_tbmg_lamia             = true,
        ent_tbmg_lamia_mage        = true,
        ent_tbmg_arachne           = true,
        ent_tbmg_lizardman         = true,
        ent_tbmg_lizardman_general = true,
        ent_tbmg_salamander        = true,
        ent_tbmg_cybele            = true,
        ent_tbmg_dryad             = true,
        ent_tbmg_undine            = true,
        ent_tbmg_hungry_housewife  = true,
        ent_tbmg_carnivorous_plant = true,
        ent_tbmg_stalk_plant       = true,
        ent_tbmg_carnivorous_platform       = true,
        ent_zelda_likelike         = true,
        ent_zelda_ceiling_likelike = true,
        ent_zelda_dekulike         = true,
        ent_zelda_firebaba         = true,
        ent_zelda_firebaba_head    = true,
        ent_barnacle_plant         = true,
        ent_barnacle_sand          = true,
        ent_tbmg_furry_hostile     = true,
        npc_leech                  = true,
        npc_barnacle               = true,
    }

    for _, ent in ipairs(ents.GetAll()) do
        if IsValid(ent) then
            if IsCivilianForCivilWar(ent) then
                CivilWarHadNPCWanted = true
                if MCPD_POLICE.SetWantedLevel then
                    MCPD_POLICE.SetWantedLevel(ent, 4, false, "", true, false, true)
                end
            elseif CIVIL_WAR_HOSTILE_CREATURES[ent:GetClass()] and not ent.IsDead then
                SetEntityWantedFree(ent, 4)
            elseif (ent:IsNPC() or ent._MCPD_CustomWanted) and not ent.IsMCPDUnit and not ent.IsMCPDMilitary and not ent.MCPD_IsProxyBullseye then
                local st = ent:GetNWInt("MCPD_WantedStars", 0)
                if st >= 1 then
                    CivilWarHadNPCWanted = true
                    if MCPD_POLICE.SetWantedLevel then
                        MCPD_POLICE.SetWantedLevel(ent, 4, false, "", true, false, true)
                    end
                end
            end
        end
    end

    -- Automatically arm ALL civilians without warning & unite them against the MCPD!
    if TBMG_CIVILIANS and TBMG_CIVILIANS.ArmAllForCivilWar then
        TBMG_CIVILIANS.ArmAllForCivilWar()
    end

    -- Enforce immediate shoot-on-sight lethal police aggression
    if MCPD_POLICE.ApplyAllMCPDRelationships then
        MCPD_POLICE.ApplyAllMCPDRelationships()
    end

    local totalW, npcW = CountLivingWantedBreakdown()
    if npcW > 0 then CivilWarHadNPCWanted = true end
    SetGlobalInt("MCPD_CivilWarWantedCount", totalW)
    SetGlobalInt("MCPD_CivilWarNPCWantedCount", npcW)

    -- Broadcast dramatic top-screen banner & exclusive Overwatch Judgment Waiver voice!
    BroadcastCivilWarNet(true, JUDGMENT_WAIVER_SND, JUDGMENT_WAIVER_CAP, reason or "manual", false)

    local msg
    if CivilWarPermanent then
        msg = "[MCPD] PERMANENT CIVIL WAR HAS NOW STARTED — IT WILL NEVER END! JUDGMENT WAIVER IS NOW IN EFFECT! (Stop manually at MCPD Terminal)"
    elseif reason == "auto_threshold" then
        msg = "[MCPD] OVER 15 WANTED INDIVIDUALS DETECTED! TEMPORARY CIVIL WAR HAS NOW STARTED — JUDGMENT WAIVER IS NOW IN EFFECT!"
    else
        msg = "[MCPD] TEMPORARY CIVIL WAR HAS NOW STARTED — JUDGMENT WAIVER IS NOW IN EFFECT! (All civilians & players locked at 4★)"
    end
    for _, ply in ipairs(player.GetAll()) do
        if IsValid(ply) and TBMG_NotifyEvent then
            TBMG_NotifyEvent(ply, msg)
        end
    end
    return true
end

function MCPD_POLICE.EndCivilWar(reason, initiatorPly)
    if not MCPD_POLICE.IsCivilWarActive() then return false end

    CivilWarPermanent = false
    SetGlobalBool("MCPD_CivilWarActive", false)
    SetGlobalBool("MCPD_CivilWarPermanent", false)
    SetGlobalInt("MCPD_CivilWarWantedCount", 0)
    SetGlobalInt("MCPD_CivilWarNPCWantedCount", 0)
    CivilWarHadNPCWanted = false

    -- Clear all warrants cleanly & disarm Civil War civilians back to peaceful behavior
    if MCPD_POLICE.ClearAllWanted then
        MCPD_POLICE.ClearAllWanted(true)
    end
    if TBMG_CIVILIANS and TBMG_CIVILIANS.RestoreFromCivilWar then
        TBMG_CIVILIANS.RestoreFromCivilWar()
    end
    if MCPD_POLICE.ApplyAllMCPDRelationships then
        MCPD_POLICE.ApplyAllMCPDRelationships()
    end

    BroadcastCivilWarNet(false, SOCIO_RESTORED_SND, SOCIO_RESTORED_CAP, reason or "manual", false)

    local msg = (reason == "no_wanted_left")
        and "[MCPD] All wanted individuals eliminated — Civil War has ended! Socio-stabilization restored."
        or "[MCPD] Civil War deactivated from MCPD Terminal — everything is returning to normal!"
    for _, ply in ipairs(player.GetAll()) do
        if IsValid(ply) and TBMG_NotifyEvent then
            TBMG_NotifyEvent(ply, msg)
        end
    end
    return true
end

-- Keep newly respawned players & newly spawned civilians synced during Civil War!
hook.Add("PlayerSpawn", "MCPD_CivilWar_PlayerRespawn", function(ply)
    if not MCPD_POLICE.IsCivilWarActive() then return end
    timer.Simple(0.6, function()
        if not IsValid(ply) or not ply:Alive() or not MCPD_POLICE.IsCivilWarActive() then return end
        if MCPD_POLICE.SetWantedLevel then
            MCPD_POLICE.SetWantedLevel(ply, 4, false, "", true, false, true)
        end
        if MCPD_POLICE.ApplyAllMCPDRelationships then
            MCPD_POLICE.ApplyAllMCPDRelationships()
        end
    end)
end)

hook.Add("OnEntityCreated", "MCPD_CivilWar_NewCivilianJoin", function(ent)
    if not MCPD_POLICE.IsCivilWarActive() then return end
    timer.Simple(0.45, function()
        if not IsValid(ent) or not MCPD_POLICE.IsCivilWarActive() then return end
        if IsCivilianForCivilWar(ent) then
            CivilWarHadNPCWanted = true
            if MCPD_POLICE.SetWantedLevel then
                MCPD_POLICE.SetWantedLevel(ent, 4, false, "", true, false, true)
            end
            if TBMG_CIVILIANS and TBMG_CIVILIANS.ArmSingleForCivilWar then
                TBMG_CIVILIANS.ArmSingleForCivilWar(ent)
            end
        end
    end)
end)

-- ============================================================================
-- MAIN CIVIL WAR MONITOR & CONTINUOUS FOOT-POLICE RESPAWN LOOP (1.0s TICK)
-- ============================================================================

hook.Add("Think", "MCPD_CivilWar_ManagerThink", function()
    local now = CurTime()
    if now < CivilWarNextSync then return end
    CivilWarNextSync = now + 1.0

    local totalWanted, npcWanted = CountLivingWantedBreakdown()
    SetGlobalInt("MCPD_CivilWarWantedCount", totalWanted)
    SetGlobalInt("MCPD_CivilWarNPCWantedCount", npcWanted)

    local isCW = MCPD_POLICE.IsCivilWarActive()

    if not isCW then
        -- Automatic trigger when > 15 wanted individuals exist (toggleable in Hold-C TBMG Settings!)
        local cvAuto = GetConVar("mcpd_civil_war_auto")
        local autoEnabled = (not cvAuto) or cvAuto:GetBool()
        if autoEnabled and totalWanted > 15 then
            MCPD_POLICE.StartCivilWar("auto_threshold")
        end
        return
    end

    -- === CIVIL WAR ACTIVE LOOP ===
    if npcWanted > 0 then
        CivilWarHadNPCWanted = true
    end

    -- Enforce permanent 4★ lock on all living players & civilians, and keep all civilians armed & allied!
    for _, ply in ipairs(player.GetAll()) do
        if IsValid(ply) and ply:Alive() then
            local st = ply:GetNWInt("MCPD_WantedStars", 0)
            if st ~= 4 and MCPD_POLICE.SetWantedLevel then
                MCPD_POLICE.SetWantedLevel(ply, 4, false, "", true, false, true)
            end
        end
    end
    for _, ent in ipairs(ents.GetAll()) do
        if IsValid(ent) and IsCivilianForCivilWar(ent) then
            local st = ent:GetNWInt("MCPD_WantedStars", 0)
            if st ~= 4 and MCPD_POLICE.SetWantedLevel then
                MCPD_POLICE.SetWantedLevel(ent, 4, false, "", true, false, true)
            end
            if (not ent._TBMG_CivilWarArmed or not IsValid(ent:GetActiveWeapon())) and TBMG_CIVILIANS and TBMG_CIVILIANS.ArmSingleForCivilWar then
                TBMG_CIVILIANS.ArmSingleForCivilWar(ent)
            end
        end
    end

    -- Auto-End Check (ONLY in Temporary Civil War! Permanent Civil War NEVER auto-ends!):
    --   • If wanted NPCs/civilians/creatures existed -> ends automatically as soon as 0 remain!
    --   • If started on an empty map with only players -> ends automatically once 0 wanted remain!
    if (not CivilWarPermanent) and (now - CivilWarStartTime) >= 5.0 then
        if (CivilWarHadNPCWanted and npcWanted == 0) or ((not CivilWarHadNPCWanted) and totalWanted == 0) then
            MCPD_POLICE.EndCivilWar("no_wanted_left")
            return
        end
    end

    -- Overwatch ONLY broadcasts Judgment Waiver periodically during Civil War
    if now >= CivilWarNextOverwatch then
        CivilWarNextOverwatch = now + math.Rand(36.0, 44.0)
        BroadcastCivilWarNet(true, JUDGMENT_WAIVER_SND, JUDGMENT_WAIVER_CAP, "repeat", true)
    end

    -- Continuous On-Foot Police Respawning until Civil War ends (ZERO cop cars!)
    if now >= CivilWarNextRespawn and not (TBMG_IsAIDisabled and TBMG_IsAIDisabled()) then
        CivilWarNextRespawn = now + 3.5
        local cvCap = GetConVar("mcpd_civil_war_police_cap")
        local cap = math.Clamp(cvCap and cvCap:GetInt() or 12, 4, 24)
        local livePolice = CountActiveMCPDFoot()
        if livePolice < cap then
            local batch = math.min(3, cap - livePolice)
            SpawnCivilWarFootUnits(batch)
            if MCPD_POLICE.ApplyAllMCPDRelationships then
                MCPD_POLICE.ApplyAllMCPDRelationships()
            end
        end
    end
end)

-- ============================================================================
-- TERMINAL SNAPSHOT BUILDER & NETWORK HANDLERS
-- ============================================================================

function MCPD_POLICE.SendTerminalSnapshot(ply, terminalEnt, openUI)
    if not MCPD_POLICE.IsTerminalAdmin(ply) then return end

    local origin = IsValid(terminalEnt) and terminalEnt:GetPos() or ply:GetPos()
    local rows = {}

    for _, ent in ipairs(ents.GetAll()) do
        if IsValid(ent) and IsScanableTarget(ent) then
            local cat, name = ClassifyTarget(ent)
            local stars = ent:GetNWInt("MCPD_WantedStars", 0)
            if ent:IsNPC() and ent.IsTBMGRPGGang then
                stars = math.max(stars, MCPD_POLICE.IsCivilWarActive() and 4 or 5)
            end
            local dist = math.floor(ent:GetPos():Distance(origin))
            rows[#rows + 1] = {
                idx   = ent:EntIndex(),
                name  = tostring(name or ent:GetClass()),
                cls   = ent:GetClass(),
                cat   = cat,
                stars = math.Clamp(stars, 0, 8),
                dist  = dist,
            }
        end
    end

    -- Sort wanted first, then players, then creatures/NPCs by distance
    table.sort(rows, function(a, b)
        if (a.stars > 0) ~= (b.stars > 0) then return a.stars > b.stars end
        if a.stars ~= b.stars then return a.stars > b.stars end
        if (a.cat == "player") ~= (b.cat == "player") then return a.cat == "player" end
        return a.dist < b.dist
    end)

    -- Bound list cleanly to 220 entries so net packets stay crisp & tiny
    local sendCount = math.min(#rows, 220)

    -- Collect active prisoners
    local prisoners = {}
    local impTbl = MCPD_POLICE.GetImprisonedTable and MCPD_POLICE.GetImprisonedTable() or {}
    local now = CurTime()
    for p, pData in pairs(impTbl) do
        if IsValid(p) and pData then
            prisoners[#prisoners + 1] = {
                idx = p:EntIndex(),
                name = p:Nick(),
                rem = math.max(0, math.floor((pData.releaseTime or now) - now)),
            }
        end
    end

    local totalW, npcW = CountLivingWantedBreakdown()
    local livePolice = CountActiveMCPDFoot()

    net.Start(openUI and "MCPD_Terminal_Open" or "MCPD_Terminal_Snapshot")
        net.WriteEntity(IsValid(terminalEnt) and terminalEnt or NULL)
        net.WriteBool(MCPD_POLICE.IsCivilWarActive())
        net.WriteBool(CivilWarPermanent == true)
        net.WriteUInt(math.min(totalW, 1023), 10)
        net.WriteUInt(math.min(npcW, 1023), 10)
        net.WriteUInt(math.min(livePolice, 1023), 10)
        net.WriteUInt(#prisoners, 8)
        for i = 1, #prisoners do
            local pr = prisoners[i]
            net.WriteUInt(pr.idx, 16)
            net.WriteString(pr.name)
            net.WriteUInt(math.min(pr.rem, 65535), 16)
        end
        net.WriteUInt(sendCount, 9)
        for i = 1, sendCount do
            local r = rows[i]
            net.WriteUInt(r.idx, 16)
            net.WriteString(string.sub(r.name, 1, 64))
            net.WriteString(string.sub(r.cls, 1, 48))
            net.WriteString(r.cat)
            net.WriteUInt(r.stars, 4)
            net.WriteUInt(math.min(r.dist, 65535), 16)
        end
    net.Send(ply)
end

net.Receive("MCPD_Terminal_RequestList", function(_, ply)
    if not MCPD_POLICE.IsTerminalAdmin(ply) then return end
    local term = net.ReadEntity()
    MCPD_POLICE.SendTerminalSnapshot(ply, term, false)
end)

local function FindSafeSpawnNear(anchorEnt, ply)
    local base = IsValid(anchorEnt) and anchorEnt or ply
    local fwd = base:GetForward()
    fwd.z = 0
    if fwd:LengthSqr() < 0.01 then fwd = Vector(1, 0, 0) else fwd:Normalize() end
    local right = Vector(-fwd.y, fwd.x, 0)

    for attempt = 1, 10 do
        local dist = (attempt <= 4) and math.Rand(140, 260) or math.Rand(240, 460)
        local ang = math.Rand(0, math.pi * 2)
        local cand = base:GetPos() + Vector(math.cos(ang) * dist, math.sin(ang) * dist, 96)
        local tr = util.TraceLine({
            start  = cand,
            endpos = cand - Vector(0, 0, 260),
            filter = { anchorEnt, ply },
            mask   = MASK_NPCSOLID_BRUSHONLY,
        })
        if tr.Hit and not tr.StartSolid then
            return tr.HitPos + Vector(0, 0, 8), (ply:GetPos() - tr.HitPos):Angle().y
        end
    end
    return base:GetPos() + fwd * 140 + right * math.Rand(-60, 60) + Vector(0, 0, 12), base:GetAngles().y
end

net.Receive("MCPD_Terminal_Action", function(_, ply)
    if not MCPD_POLICE.IsTerminalAdmin(ply) then
        if IsValid(ply) then
            ply:EmitSound("buttons/button10.wav", 70, 95)
            ply:ChatPrint("[MCPD Terminal] ACCESS DENIED — Admin privileges required.")
        end
        return
    end

    local term   = net.ReadEntity()
    local action = net.ReadString()
    local argInt = net.ReadInt(32)
    local argStr = net.ReadString()

    local isCW = MCPD_POLICE.IsCivilWarActive()

    if action == "set_stars" then
        local target = Entity(argInt)
        local stars  = tonumber(argStr) or 0
        if SetEntityWantedFree(target, stars) then
            local _, cleanName = ClassifyTarget(target)
            if TBMG_NotifyAdmin then
                local shown = isCW and math.min(stars, 4) or stars
                TBMG_NotifyAdmin(ply, "[MCPD Terminal] Set " .. cleanName .. " to " .. shown .. "★ Wanted (FREE).")
            end
        end

    elseif action == "dispatch_to" then
        local target = Entity(argInt)
        if IsValid(target) and IsScanableTarget(target) then
            if target:GetNWInt("MCPD_WantedStars", 0) < 2 then
                SetEntityWantedFree(target, isCW and 4 or 3)
            end
            if CountActiveMCPDFoot() == 0 and MCPD_POLICE.SpawnArmedOfficerAt then
                for _ = 1, 2 do
                    local sp = FindSafeSpawnNear(term, ply)
                    local cop = MCPD_POLICE.SpawnArmedOfficerAt(sp, 3, target)
                    if IsValid(cop) then cop.MCPD_IsReinforcement = true end
                end
            end
            if MCPD_POLICE.AlertEntireForce then
                MCPD_POLICE.AlertEntireForce(target)
            end
            local _, cleanName = ClassifyTarget(target)
            if TBMG_NotifyAdmin then
                TBMG_NotifyAdmin(ply, "[MCPD Terminal] Dispatched MCPD units to apprehend/engage " .. cleanName .. "!")
            end
        end

    elseif action == "make_random_wanted" then
        local stars = math.Clamp(tonumber(argStr) or 3, 1, isCW and 4 or 8)
        local pool = {}
        for _, ent in ipairs(ents.GetAll()) do
            if IsValid(ent) and IsScanableTarget(ent) and not ent:IsPlayer()
                and not (ent.IsMCPDUnit or ent.IsMCPDMilitary or ent.MCPD_IsPrisonGuard)
                and ent:GetNWInt("MCPD_WantedStars", 0) == 0
            then
                pool[#pool + 1] = ent
            end
        end
        if #pool > 0 then
            local pick = pool[math.random(1, #pool)]
            SetEntityWantedFree(pick, stars)
            local _, cleanName = ClassifyTarget(pick)
            if TBMG_NotifyAdmin then
                TBMG_NotifyAdmin(ply, "[MCPD Terminal] Marked random target " .. cleanName .. " as " .. stars .. "★ Wanted (FREE)!")
            end
        else
            if TBMG_NotifyAdmin then
                TBMG_NotifyAdmin(ply, "[MCPD Terminal] No non-wanted NPCs or creatures found on the map.")
            end
        end

    elseif action == "make_all_civs_wanted" then
        local stars = math.Clamp(tonumber(argStr) or 4, 1, isCW and 4 or 8)
        local cnt = 0
        for _, ent in ipairs(ents.GetAll()) do
            if IsValid(ent) and IsCivilianForCivilWar(ent) then
                if SetEntityWantedFree(ent, stars) then cnt = cnt + 1 end
            end
        end
        if TBMG_NotifyAdmin then
            TBMG_NotifyAdmin(ply, "[MCPD Terminal] Marked " .. cnt .. " civilian(s) as " .. stars .. "★ Wanted (FREE)!")
        end

    elseif action == "make_all_creatures_wanted" then
        local stars = math.Clamp(tonumber(argStr) or 4, 1, isCW and 4 or 8)
        local cnt = 0
        for _, ent in ipairs(ents.GetAll()) do
            if IsValid(ent) and IsLivingCustomCreature(ent) then
                if SetEntityWantedFree(ent, stars) then cnt = cnt + 1 end
            end
        end
        if TBMG_NotifyAdmin then
            TBMG_NotifyAdmin(ply, "[MCPD Terminal] Marked " .. cnt .. " TBMG creature(s) as " .. stars .. "★ Wanted (FREE)!")
        end

    elseif action == "clear_all_wanted" then
        if isCW then
            MCPD_POLICE.EndCivilWar("manual", ply)
        elseif MCPD_POLICE.ClearAllWanted then
            local cleared = MCPD_POLICE.ClearAllWanted(false)
            if TBMG_NotifyAdmin then
                TBMG_NotifyAdmin(ply, "[MCPD Terminal] Cleared " .. cleared .. " active warrant(s) map-wide.")
            end
        end

    elseif action == "civil_war_start" then
        MCPD_POLICE.StartCivilWar("manual", ply, false)

    elseif action == "civil_war_start_permanent" then
        MCPD_POLICE.StartCivilWar("manual_permanent", ply, true)

    elseif action == "civil_war_stop" then
        MCPD_POLICE.EndCivilWar("manual", ply)

    elseif action == "set_civil_war_auto" then
        RunConsoleCommand("mcpd_civil_war_auto", (argInt ~= 0) and "1" or "0")

    elseif action == "set_civil_war_cop_gear" then
        local enabled = (argInt ~= 0)
        RunConsoleCommand("mcpd_civil_war_cop_gear", enabled and "1" or "0")
        SetGlobalBool("MCPD_CivilWarCopGear", enabled)
        if TBMG_NotifyAdmin then
            TBMG_NotifyAdmin(ply, "[MCPD Terminal] Civil War MCPD officers will now spawn " .. (enabled and "WITH gear & weapons." or "WITHOUT gear / items."))
        end

    elseif action == "set_civil_war_cap" then
        RunConsoleCommand("mcpd_civil_war_police_cap", tostring(math.Clamp(argInt, 4, 24)))

    elseif action == "spawn_unit" then
        local uType = argStr
        local isVehicleSpawn = (uType == "cruiser" or uType == "swat_van" or uType == "apc" or uType == "chopper")
        if isCW and isVehicleSpawn then
            if TBMG_NotifyAdmin then
                TBMG_NotifyAdmin(ply, "[MCPD Terminal] Police vehicles are disabled while Civil War (Judgment Waiver) is active!")
            end
        elseif uType == "patrol_squad" and MCPD_POLICE.SpawnArmedOfficerAt then
            for i = 1, 3 do
                local sp = FindSafeSpawnNear(term, ply)
                local cop = MCPD_POLICE.SpawnArmedOfficerAt(sp, (i == 3) and 3 or 2, nil)
                if IsValid(cop) then cop.MCPD_IsReinforcement = true end
            end
            if TBMG_NotifyAdmin then TBMG_NotifyAdmin(ply, "[MCPD Terminal] Deployed 3-Officer MCPD Patrol Squad.") end
        elseif uType == "swat_squad" and MCPD_POLICE.SpawnArmedOfficerAt then
            for _ = 1, 3 do
                local sp = FindSafeSpawnNear(term, ply)
                local cop = MCPD_POLICE.SpawnArmedOfficerAt(sp, 5, nil)
                if IsValid(cop) then cop.MCPD_IsReinforcement = true end
            end
            if TBMG_NotifyAdmin then TBMG_NotifyAdmin(ply, "[MCPD Terminal] Deployed 3-Officer MCPD SWAT Strike Team.") end
        elseif uType == "juggernaut" and MCPD_POLICE.SpawnArmedOfficerAt then
            local sp = FindSafeSpawnNear(term, ply)
            local cop = MCPD_POLICE.SpawnArmedOfficerAt(sp, 4, nil)
            if IsValid(cop) then cop.MCPD_IsReinforcement = true end
            if TBMG_NotifyAdmin then TBMG_NotifyAdmin(ply, "[MCPD Terminal] Deployed MCPD Bulletproof Juggernaut.") end
        elseif uType == "undercover" and MCPD_POLICE.SpawnArmedOfficerAt then
            local sp = FindSafeSpawnNear(term, ply)
            local cop = MCPD_POLICE.SpawnArmedOfficerAt(sp, 7, nil)
            if IsValid(cop) then cop.MCPD_IsReinforcement = true end
            if TBMG_NotifyAdmin then TBMG_NotifyAdmin(ply, "[MCPD Terminal] Deployed MCPD Undercover Officer.") end
        elseif uType == "manhack_swarm" then
            for _ = 1, 3 do
                local sp = FindSafeSpawnNear(term, ply) + Vector(0, 0, 54)
                local mh = ents.Create("npc_manhack")
                if IsValid(mh) then
                    mh:SetPos(sp)
                    mh:Spawn()
                    mh:Activate()
                    mh.IsMCPDUnit = true
                end
            end
            if TBMG_NotifyAdmin then TBMG_NotifyAdmin(ply, "[MCPD Terminal] Released MCPD Manhack Swarm (x3).") end
        elseif uType == "cruiser" or uType == "swat_van" or uType == "apc" or uType == "chopper" then
            local clsMap = {
                cruiser  = "ent_mcpd_cruiser",
                swat_van = "ent_mcpd_swat_van",
                apc      = "ent_mcpd_apc",
                chopper  = "ent_mcpd_chopper",
            }
            local sp, yaw = FindSafeSpawnNear(term, ply)
            local veh = ents.Create(clsMap[uType])
            if IsValid(veh) then
                veh:SetPos(sp + Vector(0, 0, (uType == "chopper") and 220 or 26))
                veh:SetAngles(Angle(0, yaw - 90, 0))
                veh:Spawn()
                veh:Activate()
                if TBMG_NotifyAdmin then TBMG_NotifyAdmin(ply, "[MCPD Terminal] Deployed " .. (TBMG_VEHICLE_LABELS[clsMap[uType]] or uType) .. ".") end
            end
        end
        if MCPD_POLICE.ApplyAllMCPDRelationships then MCPD_POLICE.ApplyAllMCPDRelationships() end

    elseif action == "despawn_reinforcements" then
        local removed = MCPD_POLICE.DespawnAllReinforcements and MCPD_POLICE.DespawnAllReinforcements() or 0
        if TBMG_NotifyAdmin then
            TBMG_NotifyAdmin(ply, "[MCPD Terminal] Recalled & removed " .. removed .. " reinforcement unit(s).")
        end

    elseif action == "heal_all_police" then
        local tbl = MCPD_POLICE.GetActiveMCPDTable and MCPD_POLICE.GetActiveMCPDTable() or {}
        local n = 0
        for npc, _ in pairs(tbl) do
            if IsValid(npc) and npc:Health() > 0 then
                npc:SetHealth(math.max(npc:GetMaxHealth() or 100, 100))
                n = n + 1
            end
        end
        if TBMG_NotifyAdmin then
            TBMG_NotifyAdmin(ply, "[MCPD Terminal] Restored full health to " .. n .. " active MCPD officer(s).")
        end

    elseif action == "toggle_reinforcements" then
        local cv = GetConVar("mcpd_reinforcements")
        local nextVal = (cv and cv:GetBool()) and "0" or "1"
        RunConsoleCommand("mcpd_reinforcements", nextVal)

    elseif action == "toggle_mcpd_duty" then
        if MCPD_POLICE.SetPlayerOfficerDuty then
            MCPD_POLICE.SetPlayerOfficerDuty(ply, not ply:GetNWBool("MCPD_PlayerOnDuty", false))
        end

    elseif action == "broadcast_pa" then
        local presetKey = isCW and "judgment_waiver" or argStr
        local preset = OVERWATCH_PA_PRESETS[presetKey]
        if preset then
            net.Start("MCPD_Terminal_BroadcastPA")
                net.WriteString(preset.sound)
                net.WriteString(preset.caption)
            net.Broadcast()
        end

    elseif action == "prison_release" then
        local target = Entity(argInt)
        if IsValid(target) and target:IsPlayer() and MCPD_POLICE.ReleaseFromPrison then
            MCPD_POLICE.ReleaseFromPrison(target, true)
            if TBMG_NotifyAdmin then
                TBMG_NotifyAdmin(ply, "[MCPD Terminal] Released " .. target:Nick() .. " from MCPD Prison.")
            end
        end

    elseif action == "prison_imprison" then
        local target = Entity(argInt)
        if IsValid(target) and target:IsPlayer() and target:Alive() and MCPD_POLICE.SendPlayerToPrison then
            MCPD_POLICE.SendPlayerToPrison(target, "terminal_warrant")
            if TBMG_NotifyAdmin then
                TBMG_NotifyAdmin(ply, "[MCPD Terminal] Sent " .. target:Nick() .. " to MCPD Prison.")
            end
        end

    elseif action == "peace_reset" then
        if isCW then
            MCPD_POLICE.EndCivilWar("manual", ply)
        else
            if MCPD_POLICE.ClearAllWanted then MCPD_POLICE.ClearAllWanted(false) end
            if TBMG_CIVILIANS and TBMG_CIVILIANS.RestoreFromCivilWar then TBMG_CIVILIANS.RestoreFromCivilWar() end
        end
        if MCPD_POLICE.BreakAllSwatStandoffs then MCPD_POLICE.BreakAllSwatStandoffs() end
        if MCPD_POLICE.ApplyAllMCPDRelationships then MCPD_POLICE.ApplyAllMCPDRelationships() end
        if TBMG_NotifyAdmin then
            TBMG_NotifyAdmin(ply, "[MCPD Terminal] Full City Peace Reset executed — all warrants cleared & calm restored!")
        end
    end

    -- Push fresh snapshot immediately back to the admin's open terminal UI
    timer.Simple(0.08, function()
        if IsValid(ply) then
            MCPD_POLICE.SendTerminalSnapshot(ply, term, false)
        end
    end)
end)
