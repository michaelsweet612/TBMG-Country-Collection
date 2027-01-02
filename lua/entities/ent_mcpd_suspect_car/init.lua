AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

local SUSPECT_MODELS = {
    "models/humans/group01/male_02.mdl",
    "models/humans/group01/male_04.mdl",
    "models/humans/group01/male_07.mdl",
    "models/humans/group03/male_06.mdl",
    "models/humans/group01/female_01.mdl",
    "models/humans/group03/female_02.mdl",
}

function ENT:Initialize()
    self.MaxHP          = 280
    self.BailedOut      = false
    self.SpawnTime      = CurTime()
    self.LastCheckPos   = self:GetPos()
    self.LastMoveCheck  = CurTime()
    self.ReverseUntil   = 0
    self.ReverseSign    = 1
    self.SmoothSteer    = 0
    self.RoadTurnBias   = math.Rand(-1, 1)
    self.NextBiasFlip   = CurTime() + math.Rand(4.0, 8.5)

    -- The compiled vehicle model is the physical body (4-wheel curb-climbing suspension)
    local info = TBMG_VehInfo("suspect")
    self:SetModel(info.model)
    self:SetSkin(TBMG_VehRandomSkin(info))
    self:SetDriverVariant(math.random(1, #SUSPECT_MODELS))
    self:SetEngineActive(true)

    self:PhysicsInit(SOLID_VPHYSICS)
    self:SetMoveType(MOVETYPE_VPHYSICS)
    self:SetSolid(SOLID_VPHYSICS)
    self:SetUseType(SIMPLE_USE)
    self:SetHealth(self.MaxHP)
    self:SetMaxHealth(self.MaxHP)
    self.PlayerDriver = NULL
    self.PlayerSeat   = NULL

    local phys = self:GetPhysicsObject()
    if IsValid(phys) then
        phys:SetMass(1320)
        phys:SetMaterial("gmod_ice")
        phys:SetDamping(0.16, 2.0)
        phys:Wake()
    end

    self.EnginePatch = CreateSound(self, "vehicles/v8/v8_firstgear_rev_loop1.wav")
    if self.EnginePatch then
        self.EnginePatch:PlayEx(0.45, 108)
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
    self:EmitSound("ambient/alarms/klaxon1.wav", 78, math.random(122, 136), 0.45, CHAN_AUTO)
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
        self:BailOutSuspect()
    end
    self.BailedOut = true
    self:SetEngineActive(true)

    if TBMG_TRAFFIC and TBMG_TRAFFIC.EnterStolenVehicle then
        TBMG_TRAFFIC.EnterStolenVehicle(self, activator, TBMG_VehSeatPos("suspect"), Angle(0, 0, 0),
            "[Fugitive Getaway Car] W/A/S/D drive, [SPACE] brake, [Scroll]/[E]/[R] radio, Hold [E] to exit.")
    end
end

function ENT:BailOutSuspect()
    if self.BailedOut then return end
    self.BailedOut = true
    self:SetEngineActive(false)
    if self.EnginePatch then
        self.EnginePatch:Stop()
        self.EnginePatch = nil
    end

    local phys = self:GetPhysicsObject()
    if IsValid(phys) then
        phys:SetMaterial("metalvehicle")
        phys:SetVelocity(phys:GetVelocity() * 0.2)
    end

    local _, carRight = TBMG_TRAFFIC.GetJeepAxes(self)
    local sidePos = self:GetPos() - carRight * 74 + Vector(0, 0, 14)
    local tr = util.TraceHull({
        start  = self:GetPos() + Vector(0, 0, 40),
        endpos = sidePos,
        mins   = Vector(-16, -16, 0),
        maxs   = Vector(16, 16, 72),
        filter = { self },
        mask   = MASK_NPCSOLID,
    })
    local spawnPos = tr.Hit and (self:GetPos() + carRight * 74 + Vector(0, 0, 14)) or sidePos

    local crim = ents.Create("npc_citizen")
    if IsValid(crim) then
        local mdl = SUSPECT_MODELS[math.Clamp(self:GetDriverVariant(), 1, #SUSPECT_MODELS)]
        crim:SetPos(spawnPos)
        crim:SetAngles(Angle(0, self:GetAngles().y + 90, 0))
        crim:SetModel(mdl)
        crim:SetKeyValue("citizentype", "3")
        crim:SetKeyValue("additionalequipment", math.random() < 0.5 and "weapon_smg1" or "weapon_pistol")
        crim:Spawn()
        crim:Activate()
        crim:SetHealth(110)
        crim:SetMaxHealth(110)
        crim.IsFleeingChaseSuspect = true
        crim.PrintName = "Fleeing Suspect"
        crim:SetNWString("PrintName", "Fleeing Suspect")

        local chaser = self:GetChaserCruiser()
        if IsValid(chaser) and not chaser.Dismounted then
            chaser:SetPursuitTarget(crim)
        end
    end

    timer.Simple(16, function()
        if IsValid(self) and not self.TBMG_DOTClaimed then self:Remove() end
    end)
end

function ENT:OnTakeDamage(dmginfo)
    local dmg = dmginfo:GetDamage()
    if dmg <= 0 then return end
    self:SetHealth(self:Health() - dmg)
    if self:Health() <= 0 then self.IsDestroyed = true end
    if self:Health() <= 0 and not self.BailedOut then
        self:Ignite(7)
        self:BailOutSuspect()
    end
end

function ENT:Think()
    local now = CurTime()
    local dt  = 0.025

    if IsValid(self.PlayerDriver) then
        local phys = self:GetPhysicsObject()
        if IsValid(phys) and TBMG_TRAFFIC then
            phys:Wake()
            TBMG_TRAFFIC.DriveStolenJeep(self, phys, dt, 760)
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
        self.NextBiasFlip = now + math.Rand(4.0, 8.5)
        self.RoadTurnBias = math.Rand(-1, 1)
    end

    local chaser = self:GetChaserCruiser()
    local filterTbl = { self }
    if IsValid(chaser) then filterTbl[2] = chaser end

    local nose, carRight = TBMG_TRAFFIC.GetJeepAxes(self)
    local curVel = phys:GetVelocity()
    local curFwd = curVel.x * nose.x + curVel.y * nose.y
    local evadePos = IsValid(chaser) and chaser:GetPos() or nil

    -- High-speed getaway driving via Smart Autopilot (avoids walls/narrow gaps, blasts red lights cautiously!)
    if TBMG_AUTOPILOT and TBMG_AUTOPILOT.ComputeDriveCommand then
        local cmd = TBMG_AUTOPILOT.ComputeDriveCommand(self, pos, nose, carRight, curFwd, {
            profile            = "sedan",
            goalPos            = evadePos,
            isFleeing          = true,
            isEmergency        = true,
            maxSpeed           = 590,
            filter             = filterTbl,
            ignoreTrafficYield = true,
        })
        TBMG_TRAFFIC.UpdateVehicleSignals(self, cmd.steer, cmd.isBraking, cmd.isReversing, cmd.forcedSignal or 0)
        TBMG_TRAFFIC.ApplyJeepSuspensionPhysics(self, phys, dt, cmd.steer, cmd.targetSpeed, cmd.isReversing)
    else
        local desiredSteer, fCenter = TBMG_TRAFFIC.ComputeRoadSteering(self, pos, nose, carRight, filterTbl, evadePos, true)
        local speed = ((fCenter < 0.45) and 340 or 575) * Lerp(math.abs(desiredSteer), 1.0, 0.62)
        TBMG_TRAFFIC.ApplyJeepSuspensionPhysics(self, phys, dt, desiredSteer, speed, false)
    end

    self:NextThink(now + dt)
    return true
end
