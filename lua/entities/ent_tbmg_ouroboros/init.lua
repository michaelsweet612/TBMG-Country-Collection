AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- ============================================================================
-- OUROBOROS (ent_tbmg_ouroboros) — Final Boss (Echidna Wars DX)
--   • Colossal ~248u tall Lamia Queen + VERY, VERY, VERY LONG ~1,075u sweeping
--     royal-purple serpent tail covered in glowing infinity (∞) runes, rearing
--     secondary horned serpent maw, & floating Central Purple Crystal weak point
--     (models/tbmg/echidna/ouroboros.mdl)!
--   • Verified Wiki Attacks (NO minion summoning!):
--       1. Arcane Sword Throw — fires 4 glowing violet crescent projectiles!
--       2. Fierce Embrace — telegraphed close grab that players can CROUCH under!
--       3. Tracking Serpent Tail & Tail-Maw Lunge — actively tracks player below 66% HP!
--       4. Baptism of Meteorites (66% HP, 33% HP, & Final 0 HP Last Stand) —
--          Arcane Shield + shootable destructible purple meteorites dropping HP/Armor!
--       5. Central Purple Crystal Weak Point — exposed after final meteor (2x crit!)
--          and must be shattered during her Final 0 HP Last Stand to defeat her!
-- ============================================================================

local MODEL = "models/tbmg/echidna/ouroboros.mdl"
local MAX_HP = 2400
local FINAL_CRYSTAL_HP = 360

local OSTATE_SLITHER       = 0
local OSTATE_SWORD_THROW   = 1
local OSTATE_TAIL_LUNGE    = 2
local OSTATE_FIERCE_HUG    = 3
local OSTATE_COIL_BIND     = 4
local OSTATE_RAGE_METEORS  = 5
local OSTATE_CRYSTAL_VULN  = 6
local OSTATE_CRYSTAL_FINAL = 7
local OSTATE_DEAD          = 8

util.AddNetworkString("TBMG_OuroBoltFX")
util.AddNetworkString("TBMG_OuroCrystalFX")

function ENT:SnapToFloor()
    local pos = self:GetPos()
    local tr = util.TraceLine({
        start  = pos + Vector(0, 0, 120),
        endpos = pos - Vector(0, 0, 600),
        filter = self,
        mask   = MASK_SOLID_BRUSHONLY,
    })
    if tr.Hit then self:SetPos(tr.HitPos) end
end

function ENT:GetCrystalWorldPos()
    return self:GetPos() + self:GetForward() * 48 + Vector(0, 0, 78)
end

function ENT:Initialize()
    util.PrecacheModel(MODEL)
    self:SetModel(MODEL)
    self:PhysicsInitBox(Vector(-90, -76, 0), Vector(78, 86, 248))
    self:SetSolid(SOLID_BBOX)
    self:SetMoveType(MOVETYPE_NONE)
    self:SetCollisionBounds(Vector(-90, -76, 0), Vector(78, 86, 248))
    self:SetCollisionGroup(COLLISION_GROUP_NPC)

    self:SetMaxHealth(MAX_HP)
    self:SetHealth(MAX_HP)
    self:SetBossMaxHealth(MAX_HP)
    self:SetBossHealth(MAX_HP)
    self:SetRageStage(0)
    self:SetOuroState(OSTATE_SLITHER)
    self:SetStateStart(CurTime())
    self:SetShieldActive(false)
    self:SetCrystalExposed(false)
    self:SetCrystalHP(FINAL_CRYSTAL_HP)
    self:SetCrystalMaxHP(FINAL_CRYSTAL_HP)
    self:SetTailTrackYaw(0)
    self:SetTailTrackPitch(0)
    self:SetStruggleCount(0)
    self:SetStruggleNeeded(11)

    self.IsDead = false
    self.NextActionAt = CurTime() + 1.3
    self.NextHugAt = CurTime() + 5.5
    self.NextMeteorAt = 0
    self.MeteorsLeft = 0
    self.NextBindTick = 0
    self.DidAttackHit = false
    self.ActiveBolts = {}
    self.ActiveMeteors = {}
    self:SnapToFloor()
end

function ENT:EnterState(st)
    self:SetOuroState(st)
    self:SetStateStart(CurTime())
    self.DidAttackHit = false
end

function ENT:ClearActiveMeteors()
    for _, m in ipairs(self.ActiveMeteors) do
        if IsValid(m) then
            m.NotifiedBoss = true
            SafeRemoveEntity(m)
        end
    end
    self.ActiveMeteors = {}
end

function ENT:TriggerRage(stage)
    self:SetRageStage(stage)
    self:ReleaseTrappedVictim(false, true)
    self:SetShieldActive(true)
    self:SetCrystalExposed(false)
    self:EnterState(OSTATE_RAGE_METEORS)
    self.MeteorsLeft = (stage >= 2) and 10 or 7
    self.NextMeteorAt = CurTime() + 0.65
    self.FinalMeteorDone = false
    self:EmitSound("ambient/levels/citadel/portal_beam_shoot5.wav", 100, 88, 1.0)
    self:EmitSound("npc/stalker/go_alert2a.wav", 94, 122, 0.9)
    util.ScreenShake(self:GetPos(), 11, 5, 1.5, 1500)
end

function ENT:TriggerFinalLastStand()
    self:SetRageStage(3)
    self:ReleaseTrappedVictim(false, true)
    self:SetShieldActive(false)
    self:SetCrystalExposed(true)
    self:SetCrystalHP(FINAL_CRYSTAL_HP)
    self:SetCrystalMaxHP(FINAL_CRYSTAL_HP)
    self:SetHealth(1)
    self:SetBossHealth(1)
    self:EnterState(OSTATE_CRYSTAL_FINAL)
    self.NextMeteorAt = CurTime() + 0.75
    self:EmitSound("ambient/levels/citadel/portal_beam_shoot5.wav", 102, 108, 1.0)
    util.ScreenShake(self:GetPos(), 13, 6, 1.6, 1600)
end

-- Called by the Final Meteor of a Fury Phase when shattered or impacted -> exposes Central Purple Crystal!
function ENT:OnFinalMeteorDone()
    if self.IsDead then return end
    if self:GetOuroState() ~= OSTATE_RAGE_METEORS then return end
    if self.FinalMeteorDone then return end
    self.FinalMeteorDone = true
    self:SetShieldActive(false)
    self:SetCrystalExposed(true)
    self:EnterState(OSTATE_CRYSTAL_VULN)
    self:EmitSound("physics/glass/glass_impact_bullet1.wav", 96, 85, 1.0)
    net.Start("TBMG_OuroCrystalFX")
    net.WriteVector(self:GetCrystalWorldPos())
    net.WriteBool(false)
    net.Broadcast()
end

function ENT:OnTakeDamage(dmginfo)
    if self.IsDead then return end
    local dmg = dmginfo:GetDamage()
    if dmg <= 0 then return end

    local state = self:GetOuroState()
    local hitPos = dmginfo:GetDamagePosition()
    local crysPos = self:GetCrystalWorldPos()
    local hitNearCrystal = (hitPos and hitPos:LengthSqr() > 1 and hitPos:DistToSqr(crysPos) <= (86 * 86))

    -- FINAL LAST STAND: Central Purple Crystal is wide open & unprotected — shatter it to win!
    if state == OSTATE_CRYSTAL_FINAL then
        local cDmg = hitNearCrystal and (dmg * 1.65) or dmg
        local rem = math.max(0, self:GetCrystalHP() - cDmg)
        self:SetCrystalHP(rem)
        self:SetFlinchEnd(CurTime() + 0.14)
        self:EmitSound("physics/glass/glass_impact_bullet" .. math.random(1, 3) .. ".wav", 92, math.random(105, 130), 0.95)
        net.Start("TBMG_OuroCrystalFX")
        net.WriteVector(crysPos)
        net.WriteBool(false)
        net.Broadcast()

        if rem <= 0 then
            net.Start("TBMG_OuroCrystalFX")
            net.WriteVector(crysPos)
            net.WriteBool(true)
            net.Broadcast()
            self:EmitSound("physics/glass/glass_largesheet_break1.wav", 102, 86, 1.0)
            self:Die(dmginfo)
        end
        return
    end

    -- Arcane Shield during Baptism of Meteorites cuts incoming damage by 75%!
    if self:GetShieldActive() then
        dmg = dmg * 0.25
        self:EmitSound("weapons/physcannon/energy_bounce" .. math.random(1, 2) .. ".wav", 84, 120, 0.75)
    elseif self:GetCrystalExposed() and (state == OSTATE_CRYSTAL_VULN or hitNearCrystal) then
        -- Wiki Central Purple Crystal weak point: 2.0x CRIT damage!
        dmg = dmg * 2.0
        self:SetFlinchEnd(CurTime() + 0.18)
        self:EmitSound("physics/glass/glass_impact_bullet" .. math.random(1, 3) .. ".wav", 92, 122, 0.95)
        net.Start("TBMG_OuroCrystalFX")
        net.WriteVector(crysPos)
        net.WriteBool(false)
        net.Broadcast()
    else
        self:SetFlinchEnd(CurTime() + 0.14)
        self:EmitSound("npc/ichthyosaur/snap.wav", 82, math.random(120, 140), 0.6)
    end

    local newHP = math.max(0, self:Health() - dmg)
    local r = self:GetRageStage()

    -- Trigger Fury Phases at 66% HP & 33% HP!
    if r == 0 and newHP <= MAX_HP * 0.66 and newHP > 1 then
        self:SetHealth(newHP)
        self:SetBossHealth(newHP)
        self:TriggerRage(1)
        return
    elseif r == 1 and newHP <= MAX_HP * 0.33 and newHP > 1 then
        self:SetHealth(newHP)
        self:SetBossHealth(newHP)
        self:TriggerRage(2)
        return
    end

    -- Wiki Final Phase: When main HP reaches 0, launch Final Last Stand with exposed Central Crystal!
    if newHP <= 0 then
        self:TriggerFinalLastStand()
        return
    end

    self:SetHealth(newHP)
    self:SetBossHealth(newHP)
end

function ENT:BindVictim(ent, label)
    if not IsValid(ent) or not ent:IsPlayer() then return end
    self:SetTrappedVictim(ent)
    self:SetStruggleCount(0)
    self:SetStruggleNeeded(11)
    ent:SetNWBool("TBMG_EchidnaTrapped", true)
    ent:SetNWEntity("TBMG_EchidnaCaptor", self)
    ent:SetNWString("TBMG_EchidnaTrapLabel", label or "OUROBOROS — BOUND IN SERPENT COILS!")
    ent:SetNoDraw(true)
    ent:DrawViewModel(false)
    ent:SetMoveType(MOVETYPE_NONE)
    ent:SetPos(self:GetPos() + self:GetForward() * 58 + Vector(0, 0, 118))
    self.NextBindTick = CurTime() + 0.70
    self:EnterState(OSTATE_COIL_BIND)
    self:EmitSound("npc/barnacle/barnacle_tongue_pull2.wav", 92, 88, 1.0)
end

function ENT:OnVictimStruggle(ply, key)
    if self:GetOuroState() ~= OSTATE_COIL_BIND then return end
    if ply ~= self:GetTrappedVictim() then return end
    local c = self:GetStruggleCount() + 1
    self:SetStruggleCount(c)
    self:SetFlinchEnd(CurTime() + 0.12)
    self:EmitSound("physics/flesh/flesh_squishy_impact_hard" .. math.random(1, 4) .. ".wav", 85, 108, 0.9)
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
            local ejectPos = self:GetPos() + self:GetForward() * 175 + Vector(0, 0, 56)
            local tr = util.TraceHull({
                start  = self:GetPos() + Vector(0, 0, 118),
                endpos = ejectPos,
                mins   = Vector(-16, -16, 0),
                maxs   = Vector(16, 16, 72),
                filter = { self, vic },
                mask   = MASK_SOLID_BRUSHONLY,
            })
            vic:SetPos(tr.HitPos)
            vic:SetVelocity(self:GetForward() * 400 + Vector(0, 0, 240))
            vic._tbmgEchidnaEscapeImmunity = CurTime() + 4.0
        end
    end
    if not silent and not self.IsDead then
        self:EnterState(OSTATE_SLITHER)
        self.NextActionAt = CurTime() + 1.3
    end
end

-- Wiki Attack 1: Arcane Sword Throw — fires 4 glowing purple crescent projectiles!
function ENT:FireArcaneSwordVolley(target)
    if not IsValid(target) then return end
    local orbPos = self:GetPos() + self:GetForward() * 56 + self:GetRight() * -32 + Vector(0, 0, 194)
    local baseDir = (target:GetPos() + Vector(0, 0, 42) - orbPos):GetNormalized()
    local baseAng = baseDir:Angle()
    self:EmitSound("weapons/physcannon/energy_sing_flyby1.wav", 94, 115, 0.95)
    self:EmitSound("weapons/iceaxe/iceaxe_swing1.wav", 90, 92, 0.9)

    for _, yOff in ipairs({ -18, -6, 6, 18 }) do
        local dir = Angle(baseAng.p, baseAng.y + yOff, 0):Forward()
        self.ActiveBolts[#self.ActiveBolts + 1] = {
            pos = orbPos,
            vel = dir * 840,
            dieAt = CurTime() + 2.8,
        }
        net.Start("TBMG_OuroBoltFX")
        net.WriteVector(orbPos)
        net.WriteVector(dir * 840)
        net.Broadcast()
    end
end

-- Wiki Attack 4: Spawn shootable destructible Purple Meteorite entity!
function ENT:SpawnDestructibleMeteor(target, isFinal)
    local anchor = IsValid(target) and target:GetPos() or (self:GetPos() + self:GetForward() * 240)
    local r = isFinal and math.Rand(25, 160) or math.Rand(55, 420)
    local ang = math.Rand(0, math.pi * 2)
    local raw = anchor + Vector(math.cos(ang) * r, math.sin(ang) * r, 0)
    local tr = util.TraceLine({
        start  = raw + Vector(0, 0, 380),
        endpos = raw - Vector(0, 0, 560),
        filter = self,
        mask   = MASK_SOLID_BRUSHONLY,
    })
    local hitPos = tr.Hit and tr.HitPos or raw

    local meteor = ents.Create("ent_tbmg_ouro_meteor")
    if not IsValid(meteor) then return end
    local startPos = hitPos + Vector(math.Rand(-90, 90), math.Rand(-90, 90), 700)
    meteor:SetPos(startPos)
    meteor.OwnerBoss = self
    meteor.StartPos = startPos
    meteor:Spawn()
    meteor:SetTargetPos(hitPos)
    meteor:SetSpawnTime(CurTime())
    meteor:SetFallDuration(isFinal and 2.45 or 2.15)
    meteor:SetIsFinalMeteor(isFinal and true or false)
    self.ActiveMeteors[#self.ActiveMeteors + 1] = meteor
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
                mins   = Vector(-14, -14, -14),
                maxs   = Vector(14, 14, 14),
                filter = self,
            })
            if tr.Hit then
                local ent = tr.Entity
                if IsValid(ent) and (ent:IsPlayer() or ent:IsNPC() or ent:IsNextBot()) and not TBMG_ECHIDNA.ALL_CLASSES[ent:GetClass()] then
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
    self:ClearActiveMeteors()
    self:SetShieldActive(false)
    self:SetCrystalExposed(false)
    self:ReleaseTrappedVictim(false, true)
    self:SetBossHealth(0)
    self:SetCrystalHP(0)
    self:EnterState(OSTATE_DEAD)
    self:SetSolid(SOLID_NONE)
    self:EmitSound("ambient/levels/citadel/portal_beam_shoot6.wav", 102, 68, 1.0)
    util.ScreenShake(self:GetPos(), 15, 6, 2.0, 1700)
    SafeRemoveEntityDelayed(self, 5.5)
end

function ENT:OnRemove()
    self:ClearActiveMeteors()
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
        vic:SetPos(self:GetPos() + self:GetForward() * 58 + Vector(0, 0, 118))
        if now >= self.NextBindTick then
            self.NextBindTick = now + 0.72
            self:EmitSound("npc/barnacle/barnacle_crunch3.wav", 88, 98, 0.9)
            local dmg = DamageInfo()
            dmg:SetDamage(10)
            dmg:SetDamageType(DMG_CRUSH)
            dmg:SetAttacker(self)
            dmg:SetInflictor(self)
            vic:TakeDamageInfo(dmg)
        end
        return true
    end

    local target, dist = TBMG_ECHIDNA.FindNearestTarget(self, 2800, true)

    -- Turn smoothly toward target (except during crystal vulnerable stagger)
    if IsValid(target) and state ~= OSTATE_CRYSTAL_VULN then
        local flat = target:GetPos() - self:GetPos()
        flat.z = 0
        if flat:LengthSqr() > 4 then
            local newY = math.ApproachAngle(self:GetAngles().y, flat:Angle().y, 165 * dt)
            self:SetAngles(Angle(0, newY, 0))
        end
    end

    -- Wiki Phase 2+ Tracking Tail: after losing 1/3 HP, the giant serpent tail actively steers toward the player!
    if self:GetRageStage() >= 1 and IsValid(target) then
        local tailWorld = self:GetPos() + self:GetForward() * -24 + self:GetRight() * -80 + Vector(0, 0, 142)
        local toT = (target:GetPos() + Vector(0, 0, 48)) - tailWorld
        local relAng = toT:Angle()
        local dy = math.Clamp(math.AngleDifference(relAng.y, self:GetAngles().y), -65, 65)
        local dp = math.Clamp(math.NormalizeAngle(relAng.p), -35, 45)
        self:SetTailTrackYaw(Lerp(dt * 4.5, self:GetTailTrackYaw(), dy))
        self:SetTailTrackPitch(Lerp(dt * 4.5, self:GetTailTrackPitch(), dp))
    else
        self:SetTailTrackYaw(Lerp(dt * 3, self:GetTailTrackYaw(), 0))
        self:SetTailTrackPitch(Lerp(dt * 3, self:GetTailTrackPitch(), 0))
    end

    -- FINAL 0 HP LAST STAND: continuous Baptism of Meteorites while Central Crystal stays exposed!
    if state == OSTATE_CRYSTAL_FINAL then
        if now >= self.NextMeteorAt then
            self.NextMeteorAt = now + 1.05
            self:SpawnDestructibleMeteor(target, false)
        end
        return true
    end

    -- CENTRAL CRYSTAL EXPOSED WINDOW (after Fury Phase final meteorite -> 2x crit!)
    if state == OSTATE_CRYSTAL_VULN then
        if elapsed >= 6.0 then
            self:SetCrystalExposed(false)
            self:EnterState(OSTATE_SLITHER)
            self.NextActionAt = now + 1.1
        end
        return true
    end

    -- FURY PHASE: Baptism of Meteorites (Arcane Shield + shootable meteorites!)
    if state == OSTATE_RAGE_METEORS then
        if self.MeteorsLeft > 0 and now >= self.NextMeteorAt then
            self.MeteorsLeft = self.MeteorsLeft - 1
            local isFinal = (self.MeteorsLeft == 0)
            self.NextMeteorAt = now + 0.58
            self:SpawnDestructibleMeteor(target, isFinal)
        end
        -- Safety fallback in case final meteor already cleared
        if self.MeteorsLeft <= 0 and elapsed >= 9.5 then
            self:OnFinalMeteorDone()
        end
        return true
    end

    -- ARCANE SWORD THROW (4 crescent projectiles!)
    if state == OSTATE_SWORD_THROW then
        if elapsed >= 0.36 and not self.DidAttackHit then
            self.DidAttackHit = true
            self:FireArcaneSwordVolley(target)
        end
        if elapsed >= 0.96 then
            self:EnterState(OSTATE_SLITHER)
            self.NextActionAt = now + 1.25
        end
        return true
    end

    -- WIKI SIGNATURE: FIERCE EMBRACE — Players can CROUCH [CTRL] to duck cleanly underneath!
    if state == OSTATE_FIERCE_HUG then
        if elapsed >= 0.65 and elapsed <= 0.95 and not self.DidAttackHit then
            local hugPos = self:GetPos() + self:GetForward() * 145 + Vector(0, 0, 82)
            for _, ent in ipairs(ents.FindInSphere(hugPos, 130)) do
                if IsValid(ent) and ent ~= self and (ent:IsPlayer() or ent:IsNPC() or ent:IsNextBot()) then
                    if not TBMG_ECHIDNA.ALL_CLASSES[ent:GetClass()] then
                        if ent:IsPlayer() and (ent:Crouching() or ent:KeyDown(IN_DUCK)) then
                            -- Exact wiki dodge: ducking under Ouroboros's Fierce Embrace avoids it completely!
                            self.DidAttackHit = true
                            self:EmitSound("weapons/iceaxe/iceaxe_swing1.wav", 88, 135, 0.95)
                            break
                        end
                        self.DidAttackHit = true
                        if ent:IsPlayer() and TBMG_ECHIDNA.CanGrabEntity(ent) and TBMG_ECHIDNA.IsEatingAllowed() then
                            self:BindVictim(ent, "OUROBOROS — CAUGHT IN FIERCE EMBRACE!")
                            return true
                        else
                            local dmg = DamageInfo()
                            dmg:SetDamage(34)
                            dmg:SetDamageType(DMG_CRUSH)
                            dmg:SetAttacker(self)
                            dmg:SetInflictor(self)
                            ent:TakeDamageInfo(dmg)
                            ent:SetVelocity(self:GetForward() * 380 + Vector(0, 0, 220))
                            self:EmitSound("npc/antlion_guard/shove1.wav", 92, 105, 1.0)
                        end
                        break
                    end
                end
            end
        end
        if elapsed >= 1.25 then
            self:EnterState(OSTATE_SLITHER)
            self.NextActionAt = now + 1.2
            self.NextHugAt = now + math.Rand(7.5, 11.5)
        end
        return true
    end

    -- SECONDARY HORNED TAIL-MAW LUNGE!
    if state == OSTATE_TAIL_LUNGE then
        if elapsed >= 0.22 and elapsed <= 0.50 and not self.DidAttackHit then
            local hitPos = self:GetPos() + self:GetForward() * 175 + Vector(0, 0, 88)
            for _, ent in ipairs(ents.FindInSphere(hitPos, 132)) do
                if IsValid(ent) and ent ~= self and (ent:IsPlayer() or ent:IsNPC() or ent:IsNextBot()) then
                    if not TBMG_ECHIDNA.ALL_CLASSES[ent:GetClass()] then
                        self.DidAttackHit = true
                        if ent:IsPlayer() and TBMG_ECHIDNA.CanGrabEntity(ent) and TBMG_ECHIDNA.IsEatingAllowed() and math.random() < 0.48 then
                            self:BindVictim(ent, "OUROBOROS — BOUND IN SERPENT COILS!")
                            return true
                        else
                            local dmg = DamageInfo()
                            dmg:SetDamage(30)
                            dmg:SetDamageType(DMG_SLASH)
                            dmg:SetAttacker(self)
                            dmg:SetInflictor(self)
                            ent:TakeDamageInfo(dmg)
                            ent:SetVelocity(self:GetForward() * 390 + Vector(0, 0, 240))
                            self:EmitSound("npc/fast_zombie/claw_strike3.wav", 92, 86, 1.0)
                        end
                        break
                    end
                end
            end
        end
        if elapsed >= 0.90 then
            self:EnterState(OSTATE_SLITHER)
            self.NextActionAt = now + 1.15
        end
        return true
    end

    -- SLITHER pursuit & wiki attack selection (ZERO minion summons!)
    if IsValid(target) then
        local pos = self:GetPos()
        local flat = target:GetPos() - pos
        flat.z = 0
        local fd = flat:Length()
        if fd > 195 then
            local speed = (self:GetRageStage() >= 1) and 195 or 150
            local step = flat:GetNormalized() * (speed * dt)
            local nextP = pos + step
            local trWall = util.TraceHull({
                start  = pos + Vector(0, 0, 72),
                endpos = nextP + Vector(0, 0, 72),
                mins   = Vector(-44, -44, -40),
                maxs   = Vector(44, 44, 40),
                filter = self,
                mask   = MASK_SOLID_BRUSHONLY,
            })
            if not trWall.Hit then
                local trG = util.TraceLine({
                    start  = nextP + Vector(0, 0, 110),
                    endpos = nextP - Vector(0, 0, 240),
                    filter = self,
                    mask   = MASK_SOLID_BRUSHONLY,
                })
                if trG.Hit then
                    self:SetPos(trG.HitPos)
                end
            end
        end

        if now >= self.NextActionAt then
            local belowHalf = (self:Health() <= MAX_HP * 0.52)
            if fd <= 285 and (belowHalf or now >= self.NextHugAt) and math.random() < (belowHalf and 0.60 or 0.40) then
                self:EnterState(OSTATE_FIERCE_HUG)
                self:EmitSound("npc/stalker/go_alert2a.wav", 90, 138, 0.85)
            elseif fd <= 315 then
                self:EnterState(OSTATE_TAIL_LUNGE)
                self:EmitSound("npc/ichthyosaur/attack_growl1.wav", 92, 118, 0.95)
            elseif fd <= 1650 then
                self:EnterState(OSTATE_SWORD_THROW)
            end
        end
    end

    return true
end
