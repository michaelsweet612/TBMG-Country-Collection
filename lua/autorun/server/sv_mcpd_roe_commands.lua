--[[===========================================================================
    MCPD Rules of Engagement (ROE) Punishments, AI Reason Analyzer,
    MCPD-Only Duty Commands, & Configurable-ETA Backup Dispatch
    ---------------------------------------------------------------------------
    Part of "TbMg's Country Collection".
      1. ROE Punishments (`tbmg_mcpd_roe_punishments`, default ON):
         • Friendly fire on any MCPD officer prints exact red warning in chat
           & adds +1 ROE warning (out of 5).
         • Shooting an innocent civilian while on duty opens the Dispatcher
           ROE Justification popup demanding an explanation.
         • Server-side Text AI Analyzer evaluates the typed explanation and
           decides (with realistic randomness) whether it sounds reasonable.
         • Clicking the [X] button immediately or ignoring the popup until
           timeout IMMEDIATELY issues Warning #5 -> fired from MCPD & given
           5 Stars Wanted!
         • Reaching 5 warnings automatically kicks the player off MCPD duty
           and assigns 5 Stars Wanted!
      2. MCPD-Only Duty Commands (Chat !cmd / /cmd, Console, Context Menu,
         & Portable MDT iPad):
         • Non-MCPD players receive exact red chat error:
           "You are currently not on MCPD. This command is Unavailable unless you join."
         • !reportbody / mcpd_report_body       — Report a dead body -> EMS / Coroner
         • !backup / mcpd_request_backup        — Request backup with ETA (`tbmg_mcpd_backup_eta`, default 15s)
         • !reportsuspect / mcpd_report_suspect — Flag suspicious civilian & alert MCPD
         • !terminal / mcpd_open_terminal       — Open portable MCPD Command Terminal
===========================================================================--]]

if not SERVER then return end

MCPD_POLICE = MCPD_POLICE or {}

util.AddNetworkString("MCPD_RedChat")
util.AddNetworkString("MCPD_DispatchChat")
util.AddNetworkString("MCPD_RadioBroadcast")
util.AddNetworkString("MCPD_ROE_OpenPopup")
util.AddNetworkString("MCPD_ROE_SubmitReason")
util.AddNetworkString("MCPD_ROE_ForceClose")

local MAX_ROE_WARNINGS     = 5
local ROE_POPUP_DURATION   = 24
local RED_MSG_OFFICER_FF   = "Hey, watcher, you are about to lose your job if you shoot an MCPD officer. These actions reflect on your entire history and criminal record. Watch yourself."
local RED_MSG_NOT_ON_MCPD  = "You are currently not on MCPD. This command is Unavailable unless you join."

-- ============================================================================
-- 1. COLORED CHAT HELPERS
-- ============================================================================

function MCPD_POLICE.SendRedChat(ply, msg)
    if not IsValid(ply) or not ply:IsPlayer() or ply:IsBot() then return end
    net.Start("MCPD_RedChat")
        net.WriteString(tostring(msg or ""))
    net.Send(ply)
end

function MCPD_POLICE.SendDispatchChat(ply, tag, msg, isGood)
    if not IsValid(ply) or not ply:IsPlayer() or ply:IsBot() then return end
    net.Start("MCPD_DispatchChat")
        net.WriteString(tostring(tag or "[MCPD Dispatch] "))
        net.WriteString(tostring(msg or ""))
        net.WriteBool(isGood == true)
    net.Send(ply)
end

local function IsROEPunishmentsEnabled()
    local cv = GetConVar("tbmg_mcpd_roe_punishments")
    return (not cv) or cv:GetBool()
end

local function GetBackupETASeconds()
    local cv = GetConVar("tbmg_mcpd_backup_eta")
    local v = cv and cv:GetInt() or 15
    return math.Clamp(v, 3, 60)
end

-- ============================================================================
-- 2. ROE WARNING TRACKER & 5-STAR AUTOMATIC TERMINATION
-- ============================================================================

local CRASHOUT_LINES = {
    [1] = "[MCPD Dispatch] ARE YOU KIDDING ME?! That was a completely unjustified discharge! Put that on your permanent record — Warning 1/5!",
    [2] = "[MCPD Dispatch] UNBELIEVABLE! Internal Affairs is ALREADY breathing down my neck because of you! Get your trigger finger under control — Warning 2/5!",
    [3] = "[MCPD Dispatch] WHAT IS WRONG WITH YOU?! You are supposed to PROTECT citizens, not gun them down in the street! Warning 3/5 — you are on thin ice!",
    [4] = "[MCPD Dispatch] FINAL WARNING!! ONE MORE ROE VIOLATION AND I AM PERSONALLY REVOKING YOUR BADGE AND PUTTING EVERY SQUAD CAR ON YOUR TAIL!! (Warning 4/5!)",
    [5] = "[MCPD Dispatch] THAT'S IT!! YOU'RE DONE!! BADGE REVOKED!! ALL UNITS — ROGUE EX-OFFICER ARMED AND DANGEROUS! 5-STAR PRIORITY APPREHENSION!!",
}

function MCPD_POLICE.ResetROEWarnings(ply)
    if not IsValid(ply) or not ply:IsPlayer() then return end
    ply.MCPD_ROEWarnings      = 0
    ply.MCPD_ROEPopupActive   = false
    ply.MCPD_ROEPopupDeadline = 0
    ply.MCPD_ROEPopupId       = 0
    ply:SetNWInt("MCPD_ROEWarnings", 0)
end

function MCPD_POLICE.IssueROEWarning(ply, forceToFive, customMsg)
    if not IsValid(ply) or not ply:IsPlayer() then return end

    local cur = tonumber(ply.MCPD_ROEWarnings) or 0
    local nextW = forceToFive and MAX_ROE_WARNINGS or math.min(MAX_ROE_WARNINGS, cur + 1)
    ply.MCPD_ROEWarnings = nextW
    ply:SetNWInt("MCPD_ROEWarnings", nextW)

    if customMsg and customMsg ~= "" then
        MCPD_POLICE.SendRedChat(ply, customMsg)
    end

    local line = CRASHOUT_LINES[nextW] or CRASHOUT_LINES[MAX_ROE_WARNINGS]
    MCPD_POLICE.SendRedChat(ply, line)

    if nextW < MAX_ROE_WARNINGS then
        ply:EmitSound("npc/metropolice/vo/off2.wav", 80, 96, 0.9, CHAN_AUTO)
        timer.Simple(0.22, function()
            if IsValid(ply) then
                ply:EmitSound("npc/metropolice/vo/watchit.wav", 80, 98, 0.9, CHAN_VOICE)
            end
        end)
        return
    end

    -- WARNING #5 REACHED: Immediately revoke MCPD badge & assign 5 STARS WANTED!
    ply.MCPD_ROEPopupActive   = false
    ply.MCPD_ROEPopupDeadline = 0

    ply:EmitSound("npc/overwatch/cityvoice/f_capitalmalcompliance_spkr.wav", 85, 100, 0.95, CHAN_AUTO)

    -- Kick off MCPD duty FIRST (on-duty players are otherwise immune to wanted stars)
    if MCPD_POLICE.SetPlayerOfficerDuty then
        MCPD_POLICE.SetPlayerOfficerDuty(ply, false)
    else
        ply.MCPD_OnDuty = false
        ply:SetNWBool("MCPD_PlayerOnDuty", false)
    end

    -- Ensure portable MDT iPad is stripped
    if ply:HasWeapon("weapon_mcpd_tablet") then
        ply:StripWeapon("weapon_mcpd_tablet")
    end

    -- Assign 5 Stars Wanted immediately (bypassing police-presence check so it ALWAYS triggers!)
    if MCPD_POLICE.SetWantedLevel then
        MCPD_POLICE.SetWantedLevel(ply, 5, false, "DISPATCH: Rogue ex-MCPD officer! 5-Star manhunt authorized!", false, false, true)
    else
        ply:SetNWInt("MCPD_WantedStars", 5)
    end

    if MCPD_POLICE.AlertEntireForce then
        MCPD_POLICE.AlertEntireForce(ply)
    end

    -- Reset counter after firing so if they ever rejoin later they start fresh
    ply.MCPD_ROEWarnings = 0
    ply:SetNWInt("MCPD_ROEWarnings", 0)
end

-- ============================================================================
-- 3. SERVER-SIDE TEXT AI JUSTIFICATION ANALYZER
-- ============================================================================

local BAD_ADMISSION_PATTERNS = {
    "for fun", "was bored", "im bored", "i'm bored", "bored",
    "felt like it", "just because", "no reason", "none", "nothing",
    "idk", "i dont know", "i don't know", "dunno", "whatever",
    "shut up", "stfu", "fuck", "shit", "bitch", "lmao", "lol", "haha",
    "test", "testing", "wanted to", "kill them", "hate them", "annoying",
    "ugly", "funny", "meme", "jk", "nah", "nope", "bruh", "asdf", "qwerty",
}

local GOOD_ROE_KEYWORDS = {
    -- Threat / weapon / self-defense
    { pat = "weapon",       w = 22 },
    { pat = "gun",          w = 22 },
    { pat = "pistol",       w = 22 },
    { pat = "rifle",        w = 22 },
    { pat = "knife",        w = 22 },
    { pat = "crowbar",      w = 22 },
    { pat = "armed",        w = 22 },
    { pat = "shot",         w = 18 },
    { pat = "shoot",        w = 18 },
    { pat = "fired",        w = 18 },
    { pat = "aimed",        w = 20 },
    { pat = "pointed",      w = 18 },
    { pat = "threat",       w = 22 },
    { pat = "attack",       w = 22 },
    { pat = "assault",      w = 22 },
    { pat = "self defense", w = 28 },
    { pat = "self-defense", w = 28 },
    { pat = "defend",       w = 20 },
    { pat = "hostile",      w = 22 },
    { pat = "aggressive",   w = 18 },
    { pat = "punch",        w = 16 },
    { pat = "hit me",       w = 22 },
    { pat = "charged",      w = 18 },
    { pat = "bomb",         w = 24 },
    { pat = "explosive",    w = 22 },
    { pat = "c4",           w = 22 },
    { pat = "hostage",      w = 24 },
    { pat = "danger",       w = 18 },
    -- Suspect / criminal activity
    { pat = "suspect",      w = 20 },
    { pat = "criminal",     w = 22 },
    { pat = "rob",          w = 22 },
    { pat = "steal",        w = 20 },
    { pat = "stole",        w = 20 },
    { pat = "flee",         w = 18 },
    { pat = "running",      w = 14 },
    { pat = "resisting",    w = 20 },
    { pat = "warrant",      w = 20 },
    { pat = "wanted",       w = 20 },
    { pat = "reached",      w = 18 },
    { pat = "pocket",       w = 16 },
    { pat = "waistband",    w = 22 },
    { pat = "ram",          w = 18 },
    { pat = "ran over",     w = 22 },
    { pat = "orders",       w = 16 },
    { pat = "warning",      w = 16 },
    -- Accidents / crossfire
    { pat = "crossfire",    w = 26 },
    { pat = "accident",     w = 22 },
    { pat = "accidental",   w = 22 },
    { pat = "mistake",      w = 18 },
    { pat = "walked in",    w = 22 },
    { pat = "stepped in",   w = 22 },
    { pat = "line of fire", w = 26 },
    { pat = "missclick",    w = 14 },
    { pat = "misclick",     w = 14 },
    { pat = "slipped",      w = 14 },
    { pat = "sorry",        w = 10 },
}

local function EvaluateROEJustification(rawText)
    local text = string.Trim(tostring(rawText or ""))
    local low  = string.lower(text)

    -- 1. Empty or way too short
    if #low < 4 then
        return false, "You didn't even give me a real report!"
    end

    -- 2. Check for gibberish / keyboard mashing (e.g. "aaaaaa", "jjjjj", no vowels)
    if string.match(low, "(.)%1%1%1") then
        return false, "Are you just mashing your radio mic?! That's gibberish!"
    end
    local letters = string.gsub(low, "[^a-z]", "")
    if #letters < 4 then
        return false, "Numbers and symbols aren't a justification, officer!"
    end
    local vowels = string.gsub(letters, "[^aeiouy]", "")
    if #vowels == 0 or (#letters >= 8 and (#vowels / #letters) < 0.14) then
        return false, "That sounds like complete nonsense — speak English on the dispatch channel!"
    end

    -- 3. Check for blatant admissions / disrespectful replies
    for _, bad in ipairs(BAD_ADMISSION_PATTERNS) do
        if string.find(low, bad, 1, true) then
            return false, "Did you seriously just tell Dispatch '" .. string.sub(text, 1, 56) .. "'?! UNACCEPTABLE!"
        end
    end

    -- 4. Count distinct words & score law-enforcement plausibility
    local wordCount = 0
    for _ in string.gmatch(low, "[a-z']+") do
        wordCount = wordCount + 1
    end

    local score = 0
    if wordCount >= 3 then score = score + 14 end
    if wordCount >= 6 then score = score + 12 end
    if wordCount >= 10 then score = score + 6 end

    local matchedKw = 0
    for _, kw in ipairs(GOOD_ROE_KEYWORDS) do
        if string.find(low, kw.pat, 1, true) then
            score = score + kw.w
            matchedKw = matchedKw + 1
        end
    end

    -- 5. Probabilistic AI judgment ("analyzes the text and randomly decides if it sounds reasonable")
    local acceptChance
    if matchedKw >= 2 and score >= 45 then
        acceptChance = 0.78
    elseif matchedKw >= 1 and score >= 28 then
        acceptChance = 0.65
    elseif wordCount >= 3 then
        acceptChance = 0.36
    else
        acceptChance = 0.15
    end

    local roll = math.Rand(0, 1)
    if roll <= acceptChance then
        local okNormal = {
            "Got it, officer... that sounds reasonable enough. I'll log it in the report — just watch your fire next time.",
            "Okay, I'm buying that explanation for now. Keep your weapon holstered around civilians unless you really need it.",
            "Understood. Dispatch will clear this shooting, but Internal Affairs is keeping an eye on your bodycam.",
        }
        local okCodes = {
            "10-4 officer, 10-22 on the ROE write-up. Logging as justified use of force — watch your fire.",
            "10-4, copying your report. Clearing this incident, resume 10-8 patrol and keep your weapon secured.",
            "10-4, 10-20 cleared with Internal Affairs. Maintain proper ROE while 10-8.",
        }
        local pool = (MCPD_POLICE.UseRadioCodes and MCPD_POLICE.UseRadioCodes()) and okCodes or okNormal
        return true, pool[math.random(#pool)]
    else
        local failReplies = {
            "I don't buy that story for a SECOND! Witnesses say that civilian wasn't doing anything!",
            "That excuse does NOT hold up under MCPD Rules of Engagement! You're getting written up!",
            "Seriously?! That's the best justification you could come up with?! Dispatcher DENIED!",
        }
        return false, failReplies[math.random(#failReplies)]
    end
end

-- ============================================================================
-- 4. FRIENDLY-FIRE & INNOCENT CIVILIAN ROE DETECTION HOOKS
-- ============================================================================

local function IsMCPDOfficerVictim(ent)
    if not IsValid(ent) then return false end
    if ent:IsPlayer() and MCPD_POLICE.IsPlayerOnDuty and MCPD_POLICE.IsPlayerOnDuty(ent) then
        return true
    end
    if ent:IsNPC() then
        if ent.IsMCPDUnit or ent.IsMCPDMilitary or ent.MCPD_IsPrisonGuard or ent.IsCoronerOfficer or ent.IsDetective then
            return true
        end
    end
    return false
end

local function IsProtectedMedicalOrFireVictim(ent)
    if not IsValid(ent) or not ent:IsNPC() then return false end
    return ent.IsEMSParamedic == true or ent.IsFirefighter == true
end

local function IsActiveWantedOrHostileTarget(ent, attackerPly)
    if not IsValid(ent) then return false end
    if IsMCPDOfficerVictim(ent) or IsProtectedMedicalOrFireVictim(ent) then return false end
    if (ent:GetNWInt("MCPD_WantedStars", 0) or 0) > 0 then return true end
    if ent.MCPD_LethalForceAuthorized then return true end
    if ent.IsTBMGCriminal or ent.IsTBMGRPGGang or ent.IsSketchyGunDealer or ent.IsFleeingChaseSuspect
        or ent.MCPD_RandomWantedSpawn or ent.MCPD_HostileTrapCriminal
        or ent.IsHostileGrigori or ent.IsTBMGHostile
    then
        return true
    end
    if ent:IsNPC() and IsValid(attackerPly) and ent:Disposition(attackerPly) == D_HT then
        return true
    end
    return false
end

local function IsInnocentCivilianVictim(ent, attackerPly)
    if not IsValid(ent) or not ent:IsNPC() then return false end
    if ent.IsMCPDUnit or ent.IsMCPDMilitary or ent.MCPD_IsPrisonGuard or ent.IsCoronerOfficer or ent.IsDetective then return false end

    -- Medics / EMS Paramedics & Firefighters are ALWAYS protected under ROE (unless explicitly hostile)
    if IsProtectedMedicalOrFireVictim(ent) then
        if IsValid(attackerPly) and ent:Disposition(attackerPly) == D_HT then return false end
        return true
    end

    -- Only human civilians / medics / shopkeepers / workers
    local cls = ent:GetClass()
    if cls ~= "npc_citizen" and cls ~= "npc_barney" and cls ~= "npc_alyx" and cls ~= "npc_eli" and cls ~= "npc_kleiner" and cls ~= "npc_mossman" and cls ~= "npc_breen" and cls ~= "npc_monk" then
        return false
    end

    -- Wanted, criminal, gang, sketchy, or actively hostile NPCs (or record-check lethal-authorized targets!) are valid targets!
    if IsActiveWantedOrHostileTarget(ent, attackerPly) then return false end
    if MCPD_POLICE.IsCivilWarActive and MCPD_POLICE.IsCivilWarActive() then return false end

    return true
end

-- Check whether an innocent bystander was hit in BACKGROUND CROSSFIRE directly behind a wanted/hostile suspect!
local function IsBackgroundCrossfireBehindSuspect(attacker, target)
    if not IsValid(attacker) or not IsValid(target) then return false end
    local eye  = attacker:EyePos()
    local tPos = target:WorldSpaceCenter()
    local toT  = tPos - eye
    local distT = toT:Length()
    if distT < 35 then return false end

    local rayDir = toT / distT

    local function IsInFrontAlongLineOfFire(sPos)
        local vS = sPos - eye
        local proj = vS:Dot(rayDir)
        if proj <= 20 or proj >= (distT - 12) then return false end
        local perpSq = vS:LengthSqr() - (proj * proj)
        local vLen = vS:Length()
        local dot = (vLen > 0.001) and (proj / vLen) or 0
        return (perpSq <= (95 * 95)) or (dot >= 0.94)
    end

    -- 1. Check suspect the player was actively shooting within the last 1.25s (catches kill-shot pass-through too!)
    local recent = attacker._MCPD_LastSuspectFire
    if recent and (CurTime() - (recent.time or 0)) <= 1.25 then
        local sPos = recent.pos
        if IsValid(recent.ent) and (not recent.ent:IsNPC() or recent.ent:Health() > 0) then
            sPos = recent.ent:WorldSpaceCenter()
        end
        if isvector(sPos) and IsInFrontAlongLineOfFire(sPos) then
            return true
        end
    end

    -- 2. Scan live wanted / hostile suspects currently standing between attacker and hit bystander
    local mid = eye + rayDir * (distT * 0.5)
    local rad = math.min(2600, distT * 0.58 + 95)
    for _, ent in ipairs(ents.FindInSphere(mid, rad)) do
        if IsValid(ent) and ent ~= attacker and ent ~= target then
            local alive = (ent:IsNPC() and ent:Health() > 0) or (ent._MCPD_CustomWanted and not ent.IsDead)
            if alive and IsActiveWantedOrHostileTarget(ent, attacker) then
                if IsInFrontAlongLineOfFire(ent:WorldSpaceCenter()) then
                    return true
                end
            end
        end
    end

    return false
end

local function OpenROEPopupForPlayer(ply, victimEnt)
    if not IsValid(ply) or not ply:IsPlayer() or ply:IsBot() then return end
    if ply.MCPD_ROEPopupActive then return end

    local vicName = "Innocent Civilian"
    if IsValid(victimEnt) then
        if victimEnt.IsEMSParamedic then
            vicName = "EMS Paramedic"
        elseif victimEnt.IsFirefighter then
            vicName = "Firefighter"
        elseif MCPD_POLICE.GetCleanEntityName then
            vicName = MCPD_POLICE.GetCleanEntityName(victimEnt)
        else
            vicName = victimEnt.PrintName or victimEnt:GetNWString("PrintName", "Innocent Civilian")
        end
    end

    ply.MCPD_ROEPopupId       = (ply.MCPD_ROEPopupId or 0) + 1
    ply.MCPD_ROEPopupActive   = true
    ply.MCPD_ROEPopupDeadline = CurTime() + ROE_POPUP_DURATION

    ply:EmitSound("npc/metropolice/vo/on2.wav", 80, 95, 0.9, CHAN_AUTO)

    net.Start("MCPD_ROE_OpenPopup")
        net.WriteUInt(ply.MCPD_ROEPopupId, 16)
        net.WriteString(tostring(vicName))
        net.WriteUInt(math.Clamp(tonumber(ply.MCPD_ROEWarnings) or 0, 0, MAX_ROE_WARNINGS), 4)
        net.WriteUInt(ROE_POPUP_DURATION, 8)
    net.Send(ply)
end

-- UNCONDITIONAL INSTANT FIRING + 5★ WANTED WHEN AN ON-DUTY PLAYER KILLS ANY MCPD OFFICER!
local function FireOfficerImmediatelyForCopKill(attacker, victimLabel)
    if not IsValid(attacker) or not attacker:IsPlayer() then return end
    if not (MCPD_POLICE.IsPlayerOnDuty and MCPD_POLICE.IsPlayerOnDuty(attacker)) then return end

    local now = CurTime()
    if attacker._MCPD_JustFiredForCopKill and (now - attacker._MCPD_JustFiredForCopKill) < 1.0 then return end
    attacker._MCPD_JustFiredForCopKill = now

    attacker.MCPD_ROEPopupActive   = false
    attacker.MCPD_ROEPopupDeadline = 0
    net.Start("MCPD_ROE_ForceClose")
    net.Send(attacker)

    attacker:EmitSound("npc/overwatch/cityvoice/f_capitalmalcompliance_spkr.wav", 88, 100, 0.95, CHAN_AUTO)
    MCPD_POLICE.SendRedChat(
        attacker,
        "[MCPD Dispatch] OFFICER DOWN — YOU KILLED " .. string.upper(tostring(victimLabel or "AN MCPD OFFICER")) .. "!! YOU ARE FIRED ON THE SPOT! ALL UNITS — ROGUE EX-OFFICER WANTED IMMEDIATELY (5★)!"
    )

    -- Revoke MCPD duty FIRST so wanted stars apply cleanly (on-duty players are otherwise immune)
    if MCPD_POLICE.SetPlayerOfficerDuty then
        MCPD_POLICE.SetPlayerOfficerDuty(attacker, false)
    else
        attacker.MCPD_OnDuty = false
        attacker:SetNWBool("MCPD_PlayerOnDuty", false)
    end
    if attacker:HasWeapon("weapon_mcpd_tablet") then
        attacker:StripWeapon("weapon_mcpd_tablet")
    end

    if MCPD_POLICE.SetWantedLevel then
        MCPD_POLICE.SetWantedLevel(attacker, 5, false, "DISPATCH: Officer Down — Rogue ex-MCPD officer killed a fellow officer! 5-Star manhunt authorized!", false, false, true)
    else
        attacker:SetNWInt("MCPD_WantedStars", 5)
    end
    if MCPD_POLICE.AlertEntireForce then
        MCPD_POLICE.AlertEntireForce(attacker)
    end

    attacker.MCPD_ROEWarnings = 0
    attacker:SetNWInt("MCPD_ROEWarnings", 0)
end

local function ResolveTruePlayerKiller(attacker, inflictor)
    local ply = attacker
    if IsValid(ply) and not ply:IsPlayer() then
        local drv = MCPD_POLICE.GetVehicleDriverPlayer and MCPD_POLICE.GetVehicleDriverPlayer(ply) or nil
        if IsValid(drv) then ply = drv end
    end
    if (not IsValid(ply) or not ply:IsPlayer()) and IsValid(inflictor) then
        if inflictor:IsPlayer() then
            ply = inflictor
        else
            local drv = MCPD_POLICE.GetVehicleDriverPlayer and MCPD_POLICE.GetVehicleDriverPlayer(inflictor) or nil
            if IsValid(drv) then ply = drv end
        end
    end
    return (IsValid(ply) and ply:IsPlayer()) and ply or NULL
end

hook.Add("OnNPCKilled", "MCPD_ROE_InstantFireOnOfficerKill", function(victim, attacker, inflictor)
    if not IsValid(victim) then return end
    local ply = ResolveTruePlayerKiller(attacker, inflictor)
    if not IsValid(ply) then return end
    if not (MCPD_POLICE.IsPlayerOnDuty and MCPD_POLICE.IsPlayerOnDuty(ply)) then return end

    -- Track recent suspect kill position so a split-second follow-up round behind them still counts as crossfire
    if IsActiveWantedOrHostileTarget(victim, ply) then
        ply._MCPD_LastSuspectFire = { ent = NULL, pos = victim:WorldSpaceCenter(), time = CurTime() }
        return
    end

    if IsMCPDOfficerVictim(victim) then
        local vName = (MCPD_POLICE.GetCleanEntityName and MCPD_POLICE.GetCleanEntityName(victim))
            or victim.PrintName or victim:GetNWString("PrintName", "an MCPD Officer")
        FireOfficerImmediatelyForCopKill(ply, vName)
    end
end)

hook.Add("PlayerDeath", "MCPD_ROE_InstantFireOnOfficerKill", function(victim, inflictor, attacker)
    if not IsValid(victim) or not victim:IsPlayer() then return end
    local ply = ResolveTruePlayerKiller(attacker, inflictor)
    if not IsValid(ply) or ply == victim then return end
    if not (MCPD_POLICE.IsPlayerOnDuty and MCPD_POLICE.IsPlayerOnDuty(ply)) then return end

    if IsMCPDOfficerVictim(victim) then
        FireOfficerImmediatelyForCopKill(ply, "Officer " .. victim:Nick())
    end
end)

hook.Add("EntityTakeDamage", "MCPD_ROE_CheckOnDutyFire", function(target, dmginfo)
    if not IsValid(target) or not dmginfo then return end
    if dmginfo:GetDamage() <= 0 then return end

    local attacker = ResolveTruePlayerKiller(dmginfo:GetAttacker(), dmginfo:GetInflictor())
    if not IsValid(attacker) or attacker == target then return end
    if not (MCPD_POLICE.IsPlayerOnDuty and MCPD_POLICE.IsPlayerOnDuty(attacker)) then return end

    local now = CurTime()

    -- Record active gunfire on valid wanted/hostile targets for background-crossfire checks
    if IsActiveWantedOrHostileTarget(target, attacker) then
        attacker._MCPD_LastSuspectFire = {
            ent  = target,
            pos  = target:WorldSpaceCenter(),
            time = now,
        }
        return
    end

    if not IsROEPunishmentsEnabled() then return end

    -- CASE A: Shot another MCPD Officer (non-lethal hit; lethal hits fire the player immediately in OnNPCKilled/PlayerDeath!)
    if IsMCPDOfficerVictim(target) then
        if target:Health() - dmginfo:GetDamage() <= 0 then return end
        if now < (attacker.MCPD_NextOfficerFFWarn or 0) then return end
        attacker.MCPD_NextOfficerFFWarn = now + 2.6

        MCPD_POLICE.IssueROEWarning(attacker, false, RED_MSG_OFFICER_FF)
        return
    end

    -- CASE B: Shot an innocent civilian / medic / firefighter!
    if IsInnocentCivilianVictim(target, attacker) then
        -- Check if the hit was background crossfire behind a wanted suspect the player is shooting at!
        if IsBackgroundCrossfireBehindSuspect(attacker, target) then
            if now >= (attacker.MCPD_NextCrossfireWarn or 0) then
                attacker.MCPD_NextCrossfireWarn = now + 3.0
                attacker:EmitSound("npc/metropolice/vo/watchit.wav", 80, 100, 0.88, CHAN_VOICE)
                MCPD_POLICE.SendDispatchChat(attacker, "[MCPD Dispatch] ", "Hey, watch it, there's people behind the suspect!", false)
            end
            return
        end

        if attacker.MCPD_ROEPopupActive then return end
        if now < (attacker.MCPD_NextCivROECheck or 0) then return end
        attacker.MCPD_NextCivROECheck = now + 4.0

        OpenROEPopupForPlayer(attacker, target)
    end
end)

net.Receive("MCPD_ROE_SubmitReason", function(_, ply)
    if not IsValid(ply) or not ply:IsPlayer() then return end
    if not ply.MCPD_ROEPopupActive then return end

    local popupId   = net.ReadUInt(16)
    local dismissed = net.ReadBool()
    local reason    = net.ReadString()

    if popupId ~= (ply.MCPD_ROEPopupId or 0) then return end

    ply.MCPD_ROEPopupActive   = false
    ply.MCPD_ROEPopupDeadline = 0

    if not (MCPD_POLICE.IsPlayerOnDuty and MCPD_POLICE.IsPlayerOnDuty(ply)) then return end

    if dismissed then
        -- Player clicked [X] immediately or let the timer run out -> INSTANT 5th warning & 5 Stars!
        MCPD_POLICE.IssueROEWarning(
            ply,
            true,
            "[MCPD Dispatch] DID YOU JUST HANG UP ON DISPATCH / REFUSE TO ANSWER AN ROE INQUIRY?! AUTOMATIC 5TH WARNING!"
        )
        return
    end

    local ok, verdict = EvaluateROEJustification(reason)
    if ok then
        ply:EmitSound("npc/metropolice/vo/copy.wav", 75, 100, 0.85, CHAN_VOICE)
        MCPD_POLICE.SendDispatchChat(ply, "[MCPD Dispatch] ", verdict, true)
    else
        MCPD_POLICE.IssueROEWarning(ply, false, "[MCPD Dispatch] " .. verdict)
    end
end)

-- Server-side failsafe: if the player completely ignores the popup past deadline + 2s, issue Warning #5!
local nextROETimeoutCheck = 0
hook.Add("Think", "MCPD_ROE_PopupTimeoutWatch", function()
    local now = CurTime()
    if now < nextROETimeoutCheck then return end
    nextROETimeoutCheck = now + 0.5

    for _, ply in ipairs(player.GetAll()) do
        if IsValid(ply) and ply.MCPD_ROEPopupActive and (ply.MCPD_ROEPopupDeadline or 0) > 0 then
            if now >= (ply.MCPD_ROEPopupDeadline + 2.0) then
                ply.MCPD_ROEPopupActive   = false
                ply.MCPD_ROEPopupDeadline = 0
                if MCPD_POLICE.IsPlayerOnDuty and MCPD_POLICE.IsPlayerOnDuty(ply) then
                    MCPD_POLICE.IssueROEWarning(
                        ply,
                        true,
                        "[MCPD Dispatch] YOU IGNORED A MANDATORY DISPATCH ROE INQUIRY! AUTOMATIC 5TH WARNING!"
                    )
                end
            end
        end
    end
end)

hook.Add("PlayerDisconnected", "MCPD_ROE_CleanupDisconnect", function(ply)
    if IsValid(ply) then
        ply.MCPD_ROEPopupActive = false
    end
end)

-- ============================================================================
-- 5. MCPD-ONLY DUTY COMMANDS & CONFIGURABLE-ETA BACKUP DISPATCH
-- ============================================================================

local function RequireMCPDDuty(ply)
    if not IsValid(ply) or not ply:IsPlayer() then return false end
    if MCPD_POLICE.IsPlayerOnDuty and MCPD_POLICE.IsPlayerOnDuty(ply) then
        return true
    end
    ply:EmitSound("buttons/button10.wav", 72, 95)
    MCPD_POLICE.SendRedChat(ply, RED_MSG_NOT_ON_MCPD)
    return false
end

-- Find a clean road / open ground spawn point near targetDist from anchorPos
local function FindBackupSpawnAtDistance(anchorPos, targetDist)
    local bestPos, bestYaw, bestDiff = nil, 0, math.huge
    local minDist = math.max(520, targetDist * 0.60)
    local maxDist = math.min(11000, targetDist * 1.25)

    for attempt = 1, 36 do
        local ang  = math.Rand(0, math.pi * 2)
        local dist = (attempt <= 24) and math.Rand(minDist, maxDist) or math.Rand(550, 2600)
        local probe = anchorPos + Vector(math.cos(ang) * dist, math.sin(ang) * dist, 220)
        local gTr = util.TraceLine({
            start  = probe,
            endpos = probe - Vector(0, 0, 560),
            mask   = MASK_NPCSOLID_BRUSHONLY,
        })
        if gTr.Hit and not gTr.StartSolid and gTr.HitNormal.z >= 0.85 then
            local pt = gTr.HitPos + Vector(0, 0, 14)
            if util.IsInWorld(pt) then
                local hull = util.TraceHull({
                    start  = pt,
                    endpos = pt + Vector(0, 0, 64),
                    mins   = Vector(-64, -64, 0),
                    maxs   = Vector( 64,  64, 64),
                    mask   = MASK_NPCSOLID_BRUSHONLY,
                })
                if not hull.Hit and not hull.StartSolid then
                    local actualDist = pt:Distance(anchorPos)
                    local diff = math.abs(actualDist - targetDist)
                    if diff < bestDiff then
                        bestDiff = diff
                        bestPos  = pt
                        bestYaw  = (anchorPos - pt):Angle().y
                    end
                    if diff <= targetDist * 0.18 then
                        break
                    end
                end
            end
        end
    end

    if bestPos then
        return bestPos, bestYaw, bestPos:Distance(anchorPos)
    end

    -- Fallback: use MCPD's built-in reinforcement finder
    if MCPD_POLICE.FindReinforcementSpawnPos then
        local sp = MCPD_POLICE.FindReinforcementSpawnPos(anchorPos)
        if isvector(sp) then
            return sp, (anchorPos - sp):Angle().y, sp:Distance(anchorPos)
        end
    end

    local fallback = anchorPos + Vector(700, 0, 16)
    return fallback, 180, 700
end

local function RouteCopToPosition(cop, destPos)
    if not IsValid(cop) or not cop:IsNPC() or cop:Health() <= 0 then return end
    if cop:GetPos():DistToSqr(destPos) <= (200 * 200) then return end
    local offset = Vector(math.Rand(-120, 120), math.Rand(-120, 120), 0)
    cop:SetLastPosition(destPos + offset)
    cop:SetSchedule(SCHED_FORCED_GO_RUN)
end

-- COMMAND 1: Request MCPD Backup (Adjustable ETA, checks map first, spawns distant backup!)
function MCPD_POLICE.CmdRequestBackup(ply)
    if not RequireMCPDDuty(ply) then return end

    local now = CurTime()
    if now < (ply.MCPD_NextBackupCmd or 0) then
        local wait = math.ceil((ply.MCPD_NextBackupCmd or 0) - now)
        MCPD_POLICE.SendDispatchChat(ply, "[MCPD Dispatch] ", "Hold tight officer — backup dispatch radio cooldown (" .. wait .. "s).", false)
        return
    end
    ply.MCPD_NextBackupCmd = now + 8.0

    local eta = GetBackupETASeconds()
    local callPos = ply:GetPos()

    ply:EmitSound("npc/metropolice/vo/on1.wav", 76, 100, 0.85, CHAN_AUTO)
    timer.Simple(0.24, function()
        if IsValid(ply) then
            ply:EmitSound("npc/metropolice/vo/11-99officerneedsassistance.wav", 80, 100, 0.9, CHAN_VOICE)
        end
    end)

    -- 1. Check existing free MCPD foot officers & cruisers already on the map
    local routedExisting = 0
    for _, ent in ipairs(ents.GetAll()) do
        if IsValid(ent) then
            if ent:IsNPC() and ent.IsMCPDUnit and ent:Health() > 0 and not IsValid(ent:GetEnemy()) then
                if ent:GetPos():DistToSqr(callPos) <= (4200 * 4200) and routedExisting < 4 then
                    RouteCopToPosition(ent, callPos)
                    routedExisting = routedExisting + 1
                end
            elseif ent:GetClass() == "ent_mcpd_cruiser" and not ent.IsDestroyed and not ent.BailedOut then
                if not IsValid(ent.PursuitTarget) and ent:GetPos():DistToSqr(callPos) <= (5500 * 5500) then
                    ent.BackupWaypointPos = callPos
                    ent.BackupWaypointUntil = now + eta + 25
                    routedExisting = routedExisting + 1
                end
            end
        end
    end

    -- 2. Spawn fresh MCPD backup in the background tuned to the configured ETA!
    --    Example: ETA 15s -> ~3,600u drive (or short staging on compact maps)
    --             ETA 50s -> ~9,500u far spawn + staged arrival so it takes ~50s!
    local cruiseSpeed = 240 -- approximate cruiser approach speed in units/sec
    local targetDist  = math.Clamp(eta * cruiseSpeed, 750, 9500)
    local spPos, spYaw, actualDist = FindBackupSpawnAtDistance(callPos, targetDist)
    local estTravelSec = math.Clamp(actualDist / cruiseSpeed, 3, eta)
    local stageDelay   = math.max(0, eta - estTravelSec)

    local function SpawnBackupSquad()
        if not IsValid(ply) then return end
        local latestPos = ply:GetPos()
        local finalPos, finalYaw = spPos, spYaw
        if not util.IsInWorld(finalPos) then
            finalPos, finalYaw = FindBackupSpawnAtDistance(latestPos, math.min(targetDist, 1800))
        end

        local spawnedCruiser = nil
        if MCPD_POLICE.SpawnPatrolCruiser then
            spawnedCruiser = MCPD_POLICE.SpawnPatrolCruiser(finalPos, finalYaw, ply, "cruiser")
            if IsValid(spawnedCruiser) then
                spawnedCruiser.MCPD_IsBackupUnit = true
                spawnedCruiser.BackupWaypointPos = latestPos
                spawnedCruiser.BackupWaypointUntil = CurTime() + 45
                if spawnedCruiser.SetNWBool then
                    spawnedCruiser:SetNWBool("MCPD_SirenOn", true)
                end
            end
        end

        -- Also spawn 2 armed foot backup officers right behind the cruiser so they ALWAYS reach the officer even indoors!
        if MCPD_POLICE.SpawnArmedOfficerAt then
            local right = Angle(0, finalYaw, 0):Right()
            for i = 1, 2 do
                local offPos = finalPos + right * ((i == 1) and -64 or 64) + Vector(0, 0, 8)
                local rank = (i == 1) and 2 or 3
                local cop = MCPD_POLICE.SpawnArmedOfficerAt(offPos, rank, nil)
                if IsValid(cop) then
                    cop.MCPD_IsReinforcement = true
                    cop.MCPD_IsBackupUnit    = true
                    RouteCopToPosition(cop, latestPos)
                end
            end
        end

        if IsValid(ply) then
            local arriveMsg = MCPD_POLICE.RadioText
                and MCPD_POLICE.RadioText(
                    "Backup unit is pulling into your area now!",
                    "10-97! Code-3 backup unit arriving on scene at your 10-20!"
                )
                or "Backup unit is pulling into your area now!"
            MCPD_POLICE.SendDispatchChat(ply, "[MCPD Dispatch] ", arriveMsg, true)
        end
    end

    if stageDelay <= 0.6 then
        SpawnBackupSquad()
    else
        timer.Simple(stageDelay, SpawnBackupSquad)
    end

    -- Periodic arrival reminder if backup was staged far away
    if routedExisting > 0 then
        local msg = MCPD_POLICE.RadioText
            and MCPD_POLICE.RadioText(
                "Got it, Officer! Sending " .. routedExisting .. " nearby officer(s) over AND dispatching backup — ETA: " .. eta .. " seconds.",
                "10-4 Officer! Redirected " .. routedExisting .. " nearby 10-8 unit(s) & dispatched 10-78 Code-3 backup — ETA: " .. eta .. " seconds."
            )
            or ("Backup units en route — ETA: " .. eta .. " seconds.")
        MCPD_POLICE.SendDispatchChat(ply, "[MCPD Dispatch] ", msg, true)
    else
        local msg = MCPD_POLICE.RadioText
            and MCPD_POLICE.RadioText(
                "Got it, Officer! No free units nearby — dispatching backup from the station right now. ETA: " .. eta .. " seconds.",
                "10-4 Officer! No 10-8 units on scene — 10-78 Code-3 backup responding from precinct. ETA: " .. eta .. " seconds."
            )
            or ("Backup dispatched — ETA: " .. eta .. " seconds.")
        MCPD_POLICE.SendDispatchChat(ply, "[MCPD Dispatch] ", msg, true)
    end
end

-- COMMAND 2: Report a Dead Body -> EMS Ambulance (or The Coroner if EMS already failed)
function MCPD_POLICE.CmdReportBody(ply)
    if not RequireMCPDDuty(ply) then return end

    local tr = ply:GetEyeTrace()
    local rag = nil

    if IsValid(tr.Entity) and tr.Entity:GetClass() == "prop_ragdoll" and tr.HitPos:DistToSqr(ply:GetPos()) <= (680 * 680) then
        rag = tr.Entity
    end

    if not IsValid(rag) then
        local bestD2 = 560 * 560
        local pPos = ply:GetPos()
        for _, ent in ipairs(ents.FindByClass("prop_ragdoll")) do
            if IsValid(ent) then
                local d2 = ent:GetPos():DistToSqr(pPos)
                if d2 < bestD2 then
                    bestD2 = d2
                    rag = ent
                end
            end
        end
    end

    if not IsValid(rag) then
        MCPD_POLICE.SendDispatchChat(ply, "[MCPD Dispatch] ", "No dead body found in your crosshair or within 550 units. Look directly at a body and try again.", false)
        return
    end

    if not TBMG_EMERGENCY then
        MCPD_POLICE.SendDispatchChat(ply, "[MCPD Dispatch] ", "Emergency Services module is unavailable.", false)
        return
    end

    local rec = rag.TBMG_BodyRecord
    if not rec and TBMG_EMERGENCY.RegisterDeadBody then
        rec = TBMG_EMERGENCY.RegisterDeadBody(rag, rag:GetPos(), "Deceased Citizen", rag:GetModel(), rag:GetSkin() or 0, "npc_citizen")
    end

    if not rec then
        -- Fallback record if ragdoll was already marked registered without backref
        rec = {
            ragdoll       = rag,
            deathPos      = rag:GetPos(),
            reportedPos   = rag:GetPos(),
            victimName    = "Deceased Citizen",
            victimModel   = rag:GetModel(),
            victimSkin    = rag:GetSkin() or 0,
            victimClass   = "npc_citizen",
            createdAt     = CurTime(),
            state         = "officer_dispatched",
            stateTime     = CurTime(),
            triageDone    = false,
            coronerCalled = false,
        }
        rag.TBMG_BodyRecord = rec
    end

    ply:EmitSound("npc/metropolice/vo/on1.wav", 75, 100, 0.85, CHAN_AUTO)

    if rec.triageDone and TBMG_EMERGENCY.DispatchCoronerVan then
        local van, reused = TBMG_EMERGENCY.DispatchCoronerVan(rec, false)
        if IsValid(van) then
            local msg
            if reused then
                msg = MCPD_POLICE.RadioText
                    and MCPD_POLICE.RadioText(
                        "The Coroner is already responding to this scene — added this body to their pickup list.",
                        "10-4 Officer! 10-79 Coroner unit is already on this 10-20 — body added to their scene queue."
                    )
                    or "The Coroner is already responding to this scene — added this body to their pickup list."
            else
                msg = MCPD_POLICE.RadioText
                    and MCPD_POLICE.RadioText(
                        "Got it, Officer! Sending The Coroner MCPD Van over to recover the body.",
                        "10-4 Officer! 10-79 Coroner unit dispatched to your 10-20 for deceased recovery."
                    )
                    or "The Coroner MCPD Van has been dispatched."
            end
            MCPD_POLICE.SendDispatchChat(ply, "[MCPD Dispatch] ", msg, not reused)
        else
            MCPD_POLICE.SendDispatchChat(ply, "[MCPD Dispatch] ", "The Coroner is already on the way to this scene.", false)
        end
    elseif TBMG_EMERGENCY.DispatchAmbulance then
        rec.state = "ems_dispatched"
        rec.reportedPos = rag:GetPos()
        local amb, reused = TBMG_EMERGENCY.DispatchAmbulance(rec, false)
        if IsValid(amb) then
            local msg
            if reused then
                msg = MCPD_POLICE.RadioText
                    and MCPD_POLICE.RadioText(
                        "EMS is already responding to this scene — added this patient to their triage list.",
                        "10-4 Officer! 10-52 EMS unit already assigned to this 10-20 — additional 10-55 added to their crew."
                    )
                    or "EMS is already responding to this scene — added this patient to their triage list."
            else
                msg = MCPD_POLICE.RadioText
                    and MCPD_POLICE.RadioText(
                        "Got it, Officer! Sending an EMS Ambulance to your location for the body.",
                        "10-4 Officer! 10-52 EMS Ambulance dispatched Code-3 to your 10-20 for 10-55 subject."
                    )
                    or "EMS Ambulance dispatched to your location."
            end
            MCPD_POLICE.SendDispatchChat(ply, "[MCPD Dispatch] ", msg, not reused)
        else
            MCPD_POLICE.SendDispatchChat(ply, "[MCPD Dispatch] ", "An EMS Ambulance is already on the way to this body.", false)
        end
    end
end

-- COMMAND 3: Report a Suspicious Civilian -> Flags suspect & alerts MCPD units
function MCPD_POLICE.CmdReportSuspect(ply)
    if not RequireMCPDDuty(ply) then return end

    local tr = ply:GetEyeTrace()
    local target = nil

    local function IsReportableSuspect(ent)
        if not IsValid(ent) or not ent:IsNPC() or ent:Health() <= 0 then return false end
        if ent.IsMCPDUnit or ent.IsMCPDMilitary or ent.MCPD_IsPrisonGuard or ent.IsEMSParamedic or ent.IsFirefighter or ent.IsCoronerOfficer or ent.IsDetective then
            return false
        end
        return true
    end

    if IsReportableSuspect(tr.Entity) and tr.HitPos:DistToSqr(ply:GetPos()) <= (900 * 900) then
        target = tr.Entity
    end

    if not IsValid(target) then
        local bestD2 = 600 * 600
        local pPos = ply:GetPos()
        for _, npc in ipairs(ents.GetAll()) do
            if IsReportableSuspect(npc) then
                local d2 = npc:GetPos():DistToSqr(pPos)
                if d2 < bestD2 then
                    bestD2 = d2
                    target = npc
                end
            end
        end
    end

    if not IsValid(target) then
        MCPD_POLICE.SendDispatchChat(ply, "[MCPD Dispatch] ", "No suspicious civilian found in your crosshair or nearby. Aim at a civilian and try again.", false)
        return
    end

    local cleanName = (MCPD_POLICE.GetCleanEntityName and MCPD_POLICE.GetCleanEntityName(target)) or (target.PrintName or "Suspicious Civilian")
    local curStars  = target:GetNWInt("MCPD_WantedStars", 0) or 0
    local newStars  = math.max(2, curStars)

    if MCPD_POLICE.ForceNPCStars then
        MCPD_POLICE.ForceNPCStars(target, newStars, "MCPD Officer reported suspicious individual (" .. cleanName .. ")!", false)
    elseif MCPD_POLICE.SetWantedLevel then
        MCPD_POLICE.SetWantedLevel(target, newStars, false, "MCPD Officer reported suspicious individual!", false, false, true)
    else
        target:SetNWInt("MCPD_WantedStars", newStars)
    end

    if MCPD_POLICE.AlertNearbyForce then
        MCPD_POLICE.AlertNearbyForce(target, 2800)
    end

    ply:EmitSound("npc/metropolice/vo/on1.wav", 75, 100, 0.85, CHAN_AUTO)
    timer.Simple(0.22, function()
        if IsValid(ply) then
            ply:EmitSound("npc/metropolice/vo/possiblelevel3civilprivacyviolator.wav", 78, 100, 0.85, CHAN_VOICE)
        end
    end)

    local suspMsg = MCPD_POLICE.RadioText
        and MCPD_POLICE.RadioText(
            "Got it, Officer! Marking '" .. cleanName .. "' as a " .. newStars .. "-Star suspicious suspect — nearby officers are heading over.",
            "10-4 Officer! 10-32 suspicious subject '" .. cleanName .. "' flagged (" .. newStars .. " Stars) — nearest 10-8 units responding."
        )
        or ("Flagged '" .. cleanName .. "' as a " .. newStars .. "-Star suspicious target.")
    MCPD_POLICE.SendDispatchChat(ply, "[MCPD Dispatch] ", suspMsg, true)
end

-- COMMAND 4: Open Portable MCPD Command Terminal (MCPD iPad Portable Terminal)
function MCPD_POLICE.CmdOpenTerminal(ply)
    if not RequireMCPDDuty(ply) then return end

    if ply:Alive() then
        if not ply:HasWeapon("weapon_mcpd_tablet") then
            ply:Give("weapon_mcpd_tablet")
        end
        ply:SelectWeapon("weapon_mcpd_tablet")
    end

    if MCPD_POLICE.SendTerminalSnapshot then
        MCPD_POLICE.SendTerminalSnapshot(ply, NULL, true)
    else
        MCPD_POLICE.SendDispatchChat(ply, "[MCPD iPad] ", "MCPD iPad Portable Terminal network is initializing.", false)
    end
end

-- COMMAND 5: Run Background Records Check (2x [R] on MCPD iPad Portable Terminal!)
-- Dispatcher immediately checks the NPC's record, authorizes lethal force, and assigns a 2-Star Wanted Level!
function MCPD_POLICE.CmdCheckRecords(ply)
    if not RequireMCPDDuty(ply) then return end

    local now = CurTime()
    if now < (ply.MCPD_NextRecordCheck or 0) then return end
    ply.MCPD_NextRecordCheck = now + 1.4

    local tr = ply:GetEyeTrace()
    local target = nil

    local function IsCheckableNPC(ent)
        if not IsValid(ent) or not ent:IsNPC() or ent:Health() <= 0 then return false end
        if ent.IsMCPDUnit or ent.IsMCPDMilitary or ent.MCPD_IsPrisonGuard or ent.IsEMSParamedic or ent.IsFirefighter or ent.IsCoronerOfficer or ent.IsDetective then
            return false
        end
        return true
    end

    if IsCheckableNPC(tr.Entity) and tr.HitPos:DistToSqr(ply:GetPos()) <= (1100 * 1100) then
        target = tr.Entity
    end

    if not IsValid(target) then
        local bestD2 = 540 * 540
        local pPos = ply:GetPos()
        for _, npc in ipairs(ents.GetAll()) do
            if IsCheckableNPC(npc) then
                local d2 = npc:GetPos():DistToSqr(pPos)
                if d2 < bestD2 then
                    bestD2 = d2
                    target = npc
                end
            end
        end
    end

    if not IsValid(target) then
        MCPD_POLICE.SendDispatchChat(ply, "[MCPD Dispatch] ", "No civilian/suspect found in your crosshair to run a records check on.", false)
        return
    end

    local cleanName = (MCPD_POLICE.GetCleanEntityName and MCPD_POLICE.GetCleanEntityName(target)) or (target.PrintName or "Subject")
    ply:EmitSound("npc/metropolice/vo/on1.wav", 75, 104, 0.85, CHAN_AUTO)
    ply:EmitSound("buttons/blip1.wav", 68, 120, 0.55, CHAN_AUTO)

    local checkMsg = MCPD_POLICE.RadioText
        and MCPD_POLICE.RadioText(
            "Running criminal records check on '" .. cleanName .. "'...",
            "10-27 / 10-29 records check initiated on '" .. cleanName .. "'..."
        )
        or ("Running criminal records check on '" .. cleanName .. "'...")
    MCPD_POLICE.SendDispatchChat(ply, "[MCPD iPad] ", checkMsg, true)

    local plyRef = ply
    local tgtRef = target
    timer.Simple(0.55, function()
        if not IsValid(plyRef) or not IsValid(tgtRef) or tgtRef:Health() <= 0 then return end
        if not (MCPD_POLICE.IsPlayerOnDuty and MCPD_POLICE.IsPlayerOnDuty(plyRef)) then return end

        local curStars = tgtRef:GetNWInt("MCPD_WantedStars", 0) or 0
        local newStars = math.max(2, curStars)
        tgtRef.MCPD_LethalForceAuthorized = true

        if MCPD_POLICE.ForceNPCStars then
            MCPD_POLICE.ForceNPCStars(tgtRef, newStars, "MCPD Records Hit: Lethal force authorized on " .. cleanName .. "!", false)
        elseif MCPD_POLICE.SetWantedLevel then
            MCPD_POLICE.SetWantedLevel(tgtRef, newStars, false, "MCPD Records Hit: Lethal force authorized!", false, false, true)
        else
            tgtRef:SetNWInt("MCPD_WantedStars", newStars)
        end

        if MCPD_POLICE.AlertNearbyForce then
            MCPD_POLICE.AlertNearbyForce(tgtRef, 2200)
        end

        plyRef:EmitSound("npc/metropolice/vo/ten4.wav", 78, 100, 0.85, CHAN_VOICE)

        local replyMsg = MCPD_POLICE.RadioText
            and MCPD_POLICE.RadioText(
                "Records check hit on '" .. cleanName .. "' (2-Star Warrant)! You are authorized to use lethal force on this person.",
                "10-4, 10-29 warrant hit on '" .. cleanName .. "' (2 Stars)! You are authorized to use lethal force on this person."
            )
            or ("You are authorized to use lethal force on this person (" .. cleanName .. " — 2 Stars).")
        MCPD_POLICE.SendDispatchChat(plyRef, "[MCPD Dispatch] ", replyMsg, true)
    end)
end

-- Console Commands
concommand.Add("mcpd_request_backup", function(ply) MCPD_POLICE.CmdRequestBackup(ply) end)
concommand.Add("mcpd_report_body",    function(ply) MCPD_POLICE.CmdReportBody(ply) end)
concommand.Add("mcpd_report_suspect", function(ply) MCPD_POLICE.CmdReportSuspect(ply) end)
concommand.Add("mcpd_open_terminal",  function(ply) MCPD_POLICE.CmdOpenTerminal(ply) end)
concommand.Add("mcpd_check_records",  function(ply) MCPD_POLICE.CmdCheckRecords(ply) end)

-- Chat Commands (!cmd and /cmd)
hook.Add("PlayerSay", "MCPD_DutyActionChatCommands", function(ply, text)
    if not IsValid(ply) or not text then return end
    local low = string.lower(string.Trim(text))

    if low == "!backup" or low == "/backup" or low == "!requestbackup" or low == "/requestbackup" then
        MCPD_POLICE.CmdRequestBackup(ply)
        return ""
    elseif low == "!reportbody" or low == "/reportbody" or low == "!body" or low == "/body" then
        MCPD_POLICE.CmdReportBody(ply)
        return ""
    elseif low == "!reportsuspect" or low == "/reportsuspect" or low == "!suspect" or low == "/suspect" or low == "!reportciv" or low == "/reportciv" then
        MCPD_POLICE.CmdReportSuspect(ply)
        return ""
    elseif low == "!terminal" or low == "/terminal" or low == "!mdt" or low == "/mdt" or low == "!ipad" or low == "/ipad" then
        MCPD_POLICE.CmdOpenTerminal(ply)
        return ""
    elseif low == "!records" or low == "/records" or low == "!checkrecords" or low == "/checkrecords" then
        MCPD_POLICE.CmdCheckRecords(ply)
        return ""
    end
end)

-- ============================================================================
-- 6. ATTACKING AN ON-DUTY PLAYER FLAGS ATTACKER WANTED + OPTIONAL AUTO-BACKUP
-- ============================================================================

local function FlagAttackerForOfficerAssault(attacker, victimPly, isKill)
    if not IsValid(attacker) or attacker == victimPly then return end
    if attacker:IsPlayer() then
        -- Don't flag another on-duty MCPD officer (ROE handles friendly fire separately)
        if MCPD_POLICE.IsPlayerOnDuty and MCPD_POLICE.IsPlayerOnDuty(attacker) then return end
        local curStars = attacker:GetNWInt("MCPD_WantedStars", 0) or 0
        local targetStars = isKill and math.max(curStars, 4) or math.max(curStars, 3)
        if targetStars > curStars then
            local caption = isKill and "DISPATCH: Murder of an on-duty MCPD Officer!" or "DISPATCH: Assault on an on-duty MCPD Officer!"
            if MCPD_POLICE.SetWantedLevel then
                MCPD_POLICE.SetWantedLevel(attacker, targetStars, false, caption, false, false, true)
            else
                attacker:SetNWInt("MCPD_WantedStars", targetStars)
            end
        end
        if MCPD_POLICE.AlertNearbyForce then
            MCPD_POLICE.AlertNearbyForce(attacker, 3400)
        end
    elseif attacker:IsNPC() then
        if attacker.IsMCPDUnit or attacker.IsMCPDMilitary or attacker.MCPD_IsPrisonGuard or attacker.IsCoronerOfficer or attacker.IsDetective then return end
        local curStars = attacker:GetNWInt("MCPD_WantedStars", 0) or 0
        local targetStars = isKill and math.max(curStars, 4) or math.max(curStars, 3)
        if targetStars > curStars then
            local caption = isKill and "Suspect killed an on-duty MCPD Officer!" or "Suspect opened fire on an on-duty MCPD Officer!"
            if MCPD_POLICE.ForceNPCStars then
                MCPD_POLICE.ForceNPCStars(attacker, targetStars, caption, false)
            elseif MCPD_POLICE.SetWantedLevel then
                MCPD_POLICE.SetWantedLevel(attacker, targetStars, false, caption, false, false, true)
            else
                attacker:SetNWInt("MCPD_WantedStars", targetStars)
            end
        end
        if MCPD_POLICE.AlertNearbyForce then
            MCPD_POLICE.AlertNearbyForce(attacker, 3400)
        end
    end
end

hook.Add("EntityTakeDamage", "MCPD_OnDutyPlayerShotByHostile", function(target, dmginfo)
    if not IsValid(target) or not target:IsPlayer() or not dmginfo then return end
    if dmginfo:GetDamage() <= 0 then return end
    if not (MCPD_POLICE.IsPlayerOnDuty and MCPD_POLICE.IsPlayerOnDuty(target)) then return end

    local attacker = dmginfo:GetAttacker()
    if IsValid(attacker) and not attacker:IsPlayer() and not attacker:IsNPC() then
        local drv = MCPD_POLICE.GetVehicleDriverPlayer and MCPD_POLICE.GetVehicleDriverPlayer(attacker) or nil
        if IsValid(drv) then attacker = drv end
    end
    if not IsValid(attacker) or attacker == target then return end
    if not attacker:IsPlayer() and not attacker:IsNPC() then return end

    local now = CurTime()

    -- 1. Same logic as shooting any MCPD cop: attacker immediately gets Wanted Stars!
    if now >= (attacker.MCPD_NextAssaultFlag or 0) then
        attacker.MCPD_NextAssaultFlag = now + 2.5
        FlagAttackerForOfficerAssault(attacker, target, false)
    end

    -- 2. Optional Player Police feature (OFF by default): Automatically call backup when shot at!
    local cvAuto = GetConVar("tbmg_mcpd_auto_backup")
    if cvAuto and cvAuto:GetBool() and now >= (target.MCPD_NextAutoBackup or 0) then
        -- Ignore friendly MCPD accidental hits
        local isFriendlyCop = (attacker:IsPlayer() and MCPD_POLICE.IsPlayerOnDuty and MCPD_POLICE.IsPlayerOnDuty(attacker))
            or (attacker:IsNPC() and (attacker.IsMCPDUnit or attacker.IsMCPDMilitary))
        if not isFriendlyCop then
            target.MCPD_NextAutoBackup = now + 26.0
            local autoLine = MCPD_POLICE.RadioText
                and MCPD_POLICE.RadioText(
                    "Shots fired! I'm taking fire — calling for backup right now!",
                    "10-33! 11-99 officer under fire at my 10-20, auto-requesting 10-78 Code-3 backup!"
                )
                or "Shots fired! Calling for backup!"
            MCPD_POLICE.SendDispatchChat(target, "[Officer Auto-Radio] ", autoLine, false)
            target.MCPD_NextBackupCmd = 0
            MCPD_POLICE.CmdRequestBackup(target)
        end
    end
end)

hook.Add("PlayerDeath", "MCPD_OnDutyPlayerKilledByHostile", function(victim, _, attacker)
    if not IsValid(victim) or not (MCPD_POLICE.IsPlayerOnDuty and MCPD_POLICE.IsPlayerOnDuty(victim)) then return end
    if IsValid(attacker) and attacker ~= victim then
        FlagAttackerForOfficerAssault(attacker, victim, true)
    end
end)

-- ============================================================================
-- 7. OPTIONAL AUTO-REPORT DEAD BODIES AS AN ON-DUTY OFFICER (OFF BY DEFAULT)
-- ============================================================================

local nextAutoBodyScan = 0
hook.Add("Think", "MCPD_OfficerAutoReportBodies", function()
    local now = CurTime()
    if now < nextAutoBodyScan then return end
    nextAutoBodyScan = now + 1.25

    local cvAutoBody = GetConVar("tbmg_mcpd_auto_report_bodies")
    if not cvAutoBody or not cvAutoBody:GetBool() then return end
    if not TBMG_EMERGENCY then return end

    for _, ply in ipairs(player.GetAll()) do
        if IsValid(ply) and ply:Alive() and MCPD_POLICE.IsPlayerOnDuty and MCPD_POLICE.IsPlayerOnDuty(ply) then
            if now >= (ply.MCPD_NextAutoBodyReport or 0) then
                local pPos = ply:GetPos()
                for _, rag in ipairs(ents.FindByClass("prop_ragdoll")) do
                    if IsValid(rag) and not rag.MCPD_AutoReported then
                        local rec = rag.TBMG_BodyRecord
                        local alreadyHandled = rec and (rec.state == "ems_dispatched" or rec.state == "coroner_dispatched" or rec.state == "resolved" or rec.state == "revived")
                        if not alreadyHandled and rag:GetPos():DistToSqr(pPos) <= (440 * 440) and ply:Visible(rag) then
                            rag.MCPD_AutoReported = true
                            ply.MCPD_NextAutoBodyReport = now + 4.5

                            if not rec and TBMG_EMERGENCY.RegisterDeadBody then
                                rec = TBMG_EMERGENCY.RegisterDeadBody(rag, rag:GetPos(), "Deceased Citizen", rag:GetModel(), rag:GetSkin() or 0, "npc_citizen")
                            end
                            if rec then
                                local reused = false
                                if rec.triageDone and TBMG_EMERGENCY.DispatchCoronerVan then
                                    local _, wasReused = TBMG_EMERGENCY.DispatchCoronerVan(rec, false)
                                    reused = wasReused == true
                                    if reused then
                                        MCPD_POLICE.SendDispatchChat(ply, "[Officer Auto-Report] ", "Added another body at this scene to The Coroner's pickup list.", false)
                                    else
                                        ply:EmitSound("npc/metropolice/vo/on1.wav", 75, 100, 0.85, CHAN_AUTO)
                                        local callLine = MCPD_POLICE.RadioText
                                            and MCPD_POLICE.RadioText(
                                                "Dispatch, found an unrevived body at my location — sending The Coroner.",
                                                "Dispatch, 10-55 cleared by EMS at my 10-20 — requesting 10-79 Coroner unit."
                                            )
                                            or "Found a body — calling The Coroner."
                                        MCPD_POLICE.SendDispatchChat(ply, "[Officer Auto-Report] ", callLine, true)
                                    end
                                elseif TBMG_EMERGENCY.DispatchAmbulance then
                                    rec.state = "ems_dispatched"
                                    rec.reportedPos = rag:GetPos()
                                    local _, wasReused = TBMG_EMERGENCY.DispatchAmbulance(rec, false)
                                    reused = wasReused == true
                                    if reused then
                                        MCPD_POLICE.SendDispatchChat(ply, "[Officer Auto-Report] ", "Added another body at this scene to the responding EMS crew.", false)
                                    else
                                        ply:EmitSound("npc/metropolice/vo/on1.wav", 75, 100, 0.85, CHAN_AUTO)
                                        local callLine = MCPD_POLICE.RadioText
                                            and MCPD_POLICE.RadioText(
                                                "Dispatch, I found a body at my location — sending EMS right away.",
                                                "Dispatch, 10-55 deceased subject located at my 10-20 — requesting 10-52 EMS unit."
                                            )
                                            or "Found a body — calling EMS."
                                        MCPD_POLICE.SendDispatchChat(ply, "[Officer Auto-Report] ", callLine, true)
                                    end
                                end
                            end
                            break
                        end
                    end
                end
            end
        end
    end
end)

-- ============================================================================
-- 8. MCPD POLICE RADIO PRIVACY, DISPATCH BROADCASTS & AMBIENT METROCOP CHATTER
-- ============================================================================

-- Returns (canHear:bool, source:"officer"|"scanner"|nil)
function MCPD_POLICE.CanHearPoliceRadio(ply)
    if not IsValid(ply) or not ply:IsPlayer() or ply:IsBot() then return false, nil end
    if MCPD_POLICE.IsPlayerOnDuty and MCPD_POLICE.IsPlayerOnDuty(ply) then
        return true, "officer"
    end
    if ply:Alive() and ply:GetNWBool("MCPD_ScannerOn", false) and ply:HasWeapon("weapon_mcpd_scanner") then
        return true, "scanner"
    end
    return false, nil
end

-- Broadcast a police dispatch text + optional Metrocop radio voice clip ONLY to:
--   1. On-duty MCPD Officers (automatic built-in duty radio)
--   2. Civilians carrying a powered-ON `weapon_mcpd_scanner`
-- Regular off-duty civilians without an active scanner NEVER receive these dispatches!
function MCPD_POLICE.BroadcastPoliceRadio(normalMsg, codeMsg, voSound, customTag)
    local msg = ""
    if normalMsg and normalMsg ~= "" then
        msg = (MCPD_POLICE.RadioText and MCPD_POLICE.RadioText(normalMsg, codeMsg)) or normalMsg
    end
    voSound = tostring(voSound or "")

    for _, ply in ipairs(player.GetAll()) do
        local canHear, mode = MCPD_POLICE.CanHearPoliceRadio(ply)
        if canHear then
            local tag = customTag
            if not tag or tag == "" then
                tag = (mode == "scanner") and "[MCPD Scanner] " or "[MCPD Dispatch] "
            elseif mode == "scanner" and not string.find(tag, "Scanner", 1, true) then
                tag = "[MCPD Scanner] " .. tag
            end

            net.Start("MCPD_RadioBroadcast")
                net.WriteString(tag)
                net.WriteString(msg)
                net.WriteString(voSound)
                net.WriteBool(mode == "scanner")
            net.Send(ply)
        end
    end
end

-- Proven stock HL2 Metrocop radio voice clips for live ambient MCPD radio chatter
local AMBIENT_RADIO_CALM = {
    "npc/metropolice/vo/unitis10-8standingby.wav",
    "npc/metropolice/vo/ten4.wav",
    "npc/metropolice/vo/copy.wav",
    "npc/metropolice/vo/investigating10-103.wav",
    "npc/metropolice/vo/possiblelevel3civilprivacyviolator.wav",
}

local AMBIENT_RADIO_ACTIVE = {
    "npc/metropolice/vo/allunitsrespondcode3.wav",
    "npc/metropolice/vo/shotsfiredhostilemalignants.wav",
    "npc/metropolice/vo/11-99officerneedsassistance.wav",
    "npc/metropolice/vo/investigating10-103.wav",
    "npc/metropolice/vo/officerdowncode3tomy10-20.wav",
}

local nextAmbientRadioAt = 0
hook.Add("Think", "MCPD_AmbientPoliceRadioChatter", function()
    local now = CurTime()
    if now < nextAmbientRadioAt then return end
    nextAmbientRadioAt = now + math.Rand(13.0, 22.0)

    -- Only transmit if at least one player is on MCPD duty OR running an ON MCPD Scanner
    local listeners = {}
    for _, ply in ipairs(player.GetAll()) do
        local ok, mode = MCPD_POLICE.CanHearPoliceRadio(ply)
        if ok then
            listeners[#listeners + 1] = { ply = ply, isScanner = (mode == "scanner") }
        end
    end
    if #listeners == 0 then return end

    -- Pick contextual Metrocop voice chatter (combat/pursuit if wanted threats exist, calm patrol otherwise!)
    local hasActiveThreat = (MCPD_POLICE.IsCivilWarActive and MCPD_POLICE.IsCivilWarActive()) or false
    if not hasActiveThreat then
        for _, ent in ipairs(ents.GetAll()) do
            if IsValid(ent) and (ent:IsPlayer() or ent:IsNPC()) and (ent:GetNWInt("MCPD_WantedStars", 0) or 0) >= 1 then
                hasActiveThreat = true
                break
            end
        end
    end

    local pool = hasActiveThreat and AMBIENT_RADIO_ACTIVE or AMBIENT_RADIO_CALM
    local clip = pool[math.random(#pool)]

    for _, rec in ipairs(listeners) do
        net.Start("MCPD_RadioBroadcast")
            net.WriteString("")
            net.WriteString("") -- voice-only ambient radio chatter (never spams chat!)
            net.WriteString(clip)
            net.WriteBool(rec.isScanner)
        net.Send(rec.ply)
    end
end)

-- Keep scanner power state cleanly synced on death / drop
hook.Add("PlayerDeath", "MCPD_ScannerOffOnDeath", function(ply)
    if IsValid(ply) and ply:GetNWBool("MCPD_ScannerOn", false) then
        ply:SetNWBool("MCPD_ScannerOn", false)
    end
end)

hook.Add("PlayerDroppedWeapon", "MCPD_ScannerOffOnDrop", function(ply, wep)
    if IsValid(ply) and IsValid(wep) and wep:GetClass() == "weapon_mcpd_scanner" then
        ply:SetNWBool("MCPD_ScannerOn", false)
    end
end)
