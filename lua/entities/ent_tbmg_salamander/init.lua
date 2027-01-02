AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- ============================================================================
-- SALAMANDER (ent_tbmg_salamander) — Cerulean Giant Axolotl / Salamander
--   • Wiki-accurate heavy amphibious predator (460 HP):
--       - Wide-Maw Chomp Bite capture (telegraphed jaw snap, 9 struggles,
--         leaves Slimy debuff on escape!)
--       - Head-Pull Belly Slide Rush (450u/s slippery ground slide knocking
--         victims back + coating them in Slimy mucus!)
--       - Venomous Mucus Tail Whip (wide 130u tail sweep applying Slimy + 22 dmg)
-- ============================================================================

local MODEL = "models/tbmg/echidna/salamander.mdl"
local ST_PROWL, ST_SLIDE, ST_WHIP, ST_CHOMP, ST_HOLD, ST_DEAD = 0, 1, 2, 3, 4, 5

function ENT:SnapToFloor()
    local gz, hit = TBMG_ECHIDNA.GetGroundZ(self, self:GetPos(), 110, 480)
    if hit then self:SetPos(Vector(self:GetPos().x, self:GetPos().y, gz)) end
end

function ENT:Initialize()
    util.PrecacheModel(MODEL)
    self:SetModel(MODEL)
    self:PhysicsInitBox(Vector(-90, -34, 0), Vector(64, 34, 56))
    self:SetSolid(SOLID_BBOX)
    self:SetMoveType(MOVETYPE_NONE)
    self:SetCollisionBounds(Vector(-90, -34, 0), Vector(64, 34, 56))
    self:SetCollisionGroup(COLLISION_GROUP_NPC)

    self:SetMaxHealth(460)
    self:SetHealth(460)
    self:SetMobState(ST_PROWL)
    self:SetStateStart(CurTime())
    self:SetStruggleNeeded(9)
    self.IsDead = false
    self.NextActionAt = CurTime() + 1.0
    self.NextSlideAt = CurTime() + 2.4
    self.NextTickAt = 0
    self.SlideDir = Vector(1, 0, 0)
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
    self:EmitSound("npc/antlion_guard/antlion_guard_pain1.wav", 80, math.random(125, 145), 0.78)
    if self:Health() <= 0 then self:Die(dmginfo) end
end

function ENT:OnVictimStruggle(ply)
    if self:GetMobState() ~= ST_HOLD or ply ~= self:GetTrappedVictim() then return end
    local c = self:GetStruggleCount() + 1
    self:SetStruggleCount(c)
    self:EmitSound("physics/flesh/flesh_squishy_impact_hard" .. math.random(1, 4) .. ".wav", 80, 108, 0.9)
    if c >= self:GetStruggleNeeded() then
        self:ReleaseTrappedVictim(true, false)
    end
end

function ENT:ReleaseTrappedVictim(escaped, silent)
    TBMG_ECHIDNA.ReleaseMobTrap(self, escaped, {
        pushFwd = 310,
        pushUp = 210,
        ejectDist = 104,
        slimyOnEscape = 4.0,
    })
    if not silent and not self.IsDead then
        self:EnterState(ST_PROWL)
        self.NextActionAt = CurTime() + 1.5
    end
end

function ENT:Die(dmginfo)
    if self.IsDead then return end
    self.IsDead = true
    self:ReleaseTrappedVictim(false, true)
    self:EnterState(ST_DEAD)
    self:SetSolid(SOLID_NONE)
    self:EmitSound("npc/antlion_guard/antlion_guard_die1.wav", 84, 128, 0.88)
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

    if state == ST_HOLD then
        local vic = self:GetTrappedVictim()
        if not IsValid(vic) or not vic:Alive() then
            self:ReleaseTrappedVictim(false, false)
            return true
        end
        vic:SetPos(pos + self:GetForward() * 48 + Vector(0, 0, 26))
        if now >= self.NextTickAt then
            self.NextTickAt = now + 0.82
            local dmg = DamageInfo()
            dmg:SetDamage(10)
            dmg:SetDamageType(DMG_CRUSH)
            dmg:SetAttacker(self)
            dmg:SetInflictor(self)
            vic:TakeDamageInfo(dmg)
            self:EmitSound("npc/barnacle/barnacle_crunch2.wav", 82, 92, 0.9)
        end
        return true
    end

    local target, dist = TBMG_ECHIDNA.FindNearestTarget(self, 1650, true)
    if IsValid(target) and state ~= ST_SLIDE then
        local flat = target:GetPos() - pos
        flat.z = 0
        if flat:LengthSqr() > 4 then
            self:SetAngles(Angle(0, math.ApproachAngle(self:GetAngles().y, flat:Angle().y, 190 * dt), 0))
        end
    end

    -- Wiki signature: Head-Pull Belly Slide Rush (450u/s slippery ground slide!)
    if state == ST_SLIDE then
        if elapsed >= 0.28 and elapsed <= 0.92 then
            local nextP = pos + self.SlideDir * (450 * dt)
            local tr = util.TraceHull({
                start = pos + Vector(0, 0, 32),
                endpos = nextP + Vector(0, 0, 32),
                mins = Vector(-34, -34, -26),
                maxs = Vector(34, 34, 26),
                filter = self,
                mask = MASK_SOLID_BRUSHONLY,
            })
            if not tr.Hit then
                local gz, hitG = TBMG_ECHIDNA.GetGroundZ(self, nextP, 90, 200)
                if hitG then
                    pos = Vector(nextP.x, nextP.y, gz)
                    self:SetPos(pos)
                end
            end

            if not self.DidHit then
                for _, ent in ipairs(ents.FindInSphere(pos + self.SlideDir * 44 + Vector(0, 0, 24), 72)) do
                    if IsValid(ent) and ent ~= self
                        and ((ent:IsPlayer() and ent:Alive() and ent:GetMoveType() ~= MOVETYPE_NOCLIP)
                        or ((ent:IsNPC() or ent:IsNextBot()) and ent:Health() > 0 and not TBMG_ECHIDNA.ALL_CLASSES[ent:GetClass()]))
                    then
                        self.DidHit = true
                        local dmg = DamageInfo()
                        dmg:SetDamage(26)
                        dmg:SetDamageType(DMG_CLUB)
                        dmg:SetAttacker(self)
                        dmg:SetInflictor(self)
                        ent:TakeDamageInfo(dmg)
                        ent:SetVelocity(self.SlideDir * 420 + Vector(0, 0, 220))
                        if ent:IsPlayer() then
                            TBMG_ECHIDNA.ApplySlimyDebuff(ent, 4.2)
                        end
                        self:EmitSound("physics/flesh/flesh_squishy_impact_hard2.wav", 86, 86, 0.95)
                        break
                    end
                end
            end
        end
        if elapsed >= 1.15 then
            self:EnterState(ST_PROWL)
            self.NextActionAt = now + 1.25
            self.NextSlideAt = now + math.Rand(4.0, 6.2)
        end
        return true
    end

    -- Venomous Mucus Tail Whip (130u wide sweep + Slimy!)
    if state == ST_WHIP then
        if elapsed >= 0.30 and not self.DidHit then
            self.DidHit = true
            self:EmitSound("npc/vort/claw_swing1.wav", 84, 82, 0.92)
            for _, ent in ipairs(ents.FindInSphere(pos + Vector(0, 0, 28), 132)) do
                if IsValid(ent) and ent ~= self
                    and ((ent:IsPlayer() and ent:Alive() and ent:GetMoveType() ~= MOVETYPE_NOCLIP)
                    or ((ent:IsNPC() or ent:IsNextBot()) and ent:Health() > 0 and not TBMG_ECHIDNA.ALL_CLASSES[ent:GetClass()]))
                then
                    local dmg = DamageInfo()
                    dmg:SetDamage(22)
                    dmg:SetDamageType(DMG_CLUB)
                    dmg:SetAttacker(self)
                    dmg:SetInflictor(self)
                    ent:TakeDamageInfo(dmg)
                    local push = (ent:GetPos() - pos)
                    push.z = 0
                    if push:LengthSqr() > 4 then
                        ent:SetVelocity(push:GetNormalized() * 340 + Vector(0, 0, 185))
                    end
                    if ent:IsPlayer() then
                        TBMG_ECHIDNA.ApplySlimyDebuff(ent, 3.6)
                    end
                end
            end
        end
        if elapsed >= 0.78 then
            self:EnterState(ST_PROWL)
            self.NextActionAt = now + 1.2
        end
        return true
    end

    -- Telegraphed Wide-Maw Chomp Bite (capture or heavy mucus bite!)
    if state == ST_CHOMP then
        if elapsed >= 0.38 and not self.DidHit and IsValid(target) then
            local biteCenter = pos + self:GetForward() * 56
            if biteCenter:Distance(target:GetPos()) < 96 then
                self.DidHit = true
                if target:IsPlayer() and math.random() < 0.62
                    and TBMG_ECHIDNA.BeginMobTrap(self, target, "SALAMANDER — CAUGHT IN WIDE MAW!", 9, Vector(48, 0, 26))
                then
                    self.NextTickAt = now + 0.75
                    self:EnterState(ST_HOLD)
                    self:EmitSound("npc/barnacle/barnacle_gulp2.wav", 86, 86, 0.95)
                    return true
                else
                    local dmg = DamageInfo()
                    dmg:SetDamage(28)
                    dmg:SetDamageType(DMG_CRUSH)
                    dmg:SetAttacker(self)
                    dmg:SetInflictor(self)
                    target:TakeDamageInfo(dmg)
                    target:SetVelocity(self:GetForward() * 310 + Vector(0, 0, 175))
                    if target:IsPlayer() then
                        TBMG_ECHIDNA.ApplySlimyDebuff(target, 4.0)
                    end
                    self:EmitSound("npc/barnacle/barnacle_crunch3.wav", 84, 92, 0.92)
                end
            end
        end
        if elapsed >= 0.85 then
            self:EnterState(ST_PROWL)
            self.NextActionAt = now + 1.25
        end
        return true
    end

    -- Heavy amphibious prowl
    if IsValid(target) then
        local flat = target:GetPos() - pos
        flat.z = 0
        local fd = flat:Length()
        if fd > 98 then
            local nextP = pos + flat:GetNormalized() * (175 * dt)
            local tr = util.TraceHull({
                start = pos + Vector(0, 0, 32),
                endpos = nextP + Vector(0, 0, 32),
                mins = Vector(-34, -34, -26),
                maxs = Vector(34, 34, 26),
                filter = self,
                mask = MASK_SOLID_BRUSHONLY,
            })
            if not tr.Hit then
                local gz, hitG = TBMG_ECHIDNA.GetGroundZ(self, nextP, 80, 180)
                if hitG then self:SetPos(Vector(nextP.x, nextP.y, gz)) end
            end
        end

        if now >= self.NextActionAt then
            if fd <= 118 then
                if math.random() < 0.60 then
                    self:EnterState(ST_CHOMP)
                    self:EmitSound("npc/antlion_guard/angry1.wav", 82, 132, 0.85)
                else
                    self:EnterState(ST_WHIP)
                    self:EmitSound("npc/vort/claw_swing2.wav", 80, 88, 0.85)
                end
            elseif fd >= 160 and fd <= 560 and now >= self.NextSlideAt then
                self.SlideDir = flat:GetNormalized()
                self:SetAngles(Angle(0, self.SlideDir:Angle().y, 0))
                self:EnterState(ST_SLIDE)
                self:EmitSound("physics/surfaces/underwater_impact_bullet1.wav", 84, 92, 0.9)
            end
        end
    end
    return true
end
