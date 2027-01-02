AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- ============================================================================
-- UNDINE (ent_tbmg_undine) — Water Elemental Sister (Echidna Wars DX)
--   • Wiki-accurate 340 HP taller, wider-range elemental counterpart to Dryad:
--       - Vertical Parabolic Water-Rain Volley (`ProjKind = 9`, 5-orb fan)
--       - Wide Ground-Sweeping Wave Barrage (`ProjKind = 9`, `groundWave=true`,
--         3-fan ground-hugging waves pulling hit victims toward her!)
--       - Aqua-Slime Engulf (`BeginMobTrap`, 9 struggles, `slimyOnEscape=4.5`)
-- ============================================================================

local MODEL = "models/tbmg/echidna/undine.mdl"
local ST_GLIDE, ST_RAIN, ST_WAVE, ST_ENGULF, ST_DEAD = 0, 1, 2, 3, 4

function ENT:SnapToFloor()
    local gz, hit = TBMG_ECHIDNA.GetGroundZ(self, self:GetPos(), 110, 480)
    if hit then self:SetPos(Vector(self:GetPos().x, self:GetPos().y, gz)) end
end

function ENT:Initialize()
    util.PrecacheModel(MODEL)
    self:SetModel(MODEL)
    self:PhysicsInitBox(Vector(-30, -30, 0), Vector(30, 30, 92))
    self:SetSolid(SOLID_BBOX)
    self:SetMoveType(MOVETYPE_NONE)
    self:SetCollisionBounds(Vector(-30, -30, 0), Vector(30, 30, 92))
    self:SetCollisionGroup(COLLISION_GROUP_NPC)

    self:SetMaxHealth(340)
    self:SetHealth(340)
    self:SetMobState(ST_GLIDE)
    self:SetStateStart(CurTime())
    self:SetStruggleNeeded(9)
    self.IsDead = false
    self.NextActionAt = CurTime() + 1.0
    self.NextRainAt = CurTime() + 2.0
    self.NextWaveAt = CurTime() + 3.4
    self.NextTickAt = 0
    self:SnapToFloor()
end

function ENT:EnterState(st)
    self:SetMobState(st)
    self:SetStateStart(CurTime())
    self.DidHit = false
end

function ENT:OnTakeDamage(dmginfo)
    if self.IsDead then return end
    local dmg = dmginfo:GetDamage()
    if dmg <= 0 then return end
    self:SetHealth(self:Health() - dmg)
    self:SetFlinchEnd(CurTime() + 0.14)
    self:EmitSound("ambient/water/water_splash2.wav", 78, math.random(105, 128), 0.8)
    if self:Health() <= 0 then self:Die(dmginfo) end
end

function ENT:OnVictimStruggle(ply)
    if self:GetMobState() ~= ST_ENGULF or ply ~= self:GetTrappedVictim() then return end
    local c = self:GetStruggleCount() + 1
    self:SetStruggleCount(c)
    self:EmitSound("ambient/water/water_splash" .. math.random(1, 3) .. ".wav", 80, 118, 0.88)
    if c >= self:GetStruggleNeeded() then
        self:ReleaseTrappedVictim(true, false)
    end
end

function ENT:ReleaseTrappedVictim(escaped, silent)
    TBMG_ECHIDNA.ReleaseMobTrap(self, escaped, {
        pushFwd = 290,
        pushUp = 205,
        ejectDist = 90,
        slimyOnEscape = 4.5,
    })
    if not silent and not self.IsDead then
        self:EnterState(ST_GLIDE)
        self.NextActionAt = CurTime() + 1.35
    end
end

function ENT:Die(dmginfo)
    if self.IsDead then return end
    self.IsDead = true
    self:ReleaseTrappedVictim(false, true)
    self:EnterState(ST_DEAD)
    self:SetSolid(SOLID_NONE)
    self:EmitSound("ambient/water/water_splash3.wav", 86, 95, 0.92)
    SafeRemoveEntityDelayed(self, 3.0)
end

function ENT:OnRemove()
    self:ReleaseTrappedVictim(false, true)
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
        vic:SetPos(pos + self:GetForward() * 18 + Vector(0, 0, 30))
        if now >= self.NextTickAt then
            self.NextTickAt = now + 0.78
            local dmg = DamageInfo()
            dmg:SetDamage(10)
            dmg:SetDamageType(DMG_DROWN)
            dmg:SetAttacker(self)
            dmg:SetInflictor(self)
            vic:TakeDamageInfo(dmg)
            self:EmitSound("ambient/water/water_splash1.wav", 80, 112, 0.85)
        end
        return true
    end

    local target, dist = TBMG_ECHIDNA.FindNearestTarget(self, 1800, true)
    if IsValid(target) then
        local flat = target:GetPos() - pos
        flat.z = 0
        if flat:LengthSqr() > 4 then
            self:SetAngles(Angle(0, math.ApproachAngle(self:GetAngles().y, flat:Angle().y, 225 * dt), 0))
        end
    end

    -- Wiki signature: Vertical Parabolic Water-Rain Volley (5-orb spread with wider reach than Dryad!)
    if state == ST_RAIN then
        if elapsed >= 0.42 and not self.DidHit and IsValid(target) then
            self.DidHit = true
            local muzzle = pos + self:GetForward() * 16 + Vector(0, 0, 68)
            local toT = (target:GetPos() + Vector(0, 0, 34)) - muzzle
            local distT = math.max(140, toT:Length())
            local flight = math.Clamp(distT / 470, 0.45, 1.35)
            local baseVel = Vector(toT.x / flight, toT.y / flight, (toT.z + 0.5 * 520 * flight * flight) / flight)
            local right = self:GetRight()
            for _, spread in ipairs({ -145, -72, 0, 72, 145 }) do
                TBMG_ECHIDNA.FireProjectile(self, 9, muzzle + right * (spread * 0.12), baseVel + right * spread + Vector(0, 0, math.abs(spread) * 0.35))
            end
            self:EmitSound("ambient/water/water_splash1.wav", 84, 114, 0.92)
        end
        if elapsed >= 0.98 then
            self:EnterState(ST_GLIDE)
            self.NextActionAt = now + 1.25
            self.NextRainAt = now + math.Rand(3.4, 5.4)
        end
        return true
    end

    -- Wiki signature: Wide Ground-Sweeping Wave Barrage (3-fan ground waves pulling victims toward her!)
    if state == ST_WAVE then
        if elapsed >= 0.45 and not self.DidHit and IsValid(target) then
            self.DidHit = true
            local flat = target:GetPos() - pos
            flat.z = 0
            local baseAng = flat:Angle()
            for _, yawOff in ipairs({ -20, 0, 20 }) do
                local dir = Angle(0, baseAng.y + yawOff, 0):Forward()
                TBMG_ECHIDNA.FireProjectile(self, 9, pos + dir * 32 + Vector(0, 0, 16), dir * 430, { groundWave = true, dmg = 16 })
            end
            self:EmitSound("ambient/water/water_splash3.wav", 86, 102, 0.95)
        end
        if elapsed >= 1.05 then
            self:EnterState(ST_GLIDE)
            self.NextActionAt = now + 1.3
            self.NextWaveAt = now + math.Rand(4.0, 6.2)
        end
        return true
    end

    -- Fluid aqua glide
    if IsValid(target) then
        local flat = target:GetPos() - pos
        flat.z = 0
        local fd = flat:Length()
        if fd > 84 then
            local nextP = pos + flat:GetNormalized() * (162 * dt)
            local tr = util.TraceHull({
                start = pos + Vector(0, 0, 36),
                endpos = nextP + Vector(0, 0, 36),
                mins = Vector(-26, -26, -30),
                maxs = Vector(26, 26, 30),
                filter = self,
                mask = MASK_SOLID_BRUSHONLY,
            })
            if not tr.Hit then
                local gz, hitG = TBMG_ECHIDNA.GetGroundZ(self, nextP, 80, 180)
                if hitG then self:SetPos(Vector(nextP.x, nextP.y, gz)) end
            end
        end

        if now >= self.NextActionAt then
            if fd <= 92 and target:IsPlayer()
                and TBMG_ECHIDNA.BeginMobTrap(self, target, "UNDINE — ENGULFED IN AQUA TIDE!", 9, Vector(18, 0, 30))
            then
                self.NextTickAt = now + 0.72
                self:EnterState(ST_ENGULF)
                self:EmitSound("ambient/water/water_splash2.wav", 84, 105, 0.92)
            elseif fd >= 140 and fd <= 920 and now >= self.NextWaveAt then
                self:EnterState(ST_WAVE)
                self:EmitSound("ambient/water/water_splash1.wav", 80, 122, 0.85)
            elseif fd >= 160 and fd <= 960 and now >= self.NextRainAt then
                self:EnterState(ST_RAIN)
                self:EmitSound("ambient/water/water_splash2.wav", 80, 130, 0.85)
            end
        end
    end
    return true
end
