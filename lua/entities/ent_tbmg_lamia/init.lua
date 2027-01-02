AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- ============================================================================
-- LAMIA (ent_tbmg_lamia) — Rose-Pink Serpent Warrior (Echidna Wars DX)
--   • ~88u upright + 260u long sinuous rose-pink ringed snake tail!
--   • Wiki moveset:
--       - Graceful continuous slither pursuit
--       - Quick forward Slither Charge lunge (can trap victim in coils!)
--       - Wide Sweeping Tail Whip knockback
-- ============================================================================

local MODEL = "models/tbmg/echidna/lamia.mdl"
local ST_SLITHER, ST_CHARGE, ST_WHIP, ST_COIL, ST_DEAD = 0, 1, 2, 3, 4

function ENT:SnapToFloor()
    local gz, hit = TBMG_ECHIDNA.GetGroundZ(self, self:GetPos(), 110, 480)
    if hit then self:SetPos(Vector(self:GetPos().x, self:GetPos().y, gz)) end
end

function ENT:Initialize()
    util.PrecacheModel(MODEL)
    self:SetModel(MODEL)
    self:PhysicsInitBox(Vector(-36, -26, 0), Vector(28, 26, 88))
    self:SetSolid(SOLID_BBOX)
    self:SetMoveType(MOVETYPE_NONE)
    self:SetCollisionBounds(Vector(-36, -26, 0), Vector(28, 26, 88))
    self:SetCollisionGroup(COLLISION_GROUP_NPC)

    self:SetMaxHealth(260)
    self:SetHealth(260)
    self:SetMobState(ST_SLITHER)
    self:SetStateStart(CurTime())
    self:SetStruggleNeeded(8)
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
    self:EmitSound("npc/fast_zombie/wake1.wav", 74, math.random(128, 148), 0.65)
    if self:Health() <= 0 then self:Die(dmginfo) end
end

function ENT:OnVictimStruggle(ply)
    if self:GetMobState() ~= ST_COIL or ply ~= self:GetTrappedVictim() then return end
    local c = self:GetStruggleCount() + 1
    self:SetStruggleCount(c)
    self:EmitSound("physics/flesh/flesh_squishy_impact_hard" .. math.random(1, 4) .. ".wav", 78, 112, 0.85)
    if c >= self:GetStruggleNeeded() then
        self:ReleaseTrappedVictim(true, false)
    end
end

function ENT:ReleaseTrappedVictim(escaped, silent)
    TBMG_ECHIDNA.ReleaseMobTrap(self, escaped, { pushFwd = 290, pushUp = 195, ejectDist = 82 })
    if not silent and not self.IsDead then
        self:EnterState(ST_SLITHER)
        self.NextAttackAt = CurTime() + 1.4
    end
end

function ENT:Die(dmginfo)
    if self.IsDead then return end
    self.IsDead = true
    self:ReleaseTrappedVictim(false, true)
    self:EnterState(ST_DEAD)
    self:SetSolid(SOLID_NONE)
    self:EmitSound("npc/antlion/distract1.wav", 82, 108, 0.85)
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

    if state == ST_COIL then
        local vic = self:GetTrappedVictim()
        if not IsValid(vic) or not vic:Alive() then
            self:ReleaseTrappedVictim(false, false)
            return true
        end
        vic:SetPos(pos + self:GetForward() * 24 + Vector(0, 0, 38))
        if now >= self.NextTickAt then
            self.NextTickAt = now + 0.78
            local dmg = DamageInfo()
            dmg:SetDamage(9)
            dmg:SetDamageType(DMG_CRUSH)
            dmg:SetAttacker(self)
            dmg:SetInflictor(self)
            vic:TakeDamageInfo(dmg)
            self:EmitSound("npc/barnacle/barnacle_crunch3.wav", 78, 114, 0.8)
        end
        return true
    end

    local target, dist = TBMG_ECHIDNA.FindNearestTarget(self, 1550, true)
    if IsValid(target) then
        local flat = target:GetPos() - pos
        flat.z = 0
        if flat:LengthSqr() > 4 then
            self:SetAngles(Angle(0, math.ApproachAngle(self:GetAngles().y, flat:Angle().y, 230 * dt), 0))
        end
    end

    if state == ST_CHARGE then
        local dir = self:GetForward()
        local nextP = pos + dir * (430 * dt)
        local tr = util.TraceHull({
            start = pos + Vector(0, 0, 38),
            endpos = nextP + Vector(0, 0, 38),
            mins = Vector(-20, -20, -32),
            maxs = Vector(20, 20, 32),
            filter = self,
            mask = MASK_SOLID_BRUSHONLY,
        })
        if not tr.Hit then
            local gz, hitG = TBMG_ECHIDNA.GetGroundZ(self, nextP, 80, 180)
            if hitG then self:SetPos(Vector(nextP.x, nextP.y, gz)) end
        end

        if not self.DidHit and IsValid(target) and self:GetPos():Distance(target:GetPos()) < 84 then
            self.DidHit = true
            if target:IsPlayer() and math.random() < 0.52
                and TBMG_ECHIDNA.BeginMobTrap(self, target, "LAMIA — WRAPPED IN SERPENT COILS!", 8, Vector(24, 0, 38))
            then
                self.NextTickAt = now + 0.72
                self:EnterState(ST_COIL)
                self:EmitSound("npc/barnacle/barnacle_tongue_pull1.wav", 82, 108, 0.9)
                return true
            else
                local dmg = DamageInfo()
                dmg:SetDamage(20)
                dmg:SetDamageType(DMG_CLUB)
                dmg:SetAttacker(self)
                dmg:SetInflictor(self)
                target:TakeDamageInfo(dmg)
                target:SetVelocity(dir * 310 + Vector(0, 0, 175))
                self:EmitSound("npc/fast_zombie/claw_strike2.wav", 80, 114, 0.9)
            end
        end
        if elapsed >= 0.62 then
            self:EnterState(ST_SLITHER)
            self.NextAttackAt = now + math.Rand(1.3, 2.0)
        end
        return true
    end

    if state == ST_WHIP then
        if elapsed >= 0.28 and not self.DidHit then
            self.DidHit = true
            local whipCenter = pos + self:GetForward() * 68 + Vector(0, 0, 34)
            for _, ent in ipairs(ents.FindInSphere(whipCenter, 105)) do
                if IsValid(ent) and ent ~= self and (ent:IsPlayer() or ent:IsNPC() or ent:IsNextBot()) and not TBMG_ECHIDNA.ALL_CLASSES[ent:GetClass()] then
                    local dmg = DamageInfo()
                    dmg:SetDamage(18)
                    dmg:SetDamageType(DMG_CLUB)
                    dmg:SetAttacker(self)
                    dmg:SetInflictor(self)
                    ent:TakeDamageInfo(dmg)
                    local push = (ent:GetPos() - pos)
                    push.z = 0
                    if push:LengthSqr() < 1 then push = self:GetForward() end
                    ent:SetVelocity(push:GetNormalized() * 360 + Vector(0, 0, 195))
                end
            end
            self:EmitSound("weapons/iceaxe/iceaxe_swing1.wav", 82, 92, 0.9)
        end
        if elapsed >= 0.72 then
            self:EnterState(ST_SLITHER)
            self.NextAttackAt = now + math.Rand(1.2, 1.9)
        end
        return true
    end

    if IsValid(target) then
        local flat = target:GetPos() - pos
        flat.z = 0
        local fd = flat:Length()
        if fd > 78 then
            local nextP = pos + flat:GetNormalized() * (195 * dt)
            local tr = util.TraceHull({
                start = pos + Vector(0, 0, 38),
                endpos = nextP + Vector(0, 0, 38),
                mins = Vector(-20, -20, -32),
                maxs = Vector(20, 20, 32),
                filter = self,
                mask = MASK_SOLID_BRUSHONLY,
            })
            if not tr.Hit then
                local gz, hitG = TBMG_ECHIDNA.GetGroundZ(self, nextP, 80, 180)
                if hitG then self:SetPos(Vector(nextP.x, nextP.y, gz)) end
            end
        end

        if now >= self.NextAttackAt then
            if fd <= 115 and math.random() < 0.50 then
                self:EnterState(ST_WHIP)
            elseif fd <= 265 then
                self:EnterState(ST_CHARGE)
                self:EmitSound("npc/fast_zombie/leap1.wav", 78, 128, 0.8)
            end
        end
    end
    return true
end
