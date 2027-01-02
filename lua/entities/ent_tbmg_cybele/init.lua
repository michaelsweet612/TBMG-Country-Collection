AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- ============================================================================
-- CYBELE (ent_tbmg_cybele) — Snow-White Winged Alien Predator (Echidna Wars DX)
--   • Authentic 380 HP agile predator & the ONLY enemy in Echidna Wars DX
--     that inflicts true Poison DoT (draining down to min 1 HP!):
--       - Tail Venom Spit (`ProjKind = 7`, applies Poison DoT!)
--       - Glide & Aerial Body Drop Ambush (leaps high with wings spread and
--         slams straight onto target!)
--       - Feral Pounce & Bulb-Tail Suction Grab (`BeginMobTrap`, 9 struggles,
--         inflicts Poison on capture!)
-- ============================================================================

local MODEL = "models/tbmg/echidna/cybele.mdl"
local ST_STALK, ST_VENOM, ST_GLIDE, ST_POUNCE, ST_HOLD, ST_DEAD = 0, 1, 2, 3, 4, 5

function ENT:SnapToFloor()
    local gz, hit = TBMG_ECHIDNA.GetGroundZ(self, self:GetPos(), 110, 480)
    if hit then self:SetPos(Vector(self:GetPos().x, self:GetPos().y, gz)) end
end

function ENT:Initialize()
    util.PrecacheModel(MODEL)
    self:SetModel(MODEL)
    self:PhysicsInitBox(Vector(-38, -32, 0), Vector(34, 32, 108))
    self:SetSolid(SOLID_BBOX)
    self:SetMoveType(MOVETYPE_NONE)
    self:SetCollisionBounds(Vector(-38, -32, 0), Vector(34, 32, 108))
    self:SetCollisionGroup(COLLISION_GROUP_NPC)

    self:SetMaxHealth(380)
    self:SetHealth(380)
    self:SetMobState(ST_STALK)
    self:SetStateStart(CurTime())
    self:SetStruggleNeeded(9)
    self.IsDead = false
    self.NextActionAt = CurTime() + 1.0
    self.NextVenomAt = CurTime() + 2.2
    self.NextGlideAt = CurTime() + 4.0
    self.NextTickAt = 0
    self.GlideStart = Vector(0, 0, 0)
    self.GlideEnd = Vector(0, 0, 0)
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
    self:EmitSound("npc/fast_zombie/wake1.wav", 78, math.random(138, 158), 0.78)
    if self:Health() <= 0 then self:Die(dmginfo) end
end

function ENT:OnVictimStruggle(ply)
    if self:GetMobState() ~= ST_HOLD or ply ~= self:GetTrappedVictim() then return end
    local c = self:GetStruggleCount() + 1
    self:SetStruggleCount(c)
    self:EmitSound("physics/flesh/flesh_squishy_impact_hard" .. math.random(1, 4) .. ".wav", 78, 125, 0.85)
    if c >= self:GetStruggleNeeded() then
        self:ReleaseTrappedVictim(true, false)
    end
end

function ENT:ReleaseTrappedVictim(escaped, silent)
    TBMG_ECHIDNA.ReleaseMobTrap(self, escaped, { pushFwd = 300, pushUp = 210, ejectDist = 92 })
    if not silent and not self.IsDead then
        self:SnapToFloor()
        self:EnterState(ST_STALK)
        self.NextActionAt = CurTime() + 1.4
    end
end

function ENT:Die(dmginfo)
    if self.IsDead then return end
    self.IsDead = true
    self:ReleaseTrappedVictim(false, true)
    self:SnapToFloor()
    self:EnterState(ST_DEAD)
    self:SetSolid(SOLID_NONE)
    self:EmitSound("npc/stalker/go_alert2a.wav", 84, 132, 0.88)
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
        vic:SetPos(pos + self:GetForward() * 24 + Vector(0, 0, 52))
        if now >= self.NextTickAt then
            self.NextTickAt = now + 0.82
            local dmg = DamageInfo()
            dmg:SetDamage(9)
            dmg:SetDamageType(DMG_POISON)
            dmg:SetAttacker(self)
            dmg:SetInflictor(self)
            vic:TakeDamageInfo(dmg)
            if vic:IsPlayer() then
                TBMG_ECHIDNA.ApplyPoisonDebuff(vic, self, 6.0)
            end
            self:EmitSound("npc/barnacle/barnacle_tongue_pull1.wav", 80, 132, 0.85)
        end
        return true
    end

    local target, dist = TBMG_ECHIDNA.FindNearestTarget(self, 1750, true)
    if IsValid(target) and state ~= ST_GLIDE then
        local flat = target:GetPos() - pos
        flat.z = 0
        if flat:LengthSqr() > 4 then
            self:SetAngles(Angle(0, math.ApproachAngle(self:GetAngles().y, flat:Angle().y, 260 * dt), 0))
        end
    end

    -- Wiki signature: Tail Venom Spit (`ProjKind = 7`, inflicts true Poison DoT!)
    if state == ST_VENOM then
        if elapsed >= 0.42 and not self.DidHit and IsValid(target) then
            self.DidHit = true
            local muzzle = pos + self:GetForward() * 18 + Vector(0, 0, 96)
            local toT = (target:GetPos() + Vector(0, 0, 36)) - muzzle
            local distT = math.max(120, toT:Length())
            local flight = math.Clamp(distT / 640, 0.25, 0.95)
            local vel = Vector(toT.x / flight, toT.y / flight, (toT.z + 0.5 * 280 * flight * flight) / flight)
            TBMG_ECHIDNA.FireProjectile(self, 7, muzzle, vel)
            self:EmitSound("npc/antlion_grub/squashed.wav", 82, 135, 0.9)
        end
        if elapsed >= 0.88 then
            self:EnterState(ST_STALK)
            self.NextActionAt = now + 1.15
            self.NextVenomAt = now + math.Rand(3.6, 5.8)
        end
        return true
    end

    -- Wiki signature: Glide & Aerial Body Drop Ambush (leaps high w/ wings spread -> slams onto victim!)
    if state == ST_GLIDE then
        local dur = 0.92
        local f = math.Clamp(elapsed / dur, 0, 1)
        local arc = math.sin(f * math.pi) * 185
        local p = LerpVector(f, self.GlideStart, self.GlideEnd)
        p.z = p.z + arc
        self:SetPos(p)

        if f >= 0.96 and not self.DidHit then
            self.DidHit = true
            self:SnapToFloor()
            local landPos = self:GetPos()
            self:EmitSound("physics/body/body_medium_impact_hard6.wav", 86, 98, 0.95)
            local ef = EffectData()
            ef:SetOrigin(landPos)
            ef:SetScale(2.0)
            util.Effect("ThumperDust", ef, true, true)

            for _, ent in ipairs(ents.FindInSphere(landPos + Vector(0, 0, 28), 112)) do
                if IsValid(ent) and ent ~= self
                    and ((ent:IsPlayer() and ent:Alive() and ent:GetMoveType() ~= MOVETYPE_NOCLIP)
                    or ((ent:IsNPC() or ent:IsNextBot()) and ent:Health() > 0 and not TBMG_ECHIDNA.ALL_CLASSES[ent:GetClass()]))
                then
                    if ent:IsPlayer() and math.random() < 0.55
                        and TBMG_ECHIDNA.BeginMobTrap(self, ent, "CYBELE — SNARED BY POISON BULB-TAIL!", 9, Vector(24, 0, 52))
                    then
                        TBMG_ECHIDNA.ApplyPoisonDebuff(ent, self, 7.5)
                        self.NextTickAt = now + 0.72
                        self:EnterState(ST_HOLD)
                        return true
                    else
                        local dmg = DamageInfo()
                        dmg:SetDamage(25)
                        dmg:SetDamageType(DMG_POISON)
                        dmg:SetAttacker(self)
                        dmg:SetInflictor(self)
                        ent:TakeDamageInfo(dmg)
                        if ent:IsPlayer() then
                            TBMG_ECHIDNA.ApplyPoisonDebuff(ent, self, 7.0)
                        end
                        local push = ent:GetPos() - landPos
                        push.z = 0
                        if push:LengthSqr() > 4 then
                            ent:SetVelocity(push:GetNormalized() * 340 + Vector(0, 0, 210))
                        end
                    end
                end
            end
        end
        if elapsed >= dur + 0.25 then
            self:SnapToFloor()
            self:EnterState(ST_STALK)
            self.NextActionAt = now + 1.3
            self.NextGlideAt = now + math.Rand(5.0, 7.5)
        end
        return true
    end

    -- Feral Pounce & Bulb-Tail Suction Grab
    if state == ST_POUNCE then
        if elapsed >= 0.20 and not self.DidHit and IsValid(target) and pos:Distance(target:GetPos()) < 108 then
            self.DidHit = true
            if target:IsPlayer() and math.random() < 0.58
                and TBMG_ECHIDNA.BeginMobTrap(self, target, "CYBELE — SNARED BY POISON BULB-TAIL!", 9, Vector(24, 0, 52))
            then
                TBMG_ECHIDNA.ApplyPoisonDebuff(target, self, 7.5)
                self.NextTickAt = now + 0.72
                self:EnterState(ST_HOLD)
                self:EmitSound("npc/fast_zombie/claw_strike2.wav", 82, 134, 0.9)
                return true
            else
                local dmg = DamageInfo()
                dmg:SetDamage(21)
                dmg:SetDamageType(DMG_POISON)
                dmg:SetAttacker(self)
                dmg:SetInflictor(self)
                target:TakeDamageInfo(dmg)
                if target:IsPlayer() then
                    TBMG_ECHIDNA.ApplyPoisonDebuff(target, self, 7.0)
                end
                target:SetVelocity(self:GetForward() * 300 + Vector(0, 0, 175))
                self:EmitSound("npc/fast_zombie/claw_strike3.wav", 82, 130, 0.9)
            end
        end
        if elapsed >= 0.68 then
            self:EnterState(ST_STALK)
            self.NextActionAt = now + 1.05
        end
        return true
    end

    -- Agile stalk
    if IsValid(target) then
        local flat = target:GetPos() - pos
        flat.z = 0
        local fd = flat:Length()
        if fd > 84 then
            local nextP = pos + flat:GetNormalized() * (255 * dt)
            local tr = util.TraceHull({
                start = pos + Vector(0, 0, 36),
                endpos = nextP + Vector(0, 0, 36),
                mins = Vector(-24, -24, -30),
                maxs = Vector(24, 24, 30),
                filter = self,
                mask = MASK_SOLID_BRUSHONLY,
            })
            if not tr.Hit then
                local gz, hitG = TBMG_ECHIDNA.GetGroundZ(self, nextP, 80, 180)
                if hitG then self:SetPos(Vector(nextP.x, nextP.y, gz)) end
            end
        end

        if now >= self.NextActionAt then
            if fd <= 105 then
                self:EnterState(ST_POUNCE)
                self:EmitSound("npc/fast_zombie/fz_scream1.wav", 76, 152, 0.72)
            elseif fd >= 190 and fd <= 560 and now >= self.NextGlideAt then
                self.GlideStart = pos
                local landZ = TBMG_ECHIDNA.GetGroundZ(self, target:GetPos(), 110, 420)
                self.GlideEnd = Vector(target:GetPos().x, target:GetPos().y, landZ)
                self:SetAngles(Angle(0, flat:Angle().y, 0))
                self:EnterState(ST_GLIDE)
                self:EmitSound("npc/crow/flap2.wav", 84, 88, 0.92)
            elseif fd >= 170 and fd <= 840 and now >= self.NextVenomAt then
                self:EnterState(ST_VENOM)
                self:EmitSound("npc/antlion/idle4.wav", 78, 156, 0.8)
            end
        end
    end
    return true
end
