AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- ============================================================================
-- OUROBOROS (ent_tbmg_ouroboros) — Final Boss (Echidna Wars DX)
--   • Sculpted ~142u tall Lamia Queen with ombré pink-lavender-blonde hair,
--     fiery orange eyes, leafy jeweled crown, SFW amethyst queen bodice,
--     infinity-marked purple serpent tail, articulated tail-end maw, and
--     glowing violet Magic Serpent Staff (models/tbmg/echidna/ouroboros.mdl)!
--   • Arcane Crescent Bolt Volley, Secondary Tail-Maw Lunge & Coil Bind,
--     and Rage Pattern (Arcane Shield + Arena-Wide Purple Meteor Barrage at
--     66% HP and 33% HP)!
-- ============================================================================

local MODEL = "models/tbmg/echidna/ouroboros.mdl"
local MAX_HP = 1800

local OSTATE_SLITHER      = 0
local OSTATE_ARCANE_SLASH = 1
local OSTATE_TAIL_LUNGE   = 2
local OSTATE_COIL_BIND    = 3
local OSTATE_RAGE_METEORS = 4
local OSTATE_DEAD         = 5

util.AddNetworkString("TBMG_OuroMeteorWarn")
util.AddNetworkString("TBMG_OuroBoltFX")

function ENT:SnapToFloor()
    local pos = self:GetPos()
    local tr = util.TraceLine({
        start  = pos + Vector(0, 0, 96),
        endpos = pos - Vector(0, 0, 512),
        filter = self,
        mask   = MASK_SOLID_BRUSHONLY,
    })
    if tr.Hit then self:SetPos(tr.HitPos) end
end

function ENT:Initialize()
    util.PrecacheModel(MODEL)
    self:SetModel(MODEL)
    self:PhysicsInitBox(Vector(-58, -42, 0), Vector(36, 46, 138))
    self:SetSolid(SOLID_BBOX)
    self:SetMoveType(MOVETYPE_NONE)
    self:SetCollisionBounds(Vector(-58, -42, 0), Vector(36, 46, 138))
    self:SetCollisionGroup(COLLISION_GROUP_NPC)

    self:SetMaxHealth(MAX_HP)
    self:SetHealth(MAX_HP)
    self:SetBossMaxHealth(MAX_HP)
    self:SetBossHealth(MAX_HP)
    self:SetRageStage(0)
    self:SetOuroState(OSTATE_SLITHER)
    self:SetStateStart(CurTime())
    self:SetShieldActive(false)
    self:SetStruggleCount(0)
    self:SetStruggleNeeded(11)

    self.IsDead = false
    self.NextActionAt = CurTime() + 1.3
    self.NextMeteorAt = 0
    self.MeteorsLeft = 0
    self.NextBindTick = 0
    self.DidAttackHit = false
    self.ActiveBolts = {}
    self:SnapToFloor()
end

function ENT:EnterState(st)
    self:SetOuroState(st)
    self:SetStateStart(CurTime())
    self.DidAttackHit = false
end

function ENT:TriggerRage(stage)
    self:SetRageStage(stage)
    self:ReleaseTrappedVictim(false, true)
    self:SetShieldActive(true)
    self:EnterState(OSTATE_RAGE_METEORS)
    self.MeteorsLeft = (stage >= 2) and 11 or 8
    self.NextMeteorAt = CurTime() + 0.65
    self:EmitSound("ambient/levels/citadel/portal_beam_shoot5.wav", 98, 92, 1.0)
    self:EmitSound("npc/stalker/go_alert2a.wav", 92, 128, 0.9)
    util.ScreenShake(self:GetPos(), 9, 5, 1.4, 1200)
end

function ENT:OnTakeDamage(dmginfo)
    if self.IsDead then return end
    local dmg = dmginfo:GetDamage()
    if dmg <= 0 then return end

    -- Arcane Shield during Rage Meteor Barrage cuts incoming damage by 70%!
    if self:GetShieldActive() then
        dmg = dmg * 0.30
        self:EmitSound("weapons/physcannon/energy_bounce" .. math.random(1, 2) .. ".wav", 80, 120, 0.7)
    else
        self:SetFlinchEnd(CurTime() + 0.14)
        self:EmitSound("npc/ichthyosaur/snap.wav", 78, math.random(125, 145), 0.55)
    end

    self:SetHealth(math.max(0, self:Health() - dmg))
    self:SetBossHealth(self:Health())

    local r = self:GetRageStage()
    if r == 0 and self:Health() <= MAX_HP * 0.66 and self:Health() > 0 then
        self:TriggerRage(1)
        return
    elseif r == 1 and self:Health() <= MAX_HP * 0.33 and self:Health() > 0 then
        self:TriggerRage(2)
        return
    end

    if self:Health() <= 0 then
        self:Die(dmginfo)
    end
end

function ENT:BindVictim(ent)
    if not IsValid(ent) or not ent:IsPlayer() then return end
    self:SetTrappedVictim(ent)
    self:SetStruggleCount(0)
    self:SetStruggleNeeded(11)
    ent:SetNWBool("TBMG_EchidnaTrapped", true)
    ent:SetNWEntity("TBMG_EchidnaCaptor", self)
    ent:SetNWString("TBMG_EchidnaTrapLabel", "OUROBOROS — BOUND IN SERPENT COILS!")
    ent:SetNoDraw(true)
    ent:DrawViewModel(false)
    ent:SetMoveType(MOVETYPE_NONE)
    ent:SetPos(self:GetPos() + self:GetForward() * 34 + Vector(0, 0, 56))
    self.NextBindTick = CurTime() + 0.70
    self:EnterState(OSTATE_COIL_BIND)
    self:EmitSound("npc/barnacle/barnacle_tongue_pull2.wav", 90, 92, 1.0)
end

function ENT:OnVictimStruggle(ply, key)
    if self:GetOuroState() ~= OSTATE_COIL_BIND then return end
    if ply ~= self:GetTrappedVictim() then return end
    local c = self:GetStruggleCount() + 1
    self:SetStruggleCount(c)
    self:SetFlinchEnd(CurTime() + 0.12)
    self:EmitSound("physics/flesh/flesh_squishy_impact_hard" .. math.random(1, 4) .. ".wav", 82, 108, 0.9)
    if c >= self:GetStruggleNeeded() then
        self:ReleaseTrappedVictim(true, false)
    end
end

function ENT:ReleaseTrappedVictim(escaped, silent)
    local vic = self:GetTrappedVictim()
    self:SetTrappedVictim(NULL)
    if IsValid(vic) and vic:IsPlayer() then
        TBMG_ECHIDNA.ClearPlayerTrap(vic)
        if vic:Alive() then
            local ejectPos = self:GetPos() + self:GetForward() * 112 + Vector(0, 0, 36)
            local tr = util.TraceHull({
                start  = self:GetPos() + Vector(0, 0, 68),
                endpos = ejectPos,
                mins   = Vector(-16, -16, 0),
                maxs   = Vector(16, 16, 72),
                filter = { self, vic },
                mask   = MASK_SOLID_BRUSHONLY,
            })
            vic:SetPos(tr.HitPos)
            vic:SetVelocity(self:GetForward() * 340 + Vector(0, 0, 210))
            vic._tbmgEchidnaEscapeImmunity = CurTime() + 4.0
        end
    end
    if not silent and not self.IsDead then
        self:EnterState(OSTATE_SLITHER)
        self.NextActionAt = CurTime() + 1.3
    end
end

function ENT:FireArcaneVolley(target)
    if not IsValid(target) then return end
    local orbPos = self:GetPos() + self:GetForward() * 32 + self:GetRight() * -18 + Vector(0, 0, 114)
    local baseDir = (target:GetPos() + Vector(0, 0, 42) - orbPos):GetNormalized()
    local baseAng = baseDir:Angle()
    self:EmitSound("weapons/physcannon/energy_sing_flyby1.wav", 90, 115, 0.95)

    local spread = (self:GetRageStage() >= 1) and { -14, 0, 14 } or { -9, 9 }
    for _, yOff in ipairs(spread) do
        local dir = Angle(baseAng.p, baseAng.y + yOff, 0):Forward()
        self.ActiveBolts[#self.ActiveBolts + 1] = {
            pos = orbPos,
            vel = dir * 740,
            dieAt = CurTime() + 2.6,
        }
        net.Start("TBMG_OuroBoltFX")
        net.WriteVector(orbPos)
        net.WriteVector(dir * 740)
        net.Broadcast()
    end
end

function ENT:SpawnArcaneMeteor(target)
    local anchor = IsValid(target) and target:GetPos() or self:GetPos()
    local r = math.Rand(40, 340)
    local ang = math.Rand(0, math.pi * 2)
    local raw = anchor + Vector(math.cos(ang) * r, math.sin(ang) * r, 0)
    local tr = util.TraceLine({
        start  = raw + Vector(0, 0, 320),
        endpos = raw - Vector(0, 0, 480),
        filter = self,
        mask   = MASK_SOLID_BRUSHONLY,
    })
    local hitPos = tr.Hit and tr.HitPos or raw

    net.Start("TBMG_OuroMeteorWarn")
    net.WriteVector(hitPos)
    net.Broadcast()

    local boss = self
    timer.Simple(0.95, function()
        if not IsValid(boss) or boss.IsDead then return end
        sound.Play("ambient/explosions/explode_4.wav", hitPos, 92, math.random(108, 128), 0.9)
        util.ScreenShake(hitPos, 8, 5, 0.55, 650)
        local ef = EffectData()
        ef:SetOrigin(hitPos + Vector(0, 0, 12))
        ef:SetScale(3.4)
        util.Effect("cball_explode", ef, true, true)

        for _, ent in ipairs(ents.FindInSphere(hitPos + Vector(0, 0, 24), 130)) do
            if IsValid(ent) and ent ~= boss and (ent:IsPlayer() or ent:IsNPC() or ent:IsNextBot()) then
                local cls = ent:GetClass()
                if cls ~= "ent_tbmg_ouroboros" then
                    local dmg = DamageInfo()
                    dmg:SetDamage(26)
                    dmg:SetDamageType(DMG_ENERGYBEAM)
                    dmg:SetAttacker(boss)
                    dmg:SetInflictor(boss)
                    ent:TakeDamageInfo(dmg)
                    local push = (ent:GetPos() - hitPos)
                    push.z = 0
                    if push:LengthSqr() < 1 then push = Vector(1, 0, 0) end
                    ent:SetVelocity(push:GetNormalized() * 260 + Vector(0, 0, 190))
                end
            end
        end
    end)
end

function ENT:TickBolts(dt)
    local now = CurTime()
    local keep = {}
    for _, b in ipairs(self.ActiveBolts) do
        if now < b.dieAt then
            local nextP = b.pos + b.vel * dt
            local tr = util.TraceHull({
                start  = b.pos,
                endpos = nextP,
                mins   = Vector(-10, -10, -10),
                maxs   = Vector(10, 10, 10),
                filter = self,
            })
            if tr.Hit then
                local ent = tr.Entity
                if IsValid(ent) and (ent:IsPlayer() or ent:IsNPC() or ent:IsNextBot()) and ent:GetClass() ~= "ent_tbmg_ouroboros" then
                    local dmg = DamageInfo()
                    dmg:SetDamage(18)
                    dmg:SetDamageType(DMG_ENERGYBEAM)
                    dmg:SetAttacker(self)
                    dmg:SetInflictor(self)
                    dmg:SetDamagePosition(tr.HitPos)
                    ent:TakeDamageInfo(dmg)
                end
                local ef = EffectData()
                ef:SetOrigin(tr.HitPos)
                util.Effect("cball_bounce", ef, true, true)
            else
                b.pos = nextP
                keep[#keep + 1] = b
            end
        end
    end
    self.ActiveBolts = keep
end

function ENT:Die(dmginfo)
    if self.IsDead then return end
    self.IsDead = true
    self:SetShieldActive(false)
    self:ReleaseTrappedVictim(false, true)
    self:SetBossHealth(0)
    self:EnterState(OSTATE_DEAD)
    self:SetSolid(SOLID_NONE)
    self:EmitSound("ambient/levels/citadel/portal_beam_shoot6.wav", 98, 72, 1.0)
    util.ScreenShake(self:GetPos(), 12, 6, 1.8, 1300)
    SafeRemoveEntityDelayed(self, 5.5)
end

function ENT:OnRemove()
    self:ReleaseTrappedVictim(false, true)
end

function ENT:Think()
    local now = CurTime()
    local dt = 0.05
    self:NextThink(now + dt)

    self:TickBolts(dt)
    if self.IsDead then return true end

    local state = self:GetOuroState()
    local elapsed = now - self:GetStateStart()

    if state == OSTATE_COIL_BIND then
        local vic = self:GetTrappedVictim()
        if not IsValid(vic) or not vic:Alive() then
            self:ReleaseTrappedVictim(false, false)
            return true
        end
        vic:SetPos(self:GetPos() + self:GetForward() * 34 + Vector(0, 0, 56))
        if now >= self.NextBindTick then
            self.NextBindTick = now + 0.72
            self:EmitSound("npc/barnacle/barnacle_crunch3.wav", 84, 102, 0.85)
            local dmg = DamageInfo()
            dmg:SetDamage(9)
            dmg:SetDamageType(DMG_CRUSH)
            dmg:SetAttacker(self)
            dmg:SetInflictor(self)
            vic:TakeDamageInfo(dmg)
        end
        return true
    end

    local target, dist = TBMG_ECHIDNA.FindNearestTarget(self, 2000, true)

    if IsValid(target) then
        local flat = target:GetPos() - self:GetPos()
        flat.z = 0
        if flat:LengthSqr() > 4 then
            local newY = math.ApproachAngle(self:GetAngles().y, flat:Angle().y, 175 * dt)
            self:SetAngles(Angle(0, newY, 0))
        end
    end

    if state == OSTATE_RAGE_METEORS then
        if self.MeteorsLeft > 0 and now >= self.NextMeteorAt then
            self.MeteorsLeft = self.MeteorsLeft - 1
            self.NextMeteorAt = now + 0.42
            self:SpawnArcaneMeteor(target)
        end
        if self.MeteorsLeft <= 0 and elapsed >= 4.6 then
            self:SetShieldActive(false)
            self:EnterState(OSTATE_SLITHER)
            self.NextActionAt = now + 1.4
        end
        return true
    end

    if state == OSTATE_ARCANE_SLASH then
        if elapsed >= 0.35 and not self.DidAttackHit then
            self.DidAttackHit = true
            self:FireArcaneVolley(target)
        end
        if elapsed >= 0.95 then
            self:EnterState(OSTATE_SLITHER)
            self.NextActionAt = now + 1.25
        end
        return true
    end

    if state == OSTATE_TAIL_LUNGE then
        if elapsed >= 0.22 and elapsed <= 0.48 and not self.DidAttackHit then
            local hitPos = self:GetPos() + self:GetForward() * 115 + Vector(0, 0, 52)
            for _, ent in ipairs(ents.FindInSphere(hitPos, 92)) do
                if IsValid(ent) and ent ~= self and (ent:IsPlayer() or ent:IsNPC() or ent:IsNextBot()) then
                    if ent:GetClass() ~= "ent_tbmg_ouroboros" then
                        self.DidAttackHit = true
                        if ent:IsPlayer() and TBMG_ECHIDNA.CanGrabEntity(ent) and TBMG_ECHIDNA.IsEatingAllowed() and math.random() < 0.50 then
                            self:BindVictim(ent)
                            return true
                        else
                            local dmg = DamageInfo()
                            dmg:SetDamage(28)
                            dmg:SetDamageType(DMG_SLASH)
                            dmg:SetAttacker(self)
                            dmg:SetInflictor(self)
                            ent:TakeDamageInfo(dmg)
                            ent:SetVelocity(self:GetForward() * 340 + Vector(0, 0, 210))
                            self:EmitSound("npc/fast_zombie/claw_strike3.wav", 90, 92, 1.0)
                        end
                        break
                    end
                end
            end
        end
        if elapsed >= 0.85 then
            self:EnterState(OSTATE_SLITHER)
            self.NextActionAt = now + 1.2
        end
        return true
    end

    -- SLITHER pursuit & attack selection
    if IsValid(target) then
        local pos = self:GetPos()
        local flat = target:GetPos() - pos
        flat.z = 0
        local fd = flat:Length()
        if fd > 145 then
            local speed = (self:GetRageStage() >= 1) and 175 or 135
            local step = flat:GetNormalized() * (speed * dt)
            local nextP = pos + step
            local trWall = util.TraceHull({
                start  = pos + Vector(0, 0, 48),
                endpos = nextP + Vector(0, 0, 48),
                mins   = Vector(-28, -28, -28),
                maxs   = Vector(28, 28, 28),
                filter = self,
                mask   = MASK_SOLID_BRUSHONLY,
            })
            if not trWall.Hit then
                local trG = util.TraceLine({
                    start  = nextP + Vector(0, 0, 80),
                    endpos = nextP - Vector(0, 0, 180),
                    filter = self,
                    mask   = MASK_SOLID_BRUSHONLY,
                })
                if trG.Hit then
                    self:SetPos(trG.HitPos)
                end
            end
        end

        if now >= self.NextActionAt then
            if fd <= 205 then
                self:EnterState(OSTATE_TAIL_LUNGE)
                self:EmitSound("npc/ichthyosaur/attack_growl1.wav", 88, 125, 0.9)
            elseif fd <= 1250 then
                self:EnterState(OSTATE_ARCANE_SLASH)
            end
        end
    end

    return true
end
