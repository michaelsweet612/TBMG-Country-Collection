AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- ============================================================================
-- QUEEN BEE (ent_tbmg_queen_bee) — Stage 2 Boss (Echidna Wars DX)
--   • Sculpted hovering Hive Queen with giant scalloped orange abdomen,
--     fluffy white collar/ruff, dark-plum chitin armor, & rapid buzzing wings
--     (models/tbmg/echidna/queen_bee.mdl)
--   • Summons 3D Killer Bee minions (ent_tbmg_killer_bee)
--   • Fast Swoop Bite, Hive Honey Restraint Grab, and Rise & Royal Slam!
-- ============================================================================

local MODEL = "models/tbmg/echidna/queen_bee.mdl"
local MAX_HP = 1200

local QSTATE_HOVER       = 0
local QSTATE_SUMMON      = 1
local QSTATE_SWOOP_BITE  = 2
local QSTATE_HONEY_GRAB  = 3
local QSTATE_SLAM_UP     = 4
local QSTATE_SLAM_DOWN   = 5
local QSTATE_DEAD        = 6

function ENT:Initialize()
    util.PrecacheModel(MODEL)
    self:SetModel(MODEL)
    self:PhysicsInitBox(Vector(-56, -34, 4), Vector(30, 34, 118))
    self:SetSolid(SOLID_BBOX)
    self:SetMoveType(MOVETYPE_NONE)
    self:SetCollisionBounds(Vector(-56, -34, 4), Vector(30, 34, 118))
    self:SetCollisionGroup(COLLISION_GROUP_NPC)

    self:SetMaxHealth(MAX_HP)
    self:SetHealth(MAX_HP)
    self:SetBossMaxHealth(MAX_HP)
    self:SetBossHealth(MAX_HP)
    self:SetPhase(1)
    self:SetQueenState(QSTATE_HOVER)
    self:SetStateStart(CurTime())
    self:SetStruggleCount(0)
    self:SetStruggleNeeded(9)

    self.IsDead = false
    self.Minions = {}
    self.DidInitialSummon = false
    self.NextAttackAt = CurTime() + 0.65
    self.NextSummonAt = CurTime() + 0.45
    self.NextGrabTick = 0
    self.DidAttackHit = false
    self.DidSummon = false
    self.HoverBaseZ = self:GetGroundZ(self:GetPos()) + 34
end

function ENT:GetGroundZ(pos)
    local tr = util.TraceLine({
        start  = pos + Vector(0, 0, 220),
        endpos = pos - Vector(0, 0, 600),
        filter = self,
        mask   = MASK_SOLID_BRUSHONLY,
    })
    return tr.Hit and tr.HitPos.z or pos.z
end

function ENT:EnterState(st)
    self:SetQueenState(st)
    self:SetStateStart(CurTime())
    self.DidAttackHit = false
    self.DidSummon = false
end

function ENT:CountLiveMinions()
    local alive = {}
    for _, m in ipairs(self.Minions) do
        if IsValid(m) and not m.IsDead then
            alive[#alive + 1] = m
        end
    end
    self.Minions = alive
    return #alive
end

function ENT:SpawnKillerBees(count)
    local cur = self:CountLiveMinions()
    local maxBees = (self:GetPhase() >= 2) and 6 or 4
    local toSpawn = math.min(count, maxBees - cur)
    if toSpawn <= 0 then return end

    self:EmitSound("npc/antlion/fly1.wav", 90, 92, 1.0)
    local isP2 = (self:GetPhase() >= 2)
    for i = 1, toSpawn do
        local ang = Angle(0, self:GetAngles().y + (i - (toSpawn + 1) * 0.5) * 65, 0)
        local spawnPos = self:GetPos() + ang:Forward() * 72 + Vector(0, 0, 48 + i * 10)
        -- Wiki-accurate royal hive mix: Honey Bees swarm & hug while Killer Bees guard with Golden Spears!
        local cls = (isP2 and i <= 2 or (not isP2 and i == 1)) and "ent_tbmg_killer_bee" or "ent_tbmg_honey_bee"
        local bee = ents.Create(cls)
        if IsValid(bee) then
            bee:SetPos(spawnPos)
            bee:SetAngles(Angle(0, self:GetAngles().y, 0))
            bee:Spawn()
            bee.QueenOwner = self
            self.Minions[#self.Minions + 1] = bee
            local ef = EffectData()
            ef:SetOrigin(spawnPos)
            ef:SetScale(1.4)
            util.Effect("Sparks", ef, true, true)
        end
    end
end

function ENT:OnTakeDamage(dmginfo)
    if self.IsDead then return end
    local dmg = dmginfo:GetDamage()
    if dmg <= 0 then return end

    self:SetHealth(math.max(0, self:Health() - dmg))
    self:SetBossHealth(self:Health())
    self:SetFlinchEnd(CurTime() + 0.14)
    self:EmitSound("npc/antlion/pain" .. math.random(1, 2) .. ".wav", 82, math.random(112, 130), 0.75)

    if self:GetPhase() == 1 and self:Health() <= MAX_HP * 0.55 then
        self:SetPhase(2)
        self:EmitSound("npc/antlion/rumble1.wav", 94, 118, 1.0)
        self.NextSummonAt = CurTime() + 0.8
    end

    if self:Health() <= 0 then
        self:Die(dmginfo)
    end
end

function ENT:GrabVictim(ent)
    if not IsValid(ent) or not ent:IsPlayer() then return end
    self:SetTrappedVictim(ent)
    self:SetStruggleCount(0)
    self:SetStruggleNeeded(9)
    ent:SetNWBool("TBMG_EchidnaTrapped", true)
    ent:SetNWEntity("TBMG_EchidnaCaptor", self)
    ent:SetNWString("TBMG_EchidnaTrapLabel", "QUEEN BEE — TRAPPED IN ROYAL HONEY GRIP!")
    ent:SetNoDraw(true)
    ent:DrawViewModel(false)
    ent:SetMoveType(MOVETYPE_NONE)
    ent:SetPos(self:GetPos() + self:GetForward() * 28 + Vector(0, 0, 56))
    self.NextGrabTick = CurTime() + 0.65
    self:EnterState(QSTATE_HONEY_GRAB)
    self:EmitSound("npc/barnacle/barnacle_tongue_pull1.wav", 86, 115, 0.9)
end

function ENT:OnVictimStruggle(ply, key)
    if self:GetQueenState() ~= QSTATE_HONEY_GRAB then return end
    if ply ~= self:GetTrappedVictim() then return end
    local c = self:GetStruggleCount() + 1
    self:SetStruggleCount(c)
    self:SetFlinchEnd(CurTime() + 0.12)
    self:EmitSound("physics/flesh/flesh_squishy_impact_hard" .. math.random(1, 4) .. ".wav", 80, 125, 0.85)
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
            local ejectPos = self:GetPos() + self:GetForward() * 92 + Vector(0, 0, 32)
            local tr = util.TraceHull({
                start  = self:GetPos() + Vector(0, 0, 62),
                endpos = ejectPos,
                mins   = Vector(-16, -16, 0),
                maxs   = Vector(16, 16, 72),
                filter = { self, vic },
                mask   = MASK_SOLID_BRUSHONLY,
            })
            vic:SetPos(tr.HitPos)
            vic:SetVelocity(self:GetForward() * 320 + Vector(0, 0, 200))
            vic._tbmgEchidnaEscapeImmunity = CurTime() + 3.8
        end
    end
    if not silent and not self.IsDead then
        self:EnterState(QSTATE_HOVER)
        self.NextAttackAt = CurTime() + 1.4
    end
end

function ENT:Die(dmginfo)
    if self.IsDead then return end
    self.IsDead = true
    self:ReleaseTrappedVictim(false, true)
    self:SetBossHealth(0)
    self:EnterState(QSTATE_DEAD)
    self:SetSolid(SOLID_NONE)
    self:EmitSound("npc/antlion/distract1.wav", 95, 86, 1.0)
    util.ScreenShake(self:GetPos(), 8, 5, 1.2, 900)
    for _, m in ipairs(self.Minions) do
        if IsValid(m) and not m.IsDead and m.Die then
            m:Die()
        end
    end
    SafeRemoveEntityDelayed(self, 4.5)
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
        local gz = self:GetGroundZ(pos)
        if pos.z > gz + 4 then
            self:SetPos(Vector(pos.x, pos.y, math.max(gz + 2, pos.z - 260 * dt)))
        end
        return true
    end

    local state = self:GetQueenState()
    local elapsed = now - self:GetStateStart()

    if state == QSTATE_HONEY_GRAB then
        local vic = self:GetTrappedVictim()
        if not IsValid(vic) or not vic:Alive() then
            self:ReleaseTrappedVictim(false, false)
            return true
        end
        vic:SetPos(pos + self:GetForward() * 28 + Vector(0, 0, 56))
        if now >= self.NextGrabTick then
            self.NextGrabTick = now + 0.72
            self:EmitSound("npc/fast_zombie/claw_strike2.wav", 82, 130, 0.85)
            local dmg = DamageInfo()
            dmg:SetDamage(8)
            dmg:SetDamageType(DMG_SLASH)
            dmg:SetAttacker(self)
            dmg:SetInflictor(self)
            vic:TakeDamageInfo(dmg)
        end
        return true
    end

    local target, dist = TBMG_ECHIDNA.FindNearestTarget(self, 1800, true)

    -- Face target cleanly
    if IsValid(target) then
        local flat = target:GetPos() - pos
        flat.z = 0
        if flat:LengthSqr() > 4 then
            local newY = math.ApproachAngle(self:GetAngles().y, flat:Angle().y, 220 * dt)
            self:SetAngles(Angle(0, newY, 0))
        end
    end

    if state == QSTATE_SUMMON then
        local gz = self:GetGroundZ(pos)
        self:SetPos(Vector(pos.x, pos.y, Lerp(dt * 4, pos.z, gz + 54)))
        if elapsed >= 0.42 and not self.DidSummon then
            self.DidSummon = true
            self.DidInitialSummon = true
            self:SpawnKillerBees((self:GetPhase() >= 2) and 3 or 3)
        end
        if elapsed >= 1.05 then
            self:EnterState(QSTATE_HOVER)
            self.NextAttackAt = now + 0.95
            self.NextSummonAt = now + ((self:GetPhase() >= 2) and 8.5 or 12.0)
        end
        return true
    end

    if state == QSTATE_SWOOP_BITE then
        if IsValid(target) then
            local tp = target:GetPos() + Vector(0, 0, 28)
            local dir = (tp - pos):GetNormalized()
            local nextP = pos + dir * (465 * dt)
            local tr = util.TraceHull({
                start  = pos + Vector(0, 0, 48),
                endpos = nextP + Vector(0, 0, 48),
                mins   = Vector(-24, -24, -24),
                maxs   = Vector(24, 24, 24),
                filter = self,
                mask   = MASK_SOLID_BRUSHONLY,
            })
            if not tr.Hit then self:SetPos(nextP) end

            -- Narrow, fast bite hitbox; higher Honey Grab chance if player is honey-slowed by Killer Bees!
            if not self.DidAttackHit and pos:Distance(tp) < 86 then
                self.DidAttackHit = true
                local honeySlowed = target:IsPlayer() and (target:GetNWFloat("TBMG_EchidnaHoneyUntil", 0) > now)
                local grabChance = honeySlowed and 0.78 or 0.45
                if target:IsPlayer() and TBMG_ECHIDNA.CanGrabEntity(target) and TBMG_ECHIDNA.IsEatingAllowed() and math.random() < grabChance then
                    self:GrabVictim(target)
                    return true
                else
                    local dmg = DamageInfo()
                    dmg:SetDamage(22)
                    dmg:SetDamageType(DMG_SLASH)
                    dmg:SetAttacker(self)
                    dmg:SetInflictor(self)
                    target:TakeDamageInfo(dmg)
                    target:SetVelocity(self:GetForward() * 280 + Vector(0, 0, 180))
                    self:EmitSound("npc/fast_zombie/claw_strike1.wav", 86, 122, 1.0)
                end
            end
        end
        if elapsed >= 0.65 then
            self:EnterState(QSTATE_HOVER)
            self.NextAttackAt = now + 1.05
        end
        return true
    end

    if state == QSTATE_SLAM_UP then
        local aimP = IsValid(target) and target:GetPos() or pos
        local gz = self:GetGroundZ(aimP)
        local goal = Vector(aimP.x, aimP.y, gz + 165)
        self:SetSlamTarget(Vector(aimP.x, aimP.y, gz))
        local nextP = LerpVector(dt * 4.5, pos, goal)
        self:SetPos(nextP)
        if elapsed >= 0.95 then
            self:EnterState(QSTATE_SLAM_DOWN)
            self:EmitSound("npc/antlion_guard/shove1.wav", 92, 125, 1.0)
        end
        return true
    end

    if state == QSTATE_SLAM_DOWN then
        local tgt = self:GetSlamTarget()
        local dropPos = Vector(tgt.x, tgt.y, math.max(tgt.z + 6, pos.z - 860 * dt))
        self:SetPos(dropPos)
        if dropPos.z <= tgt.z + 10 and not self.DidAttackHit then
            self.DidAttackHit = true
            self:EmitSound("ambient/explosions/explode_4.wav", 92, 130, 0.85)
            util.ScreenShake(dropPos, 10, 6, 0.75, 850)
            local ef = EffectData()
            ef:SetOrigin(dropPos + Vector(0, 0, 8))
            ef:SetScale(4.8)
            util.Effect("ThumperDust", ef, true, true)

            for _, ent in ipairs(ents.FindInSphere(dropPos + Vector(0, 0, 32), 165)) do
                if IsValid(ent) and ent ~= self and (ent:IsPlayer() or ent:IsNPC() or ent:IsNextBot()) then
                    local cls = ent:GetClass()
                    if not TBMG_ECHIDNA.ALL_CLASSES[cls] then
                        local dmg = DamageInfo()
                        dmg:SetDamage(30)
                        dmg:SetDamageType(DMG_BLAST)
                        dmg:SetAttacker(self)
                        dmg:SetInflictor(self)
                        ent:TakeDamageInfo(dmg)
                        local push = (ent:GetPos() - dropPos)
                        push.z = 0
                        if push:LengthSqr() < 1 then push = self:GetForward() end
                        ent:SetVelocity(push:GetNormalized() * 380 + Vector(0, 0, 240))
                    end
                end
            end
        end
        if elapsed >= 0.85 then
            self:EnterState(QSTATE_HOVER)
            self.NextAttackAt = now + 1.35
        end
        return true
    end

    -- HOVER movement & attack selection
    local gz = self:GetGroundZ(pos)
    local wantZ = gz + 38 + math.sin(now * 2.8) * 10
    if IsValid(target) then
        local flat = target:GetPos() - pos
        flat.z = 0
        local fd = flat:Length()
        local speed = (self:GetPhase() >= 2) and 230 or 180
        local moveXY = pos
        if fd > 140 then
            moveXY = pos + flat:GetNormalized() * (speed * dt)
        end
        local nextP = Vector(moveXY.x, moveXY.y, Lerp(dt * 4, pos.z, wantZ))
        local tr = util.TraceHull({
            start  = pos + Vector(0, 0, 48),
            endpos = nextP + Vector(0, 0, 48),
            mins   = Vector(-28, -28, -28),
            maxs   = Vector(28, 28, 28),
            filter = self,
            mask   = MASK_SOLID_BRUSHONLY,
        })
        if not tr.Hit then
            self:SetPos(nextP)
        else
            self:SetPos(Vector(pos.x, pos.y, nextP.z))
        end

        if now >= self.NextAttackAt then
            local maxBees = (self:GetPhase() >= 2) and 5 or 3
            -- Wiki behavior: immediately summons a hive swarm when battle starts!
            if (not self.DidInitialSummon) or (now >= self.NextSummonAt and self:CountLiveMinions() < maxBees) then
                self:EnterState(QSTATE_SUMMON)
            elseif fd < 260 and math.random() < 0.58 then
                self:EnterState(QSTATE_SWOOP_BITE)
                self:EmitSound("npc/antlion/attack_single1.wav", 86, 134, 0.9)
            elseif fd < 650 then
                self:EnterState(QSTATE_SLAM_UP)
                self:EmitSound("npc/antlion/fly1.wav", 90, 82, 1.0)
            end
        end
    else
        self:SetPos(Vector(pos.x, pos.y, Lerp(dt * 3, pos.z, wantZ)))
    end

    return true
end
