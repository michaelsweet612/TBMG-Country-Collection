AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- ============================================================================
-- QUEEN HARPY (ent_tbmg_queen_harpy) — Elite Aerial Commander (Echidna Wars DX)
--   • Rises high skyward out of melee reach (`HoverHeight ~ 165`)
--   • Throws 3-feather shootable/destructible Razor Dagger Feather volleys (`ProjKind = 3`)!
--   • Double-Swoop Talon Rush: chains up to 2 consecutive dives when target stays in range!
-- ============================================================================

local MODEL = "models/tbmg/echidna/queen_harpy.mdl"
local ST_SOAR, ST_FEATHER, ST_DIVE, ST_LIFT, ST_DEAD = 0, 1, 2, 3, 4

function ENT:Initialize()
    util.PrecacheModel(MODEL)
    self:SetModel(MODEL)
    self:PhysicsInitBox(Vector(-32, -36, 4), Vector(32, 36, 86))
    self:SetSolid(SOLID_BBOX)
    self:SetMoveType(MOVETYPE_NONE)
    self:SetCollisionBounds(Vector(-32, -36, 4), Vector(32, 36, 86))
    self:SetCollisionGroup(COLLISION_GROUP_NPC)

    self:SetMaxHealth(360)
    self:SetHealth(360)
    self:SetMobState(ST_SOAR)
    self:SetStateStart(CurTime())
    self:SetStruggleNeeded(9)
    self.IsDead = false
    self.HoverHeight = 162
    self.StrafeDir = (math.random(0, 1) == 0) and 1 or -1
    self.NextActionAt = CurTime() + 1.0
    self.DivesRemaining = 0
    self.NextTickAt = 0
end

function ENT:EnterState(st)
    self:SetMobState(st)
    self:SetStateStart(CurTime())
    self.DidAction = false
end

function ENT:OnTakeDamage(dmginfo)
    if self.IsDead then return end
    local dmg = dmginfo:GetDamage()
    if dmg <= 0 then return end
    self:SetHealth(self:Health() - dmg)
    self:SetFlinchEnd(CurTime() + 0.14)
    self:EmitSound("npc/crow/pain2.wav", 82, math.random(84, 98), 0.9)
    if self:Health() <= 0 then self:Die(dmginfo) end
end

function ENT:OnVictimStruggle(ply)
    if self:GetMobState() ~= ST_LIFT or ply ~= self:GetTrappedVictim() then return end
    local c = self:GetStruggleCount() + 1
    self:SetStruggleCount(c)
    self:EmitSound("npc/crow/alert3.wav", 80, 96, 0.85)
    if c >= self:GetStruggleNeeded() then
        self:ReleaseTrappedVictim(true, false)
    end
end

function ENT:ReleaseTrappedVictim(escaped, silent)
    TBMG_ECHIDNA.ReleaseMobTrap(self, escaped, { pushFwd = 260, pushUp = 150, ejectDist = 66 })
    if not silent and not self.IsDead then
        self:EnterState(ST_SOAR)
        self.NextActionAt = CurTime() + 1.6
    end
end

function ENT:Die(dmginfo)
    if self.IsDead then return end
    self.IsDead = true
    self:ReleaseTrappedVictim(false, true)
    self:EnterState(ST_DEAD)
    self:SetSolid(SOLID_NONE)
    self:EmitSound("npc/crow/die2.wav", 88, 86, 0.95)
    SafeRemoveEntityDelayed(self, 2.8)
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

    if state == ST_LIFT then
        local vic = self:GetTrappedVictim()
        if not IsValid(vic) or not vic:Alive() then
            self:ReleaseTrappedVictim(false, false)
            return true
        end
        local gz = TBMG_ECHIDNA.GetGroundZ(self, pos)
        local climbPos = pos + self:GetForward() * (155 * dt) + Vector(0, 0, (pos.z < gz + 220) and (110 * dt) or 0)
        local tr = util.TraceHull({
            start = pos + Vector(0, 0, 44),
            endpos = climbPos + Vector(0, 0, 44),
            mins = Vector(-24, -24, -24),
            maxs = Vector(24, 24, 28),
            filter = { self, vic },
            mask = MASK_SOLID_BRUSHONLY,
        })
        if not tr.Hit then self:SetPos(climbPos) end
        vic:SetPos(self:GetPos() + Vector(0, 0, -26))
        if now >= self.NextTickAt then
            self.NextTickAt = now + 0.78
            local dmg = DamageInfo()
            dmg:SetDamage(9)
            dmg:SetDamageType(DMG_SLASH)
            dmg:SetAttacker(self)
            dmg:SetInflictor(self)
            vic:TakeDamageInfo(dmg)
            self:EmitSound("npc/fast_zombie/claw_strike3.wav", 78, 128, 0.85)
        end
        if elapsed >= 4.8 then self:ReleaseTrappedVictim(false, false) end
        return true
    end

    local target = TBMG_ECHIDNA.FindNearestTarget(self, 1850, true)
    if not IsValid(target) then
        local gz = TBMG_ECHIDNA.GetGroundZ(self, pos)
        self:SetPos(Vector(pos.x, pos.y, Lerp(dt * 3, pos.z, gz + self.HoverHeight + math.sin(now * 2.4) * 14)))
        return true
    end

    local tPos = target:GetPos() + Vector(0, 0, 46)
    local toT = tPos - pos
    local flat = Vector(toT.x, toT.y, 0)
    local flatDist = flat:Length()
    if flatDist > 2 then
        self:SetAngles(Angle(0, math.ApproachAngle(self:GetAngles().y, flat:Angle().y, 380 * dt), 0))
    end

    -- Shootable / Destructible Razor Dagger Feather Volley! (100% wiki accurate!)
    if state == ST_FEATHER then
        if elapsed >= 0.36 and not self.DidAction then
            self.DidAction = true
            local origin = pos + self:GetForward() * 28 + Vector(0, 0, 48)
            local baseAng = (tPos - origin):Angle()
            self:EmitSound("weapons/iceaxe/iceaxe_swing1.wav", 86, 138, 0.95)
            for _, yOff in ipairs({ -14, 0, 14 }) do
                local dir = Angle(baseAng.p, baseAng.y + yOff, 0):Forward()
                TBMG_ECHIDNA.FireProjectile(self, 3, origin, dir * 560)
            end
        end
        if elapsed >= 0.92 then
            self:EnterState(ST_SOAR)
            self.NextActionAt = now + math.Rand(1.4, 2.2)
        end
        return true
    end

    -- Double-Swoop Talon Rush (chains up to 2 dives in a row if target remains in range!)
    if state == ST_DIVE then
        local dir = toT:GetNormalized()
        local nextP = pos + dir * (610 * dt)
        local tr = util.TraceHull({
            start = pos + Vector(0, 0, 40),
            endpos = nextP + Vector(0, 0, 40),
            mins = Vector(-22, -22, -22),
            maxs = Vector(22, 22, 22),
            filter = self,
            mask = MASK_SOLID_BRUSHONLY,
        })
        if not tr.Hit then self:SetPos(nextP) end

        if not self.DidAction and self:GetPos():Distance(tPos) < 82 then
            self.DidAction = true
            if target:IsPlayer() and math.random() < 0.44
                and TBMG_ECHIDNA.BeginMobTrap(self, target, "QUEEN HARPY — ROYAL TALON CAPTURE!", 9, Vector(0, 0, -26))
            then
                self.NextTickAt = now + 0.7
                self:EnterState(ST_LIFT)
                self:EmitSound("npc/crow/alert3.wav", 86, 94, 0.95)
                return true
            else
                local dmg = DamageInfo()
                dmg:SetDamage(22)
                dmg:SetDamageType(DMG_SLASH)
                dmg:SetAttacker(self)
                dmg:SetInflictor(self)
                target:TakeDamageInfo(dmg)
                target:SetVelocity(self:GetForward() * 320 + Vector(0, 0, 175))
                self:EmitSound("npc/fast_zombie/claw_strike3.wav", 84, 118, 0.95)
            end
        end

        if elapsed >= 0.68 then
            if self.DivesRemaining > 0 and flatDist < 420 then
                -- Second consecutive swoop rush!
                self.DivesRemaining = self.DivesRemaining - 1
                self:EnterState(ST_DIVE)
                self:EmitSound("npc/crow/alert2.wav", 84, 92, 0.9)
            else
                self:EnterState(ST_SOAR)
                self.StrafeDir = -self.StrafeDir
                self.NextActionAt = now + math.Rand(1.5, 2.3)
            end
        end
        return true
    end

    -- High-altitude regal soaring out of melee range
    local dirFlat = (flatDist > 1) and (flat / flatDist) or self:GetForward()
    local side = Vector(-dirFlat.y, dirFlat.x, 0) * self.StrafeDir
    local approach = (flatDist > 340) and 275 or ((flatDist < 190) and -140 or 35)
    local desiredXY = pos + (dirFlat * approach + side * 225) * dt
    local gz = TBMG_ECHIDNA.GetGroundZ(self, desiredXY)
    local wantZ = math.max(gz + 135, tPos.z + 115 + math.sin(now * 3.0) * 18)
    local nextP = Vector(desiredXY.x, desiredXY.y, Lerp(dt * 4.2, pos.z, wantZ))
    local tr = util.TraceHull({
        start = pos + Vector(0, 0, 44),
        endpos = nextP + Vector(0, 0, 44),
        mins = Vector(-24, -24, -24),
        maxs = Vector(24, 24, 24),
        filter = self,
        mask = MASK_SOLID_BRUSHONLY,
    })
    if not tr.Hit then self:SetPos(nextP) end

    if now >= self.NextActionAt then
        if flatDist < 380 and math.random() < 0.46 then
            self.DivesRemaining = 1 -- 2 consecutive swoops total!
            self:EnterState(ST_DIVE)
            self:EmitSound("npc/crow/alert3.wav", 86, 92, 0.95)
        elseif flatDist < 950 then
            self:EnterState(ST_FEATHER)
        end
    end
    return true
end
