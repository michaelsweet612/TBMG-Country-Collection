AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

local PULLOVER_PA_CLIPS = {
    "npc_grigori_brother/mcpd_pullover_1.wav",
    "npc_grigori_brother/mcpd_pullover_2.wav",
    "npc_grigori_brother/mcpd_pullover_3.wav",
}

local MCPD_PA_LINES = {
    { text = "[MCPD PA] This is the MCPD, also named the Main City Police Department. I demand you to pull over now.", escalate = false },
    { text = "[MCPD PA] This is the MCPD. If you don't pull over now, we might just shoot you.", escalate = false },
    { text = "[MCPD PA] If you do not pull over now, you are now committing another crime — we're adding another star!", escalate = true },
    { text = "[MCPD PA] This is the MCPD. Don't make us give you a reason to shoot you because we won't hesitate!", escalate = false },
    { text = "[MCPD PA] Main City Police Department! Pull over your vehicle immediately or lethal force is authorized!", escalate = false },
    { text = "[MCPD PA] This is the MCPD! Stop your vehicle right now before we box you in and open fire!", escalate = false },
}

local VARIANT_STATS = {
    cruiser          = { hp = 340, mass = 1450, maxSpeed = 740, seatOff = Vector(-15, -10, 20), title = "MCPD Patrol Cruiser" },
    crown_vic        = { hp = 380, mass = 1560, maxSpeed = 735, seatOff = Vector(-15, -10, 20), title = "MCPD Crown Vic" },
    foot_explorer    = { hp = 440, mass = 1740, maxSpeed = 720, seatOff = Vector(-15,  -6, 26), title = "MCPD Foot Explorer" },
    interceptor      = { hp = 350, mass = 1420, maxSpeed = 835, seatOff = Vector(-15, -12, 9), title = "MCPD Street Interceptor" },   -- low-slung supercar: seat sits near the floor
    pink_interceptor = { hp = 360, mass = 1420, maxSpeed = 845, seatOff = Vector(-15, -10, 20), title = "MCPD Pink Interceptor" },
    parking_enforce  = { hp = 290, mass = 1320, maxSpeed = 590, seatOff = Vector(-15, -10, 20), title = "MCPD Parking Enforcement", isParking = true },
}

function ENT:Initialize()
    local vKey = self.InitialVariant
    if not vKey or not VARIANT_STATS[vKey] then vKey = "cruiser" end
    local vStat = VARIANT_STATS[vKey]

    self.VariantKey           = vKey
    self.VariantStats         = vStat
    self.IsParkingEnforcement = (vStat.isParking == true)
    self.PrintName            = vStat.title
    self.MaxHP                = vStat.hp
    self.Dismounted           = false
    self.IsDestroyed          = false
    self.EmptySince           = 0
    self.NextReboardCheck     = 0
    self.PlayerDriver         = NULL
    self.PlayerSeat           = NULL
    self.OfficerRank          = self.IsParkingEnforcement and 8 or math.random(1, 3)
    self.SirenSoundOn         = false
    self.ParkingTargetVeh     = NULL
    self.ParkingTargetOwner   = NULL
    self.ParkingTicketUntil   = 0
    self.NextParkingScan      = CurTime() + 1.5
    self.EnginePatch       = nil
    self.LastCheckPos      = self:GetPos()
    self.LastMoveCheck     = CurTime()
    self.ReverseUntil      = 0
    self.ReverseSign       = 1
    self.SmoothSteer       = 0
    self.CurEnginePitch    = 92
    self.NextSkidSound     = 0
    self.NextMegaphone     = CurTime() + 1.2
    self.RoadTurnBias      = math.Rand(-1, 1)
    self.NextBiasFlip      = CurTime() + math.Rand(5.0, 10.0)
    self.SpawnTime         = CurTime()
    self.TargetStoppedSecs = 0
    self.NextPitImpulse    = 0
    self.NextBrakeSqueal   = 0
    self.LastPAIdx         = 0
    self.PitSide           = nil

    -- Real HL2 Jeep chassis (`models/buggy.mdl`) with 4-wheel curb-climbing suspension!
    self:SetModel("models/buggy.mdl")
    self:SetColor(Color(22, 28, 42))
    self:PhysicsInit(SOLID_VPHYSICS)
    self:SetMoveType(MOVETYPE_VPHYSICS)
    self:SetSolid(SOLID_VPHYSICS)
    self:SetUseType(SIMPLE_USE)
    self:SetHealth(self.MaxHP)
    self:SetMaxHealth(self.MaxHP)
    self:SetDriverPresent(true)
    self:SetVehicleVariant(vKey)

    local phys = self:GetPhysicsObject()
    if IsValid(phys) then
        phys:SetMass(vStat.mass)
        phys:SetMaterial(self.RoadblockMode and "metalvehicle" or "gmod_ice")
        phys:SetDamping(0.16, 2.0)
        phys:Wake()
    end

    self.EnginePatch = CreateSound(self, "vehicles/apc/apc_cruise_loop3.wav")
    if self.EnginePatch then
        self.EnginePatch:PlayEx(0.40, 92)
    end

    if self.PatrolMode and not self.RoadblockMode then
        self:SetSirenActive(false)
    else
        self:SetSirenState(true)
    end
end

function ENT:SetSirenState(on)
    self:SetSirenActive(on)
    if self.IsParkingEnforcement then
        -- Parking Enforcement flashes its amber & blue roof bar silently (no loud pursuit wail!)
        return
    end
    if on and not self.SirenSoundOn then
        self.SirenSoundOn = true
        self:EmitSound("ambient/alarms/apc_alarm_loop1.wav", 92, 105, 0.70, CHAN_STATIC)
    elseif not on and self.SirenSoundOn then
        self.SirenSoundOn = false
        self:StopSound("ambient/alarms/apc_alarm_loop1.wav")
    end
end

function ENT:EmitPullOverMegaphone(tgt)
    local now = CurTime()
    if now < (self.NextMegaphone or 0) then return end
    self.NextMegaphone = now + math.Rand(6.5, 10.5)

    local clip = PULLOVER_PA_CLIPS[math.random(1, #PULLOVER_PA_CLIPS)]
    self:EmitSound(clip, 96, 100, 1.0, CHAN_VOICE)

    local idx = math.random(1, #MCPD_PA_LINES)
    if idx == self.LastPAIdx then
        idx = (idx % #MCPD_PA_LINES) + 1
    end
    -- Don't broadcast the "another star" line during a 0-star traffic stop (keep it for active wanted chases!)
    local isWanted = IsValid(tgt) and tgt:IsPlayer() and tgt:GetNWInt("MCPD_WantedStars", 0) >= 1
    if MCPD_PA_LINES[idx].escalate and not isWanted then
        idx = 1
    end
    self.LastPAIdx = idx
    local entry = MCPD_PA_LINES[idx]

    if IsValid(tgt) and tgt:IsPlayer() then
        if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
            BARNACLE_GIANT.EmitCaption(self, entry.text, 3.8, 1600, "120,195,255", "mcpd_pa_pullover", 3.5)
        end
        if entry.escalate and isWanted and MCPD_POLICE and MCPD_POLICE.TriggerPursuitCrimeWarning then
            MCPD_POLICE.TriggerPursuitCrimeWarning(tgt, self)
        end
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
        self:EmitSound("ambient/alarms/klaxon1.wav", 80, 118, 0.50, CHAN_AUTO)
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
    if isOnDuty then
        -- On-duty MCPD officer takes command cleanly without triggering GTA or turning AI cops hostile!
        self.Dismounted = true
        self:SetDriverPresent(false)
    else
        -- Yank the officer out if one is inside & escalate to 2 Stars for stealing a police cruiser!
        if not self.Dismounted then
            self:DismountOfficer(activator, true)
        end
        if MCPD_POLICE and MCPD_POLICE.ReportStolenPoliceVehicle then
            MCPD_POLICE.ReportStolenPoliceVehicle(activator, self)
        end
    end

    self.RoadblockMode = false
    self.PullOverMode  = false
    self.Dismounted    = true
    self:SetDriverPresent(false)

    if not self.EnginePatch then
        self.EnginePatch = CreateSound(self, "vehicles/apc/apc_cruise_loop3.wav")
        if self.EnginePatch then self.EnginePatch:PlayEx(0.40, 92) end
    end

    if TBMG_TRAFFIC and TBMG_TRAFFIC.EnterStolenVehicle then
        local st = self.VariantStats or VARIANT_STATS.cruiser
        local hint = isOnDuty
            and ("[" .. st.title .. "] On-Duty MCPD Patrol! Drive with W/A/S/D, [SPACE] brake, [R] toggle sirens, [E] exit.")
            or  ("[" .. st.title .. "] Stolen! Drive with W/A/S/D, [SPACE] brake, [R] toggle sirens, [E] exit.")
        TBMG_TRAFFIC.EnterStolenVehicle(self, activator, st.seatOff, Angle(0, 0, 0), hint)
    end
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

    local phys = self:GetPhysicsObject()
    if IsValid(phys) and not wasHijacked then
        phys:SetMaterial("metalvehicle")
        phys:SetVelocity(phys:GetVelocity() * 0.22)
    end
    self:EmitSound("vehicles/v8/skid_normalfriction.wav", 80, math.random(95, 106), 0.55, CHAN_AUTO)

    -- Step cleanly out the driver's left door (-carRight on models/buggy.mdl = -self:GetForward())
    local _, carRight = TBMG_TRAFFIC.GetJeepAxes(self)
    local sidePos = self:GetPos() - carRight * 76 + Vector(0, 0, 14)
    local tr = util.TraceHull({
        start  = self:GetPos() + Vector(0, 0, 40),
        endpos = sidePos,
        mins   = Vector(-16, -16, 0),
        maxs   = Vector(16, 16, 72),
        filter = { self },
        mask   = MASK_NPCSOLID,
    })
    local spawnPos = tr.Hit and (self:GetPos() + carRight * 76 + Vector(0, 0, 14)) or sidePos

    local officer = nil
    if MCPD_POLICE and MCPD_POLICE.SpawnArmedOfficerAt then
        officer = MCPD_POLICE.SpawnArmedOfficerAt(spawnPos, self.OfficerRank, self.IsParkingEnforcement and NULL or target)
    end
    if IsValid(officer) then
        officer.MCPD_IsReinforcement = true
        officer.MCPD_LastVehicle     = self
        if not self.IsParkingEnforcement and IsValid(target) then
            if target:IsNPC() then
                target:AddEntityRelationship(officer, D_HT, 99)
                target:SetEnemy(officer)
            elseif target:IsPlayer() and target:Alive() and (wasHijacked or target:GetNWInt("MCPD_WantedStars", 0) >= 2) then
                officer:AddEntityRelationship(target, D_HT, 99)
                officer:UpdateEnemyMemory(target, target:GetPos())
                officer:SetEnemy(target)
                if officer:Visible(target) then
                    officer:SetSchedule(SCHED_RANGE_ATTACK1)
                end
            end
        end
    end
end

--- Lets dismounted MCPD officers run back and GET BACK INSIDE the parked police cruiser!
function ENT:TryReboardNearbyOfficer(now)
    if self.IsDestroyed or IsValid(self.PlayerDriver) then return false end
    if now < (self.NextReboardCheck or 0) then return false end
    self.NextReboardCheck = now + 0.9

    local pos = self:GetPos()
    -- Check if there's an active wanted threat right next to the cruiser (if close on foot, keep fighting; if fleeing/far or clear, re-board!)
    local threat = self:FindPatrolThreat()
    local shouldBoard = false
    if not IsValid(threat) then
        -- Area clear -> board to resume patrol after 4s!
        shouldBoard = (now - (self.EmptySince or now)) >= 4.0
    else
        local tDist = threat:GetPos():Distance(pos)
        local tInCar = threat:IsPlayer() and (threat:InVehicle() or threat:GetVelocity():Length2D() > 320)
        if tDist > 680 or (tInCar and tDist > 340) then
            shouldBoard = true
        end
    end
    if not shouldBoard then return false end

    local bestCop, bestD2 = nil, 1100 * 1100
    for _, npc in ipairs(ents.FindByClass("npc_metropolice")) do
        local roleMatch = self.IsParkingEnforcement and (npc.IsMCPDParkingOfficer == true) or (not npc.IsMCPDParkingOfficer)
        if IsValid(npc) and npc:Health() > 0 and npc.IsMCPDUnit and roleMatch and not npc.IsMCPDAreaGuard and not npc.IsMCPDJuggernaut then
            local d2 = npc:GetPos():DistToSqr(pos)
            if d2 < bestD2 then
                bestD2 = d2
                bestCop = npc
            end
        end
    end
    if not IsValid(bestCop) then return false end

    if bestD2 <= (140 * 140) then
        -- Officer climbed back into the driver seat!
        self.OfficerRank = bestCop.MCPDRank or self.OfficerRank or 1
        bestCop:Remove()

        self.Dismounted        = false
        self.RoadblockMode     = false
        self.TargetStoppedSecs = 0
        self:SetDriverPresent(true)
        local phys = self:GetPhysicsObject()
        if IsValid(phys) then
            phys:SetMaterial("gmod_ice")
            phys:Wake()
        end
        if not self.EnginePatch then
            self.EnginePatch = CreateSound(self, "vehicles/apc/apc_cruise_loop3.wav")
            if self.EnginePatch then self.EnginePatch:PlayEx(0.40, 92) end
        end
        if IsValid(threat) then
            self:SetPursuitTarget(threat)
            self:SetSirenState(true)
        else
            self.PatrolMode = true
            self:SetPursuitTarget(NULL)
            self:SetSirenState(false)
        end
        self:EmitSound("doors/door_metal_medium_close1.wav", 80, 108, 0.85, CHAN_AUTO)
        return true
    else
        bestCop:SetLastPosition(pos)
        bestCop:SetSchedule(SCHED_FORCED_GO_RUN)
    end
    return false
end

function ENT:PhysicsCollide(data, phys)
    if self.IsDestroyed or IsValid(self.PlayerDriver) then return end
    if (data.Speed or 0) < 125 then return end
    local hit = data.HitEntity
    if not IsValid(hit) or hit:IsWorld() then return end

    -- Crashing any player-driven car/van/truck into a police car = instant 2★ Wanted!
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
    if self:Health() <= 0 and not self.IsDestroyed then
        self.IsDestroyed = true
        self:Ignite(6)
        if not self.Dismounted then
            self:DismountOfficer(self:GetPursuitTarget(), false)
        end
        timer.Simple(16, function()
            if IsValid(self) and not IsValid(self.PlayerDriver) then self:Remove() end
        end)
    end
end

function ENT:FindPatrolThreat()
    local pos = self:GetPos()
    for _, ply in ipairs(player.GetAll()) do
        if IsValid(ply) and ply:Alive() and not ply:GetNWBool("MCPD_PlayerOnDuty", false) and ply:GetNWInt("MCPD_WantedStars", 0) >= 2 then
            if ply:GetPos():DistToSqr(pos) <= (2600 * 2600) then
                return ply
            end
        end
    end
    for _, cit in ipairs(ents.FindByClass("npc_citizen")) do
        if IsValid(cit) and cit:Health() > 0 and (cit.IsTBMGRPGGang or cit:GetNWInt("MCPD_WantedStars", 0) >= 1) then
            if cit:GetPos():DistToSqr(pos) <= (1800 * 1800) then
                return cit
            end
        end
    end
    return NULL
end

function ENT:Think()
    local now = CurTime()
    local dt  = 0.025

    -- Player driving stolen MCPD Police Vehicle!
    if IsValid(self.PlayerDriver) then
        local phys = self:GetPhysicsObject()
        if IsValid(phys) and TBMG_TRAFFIC then
            phys:Wake()
            local topSpd = (self.VariantStats and self.VariantStats.maxSpeed) or 740
            TBMG_TRAFFIC.DriveStolenJeep(self, phys, dt, topSpd)
        end
        self:NextThink(now + dt)
        return true
    end

    if TBMG_IsAIDisabled and TBMG_IsAIDisabled() then
        self:NextThink(now + 0.25)
        return true
    end

    if self.Dismounted then
        if self:TryReboardNearbyOfficer(now) then
            self:NextThink(now + dt)
            return true
        end
        if (not self.PatrolMode) and self.EmptySince > 0 and (now - self.EmptySince) > 95 then
            self:Remove()
            return true
        end
        self:NextThink(now + 0.25)
        return true
    end

    -- Sideways Roadblock Barricade Mode: stay planted across the road with sirens blazing; bail out & shoot when suspect nears!
    if self.RoadblockMode then
        self:SetSirenState(true)
        local rbPos = self:GetPos()
        local rbTgt = self:GetPursuitTarget()
        local rbValid = IsValid(rbTgt) and rbTgt:IsPlayer() and rbTgt:Alive() and rbTgt:GetNWInt("MCPD_WantedStars", 0) >= 2
        if not rbValid then
            rbTgt = self:FindPatrolThreat()
            rbValid = IsValid(rbTgt)
        end
        if rbValid then
            local d = rbPos:Distance(rbTgt:GetPos())
            if d <= 480 then
                self:DismountOfficer(rbTgt)
                self:NextThink(now + 0.2)
                return true
            end
        elseif (now - (self.RoadblockBorn or self.SpawnTime or now)) > 12 then
            self:SetSirenState(false)
            if self.EnginePatch then self.EnginePatch:Stop() self.EnginePatch = nil end
            self.Dismounted = true
            timer.Simple(4, function() if IsValid(self) then self:Remove() end end)
            self:NextThink(now + 0.5)
            return true
        end
        self:NextThink(now + 0.12)
        return true
    end

    -- Parking Enforcement Patrol & $150 Ticketing AI (non-lethal! Never shoots or joins high-speed chases!)
    if self.IsParkingEnforcement then
        local phys = self:GetPhysicsObject()
        local pos  = self:GetPos()
        if IsValid(phys) and TBMG_TRAFFIC then
            phys:Wake()
            local nose, carRight = TBMG_TRAFFIC.GetJeepAxes(self)
            local ignorePly = TBMG_IgnorePlayers and TBMG_IgnorePlayers() or false

            if now < (self.ParkingTicketUntil or 0) then
                -- Stopped alongside parked car with Amber & Blue lightbar + hazards flashing while printing ticket!
                self:SetSirenActive(true)
                local v = phys:GetVelocity()
                phys:SetVelocity(Vector(v.x * 0.78, v.y * 0.78, v.z))
                TBMG_TRAFFIC.UpdateVehicleSignals(self, 0, true, false, 3)
                TBMG_TRAFFIC.ApplyJeepSuspensionPhysics(self, phys, dt, 0, 0, false)
                self:NextThink(now + dt)
                return true
            end

            if not ignorePly and now >= (self.NextParkingScan or 0) then
                self.NextParkingScan = now + 1.2
                if MCPD_POLICE and MCPD_POLICE.FindParkedTicketableVehicle then
                    local pv, po = MCPD_POLICE.FindParkedTicketableVehicle(pos, 920, self)
                    self.ParkingTargetVeh   = pv or NULL
                    self.ParkingTargetOwner = po or NULL
                end
            end

            local pv = self.ParkingTargetVeh
            local po = self.ParkingTargetOwner
            if IsValid(pv) and IsValid(po) and po:IsPlayer() and pv:GetVelocity():Length2D() <= 28 and now >= (pv.TBMG_NextParkingTicket or 0) then
                local pvPos = pv:GetPos()
                local d = pos:Distance(pvPos)
                self:SetSirenActive(true)
                if d <= 235 then
                    -- Issue $150 MCPD Parking Ticket right beside the illegally parked vehicle!
                    if MCPD_POLICE and MCPD_POLICE.IssueParkingTicket then
                        MCPD_POLICE.IssueParkingTicket(self, pv, po)
                    end
                    self.ParkingTicketUntil = now + 3.6
                    self.ParkingTargetVeh   = NULL
                    self.ParkingTargetOwner = NULL
                else
                    local sideAim = pvPos + carRight * 95
                    local curVel  = phys:GetVelocity()
                    local curFwd  = curVel.x * nose.x + curVel.y * nose.y
                    local appCap  = Lerp(math.Clamp((d - 190) / 380, 0, 1), 135, 340)
                    if TBMG_AUTOPILOT and TBMG_AUTOPILOT.ComputeDriveCommand then
                        local cmd = TBMG_AUTOPILOT.ComputeDriveCommand(self, pos, nose, carRight, curFwd, {
                            profile     = "cruiser",
                            goalPos     = sideAim,
                            maxSpeed    = appCap,
                            isEmergency = true,
                            filter      = { self, pv },
                        })
                        TBMG_TRAFFIC.UpdateVehicleSignals(self, cmd.steer, cmd.isBraking, cmd.isReversing, cmd.forcedSignal or 0)
                        TBMG_TRAFFIC.ApplyJeepSuspensionPhysics(self, phys, dt, cmd.steer, cmd.targetSpeed, cmd.isReversing)
                    else
                        local desiredSteer, fCenter = TBMG_TRAFFIC.ComputeRoadSteering(self, pos, nose, carRight, { self, pv }, sideAim, false)
                        local appSpd = appCap * Lerp(math.abs(desiredSteer), 1.0, 0.58)
                        if fCenter < 0.42 then appSpd = math.min(appSpd, 150) end
                        TBMG_TRAFFIC.UpdateVehicleSignals(self, desiredSteer, appSpd < 20, false, 0)
                        TBMG_TRAFFIC.ApplyJeepSuspensionPhysics(self, phys, dt, desiredSteer, appSpd, false)
                    end
                end
            else
                self.ParkingTargetVeh = NULL
                self:SetSirenActive(false)
                local curVel = phys:GetVelocity()
                local curFwd = curVel.x * nose.x + curVel.y * nose.y
                if TBMG_AUTOPILOT and TBMG_AUTOPILOT.ComputeDriveCommand then
                    local cmd = TBMG_AUTOPILOT.ComputeDriveCommand(self, pos, nose, carRight, curFwd, {
                        profile  = "cruiser",
                        maxSpeed = 290,
                        filter   = { self },
                    })
                    TBMG_TRAFFIC.UpdateVehicleSignals(self, cmd.steer, cmd.isBraking, cmd.isReversing, cmd.forcedSignal or 0)
                    TBMG_TRAFFIC.ApplyJeepSuspensionPhysics(self, phys, dt, cmd.steer, cmd.targetSpeed, cmd.isReversing)
                else
                    local desiredSteer, fCenter = TBMG_TRAFFIC.ComputeRoadSteering(self, pos, nose, carRight, { self }, nil, false)
                    local patrolSpd = ((fCenter < 0.48) and 155 or 290) * Lerp(math.abs(desiredSteer), 1.0, 0.56)
                    TBMG_TRAFFIC.UpdateVehicleSignals(self, desiredSteer, patrolSpd < 15, false, 0)
                    TBMG_TRAFFIC.ApplyJeepSuspensionPhysics(self, phys, dt, desiredSteer, patrolSpd, false)
                end
            end
        end
        self:NextThink(now + dt)
        return true
    end

    local tgt = self:GetPursuitTarget()
    local isChaseCar   = self.ChasePartnerMode and IsValid(tgt) and tgt:GetClass() == "ent_mcpd_suspect_car" and not tgt.BailedOut
    local isBailedCrim = self.ChasePartnerMode and IsValid(tgt) and tgt:IsNPC() and tgt:Health() > 0
    local isPatrolGang = self.PatrolMode and IsValid(tgt) and tgt:IsNPC() and tgt:Health() > 0 and tgt.IsTBMGRPGGang
    local ignorePly    = TBMG_IgnorePlayers and TBMG_IgnorePlayers() or false
    local isPullOver   = (not ignorePly) and self.PullOverMode and IsValid(tgt) and tgt:IsPlayer() and tgt:Alive() and tgt:GetNWBool("MCPD_PullOverActive", false)
    local isWantedPly  = (not ignorePly) and (not self.ChasePartnerMode) and IsValid(tgt) and tgt:IsPlayer() and tgt:Alive() and tgt:GetNWInt("MCPD_WantedStars", 0) >= 1

    if self.PullOverMode and isWantedPly then
        self.PullOverMode = false
    end

    if self.PatrolMode then
        if not (isWantedPly or isPatrolGang or isPullOver) then
            local found = self:FindPatrolThreat()
            if IsValid(found) then
                self:SetPursuitTarget(found)
                self:SetSirenState(true)
                tgt = found
                isWantedPly  = tgt:IsPlayer()
                isPatrolGang = tgt:IsNPC() and tgt.IsTBMGRPGGang
            else
                if IsValid(tgt) then self:SetPursuitTarget(NULL) end
                self:SetSirenState(false)
            end
        else
            self:SetSirenState(true)
        end
    elseif not (isChaseCar or isBailedCrim or isWantedPly or isPullOver) then
        self:SetSirenState(false)
        if self.EnginePatch then self.EnginePatch:Stop() self.EnginePatch = nil end
        timer.Simple(4, function()
            if IsValid(self) then self:Remove() end
        end)
        self.Dismounted = true
        self:NextThink(now + 0.5)
        return true
    end

    local pos = self:GetPos()
    local hasTarget = isChaseCar or isBailedCrim or isPatrolGang or isWantedPly or isPullOver
    local tgtPos = hasTarget and tgt:GetPos() or nil
    local dist = hasTarget and pos:Distance(tgtPos) or 9999

    -- Resolve true target vehicle, speed & velocity vector across ALL stock & modded cars!
    local tgtInVeh, tgtRootVeh, tgtSpd, tgtVel = false, NULL, 0, Vector(0, 0, 0)
    if isWantedPly or isPullOver then
        if MCPD_POLICE and MCPD_POLICE.GetPlayerVehicleInfo then
            tgtInVeh, tgtRootVeh, tgtSpd, tgtVel = MCPD_POLICE.GetPlayerVehicleInfo(tgt)
        else
            tgtInVeh = tgt:InVehicle()
            tgtRootVeh = tgt:GetVehicle()
            tgtVel = tgt:GetVelocity()
            tgtSpd = tgtVel:Length2D()
        end
    elseif hasTarget and IsValid(tgt) then
        tgtVel = tgt:GetVelocity()
        tgtSpd = tgtVel:Length2D()
    end

    local tgtStars = isWantedPly and tgt:GetNWInt("MCPD_WantedStars", 0) or 0
    local tgtFast = isChaseCar or isPullOver or tgtInVeh or (isWantedPly and tgtSpd > 360)

    if (isPullOver or (isWantedPly and (tgtInVeh or tgtSpd > 140))) and dist <= 1450 then
        self:EmitPullOverMegaphone(tgt)
    end

    local phys = self:GetPhysicsObject()
    local curSpeed = IsValid(phys) and phys:GetVelocity():Length2D() or 0

    -- Stopped-Suspect Detection: ONLY bail out & shoot if the player actually STOPS MOVING for `mcpd_stop_bail_seconds` (default 50s)!
    local cvStopSecs = GetConVar("mcpd_stop_bail_seconds")
    local stopWaitLimit = cvStopSecs and math.Clamp(cvStopSecs:GetFloat(), 5, 120) or 50.0
    if isWantedPly and tgtStars >= 2 then
        if tgtSpd <= 35 and dist <= 620 then
            self.TargetStoppedSecs = (self.TargetStoppedSecs or 0) + dt
            if self.TargetStoppedSecs >= stopWaitLimit then
                self:DismountOfficer(tgt, false)
                self:NextThink(now + 0.2)
                return true
            end
        elseif tgtSpd > 45 then
            self.TargetStoppedSecs = 0
        end
    else
        self.TargetStoppedSecs = 0
    end

    if (isBailedCrim or isPatrolGang) and dist <= 340 and curSpeed <= 175 then
        self:DismountOfficer(tgt, false)
        self:NextThink(now + 0.2)
        return true
    end

    if (not self.PatrolMode) and isWantedPly and dist > 6500 and (now - self.SpawnTime) > 15 then
        self:Remove()
        return true
    end

    if IsValid(phys) and TBMG_TRAFFIC then
        phys:Wake()

        if now >= (self.NextBiasFlip or 0) then
            self.NextBiasFlip = now + math.Rand(5.0, 10.0)
            self.RoadTurnBias = math.Rand(-1, 1)
        end

        local nose, carRight = TBMG_TRAFFIC.GetJeepAxes(self)
        local curVel = phys:GetVelocity()
        local curFwd = curVel.x * nose.x + curVel.y * nose.y
        local filterTbl = { self }
        if hasTarget and IsValid(tgt) then filterTbl[#filterTbl + 1] = tgt end
        if IsValid(tgtRootVeh) then filterTbl[#filterTbl + 1] = tgtRootVeh end

        if hasTarget then
            local aimPoint = tgtPos
            local maxSpd = tgtFast and (isChaseCar and 610 or 720) or 490
            local blockingStop = false
            local blockSteer   = 0

            -- Tactical Vehicle Pursuit AI: PIT Maneuver (rear-quarter spinout) & Overtake-and-Box-In Blocking!
            if isWantedPly and tgtStars >= 2 and tgtInVeh and tgtSpd >= 110 then
                local tFwd = Vector(tgtVel.x, tgtVel.y, 0)
                if tFwd:LengthSqr() > 100 then
                    tFwd:Normalize()
                else
                    tFwd = (tgtPos - pos)
                    tFwd.z = 0
                    if tFwd:LengthSqr() > 4 then tFwd:Normalize() else tFwd = nose end
                end
                local tRight  = Vector(-tFwd.y, tFwd.x, 0)
                local rel     = pos - tgtPos
                local along   = rel:Dot(tFwd)    -- + ahead of suspect, - behind suspect
                local lateral = rel:Dot(tRight)  -- + right side of suspect, - left side

                -- Assign PIT vs Block-In role (multiple cruisers split roles; a solo cruiser alternates tactics!)
                local activeChasers = 0
                for _, cr in ipairs(ents.FindByClass("ent_mcpd_cruiser")) do
                    if IsValid(cr) and not cr.Dismounted and not cr.RoadblockMode and cr:GetPursuitTarget() == tgt then
                        activeChasers = activeChasers + 1
                    end
                end
                local role
                if activeChasers <= 1 then
                    role = (math.floor((now - self.SpawnTime) / 10) % 2 == 0) and "pit" or "block"
                else
                    role = ((self:EntIndex() % 2) == 0) and "pit" or "block"
                end

                if role == "pit" then
                    -- PIT MANEUVER: Pull alongside rear quarter, steer inward, & apply spinout torque!
                    self.PitSide = self.PitSide or ((lateral >= 0) and 1 or -1)
                    if along >= -175 and along <= 40 and math.abs(lateral) <= 175 then
                        aimPoint = tgtPos - tFwd * 52 - tRight * (self.PitSide * 34)
                        maxSpd = math.Clamp(tgtSpd + 145, 540, 790)
                        if dist <= 178 and now >= (self.NextPitImpulse or 0) and IsValid(tgtRootVeh) then
                            local tPhys = tgtRootVeh:GetPhysicsObject()
                            if IsValid(tPhys) then
                                local rearQuarter = tgtRootVeh:GetPos() - tFwd * 68 + tRight * (self.PitSide * 26)
                                tPhys:ApplyForceOffset(-tRight * self.PitSide * tPhys:GetMass() * 340, rearQuarter)
                                self:EmitSound("vehicles/v8/skid_highfriction.wav", 90, math.random(95, 110), 0.85, CHAN_AUTO)
                                self:EmitSound("physics/metal/metal_box_impact_hard3.wav", 88, math.random(92, 108), 0.90, CHAN_WEAPON)
                                self.NextPitImpulse = now + 3.5
                            end
                        end
                    else
                        aimPoint = tgtPos - tFwd * 58 + tRight * (self.PitSide * 92)
                        maxSpd = math.Clamp(tgtSpd + 195, 580, 820)
                    end
                else
                    -- BOX-IN / BLOCK-AHEAD: Overtake suspect, cut across their front hood, & SLAM BRAKES to block!
                    if along >= 120 and along <= 370 and math.abs(lateral) <= 135 then
                        blockingStop = true
                        blockSteer   = (lateral >= 0) and 0.65 or -0.65
                        maxSpd       = 0
                        if now >= (self.NextBrakeSqueal or 0) then
                            self.NextBrakeSqueal = now + 2.8
                            self:EmitSound("vehicles/v8/skid_normalfriction.wav", 86, math.random(94, 106), 0.72, CHAN_AUTO)
                        end
                    elseif along >= 145 and along <= 490 then
                        aimPoint = tgtPos + tFwd * 210
                        maxSpd = math.Clamp(tgtSpd + 65, 420, 740)
                    else
                        local passSide = (lateral >= 0) and 1 or -1
                        aimPoint = tgtPos + tFwd * 320 + tRight * (passSide * 150)
                        maxSpd = math.Clamp(tgtSpd + 250, 640, 850)
                    end
                end
            elseif isWantedPly and tgtSpd <= 55 and dist <= 460 then
                -- Suspect stopped -> pull right up blocking them in & brake while officer prepares to bail out & shoot!
                local sideOff = ((self:EntIndex() % 2 == 0) and 1 or -1) * 105
                aimPoint = tgtPos + carRight * sideOff
                maxSpd = Lerp(math.Clamp((dist - 190) / 260, 0, 1), 0, 340)
                if dist <= 230 then blockingStop = true end
            elseif (not tgtFast) and dist <= 520 then
                local sideOff = ((self:EntIndex() % 2 == 0) and 1 or -1) * 125
                aimPoint = tgtPos + carRight * sideOff
            elseif tgtFast and IsValid(tgt) then
                aimPoint = tgtPos + tgtVel * 0.25
            end

            if blockingStop then
                phys:SetVelocity(Vector(curVel.x * 0.80, curVel.y * 0.80, curVel.z))
                TBMG_TRAFFIC.UpdateVehicleSignals(self, blockSteer, true, false, 0)
                TBMG_TRAFFIC.ApplyJeepSuspensionPhysics(self, phys, dt, blockSteer, 0, false)
            else
                if isPullOver and dist < 340 then
                    maxSpd = math.max(125, tgtSpd * 0.95)
                elseif (not tgtFast) and dist <= 460 then
                    maxSpd = Lerp(math.Clamp((dist - 220) / 240, 0, 1), 45, 380)
                elseif isChaseCar and dist < 240 then
                    maxSpd = 465
                end

                if TBMG_AUTOPILOT and TBMG_AUTOPILOT.ComputeDriveCommand then
                    local cmd = TBMG_AUTOPILOT.ComputeDriveCommand(self, pos, nose, carRight, curFwd, {
                        profile            = "cruiser",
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
                    local finalSpd = ((fCenter < 0.38) and math.min(maxSpd, 175) or maxSpd) * Lerp(math.abs(desiredSteer), 1.0, 0.60)
                    TBMG_TRAFFIC.UpdateVehicleSignals(self, desiredSteer, finalSpd < (curVel:Length2D() - 60), false, 0)
                    TBMG_TRAFFIC.ApplyJeepSuspensionPhysics(self, phys, dt, desiredSteer, finalSpd, false)
                end
            end
        elseif isvector(self.BackupWaypointPos) and now < (self.BackupWaypointUntil or 0) then
            -- Code-3 Backup Dispatch Response: drive straight to requesting officer's coordinates!
            self:SetSirenState(true)
            local bDist = pos:Distance(self.BackupWaypointPos)
            if bDist <= 340 then
                self.BackupWaypointPos   = nil
                self.BackupWaypointUntil = nil
                self:SetSirenState(false)
                phys:SetVelocity(Vector(curVel.x * 0.65, curVel.y * 0.65, curVel.z))
                TBMG_TRAFFIC.UpdateVehicleSignals(self, 0, true, false, 0)
                TBMG_TRAFFIC.ApplyJeepSuspensionPhysics(self, phys, dt, 0, 0, false)
                if self.MCPD_IsBackupUnit and not self.Dismounted then
                    self:DismountOfficer(NULL, false)
                end
            else
                local backupSpd = (bDist <= 680) and Lerp(math.Clamp((bDist - 320) / 360, 0, 1), 160, 520) or 540
                if TBMG_AUTOPILOT and TBMG_AUTOPILOT.ComputeDriveCommand then
                    local cmd = TBMG_AUTOPILOT.ComputeDriveCommand(self, pos, nose, carRight, curFwd, {
                        profile            = "cruiser",
                        goalPos            = self.BackupWaypointPos,
                        maxSpeed           = backupSpd,
                        isEmergency        = true,
                        filter             = filterTbl,
                        ignoreTrafficYield = true,
                    })
                    TBMG_TRAFFIC.UpdateVehicleSignals(self, cmd.steer, cmd.isBraking, cmd.isReversing, cmd.forcedSignal or 0)
                    TBMG_TRAFFIC.ApplyJeepSuspensionPhysics(self, phys, dt, cmd.steer, cmd.targetSpeed, cmd.isReversing)
                else
                    local desiredSteer, fCenter = TBMG_TRAFFIC.ComputeRoadSteering(self, pos, nose, carRight, filterTbl, self.BackupWaypointPos, false)
                    local finalSpd = ((fCenter < 0.38) and math.min(backupSpd, 195) or backupSpd) * Lerp(math.abs(desiredSteer), 1.0, 0.60)
                    TBMG_TRAFFIC.UpdateVehicleSignals(self, desiredSteer, finalSpd < (curVel:Length2D() - 60), false, 0)
                    TBMG_TRAFFIC.ApplyJeepSuspensionPhysics(self, phys, dt, desiredSteer, finalSpd, false)
                end
            end
        else
            -- Calm Road-Following Patrol Cruising via Smart Autopilot (obeys red lights, stays off sidewalks, avoids crashes!)
            if TBMG_AUTOPILOT and TBMG_AUTOPILOT.ComputeDriveCommand then
                local cmd = TBMG_AUTOPILOT.ComputeDriveCommand(self, pos, nose, carRight, curFwd, {
                    profile  = "cruiser",
                    maxSpeed = 330,
                    filter   = filterTbl,
                })
                TBMG_TRAFFIC.UpdateVehicleSignals(self, cmd.steer, cmd.isBraking, cmd.isReversing, cmd.forcedSignal or 0)
                TBMG_TRAFFIC.ApplyJeepSuspensionPhysics(self, phys, dt, cmd.steer, cmd.targetSpeed, cmd.isReversing)
            else
                local desiredSteer, fCenter = TBMG_TRAFFIC.ComputeRoadSteering(self, pos, nose, carRight, filterTbl, nil, false)
                local patrolSpd = ((fCenter < 0.48) and 175 or 330) * Lerp(math.abs(desiredSteer), 1.0, 0.56)
                TBMG_TRAFFIC.UpdateVehicleSignals(self, desiredSteer, patrolSpd < 15, false, 0)
                TBMG_TRAFFIC.ApplyJeepSuspensionPhysics(self, phys, dt, desiredSteer, patrolSpd, false)
            end
        end
    end

    self:NextThink(now + dt)
    return true
end
