AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

function ENT:Initialize()
    self.IsMCPDMilitary  = true
    self.MaxHP           = 1200
    self.OrbitAngle      = math.Rand(0, math.pi * 2)
    self.OrbitDir        = (math.random() < 0.5) and 1 or -1
    self.OrbitRadius     = math.Rand(560, 840)
    self.OrbitHeight     = math.Rand(480, 680)
    -- Authentic Half-Life 2 Hunter-Chopper 3-phase firing state:
    --   "idle" -> "charge" (1.15s iconic whine!) -> "fire" (2.3s dramatic sweeping burst!) -> "idle"
    self.FirePhase       = "idle"
    self.PhaseStart      = CurTime()
    self.PhaseEnd        = CurTime() + math.Rand(2.4, 3.8)
    self.NextShotTime    = 0
    self.SweepStartPos   = nil
    self.SweepEndPos     = nil
    self.NextMineDrop    = CurTime() + math.Rand(7.5, 11.5)
    self.AimPoint        = nil
    self.Dying           = false
    self.CrashEnd        = 0
    self.FireSoundOn     = false
    self.HomeAnchor      = self:GetPos()

    if self.StandalonePatrol == nil then
        self.StandalonePatrol = true
    end

    self:SetModel("models/combine_helicopter.mdl")
    self:PhysicsInit(SOLID_BBOX)
    self:SetCollisionBounds(Vector(-140, -140, -70), Vector(140, 140, 110))
    self:SetMoveType(MOVETYPE_NOCLIP)
    self:SetSolid(SOLID_BBOX)
    self:SetHealth(self.MaxHP)
    self:SetMaxHealth(self.MaxHP)
    self:SetIsFiring(false)

    -- Lift cleanly up into the sky if spawned on the ground!
    local upTr = util.TraceLine({
        start  = self:GetPos() + Vector(0, 0, 80),
        endpos = self:GetPos() + Vector(0, 0, 620),
        filter = { self },
        mask   = MASK_SOLID_BRUSHONLY,
    })
    local liftZ = upTr.Hit and math.max(self:GetPos().z + 180, upTr.HitPos.z - 140) or (self:GetPos().z + 460)
    self:SetPos(Vector(self:GetPos().x, self:GetPos().y, liftZ))
    self.MinSafeOutdoorZ = liftZ - 140

    local seq = self:LookupSequence("idle")
    if seq < 0 then seq = 0 end
    self:ResetSequence(seq)
    self:SetPlaybackRate(1.0)

    self.RotorPatch = CreateSound(self, "npc/attack_helicopter/aheli_rotor_loop1.wav")
    if self.RotorPatch then
        self.RotorPatch:SetSoundLevel(105)
        self.RotorPatch:PlayEx(0.78, math.random(96, 104))
    end
end

function ENT:StopAllLoopingSounds()
    self.FireSoundOn = false
    if self.RotorPatch then
        self.RotorPatch:Stop()
        self.RotorPatch = nil
    end
    if self.GunLoopPatch then
        self.GunLoopPatch:Stop()
        self.GunLoopPatch = nil
    end
    if self.CrashAlertPatch then
        self.CrashAlertPatch:Stop()
        self.CrashAlertPatch = nil
    end
    self:StopSound("npc/attack_helicopter/aheli_rotor_loop1.wav")
    self:StopSound("npc/attack_helicopter/aheli_weapon_fire_loop3.wav")
    self:StopSound("npc/attack_helicopter/aheli_crash_alert2.wav")
    self:StopSound("npc/attack_helicopter/aheli_charge_up.wav")
end

function ENT:SetGunSound(on)
    if on and not self.FireSoundOn then
        self.FireSoundOn = true
        if not self.GunLoopPatch then
            self.GunLoopPatch = CreateSound(self, "npc/attack_helicopter/aheli_weapon_fire_loop3.wav")
        end
        if self.GunLoopPatch then
            self.GunLoopPatch:SetSoundLevel(98)
            self.GunLoopPatch:PlayEx(0.80, 100)
        end
    elseif not on and self.FireSoundOn then
        self.FireSoundOn = false
        if self.GunLoopPatch then
            self.GunLoopPatch:Stop()
        end
        self:StopSound("npc/attack_helicopter/aheli_weapon_fire_loop3.wav")
    end
end

function ENT:OnRemove()
    self:StopAllLoopingSounds()
end

function ENT:ExplodeAndDie()
    if self.Dying then return end
    self.Dying = true
    self.CrashEnd = CurTime() + 1.35
    self:SetGunSound(false)
    self:SetIsFiring(false)
    self:StopSound("npc/attack_helicopter/aheli_charge_up.wav")
    if not self.CrashAlertPatch then
        self.CrashAlertPatch = CreateSound(self, "npc/attack_helicopter/aheli_crash_alert2.wav")
    end
    if self.CrashAlertPatch then
        self.CrashAlertPatch:SetSoundLevel(105)
        self.CrashAlertPatch:PlayEx(1.0, 100)
    end

    local ed = EffectData()
    ed:SetOrigin(self:GetPos())
    ed:SetScale(2.0)
    util.Effect("Explosion", ed, true, true)
end

function ENT:FinalDetonate()
    local pos = self:GetPos()
    self:StopAllLoopingSounds()
    local ed = EffectData()
    ed:SetOrigin(pos)
    ed:SetScale(3.5)
    util.Effect("Explosion", ed, true, true)
    sound.Play("ambient/explosions/explode_4.wav", pos, 110, 95, 1.0)
    self:Remove()
end

--- Classic Half-Life 2 Hunter-Chopper rolling proximity mine drop (`grenade_helicopter`)!
function ENT:DropHunterMines(tgt)
    if not IsValid(tgt) then return end
    self:EmitSound("npc/attack_helicopter/aheli_mine_drop1.wav", 98, math.random(96, 104), 0.95, CHAN_BODY)
    local dropOrigin = self:GetPos() - Vector(0, 0, 58)
    local cnt = math.random(2, 3)
    for i = 1, cnt do
        timer.Simple((i - 1) * 0.24, function()
            if not IsValid(self) or self.Dying then return end
            local mine = ents.Create("grenade_helicopter")
            if IsValid(mine) then
                mine:SetPos(self:GetPos() - Vector(0, 0, 64) + Vector(math.Rand(-25, 25), math.Rand(-25, 25), 0))
                mine:SetOwner(self)
                mine:Spawn()
                mine:Activate()
                local phys = mine:GetPhysicsObject()
                if IsValid(phys) then
                    local toss = self:GetForward() * math.Rand(110, 220) + Vector(math.Rand(-75, 75), math.Rand(-75, 75), -90)
                    phys:SetVelocity(toss)
                end
            end
        end)
    end
end

function ENT:OnTakeDamage(dmginfo)
    if self.Dying then return end
    local attacker = dmginfo:GetAttacker()
    if IsValid(attacker) and (attacker.IsMCPDUnit or attacker.IsMCPDMilitary or attacker.MCPD_Owner) then
        return -- Zero friendly fire between MCPD & Combine military!
    end
    local dmg = dmginfo:GetDamage()
    if dmg <= 0 then return end

    self:SetHealth(self:Health() - dmg)
    if self:Health() <= 0 then
        self:ExplodeAndDie()
    end
end

function ENT:GetGunMuzzlePos()
    local attId = self:LookupAttachment("Muzzle")
    if attId and attId > 0 then
        local att = self:GetAttachment(attId)
        if att and att.Pos then return att.Pos end
    end
    return self:LocalToWorld(Vector(128, 0, -56))
end

--- STRICT ANTI-WALLHACK / ANTI-UNDERGROUND LOS CHECK!
--- Guarantees choppers NEVER shoot through ground, ceilings, buildings, or bunkers!
function ENT:HasCleanLineOfSight(muzzlePos, tgt)
    if not IsValid(tgt) then return false end
    local tgtPos = tgt:WorldSpaceCenter()

    -- 1. Check solid world brushes / terrain / ceilings FIRST!
    local worldTr = util.TraceLine({
        start  = muzzlePos,
        endpos = tgtPos,
        filter = { self, tgt },
        mask   = MASK_SOLID_BRUSHONLY,
    })
    if worldTr.Hit or worldTr.StartSolid or worldTr.AllSolid then
        return false
    end

    -- 2. Check full shot trace (props + world + entities)
    local shotTr = util.TraceLine({
        start  = muzzlePos,
        endpos = tgtPos,
        filter = { self },
        mask   = MASK_SHOT,
    })
    if shotTr.StartSolid or shotTr.AllSolid or shotTr.HitWorld then
        return false
    end
    if shotTr.Hit and shotTr.Entity ~= tgt then
        return false
    end

    -- 3. Engine visibility confirmation from target back to muzzle!
    if tgt.VisibleVec and not tgt:VisibleVec(muzzlePos) then
        return false
    end
    return true
end

function ENT:FireSweepRound(sweepAimPos)
    local muzzlePos = self:GetGunMuzzlePos()
    local aimAt = sweepAimPos or self.AimPoint
    if not aimAt then return end

    -- Authentic HL2 Hunter-Chopper dramatic rapid-fire pulse cannon:
    -- Sweeps wildly & dramatically across the ground/walls near you (inaccurate & cinematic, NOT aimbot!)
    local dir = (aimAt - muzzlePos):GetNormalized()

    self:FireBullets({
        Num          = 1,
        Src          = muzzlePos,
        Dir          = dir,
        Spread       = Vector(0.058, 0.058, 0), -- Dramatic HL2 cannon spread along the moving sweep line!
        Tracer       = 1,
        TracerName   = "HelicopterTracer",
        Force        = 4,
        Damage       = 3,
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
            if IsValid(ply) and ply:Alive() and ply:GetNWInt("MCPD_WantedStars", 0) >= 2 then
                if ply:GetPos():DistToSqr(pos) <= (3200 * 3200) then return ply end
            end
        end
    end
    for _, ent in ipairs(ents.FindInSphere(pos, 2600)) do
        if IsValid(ent) and ent:IsNPC() and ent:Health() > 0 then
            if ent.IsTBMGRPGGang or ent:GetNWInt("MCPD_WantedStars", 0) >= 2 then
                return ent
            end
        end
    end
    return NULL
end

function ENT:Think()

    if TBMG_IsAIDisabled and TBMG_IsAIDisabled() then
        self:NextThink(CurTime() + 0.25)
        return true
    end
    local now = CurTime()
    local dt  = 0.04
    if self.Dying then
        -- Dramatic HL2 Hunter-Chopper spinning spiral crash before final detonation!
        local ang = self:GetAngles()
        self:SetAngles(Angle(math.min(35, ang.p + 32 * dt), ang.y + 240 * dt, ang.r + 130 * dt))
        self:SetPos(self:GetPos() + Vector(0, 0, -210 * dt) + self:GetForward() * (140 * dt))
        local tr = util.TraceLine({
            start  = self:GetPos(),
            endpos = self:GetPos() - Vector(0, 0, 85),
            filter = { self },
            mask   = MASK_SOLID_BRUSHONLY,
        })
        if tr.Hit or now >= (self.CrashEnd or 0) then
            self:FinalDetonate()
            return true
        end
        self:NextThink(now + dt)
        return true
    end

    self:FrameAdvance(dt)

    local tgt = self:GetPursuitTarget()
    local minStars = self.StandalonePatrol and 2 or 6
    local tgtAlive = IsValid(tgt) and ((tgt:IsPlayer() and tgt:Alive()) or (tgt:IsNPC() and tgt:Health() > 0))
    local validTgt = tgtAlive and (tgt:GetNWInt("MCPD_WantedStars", 0) >= minStars or tgt.IsTBMGRPGGang)

    if self.StandalonePatrol then
        if not validTgt then
            local found = self:FindStandaloneThreat()
            if IsValid(found) then
                self:SetPursuitTarget(found)
                tgt = found
                validTgt = true
            else
                if IsValid(tgt) then self:SetPursuitTarget(NULL) end
                self:SetIsFiring(false)
                self:SetGunSound(false)
                self.AimPoint = nil
            end
        end
    elseif not validTgt then
        self:SetGunSound(false)
        self:SetIsFiring(false)
        self:SetPos(self:GetPos() + Vector(0, 0, 14) + self:GetForward() * 18)
        if not self.DepartStart then self.DepartStart = now end
        if now - self.DepartStart > 4.5 or not util.IsInWorld(self:GetPos()) then
            self:Remove()
            return true
        end
        self:NextThink(now + dt)
        return true
    end

    local pos = self:GetPos()
    local orbitCenter = validTgt and tgt:WorldSpaceCenter() or self.HomeAnchor
    local sweepPos = validTgt and orbitCenter or (self.HomeAnchor + Vector(math.cos(now * 0.7) * 320, math.sin(now * 0.7) * 320, 0))
    self:SetSpotlightTarget(sweepPos)

    -- 1. Compute safe outdoor sky orbit waypoint (NEVER descends into underground rooms/ceilings!)
    self.OrbitAngle = self.OrbitAngle + self.OrbitDir * 0.42 * dt
    local desiredXY = orbitCenter + Vector(math.cos(self.OrbitAngle) * self.OrbitRadius, math.sin(self.OrbitAngle) * self.OrbitRadius, 0)

    local minOutdoorZ = math.max(orbitCenter.z + 360, self.MinSafeOutdoorZ or (orbitCenter.z + 360))
    local skyTr = util.TraceLine({
        start  = Vector(desiredXY.x, desiredXY.y, minOutdoorZ),
        endpos = Vector(desiredXY.x, desiredXY.y, minOutdoorZ + 700),
        filter = { self, tgt },
        mask   = MASK_SOLID_BRUSHONLY,
    })
    local safeZ = skyTr.Hit and math.max(minOutdoorZ, skyTr.HitPos.z - 145) or math.max(minOutdoorZ, orbitCenter.z + self.OrbitHeight)
    local desiredPos = Vector(desiredXY.x, desiredXY.y, safeZ)

    local toWay = desiredPos - pos
    local distWay = toWay:Length()
    if distWay > 10 then
        local moveDir = toWay / distWay
        local speed = math.Clamp(distWay * 1.15, 160, 420)
        local step = moveDir * speed * dt
        local obsTr = util.TraceHull({
            start  = pos,
            endpos = pos + step,
            mins   = Vector(-95, -95, -50),
            maxs   = Vector(95, 95, 70),
            filter = { self, tgt },
            mask   = MASK_SOLID_BRUSHONLY,
        })
        if not obsTr.Hit and not obsTr.StartSolid then
            self:SetPos(pos + step)
        else
            self.OrbitDir = -self.OrbitDir
            self:SetPos(pos + obsTr.HitNormal * 14)
        end
    end

    -- 2. Smooth banking turn toward orbit target
    local toTgt = sweepPos - self:GetPos()
    local flatYaw = toTgt:Angle().y
    local curAng  = self:GetAngles()
    local yawDiff = math.AngleDifference(flatYaw, curAng.y)
    local newYaw  = curAng.y + math.Clamp(yawDiff, -82 * dt, 82 * dt)
    local bankPitch = math.Clamp(distWay * 0.018, 2, 12)
    local bankRoll  = math.Clamp(-yawDiff * 0.35, -18, 18)
    self:SetAngles(Angle(bankPitch, newYaw, bankRoll))

    -- 3. Lagged aim tracking + Chin gun pose parameters
    if validTgt then
        if not self.AimPoint then
            self.AimPoint = orbitCenter
        else
            self.AimPoint = LerpVector(0.12, self.AimPoint, orbitCenter)
        end
    end

    local aimForPose = (validTgt and self.AimPoint) or sweepPos
    local localDir = self:WorldToLocal(aimForPose) - Vector(120, 0, -56)
    local localAng = localDir:Angle()
    self:SetPoseParameter("weapon_yaw",   math.Clamp(math.NormalizeAngle(localAng.y), -45, 45))
    self:SetPoseParameter("weapon_pitch", math.Clamp(math.NormalizeAngle(localAng.p), -20, 70))

    -- 4. Authentic Half-Life 2 Hunter-Chopper 3-Phase Sweeping Fire + Classic Mine Drops!
    if validTgt then
        local muzzlePos = self:GetGunMuzzlePos()
        local canSee = self:HasCleanLineOfSight(muzzlePos, tgt)

        -- Drop classic HL2 rolling `grenade_helicopter` mines when flying over wanted suspects!
        if canSee and now >= (self.NextMineDrop or 0) and (tgt:GetNWInt("MCPD_WantedStars", 0) >= 6 or tgt.IsTBMGRPGGang) then
            local horizDist = Vector(tgt:GetPos().x - pos.x, tgt:GetPos().y - pos.y, 0):Length()
            if horizDist <= 900 then
                self.NextMineDrop = now + math.Rand(9.0, 14.0)
                self:DropHunterMines(tgt)
            end
        end

        if self.FirePhase == "charge" then
            -- Iconic 1.15s HL2 charge-up whine BEFORE firing a single round!
            self:SetIsFiring(false)
            self:SetGunSound(false)
            if now >= self.PhaseEnd then
                if canSee then
                    -- Lock in a dramatic sweeping line across the ground near the target (classic HL2 inaccurate sweep!)
                    local baseTgt = tgt:GetPos() + Vector(0, 0, 18)
                    local sweepDir = Angle(0, math.Rand(0, 360), 0):Forward()
                    local missBias = Vector(math.Rand(-95, 95), math.Rand(-95, 95), 0) -- Deliberate dramatic HL2 miss-sweep!
                    local halfLen  = math.Rand(230, 340)
                    self.SweepStartPos = baseTgt + missBias - sweepDir * halfLen
                    self.SweepEndPos   = baseTgt + missBias + sweepDir * halfLen
                    self.FirePhase     = "fire"
                    self.PhaseStart    = now
                    self.PhaseEnd      = now + math.Rand(2.0, 2.7)
                    self.NextShotTime  = now
                else
                    self.FirePhase = "idle"
                    self.PhaseEnd  = now + math.Rand(2.2, 3.6)
                end
            end

        elseif self.FirePhase == "fire" then
            if now >= self.PhaseEnd or not canSee then
                self.FirePhase = "idle"
                self.PhaseEnd  = now + math.Rand(3.2, 4.8)
                self:SetIsFiring(false)
                self:SetGunSound(false)
            else
                -- Smoothly sweep the cannon stream along the ground line with classic chaotic wobble!
                local frac = math.Clamp((now - self.PhaseStart) / math.max(0.1, self.PhaseEnd - self.PhaseStart), 0, 1)
                local sweepPos = LerpVector(frac, self.SweepStartPos or orbitCenter, self.SweepEndPos or orbitCenter)
                sweepPos = sweepPos + Vector(math.sin(now * 9.5) * 42, math.cos(now * 8.2) * 42, math.sin(now * 6.0) * 14)
                self.AimPoint = sweepPos

                self:SetIsFiring(true)
                self:SetGunSound(true)
                if now >= self.NextShotTime then
                    self.NextShotTime = now + 0.068 -- Iconic rapid HL2 Hunter-Chopper cannon cadence!
                    self:FireSweepRound(sweepPos)
                end
            end

        else
            -- Idle cooldown between bursts
            self:SetIsFiring(false)
            self:SetGunSound(false)
            if canSee and now >= self.PhaseEnd then
                self.FirePhase  = "charge"
                self.PhaseStart = now
                self.PhaseEnd   = now + 1.15 -- Full iconic 1.15s HL2 charge-up telegraph!
                self:EmitSound("npc/attack_helicopter/aheli_charge_up.wav", 100, 100, 0.90, CHAN_AUTO)
            end
        end
    else
        self.FirePhase = "idle"
        self:SetIsFiring(false)
        self:SetGunSound(false)
    end

    self:NextThink(now + dt)
    return true
end

function ENT:UpdateTransmitState()
    return TRANSMIT_ALWAYS
end
