AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- ============================================================================
-- MCPD POLICE SEMI TRUCK — Heavy White & Royal Blue NYPD-Style Tractor Cab!
--   • Full-body solid kinematic VPhysics collision across entire cab, hood,
--     sleeper, and steel bullbar (no trailer — nimble heavy pursuit rig!).
--   • Patrols roads calmly with sirens OFF; engages sirens & heavy pursuit
--     against 2★+ wanted players or RPG Gang members.
--   • Stealable (`Press E`): dismounts armed MCPD officer, gives 2★ GTA wanted,
--     and drives with W/A/S/D, [SPACE] brake, [R] sirens, [CLICK] air horn!
-- ============================================================================

local PATROL_SPEED  = 430
local PURSUIT_SPEED = 690
local CORNER_SPEED  = 310
local MAX_YAW_RATE  = 50
local HORN_SOUND    = "ambient/alarms/train_horn2.wav"
local DIESEL_SOUND  = "vehicles/diesel_loop2.wav"
local SIREN_SOUND   = "ambient/alarms/apc_alarm_loop1.wav"

util.PrecacheSound(HORN_SOUND)
util.PrecacheSound(DIESEL_SOUND)
util.PrecacheSound(SIREN_SOUND)
util.PrecacheModel("models/props_silo/tire2.mdl")

function ENT:Initialize()
    self.IsTBMGTruckPart = true
    self.IsTBMGTruckCab  = true
    self.IsMCPDPoliceVeh = true
    self.PrintName       = "MCPD Police Semi Truck"
    self.MaxHP           = 1200
    self.SpawnTime       = CurTime()
    self.CurYaw          = self:GetAngles().y
    self.CurPitch        = 0
    self.CurRoll         = 0
    self.CurSpeed        = 0
    self.SmoothSteer     = 0
    self.RoadTurnBias    = math.Rand(-1, 1)
    self.NextBiasFlip    = CurTime() + math.Rand(6.0, 12.0)
    self.ReverseUntil    = 0
    self.ReverseSign     = 1
    self.LastCheckPos    = self:GetPos()
    self.LastMoveCheck   = CurTime()
    self.NextHornTime    = CurTime() + 1.0
    self.RecentHits      = {}
    self.PlayerDriver    = NULL
    self.PlayerSeat      = NULL
    self.Dismounted      = false
    self.IsDestroyed     = false
    self.EmptySince      = 0
    self.SirenSoundOn    = false
    self.PatrolMode      = true

    self:SetModel(TBMG_VehInfo("semi_police").model)
    self:PhysicsInit(SOLID_VPHYSICS)   -- the compiled model's own collision shape
    self:SetSolid(SOLID_VPHYSICS)
    self:SetMoveType(MOVETYPE_NONE)
    self:SetUseType(SIMPLE_USE)
    self:SetCustomCollisionCheck(true)
    self:DrawShadow(true)
    self:SetMaxHealth(self.MaxHP)
    self:SetHealth(self.MaxHP)

    local phys = self:GetPhysicsObject()
    if IsValid(phys) then
        phys:EnableMotion(false)
        phys:SetMaterial("metalvehicle")
        phys:Wake()
    end

    self:SetCabSpeed(0)
    self:SetSteerAngle(0)
    self:SetHornUntil(0)
    self:SetSirenActive(false)
    self:SetDriverPresent(true)
    self:SetPursuitTarget(NULL)

    local gTr = util.TraceLine({
        start  = self:GetPos() + Vector(0, 0, 80),
        endpos = self:GetPos() - Vector(0, 0, 260),
        filter = { self },
        mask   = MASK_SOLID_BRUSHONLY,
    })
    if gTr.Hit and not gTr.StartSolid then
        self:SetPos(gTr.HitPos)
        if IsValid(phys) then phys:SetPos(gTr.HitPos) end
    end

    self.EnginePatch = CreateSound(self, DIESEL_SOUND)
    if self.EnginePatch then
        self.EnginePatch:PlayEx(0.42, 92)
    end
end

function ENT:SetSirenState(on)
    self:SetSirenActive(on == true)
    if on and not self.SirenSoundOn then
        self.SirenSoundOn = true
        self:EmitSound(SIREN_SOUND, 94, 96, 0.72, CHAN_STATIC)
    elseif not on and self.SirenSoundOn then
        self.SirenSoundOn = false
        self:StopSound(SIREN_SOUND)
    end
end

function ENT:OnRemove()
    self:StopSound(HORN_SOUND)
    self:StopSound(SIREN_SOUND)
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
    if key == IN_RELOAD then
        self:SetSirenState(not self:GetSirenActive())
        return
    end
    local now = CurTime()
    if now < (self.NextPlayerHorn or 0) then return end
    self.NextPlayerHorn = now + 1.8
    self:SetHornUntil(now + 1.65)
    self:EmitSound(HORN_SOUND, 84, math.random(104, 112), 0.64, CHAN_VOICE)
end

function ENT:OnPlayerExitVehicle(ply)
    self.CurSpeed   = 0
    self.EmptySince = CurTime()
    self.Dismounted = true
    self:SetDriverPresent(false)
    self:SetCabSpeed(0)
end

function ENT:DismountOfficer(target, wasHijacked)
    if self.Dismounted then return end
    self.Dismounted = true
    self.EmptySince = CurTime()
    self:SetDriverPresent(false)
    if not wasHijacked then
        self:SetSirenState(false)
        if self.EnginePatch then
            self.EnginePatch:Stop()
            self.EnginePatch = nil
        end
    end

    local sidePos = self:GetPos() + self:GetRight() * -78 + Vector(0, 0, 14)
    local officer = MCPD_POLICE and MCPD_POLICE.SpawnArmedOfficerAt and MCPD_POLICE.SpawnArmedOfficerAt(sidePos, math.random(2, 3), target) or NULL
    if IsValid(officer) then
        officer.MCPD_IsReinforcement = true
        officer.MCPD_LastVehicle     = self
        if IsValid(target) and ((target:IsPlayer() and target:Alive() and (wasHijacked or target:GetNWInt("MCPD_WantedStars", 0) >= 2)) or target:IsNPC()) then
            officer:AddEntityRelationship(target, D_HT, 99)
            officer:UpdateEnemyMemory(target, target:GetPos())
            officer:SetEnemy(target)
        end
    end
end

function ENT:Use(activator, caller)
    if self.IsDestroyed or not IsValid(activator) or not activator:IsPlayer() or not activator:Alive() then return end
    if IsValid(self.PlayerDriver) or activator:InVehicle() then return end

    local isOnDuty = activator:GetNWBool("MCPD_PlayerOnDuty", false)
    if not isOnDuty then
        if not self.Dismounted then
            self:DismountOfficer(activator, true)
        end
        if MCPD_POLICE and MCPD_POLICE.ReportStolenPoliceVehicle then
            MCPD_POLICE.ReportStolenPoliceVehicle(activator, self)
        end
    end

    self.Dismounted = true
    self:SetDriverPresent(false)
    if not self.EnginePatch then
        self.EnginePatch = CreateSound(self, DIESEL_SOUND)
        if self.EnginePatch then self.EnginePatch:PlayEx(0.42, 92) end
    end

    if TBMG_TRAFFIC and TBMG_TRAFFIC.EnterStolenVehicle then
        local hint = isOnDuty
            and "[MCPD Police Semi Truck] On-Duty Heavy Rig! Drive with W/A/S/D, [SPACE] brake, [R] toggle sirens, [CLICK] air horn, [E] exit!"
            or  "[MCPD Police Semi Truck] Stolen! Drive with W/A/S/D, [SPACE] brake, [R] toggle sirens, [CLICK] air horn, [E] exit!"
        TBMG_TRAFFIC.EnterStolenVehicle(self, activator, TBMG_VehSeatPos("semi_police"), Angle(0, -90, 0), hint)
    end
end

function ENT:OnTakeDamage(dmginfo)
    local dmg = dmginfo:GetDamage()
    if dmg <= 0 then return end
    local ed = EffectData()
    ed:SetOrigin(dmginfo:GetDamagePosition())
    ed:SetNormal(Vector(0, 0, 1))
    ed:SetMagnitude(1.2)
    util.Effect("MetalSpark", ed, true, true)

    local att = dmginfo:GetAttacker()
    if IsValid(att) and att:IsPlayer() and att:Alive() and not IsValid(self.PlayerDriver) and MCPD_POLICE and MCPD_POLICE.ReportPoliceVehicleCrime then
        MCPD_POLICE.ReportPoliceVehicleCrime(att, self, "shot")
    end

    self:SetHealth(self:Health() - dmg)
    if self:Health() <= 0 and not self.IsDestroyed then
        self.IsDestroyed = true
        self:Ignite(6)
        self:DismountOfficer(self:GetPursuitTarget(), false)
        timer.Simple(16, function()
            if IsValid(self) and not IsValid(self.PlayerDriver) and not self.TBMG_DOTClaimed then self:Remove() end
        end)
    end
end

function ENT:FindPatrolThreat()
    local pos = self:GetPos()
    local ignorePly = TBMG_IgnorePlayers and TBMG_IgnorePlayers() or false
    if not ignorePly then
        for _, ply in ipairs(player.GetAll()) do
            if IsValid(ply) and ply:Alive() and not ply:GetNWBool("MCPD_PlayerOnDuty", false) and ply:GetNWInt("MCPD_WantedStars", 0) >= 2 then
                if ply:GetPos():DistToSqr(pos) <= (2800 * 2800) then
                    return ply
                end
            end
        end
    end
    for _, cit in ipairs(ents.FindByClass("npc_citizen")) do
        if IsValid(cit) and cit:Health() > 0 and (cit.IsTBMGRPGGang or cit:GetNWInt("MCPD_WantedStars", 0) >= 1) then
            if cit:GetPos():DistToSqr(pos) <= (1900 * 1900) then
                return cit
            end
        end
    end
    return NULL
end

--- Bullbar Heavy Impact Sweep (pushes blocking props & suspect vehicles during pursuit or player driving!)
function ENT:RunBullbarSweep(now, pos, fwd, right, pursuing, playerDriven)
    local sweepCenter = pos + fwd * 124 + Vector(0, 0, 52)
    local found = ents.FindInSphere(sweepCenter, 134)

    for _, ent in ipairs(found) do
        if IsValid(ent) and ent ~= self and ent ~= self.PlayerDriver and ent ~= self.PlayerSeat and not ent:IsWorld() and not ent.IsTBMGTruckPart then
            local nextAllowed = self.RecentHits[ent] or 0
            if now >= nextAllowed then
                local eCenter = ent:WorldSpaceCenter()
                local rel     = eCenter - pos
                local along   = rel:Dot(fwd)
                local lat     = rel:Dot(right)
                local dz      = eCenter.z - pos.z

                if along >= 60 and along <= 176 and math.abs(lat) <= 62 and dz >= -8 and dz <= 116 then
                    self.RecentHits[ent] = now + 0.45
                    local sideSign = (lat >= 0) and 1 or -1
                    local launchDir = (fwd * 0.65 + right * (sideSign * 0.75)):GetNormalized()

                    -- If a player rams into our Police Semi while we're AI-driven, trigger 2★ police-vehicle crash crime!
                    if not playerDriven then
                        local hitDriver = MCPD_POLICE and MCPD_POLICE.GetVehicleDriverPlayer and MCPD_POLICE.GetVehicleDriverPlayer(ent) or nil
                        if IsValid(hitDriver) and hitDriver:IsPlayer() and hitDriver:Alive() and ent:GetVelocity():Length2D() > 140 then
                            if MCPD_POLICE and MCPD_POLICE.ReportPoliceVehicleCrime then
                                MCPD_POLICE.ReportPoliceVehicleCrime(hitDriver, self, "ram")
                            end
                        end
                    end

                    -- Only ram aggressively when pursuing a wanted target OR driven by a player!
                    local isWantedTarget = pursuing and (ent == self:GetPursuitTarget() or (ent:IsPlayer() and ent:GetNWInt("MCPD_WantedStars", 0) >= 2))
                    if playerDriven or isWantedTarget then
                        local phys = ent:GetPhysicsObject()
                        if IsValid(phys) and phys:IsMotionEnabled() then
                            phys:Wake()
                            phys:SetVelocity(launchDir * 740 + Vector(0, 0, 220))
                            phys:AddAngleVelocity(Vector(math.Rand(-180, 180), math.Rand(-180, 180), sideSign * 260))
                            self:EmitSound("physics/metal/metal_box_impact_hard3.wav", 86, math.random(86, 98), 0.85, CHAN_AUTO)
                        elseif ent:IsPlayer() and ent:Alive() and ent:GetPos().z < pos.z + 112 and (playerDriven or ent:GetNWInt("MCPD_WantedStars", 0) >= 2) then
                            local dmg = DamageInfo()
                            dmg:SetDamage(playerDriven and 120 or 38)
                            dmg:SetDamageType(DMG_CRUSH)
                            dmg:SetDamageForce(launchDir * 35000 + Vector(0, 0, 10000))
                            dmg:SetAttacker(IsValid(self.PlayerDriver) and self.PlayerDriver or self)
                            dmg:SetInflictor(self)
                            ent:TakeDamageInfo(dmg)
                        end
                    end
                end
            end
        end
    end
end

function ENT:Think()
    local now = CurTime()
    -- the time that really passed, so it moves at the speed it says it is doing
    local dt  = math.Clamp(now - (self.LastDriveAt or (now - 0.025)), 0.005, 0.066)
    self.LastDriveAt = now
    local pos = self:GetPos()

    if now >= (self.NextBiasFlip or 0) then
        self.NextBiasFlip = now + math.Rand(6.0, 12.0)
        self.RoadTurnBias = math.Rand(-1, 1)
    end

    local fwd   = Angle(0, self.CurYaw, 0):Forward()
    local right = Vector(fwd.y, -fwd.x, 0)

    local playerDriven = IsValid(self.PlayerDriver) and self.PlayerDriver:Alive() and self.PlayerDriver:InVehicle()
    local isReversing  = false
    local targetSteer  = 0
    local targetSpeed  = 0
    local pursuing     = false

    if playerDriven then
        local ply = self.PlayerDriver
        local throttle = 0
        if ply:KeyDown(IN_FORWARD)   then throttle = throttle + 1 end
        if ply:KeyDown(IN_BACK)      then throttle = throttle - 1 end
        if ply:KeyDown(IN_MOVELEFT)  then targetSteer = targetSteer + 1 end
        if ply:KeyDown(IN_MOVERIGHT) then targetSteer = targetSteer - 1 end
        local handbrake = ply:KeyDown(IN_JUMP)
        isReversing = (throttle < 0)
        targetSpeed = handbrake and 0 or ((throttle > 0) and (TBMG_TRAFFIC and TBMG_TRAFFIC.PlayerHighway(self) and TBMG_ROADS.HighwaySpeed or 740) or ((throttle < 0) and -220 or 0))
    elseif self.Dismounted or self.IsDestroyed or (TBMG_IsAIDisabled and TBMG_IsAIDisabled()) then
        self.CurSpeed = Lerp(math.min(1, dt * 6), self.CurSpeed or 0, 0)
        self:SetCabSpeed(self.CurSpeed)
        self:NextThink(now + 0.12)
        return true
    else
        local tgt = self:GetPursuitTarget()
        local ignorePly = TBMG_IgnorePlayers and TBMG_IgnorePlayers() or false
        local validTgt = IsValid(tgt) and (
            ((not ignorePly) and tgt:IsPlayer() and tgt:Alive() and tgt:GetNWInt("MCPD_WantedStars", 0) >= 2)
            or (tgt:IsNPC() and tgt:Health() > 0 and tgt.IsTBMGRPGGang)
        )
        if not validTgt then
            tgt = self:FindPatrolThreat()
            validTgt = IsValid(tgt)
            self:SetPursuitTarget(validTgt and tgt or NULL)
        end

        pursuing = validTgt
        self:SetSirenState(pursuing)

        local pursuePos = pursuing and tgt:GetPos() or nil
        if TBMG_AUTOPILOT and TBMG_AUTOPILOT.ComputeDriveCommand then
            local fTbl = { self }
            if pursuing and IsValid(tgt) then fTbl[2] = tgt end
            local cmd = TBMG_AUTOPILOT.ComputeDriveCommand(self, pos, fwd, right, self.CurSpeed or 0, {
                profile            = "police_semi",
                goalPos            = pursuePos,
                maxSpeed           = pursuing and PURSUIT_SPEED or PATROL_SPEED,
                isEmergency        = pursuing,
                brushOnly          = pursuing,
                filter             = fTbl,
                ignoreTrafficYield = pursuing,
            })
            targetSteer = cmd.steer
            targetSpeed = cmd.targetSpeed
            isReversing = cmd.isReversing
            self.AP_ForcedSignal = cmd.forcedSignal or 0

            if pursuing and (not isReversing) and pursuePos and pos:DistToSqr(pursuePos) <= (620 * 620) and now >= (self.NextHornTime or 0) then
                self.NextHornTime = now + math.Rand(5.5, 8.5)
                self:SetHornUntil(now + 1.4)
                self:EmitSound(HORN_SOUND, 82, math.random(106, 114), 0.58, CHAN_VOICE)
            end
        else
            local desiredSteer = 0
            if TBMG_TRAFFIC and TBMG_TRAFFIC.ComputeRoadSteering then
                desiredSteer = TBMG_TRAFFIC.ComputeRoadSteering(self, pos, fwd, right, { self }, pursuePos, false, true)
            end
            targetSteer = desiredSteer
            targetSpeed = Lerp(math.abs(self.SmoothSteer or 0), pursuing and PURSUIT_SPEED or PATROL_SPEED, CORNER_SPEED)
        end
    end

    self.SmoothSteer = Lerp(math.min(1, dt * 5.6), self.SmoothSteer or 0, math.Clamp(targetSteer, -1, 1))
    self:SetSteerAngle(self.SmoothSteer)

    if TBMG_TRAFFIC and TBMG_TRAFFIC.UpdateVehicleSignals then
        TBMG_TRAFFIC.UpdateVehicleSignals(self, self.SmoothSteer, targetSpeed < (self.CurSpeed or 0) - 70, isReversing, self.AP_ForcedSignal or 0)
    end

    local accel    = (math.abs(targetSpeed) > math.abs(self.CurSpeed)) and 380 or 460
    if (self.TBMG_Highway or (playerDriven and self.PlayerOnHighway)) then accel = (math.abs(targetSpeed) > math.abs(self.CurSpeed)) and 750 or 900 end
    local spdDelta = math.Clamp(targetSpeed - self.CurSpeed, -accel * dt, accel * dt)
    self.CurSpeed  = self.CurSpeed + spdDelta
    self:SetCabSpeed(self.CurSpeed)

    local speedRatio = math.Clamp(math.abs(self.CurSpeed) / 140, 0.2, 1.0)
    local dirSign    = (self.CurSpeed >= 0) and 1 or -1
    if TBMG_TRAFFIC and TBMG_TRAFFIC.GetYawRate then
        -- real turning geometry: no spinning on the spot, wide at low speed, grip-limited at high speed
        local lockMul = playerDriven and Lerp(math.Clamp((math.abs(self.CurSpeed) - 120) / 420, 0, 1), 1.0, 0.5) or 1
        local latMul = 1
        if playerDriven and self.PlayerOnHighway then latMul, lockMul = TBMG_TRAFFIC.HighwaySteering(self, self.CurSpeed, latMul, lockMul) end
        self.CurYaw = (self.CurYaw + TBMG_TRAFFIC.GetYawRate(self, self.CurSpeed, self.SmoothSteer, latMul, lockMul) * dt) % 360
    else
        self.CurYaw = (self.CurYaw + self.SmoothSteer * MAX_YAW_RATE * speedRatio * dirSign * dt) % 360
    end

    fwd   = Angle(0, self.CurYaw, 0):Forward()
    right = Vector(fwd.y, -fwd.x, 0)

    local nextXY = pos + fwd * (self.CurSpeed * dt)

    if playerDriven and math.abs(self.CurSpeed) > 1
        and TBMG_TRAFFIC.SemiHitsWall(self, pos, nextXY, fwd, self.CurSpeed, dt) then
        self.CurSpeed = 0
        self:SetCabSpeed(0)
        nextXY = pos
    end

    local function SampleGroundZ(pt)
        local tr = util.TraceLine({
            start  = Vector(pt.x, pt.y, pos.z + 72),
            endpos = Vector(pt.x, pt.y, pos.z - 140),
            filter = { self },
            mask   = MASK_SOLID_BRUSHONLY,
        })
        if tr.Hit and not tr.StartSolid then return tr.HitPos.z end
        return nil
    end

    local zFront = SampleGroundZ(nextXY + fwd * 96)
    local zRear  = SampleGroundZ(nextXY - fwd * 76)
    local zLeft  = SampleGroundZ(nextXY - right * 44)
    local zRight = SampleGroundZ(nextXY + right * 44)

    local targetZ = pos.z
    if zFront and zRear then
        targetZ = (zFront + zRear) * 0.5
        local wantPitch = math.Clamp(-math.deg(math.atan2(zFront - zRear, 172)), -22, 22)
        self.CurPitch = Lerp(math.min(1, dt * 8), self.CurPitch or 0, wantPitch)
    elseif zFront then
        targetZ = zFront
    elseif zRear then
        targetZ = zRear
    end
    if zLeft and zRight then
        local wantRoll = math.Clamp(math.deg(math.atan2(zLeft - zRight, 88)), -16, 16)
        self.CurRoll = Lerp(math.min(1, dt * 8), self.CurRoll or 0, wantRoll)
    end

    local newPos = Vector(nextXY.x, nextXY.y, Lerp(math.min(1, dt * 14), pos.z, targetZ))
    local newAng = Angle(self.CurPitch, self.CurYaw, self.CurRoll)
    if util.IsInWorld(newPos + Vector(0, 0, 48)) then
        self:SetPos(newPos)
    end
    self:SetAngles(newAng)

    local cabPhys = self:GetPhysicsObject()
    if IsValid(cabPhys) then
        cabPhys:SetPos(self:GetPos())
        cabPhys:SetAngles(newAng)
    end

    if self.EnginePatch then
        local wantPitch = math.Clamp(82 + (math.abs(self.CurSpeed) / PURSUIT_SPEED) * 38, 82, 124)
        self.EnginePatch:ChangePitch(math.Round(wantPitch), 0.1)
    end

    if not isReversing and math.abs(self.CurSpeed) > 60 then
        self:RunBullbarSweep(now, newPos, fwd, right, pursuing, playerDriven)
    end

    self:NextThink(playerDriven and now or (now + 0.025))
    return true
end
