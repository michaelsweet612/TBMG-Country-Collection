--[[===========================================================================
    TBMG detective: investigating a death before The Coroner is called
    ---------------------------------------------------------------------------
    When a body is about to be handed to The Coroner, the detective is sent first.
    He looks at every body at the scene, looks around, questions a witness if one
    is left, then says what happened. If he can't work it out he gives up. Either
    way he then calls The Coroner for all of them.
===========================================================================--]]

local SCENE_RADIUS  = 1250
local JOB_TIMEOUT   = 150       -- a detective who never gets there doesn't hold the body for ever
local MAX_AUTO_CARS = 2

local Jobs = {}                 -- open cases: { car, npc, recs, started, state, ... }
local Idle = {}                 -- detectives on foot with nothing to do

local CAUSES = {
    { DMG_BLAST,                    "an explosion" },
    { DMG_BULLET + DMG_BUCKSHOT,    "a gunshot" },
    { DMG_VEHICLE,                  "being run over" },
    { DMG_SLASH,                    "a blade" },
    { DMG_CLUB,                     "a beating" },
    { DMG_BURN,                     "fire" },
    { DMG_FALL,                     "a fall" },
    { DMG_DROWN,                    "drowning" },
    { DMG_CRUSH,                    "being crushed" },
}

local NAMES = {
    npc_citizen = "a civilian", npc_combine_s = "a Combine soldier", npc_metropolice = "a police officer",
    npc_zombie = "a zombie", npc_fastzombie = "a zombie", npc_poisonzombie = "a zombie",
    npc_antlion = "an antlion", npc_antlionguard = "an antlion",
}

local function Say(pos, msg)
    if TBMG_EMERGENCY and TBMG_EMERGENCY.Announce then TBMG_EMERGENCY.Announce(pos, msg) end
end

local function Alive(ent) return IsValid(ent) and ent:Health() > 0 end

local function Voice(npc, clip)
    local female = string.find(string.lower(npc:GetModel() or ""), "female", 1, true)
    npc:EmitSound((female and "vo/npc/female01/" or "vo/npc/male01/") .. clip .. ".wav", 75, 98)
end

local function IsLaw(ent)
    return ent:GetClass() == "npc_metropolice" or ent.IsMCPDUnit == true or ent.IsSecurityGuard == true
        or (MCPD_POLICE and MCPD_POLICE.IsPolice and MCPD_POLICE.IsPolice(ent)) == true
end

local function Stars(ent)
    return (MCPD_POLICE and MCPD_POLICE.GetEntityStars and MCPD_POLICE.GetEntityStars(ent)) or 0
end

-- ----------------------------------------------------------------------------
-- Evidence: what killed them, and who saw it
-- ----------------------------------------------------------------------------

hook.Add("EntityTakeDamage", "TBMG_DetectiveEvidence", function(ent, dmg)
    if not (IsValid(ent) and ent:IsNPC()) then return end
    local who = dmg:GetAttacker()
    ent.TBMG_LastHit = { who = who, kind = dmg:GetDamageType() }

    -- and if it is the detective who is being hurt, he draws his gun
    if ent.IsDetective and IsValid(who) and who ~= ent and (who:IsPlayer() or who:IsNPC()) then
        if not IsValid(ent:GetActiveWeapon()) then ent:Give("weapon_pistol") end
        ent:AddEntityRelationship(who, D_HT, 99)
        ent:SetEnemy(who)
        ent:UpdateEnemyMemory(who, who:GetPos())
    end
end)

local function CaseFile(owner, rag)
    local hit = owner.TBMG_LastHit
    local case = { witnesses = {}, victimWanted = Stars(owner) > 0 }
    if hit then
        for _, c in ipairs(CAUSES) do
            if bit.band(hit.kind, c[1]) ~= 0 then case.cause = c[2] break end
        end
        local who = hit.who
        if IsValid(who) and who ~= owner and who ~= game.GetWorld() then
            if who:IsPlayer() or who:IsNPC() then
                case.killer = who
                case.killerName = who:IsPlayer() and who:Nick() or (who.PrintName or NAMES[who:GetClass()] or "something not human")
            elseif IsValid(who.PlayerDriver) then
                case.cause, case.killer, case.killerName = "being run over", who.PlayerDriver, who.PlayerDriver:Nick()
            end
        end
    end
    for _, ent in ipairs(ents.FindInSphere(rag:GetPos(), 900)) do
        if ent ~= owner and ent ~= case.killer and ent:GetClass() == "npc_citizen" and ent:Health() > 0
           and not ent.IsDetective and not ent.IsEMSParamedic and not ent.IsFirefighter and ent:Visible(rag) then
            table.insert(case.witnesses, ent)
        end
    end
    return case
end

hook.Add("CreateEntityRagdoll", "TBMG_DetectiveCaseFile", function(owner, rag)
    if not (IsValid(owner) and IsValid(rag) and owner:IsNPC()) then return end
    rag.TBMG_Case = CaseFile(owner, rag)
    if owner.IsDetective then TBMG_DETECTIVE.Dress(rag) end
end)

--- What the detective makes of one body: a sentence, and the person to arrest (if any)
local function Solve(rec, witness)
    local case = IsValid(rec.ragdoll) and rec.ragdoll.TBMG_Case
    local name = rec.victimName or "the victim"
    if not case or not case.cause then return nil end

    local killer = case.killer
    if not case.killerName then
        if case.cause == "a fall" or case.cause == "drowning" or case.cause == "fire" then
            return name .. " died from " .. case.cause .. ". Looks like an accident."
        end
        return nil
    end

    -- a witness names them; without one he has to get lucky with the evidence
    local near = IsValid(killer) and killer:GetPos():Distance(rec.ragdoll:GetPos()) < 1800
    if not witness and math.random() > (near and 0.5 or 0.15) then return nil end

    if IsValid(killer) and IsLaw(killer) then
        return name .. " was killed by " .. case.killerName .. " on duty (" .. case.cause .. "). No charges."
    end
    if case.victimWanted then
        return name .. " was wanted. " .. case.killerName .. " stopped them (" .. case.cause .. "). No charges."
    end
    local suspect = Alive(killer) and (killer:IsPlayer() or killer:GetClass() == "npc_citizen"
        or killer:GetClass() == "npc_combine_s") and killer or nil
    local who = case.killerName:sub(1, 1):upper() .. case.killerName:sub(2)
    return who .. " killed " .. name .. " (" .. case.cause .. ").", suspect
end

-- ----------------------------------------------------------------------------
-- Cases
-- ----------------------------------------------------------------------------

local function Enabled()
    local cv = GetConVar("tbmg_detective_enabled")
    return not cv or cv:GetBool()
end

local function CarUsable(car)
    return IsValid(car) and not car.IsDestroyed and not car.BailedOut
end

--- Is somebody still on this case?
local function Active(job)
    if not job or job.closed then return false end
    if CurTime() - job.started > JOB_TIMEOUT then return false end
    if Alive(job.npc) then return true end
    return CarUsable(job.car) and job.car.DispatchState == "enroute"
end

local function AddBody(job, rec)
    for _, other in ipairs(job.recs) do
        if other == rec then return end
    end
    rec.detectiveJob = job
    table.insert(job.recs, rec)
end

local function Attach(job, rec)
    rec.state, rec.stateTime = "waiting_coroner", CurTime()
    if TBMG_EMERGENCY.ClearReport then TBMG_EMERGENCY.ClearReport(rec) end
    AddBody(job, rec)
end

local function NewJob(rec, car, npc)
    local job = { car = car, npc = npc, recs = {}, started = CurTime(), state = "walk", index = 1, since = CurTime() }
    table.insert(Jobs, job)
    Attach(job, rec)
    return job
end

local function Release(job)
    job.closed = true
    for _, rec in ipairs(job.recs) do
        rec.detectiveDone, rec.detectiveJob = true, nil
    end
end

--- Is this body being kept back for a detective right now?
function TBMG_DETECTIVE.IsWorking(rec)
    return Active(rec.detectiveJob)
end

local function SendCar(rec)
    local pos = rec.ragdoll:GetPos()
    local autos = 0
    for _, car in ipairs(ents.FindByClass("ent_tbmg_detective_car")) do
        if CarUsable(car) then
            if car.DispatchState == "patrol" then
                car:AssignBodyCall(rec, false)
                return car
            end
            if car.IsAutoDispatched then autos = autos + 1 end
        end
    end
    if autos >= MAX_AUTO_CARS or not TBMG_EMERGENCY.FindVehicleSpawn then return nil end

    local spPos, spAng = TBMG_EMERGENCY.FindVehicleSpawn(pos, 850, 1800)
    local car = TBMG_DETECTIVE.SpawnCar(spPos, spAng)
    if not IsValid(car) then return nil end
    car:AssignBodyCall(rec, true)
    return car
end

--- Called just before The Coroner would be sent. True = not yet, the detective goes first.
function TBMG_DETECTIVE.Hold(rec)
    if not Enabled() or rec.detectiveDone or not IsValid(rec.ragdoll) then return false end
    if rec.detectiveJob then
        if Active(rec.detectiveJob) then return true end
        Release(rec.detectiveJob)
        return false
    end

    local pos = rec.ragdoll:GetPos()
    for _, job in ipairs(Jobs) do                        -- already somebody on this scene
        local first = job.recs[1]
        if Active(job) and first and IsValid(first.ragdoll) and first.ragdoll:GetPos():Distance(pos) <= SCENE_RADIUS
           and job.state ~= "leave" then
            Attach(job, rec)
            return true
        end
    end
    for i = #Idle, 1, -1 do                              -- a detective standing about
        local npc = Idle[i]
        if Alive(npc) and npc:GetPos():Distance(pos) <= 2500 then
            table.remove(Idle, i)
            NewJob(rec, nil, npc)
            return true
        end
    end

    local car = SendCar(rec)
    if not car then return false end
    car.DetectiveJob = NewJob(rec, car, nil)
    Say(pos, "[Detective] 10-4, on my way to have a look before The Coroner takes over.")
    return true
end

-- ----------------------------------------------------------------------------
-- The detective on foot
-- ----------------------------------------------------------------------------

local function Setup(npc)
    npc.IsDetective   = true
    npc.IsTBMGManaged = true
    npc.PrintName     = "Detective"
    npc:SetNWString("PrintName", "Detective")
    npc:SetHealth(130)
    npc:SetMaxHealth(130)
    TBMG_DETECTIVE.Dress(npc)
    TBMG_EMERGENCY.Friendly(npc)
end

function TBMG_DETECTIVE.Spawn(pos, yaw, name)
    local npc = ents.Create("npc_citizen")
    if not IsValid(npc) then return NULL end
    npc:SetPos(pos)
    npc:SetAngles(Angle(0, yaw or 0, 0))
    npc:SetModel("models/humans/group01/" .. (name or TBMG_DETECTIVE.Models[1]) .. ".mdl")
    npc:SetKeyValue("citizentype", "4")          -- "unique": keeps the model it is given
    npc:SetKeyValue("spawnflags", "1048576")     -- doesn't tag along with players
    npc:Spawn()
    npc:Activate()
    Setup(npc)
    return npc
end

--- A detective placed from the spawn menu
function TBMG_DETECTIVE.Adopt(npc)
    npc:SetModel("models/humans/group01/" .. TBMG_DETECTIVE.Models[math.random(1, #TBMG_DETECTIVE.Models)] .. ".mdl")
    Setup(npc)
    table.insert(Idle, npc)
end

function TBMG_DETECTIVE.SpawnCar(pos, ang)
    local car = ents.Create("ent_tbmg_detective_car")
    if not IsValid(car) then return NULL end
    car:SetPos(pos)
    car:SetAngles(ang or Angle(0, 0, 0))
    car:Spawn()
    car:Activate()
    return car
end

--- The car has pulled up: he gets out
function TBMG_DETECTIVE.StepOut(car, pos)
    local job = car.DetectiveJob
    if not job or job.closed then return NULL end
    local npc = TBMG_DETECTIVE.Spawn(pos, car:GetAngles().y, TBMG_DETECTIVE.Models[car:GetNWInt("TBMG_Detective", 1)])
    if IsValid(npc) then
        job.npc, job.since = npc, CurTime()
    end
    return npc
end

local function Go(job, state)
    job.state, job.since, job.spoke = state, CurTime(), nil
end

--- Walk to a spot. True once there (or once he has tried long enough).
local function WalkTo(job, pos, reach, patience)
    local npc = job.npc
    if npc:GetPos():Distance(pos) <= reach or CurTime() - job.since > patience then
        npc:ClearGoal()
        npc:SetSchedule(SCHED_IDLE_STAND)
        return true
    end
    npc:SetLastPosition(pos)
    npc:SetSchedule(SCHED_FORCED_GO)
    return false
end

local function Stand(npc)
    TBMG_EMERGENCY.Unpose(npc)
    if TBMG_SYNC then TBMG_SYNC.SetFlag(npc, TBMG_SYNC.F_MEDIC_KNEELING, false) end
end

local function Witness(job)
    local best, bestDist = nil, 1500
    for _, rec in ipairs(job.recs) do
        local case = IsValid(rec.ragdoll) and rec.ragdoll.TBMG_Case
        for _, w in ipairs(case and case.witnesses or {}) do
            if Alive(w) and w ~= job.npc and not w.IsDetective and w ~= case.killer then
                local d = w:GetPos():Distance(job.npc:GetPos())
                if d < bestDist then best, bestDist = w, d end
            end
        end
    end
    return best
end

--- Every other body lying at this scene that the medics have finished with
local function GatherScene(job)
    local first = job.recs[1]
    if not (first and IsValid(first.ragdoll)) then return end
    local pos = first.ragdoll:GetPos()
    if TBMG_EMERGENCY.SweepScene then TBMG_EMERGENCY.SweepScene(pos, SCENE_RADIUS) end
    for _, rec in ipairs(TBMG_EMERGENCY.Bodies()) do
        if not rec.detectiveDone and not rec.detectiveJob and TBMG_EMERGENCY.CanCollect(rec)
           and rec.state ~= "coroner_dispatched" and rec.ragdoll:GetPos():Distance(pos) <= SCENE_RADIUS then
            Attach(job, rec)
        end
    end
end

--- Say what he found, then hand every body over to The Coroner
local function Conclude(job)
    local npc = job.npc
    local witness = job.witness
    local told, count, unsolved, where = {}, 0, 0, npc:GetPos()
    for _, rec in ipairs(job.recs) do
        if IsValid(rec.ragdoll) then
            local text, suspect = Solve(rec, witness)
            if text then
                if not told[text] and count < 3 then             -- same answer once, and no flood
                    told[text], count = true, count + 1
                    Say(where, "[Detective] " .. text)
                end
                if suspect and Stars(suspect) < 2 and MCPD_POLICE and MCPD_POLICE.SetWantedLevel then
                    MCPD_POLICE.SetWantedLevel(suspect, 2, false, "Wanted for murder")
                end
            else
                unsolved = unsolved + 1
            end
        end
    end
    if unsolved > 0 then
        Say(where, "[Detective] No leads" .. (unsolved > 1 and " on " .. unsolved .. " of them" or "")
            .. " — I can't tell what happened. Call The Coroner to clean it up.")
        npc:SetNWFloat("TBMG_DisappointedUntil", CurTime() + 2.5)
    else
        Say(where, "[Detective] Case closed. Dispatch, send The Coroner to clean this up.")
    end
    Voice(npc, unsolved > 0 and "sorry01" or "ok01")

    local recs = job.recs
    Release(job)
    job.closed = false                                   -- he still has to walk back
    for _, rec in ipairs(recs) do
        if IsValid(rec.ragdoll) and rec.state ~= "resolved" and rec.state ~= "revived" then
            rec.coronerCalled, rec.state, rec.stateTime = false, "waiting_coroner", CurTime()
            TBMG_EMERGENCY.DispatchCoronerVan(rec, true)
        end
    end
end

local function Finish(job)
    job.closed = true
    local npc, car = job.npc, job.car
    if CarUsable(car) then
        car.DetectiveJob = nil
        if IsValid(npc) then npc:Remove() end
        car:OnCoronerOfficerReturned(true)
    elseif Alive(npc) then
        table.insert(Idle, npc)
    end
end

local function Think(job)
    local npc, now = job.npc, CurTime()
    if not IsValid(npc) then return end                  -- still on the way in the car
    if IsValid(npc:GetEnemy()) then job.since = now return end

    local rec = job.recs[job.index]
    if job.state == "walk" then
        if not rec then
            Go(job, "look")
        elseif not IsValid(rec.ragdoll) then
            job.index, job.since = job.index + 1, now
        elseif WalkTo(job, rec.ragdoll:GetPos(), 90, 20) then
            TBMG_EMERGENCY.Face(npc, rec.ragdoll:GetPos())
            TBMG_EMERGENCY.Pose(npc)
            if TBMG_SYNC then TBMG_SYNC.SetFlag(npc, TBMG_SYNC.F_MEDIC_KNEELING, true) end
            Voice(npc, "question0" .. math.random(1, 6))
            Go(job, "examine")
        end

    elseif job.state == "examine" then
        TBMG_EMERGENCY.KeepPose(npc)
        if now - job.since >= 4 or not (rec and IsValid(rec.ragdoll)) then
            local case = rec and IsValid(rec.ragdoll) and rec.ragdoll.TBMG_Case
            if rec and not job.spoke then
                Say(npc:GetPos(), "[Detective] " .. (rec.victimName or "This one") .. ": "
                    .. (case and case.cause and ("looks like " .. case.cause .. ".") or "no obvious cause."))
            end
            Stand(npc)
            job.started = now                           -- still at it: many bodies take a while
            job.index = job.index + 1
            if job.index > #job.recs then GatherScene(job) end
            Go(job, job.index > #job.recs and "look" or "walk")
        end

    elseif job.state == "look" then
        if not job.spoke then
            job.spoke = true
            npc:SetSchedule(SCHED_IDLE_STAND)
            npc:SetNWFloat("TBMG_LookUntil", now + 3.5)
        elseif now - job.since >= 3.5 then
            job.asking = Witness(job)
            if job.asking then
                Go(job, "ask")
            else
                Say(npc:GetPos(), "[Detective] Nobody left who saw it.")
                Go(job, "conclude")
            end
        end

    elseif job.state == "ask" then
        local w = job.asking
        if not Alive(w) then
            Go(job, "conclude")
        elseif not job.spoke then
            if WalkTo(job, w:GetPos(), 85, 14) then
                job.spoke, job.since = true, now
                if npc:GetPos():Distance(w:GetPos()) <= 260 then
                    job.witness = w
                    Say(npc:GetPos(), "[Detective] Hold on — did you see what happened here?")
                    Voice(npc, "question0" .. math.random(1, 6))
                    TBMG_EMERGENCY.Face(npc, w:GetPos())
                end
            end
        else
            TBMG_EMERGENCY.Face(w, npc:GetPos())
            w:SetSchedule(SCHED_IDLE_STAND)
            if now - job.since >= 5 then Go(job, "conclude") end
        end

    elseif job.state == "conclude" then
        if job.index <= #job.recs then                  -- another turned up while he was busy
            Go(job, "walk")
        else
            Conclude(job)
            Go(job, "leave")
        end

    elseif job.state == "leave" then
        if not CarUsable(job.car) then
            Finish(job)
        elseif now - job.since >= 2 and WalkTo(job, job.car:GetPos(), 120, 16) then
            Finish(job)
        end
    end
end

timer.Create("TBMG_DetectiveThink", 0.3, 0, function()
    if TBMG_BG and not TBMG_BG.On("detective") then return end
    if TBMG_IsAIDisabled and TBMG_IsAIDisabled() then return end

    for i = #Jobs, 1, -1 do
        local job = Jobs[i]
        -- he was killed, the car was taken, or he never arrived: let The Coroner come anyway
        if not job.closed and job.state ~= "leave" and not Active(job) then
            if Alive(job.npc) then Stand(job.npc) end
            Release(job)
            if CarUsable(job.car) then
                job.car.DetectiveJob = nil
                if IsValid(job.npc) then job.npc:Remove() end
                job.car:OnCoronerOfficerReturned(true)
            end
        end
        if job.closed then
            table.remove(Jobs, i)
        else
            Think(job)
        end
    end

    for i = #Idle, 1, -1 do                              -- on foot: look into anything nearby
        local npc = Idle[i]
        if not Alive(npc) then
            table.remove(Idle, i)
        else
            for _, rec in ipairs(TBMG_EMERGENCY.Bodies()) do
                if not rec.detectiveDone and not rec.detectiveJob and TBMG_EMERGENCY.CanCollect(rec)
                   and rec.ragdoll:GetPos():Distance(npc:GetPos()) <= 1500 then
                    table.remove(Idle, i)
                    NewJob(rec, nil, npc)
                    break
                end
            end
        end
    end
end)
