AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- ============================================================================
-- DRYAD (ent_tbmg_dryad) — Earth / Mud Elemental Sister (Echidna Wars DX)
--   • Wiki-accurate 280 HP clay/mud elemental:
--       - 3-Ring Expanding Mud Eruption (3 timed mud shockwave pulses around
--         her that coat targets in Slimy mud and pull them inward!)
--       - Parabolic Mud Rain Arc (`ProjKind = 8`, 3-glob volley pulling victims
--         inward toward her!)
--       - Mud Engulf close capture (`BeginMobTrap`, 8 struggles, Slimy 3.5s)
-- ============================================================================

local MODEL = "models/tbmg/echidna/dryad.mdl"
local ST_GLIDE, ST_ERUPT, ST_RAIN, ST_ENGULF, ST_DEAD = 0, 1, 2, 3, 4

function ENT:SnapToFloor()
    local gz, hit = TBMG_ECHIDNA.GetGroundZ(self, self:GetPos(), 110, 480)
    if hit then self:SetPos(Vector(self:GetPos().x, self:GetPos().y, gz)) end
end

function ENT:Initialize()
    util.PrecacheModel(MODEL)
    self:SetModel(MODEL)
    self:PhysicsInitBox(Vector(-28, -28, 0), Vector(28, 28, 86))
    self:SetSolid(SOLID_BBOX)
    self:SetMoveType(MOVETYPE_NONE)
    self:SetCollisionBounds(Vector(-28, -28, 0), Vector(28, 28, 86))
    self:SetCollisionGroup(COLLISION_GROUP_NPC)

    self:SetMaxHealth(280)
    self:SetHealth(280)
    self:SetMobState(ST_GLIDE)
    self:SetStateStart(CurTime())
    self:SetStruggleNeeded(8)
    self.IsDead = false
    self.NextActionAt = CurTime() + 1.0
    self.NextRainAt = CurTime() + 2.2
    self.NextEruptAt = CurTime() + 3.0
    self.EruptPulses = 0
    self.NextTickAt = 0
    self:SnapToFloor()
end

function ENT:EnterState(st)
    self:SetMobState(st)
    self:SetStateStart(CurTime())
    self.DidHit = false
    self.EruptPulses = 0
end

function ENT:OnTakeDamage(dmginfo)
    if self.IsDead then return end
    local dmg = dmginfo:GetDamage()
    if dmg <= 0 then return end
    self:SetHealth(self:Health() - dmg)
    self:SetFlinchEnd(CurTime() + 0.14)
    self:EmitSound("physics/surfaces/underwater_impact_bullet2.wav", 78, math.random(95, 115), 0.8)
    if self:Health() <= 0 then self:Die(dmginfo) end
end

function ENT:OnVictimStruggle(ply)
    if self:GetMobState() ~= ST_ENGULF or ply ~= self:GetTrappedVictim() then return end
    local c = self:GetStruggleCount() + 1
    self:SetStruggleCount(c)
    self:EmitSound("physics/flesh/flesh_squishy_impact_hard" .. math.random(1, 4) .. ".wav", 78, 102, 0.88)
    if c >= self:GetStruggleNeeded() then
        self:ReleaseTrappedVictim(true, false)
    end
end

function ENT:ReleaseTrappedVictim(escaped, silent)
    TBMG_ECHIDNA.ReleaseMobTrap(self, escaped, {
        pushFwd = 270,
        pushUp = 195,
        ejectDist = 86,
        slimyOnEscape = 3.5,
    })
    if not silent and not self.IsDead then
        self:EnterState(ST_GLIDE)
        self.NextActionAt = CurTime() + 1.4
    end
end

function ENT:Die(dmginfo)
    if self.IsDead then return end
    self.IsDead = true
    self:ReleaseTrappedVictim(false, true)
    self:EnterState(ST_DEAD)
    self:SetSolid(SOLID_NONE)
    self:EmitSound("ambient/water/water_splash3.wav", 84, 78, 0.9)
    SafeRemoveEntityDelayed(self, 3.0)
end

function ENT:OnRemove()
    self:ReleaseTrappedVictim(false, true)
end

function ENT:FireMudPulse(radius)
    local pos = self:GetPos()
    self:EmitSound("physics/surfaces/underwater_impact_bullet1.wav", 82, 85, 0.88)
    local ef = EffectData()
    ef:SetOrigin(pos + Vector(0, 0, 8))
    ef:SetScale(radius / 55)
    util.Effect("watersplash", ef, true, true)

    for _, ent in ipairs(ents.FindInSphere(pos + Vector(0, 0, 26), radius)) do
        if IsValid(ent) and ent ~= self
            and ((ent:IsPlayer() and ent:Alive() and ent:GetMoveType() ~= MOVETYPE_NOCLIP)
            or ((ent:IsNPC() or ent:IsNextBot()) and ent:Health() > 0 and not TBMG_ECHIDNA.ALL_CLASSES[ent:GetClass()]))
        then
            local dmg = DamageInfo()
            dmg:SetDamage(12)
            dmg:SetDamageType(DMG_CLUB)
            dmg:SetAttacker(self)
            dmg:SetInflictor(self)
            ent:TakeDamageInfo(dmg)
            if ent:IsPlayer() then
                TBMG_ECHIDNA.ApplySlimyDebuff(ent, 3.4)
            end
            -- Wiki signature: mud wave drags victim inward toward Dryad!
            local pull = pos - ent:GetPos()
            pull.z = 0
            if pull:LengthSqr() > 144 then
                ent:SetVelocity(pull:GetNormalized() * 265 + Vector(0, 0, 90))
            end
        end
    end
end

function ENT:Think()
    local now = CurTime()
    local dt = 0.05
    self:NextThink(now + dt)
    if self.IsDead then return true end

    local state = self:GetMobState()
    local elapsed = now - self:GetStateStart()
    local pos = self:GetPos()

    if state == ST_ENGULF then
        local vic = self:GetTrappedVictim()
        if not IsValid(vic) or not vic:Alive() then
            self:ReleaseTrappedVictim(false, false)
            return true
        end
        vic:SetPos(pos + self:GetForward() * 16 + Vector(0, 0, 28))
        if now >= self.NextTickAt then
            self.NextTickAt = now + 0.80
            local dmg = DamageInfo()
            dmg:SetDamage(9)
            dmg:SetDamageType(DMG_CLUB)
            dmg:SetAttacker(self)
            dmg:SetInflictor(self)
            vic:TakeDamageInfo(dmg)
            self:EmitSound("physics/flesh/flesh_squishy_impact_hard3.wav", 78, 95, 0.85)
        end
        return true
    end

    local target, dist = TBMG_ECHIDNA.FindNearestTarget(self, 1600, true)
    if IsValid(target) then
        local flat = target:GetPos() - pos
        flat.z = 0
        if flat:LengthSqr() > 4 then
            self:SetAngles(Angle(0, math.ApproachAngle(self:GetAngles().y, flat:Angle().y, 210 * dt), 0))
        end
    end

    -- Wiki signature: 3-Ring Expanding Mud Eruption (pulses at 0.30s, 0.72s, 1.14s)
    if state == ST_ERUPT then
        local thresholds = { 0.30, 0.72, 1.14 }
        local radii      = { 125,  190,  255  }
        local nextIdx = self.EruptPulses + 1
        if nextIdx <= 3 and elapsed >= thresholds[nextIdx] then
            self.EruptPulses = nextIdx
            self:FireMudPulse(radii[nextIdx])
        end
        if elapsed >= 1.55 then
            self:EnterState(ST_GLIDE)
            self.NextActionAt = now + 1.35
            self.NextEruptAt = now + math.Rand(4.5, 6.8)
        end
        return true
    end

    -- Wiki signature: Parabolic Mud Rain Arc (3-glob volley pulling targets inward!)
    if state == ST_RAIN then
        if elapsed >= 0.42 and not self.DidHit and IsValid(target) then
            self.DidHit = true
            local muzzle = pos + self:GetForward() * 14 + Vector(0, 0, 62)
            local toT = (target:GetPos() + Vector(0, 0, 32)) - muzzle
            local distT = math.max(120, toT:Length())
            local flight = math.Clamp(distT / 440, 0.45, 1.25)
            local baseVel = Vector(toT.x / flight, toT.y / flight, (toT.z + 0.5 * 540 * flight * flight) / flight)
            local right = self:GetRight()
            for _, spread in ipairs({ -75, 0, 75 }) do
                TBMG_ECHIDNA.FireProjectile(self, 8, muzzle + right * (spread * 0.14), baseVel + right * spread + Vector(0, 0, math.abs(spread) * 0.4))
            end
            self:EmitSound("ambient/water/water_splash1.wav", 82, 82, 0.9)
        end
        if elapsed >= 0.95 then
            self:EnterState(ST_GLIDE)
            self.NextActionAt = now + 1.25
            self.NextRainAt = now + math.Rand(3.6, 5.5)
        end
        return true
    end

    -- Smooth earthen glide + close engulf check
    if IsValid(target) then
        local flat = target:GetPos() - pos
        flat.z = 0
        local fd = flat:Length()
        if fd > 78 then
            local nextP = pos + flat:GetNormalized() * (145 * dt)
            local tr = util.TraceHull({
                start = pos + Vector(0, 0, 34),
                endpos = nextP + Vector(0, 0, 34),
                mins = Vector(-24, -24, -28),
                maxs = Vector(24, 24, 28),
                filter = self,
                mask = MASK_SOLID_BRUSHONLY,
            })
            if not tr.Hit then
                local gz, hitG = TBMG_ECHIDNA.GetGroundZ(self, nextP, 80, 180)
                if hitG then self:SetPos(Vector(nextP.x, nextP.y, gz)) end
            end
        end

        if now >= self.NextActionAt then
            if fd <= 88 and target:IsPlayer()
                and TBMG_ECHIDNA.BeginMobTrap(self, target, "DRYAD — ENGULFED IN LIQUID MUD!", 8, Vector(16, 0, 28))
            then
                self.NextTickAt = now + 0.72
                self:EnterState(ST_ENGULF)
                self:EmitSound("physics/flesh/flesh_squishy_impact_hard4.wav", 82, 92, 0.9)
            elseif fd <= 240 and now >= self.NextEruptAt then
                self:EnterState(ST_ERUPT)
                self:EmitSound("ambient/water/water_splash2.wav", 80, 76, 0.85)
            elseif fd >= 150 and fd <= 760 and now >= self.NextRainAt then
                self:EnterState(ST_RAIN)
                self:EmitSound("physics/surfaces/underwater_impact_bullet2.wav", 78, 92, 0.8)
            end
        end
    end
    return true
end
