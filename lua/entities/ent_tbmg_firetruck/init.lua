AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

local FIRE_SIREN_SOUND = "ambient/alarms/apc_alarm_loop1.wav"

function ENT:Initialize()
    self.MaxHP               = 650
    self.IsFireTruck         = true
    self.IsEmergencyVeh      = true
    self.BailedOut           = false
    self.IsDestroyed         = false
    self.PlayerDriver        = NULL
    self.PlayerSeat          = NULL
    self.SpawnTime           = CurTime()
    self.DispatchState       = "patrol" -- "enroute", "on_scene", "departing", "patrol"
    self.FirePos             = nil
    self.IsAutoDispatched    = false
    self.DeployedFirefighters = {}
    self.DepartStartTime     = 0
    self.NextHornTime        = 0

    self:SetModel(TBMG_VehInfo("fire_truck").model)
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
        phys:SetMass(2100)
        phys:SetMaterial("gmod_ice")
        phys:SetDamping(0.20, 2.4)
        phys:Wake()
    end

    self.EnginePatch = CreateSound(self, "vehicles/v8/v8_idle_loop1.wav")
    if self.EnginePatch then
        self.EnginePatch:PlayEx(0.42, 78)
    end
end

function ENT:StartSiren()
    self:SetSirenActive(true)
    if not self.SirenPatch then
        self.SirenPatch = CreateSound(self, FIRE_SIREN_SOUND)
    end
    if self.SirenPatch then
        self.SirenPatch:PlayEx(0.54, 96)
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

function ENT:AssignFireCall(firePos, isAuto)
    self.FirePos          = firePos
    self.DispatchState    = "enroute"
    self.IsAutoDispatched = (isAuto == true)
    self:StartSiren()
end

function ENT:OnPlayerHornOrSiren(ply, key)
    if self:GetSirenActive() then
        self:StopSiren()
        if IsValid(ply) then ply:ChatPrint("[Fire Truck] Sirens OFF.") end
    else
        self:StartSiren()
        self:EmitSound("ambient/alarms/klaxon1.wav", 86, 76, 0.55, CHAN_AUTO)
        if IsValid(ply) then ply:ChatPrint("[Fire Truck] Sirens ON!") end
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

    self.BailedOut = true
    self:SetEngineActive(true)
    if not self.EnginePatch then
        self.EnginePatch = CreateSound(self, "vehicles/v8/v8_idle_loop1.wav")
        if self.EnginePatch then self.EnginePatch:PlayEx(0.42, 78) end
    end

    if TBMG_TRAFFIC and TBMG_TRAFFIC.EnterStolenVehicle then
        TBMG_TRAFFIC.EnterStolenVehicle(self, activator, TBMG_VehSeatPos("fire_truck"), Angle(0, 0, 0),
            "[Fire Truck] Driving! W/A/S/D steer, [SPACE] brake, [R] toggle sirens & airhorn, [E] exit.")
    end
end

function ENT:DeployFirefighters()
    if self.DeployedNow then return end
    self.DeployedNow   = true
    self.DispatchState = "on_scene"
    self:SetNWInt("TBMG_TurnSignal", 3)
    self:EmitSound("doors/door_metal_medium_open1.wav", 78, 96, 0.72)

    local _, carRight = TBMG_TRAFFIC.GetJeepAxes(self)
    local offsets = { carRight * -86, carRight * 86 }

    self.DeployedFirefighters = {}
    for i = 1, 2 do
        local spPos = self:GetPos() + offsets[i] + Vector(0, 0, 12)
        local tr = util.TraceHull({
            start  = self:GetPos() + Vector(0, 0, 44),
            endpos = spPos,
            mins   = Vector(-16, -16, 0),
            maxs   = Vector(16, 16, 72),
            filter = { self },
            mask   = MASK_NPCSOLID,
        })
        if tr.Hit then
            spPos = self:GetPos() - offsets[i] + Vector(0, 0, 12)
        end

        if TBMG_EMERGENCY and TBMG_EMERGENCY.SpawnFirefighter then
            local ff = TBMG_EMERGENCY.SpawnFirefighter(spPos, Angle(0, self:GetAngles().y, 0), self, self.FirePos)
            if IsValid(ff) then
                table.insert(self.DeployedFirefighters, ff)
            end
        end
    end
end

function ENT:OnAllFirefightersReturned()
    self.DeployedNow          = false
    self.DeployedFirefighters = {}
    self.FirePos              = nil
    self.DispatchState        = self.IsAutoDispatched and "departing" or "patrol"
    self.DepartStartTime      = CurTime()
    self:SetNWInt("TBMG_TurnSignal", 0)
    self:StopSiren()
    self:EmitSound("doors/door_metal_medium_close1.wav", 78, 96, 0.72)
    local phys = self:GetPhysicsObject()
    if IsValid(phys) then phys:SetMaterial("gmod_ice") end
end

function ENT:OnTakeDamage(dmginfo)
    -- Fire trucks resist fire damage!
    if dmginfo:IsDamageType(DMG_BURN) or dmginfo:IsDamageType(DMG_SLOWBURN) then
        self:Extinguish()
        return
    end
    local dmg = dmginfo:GetDamage()
    if dmg <= 0 then return end
    self:SetHealth(self:Health() - dmg)
    if self:Health() <= 0 and not self.IsDestroyed then
        self.IsDestroyed = true
        self.BailedOut   = true
        self:StopSiren()
        self:SetEngineActive(false)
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
            TBMG_TRAFFIC.DriveStolenJeep(self, phys, dt, 580)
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

    if self.DispatchState == "on_scene" then
        local vel = phys:GetVelocity()
        phys:SetVelocity(Vector(vel.x * 0.78, vel.y * 0.78, vel.z))
        local aliveCount = 0
        for _, ff in ipairs(self.DeployedFirefighters) do
            if IsValid(ff) and ff:Health() > 0 then
                aliveCount = aliveCount + 1
            end
        end
        if aliveCount == 0 then
            self:OnAllFirefightersReturned()
        end
        self:NextThink(now + 0.1)
        return true
    end

    if self.DispatchState == "departing" and self.IsAutoDispatched then
        if now - (self.DepartStartTime or now) > 32 then
            self:Remove()
            return
        end
    end

    local goalPos  = nil
    local isUrgent = false
    if self.DispatchState == "enroute" then
        isUrgent = true
        goalPos  = self.FirePos
        if not goalPos then
            self:OnAllFirefightersReturned()
        else
            local distToFire = pos:Distance(goalPos)
            if distToFire <= 340 or (now - self.SpawnTime > 26 and distToFire <= 560) then
                self:DeployFirefighters()
                self:NextThink(now + 0.1)
                return true
            elseif now - self.SpawnTime > 48 then
                self:DeployFirefighters()
                self:NextThink(now + 0.1)
                return true
            end
        end
    elseif self.DispatchState == "patrol" and TBMG_EMERGENCY and TBMG_EMERGENCY.FindNearestFire then
        local fireEnt, firePos = TBMG_EMERGENCY.FindNearestFire(pos, 1500)
        if IsValid(fireEnt) and firePos then
            self:AssignFireCall(firePos, false)
        end
    end

    local nose, carRight = TBMG_TRAFFIC.GetJeepAxes(self)
    local curVel = phys:GetVelocity()
    local curFwd = curVel.x * nose.x + curVel.y * nose.y

    if TBMG_AUTOPILOT and TBMG_AUTOPILOT.ComputeDriveCommand then
        local cmd = TBMG_AUTOPILOT.ComputeDriveCommand(self, pos, nose, carRight, curFwd, {
            profile     = "firetruck",
            goalPos     = goalPos,
            isEmergency = isUrgent or self:GetSirenActive(),
            maxSpeed    = isUrgent and 430 or 300,
            filter      = { self },
        })
        if cmd.shouldHonk and now >= (self.NextHornTime or 0) then
            self.NextHornTime = now + math.Rand(4.5, 8.0)
            self:EmitSound("ambient/alarms/klaxon1.wav", 86, 76, 0.52, CHAN_AUTO)
        end
        TBMG_TRAFFIC.UpdateVehicleSignals(self, cmd.steer, cmd.isBraking, cmd.isReversing, cmd.forcedSignal or 0)
        TBMG_TRAFFIC.ApplyJeepSuspensionPhysics(self, phys, dt, cmd.steer, cmd.targetSpeed, cmd.isReversing)
    end

    self:NextThink(now + dt)
    return true
end
