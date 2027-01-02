AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- ============================================================================
-- HIGHLAND WORM (ent_tbmg_highland_worm) — Stage 1 Boss (Echidna Wars DX)
--   • Colossal ~295u towering / ~952u super-long mossy burrowing worm with
--     jagged white rocky spikes, beige segmented belly & bright yellow flowers
--     (models/tbmg/echidna/highland_worm.mdl)
--   • Phase 1: Canyon Crunch (close), Cliff Crunch (extended), Saliva Spit
--     Sweep (applies "Slimy" movement slow debuff!), NPC Swallow (up to 2!)
--   • Phase 2 (<65% HP): Colossal Full-Body Leap Attack across the battlefield,
--     plus Underground Burrow Multi-Lunge & Seismic Crunch!
-- ============================================================================

local MODEL = "models/tbmg/echidna/highland_worm.mdl"
local MAX_HP = 1500

local WSTATE_IDLE          = 0
local WSTATE_WINDUP        = 1
local WSTATE_LUNGE         = 2
local WSTATE_SPIT          = 3
local WSTATE_HOLDING       = 4
local WSTATE_BURROW_DOWN   = 5
local WSTATE_UNDERGROUND   = 6
local WSTATE_SEISMIC_ERUPT = 7
local WSTATE_RECOVER       = 8
local WSTATE_DEAD          = 9
local WSTATE_LEAP_PREP     = 10
local WSTATE_LEAP          = 11

-- Inflict authentic Echidna Wars DX "Slimy" slow debuff whenever Highland Worm saliva hits a player!
hook.Add("EntityTakeDamage", "TBMG_HighlandWormSalivaSlow", function(target, dmginfo)
    if not IsValid(target) or not target:IsPlayer() then return end
    local inf = dmginfo:GetInflictor()
    if IsValid(inf) and inf._tbmgHighlandSlime then
        TBMG_ECHIDNA.ApplySlimyDebuff(target, 4.5)
    end
end)

function ENT:SnapToFloor()
    local pos = self:GetPos()
    local tr = util.TraceLine({
        start  = pos + Vector(0, 0, 140),
        endpos = pos - Vector(0, 0, 640),
        filter = self,
        mask   = MASK_SOLID_BRUSHONLY,
    })
    if tr.Hit then
        self:SetPos(tr.HitPos)
    end
end

function ENT:Initialize()
    util.PrecacheModel(MODEL)
    self:SetModel(MODEL)
    self:PhysicsInitBox(Vector(-95, -82, 0), Vector(115, 82, 310))
    self:SetSolid(SOLID_BBOX)
    self:SetMoveType(MOVETYPE_NONE)
    self:SetCollisionBounds(Vector(-95, -82, 0), Vector(115, 82, 310))
    self:SetCollisionGroup(COLLISION_GROUP_NPC)

    self:SetMaxHealth(MAX_HP)
    self:SetHealth(MAX_HP)
    self:SetBossMaxHealth(MAX_HP)
    self:SetBossHealth(MAX_HP)
    self:SetPhase(1)
    self:SetWormState(WSTATE_IDLE)
    self:SetStateStart(CurTime())
    self:SetLungeReach(0.5)
    self:SetStruggleCount(0)
    self:SetStruggleNeeded(11)
    self:SetSwallowedCount(0)
    self:SetLeapStart(self:GetPos())
    self:SetLeapEnd(self:GetPos())

    self.IsDead = false
    self.NextActionAt = CurTime() + 1.2
    self.NextBurrowAt = CurTime() + 6.0
    self.NextLeapAt = CurTime() + 4.5
    self.NextTremorAt = 0
    self.NextChewTick = 0
    self.BurrowLungesLeft = 0
    self.AssistHarpies = {}
    self.DidHarpyAssist = false
    self.DidAttackHit = false
    self.DidSpit = false
    self:SnapToFloor()
end

function ENT:EnterState(st)
    self:SetWormState(st)
    self:SetStateStart(CurTime())
    self.DidAttackHit = false
    self.DidSpit = false
end

function ENT:OnTakeDamage(dmginfo)
    if self.IsDead then return end
    if self:GetWormState() == WSTATE_UNDERGROUND then return end -- Burrowed invulnerability!
    local dmg = dmginfo:GetDamage()
    if dmg <= 0 then return end

    self:SetHealth(math.max(0, self:Health() - dmg))
    self:SetBossHealth(self:Health())
    self:SetFlinchEnd(CurTime() + 0.16)
    self:EmitSound("npc/antlion_guard/antlion_guard_pain" .. math.random(1, 2) .. ".wav", 84, math.random(74, 86), 0.75)

    if self:GetPhase() == 1 and self:Health() <= MAX_HP * 0.65 then
        self:SetPhase(2)
        self:EmitSound("npc/antlion_guard/angry1.wav", 98, 70, 1.0)
        util.ScreenShake(self:GetPos(), 11, 5, 1.4, 1400)
        self.NextBurrowAt = CurTime() + 1.5
        self.NextLeapAt = CurTime() + 0.6
        -- Wiki Stage 1 Boss Phase 2 assist: 2 Harpies swoop in to harass the player!
        if not self.DidHarpyAssist then
            self.DidHarpyAssist = true
            for i = 1, 2 do
                local side = (i == 1) and 1 or -1
                local hPos = self:GetPos() + self:GetRight() * (side * 165) + Vector(0, 0, 185)
                local harpy = ents.Create("ent_tbmg_harpy")
                if IsValid(harpy) then
                    harpy:SetPos(hPos)
                    harpy:SetAngles(Angle(0, self:GetAngles().y, 0))
                    harpy:Spawn()
                    self.AssistHarpies[#self.AssistHarpies + 1] = harpy
                end
            end
        end
    end

    if self:Health() <= 0 then
        self:Die(dmginfo)
    end
end

function ENT:CaptureVictim(ent)
    if not IsValid(ent) then return end
    if ent:IsPlayer() then
        self:SetTrappedVictim(ent)
        self:SetStruggleCount(0)
        self:SetStruggleNeeded(11)
        ent:SetNWBool("TBMG_EchidnaTrapped", true)
        ent:SetNWEntity("TBMG_EchidnaCaptor", self)
        ent:SetNWString("TBMG_EchidnaTrapLabel", "HIGHLAND WORM — TRAPPED IN COLOSSAL MAW!")
        ent:SetNoDraw(true)
        ent:DrawViewModel(false)
        ent:SetMoveType(MOVETYPE_NONE)
        ent:SetPos(self:GetPos() + self:GetForward() * 92 + Vector(0, 0, 224))
        self.NextChewTick = CurTime() + 0.75
        self:EnterState(WSTATE_HOLDING)
        self:EmitSound("npc/barnacle/barnacle_gulp1.wav", 92, 70, 1.0)
    else
        -- Faithful wiki trivia: Highland Worm can swallow up to 2 enemy NPCs!
        local curSwallowed = self:GetSwallowedCount()
        if curSwallowed < 2 then
            self:SetSwallowedCount(curSwallowed + 1)
        else
            -- Digest oldest NPC cleanly when swallowing another
            self:SetSwallowedCount(1)
        end
        self:EmitSound("npc/barnacle/barnacle_gulp2.wav", 92, 68, 1.0)
        local ef = EffectData()
        ef:SetOrigin(ent:GetPos() + Vector(0, 0, 32))
        util.Effect("BloodImpact", ef, true, true)
        local dmg = DamageInfo()
        dmg:SetDamage(math.max(ent:Health() + 100, 600))
        dmg:SetDamageType(DMG_CRUSH)
        dmg:SetAttacker(self)
        dmg:SetInflictor(self)
        ent:TakeDamageInfo(dmg)
        if IsValid(ent) then SafeRemoveEntity(ent) end
        self:SetHealth(math.min(MAX_HP, self:Health() + 55))
        self:SetBossHealth(self:Health())
    end
end

function ENT:OnVictimStruggle(ply, key)
    if self:GetWormState() ~= WSTATE_HOLDING then return end
    if ply ~= self:GetTrappedVictim() then return end
    local c = self:GetStruggleCount() + 1
    self:SetStruggleCount(c)
    self:SetFlinchEnd(CurTime() + 0.14)
    self:EmitSound("physics/flesh/flesh_squishy_impact_hard" .. math.random(1, 4) .. ".wav", 85, math.random(85, 110), 0.9)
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
            local ejectPos = self:GetPos() + self:GetForward() * 195 + Vector(0, 0, 72)
            local tr = util.TraceHull({
                start  = self:GetPos() + Vector(0, 0, 150),
                endpos = ejectPos,
                mins   = Vector(-16, -16, 0),
                maxs   = Vector(16, 16, 72),
                filter = { self, vic },
                mask   = MASK_SOLID_BRUSHONLY,
            })
            vic:SetPos(tr.HitPos)
            vic:SetVelocity(self:GetForward() * 420 + Vector(0, 0, 260))
            vic._tbmgEchidnaEscapeImmunity = CurTime() + 3.5
        end
    end
    if not silent and not self.IsDead then
        self:EmitSound("npc/antlion_guard/angry2.wav", 92, 82, 0.95)
        self:EnterState(WSTATE_RECOVER)
        self.NextActionAt = CurTime() + 1.5
    end
end

function ENT:FireSalivaSweep(target)
    if not IsValid(target) then return end
    local mouthPos = self:GetPos() + self:GetForward() * 135 + Vector(0, 0, 266)
    local toT = (target:GetPos() + Vector(0, 0, 36) - mouthPos)
    local baseAng = toT:Angle()
    self:EmitSound("npc/antlion/attack_single" .. math.random(1, 3) .. ".wav", 92, 65, 1.0)

    -- Wiki Saliva Spit Sweep: 5 wide-arc slime globs that slow hit players ("Slimy" debuff!)
    for _, yawOff in ipairs({ -22, -11, 0, 11, 22 }) do
        local spit = ents.Create("grenade_spit")
        if IsValid(spit) then
            local ang = Angle(math.Clamp(baseAng.p - 6, -38, 28), baseAng.y + yawOff, 0)
            spit:SetPos(mouthPos)
            spit:SetAngles(ang)
            spit:SetOwner(self)
            spit._tbmgHighlandSlime = true
            spit:Spawn()
            spit:SetVelocity(ang:Forward() * 880 + Vector(0, 0, 160))
        end
    end
end

function ENT:StartLeapAttack(target)
    if not IsValid(target) then return false end
    local startPos = self:GetPos()
    local flat = target:GetPos() - startPos
    flat.z = 0
    if flat:LengthSqr() < 16 then flat = self:GetForward() end
    local dir = flat:GetNormalized()

    -- Aim to leap across the player to the opposite side of the arena (~320u past target, capped to 820u)!
    local wantDist = math.Clamp(flat:Length() + 300, 360, 820)
    local rawEnd = startPos + dir * wantDist

    -- Keep landing safely inside map walls!
    local trWall = util.TraceHull({
        start  = startPos + Vector(0, 0, 140),
        endpos = rawEnd + Vector(0, 0, 140),
        mins   = Vector(-64, -64, -40),
        maxs   = Vector(64, 64, 40),
        filter = self,
        mask   = MASK_SOLID_BRUSHONLY,
    })
    local safeXY = trWall.Hit and (trWall.HitPos - dir * 75) or rawEnd
    if safeXY:DistToSqr(startPos) < (200 * 200) then return false end

    local trGround = util.TraceLine({
        start  = safeXY + Vector(0, 0, 320),
        endpos = safeXY - Vector(0, 0, 640),
        filter = self,
        mask   = MASK_SOLID_BRUSHONLY,
    })
    local endPos = trGround.Hit and trGround.HitPos or Vector(safeXY.x, safeXY.y, startPos.z)

    self:SetAngles(Angle(0, dir:Angle().y, 0))
    self:SetLeapStart(startPos)
    self:SetLeapEnd(endPos)
    self:EnterState(WSTATE_LEAP_PREP)
    self:EmitSound("npc/antlion_guard/angry2.wav", 98, 66, 1.0)
    util.ScreenShake(startPos, 8, 5, 0.6, 1000)
    return true
end

function ENT:Die(dmginfo)
    if self.IsDead then return end
    self.IsDead = true
    self:ReleaseTrappedVictim(false, true)
    self:SetBossHealth(0)
    self:EnterState(WSTATE_DEAD)
    self:SetSolid(SOLID_NONE)
    self:EmitSound("npc/antlion_guard/antlion_guard_die" .. math.random(1, 2) .. ".wav", 100, 68, 1.0)
    util.ScreenShake(self:GetPos(), 14, 6, 1.8, 1500)
    for _, h in ipairs(self.AssistHarpies or {}) do
        if IsValid(h) and not h.IsDead and h.Die then h:Die() end
    end
    SafeRemoveEntityDelayed(self, 5.5)
end

function ENT:OnRemove()
    self:ReleaseTrappedVictim(false, true)
end

function ENT:Think()
    local now = CurTime()
    local dt = 0.05
    self:NextThink(now + dt)

    if self.IsDead then return true end

    local state = self:GetWormState()
    local elapsed = now - self:GetStateStart()

    -- State: Holding a captured player in jawed maw
    if state == WSTATE_HOLDING then
        local vic = self:GetTrappedVictim()
        if not IsValid(vic) or not vic:Alive() then
            self:ReleaseTrappedVictim(false, false)
            return true
        end
        vic:SetPos(self:GetPos() + self:GetForward() * 92 + Vector(0, 0, 224))
        if now >= self.NextChewTick then
            self.NextChewTick = now + 0.82
            self:EmitSound("npc/barnacle/barnacle_crunch" .. math.random(2, 3) .. ".wav", 88, 74, 0.95)
            local dmg = DamageInfo()
            dmg:SetDamage(10)
            dmg:SetDamageType(DMG_CRUSH)
            dmg:SetAttacker(self)
            dmg:SetInflictor(self)
            vic:TakeDamageInfo(dmg)
        end
        return true
    end

    local target, dist = TBMG_ECHIDNA.FindNearestTarget(self, 2600, true)

    -- Smoothly turn toward target when grounded & not mid-lunge/leap
    if IsValid(target)
        and state ~= WSTATE_UNDERGROUND
        and state ~= WSTATE_LUNGE
        and state ~= WSTATE_LEAP_PREP
        and state ~= WSTATE_LEAP
    then
        local flat = target:GetPos() - self:GetPos()
        flat.z = 0
        if flat:LengthSqr() > 4 then
            local curY = self:GetAngles().y
            local newY = math.ApproachAngle(curY, flat:Angle().y, 145 * dt)
            self:SetAngles(Angle(0, newY, 0))
        end
    end

    -- Phase 2 Wiki Attack: Colossal Full-Body Leap Attack across the battlefield!
    if state == WSTATE_LEAP_PREP then
        if elapsed >= 0.58 then
            self:EnterState(WSTATE_LEAP)
            self:EmitSound("npc/antlion_guard/antlion_guard_charge2.wav", 100, 68, 1.0)
            local ef = EffectData()
            ef:SetOrigin(self:GetPos() + Vector(0, 0, 14))
            ef:SetScale(6.0)
            util.Effect("ThumperDust", ef, true, true)
        end
        return true
    end

    if state == WSTATE_LEAP then
        local dur = 1.25
        local frac = math.Clamp(elapsed / dur, 0, 1)
        local p0 = self:GetLeapStart()
        local p1 = self:GetLeapEnd()
        local arcZ = math.sin(frac * math.pi) * 285
        local curPos = LerpVector(frac, p0, p1) + Vector(0, 0, arcZ)
        self:SetPos(curPos)

        -- Mid-air body crush hit if someone gets slammed directly under the soaring worm!
        if frac >= 0.35 and frac <= 0.85 and not self.DidAttackHit then
            for _, ent in ipairs(ents.FindInSphere(curPos + Vector(0, 0, 65), 115)) do
                if IsValid(ent) and ent ~= self and (ent:IsPlayer() or ent:IsNPC() or ent:IsNextBot()) then
                    if not TBMG_ECHIDNA.ALL_CLASSES[ent:GetClass()] then
                        self.DidAttackHit = true
                        local dmg = DamageInfo()
                        dmg:SetDamage(30)
                        dmg:SetDamageType(DMG_CRUSH)
                        dmg:SetAttacker(self)
                        dmg:SetInflictor(self)
                        ent:TakeDamageInfo(dmg)
                        ent:SetVelocity(self:GetForward() * 380 + Vector(0, 0, 240))
                    end
                end
            end
        end

        if frac >= 1.0 then
            self:SetPos(p1)
            self:SnapToFloor()
            self:EmitSound("ambient/explosions/explode_4.wav", 98, 76, 1.0)
            util.ScreenShake(p1, 14, 6, 1.1, 1400)
            local ef = EffectData()
            ef:SetOrigin(p1 + Vector(0, 0, 12))
            ef:SetScale(7.5)
            util.Effect("ThumperDust", ef, true, true)

            -- Colossal landing slam AoE!
            for _, ent in ipairs(ents.FindInSphere(p1 + Vector(0, 0, 48), 210)) do
                if IsValid(ent) and ent ~= self and (ent:IsPlayer() or ent:IsNPC() or ent:IsNextBot()) then
                    if not TBMG_ECHIDNA.ALL_CLASSES[ent:GetClass()] then
                        local dmg = DamageInfo()
                        dmg:SetDamage(38)
                        dmg:SetDamageType(DMG_CRUSH)
                        dmg:SetAttacker(self)
                        dmg:SetInflictor(self)
                        ent:TakeDamageInfo(dmg)
                        local push = ent:GetPos() - p1
                        push.z = 0
                        if push:LengthSqr() < 1 then push = self:GetForward() end
                        ent:SetVelocity(push:GetNormalized() * 440 + Vector(0, 0, 310))
                    end
                end
            end

            self:EnterState(WSTATE_RECOVER)
            self.NextActionAt = now + 1.15
            self.NextLeapAt = now + math.Rand(7.5, 11.0)
        end
        return true
    end

    if state == WSTATE_WINDUP then
        if elapsed >= 0.58 then
            self:EnterState(WSTATE_LUNGE)
            self:EmitSound("npc/antlion_guard/shove1.wav", 96, 68, 1.0)
        end
        return true
    end

    -- Canyon Crunch (short lunge) & Cliff Crunch (extended long lunge!)
    if state == WSTATE_LUNGE then
        local reach = 235 + self:GetLungeReach() * 235
        if elapsed >= 0.14 and elapsed <= 0.44 and not self.DidAttackHit then
            local hitCenter = self:GetPos() + self:GetForward() * (reach * 0.78) + Vector(0, 0, 88)
            for _, ent in ipairs(ents.FindInSphere(hitCenter, 138)) do
                if IsValid(ent) and ent ~= self and (ent:IsPlayer() or ent:IsNPC() or ent:IsNextBot()) then
                    local cls = ent:GetClass()
                    if not TBMG_ECHIDNA.ALL_CLASSES[cls] then
                        self.DidAttackHit = true
                        if ent:IsPlayer() then
                            if TBMG_ECHIDNA.CanGrabEntity(ent) and TBMG_ECHIDNA.IsEatingAllowed() and math.random() < 0.58 then
                                self:CaptureVictim(ent)
                                return true
                            else
                                local dmg = DamageInfo()
                                dmg:SetDamage((self:GetLungeReach() >= 0.72) and 34 or 28)
                                dmg:SetDamageType(DMG_CRUSH)
                                dmg:SetAttacker(self)
                                dmg:SetInflictor(self)
                                ent:TakeDamageInfo(dmg)
                                ent:SetVelocity(self:GetForward() * 390 + Vector(0, 0, 240))
                                util.ScreenShake(ent:GetPos(), 8, 5, 0.45, 420)
                                self:EmitSound("npc/barnacle/barnacle_crunch2.wav", 92, 72, 1.0)
                            end
                        elseif TBMG_ECHIDNA.CanGrabEntity(ent) then
                            self:CaptureVictim(ent)
                        end
                        break
                    end
                end
            end
        end
        if elapsed >= 0.78 then
            self:EnterState(WSTATE_RECOVER)
            self.NextActionAt = now + 1.15
        end
        return true
    end

    if state == WSTATE_SPIT then
        if elapsed >= 0.42 and not self.DidSpit then
            self.DidSpit = true
            self:FireSalivaSweep(target)
        end
        if elapsed >= 0.95 then
            self:EnterState(WSTATE_RECOVER)
            self.NextActionAt = now + 1.25
        end
        return true
    end

    if state == WSTATE_BURROW_DOWN then
        if elapsed >= 0.88 then
            self:SetSolid(SOLID_NONE)
            self:EnterState(WSTATE_UNDERGROUND)
            self.BurrowEndAt = now + math.Rand(1.6, 2.5)
            self:EmitSound("ambient/levels/citadel/portal_beam_shoot6.wav", 88, 60, 0.85)
            util.ScreenShake(self:GetPos(), 9, 5, 1.0, 1200)
        end
        return true
    end

    if state == WSTATE_UNDERGROUND then
        if IsValid(target) then
            local pos = self:GetPos()
            local tp = target:GetPos()
            local flat = Vector(tp.x - pos.x, tp.y - pos.y, 0)
            local fd = flat:Length()
            if fd > 22 then
                local step = flat:GetNormalized() * math.min(fd, 370 * dt)
                local nextP = pos + step
                local tr = util.TraceLine({
                    start  = nextP + Vector(0, 0, 180),
                    endpos = nextP - Vector(0, 0, 380),
                    filter = self,
                    mask   = MASK_SOLID_BRUSHONLY,
                })
                if tr.Hit then
                    self:SetPos(tr.HitPos)
                end
            end
            if now >= self.NextTremorAt then
                self.NextTremorAt = now + 0.22
                local ef = EffectData()
                ef:SetOrigin(self:GetPos() + Vector(0, 0, 8))
                ef:SetScale(4.2)
                util.Effect("ThumperDust", ef, true, true)
                util.ScreenShake(self:GetPos(), 5, 4, 0.35, 750)
            end
            if fd < 110 or now >= (self.BurrowEndAt or now) then
                self:SetSolid(SOLID_BBOX)
                self:EnterState(WSTATE_SEISMIC_ERUPT)
                self:EmitSound("npc/antlion_guard/antlion_guard_charge2.wav", 100, 66, 1.0)
                util.ScreenShake(self:GetPos(), 13, 6, 1.0, 1300)
                local ef = EffectData()
                ef:SetOrigin(self:GetPos() + Vector(0, 0, 14))
                ef:SetScale(7.0)
                util.Effect("ThumperDust", ef, true, true)
            end
        else
            self:SetSolid(SOLID_BBOX)
            self.BurrowLungesLeft = 0
            self:EnterState(WSTATE_SEISMIC_ERUPT)
        end
        return true
    end

    -- Wiki Seismic Crunch: heavy upward eruption; hitting the player skips remaining burrow lunges!
    if state == WSTATE_SEISMIC_ERUPT then
        if elapsed >= 0.12 and not self.DidAttackHit then
            for _, ent in ipairs(ents.FindInSphere(self:GetPos() + Vector(0, 0, 72), 185)) do
                if IsValid(ent) and ent ~= self and (ent:IsPlayer() or ent:IsNPC() or ent:IsNextBot()) then
                    if not TBMG_ECHIDNA.ALL_CLASSES[ent:GetClass()] then
                        self.DidAttackHit = true
                        -- Wiki rule: successful Seismic Crunch hit cancels remaining burrow lunges & re-emerges!
                        self.BurrowLungesLeft = 0
                        if ent:IsPlayer() and TBMG_ECHIDNA.CanGrabEntity(ent) and TBMG_ECHIDNA.IsEatingAllowed() and math.random() < 0.45 then
                            self:CaptureVictim(ent)
                            return true
                        end
                        local dmg = DamageInfo()
                        dmg:SetDamage(36)
                        dmg:SetDamageType(DMG_CRUSH)
                        dmg:SetAttacker(self)
                        dmg:SetInflictor(self)
                        ent:TakeDamageInfo(dmg)
                        local push = (ent:GetPos() - self:GetPos())
                        push.z = 0
                        if push:LengthSqr() < 1 then push = self:GetForward() end
                        ent:SetVelocity(push:GetNormalized() * 430 + Vector(0, 0, 320))
                    end
                end
            end
        end
        if elapsed >= 0.95 then
            if self.BurrowLungesLeft > 0 and IsValid(target) then
                -- Multi-lunge burrow follow-up!
                self.BurrowLungesLeft = self.BurrowLungesLeft - 1
                self:EnterState(WSTATE_BURROW_DOWN)
                self:EmitSound("npc/antlion/digdown1.wav", 94, 62, 1.0)
            else
                self:EnterState(WSTATE_RECOVER)
                self.NextActionAt = now + 1.25
                self.NextBurrowAt = now + math.Rand(7.0, 10.5)
            end
        end
        return true
    end

    if state == WSTATE_RECOVER then
        if now >= self.NextActionAt then
            self:EnterState(WSTATE_IDLE)
        end
        return true
    end

    -- IDLE decision making (100% wiki moveset!)
    if IsValid(target) and now >= self.NextActionAt then
        -- Phase 2: Colossal Full-Body Leap Attack across the battlefield!
        if self:GetPhase() >= 2 and now >= self.NextLeapAt and dist >= 220 and dist <= 920 then
            if self:StartLeapAttack(target) then
                return true
            end
            self.NextLeapAt = now + 3.0
        end

        -- Phase 2: Multi-Lunge Underground Burrow & Seismic Crunch!
        if self:GetPhase() >= 2 and now >= self.NextBurrowAt and dist > 200 then
            self.BurrowLungesLeft = math.random(1, 2) -- 2 to 3 total eruptions unless Seismic Crunch lands!
            self:EnterState(WSTATE_BURROW_DOWN)
            self:EmitSound("npc/antlion/digdown1.wav", 95, 62, 1.0)
            return true
        end

        if dist <= 465 then
            -- Close (<=300) = Canyon Crunch, Extended (300..465) = Cliff Crunch!
            self:SetLungeReach(math.Clamp((dist - 180) / 285, 0.28, 1.0))
            self:EnterState(WSTATE_WINDUP)
            self:EmitSound("npc/antlion_guard/angry1.wav", 92, 74, 0.95)
        elseif dist <= 1350 then
            -- Mid-long range -> Saliva Spit Sweep (Slimy slow!) OR burrow/leap closer!
            if math.random() < 0.65 then
                self:EnterState(WSTATE_SPIT)
            elseif self:GetPhase() >= 2 and self:StartLeapAttack(target) then
                return true
            else
                self.BurrowLungesLeft = (self:GetPhase() >= 2) and 1 or 0
                self:EnterState(WSTATE_BURROW_DOWN)
                self:EmitSound("npc/antlion/digdown1.wav", 95, 62, 1.0)
            end
        else
            -- Far -> burrow closer!
            self.BurrowLungesLeft = 0
            self:EnterState(WSTATE_BURROW_DOWN)
            self:EmitSound("npc/antlion/digdown1.wav", 95, 62, 1.0)
        end
    end

    return true
end
