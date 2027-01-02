AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- ============================================================================
-- HIGHLAND WORM (ent_tbmg_highland_worm) — Stage 1 Boss (Echidna Wars DX)
--   • Sculpted mossy-green fuzzy giant worm with white spikes & yellow flowers
--     (models/tbmg/echidna/highland_worm.mdl)
--   • Phase 1: Canyon Crunch, Cliff Crunch, Saliva Spit Sweep, NPC Swallow
--   • Phase 2 (<65% HP): Underground Burrow Dive, Tremor Tracking, Seismic Crunch!
-- ============================================================================

local MODEL = "models/tbmg/echidna/highland_worm.mdl"
local MAX_HP = 1000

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

function ENT:SnapToFloor()
    local pos = self:GetPos()
    local tr = util.TraceLine({
        start  = pos + Vector(0, 0, 96),
        endpos = pos - Vector(0, 0, 512),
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
    self:PhysicsInitBox(Vector(-48, -48, 0), Vector(58, 48, 162))
    self:SetSolid(SOLID_BBOX)
    self:SetMoveType(MOVETYPE_NONE)
    self:SetCollisionBounds(Vector(-48, -48, 0), Vector(58, 48, 162))
    self:SetCollisionGroup(COLLISION_GROUP_NPC)

    self:SetMaxHealth(MAX_HP)
    self:SetHealth(MAX_HP)
    self:SetBossMaxHealth(MAX_HP)
    self:SetBossHealth(MAX_HP)
    self:SetPhase(1)
    self:SetWormState(WSTATE_IDLE)
    self:SetStateStart(CurTime())
    self:SetLungeReach(1.0)
    self:SetStruggleCount(0)
    self:SetStruggleNeeded(10)

    self.IsDead = false
    self.NextActionAt = CurTime() + 1.2
    self.NextBurrowAt = CurTime() + 6.0
    self.NextTremorAt = 0
    self.NextChewTick = 0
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
    self:EmitSound("npc/antlion_guard/antlion_guard_pain" .. math.random(1, 2) .. ".wav", 80, math.random(82, 96), 0.7)

    if self:GetPhase() == 1 and self:Health() <= MAX_HP * 0.65 then
        self:SetPhase(2)
        self:EmitSound("npc/antlion_guard/angry1.wav", 95, 78, 1.0)
        util.ScreenShake(self:GetPos(), 8, 5, 1.2, 900)
        self.NextBurrowAt = CurTime() + 1.5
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
        self:SetStruggleNeeded(10)
        ent:SetNWBool("TBMG_EchidnaTrapped", true)
        ent:SetNWEntity("TBMG_EchidnaCaptor", self)
        ent:SetNWString("TBMG_EchidnaTrapLabel", "HIGHLAND WORM — TRAPPED IN MAW!")
        ent:SetNoDraw(true)
        ent:DrawViewModel(false)
        ent:SetMoveType(MOVETYPE_NONE)
        ent:SetPos(self:GetPos() + self:GetForward() * 48 + Vector(0, 0, 118))
        self.NextChewTick = CurTime() + 0.75
        self:EnterState(WSTATE_HOLDING)
        self:EmitSound("npc/barnacle/barnacle_gulp1.wav", 88, 78, 1.0)
    else
        -- Faithful trivia: Highland Worm quickly swallows enemy NPCs!
        self:EmitSound("npc/barnacle/barnacle_gulp2.wav", 90, 75, 1.0)
        local ef = EffectData()
        ef:SetOrigin(ent:GetPos() + Vector(0, 0, 32))
        util.Effect("BloodImpact", ef, true, true)
        local dmg = DamageInfo()
        dmg:SetDamage(math.max(ent:Health() + 100, 500))
        dmg:SetDamageType(DMG_CRUSH)
        dmg:SetAttacker(self)
        dmg:SetInflictor(self)
        ent:TakeDamageInfo(dmg)
        if IsValid(ent) then SafeRemoveEntity(ent) end
        self:SetHealth(math.min(MAX_HP, self:Health() + 45))
        self:SetBossHealth(self:Health())
    end
end

function ENT:OnVictimStruggle(ply, key)
    if self:GetWormState() ~= WSTATE_HOLDING then return end
    if ply ~= self:GetTrappedVictim() then return end
    local c = self:GetStruggleCount() + 1
    self:SetStruggleCount(c)
    self:SetFlinchEnd(CurTime() + 0.14)
    self:EmitSound("physics/flesh/flesh_squishy_impact_hard" .. math.random(1, 4) .. ".wav", 82, math.random(90, 115), 0.9)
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
            local ejectPos = self:GetPos() + self:GetForward() * 115 + Vector(0, 0, 48)
            local tr = util.TraceHull({
                start  = self:GetPos() + Vector(0, 0, 90),
                endpos = ejectPos,
                mins   = Vector(-16, -16, 0),
                maxs   = Vector(16, 16, 72),
                filter = { self, vic },
                mask   = MASK_SOLID_BRUSHONLY,
            })
            vic:SetPos(tr.HitPos)
            vic:SetVelocity(self:GetForward() * 340 + Vector(0, 0, 220))
            vic._tbmgEchidnaEscapeImmunity = CurTime() + 3.5
        end
    end
    if not silent and not self.IsDead then
        self:EmitSound("npc/antlion_guard/angry2.wav", 88, 92, 0.9)
        self:EnterState(WSTATE_RECOVER)
        self.NextActionAt = CurTime() + 1.6
    end
end

function ENT:FireSalivaSweep(target)
    if not IsValid(target) then return end
    local mouthPos = self:GetPos() + self:GetForward() * 68 + Vector(0, 0, 134)
    local toT = (target:GetPos() + Vector(0, 0, 36) - mouthPos)
    local baseAng = toT:Angle()
    self:EmitSound("npc/antlion/attack_single" .. math.random(1, 3) .. ".wav", 88, 72, 1.0)

    for _, yawOff in ipairs({ -14, 0, 14 }) do
        local spit = ents.Create("grenade_spit")
        if IsValid(spit) then
            local ang = Angle(math.Clamp(baseAng.p - 8, -35, 25), baseAng.y + yawOff, 0)
            spit:SetPos(mouthPos)
            spit:SetAngles(ang)
            spit:SetOwner(self)
            spit:Spawn()
            spit:SetVelocity(ang:Forward() * 760 + Vector(0, 0, 140))
        end
    end
end

function ENT:Die(dmginfo)
    if self.IsDead then return end
    self.IsDead = true
    self:ReleaseTrappedVictim(false, true)
    self:SetBossHealth(0)
    self:EnterState(WSTATE_DEAD)
    self:SetSolid(SOLID_NONE)
    self:EmitSound("npc/antlion_guard/antlion_guard_die" .. math.random(1, 2) .. ".wav", 95, 76, 1.0)
    util.ScreenShake(self:GetPos(), 10, 6, 1.5, 1100)
    SafeRemoveEntityDelayed(self, 5.0)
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
        vic:SetPos(self:GetPos() + self:GetForward() * 48 + Vector(0, 0, 118))
        if now >= self.NextChewTick then
            self.NextChewTick = now + 0.85
            self:EmitSound("npc/barnacle/barnacle_crunch" .. math.random(2, 3) .. ".wav", 84, 82, 0.9)
            local dmg = DamageInfo()
            dmg:SetDamage(9)
            dmg:SetDamageType(DMG_CRUSH)
            dmg:SetAttacker(self)
            dmg:SetInflictor(self)
            vic:TakeDamageInfo(dmg)
        end
        return true
    end

    local target, dist = TBMG_ECHIDNA.FindNearestTarget(self, 1800, true)

    -- Smoothly turn toward target when above ground
    if IsValid(target) and state ~= WSTATE_UNDERGROUND and state ~= WSTATE_LUNGE then
        local flat = target:GetPos() - self:GetPos()
        flat.z = 0
        if flat:LengthSqr() > 4 then
            local curY = self:GetAngles().y
            local newY = math.ApproachAngle(curY, flat:Angle().y, 160 * dt)
            self:SetAngles(Angle(0, newY, 0))
        end
    end

    if state == WSTATE_WINDUP then
        if elapsed >= 0.55 then
            self:EnterState(WSTATE_LUNGE)
            self:EmitSound("npc/antlion_guard/shove1.wav", 92, 74, 1.0)
        end
        return true
    end

    if state == WSTATE_LUNGE then
        local reach = 145 + self:GetLungeReach() * 115
        if elapsed >= 0.14 and elapsed <= 0.42 and not self.DidAttackHit then
            local hitCenter = self:GetPos() + self:GetForward() * (reach * 0.72) + Vector(0, 0, 56)
            for _, ent in ipairs(ents.FindInSphere(hitCenter, 96)) do
                if IsValid(ent) and ent ~= self and (ent:IsPlayer() or ent:IsNPC() or ent:IsNextBot()) then
                    local cls = ent:GetClass()
                    if cls ~= "ent_tbmg_highland_worm" and cls ~= "ent_tbmg_queen_bee" and cls ~= "ent_tbmg_killer_bee" and cls ~= "ent_tbmg_ouroboros" then
                        self.DidAttackHit = true
                        if ent:IsPlayer() then
                            if TBMG_ECHIDNA.CanGrabEntity(ent) and TBMG_ECHIDNA.IsEatingAllowed() and math.random() < 0.60 then
                                self:CaptureVictim(ent)
                                return true
                            else
                                local dmg = DamageInfo()
                                dmg:SetDamage(26)
                                dmg:SetDamageType(DMG_CRUSH)
                                dmg:SetAttacker(self)
                                dmg:SetInflictor(self)
                                ent:TakeDamageInfo(dmg)
                                ent:SetVelocity(self:GetForward() * 320 + Vector(0, 0, 210))
                                util.ScreenShake(ent:GetPos(), 6, 5, 0.4, 300)
                                self:EmitSound("npc/barnacle/barnacle_crunch2.wav", 88, 80, 1.0)
                            end
                        elseif TBMG_ECHIDNA.CanGrabEntity(ent) then
                            self:CaptureVictim(ent)
                        end
                        break
                    end
                end
            end
        end
        if elapsed >= 0.75 then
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
            self.NextActionAt = now + 1.3
        end
        return true
    end

    if state == WSTATE_BURROW_DOWN then
        if elapsed >= 0.85 then
            self:SetSolid(SOLID_NONE)
            self:EnterState(WSTATE_UNDERGROUND)
            self.BurrowEndAt = now + math.Rand(1.8, 2.8)
            self:EmitSound("ambient/levels/citadel/portal_beam_shoot6.wav", 85, 65, 0.8)
            util.ScreenShake(self:GetPos(), 7, 5, 1.0, 900)
        end
        return true
    end

    if state == WSTATE_UNDERGROUND then
        if IsValid(target) then
            local pos = self:GetPos()
            local tp = target:GetPos()
            local flat = Vector(tp.x - pos.x, tp.y - pos.y, 0)
            local fd = flat:Length()
            if fd > 18 then
                local step = flat:GetNormalized() * math.min(fd, 310 * dt)
                local nextP = pos + step
                local tr = util.TraceLine({
                    start  = nextP + Vector(0, 0, 160),
                    endpos = nextP - Vector(0, 0, 320),
                    filter = self,
                    mask   = MASK_SOLID_BRUSHONLY,
                })
                if tr.Hit then
                    self:SetPos(tr.HitPos)
                end
            end
            if now >= self.NextTremorAt then
                self.NextTremorAt = now + 0.25
                local ef = EffectData()
                ef:SetOrigin(self:GetPos() + Vector(0, 0, 6))
                ef:SetScale(2.6)
                util.Effect("ThumperDust", ef, true, true)
                util.ScreenShake(self:GetPos(), 4, 4, 0.35, 550)
            end
            if fd < 85 or now >= (self.BurrowEndAt or now) then
                self:SetSolid(SOLID_BBOX)
                self:EnterState(WSTATE_SEISMIC_ERUPT)
                self:EmitSound("npc/antlion_guard/antlion_guard_charge2.wav", 95, 72, 1.0)
                util.ScreenShake(self:GetPos(), 11, 6, 0.9, 1000)
                local ef = EffectData()
                ef:SetOrigin(self:GetPos() + Vector(0, 0, 12))
                ef:SetScale(5.5)
                util.Effect("ThumperDust", ef, true, true)
            end
        else
            self:SetSolid(SOLID_BBOX)
            self:EnterState(WSTATE_SEISMIC_ERUPT)
        end
        return true
    end

    if state == WSTATE_SEISMIC_ERUPT then
        if elapsed >= 0.12 and not self.DidAttackHit then
            self.DidAttackHit = true
            for _, ent in ipairs(ents.FindInSphere(self:GetPos() + Vector(0, 0, 48), 140)) do
                if IsValid(ent) and ent ~= self and (ent:IsPlayer() or ent:IsNPC() or ent:IsNextBot()) then
                    local cls = ent:GetClass()
                    if cls ~= "ent_tbmg_highland_worm" then
                        local dmg = DamageInfo()
                        dmg:SetDamage(32)
                        dmg:SetDamageType(DMG_CRUSH)
                        dmg:SetAttacker(self)
                        dmg:SetInflictor(self)
                        ent:TakeDamageInfo(dmg)
                        local push = (ent:GetPos() - self:GetPos())
                        push.z = 0
                        if push:LengthSqr() < 1 then push = self:GetForward() end
                        ent:SetVelocity(push:GetNormalized() * 380 + Vector(0, 0, 280))
                    end
                end
            end
        end
        if elapsed >= 0.95 then
            self:EnterState(WSTATE_RECOVER)
            self.NextActionAt = now + 1.2
            self.NextBurrowAt = now + math.Rand(6.5, 9.5)
        end
        return true
    end

    if state == WSTATE_RECOVER then
        if now >= self.NextActionAt then
            self:EnterState(WSTATE_IDLE)
        end
        return true
    end

    -- IDLE decision making
    if IsValid(target) and now >= self.NextActionAt then
        -- Phase 2: periodic Seismic Burrow ambush (or if player is far away!)
        if self:GetPhase() >= 2 and now >= self.NextBurrowAt and dist > 180 then
            self:EnterState(WSTATE_BURROW_DOWN)
            self:EmitSound("npc/antlion/digdown1.wav", 92, 68, 1.0)
            return true
        end

        if dist <= 270 then
            -- Close -> Canyon Crunch or extended Cliff Crunch!
            self:SetLungeReach(math.Clamp((dist - 110) / 160, 0.25, 1.0))
            self:EnterState(WSTATE_WINDUP)
            self:EmitSound("npc/antlion_guard/angry1.wav", 86, 82, 0.9)
        elseif dist <= 950 then
            -- Mid-range -> Saliva Spit Sweep OR burrow-reposition!
            if math.random() < 0.65 then
                self:EnterState(WSTATE_SPIT)
            else
                self:EnterState(WSTATE_BURROW_DOWN)
                self:EmitSound("npc/antlion/digdown1.wav", 92, 68, 1.0)
            end
        else
            -- Far -> burrow closer!
            self:EnterState(WSTATE_BURROW_DOWN)
            self:EmitSound("npc/antlion/digdown1.wav", 92, 68, 1.0)
        end
    end

    return true
end
