--[[===========================================================================
    MCPD On-Duty Officer Mode ("Join MCPD") & Random Wanted People Spawner
    ---------------------------------------------------------------------------
    Part of "TbMg's Country Collection".
      1. Players can join/leave the MCPD Force (Hold-C Settings, [E] on any
         MCPD Officer, MCPD Command Terminal, `!joinmcpd`/`!leavemcpd`, or
         `mcpd_join`/`mcpd_leave`/`mcpd_toggle_duty`).
      2. On-Duty Players:
         • Immune to wanted stars, strikes, pull-overs, & police-vehicle GTA.
         • All MCPD officers, SWAT, Juggernauts, & Military are permanent allies.
         • Can drive any MCPD Cruiser, SWAT Van, Police Van, or Police Semi freely.
         • Wanted NPCs, Criminals, & Suspects actively FLEE on sight!
         • Earn MCPD duty bounties ($250-$1,500) for neutralizing wanted suspects.
      3. Random Wanted People Auto-Spawner (`mcpd_random_wanted_spawns`, default OFF):
         • Automatically populates the map with randomized wanted suspects
           (fleeing runners, armed fugitives, getaway cars, & heavy bandits)
           up to `mcpd_random_wanted_max` (default 3) so on-duty players or
           MCPD patrols always have live criminals to pursue!
===========================================================================--]]

if not SERVER then return end

MCPD_POLICE = MCPD_POLICE or {}

util.AddNetworkString("MCPD_GoodSam_Open")
util.AddNetworkString("MCPD_GoodSam_Respond")
util.AddNetworkString("MCPD_PayBountyJoin_Open")
util.AddNetworkString("MCPD_PayBountyJoin_Confirm")

local FUGITIVE_MODELS = {
    "models/humans/group03/male_01.mdl",
    "models/humans/group03/male_03.mdl",
    "models/humans/group03/male_05.mdl",
    "models/humans/group03/male_07.mdl",
    "models/humans/group03/male_09.mdl",
    "models/humans/group03/female_01.mdl",
    "models/humans/group03/female_04.mdl",
    "models/humans/group01/male_02.mdl",
    "models/humans/group01/male_06.mdl",
}

local RandomWantedRegistry = {} -- [ent] = { born = CurTime(), farSince = 0, label = "..." }

-- ============================================================================
-- 1. JOIN / LEAVE MCPD FORCE (ON-DUTY OFFICER MODE)
-- ============================================================================

function MCPD_POLICE.IsPlayerOnDuty(ply)
    return IsValid(ply) and ply:IsPlayer() and ply:GetNWBool("MCPD_PlayerOnDuty", false)
end

function MCPD_POLICE.SetPlayerOfficerDuty(ply, onDuty, bypassBountyCheck)
    if not IsValid(ply) or not ply:IsPlayer() then return false end
    onDuty = (onDuty == true)

    local wasOnDuty = ply:GetNWBool("MCPD_PlayerOnDuty", false)

    -- BOUNTY PAYOFF GATE: Wanted or imprisoned players CANNOT join MCPD until they pay off their bounty!
    if onDuty and (not wasOnDuty) and (not bypassBountyCheck) then
        local nwStars  = ply:GetNWInt("MCPD_WantedStars", 0)
        local srvStars = (MCPD_POLICE.GetEntityStars and MCPD_POLICE.GetEntityStars(ply)) or 0
        local stars    = math.max(nwStars, srvStars)
        local isImprisoned = (MCPD_POLICE.GetImprisonedTable and MCPD_POLICE.GetImprisonedTable()[ply]) ~= nil
        if stars > 0 or isImprisoned then
            local cost = (MCPD_POLICE.GetBountyPayoffCost and MCPD_POLICE.GetBountyPayoffCost(ply)) or 5000
            local cash = (MCPD_POLICE.GetPlayerCash and MCPD_POLICE.GetPlayerCash(ply)) or 0
            local bank = (MCPD_POLICE.GetPlayerBank and MCPD_POLICE.GetPlayerBank(ply)) or 0
            local dispStars = math.max(1, stars)
            ply:EmitSound("buttons/button10.wav", 75, 92)
            local denyMsg = "[MCPD] You cannot join the MCPD while you are wanted (" .. dispStars .. "★)! You must pay off your $" .. string.Comma(cost) .. " bounty first!"
            if MCPD_POLICE.SendRedChat then
                MCPD_POLICE.SendRedChat(ply, denyMsg)
            else
                ply:ChatPrint(denyMsg)
            end
            net.Start("MCPD_PayBountyJoin_Open")
                net.WriteUInt(math.Clamp(dispStars, 1, 8), 4)
                net.WriteBool(isImprisoned)
                net.WriteInt(cost, 32)
                net.WriteDouble(cash)
                net.WriteDouble(bank)
            net.Send(ply)
            return false
        end
    end

    ply.MCPD_OnDuty = onDuty
    ply:SetNWBool("MCPD_PlayerOnDuty", onDuty)

    if onDuty then
        -- Clear any existing wanted level, after-search, or prison state cleanly
        if MCPD_POLICE.ClearPlayerWanted then
            MCPD_POLICE.ClearPlayerWanted(ply, true)
        end
        if MCPD_POLICE.ReleaseFromPrison and MCPD_POLICE.GetImprisonedTable and MCPD_POLICE.GetImprisonedTable()[ply] then
            MCPD_POLICE.ReleaseFromPrison(ply, true)
        end
        ply:SetNWInt("MCPD_WantedStars", 0)
        ply:SetNWBool("MCPD_WantedFlashing", false)
        ply:SetNWBool("MCPD_PullOverActive", false)

        -- Reset ROE warnings cleanly on joining MCPD
        if MCPD_POLICE.ResetROEWarnings then
            MCPD_POLICE.ResetROEWarnings(ply)
        else
            ply.MCPD_ROEWarnings = 0
            ply:SetNWInt("MCPD_ROEWarnings", 0)
        end

        -- Equip standard MCPD sidearms (MCPD Glock + Stunstick) + portable MDT iPad (Slot 6) and auto-select the iPad!
        -- Automatically remove civilian MCPD Scanner since officers have a built-in duty radio!
        ply:SetNWBool("MCPD_ScannerOn", false)
        if ply:Alive() then
            if ply:HasWeapon("weapon_mcpd_scanner") then
                ply:StripWeapon("weapon_mcpd_scanner")
            end
            if not ply:HasWeapon("weapon_stunstick") then ply:Give("weapon_stunstick") end
            if not ply:HasWeapon("weapon_mcpd_glock") then
                ply:Give("weapon_mcpd_glock")
                ply:GiveAmmo(72, "Pistol", true)
            end
            if not ply:HasWeapon("weapon_mcpd_taser") then
                ply:Give("weapon_mcpd_taser")
                ply:GiveAmmo(10, "MCPD_TaserCart", true)
            end
            if not ply:HasWeapon("weapon_mcpd_beanbag") then
                ply:Give("weapon_mcpd_beanbag")
                ply:GiveAmmo(18, "MCPD_BeanbagShell", true)
            end
            if not ply:HasWeapon("weapon_mcpd_tablet") then
                ply:Give("weapon_mcpd_tablet")
            end
            if not ply:HasWeapon("weapon_tbmg_handcuffs") then ply:Give("weapon_tbmg_handcuffs") end
            timer.Simple(0.12, function()
                if IsValid(ply) and ply:Alive() and ply:GetNWBool("MCPD_PlayerOnDuty", false) and ply:HasWeapon("weapon_mcpd_tablet") then
                    ply:SelectWeapon("weapon_mcpd_tablet")
                end
            end)
        end

        ply:EmitSound("npc/metropolice/vo/on1.wav", 75, 100, 0.85, CHAN_AUTO)
        timer.Simple(0.28, function()
            if IsValid(ply) and ply:GetNWBool("MCPD_PlayerOnDuty", false) then
                ply:EmitSound("npc/metropolice/vo/unitis10-8standingby.wav", 75, 100, 0.85, CHAN_VOICE)
            end
        end)

        if MCPD_POLICE.ApplyAllMCPDRelationships then
            MCPD_POLICE.ApplyAllMCPDRelationships()
        end

        if not wasOnDuty then
            local joinMsg = MCPD_POLICE.RadioText
                and MCPD_POLICE.RadioText(
                    "[MCPD Radio] Okay, I'm in service and ready for calls! You are now ON DUTY with the MCPD (MDT Tablet in Slot 6, MCPD Glock issued). Type !leavemcpd to go off duty.",
                    "[MCPD Radio] 10-4, I'm 10-8 ready for service! Unit now ON DUTY with MCPD (MDT Tablet in Slot 6, MCPD Glock issued). Type !leavemcpd to go 10-7."
                )
                or "[MCPD] You are now ON DUTY with the Main City Police Department!"
            ply:ChatPrint(joinMsg)
        end
    else
        if ply:HasWeapon("weapon_mcpd_tablet") then
            ply:StripWeapon("weapon_mcpd_tablet")
        end
        ply:EmitSound("npc/metropolice/vo/off1.wav", 75, 100, 0.85, CHAN_AUTO)
        if MCPD_POLICE.ApplyAllMCPDRelationships then
            MCPD_POLICE.ApplyAllMCPDRelationships()
        end
        if wasOnDuty then
            local leaveMsg = MCPD_POLICE.RadioText
                and MCPD_POLICE.RadioText(
                    "[MCPD Radio] Signing off duty — civilian status restored. Type !joinmcpd anytime to go back on duty.",
                    "[MCPD Radio] 10-4, unit going 10-7 out of service. Civilian status restored. Type !joinmcpd anytime to go 10-8."
                )
                or "[MCPD] You are now OFF DUTY (Civilian status restored)."
            ply:ChatPrint(leaveMsg)
        end
    end
    return true
end

net.Receive("MCPD_PayBountyJoin_Confirm", function(_, ply)
    if not IsValid(ply) or not ply:IsPlayer() then return end
    if ply:GetNWBool("MCPD_PlayerOnDuty", false) then return end

    local payMethod = net.ReadString()
    if payMethod ~= "cash" and payMethod ~= "tbmg_transfer" then
        payMethod = "cash"
    end

    local nwStars  = ply:GetNWInt("MCPD_WantedStars", 0)
    local srvStars = (MCPD_POLICE.GetEntityStars and MCPD_POLICE.GetEntityStars(ply)) or 0
    local stars    = math.max(nwStars, srvStars)
    local isImprisoned = (MCPD_POLICE.GetImprisonedTable and MCPD_POLICE.GetImprisonedTable()[ply]) ~= nil
    if stars <= 0 and not isImprisoned then
        MCPD_POLICE.SetPlayerOfficerDuty(ply, true, true)
        return
    end

    local cost = (MCPD_POLICE.GetBountyPayoffCost and MCPD_POLICE.GetBountyPayoffCost(ply)) or 5000
    if not MCPD_POLICE.ChargeCopPayment then return end

    local ok, rem, label = MCPD_POLICE.ChargeCopPayment(ply, cost, payMethod, "MCPD BOUNTY PAYOFF (JOIN DUTY)")
    if not ok then
        ply:EmitSound("buttons/button10.wav", 75, 92)
        local errMsg = "[MCPD] Insufficient " .. tostring(label or payMethod) .. "! You need $" .. string.Comma(cost) .. " to pay off your bounty before joining MCPD (Have: $" .. string.Comma(math.floor(tonumber(rem) or 0)) .. ")."
        if MCPD_POLICE.SendRedChat then
            MCPD_POLICE.SendRedChat(ply, errMsg)
        else
            ply:ChatPrint(errMsg)
        end
        return
    end

    ply:EmitSound("items/ammo_pickup.wav", 76, 114)
    if MCPD_POLICE.ClearPlayerWanted then
        MCPD_POLICE.ClearPlayerWanted(ply, true)
    end
    if isImprisoned and MCPD_POLICE.ReleaseFromPrison then
        MCPD_POLICE.ReleaseFromPrison(ply, true)
    end
    ply:SetNWInt("MCPD_WantedStars", 0)
    ply:SetNWBool("MCPD_WantedFlashing", false)

    if TBMG_NotifyMoney then
        TBMG_NotifyMoney(ply, "[MCPD] Paid $" .. string.Comma(cost) .. " via " .. tostring(label) .. " to clear your warrant (" .. tostring(label) .. " left: $" .. string.Comma(math.floor(tonumber(rem) or 0)) .. ")!")
    end

    MCPD_POLICE.SetPlayerOfficerDuty(ply, true, true)
end)

concommand.Add("mcpd_join", function(ply)
    if IsValid(ply) and ply:IsPlayer() then
        MCPD_POLICE.SetPlayerOfficerDuty(ply, true)
    end
end)

concommand.Add("mcpd_leave", function(ply)
    if IsValid(ply) and ply:IsPlayer() then
        MCPD_POLICE.SetPlayerOfficerDuty(ply, false)
    end
end)

concommand.Add("mcpd_toggle_duty", function(ply)
    if IsValid(ply) and ply:IsPlayer() then
        MCPD_POLICE.SetPlayerOfficerDuty(ply, not MCPD_POLICE.IsPlayerOnDuty(ply))
    end
end)

hook.Add("PlayerSay", "MCPD_DutyChatCommands", function(ply, text)
    if not IsValid(ply) or not text then return end
    local low = string.lower(string.Trim(text))
    if low == "!joinmcpd" or low == "/joinmcpd" then
        MCPD_POLICE.SetPlayerOfficerDuty(ply, true)
        return ""
    elseif low == "!leavemcpd" or low == "/leavemcpd" then
        MCPD_POLICE.SetPlayerOfficerDuty(ply, false)
        return ""
    end
end)

hook.Add("PlayerSpawn", "MCPD_PreserveOnDutyOnRespawn", function(ply)
    if IsValid(ply) and ply.MCPD_OnDuty then
        ply:SetNWBool("MCPD_PlayerOnDuty", true)
        timer.Simple(0.2, function()
            if IsValid(ply) and ply.MCPD_OnDuty then
                if ply:Alive() and ply:HasWeapon("weapon_mcpd_scanner") then
                    ply:StripWeapon("weapon_mcpd_scanner")
                    ply:SetNWBool("MCPD_ScannerOn", false)
                end
                if ply:Alive() and not ply:HasWeapon("weapon_mcpd_tablet") then
                    ply:Give("weapon_mcpd_tablet")
                end
                if ply:Alive() and not ply:HasWeapon("weapon_mcpd_glock") then
                    ply:Give("weapon_mcpd_glock")
                    ply:GiveAmmo(72, "Pistol", true)
                end
                if ply:Alive() and not ply:HasWeapon("weapon_mcpd_taser") then
                    ply:Give("weapon_mcpd_taser")
                    ply:GiveAmmo(10, "MCPD_TaserCart", true)
                end
                if MCPD_POLICE.ApplyAllMCPDRelationships then
                    MCPD_POLICE.ApplyAllMCPDRelationships()
                end
            end
        end)
    end
end)

-- ============================================================================
-- 2. WANTED SUSPECTS FIGHT BACK IMMEDIATELY OR SURRENDER + CIVILIAN HELPERS!
-- ============================================================================

local SURRENDER_NPC_BONES = {
    ["ValveBiped.Bip01_L_UpperArm"] = Angle(-32, -88, -12),
    ["ValveBiped.Bip01_R_UpperArm"] = Angle( 32, -88,  12),
    ["ValveBiped.Bip01_L_Forearm"]  = Angle(  8, -42,  18),
    ["ValveBiped.Bip01_R_Forearm"]  = Angle( -8, -42, -18),
}

local function TriggerNPCSurrender(npc, officerPly)
    if not IsValid(npc) or not npc:IsNPC() or npc:Health() <= 0 then return end
    if npc.MCPD_Surrendering then return end
    npc.MCPD_Surrendering          = true
    npc.MCPD_SurrenderRolled       = true
    npc.MCPD_LethalForceAuthorized = true -- Lethal force is STILL authorized; dispatcher does not care!
    npc:SetNWBool("MCPD_NPCSurrendering", true)

    local wep = npc:GetActiveWeapon()
    if IsValid(wep) then wep:Remove() end
    npc:SetEnemy(NULL)
    npc:ClearEnemyMemory()
    npc:StopMoving()
    npc:SetSchedule(SCHED_IDLE_STAND)

    if IsValid(officerPly) then
        npc:AddEntityRelationship(officerPly, D_NU, 99)
        local dir = (officerPly:GetPos() - npc:GetPos())
        dir.z = 0
        if dir:LengthSqr() > 4 then npc:SetAngles(Angle(0, dir:Angle().y, 0)) end
    end

    for bName, ang in pairs(SURRENDER_NPC_BONES) do
        local idx = npc:LookupBone(bName)
        if idx and idx >= 0 then
            npc:ManipulateBoneAngles(idx, ang)
        end
    end

    local isFem = string.find(string.lower(npc:GetModel() or ""), "female") ~= nil
    npc:EmitSound(isFem and "vo/npc/female01/gordead_ans05.wav" or "vo/npc/male01/handsup.wav", 82, 100)
    if IsValid(officerPly) and MCPD_POLICE.SendDispatchChat then
        MCPD_POLICE.SendDispatchChat(officerPly, "[Suspect] ", "Don't shoot! My hands are up!! (Press [E] to arrest, or lethal force is still authorized!)", true)
    end
end

local function ArmSuspectToFightBack(npc, targetPly)
    if not IsValid(npc) or not npc:IsNPC() or npc:Health() <= 0 then return end
    npc.MCPD_LethalForceAuthorized = true
    npc:CapabilitiesAdd(CAP_WEAPON_RANGE_ATTACK1)
    npc:CapabilitiesAdd(CAP_MOVE_SHOOT)
    npc:CapabilitiesAdd(CAP_USE_WEAPONS)

    local wep = npc:GetActiveWeapon()
    if not IsValid(wep) then
        local stars = npc:GetNWInt("MCPD_WantedStars", 1) or 1
        local wCls = (stars >= 3 and math.random() < 0.45) and "weapon_smg1" or (math.random() < 0.35 and "weapon_357" or "weapon_pistol")
        npc:Give(wCls)
        npc:SelectWeapon(wCls)
    end

    if IsValid(targetPly) and targetPly:Alive() then
        npc:AddEntityRelationship(targetPly, D_HT, 99)
        npc:UpdateEnemyMemory(targetPly, targetPly:GetPos())
        npc:SetEnemy(targetPly)
        npc:SetNPCState(NPC_STATE_COMBAT)
    end
end

local nextSuspectTick = 0
hook.Add("Think", "MCPD_WantedNPCsFleeOnDutyPlayers", function()
    local now = CurTime()
    if now < nextSuspectTick then return end
    nextSuspectTick = now + 0.55

    local cvAI = GetConVar("ai_disabled")
    if cvAI and cvAI:GetBool() then return end

    local onDutyPlys = {}
    for _, ply in ipairs(player.GetAll()) do
        if IsValid(ply) and ply:Alive() and ply:GetNWBool("MCPD_PlayerOnDuty", false) then
            onDutyPlys[#onDutyPlys + 1] = ply
        end
    end
    if #onDutyPlys == 0 then return end

    local cvSurr = GetConVar("tbmg_mcpd_suspect_surrender")
    local allowSurrender = (not cvSurr) or cvSurr:GetBool()

    for _, npc in ipairs(ents.GetAll()) do
        if IsValid(npc) and npc:IsNPC() and npc:Health() > 0 then
            if not npc.IsMCPDUnit and not npc.IsMCPDMilitary and not npc.MCPD_IsPrisonGuard and not npc.IsEMSParamedic and not npc.IsFirefighter and not npc.IsCoronerOfficer and not npc.IsDetective and not npc.MCPD_GoodSamaritan then
                local stars = npc:GetNWInt("MCPD_WantedStars", 0) or 0
                local isWantedTarget = (stars >= 1) or npc.IsTBMGCriminal or npc.IsFleeingChaseSuspect or npc.IsSketchyGunDealer or npc.MCPD_RandomWantedSpawn
                if isWantedTarget then
                    local nPos = npc:GetPos()
                    local nearestPly, bestD2 = nil, 1150 * 1150
                    for _, ply in ipairs(onDutyPlys) do
                        local d2 = nPos:DistToSqr(ply:GetPos())
                        if d2 < bestD2 then
                            bestD2 = d2
                            nearestPly = ply
                        end
                    end

                    if IsValid(nearestPly) then
                        if npc.MCPD_Surrendering then
                            -- Keep hands raised and standing still facing the arresting officer!
                            npc:SetEnemy(NULL)
                            npc:StopMoving()
                            npc:SetSchedule(SCHED_IDLE_STAND)
                            local dir = (nearestPly:GetPos() - nPos)
                            dir.z = 0
                            if dir:LengthSqr() > 4 then npc:SetAngles(Angle(0, dir:Angle().y, 0)) end
                        else
                            local seesCop = bestD2 <= (360 * 360) or npc:Visible(nearestPly)
                            if seesCop then
                                -- Roll once whether this suspect surrenders (~22%) or fights back immediately (78%)!
                                if not npc.MCPD_SurrenderRolled then
                                    npc.MCPD_SurrenderRolled = true
                                    if allowSurrender and (not npc.IsTBMGRPGGang) and (not npc.MCPD_HostileTrapCriminal) and math.random() < 0.22 then
                                        TriggerNPCSurrender(npc, nearestPly)
                                        continue
                                    end
                                end
                                -- Criminals know MCPD is trigger-happy -> IMMEDIATELY arm up and shoot back!
                                ArmSuspectToFightBack(npc, nearestPly)
                            end
                        end
                    end
                end
            end
        end
    end
end)

-- Shootout Dynamics:
--   1. Damaged wanted suspects get a second ~18% chance to surrender with hands up.
--   2. Nearby civilians have a random chance to either:
--        • Side with the criminal for no reason (3★ Wanted + shoots player & cops!), OR
--        • Act as a Good Samaritan (friendly, shoots the criminal for you, press [E] to thank/tip!)
hook.Add("EntityTakeDamage", "MCPD_ShootoutCivilianReactions", function(target, dmginfo)
    if not IsValid(target) or not target:IsNPC() or target:Health() <= 0 then return end
    if target.IsMCPDUnit or target.IsMCPDMilitary or target.MCPD_IsPrisonGuard then return end

    local attacker = dmginfo:GetAttacker()
    if not IsValid(attacker) or not attacker:IsPlayer() or not attacker:GetNWBool("MCPD_PlayerOnDuty", false) then return end

    local stars = target:GetNWInt("MCPD_WantedStars", 0) or 0
    local isCriminal = (stars >= 1) or target.IsTBMGCriminal or target.IsFleeingChaseSuspect or target.IsSketchyGunDealer or target.MCPD_RandomWantedSpawn or target.MCPD_HostileTrapCriminal
    if not isCriminal then return end

    local now = CurTime()

    -- Second-chance surrender when wounded (non-lethal hit below 60% HP)
    local cvSurr = GetConVar("tbmg_mcpd_suspect_surrender")
    if (not cvSurr or cvSurr:GetBool()) and not target.MCPD_Surrendering and not target.MCPD_WoundSurrRolled and not target.IsTBMGRPGGang then
        local remain = target:Health() - dmginfo:GetDamage()
        if remain > 0 and remain <= (target:GetMaxHealth() * 0.60) then
            target.MCPD_WoundSurrRolled = true
            if math.random() < 0.18 then
                TriggerNPCSurrender(target, attacker)
            end
        end
    end

    -- Rate-limit civilian shootout intervention rolls per shootout (~10s cooldown per player)
    if now < (attacker.MCPD_NextCivInterveneAt or 0) then return end
    attacker.MCPD_NextCivInterveneAt = now + 9.0

    local cvBad  = GetConVar("tbmg_mcpd_civ_side_criminals")
    local cvGood = GetConVar("tbmg_mcpd_civ_help_cops")
    local allowBad  = (not cvBad)  or cvBad:GetBool()
    local allowGood = (not cvGood) or cvGood:GetBool()
    if not allowBad and not allowGood then return end

    local tPos = target:GetPos()
    local bystanders = {}
    for _, ent in ipairs(ents.FindInSphere(tPos, 820)) do
        if IsValid(ent) and ent ~= target and ent:GetClass() == "npc_citizen" and ent:Health() > 0
           and not ent.MCPD_CivAssistBusy and not ent.IsEMSParamedic and not ent.IsFirefighter
           and not ent.IsTBMGCriminal and not ent.IsTBMGRPGGang and not ent.IsTBMGShopDealer
           and not ent.IsTBMGGunDealer and not ent.MCPD_GoodSamaritan and not ent.MCPD_ChaoticHelper
           and (ent:GetNWInt("MCPD_WantedStars", 0) <= 0) then
            bystanders[#bystanders + 1] = ent
        end
    end
    if #bystanders == 0 then return end

    local civ = bystanders[math.random(#bystanders)]
    local isFem = string.find(string.lower(civ:GetModel() or ""), "female") ~= nil
    local voDir = isFem and "vo/npc/female01/" or "vo/npc/male01/"
    local roll = math.random()

    if allowBad and roll < 0.24 then
        -- CHAOTIC CIVILIAN SIDES WITH THE CRIMINAL UNEXPECTEDLY (ZERO PRE-SHOT WARNING!)
        civ.MCPD_ChaoticHelper         = true
        civ.MCPD_LethalForceAuthorized = true
        civ.IsTBMGCriminal             = true
        civ:CapabilitiesAdd(CAP_WEAPON_RANGE_ATTACK1)
        civ:CapabilitiesAdd(CAP_MOVE_SHOOT)
        civ:CapabilitiesAdd(CAP_USE_WEAPONS)
        local wCls = (math.random() < 0.4) and "weapon_357" or "weapon_pistol"
        civ:Give(wCls)
        civ:SelectWeapon(wCls)
        if MCPD_POLICE.ForceNPCStars then
            MCPD_POLICE.ForceNPCStars(civ, 3, "", true)
        end
        civ:SetNWInt("MCPD_WantedStars", math.max(3, civ:GetNWInt("MCPD_WantedStars", 0)))
        civ:AddEntityRelationship(attacker, D_HT, 99)
        civ:UpdateEnemyMemory(attacker, attacker:GetPos())
        civ:SetEnemy(attacker)
        civ:SetNPCState(NPC_STATE_COMBAT)
        for _, cop in ipairs(ents.FindByClass("npc_metropolice")) do
            if IsValid(cop) and cop:Health() > 0 then
                civ:AddEntityRelationship(cop, D_HT, 95)
            end
        end

    elseif allowGood and roll < 0.50 then
        -- GOOD SAMARITAN CIVILIAN HELPS THE OFFICER & SHOOTS THE CRIMINAL!
        civ.MCPD_GoodSamaritan = true
        civ:SetNWBool("MCPD_GoodSamaritan", true)
        civ:SetNWBool("MCPD_GoodSamRewarded", false)
        civ:CapabilitiesAdd(CAP_WEAPON_RANGE_ATTACK1)
        civ:CapabilitiesAdd(CAP_MOVE_SHOOT)
        civ:CapabilitiesAdd(CAP_USE_WEAPONS)
        civ:Give("weapon_pistol")
        civ:SelectWeapon("weapon_pistol")
        civ:AddEntityRelationship(attacker, D_LI, 99)
        civ:AddRelationship("npc_metropolice D_LI 99")
        civ:AddEntityRelationship(target, D_HT, 99)
        civ:UpdateEnemyMemory(target, target:GetPos())
        civ:SetEnemy(target)
        civ:SetNPCState(NPC_STATE_COMBAT)
        civ:EmitSound(voDir .. "illstayhere01.wav", 82, 104)
        if MCPD_POLICE.SendDispatchChat then
            MCPD_POLICE.SendDispatchChat(attacker, "[Good Samaritan] ", "I've got your back, Officer! Taking down this criminal — press [E] on me after to thank or tip me!", true)
        end
    end
end)

-- Press [E] on:
--   1. Surrendering Suspect -> Arrest them! (Dispatcher praises you: "Good job on that arrest, Officer!" + $350)
--   2. Good Samaritan Civilian -> Open 2-option popup (Give $200 Reward / Say "Good job, citizen!")
hook.Add("KeyPress", "MCPD_ArrestSurrenderingOrThankHelper", function(ply, key)
    if key ~= IN_USE then return end
    if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return end
    if not ply:GetNWBool("MCPD_PlayerOnDuty", false) then return end

    local now = CurTime()
    if now < (ply.MCPD_NextSpecialUse or 0) then return end

    local tr = ply:GetEyeTrace()
    local ent = tr and tr.Entity or NULL
    if not IsValid(ent) or not ent:IsNPC() or ent:Health() <= 0 then return end
    if ply:GetPos():DistToSqr(ent:GetPos()) > (145 * 145) then return end

    if ent.MCPD_Surrendering then
        ply.MCPD_NextSpecialUse = now + 0.75
        local nm = ent.PrintName or ent:GetNWString("PrintName", "Suspect")
        ply:EmitSound("items/ammo_pickup.wav", 76, 118)
        ply:EmitSound("npc/metropolice/vo/copy.wav", 76, 100)
        if MCPD_POLICE.AddPlayerCash then
            MCPD_POLICE.AddPlayerCash(ply, 350)
        end
        if MCPD_POLICE.SendDispatchChat then
            MCPD_POLICE.SendDispatchChat(ply, "[MCPD Dispatch] ", "Good job on that arrest, Officer! (" .. nm .. " taken into custody, +$350 bonus)", true)
        end
        ent:Remove()
    elseif ent.MCPD_GoodSamaritan and not ent:GetNWBool("MCPD_GoodSamRewarded", false) then
        ply.MCPD_NextSpecialUse = now + 0.75
        ply.MCPD_PendingGoodSam = ent
        net.Start("MCPD_GoodSam_Open")
            net.WriteEntity(ent)
            net.WriteUInt(200, 16)
        net.Send(ply)
    end
end)

net.Receive("MCPD_GoodSam_Respond", function(_, ply)
    if not IsValid(ply) or not ply:IsPlayer() then return end
    local civ     = net.ReadEntity()
    local giveTip = net.ReadBool()
    if not IsValid(civ) or not civ.MCPD_GoodSamaritan or civ:GetNWBool("MCPD_GoodSamRewarded", false) then return end
    if ply:GetPos():DistToSqr(civ:GetPos()) > (280 * 280) then return end

    civ:SetNWBool("MCPD_GoodSamRewarded", true)
    local isFem = string.find(string.lower(civ:GetModel() or ""), "female") ~= nil
    local voDir = isFem and "vo/npc/female01/" or "vo/npc/male01/"

    if giveTip then
        local cur = MCPD_POLICE.GetPlayerCash and MCPD_POLICE.GetPlayerCash(ply) or 0
        if cur >= 200 then
            if MCPD_POLICE.AddPlayerCash then MCPD_POLICE.AddPlayerCash(ply, -200) end
            ply:EmitSound("items/ammo_pickup.wav", 75, 114)
            civ:EmitSound(voDir .. "nice.wav", 82, 104)
            if MCPD_POLICE.SendDispatchChat then
                MCPD_POLICE.SendDispatchChat(ply, "[Good Samaritan] ", "Whoa, $200?! Thank you so much, Officer — happy to help keep the streets safe!", true)
            end
        else
            civ:EmitSound(voDir .. "ok01.wav", 80, 102)
            if MCPD_POLICE.SendDispatchChat then
                MCPD_POLICE.SendDispatchChat(ply, "[Good Samaritan] ", "Don't worry about the cash, Officer — just glad I could help!", true)
            end
        end
    else
        civ:EmitSound(voDir .. "yeah02.wav", 82, 104)
        if MCPD_POLICE.SendDispatchChat then
            MCPD_POLICE.SendDispatchChat(ply, "[Good Samaritan] ", "Thanks, Officer! Always glad to have MCPD's back!", true)
        end
    end
end)

-- ============================================================================
-- 3. RANDOM WANTED PEOPLE AUTO-SPAWNER (`mcpd_random_wanted_spawns`)
-- ============================================================================

local function FindRandomSuspectSpawnPos(anchorPos, minDist, maxDist, needVehicleRoom)
    minDist = minDist or 760
    maxDist = maxDist or 2050
    for _ = 1, 24 do
        local ang  = math.Rand(0, math.pi * 2)
        local dist = math.Rand(minDist, maxDist)
        local probe = anchorPos + Vector(math.cos(ang) * dist, math.sin(ang) * dist, 160)
        local gTr = util.TraceLine({
            start  = probe,
            endpos = probe - Vector(0, 0, 420),
            mask   = MASK_NPCSOLID_BRUSHONLY,
        })
        if gTr.Hit and not gTr.StartSolid and gTr.HitNormal.z >= 0.82 then
            local pt = gTr.HitPos + Vector(0, 0, 10)
            if util.IsInWorld(pt) then
                local rad = needVehicleRoom and 64 or 22
                local hTr = util.TraceHull({
                    start  = pt + Vector(0, 0, 6),
                    endpos = pt + Vector(0, 0, 84),
                    mins   = Vector(-rad, -rad, 0),
                    maxs   = Vector( rad,  rad, 16),
                    mask   = MASK_SOLID,
                })
                if not hTr.Hit and not hTr.StartSolid then
                    -- Avoid spawning right inside any player's personal space
                    local tooClose = false
                    for _, ply in ipairs(player.GetAll()) do
                        if IsValid(ply) and ply:Alive() and ply:GetPos():DistToSqr(pt) < (580 * 580) then
                            tooClose = true
                            break
                        end
                    end
                    if not tooClose then
                        return pt, math.deg(ang) + 180
                    end
                end
            end
        end
    end
    return nil, 0
end

local function CountActiveWantedPeople()
    local total = 0
    for ent, _ in pairs(RandomWantedRegistry) do
        if not IsValid(ent) or (ent:IsNPC() and ent:Health() <= 0) then
            RandomWantedRegistry[ent] = nil
        else
            total = total + 1
        end
    end
    -- Also count any non-registry wanted NPCs / suspect cars so we respect "when there isn't any"
    for _, ent in ipairs(ents.GetAll()) do
        if IsValid(ent) and not RandomWantedRegistry[ent] then
            if ent:IsNPC() and ent:Health() > 0 and not ent.IsMCPDUnit and not ent.IsMCPDMilitary then
                if (ent:GetNWInt("MCPD_WantedStars", 0) or 0) >= 1 or ent.IsFleeingChaseSuspect then
                    total = total + 1
                end
            elseif ent:GetClass() == "ent_mcpd_suspect_car" and not ent.BailedOut then
                total = total + 1
            end
        end
    end
    return total
end

function MCPD_POLICE.SpawnRandomWantedPerson(nearPly)
    local anchorPly = nearPly
    if not IsValid(anchorPly) then
        local plys = {}
        for _, p in ipairs(player.GetAll()) do
            if IsValid(p) and p:Alive() then plys[#plys + 1] = p end
        end
        if #plys == 0 then return NULL end
        anchorPly = plys[math.random(1, #plys)]
    end

    local roll = math.random()
    local spawnVehicle = (roll >= 0.78 and roll < 0.90)
    local pt, yaw = FindRandomSuspectSpawnPos(anchorPly:GetPos(), 780, 2000, spawnVehicle)
    if not pt and spawnVehicle then
        spawnVehicle = false
        pt, yaw = FindRandomSuspectSpawnPos(anchorPly:GetPos(), 680, 1800, false)
    end
    if not pt then return NULL end

    local now = CurTime()

    -- 1. Getaway Suspect Car (2★)
    if spawnVehicle then
        local car = ents.Create("ent_mcpd_suspect_car")
        if IsValid(car) then
            car:SetPos(pt + Vector(0, 0, 22))
            car:SetAngles(Angle(0, yaw - 90, 0))
            car:Spawn()
            car:Activate()
            car.MCPD_RandomWantedSpawn = true
            car:SetNWInt("MCPD_WantedStars", 2)
            RandomWantedRegistry[car] = { born = now, farSince = 0, label = "Wanted Getaway Driver" }
            if TBMG_NotifyEvent and IsValid(anchorPly) then
                TBMG_NotifyEvent(anchorPly, "[MCPD Dispatch] Random wanted getaway vehicle spotted in the area (2★)!")
            end
            return car
        end
    end

    -- 2. Foot Wanted Suspects (Street Runner / Armed Fugitive / Heavy Gang Bandit)
    local npc = ents.Create("npc_citizen")
    if not IsValid(npc) then return NULL end

    local mdl = FUGITIVE_MODELS[math.random(1, #FUGITIVE_MODELS)]
    local stars, hp, wep, label, prefersFlee

    if roll < 0.48 then
        -- Armed Street Criminal (2★) — shoots back immediately or occasionally surrenders!
        stars       = 2
        hp          = 120
        wep         = "weapon_pistol"
        label       = "Wanted Street Criminal"
        prefersFlee = false
    elseif roll < 0.78 then
        -- Armed Fugitive (2-3★) — pistol/revolver/SMG
        stars       = math.random(2, 3)
        hp          = 135
        wep         = (stars >= 3 and math.random() < 0.5) and "weapon_smg1" or "weapon_357"
        label       = "Armed Fugitive"
        prefersFlee = false
    else
        -- Heavy Armed Bandit (3-4★)
        stars       = math.random(3, 4)
        hp          = 165
        wep         = "weapon_smg1"
        label       = "Most Wanted Bandit"
        prefersFlee = false
    end

    npc:SetPos(pt)
    npc:SetAngles(Angle(0, yaw, 0))
    npc:SetModel(mdl)
    npc:SetKeyValue("citizentype", "3")
    if wep then
        npc:SetKeyValue("additionalequipment", wep)
    end
    npc:Spawn()
    npc:Activate()
    npc:SetHealth(hp)
    npc:SetMaxHealth(hp)
    npc.PrintName              = label
    npc.IsFleeingChaseSuspect  = true
    npc.MCPD_RandomWantedSpawn = true
    npc.MCPD_PrefersFlee       = prefersFlee
    npc:SetNWString("PrintName", label)

    -- Apply wanted level bypassing the active-police count check so on-duty players see stars immediately!
    if MCPD_POLICE.SetWantedLevel then
        MCPD_POLICE.SetWantedLevel(npc, stars, false, "", true, false, true)
    else
        npc:SetNWInt("MCPD_WantedStars", stars)
    end
    if MCPD_POLICE.ApplyAllMCPDRelationships then
        MCPD_POLICE.ApplyAllMCPDRelationships()
    end

    -- Give an initial wander/jog so they look alive right away
    local jog = pt + Vector(math.Rand(-360, 360), math.Rand(-360, 360), 0)
    npc:SetLastPosition(jog)
    npc:SetSchedule(SCHED_FORCED_GO)

    RandomWantedRegistry[npc] = { born = now, farSince = 0, label = label }

    for _, p in ipairs(player.GetAll()) do
        if IsValid(p) and p:Alive() and p:GetNWBool("MCPD_PlayerOnDuty", false) then
            p:ChatPrint("[MCPD Dispatch] " .. label .. " (" .. stars .. "★) spotted " .. TBMG_DistanceFor(p, p:GetPos():Distance(pt)) .. " away!")
        end
    end

    return npc
end

concommand.Add("mcpd_spawn_random_wanted", function(ply)
    if IsValid(ply) and not (TBMG_IsServerOwner and TBMG_IsServerOwner(ply)) then return end
    local ent = MCPD_POLICE.SpawnRandomWantedPerson(IsValid(ply) and ply or nil)
    if IsValid(ply) and TBMG_NotifyAdmin then
        if IsValid(ent) then
            TBMG_NotifyAdmin(ply, "[MCPD] Spawned a random wanted suspect (" .. (ent.PrintName or "Suspect") .. ") nearby!")
        else
            TBMG_NotifyAdmin(ply, "[MCPD] Could not find clear outdoor space to spawn a wanted suspect.")
        end
    end
end)

local nextWantedSpawnThink = 0
hook.Add("Think", "MCPD_RandomWantedAutoSpawner", function()
    if TBMG_BG and not TBMG_BG.On("wanted") then return end
    local now = CurTime()
    if now < nextWantedSpawnThink then return end
    nextWantedSpawnThink = now + 9.0

    local cvAI = GetConVar("ai_disabled")
    if cvAI and cvAI:GetBool() then return end

    -- Prune dead / very distant auto-spawned wanted suspects
    local plys = player.GetAll()
    for ent, meta in pairs(RandomWantedRegistry) do
        if not IsValid(ent) or (ent:IsNPC() and ent:Health() <= 0) then
            RandomWantedRegistry[ent] = nil
        else
            local nearAny = false
            local ep = ent:GetPos()
            for _, p in ipairs(plys) do
                if IsValid(p) and p:Alive() and p:GetPos():DistToSqr(ep) <= (4600 * 4600) then
                    nearAny = true
                    break
                end
            end
            if not nearAny then
                meta.farSince = (meta.farSince == 0) and now or meta.farSince
                if (now - meta.farSince) >= 45.0 then
                    ent:Remove()
                    RandomWantedRegistry[ent] = nil
                end
            else
                meta.farSince = 0
            end
        end
    end

    local cvEn = GetConVar("mcpd_random_wanted_spawns")
    if not cvEn or not cvEn:GetBool() then return end
    if #plys == 0 then return end

    local cvMax = GetConVar("mcpd_random_wanted_max")
    local maxWanted = cvMax and math.Clamp(cvMax:GetInt(), 1, 10) or 3
    if CountActiveWantedPeople() < maxWanted then
        MCPD_POLICE.SpawnRandomWantedPerson(nil)
    end
end)
