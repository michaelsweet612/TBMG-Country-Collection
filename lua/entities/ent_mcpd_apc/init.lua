AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

function ENT:Initialize()
    self.IsMCPDMilitary  = true
    self.MaxHP           = 750
    self.DeployedSquad   = false
    self.Dying           = false
    self.SirenSoundOn    = false
    self.EnginePatch     = nil
    self.LastCheckPos    = self:GetPos()
    self.LastMoveCheck   = CurTime()
    self.ReverseUntil    = 0
    self.ReverseSign     = 1
    self.SmoothSteer     = 0
    self.WanderBias      = 0
    self.NextWanderFlip  = CurTime() + math.Rand(3.0, 6.0)
    self.NextBurstTime   = CurTime() + 2.4
    self.BurstUntil      = 0
    self.ChargeUntil     = 0
    self.NextShotTime    = 0
    self.AimPoint        = nil
    self.SpawnTime       = CurTime()

    -- Default standalone spawn (from Spawnmenu/Entities) stays active and patrols calmly!
    if self.StandalonePatrol == nil then
        self.StandalonePatrol = true
    end
    -- RoadblockMode = true when spawned sideways blocking the road ahead of a wanted player's vehicle!
    if self.RoadblockMode == nil then
        self.RoadblockMode = false
    end

    self:SetModel("models/combine_apc.mdl")
    self:PhysicsInit(SOLID_VPHYSICS)
    self:SetMoveType(MOVETYPE_VPHYSICS)
    self:SetSolid(SOLID_VPHYSICS)
    self:SetHealth(self.MaxHP)
    self:SetMaxHealth(self.MaxHP)

    local phys = self:GetPhysicsObject()
    if IsValid(phys) then
        phys:SetMass(2600)
        phys:SetMaterial(self.RoadblockMode and "metalvehicle" or "gmod_ice")
        phys:SetDamping(0.25, 2.5)
        phys:Wake()
    end

    self.EnginePatch = CreateSound(self, "vehicles/apc/apc_cruise_loop3.wav")
    if self.EnginePatch then
        self.EnginePatch:PlayEx(0.45, 92)
    end

    if self.StandalonePatrol then
        self:SetSirenState(false)
    else
        self:SetSirenState(true)
    end
end

function ENT:SetSirenState(on)
    self:SetSirenActive(on == true)
    if on and not self.SirenSoundOn then
        self.SirenSoundOn = true
        self:EmitSound("ambient/alarms/apc_alarm_loop1.wav", 95, 96, 0.70, CHAN_STATIC)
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
end

function ENT:ExplodeAndDie()
    if self.Dying then return end
    self.Dying = true
    self:SetSirenState(false)
    if self.EnginePatch then self.EnginePatch:Stop() self.EnginePatch = nil end

    local ed = EffectData()
    ed:SetOrigin(self:GetPos() + Vector(0, 0, 48))
    ed:SetScale(2.5)
    util.Effect("Explosion", ed, true, true)
    self:EmitSound("ambient/explosions/explode_4.wav", 105, 96, 1.0, CHAN_AUTO)
    self:Remove()
end

function ENT:OnTakeDamage(dmginfo)
    if self.Dying then return end
    local attacker = dmginfo:GetAttacker()
    if IsValid(attacker) and (attacker.IsMCPDUnit or attacker.IsMCPDMilitary or attacker.MCPD_Owner) then
        return -- Zero friendly fire with MCPD & Combine military!
    end
    local dmg = dmginfo:GetDamage()
    if dmg <= 0 then return end
    self:SetHealth(self:Health() - dmg)
    if self:Health() <= 0 then
        self:ExplodeAndDie()
    end
end

function ENT:GetCannonMuzzlePos()
    local attId = self:LookupAttachment("cannon_muzzle")
    if not attId or attId <= 0 then attId = self:LookupAttachment("muzzle") end
    if attId and attId > 0 then
        local att = self:GetAttachment(attId)
        if att and att.Pos then return att.Pos end
    end
    return self:LocalToWorld(Vector(0, 40, 122))
end

--- Strict dual-check line-of-sight: NEVER shoots through ground, ceilings, or solid walls!
function ENT:HasCleanLineOfSight(muzzle, tgt)
    if not IsValid(tgt) then return false end
    local tgtPos = tgt:WorldSpaceCenter()

    local worldTr = util.TraceLine({
        start  = muzzle,
        endpos = tgtPos,
        filter = { self, tgt },
        mask   = MASK_SOLID_BRUSHONLY,
    })
    if worldTr.Hit or worldTr.StartSolid or worldTr.AllSolid then
        return false
    end

    local shotTr = util.TraceLine({
        start  = muzzle,
        endpos = tgtPos,
        filter = { self },
        mask   = MASK_SHOT,
    })
    if shotTr.StartSolid or shotTr.AllSolid or shotTr.HitWorld then
        return false
    end
    return (shotTr.Entity == tgt) or (not shotTr.Hit)
end

function ENT:FirePulseShot(tgt)
    if not IsValid(tgt) then return end
    local muzzle = self:GetCannonMuzzlePos()
    if not self:HasCleanLineOfSight(muzzle, tgt) then return end

    -- Fair lagged aim + realistic wide suppression spread (dodgeable by sprinting/weaving!)
    local aimAt = self.AimPoint or tgt:WorldSpaceCenter()
    local dir   = (aimAt - muzzle):GetNormalized()

    self:EmitSound("weapons/ar2/fire1.wav", 92, math.random(86, 94), 0.85, CHAN_WEAPON)
    self:FireBullets({
        Num          = 1,
        Src          = muzzle,
        Dir          = dir,
        Spread       = Vector(0.11, 0.11, 0), -- Fair suppression spread (NO laser aimbot!)
        Tracer       = 1,
        TracerName   = "AR2Tracer",
        Force        = 2,
        Damage       = 4,
        Attacker     = self,
        IgnoreEntity = self,
        Callback     = function(_, tr, dmginfo)
            local hit = tr.Entity
            if IsValid(hit) and (hit.IsMCPDUnit or hit.IsMCPDMilitary or hit.MCPD_Owner or hit.MCPD_IsPrisonGuard) then
                dmginfo:SetDamage(0)
            end
        end,
    })
end

function ENT:FindStandaloneThreat()
    local pos = self:GetPos()
    if not (TBMG_IgnorePlayers and TBMG_IgnorePlayers()) then
        for _, ply in ipairs(player.GetAll()) do
            if IsValid(ply) and ply:Alive() and not ply:GetNWBool("MCPD_PlayerOnDuty", false) and ply:GetNWInt("MCPD_WantedStars", 0) >= 2 then
                if ply:GetPos():DistToSqr(pos) <= (2400 * 2400) then return ply end
            end
        end
    end
    for _, ent in ipairs(ents.FindInSphere(pos, 1800)) do
        if IsValid(ent) and ent:IsNPC() and ent:Health() > 0 then
            if ent.IsTBMGRPGGang or ent:GetNWInt("MCPD_WantedStars", 0) >= 2 then
                return ent
            end
        end
    end
    return NULL
end

local function TraceClearance(origin, dir, dist, filterTbl)
    local tr = util.TraceLine({
        start  = origin,
        endpos = origin + dir * dist,
        filter = filterTbl,
        mask   = MASK_SOLID_BRUSHONLY,
    })
    return tr.Fraction
end

--- Smooth, weighted, non-robotic driving physics along Combine APC's true +Y nose (`-self:GetRight()`).
--- Brakes cleanly to a full standoff stop at ~480u so it NEVER robotically runs players over!
function ENT:ApplySmoothAPCPhysics(phys, dt, desiredSteer, desiredSpeed, gHit)
    local ang = self:GetAngles()
    if math.abs(ang.p) > 50 or math.abs(ang.r) > 50 then
        self:SetAngles(Angle(0, ang.y, 0))
        phys:SetAngleVelocity(Vector(0, 0, 0))
        ang = self:GetAngles()
    end

    local nose = -self:GetRight()
    nose.z = 0
    if nose:LengthSqr() > 0.01 then nose:Normalize() else nose = Vector(0, 1, 0) end
    local right = self:GetForward()
    right.z = 0
    if right:LengthSqr() > 0.01 then right:Normalize() else right = Vector(1, 0, 0) end

    self.SmoothSteer = Lerp(math.min(1, dt * 5.0), self.SmoothSteer or 0, math.Clamp(desiredSteer, -1, 1))

    local vel       = phys:GetVelocity()
    local fwdSpeed  = vel.x * nose.x + vel.y * nose.y
    local sideSpeed = vel.x * right.x + vel.y * right.y
    local absSpeed  = math.abs(fwdSpeed)
    local mass      = phys:GetMass()

    if self.EnginePatch then
        local pitch = math.Clamp(85 + (absSpeed / 460) * 35, 85, 122)
        self.EnginePatch:ChangePitch(math.Round(pitch), 0.1)
    end

    if not gHit then return end

    local accelRate = (math.abs(desiredSpeed) < absSpeed) and 620 or 320
    local delta     = math.Clamp(desiredSpeed - fwdSpeed, -accelRate * dt, accelRate * dt)
    local newFwd    = fwdSpeed + delta
    local newSide   = sideSpeed * math.max(0, 1 - 6.5 * dt)

    local targetVelXY = nose * newFwd + right * newSide
    phys:ApplyForceCenter(Vector(targetVelXY.x - vel.x, targetVelXY.y - vel.y, 0) * mass)

    local speedRatio = math.Clamp(absSpeed / 120, 0.04, 1.0)
    local dirSign    = (fwdSpeed >= -12) and 1 or -1
    local yawVel     = self.SmoothSteer * 88 * speedRatio * dirSign
    phys:SetAngleVelocity(Vector(-ang.r * 3.5, -ang.p * 3.5, yawVel))
end

function ENT:DeployRoadblockGuards(tgt)
    if self.DeployedSquad or not MCPD_POLICE or not MCPD_POLICE.SpawnCombineSoldierAt then return end
    self.DeployedSquad = true
    self:EmitSound("doors/doormove2.wav", 88, 105, 0.9, CHAN_BODY)
    local pos = self:GetPos()
    local stars = IsValid(tgt) and tgt:GetNWInt("MCPD_WantedStars", 6) or 6
    -- Place 2 Combine Soldiers flanking either end of the sideways APC roadblock!
    local nose = -self:GetRight()
    nose.z = 0
    if nose:LengthSqr() > 0.01 then nose:Normalize() else nose = Vector(0, 1, 0) end
    local flank1 = pos + nose * 135 + Vector(0, 0, 14)
    local flank2 = pos - nose * 135 + Vector(0, 0, 14)
    if stars >= 8 then
        MCPD_POLICE.SpawnCombineSoldierAt(flank1, tgt, true)
        MCPD_POLICE.SpawnCombineSoldierAt(flank2, tgt, true)
    elseif MCPD_POLICE.SpawnArmedOfficerAt then
        MCPD_POLICE.SpawnArmedOfficerAt(flank1, 5, tgt)
        MCPD_POLICE.SpawnArmedOfficerAt(flank2, 5, tgt)
    end
end

function ENT:Think()

    if TBMG_IsAIDisabled and TBMG_IsAIDisabled() then
        self:NextThink(CurTime() + 0.25)
        return true
    end
    local now = CurTime()
    local dt  = 0.03
    if self.Dying then return end

    local tgt = self:GetPursuitTarget()
    local minStars = self.StandalonePatrol and 2 or 6
    local tgtAlive = IsValid(tgt) and ((tgt:IsPlayer() and tgt:Alive()) or (tgt:IsNPC() and tgt:Health() > 0))
    local validTgt = tgtAlive and (tgt:GetNWInt("MCPD_WantedStars", 0) >= minStars or tgt.IsTBMGRPGGang)

    if self.StandalonePatrol then
        if not validTgt then
            local found = self:FindStandaloneThreat()
            if IsValid(found) then
                self:SetPursuitTarget(found)
                self:SetSirenState(true)
                tgt = found
                validTgt = true
            else
                if IsValid(tgt) then self:SetPursuitTarget(NULL) end
                self:SetSirenState(false)
                self.AimPoint = nil
            end
        else
            self:SetSirenState(true)
        end
    elseif not validTgt then
        self:SetSirenState(false)
        if self.EnginePatch then self.EnginePatch:Stop() self.EnginePatch = nil end
        timer.Simple(4, function()
            if IsValid(self) then self:Remove() end
        end)
        self.Dying = true
        self:NextThink(now + 0.5)
        return true
    end

    local pos    = self:GetPos()
    local tgtPos = validTgt and tgt:WorldSpaceCenter() or nil
    local dist   = validTgt and pos:Distance(tgtPos) or 9999

    -- Roadblock cleanup: if player drove way past this roadblock (> 2600u), despawn cleanly so a fresh one can form ahead!
    if self.RoadblockMode and validTgt and dist > 2600 and (now - self.SpawnTime) > 10 then
        self:Remove()
        return true
    end

    -- Combat turret tracking & squad deployment when engaging a threat
    if validTgt then
        if not self.AimPoint then
            self.AimPoint = tgtPos
        else
            self.AimPoint = LerpVector(0.12, self.AimPoint, tgtPos)
        end

        if (not self.StandalonePatrol) and (not self.DeployedSquad) and (self.RoadblockMode or dist <= 820) then
            self:DeployRoadblockGuards(tgt)
        end

        local localDir = self:WorldToLocal(self.AimPoint) - Vector(0, 12, 118)
        local localAng = localDir:Angle()
        self:SetPoseParameter("weapon_yaw",   math.Clamp(math.NormalizeAngle(localAng.y - 90), -180, 180))
        self:SetPoseParameter("weapon_pitch", math.Clamp(math.NormalizeAngle(localAng.p), -25, 45))

        local muzzle = self:GetCannonMuzzlePos()
        local canSee = self:HasCleanLineOfSight(muzzle, tgt)

        if now < self.BurstUntil then
            if canSee and dist <= 1850 and now >= self.NextShotTime then
                self.NextShotTime = now + 0.22
                self:FirePulseShot(tgt)
            end
        elseif canSee and dist <= 1750 and now >= self.NextBurstTime then
            self.BurstUntil    = now + 1.25
            self.NextBurstTime = self.BurstUntil + math.Rand(3.4, 5.2)
        end
    end

    local phys = self:GetPhysicsObject()
    if IsValid(phys) then
        -- ROADBLOCK MODE: Holds its parked sideways roadblock position firmly!
        -- NEVER charges blindly into the player to run them over!
        if self.RoadblockMode then
            local vel = phys:GetVelocity()
            phys:ApplyForceCenter(Vector(-vel.x, -vel.y, 0) * phys:GetMass() * math.min(1, dt * 8))
            local ang = self:GetAngles()
            phys:SetAngleVelocity(Vector(-ang.r * 3.0, -ang.p * 3.0, 0))
            if self.EnginePatch then self.EnginePatch:ChangePitch(84, 0.1) end
            self:NextThink(now + dt)
            return true
        end

        phys:Wake()

        local nose = -self:GetRight()
        nose.z = 0
        if nose:LengthSqr() > 0.01 then nose:Normalize() else nose = Vector(0, 1, 0) end
        local right = self:GetForward()
        right.z = 0
        if right:LengthSqr() > 0.01 then right:Normalize() else right = Vector(1, 0, 0) end

        local gTr = util.TraceLine({
            start  = pos + Vector(0, 0, 32),
            endpos = pos - Vector(0, 0, 56),
            filter = { self },
            mask   = MASK_SOLID_BRUSHONLY,
        })

        local curVel = phys:GetVelocity()
        local curFwd = curVel.x * nose.x + curVel.y * nose.y
        local filterTbl = validTgt and { self, tgt } or { self }

        if validTgt then
            -- HARD STANDOFF BRAKE: stops ~520u away and acts as a heavy turret support — NEVER runs over players!
            if dist <= 520 then
                self:ApplySmoothAPCPhysics(phys, dt, 0, 0, gTr.Hit)
            elseif TBMG_AUTOPILOT and TBMG_AUTOPILOT.ComputeDriveCommand then
                local capSpd = Lerp(math.Clamp((dist - 520) / 360, 0, 1), 65, 360)
                local cmd = TBMG_AUTOPILOT.ComputeDriveCommand(self, pos, nose, right, curFwd, {
                    profile            = "apc",
                    goalPos            = tgtPos,
                    maxSpeed           = capSpd,
                    isEmergency        = self:GetSirenActive(),
                    filter             = filterTbl,
                    ignoreTrafficYield = true,
                })
                self:ApplySmoothAPCPhysics(phys, dt, cmd.steer, cmd.targetSpeed, gTr.Hit)
            else
                self:ApplySmoothAPCPhysics(phys, dt, 0, 0, gTr.Hit)
            end
        else
            -- Calm Standalone Patrol Roaming via Smart Autopilot!
            if now >= self.NextWanderFlip then
                self.NextWanderFlip = now + math.Rand(5.0, 10.0)
                self.RoadTurnBias   = math.Rand(-1, 1)
            end
            if TBMG_AUTOPILOT and TBMG_AUTOPILOT.ComputeDriveCommand then
                local cmd = TBMG_AUTOPILOT.ComputeDriveCommand(self, pos, nose, right, curFwd, {
                    profile  = "apc",
                    maxSpeed = 265,
                    filter   = filterTbl,
                })
                self:ApplySmoothAPCPhysics(phys, dt, cmd.steer, cmd.targetSpeed, gTr.Hit)
            else
                self:ApplySmoothAPCPhysics(phys, dt, 0, 220, gTr.Hit)
            end
        end
    end

    self:NextThink(now + dt)
    return true
end
