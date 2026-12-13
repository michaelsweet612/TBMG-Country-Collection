AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

local EMS_SIREN_SOUND = "ambient/alarms/apc_alarm_loop1.wav"

function ENT:Initialize()
    self.MaxHP             = 420
    self.IsEMSAmbulance    = true
    self.IsEmergencyVeh    = true
    self.BailedOut         = false
    self.IsDestroyed       = false
    self.PlayerDriver      = NULL
    self.PlayerSeat        = NULL
    self.SpawnTime         = CurTime()
    self.DispatchStartTime = CurTime()
    self.DispatchState     = "patrol" -- "enroute", "on_scene", "departing", "patrol"
    self.DispatchPos       = nil
    self.BodyRecord        = nil
    self.SceneBodies       = {}
    self.PendingCoronerBodies = {}
    self.WaitingForPatient = nil
    self.WaitingForPatients = {}
    self.HandledBodiesCount = 0
    self.CoronerReportInProgress = false
    self.IsAutoDispatched  = false
    self.DeployedMedics    = {}
    self.DepartStartTime   = 0
    self.NextHornTime      = 0
    self.NextBeepTime      = 0

    self:SetModel(TBMG_VehInfo("ambulance").model)
    self:SetDriverVariant(math.random(1, 4))
    self:SetEngineActive(true)
    self:SetSirenActive(false)

    self:PhysicsInit(SOLID_VPHYSICS)
    self:SetMoveType(MOVETYPE_VPHYSICS)
    self:SetSolid(SOLID_VPHYSICS)
    self:SetUseType(SIMPLE_USE)
    self:SetHealth(self.MaxHP)
    self:SetMaxHealth(self.MaxHP)

    local phys = self:GetPhysicsObject()
    if IsValid(phys) then
        phys:SetMass(1680)
        phys:SetMaterial("gmod_ice")
        phys:SetDamping(0.18, 2.2)
        phys:Wake()
    end

    self.EnginePatch = CreateSound(self, "vehicles/v8/v8_idle_loop1.wav")
    if self.EnginePatch then
        self.EnginePatch:PlayEx(0.36, 92)
    end
end

function ENT:StartSiren()
    self:SetSirenActive(true)
    if not self.SirenPatch then
        self.SirenPatch = CreateSound(self, EMS_SIREN_SOUND)
    end
    if self.SirenPatch then
        self.SirenPatch:PlayEx(0.50, 122)
    end
end

function ENT:StopSiren()
    self:SetSirenActive(false)
    if self.SirenPatch then
        self.SirenPatch:Stop()
        self.SirenPatch = nil
    end
end

function ENT:OnRemove()
    if self.EnginePatch then
        self.EnginePatch:Stop()
        self.EnginePatch = nil
    end
    self:StopSiren()
    if IsValid(self.PlayerSeat) then
        self.PlayerSeat:Remove()
        self.PlayerSeat = nil
    end
end

function ENT:AddSceneBody(bodyRec)
    if not bodyRec then return end
    self.SceneBodies = self.SceneBodies or {}
    for _, existing in ipairs(self.SceneBodies) do
        if existing == bodyRec then return end
    end
    table.insert(self.SceneBodies, bodyRec)
    if not self.BodyRecord or not IsValid(self.BodyRecord.ragdoll) or self.BodyRecord.triageDone then
        self.BodyRecord = bodyRec
        if IsValid(bodyRec.ragdoll) then
            self.DispatchPos = bodyRec.ragdoll:GetPos()
            self.ParkGoalPos = nil
        elseif bodyRec.reportedPos then
            self.DispatchPos = bodyRec.reportedPos
            self.ParkGoalPos = nil
        end
    end
end

function ENT:AddWaitingPatient(npc)
    if not IsValid(npc) then return end
    self.WaitingForPatients = self.WaitingForPatients or {}
    for _, existing in ipairs(self.WaitingForPatients) do
        if existing == npc then return end
    end
    table.insert(self.WaitingForPatients, npc)
    self.WaitingForPatient = npc
end

function ENT:RemoveWaitingPatient(npc)
    if self.WaitingForPatient == npc then
        self.WaitingForPatient = nil
    end
    if not self.WaitingForPatients then return end
    for i = #self.WaitingForPatients, 1, -1 do
        local p = self.WaitingForPatients[i]
        if p == npc or not IsValid(p) or p:Health() <= 0 then
            table.remove(self.WaitingForPatients, i)
        end
    end
end

function ENT:HasWaitingPatients()
    local anyAlive = false
    if self.WaitingForPatients then
        for i = #self.WaitingForPatients, 1, -1 do
            local p = self.WaitingForPatients[i]
            if IsValid(p) and p:Health() > 0 then
                anyAlive = true
            else
                table.remove(self.WaitingForPatients, i)
            end
        end
    end
    if not anyAlive and IsValid(self.WaitingForPatient) and self.WaitingForPatient:Health() > 0 then
        anyAlive = true
    end
    return anyAlive
end

function ENT:AssignBodyCall(bodyRec, isAuto)
    self.BodyRecord              = bodyRec
    self.SceneBodies             = bodyRec and { bodyRec } or {}
    self.PendingCoronerBodies    = {}
    self.WaitingForPatient       = nil
    self.WaitingForPatients      = {}
    self.HandledBodiesCount      = 0
    self.CoronerReportInProgress = false
    self.HospitalTransport       = false
    self.StretcherPatient        = nil
    self.PickupRec               = nil
    self.ReliefFor               = nil
    self.FoundByPatrol           = nil
    self.PartnerInCab            = nil
    self.ParkGoalPos             = nil
    self.DispatchPos             = bodyRec and (IsValid(bodyRec.ragdoll) and bodyRec.ragdoll:GetPos() or bodyRec.reportedPos) or nil
    self.DispatchStartTime       = CurTime()
    self.DispatchState           = "enroute"
    self.IsAutoDispatched        = (isAuto == true)
    self:StartSiren()
end

function ENT:OnPlayerHornOrSiren(ply, key)
    if self:GetSirenActive() then
        self:StopSiren()
        if IsValid(ply) then ply:ChatPrint("[EMS Ambulance] Sirens OFF.") end
    else
        self:StartSiren()
        if IsValid(ply) then ply:ChatPrint("[EMS Ambulance] Sirens ON!") end
    end
end

function ENT:OnPlayerExitVehicle(ply)
    self.BailedOut = true
    self:SetEngineActive(false)
    local phys = self:GetPhysicsObject()
    if IsValid(phys) then phys:SetMaterial("metalvehicle") end
end

function ENT:Use(activator, caller)
    if self.IsDestroyed or not IsValid(activator) or not activator:IsPlayer() or not activator:Alive() then return end
    if IsValid(self.PlayerDriver) or activator:InVehicle() then return end

    -- Pressing [E] at the back opens or shuts the rear doors; anywhere else gets you in
    local nose = -self:GetRight()
    if (activator:GetPos() - self:GetPos()):Dot(nose) < -105 then
        self:SetRearDoors(not self:GetNWBool("TBMG_RearDoors", false))
        return
    end
    self:SetRearDoors(false)

    self.BailedOut = true
    self:SetEngineActive(true)
    if not self.EnginePatch then
        self.EnginePatch = CreateSound(self, "vehicles/v8/v8_idle_loop1.wav")
        if self.EnginePatch then self.EnginePatch:PlayEx(0.36, 92) end
    end

    if TBMG_TRAFFIC and TBMG_TRAFFIC.EnterStolenVehicle then
        TBMG_TRAFFIC.EnterStolenVehicle(self, activator, TBMG_VehSeatPos("ambulance"), Angle(0, 0, 0),
            "[EMS Ambulance] Driving! W/A/S/D steer, [SPACE] brake, [R] toggle sirens, [E] exit.")
    end
end

function ENT:SetRearDoors(open)
    if self:GetNWBool("TBMG_RearDoors", false) == open then return end
    self:SetNWBool("TBMG_RearDoors", open)
    self:EmitSound(open and "doors/door_metal_medium_open1.wav" or "doors/door_metal_medium_close1.wav", 72, 100)
end

function ENT:DeployParamedics()
    if self.DeployedNow then return end
    self:SetRearDoors(true)
    self.DeployedNow   = true
    self.DispatchState = "on_scene"
    self.ParkGoalPos   = nil
    if TBMG_EMERGENCY and TBMG_EMERGENCY.NudgeBodyClearOfVehicle then
        if self.BodyRecord and IsValid(self.BodyRecord.ragdoll) then
            TBMG_EMERGENCY.NudgeBodyClearOfVehicle(self.BodyRecord.ragdoll, self)
        end
        if self.SceneBodies then
            for _, bRec in ipairs(self.SceneBodies) do
                if bRec and IsValid(bRec.ragdoll) then
                    TBMG_EMERGENCY.NudgeBodyClearOfVehicle(bRec.ragdoll, self)
                end
            end
        end
    end
    self:SetNWInt("TBMG_TurnSignal", 3) -- Hazards while parked on scene
    self:EmitSound("doors/door_metal_medium_open1.wav", 75, 108, 0.7)

    self.DeployedMedics = {}
    self.PartnerInCab = nil

    -- Came only to collect a second survivor: both out and straight to the stretcher
    local pickup = self.PickupRec
    if pickup and IsValid(pickup.ragdoll) then
        self.HandledBodiesCount = 99
        pickup.patientPos = pickup.ragdoll:GetPos()
        pickup.onStretcher = true
        self.StretcherPatient = pickup
        for i = 1, 2 do
            local medic = self:SpawnMedic(i == 1 and -1 or 1, nil, i == 1)
            if IsValid(medic) then medic.MedicState = "return_vehicle" end
        end
        self:SetNWBool("TBMG_CabEmpty", true)
        return
    end

    -- Pick primary body for Medic 1
    local primaryBody = self.BodyRecord
    if (not primaryBody or not IsValid(primaryBody.ragdoll) or primaryBody.triageDone)
       and TBMG_EMERGENCY and TBMG_EMERGENCY.FindNextBodyForMedic then
        primaryBody = TBMG_EMERGENCY.FindNextBodyForMedic(self:GetPos(), nil, nil)
    end

    if self.FoundByPatrol then
        -- They saw it themselves: both hop out. A second body gets the second paramedic.
        local second = TBMG_EMERGENCY.FindNextBodyForMedic(self:GetPos(), nil, primaryBody)
        self:SpawnMedic(1, primaryBody, true)
        self:SpawnMedic(-1, second or primaryBody, second ~= nil)
        self:SetNWBool("TBMG_CabEmpty", true)
        return
    end

    -- A call: one gets out to look first, the other waits at the wheel
    local lead = self:SpawnMedic(1, primaryBody, true)
    if not IsValid(lead) then return end
    if primaryBody then
        self.PartnerInCab = true
        lead.MedicState, lead.StateStart = "sizeup", CurTime()
    else
        lead.MedicState = "return_vehicle"     -- nothing left to see to
    end
end

--- Just outside a cab door: side 1 = passenger, -1 = driver
function ENT:DoorPos(side)
    local nose, carRight = TBMG_TRAFFIC.GetJeepAxes(self)
    return self:GetPos() + nose * 62 + carRight * (side * 82) + Vector(0, 0, 12)
end

function ENT:DriverDoorPos()
    return self:DoorPos(-1)
end

function ENT:SpawnMedic(side, bodyRec, isLead)
    if not (TBMG_EMERGENCY and TBMG_EMERGENCY.SpawnParamedic) then return nil end
    local spPos = self:DoorPos(side)
    local tr = util.TraceHull({
        start  = self:GetPos() + Vector(0, 0, 44),
        endpos = spPos,
        mins   = Vector(-16, -16, 0),
        maxs   = Vector(16, 16, 72),
        filter = { self },
        mask   = MASK_NPCSOLID,
    })
    if tr.Hit then
        -- door blocked: climb out the back instead
        local nose, carRight = TBMG_TRAFFIC.GetJeepAxes(self)
        spPos = self:GetPos() - nose * 152 + carRight * (side * 34) + Vector(0, 0, 12)
    end
    local medic = TBMG_EMERGENCY.SpawnParamedic(spPos, Angle(0, self:GetAngles().y, 0), self, bodyRec, isLead)
    if not IsValid(medic) then return nil end
    if bodyRec and isLead and TBMG_EMERGENCY.BindBodyToMedic then
        TBMG_EMERGENCY.BindBodyToMedic(medic, bodyRec)
    end
    table.insert(self.DeployedMedics, medic)
    return medic
end

--- The one at the wheel joins in, on this body
function ENT:SendOutPartner(bodyRec)
    if not self.PartnerInCab then return end
    self.PartnerInCab = nil
    self:SetNWBool("TBMG_CabEmpty", true)
    self:EmitSound("doors/door_metal_medium_open1.wav", 72, 115, 0.6)
    local own = bodyRec ~= nil and not (IsValid(bodyRec.claimedByMedic) and bodyRec.claimedByMedic:Health() > 0)
    self:SpawnMedic(-1, bodyRec, own)
end

function ENT:OnAllParamedicsReturned()
    local goingHospital          = self.HospitalTransport == true
    self.DeployedNow             = false
    self:SetRearDoors(false)
    self.DeployedMedics          = {}
    self.PickupRec               = nil
    self.ReliefFor               = nil
    self.FoundByPatrol           = nil
    self.PartnerInCab            = nil
    self:SetNWBool("TBMG_CabEmpty", false)
    self.WaitingForPatient       = nil
    self.WaitingForPatients      = {}
    self.BodyRecord              = nil
    self.SceneBodies             = {}
    self.PendingCoronerBodies    = {}
    self.HandledBodiesCount      = 0
    self.CoronerReportInProgress = false
    self.DispatchPos             = nil
    self.DispatchState           = (self.IsAutoDispatched or goingHospital) and "departing" or "patrol"
    self.DepartStartTime         = CurTime()
    self:SetNWInt("TBMG_TurnSignal", 0)
    if goingHospital then
        self:StartSiren()
    else
        self:StopSiren()
    end
    self:EmitSound("doors/door_metal_medium_close1.wav", 75, 106, 0.7)
    local phys = self:GetPhysicsObject()
    if IsValid(phys) then phys:SetMaterial("gmod_ice") end
end

function ENT:ShouldDespawnAroundCorner(now)
    local elapsed = now - (self.DepartStartTime or now)
    if elapsed >= 28 then return true end
    if elapsed < 5.5 then return false end

    local myCenter = self:GetPos() + Vector(0, 0, 56)
    for _, ply in ipairs(player.GetAll()) do
        if IsValid(ply) and ply:Alive() then
            local d = ply:GetPos():Distance(myCenter)
            if d < 650 then
                return false
            end
            if d < 2200 then
                local tr = util.TraceLine({
                    start  = ply:EyePos(),
                    endpos = myCenter,
                    mask   = MASK_SOLID_BRUSHONLY,
                })
                if not tr.Hit then
                    return false -- Still in direct sight; wait until around a corner!
                end
            end
        end
    end
    return true
end

function ENT:OnTakeDamage(dmginfo)
    local dmg = dmginfo:GetDamage()
    if dmg <= 0 then return end
    self:SetHealth(self:Health() - dmg)
    if self:Health() <= 0 and not self.IsDestroyed then
        self.IsDestroyed = true
        self.BailedOut   = true
        self:StopSiren()
        self:SetEngineActive(false)
        self:Ignite(6)
        timer.Simple(12, function()
            if IsValid(self) and not IsValid(self.PlayerDriver) and not self.TBMG_DOTClaimed then self:Remove() end
        end)
    end
end

function ENT:Think()
    local now = CurTime()
    local dt  = 0.025

    if IsValid(self.PlayerDriver) then
        local phys = self:GetPhysicsObject()
        if IsValid(phys) and TBMG_TRAFFIC then
            phys:Wake()
            TBMG_TRAFFIC.DriveStolenJeep(self, phys, dt, 620)
        end
        self:NextThink(now)
        return true
    end

    if TBMG_IsAIDisabled and TBMG_IsAIDisabled() then
        self:NextThink(now + 0.25)
        return true
    end

    if self.BailedOut or self.IsDestroyed then
        self:NextThink(now + 0.25)
        return true
    end

    local pos  = self:GetPos()
    local phys = self:GetPhysicsObject()
    if not IsValid(phys) or not TBMG_TRAFFIC then
        self:NextThink(now + 0.2)
        return true
    end
    phys:Wake()

    -- If parked on scene waiting for paramedics (and any hospital-bound survivor!)
    if self.DispatchState == "on_scene" then
        local vel = phys:GetVelocity()
        phys:SetVelocity(Vector(vel.x * 0.78, vel.y * 0.78, vel.z))
        local aliveCount = 0
        for _, m in ipairs(self.DeployedMedics) do
            if IsValid(m) and m:Health() > 0 then
                aliveCount = aliveCount + 1
            end
        end
        -- never leave the partner sitting there if the first one out went down
        if aliveCount == 0 and self.PartnerInCab then
            self:SendOutPartner(self.BodyRecord)
            self:NextThink(now + 0.2)
            return true
        end
        local waitingPatient = self:HasWaitingPatients()
        if IsValid(self.StretcherJob) then
            self:NextThink(now + 0.2)
            return true
        end
        if self.StretcherPatient then
            if aliveCount == 0 then
                self.StretcherPatient = nil      -- nobody left to carry them
            else
                local free = {}
                for _, m in ipairs(self.DeployedMedics) do
                    if IsValid(m) and m:Health() > 0 and m.MedicState == "return_vehicle" then free[#free + 1] = m end
                end
                if #free == aliveCount then
                    local job = ents.Create("ent_tbmg_stretcher")
                    if IsValid(job) then
                        for _, m in ipairs(free) do m.MedicState = "stretcher" end
                        job:Spawn()
                        job:Begin(self, self.StretcherPatient, free)
                    else
                        self.StretcherPatient = nil
                    end
                end
                self:NextThink(now + 0.2)
                return true
            end
        end
        if aliveCount == 0 and not waitingPatient then
            self:OnAllParamedicsReturned()
        end
        self:NextThink(now + 0.1)
        return true
    end

    -- Auto-dispatched or hospital-bound ambulance drives around the corner and disappears cleanly
    if self.DispatchState == "departing" and (self.IsAutoDispatched or self.HospitalTransport) then
        if self:ShouldDespawnAroundCorner(now) then
            self:Remove()
            return
        end
    end

    -- Driving around (not already on the way somewhere): stop for a body we can see
    if TBMG_EMS and (self.DispatchState == "patrol" or (self.DispatchState == "departing" and not self.HospitalTransport)) then
        TBMG_EMS.PatrolLook(self, now)
    end

    -- Check if enroute to an active body call (park BESIDE the body, NEVER drive over it!)
    local goalPos = nil
    local isUrgent = false
    if self.DispatchState == "enroute" then
        isUrgent = true
        if (not self.BodyRecord or not IsValid(self.BodyRecord.ragdoll) or self.BodyRecord.triageDone) and self.SceneBodies then
            for _, bRec in ipairs(self.SceneBodies) do
                if bRec and IsValid(bRec.ragdoll) and not bRec.triageDone and bRec.state ~= "resolved" and bRec.state ~= "revived" then
                    self.BodyRecord = bRec
                    self.DispatchPos = bRec.ragdoll:GetPos()
                    self.ParkGoalPos = nil
                    break
                end
            end
        end
        if self.BodyRecord and IsValid(self.BodyRecord.ragdoll) then
            local liveBodyPos = self.BodyRecord.ragdoll:GetPos()
            if not self.DispatchPos or self.DispatchPos:Distance(liveBodyPos) > 130 then
                self.DispatchPos = liveBodyPos
                self.ParkGoalPos = nil
            end
        end
        if not self.DispatchPos then
            self:OnAllParamedicsReturned()
        else
            if not self.ParkGoalPos and TBMG_EMERGENCY and TBMG_EMERGENCY.ComputeCurbsideParkPos then
                self.ParkGoalPos = TBMG_EMERGENCY.ComputeCurbsideParkPos(self.DispatchPos, pos, self)
            end
            goalPos = self.ParkGoalPos or self.DispatchPos
            local distToBody = pos:Distance(self.DispatchPos)
            local distToPark = pos:Distance(goalPos)
            -- Stop cleanly beside the body BEFORE ever reaching/running over it!
            local enrouteElapsed = now - (self.DispatchStartTime or self.SpawnTime)
            if distToBody <= 310 or distToPark <= 130 or (enrouteElapsed > 26 and distToBody <= 520) then
                self:DeployParamedics()
                self:NextThink(now + 0.1)
                return true
            elseif enrouteElapsed > 48 then
                self:DeployParamedics()
                self:NextThink(now + 0.1)
                return true
            end
        end
    end

    local nose, carRight = TBMG_TRAFFIC.GetJeepAxes(self)
    local curVel = phys:GetVelocity()
    local curFwd = curVel.x * nose.x + curVel.y * nose.y

    -- Clean braking speed approach so the ambulance NEVER skids onto the body!
    local approachCap = isUrgent and 460 or 320
    if self.DispatchState == "enroute" and self.DispatchPos then
        local dBody = pos:Distance(self.DispatchPos)
        if dBody < 620 then
            approachCap = math.Clamp(Lerp((dBody - 300) / 320, 130, 380), 130, 380)
        end
    end

    if TBMG_AUTOPILOT and TBMG_AUTOPILOT.ComputeDriveCommand then
        local cmd = TBMG_AUTOPILOT.ComputeDriveCommand(self, pos, nose, carRight, curFwd, {
            profile     = "ambulance",
            goalPos     = goalPos,
            isEmergency = isUrgent or self:GetSirenActive(),
            maxSpeed    = approachCap,
            filter      = { self },
        })
        if cmd.shouldHonk and now >= (self.NextHornTime or 0) then
            self.NextHornTime = now + math.Rand(4.5, 8.0)
            self:EmitSound("ambient/alarms/klaxon1.wav", 80, 118, 0.40, CHAN_AUTO)
        end
        TBMG_TRAFFIC.UpdateVehicleSignals(self, cmd.steer, cmd.isBraking, cmd.isReversing, cmd.forcedSignal or 0)
        TBMG_TRAFFIC.ApplyJeepSuspensionPhysics(self, phys, dt, cmd.steer, cmd.targetSpeed, cmd.isReversing)
    end

    self:NextThink(now + dt)
    return true
end
