AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- ============================================================================
-- LIZARDMAN (ent_tbmg_lizardman) — Shield & Axe Reptile Warrior (Echidna Wars DX)
--   • Destructible round wood/bronze Shield (160 Shield HP) blocks 85% of
--     frontal attacks until shattered! Backstabs bypass the shield completely!
--   • Once Shield shatters (`ShieldBroken`), Lizardman becomes noticeably faster
--     and performs agile Bounding Leaps more frequently (exact wiki behavior!)
--   • Attacks: Interruptible Axe Swing, Shoulder Tackle, Bounding Leap, Super-Armor Grab
-- ============================================================================

local MODEL = "models/tbmg/echidna/lizardman.mdl"
local ST_MARCH, ST_WINDUP, ST_SWING, ST_TACKLE, ST_LEAP, ST_HOLD, ST_STAGGER, ST_DEAD = 0, 1, 2, 3, 4, 5, 6, 7

function ENT:SnapToFloor()
    local gz, hit = TBMG_ECHIDNA.GetGroundZ(self, self:GetPos(), 110, 480)
    if hit then self:SetPos(Vector(self:GetPos().x, self:GetPos().y, gz)) end
end

function ENT:Initialize()
    util.PrecacheModel(MODEL)
    self:SetModel(MODEL)
    self:PhysicsInitBox(Vector(-24, -24, 0), Vector(26, 24, 78))
    self:SetSolid(SOLID_BBOX)
    self:SetMoveType(MOVETYPE_NONE)
    self:SetCollisionBounds(Vector(-24, -24, 0), Vector(26, 24, 78))
    self:SetCollisionGroup(COLLISION_GROUP_NPC)

    self:SetMaxHealth(250)
    self:SetHealth(250)
    self:SetShieldBroken(false)
    self.ShieldHP = 160
    self:SetMobState(ST_MARCH)
    self:SetStateStart(CurTime())
    self:SetStruggleNeeded(8)
    self.IsDead = false
    self.NextActionAt = CurTime() + 0.9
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

    local st = self:GetMobState()
    local atk = dmginfo:GetAttacker()

    -- Authentic Wiki Shield Block: blocks frontal damage until Shield HP breaks! Backstabs bypass!
    if not self:GetShieldBroken() and st ~= ST_SWING and st ~= ST_STAGGER and IsValid(atk) then
        local toAtk = (atk:GetPos() - self:GetPos())
        toAtk.z = 0
        if toAtk:LengthSqr() > 4 and toAtk:GetNormalized():Dot(self:GetForward()) > 0.25 then
            self.ShieldHP = self.ShieldHP - dmg
            local ef = EffectData()
            ef:SetOrigin(self:GetPos() + self:GetForward() * 24 + self:GetRight() * -16 + Vector(0, 0, 48))
            ef:SetScale(1.4)
            util.Effect("Sparks", ef, true, true)
            if self.ShieldHP <= 0 then
                self:SetShieldBroken(true)
                self:EmitSound("physics/wood/wood_crate_break3.wav", 88, 95, 1.0)
                self:EmitSound("physics/metal/metal_box_break1.wav", 84, 110, 0.9)
                self:EnterState(ST_STAGGER)
            else
                self:EmitSound("physics/metal/metal_solid_impact_bullet" .. math.random(1, 4) .. ".wav", 80, 105, 0.9)
                dmg = dmg * 0.15
            end
        end
    end

    self:SetHealth(self:Health() - dmg)
    self:SetFlinchEnd(CurTime() + 0.12)
    self:EmitSound("npc/antlion_guard/antlion_guard_pain1.wav", 76, math.random(118, 138), 0.7)

    -- Wiki rule: Axe Windup can be interrupted by strong hits (unlike Super-Armor Tackle/Grab!)
    if st == ST_WINDUP and dmg >= 18 then
        self:EnterState(ST_STAGGER)
    end

    if self:Health() <= 0 then self:Die(dmginfo) end
end

function ENT:OnVictimStruggle(ply)
    if self:GetMobState() ~= ST_HOLD or ply ~= self:GetTrappedVictim() then return end
    local c = self:GetStruggleCount() + 1
    self:SetStruggleCount(c)
    self:EmitSound("physics/flesh/flesh_impact_hard" .. math.random(1, 4) .. ".wav", 80, 105, 0.85)
    if c >= self:GetStruggleNeeded() then
        self:ReleaseTrappedVictim(true, false)
    end
end

function ENT:ReleaseTrappedVictim(escaped, silent)
    TBMG_ECHIDNA.ReleaseMobTrap(self, escaped, { pushFwd = 290, pushUp = 195, ejectDist = 80 })
    if not silent and not self.IsDead then
        self:EnterState(ST_MARCH)
        self.NextActionAt = CurTime() + 1.25
    end
end

function ENT:Die(dmginfo)
    if self.IsDead then return end
    self.IsDead = true
    self:ReleaseTrappedVictim(false, true)
    self:EnterState(ST_DEAD)
    self:SetSolid(SOLID_NONE)
    self:EmitSound("npc/antlion_guard/antlion_guard_die2.wav", 84, 122, 0.9)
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

    if state == ST_HOLD then
        local vic = self:GetTrappedVictim()
        if not IsValid(vic) or not vic:Alive() then
            self:ReleaseTrappedVictim(false, false)
            return true
        end
        vic:SetPos(pos + self:GetForward() * 24 + Vector(0, 0, 40))
        if now >= self.NextTickAt then
            self.NextTickAt = now + 0.78
            local dmg = DamageInfo()
            dmg:SetDamage(9)
            dmg:SetDamageType(DMG_CRUSH)
            dmg:SetAttacker(self)
            dmg:SetInflictor(self)
            vic:TakeDamageInfo(dmg)
            self:EmitSound("npc/fast_zombie/claw_strike2.wav", 80, 102, 0.85)
        end
        return true
    end

    if state == ST_STAGGER then
        if elapsed >= 0.55 then
            self:EnterState(ST_MARCH)
            self.NextActionAt = now + 0.6
        end
        return true
    end

    local target, dist = TBMG_ECHIDNA.FindNearestTarget(self, 1550, true)
    if IsValid(target) and state ~= ST_LEAP then
        local flat = target:GetPos() - pos
        flat.z = 0
        if flat:LengthSqr() > 4 then
            self:SetAngles(Angle(0, math.ApproachAngle(self:GetAngles().y, flat:Angle().y, 240 * dt), 0))
        end
    end

    if state == ST_WINDUP then
        if elapsed >= 0.44 then
            self:EnterState(ST_SWING)
            self:EmitSound("weapons/iceaxe/iceaxe_swing1.wav", 84, 88, 0.95)
        end
        return true
    end

    if state == ST_SWING then
        if elapsed >= 0.14 and not self.DidHit then
            self.DidHit = true
            local hitPos = pos + self:GetForward() * 58 + Vector(0, 0, 44)
            for _, ent in ipairs(ents.FindInSphere(hitPos, 78)) do
                if IsValid(ent) and ent ~= self and (ent:IsPlayer() or ent:IsNPC() or ent:IsNextBot()) and not TBMG_ECHIDNA.ALL_CLASSES[ent:GetClass()] then
                    local dmg = DamageInfo()
                    dmg:SetDamage(22)
                    dmg:SetDamageType(DMG_SLASH)
                    dmg:SetAttacker(self)
                    dmg:SetInflictor(self)
                    ent:TakeDamageInfo(dmg)
                    ent:SetVelocity(self:GetForward() * 290 + Vector(0, 0, 160))
                    self:EmitSound("weapons/crowbar/crowbar_impact1.wav", 84, 96, 0.95)
                end
            end
        end
        if elapsed >= 0.52 then
            self:EnterState(ST_MARCH)
            self.NextActionAt = now + math.Rand(1.0, 1.5)
        end
        return true
    end

    -- Super-Armor Shoulder Tackle & Grab!
    if state == ST_TACKLE then
        local dir = self:GetForward()
        local nextP = pos + dir * (410 * dt)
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

        if not self.DidHit and IsValid(target) and self:GetPos():Distance(target:GetPos()) < 76 then
            self.DidHit = true
            if target:IsPlayer() and math.random() < 0.48
                and TBMG_ECHIDNA.BeginMobTrap(self, target, "LIZARDMAN — SUPER-ARMOR WARRIOR GRIP!", 8, Vector(24, 0, 40))
            then
                self.NextTickAt = now + 0.75
                self:EnterState(ST_HOLD)
                self:EmitSound("npc/antlion_guard/shove1.wav", 84, 115, 0.9)
                return true
            else
                local dmg = DamageInfo()
                dmg:SetDamage(17)
                dmg:SetDamageType(DMG_CLUB)
                dmg:SetAttacker(self)
                dmg:SetInflictor(self)
                target:TakeDamageInfo(dmg)
                target:SetVelocity(dir * 340 + Vector(0, 0, 190))
                self:EmitSound("npc/antlion_guard/shove1.wav", 84, 118, 0.9)
            end
        end
        if elapsed >= 0.56 then
            self:EnterState(ST_MARCH)
            self.NextActionAt = now + math.Rand(1.1, 1.7)
        end
        return true
    end

    -- Agile Bounding Leap (used frequently once shield breaks!)
    if state == ST_LEAP then
        local dur = 0.65
        local frac = math.Clamp(elapsed / dur, 0, 1)
        local cur = LerpVector(frac, self.LeapStart or pos, self.LeapEnd or pos) + Vector(0, 0, math.sin(frac * math.pi) * 105)
        self:SetPos(cur)
        if frac >= 1.0 then
            self:SnapToFloor()
            local hitPos = self:GetPos() + self:GetForward() * 44 + Vector(0, 0, 38)
            for _, ent in ipairs(ents.FindInSphere(hitPos, 88)) do
                if IsValid(ent) and ent ~= self and (ent:IsPlayer() or ent:IsNPC() or ent:IsNextBot()) and not TBMG_ECHIDNA.ALL_CLASSES[ent:GetClass()] then
                    local dmg = DamageInfo()
                    dmg:SetDamage(20)
                    dmg:SetDamageType(DMG_SLASH)
                    dmg:SetAttacker(self)
                    dmg:SetInflictor(self)
                    ent:TakeDamageInfo(dmg)
                    ent:SetVelocity(self:GetForward() * 280 + Vector(0, 0, 180))
                end
            end
            self:EmitSound("physics/concrete/concrete_impact_hard3.wav", 82, 108, 0.9)
            self:EnterState(ST_MARCH)
            self.NextActionAt = now + 0.95
        end
        return true
    end

    if IsValid(target) then
        local flat = target:GetPos() - pos
        flat.z = 0
        local fd = flat:Length()
        -- Faster & more aggressive once Shield breaks!
        local spd = self:GetShieldBroken() and 245 or 175
        if fd > 72 then
            local nextP = pos + flat:GetNormalized() * (spd * dt)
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

        if now >= self.NextActionAt then
            if fd <= 96 then
                self:EnterState(ST_WINDUP)
                self:EmitSound("npc/antlion_guard/angry1.wav", 78, 128, 0.8)
            elseif fd <= 285 and (self:GetShieldBroken() and math.random() < 0.62 or math.random() < 0.30) then
                self.LeapStart = self:GetPos()
                local dir = flat:GetNormalized()
                local rawEnd = self.LeapStart + dir * math.min(fd, 240)
                local trW = util.TraceHull({
                    start = self.LeapStart + Vector(0, 0, 44),
                    endpos = rawEnd + Vector(0, 0, 44),
                    mins = Vector(-20, -20, -30),
                    maxs = Vector(20, 20, 30),
                    filter = self,
                    mask = MASK_SOLID_BRUSHONLY,
                })
                local endXY = trW.Hit and (trW.HitPos - dir * 24) or rawEnd
                local gz = TBMG_ECHIDNA.GetGroundZ(self, endXY, 100, 260)
                self.LeapEnd = Vector(endXY.x, endXY.y, gz)
                self:EnterState(ST_LEAP)
                self:EmitSound("npc/fast_zombie/leap1.wav", 82, 105, 0.85)
            elseif fd <= 240 then
                self:EnterState(ST_TACKLE)
                self:EmitSound("npc/antlion_guard/angry2.wav", 80, 124, 0.85)
            end
        end
    end
    return true
end
