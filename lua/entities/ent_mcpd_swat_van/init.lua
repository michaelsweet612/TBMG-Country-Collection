AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- ============================================================================
-- MCPD ARMORED SWAT / MILITARY TROOP TRANSPORT VAN
--   • Carries a full 4-man squad (4 MCPD SWAT Officers at 4*-5*, or 4 Combine
--     Military Soldiers/Elites at 6*-8*!).
--   • Squad deploys out the rear double doors when the van is downed/heavily
--     damaged, hijacked, or when a wanted suspect stops moving for 50 seconds!
--   • Full Squad Re-Boarding: surviving SWAT/Military units run back to the
--     parked SWAT Van, climb back in through the rear doors, and resume chase!
--   • Stealable (`Press E`) with W/A/S/D driving and [R] dual strobe sirens!
-- ============================================================================

local MAX_TROOPS = 4

function ENT:Initialize()
    local vKey = (self.InitialVariant == "police_van") and "police_van" or "swat_van"
    self.VariantKey        = vKey
    self.IsPoliceVan       = (vKey == "police_van")
    self.PrintName         = self.IsPoliceVan and "MCPD Police Van" or "MCPD SWAT Van"
    self.MaxHP             = self.IsPoliceVan and 460 or 620
    self.Dismounted        = false
    self.IsDestroyed       = false
    self.TroopCount        = MAX_TROOPS
    self.EmptySince        = 0
    self.NextReboardCheck  = 0
    self.PlayerDriver      = NULL
    self.PlayerSeat        = NULL
    self.SirenSoundOn      = false
    self.EnginePatch       = nil
    self.LastCheckPos      = self:GetPos()
    self.LastMoveCheck     = CurTime()
    self.ReverseUntil      = 0
    self.ReverseSign       = 1
    self.SmoothSteer       = 0
    self.CurEnginePitch    = 86
    self.NextSkidSound     = 0
    self.RoadTurnBias      = math.Rand(-1, 1)
    self.NextBiasFlip      = CurTime() + math.Rand(5.0, 10.0)
    self.SpawnTime         = CurTime()
    self.TargetStoppedSecs = 0

    self:SetModel(TBMG_VehInfo(vKey).model)
    self:PhysicsInit(SOLID_VPHYSICS)
    self:SetMoveType(MOVETYPE_VPHYSICS)
    self:SetSolid(SOLID_VPHYSICS)
    self:SetUseType(SIMPLE_USE)
    self:SetHealth(self.MaxHP)
    self:SetMaxHealth(self.MaxHP)
    self:SetDriverPresent(true)
    self:SetTroopsAboard(MAX_TROOPS)
    self:SetVehicleVariant(vKey)

    local phys = self:GetPhysicsObject()
    if IsValid(phys) then
        phys:SetMass(self.IsPoliceVan and 1750 or 2050)
        phys:SetMaterial("gmod_ice")
        phys:SetDamping(0.18, 2.2)
        phys:Wake()
    end

    self.EnginePatch = CreateSound(self, "vehicles/apc/apc_cruise_loop3.wav")
    if self.EnginePatch then
        self.EnginePatch:PlayEx(0.44, 86)
    end

    if self.PatrolMode then
        self:SetSirenActive(false)
    else
        self:SetSirenState(true)
    end
end

function ENT:SetSirenState(on)
    self:SetSirenActive(on == true)
    if on and not self.SirenSoundOn then
        self.SirenSoundOn = true
        self:EmitSound("ambient/alarms/apc_alarm_loop1.wav", 94, 98, 0.72, CHAN_STATIC)
    elseif not on and self.SirenSoundOn then
        self.SirenSoundOn = false
        self:StopSound("ambient/alarms/apc_alarm_loop1.wav")
    end
end

function ENT:OnRemove()
    self:StopSound("ambient/alarms/apc_alarm_loop1.wav")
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
    else
        self:EmitSound("ambient/alarms/klaxon1.wav", 82, 102, 0.55, CHAN_AUTO)
    end
end

function ENT:OnPlayerExitVehicle(ply)
    self.EmptySince = CurTime()
    self.Dismounted = true
    self:SetDriverPresent(false)
    local phys = self:GetPhysicsObject()
    if IsValid(phys) then phys:SetMaterial("metalvehicle") end
end

function ENT:Use(activator, caller)
    if self.IsDestroyed or not IsValid(activator) or not activator:IsPlayer() or not activator:Alive() then return end
    if IsValid(self.PlayerDriver) or activator:InVehicle() then return end

    local isOnDuty = activator:GetNWBool("MCPD_PlayerOnDuty", false)
    if not isOnDuty then
        if not self.Dismounted and self.TroopCount > 0 then
            self:DeploySquad(activator, true)
        end
        if MCPD_POLICE and MCPD_POLICE.ReportStolenPoliceVehicle then
            MCPD_POLICE.ReportStolenPoliceVehicle(activator, self)
        end
    end

    self.Dismounted = true
    self:SetDriverPresent(false)
    if not self.EnginePatch then
        self.EnginePatch = CreateSound(self, "vehicles/apc/apc_cruise_loop3.wav")
        if self.EnginePatch then self.EnginePatch:PlayEx(0.44, 86) end
    end

    if TBMG_TRAFFIC and TBMG_TRAFFIC.EnterStolenVehicle then
        local vLabel = self.IsPoliceVan and "MCPD Police Van" or "MCPD SWAT Van"
        local hint = isOnDuty
            and ("[" .. vLabel .. "] On-Duty MCPD Transport! Drive with W/A/S/D, [SPACE] brake, [R] toggle sirens, [E] exit.")
            or  ("[" .. vLabel .. "] Stolen! Drive with W/A/S/D, [SPACE] brake, [R] toggle sirens, [E] exit.")
        TBMG_TRAFFIC.EnterStolenVehicle(self, activator, TBMG_VehSeatPos(self.VariantKey), Angle(0, 0, 0), hint)
    end
end

--- Unloads all remaining SWAT / Combine Military troops out the rear double doors!
function ENT:DeploySquad(target, wasHijacked)
    if self.Dismounted and self.TroopCount <= 0 then return end
    local count = math.max(1, self.TroopCount or MAX_TROOPS)
    self.TroopCount = 0
    self.Dismounted = true
    self.EmptySince = CurTime()
    self:SetDriverPresent(false)
    self:SetTroopsAboard(0)

    if not wasHijacked then
        self:SetSirenState(false)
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

    self:EmitSound("doors/door_metal_medium_open1.wav", 88, 96, 0.9, CHAN_AUTO)
    self:EmitSound("vehicles/v8/skid_normalfriction.wav", 82, math.random(92, 102), 0.55, CHAN_AUTO)

    local nose, carRight = TBMG_TRAFFIC.GetJeepAxes(self)
    local isMil = self.IsMilitaryVan or (IsValid(target) and target:IsPlayer() and target:GetNWInt("MCPD_WantedStars", 0) >= 6)
    local basePos = self:GetPos()

    local offsets = {
        -nose * 124 - carRight * 26,
        -nose * 124 + carRight * 26,
        -nose * 156 - carRight * 34,
        -nose * 156 + carRight * 34,
    }

    for i = 1, count do
        local off = offsets[((i - 1) % #offsets) + 1]
        local cand = basePos + off + Vector(0, 0, 14)
        local tr = util.TraceHull({
            start  = basePos + Vector(0, 0, 44),
            endpos = cand,
            mins   = Vector(-16, -16, 0),
            maxs   = Vector( 16,  16, 72),
            filter = { self },
            mask   = MASK_NPCSOLID,
        })
        local spawnPos = tr.Hit and (tr.HitPos - off:GetNormalized() * 14) or cand
        local unit = nil
        local tgtStars = IsValid(target) and target:GetNWInt("MCPD_WantedStars", 0) or 0
        if (not self.IsPoliceVan) and isMil and tgtStars >= 8 and MCPD_POLICE and MCPD_POLICE.SpawnCombineSoldierAt then
            unit = MCPD_POLICE.SpawnCombineSoldierAt(spawnPos, target, true)
        elseif MCPD_POLICE and MCPD_POLICE.SpawnArmedOfficerAt then
            local deployRank = self.IsPoliceVan and math.random(1, 3) or 5
            unit = MCPD_POLICE.SpawnArmedOfficerAt(spawnPos, deployRank, target)
        end
        if IsValid(unit) then
            unit.MCPD_IsReinforcement = true
            unit.MCPD_LastVehicle     = self
            if IsValid(target) and ((target:IsPlayer() and target:Alive() and (wasHijacked or target:GetNWInt("MCPD_WantedStars", 0) >= 2)) or target:IsNPC()) then
                unit:AddEntityRelationship(target, D_HT, 99)
                unit:UpdateEnemyMemory(target, target:GetPos())
                unit:SetEnemy(target)
                if unit:Visible(target) then
                    unit:SetSchedule(SCHED_RANGE_ATTACK1)
                end
            end
        end
    end

end

function ENT:FindPatrolThreat()
    local pos = self:GetPos()
    for _, ply in ipairs(player.GetAll()) do
        if IsValid(ply) and ply:Alive() and not ply:GetNWBool("MCPD_PlayerOnDuty", false) and ply:GetNWInt("MCPD_WantedStars", 0) >= 2 then
            if ply:GetPos():DistToSqr(pos) <= (2800 * 2800) then
                return ply
            end
        end
    end
    for _, cit in ipairs(ents.FindByClass("npc_citizen")) do
        if IsValid(cit) and cit:Health() > 0 and (cit.IsTBMGRPGGang or cit:GetNWInt("MCPD_WantedStars", 0) >= 2) then
            if cit:GetPos():DistToSqr(pos) <= (2200 * 2200) then
                return cit
            end
        end
    end
    return NULL
end

--- Lets dismounted SWAT Officers & Combine Military Soldiers run back and RE-BOARD the SWAT Van!
function ENT:TryReboardSquad(now)
    if self.IsDestroyed or IsValid(self.PlayerDriver) then return false end
    if now < (self.NextReboardCheck or 0) then return false end
    self.NextReboardCheck = now + 0.85

    local pos = self:GetPos()
    local nose = TBMG_TRAFFIC.GetJeepAxes(self)
    local rearDoorPos = pos - nose * 120
    local threat = self:FindPatrolThreat()

    local shouldBoard = false
    if not IsValid(threat) then
        shouldBoard = (now - (self.EmptySince or now)) >= 4.0
    else
        local tDist = threat:GetPos():Distance(pos)
        local tInCar = threat:IsPlayer() and (threat:InVehicle() or threat:GetVelocity():Length2D() > 320)
        if tDist > 680 or (tInCar and tDist > 340) then
            shouldBoard = true
        end
    end
    if not shouldBoard then return false end

    -- Gather nearby living SWAT / MCPD / Combine Military units
    local nearby = {}
    for _, cls in ipairs({ "npc_metropolice", "npc_combine_s" }) do
        for _, npc in ipairs(ents.FindByClass(cls)) do
            if IsValid(npc) and npc:Health() > 0 and (npc.IsMCPDUnit or npc.IsMCPDMilitary) and not npc.IsMCPDAreaGuard and not npc.IsMCPDJuggernaut and not npc.IsMCPDParkingOfficer then
                local d2 = npc:GetPos():DistToSqr(rearDoorPos)
                if d2 <= (1250 * 1250) then
                    nearby[#nearby + 1] = { npc = npc, d2 = d2 }
                end
            end
        end
    end
    table.sort(nearby, function(a, b) return a.d2 < b.d2 end)

    local approaching = 0
    for i = 1, math.min(MAX_TROOPS - self.TroopCount, #nearby) do
        local u = nearby[i]
        if u.d2 <= (165 * 165) then
            if u.npc.IsMCPDMilitary then self.IsMilitaryVan = true end
            u.npc:Remove()
            self.TroopCount = math.min(MAX_TROOPS, self.TroopCount + 1)
            self:SetTroopsAboard(self.TroopCount)
            self:EmitSound("doors/door_metal_medium_close1.wav", 80, 102, 0.85, CHAN_AUTO)
        else
            u.npc:SetLastPosition(rearDoorPos)
            u.npc:SetSchedule(SCHED_FORCED_GO_RUN)
            approaching = approaching + 1
        end
    end

    -- Roll out once full (4 troops) OR at least 1 driver is aboard and nobody else is still walking up!
    if self.TroopCount >= MAX_TROOPS or (self.TroopCount >= 1 and approaching == 0) then
        self.Dismounted        = false
        self.TargetStoppedSecs = 0
        self:SetDriverPresent(true)
        local phys = self:GetPhysicsObject()
        if IsValid(phys) then
            phys:SetMaterial("gmod_ice")
            phys:Wake()
        end
        if not self.EnginePatch then
            self.EnginePatch = CreateSound(self, "vehicles/apc/apc_cruise_loop3.wav")
            if self.EnginePatch then self.EnginePatch:PlayEx(0.44, 86) end
        end
        if IsValid(threat) then
            self:SetPursuitTarget(threat)
            self:SetSirenState(true)
        else
            self.PatrolMode = true
            self:SetPursuitTarget(NULL)
            self:SetSirenState(false)
        end
        return true
    end
    return false
end

function ENT:PhysicsCollide(data, phys)
    if self.IsDestroyed or IsValid(self.PlayerDriver) then return end
    if (data.Speed or 0) < 125 then return end
    local hit = data.HitEntity
    if not IsValid(hit) or hit:IsWorld() then return end

    local driver = MCPD_POLICE and MCPD_POLICE.GetVehicleDriverPlayer and MCPD_POLICE.GetVehicleDriverPlayer(hit) or nil
    if IsValid(driver) and driver:IsPlayer() and driver:Alive() and MCPD_POLICE and MCPD_POLICE.ReportPoliceVehicleCrime then
        MCPD_POLICE.ReportPoliceVehicleCrime(driver, self, "ram")
    end
end

function ENT:OnTakeDamage(dmginfo)
    local dmg = dmginfo:GetDamage()
    if dmg <= 0 then return end

    local att = dmginfo:GetAttacker()
    if IsValid(att) and att:IsPlayer() and att:Alive() and not IsValid(self.PlayerDriver) and MCPD_POLICE and MCPD_POLICE.ReportPoliceVehicleCrime then
        MCPD_POLICE.ReportPoliceVehicleCrime(att, self, "shot")
    end

    self:SetHealth(self:Health() - dmg)
    -- If player downs/heavily damages the SWAT Van, the whole squad piles out immediately!
    if self:Health() <= (self.MaxHP * 0.45) and not self.Dismounted and self.TroopCount > 0 then
        local attacker = dmginfo:GetAttacker()
        local tgt = IsValid(attacker) and attacker or self:GetPursuitTarget()
        self:DeploySquad(tgt, false)
    end
    if self:Health() <= 0 and not self.IsDestroyed then
        self.IsDestroyed = true
        self:Ignite(6)
        if not self.Dismounted and self.TroopCount > 0 then
            self:DeploySquad(self:GetPursuitTarget(), false)
        end
        timer.Simple(16, function()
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
            TBMG_TRAFFIC.DriveStolenJeep(self, phys, dt, 640)
        end
        self:NextThink(now)
        return true
    end

    if TBMG_IsAIDisabled and TBMG_IsAIDisabled() then
        self:NextThink(now + 0.25)
        return true
    end

    if self.Dismounted then
        if self:TryReboardSquad(now) then
            self:NextThink(now + dt)
            return true
        end
        if (not self.PatrolMode) and self.EmptySince > 0 and (now - self.EmptySince) > 105 then
            self:Remove()
            return true
        end
        self:NextThink(now + 0.25)
        return true
    end

    local tgt = self:GetPursuitTarget()
    local ignorePly = TBMG_IgnorePlayers and TBMG_IgnorePlayers() or false
    local isWantedPly = (not ignorePly) and IsValid(tgt) and tgt:IsPlayer() and tgt:Alive() and tgt:GetNWInt("MCPD_WantedStars", 0) >= 2

    if self.PatrolMode then
        if not isWantedPly then
            local found = self:FindPatrolThreat()
            if IsValid(found) then
                self:SetPursuitTarget(found)
                self:SetSirenState(true)
                tgt = found
                isWantedPly = true
            else
                if IsValid(tgt) then self:SetPursuitTarget(NULL) end
                self:SetSirenState(false)
            end
        else
            self:SetSirenState(true)
        end
    elseif not isWantedPly then
        self:SetSirenState(false)
        self.PatrolMode = true
    end

    local pos = self:GetPos()
    local phys = self:GetPhysicsObject()
    if not IsValid(phys) or not TBMG_TRAFFIC then
        self:NextThink(now + 0.2)
        return true
    end
    phys:Wake()

    if isWantedPly then
        local tgtPos = tgt:GetPos()
        local dist   = pos:Distance(tgtPos)
        local tgtInVeh, tgtRootVeh, tgtSpd, tgtVel = false, NULL, 0, Vector(0, 0, 0)
        if MCPD_POLICE and MCPD_POLICE.GetPlayerVehicleInfo then
            tgtInVeh, tgtRootVeh, tgtSpd, tgtVel = MCPD_POLICE.GetPlayerVehicleInfo(tgt)
        else
            tgtInVeh = tgt:InVehicle()
            tgtVel   = tgt:GetVelocity()
            tgtSpd   = tgtVel:Length2D()
        end

        -- Wait `mcpd_stop_bail_seconds` (default 50s) if the player stops moving before unloading the squad!
        local cvStopSecs = GetConVar("mcpd_stop_bail_seconds")
        local stopWaitLimit = cvStopSecs and math.Clamp(cvStopSecs:GetFloat(), 5, 120) or 50.0
        if tgtSpd <= 35 and dist <= 620 then
            self.TargetStoppedSecs = (self.TargetStoppedSecs or 0) + dt
            if self.TargetStoppedSecs >= stopWaitLimit then
                self:DeploySquad(tgt, false)
                self:NextThink(now + 0.2)
                return true
            end
        elseif tgtSpd > 45 then
            self.TargetStoppedSecs = 0
        end

        local nose, carRight = TBMG_TRAFFIC.GetJeepAxes(self)
        local curVel = phys:GetVelocity()
        local curFwd = curVel.x * nose.x + curVel.y * nose.y
        local filterTbl = { self, tgt }
        if IsValid(tgtRootVeh) then filterTbl[#filterTbl + 1] = tgtRootVeh end

        local aimPoint = tgtPos + tgtVel * 0.25
        local maxSpd = tgtInVeh and 610 or 460
        if tgtSpd <= 35 and dist <= 420 then
            maxSpd = Lerp(math.Clamp((dist - 220) / 200, 0, 1), 0, 280)
        end

        if TBMG_AUTOPILOT and TBMG_AUTOPILOT.ComputeDriveCommand then
            local cmd = TBMG_AUTOPILOT.ComputeDriveCommand(self, pos, nose, carRight, curFwd, {
                profile            = "swat_van",
                goalPos            = aimPoint,
                maxSpeed           = maxSpd,
                isEmergency        = self:GetSirenActive(),
                filter             = filterTbl,
                ignoreTrafficYield = self:GetSirenActive(),
            })
            TBMG_TRAFFIC.UpdateVehicleSignals(self, cmd.steer, cmd.isBraking, cmd.isReversing, cmd.forcedSignal or 0)
            TBMG_TRAFFIC.ApplyJeepSuspensionPhysics(self, phys, dt, cmd.steer, cmd.targetSpeed, cmd.isReversing)
        else
            local desiredSteer, fCenter = TBMG_TRAFFIC.ComputeRoadSteering(self, pos, nose, carRight, filterTbl, aimPoint, false)
            local finalSpd = ((fCenter < 0.38) and math.min(maxSpd, 170) or maxSpd) * Lerp(math.abs(desiredSteer), 1.0, 0.62)
            TBMG_TRAFFIC.UpdateVehicleSignals(self, desiredSteer, finalSpd < (curVel:Length2D() - 55), false, 0)
            TBMG_TRAFFIC.ApplyJeepSuspensionPhysics(self, phys, dt, desiredSteer, finalSpd, false)
        end
    else
        -- Calm road-following SWAT patrol via Smart Autopilot (obeys red lights, stays off sidewalks!)
        if now >= (self.NextBiasFlip or 0) then
            self.NextBiasFlip = now + math.Rand(5.0, 10.0)
            self.RoadTurnBias = math.Rand(-1, 1)
        end
        local nose, carRight = TBMG_TRAFFIC.GetJeepAxes(self)
        local curVel = phys:GetVelocity()
        local curFwd = curVel.x * nose.x + curVel.y * nose.y
        if TBMG_AUTOPILOT and TBMG_AUTOPILOT.ComputeDriveCommand then
            local cmd = TBMG_AUTOPILOT.ComputeDriveCommand(self, pos, nose, carRight, curFwd, {
                profile  = "swat_van",
                maxSpeed = 300,
                filter   = { self },
            })
            TBMG_TRAFFIC.UpdateVehicleSignals(self, cmd.steer, cmd.isBraking, cmd.isReversing, cmd.forcedSignal or 0)
            TBMG_TRAFFIC.ApplyJeepSuspensionPhysics(self, phys, dt, cmd.steer, cmd.targetSpeed, cmd.isReversing)
        else
            local desiredSteer, fCenter = TBMG_TRAFFIC.ComputeRoadSteering(self, pos, nose, carRight, { self }, nil, false)
            local patrolSpd = ((fCenter < 0.48) and 170 or 300) * Lerp(math.abs(desiredSteer), 1.0, 0.58)
            TBMG_TRAFFIC.UpdateVehicleSignals(self, desiredSteer, patrolSpd < 15, false, 0)
            TBMG_TRAFFIC.ApplyJeepSuspensionPhysics(self, phys, dt, desiredSteer, patrolSpd, false)
        end
    end

    self:NextThink(now + dt)
    return true
end
