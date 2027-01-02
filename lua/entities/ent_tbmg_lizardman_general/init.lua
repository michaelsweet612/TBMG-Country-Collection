AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- ============================================================================
-- LIZARDMAN GENERAL (ent_tbmg_lizardman_general) — Crimson "Red Lizard" Warlord
--   • Reinforced Crimson & Gold War Shield (340 HP) blocks 90% frontal hits!
--   • Double-Cleave Battle-Axe Combo, War Shield Bash Shockwave,
--     High-Impact Leap Slam (165u AoE), Gore Tackle & Super-Armor Warlord Grab!
-- ============================================================================

local MODEL = "models/tbmg/echidna/lizardman_general.mdl"
local ST_MARCH, ST_COMBO, ST_BASH, ST_LEAP, ST_TACKLE, ST_HOLD, ST_STAGGER, ST_DEAD = 0, 1, 2, 3, 4, 5, 6, 7

function ENT:SnapToFloor()
    local gz, hit = TBMG_ECHIDNA.GetGroundZ(self, self:GetPos(), 120, 480)
    if hit then self:SetPos(Vector(self:GetPos().x, self:GetPos().y, gz)) end
end

function ENT:Initialize()
    util.PrecacheModel(MODEL)
    self:SetModel(MODEL)
    self:PhysicsInitBox(Vector(-32, -32, 0), Vector(34, 32, 98))
    self:SetSolid(SOLID_BBOX)
    self:SetMoveType(MOVETYPE_NONE)
    self:SetCollisionBounds(Vector(-32, -32, 0), Vector(34, 32, 98))
    self:SetCollisionGroup(COLLISION_GROUP_NPC)

    self:SetMaxHealth(520)
    self:SetHealth(520)
    self:SetShieldBroken(false)
    self.ShieldHP = 340
    self:SetMobState(ST_MARCH)
    self:SetStateStart(CurTime())
    self:SetStruggleNeeded(10)
    self.IsDead = false
    self.NextActionAt = CurTime() + 0.9
    self.NextTickAt = 0
    self:SnapToFloor()
end

function ENT:EnterState(st)
    self:SetMobState(st)
    self:SetStateStart(CurTime())
    self.HitCount = 0
    self.DidHit = false
end

function ENT:OnTakeDamage(dmginfo)
    if self.IsDead then return end
    local dmg = dmginfo:GetDamage()
    if dmg <= 0 then return end

    local st = self:GetMobState()
    local atk = dmginfo:GetAttacker()

    -- Reinforced War Shield blocks 90% of frontal hits until shattered!
    if not self:GetShieldBroken() and st ~= ST_STAGGER and IsValid(atk) then
        local toAtk = atk:GetPos() - self:GetPos()
        toAtk.z = 0
        if toAtk:LengthSqr() > 4 and toAtk:GetNormalized():Dot(self:GetForward()) > 0.22 then
            self.ShieldHP = self.ShieldHP - dmg
            local ef = EffectData()
            ef:SetOrigin(self:GetPos() + self:GetForward() * 32 + self:GetRight() * -20 + Vector(0, 0, 58))
            ef:SetScale(1.8)
            util.Effect("Sparks", ef, true, true)
            if self.ShieldHP <= 0 then
                self:SetShieldBroken(true)
                self:EmitSound("physics/metal/metal_box_break2.wav", 92, 85, 1.0)
                util.ScreenShake(self:GetPos(), 6, 4, 0.5, 500)
                self:EnterState(ST_STAGGER)
            else
                self:EmitSound("physics/metal/metal_solid_impact_bullet" .. math.random(1, 4) .. ".wav", 84, 88, 0.95)
                dmg = dmg * 0.10
            end
        end
    end

    self:SetHealth(self:Health() - dmg)
    self:SetFlinchEnd(CurTime() + 0.12)
    self:EmitSound("npc/antlion_guard/antlion_guard_pain2.wav", 82, math.random(84, 98), 0.8)
    if self:Health() <= 0 then self:Die(dmginfo) end
end

function ENT:OnVictimStruggle(ply)
    if self:GetMobState() ~= ST_HOLD or ply ~= self:GetTrappedVictim() then return end
    local c = self:GetStruggleCount() + 1
    self:SetStruggleCount(c)
    self:EmitSound("physics/flesh/flesh_impact_hard" .. math.random(1, 4) .. ".wav", 82, 92, 0.9)
    if c >= self:GetStruggleNeeded() then
        self:ReleaseTrappedVictim(true, false)
    end
end

function ENT:ReleaseTrappedVictim(escaped, silent)
    TBMG_ECHIDNA.ReleaseMobTrap(self, escaped, { pushFwd = 340, pushUp = 220, ejectDist = 96 })
    if not silent and not self.IsDead then
        self:EnterState(ST_MARCH)
        self.NextActionAt = CurTime() + 1.2
    end
end

function ENT:Die(dmginfo)
    if self.IsDead then return end
    self.IsDead = true
    self:ReleaseTrappedVictim(false, true)
    self:EnterState(ST_DEAD)
    self:SetSolid(SOLID_NONE)
    self:EmitSound("npc/antlion_guard/antlion_guard_die1.wav", 92, 86, 1.0)
    util.ScreenShake(self:GetPos(), 8, 5, 0.8, 700)
    SafeRemoveEntityDelayed(self, 3.6)
end

function ENT:OnRemove()
    self:ReleaseTrappedVictim(false, true)
end

function ENT:DoAxeStrike(dmgAmt)
    local hitPos = self:GetPos() + self:GetForward() * 76 + Vector(0, 0, 54)
    self:EmitSound("weapons/iceaxe/iceaxe_swing1.wav", 88, 72, 1.0)
    for _, ent in ipairs(ents.FindInSphere(hitPos, 98)) do
        if IsValid(ent) and ent ~= self and (ent:IsPlayer() or ent:IsNPC() or ent:IsNextBot()) and not TBMG_ECHIDNA.ALL_CLASSES[ent:GetClass()] then
            local dmg = DamageInfo()
            dmg:SetDamage(dmgAmt)
            dmg:SetDamageType(DMG_SLASH)
            dmg:SetAttacker(self)
            dmg:SetInflictor(self)
            ent:TakeDamageInfo(dmg)
            ent:SetVelocity(self:GetForward() * 340 + Vector(0, 0, 185))
            self:EmitSound("weapons/crowbar/crowbar_impact2.wav", 88, 82, 1.0)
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

    if state == ST_HOLD then
        local vic = self:GetTrappedVictim()
        if not IsValid(vic) or not vic:Alive() then
            self:ReleaseTrappedVictim(false, false)
            return true
        end
        vic:SetPos(pos + self:GetForward() * 30 + Vector(0, 0, 50))
        if now >= self.NextTickAt then
            self.NextTickAt = now + 0.72
            local dmg = DamageInfo()
            dmg:SetDamage(11)
            dmg:SetDamageType(DMG_CRUSH)
            dmg:SetAttacker(self)
            dmg:SetInflictor(self)
            vic:TakeDamageInfo(dmg)
            self:EmitSound("npc/antlion_guard/shove1.wav", 84, 92, 0.9)
        end
        return true
    end

    if state == ST_STAGGER then
        if elapsed >= 0.65 then
            self:EnterState(ST_MARCH)
            self.NextActionAt = now + 0.55
        end
        return true
    end

    local target, dist = TBMG_ECHIDNA.FindNearestTarget(self, 1750, true)
    if IsValid(target) and state ~= ST_LEAP then
        local flat = target:GetPos() - pos
        flat.z = 0
        if flat:LengthSqr() > 4 then
            self:SetAngles(Angle(0, math.ApproachAngle(self:GetAngles().y, flat:Angle().y, 210 * dt), 0))
        end
    end

    -- Double-Cleave Battle-Axe Combo!
    if state == ST_COMBO then
        if elapsed >= 0.36 and self.HitCount < 1 then
            self.HitCount = 1
            self:DoAxeStrike(26)
        elseif elapsed >= 0.78 and self.HitCount < 2 then
            self.HitCount = 2
            self:DoAxeStrike(30)
        end
        if elapsed >= 1.18 then
            self:EnterState(ST_MARCH)
            self.NextActionAt = now + math.Rand(1.0, 1.5)
        end
        return true
    end

    -- War Shield Bash Shockwave!
    if state == ST_BASH then
        if elapsed >= 0.32 and not self.DidHit then
            self.DidHit = true
            local hitPos = pos + self:GetForward() * 72 + Vector(0, 0, 48)
            self:EmitSound("npc/antlion_guard/shove1.wav", 92, 84, 1.0)
            util.ScreenShake(hitPos, 8, 5, 0.55, 650)
            local ef = EffectData()
            ef:SetOrigin(hitPos)
            ef:SetScale(3.6)
            util.Effect("ThumperDust", ef, true, true)
            for _, ent in ipairs(ents.FindInSphere(hitPos, 130)) do
                if IsValid(ent) and ent ~= self and (ent:IsPlayer() or ent:IsNPC() or ent:IsNextBot()) and not TBMG_ECHIDNA.ALL_CLASSES[ent:GetClass()] then
                    local dmg = DamageInfo()
                    dmg:SetDamage(24)
                    dmg:SetDamageType(DMG_CLUB)
                    dmg:SetAttacker(self)
                    dmg:SetInflictor(self)
                    ent:TakeDamageInfo(dmg)
                    ent:SetVelocity(self:GetForward() * 440 + Vector(0, 0, 240))
                end
            end
        end
        if elapsed >= 0.78 then
            self:EnterState(ST_MARCH)
            self.NextActionAt = now + 1.25
        end
        return true
    end

    -- High-Impact Warlord Leap Slam!
    if state == ST_LEAP then
        local dur = 0.76
        local frac = math.Clamp(elapsed / dur, 0, 1)
        local cur = LerpVector(frac, self.LeapStart or pos, self.LeapEnd or pos) + Vector(0, 0, math.sin(frac * math.pi) * 145)
        self:SetPos(cur)
        if frac >= 1.0 then
            self:SnapToFloor()
            local land = self:GetPos()
            self:EmitSound("ambient/explosions/explode_4.wav", 92, 118, 0.9)
            util.ScreenShake(land, 10, 6, 0.7, 900)
            local ef = EffectData()
            ef:SetOrigin(land + Vector(0, 0, 8))
            ef:SetScale(5.2)
            util.Effect("ThumperDust", ef, true, true)
            for _, ent in ipairs(ents.FindInSphere(land + Vector(0, 0, 40), 165)) do
                if IsValid(ent) and ent ~= self and (ent:IsPlayer() or ent:IsNPC() or ent:IsNextBot()) and not TBMG_ECHIDNA.ALL_CLASSES[ent:GetClass()] then
                    local dmg = DamageInfo()
                    dmg:SetDamage(32)
                    dmg:SetDamageType(DMG_CRUSH)
                    dmg:SetAttacker(self)
                    dmg:SetInflictor(self)
                    ent:TakeDamageInfo(dmg)
                    local push = ent:GetPos() - land
                    push.z = 0
                    if push:LengthSqr() < 1 then push = self:GetForward() end
                    ent:SetVelocity(push:GetNormalized() * 410 + Vector(0, 0, 260))
                end
            end
            self:EnterState(ST_MARCH)
            self.NextActionAt = now + 1.25
        end
        return true
    end

    -- Gore Tackle & Super-Armor Warlord Grab!
    if state == ST_TACKLE then
        local dir = self:GetForward()
        local nextP = pos + dir * (445 * dt)
        local tr = util.TraceHull({
            start = pos + Vector(0, 0, 48),
            endpos = nextP + Vector(0, 0, 48),
            mins = Vector(-26, -26, -40),
            maxs = Vector(26, 26, 40),
            filter = self,
            mask = MASK_SOLID_BRUSHONLY,
        })
        if not tr.Hit then
            local gz, hitG = TBMG_ECHIDNA.GetGroundZ(self, nextP, 90, 200)
            if hitG then self:SetPos(Vector(nextP.x, nextP.y, gz)) end
        end

        if not self.DidHit and IsValid(target) and self:GetPos():Distance(target:GetPos()) < 94 then
            self.DidHit = true
            if target:IsPlayer() and math.random() < 0.52
                and TBMG_ECHIDNA.BeginMobTrap(self, target, "LIZARDMAN GENERAL — WARLORD CRUSHING GRIP!", 10, Vector(30, 0, 50))
            then
                self.NextTickAt = now + 0.68
                self:EnterState(ST_HOLD)
                self:EmitSound("npc/antlion_guard/angry2.wav", 90, 88, 1.0)
                return true
            else
                local dmg = DamageInfo()
                dmg:SetDamage(26)
                dmg:SetDamageType(DMG_CLUB)
                dmg:SetAttacker(self)
                dmg:SetInflictor(self)
                target:TakeDamageInfo(dmg)
                target:SetVelocity(dir * 420 + Vector(0, 0, 230))
                self:EmitSound("npc/antlion_guard/shove1.wav", 90, 86, 1.0)
            end
        end
        if elapsed >= 0.62 then
            self:EnterState(ST_MARCH)
            self.NextActionAt = now + 1.2
        end
        return true
    end

    if IsValid(target) then
        local flat = target:GetPos() - pos
        flat.z = 0
        local fd = flat:Length()
        local spd = self:GetShieldBroken() and 265 or 195
        if fd > 88 then
            local nextP = pos + flat:GetNormalized() * (spd * dt)
            local tr = util.TraceHull({
                start = pos + Vector(0, 0, 48),
                endpos = nextP + Vector(0, 0, 48),
                mins = Vector(-26, -26, -40),
                maxs = Vector(26, 26, 40),
                filter = self,
                mask = MASK_SOLID_BRUSHONLY,
            })
            if not tr.Hit then
                local gz, hitG = TBMG_ECHIDNA.GetGroundZ(self, nextP, 90, 200)
                if hitG then self:SetPos(Vector(nextP.x, nextP.y, gz)) end
            end
        end

        if now >= self.NextActionAt then
            if fd <= 125 then
                if not self:GetShieldBroken() and math.random() < 0.42 then
                    self:EnterState(ST_BASH)
                else
                    self:EnterState(ST_COMBO)
                    self:EmitSound("npc/antlion_guard/angry1.wav", 86, 88, 0.95)
                end
            elseif fd <= 380 and math.random() < 0.48 then
                self.LeapStart = self:GetPos()
                local dir = flat:GetNormalized()
                local rawEnd = self.LeapStart + dir * math.min(fd, 330)
                local trW = util.TraceHull({
                    start = self.LeapStart + Vector(0, 0, 56),
                    endpos = rawEnd + Vector(0, 0, 56),
                    mins = Vector(-26, -26, -40),
                    maxs = Vector(26, 26, 40),
                    filter = self,
                    mask = MASK_SOLID_BRUSHONLY,
                })
                local endXY = trW.Hit and (trW.HitPos - dir * 32) or rawEnd
                local gz = TBMG_ECHIDNA.GetGroundZ(self, endXY, 120, 280)
                self.LeapEnd = Vector(endXY.x, endXY.y, gz)
                self:EnterState(ST_LEAP)
                self:EmitSound("npc/antlion_guard/antlion_guard_charge2.wav", 90, 88, 1.0)
            elseif fd <= 310 then
                self:EnterState(ST_TACKLE)
                self:EmitSound("npc/antlion_guard/angry2.wav", 88, 86, 0.95)
            end
        end
    end
    return true
end
