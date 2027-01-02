--[[===========================================================================
    MCPD Civilian Assistance, Ambushes, Fake-Report Traps & Bribe System
    ---------------------------------------------------------------------------
    Part of "TbMg's Country Collection".
      • Clean Fear/Ambient AI Suppression while approaching or guiding an
        on-duty player so civilians sprint straight to you with ZERO circling
        or hesitation!
      • Real Reports (body / criminal / hostile creature):
          [GREEN] "Yeah, I'll help you" -> Guides you straight there, pings HUD
                  waypoint, points it out, then restores fear AI & runs away.
          [RED]   "Nah, I'm too busy..." -> Gets mad & runs to another officer.
      • Dynamic Criminal Encounters (`tbmg_mcpd_civ_traps`, Default ON):
          1. Random Street Ambush: Civilian suddenly draws a revolver/pistol on
             an on-duty officer, becomes 3★ Wanted + Lethal Force Authorized,
             and opens fire.
          2. Fake Report Lure Trap: Civilian fakes a report to lure you to a
             secluded spot with NO other officers nearby, spins around with a
             .357 Revolver (3★ Wanted + Lethal Force Authorized), and either:
               - Holds you up demanding $250 (Pay or Refuse / Shoot!), OR
               - Immediately opens fire without asking for money!
          3. Corrupt Bribe Offer: Civilian offers $500 cash to file a fake 3★
             report on another civilian. Player is 100% authorized to refuse or
             shoot them (or take the dirty money at their own risk!).
===========================================================================--]]

if not SERVER then return end

MCPD_POLICE = MCPD_POLICE or {}

util.AddNetworkString("MCPD_CivAssist_Open")
util.AddNetworkString("MCPD_CivAssist_Respond")
util.AddNetworkString("MCPD_CivAssist_Waypoint")
util.AddNetworkString("MCPD_CivRobbery_Open")
util.AddNetworkString("MCPD_CivRobbery_Respond")
util.AddNetworkString("MCPD_CivBribe_Open")
util.AddNetworkString("MCPD_CivBribe_Respond")
util.AddNetworkString("MCPD_CivPopup_Close")

local ActiveAssists  = {} -- [requestId] = rec
local NextRequestId  = 1

local HOSTILE_CREATURE_CLASSES = {
    ent_tbmg_venus_flytrap     = "a giant Venus Flytrap",
    ent_tbmg_giant_frog        = "a Giant Bullfrog",
    ent_tbmg_big_furry         = "a Big Furry",
    ent_tbmg_highland_worm     = "the giant Highland Worm boss",
    ent_tbmg_queen_bee         = "the Queen Bee boss",
    ent_tbmg_killer_bee        = "a Killer Bee",
    ent_tbmg_ouroboros         = "Ouroboros",
    ent_tbmg_delta             = "a Delta slug",
    ent_tbmg_lambda            = "a Lambda slime creature",
    ent_tbmg_worm              = "a giant burrowing Worm",
    ent_tbmg_honey_worm        = "a Honey Worm",
    ent_tbmg_honey_bee         = "a Honey Bee",
    ent_tbmg_harpy             = "a Harpy",
    ent_tbmg_queen_harpy       = "a Queen Harpy",
    ent_tbmg_lamia             = "a Lamia",
    ent_tbmg_lamia_mage        = "a Lamia Mage",
    ent_tbmg_arachne           = "an Arachne",
    ent_tbmg_lizardman         = "a Lizardman",
    ent_tbmg_lizardman_general = "a Lizardman General",
    ent_tbmg_salamander        = "a giant Salamander",
    ent_tbmg_cybele            = "a Cybele",
    ent_tbmg_dryad             = "a Dryad",
    ent_tbmg_undine            = "an Undine",
    ent_tbmg_hungry_housewife  = "The Hungry Housewife",
    ent_tbmg_carnivorous_plant = "a Carnivorous Plant",
    ent_tbmg_stalk_plant = "a Carnivorous Stalk",
    ent_tbmg_carnivorous_platform = "a Carnivorous Platform",
    ent_tbmg_civilian_gobbler  = "a Civilian Gobbler",
    ent_tbmg_furry_hostile     = "a Hostile Furry",
    ent_zelda_firebaba         = "a Fire Baba",
    ent_zelda_firebaba_head    = "a Fire Baba Head",
    ent_zelda_dekulike         = "a Deku Like",
    ent_zelda_likelike         = "a Like Like",
    ent_zelda_ceiling_likelike = "a Ceiling Like Like",
    ent_barnacle_plant         = "a Plant Barnacle",
    ent_barnacle_sand          = "a Sand Barnacle",
    ent_barnacle_hydra         = "a Hydra Boss",
}

local FAKE_REPORT_DESCS = {
    "somebody dragging something shady down around the corner",
    "a suspicious guy hiding behind a building nearby",
    "someone stashing weapons back where nobody's looking",
    "a possible body hidden around the corner — hurry, Officer!",
}

local ROBBERY_DEMAND_AMT = 250
local BRIBE_OFFER_AMT    = 500

local function IsAssistEnabled()
    local cv = GetConVar("tbmg_mcpd_civ_ask_player")
    return (not cv) or cv:GetBool()
end

local function IsTrapsEnabled()
    local cv = GetConVar("tbmg_mcpd_civ_traps")
    return (not cv) or cv:GetBool()
end

local function IsFemaleCitizen(npc)
    return IsValid(npc) and string.find(string.lower(npc:GetModel() or ""), "female") ~= nil
end

local function FacePos(npc, targetPos)
    if not IsValid(npc) or not isvector(targetPos) then return end
    local dir = targetPos - npc:GetPos()
    dir.z = 0
    if dir:LengthSqr() > 4 then
        npc:SetAngles(Angle(0, dir:Angle().y, 0))
    end
end

-- Turns toward targetPos by at most maxStep degrees per call (no 180° snap-spins every tick).
local function FacePosSmooth(npc, targetPos, maxStep)
    if not IsValid(npc) or not isvector(targetPos) then return end
    local dir = targetPos - npc:GetPos()
    dir.z = 0
    if dir:LengthSqr() <= 4 then return end
    local curYaw = npc:GetAngles().y
    npc:SetAngles(Angle(0, math.ApproachAngle(curYaw, dir:Angle().y, maxStep or 40), 0))
end

local function SendWaypoint(ply, active, pos, ent, label, isTarget)
    if not IsValid(ply) or not ply:IsPlayer() or ply:IsBot() then return end
    net.Start("MCPD_CivAssist_Waypoint")
        net.WriteBool(active == true)
        net.WriteVector(isvector(pos) and pos or Vector(0, 0, 0))
        net.WriteEntity(IsValid(ent) and ent or NULL)
        net.WriteString(tostring(label or ""))
        net.WriteBool(isTarget == true)
    net.Send(ply)
end

local function CloseClientCivPopups(ply, reqId)
    if not IsValid(ply) or not ply:IsPlayer() or ply:IsBot() then return end
    net.Start("MCPD_CivPopup_Close")
        net.WriteUInt(reqId or 0, 16)
    net.Send(ply)
end

-- ============================================================================
-- FEAR / AMBIENT AI SUPPRESSION & ZERO-CIRCLING DIRECT SPRINT CONTROLLER
-- ============================================================================

function MCPD_POLICE.SuppressCivilianAI(civ)
    if not IsValid(civ) or not civ:IsNPC() or civ:Health() <= 0 then return end
    civ._MCPD_AI_Suppressed = true

    -- Completely silence HL2 panic / cower / enemy-threat interrupts while reporting or guiding!
    if IsValid(civ:GetEnemy()) then
        civ:SetEnemy(NULL)
    end
    civ:ClearEnemyMemory()
    -- Only correct the NPC state when it has actually drifted (e.g. into COMBAT). Re-setting it on
    -- every 0.30s tick interrupts an active SCHED_FORCED_GO_RUN and causes stop-start hesitation.
    local npcState = civ:GetNPCState()
    if npcState ~= NPC_STATE_ALERT and npcState ~= NPC_STATE_DEAD then
        civ:SetNPCState(NPC_STATE_ALERT)
    end
    if civ.ClearCondition then
        civ:ClearCondition(COND_SEE_ENEMY or 10)
        civ:ClearCondition(COND_SEE_FEAR or 8)
        civ:ClearCondition(COND_HEAR_DANGER or 50)
        civ:ClearCondition(COND_LIGHT_DAMAGE or 17)
        civ:ClearCondition(COND_HEAVY_DAMAGE or 18)
    end

    local now = CurTime()
    if now >= (civ._MCPD_NextRelSuppress or 0) then
        civ._MCPD_NextRelSuppress = now + 1.2
        civ:AddRelationship("player D_LI 99")
        civ:AddRelationship("npc_metropolice D_LI 99")
        civ:AddRelationship("npc_combine_s D_NU 99")
        civ:AddRelationship("npc_zombie D_NU 99")
        civ:AddRelationship("npc_headcrab D_NU 99")
        civ:AddRelationship("npc_antlion D_NU 99")
        -- Neutralize ONLY nearby NPCs this civilian fears/hates. Friendly units (MCPD officers, other
        -- citizens, allies) keep their D_LI, so cop relationships are never churned every 1.2s.
        -- The original disposition is remembered and put back by RestoreCivilianAI.
        civ._MCPD_SuppressedRels = civ._MCPD_SuppressedRels or {}
        for _, ent in ipairs(ents.FindInSphere(civ:GetPos(), 1050)) do
            if IsValid(ent) and ent ~= civ and ent:IsNPC() and not ent.IsMCPDUnit and not ent.IsMCPDMilitary
               and ent:GetClass() ~= "npc_metropolice" and not civ._MCPD_SuppressedRels[ent] then
                local disp, prio = civ:Disposition(ent)
                if disp == D_HT or disp == D_FR then
                    civ._MCPD_SuppressedRels[ent] = { disp, prio or 50 }
                    civ:AddEntityRelationship(ent, D_NU, 99)
                end
            end
        end
    end
end

function MCPD_POLICE.RestoreCivilianAI(civ)
    if not IsValid(civ) or not civ:IsNPC() then return end
    if not civ._MCPD_AI_Suppressed then return end
    civ._MCPD_AI_Suppressed = nil
    civ._MCPD_NextRelSuppress = nil

    if civ._MCPD_SuppressedRels then
        for ent, orig in pairs(civ._MCPD_SuppressedRels) do
            if IsValid(ent) then
                civ:AddEntityRelationship(ent, orig[1], orig[2])
            end
        end
        civ._MCPD_SuppressedRels = nil
    end

    if civ.IsTBMGCivilian then civ:AddRelationship("npc_metropolice D_LI 50") end
    civ:AddRelationship("npc_combine_s D_FR 80")
    civ:AddRelationship("npc_zombie D_FR 90")
    civ:AddRelationship("npc_headcrab D_FR 90")
    civ:AddRelationship("npc_antlion D_FR 90")
end

-- ----------------------------------------------------------------------------
-- Walkability helpers (citizen hull + step height) & lightweight navmesh A*
-- ----------------------------------------------------------------------------

local CIV_HULL_MINS = Vector(-13, -13, 0)
local CIV_HULL_MAXS = Vector( 13,  13, 54)
local CIV_STEP_Z    = Vector(0, 0, 18)

local function NavmeshReady()
    return navmesh ~= nil and navmesh.IsLoaded ~= nil and navmesh.IsLoaded()
end

-- Clear straight citizen-hull sweep at step height (world brushes only).
local function CivHullClear(fromPos, toPos, filterEnt)
    local tr = util.TraceHull({
        start  = fromPos + CIV_STEP_Z,
        endpos = toPos + CIV_STEP_Z,
        mins   = CIV_HULL_MINS,
        maxs   = CIV_HULL_MAXS,
        filter = filterEnt,
        mask   = MASK_NPCSOLID_BRUSHONLY,
    })
    return (not tr.StartSolid) and tr.Fraction >= 0.999
end

-- Solid ground under every ~step units of a straight leg (no pits / ledges / roof gaps).
local function HasGroundAlong(fromPos, toPos, step)
    local seg = toPos - fromPos
    local n = math.max(1, math.floor(seg:Length() / (step or 72)))
    for i = 1, n do
        local p = fromPos + seg * (i / n)
        local tr = util.TraceLine({
            start  = p + Vector(0, 0, 40),
            endpos = p - Vector(0, 0, 110),
            mask   = MASK_NPCSOLID_BRUSHONLY,
        })
        if not tr.Hit or tr.StartSolid or tr.HitNormal.z < 0.65 then return false end
    end
    return true
end

local function CivWalkableLeg(fromPos, toPos, filterEnt)
    local flat = Vector(toPos.x - fromPos.x, toPos.y - fromPos.y, 0):Length()
    if math.abs(toPos.z - fromPos.z) > flat * 0.6 + 24 then return false end
    return CivHullClear(fromPos, toPos, filterEnt) and HasGroundAlong(fromPos, toPos, 72)
end

local function FindNavAreaNear(pos)
    local a = navmesh.GetNavArea(pos + Vector(0, 0, 8), 96)
    if not IsValid(a) then
        a = navmesh.GetNearestNavArea(pos, false, 220, false, true)
    end
    return IsValid(a) and a or nil
end

-- A* over connected CNavAreas. Returns a list of waypoint positions ending at goalPos,
-- or nil when the goal is not reachable (different connected component / unclimbable).
local function BuildNavAreaPath(startPos, goalPos, maxExpand)
    if not NavmeshReady() then return nil end
    local startArea, goalArea = FindNavAreaNear(startPos), FindNavAreaNear(goalPos)
    if not startArea or not goalArea then return nil end
    if startArea == goalArea then return { goalPos } end

    local goalCenter = goalArea:GetCenter()
    local sid = startArea:GetID()
    local open, openSet, closed = { startArea }, { [sid] = true }, {}
    local cameFrom, gScore, fScore = {}, { [sid] = 0 }, { [sid] = startArea:GetCenter():Distance(goalCenter) }
    local byId = { [sid] = startArea }
    local expanded = 0

    while #open > 0 and expanded < (maxExpand or 600) do
        local bestI, bestF = 1, math.huge
        for i = 1, #open do
            local f = fScore[open[i]:GetID()] or math.huge
            if f < bestF then bestF, bestI = f, i end
        end
        local cur = table.remove(open, bestI)
        local curId = cur:GetID()
        openSet[curId] = nil

        if cur == goalArea then
            local chain = {}
            local id = curId
            while id and id ~= sid do
                table.insert(chain, 1, byId[id]:GetCenter())
                id = cameFrom[id]
            end
            chain[#chain] = goalPos
            return chain
        end

        closed[curId] = true
        expanded = expanded + 1
        local curCenter = cur:GetCenter()
        for _, adj in ipairs(cur:GetAdjacentAreas()) do
            local aid = adj:GetID()
            if not closed[aid] and cur:ComputeAdjacentConnectionHeightChange(adj) <= 58 then
                local tentative = gScore[curId] + curCenter:Distance(adj:GetCenter())
                if tentative < (gScore[aid] or math.huge) then
                    byId[aid]     = adj
                    cameFrom[aid] = curId
                    gScore[aid]   = tentative
                    fScore[aid]   = tentative + adj:GetCenter():Distance(goalCenter)
                    if not openSet[aid] then
                        openSet[aid] = true
                        open[#open + 1] = adj
                    end
                end
            end
        end
    end
    return nil
end

-- Hull-trace fan toward navGoal. Keeps consistent corner-turn momentum (rec._detourSign) instead of
-- alternating left/right each retry. skipStraight is used for stuck-detours where 0° is known blocked.
local function PickFanWaypoint(civ, cPos, navGoal, rec, skipStraight)
    local toG = navGoal - cPos
    toG.z = 0
    local dist = toG:Length()
    if dist < 1 then return nil end
    local baseYaw = toG:Angle().y
    local reach   = math.Clamp(dist, 140, 300)
    local sign    = rec._detourSign or ((math.random(0, 1) == 0) and -1 or 1)
    rec._detourSign = sign

    for _, off in ipairs({ 0, 25, 50, 75, 100 }) do
        if not (off == 0 and skipStraight) then
            local sides = (off == 0) and { 1 } or { sign, -sign }
            for _, s in ipairs(sides) do
                local dir = Angle(0, baseYaw + off * s, 0):Forward()
                local tr = util.TraceHull({
                    start  = cPos + CIV_STEP_Z,
                    endpos = cPos + CIV_STEP_Z + dir * reach,
                    mins   = CIV_HULL_MINS,
                    maxs   = CIV_HULL_MAXS,
                    filter = civ,
                    mask   = MASK_NPCSOLID,
                })
                local got = reach * tr.Fraction - 18
                if not tr.StartSolid and got >= math.min(reach, 150) * 0.7 then
                    local wp = cPos + dir * got
                    if HasGroundAlong(cPos, wp, 64) then
                        if off > 0 then rec._detourSign = s end
                        return wp
                    end
                end
            end
        end
    end
    return nil
end

-- Intermediate waypoint toward navGoal: cached navmesh path when available, hull-fan otherwise.
-- A chosen waypoint is committed until reached or ~2.4s old so it is never re-picked every tick.
local function SelectCivWaypoint(civ, cPos, navGoal, rec, now)
    if rec._wp and now < (rec._wpUntil or 0) then
        local d = rec._wp - cPos
        d.z = 0
        if d:LengthSqr() > (64 * 64) then return rec._wp end
    end

    local wp
    if NavmeshReady() then
        if rec._navPath == nil then
            rec._navPath = BuildNavAreaPath(cPos, navGoal, 600) or false
            rec._navIdx  = 1
        end
        if rec._navPath then
            local path = rec._navPath
            local idx  = rec._navIdx or 1
            while idx < #path do
                local d = path[idx] - cPos
                d.z = 0
                if d:LengthSqr() > (70 * 70) then break end
                idx = idx + 1
            end
            for j = math.min(#path, idx + 4), idx + 1, -1 do
                if CivHullClear(cPos, path[j], civ) then
                    idx = j
                    break
                end
            end
            rec._navIdx = idx
            wp = path[idx]
        end
    end
    if not wp then
        wp = PickFanWaypoint(civ, cPos, navGoal, rec, false)
    end
    if not wp then return navGoal end

    rec._wp      = wp
    rec._wpUntil = now + 2.4
    return wp
end

-- Clears every per-trip navigation field. Call on EVERY state transition that changes destination.
function MCPD_POLICE.ResetCivilianNav(rec)
    if not rec then return end
    rec._lastFinalGoal  = nil
    rec._lastIssuedGoal = nil
    rec._lastIssueTime  = nil
    rec._lastNavGoal    = nil
    rec._hopGoal        = nil
    rec._hopUntil       = nil
    rec._wp             = nil
    rec._wpUntil        = nil
    rec._navPath        = nil
    rec._navIdx         = nil
    rec._detourSign     = nil
    rec._waypointMode   = nil
    rec._routeFails     = 0
    rec._stuckCount     = 0
    rec._lastCheckPos   = nil
    rec._lastMoveTime   = nil
end

-- Smoothly sprints an NPC toward goalPos WITHOUT resetting path mid-stride (eliminates circling!)
--   • Direct route when the straight line is clear (or no navmesh & routing hasn't failed yet).
--   • Otherwise steps through committed intermediate waypoints (navmesh A* or hull-fan).
--   • Stuck >1.55s -> committed detour hop that the next tick can NOT overwrite (fixes hop-snapback).
function MCPD_POLICE.DriveCivilianToPos(civ, goalPos, rec, stopBuffer)
    if not IsValid(civ) or not isvector(goalPos) or not rec then return end
    local now  = CurTime()
    local cPos = civ:GetPos()
    local toG  = goalPos - cPos
    toG.z = 0
    local flatDist = toG:Length()

    local navGoal = goalPos
    local buf = stopBuffer or 48
    if flatDist > buf + 10 then
        navGoal = goalPos - toG:GetNormalized() * buf
    end

    -- Final-goal drift is tracked separately from the last issued waypoint / detour hop, so a
    -- sideways hop is never mistaken for "the destination moved".
    if not rec._lastFinalGoal or rec._lastFinalGoal:DistToSqr(navGoal) > (160 * 160) then
        rec._lastFinalGoal = navGoal
        rec._navPath, rec._navIdx = nil, nil
        rec._wp, rec._wpUntil     = nil, nil
    end

    -- Stuck detection so civilians NEVER stall behind a curb or corner
    rec._lastCheckPos = rec._lastCheckPos or cPos
    rec._lastMoveTime = rec._lastMoveTime or now
    if cPos:DistToSqr(rec._lastCheckPos) >= (22 * 22) then
        rec._lastCheckPos = cPos
        rec._lastMoveTime = now
        rec._stuckCount   = 0
    end

    local isForcedRun = civ.IsCurrentSchedule and civ:IsCurrentSchedule(SCHED_FORCED_GO_RUN)

    -- 1. Active detour hop is committed: only re-issue it if the schedule dropped.
    if rec._hopGoal and now < (rec._hopUntil or 0) then
        local hd = rec._hopGoal - cPos
        hd.z = 0
        if hd:LengthSqr() > (55 * 55) then
            if not isForcedRun then
                civ:SetLastPosition(rec._hopGoal)
                civ:SetSchedule(SCHED_FORCED_GO_RUN)
                rec._lastIssuedGoal = rec._hopGoal
                rec._lastIssueTime  = now
            end
            return
        end
    end
    rec._hopGoal, rec._hopUntil = nil, nil

    -- 2. Route failure: schedule dropped right after we issued it without reaching the point
    --    (typical with no info_node graph & an occluded far goal) -> switch to waypoint stepping.
    if rec._lastIssueTime and not isForcedRun and (now - rec._lastIssueTime) <= 0.7 and isvector(rec._lastIssuedGoal) then
        local ld = rec._lastIssuedGoal - cPos
        ld.z = 0
        if ld:LengthSqr() > (60 * 60) then
            rec._routeFails = (rec._routeFails or 0) + 1
            if rec._routeFails >= 2 then rec._waypointMode = true end
        end
    end

    -- 3. Stuck -> committed detour hop with consistent turn direction.
    if (now - rec._lastMoveTime) >= 1.55 and flatDist > buf + 24 then
        rec._lastMoveTime = now
        rec._lastCheckPos = cPos
        rec._stuckCount   = (rec._stuckCount or 0) + 1
        rec._waypointMode = true
        rec._navPath, rec._navIdx = nil, nil
        rec._wp, rec._wpUntil     = nil, nil
        if rec._detourSign and rec._stuckCount % 3 == 0 then
            rec._detourSign = -rec._detourSign
        end
        local hop = PickFanWaypoint(civ, cPos, navGoal, rec, true)
        if not hop then
            local dir  = toG:LengthSqr() > 4 and toG:GetNormalized() or civ:GetForward()
            local sign = rec._detourSign or 1
            hop = cPos + dir * 80 + Vector(-dir.y, dir.x, 0) * (110 * sign)
        end
        rec._hopGoal        = hop
        rec._hopUntil       = now + 1.5
        rec._lastIssuedGoal = hop
        rec._lastIssueTime  = now
        civ:ClearSchedule()
        civ:SetLastPosition(hop)
        civ:SetSchedule(SCHED_FORCED_GO_RUN)
        return
    end

    -- 4. Choose direct goal or an intermediate waypoint.
    local target = navGoal
    if not CivHullClear(cPos, navGoal, civ) and (rec._waypointMode or NavmeshReady()) then
        target = SelectCivWaypoint(civ, cPos, navGoal, rec, now)
    end

    local td = target - cPos
    td.z = 0
    if td:LengthSqr() <= (40 * 40) then return end

    if (not isForcedRun) or (not rec._lastIssuedGoal) or (rec._lastIssuedGoal:DistToSqr(target) > (95 * 95)) then
        rec._lastIssuedGoal = target
        rec._lastIssueTime  = now
        civ:SetLastPosition(target)
        civ:SetSchedule(SCHED_FORCED_GO_RUN)
    end
end

local function GetTargetPos(rec)
    if IsValid(rec.targetEnt) then
        return rec.targetEnt:GetPos()
    end
    return rec.targetPos
end

local function MakeCivilianFleeFrom(civ, dangerPos)
    if not IsValid(civ) or civ:Health() <= 0 then return end
    MCPD_POLICE.RestoreCivilianAI(civ)
    local cPos = civ:GetPos()
    local away = cPos - (dangerPos or cPos)
    away.z = 0
    if away:LengthSqr() < 16 then
        away = Vector(math.Rand(-1, 1), math.Rand(-1, 1), 0)
    end
    away:Normalize()

    local bestGoal = cPos + away * 760
    for _, angOff in ipairs({ 0, 35, -35, 75, -75, 130 }) do
        local dir = away:Angle()
        dir.y = dir.y + angOff
        local f = dir:Forward()
        local tr = util.TraceHull({
            start  = cPos + Vector(0, 0, 28),
            endpos = cPos + Vector(0, 0, 28) + f * 720,
            mins   = Vector(-16, -16, 0),
            maxs   = Vector( 16,  16, 68),
            filter = { civ },
            mask   = MASK_NPCSOLID_BRUSHONLY,
        })
        if tr.Fraction > 0.45 then
            bestGoal = tr.HitPos - f * 32
            break
        end
    end

    civ:SetLastPosition(bestGoal)
    civ:SetSchedule(SCHED_FORCED_GO_RUN)
end

local function FindOtherMCPDOfficer(pos, excludePly)
    local best, bestDist = nil, 3200
    for _, ent in ipairs(ents.GetAll()) do
        if IsValid(ent) and ent ~= excludePly and ent:IsNPC() and ent:Health() > 0 and not ent.IsCoronerOfficer and not ent.IsDetective then
            if ent.IsMCPDUnit and not IsValid(ent:GetEnemy()) then
                local d = ent:GetPos():Distance(pos)
                if d < bestDist then
                    bestDist = d
                    best = ent
                end
            end
        end
    end
    return best
end

-- Is `cand` actually walkable from `civPos`?
--   • Navmesh loaded: same connected component via A* (respecting climbable height changes).
--   • No navmesh: a direct walkable leg, OR a two-leg "around the corner" route through a ground
--     via-point (returned so the guide can step through it).
local function ValidateTrapReachability(civPos, cand, lureCiv)
    if math.abs(cand.z - civPos.z) > 160 then return false end
    if NavmeshReady() then
        return BuildNavAreaPath(civPos, cand, 900) ~= nil, nil
    end
    if CivWalkableLeg(civPos, cand, lureCiv) then return true, nil end

    local axis = cand - civPos
    axis.z = 0
    local span = axis:Length()
    if span < 1 then return true, nil end
    axis:Normalize()
    local side = Vector(-axis.y, axis.x, 0)
    for _, frac in ipairs({ 0.5, 0.3, 0.7 }) do
        for _, off in ipairs({ 0.35, -0.35, 0.6, -0.6 }) do
            local p = civPos + (cand - civPos) * frac + side * (span * off)
            local g = util.TraceLine({
                start  = p + Vector(0, 0, 120),
                endpos = p - Vector(0, 0, 240),
                mask   = MASK_NPCSOLID_BRUSHONLY,
            })
            if g.Hit and not g.StartSolid and g.HitNormal.z >= 0.7 then
                local via = g.HitPos + Vector(0, 0, 4)
                if CivWalkableLeg(civPos, via, lureCiv) and CivWalkableLeg(via, cand, lureCiv) then
                    return true, via
                end
            end
        end
    end
    return false
end

-- Find a truly secluded alleyway / backstreet trap location far away from crowds AND other MCPD officers!
-- Returns trapPos, viaPos (viaPos may be nil).
local function FindSecludedTrapPos(originPos, civPos, excludePly, lureCiv)
    local otherCops = {}
    local otherNPCs = {}
    for _, ent in ipairs(ents.GetAll()) do
        if IsValid(ent) and ent ~= excludePly and ent ~= lureCiv then
            if ent:IsNPC() and ent:Health() > 0 then
                if ent:GetClass() == "npc_metropolice" or ent.IsMCPDUnit or ent.IsMCPDMilitary then
                    otherCops[#otherCops + 1] = ent
                else
                    otherNPCs[#otherNPCs + 1] = ent
                end
            elseif ent:IsPlayer() and ent:Alive() then
                otherNPCs[#otherNPCs + 1] = ent
            end
        end
    end

    local alleyDirs = {
        Vector( 1,  0, 0), Vector( 0.707,  0.707, 0),
        Vector( 0,  1, 0), Vector(-0.707,  0.707, 0),
        Vector(-1,  0, 0), Vector(-0.707, -0.707, 0),
        Vector( 0, -1, 0), Vector( 0.707, -0.707, 0),
    }

    local scored = {}
    for attempt = 1, 60 do
        local ang  = math.rad(math.Rand(0, 360))
        local dist = math.Rand(520, 1350)
        local cand = originPos + Vector(math.cos(ang) * dist, math.sin(ang) * dist, 120)

        local trDown = util.TraceLine({
            start  = cand,
            endpos = cand - Vector(0, 0, 360),
            mask   = MASK_NPCSOLID_BRUSHONLY,
        })
        if trDown.Hit and not trDown.StartSolid and trDown.HitNormal.z >= 0.80 then
            local ground = trDown.HitPos + Vector(0, 0, 8)
            local hull = util.TraceHull({
                start  = ground,
                endpos = ground + Vector(0, 0, 68),
                mins   = Vector(-20, -20, 0),
                maxs   = Vector( 20,  20, 12),
                mask   = MASK_NPCSOLID_BRUSHONLY,
            })
            if not hull.Hit and not hull.StartSolid then
                local score = 0
                local eyePt = ground + Vector(0, 0, 48)

                -- 1. Heavy penalty for ANY nearby MCPD officers or officers with LOS
                local minCopDist = 2400
                for _, cop in ipairs(otherCops) do
                    local d = cop:GetPos():Distance(ground)
                    if d < minCopDist then minCopDist = d end
                    if d < 900 then
                        score = score - 1200
                    end
                    if d < 1300 and cop:VisibleVec(eyePt) then
                        score = score - 950
                    end
                end
                score = score + math.min(minCopDist, 1400) * 0.45

                -- 2. Crowd & witness avoidance: NEVER lure into the middle of 50 watching NPCs!
                for _, npc in ipairs(otherNPCs) do
                    local d = npc:GetPos():Distance(ground)
                    if d < 320 then
                        score = score - 950
                    elseif d < 620 then
                        score = score - 520
                    elseif d < 850 then
                        score = score - 160
                    end
                    if d < 720 and npc:IsNPC() and npc:VisibleVec(eyePt) then
                        score = score - 280
                    end
                end

                -- 3. Alleyway / Enclosure geometry scoring (8 horizontal chest-height rays)
                local nearWalls = 0
                local openExits = 0
                local wallHit   = {}
                local rayOrigin = ground + Vector(0, 0, 44)
                for i = 1, 8 do
                    local trW = util.TraceLine({
                        start  = rayOrigin,
                        endpos = rayOrigin + alleyDirs[i] * 320,
                        mask   = MASK_NPCSOLID_BRUSHONLY,
                    })
                    local hitDist = trW.Hit and (trW.Fraction * 320) or 320
                    wallHit[i] = hitDist
                    if hitDist <= 240 then
                        nearWalls = nearWalls + 1
                    end
                    if hitDist >= 180 then
                        openExits = openExits + 1
                    end
                end

                -- Detect opposite alley walls (true alleyway corridor signature!)
                local hasOppositeAlleyWalls = false
                for i = 1, 4 do
                    if wallHit[i] <= 240 and wallHit[i + 4] <= 240 then
                        hasOppositeAlleyWalls = true
                        break
                    end
                end

                if openExits < 2 or nearWalls >= 7 then
                    score = score - 600 -- Cramped tiny nook / unusable closet
                elseif nearWalls == 0 then
                    score = score - 700 -- Wide-open center plaza / street: strongly avoid!
                elseif nearWalls == 1 then
                    score = score - 120 -- Open roadside
                else
                    score = score + 320 + (nearWalls * 85) -- Enclosed corner / alley / backstreet!
                    if hasOppositeAlleyWalls then
                        score = score + 480 -- Prime alleyway corridor!
                    end
                end

                -- 4. Corner / Out-of-LOS bonus: tucked around a building corner from pickup spot
                local trFromOrig = util.TraceLine({
                    start  = originPos + Vector(0, 0, 48),
                    endpos = eyePt,
                    mask   = MASK_NPCSOLID_BRUSHONLY,
                })
                if trFromOrig.Hit then
                    score = score + 380
                end

                -- 5. Sweet-spot walking distance (620u..1150u from pickup)
                if dist >= 620 and dist <= 1150 then
                    score = score + 160
                end

                scored[#scored + 1] = { pos = ground, score = score }
            end
        end
    end

    -- Validate the best-scoring spots for REAL walkable reachability from the lure civilian's start,
    -- so the guide never leads toward a fenced courtyard, rooftop or sealed alcove and stalls forever.
    table.sort(scored, function(a, b) return a.score > b.score end)
    for i = 1, math.min(10, #scored) do
        local ok, via = ValidateTrapReachability(civPos, scored[i].pos, lureCiv)
        if ok then
            return scored[i].pos, via
        end
    end

    -- Nothing validated: pick a plain reachable spot 420-620u away so the lure still walks somewhere real.
    for _, yaw in ipairs({ 0, 45, 90, 135, 180, 225, 270, 315 }) do
        local dir  = Angle(0, yaw + math.Rand(-15, 15), 0):Forward()
        local cand = civPos + dir * math.Rand(420, 620)
        local g = util.TraceLine({
            start  = cand + Vector(0, 0, 80),
            endpos = cand - Vector(0, 0, 200),
            mask   = MASK_NPCSOLID_BRUSHONLY,
        })
        if g.Hit and not g.StartSolid and g.HitNormal.z >= 0.7 then
            local ground = g.HitPos + Vector(0, 0, 4)
            if CivWalkableLeg(civPos, ground, lureCiv) then
                return ground, nil
            end
        end
    end
    return civPos, nil
end

-- ============================================================================
-- ARM & LAUNCH HOSTILE REVOLVER / AMBUSH (100% LETHAL FORCE AUTHORIZED!)
-- ============================================================================

local function ArmCriminalWeapon(civ, ply, weaponClass, shootNow, wantedCaption)
    if not IsValid(civ) or civ:Health() <= 0 then return end
    MCPD_POLICE.RestoreCivilianAI(civ)

    civ.MCPD_LethalForceAuthorized = true
    civ.IsTBMGCriminal             = true
    civ.MCPD_HostileTrapCriminal   = true

    civ:CapabilitiesAdd(CAP_WEAPON_RANGE_ATTACK1)
    civ:CapabilitiesAdd(CAP_MOVE_SHOOT)
    civ:CapabilitiesAdd(CAP_USE_WEAPONS)

    local wCls = weaponClass or "weapon_357"
    local curWep = civ:GetActiveWeapon()
    if not IsValid(curWep) or curWep:GetClass() ~= wCls then
        civ:Give(wCls)
        civ:SelectWeapon(wCls)
    end

    if MCPD_POLICE.ForceNPCStars then
        MCPD_POLICE.ForceNPCStars(civ, 3, wantedCaption, true)
    end
    civ:SetNWInt("MCPD_WantedStars", math.max(3, civ:GetNWInt("MCPD_WantedStars", 0)))

    if shootNow and IsValid(ply) and ply:Alive() then
        civ:AddEntityRelationship(ply, D_HT, 99)
        civ:UpdateEnemyMemory(ply, ply:GetPos())
        civ:SetEnemy(ply)
        civ:SetNPCState(NPC_STATE_COMBAT)
        civ:SetSchedule(SCHED_ESTABLISH_LINE_OF_FIRE)
        local civRef, plyRef = civ, ply
        timer.Simple(0.25, function()
            if IsValid(civRef) and civRef:Health() > 0 and IsValid(plyRef) and plyRef:Alive() then
                civRef:AddEntityRelationship(plyRef, D_HT, 99)
                civRef:UpdateEnemyMemory(plyRef, plyRef:GetPos())
                civRef:SetEnemy(plyRef)
                civRef:SetNPCState(NPC_STATE_COMBAT)
            end
        end)
    elseif IsValid(ply) then
        -- Hold the revolver aimed straight at the officer during robbery standoff!
        civ:AddEntityRelationship(ply, D_NU, 99)
        FacePos(civ, ply:GetPos())
        civ:SetSchedule(SCHED_IDLE_STAND)
    end
end

local function BeginRobberyShootout(rec, shoutLine, silentAmbush)
    if not rec or rec._shootoutStarted then return end
    rec._shootoutStarted = true

    local civ, ply = rec.civ, rec.ply
    if IsValid(ply) then
        CloseClientCivPopups(ply, rec.id)
        if ply.MCPD_CivAssistActive == rec.id then
            ply.MCPD_CivAssistActive = nil
        end
        SendWaypoint(ply, false)
        ply.MCPD_NextCivAssistAt = CurTime() + 14.0
        ply.MCPD_NextCivTrapAt   = CurTime() + math.Rand(32.0, 50.0)
    end

    if IsValid(civ) and civ:Health() > 0 then
        civ.MCPD_CivAssistBusy = nil
        if not silentAmbush then
            local voDir = IsFemaleCitizen(civ) and "vo/npc/female01/" or "vo/npc/male01/"
            civ:EmitSound(voDir .. "gethellout.wav", 86, 100)
            if IsValid(ply) and MCPD_POLICE.SendRedChat and shoutLine then
                MCPD_POLICE.SendRedChat(ply, shoutLine)
            end
        end
        ArmCriminalWeapon(civ, ply, "weapon_357", true, silentAmbush and "" or "Dispatch: Officer under fire from armed mugger!")
    end

    ActiveAssists[rec.id] = nil
end

local function TriggerRandomStreetAmbush(civ, ply)
    if not IsValid(civ) or civ:Health() <= 0 then return false end
    if not IsValid(ply) or not ply:Alive() then return false end

    ply.MCPD_NextCivTrapAt = CurTime() + math.Rand(34.0, 54.0)
    FacePos(civ, ply:GetPos())

    -- Zero-warning unexpected ambush: no pre-shot chat message, no Dispatch caption, no shout telegraph!
    local wCls = (math.random(1, 2) == 1) and "weapon_357" or "weapon_pistol"
    ArmCriminalWeapon(civ, ply, wCls, true, "")
    return true
end

-- ============================================================================
-- PUBLIC ENTRYPOINT (REAL REPORTS + FAKE-REPORT TRAPS + BRIBE ATTEMPTS)
-- ============================================================================

local function OpenEncounterPopup(rec)
    local civ, ply = rec.civ, rec.ply
    if not IsValid(civ) or not IsValid(ply) then return end

    rec.state     = "waiting_popup"
    rec.stateTime = CurTime()
    FacePos(civ, ply:GetPos())
    civ:SetSchedule(SCHED_IDLE_STAND)

    local voDir = IsFemaleCitizen(civ) and "vo/npc/female01/" or "vo/npc/male01/"

    if rec.kind == "bribe" then
        -- Player is immediately authorized to shoot a citizen trying to bribe them!
        civ.MCPD_LethalForceAuthorized = true
        civ:EmitSound(voDir .. "hi01.wav", 80, 96)
        local tgtName = IsValid(rec.bribeTarget)
            and (rec.bribeTarget.PrintName or rec.bribeTarget:GetNWString("PrintName", "a nearby citizen"))
            or "a nearby citizen"
        net.Start("MCPD_CivBribe_Open")
            net.WriteUInt(rec.id, 16)
            net.WriteUInt(BRIBE_OFFER_AMT, 16)
            net.WriteString(tgtName)
        net.Send(ply)
    else
        civ:EmitSound(voDir .. "civilprotection01.wav", 80, 100)
        net.Start("MCPD_CivAssist_Open")
            net.WriteUInt(rec.id, 16)
            net.WriteString(rec.desc)
        net.Send(ply)
    end
end

function MCPD_POLICE.TriggerCivilianAssistRequest(civ, ply, kind, targetEnt, targetPos, bodyRec, customDesc)
    if not IsAssistEnabled() then return false end
    if not IsValid(civ) or not civ:IsNPC() or civ:Health() <= 0 then return false end
    if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() or ply:IsBot() then return false end
    if not (MCPD_POLICE.IsPlayerOnDuty and MCPD_POLICE.IsPlayerOnDuty(ply)) then return false end
    if ply.MCPD_CivAssistActive or civ.MCPD_CivAssistBusy then return false end
    if CurTime() < (ply.MCPD_NextCivAssistAt or 0) then return false end

    local desc = customDesc
    if not desc or desc == "" then
        if kind == "body" then
            desc = "a dead body nearby"
        elseif kind == "suspect" then
            local nm = IsValid(targetEnt) and (targetEnt.PrintName or targetEnt:GetNWString("PrintName", "a suspicious criminal")) or "a suspicious criminal"
            desc = nm .. " acting dangerously nearby"
        elseif kind == "creature" then
            desc = (IsValid(targetEnt) and HOSTILE_CREATURE_CLASSES[targetEnt:GetClass()]) or "a dangerous creature nearby"
        elseif kind == "trap_rob" or kind == "trap_shoot" then
            desc = FAKE_REPORT_DESCS[math.random(#FAKE_REPORT_DESCS)]
        elseif kind == "bribe" then
            desc = "a shady deal"
        else
            desc = "an emergency nearby"
        end
    end

    local reqId = NextRequestId
    NextRequestId = NextRequestId + 1

    local rec = {
        id           = reqId,
        civ          = civ,
        ply          = ply,
        kind         = kind or "body",
        targetEnt    = targetEnt or NULL,
        targetPos    = targetPos or (IsValid(targetEnt) and targetEnt:GetPos() or civ:GetPos()),
        bribeTarget  = (kind == "bribe") and (targetEnt or NULL) or NULL,
        bodyRec      = bodyRec,
        desc         = desc,
        state        = "approaching",
        stateTime    = CurTime(),
        nextNag      = 0,
        otherCop     = NULL,
    }

    ActiveAssists[reqId]     = rec
    ply.MCPD_CivAssistActive = reqId
    civ.MCPD_CivAssistBusy   = reqId

    -- Completely suppress fear/cower/ambient AI immediately so they sprint straight to the officer!
    MCPD_POLICE.SuppressCivilianAI(civ)

    local dist = civ:GetPos():Distance(ply:GetPos())
    if dist <= 185 then
        OpenEncounterPopup(rec)
    else
        local voDir = IsFemaleCitizen(civ) and "vo/npc/female01/" or "vo/npc/male01/"
        civ:EmitSound(voDir .. ((kind == "bribe") and "hi02.wav" or "help01.wav"), 80, 100)
        MCPD_POLICE.DriveCivilianToPos(civ, ply:GetPos(), rec, 58)
    end

    return true
end

-- ============================================================================
-- HANDLE PLAYER RESPONSES (ASSIST / ROBBERY STANDOFF / BRIBE OFFER)
-- ============================================================================

net.Receive("MCPD_CivAssist_Respond", function(_, ply)
    if not IsValid(ply) or not ply:IsPlayer() then return end
    local reqId  = net.ReadUInt(16)
    local accept = net.ReadBool()

    local rec = ActiveAssists[reqId]
    if not rec or rec.ply ~= ply or rec.state ~= "waiting_popup" then return end

    local civ = rec.civ
    if not IsValid(civ) or civ:Health() <= 0 then
        ActiveAssists[reqId] = nil
        ply.MCPD_CivAssistActive = nil
        return
    end

    local isFem = IsFemaleCitizen(civ)
    local voDir = isFem and "vo/npc/female01/" or "vo/npc/male01/"

    if accept then
        rec.state     = "guiding"
        rec.stateTime = CurTime()
        rec.nextNag   = CurTime() + 5.0
        rec.waitingForPly = false
        MCPD_POLICE.ResetCivilianNav(rec)

        -- If this is a fake-report trap, pick a truly secluded (and verified reachable) alleyway FAR away from crowds & other MCPD officers!
        rec.viaPos, rec.viaReached = nil, nil
        if rec.kind == "trap_rob" or rec.kind == "trap_shoot" then
            local trapPos, viaPos = FindSecludedTrapPos(ply:GetPos(), civ:GetPos(), ply, civ)
            rec.targetPos = trapPos
            rec.viaPos    = viaPos
            rec.targetEnt = NULL
        end

        MCPD_POLICE.SuppressCivilianAI(civ)
        civ:EmitSound(voDir .. (math.random(1, 2) == 1 and "ok01.wav" or "leadon01.wav"), 80, 102)
        if MCPD_POLICE.SendDispatchChat then
            MCPD_POLICE.SendDispatchChat(ply, "[Citizen] ", "Thank you so much, Officer! Follow me — it's right around here!", true)
        end

        local tPos = rec.viaPos or GetTargetPos(rec)
        MCPD_POLICE.DriveCivilianToPos(civ, tPos, rec, rec.viaPos and 0 or 42)
        SendWaypoint(ply, true, civ:GetPos() + Vector(0, 0, 74), civ, "FOLLOW CITIZEN", false)
    else
        ply.MCPD_CivAssistActive = nil
        ply.MCPD_NextCivAssistAt = CurTime() + 10.0

        local madSnds = { "answer19.wav", "answer20.wav", "gethellout.wav", "fantastic02.wav" }
        civ:EmitSound(voDir .. madSnds[math.random(#madSnds)], 82, 98)

        -- Fake reporters won't go talk to another officer — they just curse and walk/run away!
        if rec.kind == "trap_rob" or rec.kind == "trap_shoot" then
            ply.MCPD_NextCivTrapAt = CurTime() + math.Rand(24.0, 40.0)
            if MCPD_POLICE.SendDispatchChat then
                MCPD_POLICE.SendDispatchChat(ply, "[Shady Citizen] ", "Tch... whatever, forget I asked.", false)
            end
            rec.state     = "fleeing"
            rec.stateTime = CurTime()
            MakeCivilianFleeFrom(civ, ply:GetPos())
            return
        end

        if MCPD_POLICE.SendRedChat then
            MCPD_POLICE.SendRedChat(ply, "[Angry Citizen] Seriously?! \"Too busy\"?! Unbelievable — I'll go find a real officer who actually cares!")
        end

        local otherCop = FindOtherMCPDOfficer(civ:GetPos(), ply)
        if IsValid(otherCop) then
            rec.state     = "seeking_other_cop"
            rec.stateTime = CurTime()
            rec.otherCop  = otherCop
            MCPD_POLICE.ResetCivilianNav(rec)
            MCPD_POLICE.SuppressCivilianAI(civ)
            MCPD_POLICE.DriveCivilianToPos(civ, otherCop:GetPos(), rec, 58)
        else
            rec.state     = "fleeing"
            rec.stateTime = CurTime()
            MakeCivilianFleeFrom(civ, ply:GetPos())
        end
    end
end)

-- Robbery Standoff Response: Pay $250 vs. Refuse / Draw Weapon!
net.Receive("MCPD_CivRobbery_Respond", function(_, ply)
    if not IsValid(ply) or not ply:IsPlayer() then return end
    local reqId = net.ReadUInt(16)
    local pay   = net.ReadBool()

    local rec = ActiveAssists[reqId]
    if not rec or rec.ply ~= ply or rec.state ~= "robbery_standoff" then return end

    local civ = rec.civ
    if not IsValid(civ) or civ:Health() <= 0 then
        ActiveAssists[reqId] = nil
        if ply.MCPD_CivAssistActive == reqId then ply.MCPD_CivAssistActive = nil end
        return
    end

    if pay then
        local curCash = MCPD_POLICE.GetPlayerCash and MCPD_POLICE.GetPlayerCash(ply) or 0
        if curCash >= ROBBERY_DEMAND_AMT then
            if MCPD_POLICE.AddPlayerCash then
                MCPD_POLICE.AddPlayerCash(ply, -ROBBERY_DEMAND_AMT)
            end
            ply.MCPD_CivAssistActive = nil
            ply.MCPD_NextCivAssistAt = CurTime() + 14.0
            ply.MCPD_NextCivTrapAt   = CurTime() + math.Rand(32.0, 50.0)
            civ.MCPD_CivAssistBusy   = nil

            local voDir = IsFemaleCitizen(civ) and "vo/npc/female01/" or "vo/npc/male01/"
            civ:EmitSound(voDir .. "yeah02.wav", 82, 102)
            if MCPD_POLICE.SendRedChat then
                MCPD_POLICE.SendRedChat(ply, "[Armed Mugger] Haha, smart cop — thanks for the $" .. ROBBERY_DEMAND_AMT .. "! (3★ WANTED — LETHAL FORCE STILL AUTHORIZED)")
            end
            rec.state     = "fleeing"
            rec.stateTime = CurTime()
            MakeCivilianFleeFrom(civ, ply:GetPos())
        else
            BeginRobberyShootout(rec, "[Armed Mugger] You don't even have $" .. ROBBERY_DEMAND_AMT .. "?! Then you're dead, cop!!")
        end
    else
        BeginRobberyShootout(rec, "[Armed Mugger] Wrong choice, Officer — eat lead!! (LETHAL FORCE AUTHORIZED)")
    end
end)

-- Corrupt Bribe Response: Accept $500 (Frame Innocent Target) vs. Refuse & Flag Briber!
net.Receive("MCPD_CivBribe_Respond", function(_, ply)
    if not IsValid(ply) or not ply:IsPlayer() then return end
    local reqId  = net.ReadUInt(16)
    local accept = net.ReadBool()

    local rec = ActiveAssists[reqId]
    if not rec or rec.ply ~= ply or rec.state ~= "waiting_popup" or rec.kind ~= "bribe" then return end

    local civ = rec.civ
    ply.MCPD_CivAssistActive = nil
    ply.MCPD_NextCivAssistAt = CurTime() + 14.0
    ply.MCPD_NextCivTrapAt   = CurTime() + math.Rand(32.0, 52.0)

    if not IsValid(civ) or civ:Health() <= 0 then
        ActiveAssists[reqId] = nil
        return
    end

    local voDir = IsFemaleCitizen(civ) and "vo/npc/female01/" or "vo/npc/male01/"

    if accept then
        if MCPD_POLICE.AddPlayerCash then
            MCPD_POLICE.AddPlayerCash(ply, BRIBE_OFFER_AMT)
        end
        ply:EmitSound("items/ammo_pickup.wav", 75, 118)
        civ:EmitSound(voDir .. "nice.wav", 80, 100)

        local tgt = rec.bribeTarget
        if IsValid(tgt) and tgt:IsNPC() and tgt:Health() > 0 then
            if MCPD_POLICE.ForceNPCStars then
                MCPD_POLICE.ForceNPCStars(tgt, 3, "Dispatch: Officer filed felony report on suspect!", true)
            else
                tgt:SetNWInt("MCPD_WantedStars", 3)
            end
        end

        if MCPD_POLICE.SendDispatchChat then
            MCPD_POLICE.SendDispatchChat(ply, "[Corrupt Deal] ", "You pocketed $" .. BRIBE_OFFER_AMT .. " and filed a fake 3★ report on the target!", false)
        end
        local cvRoe = GetConVar("tbmg_mcpd_roe_punishments")
        if (not cvRoe or cvRoe:GetBool()) and MCPD_POLICE.SendRedChat then
            MCPD_POLICE.SendRedChat(ply, "[MCPD Bodycam Alert] Suspicious cash exchange recorded — watch yourself, Officer!")
        end

        rec.state     = "fleeing"
        rec.stateTime = CurTime()
        MakeCivilianFleeFrom(civ, ply:GetPos())
    else
        -- Refused the bribe! Flag the briber 2★ Wanted + keep Lethal Force Authorized!
        civ.MCPD_LethalForceAuthorized = true
        civ.IsTBMGCriminal             = true
        if MCPD_POLICE.ForceNPCStars then
            MCPD_POLICE.ForceNPCStars(civ, 2, "Dispatch: Citizen attempted to bribe an MCPD officer!", true)
        else
            civ:SetNWInt("MCPD_WantedStars", 2)
        end

        if math.random() < 0.35 then
            -- Cornered briber snaps and pulls a revolver!
            civ.MCPD_CivAssistBusy = nil
            civ:EmitSound(voDir .. "gethellout.wav", 84, 98)
            if MCPD_POLICE.SendRedChat then
                MCPD_POLICE.SendRedChat(ply, "[Briber] You're not locking ME up, cop!! (PULLING REVOLVER — LETHAL FORCE AUTHORIZED)")
            end
            ArmCriminalWeapon(civ, ply, "weapon_357", true, "Dispatch: Bribery suspect pulled a revolver on an officer!")
            ActiveAssists[reqId] = nil
        else
            civ:EmitSound(voDir .. "uhoh.wav", 82, 100)
            if MCPD_POLICE.SendDispatchChat then
                MCPD_POLICE.SendDispatchChat(ply, "[MCPD] ", "Bribe refused — suspect flagged 2★ Wanted (Lethal Force Authorized)!", true)
            end
            rec.state     = "fleeing"
            rec.stateTime = CurTime()
            MakeCivilianFleeFrom(civ, ply:GetPos())
        end
    end
end)

-- If the officer shoots/damages a civilian holding them at gunpoint (or mid-bribe), IMMEDIATELY close popup & fight back!
hook.Add("EntityTakeDamage", "MCPD_CivTrap_InstantReact", function(target, dmginfo)
    if not IsValid(target) or not target.MCPD_CivAssistBusy then return end
    local reqId = target.MCPD_CivAssistBusy
    local rec = ActiveAssists[reqId]
    if not rec then return end

    if rec.state == "robbery_standoff" then
        BeginRobberyShootout(rec, "[Armed Mugger] Hey!! Shoot back!! (LETHAL FORCE AUTHORIZED)")
    elseif rec.state == "waiting_popup" and rec.kind == "bribe" then
        local ply = rec.ply
        if IsValid(ply) then
            CloseClientCivPopups(ply, reqId)
            if ply.MCPD_CivAssistActive == reqId then ply.MCPD_CivAssistActive = nil end
            ply.MCPD_NextCivAssistAt = CurTime() + 12.0
            ply.MCPD_NextCivTrapAt   = CurTime() + math.Rand(28.0, 44.0)
        end
        target.MCPD_CivAssistBusy = nil
        ArmCriminalWeapon(target, ply, "weapon_357", true, "Dispatch: Bribery suspect engaged in gunfire!")
        ActiveAssists[reqId] = nil
    end
end)

-- ============================================================================
-- DISCOVERY SCANNER & STATE MACHINE THINK LOOP
-- ============================================================================

local function FindNearbySpottedIncident(civ)
    local cPos = civ:GetPos()

    -- 1. Unreported dead body
    for _, rag in ipairs(ents.FindByClass("prop_ragdoll")) do
        if IsValid(rag) and not rag.MCPD_CivAssistDone and rag:GetPos():DistToSqr(cPos) <= (740 * 740) and civ:Visible(rag) then
            local bRec = rag.TBMG_BodyRecord
            if not bRec or bRec.state == "unreported" then
                return "body", rag, rag:GetPos(), bRec, "a dead body nearby"
            end
        end
    end

    -- 2. Hostile creature or wanted/criminal NPC
    for _, ent in ipairs(ents.FindInSphere(cPos, 800)) do
        if IsValid(ent) and ent ~= civ and not ent.MCPD_CivAssistDone then
            local cls = ent:GetClass()
            if HOSTILE_CREATURE_CLASSES[cls] and civ:Visible(ent) then
                return "creature", ent, ent:GetPos(), nil, HOSTILE_CREATURE_CLASSES[cls] .. " nearby"
            elseif ent:IsNPC() and ent:Health() > 0 and not ent.IsMCPDUnit and not ent.IsMCPDMilitary then
                local isBad = (ent:GetNWInt("MCPD_WantedStars", 0) >= 1) or ent.IsTBMGCriminal or ent.IsTBMGRPGGang or ent.IsFleeingChaseSuspect or ent.IsSketchyGunDealer
                if isBad and civ:Visible(ent) then
                    local nm = ent.PrintName or ent:GetNWString("PrintName", "a dangerous suspect")
                    return "suspect", ent, ent:GetPos(), nil, nm .. " causing trouble nearby"
                end
            end
        end
    end

    return nil
end

local function IsEligibleCivilian(ent)
    return IsValid(ent) and ent:GetClass() == "npc_citizen" and ent:Health() > 0
        and not ent.MCPD_CivAssistBusy
        and not ent.IsEMSParamedic and not ent.IsFirefighter and not ent.IsTBMGCriminal
        and not ent.IsTBMGRPGGang and not ent.IsTBMGShopDealer and not ent.IsTBMGGunDealer
        and not ent.TBMG_RunningToReportBody and not ent.MCPD_HostileTrapCriminal
        and (ent:GetNWInt("MCPD_WantedStars", 0) <= 0)
end

local nextScanTick  = 0
local nextStateTick = 0

hook.Add("Think", "MCPD_CivilianAssistAI", function()
    if TBMG_BG and not TBMG_BG.On("civ_assist") then return end
    if TBMG_IsAIDisabled and TBMG_IsAIDisabled() then return end
    local now = CurTime()

    -- 1. Update active civilian assistance / trap state machines smoothly every 0.30s
    if now >= nextStateTick then
        nextStateTick = now + 0.30

        for reqId, rec in pairs(ActiveAssists) do
            local civ   = rec.civ
            local ply   = rec.ply
            local civOk = IsValid(civ) and civ:Health() > 0
            local plyOk = IsValid(ply) and ply:Alive() and MCPD_POLICE.IsPlayerOnDuty and MCPD_POLICE.IsPlayerOnDuty(ply)

            if not civOk then
                if IsValid(ply) then
                    CloseClientCivPopups(ply, reqId)
                    if ply.MCPD_CivAssistActive == reqId then
                        ply.MCPD_CivAssistActive = nil
                        SendWaypoint(ply, false)
                    end
                end
                ActiveAssists[reqId] = nil

            elseif rec.state == "approaching" then
                if not plyOk or (now - rec.stateTime) > 24 then
                    MCPD_POLICE.RestoreCivilianAI(civ)
                    civ.MCPD_CivAssistBusy = nil
                    if IsValid(ply) and ply.MCPD_CivAssistActive == reqId then ply.MCPD_CivAssistActive = nil end
                    ActiveAssists[reqId] = nil
                else
                    MCPD_POLICE.SuppressCivilianAI(civ)
                    local d = civ:GetPos():Distance(ply:GetPos())
                    if d <= 175 then
                        OpenEncounterPopup(rec)
                    else
                        MCPD_POLICE.DriveCivilianToPos(civ, ply:GetPos(), rec, 58)
                    end
                end

            elseif rec.state == "waiting_popup" then
                if not plyOk or (now - rec.stateTime) > 26 then
                    CloseClientCivPopups(ply, reqId)
                    MCPD_POLICE.RestoreCivilianAI(civ)
                    civ.MCPD_CivAssistBusy = nil
                    if IsValid(ply) and ply.MCPD_CivAssistActive == reqId then ply.MCPD_CivAssistActive = nil end
                    ActiveAssists[reqId] = nil
                else
                    MCPD_POLICE.SuppressCivilianAI(civ)
                    FacePos(civ, ply:GetPos())
                    civ:SetSchedule(SCHED_IDLE_STAND)
                end

            elseif rec.state == "guiding" then
                if not plyOk or (now - rec.stateTime) > 65 then
                    MCPD_POLICE.RestoreCivilianAI(civ)
                    civ.MCPD_CivAssistBusy = nil
                    if IsValid(ply) and ply.MCPD_CivAssistActive == reqId then
                        ply.MCPD_CivAssistActive = nil
                        SendWaypoint(ply, false)
                    end
                    ActiveAssists[reqId] = nil
                else
                    MCPD_POLICE.SuppressCivilianAI(civ)
                    local tPos     = GetTargetPos(rec)
                    local civToTgt = civ:GetPos():Distance(tPos)
                    local plyToCiv = ply:GetPos():Distance(civ:GetPos())
                    local plyToTgt = ply:GetPos():Distance(tPos)

                    -- FAKE-REPORT TRAP SPRINGS ONLY ONCE ACTUALLY IN THE SECLUDED ALLEYWAY!
                    if (rec.kind == "trap_rob" or rec.kind == "trap_shoot") and ((civToTgt <= 195 and plyToCiv <= 290) or (now - rec.stateTime > 42 and plyToCiv <= 260 and civToTgt <= 290)) then
                        SendWaypoint(ply, false)
                        FacePos(civ, ply:GetPos())

                        if rec.kind == "trap_shoot" then
                            -- Cold-blooded setup: zero warning — silently whips out .357 Revolver & opens fire!
                            BeginRobberyShootout(rec, nil, true)
                        else
                            -- Armed Robbery Standoff: pulls .357 Revolver, aims at you, yells for $250!
                            rec.state        = "robbery_standoff"
                            rec.stateTime    = now
                            rec.standoffEnds = now + 7.5
                            ArmCriminalWeapon(civ, ply, "weapon_357", false, "Dispatch: Armed suspect holding an officer at gunpoint!")

                            local voDir = IsFemaleCitizen(civ) and "vo/npc/female01/" or "vo/npc/male01/"
                            civ:EmitSound(voDir .. "getdown02.wav", 86, 98)

                            if MCPD_POLICE.SendRedChat then
                                MCPD_POLICE.SendRedChat(ply, "[Armed Mugger] Nobody's around to back you up, cop! Empty your pockets — give me $" .. ROBBERY_DEMAND_AMT .. " NOW!! (3★ WANTED — LETHAL FORCE AUTHORIZED)")
                            end

                            net.Start("MCPD_CivRobbery_Open")
                                net.WriteUInt(reqId, 16)
                                net.WriteUInt(ROBBERY_DEMAND_AMT, 16)
                                net.WriteUInt(7, 8)
                            net.Send(ply)
                        end

                    elseif rec.kind ~= "trap_rob" and rec.kind ~= "trap_shoot" and ((civToTgt <= 250 and plyToTgt <= 480) or plyToTgt <= 220) then
                        -- REAL REPORT ARRIVAL! Point it out & immediately re-enable fear AI and run away!
                        FacePos(civ, tPos)
                        local isFem = IsFemaleCitizen(civ)
                        local voDir = isFem and "vo/npc/female01/" or "vo/npc/male01/"
                        civ:EmitSound(voDir .. "overthere01.wav", 82, 102)

                        if MCPD_POLICE.SendDispatchChat then
                            MCPD_POLICE.SendDispatchChat(ply, "[Citizen] ", "Right over there, Officer!! That's it — I'm getting out of here, stay safe!", true)
                        end

                        SendWaypoint(ply, true, tPos + Vector(0, 0, 42), rec.targetEnt, "REPORTED: " .. string.upper(rec.kind), true)
                        local plyRef = ply
                        timer.Simple(10.0, function()
                            if IsValid(plyRef) and not plyRef.MCPD_CivAssistActive then
                                SendWaypoint(plyRef, false)
                            end
                        end)

                        if IsValid(rec.targetEnt) then
                            rec.targetEnt.MCPD_CivAssistDone = true
                            if rec.kind == "suspect" and MCPD_POLICE.ForceNPCStars and (rec.targetEnt:GetNWInt("MCPD_WantedStars", 0) < 2) then
                                MCPD_POLICE.ForceNPCStars(rec.targetEnt, 2, "Citizen pointed out suspect to MCPD!", true)
                            end
                        end

                        ply.MCPD_CivAssistActive = nil
                        ply.MCPD_NextCivAssistAt = now + 14.0

                        rec.state     = "fleeing"
                        rec.stateTime = now
                        timer.Simple(0.85, function()
                            if IsValid(civ) and civ:Health() > 0 then
                                civ:EmitSound(voDir .. "runforyourlife01.wav", 78, 102)
                                MakeCivilianFleeFrom(civ, tPos)
                            end
                        end)

                    else
                        -- Wait-for-player with WIDE hysteresis (stop > 520u, resume <= 320u) so a
                        -- sprinting citizen never flip-flops stop/spin/run around a single threshold.
                        -- Never stop short when already right next to the destination.
                        if rec.waitingForPly then
                            if plyToCiv <= 320 then
                                rec.waitingForPly = false
                                -- Fresh stuck timer & issue state so the pause never reads as "stuck"
                                rec._lastMoveTime   = now
                                rec._lastCheckPos   = civ:GetPos()
                                rec._lastIssuedGoal = nil
                                rec._lastIssueTime  = nil
                                rec._lastNavGoal    = nil
                                rec._hopGoal, rec._hopUntil = nil, nil
                                rec._wp, rec._wpUntil       = nil, nil
                            end
                        elseif plyToCiv > 520 and civToTgt > 240 then
                            rec.waitingForPly = true
                            civ:StopMoving()
                        end

                        if rec.waitingForPly then
                            FacePosSmooth(civ, ply:GetPos(), 40)
                            if not (civ.IsCurrentSchedule and civ:IsCurrentSchedule(SCHED_IDLE_STAND)) then
                                civ:SetSchedule(SCHED_IDLE_STAND)
                            end
                            if now >= (rec.nextNag or 0) then
                                rec.nextNag = now + 5.5
                                local vo = IsFemaleCitizen(civ) and "vo/npc/female01/hurryup01.wav" or "vo/npc/male01/hurryup01.wav"
                                civ:EmitSound(vo, 76, 100)
                            end
                        else
                            -- Trap lures step through their verified "around the corner" via-point first
                            if rec.viaPos and not rec.viaReached then
                                local vd = rec.viaPos - civ:GetPos()
                                vd.z = 0
                                if vd:LengthSqr() <= (90 * 90) then
                                    rec.viaReached = true
                                end
                            end
                            if rec.viaPos and not rec.viaReached then
                                MCPD_POLICE.DriveCivilianToPos(civ, rec.viaPos, rec, 0)
                            else
                                MCPD_POLICE.DriveCivilianToPos(civ, tPos, rec, 42)
                            end
                        end
                    end
                end

            elseif rec.state == "robbery_standoff" then
                if not plyOk then
                    CloseClientCivPopups(ply, reqId)
                    civ.MCPD_CivAssistBusy = nil
                    if IsValid(ply) and ply.MCPD_CivAssistActive == reqId then ply.MCPD_CivAssistActive = nil end
                    ActiveAssists[reqId] = nil
                elseif now >= (rec.standoffEnds or 0) then
                    BeginRobberyShootout(rec, "[Armed Mugger] Too slow, cop — I warned you!! (LETHAL FORCE AUTHORIZED)")
                else
                    FacePos(civ, ply:GetPos())
                    civ:SetSchedule(SCHED_IDLE_STAND)
                end

            elseif rec.state == "seeking_other_cop" then
                local otherCop = rec.otherCop
                if not IsValid(otherCop) or otherCop:Health() <= 0 or (now - rec.stateTime) > 22 then
                    rec.state     = "fleeing"
                    rec.stateTime = now
                    MakeCivilianFleeFrom(civ, GetTargetPos(rec))
                else
                    MCPD_POLICE.SuppressCivilianAI(civ)
                    local d = civ:GetPos():Distance(otherCop:GetPos())
                    if d <= 165 then
                        local vo = IsFemaleCitizen(civ) and "vo/npc/female01/civilprotection01.wav" or "vo/npc/male01/civilprotection01.wav"
                        civ:EmitSound(vo, 78, 100)
                        otherCop:EmitSound("npc/metropolice/vo/copy.wav", 78, 100)

                        local tPos = GetTargetPos(rec)
                        if rec.kind == "body" and rec.bodyRec and IsValid(rec.bodyRec.ragdoll) then
                            rec.bodyRec.officer     = otherCop
                            rec.bodyRec.reportedPos = tPos
                            rec.bodyRec.state       = "mcpd_enroute"
                            rec.bodyRec.stateTime   = now
                            otherCop.TBMG_InvestigatingBody = true
                            otherCop:SetLastPosition(tPos)
                            otherCop:SetSchedule(SCHED_FORCED_GO_RUN)
                        else
                            if IsValid(rec.targetEnt) and rec.targetEnt:IsNPC() and MCPD_POLICE.ForceNPCStars then
                                MCPD_POLICE.ForceNPCStars(rec.targetEnt, math.max(2, rec.targetEnt:GetNWInt("MCPD_WantedStars", 0)), nil, true)
                            end
                            otherCop:SetLastPosition(tPos)
                            otherCop:SetSchedule(SCHED_FORCED_GO_RUN)
                        end

                        rec.state     = "fleeing"
                        rec.stateTime = now
                        MakeCivilianFleeFrom(civ, tPos)
                    else
                        MCPD_POLICE.DriveCivilianToPos(civ, otherCop:GetPos(), rec, 58)
                    end
                end

            elseif rec.state == "fleeing" then
                if (now - rec.stateTime) > 6.5 then
                    MCPD_POLICE.RestoreCivilianAI(civ)
                    civ.MCPD_CivAssistBusy = nil
                    ActiveAssists[reqId]   = nil
                end
            end
        end
    end

    -- 2. Discover nearby civilians spotting real threats/bodies OR launching traps/ambushes/bribes (every 1.8s)
    if now < nextScanTick then return end
    nextScanTick = now + 1.8

    local assistOn = IsAssistEnabled()
    local trapsOn  = IsTrapsEnabled()
    if not assistOn and not trapsOn then return end

    for _, ply in ipairs(player.GetAll()) do
        if IsValid(ply) and ply:Alive() and not ply:IsBot()
           and MCPD_POLICE.IsPlayerOnDuty and MCPD_POLICE.IsPlayerOnDuty(ply) then
            local pPos      = ply:GetPos()
            local triggered = false
            local eligible  = {}

            for _, ent in ipairs(ents.FindInSphere(pPos, 1150)) do
                if IsEligibleCivilian(ent) then
                    eligible[#eligible + 1] = ent
                end
            end

            -- 2A. Priority 1: Real spotted bodies / criminals / hostile creatures
            if assistOn and not ply.MCPD_CivAssistActive and now >= (ply.MCPD_NextCivAssistAt or 0) then
                for _, civ in ipairs(eligible) do
                    local kind, tEnt, tPos, bRec, desc = FindNearbySpottedIncident(civ)
                    if kind then
                        if MCPD_POLICE.TriggerCivilianAssistRequest(civ, ply, kind, tEnt, tPos, bRec, desc) then
                            triggered = true
                            break
                        end
                    end
                end
            end

            -- 2B. Priority 2: Random Street Ambush / Fake-Report Trap / Corrupt Bribe Offer!
            if (not triggered) and trapsOn and #eligible > 0 and now >= (ply.MCPD_NextCivTrapAt or 0) then
                -- Wait at least 18s after joining duty before first surprise trap so it feels organic
                if not ply.MCPD_NextCivTrapAt then
                    ply.MCPD_NextCivTrapAt = now + math.Rand(14.0, 24.0)
                else
                    local roll = math.random()
                    if roll < 0.24 then
                        local cand = eligible[math.random(#eligible)]
                        local dist = cand:GetPos():Distance(pPos)
                        local subRoll = math.random()

                        if subRoll < 0.30 and dist >= 190 and dist <= 640 and cand:Visible(ply) then
                            -- RANDOM STREET AMBUSH: Civilian suddenly pulls a gun & opens fire on the officer!
                            TriggerRandomStreetAmbush(cand, ply)

                        elseif assistOn and not ply.MCPD_CivAssistActive and now >= (ply.MCPD_NextCivAssistAt or 0) then
                            if subRoll < 0.72 then
                                -- FAKE REPORT LURE: 55% Armed Robbery ($250), 45% Cold-Blooded Shootout!
                                local trapKind = (math.random() < 0.55) and "trap_rob" or "trap_shoot"
                                ply.MCPD_NextCivTrapAt = now + math.Rand(35.0, 55.0)
                                MCPD_POLICE.TriggerCivilianAssistRequest(cand, ply, trapKind, NULL, pPos, nil, nil)
                            else
                                -- CORRUPT BRIBE: Offer $500 to file a fake 3★ report on another civilian!
                                local frameTarget = nil
                                for _, other in ipairs(eligible) do
                                    if other ~= cand then
                                        frameTarget = other
                                        break
                                    end
                                end
                                if IsValid(frameTarget) then
                                    ply.MCPD_NextCivTrapAt = now + math.Rand(35.0, 55.0)
                                    MCPD_POLICE.TriggerCivilianAssistRequest(cand, ply, "bribe", frameTarget, frameTarget:GetPos(), nil, nil)
                                end
                            end
                        end
                    end
                end
            end
        end
    end
end)
