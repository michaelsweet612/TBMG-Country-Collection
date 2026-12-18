AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- Body styles street traffic picks from (weight, mass)
local CIVILIAN_STYLES = {
    { key = "civilian",    weight = 36, mass = 1280 },
    { key = "f150",        weight = 20, mass = 1500 },
    { key = "rancher",     weight = 14, mass = 1520 },
    { key = "crown_civ",   weight = 18, mass = 1360 },
    { key = "charger_civ", weight = 12, mass = 1320 },
    { key = "opt_sedan",   weight = 0,  mass = 1280 },      -- the optimized map's own (only when asked for by name)
    { key = "opt_crown",   weight = 0,  mass = 1360 },
    { key = "opt_pickup",  weight = 0,  mass = 1500 },
}

local function PickStyle(wanted)
    local total = 0
    for _, st in ipairs(CIVILIAN_STYLES) do
        if st.key == wanted then return st end
        total = total + st.weight
    end
    local roll = math.Rand(0, total)
    for _, st in ipairs(CIVILIAN_STYLES) do
        roll = roll - st.weight
        if roll <= 0 then return st end
    end
    return CIVILIAN_STYLES[1]
end

local CIV_DRIVER_MODELS = {
    "models/humans/group01/male_01.mdl",
    "models/humans/group01/male_04.mdl",
    "models/humans/group01/male_07.mdl",
    "models/humans/group01/male_09.mdl",
    "models/humans/group01/female_01.mdl",
    "models/humans/group01/female_04.mdl",
}

function ENT:Initialize()
    self.MaxHP          = 220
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

    -- The compiled vehicle model is the physical body (4-wheel curb-climbing suspension)
    local style = PickStyle(self.InitialVariant)
    local info  = TBMG_VehInfo(style.key)
    self:SetModel(info.model)
    self:SetSkin(TBMG_VehRandomSkin(info))
    self:SetNWString("TBMG_ModelKey", style.key)
    self:SetDriverVariant(math.random(1, #CIV_DRIVER_MODELS))
    self:SetEngineActive(true)

    self:PhysicsInit(SOLID_VPHYSICS)
    self:SetMoveType(MOVETYPE_VPHYSICS)
    self:SetSolid(SOLID_VPHYSICS)
    self:SetUseType(SIMPLE_USE)
    self:SetHealth(self.MaxHP)
    self:SetMaxHealth(self.MaxHP)

    local phys = self:GetPhysicsObject()
    if IsValid(phys) then
        phys:SetMass(style.mass)
        phys:SetMaterial("gmod_ice")
        phys:SetDamping(0.18, 2.1)
        phys:Wake()
    end

    self.EnginePatch = CreateSound(self, "vehicles/v8/v8_idle_loop1.wav")
    if self.EnginePatch then
        self.EnginePatch:PlayEx(0.32, 96)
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
    self:EmitSound("ambient/alarms/klaxon1.wav", 76, math.random(118, 132), 0.42, CHAN_AUTO)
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
        if self.EnginePatch then self.EnginePatch:PlayEx(0.32, 96) end
    end

    if TBMG_TRAFFIC and TBMG_TRAFFIC.EnterStolenVehicle then
        TBMG_TRAFFIC.EnterStolenVehicle(self, activator, TBMG_VehSeatPos(self:GetNWString("TBMG_ModelKey", "civilian")), Angle(0, 0, 0),
            "[Civilian Car] Stolen! Drive with W/A/S/D, [SPACE] brake, [R] horn, [E] exit.")
    end
end

function ENT:BailOutCivilian(attacker, wasHijacked)
    if self.BailedOut then return end
    self.BailedOut = true
    if not wasHijacked then
        self:SetEngineActive(false)
        self:SetNWInt("TBMG_TurnSignal", 3) -- Hazards on after emergency bailout!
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

    local civ = ents.Create("npc_citizen")
    if IsValid(civ) then
        local mdl = CIV_DRIVER_MODELS[math.Clamp(self:GetDriverVariant(), 1, #CIV_DRIVER_MODELS)]
        civ:SetPos(spawnPos)
        civ:SetAngles(Angle(0, self:GetAngles().y + 90, 0))
        civ:SetModel(mdl)
        civ:SetKeyValue("citizentype", "1")
        civ:Spawn()
        civ:Activate()
        civ:SetHealth(100)
        civ:SetMaxHealth(100)
        civ.IsTBMGCivilian = true
        civ.PrintName = "Civilian Driver"
        civ:SetNWString("PrintName", "Civilian Driver")
        if IsValid(attacker) then
            civ:AddEntityRelationship(attacker, D_FR, 99)
            civ:SetSchedule(SCHED_RUN_FROM_ENEMY)
        end
    end

    if not wasHijacked then
        timer.Simple(16, function()
            if IsValid(self) and not IsValid(self.PlayerDriver) and not self.TBMG_DOTClaimed then self:Remove() end
        end)
    end
end

function ENT:OnTakeDamage(dmginfo)
    local dmg = dmginfo:GetDamage()
    if dmg <= 0 then return end
    self:SetHealth(self:Health() - dmg)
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
            TBMG_TRAFFIC.DriveStolenJeep(self, phys, dt, 660)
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

    -- 1. React realistically to approaching police sirens -> turn on right blinker & pull over to the curb!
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
            profile  = "sedan",
            maxSpeed = 340,
            filter   = { self },
        })
        if cmd.shouldHonk and now >= (self.NextHornTime or 0) then
            self.NextHornTime = now + math.Rand(5.5, 9.5)
            self:EmitSound("ambient/alarms/klaxon1.wav", 74, math.random(120, 134), 0.32, CHAN_AUTO)
        end
        TBMG_TRAFFIC.UpdateVehicleSignals(self, cmd.steer, cmd.isBraking, cmd.isReversing, cmd.forcedSignal or 0)
        TBMG_TRAFFIC.ApplyJeepSuspensionPhysics(self, phys, dt, cmd.steer, cmd.targetSpeed, cmd.isReversing)
    else
        local desiredSteer, fCenter = TBMG_TRAFFIC.ComputeRoadSteering(self, pos, nose, carRight, { self }, nil, false)
        local targetSpd = ((fCenter < 0.48) and 175 or 340) * Lerp(math.abs(desiredSteer), 1.0, 0.54)
        TBMG_TRAFFIC.UpdateVehicleSignals(self, desiredSteer, targetSpd < (curVel:Length2D() - 45), false, 0)
        TBMG_TRAFFIC.ApplyJeepSuspensionPhysics(self, phys, dt, desiredSteer, targetSpd, false)
    end

    self:NextThink(now + dt)
    return true
end
