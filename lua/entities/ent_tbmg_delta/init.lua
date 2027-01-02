AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- ============================================================================
-- DELTA (ent_tbmg_delta) — Small Pale Butter-Cream Slug (Echidna Wars DX)
--   • Slow creeping ground pursuit, Headbutt bump, Pounce Leap capture
--   • Drops a glowing green +15 HP recovery orb when defeated!
-- ============================================================================

local MODEL = "models/tbmg/echidna/delta.mdl"
local ST_CRAWL, ST_POUNCE, ST_HEADBUTT, ST_HOLD, ST_DEAD = 0, 1, 2, 3, 4

function ENT:SnapToFloor()
    local gz, hit = TBMG_ECHIDNA.GetGroundZ(self, self:GetPos(), 90, 420)
    if hit then self:SetPos(Vector(self:GetPos().x, self:GetPos().y, gz)) end
end

function ENT:Initialize()
    util.PrecacheModel(MODEL)
    self:SetModel(MODEL)
    self:PhysicsInitBox(Vector(-14, -13, 0), Vector(15, 13, 30))
    self:SetSolid(SOLID_BBOX)
    self:SetMoveType(MOVETYPE_NONE)
    self:SetCollisionBounds(Vector(-14, -13, 0), Vector(15, 13, 30))
    self:SetCollisionGroup(COLLISION_GROUP_NPC)

    self:SetMaxHealth(70)
    self:SetHealth(70)
    self:SetMobState(ST_CRAWL)
    self:SetStateStart(CurTime())
    self:SetStruggleNeeded(5)
    self.IsDead = false
    self.NextAttackAt = CurTime() + 1.0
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
    self:EmitSound("npc/antlion_grub/squashed.wav", 68, math.random(135, 160), 0.7)
    if self:Health() <= 0 then
        self:Die(dmginfo)
    end
end

function ENT:OnVictimStruggle(ply)
    if self:GetMobState() ~= ST_HOLD or ply ~= self:GetTrappedVictim() then return end
    local c = self:GetStruggleCount() + 1
    self:SetStruggleCount(c)
    self:EmitSound("physics/flesh/flesh_squishy_impact_hard" .. math.random(1, 4) .. ".wav", 74, 130, 0.8)
    if c >= self:GetStruggleNeeded() then
        self:ReleaseTrappedVictim(true, false)
    end
end

function ENT:ReleaseTrappedVictim(escaped, silent)
    TBMG_ECHIDNA.ReleaseMobTrap(self, escaped, { pushFwd = 220, pushUp = 175, ejectDist = 58 })
    if not silent and not self.IsDead then
        self:EnterState(ST_CRAWL)
        self.NextAttackAt = CurTime() + 1.5
    end
end

function ENT:Die(dmginfo)
    if self.IsDead then return end
    self.IsDead = true
    self:ReleaseTrappedVictim(false, true)
    self:EnterState(ST_DEAD)
    self:SetSolid(SOLID_NONE)
    self:EmitSound("npc/antlion_grub/squashed.wav", 76, 118, 0.85)
    -- Wiki-accurate drop: +15 HP glowing green recovery orb!
    TBMG_ECHIDNA.SpawnHealthOrb(self:GetPos())
    SafeRemoveEntityDelayed(self, 2.2)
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
        vic:SetPos(pos + self:GetForward() * 14 + Vector(0, 0, 14))
        if now >= self.NextTickAt then
            self.NextTickAt = now + 0.85
            local dmg = DamageInfo()
            dmg:SetDamage(6)
            dmg:SetDamageType(DMG_ACID)
            dmg:SetAttacker(self)
            dmg:SetInflictor(self)
            vic:TakeDamageInfo(dmg)
            self:EmitSound("npc/barnacle/barnacle_gulp1.wav", 72, 138, 0.75)
        end
        return true
    end

    local target, dist = TBMG_ECHIDNA.FindNearestTarget(self, 1200, true)
    if IsValid(target) then
        local flat = target:GetPos() - pos
        flat.z = 0
        if flat:LengthSqr() > 4 then
            self:SetAngles(Angle(0, math.ApproachAngle(self:GetAngles().y, flat:Angle().y, 240 * dt), 0))
        end
    end

    if state == ST_POUNCE then
        local dur = 0.56
        local frac = math.Clamp(elapsed / dur, 0, 1)
        local p0 = self.LeapStart or pos
        local p1 = self.LeapEnd or pos
        local cur = LerpVector(frac, p0, p1) + Vector(0, 0, math.sin(frac * math.pi) * 62)
        self:SetPos(cur)

        if not self.DidHit and IsValid(target) and cur:Distance(target:GetPos() + Vector(0, 0, 24)) < 54 then
            self.DidHit = true
            if target:IsPlayer() and TBMG_ECHIDNA.BeginMobTrap(self, target, "DELTA — POUNCED & ENGULFED!", 5, Vector(14, 0, 14)) then
                self.NextTickAt = now + 0.75
                self:EnterState(ST_HOLD)
                self:SnapToFloor()
                self:EmitSound("npc/barnacle/barnacle_tongue_pull1.wav", 76, 135, 0.85)
                return true
            else
                local dmg = DamageInfo()
                dmg:SetDamage(11)
                dmg:SetDamageType(DMG_CLUB)
                dmg:SetAttacker(self)
                dmg:SetInflictor(self)
                target:TakeDamageInfo(dmg)
                self:EmitSound("physics/flesh/flesh_squishy_impact_hard2.wav", 74, 125, 0.85)
            end
        end

        if frac >= 1.0 then
            self:SnapToFloor()
            self:EnterState(ST_CRAWL)
            self.NextAttackAt = now + math.Rand(1.4, 2.2)
        end
        return true
    end

    if state == ST_HEADBUTT then
        if elapsed >= 0.18 and not self.DidHit and IsValid(target) and pos:Distance(target:GetPos()) < 72 then
            self.DidHit = true
            local dmg = DamageInfo()
            dmg:SetDamage(8)
            dmg:SetDamageType(DMG_CLUB)
            dmg:SetAttacker(self)
            dmg:SetInflictor(self)
            target:TakeDamageInfo(dmg)
            target:SetVelocity(self:GetForward() * 170 + Vector(0, 0, 95))
            self:EmitSound("physics/flesh/flesh_impact_hard4.wav", 72, 135, 0.8)
        end
        if elapsed >= 0.45 then
            self:EnterState(ST_CRAWL)
            self.NextAttackAt = now + 1.1
        end
        return true
    end

    -- Slow slug crawl toward target
    if IsValid(target) then
        local flat = target:GetPos() - pos
        flat.z = 0
        local fd = flat:Length()
        if fd > 46 then
            local nextP = pos + flat:GetNormalized() * (88 * dt)
            local tr = util.TraceHull({
                start  = pos + Vector(0, 0, 16),
                endpos = nextP + Vector(0, 0, 16),
                mins   = Vector(-12, -12, -12),
                maxs   = Vector(12, 12, 12),
                filter = self,
                mask   = MASK_SOLID_BRUSHONLY,
            })
            if not tr.Hit then
                local gz, hitG = TBMG_ECHIDNA.GetGroundZ(self, nextP, 60, 140)
                if hitG then self:SetPos(Vector(nextP.x, nextP.y, gz)) end
            end
        end

        if now >= self.NextAttackAt then
            if fd <= 165 and fd >= 55 and math.random() < 0.65 then
                self.LeapStart = self:GetPos()
                local dir = flat:GetNormalized()
                local rawEnd = self.LeapStart + dir * math.min(fd + 24, 150)
                local trW = util.TraceHull({
                    start = self.LeapStart + Vector(0, 0, 20),
                    endpos = rawEnd + Vector(0, 0, 20),
                    mins = Vector(-12, -12, -12),
                    maxs = Vector(12, 12, 12),
                    filter = self,
                    mask = MASK_SOLID_BRUSHONLY,
                })
                local endXY = trW.Hit and (trW.HitPos - dir * 16) or rawEnd
                local gz = TBMG_ECHIDNA.GetGroundZ(self, endXY, 80, 240)
                self.LeapEnd = Vector(endXY.x, endXY.y, gz)
                self:EnterState(ST_POUNCE)
                self:EmitSound("npc/headcrab/attack1.wav", 74, 142, 0.8)
            elseif fd <= 68 then
                self:EnterState(ST_HEADBUTT)
                self:EmitSound("npc/headcrab/idle2.wav", 70, 145, 0.7)
            end
        end
    end

    return true
end
