AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- ============================================================================
-- LAMIA MAGE (ent_tbmg_lamia_mage) — Cobalt-Blue Arcane Serpent (Echidna Wars DX)
--   • ~94u upright + 290u cobalt-blue ringed tail, gold circlet & Arcane Staff!
--   • Wiki-accurate attack cycle:
--       1) Fires 3x unblockable cyan-violet Magic Missiles (`ProjKind = 4`)
--       2) Follows up with a Homing Pink-Violet Grab Spell Orb (`ProjKind = 5`)
--          that snares & reels victims straight into her waiting serpent coils!
--       3) Close-range Tail Whip & Arcane Coil Capture!
-- ============================================================================

local MODEL = "models/tbmg/echidna/lamia_mage.mdl"
local ST_SLITHER, ST_MISSILES, ST_GRAB_ORB, ST_WHIP, ST_COIL, ST_DEAD = 0, 1, 2, 3, 4, 5

function ENT:SnapToFloor()
    local gz, hit = TBMG_ECHIDNA.GetGroundZ(self, self:GetPos(), 110, 480)
    if hit then self:SetPos(Vector(self:GetPos().x, self:GetPos().y, gz)) end
end

function ENT:Initialize()
    util.PrecacheModel(MODEL)
    self:SetModel(MODEL)
    self:PhysicsInitBox(Vector(-38, -28, 0), Vector(32, 28, 96))
    self:SetSolid(SOLID_BBOX)
    self:SetMoveType(MOVETYPE_NONE)
    self:SetCollisionBounds(Vector(-38, -28, 0), Vector(32, 28, 96))
    self:SetCollisionGroup(COLLISION_GROUP_NPC)

    self:SetMaxHealth(320)
    self:SetHealth(320)
    self:SetMobState(ST_SLITHER)
    self:SetStateStart(CurTime())
    self:SetStruggleNeeded(9)
    self.IsDead = false
    self.NextActionAt = CurTime() + 1.0
    self.NextTickAt = 0
    self.ShotsFired = 0
    self.NextShotAt = 0
    self.CycleStep = 0 -- 0=3x missiles -> 1=homing grab orb!
    self:SnapToFloor()
end

function ENT:EnterState(st)
    self:SetMobState(st)
    self:SetStateStart(CurTime())
    self.DidHit = false
    self.ShotsFired = 0
    self.NextShotAt = CurTime() + 0.30
end

function ENT:OnTakeDamage(dmginfo)
    if self.IsDead then return end
    local dmg = dmginfo:GetDamage()
    if dmg <= 0 then return end
    self:SetHealth(self:Health() - dmg)
    self:SetFlinchEnd(CurTime() + 0.14)
    self:EmitSound("npc/fast_zombie/wake1.wav", 76, math.random(132, 152), 0.7)
    if self:Health() <= 0 then self:Die(dmginfo) end
end

function ENT:OnVictimStruggle(ply)
    if self:GetMobState() ~= ST_COIL or ply ~= self:GetTrappedVictim() then return end
    local c = self:GetStruggleCount() + 1
    self:SetStruggleCount(c)
    self:EmitSound("physics/flesh/flesh_squishy_impact_hard" .. math.random(1, 4) .. ".wav", 80, 112, 0.85)
    if c >= self:GetStruggleNeeded() then
        self:ReleaseTrappedVictim(true, false)
    end
end

function ENT:ReleaseTrappedVictim(escaped, silent)
    TBMG_ECHIDNA.ReleaseMobTrap(self, escaped, { pushFwd = 310, pushUp = 200, ejectDist = 88 })
    if not silent and not self.IsDead then
        self:EnterState(ST_SLITHER)
        self.NextActionAt = CurTime() + 1.4
    end
end

function ENT:Die(dmginfo)
    if self.IsDead then return end
    self.IsDead = true
    self:ReleaseTrappedVictim(false, true)
    self:EnterState(ST_DEAD)
    self:SetSolid(SOLID_NONE)
    self:EmitSound("ambient/energy/zap7.wav", 84, 115, 0.9)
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

    if state == ST_COIL then
        local vic = self:GetTrappedVictim()
        if not IsValid(vic) or not vic:Alive() then
            self:ReleaseTrappedVictim(false, false)
            return true
        end
        vic:SetPos(pos + self:GetForward() * 26 + Vector(0, 0, 42))
        if now >= self.NextTickAt then
            self.NextTickAt = now + 0.75
            local dmg = DamageInfo()
            dmg:SetDamage(10)
            dmg:SetDamageType(DMG_SHOCK)
            dmg:SetAttacker(self)
            dmg:SetInflictor(self)
            vic:TakeDamageInfo(dmg)
            self:EmitSound("ambient/energy/zap2.wav", 78, 128, 0.8)
        end
        return true
    end

    local target, dist = TBMG_ECHIDNA.FindNearestTarget(self, 1750, true)
    if IsValid(target) then
        local flat = target:GetPos() - pos
        flat.z = 0
        if flat:LengthSqr() > 4 then
            self:SetAngles(Angle(0, math.ApproachAngle(self:GetAngles().y, flat:Angle().y, 215 * dt), 0))
        end
    end

    local orbPos = pos + self:GetForward() * 20 + self:GetRight() * -13 + Vector(0, 0, 96)

    -- Wiki Attack 1: 3x sequential Magic Missiles!
    if state == ST_MISSILES then
        if self.ShotsFired < 3 and now >= self.NextShotAt and IsValid(target) then
            self.ShotsFired = self.ShotsFired + 1
            self.NextShotAt = now + 0.26
            local dir = ((target:GetPos() + Vector(0, 0, 40)) - orbPos):GetNormalized()
            TBMG_ECHIDNA.FireProjectile(self, 4, orbPos, dir * 740)
            self:EmitSound("weapons/physcannon/energy_sing_flyby1.wav", 80, 128 + self.ShotsFired * 8, 0.85)
        end
        if elapsed >= 1.25 then
            self.CycleStep = 1
            self:EnterState(ST_SLITHER)
            self.NextActionAt = now + 1.15
        end
        return true
    end

    -- Wiki Attack 2: Homing Pink-Violet Grab Spell Orb that snares & reels player in!
    if state == ST_GRAB_ORB then
        if elapsed >= 0.42 and not self.DidHit and IsValid(target) then
            self.DidHit = true
            local dir = ((target:GetPos() + Vector(0, 0, 40)) - orbPos):GetNormalized()
            TBMG_ECHIDNA.FireProjectile(self, 5, orbPos, dir * 325, { target = target })
            self:EmitSound("ambient/levels/citadel/portal_beam_shoot5.wav", 84, 142, 0.9)
        end
        if elapsed >= 0.95 then
            self.CycleStep = 0
            self:EnterState(ST_SLITHER)
            self.NextActionAt = now + 1.65
        end
        return true
    end

    if state == ST_WHIP then
        if elapsed >= 0.26 and not self.DidHit then
            self.DidHit = true
            local whipCenter = pos + self:GetForward() * 74 + Vector(0, 0, 38)
            for _, ent in ipairs(ents.FindInSphere(whipCenter, 112)) do
                if IsValid(ent) and ent ~= self and (ent:IsPlayer() or ent:IsNPC() or ent:IsNextBot()) and not TBMG_ECHIDNA.ALL_CLASSES[ent:GetClass()] then
                    local dmg = DamageInfo()
                    dmg:SetDamage(20)
                    dmg:SetDamageType(DMG_CLUB)
                    dmg:SetAttacker(self)
                    dmg:SetInflictor(self)
                    ent:TakeDamageInfo(dmg)
                    ent:SetVelocity((ent:GetPos() - pos):GetNormalized() * 350 + Vector(0, 0, 190))
                end
            end
            self:EmitSound("weapons/iceaxe/iceaxe_swing1.wav", 84, 96, 0.9)
        end
        if elapsed >= 0.75 then
            self:EnterState(ST_SLITHER)
            self.NextActionAt = now + 1.3
        end
        return true
    end

    if IsValid(target) then
        local flat = target:GetPos() - pos
        flat.z = 0
        local fd = flat:Length()
        -- Maintains mid-range casting distance (~280–420u), or closes in if target is snared!
        local snared = target:IsPlayer() and (target:GetNWFloat("TBMG_EchidnaSnareUntil", 0) > now)
        local wantDist = snared and 68 or 290
        if fd > wantDist then
            local nextP = pos + flat:GetNormalized() * ((snared and 235 or 165) * dt)
            local tr = util.TraceHull({
                start = pos + Vector(0, 0, 42),
                endpos = nextP + Vector(0, 0, 42),
                mins = Vector(-22, -22, -34),
                maxs = Vector(22, 22, 34),
                filter = self,
                mask = MASK_SOLID_BRUSHONLY,
            })
            if not tr.Hit then
                local gz, hitG = TBMG_ECHIDNA.GetGroundZ(self, nextP, 80, 180)
                if hitG then self:SetPos(Vector(nextP.x, nextP.y, gz)) end
            end
        end

        if fd <= 94 and target:IsPlayer() and (snared or math.random() < 0.35)
            and TBMG_ECHIDNA.BeginMobTrap(self, target, "LAMIA MAGE — BOUND IN ARCANE COILS!", 9, Vector(26, 0, 42))
        then
            self.NextTickAt = now + 0.72
            self:EnterState(ST_COIL)
            self:EmitSound("npc/barnacle/barnacle_tongue_pull1.wav", 84, 108, 0.9)
            return true
        end

        if now >= self.NextActionAt then
            if fd <= 125 then
                self:EnterState(ST_WHIP)
            elseif fd <= 980 then
                if self.CycleStep == 0 then
                    self:EnterState(ST_MISSILES)
                else
                    self:EnterState(ST_GRAB_ORB)
                end
            end
        end
    end
    return true
end
