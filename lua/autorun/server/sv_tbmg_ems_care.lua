--[[===========================================================================
    TBMG EMS patient care, on top of the dispatcher in sv_tbmg_emergency.lua
    ---------------------------------------------------------------------------
    - One paramedic gets out first, looks over the body and looks around.
      Two patients: they run back for their partner. One: they call them over.
    - Every patient: breathing / pulse check, heart monitor on, then CPR.
    - Two survivors: a second ambulance comes just to collect the second one,
      and the first crew waits until it is there.
    - A patrolling ambulance that sees a body pulls over, reported or not.
===========================================================================--]]

if not SERVER then return end

TBMG_EMS = TBMG_EMS or {}

local ASSESS_TIME, MONITOR_TIME, CPR_TIME = 3.0, 2.4, 8.0
local PATROL_SIGHT = 700

local function Say(ent, text)
    if TBMG_EMERGENCY and TBMG_EMERGENCY.Announce then
        TBMG_EMERGENCY.Announce(ent:GetPos(), "[EMS Paramedic] " .. text)
    end
end

local function Voice(npc, line)
    local fem = string.find(string.lower(npc:GetModel() or ""), "female") ~= nil
    npc:EmitSound((fem and "vo/npc/female01/" or "vo/npc/male01/") .. line, 76, 100)
end

local function AmbOk(amb)
    return IsValid(amb) and not amb.IsDestroyed and not amb.BailedOut
end

local function Alive(npc)
    return IsValid(npc) and npc:Health() > 0
end

local function FaceTo(npc, pos)
    local d = pos - npc:GetPos()
    d.z = 0
    if d:LengthSqr() > 4 then npc:SetAngles(Angle(0, d:Angle().y, 0)) end
end

local function RunTo(npc, pos)
    npc:SetLastPosition(pos)
    npc:SetSchedule(SCHED_FORCED_GO_RUN)
end

-- ----------------------------------------------------------------- the body
local function BonePos(rag, name)
    local bone = rag:LookupBone(name)
    if not bone then return nil end
    local pos = rag:GetBonePosition(bone)
    if not pos or pos:DistToSqr(rag:GetPos()) < 0.01 then return nil end
    return pos
end

function TBMG_EMS.ChestPos(rag)
    return BonePos(rag, "ValveBiped.Bip01_Spine2") or rag:WorldSpaceCenter()
end

--- Flat direction the patient lies in, towards the head
function TBMG_EMS.BodyAxis(rag)
    local head, hips = BonePos(rag, "ValveBiped.Bip01_Head1"), BonePos(rag, "ValveBiped.Bip01_Pelvis")
    local d = (head and hips) and (head - hips) or rag:GetForward()
    d.z = 0
    if d:LengthSqr() < 1 then return Vector(1, 0, 0) end
    return d:GetNormalized()
end

local function OnGround(pos, rag)
    local tr = util.TraceLine({ start = pos + Vector(0, 0, 40), endpos = pos - Vector(0, 0, 120),
        mask = MASK_SOLID_BRUSHONLY, filter = { rag } })
    if tr.Hit and not tr.StartSolid then return tr.HitPos end
    return nil
end

--- Kneel right beside the chest; a second paramedic takes the other side
local function Kneel(medic, rec)
    local rag = rec.ragdoll
    local chest, axis = TBMG_EMS.ChestPos(rag), TBMG_EMS.BodyAxis(rag)
    local side = Vector(-axis.y, axis.x, 0)
    local care = rec.care
    if care.medic ~= medic and care.side then
        side = side * -care.side
    else
        local mine = (medic:GetPos() - chest):Dot(side) >= 0 and 1 or -1
        care.side = mine
        side = side * mine
    end
    local spot = OnGround(chest + side * 25, rag)
    if spot and math.abs(spot.z - chest.z) < 40 then medic:SetPos(spot + Vector(0, 0, 2)) end
    FaceTo(medic, chest)
end

-- ----------------------------------------------------------------- treating
--- The paramedic has reached the patient
function TBMG_EMS.Arrive(medic, rec, now)
    local fresh = not rec.care
    rec.care = rec.care or {}
    if not Alive(rec.care.medic) or rec.care.medic.AssignedBody ~= rec then
        rec.care.medic, rec.care.stageStart = medic, now
    end
    rec.care.stage = rec.care.stage or "assess"
    if TBMG_SYNC then TBMG_SYNC.SetFlag(medic, TBMG_SYNC.F_MEDIC_CPR, false) end
    Kneel(medic, rec)
    if fresh then Say(medic, "Checking for breathing and a pulse...") end
end

local function PlaceMonitor(rec)
    local rag = rec.ragdoll
    local head = BonePos(rag, "ValveBiped.Bip01_Head1") or TBMG_EMS.ChestPos(rag)
    local axis = TBMG_EMS.BodyAxis(rag)
    local ground = OnGround(head + axis * 17, rag)
    if not ground then return nil end
    local monitor = ents.Create("ent_tbmg_heartmonitor")
    if not IsValid(monitor) then return nil end
    monitor:SetPos(ground)
    monitor:SetAngles(Angle(0, (-axis):Angle().y - 90, 0))     -- screen towards the patient
    monitor:Spawn()
    monitor:SetBody(rag)
    return monitor
end

--- One step of looking after a patient. True once CPR is over and it is time to know.
function TBMG_EMS.Treat(medic, rec, now)
    if not rec.care then TBMG_EMS.Arrive(medic, rec, now) end
    local care = rec.care
    if not Alive(care.medic) or care.medic.AssignedBody ~= rec then
        care.medic, care.stageStart = medic, now
    end
    if care.medic ~= medic then
        if TBMG_SYNC then TBMG_SYNC.SetFlag(medic, TBMG_SYNC.F_MEDIC_CPR, care.stage == "cpr") end     -- the partner helps
        return false
    end

    local t = now - (care.stageStart or now)
    if care.stage == "assess" then
        if t >= ASSESS_TIME then
            care.stage, care.stageStart = "monitor", now
            local amb = medic.HomeAmbulance
            if AmbOk(amb) and amb.PartnerInCab then
                if TBMG_SYNC then TBMG_SYNC.SetFlag(medic, TBMG_SYNC.F_MEDIC_KNEELING, false) end
                medic.TBMG_ScriptedSeq = nil
                medic:SetNPCState(NPC_STATE_IDLE)
                medic:SetSchedule(SCHED_IDLE_STAND)
                medic.MedicState, medic.StateStart = "look_around", now
                medic:SetNWFloat("TBMG_LookUntil", now + 2.2)
                Say(medic, "Not breathing. Let me see if there's anyone else...")
            else
                Say(medic, "Not breathing — getting the monitor on.")
            end
        end
    elseif care.stage == "monitor" then
        if not care.monitorTried then
            care.monitorTried, care.stageStart = true, now
            care.monitor = PlaceMonitor(rec)
            medic:EmitSound("items/medshot4.wav", 70, 100)
        elseif t >= MONITOR_TIME then
            care.stage, care.stageStart = "cpr", now
            if IsValid(care.monitor) then care.monitor:Show(1) end
            Say(medic, "No pulse on the monitor. Starting CPR!")
        end
    elseif care.stage == "cpr" then
        if TBMG_SYNC then TBMG_SYNC.SetFlag(medic, TBMG_SYNC.F_MEDIC_CPR, true) end
        if t >= CPR_TIME then
            care.stage = "done"
            if TBMG_SYNC then TBMG_SYNC.SetFlag(medic, TBMG_SYNC.F_MEDIC_CPR, false) end
            return true
        end
    else
        return true
    end
    return false
end

--- What the monitor says once it is decided
function TBMG_EMS.Result(rec, alive)
    local monitor = rec.care and rec.care.monitor
    if not IsValid(monitor) then return end
    monitor:Show(alive and 2 or 3, alive and 200 or 6)
end

-- ----------------------------------------------------------------- the crew
--- The states a paramedic is in between getting out and settling on a patient
function TBMG_EMS.Crew(medic, now)
    local amb, rec = medic.HomeAmbulance, medic.AssignedBody
    local t = now - (medic.StateStart or now)

    if medic.MedicState == "sizeup" then
        -- just out of the truck: take a look before running in
        medic:SetNWFloat("TBMG_LookUntil", (medic.StateStart or now) + 1.8)
        if t >= 1.8 then medic.MedicState, medic.StateStart = "goto_body", now end

    elseif medic.MedicState == "look_around" then
        medic.LookTurn = not medic.LookTurn
        medic:SetAngles(Angle(0, medic:GetAngles().y + (medic.LookTurn and 80 or -80), 0))
        if t >= 2.2 then
            local other = AmbOk(amb) and TBMG_EMERGENCY.FindNextBodyForMedic(amb:GetPos(), medic, rec) or nil
            medic.StateStart = now
            if other and amb.PartnerInCab then
                medic.MedicState, medic.SecondBody, medic.TalkStart = "fetch_partner", other, nil
                Voice(medic, "overhere01.wav")
                Say(medic, "There's another one! I need my partner.")
            else
                if AmbOk(amb) and amb.PartnerInCab then
                    Voice(medic, "help01.wav")
                    Say(medic, "Just the one. Partner, give me a hand over here!")
                    amb:SendOutPartner(rec)
                end
                medic.MedicState = "goto_body"
            end
        end

    elseif medic.MedicState == "fetch_partner" then
        if not AmbOk(amb) or not amb.PartnerInCab then
            medic.MedicState, medic.StateStart = "goto_body", now
            return
        end
        local door = amb:DriverDoorPos()
        if medic.TalkStart then
            if now - medic.TalkStart >= 1.5 then
                amb:SendOutPartner(medic.SecondBody)
                medic.SecondBody, medic.TalkStart = nil, nil
                medic.MedicState, medic.StateStart = "goto_body", now
            end
        elseif medic:GetPos():DistToSqr(door) <= 95 * 95 or t > 9 then
            medic.TalkStart = now
            medic:SetSchedule(SCHED_IDLE_STAND)
            FaceTo(medic, amb:GetPos())
            Voice(medic, "help01.wav")
            Say(medic, "We've got two down — grab the bag, I need you out here!")
        else
            RunTo(medic, door)
        end
    end
end

-- ----------------------------------------------------------------- two survivors
--- Send (or send again) an ambulance that only comes to collect this patient
function TBMG_EMS.SendPickup(rec, fromAmb)
    rec.nextPickupTry = CurTime() + 4
    local cv = GetConVar("tbmg_ems_max_ambulances")
    if cv and cv:GetInt() <= 0 then return end
    if not IsValid(rec.ragdoll) then return end

    local pick = nil
    for _, e in ipairs(ents.FindByClass("ent_tbmg_ambulance")) do
        if e ~= fromAmb and AmbOk(e) and e.DispatchState == "patrol" and not IsValid(e.StretcherJob) then
            pick = e
            break
        end
    end
    if pick then
        pick:AssignBodyCall(rec, pick.IsAutoDispatched)
    else
        local pos, ang = TBMG_EMERGENCY.FindVehicleSpawn(rec.ragdoll:GetPos(), 850, 1850)
        pick = TBMG_EMERGENCY.SpawnAmbulance(pos, ang, rec, true)
    end
    if IsValid(pick) then
        pick.PickupRec = rec
        rec.pickupAmb, rec.ambulance = pick, pick
    end
end

--- A second patient is alive but this ambulance's stretcher is spoken for
function TBMG_EMS.NeedPickup(rec, fromAmb)
    rec.state, rec.stateTime = "awaiting_transport", CurTime()
    rec.triageDone, rec.claimedByMedic = true, nil
    rec.patientPos = rec.ragdoll:GetPos()
    rec.pickupAmb = nil
    fromAmb.ReliefFor = rec
    Say(fromAmb, "Two of them made it — we can only take one. Requesting a second ambulance.")
    TBMG_EMS.SendPickup(rec, fromAmb)
end

--- Called for every patient still lying there waiting for that second ambulance
function TBMG_EMS.WaitingPatient(rec, now)
    if not IsValid(rec.ragdoll) then
        rec.state = "resolved"
        return
    end
    local amb = rec.pickupAmb
    if AmbOk(amb) and amb.DispatchState == "on_scene" then return end     -- they're on it
    if now - (rec.stateTime or now) > 100 then
        if AmbOk(amb) and amb.DispatchState == "enroute" then amb:OnAllParamedicsReturned() end
        TBMG_EMERGENCY.PatientGetsUp(rec)
    elseif (not AmbOk(amb) or amb.DispatchState ~= "enroute") and now >= (rec.nextPickupTry or 0) then
        TBMG_EMS.SendPickup(rec, nil)
    end
end

--- The first ambulance stays with the second patient until the other crew is there
function TBMG_EMS.HoldForRelief(amb, waited)
    local rec = amb.ReliefFor
    if not rec or rec.state ~= "awaiting_transport" or waited > 45 then return false end
    local relief = rec.pickupAmb
    return AmbOk(relief) and relief.DispatchState == "enroute"
end

-- ----------------------------------------------------------------- on patrol
local UNSEEN = { unreported = true, witness_running = true, mcpd_enroute = true, mcpd_inspecting = true }

--- A crew driving around pulls over for a body they can see, reported or not
function TBMG_EMS.PatrolLook(amb, now)
    if now < (amb.NextPatrolLook or 0) then return false end
    amb.NextPatrolLook = now + 0.7
    local cv = GetConVar("tbmg_ems_enabled")
    if cv and not cv:GetBool() then return false end

    local eyes = amb:GetPos() + Vector(0, 0, 72)
    for _, rec in ipairs(TBMG_EMERGENCY.Bodies()) do
        local rag = rec.ragdoll
        if UNSEEN[rec.state] and not rec.triageDone and IsValid(rag) and now - (rec.createdAt or now) > 1.5
           and amb:GetPos():DistToSqr(rag:GetPos()) < PATROL_SIGHT * PATROL_SIGHT then
            local tr = util.TraceLine({ start = eyes, endpos = rag:WorldSpaceCenter() + Vector(0, 0, 8),
                mask = MASK_SOLID_BRUSHONLY, filter = { amb, rag } })
            if not tr.Hit then
                TBMG_EMERGENCY.ClearReport(rec)
                rec.ambulance, rec.state, rec.stateTime = amb, "ems_dispatched", now
                amb:AssignBodyCall(rec, amb.IsAutoDispatched)
                amb.FoundByPatrol = true
                amb:StopSiren()
                amb:SetSirenActive(true)      -- lights, no wail
                Say(amb, "Someone's down — pulling over.")
                return true
            end
        end
    end
    return false
end
