AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

local VAN_DRIVER_MODELS = {
    "models/humans/group01/male_01.mdl",
    "models/humans/group01/male_04.mdl",
    "models/humans/group01/male_07.mdl",
    "models/humans/group01/male_09.mdl",
    "models/humans/group01/female_01.mdl",
    "models/humans/group01/female_04.mdl",
}

function ENT:Initialize()
    -- the armored trucks are this van in a different, far tougher body; company ones have a security guard
    local armored = TBMG_ARMORED[self.InitialVariant]
    local key = armored and self.InitialVariant or (self.InitialVariant == "opt_van" and "opt_van" or "van")
    self.IsArmored      = armored ~= nil
    self.Company        = armored and armored.company
    self.MaxHP          = self.IsArmored and 1400 or 280
    if self.IsArmored then
        self.TBMG_Dyn = { L = 176, maxDeg = 36, latA = 230, accel = 320, brake = 620, rev = 190, grip = 6.8 }
    end
    self:SetNWString("TBMG_ModelKey", key)
    self.IsCivilianTraffic = true
    self.BailedOut      = false
    self.IsDestroyed    = false
    self.PlayerDriver   = NULL
    self.PlayerSeat     = NULL
    self.SpawnTime      = CurTime()
    self.LastCheckPos   = self:GetPos()
    self.LastMoveCheck  = CurTime()
    self.ReverseUntil   = 0
    self.ReverseSign    = 1
    self.SmoothSteer    = 0
    self.RoadTurnBias   = math.Rand(-1, 1)
    self.NextBiasFlip   = CurTime() + math.Rand(5.0, 11.0)
    self.NextHornTime   = 0

    self:SetModel(TBMG_VehInfo(key).model)
    self:SetSkin(TBMG_VehRandomSkin(TBMG_VehInfo(key)))
    self:SetDriverVariant(math.random(1, self.Company and #TBMG_GUARD.Models or #VAN_DRIVER_MODELS))
    self:SetNWString("TBMG_Uniform", self.Company or "")
    self:SetEngineActive(true)

    self:PhysicsInit(SOLID_VPHYSICS)
    self:SetMoveType(MOVETYPE_VPHYSICS)
    self:SetSolid(SOLID_VPHYSICS)
    self:SetUseType(SIMPLE_USE)
    self:SetHealth(self.MaxHP)
    self:SetMaxHealth(self.MaxHP)

    local phys = self:GetPhysicsObject()
    if IsValid(phys) then
        phys:SetMass(self.IsArmored and 4200 or 1520)
        phys:SetMaterial("gmod_ice")
        phys:SetDamping(0.18, 2.2)
        phys:Wake()
    end

    self.EnginePatch = CreateSound(self, "vehicles/v8/v8_idle_loop1.wav")
    if self.EnginePatch then
        self.EnginePatch:PlayEx(0.34, 88)
    end
end

function ENT:OnRemove()
    if self.EnginePatch then
        self.EnginePatch:Stop()
        self.EnginePatch = nil
    end
    if IsValid(self.PlayerSeat) then
        self.PlayerSeat:Remove()
        self.PlayerSeat = nil
    end
end

function ENT:OnPlayerHornOrSiren(ply, key)
    self:EmitSound("ambient/alarms/klaxon1.wav", 78, math.random(106, 118), 0.45, CHAN_AUTO)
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

    if not self.BailedOut then
        self:BailOutCivilian(activator, true)
    end
    self.BailedOut = true
    self:SetEngineActive(true)
    if not self.EnginePatch then
        self.EnginePatch = CreateSound(self, "vehicles/v8/v8_idle_loop1.wav")
        if self.EnginePatch then self.EnginePatch:PlayEx(0.34, 88) end
    end

    if TBMG_TRAFFIC and TBMG_TRAFFIC.EnterStolenVehicle then
        TBMG_TRAFFIC.EnterStolenVehicle(self, activator, TBMG_VehSeatPos(self:GetNWString("TBMG_ModelKey", "van")), Angle(0, 0, 0),
            (self.IsArmored and "[Armored Truck]" or "[Civilian Van]") .. " Stolen! Drive with W/A/S/D, [SPACE] brake, [R] horn, [E] exit.")
    end
end

function ENT:BailOutCivilian(attacker, wasHijacked)
    if self.BailedOut then return end
    self.BailedOut = true
    if not wasHijacked then
        self:SetEngineActive(false)
        self:SetNWInt("TBMG_TurnSignal", 3) -- Hazards on after bailout!
        if self.EnginePatch then
            self.EnginePatch:Stop()
            self.EnginePatch = nil
        end
    end

    local phys = self:GetPhysicsObject()
    if IsValid(phys) and not wasHijacked then
        phys:SetMaterial("metalvehicle")
        phys:SetVelocity(phys:GetVelocity() * 0.2)
    end

    local _, carRight = TBMG_TRAFFIC.GetJeepAxes(self)
    local sidePos = self:GetPos() - carRight * 78 + Vector(0, 0, 14)
    local tr = util.TraceHull({
        start  = self:GetPos() + Vector(0, 0, 42),
        endpos = sidePos,
        mins   = Vector(-16, -16, 0),
        maxs   = Vector(16, 16, 72),
        filter = { self },
        mask   = MASK_NPCSOLID,
    })
    local spawnPos = tr.Hit and (self:GetPos() + carRight * 78 + Vector(0, 0, 14)) or sidePos

    if self.Company then                        -- the security guard gets out, gun drawn
        local guard = TBMG_GUARD.Spawn(spawnPos, self:GetAngles().y + 90, self.Company, TBMG_GUARD.Models[self:GetDriverVariant()])
        TBMG_GUARD.Alert(guard, attacker)
        self.Guard = guard
    end

    local civ = not self.Company and ents.Create("npc_citizen") or NULL
    if IsValid(civ) then
        local mdl = VAN_DRIVER_MODELS[math.Clamp(self:GetDriverVariant(), 1, #VAN_DRIVER_MODELS)]
        civ:SetPos(spawnPos)
        civ:SetAngles(Angle(0, self:GetAngles().y + 90, 0))
        civ:SetModel(mdl)
        civ:SetKeyValue("citizentype", "1")
        civ:Spawn()
        civ:Activate()
        civ:SetHealth(100)
        civ:SetMaxHealth(100)
        civ.IsTBMGCivilian = true
        civ.PrintName = self.IsArmored and "Bank Truck Driver" or "Van Driver"
        civ:SetNWString("PrintName", civ.PrintName)
        if IsValid(attacker) then
            civ:AddEntityRelationship(attacker, D_FR, 99)
            civ:SetSchedule(SCHED_RUN_FROM_ENEMY)
        end
    end

    if not wasHijacked then
        timer.Simple(self.Company and 90 or 16, function()      -- a guarded truck waits for its people
            if IsValid(self) and not IsValid(self.PlayerDriver) and not self.TBMG_DOTClaimed then self:Remove() end
        end)
    end
end

function ENT:OnTakeDamage(dmginfo)
    local dmg = dmginfo:GetDamage()
    if dmg <= 0 then return end
    self:SetHealth(self:Health() - dmg)
    local who = dmginfo:GetAttacker()
    if self.Company and not self.BailedOut and self:Health() < self.MaxHP * 0.75 and IsValid(who) and who:IsPlayer() then
        self:BailOutCivilian(who, false)            -- shot up: the guard stops and gets out to deal with it
    end
    if self:Health() <= 0 and not self.IsDestroyed then
        self.IsDestroyed = true
        self:Ignite(6)
        self:BailOutCivilian(dmginfo:GetAttacker(), false)
    end
end

function ENT:Think()
    local now = CurTime()
    local dt  = 0.025

    if IsValid(self.PlayerDriver) then
        local phys = self:GetPhysicsObject()
        if IsValid(phys) and TBMG_TRAFFIC then
            phys:Wake()
            TBMG_TRAFFIC.DriveStolenJeep(self, phys, dt, self.IsArmored and 500 or 600)
        end
        self:NextThink(now)
        return true
    end

    if TBMG_IsAIDisabled and TBMG_IsAIDisabled() then
        self:NextThink(now + 0.25)
        return true
    end

    if self.BailedOut then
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

    if now >= (self.NextBiasFlip or 0) then
        self.NextBiasFlip = now + math.Rand(5.0, 11.0)
        self.RoadTurnBias = math.Rand(-1, 1)
    end

    local nose, carRight = TBMG_TRAFFIC.GetJeepAxes(self)

    -- 1. React realistically to approaching police sirens -> right blinker & pull over to the curb!
    local yieldingSiren, pullSteer, pullSpeed, sirenSig, sirenBrake = TBMG_TRAFFIC.CheckEmergencySirenYield(self, pos, nose, carRight)
    if yieldingSiren then
        TBMG_TRAFFIC.UpdateVehicleSignals(self, pullSteer, sirenBrake, false, sirenSig)
        TBMG_TRAFFIC.ApplyJeepSuspensionPhysics(self, phys, dt, pullSteer, pullSpeed, false)
        self.LastCheckPos = pos
        self:NextThink(now + dt)
        return true
    end

    -- 2. Smart Autopilot Driving (full-width clearance, road vs sidewalk, red-light stopping, 3-point reverse!)
    local curVel = phys:GetVelocity()
    local curFwd = curVel.x * nose.x + curVel.y * nose.y

    if TBMG_AUTOPILOT and TBMG_AUTOPILOT.ComputeDriveCommand then
        local cmd = TBMG_AUTOPILOT.ComputeDriveCommand(self, pos, nose, carRight, curFwd, {
            profile  = "van",
            maxSpeed = 310,
            filter   = { self },
        })
        if cmd.shouldHonk and now >= (self.NextHornTime or 0) then
            self.NextHornTime = now + math.Rand(5.5, 9.5)
            self:EmitSound("ambient/alarms/klaxon1.wav", 76, math.random(106, 118), 0.34, CHAN_AUTO)
        end
        TBMG_TRAFFIC.UpdateVehicleSignals(self, cmd.steer, cmd.isBraking, cmd.isReversing, cmd.forcedSignal or 0)
        TBMG_TRAFFIC.ApplyJeepSuspensionPhysics(self, phys, dt, cmd.steer, cmd.targetSpeed, cmd.isReversing)
    else
        local desiredSteer, fCenter = TBMG_TRAFFIC.ComputeRoadSteering(self, pos, nose, carRight, { self }, nil, false)
        local targetSpd = ((fCenter < 0.48) and 165 or 310) * Lerp(math.abs(desiredSteer), 1.0, 0.55)
        TBMG_TRAFFIC.UpdateVehicleSignals(self, desiredSteer, targetSpd < (curVel:Length2D() - 45), false, 0)
        TBMG_TRAFFIC.ApplyJeepSuspensionPhysics(self, phys, dt, desiredSteer, targetSpd, false)
    end

    self:NextThink(now + dt)
    return true
end
