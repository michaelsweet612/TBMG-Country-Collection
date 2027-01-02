AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- ============================================================================
-- WORM (ent_tbmg_worm) — Giant Burrowing Ambush Worm (Echidna Wars DX)
--   • Terracotta-brown segmented burrowing worm emerging from mossy pebbles
--   • Wiki-accurate moveset:
--       1) Underground Burrow & Upward Lunge ambush beneath the player!
--       2) Long Pink Tongue Lash Grab (snatches player from up to 215u!)
--       3) Close 4-Mandible Chomp Bite
--       4) 3-Rock Parabolic Spit Volley at medium/long range (`ProjKind = 2`)
-- ============================================================================

local MODEL = "models/tbmg/echidna/worm.mdl"
local ST_IDLE, ST_TONGUE, ST_BITE, ST_SPIT, ST_BURROW_DOWN, ST_UNDERGROUND, ST_ERUPT, ST_HOLD, ST_DEAD = 0, 1, 2, 3, 4, 5, 6, 7, 8

function ENT:SnapToFloor()
    local gz, hit = TBMG_ECHIDNA.GetGroundZ(self, self:GetPos(), 110, 480)
    if hit then self:SetPos(Vector(self:GetPos().x, self:GetPos().y, gz)) end
end

function ENT:Initialize()
    util.PrecacheModel(MODEL)
    self:SetModel(MODEL)
    self:PhysicsInitBox(Vector(-32, -28, 0), Vector(34, 28, 78))
    self:SetSolid(SOLID_BBOX)
    self:SetMoveType(MOVETYPE_NONE)
    self:SetCollisionBounds(Vector(-32, -28, 0), Vector(34, 28, 78))
    self:SetCollisionGroup(COLLISION_GROUP_NPC)

    self:SetMaxHealth(280)
    self:SetHealth(280)
    self:SetMobState(ST_IDLE)
    self:SetStateStart(CurTime())
    self:SetStruggleNeeded(8)
    self.IsDead = false
    self.NextActionAt = CurTime() + 1.0
    self.NextBurrowAt = CurTime() + 5.0
    self.NextTremorAt = 0
    self.NextTickAt = 0
    self:SnapToFloor()
end

function ENT:EnterState(st)
    self:SetMobState(st)
    self:SetStateStart(CurTime())
    self.DidHit = false
end

function ENT:OnTakeDamage(dmginfo)
    if self.IsDead or self:GetMobState() == ST_UNDERGROUND then return end
    local dmg = dmginfo:GetDamage()
    if dmg <= 0 then return end
    self:SetHealth(self:Health() - dmg)
    self:SetFlinchEnd(CurTime() + 0.14)
    self:EmitSound("npc/antlion_guard/antlion_guard_pain1.wav", 76, math.random(112, 132), 0.75)
    if self:Health() <= 0 then self:Die(dmginfo) end
end

function ENT:OnVictimStruggle(ply)
    if self:GetMobState() ~= ST_HOLD or ply ~= self:GetTrappedVictim() then return end
    local c = self:GetStruggleCount() + 1
    self:SetStruggleCount(c)
    self:EmitSound("physics/flesh/flesh_squishy_impact_hard" .. math.random(1, 4) .. ".wav", 78, 108, 0.85)
    if c >= self:GetStruggleNeeded() then
        self:ReleaseTrappedVictim(true, false)
    end
end

function ENT:ReleaseTrappedVictim(escaped, silent)
    TBMG_ECHIDNA.ReleaseMobTrap(self, escaped, { pushFwd = 290, pushUp = 210, ejectDist = 86 })
    if not silent and not self.IsDead then
        self:EnterState(ST_IDLE)
        self.NextActionAt = CurTime() + 1.4
    end
end

function ENT:Die(dmginfo)
    if self.IsDead then return end
    self.IsDead = true
    self:ReleaseTrappedVictim(false, true)
    self:EnterState(ST_DEAD)
    self:SetSolid(SOLID_NONE)
    self:EmitSound("npc/antlion_guard/antlion_guard_die1.wav", 86, 118, 0.9)
    SafeRemoveEntityDelayed(self, 3.2)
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

    if state == ST_HOLD then
        local vic = self:GetTrappedVictim()
        if not IsValid(vic) or not vic:Alive() then
            self:ReleaseTrappedVictim(false, false)
            return true
        end
        vic:SetPos(pos + self:GetForward() * 26 + Vector(0, 0, 48))
        if now >= self.NextTickAt then
            self.NextTickAt = now + 0.78
            local dmg = DamageInfo()
            dmg:SetDamage(9)
            dmg:SetDamageType(DMG_CRUSH)
            dmg:SetAttacker(self)
            dmg:SetInflictor(self)
            vic:TakeDamageInfo(dmg)
            self:EmitSound("npc/barnacle/barnacle_crunch2.wav", 80, 108, 0.85)
        end
        return true
    end

    local target, dist = TBMG_ECHIDNA.FindNearestTarget(self, 1500, true)
    if IsValid(target) and state ~= ST_UNDERGROUND then
        local flat = target:GetPos() - pos
        flat.z = 0
        if flat:LengthSqr() > 4 then
            self:SetAngles(Angle(0, math.ApproachAngle(self:GetAngles().y, flat:Angle().y, 195 * dt), 0))
        end
    end

    if state == ST_BURROW_DOWN then
        if elapsed >= 0.65 then
            self:SetSolid(SOLID_NONE)
            self:EnterState(ST_UNDERGROUND)
            self.BurrowEndAt = now + math.Rand(1.4, 2.2)
            self:EmitSound("npc/antlion/digdown1.wav", 84, 96, 0.9)
        end
        return true
    end

    if state == ST_UNDERGROUND then
        if IsValid(target) then
            local tp = target:GetPos()
            local flat = Vector(tp.x - pos.x, tp.y - pos.y, 0)
            local fd = flat:Length()
            if fd > 18 then
                local nextP = pos + flat:GetNormalized() * math.min(fd, 310 * dt)
                local gz, hitG = TBMG_ECHIDNA.GetGroundZ(self, nextP, 140, 280)
                if hitG then self:SetPos(Vector(nextP.x, nextP.y, gz)) end
            end
            if now >= self.NextTremorAt then
                self.NextTremorAt = now + 0.24
                local ef = EffectData()
                ef:SetOrigin(self:GetPos() + Vector(0, 0, 6))
                ef:SetScale(2.8)
                util.Effect("ThumperDust", ef, true, true)
            end
            if fd < 78 or now >= (self.BurrowEndAt or now) then
                self:SetSolid(SOLID_BBOX)
                self:EnterState(ST_ERUPT)
                self:EmitSound("npc/antlion_guard/antlion_guard_charge2.wav", 88, 108, 0.95)
                local ef = EffectData()
                ef:SetOrigin(self:GetPos() + Vector(0, 0, 8))
                ef:SetScale(4.5)
                util.Effect("ThumperDust", ef, true, true)
            end
        else
            self:SetSolid(SOLID_BBOX)
            self:EnterState(ST_ERUPT)
        end
        return true
    end

    if state == ST_ERUPT then
        if elapsed >= 0.10 and not self.DidHit then
            for _, ent in ipairs(ents.FindInSphere(pos + Vector(0, 0, 42), 108)) do
                if IsValid(ent) and ent ~= self and (ent:IsPlayer() or ent:IsNPC() or ent:IsNextBot()) and not TBMG_ECHIDNA.ALL_CLASSES[ent:GetClass()] then
                    self.DidHit = true
                    local dmg = DamageInfo()
                    dmg:SetDamage(22)
                    dmg:SetDamageType(DMG_CRUSH)
                    dmg:SetAttacker(self)
                    dmg:SetInflictor(self)
                    ent:TakeDamageInfo(dmg)
                    ent:SetVelocity((ent:GetPos() - pos):GetNormalized() * 260 + Vector(0, 0, 240))
                end
            end
        end
        if elapsed >= 0.72 then
            self:EnterState(ST_IDLE)
            self.NextActionAt = now + 0.95
            self.NextBurrowAt = now + math.Rand(6.5, 9.5)
        end
        return true
    end

    if state == ST_TONGUE then
        if elapsed >= 0.24 and elapsed <= 0.48 and not self.DidHit and IsValid(target) then
            local tip = pos + self:GetForward() * 140 + Vector(0, 0, 44)
            if tip:Distance(target:GetPos() + Vector(0, 0, 36)) < 88 then
                self.DidHit = true
                if target:IsPlayer() and TBMG_ECHIDNA.BeginMobTrap(self, target, "WORM — SNATCHED BY TONGUE LASH!", 8, Vector(26, 0, 48)) then
                    self.NextTickAt = now + 0.75
                    self:EnterState(ST_HOLD)
                    self:EmitSound("npc/barnacle/barnacle_tongue_pull1.wav", 84, 98, 0.9)
                    return true
                else
                    local dmg = DamageInfo()
                    dmg:SetDamage(20)
                    dmg:SetDamageType(DMG_SLASH)
                    dmg:SetAttacker(self)
                    dmg:SetInflictor(self)
                    target:TakeDamageInfo(dmg)
                    target:SetVelocity((pos - target:GetPos()):GetNormalized() * 240 + Vector(0, 0, 120))
                    self:EmitSound("npc/barnacle/barnacle_crunch3.wav", 82, 112, 0.9)
                end
            end
        end
        if elapsed >= 0.85 then
            self:EnterState(ST_IDLE)
            self.NextActionAt = now + 1.25
        end
        return true
    end

    if state == ST_BITE then
        if elapsed >= 0.22 and not self.DidHit and IsValid(target) and pos:Distance(target:GetPos()) < 105 then
            self.DidHit = true
            local dmg = DamageInfo()
            dmg:SetDamage(24)
            dmg:SetDamageType(DMG_CRUSH)
            dmg:SetAttacker(self)
            dmg:SetInflictor(self)
            target:TakeDamageInfo(dmg)
            target:SetVelocity(self:GetForward() * 260 + Vector(0, 0, 160))
            self:EmitSound("npc/barnacle/barnacle_crunch2.wav", 84, 96, 0.9)
        end
        if elapsed >= 0.72 then
            self:EnterState(ST_IDLE)
            self.NextActionAt = now + 1.1
        end
        return true
    end

    if state == ST_SPIT then
        if elapsed >= 0.34 and not self.DidHit and IsValid(target) then
            self.DidHit = true
            local muzzle = pos + self:GetForward() * 28 + Vector(0, 0, 52)
            local toT = (target:GetPos() + Vector(0, 0, 32)) - muzzle
            local baseAng = toT:Angle()
            self:EmitSound("npc/antlion/attack_single2.wav", 84, 88, 0.9)
            for _, yOff in ipairs({ -12, 0, 12 }) do
                local dir = Angle(math.Clamp(baseAng.p - 12, -38, 12), baseAng.y + yOff, 0):Forward()
                TBMG_ECHIDNA.FireProjectile(self, 2, muzzle, dir * 680 + Vector(0, 0, 140))
            end
        end
        if elapsed >= 0.85 then
            self:EnterState(ST_IDLE)
            self.NextActionAt = now + 1.4
        end
        return true
    end

    if IsValid(target) and now >= self.NextActionAt then
        if dist <= 92 then
            self:EnterState(ST_BITE)
            self:EmitSound("npc/antlion_guard/angry1.wav", 80, 118, 0.85)
        elseif dist <= 220 then
            self:EnterState(ST_TONGUE)
            self:EmitSound("npc/barnacle/barnacle_tongue_pull1.wav", 82, 115, 0.9)
        elseif dist <= 650 and now < self.NextBurrowAt then
            self:EnterState(ST_SPIT)
        else
            self:EnterState(ST_BURROW_DOWN)
        end
    end

    return true
end
