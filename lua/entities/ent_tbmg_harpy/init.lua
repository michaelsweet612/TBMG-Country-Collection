AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- ============================================================================
-- HARPY (ent_tbmg_harpy) — Agile Winged Bird-Girl (Echidna Wars DX)
--   • Continuous agile flight with sharp 180-degree hairpin strafing turns!
--   • Swoops down to slash with pink talons OR snatch victim in Talon Leg-Grip
--     and lift them skyward (wiki accurate: Harpies NEVER devour — they carry!)
-- ============================================================================

local MODEL = "models/tbmg/echidna/harpy.mdl"
local ST_SOAR, ST_DIVE, ST_LIFT, ST_DEAD = 0, 1, 2, 3

function ENT:Initialize()
    util.PrecacheModel(MODEL)
    self:SetModel(MODEL)
    self:PhysicsInitBox(Vector(-24, -28, 2), Vector(24, 28, 66))
    self:SetSolid(SOLID_BBOX)
    self:SetMoveType(MOVETYPE_NONE)
    self:SetCollisionBounds(Vector(-24, -28, 2), Vector(24, 28, 66))
    self:SetCollisionGroup(COLLISION_GROUP_NPC)

    self:SetMaxHealth(140)
    self:SetHealth(140)
    self:SetMobState(ST_SOAR)
    self:SetStateStart(CurTime())
    self:SetStruggleNeeded(7)
    self.IsDead = false
    self.HoverHeight = 112 + math.Rand(-10, 18)
    self.StrafeDir = (math.random(0, 1) == 0) and 1 or -1
    self.NextTurnAt = CurTime() + 2.0
    self.NextDiveAt = CurTime() + 1.1
    self.NextTickAt = 0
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
    self:EmitSound("npc/crow/pain1.wav", 78, math.random(108, 128), 0.85)
    if self:Health() <= 0 then self:Die(dmginfo) end
end

function ENT:OnVictimStruggle(ply)
    if self:GetMobState() ~= ST_LIFT or ply ~= self:GetTrappedVictim() then return end
    local c = self:GetStruggleCount() + 1
    self:SetStruggleCount(c)
    self:EmitSound("npc/crow/alert2.wav", 76, 125, 0.8)
    if c >= self:GetStruggleNeeded() then
        self:ReleaseTrappedVictim(true, false)
    end
end

function ENT:ReleaseTrappedVictim(escaped, silent)
    TBMG_ECHIDNA.ReleaseMobTrap(self, escaped, { pushFwd = 220, pushUp = 140, ejectDist = 52 })
    if not silent and not self.IsDead then
        self:EnterState(ST_SOAR)
        self.NextDiveAt = CurTime() + 1.8
    end
end

function ENT:Die(dmginfo)
    if self.IsDead then return end
    self.IsDead = true
    self:ReleaseTrappedVictim(false, true)
    self:EnterState(ST_DEAD)
    self:SetSolid(SOLID_NONE)
    self:EmitSound("npc/crow/die1.wav", 82, 108, 0.9)
    SafeRemoveEntityDelayed(self, 2.2)
end

function ENT:OnRemove()
    self:ReleaseTrappedVictim(false, true)
end

function ENT:Think()
    local now = CurTime()
    local dt = 0.05
    self:NextThink(now + dt)

    local pos = self:GetPos()
    if self.IsDead then
        local gz = TBMG_ECHIDNA.GetGroundZ(self, pos)
        if pos.z > gz + 4 then
            self:SetPos(Vector(pos.x, pos.y, math.max(gz + 2, pos.z - 280 * dt)))
        end
        return true
    end

    local state = self:GetMobState()
    local elapsed = now - self:GetStateStart()

    -- Wiki Talon Leg-Grip: lifts victim upward while flying off!
    if state == ST_LIFT then
        local vic = self:GetTrappedVictim()
        if not IsValid(vic) or not vic:Alive() then
            self:ReleaseTrappedVictim(false, false)
            return true
        end
        local gz = TBMG_ECHIDNA.GetGroundZ(self, pos)
        local climbPos = pos + self:GetForward() * (135 * dt) + Vector(0, 0, (pos.z < gz + 185) and (95 * dt) or 0)
        local tr = util.TraceHull({
            start = pos + Vector(0, 0, 36),
            endpos = climbPos + Vector(0, 0, 36),
            mins = Vector(-20, -20, -20),
            maxs = Vector(20, 20, 24),
            filter = { self, vic },
            mask = MASK_SOLID_BRUSHONLY,
        })
        if not tr.Hit then self:SetPos(climbPos) end
        vic:SetPos(self:GetPos() + Vector(0, 0, -22))

        if now >= self.NextTickAt then
            self.NextTickAt = now + 0.82
            local dmg = DamageInfo()
            dmg:SetDamage(7)
            dmg:SetDamageType(DMG_SLASH)
            dmg:SetAttacker(self)
            dmg:SetInflictor(self)
            vic:TakeDamageInfo(dmg)
            self:EmitSound("npc/fast_zombie/claw_strike1.wav", 74, 145, 0.75)
        end
        -- Drops victim after flying ~4.5s if not broken out earlier
        if elapsed >= 4.5 then
            self:ReleaseTrappedVictim(false, false)
        end
        return true
    end

    local target = TBMG_ECHIDNA.FindNearestTarget(self, 1650, true)
    if not IsValid(target) then
        local gz = TBMG_ECHIDNA.GetGroundZ(self, pos)
        self:SetPos(Vector(pos.x, pos.y, Lerp(dt * 3, pos.z, gz + self.HoverHeight + math.sin(now * 2.8) * 14)))
        return true
    end

    local tPos = target:GetPos() + Vector(0, 0, 44)
    local toT = tPos - pos
    local flat = Vector(toT.x, toT.y, 0)
    local flatDist = flat:Length()
    if flatDist > 2 then
        -- Instant agile aerial turn (wiki signature!)
        self:SetAngles(Angle(0, math.ApproachAngle(self:GetAngles().y, flat:Angle().y, 440 * dt), 0))
    end

    if state == ST_DIVE then
        local dir = toT:GetNormalized()
        local nextP = pos + dir * (530 * dt)
        local tr = util.TraceHull({
            start = pos + Vector(0, 0, 32),
            endpos = nextP + Vector(0, 0, 32),
            mins = Vector(-18, -18, -18),
            maxs = Vector(18, 18, 18),
            filter = self,
            mask = MASK_SOLID_BRUSHONLY,
        })
        if not tr.Hit then self:SetPos(nextP) end

        if not self.DidHit and self:GetPos():Distance(tPos) < 68 then
            self.DidHit = true
            if target:IsPlayer() and math.random() < 0.48
                and TBMG_ECHIDNA.BeginMobTrap(self, target, "HARPY — LIFTED IN TALON LEG-GRIP!", 7, Vector(0, 0, -22))
            then
                self.NextTickAt = now + 0.72
                self:EnterState(ST_LIFT)
                self:EmitSound("npc/crow/alert3.wav", 82, 118, 0.9)
                return true
            else
                local dmg = DamageInfo()
                dmg:SetDamage(15)
                dmg:SetDamageType(DMG_SLASH)
                dmg:SetAttacker(self)
                dmg:SetInflictor(self)
                target:TakeDamageInfo(dmg)
                target:SetVelocity(self:GetForward() * 250 + Vector(0, 0, 145))
                self:EmitSound("npc/fast_zombie/claw_strike2.wav", 78, 138, 0.85)
            end
        end

        if elapsed >= 0.72 then
            self:EnterState(ST_SOAR)
            self.StrafeDir = -self.StrafeDir -- Instant 180-degree hairpin reversal!
            self.NextDiveAt = now + math.Rand(1.4, 2.2)
        end
        return true
    end

    -- Agile high-speed aerial strafing & hairpin reversals!
    if now >= self.NextTurnAt then
        self.StrafeDir = -self.StrafeDir
        self.NextTurnAt = now + math.Rand(1.4, 2.6)
    end
    local dirFlat = (flatDist > 1) and (flat / flatDist) or self:GetForward()
    local side = Vector(-dirFlat.y, dirFlat.x, 0) * self.StrafeDir
    local approach = (flatDist > 260) and 285 or ((flatDist < 140) and -120 or 45)
    local desiredXY = pos + (dirFlat * approach + side * 215) * dt
    local gz = TBMG_ECHIDNA.GetGroundZ(self, desiredXY)
    local wantZ = math.max(gz + 82, tPos.z + 78 + math.sin(now * 3.8) * 16)
    local nextP = Vector(desiredXY.x, desiredXY.y, Lerp(dt * 4.5, pos.z, wantZ))
    local tr = util.TraceHull({
        start = pos + Vector(0, 0, 32),
        endpos = nextP + Vector(0, 0, 32),
        mins = Vector(-20, -20, -20),
        maxs = Vector(20, 20, 20),
        filter = self,
        mask = MASK_SOLID_BRUSHONLY,
    })
    if not tr.Hit then self:SetPos(nextP) end

    if flatDist < 360 and now >= self.NextDiveAt then
        self:EnterState(ST_DIVE)
        self:EmitSound("npc/crow/alert2.wav", 80, 118, 0.85)
    end
    return true
end
