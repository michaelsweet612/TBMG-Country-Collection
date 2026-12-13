--[[===========================================================================
    TBMG Emergency Services — Server AI & Dispatch Manager
    ---------------------------------------------------------------------------
    Implements:
      1. Movable Server Ragdolls when humanoid NPCs die (tbmg_ems_enabled = 1)
      2. Realistic Witness -> MCPD -> EMS Body Dispatch Chain:
         • Civilian witnesses dead body -> sprints to tell nearest MCPD Officer
           (or MCPD Officer discovers body directly)
         • MCPD Officer sprints to reported coordinates and inspects for ~1.8s
         • If player moved (>220u), hid out of LOS, or deleted the body before
           MCPD inspects -> Officer calls "All clear" and stands down (NO EMS!)
         • If body is still unmoved & visible -> MCPD radios in EMS Ambulance
         • EMS Ambulance drives in via Autopilot, deploys 2 Paramedics, treats
           and bags/clears the body, re-boards, and drives away cleanly!
      3. Firefighters & Fire Truck Auto-Dispatch:
         • Monitors active fires (env_fire, entityflame, burning entities)
         • Auto-dispatches Fire Truck via Autopilot when fire persists > 2.2s
         • Deploys 2 fireproof Firefighters who spray water until flames are
           extinguished, then re-board and depart cleanly!
===========================================================================--]]

if not SERVER then return end

TBMG_EMERGENCY = TBMG_EMERGENCY or {}

local HUMANOID_CLASSES = {
    npc_citizen     = true,
    npc_metropolice = true,
    npc_combine_s   = true,
    npc_alyx        = true,
    npc_barney      = true,
    npc_kleiner     = true,
    npc_mossman     = true,
    npc_eli         = true,
    npc_monk        = true,
    npc_breen       = true,
    npc_gman        = true,
}

local DeadBodies      = {} -- Array of tracked dead body records
local FireSightings   = {} -- [entIndex] = firstSeenTime
local ActiveMedics    = {} -- Array of living EMS paramedic NPCs
local ActiveFiremen   = {} -- Array of living Firefighter NPCs
local ActiveSurvivors = {} -- Array of revived civilians resting / boarding ambulance
local ActiveCoroners  = {} -- Array of living MCPD Coroner Officer NPCs

local KNEEL_SEQS = { "crouch_idleD", "crouch_idled", "crouch_idleC", "crouch_idle", "crouchidle", "Heal", "heal", "Cower" }
local SIT_SEQS   = { "Sit_Ground", "sit_ground", "d1_t01_BreakRoom_Sit01_Idle", "crouch_idleD", "crouch_idleC", "crouch_idle" }

local EMS_SCENE_RADIUS     = 1200
local CORONER_SCENE_RADIUS = 1250
local MAX_BODIES_PER_VISIT = 12

local function IsEMSEnabled()
    local cv = GetConVar("tbmg_ems_enabled")
    return not cv or cv:GetBool()
end

local function GetEMSReviveChance()
    local cv = GetConVar("tbmg_ems_revive_chance")
    return cv and math.Clamp(cv:GetFloat(), 0, 1) or 0.18
end

local function IsCoronerEnabled()
    local cv = GetConVar("tbmg_coroner_enabled")
    return not cv or cv:GetBool()
end

local function GetMaxCoronerVans()
    local cv = GetConVar("tbmg_coroner_max_vans")
    return cv and math.Clamp(cv:GetInt(), 0, 6) or 2
end

local function FacePosition(npc, targetPos)
    if not IsValid(npc) or not targetPos then return end
    local d = targetPos - npc:GetPos()
    d.z = 0
    if d:LengthSqr() > 4 then
        npc:SetAngles(Angle(0, d:Angle().y, 0))
    end
end

local function StartScriptedPose(npc, seqNames)
    if not IsValid(npc) then return false end
    local chosen = -1
    for _, name in ipairs(seqNames) do
        local idx = npc:LookupSequence(name)
        if idx and idx >= 0 then
            chosen = idx
            break
        end
    end
    npc:ClearGoal()
    npc:SetSchedule(SCHED_IDLE_STAND)
    if chosen >= 0 then
        npc:SetNPCState(NPC_STATE_SCRIPT)
        npc:ResetSequence(chosen)
        npc:SetCycle(0)
        npc:SetPlaybackRate(1.0)
        npc.TBMG_ScriptedSeq = chosen
        return true
    else
        npc:SetSchedule(SCHED_COWER)
        npc.TBMG_ScriptedSeq = nil
        return false
    end
end

local function MaintainScriptedPose(npc)
    if not IsValid(npc) then return end
    local seq = npc.TBMG_ScriptedSeq
    if seq and seq >= 0 then
        if npc:GetNPCState() ~= NPC_STATE_SCRIPT then
            npc:SetNPCState(NPC_STATE_SCRIPT)
        end
        if npc:GetSequence() ~= seq then
            npc:ResetSequence(seq)
            npc:SetCycle(0)
        elseif npc:GetCycle() >= 0.96 then
            npc:SetCycle(0)
        end
        npc:SetPlaybackRate(1.0)
    end
end

local function StopScriptedPose(npc)
    if not IsValid(npc) then return end
    npc.TBMG_ScriptedSeq = nil
    if npc:GetNPCState() == NPC_STATE_SCRIPT then
        npc:SetNPCState(NPC_STATE_IDLE)
    end
    npc:SetSchedule(SCHED_IDLE_STAND)
end

local function FindNearestOfficerForCoroner(pos, preferredCop, maxDist)
    maxDist = maxDist or 2200
    if IsValid(preferredCop) and preferredCop:IsNPC() and preferredCop:Health() > 0
       and not preferredCop.IsCoronerOfficer and not preferredCop.IsDetective and preferredCop:GetPos():Distance(pos) <= maxDist then
        return preferredCop
    end
    local best, bestDist = nil, maxDist
    for _, ent in ipairs(ents.GetAll()) do
        if IsValid(ent) and ent:IsNPC() and ent:Health() > 0 and not ent.IsCoronerOfficer and not ent.IsDetective then
            if ent.IsMCPDUnit then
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

local function IsCompatibleCitizenModel(mdl)
    if not mdl or mdl == "" then return false end
    local low = string.lower(mdl)
    return string.find(low, "humans/", 1, true) ~= nil
        or string.find(low, "alyx", 1, true) ~= nil
        or string.find(low, "barney", 1, true) ~= nil
        or string.find(low, "kleiner", 1, true) ~= nil
        or string.find(low, "eli", 1, true) ~= nil
        or string.find(low, "mossman", 1, true) ~= nil
        or string.find(low, "monk", 1, true) ~= nil
end

local function IsFireDispatchEnabled()
    local cv = GetConVar("tbmg_fire_dispatch_enabled")
    return not cv or cv:GetBool()
end

local function GetMaxAmbulances()
    local cv = GetConVar("tbmg_ems_max_ambulances")
    return cv and math.Clamp(cv:GetInt(), 0, 6) or 2
end

local function GetMaxFireTrucks()
    local cv = GetConVar("tbmg_fire_max_trucks")
    return cv and math.Clamp(cv:GetInt(), 0, 6) or 2
end

local function GetRagdollKeepTime()
    local cv = GetConVar("tbmg_ems_keep_ragdoll_time")
    return cv and math.Clamp(cv:GetFloat(), 20, 300) or 120
end

-- Dispatch / Radio notifications ONLY go to On-Duty MCPD Officers OR Civilians with an ON `weapon_mcpd_scanner`!
-- Regular off-duty civilians without an active MCPD Scanner NEVER see MCPD dispatch chatter in chat.
local function NotifyNearbyPlayers(pos, radius, msg, voSound, codeMsg)
    if MCPD_POLICE and MCPD_POLICE.BroadcastPoliceRadio then
        MCPD_POLICE.BroadcastPoliceRadio(msg, codeMsg or msg, voSound or "", "")
        return
    end
    for _, ply in ipairs(player.GetAll()) do
        if IsValid(ply) and MCPD_POLICE and MCPD_POLICE.CanHearPoliceRadio and MCPD_POLICE.CanHearPoliceRadio(ply) then
            ply:ChatPrint(msg)
        end
    end
end

function TBMG_EMERGENCY.Announce(pos, msg)
    NotifyNearbyPlayers(pos, 1400, msg)
end

-- Helper: Make any emergency responder completely friendly to everyone (except fires!)
function TBMG_EMERGENCY.Face(npc, pos) FacePosition(npc, pos) end
function TBMG_EMERGENCY.Pose(npc) StartScriptedPose(npc, KNEEL_SEQS) end
function TBMG_EMERGENCY.KeepPose(npc) MaintainScriptedPose(npc) end
function TBMG_EMERGENCY.Unpose(npc) StopScriptedPose(npc) end

local function MakeEmergencyFriendly(npc)
    if not IsValid(npc) then return end
    for _, ply in ipairs(player.GetAll()) do
        if IsValid(ply) then
            npc:AddEntityRelationship(ply, D_LI, 99)
        end
    end
    for _, ent in ipairs(ents.GetAll()) do
        if IsValid(ent) and ent:IsNPC() and ent ~= npc then
            local cls = ent:GetClass()
            if cls == "npc_citizen" or cls == "npc_metropolice" or cls == "npc_combine_s"
               or ent.IsEMSParamedic or ent.IsFirefighter or ent.IsCoronerOfficer or ent.IsDetective or ent.IsMCPDUnit then
                npc:AddEntityRelationship(ent, D_LI, 95)
                ent:AddEntityRelationship(npc, D_LI, 95)
            end
        end
    end
end

function TBMG_EMERGENCY.Friendly(npc) MakeEmergencyFriendly(npc) end

local function SpawnRevivedSurvivor(rec, spawnPos)
    local isCop = (rec.victimClass == "npc_metropolice")
    local npc = ents.Create(isCop and "npc_metropolice" or "npc_citizen")
    if not IsValid(npc) then return NULL end

    npc:SetPos(spawnPos + Vector(0, 0, 8))
    npc:SetAngles(Angle(0, math.random(0, 359), 0))
    if isCop then
        npc:SetModel("models/police.mdl")
    elseif IsCompatibleCitizenModel(rec.victimModel) then
        npc:SetModel(rec.victimModel)
        if rec.victimSkin then npc:SetSkin(rec.victimSkin) end
    else
        local fallback = {
            "models/humans/group01/male_02.mdl",
            "models/humans/group01/male_07.mdl",
            "models/humans/group01/female_01.mdl",
            "models/humans/group01/female_04.mdl",
        }
        npc:SetModel(fallback[math.random(1, #fallback)])
    end
    if not isCop then
        npc:SetKeyValue("citizentype", "1")
    end
    npc:Spawn()
    npc:Activate()
    npc:SetHealth(65)
    npc:SetMaxHealth(100)
    npc.PrintName        = rec.victimName or "Revived Civilian"
    npc.IsRevivedPatient = true
    npc:SetNWString("PrintName", npc.PrintName)
    MakeEmergencyFriendly(npc)
    return npc
end

-- Find a clear road/ground position at ring distance [minDist, maxDist] from targetPos
local function FindEmergencyVehicleSpawn(targetPos, minDist, maxDist)
    minDist = minDist or 850
    maxDist = maxDist or 1850
    local bestPos, bestAng, bestScore = nil, Angle(0, 0, 0), -99999

    for attempt = 1, 28 do
        local angDeg = math.Rand(0, 360)
        local rad    = math.rad(angDeg)
        local dist   = math.Rand(minDist, maxDist)
        local cand   = targetPos + Vector(math.cos(rad) * dist, math.sin(rad) * dist, 140)

        local trDown = util.TraceLine({
            start  = cand,
            endpos = cand - Vector(0, 0, 420),
            mask   = MASK_SOLID_BRUSHONLY,
        })
        if trDown.Hit and not trDown.StartSolid and trDown.HitNormal.z >= 0.85 then
            local ground = trDown.HitPos + Vector(0, 0, 12)
            local hull = util.TraceHull({
                start  = ground + Vector(0, 0, 8),
                endpos = ground + Vector(0, 0, 16),
                mins   = Vector(-64, -64, 0),
                maxs   = Vector(64, 64, 110),
                mask   = MASK_SOLID,
            })
            if not hull.Hit and not hull.StartSolid then
                -- Check sky clearance (prefer open road outdoors)
                local trSky = util.TraceLine({
                    start  = ground + Vector(0, 0, 40),
                    endpos = ground + Vector(0, 0, 320),
                    mask   = MASK_SOLID_BRUSHONLY,
                })
                local score = trSky.HitSky and 40 or (not trSky.Hit and 25 or -20)
                if TBMG_AUTOPILOT and TBMG_AUTOPILOT.ClassifyGround then
                    local kind = TBMG_AUTOPILOT.ClassifyGround(trDown)
                    if kind == "road" then score = score + 50
                    elseif kind == "sidewalk" then score = score - 25 end
                end
                if score > bestScore then
                    bestScore = score
                    bestPos   = ground
                    local toTgt = (targetPos - ground)
                    toTgt.z = 0
                    -- models/buggy.mdl nose is +Y -> yaw = toTgt:Angle().y - 90
                    bestAng = Angle(0, toTgt:Angle().y - 90, 0)
                end
            end
        end
    end

    if bestPos then return bestPos, bestAng end
    return targetPos + Vector(420, 0, 24), Angle(0, 90, 0)
end

-- ============================================================================
-- 1. SERVER RAGDOLLS & DEAD BODY REGISTRATION
-- ============================================================================

-- Bodies follow GMod's own "Keep Corpses" tickbox (ai_serverragdolls). The mod never forces them.
function TBMG_KeepCorpses()
    local cv = GetConVar("ai_serverragdolls")
    return cv ~= nil and cv:GetBool()
end

-- For the bodies the mod makes itself: they stay with Keep Corpses on, and clear away with it off
function TBMG_CleanupCorpse(rag)
    if not TBMG_KeepCorpses() then SafeRemoveEntityDelayed(rag, 10) end
end

function TBMG_EMERGENCY.ComputeCurbsideParkPos(bodyPos, approachPos, ignoreVeh)
    if not bodyPos then return approachPos or Vector(0, 0, 0) end
    local toVeh = (approachPos and (approachPos - bodyPos)) or Vector(1, 0, 0)
    toVeh.z = 0
    if toVeh:LengthSqr() < 16 then toVeh = Vector(1, 0, 0) else toVeh:Normalize() end
    local side = Vector(-toVeh.y, toVeh.x, 0)

    -- Prefer stopping cleanly BESIDE & slightly ahead of the body (~240-285u away) so we NEVER drive over it!
    local candidates = {
        toVeh * 195 + side * 190,
        toVeh * 195 - side * 190,
        toVeh * 265,
        side * 255,
        -side * 255,
        toVeh * 150 + side * 240,
        toVeh * 150 - side * 240,
    }
    local filterTbl = IsValid(ignoreVeh) and { ignoreVeh } or {}
    for _, off in ipairs(candidates) do
        local probe = bodyPos + off + Vector(0, 0, 100)
        local gTr = util.TraceLine({
            start  = probe,
            endpos = probe - Vector(0, 0, 260),
            filter = filterTbl,
            mask   = MASK_SOLID_BRUSHONLY,
        })
        if gTr.Hit and not gTr.StartSolid and gTr.HitNormal.z >= 0.80 then
            local pt = gTr.HitPos + Vector(0, 0, 18)
            local hTr = util.TraceHull({
                start  = pt,
                endpos = pt + Vector(0, 0, 68),
                mins   = Vector(-48, -48, 0),
                maxs   = Vector( 48,  48, 16),
                filter = filterTbl,
                mask   = MASK_SOLID_BRUSHONLY,
            })
            if not hTr.Hit and not hTr.StartSolid then
                return pt
            end
        end
    end
    return bodyPos + toVeh * 265
end

function TBMG_EMERGENCY.NudgeBodyClearOfVehicle(rag, veh)
    if not IsValid(rag) or not IsValid(veh) then return end
    local vPos = veh:GetPos()
    local rPos = rag:GetPos()
    if vPos:Distance(rPos) > 135 then return end
    local _, carRight = TBMG_TRAFFIC and TBMG_TRAFFIC.GetJeepAxes(veh) or Vector(0, 1, 0), veh:GetForward()
    local safeSide = vPos + carRight * 130 + Vector(0, 0, 18)
    for i = 0, rag:GetPhysicsObjectCount() - 1 do
        local p = rag:GetPhysicsObjectNum(i)
        if IsValid(p) then
            p:SetPos(safeSide + Vector(math.Rand(-10, 10), math.Rand(-10, 10), 0))
            p:SetVelocity(Vector(0, 0, 0))
            p:Wake()
        end
    end
end

function TBMG_EMERGENCY.RegisterDeadBody(ragdoll, deathPos, victimName, victimModel, victimSkin, victimClass)
    if not IsValid(ragdoll) then return nil end
    if ragdoll.TBMG_BodyRegistered then return nil end
    ragdoll.TBMG_BodyRegistered = true
    ragdoll.IsTBMGDeadBody      = true

    -- Keep ragdoll count bounded so performance stays silky smooth
    while #DeadBodies >= 18 do
        local oldest = table.remove(DeadBodies, 1)
        if oldest and IsValid(oldest.ragdoll) and not TBMG_KeepCorpses() then
            oldest.ragdoll:Remove()
        end
    end

    local pos = deathPos or ragdoll:GetPos()
    local rec = {
        ragdoll       = ragdoll,
        deathPos      = pos,
        reportedPos   = pos,
        victimName    = victimName or "Citizen",
        victimModel   = victimModel or ragdoll:GetModel(),
        victimSkin    = victimSkin or ragdoll:GetSkin() or 0,
        victimClass   = victimClass or "npc_citizen",
        createdAt     = CurTime(),
        state         = "unreported",
        stateTime     = CurTime(),
        nextSpotTime  = CurTime() + 1.4,
        witness       = NULL,
        officer       = NULL,
        ambulance     = NULL,
        coronerVan    = NULL,
        survivor      = NULL,
        triageDone    = false,
        coronerCalled = false,
        inspectEnd    = 0,
    }
    ragdoll.TBMG_BodyRecord = rec
    table.insert(DeadBodies, rec)
    return rec
end

hook.Add("CreateEntityRagdoll", "TBMG_EMS_TrackDeadBody", function(owner, ragdoll)
    if not IsEMSEnabled() then return end
    if not IsValid(owner) or not IsValid(ragdoll) then return end
    if not HUMANOID_CLASSES[owner:GetClass()] then return end
    if owner.IsEMSParamedic or owner.IsFirefighter or owner.IsCoronerOfficer then return end

    local name = owner.PrintName or owner:GetNWString("PrintName", "Citizen")
    TBMG_EMERGENCY.RegisterDeadBody(ragdoll, ragdoll:GetPos(), name, owner:GetModel(), owner:GetSkin(), owner:GetClass())
end)

--- A dead body that can be looked at or taken away: the medics are finished with it, or none are coming
function TBMG_EMERGENCY.CanCollect(b)
    if not b or not IsValid(b.ragdoll) or b.state == "resolved" or b.state == "revived"
       or b.state == "awaiting_transport" then return false end
    if b.state == "waiting_coroner" or b.state == "coroner_dispatched" or b.triageDone then return true end
    if b.state == "ems_dispatched" or (IsValid(b.claimedByMedic) and b.claimedByMedic:Health() > 0) then return false end
    return not (TBMG_EMERGENCY.FindNearbyActiveAmbulance and IsValid(TBMG_EMERGENCY.FindNearbyActiveAmbulance(b.ragdoll:GetPos(), 1050)))
end

--- Bodies still lying here that had dropped off the list go back on it
function TBMG_EMERGENCY.SweepScene(pos, radius)
    for _, ent in ipairs(ents.FindInSphere(pos, radius)) do
        local rec = ent.TBMG_BodyRecord
        if rec and rec.state ~= "resolved" and rec.state ~= "revived" and not table.HasValue(DeadBodies, rec) then
            rec.createdAt = CurTime()
            table.insert(DeadBodies, rec)
        end
    end
end

-- ============================================================================
-- 2. SPAWNERS: PARAMEDIC, AMBULANCE, CORONER VAN & OFFICER, FIREFIGHTER, FIRE TRUCK
-- ============================================================================

function TBMG_EMERGENCY.SpawnParamedic(pos, ang, homeAmbulance, bodyRec, isLead)
    local npc = ents.Create("npc_citizen")
    if not IsValid(npc) then return NULL end

    local mdls = TBMG_EMERGENCY.MedicModels or { "models/humans/group03m/male_07.mdl" }
    npc:SetPos(pos)
    npc:SetAngles(ang or Angle(0, 0, 0))
    npc:SetModel(mdls[math.random(1, #mdls)])
    npc:SetKeyValue("citizentype", "3")
    npc:Spawn()
    npc:Activate()
    npc:SetHealth(120)
    npc:SetMaxHealth(120)
    npc:SetUseType(SIMPLE_USE)

    npc.IsEMSParamedic = true
    npc.IsLeadMedic    = (isLead ~= false)
    npc.IsTBMGManaged  = true
    npc.PrintName      = "EMS Paramedic"
    npc.HomeAmbulance  = homeAmbulance or NULL
    npc.AssignedBody   = bodyRec
    npc.MedicState     = bodyRec and "goto_body" or "idle"
    npc.TreatStart     = 0
    npc.StateStart     = CurTime()
    npc.SpawnTime      = CurTime()
    npc.LastHealPly    = 0
    npc:SetNWString("PrintName", "EMS Paramedic")
    npc:SetNWBool("TBMG_IsEMSParamedic", true)

    MakeEmergencyFriendly(npc)
    table.insert(ActiveMedics, npc)
    return npc
end

function TBMG_EMERGENCY.SpawnCoronerOfficer(pos, ang, homeVan, bodyRec)
    local npc = ents.Create("npc_metropolice")
    if not IsValid(npc) then return NULL end

    npc:SetPos(pos)
    npc:SetAngles(ang or Angle(0, 0, 0))
    npc:SetModel("models/police.mdl")
    npc:Spawn()
    npc:Activate()
    npc:SetHealth(120)
    npc:SetMaxHealth(120)

    npc.IsCoronerOfficer = true
    npc.IsTBMGManaged    = true
    npc.PrintName        = "MCPD Coroner Officer"
    npc.HomeCoronerVan   = homeVan or NULL
    npc.AssignedBody     = bodyRec
    npc.CoronerState     = bodyRec and "goto_body" or "idle"
    npc.StateStart       = CurTime()
    npc.SpawnTime        = CurTime()
    npc.DragPhysIdx      = 0
    npc.DragStartPos     = nil
    npc:SetNWString("PrintName", "MCPD Coroner Officer")
    npc:SetNWBool("TBMG_IsCoronerOfficer", true)

    MakeEmergencyFriendly(npc)
    table.insert(ActiveCoroners, npc)
    return npc
end

function TBMG_EMERGENCY.SpawnCoronerVan(pos, ang, bodyRec, isAuto)
    local van = ents.Create("ent_tbmg_coroner_van")
    if not IsValid(van) then return NULL end
    van:SetPos(pos)
    van:SetAngles(ang or Angle(0, 0, 0))
    van:Spawn()
    van:Activate()
    if bodyRec then
        van:AssignBodyCall(bodyRec, isAuto)
    end
    return van
end

local function ClearBodyWitnessAndOfficer(bodyRec)
    if not bodyRec then return end
    if IsValid(bodyRec.witness) then
        bodyRec.witness.TBMG_RunningToReportBody = nil
        if MCPD_POLICE and MCPD_POLICE.RestoreCivilianAI then
            MCPD_POLICE.RestoreCivilianAI(bodyRec.witness)
        end
    end
    bodyRec.witness = NULL
    if IsValid(bodyRec.officer) and bodyRec.officer:IsNPC() then
        bodyRec.officer.TBMG_InvestigatingBody = nil
    end
end

function TBMG_EMERGENCY.Bodies() return DeadBodies end
TBMG_EMERGENCY.ClearReport      = ClearBodyWitnessAndOfficer
TBMG_EMERGENCY.FindVehicleSpawn = FindEmergencyVehicleSpawn

--- Nobody came to collect them: they get up and walk it off
function TBMG_EMERGENCY.PatientGetsUp(rec)
    if not IsValid(rec.ragdoll) then
        rec.state = "resolved"
        return
    end
    local survivor = SpawnRevivedSurvivor(rec, rec.ragdoll:GetPos())
    rec.ragdoll:Remove()
    rec.state, rec.survivor = "revived", survivor
end

function TBMG_EMERGENCY.FindNearbyActiveAmbulance(pos, maxDist)
    if not pos then return NULL end
    maxDist = maxDist or EMS_SCENE_RADIUS
    local best, bestDist = NULL, maxDist
    for _, ent in ipairs(ents.FindByClass("ent_tbmg_ambulance")) do
        if IsValid(ent) and not ent.IsDestroyed and not ent.BailedOut and not IsValid(ent.StretcherJob)
           and not ent.PickupRec
           and (ent.DispatchState == "enroute" or ent.DispatchState == "on_scene")
           and (ent.HandledBodiesCount or 0) < MAX_BODIES_PER_VISIT then
            local d = ent:GetPos():Distance(pos)
            if ent.DispatchPos then
                d = math.min(d, ent.DispatchPos:Distance(pos))
            end
            if d <= bestDist then
                bestDist = d
                best = ent
            end
        end
    end
    return best
end

function TBMG_EMERGENCY.FindNearbyActiveCoronerVan(pos, maxDist)
    if not pos then return NULL end
    maxDist = maxDist or CORONER_SCENE_RADIUS
    local best, bestDist = NULL, maxDist
    for _, ent in ipairs(ents.FindByClass("ent_tbmg_coroner_van")) do
        if IsValid(ent) and not ent.IsDestroyed and not ent.BailedOut
           and (ent.DispatchState == "enroute" or ent.DispatchState == "on_scene")
           and (ent.LoadedCount or 0) < MAX_BODIES_PER_VISIT then
            local d = ent:GetPos():Distance(pos)
            if ent.DispatchPos then
                d = math.min(d, ent.DispatchPos:Distance(pos))
            end
            if d <= bestDist then
                bestDist = d
                best = ent
            end
        end
    end
    return best
end

function TBMG_EMERGENCY.FindNextBodyForMedic(anchorPos, medic, excludeRec, maxDist)
    if not anchorPos then return nil end
    maxDist = maxDist or EMS_SCENE_RADIUS
    local best, bestDist = nil, maxDist
    for _, b in ipairs(DeadBodies) do
        if b ~= excludeRec and IsValid(b.ragdoll) and not b.triageDone
           and b.state ~= "resolved" and b.state ~= "revived"
           and b.state ~= "waiting_coroner" and b.state ~= "coroner_dispatched" then
            local claimedByOther = IsValid(b.claimedByMedic) and b.claimedByMedic:Health() > 0 and b.claimedByMedic ~= medic
            if not claimedByOther then
                local d = b.ragdoll:GetPos():Distance(anchorPos)
                if d <= bestDist then
                    bestDist = d
                    best = b
                end
            end
        end
    end
    return best
end

function TBMG_EMERGENCY.BindBodyToMedic(medic, bodyRec)
    if not IsValid(medic) or not bodyRec then return end
    ClearBodyWitnessAndOfficer(bodyRec)
    bodyRec.claimedByMedic = medic
    bodyRec.state          = "ems_dispatched"
    bodyRec.stateTime      = CurTime()
    if IsValid(medic.HomeAmbulance) and not medic.HomeAmbulance.IsDestroyed and not medic.HomeAmbulance.BailedOut then
        bodyRec.ambulance = medic.HomeAmbulance
        if medic.HomeAmbulance.AddSceneBody then
            medic.HomeAmbulance:AddSceneBody(bodyRec)
        end
    end
    medic.AssignedBody       = bodyRec
    medic.IsLeadMedic        = true
    medic.MedicState         = "goto_body"
    medic.TreatStart         = 0
    medic.StateStart         = CurTime()
    medic._MidTreatSoundDone = false
end

function TBMG_EMERGENCY.ClaimNextBodyForMedic(medic, excludeRec)
    if not IsValid(medic) or medic:Health() <= 0 then return nil end
    local amb = medic.HomeAmbulance
    local ambOk = IsValid(amb) and not amb.IsDestroyed and not amb.BailedOut
    if ambOk and (amb.HandledBodiesCount or 0) >= MAX_BODIES_PER_VISIT then return nil end
    if (not ambOk) and (medic.HandledBodiesCount or 0) >= MAX_BODIES_PER_VISIT then return nil end

    local anchor = ambOk and amb:GetPos() or medic:GetPos()
    local nextRec = TBMG_EMERGENCY.FindNextBodyForMedic(anchor, medic, excludeRec, EMS_SCENE_RADIUS)
    if not nextRec then return nil end
    TBMG_EMERGENCY.BindBodyToMedic(medic, nextRec)
    return nextRec
end

function TBMG_EMERGENCY.FindNextBodyForCoroner(anchorPos, officer, excludeRec, maxDist)
    if not anchorPos then return nil end
    maxDist = maxDist or CORONER_SCENE_RADIUS
    local hasVan = IsValid(officer) and IsValid(officer.HomeCoronerVan)
    if TBMG_EMERGENCY.SweepScene then TBMG_EMERGENCY.SweepScene(anchorPos, maxDist) end
    local best, bestDist = nil, maxDist
    for _, b in ipairs(DeadBodies) do
        if b ~= excludeRec and IsValid(b.ragdoll)
           and b.state ~= "resolved" and b.state ~= "revived" and b.state ~= "awaiting_transport" then
            local validState = (not hasVan) or TBMG_EMERGENCY.CanCollect(b)
            if TBMG_DETECTIVE and TBMG_DETECTIVE.IsWorking and TBMG_DETECTIVE.IsWorking(b) then validState = false end
            local claimedByOther = IsValid(b.claimedByCoroner) and b.claimedByCoroner:Health() > 0 and b.claimedByCoroner ~= officer
            if validState and not claimedByOther then
                local d = b.ragdoll:GetPos():Distance(anchorPos)
                if d <= bestDist then
                    bestDist = d
                    best = b
                end
            end
        end
    end
    return best
end

function TBMG_EMERGENCY.BindBodyToCoroner(officer, bodyRec)
    if not IsValid(officer) or not bodyRec then return end
    if bodyRec.state ~= "waiting_coroner" and bodyRec.state ~= "coroner_dispatched" and TBMG_EMERGENCY.ClearReport then
        TBMG_EMERGENCY.ClearReport(bodyRec)
    end
    bodyRec.claimedByCoroner = officer
    bodyRec.coronerCalled    = true
    bodyRec.state            = "coroner_dispatched"
    bodyRec.stateTime        = CurTime()
    if IsValid(officer.HomeCoronerVan) and not officer.HomeCoronerVan.IsDestroyed and not officer.HomeCoronerVan.BailedOut then
        bodyRec.coronerVan = officer.HomeCoronerVan
        if officer.HomeCoronerVan.AddSceneBody then
            officer.HomeCoronerVan:AddSceneBody(bodyRec)
        end
    end
    officer.AssignedBody = bodyRec
    officer.CoronerState = "goto_body"
    officer.StateStart   = CurTime()
    officer.DragPhysIdx  = 0
    officer.DragStartPos = nil
end

function TBMG_EMERGENCY.ClaimNextBodyForCoroner(officer, excludeRec)
    if not IsValid(officer) or officer:Health() <= 0 then return nil end
    local van = officer.HomeCoronerVan
    local vanOk = IsValid(van) and not van.IsDestroyed and not van.BailedOut
    if vanOk and (van.LoadedCount or 0) >= MAX_BODIES_PER_VISIT then return nil end

    local anchor = vanOk and van:GetPos() or officer:GetPos()
    local nextRec = TBMG_EMERGENCY.FindNextBodyForCoroner(anchor, officer, excludeRec, CORONER_SCENE_RADIUS)
    if not nextRec then return nil end
    TBMG_EMERGENCY.BindBodyToCoroner(officer, nextRec)
    return nextRec
end

function TBMG_EMERGENCY.DispatchCoronerVan(bodyRec, isAuto)
    if not bodyRec or not IsValid(bodyRec.ragdoll) then return NULL, false end
    if bodyRec.coronerCalled and IsValid(bodyRec.coronerVan) and not bodyRec.coronerVan.IsDestroyed and not bodyRec.coronerVan.BailedOut then
        return bodyRec.coronerVan, true
    end
    if isAuto and not IsCoronerEnabled() then return NULL, false end

    local targetPos = bodyRec.ragdoll:GetPos()

    -- Reuse an existing Coroner Van ALREADY en route or parked on scene nearby!
    local existingVan = TBMG_EMERGENCY.FindNearbyActiveCoronerVan(targetPos, CORONER_SCENE_RADIUS)
    if IsValid(existingVan) then
        bodyRec.coronerVan    = existingVan
        bodyRec.coronerCalled = true
        bodyRec.state         = "coroner_dispatched"
        bodyRec.stateTime     = CurTime()
        if existingVan.AddSceneBody then existingVan:AddSceneBody(bodyRec) end
        -- If the Coroner Officer was walking back to the van, turn them right around to grab this body too!
        if existingVan.DispatchState == "on_scene" and IsValid(existingVan.DeployedOfficer)
           and existingVan.DeployedOfficer:Health() > 0
           and (existingVan.DeployedOfficer.CoronerState == "return_van" or existingVan.DeployedOfficer.CoronerState == "idle") then
            TBMG_EMERGENCY.BindBodyToCoroner(existingVan.DeployedOfficer, bodyRec)
        end
        return existingVan, true
    end

    -- nobody from The Coroner is here yet: the detective looks first
    if isAuto and TBMG_DETECTIVE and TBMG_DETECTIVE.Hold and TBMG_DETECTIVE.Hold(bodyRec) then
        bodyRec.state = "waiting_coroner"
        return NULL, false
    end

    local maxVans = GetMaxCoronerVans()
    if isAuto and maxVans <= 0 then return NULL, false end

    local activeAuto = 0
    local bestPatrol, bestPatrolDist = NULL, math.huge
    for _, ent in ipairs(ents.FindByClass("ent_tbmg_coroner_van")) do
        if IsValid(ent) and not ent.IsDestroyed and not ent.BailedOut then
            if ent.IsAutoDispatched then activeAuto = activeAuto + 1 end
            if ent.DispatchState == "patrol" then
                local d = ent:GetPos():Distance(targetPos)
                if d < bestPatrolDist then
                    bestPatrolDist = d
                    bestPatrol = ent
                end
            end
        end
    end

    if IsValid(bestPatrol) then
        bestPatrol:AssignBodyCall(bodyRec, false)
        bodyRec.coronerVan    = bestPatrol
        bodyRec.coronerCalled = true
        bodyRec.state         = "coroner_dispatched"
        bodyRec.stateTime     = CurTime()
        return bestPatrol, false
    end

    if isAuto and activeAuto >= maxVans then return NULL, false end

    local spPos, spAng = FindEmergencyVehicleSpawn(targetPos, 850, 1800)
    local van = TBMG_EMERGENCY.SpawnCoronerVan(spPos, spAng, bodyRec, isAuto)
    if IsValid(van) then
        bodyRec.coronerVan    = van
        bodyRec.coronerCalled = true
        bodyRec.state         = "coroner_dispatched"
        bodyRec.stateTime     = CurTime()
        NotifyNearbyPlayers(targetPos, 1700, "[The Coroner] MCPD Coroner Van dispatched — \"Cleaning up scenes and crime scenes for MCPD\".")
    end
    return van, false
end

function TBMG_EMERGENCY.SpawnAmbulance(pos, ang, bodyRec, isAuto)
    local amb = ents.Create("ent_tbmg_ambulance")
    if not IsValid(amb) then return NULL end
    amb:SetPos(pos)
    amb:SetAngles(ang or Angle(0, 0, 0))
    amb:Spawn()
    amb:Activate()
    if bodyRec then
        amb:AssignBodyCall(bodyRec, isAuto)
    end
    return amb
end

function TBMG_EMERGENCY.DispatchAmbulance(bodyRec, isAuto)
    if not bodyRec then return NULL, false end
    local targetPos = IsValid(bodyRec.ragdoll) and bodyRec.ragdoll:GetPos() or bodyRec.reportedPos

    -- Already assigned to a living active ambulance?
    if IsValid(bodyRec.ambulance) and not bodyRec.ambulance.IsDestroyed and not bodyRec.ambulance.BailedOut
       and (bodyRec.ambulance.DispatchState == "enroute" or bodyRec.ambulance.DispatchState == "on_scene") then
        return bodyRec.ambulance, true
    end

    -- Reuse an Ambulance ALREADY en route or parked on scene nearby so ONE EMS team handles the whole scene!
    local existingAmb = TBMG_EMERGENCY.FindNearbyActiveAmbulance(targetPos, EMS_SCENE_RADIUS)
    if IsValid(existingAmb) then
        ClearBodyWitnessAndOfficer(bodyRec)
        bodyRec.ambulance = existingAmb
        bodyRec.state     = "ems_dispatched"
        bodyRec.stateTime = CurTime()
        if existingAmb.AddSceneBody then existingAmb:AddSceneBody(bodyRec) end
        -- If any deployed paramedic is currently walking back to the ambulance, immediately redirect them!
        if existingAmb.DispatchState == "on_scene" and existingAmb.DeployedMedics then
            for _, med in ipairs(existingAmb.DeployedMedics) do
                if IsValid(med) and med:Health() > 0
                   and (med.MedicState == "return_vehicle" or med.MedicState == "idle") then
                    TBMG_EMERGENCY.BindBodyToMedic(med, bodyRec)
                    break
                end
            end
        end
        return existingAmb, true
    end

    local maxAmb = GetMaxAmbulances()
    if isAuto and maxAmb <= 0 then return NULL, false end

    local activeAuto = 0
    local bestPatrol, bestPatrolDist = NULL, math.huge
    for _, ent in ipairs(ents.FindByClass("ent_tbmg_ambulance")) do
        if IsValid(ent) and not ent.IsDestroyed and not ent.BailedOut then
            if ent.IsAutoDispatched then activeAuto = activeAuto + 1 end
            if ent.DispatchState == "patrol" then
                local d = targetPos and ent:GetPos():Distance(targetPos) or 0
                if d < bestPatrolDist then
                    bestPatrolDist = d
                    bestPatrol = ent
                end
            end
        end
    end

    if IsValid(bestPatrol) then
        bestPatrol:AssignBodyCall(bodyRec, false)
        bodyRec.ambulance = bestPatrol
        return bestPatrol, false
    end

    if isAuto and activeAuto >= maxAmb then return NULL, false end

    local spPos, spAng = FindEmergencyVehicleSpawn(targetPos, 850, 1850)
    local amb = TBMG_EMERGENCY.SpawnAmbulance(spPos, spAng, bodyRec, isAuto)
    if IsValid(amb) then
        bodyRec.ambulance = amb
    end
    return amb, false
end

local function QueuePendingCoronerBody(medic, bodyRec)
    if not bodyRec then return end
    local amb = IsValid(medic) and medic.HomeAmbulance or NULL
    local targetList
    if IsValid(amb) and not amb.IsDestroyed and not amb.BailedOut then
        amb.PendingCoronerBodies = amb.PendingCoronerBodies or {}
        targetList = amb.PendingCoronerBodies
    elseif IsValid(medic) then
        medic.PendingCoronerBodies = medic.PendingCoronerBodies or {}
        targetList = medic.PendingCoronerBodies
    else
        return
    end
    for _, existing in ipairs(targetList) do
        if existing == bodyRec then return end
    end
    table.insert(targetList, bodyRec)
end

local function CollectPendingCoronerBodies(medic, anchorOverride)
    local out = {}
    local seen = {}
    local amb = IsValid(medic) and medic.HomeAmbulance or NULL
    local anchor = anchorOverride or (IsValid(amb) and amb:GetPos()) or (IsValid(medic) and medic:GetPos()) or nil

    local function consider(bRec)
        if not bRec or seen[bRec] then return end
        if IsValid(bRec.ragdoll) and bRec.state == "waiting_coroner" and not bRec.coronerCalled then
            seen[bRec] = true
            table.insert(out, bRec)
        end
    end

    if IsValid(amb) and amb.PendingCoronerBodies then
        for _, bRec in ipairs(amb.PendingCoronerBodies) do consider(bRec) end
    end
    if IsValid(medic) and medic.PendingCoronerBodies then
        for _, bRec in ipairs(medic.PendingCoronerBodies) do consider(bRec) end
    end
    if anchor then
        for _, bRec in ipairs(DeadBodies) do
            if IsValid(bRec.ragdoll) and bRec.ragdoll:GetPos():Distance(anchor) <= CORONER_SCENE_RADIUS then
                consider(bRec)
            end
        end
    end
    return out
end

local function DispatchCoronerForBatch(batch)
    if not IsCoronerEnabled() or not batch then return end
    for _, bRec in ipairs(batch) do
        if bRec and IsValid(bRec.ragdoll) and bRec.state ~= "resolved" and bRec.state ~= "revived" and not bRec.coronerCalled then
            TBMG_EMERGENCY.DispatchCoronerVan(bRec, true)
        end
    end
end

local function AdvanceMedicAfterBody(m, now, voDir)
    if m.AssignedBody and m.AssignedBody.claimedByMedic == m then
        m.AssignedBody.claimedByMedic = nil
    end
    m.AssignedBody = nil

    -- 1. First priority: check if there is ANOTHER untriaged body at this same scene!
    local nextRec = TBMG_EMERGENCY.ClaimNextBodyForMedic(m)
    if nextRec then
        if now >= (m.NextMoveNotify or 0) then
            m.NextMoveNotify = now + 5.0
            NotifyNearbyPlayers(m:GetPos(), 1100, "[EMS Paramedic] Moving on to check the next patient on scene...")
        end
        return
    end

    -- 2. All nearby bodies are checked -> call The Coroner ONCE for any unrevived bodies at this scene!
    local amb = m.HomeAmbulance
    local ambOk = IsValid(amb) and not amb.IsDestroyed and not amb.BailedOut
    local pending = CollectPendingCoronerBodies(m)

    if #pending > 0 and IsCoronerEnabled() then
        local nearVan = TBMG_EMERGENCY.FindNearbyActiveCoronerVan(m:GetPos(), CORONER_SCENE_RADIUS)
        if IsValid(nearVan) then
            -- Coroner Van is already responding to this scene -> silently attach remaining bodies!
            DispatchCoronerForBatch(pending)
        elseif not (ambOk and amb.CoronerReportInProgress) then
            local firstRec = pending[1]
            local cop = FindNearestOfficerForCoroner(m:GetPos(), firstRec and firstRec.officer or nil, 620)
            if IsValid(cop) then
                if ambOk then amb.CoronerReportInProgress = true end
                m.IsReportingCoroner = true
                m.CoronerBatch       = pending
                m.TargetOfficer      = cop
                m.MedicState         = "tell_officer_coroner"
                m.StateStart         = now
                m:SetLastPosition(cop:GetPos())
                m:SetSchedule(SCHED_FORCED_GO_RUN)
                return
            else
                m:EmitSound("npc/metropolice/vo/on1.wav", 78, 104)
                local plural = (#pending > 1)
                local plainTxt = plural
                    and ("[EMS Radio] Dispatch, no officer is close by — " .. #pending .. " patients didn't make it, calling in The Coroner to our location.")
                    or "[EMS Radio] Dispatch, no officer is close by — patient didn't make it, calling in The Coroner to our location."
                local codeTxt = plural
                    and ("[EMS Radio] Dispatch, 10-4 — no 10-20 unit nearby. Multiple 10-55 (" .. #pending .. "), requesting 10-79 Coroner unit to our 10-20.")
                    or "[EMS Radio] Dispatch, 10-4 — no 10-20 unit nearby. Patient is 10-55, requesting 10-79 Coroner unit to our 10-20."
                local radioMsg = (MCPD_POLICE and MCPD_POLICE.RadioText)
                    and MCPD_POLICE.RadioText(plainTxt, codeTxt)
                    or plainTxt
                NotifyNearbyPlayers(m:GetPos(), 1600, radioMsg)
                DispatchCoronerForBatch(pending)
            end
        end
    end

    -- 3. Nothing left to triage -> return to Ambulance (or idle if standalone)
    m.MedicState = ambOk and "return_vehicle" or "idle"
    m.StateStart = now
end

function TBMG_EMERGENCY.SpawnFirefighter(pos, ang, homeTruck, firePos)
    local npc = ents.Create("npc_citizen")
    if not IsValid(npc) then return NULL end

    local mdls = TBMG_EMERGENCY.FirefighterModels or { "models/humans/group03/male_04.mdl" }
    npc:SetPos(pos)
    npc:SetAngles(ang or Angle(0, 0, 0))
    npc:SetModel(mdls[math.random(1, #mdls)])
    npc:SetKeyValue("citizentype", "3")
    npc:Spawn()
    npc:Activate()
    npc:SetHealth(150)
    npc:SetMaxHealth(150)

    npc.IsFirefighter  = true
    npc.IsTBMGManaged  = true
    npc.PrintName      = "Firefighter"
    npc.HomeFireTruck  = homeTruck or NULL
    npc.FireGoalPos    = firePos
    npc.FireState      = firePos and "goto_fire" or "idle"
    npc.SprayStart     = 0
    npc.LastSpraySnd   = 0
    npc.SpawnTime      = CurTime()
    npc:SetNWString("PrintName", "Firefighter")
    npc:SetNWBool("TBMG_IsFirefighter", true)
    npc:SetNWBool("TBMG_SprayingWater", false)
    TBMG_EMERGENCY.DressFirefighter(npc)

    MakeEmergencyFriendly(npc)
    table.insert(ActiveFiremen, npc)
    return npc
end

function TBMG_EMERGENCY.SpawnFireTruck(pos, ang, firePos, isAuto)
    local trk = ents.Create("ent_tbmg_firetruck")
    if not IsValid(trk) then return NULL end
    trk:SetPos(pos)
    trk:SetAngles(ang or Angle(0, 0, 0))
    trk:Spawn()
    trk:Activate()
    if firePos then
        trk:AssignFireCall(firePos, isAuto)
    end
    return trk
end

function TBMG_EMERGENCY.DispatchFireTruck(firePos, isAuto)
    if not firePos then return NULL end
    local maxTrk = GetMaxFireTrucks()
    if isAuto and maxTrk <= 0 then return NULL end

    local activeAuto = 0
    for _, ent in ipairs(ents.FindByClass("ent_tbmg_firetruck")) do
        if IsValid(ent) and not ent.IsDestroyed and not ent.BailedOut then
            if ent.IsAutoDispatched then activeAuto = activeAuto + 1 end
            if ent.FirePos and ent.FirePos:Distance(firePos) < 750 and ent.DispatchState ~= "departing" then
                return ent -- Already responding to this fire!
            end
            if ent.DispatchState == "patrol" then
                ent:AssignFireCall(firePos, false)
                return ent
            end
        end
    end

    if isAuto and activeAuto >= maxTrk then return NULL end

    local spPos, spAng = FindEmergencyVehicleSpawn(firePos, 850, 1850)
    local trk = TBMG_EMERGENCY.SpawnFireTruck(spPos, spAng, firePos, isAuto)
    if IsValid(trk) then
        NotifyNearbyPlayers(firePos, 1800, "[TBMG Fire Dept] Fire reported! Engine 01 is en route to extinguish flames.")
    end
    return trk
end

-- ============================================================================
-- 3. FIRE DETECTION & EXTINGUISHING HELPERS
-- ============================================================================

function TBMG_EMERGENCY.FindNearestFire(pos, maxDist)
    maxDist = maxDist or 1200
    local bestEnt, bestPos, bestDist = nil, nil, maxDist

    for _, ent in ipairs(ents.GetAll()) do
        if IsValid(ent) then
            local cls = ent:GetClass()
            local isFire = (cls == "env_fire" or cls == "entityflame")
            local isBurning = (not isFire) and ent:IsOnFire() and not ent.IsFirefighter and not ent.IsFireTruck
            if isFire or isBurning then
                local ePos = ent:GetPos()
                local d = pos:Distance(ePos)
                if d < bestDist then
                    bestDist = d
                    bestEnt  = ent
                    bestPos  = ePos
                end
            end
        end
    end
    return bestEnt, bestPos, bestDist
end

local function ExtinguishFiresNear(targetPos, radius)
    radius = radius or 180
    local putOutAny = false
    for _, ent in ipairs(ents.FindInSphere(targetPos, radius)) do
        if IsValid(ent) then
            local cls = ent:GetClass()
            if cls == "env_fire" then
                ent:Fire("Extinguish", "0.2", 0)
                SafeRemoveEntityDelayed(ent, 0.35)
                putOutAny = true
            elseif cls == "entityflame" then
                ent:Remove()
                putOutAny = true
            elseif ent:IsOnFire() then
                ent:Extinguish()
                putOutAny = true
            end
        end
    end
    if putOutAny then
        sound.Play("ambient/levels/canals/toxic_slime_sizzle2.wav", targetPos, 74, math.random(95, 112), 0.65)
    end
    return putOutAny
end

-- Fireproof Firefighters + [E] Paramedic player healing
hook.Add("EntityTakeDamage", "TBMG_FirefighterFireImmunity", function(ent, dmginfo)
    if not IsValid(ent) or not ent.IsFirefighter then return end
    if dmginfo:IsDamageType(DMG_BURN) or dmginfo:IsDamageType(DMG_SLOWBURN) then
        ent:Extinguish()
        return true
    end
end)

hook.Add("PlayerUse", "TBMG_ParamedicHealUse", function(ply, ent)
    if not IsValid(ply) or not ply:IsPlayer() or not IsValid(ent) or not ent.IsEMSParamedic then return end
    local now = CurTime()
    if now < (ent.LastHealPly or 0) then return end
    ent.LastHealPly = now + 8.0

    local hp, maxHp = ply:Health(), ply:GetMaxHealth()
    if hp < maxHp then
        ply:SetHealth(math.min(maxHp, hp + 50))
        ent:EmitSound("items/medshot4.wav", 75, 105)
        ply:ChatPrint("[EMS Paramedic] Patched you up (+50 HP)! Stay safe out there.")
    else
        ent:EmitSound("vo/npc/male01/hi01.wav", 70, 100)
        ply:ChatPrint("[EMS Paramedic] You look healthy! Press [E] anytime if you get injured.")
    end
end)

-- ============================================================================
-- 4. SPAWNMENU HOOKS (4C. Emergency Services)
-- ============================================================================

-- Spawn-menu entry key -> emergency type. The engine does not hand custom keyvalues back from
-- npc:GetKeyValues() on a stock npc_citizen, so the entry key (npc.NPCName, set by the spawnmenu) is the reliable way
-- to tell which Emergency Services entry was clicked.
local EMERGENCY_TYPE_BY_KEY = {
    tbmg_ems_paramedic   = "ems_paramedic",
    tbmg_ems_ambulance   = "ems_ambulance",
    tbmg_firefighter     = "firefighter",
    tbmg_fire_truck      = "fire_truck",
    tbmg_coroner_van     = "coroner_van",
    tbmg_coroner_officer = "coroner_officer",
    tbmg_detective       = "detective",
    tbmg_detective_car   = "detective_car",
}

hook.Add("PlayerSpawnedNPC", "TBMG_SpawnEmergencyServices", function(ply, npc)
    if not IsValid(npc) then return end
    local eType = npc.NPCName and EMERGENCY_TYPE_BY_KEY[npc.NPCName]
    if not eType then
        local kv = npc:GetKeyValues()
        eType = kv and kv.tbmg_emerg_type
    end
    if not eType or eType == "" then return end

    local pos = npc:GetPos()
    local ang = npc:GetAngles()

    if eType == "ems_paramedic" then
        npc.IsEMSParamedic = true
        npc.IsTBMGManaged  = true
        npc.PrintName      = "EMS Paramedic"
        npc.MedicState     = "idle"
        npc.SpawnTime      = CurTime()
        npc:SetHealth(120)
        npc:SetMaxHealth(120)
        npc:SetNWString("PrintName", "EMS Paramedic")
        npc:SetNWBool("TBMG_IsEMSParamedic", true)
        MakeEmergencyFriendly(npc)
        table.insert(ActiveMedics, npc)

    elseif eType == "ems_ambulance" then
        npc:Remove()
        local amb = TBMG_EMERGENCY.SpawnAmbulance(pos + Vector(0, 0, 18), Angle(0, ang.y - 90, 0), nil, false)
        if IsValid(amb) and IsValid(ply) then
            undo.Create("EMS Ambulance")
                undo.AddEntity(amb)
                undo.SetPlayer(ply)
            undo.Finish()
        end

    elseif eType == "firefighter" then
        npc.IsFirefighter = true
        npc.IsTBMGManaged = true
        npc.PrintName     = "Firefighter"
        npc.FireState     = "idle"
        npc.SpawnTime     = CurTime()
        npc:SetHealth(150)
        npc:SetMaxHealth(150)
        npc:SetNWString("PrintName", "Firefighter")
        npc:SetNWBool("TBMG_IsFirefighter", true)
        TBMG_EMERGENCY.DressFirefighter(npc)
        MakeEmergencyFriendly(npc)
        table.insert(ActiveFiremen, npc)

    elseif eType == "fire_truck" then
        npc:Remove()
        local trk = TBMG_EMERGENCY.SpawnFireTruck(pos + Vector(0, 0, 18), Angle(0, ang.y - 90, 0), nil, false)
        if IsValid(trk) and IsValid(ply) then
            undo.Create("Fire Truck")
                undo.AddEntity(trk)
                undo.SetPlayer(ply)
            undo.Finish()
        end

    elseif eType == "coroner_van" then
        npc:Remove()
        local van = TBMG_EMERGENCY.SpawnCoronerVan(pos + Vector(0, 0, 18), Angle(0, ang.y - 90, 0), nil, false)
        if IsValid(van) and IsValid(ply) then
            undo.Create("The Coroner")
                undo.AddEntity(van)
                undo.SetPlayer(ply)
            undo.Finish()
        end

    elseif eType == "detective" then
        TBMG_DETECTIVE.Adopt(npc)

    elseif eType == "detective_car" then
        npc:Remove()
        local car = TBMG_DETECTIVE.SpawnCar(pos + Vector(0, 0, 18), Angle(0, ang.y - 90, 0))
        if IsValid(car) and IsValid(ply) then
            undo.Create("Detective Car")
                undo.AddEntity(car)
                undo.SetPlayer(ply)
            undo.Finish()
        end

    elseif eType == "coroner_officer" then
        npc.IsCoronerOfficer = true
        npc.IsTBMGManaged    = true
        npc.PrintName        = "MCPD Coroner Officer"
        npc.CoronerState     = "idle"
        npc.StateStart       = CurTime()
        npc.SpawnTime        = CurTime()
        npc.DragPhysIdx      = 0
        npc:SetHealth(120)
        npc:SetMaxHealth(120)
        npc:SetNWString("PrintName", "MCPD Coroner Officer")
        npc:SetNWBool("TBMG_IsCoronerOfficer", true)
        MakeEmergencyFriendly(npc)
        table.insert(ActiveCoroners, npc)
    end
end)

-- ============================================================================
-- 5. MAIN THINK LOOP: WITNESS -> MCPD -> EMS CHAIN, MEDICS, FIREFIGHTERS
-- ============================================================================

local function FindNearestAvailableOfficer(pos, maxDist, ignoreEnt)
    local best, bestDist = nil, maxDist or 2600
    for _, ent in ipairs(ents.GetAll()) do
        if IsValid(ent) and ent ~= ignoreEnt and ent:IsNPC() and ent:Health() > 0 and not ent.IsCoronerOfficer and not ent.IsDetective then
            local isCop = ent.IsMCPDUnit
            if isCop and not ent.TBMG_InvestigatingBody and not IsValid(ent:GetEnemy()) then
                local d = ent:GetPos():Distance(pos)
                if d < bestDist then
                    bestDist = d
                    best = ent
                end
            end
        end
    end
    -- Also check on-duty MCPD players (prefer on-duty player if nearby & asking is enabled!)
    local cvAsk = GetConVar("tbmg_mcpd_civ_ask_player")
    if (not cvAsk) or cvAsk:GetBool() then
        for _, ply in ipairs(player.GetAll()) do
            if IsValid(ply) and ply ~= ignoreEnt and ply:Alive() and ply:GetNWBool("MCPD_PlayerOnDuty", false)
               and not ply.MCPD_CivAssistActive then
                local d = ply:GetPos():Distance(pos)
                if d < (maxDist or 1800) and (not IsValid(best) or d < bestDist * 1.15) then
                    bestDist = d
                    best = ply
                end
            end
        end
    end
    return best
end

TBMG_EMERGENCY.FindNearestAvailableOfficer = FindNearestAvailableOfficer

local function FindPeacefulWitness(rag, maxDist)
    local rPos = rag:GetPos()
    local best, bestDist = nil, maxDist or 760
    for _, ent in ipairs(ents.FindInSphere(rPos, maxDist or 760)) do
        if IsValid(ent) and ent:GetClass() == "npc_citizen" and ent:Health() > 0 then
            if not ent.IsEMSParamedic and not ent.IsFirefighter and not ent.IsTBMGCriminal
               and not ent.IsRPGGang and not ent.IsTBMGShopDealer and not ent.IsTBMGGunDealer
               and not ent.TBMG_RunningToReportBody and not ent.IsDetective and ent:Visible(rag) then
                local d = ent:GetPos():Distance(rPos)
                if d < bestDist then
                    bestDist = d
                    best = ent
                end
            end
        end
    end
    return best
end

local NextBodyTick = 0
local NextFireTick = 0
local NextDragTick = 0

local function FindRagdollHandPhysIndex(rag)
    if not IsValid(rag) then return 0 end
    local boneNames = {
        "ValveBiped.Bip01_R_Hand",
        "ValveBiped.Bip01_L_Hand",
        "ValveBiped.Bip01_R_Forearm",
        "ValveBiped.Bip01_L_Forearm",
    }
    for _, bName in ipairs(boneNames) do
        local bIdx = rag:LookupBone(bName)
        if bIdx and bIdx >= 0 then
            local pIdx = rag:TranslateBoneToPhysBone(bIdx)
            if pIdx and pIdx >= 0 and IsValid(rag:GetPhysicsObjectNum(pIdx)) then
                return pIdx
            end
        end
    end
    return 0
end

local function UpdateCoronerHandDrag(officer, rag, physIdx)
    if not IsValid(officer) or not IsValid(rag) then return end
    local pHand = rag:GetPhysicsObjectNum(physIdx or 0)
    if not IsValid(pHand) then pHand = rag:GetPhysicsObject() end
    if not IsValid(pHand) then return end

    local attId = officer:LookupAttachment("anim_attachment_RH")
    local handGoal = nil
    if attId and attId > 0 then
        local att = officer:GetAttachment(attId)
        if att and att.Pos then handGoal = att.Pos end
    end
    if not handGoal then
        handGoal = officer:GetPos() + officer:GetRight() * 14 - officer:GetForward() * 8 + Vector(0, 0, 34)
    end

    pHand:Wake()
    local rootPhys = rag:GetPhysicsObjectNum(0)
    if IsValid(rootPhys) then rootPhys:Wake() end

    local delta = handGoal - pHand:GetPos()
    local dist  = delta:Length()
    if dist > 260 then
        pHand:SetPos(handGoal - officer:GetForward() * 20)
        pHand:SetVelocity(Vector(0, 0, 0))
    else
        local pullVel = delta * 11.0
        local spd = pullVel:Length()
        if spd > 380 then pullVel = pullVel * (380 / spd) end
        pHand:SetVelocity(pullVel)
        pHand:AddAngleVelocity(-pHand:GetAngleVelocity() * 0.45)
    end
end

hook.Add("Think", "TBMG_EmergencyServicesAI", function()
    if TBMG_IsAIDisabled and TBMG_IsAIDisabled() then return end
    local now = CurTime()

    -- Fast 33Hz physics tick ONLY while a Coroner Officer is dragging a body by the hand!
    if now >= NextDragTick then
        NextDragTick = now + 0.03
        for _, c in ipairs(ActiveCoroners) do
            if IsValid(c) and c:Health() > 0 and c.CoronerState == "dragging_body"
               and c.AssignedBody and IsValid(c.AssignedBody.ragdoll) then
                UpdateCoronerHandDrag(c, c.AssignedBody.ragdoll, c.DragPhysIdx)
            end
        end
    end

    -- ------------------------------------------------------------------------
    -- A. WITNESS -> MCPD -> EMS -> CORONER BODY DISPATCH CHAIN (every 0.60s)
    -- ------------------------------------------------------------------------
    if now >= NextBodyTick then
        NextBodyTick = now + 0.60
        local keepTime = GetRagdollKeepTime()
        local emsOn    = IsEMSEnabled()

        for i = #DeadBodies, 1, -1 do
            local rec = DeadBodies[i]
            local rag = rec.ragdoll

            local inActivePipeline = (rec.state == "ems_dispatched" or rec.state == "waiting_coroner" or rec.state == "coroner_dispatched" or rec.state == "awaiting_transport")

            -- Remove resolved or expired records cleanly
            if rec.state == "resolved" or rec.state == "revived" then
                table.remove(DeadBodies, i)
            elseif not IsValid(rag) and rec.state == "unreported" then
                table.remove(DeadBodies, i)
            elseif (now - rec.createdAt) > keepTime and not inActivePipeline then
                if IsValid(rag) and not TBMG_KeepCorpses() then rag:Remove() end
                if IsValid(rec.witness) then rec.witness.TBMG_RunningToReportBody = nil end
                if IsValid(rec.officer) then rec.officer.TBMG_InvestigatingBody   = nil end
                table.remove(DeadBodies, i)
            elseif emsOn then
                if rec.state == "unreported" and IsValid(rag) and now >= (rec.nextSpotTime or 0) then
                    local rPos = rag:GetPos()
                    -- 0. If an EMS Ambulance is ALREADY responding to or parked at this exact scene,
                    -- attach this body directly to that unit instead of spamming extra witnesses/officers!
                    local activeAmb = TBMG_EMERGENCY.FindNearbyActiveAmbulance(rPos, 1050)
                    if IsValid(activeAmb) then
                        rec.reportedPos = rPos
                        TBMG_EMERGENCY.DispatchAmbulance(rec, true)
                    else
                        -- 1. Check if an MCPD Officer spots the body directly!
                        local directCop = nil
                        for _, ent in ipairs(ents.FindInSphere(rPos, 640)) do
                            if IsValid(ent) and ent:IsNPC() and ent:Health() > 0
                               and ent.IsMCPDUnit
                               and not ent.IsCoronerOfficer and not ent.IsDetective
                               and not ent.TBMG_InvestigatingBody and not IsValid(ent:GetEnemy())
                               and ent:Visible(rag) then
                                directCop = ent
                                break
                            end
                        end

                        if IsValid(directCop) then
                            rec.reportedPos = rPos
                            rec.officer     = directCop
                            rec.state       = "mcpd_enroute"
                            rec.stateTime   = now
                            directCop.TBMG_InvestigatingBody = true
                            directCop:EmitSound("npc/metropolice/vo/investigating10-103.wav", 78, 100)
                            directCop:SetLastPosition(rPos)
                            directCop:SetSchedule(SCHED_FORCED_GO_RUN)
                            NotifyNearbyPlayers(
                                rPos, 2400,
                                "Hey, an officer just spotted a dead body in the area — moving in to check it out.",
                                "npc/metropolice/vo/investigating10-103.wav",
                                "10-55 spotted by patrol unit — investigating 10-20 now."
                            )
                        else
                            -- 2. Check if a peaceful Civilian witnesses the body and runs to tell MCPD!
                            local witness = FindPeacefulWitness(rag, 760)
                            if IsValid(witness) then
                                local officer = FindNearestAvailableOfficer(rPos, 2600)
                                if IsValid(officer) then
                                    rec.reportedPos = rPos
                                    rec.witness     = witness
                                    rec.officer     = officer
                                    rec.state       = "witness_running"
                                    rec.stateTime   = now
                                    -- Body record doubles as the DriveCivilianToPos nav record: clear stale fields from any earlier witness
                                    if MCPD_POLICE and MCPD_POLICE.ResetCivilianNav then
                                        MCPD_POLICE.ResetCivilianNav(rec)
                                    end
                                    witness.TBMG_RunningToReportBody = true
                                    if MCPD_POLICE and MCPD_POLICE.SuppressCivilianAI then
                                        MCPD_POLICE.SuppressCivilianAI(witness)
                                    end
                                    local isFem = string.find(string.lower(witness:GetModel() or ""), "female") ~= nil
                                    witness:EmitSound(isFem and "vo/npc/female01/ohno.wav" or "vo/npc/male01/ohno.wav", 78, 100)
                                    witness:SetLastPosition(officer:GetPos())
                                    witness:SetSchedule(SCHED_FORCED_GO_RUN)
                                end
                            end
                        end
                    end

                elseif rec.state == "witness_running" then
                    local wit, cop = rec.witness, rec.officer
                    local copAlive = IsValid(cop) and (cop:IsPlayer() and cop:Alive() or (cop:IsNPC() and cop:Health() > 0))
                    if not IsValid(wit) or wit:Health() <= 0 or not copAlive or (now - rec.stateTime) > 26 then
                        if IsValid(wit) then
                            wit.TBMG_RunningToReportBody = nil
                            if MCPD_POLICE and MCPD_POLICE.RestoreCivilianAI then MCPD_POLICE.RestoreCivilianAI(wit) end
                        end
                        rec.witness = NULL
                        rec.officer = NULL
                        rec.state   = "unreported"
                    else
                        if MCPD_POLICE and MCPD_POLICE.SuppressCivilianAI then
                            MCPD_POLICE.SuppressCivilianAI(wit)
                        end
                        local d = wit:GetPos():Distance(cop:GetPos())
                        if d <= 185 then
                            wit.TBMG_RunningToReportBody = nil
                            if not cop:IsPlayer() and MCPD_POLICE and MCPD_POLICE.RestoreCivilianAI then
                                MCPD_POLICE.RestoreCivilianAI(wit)
                            end
                            local isFem = string.find(string.lower(wit:GetModel() or ""), "female") ~= nil
                            wit:EmitSound(isFem and "vo/npc/female01/civilprotection01.wav" or "vo/npc/male01/civilprotection01.wav", 78, 100)
                            rec.state     = "mcpd_enroute"
                            rec.stateTime = now
                            if cop:IsPlayer() then
                                if MCPD_POLICE and MCPD_POLICE.TriggerCivilianAssistRequest then
                                    -- Hand off to interactive Civilian Assistance Popup (guide -> point out -> run away!)
                                    rec.state = "unreported"
                                    rec.nextSpotTime = now + 22.0
                                    rec.witness = NULL
                                    rec.officer = NULL
                                    MCPD_POLICE.TriggerCivilianAssistRequest(wit, cop, "body", rec.ragdoll, rec.reportedPos, rec)
                                else
                                    cop:ChatPrint("[Civilian Witness] Officer! I just saw a dead body over there — please check it out!")
                                end
                            else
                                cop.TBMG_InvestigatingBody = true
                                cop:EmitSound("npc/metropolice/vo/copy.wav", 78, 100)
                                cop:SetLastPosition(rec.reportedPos)
                                cop:SetSchedule(SCHED_FORCED_GO_RUN)
                                NotifyNearbyPlayers(
                                    rec.reportedPos, 2400,
                                    "Hey, a civilian just reported a dead body in the area — an officer is heading over to check it out.",
                                    "npc/metropolice/vo/investigating10-103.wav",
                                    "10-55 deceased subject reported by civilian — nearest 10-8 unit responding to 10-20."
                                )
                            end
                        else
                            if MCPD_POLICE and MCPD_POLICE.DriveCivilianToPos then
                                MCPD_POLICE.DriveCivilianToPos(wit, cop:GetPos(), rec, 55)
                            else
                                wit:SetLastPosition(cop:GetPos())
                                wit:SetSchedule(SCHED_FORCED_GO_RUN)
                            end
                        end
                    end

                elseif rec.state == "mcpd_enroute" then
                    local cop = rec.officer
                    local copAlive = IsValid(cop) and (cop:IsPlayer() and cop:Alive() or (cop:IsNPC() and cop:Health() > 0))
                    if not copAlive or (now - rec.stateTime) > 30 then
                        if IsValid(cop) then cop.TBMG_InvestigatingBody = nil end
                        rec.officer = NULL
                        rec.state   = "unreported"
                    else
                        local d = cop:GetPos():Distance(rec.reportedPos)
                        if d <= 220 then
                            rec.state      = "mcpd_inspecting"
                            rec.inspectEnd = now + 1.8
                            rec.stateTime  = now
                            if cop:IsNPC() then
                                cop:SetSchedule(SCHED_IDLE_STAND)
                            end
                        elseif cop:IsNPC() then
                            cop:SetLastPosition(rec.reportedPos)
                            cop:SetSchedule(SCHED_FORCED_GO_RUN)
                        end
                    end

                elseif rec.state == "mcpd_inspecting" then
                    local cop = rec.officer
                    local copAlive = IsValid(cop) and (cop:IsPlayer() and cop:Alive() or (cop:IsNPC() and cop:Health() > 0))
                    if not copAlive then
                        rec.officer = NULL
                        rec.state   = "unreported"
                    elseif now >= (rec.inspectEnd or 0) then
                        if cop:IsNPC() then
                            cop.TBMG_InvestigatingBody = nil
                            -- Clear the scene: step back off the body spot so the officer is NOT left hovering
                            -- inches from the civilian when EMS revives them (or idling where the body was).
                            local copRef, fromPos = cop, rec.reportedPos
                            timer.Simple(1.2, function()
                                if IsValid(copRef) and copRef:Health() > 0 and not copRef.TBMG_InvestigatingBody
                                   and not IsValid(copRef:GetEnemy()) and MCPD_POLICE and MCPD_POLICE.StepNPCAwayFrom then
                                    MCPD_POLICE.StepNPCAwayFrom(copRef, fromPos, 200, 280, false)
                                end
                            end)
                        end

                        -- CHECK IF BODY IS STILL THERE & VISIBLE (not moved/hidden/deleted by player!)
                        local stillThere = IsValid(rag) and (rag:GetPos():Distance(rec.reportedPos) <= 220)
                        local canSee = false
                        if stillThere then
                            if cop:Visible(rag) then
                                canSee = true
                            else
                                local tr = util.TraceLine({
                                    start  = cop:EyePos(),
                                    endpos = rag:WorldSpaceCenter(),
                                    filter = { cop, rag },
                                    mask   = MASK_VISIBLE,
                                })
                                canSee = not tr.Hit
                            end
                        end

                        if stillThere and canSee then
                            -- Body confirmed at reported spot -> Radio in EMS Ambulance (or attach to existing scene unit)!
                            rec.state     = "ems_dispatched"
                            rec.stateTime = now
                            local amb, reused = TBMG_EMERGENCY.DispatchAmbulance(rec, true)
                            if reused then
                                if cop:IsNPC() then
                                    cop:EmitSound("npc/metropolice/vo/copy.wav", 78, 100)
                                end
                                NotifyNearbyPlayers(
                                    rec.reportedPos, 1600,
                                    "Officer confirmed another body on scene — added to the responding EMS Ambulance.",
                                    "npc/metropolice/vo/copy.wav",
                                    "10-4, additional 10-55 confirmed at 10-20 — attached to responding 10-52 EMS unit."
                                )
                            else
                                if cop:IsNPC() then
                                    cop:EmitSound("npc/metropolice/vo/dispatchineed10-78.wav", 82, 100)
                                end
                                NotifyNearbyPlayers(
                                    rec.reportedPos, 1600,
                                    "Officer confirmed the body on scene — calling in an EMS Ambulance right now.",
                                    "npc/metropolice/vo/allunitsrespondcode3.wav",
                                    "10-4, 10-55 confirmed at 10-20 — requesting 10-52 EMS Ambulance Code-3."
                                )
                            end
                        else
                            -- Player moved, hid, or removed the body before MCPD got there -> DO NOT call EMS!
                            if cop:IsNPC() then
                                cop:EmitSound("npc/metropolice/vo/clearno647no10-107.wav", 80, 100)
                            end
                            NotifyNearbyPlayers(
                                rec.reportedPos, 1400,
                                "Checked the reported spot — no body found! Standing down (no EMS called).",
                                "npc/metropolice/vo/copy.wav",
                                "10-20 clear, no 10-55 located — 10-22 on EMS, returning to 10-8 patrol."
                            )
                            rec.officer = NULL
                            rec.witness = NULL
                            if IsValid(rag) then
                                -- Could be discovered later ONLY if someone spots it at its new spot
                                rec.state        = "unreported"
                                rec.nextSpotTime = now + 14.0
                            else
                                rec.state = "resolved"
                            end
                        end
                    end

                elseif rec.state == "ems_dispatched" then
                    if not IsValid(rag) then
                        rec.state = "resolved"
                    elseif (not IsValid(rec.ambulance) or rec.ambulance.IsDestroyed) and (now - rec.stateTime) > 45 then
                        rec.ambulance    = NULL
                        rec.state        = "unreported"
                        rec.nextSpotTime = now + 6.0
                    end

                elseif rec.state == "awaiting_transport" then
                    TBMG_EMS.WaitingPatient(rec, now)

                elseif rec.state == "waiting_coroner" then
                    if not IsValid(rag) then
                        rec.state = "resolved"
                    elseif not rec.coronerCalled then
                        -- Give paramedics time to finish triaging all other bodies on scene before fallback triggers
                        local medicsStillOnScene = IsValid(rec.ambulance) and not rec.ambulance.IsDestroyed
                            and not rec.ambulance.BailedOut and rec.ambulance.DispatchState == "on_scene"
                        local waitLimit = medicsStillOnScene and 75 or 16
                        if (now - rec.stateTime) > waitLimit then
                            if IsCoronerEnabled() then
                                TBMG_EMERGENCY.DispatchCoronerVan(rec, true)
                            else
                                rec.state = "resolved"
                            end
                        end
                    end

                elseif rec.state == "coroner_dispatched" then
                    if not IsValid(rag) then
                        rec.state = "resolved"
                    elseif (not IsValid(rec.coronerVan) or rec.coronerVan.IsDestroyed) and (now - rec.stateTime) > 50 then
                        rec.coronerVan    = NULL
                        rec.coronerCalled = false
                        rec.state         = "waiting_coroner"
                        rec.stateTime     = now
                    end
                end
            end
        end

        -- --------------------------------------------------------------------
        -- B. EMS PARAMEDICS AI (Multi-Body Triage -> Revive OR Batch Coroner)
        -- --------------------------------------------------------------------
        for i = #ActiveMedics, 1, -1 do
            local m = ActiveMedics[i]
            if not IsValid(m) or m:Health() <= 0 then
                if m and m.AssignedBody and m.AssignedBody.claimedByMedic == m then
                    m.AssignedBody.claimedByMedic = nil
                end
                if m and m.IsReportingCoroner and IsValid(m.HomeAmbulance) then
                    m.HomeAmbulance.CoronerReportInProgress = false
                end
                table.remove(ActiveMedics, i)
            else
                local rec = m.AssignedBody
                local isFem = string.find(string.lower(m:GetModel() or ""), "female") ~= nil
                local voDir = isFem and "vo/npc/female01/" or "vo/npc/male01/"

                if m.MedicState == "goto_body" then
                    if not rec or not IsValid(rec.ragdoll) or rec.triageDone
                       or rec.state == "resolved" or rec.state == "revived"
                       or rec.state == "waiting_coroner" or rec.state == "coroner_dispatched" then
                        AdvanceMedicAfterBody(m, now, voDir)
                    else
                        local rPos = rec.ragdoll:GetPos()
                        local d = m:GetPos():Distance(rPos)
                        if d <= 102 or (now - (m.StateStart or m.SpawnTime) > 22) then
                            m.MedicState = "treating"
                            m.TreatStart = now
                            m.StateStart = now
                            StartScriptedPose(m, KNEEL_SEQS)
                            m:SetNWBool("TBMG_MedicKneeling", true)
                            TBMG_EMS.Arrive(m, rec, now)
                        else
                            m:SetLastPosition(rPos)
                            m:SetSchedule(SCHED_FORCED_GO_RUN)
                        end
                    end

                elseif m.MedicState == "sizeup" or m.MedicState == "look_around" or m.MedicState == "fetch_partner" then
                    TBMG_EMS.Crew(m, now)

                elseif m.MedicState == "treating" then
                    if not rec or rec.state == "resolved" then
                        StopScriptedPose(m)
                        m:SetNWBool("TBMG_MedicKneeling", false)
                        AdvanceMedicAfterBody(m, now, voDir)
                    elseif rec.triageDone then
                        -- Partner medic mirrors the lead medic's outcome cleanly
                        StopScriptedPose(m)
                        m:SetNWBool("TBMG_MedicKneeling", false)
                        if rec.state == "awaiting_transport" or (rec.state == "revived" and (IsValid(rec.survivor) or rec.onStretcher)) then
                            m.MedicState = "check_survivor"
                            m.StateStart = now
                            FacePosition(m, IsValid(rec.survivor) and rec.survivor:GetPos() or rec.patientPos)
                        else
                            m.MedicState = "disappointed_look"
                            m.StateStart = now
                            if IsValid(rec.ragdoll) then FacePosition(m, rec.ragdoll:GetPos()) end
                            m:SetNWFloat("TBMG_DisappointedUntil", now + 1.8)
                        end
                    elseif not IsValid(rec.ragdoll) then
                        StopScriptedPose(m)
                        m:SetNWBool("TBMG_MedicKneeling", false)
                        AdvanceMedicAfterBody(m, now, voDir)
                    else
                        FacePosition(m, TBMG_EMS.ChestPos(rec.ragdoll))
                        MaintainScriptedPose(m)

                        if TBMG_EMS.Treat(m, rec, now) then
                            StopScriptedPose(m)
                            m:SetNWBool("TBMG_MedicKneeling", false)

                            if m.IsLeadMedic or not rec.triageDone then
                                rec.triageDone = true
                                rec.claimedByMedic = nil
                                if IsValid(m.HomeAmbulance) then
                                    m.HomeAmbulance.HandledBodiesCount = (m.HomeAmbulance.HandledBodiesCount or 0) + 1
                                else
                                    m.HandledBodiesCount = (m.HandledBodiesCount or 0) + 1
                                end

                                local rPos = rec.ragdoll:GetPos()
                                local survived = (math.random() < GetEMSReviveChance())

                                local ride = m.HomeAmbulance
                                TBMG_EMS.Result(rec, survived)
                                if survived and IsValid(ride) and not ride.IsDestroyed and not ride.BailedOut
                                   and not ride.StretcherPatient then
                                    -- OUTCOME A: they have a pulse and go to hospital on the stretcher
                                    rec.state      = "revived"
                                    rec.onStretcher = true
                                    rec.patientPos = rPos
                                    ride.StretcherPatient = rec
                                    m:EmitSound("items/smallmedkit1.wav", 78, 105)
                                    NotifyNearbyPlayers(rPos, 1300, "[EMS Paramedic] We got a pulse! Get the stretcher, this one's going to hospital.")
                                    m.MedicState = "check_survivor"
                                    m.StateStart = now
                                elseif survived and IsValid(ride) and not ride.IsDestroyed and not ride.BailedOut then
                                    -- a second survivor: another ambulance comes for this one
                                    TBMG_EMS.NeedPickup(rec, ride)
                                    m:EmitSound("items/smallmedkit1.wav", 78, 105)
                                    m.MedicState = "check_survivor"
                                    m.StateStart = now
                                elseif survived then
                                    -- OUTCOME A without a free ambulance: they get up and walk it off
                                    local survivor = SpawnRevivedSurvivor(rec, rPos)
                                    rec.ragdoll:Remove()
                                    rec.state    = "revived"
                                    rec.survivor = survivor
                                    rec.goingToHospital = false

                                    m:EmitSound("items/smallmedkit1.wav", 78, 105)
                                    if IsValid(survivor) then
                                        FacePosition(survivor, m:GetPos())
                                        StartScriptedPose(survivor, SIT_SEQS)
                                        local sFem = string.find(string.lower(survivor:GetModel() or ""), "female") ~= nil
                                        survivor:EmitSound(sFem and "vo/npc/female01/ow01.wav" or "vo/npc/male01/ow01.wav", 76, 100)

                                        table.insert(ActiveSurvivors, {
                                            npc        = survivor,
                                            ambulance  = m.HomeAmbulance,
                                            state      = "sitting",
                                            stateStart = now,
                                            sitDuration = 4.2,
                                            goHospital = rec.goingToHospital,
                                        })
                                        if rec.goingToHospital and IsValid(m.HomeAmbulance) then
                                            m.HomeAmbulance.HospitalTransport = true
                                            if m.HomeAmbulance.AddWaitingPatient then
                                                m.HomeAmbulance:AddWaitingPatient(survivor)
                                            else
                                                m.HomeAmbulance.WaitingForPatient = survivor
                                            end
                                        end
                                    end

                                    NotifyNearbyPlayers(rPos, 1300, "[EMS Paramedic] We got a pulse! Sit tight a couple seconds while we make sure you're okay.")
                                    m.MedicState = "check_survivor"
                                    m.StateStart = now
                                else
                                    -- OUTCOME B: COULD NOT SAVE THEM -> QUEUE FOR CORONER & CHECK REMAINING SCENE PATIENTS!
                                    rec.state     = "waiting_coroner"
                                    rec.stateTime = now
                                    QueuePendingCoronerBody(m, rec)
                                    FacePosition(m, rPos)
                                    m:SetNWFloat("TBMG_DisappointedUntil", now + 2.0)
                                    m:EmitSound(voDir .. (math.random(1, 2) == 1 and "ohno.wav" or "sorry01.wav"), 78, 96)

                                    local anchorPos = (IsValid(m.HomeAmbulance) and m.HomeAmbulance:GetPos()) or m:GetPos()
                                    local morePatients = TBMG_EMERGENCY.FindNextBodyForMedic(anchorPos, m, rec, EMS_SCENE_RADIUS) ~= nil
                                    if morePatients then
                                        NotifyNearbyPlayers(rPos, 1300, "[EMS Paramedic] Couldn't save this one... moving to check the other patients on scene.")
                                    else
                                        NotifyNearbyPlayers(rPos, 1300, "[EMS Paramedic] Couldn't save them... going to tell MCPD to call The Coroner.")
                                    end
                                    m.MedicState = "disappointed_look"
                                    m.StateStart = now
                                end
                            end
                        end
                    end

                elseif m.MedicState == "check_survivor" then
                    -- Stay right beside the sitting revived civilian for ~4.2s to verify they're OK
                    local surv = rec and rec.survivor
                    if IsValid(surv) and surv:Health() > 0 then
                        FacePosition(m, surv:GetPos())
                        m:SetSchedule(SCHED_IDLE_STAND)
                    end
                    if (now - (m.StateStart or now)) >= (rec and rec.onStretcher and 1.5 or 4.2)
                       or not (IsValid(surv) or (rec and rec.onStretcher)) then
                        if m.IsLeadMedic and IsValid(surv) then
                            if rec and rec.goingToHospital and IsValid(m.HomeAmbulance) then
                                NotifyNearbyPlayers(m:GetPos(), 1300, "[EMS Paramedic] Let's get you to the hospital — come with us to the ambulance.")
                                m:EmitSound(voDir .. "letsgo01.wav", 75, 100)
                            else
                                NotifyNearbyPlayers(m:GetPos(), 1300, "[EMS Paramedic] Looks like you'll be alright! Take it easy out there.")
                                m:EmitSound(voDir .. "ok01.wav", 75, 100)
                            end
                        end
                        AdvanceMedicAfterBody(m, now, voDir)
                    end

                elseif m.MedicState == "disappointed_look" then
                    if rec and IsValid(rec.ragdoll) then
                        FacePosition(m, rec.ragdoll:GetPos())
                    end
                    m:SetSchedule(SCHED_IDLE_STAND)
                    if (now - (m.StateStart or now)) >= 1.6 then
                        AdvanceMedicAfterBody(m, now, voDir)
                    end

                elseif m.MedicState == "tell_officer_coroner" then
                    local cop   = m.TargetOfficer
                    local copOk = IsValid(cop) and cop:Health() > 0
                    local amb   = m.HomeAmbulance
                    local ambOk = IsValid(amb) and not amb.IsDestroyed and not amb.BailedOut
                    local batch = CollectPendingCoronerBodies(m)
                    if #batch == 0 and m.CoronerBatch then
                        for _, bRec in ipairs(m.CoronerBatch) do
                            if bRec and IsValid(bRec.ragdoll) and not bRec.coronerCalled and bRec.state ~= "resolved" and bRec.state ~= "revived" then
                                table.insert(batch, bRec)
                            end
                        end
                    end

                    if #batch == 0 then
                        if ambOk then amb.CoronerReportInProgress = false end
                        m.IsReportingCoroner = false
                        m.TargetOfficer      = nil
                        m.CoronerBatch       = nil
                        AdvanceMedicAfterBody(m, now, voDir)
                    elseif not copOk or (now - (m.StateStart or now)) > 14 then
                        DispatchCoronerForBatch(batch)
                        if ambOk then amb.CoronerReportInProgress = false end
                        m.IsReportingCoroner = false
                        m.TargetOfficer      = nil
                        m.CoronerBatch       = nil
                        AdvanceMedicAfterBody(m, now, voDir)
                    else
                        local d = m:GetPos():Distance(cop:GetPos())
                        if d <= 165 then
                            FacePosition(m, cop:GetPos())
                            m:EmitSound(voDir .. "civilprotection01.wav", 76, 98)
                            local reportLine = (#batch > 1)
                                and ("[EMS Paramedic] Officer, we couldn't save " .. #batch .. " of them — you need to call The Coroner in.")
                                or "[EMS Paramedic] Officer, we couldn't save them — you need to call The Coroner in."
                            NotifyNearbyPlayers(cop:GetPos(), 1400, reportLine)

                            local firstRag = batch[1] and batch[1].ragdoll
                            local bodyPos  = IsValid(firstRag) and firstRag:GetPos() or cop:GetPos()
                            cop:SetSchedule(SCHED_IDLE_STAND)
                            FacePosition(cop, bodyPos)
                            cop:SetNWFloat("TBMG_DisappointedUntil", now + 3.0)
                            cop:EmitSound("npc/metropolice/vo/ten4.wav", 80, 96)

                            local batchRef = batch
                            local copRef   = cop
                            local ambRef   = amb
                            local scenePos = bodyPos
                            timer.Simple(1.6, function()
                                local liveBatch = {}
                                local seen = {}
                                for _, bRec in ipairs(batchRef) do
                                    if bRec and IsValid(bRec.ragdoll) and not bRec.coronerCalled and bRec.state ~= "resolved" and bRec.state ~= "revived" then
                                        seen[bRec] = true
                                        table.insert(liveBatch, bRec)
                                    end
                                end
                                for _, bRec in ipairs(CollectPendingCoronerBodies(nil, scenePos)) do
                                    if not seen[bRec] then
                                        seen[bRec] = true
                                        table.insert(liveBatch, bRec)
                                    end
                                end
                                if IsValid(ambRef) then
                                    ambRef.CoronerReportInProgress = false
                                end
                                if #liveBatch == 0 then return end
                                local lookPos = IsValid(liveBatch[1].ragdoll) and liveBatch[1].ragdoll:GetPos() or scenePos
                                if IsValid(copRef) and copRef:Health() > 0 then
                                    FacePosition(copRef, lookPos)
                                    copRef:EmitSound("npc/metropolice/vo/copy.wav", 78, 96)
                                end
                                NotifyNearbyPlayers(lookPos, 1600, "[MCPD Officer] Copy... Dispatch, we need a detective and The Coroner at this scene.")
                                DispatchCoronerForBatch(liveBatch)
                            end)

                            m.IsReportingCoroner = false
                            m.TargetOfficer      = nil
                            m.CoronerBatch       = nil
                            AdvanceMedicAfterBody(m, now, voDir)
                        else
                            m:SetLastPosition(cop:GetPos())
                            m:SetSchedule(SCHED_FORCED_GO_RUN)
                        end
                    end

                elseif m.MedicState == "return_vehicle" then
                    local amb = m.HomeAmbulance
                    if not IsValid(amb) or amb.IsDestroyed or amb.BailedOut then
                        m.MedicState = "idle"
                    else
                        local redirected = false
                        if now >= (m.NextReturnScan or 0) then
                            m.NextReturnScan = now + 0.8
                            if TBMG_EMERGENCY.ClaimNextBodyForMedic(m) then
                                NotifyNearbyPlayers(m:GetPos(), 1100, "[EMS Paramedic] Spotted another patient on scene — heading over!")
                                redirected = true
                            end
                        end
                        if amb.StretcherPatient or IsValid(amb.StretcherJob) then
                            -- the ambulance starts the stretcher run once both medics are free
                            if not redirected and m:GetPos():DistToSqr(amb:GetPos()) > 220 * 220 then
                                m:SetLastPosition(amb:GetPos())
                                m:SetSchedule(SCHED_FORCED_GO_RUN)
                            end
                        elseif not redirected then
                            local d = m:GetPos():Distance(amb:GetPos())
                            if d <= 190 or (now - (m.StateStart or m.SpawnTime) > 26) then
                                m:Remove()
                                table.remove(ActiveMedics, i)
                            else
                                m:SetLastPosition(amb:GetPos())
                                m:SetSchedule(SCHED_FORCED_GO_RUN)
                            end
                        end
                    end

                elseif m.MedicState == "idle" then
                    -- Standalone spawned paramedic responds to any nearby unclaimed body not yet triaged!
                    TBMG_EMERGENCY.ClaimNextBodyForMedic(m)
                end
            end
        end

        -- --------------------------------------------------------------------
        -- B2. REVIVED SURVIVORS (Sit ~4.2s -> Walk Off OR Board Ambulance to Hospital)
        -- --------------------------------------------------------------------
        for i = #ActiveSurvivors, 1, -1 do
            local sv = ActiveSurvivors[i]
            local npc = sv.npc
            if not IsValid(npc) or npc:Health() <= 0 then
                if IsValid(sv.ambulance) then
                    if sv.ambulance.RemoveWaitingPatient then
                        sv.ambulance:RemoveWaitingPatient(npc)
                    elseif sv.ambulance.WaitingForPatient == npc then
                        sv.ambulance.WaitingForPatient = nil
                    end
                end
                table.remove(ActiveSurvivors, i)
            elseif sv.state == "sitting" then
                MaintainScriptedPose(npc)
                if (now - sv.stateStart) >= (sv.sitDuration or 4.2) then
                    StopScriptedPose(npc)
                    local sFem = string.find(string.lower(npc:GetModel() or ""), "female") ~= nil
                    local sVo  = sFem and "vo/npc/female01/" or "vo/npc/male01/"
                    if sv.goHospital and IsValid(sv.ambulance) and not sv.ambulance.IsDestroyed and not sv.ambulance.BailedOut then
                        sv.state      = "board_ambulance"
                        sv.stateStart = now
                        npc:EmitSound(sVo .. "ok01.wav", 75, 100)
                        npc:SetLastPosition(sv.ambulance:GetPos())
                        npc:SetSchedule(SCHED_FORCED_GO)
                    else
                        npc:EmitSound(sVo .. "thanks01.wav", 75, 100)
                        npc:SetSchedule(SCHED_IDLE_WANDER)
                        if IsValid(sv.ambulance) then
                            if sv.ambulance.RemoveWaitingPatient then
                                sv.ambulance:RemoveWaitingPatient(npc)
                            elseif sv.ambulance.WaitingForPatient == npc then
                                sv.ambulance.WaitingForPatient = nil
                            end
                        end
                        table.remove(ActiveSurvivors, i)
                    end
                end
            elseif sv.state == "board_ambulance" then
                local amb = sv.ambulance
                if not IsValid(amb) or amb.IsDestroyed or amb.BailedOut then
                    npc:SetSchedule(SCHED_IDLE_WANDER)
                    table.remove(ActiveSurvivors, i)
                else
                    local d = npc:GetPos():Distance(amb:GetPos())
                    if d <= 200 or (now - sv.stateStart) > 18 then
                        amb:EmitSound("doors/door_metal_medium_close1.wav", 75, 102, 0.7)
                        if amb.RemoveWaitingPatient then
                            amb:RemoveWaitingPatient(npc)
                        elseif amb.WaitingForPatient == npc then
                            amb.WaitingForPatient = nil
                        end
                        NotifyNearbyPlayers(amb:GetPos(), 1400, "[TBMG EMS] Patient loaded into Ambulance — heading to the hospital!")
                        npc:Remove()
                        table.remove(ActiveSurvivors, i)
                    else
                        npc:SetLastPosition(amb:GetPos())
                        npc:SetSchedule(SCHED_FORCED_GO)
                    end
                end
            end
        end

        -- --------------------------------------------------------------------
        -- B3. MCPD CORONER OFFICER AI (Multi-Body Recovery: Drag BY THE HAND -> Load Van)
        -- --------------------------------------------------------------------
        for i = #ActiveCoroners, 1, -1 do
            local c = ActiveCoroners[i]
            if not IsValid(c) or c:Health() <= 0 then
                if c and c.AssignedBody and c.AssignedBody.claimedByCoroner == c then
                    c.AssignedBody.claimedByCoroner = nil
                end
                table.remove(ActiveCoroners, i)
            else
                local rec = c.AssignedBody
                local van = c.HomeCoronerVan
                local vanOk = IsValid(van) and not van.IsDestroyed and not van.BailedOut

                if c.CoronerState == "goto_body" then
                    if not rec or not IsValid(rec.ragdoll) or rec.state == "resolved" then
                        if rec and rec.claimedByCoroner == c then rec.claimedByCoroner = nil end
                        c.AssignedBody = nil
                        if not TBMG_EMERGENCY.ClaimNextBodyForCoroner(c) then
                            c.CoronerState = vanOk and "return_van" or "idle"
                            c.StateStart   = now
                        end
                    else
                        local rPos = rec.ragdoll:GetPos()
                        local d = c:GetPos():Distance(rPos)
                        if d <= 100 or (now - (c.StateStart or c.SpawnTime) > 22) then
                            c.CoronerState = "inspect_body"
                            c.StateStart   = now
                            c:SetSchedule(SCHED_IDLE_STAND)
                            FacePosition(c, rPos)
                            c:SetNWFloat("TBMG_DisappointedUntil", now + 2.0)
                            c:EmitSound("npc/metropolice/vo/copy.wav", 75, 95)
                        else
                            c:SetLastPosition(rPos)
                            c:SetSchedule(SCHED_FORCED_GO)
                        end
                    end

                elseif c.CoronerState == "inspect_body" then
                    if not rec or not IsValid(rec.ragdoll) or rec.state == "resolved" then
                        if rec and rec.claimedByCoroner == c then rec.claimedByCoroner = nil end
                        c.AssignedBody = nil
                        if not TBMG_EMERGENCY.ClaimNextBodyForCoroner(c) then
                            c.CoronerState = vanOk and "return_van" or "idle"
                            c.StateStart   = now
                        end
                    else
                        FacePosition(c, rec.ragdoll:GetPos())
                        c:SetSchedule(SCHED_IDLE_STAND)
                        if (now - (c.StateStart or now)) >= 1.9 then
                            c.CoronerState = "dragging_body"
                            c.StateStart   = now
                            c.DragPhysIdx  = FindRagdollHandPhysIndex(rec.ragdoll)
                            c.DragStartPos = rec.ragdoll:GetPos()
                            rec.ragdoll:SetCollisionGroup(COLLISION_GROUP_WEAPON)
                            c:EmitSound("physics/body/body_medium_impact_soft5.wav", 68, 95, 0.55)
                            NotifyNearbyPlayers(rec.ragdoll:GetPos(), 1200, "[The Coroner] MCPD Coroner Officer is dragging the body to the van...")
                        end
                    end

                elseif c.CoronerState == "dragging_body" then
                    if not rec or not IsValid(rec.ragdoll) or rec.state == "resolved" then
                        if rec and rec.claimedByCoroner == c then rec.claimedByCoroner = nil end
                        c.AssignedBody = nil
                        if not TBMG_EMERGENCY.ClaimNextBodyForCoroner(c) then
                            c.CoronerState = vanOk and "return_van" or "idle"
                            c.StateStart   = now
                        end
                    elseif vanOk then
                        local nose = TBMG_TRAFFIC and TBMG_TRAFFIC.GetJeepAxes(van) or -van:GetRight()
                        local rearDoorPos = van:GetPos() - nose * 132
                        local d = c:GetPos():Distance(rearDoorPos)
                        if d <= 135 or c:GetPos():Distance(van:GetPos()) <= 180 or (now - (c.StateStart or now)) >= 22 then
                            -- Load body into the back of The Coroner van!
                            rec.ragdoll:Remove()
                            rec.state            = "resolved"
                            rec.claimedByCoroner = nil
                            van.BodyLoaded       = true
                            van.LoadedCount      = (van.LoadedCount or 0) + 1
                            van:EmitSound("doors/door_metal_medium_close1.wav", 80, 92, 0.9)
                            c.AssignedBody = nil

                            -- Check if more unrevived bodies are still waiting at this exact scene!
                            if TBMG_EMERGENCY.ClaimNextBodyForCoroner(c) then
                                NotifyNearbyPlayers(van:GetPos(), 1400, "[The Coroner] Body #" .. van.LoadedCount .. " loaded — heading back out for the next body on scene.")
                            else
                                local doneMsg = (van.LoadedCount > 1)
                                    and ("[The Coroner] All " .. van.LoadedCount .. " bodies loaded into Coroner Van — scene cleaned up for MCPD.")
                                    or "[The Coroner] Body loaded into Coroner Van — scene cleaned up for MCPD."
                                NotifyNearbyPlayers(van:GetPos(), 1400, doneMsg)
                                c.CoronerState = "return_van"
                                c.StateStart   = now
                            end
                        else
                            c:SetLastPosition(rearDoorPos)
                            c:SetSchedule(SCHED_FORCED_GO)
                        end
                    else
                        -- Standalone Coroner Officer without a van: drags body briefly then clears it
                        if (now - (c.StateStart or now)) >= 4.0 then
                            rec.ragdoll:Remove()
                            rec.state            = "resolved"
                            rec.claimedByCoroner = nil
                            c:EmitSound("items/ammocrate_close.wav", 74, 96)
                            NotifyNearbyPlayers(c:GetPos(), 1200, "[The Coroner] Body bagged and cleared from the scene.")
                            c.AssignedBody = nil
                            if not TBMG_EMERGENCY.ClaimNextBodyForCoroner(c) then
                                c.CoronerState = "idle"
                                c.StateStart   = now
                            end
                        else
                            local dragDest = (c.DragStartPos or c:GetPos()) + c:GetForward() * 140
                            c:SetLastPosition(dragDest)
                            c:SetSchedule(SCHED_FORCED_GO)
                        end
                    end

                elseif c.CoronerState == "return_van" then
                    if not vanOk then
                        c.CoronerState = "idle"
                    else
                        local redirected = false
                        if now >= (c.NextReturnScan or 0) then
                            c.NextReturnScan = now + 0.8
                            if TBMG_EMERGENCY.ClaimNextBodyForCoroner(c) then
                                NotifyNearbyPlayers(c:GetPos(), 1200, "[The Coroner] Spotted another body on scene — heading over.")
                                redirected = true
                            end
                        end
                        if not redirected then
                            local d = c:GetPos():Distance(van:GetPos())
                            if d <= 200 or (now - (c.StateStart or now)) >= 14 then
                                c:Remove()
                                table.remove(ActiveCoroners, i)
                            else
                                c:SetLastPosition(van:GetPos())
                                c:SetSchedule(SCHED_FORCED_GO)
                            end
                        end
                    end

                elseif c.CoronerState == "idle" then
                    -- Standalone Coroner Officer responds to nearby unrevived/waiting bodies!
                    TBMG_EMERGENCY.ClaimNextBodyForCoroner(c)
                end
            end
        end
    end

    -- ------------------------------------------------------------------------
    -- C. FIRE DETECTION, AUTO FIRE TRUCK DISPATCH, & FIREFIGHTER WATER HOSE AI
    -- ------------------------------------------------------------------------
    if now >= NextFireTick then
        NextFireTick = now + 0.50

        -- 1. Monitor active fires and auto-dispatch Fire Truck after 2.2s burn time
        if IsFireDispatchEnabled() then
            local seenNow = {}
            for _, ent in ipairs(ents.GetAll()) do
                if IsValid(ent) then
                    local cls = ent:GetClass()
                    local isFire = (cls == "env_fire" or cls == "entityflame")
                    local isBurning = (not isFire) and ent:IsOnFire() and not ent.IsFirefighter and not ent.IsFireTruck
                    if isFire or isBurning then
                        local idx = ent:EntIndex()
                        seenNow[idx] = true
                        if not FireSightings[idx] then
                            FireSightings[idx] = now
                        elseif (now - FireSightings[idx]) >= 2.2 then
                            FireSightings[idx] = now + 18.0 -- Prevent spam
                            TBMG_EMERGENCY.DispatchFireTruck(ent:GetPos(), true)
                        end
                    end
                end
            end
            for idx, _ in pairs(FireSightings) do
                if not seenNow[idx] then FireSightings[idx] = nil end
            end
        end

        -- 2. Update active Firefighters
        for i = #ActiveFiremen, 1, -1 do
            local ff = ActiveFiremen[i]
            if not IsValid(ff) or ff:Health() <= 0 then
                table.remove(ActiveFiremen, i)
            else
                if ff:IsOnFire() then ff:Extinguish() end

                local fireEnt, firePos, fireDist = TBMG_EMERGENCY.FindNearestFire(ff:GetPos(), 1300)
                if IsValid(fireEnt) and firePos then
                    if fireDist <= 280 then
                        -- Hold position and spray pressurized water stream at the flames!
                        ff:SetSchedule(SCHED_IDLE_STAND)
                        local aimAng = (firePos - ff:GetPos()):Angle()
                        ff:SetAngles(Angle(0, aimAng.y, 0))
                        ff:SetNWBool("TBMG_SprayingWater", true)
                        ff:SetNWVector("TBMG_WaterTarget", firePos + Vector(0, 0, 18))

                        if ff.SprayStart == 0 then
                            ff.SprayStart = now
                        end
                        if now >= (ff.LastSpraySnd or 0) then
                            ff.LastSpraySnd = now + 0.85
                            ff:EmitSound("ambient/water/water_spray1.wav", 76, math.random(95, 112), 0.55)
                        end

                        -- Water splash particles at target
                        local ed = EffectData()
                        ed:SetOrigin(firePos + Vector(0, 0, 14))
                        ed:SetScale(3.5)
                        util.Effect("watersplash", ed, true, true)

                        if (now - ff.SprayStart) >= 2.2 then
                            ExtinguishFiresNear(firePos, 195)
                            ff.SprayStart = 0
                        end
                    else
                        ff:SetNWBool("TBMG_SprayingWater", false)
                        ff.SprayStart = 0
                        ff:SetLastPosition(firePos)
                        ff:SetSchedule(SCHED_FORCED_GO_RUN)
                    end
                else
                    -- No active fires nearby! Turn off hose & return to Fire Truck if deployed
                    ff:SetNWBool("TBMG_SprayingWater", false)
                    ff.SprayStart = 0

                    local trk = ff.HomeFireTruck
                    if IsValid(trk) and not trk.IsDestroyed and not trk.BailedOut then
                        local d = ff:GetPos():Distance(trk:GetPos())
                        if d <= 200 or (now - ff.SpawnTime > 55) then
                            ff:Remove()
                            table.remove(ActiveFiremen, i)
                        else
                            ff:SetLastPosition(trk:GetPos())
                            ff:SetSchedule(SCHED_FORCED_GO_RUN)
                        end
                    end
                end
            end
        end
    end
end)

-- ============================================================================
-- 6. CONSOLE COMMANDS (Context Menu Buttons & Admin Testing)
-- ============================================================================

concommand.Add("tbmg_dispatch_ambulance", function(ply)
    if IsValid(ply) and not ply:IsAdmin() and not game.SinglePlayer() then return end
    local targetPos = IsValid(ply) and ply:GetEyeTrace().HitPos or Vector(0, 0, 0)
    -- Prefer dispatching to an active untriaged dead body if one exists
    local rec = nil
    for _, b in ipairs(DeadBodies) do
        if IsValid(b.ragdoll) and not b.triageDone and b.state ~= "resolved" and b.state ~= "revived" then
            rec = b
            break
        end
    end
    local amb, reused = NULL, false
    if rec then
        amb, reused = TBMG_EMERGENCY.DispatchAmbulance(rec, false)
    else
        local spPos, spAng = FindEmergencyVehicleSpawn(targetPos, 750, 1400)
        amb = TBMG_EMERGENCY.SpawnAmbulance(spPos, spAng, nil, false)
        if IsValid(amb) then
            amb.DispatchPos       = targetPos
            amb.DispatchStartTime = CurTime()
            amb.DispatchState     = "enroute"
            amb:StartSiren()
        end
    end
    if IsValid(ply) then
        if reused then
            ply:ChatPrint("[TBMG EMS] An EMS Ambulance is already responding to that scene — added the patient to its crew.")
        else
            ply:ChatPrint("[TBMG EMS] Dispatched an EMS Ambulance to " .. (rec and "active body scene!" or "your crosshair!"))
        end
    end
end)

concommand.Add("tbmg_dispatch_firetruck", function(ply)
    if IsValid(ply) and not ply:IsAdmin() and not game.SinglePlayer() then return end
    local targetPos = IsValid(ply) and ply:GetEyeTrace().HitPos or Vector(0, 0, 0)
    local _, firePos = TBMG_EMERGENCY.FindNearestFire(targetPos, 4000)
    local dest = firePos or targetPos
    local spPos, spAng = FindEmergencyVehicleSpawn(dest, 750, 1400)
    TBMG_EMERGENCY.SpawnFireTruck(spPos, spAng, dest, false)
    if IsValid(ply) then
        ply:ChatPrint("[TBMG Fire Dept] Dispatched a Fire Truck to " .. (firePos and "nearest active fire!" or "your crosshair!"))
    end
end)

concommand.Add("tbmg_dispatch_coroner", function(ply)
    if IsValid(ply) and not ply:IsAdmin() and not game.SinglePlayer() then return end
    local targetPos = IsValid(ply) and ply:GetEyeTrace().HitPos or Vector(0, 0, 0)
    local rec = nil
    for _, b in ipairs(DeadBodies) do
        if IsValid(b.ragdoll) and b.state ~= "resolved" and b.state ~= "revived" then
            rec = b
            break
        end
    end
    local van, reused = NULL, false
    if rec then
        van, reused = TBMG_EMERGENCY.DispatchCoronerVan(rec, false)
    else
        local spPos, spAng = FindEmergencyVehicleSpawn(targetPos, 750, 1400)
        van = TBMG_EMERGENCY.SpawnCoronerVan(spPos, spAng, nil, false)
        if IsValid(van) then
            van.DispatchPos       = targetPos
            van.DispatchStartTime = CurTime()
            van.DispatchState     = "enroute"
            van:StartFlashers()
        end
    end
    if IsValid(ply) then
        if reused then
            ply:ChatPrint("[The Coroner] A Coroner Van is already responding to that scene — added the body to its pickup list.")
        else
            ply:ChatPrint("[The Coroner] Dispatched MCPD Coroner Van to " .. (rec and "active body scene!" or "your crosshair!"))
        end
    end
end)

concommand.Add("tbmg_clear_emergency", function(ply)
    if IsValid(ply) and not ply:IsAdmin() and not game.SinglePlayer() then return end
    local count = 0
    for _, cls in ipairs({ "ent_tbmg_ambulance", "ent_tbmg_firetruck", "ent_tbmg_coroner_van", "ent_tbmg_detective_car" }) do
        for _, ent in ipairs(ents.FindByClass(cls)) do
            if IsValid(ent) then ent:Remove() count = count + 1 end
        end
    end
    for _, ent in ipairs(ents.FindByClass("npc_citizen")) do
        if IsValid(ent) and (ent.IsEMSParamedic or ent.IsFirefighter) then
            ent:Remove()
            count = count + 1
        end
    end
    for _, ent in ipairs(ents.FindByClass("npc_metropolice")) do
        if IsValid(ent) and ent.IsCoronerOfficer then
            ent:Remove()
            count = count + 1
        end
    end
    for i = #DeadBodies, 1, -1 do
        local rec = DeadBodies[i]
        if rec and IsValid(rec.ragdoll) then
            rec.ragdoll:Remove()
            count = count + 1
        end
        table.remove(DeadBodies, i)
    end
    ActiveMedics    = {}
    ActiveFiremen   = {}
    ActiveSurvivors = {}
    ActiveCoroners  = {}
    if IsValid(ply) then
        ply:ChatPrint("[TBMG Emergency] Cleared " .. count .. " emergency units, vehicles, & ragdolls.")
    end
end)
