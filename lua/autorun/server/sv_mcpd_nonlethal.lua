--[[===========================================================================
    MCPD Non-Lethal Arrest System, 5-Press [SPACE] Resist & "BUSTED" Prison Flow
    ---------------------------------------------------------------------------
    Part of "TbMg's Country Collection".
    Controlled by two separate Hold-C -> TBMG Settings checkboxes (BOTH OFF by default):
      1. `tbmg_mcpd_nonlethal_arrest_players` (Default 0 = OFF)
         • OFF: Classic MCPD shoot-first lethal combat at 2+ stars.
         • ON:  At 2 stars, officers aim & shout surrender commands like real-life
                officers (Taser + Beanbag Shotgun + Glock lethal cover). If the
                player ignores commands, officers deploy the yellow Taser and/or
                orange-and-black Beanbag Shotgun! While immobilized/being cuffed,
                the player can spam [SPACE] 5 times to resist & break free.
                Failing to resist (or surrendering) puts the player in handcuffs,
                triggers the dramatic "BUSTED" screen, and teleports them straight
                into the existing MCPD Prison cell!
      2. `tbmg_mcpd_nonlethal_arrest_npcs` (Default 0 = OFF)
         • OFF: Classic MCPD shoot-on-sight against wanted NPCs.
         • ON:  At 1-2 stars, officers order wanted humanoid NPCs to surrender
                and deploy Tasers & Beanbag Shotguns to handcuff & book them
                non-lethally (unless the NPC opens lethal fire!).
===========================================================================--]]

if not SERVER then return end

MCPD_POLICE = MCPD_POLICE or {}

util.AddNetworkString("MCPD_NonLethal_State")
util.AddNetworkString("MCPD_NonLethal_Busted")

local REQUIRED_RESIST_PRESSES = 5      -- Exact spec: 5 Spacebar presses (NOT 15!)
local STANDOFF_GRACE_PLY      = 6.5    -- Seconds of verbal surrender commands before Taser/Beanbag
local STANDOFF_GRACE_NPC      = 3.4    -- Seconds before officers deploy Taser/Beanbag on wanted NPC
local CUFF_DURATION_RESIST    = 3.4    -- Seconds officer takes to cuff a subdued player (window for 5x SPACE!)
local CUFF_DURATION_VOLUNTARY = 1.65   -- Quick clean cuffing when player voluntarily surrenders
local BUSTED_SCREEN_SECONDS   = 2.8    -- Dramatic "BUSTED" overlay hold before Prison teleport
local RESIST_IMMUNITY_SECONDS = 3.5    -- Grace period after successfully resisting so player can run/fight
local ENGAGE_RADIUS           = 1250
local ENGAGE_RADIUS_SQR       = ENGAGE_RADIUS * ENGAGE_RADIUS

local PHASE_STANDOFF  = 1
local PHASE_ESCALATE  = 2
local PHASE_SUBDUED   = 3
local PHASE_CUFFING   = 4
local PHASE_BUSTED    = 5

local HUMANOID_NPC_CLASSES = {
    npc_citizen = true,
    npc_barney  = true,
    npc_alyx    = true,
    npc_kleiner = true,
    npc_eli     = true,
    npc_mossman = true,
    npc_monk    = true,
    npc_breen   = true,
    npc_gman    = true,
}

local NONLETHAL_WEAPONS = {
    weapon_mcpd_taser     = true,
    weapon_mcpd_beanbag   = true,
    weapon_mcpd_surrender = true,
    surrender             = true,
    headrubs              = true,
    weapon_stunstick      = true,
    weapon_crowbar        = false,
}

local VOICE_HOLDIT = {
    "npc/metropolice/vo/holdit.wav",
    "npc/metropolice/vo/dontmove.wav",
    "npc/metropolice/vo/freeze.wav",
}
local VOICE_FINAL = {
    "npc/metropolice/vo/finalwarning.wav",
    "npc/metropolice/vo/getdown.wav",
    "npc/metropolice/vo/apply.wav",
}
local VOICE_CUFF = {
    "npc/metropolice/vo/isolate.wav",
    "npc/metropolice/vo/restrict.wav",
    "npc/metropolice/vo/holditrightthere.wav",
}
local VOICE_CUSTODY = {
    "npc/metropolice/vo/11-99officerneedsassistance.wav",
    "npc/metropolice/vo/suspectisbleeding.wav",
    "npc/metropolice/vo/inposition.wav",
}

local ActiveSessions  = {} -- [ent] = session table
local LethalOverride  = {} -- [ent] = true (cleared when stars hit 0 or death/respawn)
local BookedNPCs      = {} -- [npc] = true (already cuffed & being booked)
local SpacePrevDown   = {} -- [ply] = bool (rising-edge Spacebar detector)
local LastHUDNetSend  = {} -- [ply] = CurTime()

local function IsPlayerNonLethalEnabled()
    local cv = GetConVar("tbmg_mcpd_nonlethal_arrest_players")
    return cv and cv:GetBool() or false
end

local function IsSwatArrestEnabled()
    local cv = GetConVar("tbmg_swat_always_arrest")
    return cv and cv:GetBool() or false
end

-- With the SWAT setting on: a wanted player with SWAT close by is arrested, whatever their stars
local function IsSwatArrest(ply)
    -- SWAT also arrest, taser first, whoever they have just gone in on (see StartSwatStandoff), setting or not
    local ordered = IsValid(ply) and (ply.MCPD_SwatTaserUntil or 0) > CurTime()
    if not (IsSwatArrestEnabled() or ordered) or not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return false end
    if ply:GetNWBool("MCPD_PlayerOnDuty", false) then return false end
    local imp = MCPD_POLICE.GetImprisonedTable and MCPD_POLICE.GetImprisonedTable()
    if imp and imp[ply] then return false end
    if ((MCPD_POLICE.GetEntityStars and MCPD_POLICE.GetEntityStars(ply)) or 0) < 1 then return false end
    local active = MCPD_POLICE.GetActiveMCPDTable and MCPD_POLICE.GetActiveMCPDTable() or {}
    local pos = ply:GetPos()
    for npc, state in pairs(active) do
        if state.isSWAT and IsValid(npc) and npc:Health() > 0 and npc:GetPos():DistToSqr(pos) <= ENGAGE_RADIUS_SQR then
            return true
        end
    end
    return false
end

local function IsNPCNonLethalEnabled()
    local cv = GetConVar("tbmg_mcpd_nonlethal_arrest_npcs")
    return cv and cv:GetBool() or false
end

local function IsHumanoidSuspectNPC(ent)
    if not IsValid(ent) or not ent:IsNPC() then return false end
    if ent.IsMCPDUnit or ent.IsMCPDMilitary or ent.MCPD_IsPrisonGuard or ent.MCPD_Owner then return false end
    if ent.BG_BullseyeOwner or ent.MCPD_WantedProxyOwner then return false end
    if ent.IsTBMGRPGGang then return false end -- Heavy 5★ RPG gang is always lethal
    return HUMANOID_NPC_CLASSES[ent:GetClass()] == true or ent.IsTBMGCriminal == true or ent.IsFleeingChaseSuspect == true or ent.IsSketchyGunDealer == true
end

local function IsPlayerSurrenderingNow(ply)
    if not IsValid(ply) or not ply:IsPlayer() then return false end
    if ply:GetNWBool("MCPD_PlayerSurrendering", false) or ply:GetNWBool("MCPD_HandsUp", false) then return true end
    local wep = ply:GetActiveWeapon()
    if IsValid(wep) then
        local cls = string.lower(wep:GetClass() or "")
        if (cls == "weapon_mcpd_surrender" or cls == "surrender") and ply:KeyDown(IN_ATTACK) then
            return true
        end
    end
    return false
end

local function SetHandcuffedBonePose(ent, cuffed)
    if not IsValid(ent) then return end
    local bones = {
        { "ValveBiped.Bip01_L_UpperArm", cuffed and Angle( 22, -48, -28) or Angle(0, 0, 0) },
        { "ValveBiped.Bip01_R_UpperArm", cuffed and Angle(-22, -48,  28) or Angle(0, 0, 0) },
        { "ValveBiped.Bip01_L_Forearm",  cuffed and Angle( 14, -52,  18) or Angle(0, 0, 0) },
        { "ValveBiped.Bip01_R_Forearm",  cuffed and Angle(-14, -52, -18) or Angle(0, 0, 0) },
    }
    for _, b in ipairs(bones) do
        local idx = ent:LookupBone(b[1])
        if idx and idx >= 0 then
            ent:ManipulateBoneAngles(idx, b[2])
        end
    end
end

local function SetSurrenderHandsUpBonePose(ent, up)
    if not IsValid(ent) then return end
    local bones = {
        { "ValveBiped.Bip01_L_UpperArm", up and Angle(-26, -78,  18) or Angle(0, 0, 0) },
        { "ValveBiped.Bip01_R_UpperArm", up and Angle( 26, -78, -18) or Angle(0, 0, 0) },
        { "ValveBiped.Bip01_L_Forearm",  up and Angle( 12, -42,  24) or Angle(0, 0, 0) },
        { "ValveBiped.Bip01_R_Forearm",  up and Angle(-12, -42, -24) or Angle(0, 0, 0) },
    }
    for _, b in ipairs(bones) do
        local idx = ent:LookupBone(b[1])
        if idx and idx >= 0 then
            ent:ManipulateBoneAngles(idx, b[2])
        end
    end
end

local function SendPlayerHUDState(ply, active, phase, resistCount, resistGoal, cuffFrac, statusText)
    if not IsValid(ply) or not ply:IsPlayer() then return end
    LastHUDNetSend[ply] = CurTime()
    net.Start("MCPD_NonLethal_State")
        net.WriteBool(active == true)
        net.WriteUInt(math.Clamp(phase or 0, 0, 7), 4)
        net.WriteUInt(math.Clamp(resistCount or 0, 0, 15), 4)
        net.WriteUInt(math.Clamp(resistGoal or REQUIRED_RESIST_PRESSES, 1, 15), 4)
        net.WriteFloat(math.Clamp(cuffFrac or 0, 0, 1))
        net.WriteString(statusText or "")
    net.Send(ply)
end

local function PlayOfficerLine(npc, tbl)
    if not IsValid(npc) or not tbl or #tbl == 0 then return end
    local snd = tbl[math.random(#tbl)]
    if MCPD_POLICE.PlayOfficerVoice then
        MCPD_POLICE.PlayOfficerVoice(npc, snd)
    else
        npc:EmitSound(snd, 80, 100, 0.9, CHAN_VOICE)
    end
end

local function LockOfficerForNonLethal(npc, state, target, roleWep)
    if not IsValid(npc) or npc:Health() <= 0 or not state then return end
    if not state.nonLethalLocked then
        state.nonLethalLocked = true
        state.nonLethalTarget = target
        npc:CapabilitiesRemove(CAP_WEAPON_RANGE_ATTACK1)
        npc:CapabilitiesRemove(CAP_WEAPON_RANGE_ATTACK2)
        npc:CapabilitiesRemove(CAP_WEAPON_MELEE_ATTACK1)
    end
    state.nonLethalTarget = target
    npc:AddEntityRelationship(target, D_NU, 99)
    if npc:GetEnemy() == target then
        npc:SetEnemy(NULL)
    end
    if roleWep and roleWep ~= "" and MCPD_POLICE.SetMCPDWeapon then
        local cur = npc:GetActiveWeapon()
        if not IsValid(cur) or cur:GetClass() ~= roleWep then
            MCPD_POLICE.SetMCPDWeapon(npc, state, roleWep, false)
        end
    end
end

local function UnlockOfficerFromNonLethal(npc, state, resumeLethalOnTarget, target)
    if not IsValid(npc) or not state then return end
    if not state.nonLethalLocked then return end
    state.nonLethalLocked = false
    state.nonLethalTarget = nil
    npc._NLRushLastDist, npc._NLRushStalls, npc._NLNextMove = nil, nil, nil

    if npc:Health() > 0 then
        npc:CapabilitiesAdd(CAP_WEAPON_RANGE_ATTACK1)
        npc:CapabilitiesAdd(CAP_WEAPON_RANGE_ATTACK2)
        npc:CapabilitiesAdd(CAP_WEAPON_MELEE_ATTACK1)
        npc:ClearSchedule()

        -- Detach any active Taser wires cleanly when exiting standoff
        local curWep = npc:GetActiveWeapon()
        if IsValid(curWep) and curWep:GetClass() == "weapon_mcpd_taser" and curWep.DetachAllBays then
            curWep:DetachAllBays(false)
        end

        if resumeLethalOnTarget and IsValid(target) then
            -- SWAT caught holding the beanbag or taser when you open fire go straight to the pistol
            local held = IsValid(curWep) and curWep:GetClass() or ""
            if state.isSWAT and LethalOverride[target] and (held == "weapon_mcpd_beanbag" or held == "weapon_mcpd_taser") then
                state.swatSidearm = true
            end
            if MCPD_POLICE.SetMCPDWeapon then
                MCPD_POLICE.SetMCPDWeapon(npc, state, state.swatSidearm and "weapon_mcpd_glock" or state.info.combatWep or "weapon_mcpd_glock", false)
            end
            npc:AddEntityRelationship(target, D_HT, 99)
            npc:UpdateEnemyMemory(target, target:GetPos())
            npc:SetEnemy(target)
        else
            -- Return cleanly to regular patrol weapon
            if MCPD_POLICE.SetMCPDWeapon then
                local backWep = (state.isSWAT or state.isJuggernaut) and (state.info.patrolWep or state.info.combatWep or "weapon_smg1") or (state.patrolStanceWep or "")
                MCPD_POLICE.SetMCPDWeapon(npc, state, backWep, false)
            end
        end
    end
end

-- Public query used by `sv_mcpd_police.lua` to prevent premature lethal shots on non-lethal targets!
function MCPD_POLICE.ShouldUseNonLethalOn(ent)
    if not IsValid(ent) then return false end
    if TBMG_CUFFS and TBMG_CUFFS.IsCuffed and TBMG_CUFFS.IsCuffed(ent) then return true end
    if MCPD_POLICE.IsCivilWarActive and MCPD_POLICE.IsCivilWarActive() then return false end
    if MCPD_POLICE.IsApexTruceActive and MCPD_POLICE.IsApexTruceActive() then return false end
    if LethalOverride[ent] then return false end    -- you shot back: the beanbags and tasers go away
    if IsSwatArrest(ent) then return true end

    local stars = (MCPD_POLICE.GetEntityStars and MCPD_POLICE.GetEntityStars(ent)) or 0
    if ent:IsPlayer() then
        if not IsPlayerNonLethalEnabled() then return false end
        if not ent:Alive() then return false end
        if ent:GetNWBool("MCPD_PlayerOnDuty", false) then return false end
        local imp = MCPD_POLICE.GetImprisonedTable and MCPD_POLICE.GetImprisonedTable()
        if imp and imp[ent] then return false end
        -- Active BUSTED session stays protected during the 2.8s teleport handoff
        local sess = ActiveSessions[ent]
        if sess and sess.phase == PHASE_BUSTED then return true end
        return stars == 2
    elseif ent:IsNPC() then
        if not IsNPCNonLethalEnabled() then return false end
        if ent:Health() <= 0 or BookedNPCs[ent] then return false end
        if not IsHumanoidSuspectNPC(ent) then return false end
        return stars >= 1 and stars <= 2
    end
    return false
end

local function EndSession(ent, resumeLethal)
    local sess = ActiveSessions[ent]
    if not sess then return end
    ActiveSessions[ent] = nil

    local activeMCPD = MCPD_POLICE.GetActiveMCPDTable and MCPD_POLICE.GetActiveMCPDTable() or {}
    for npc, _ in pairs(sess.officers) do
        if IsValid(npc) and activeMCPD[npc] then
            UnlockOfficerFromNonLethal(npc, activeMCPD[npc], resumeLethal, ent)
        end
    end

    if IsValid(ent) and ent:IsPlayer() then
        SpacePrevDown[ent] = nil
        ent:SetNWBool("MCPD_NonLethalCuffed", false)
        ent:SetNWBool("MCPD_NonLethalGrappled", false)
        if sess.phase == PHASE_BUSTED then
            ent:Freeze(false)
            SetHandcuffedBonePose(ent, false)
        end
        SendPlayerHUDState(ent, false, 0, 0, REQUIRED_RESIST_PRESSES, 0, "")
    end
end

local function TriggerLethalOverride(ent, reasonMsg)
    if not IsValid(ent) then return end
    if LethalOverride[ent] then return end
    LethalOverride[ent] = true

    local hadSess = ActiveSessions[ent] ~= nil
    if hadSess then
        local sess = ActiveSessions[ent]
        for npc, _ in pairs(sess.officers) do
            if IsValid(npc) and npc:Health() > 0 then
                PlayOfficerLine(npc, { "npc/metropolice/vo/officerneedshelp.wav", "npc/metropolice/vo/destroythatcover.wav" })
                break
            end
        end
        EndSession(ent, true)
    end

    if ent:IsPlayer() and hadSess and reasonMsg then
        ent:ChatPrint("[MCPD] " .. reasonMsg)
    end

    if MCPD_POLICE.ApplyAllMCPDRelationships then
        MCPD_POLICE.ApplyAllMCPDRelationships()
    end
end

-- ============================================================================
-- 5-PRESS [SPACE] RESIST SYSTEM (PLAYERS ONLY)
-- ============================================================================

local function HandlePlayerResistSpaceTap(ply, cmd)
    local sess = ActiveSessions[ply]
    if not sess then return end
    if sess.phase ~= PHASE_SUBDUED then
        SpacePrevDown[ply] = false
        return
    end

    local down = cmd:KeyDown(IN_JUMP)
    local prev = SpacePrevDown[ply] or false
    SpacePrevDown[ply] = down

    -- Crisp rising-edge detection: player must physically tap [SPACE] 5 times!
    if down and not prev then
        sess.resistCount = (sess.resistCount or 0) + 1
        ply:EmitSound("physics/body/body_medium_impact_soft" .. math.random(1, 5) .. ".wav", 72, math.random(105, 122), 0.75, CHAN_AUTO)
        ply:ViewPunch(Angle(math.Rand(-2.6, 2.6), math.Rand(-3.2, 3.2), math.Rand(-2.0, 2.0)))

        if sess.resistCount >= REQUIRED_RESIST_PRESSES then
            -- RESIST SUCCESS! Snap Taser prongs & break free from arresting officer!
            sess.phase               = PHASE_ESCALATE
            sess.resistCount         = 0
            sess.cuffProgress        = 0
            sess.resistImmunityUntil = CurTime() + RESIST_IMMUNITY_SECONDS
            sess.timesResisted       = (sess.timesResisted or 0) + 1
            sess.nextTaseAttempt     = CurTime() + RESIST_IMMUNITY_SECONDS + 0.5
            sess.nextBeanbagAttempt  = CurTime() + RESIST_IMMUNITY_SECONDS + 0.2
            ply:SetNWBool("MCPD_NonLethalGrappled", false)

            if MCPD_TASER and MCPD_TASER.EndEntityTase then
                MCPD_TASER.EndEntityTase(ply, true)
            end
            if MCPD_BEANBAG and MCPD_BEANBAG.EndEntityDaze then
                MCPD_BEANBAG.EndEntityDaze(ply)
            end

            ply:EmitSound("physics/metal/metal_chainlink_impact_hard2.wav", 80, 124, 0.85, CHAN_AUTO)
            ply:PrintMessage(HUD_PRINTCENTER, "RESISTED ARREST! RUN OR FIGHT BACK!")

            -- Shove nearby cuffing officer back slightly so escape feels visceral!
            for npc, _ in pairs(sess.officers) do
                if IsValid(npc) and npc:Health() > 0 and npc:GetPos():DistToSqr(ply:GetPos()) < (150 * 150) then
                    local push = (npc:GetPos() - ply:GetPos())
                    push.z = 0
                    if push:LengthSqr() > 1 then push:Normalize() else push = Vector(1, 0, 0) end
                    npc:SetVelocity(push * 220 + Vector(0, 0, 90))
                    npc:SetSchedule(SCHED_FLINCH_PHYSICS)
                    PlayOfficerLine(npc, { "npc/metropolice/vo/suspectisbleeding.wav", "npc/metropolice/vo/backmeupimout.wav" })
                end
            end

            SendPlayerHUDState(ply, true, PHASE_ESCALATE, 0, REQUIRED_RESIST_PRESSES, 0, "BROKE FREE — MCPD PURSUING!")
        else
            SendPlayerHUDState(ply, true, PHASE_SUBDUED, sess.resistCount, REQUIRED_RESIST_PRESSES, sess.cuffProgress or 0, "OFFICER CUFFING — RESIST!")
        end
    end
end

-- Hook invoked by `weapon_mcpd_taser` BEFORE it strips IN_JUMP during full NMI shock!
hook.Add("MCPD_Taser_ResistJumpTick", "MCPD_NonLethal_TaserSpaceResist", function(ply, cmd)
    HandlePlayerResistSpaceTap(ply, cmd)
end)

-- Also lock movement & capture [SPACE] when player is beanbag-staggered or being grappled/cuffed (even after Taser expires)!
hook.Add("StartCommand", "MCPD_NonLethal_MovementLock", function(ply, cmd)
    local sess = ActiveSessions[ply]
    if not sess then return end

    if sess.phase == PHASE_BUSTED or sess.phase == PHASE_CUFFING then
        cmd:ClearMovement()
        cmd:RemoveKey(IN_ATTACK)
        cmd:RemoveKey(IN_ATTACK2)
        cmd:RemoveKey(IN_JUMP)
        cmd:RemoveKey(IN_RELOAD)
        return
    end

    if sess.phase == PHASE_SUBDUED then
        -- If NOT actively tased right this frame, handle Spacebar resist tap here directly!
        local isTased = MCPD_TASER and MCPD_TASER.IsEntityTased and MCPD_TASER.IsEntityTased(ply)
        if not isTased then
            HandlePlayerResistSpaceTap(ply, cmd)
        end
        cmd:ClearMovement()
        cmd:RemoveKey(IN_ATTACK)
        cmd:RemoveKey(IN_ATTACK2)
        cmd:RemoveKey(IN_JUMP)
        cmd:RemoveKey(IN_RELOAD)
    end
end)

-- ============================================================================
-- HANDCUFF COMPLETION -> "BUSTED" SCREEN -> MCPD PRISON TELEPORT!
-- ============================================================================

local function CompletePlayerArrest(ply, sess, arrestingCop)
    if not IsValid(ply) or not ply:Alive() or not sess or sess.phase == PHASE_BUSTED then return end
    sess.phase = PHASE_BUSTED

    -- Clean up electric shock / beanbag blur so the dramatic "BUSTED" screen shines clearly!
    if MCPD_TASER and MCPD_TASER.EndEntityTase then
        MCPD_TASER.EndEntityTase(ply, true)
    end
    if MCPD_BEANBAG and MCPD_BEANBAG.EndEntityDaze then
        MCPD_BEANBAG.EndEntityDaze(ply)
    end

    ply:SetNWBool("MCPD_NonLethalGrappled", false)
    ply:SetNWBool("MCPD_NonLethalCuffed", true)
    ply:Freeze(true)
    SetHandcuffedBonePose(ply, true)

    -- Metallic handcuff click-clack!
    ply:EmitSound("physics/metal/metal_chainlink_impact_hard1.wav", 82, 118, 0.95, CHAN_AUTO)
    timer.Simple(0.18, function()
        if IsValid(ply) then
            ply:EmitSound("items/ammocrate_close.wav", 78, 132, 0.85, CHAN_AUTO)
        end
    end)

    if IsValid(arrestingCop) then
        PlayOfficerLine(arrestingCop, VOICE_CUFF)
    end

    -- Clear resist bar and trigger dramatic client "BUSTED" screen!
    SendPlayerHUDState(ply, false, PHASE_BUSTED, 0, REQUIRED_RESIST_PRESSES, 1, "")
    net.Start("MCPD_NonLethal_Busted")
        net.WriteFloat(BUSTED_SCREEN_SECONDS)
        net.WriteString("2-Star Non-Lethal Arrest by MCPD")
    net.Send(ply)

    ply:ChatPrint("[MCPD] You were placed in handcuffs by the MCPD! Transporting to MCPD Prison...")

    -- After dramatic 2.8s "BUSTED" hold, teleport straight into the existing MCPD Prison cell!
    timer.Simple(BUSTED_SCREEN_SECONDS, function()
        if not IsValid(ply) then return end
        local stillSess = ActiveSessions[ply]
        EndSession(ply, false)
        LethalOverride[ply] = nil
        SetHandcuffedBonePose(ply, false)
        ply:SetNWBool("MCPD_NonLethalCuffed", false)
        ply:Freeze(false)

        if ply:Alive() and MCPD_POLICE.SendPlayerToPrison then
            MCPD_POLICE.SendPlayerToPrison(ply, "nonlethal_arrest")
        end
        if stillSess then
            stillSess.completed = true
        end
    end)
end

local function CompleteNPCArrest(npcTarget, sess, arrestingCop)
    if not IsValid(npcTarget) or npcTarget:Health() <= 0 or BookedNPCs[npcTarget] then return end
    BookedNPCs[npcTarget] = true

    if MCPD_TASER and MCPD_TASER.EndEntityTase then
        MCPD_TASER.EndEntityTase(npcTarget, true)
    end
    if MCPD_BEANBAG and MCPD_BEANBAG.EndEntityDaze then
        MCPD_BEANBAG.EndEntityDaze(npcTarget)
    end

    -- Strip suspect's weapon, handcuff arms behind back, freeze in custody
    local w = npcTarget:GetActiveWeapon()
    if IsValid(w) then w:Remove() end
    npcTarget:StopMoving()
    npcTarget:ClearSchedule()
    npcTarget:SetSchedule(SCHED_COWER)
    SetSurrenderHandsUpBonePose(npcTarget, false)
    SetHandcuffedBonePose(npcTarget, true)
    npcTarget:EmitSound("physics/metal/metal_chainlink_impact_hard1.wav", 80, 118, 0.90, CHAN_AUTO)

    if IsValid(arrestingCop) then
        PlayOfficerLine(arrestingCop, VOICE_CUFF)
    end

    local cleanName = (MCPD_POLICE.GetCleanEntityName and MCPD_POLICE.GetCleanEntityName(npcTarget)) or "Suspect"
    if MCPD_POLICE.SetWantedLevel then
        MCPD_POLICE.SetWantedLevel(npcTarget, 0, false, "", true, false, true)
    end

    local msg = "[MCPD] Officer placed " .. cleanName .. " in handcuffs using non-lethal force! (Suspect in custody)"
    for _, ply in ipairs(player.GetAll()) do
        if IsValid(ply) and ply:GetPos():DistToSqr(npcTarget:GetPos()) <= (2400 * 2400) then
            ply:ChatPrint(msg)
        end
    end

    EndSession(npcTarget, false)

    -- Hold cuffed suspect briefly then transport to MCPD booking cleanly
    timer.Simple(2.6, function()
        if IsValid(npcTarget) then
            npcTarget:EmitSound("npc/metropolice/vo/off1.wav", 74, 100, 0.75, CHAN_AUTO)
            BookedNPCs[npcTarget] = nil
            npcTarget:Remove()
        else
            BookedNPCs[npcTarget] = nil
        end
    end)
end

-- ============================================================================
-- REACT IMMEDIATELY TO TASER SHOCKS, BEANBAG IMPACTS & LETHAL OVERRIDES!
-- ============================================================================

hook.Add("MCPD_OnTaserShock", "MCPD_NonLethal_OnTased", function(target, attacker, wep, dur)
    if not IsValid(target) or not IsValid(attacker) or not attacker.IsMCPDUnit then return end
    local sess = ActiveSessions[target]
    if not sess then return end
    if sess.phase == PHASE_BUSTED or sess.phase == PHASE_CUFFING then return end

    if target:IsPlayer() then
        if CurTime() < (sess.resistImmunityUntil or 0) then return end
        if sess.phase ~= PHASE_SUBDUED then
            sess.phase        = PHASE_SUBDUED
            sess.resistCount  = 0
            sess.cuffProgress = sess.cuffProgress or 0
            sess.subduedUntil = CurTime() + math.max(dur or 5.0, 5.2)
            target:SetNWBool("MCPD_NonLethalGrappled", true)
            SendPlayerHUDState(target, true, PHASE_SUBDUED, 0, REQUIRED_RESIST_PRESSES, sess.cuffProgress, "TASED — OFFICER CLOSING IN TO CUFF!")
        else
            sess.subduedUntil = math.max(sess.subduedUntil or 0, CurTime() + (dur or 5.0))
        end
    elseif target:IsNPC() then
        sess.phase = PHASE_SUBDUED
        sess.subduedUntil = CurTime() + math.max(dur or 5.0, 5.0)
    end
end)

hook.Add("MCPD_OnBeanbagHit", "MCPD_NonLethal_OnBeanbag", function(target, attacker, wep, hitPos)
    if not IsValid(target) or not IsValid(attacker) or not attacker.IsMCPDUnit then return end
    local sess = ActiveSessions[target]
    if not sess then return end
    if sess.phase == PHASE_BUSTED or sess.phase == PHASE_CUFFING then return end

    if target:IsPlayer() then
        if CurTime() < (sess.resistImmunityUntil or 0) then return end
        sess.beanbagHits = (sess.beanbagHits or 0) + 1
        if sess.phase ~= PHASE_SUBDUED then
            sess.phase        = PHASE_SUBDUED
            sess.resistCount  = 0
            sess.cuffProgress = sess.cuffProgress or 0
            sess.subduedUntil = CurTime() + 4.4
            target:SetNWBool("MCPD_NonLethalGrappled", true)
            SendPlayerHUDState(target, true, PHASE_SUBDUED, 0, REQUIRED_RESIST_PRESSES, sess.cuffProgress, "BEANBAG HIT — OFFICER MOVING IN TO CUFF!")
        else
            sess.subduedUntil = math.max(sess.subduedUntil or 0, CurTime() + 4.0)
        end
    elseif target:IsNPC() then
        sess.phase = PHASE_SUBDUED
        sess.subduedUntil = CurTime() + 4.5
    end
end)

-- Instant lethal override if suspect injures an MCPD officer with lethal force!
hook.Add("EntityTakeDamage", "MCPD_NonLethal_LethalOverrideCheck", function(victim, dmg)
    if not IsValid(victim) or not victim.IsMCPDUnit then return end
    local att = dmg:GetAttacker()
    if not IsValid(att) or (not att:IsPlayer() and not att:IsNPC()) then return end
    if not ActiveSessions[att] and not (MCPD_POLICE.ShouldUseNonLethalOn and MCPD_POLICE.ShouldUseNonLethalOn(att)) then return end

    local inf = dmg:GetInflictor()
    local cls = IsValid(inf) and inf:GetClass() or ""
    if att:IsPlayer() and IsValid(att:GetActiveWeapon()) then
        cls = att:GetActiveWeapon():GetClass()
    end
    if NONLETHAL_WEAPONS[cls] then return end
    if dmg:GetDamage() < 3 then return end

    TriggerLethalOverride(att, "Officer attacked with lethal force! MCPD switching to lethal weapons!")
end)

-- Instant lethal override if a player fires a lethal gun RIGHT AT officers during a 2-star standoff!
hook.Add("EntityFireBullets", "MCPD_NonLethal_GunfireOverride", function(ent, data)
    if not IsValid(ent) then return end
    local sess = ActiveSessions[ent]
    if not sess or sess.phase == PHASE_BUSTED then return end

    local wep = ent.GetActiveWeapon and ent:GetActiveWeapon() or NULL
    local cls = IsValid(wep) and wep:GetClass() or ""
    if NONLETHAL_WEAPONS[cls] then return end

    -- Any live lethal firearm discharged during non-lethal standoff -> immediate lethal response!
    TriggerLethalOverride(ent, "Shots fired during standoff! Lethal force authorized!")
end)

-- Clean up state on death / disconnect / clear stars
hook.Add("PlayerDeath", "MCPD_NonLethal_CleanDeadPly", function(ply)
    LethalOverride[ply] = nil
    EndSession(ply, false)
    SetHandcuffedBonePose(ply, false)
end)

hook.Add("PlayerDeath", "MCPD_NonLethal_ForgetSwatOrder", function(ply) ply.MCPD_SwatTaserUntil = nil end)
hook.Add("PlayerSpawn", "MCPD_NonLethal_ForgetSwatOrder", function(ply) ply.MCPD_SwatTaserUntil = nil end)

hook.Add("PlayerDisconnected", "MCPD_NonLethal_CleanDiscPly", function(ply)
    LethalOverride[ply] = nil
    SpacePrevDown[ply]  = nil
    LastHUDNetSend[ply] = nil
    EndSession(ply, false)
end)

hook.Add("OnNPCKilled", "MCPD_NonLethal_CleanDeadNPC", function(npc)
    LethalOverride[npc] = nil
    BookedNPCs[npc]     = nil
    EndSession(npc, false)
end)

-- ============================================================================
-- MAIN NON-LETHAL STANDOFF, ESCALATION & ARREST CONTROLLER (0.20s TICK!)
-- ============================================================================

--- Weapon up at the shoulder while they're trying to stop someone, not hanging at the hip
local function HoldWeaponUp(npc)
    local wep = npc:GetActiveWeapon()
    if not IsValid(wep) then return end
    local cls = wep:GetClass()
    local pistol = cls == "weapon_mcpd_taser" or cls == "weapon_mcpd_glock"
    if npc:IsMoving() then
        npc:SetMovementActivity(pistol and ACT_WALK_AIM_PISTOL or ACT_WALK_AIM_RIFLE)
    else
        npc:SetNPCState(NPC_STATE_COMBAT)
        npc:SetActivity(pistol and ACT_IDLE_ANGRY_PISTOL or ACT_IDLE_ANGRY_SMG1)
    end
end

local function PositionAndAimOfficer(npc, target, slotIdx, desiredRange, forceRushCuff, now)
    if not IsValid(npc) or npc:Health() <= 0 or not IsValid(target) then return false, 9999 end

    local tPos  = target:GetPos()
    local nPos  = npc:GetPos()
    local dist  = nPos:Distance(tPos)
    local canSee = npc:Visible(target)

    if forceRushCuff then
        if dist > 92 then
            if now >= (npc._NLNextMove or 0) then
                npc._NLNextMove = now + 0.55
                -- No progress since the last rush order (curb / prop / NPC in the way)? Swing the
                -- approach angle around the suspect instead of re-pathing into the same obstruction.
                if npc._NLRushLastDist and dist > npc._NLRushLastDist - 6 then
                    npc._NLRushStalls = (npc._NLRushStalls or 0) + 1
                else
                    npc._NLRushStalls = 0
                end
                npc._NLRushLastDist = dist
                local dir = (nPos - tPos)
                dir.z = 0
                if dir:LengthSqr() > 1 then dir:Normalize() else dir = Vector(1, 0, 0) end
                local stalls = npc._NLRushStalls or 0
                if stalls >= 2 then
                    local swing = ((math.floor(stalls / 2) % 2 == 0) and 1 or -1) * math.min(40 + stalls * 15, 120)
                    dir = Angle(0, dir:Angle().y + swing, 0):Forward()
                end
                npc:SetLastPosition(tPos + dir * 52)
                npc:SetSchedule(SCHED_FORCED_GO_RUN)
            end
        else
            npc._NLRushLastDist, npc._NLRushStalls = nil, nil
            npc:StopMoving()
            npc:SetSchedule(SCHED_COMBAT_FACE)
        end
    else
        -- Fan officers out cleanly around suspect like real-life police!
        if (not canSee) or dist > desiredRange + 65 or dist < 115 then
            if now >= (npc._NLNextMove or 0) then
                npc._NLNextMove = now + 0.90
                local baseAng = (nPos - tPos):Angle().y
                local spreadOffset = (slotIdx == 1 and 0) or (slotIdx == 2 and 38) or (slotIdx == 3 and -38) or 75
                local fanRad = math.rad(baseAng + spreadOffset)
                local goalPos = tPos + Vector(math.cos(fanRad) * desiredRange, math.sin(fanRad) * desiredRange, 0)
                npc:SetLastPosition(goalPos)
                npc:SetSchedule(dist > desiredRange + 140 and SCHED_FORCED_GO_RUN or SCHED_FORCED_GO)
            end
        else
            npc:StopMoving()
            npc:SetSchedule(SCHED_COMBAT_FACE)
        end
    end

    -- Lock crisp visual aim directly onto suspect's torso!
    if canSee or dist < 150 then
        if not forceRushCuff then HoldWeaponUp(npc) end
        local toTarget = target:WorldSpaceCenter() - npc:EyePos()
        local ang = toTarget:Angle()
        npc:SetAngles(Angle(0, ang.y, 0))
        npc:SetPoseParameter("aim_yaw", 0)
        npc:SetPoseParameter("aim_pitch", math.Clamp(math.NormalizeAngle(ang.p), -45, 45))
    end

    return canSee, dist
end

local nextNLThink = 0

hook.Add("Think", "MCPD_NonLethal_MainThink", function()
    if TBMG_IsAIDisabled and TBMG_IsAIDisabled() then return end
    local now = CurTime()
    if now < nextNLThink then return end
    nextNLThink = now + 0.20

    local activeMCPD = MCPD_POLICE.GetActiveMCPDTable and MCPD_POLICE.GetActiveMCPDTable()
    if not activeMCPD then return end

    -- 1. Reset LethalOverride automatically whenever a suspect's wanted stars clear to 0!
    for ent, _ in pairs(LethalOverride) do
        if not IsValid(ent) then
            LethalOverride[ent] = nil
        else
            local st = (MCPD_POLICE.GetEntityStars and MCPD_POLICE.GetEntityStars(ent)) or 0
            if st <= 0 then
                LethalOverride[ent] = nil
            end
        end
    end

    -- 2. Discover eligible non-lethal targets (Players & Humanoid NPCs)
    local wantedTbl = MCPD_POLICE.GetEntityWantedTable and MCPD_POLICE.GetEntityWantedTable() or {}
    local candidates = {}

    if true then
        for _, ply in ipairs(player.GetAll()) do
            if IsValid(ply) and not ply:GetNWBool("TBMG_Cuffed", false) and MCPD_POLICE.ShouldUseNonLethalOn(ply) then
                candidates[ply] = true
            end
        end
    end
    if IsNPCNonLethalEnabled() then
        for ent, _ in pairs(wantedTbl) do
            if IsValid(ent) and ent:IsNPC() and not ent.TBMG_Cuffed and MCPD_POLICE.ShouldUseNonLethalOn(ent) then
                candidates[ent] = true
            end
        end
    end

    -- End sessions whose target no longer qualifies (e.g., cleared wanted, climbed to 3+ stars, or toggle flipped OFF!)
    for ent, sess in pairs(ActiveSessions) do
        if sess.phase ~= PHASE_BUSTED then
            if not IsValid(ent) or not candidates[ent] then
                local st = IsValid(ent) and ((MCPD_POLICE.GetEntityStars and MCPD_POLICE.GetEntityStars(ent)) or 0) or 0
                EndSession(ent, st >= 2)
            end
        end
    end

    -- 3. Update every active / eligible target
    for target, _ in pairs(candidates) do
        local sess = ActiveSessions[target]
        if sess and sess.phase == PHASE_BUSTED then
            -- Hold tight while dramatic "BUSTED" screen counts down to prison teleport!
            continue
        end

        local tPos = target:GetPos()

        -- Collect up to 4 nearest living eligible MCPD officers within ENGAGE_RADIUS
        local nearby = {}
        local swatArrest = IsSwatArrest(target)
        for npc, state in pairs(activeMCPD) do
            if IsValid(npc) and npc:Health() > 0 and (state.isSWAT or not swatArrest) and not state.isParking and not state.isJuggernaut and not state.noGear and not state.standoffLocked and not state.batonBeatdown then
                if (not state.nonLethalLocked) or state.nonLethalTarget == target then
                    local d2 = npc:GetPos():DistToSqr(tPos)
                    if d2 <= ENGAGE_RADIUS_SQR then
                        nearby[#nearby + 1] = { npc = npc, state = state, d2 = d2 }
                    end
                end
            end
        end

        if #nearby == 0 then
            if sess then EndSession(target, false) end
            continue
        end

        table.sort(nearby, function(a, b) return a.d2 < b.d2 end)

        -- Start new non-lethal standoff session!
        if not sess then
            local isPly = target:IsPlayer()
            local swatOrder = isPly and (target.MCPD_SwatTaserUntil or 0) > now          -- SWAT taser first, no warnings
            sess = {
                target              = target,
                isPlayer            = isPly,
                phase               = swatOrder and PHASE_ESCALATE or PHASE_STANDOFF,
                startedAt           = now,
                startPos            = tPos,
                graceEnd            = swatOrder and now or (now + (isPly and STANDOFF_GRACE_PLY or STANDOFF_GRACE_NPC)),
                warnedFinal         = false,
                officers            = {},
                resistCount         = 0,
                cuffProgress        = 0,
                subduedUntil        = 0,
                resistImmunityUntil = 0,
                nextTaseAttempt     = now + 0.5,
                nextBeanbagAttempt  = now + 0.8,
                timesResisted       = 0,
                npcWillSurrender    = (not isPly) and (math.random() < 0.35),
            }
            ActiveSessions[target] = sess

            local leadCop = nearby[1].npc
            PlayOfficerLine(leadCop, VOICE_HOLDIT)
            if isPly then
                target:ChatPrint("[MCPD] Officer: \"MCPD! Put your hands up and don't move! Equip 'Surrender' or comply — non-lethal force ready!\"")
                if swatOrder then
                    SendPlayerHUDState(target, true, PHASE_ESCALATE, 0, REQUIRED_RESIST_PRESSES, 0, "SWAT — TASER! THEY ARE MOVING IN TO ARREST YOU!")
                else
                    SendPlayerHUDState(target, true, PHASE_STANDOFF, 0, REQUIRED_RESIST_PRESSES, 0, "MCPD STANDOFF — SURRENDER OR THEY WILL DEPLOY TASER!")
                end
            end
        end

        -- Select up to 4 participating officers & release anyone who dropped out of range
        local keepMap = {}
        local slotList = {}
        for i = 1, math.min(4, #nearby) do
            local entry = nearby[i]
            keepMap[entry.npc] = true
            slotList[i] = entry
        end
        for oldCop, _ in pairs(sess.officers) do
            if not keepMap[oldCop] then
                if IsValid(oldCop) and activeMCPD[oldCop] then
                    UnlockOfficerFromNonLethal(oldCop, activeMCPD[oldCop], false, target)
                end
                sess.officers[oldCop] = nil
            end
        end

        -- Assign real-life tactical weapon roles cleanly:
        --   Slot 1: Yellow Taser (`weapon_mcpd_taser`) — switches to Beanbag Shotgun if far (>390u) or already resisted!
        --   Slot 2: Orange-and-Black Beanbag Shotgun (`weapon_mcpd_beanbag`)!
        --   Slot 3: Custom Black MCPD Glock (`weapon_mcpd_glock`) as realistic lethal cover!
        --   Slot 4: Secondary Yellow Taser (`weapon_mcpd_taser`)!
        for i, entry in ipairs(slotList) do
            local npc, state = entry.npc, entry.state
            local dist = math.sqrt(entry.d2)
            local roleWep
            if i == 1 then
                roleWep = (dist > 395 or (sess.timesResisted or 0) >= 2) and "weapon_mcpd_beanbag" or "weapon_mcpd_taser"
            elseif i == 2 then
                roleWep = "weapon_mcpd_beanbag"
            elseif i == 3 then
                roleWep = state.isSWAT and "weapon_smg1" or "weapon_mcpd_glock"
            else
                roleWep = "weapon_mcpd_taser"
            end
            if swatArrest then roleWep = "weapon_mcpd_beanbag" end
            sess.officers[npc] = roleWep
            LockOfficerForNonLethal(npc, state, target, roleWep)
        end

        local leadCop = slotList[1].npc

        -- ====================================================================
        -- PHASE EVALUATION (STANDOFF -> ESCALATE -> SUBDUED -> CUFFING -> BUSTED!)
        -- ====================================================================

        if sess.isPlayer then
            -- 1. Voluntary Surrender check (Surrender SWEP / hands up!)
            if (sess.phase == PHASE_STANDOFF or sess.phase == PHASE_ESCALATE) and IsPlayerSurrenderingNow(target) then
                sess.phase        = PHASE_CUFFING
                sess.cuffProgress = 0
                PlayOfficerLine(leadCop, VOICE_CUFF)
                target:ChatPrint("[MCPD] Officer: \"Keep your hands up! Moving in to place you in handcuffs!\"")
                SendPlayerHUDState(target, true, PHASE_CUFFING, 0, REQUIRED_RESIST_PRESSES, 0, "SURRENDERED — OFFICER MOVING IN TO HANDCUFF")
            end

            -- 2. Standoff Grace Window -> Final Warning -> Escalate to Taser / Beanbag!
            if sess.phase == PHASE_STANDOFF then
                local movedDist = tPos:Distance(sess.startPos)
                if (not sess.warnedFinal) and now >= (sess.startedAt + STANDOFF_GRACE_PLY * 0.52) then
                    sess.warnedFinal = true
                    PlayOfficerLine(leadCop, VOICE_FINAL)
                    target:ChatPrint("[MCPD] Officer: \"Final warning! Raise your hands now or we deploy Taser!\"")
                    SendPlayerHUDState(target, true, PHASE_STANDOFF, 0, REQUIRED_RESIST_PRESSES, 0, "FINAL WARNING — SURRENDER NOW!")
                end
                if now >= sess.graceEnd or movedDist > 210 then
                    sess.phase = PHASE_ESCALATE
                    PlayOfficerLine(leadCop, { "npc/metropolice/vo/readytoamputate.wav", "npc/metropolice/vo/apply.wav" })
                    target:ChatPrint("[MCPD] Officer: \"Suspect non-compliant! Deploying Taser & Beanbag Shotgun!\"")
                    SendPlayerHUDState(target, true, PHASE_ESCALATE, 0, REQUIRED_RESIST_PRESSES, 0, "NON-LETHAL FORCE AUTHORIZED — TASER / BEANBAG!")
                end
            end

            -- 3. Move/Aim Officers & Execute Non-Lethal Fire or Handcuffing!
            local rushCuff = (sess.phase == PHASE_SUBDUED or sess.phase == PHASE_CUFFING)
            local closestDist = 9999
            local closestCop  = leadCop

            for i, entry in ipairs(slotList) do
                local npc     = entry.npc
                local roleWep = sess.officers[npc]
                local desired = (roleWep == "weapon_mcpd_taser") and 220 or 290
                local canSee, dist = PositionAndAimOfficer(npc, target, i, desired, rushCuff and (i == 1), now)

                if dist < closestDist then
                    closestDist = dist
                    closestCop  = npc
                end

                -- Deploy Yellow Taser or Orange-and-Black Beanbag Shotgun during PHASE_ESCALATE!
                if sess.phase == PHASE_ESCALATE and canSee and now >= (sess.resistImmunityUntil or 0) then
                    local curWep = npc:GetActiveWeapon()
                    if IsValid(curWep) then
                        local cls = curWep:GetClass()
                        if cls == "weapon_mcpd_taser" and dist <= 385 and now >= (sess.nextTaseAttempt or 0) then
                            sess.nextTaseAttempt = now + 2.6
                            npc:EmitSound("weapons/stunstick/spark1.wav", 78, 138, 0.85, CHAN_AUTO)
                            if curWep.FireCartridgeBay then
                                local aimDir = (target:WorldSpaceCenter() + Vector(0, 0, 4) - npc:GetShootPos()):GetNormalized()
                                curWep:FireCartridgeBay(aimDir, target)
                            end
                        elseif cls == "weapon_mcpd_beanbag" and dist <= 780 and now >= (sess.nextBeanbagAttempt or 0) then
                            sess.nextBeanbagAttempt = now + 2.2
                            if curWep.FireBeanbagRound then
                                local aimDir = (target:WorldSpaceCenter() - npc:GetShootPos()):GetNormalized()
                                curWep:FireBeanbagRound(aimDir, target)
                            end
                        end
                    end
                end
            end

            -- 4. Progress Handcuffing when Subdued (Tased / Beanbagged) or Voluntarily Surrendered!
            if sess.phase == PHASE_SUBDUED then
                if closestDist <= 115 then
                    -- Officer is right on top of the player putting handcuffs on!
                    sess.subduedUntil = math.max(sess.subduedUntil or 0, now + 0.8)
                    sess.cuffProgress = math.Clamp((sess.cuffProgress or 0) + (0.20 / CUFF_DURATION_RESIST), 0, 1)
                    if sess.cuffProgress >= 1.0 then
                        CompletePlayerArrest(target, sess, closestCop)
                    else
                        SendPlayerHUDState(target, true, PHASE_SUBDUED, sess.resistCount or 0, REQUIRED_RESIST_PRESSES, sess.cuffProgress, "HANDCUFFING IN PROGRESS — SPAM [SPACE] TO RESIST!")
                    end
                else
                    -- Officer still closing distance while player is tased/staggered!
                    if now >= (sess.subduedUntil or 0) and not (MCPD_TASER and MCPD_TASER.IsEntityTased and MCPD_TASER.IsEntityTased(target)) then
                        -- Player recovered before officer reached them -> back to escalate!
                        sess.phase        = PHASE_ESCALATE
                        sess.resistCount  = 0
                        sess.cuffProgress = 0
                        target:SetNWBool("MCPD_NonLethalGrappled", false)
                        SendPlayerHUDState(target, true, PHASE_ESCALATE, 0, REQUIRED_RESIST_PRESSES, 0, "NON-LETHAL PURSUIT ACTIVE")
                    else
                        SendPlayerHUDState(target, true, PHASE_SUBDUED, sess.resistCount or 0, REQUIRED_RESIST_PRESSES, sess.cuffProgress or 0, "SUBDUED — OFFICER CLOSING IN! SPAM [SPACE]!")
                    end
                end
            elseif sess.phase == PHASE_CUFFING then
                if closestDist <= 115 then
                    sess.cuffProgress = math.Clamp((sess.cuffProgress or 0) + (0.20 / CUFF_DURATION_VOLUNTARY), 0, 1)
                    if sess.cuffProgress >= 1.0 then
                        CompletePlayerArrest(target, sess, closestCop)
                    else
                        SendPlayerHUDState(target, true, PHASE_CUFFING, 0, REQUIRED_RESIST_PRESSES, sess.cuffProgress, "PLACING YOU IN HANDCUFFS...")
                    end
                end
            end
        else
            -- ================================================================
            -- HUMANOID WANTED NPC NON-LETHAL ARREST FLOW!
            -- ================================================================
            if sess.phase == PHASE_STANDOFF then
                if sess.npcWillSurrender and now >= (sess.startedAt + 1.4) then
                    -- Suspect panics and puts hands up peacefully!
                    sess.phase = PHASE_CUFFING
                    local w = target:GetActiveWeapon()
                    if IsValid(w) then w:Remove() end
                    target:StopMoving()
                    target:ClearSchedule()
                    target:SetSchedule(SCHED_COWER)
                    SetSurrenderHandsUpBonePose(target, true)
                    PlayOfficerLine(leadCop, VOICE_CUFF)
                elseif now >= sess.graceEnd then
                    sess.phase = PHASE_ESCALATE
                    PlayOfficerLine(leadCop, VOICE_FINAL)
                end
            end

            local rushCuff = (sess.phase == PHASE_SUBDUED or sess.phase == PHASE_CUFFING)
            local closestDist = 9999
            local closestCop  = leadCop

            for i, entry in ipairs(slotList) do
                local npc     = entry.npc
                local roleWep = sess.officers[npc]
                local desired = (roleWep == "weapon_mcpd_taser") and 220 or 290
                local canSee, dist = PositionAndAimOfficer(npc, target, i, desired, rushCuff and (i == 1), now)

                if dist < closestDist then
                    closestDist = dist
                    closestCop  = npc
                end

                if sess.phase == PHASE_ESCALATE and canSee then
                    local curWep = npc:GetActiveWeapon()
                    if IsValid(curWep) then
                        local cls = curWep:GetClass()
                        if cls == "weapon_mcpd_taser" and dist <= 385 and now >= (sess.nextTaseAttempt or 0) then
                            sess.nextTaseAttempt = now + 2.4
                            if curWep.FireCartridgeBay then
                                local aimDir = (target:WorldSpaceCenter() + Vector(0, 0, 4) - npc:GetShootPos()):GetNormalized()
                                curWep:FireCartridgeBay(aimDir, target)
                            end
                        elseif cls == "weapon_mcpd_beanbag" and dist <= 780 and now >= (sess.nextBeanbagAttempt or 0) then
                            sess.nextBeanbagAttempt = now + 2.0
                            if curWep.FireBeanbagRound then
                                local aimDir = (target:WorldSpaceCenter() - npc:GetShootPos()):GetNormalized()
                                curWep:FireBeanbagRound(aimDir, target)
                            end
                        end
                    end
                end
            end

            if sess.phase == PHASE_SUBDUED or sess.phase == PHASE_CUFFING then
                -- Approach-progress tracking so an obstructed officer can never freeze inches away forever
                if not sess.cuffApproachStart then
                    sess.cuffApproachStart = now
                    sess.cuffBestDist      = closestDist
                    sess.cuffLastGain      = now
                elseif closestDist < (sess.cuffBestDist or 9999) - 6 then
                    sess.cuffBestDist = closestDist
                    sess.cuffLastGain = now
                end
                local elapsed = now - sess.cuffApproachStart
                local stalled = (now - (sess.cuffLastGain or now)) >= 1.6
                local copSees = IsValid(closestCop) and closestCop:Visible(target)

                if closestDist <= 105
                   or (closestDist <= 140 and stalled)
                   or (elapsed >= 10 and closestDist <= 170 and copSees) then
                    CompleteNPCArrest(target, sess, closestCop)
                elseif sess.phase == PHASE_SUBDUED and now >= (sess.subduedUntil or 0) then
                    sess.phase = PHASE_ESCALATE
                    sess.cuffApproachStart = nil
                elseif elapsed >= 20 then
                    -- Truly unreachable: re-fan the officers (new approach lanes) and restart the arrest cleanly
                    sess.phase             = PHASE_STANDOFF
                    sess.startedAt         = now
                    sess.graceEnd          = now + STANDOFF_GRACE_NPC
                    sess.cuffApproachStart = nil
                    for cop, _ in pairs(sess.officers) do
                        if IsValid(cop) then
                            cop._NLRushLastDist, cop._NLRushStalls = nil, nil
                        end
                    end
                end
            else
                sess.cuffApproachStart = nil
            end
        end
    end
end)
