AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- ============================================================================
-- ARACHNE (ent_tbmg_arachne) — 6-Legged Spider-Girl (Echidna Wars DX)
--   • Huge obsidian spider abdomen w/ 5 hot-pink stripes & 6 articulated legs!
--   • Wiki moveset:
--       - Long-range High-Speed Web Shot (`ProjKind = 6`) with clear windup
--         telegraph that snares & reels victims straight toward her on silk!
--       - Close-range 6-Leg Spider Grab & Web Cocoon capture!
-- ============================================================================

local MODEL = "models/tbmg/echidna/arachne.mdl"
local ST_SKITTER, ST_WEB_CHARGE, ST_SLASH, ST_COCOON, ST_DEAD = 0, 1, 2, 3, 4

function ENT:SnapToFloor()
    local gz, hit = TBMG_ECHIDNA.GetGroundZ(self, self:GetPos(), 110, 480)
    if hit then self:SetPos(Vector(self:GetPos().x, self:GetPos().y, gz)) end
end

function ENT:Initialize()
    util.PrecacheModel(MODEL)
    self:SetModel(MODEL)
    self:PhysicsInitBox(Vector(-48, -36, 0), Vector(40, 36, 80))
    self:SetSolid(SOLID_BBOX)
    self:SetMoveType(MOVETYPE_NONE)
    self:SetCollisionBounds(Vector(-48, -36, 0), Vector(40, 36, 80))
    self:SetCollisionGroup(COLLISION_GROUP_NPC)

    self:SetMaxHealth(310)
    self:SetHealth(310)
    self:SetMobState(ST_SKITTER)
    self:SetStateStart(CurTime())
    self:SetStruggleNeeded(9)
    self.IsDead = false
    self.NextActionAt = CurTime() + 1.0
    self.NextWebAt = CurTime() + 2.0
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
    self:SetHealth(self:Health() - dmg)
    self:SetFlinchEnd(CurTime() + 0.14)
    self:EmitSound("npc/antlion/pain2.wav", 78, math.random(120, 140), 0.8)
    if self:Health() <= 0 then self:Die(dmginfo) end
end

function ENT:OnVictimStruggle(ply)
    if self:GetMobState() ~= ST_COCOON or ply ~= self:GetTrappedVictim() then return end
    local c = self:GetStruggleCount() + 1
    self:SetStruggleCount(c)
    self:EmitSound("physics/flesh/flesh_squishy_impact_hard" .. math.random(1, 4) .. ".wav", 78, 122, 0.85)
    if c >= self:GetStruggleNeeded() then
        self:ReleaseTrappedVictim(true, false)
    end
end

function ENT:ReleaseTrappedVictim(escaped, silent)
    TBMG_ECHIDNA.ReleaseMobTrap(self, escaped, { pushFwd = 290, pushUp = 195, ejectDist = 92 })
    if not silent and not self.IsDead then
        self:EnterState(ST_SKITTER)
        self.NextActionAt = CurTime() + 1.35
    end
end

function ENT:Die(dmginfo)
    if self.IsDead then return end
    self.IsDead = true
    self:ReleaseTrappedVictim(false, true)
    self:EnterState(ST_DEAD)
    self:SetSolid(SOLID_NONE)
    self:EmitSound("npc/antlion/distract1.wav", 84, 118, 0.9)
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

    if state == ST_COCOON then
        local vic = self:GetTrappedVictim()
        if not IsValid(vic) or not vic:Alive() then
            self:ReleaseTrappedVictim(false, false)
            return true
        end
        vic:SetPos(pos + self:GetForward() * 34 + Vector(0, 0, 34))
        if now >= self.NextTickAt then
            self.NextTickAt = now + 0.78
            local dmg = DamageInfo()
            dmg:SetDamage(9)
            dmg:SetDamageType(DMG_SLASH)
            dmg:SetAttacker(self)
            dmg:SetInflictor(self)
            vic:TakeDamageInfo(dmg)
            self:EmitSound("npc/fast_zombie/claw_strike1.wav", 78, 128, 0.85)
        end
        return true
    end

    local target, dist = TBMG_ECHIDNA.FindNearestTarget(self, 1650, true)
    if IsValid(target) then
        local flat = target:GetPos() - pos
        flat.z = 0
        if flat:LengthSqr() > 4 then
            self:SetAngles(Angle(0, math.ApproachAngle(self:GetAngles().y, flat:Angle().y, 240 * dt), 0))
        end
    end

    -- Wiki signature: Long windup telegraph (0.65s) -> ultra-fast Web Shot that snares & reels!
    if state == ST_WEB_CHARGE then
        if elapsed >= 0.65 and not self.DidHit and IsValid(target) then
            self.DidHit = true
            local muzzle = pos + self:GetForward() * 28 + Vector(0, 0, 48)
            local dir = ((target:GetPos() + Vector(0, 0, 38)) - muzzle):GetNormalized()
            TBMG_ECHIDNA.FireProjectile(self, 6, muzzle, dir * 920)
            self:EmitSound("weapons/crossbow/fire1.wav", 84, 148, 0.9)
        end
        if elapsed >= 1.05 then
            self:EnterState(ST_SKITTER)
            self.NextActionAt = now + 1.15
            self.NextWebAt = now + math.Rand(4.0, 6.2)
        end
        return true
    end

    if state == ST_SLASH then
        if elapsed >= 0.22 and not self.DidHit and IsValid(target) and pos:Distance(target:GetPos()) < 108 then
            self.DidHit = true
            if target:IsPlayer() and math.random() < 0.56
                and TBMG_ECHIDNA.BeginMobTrap(self, target, "ARACHNE — TRAPPED IN SILK COCOON!", 9, Vector(34, 0, 34))
            then
                self.NextTickAt = now + 0.72
                self:EnterState(ST_COCOON)
                self:EmitSound("npc/barnacle/barnacle_tongue_pull1.wav", 82, 122, 0.9)
                return true
            else
                local dmg = DamageInfo()
                dmg:SetDamage(21)
                dmg:SetDamageType(DMG_SLASH)
                dmg:SetAttacker(self)
                dmg:SetInflictor(self)
                target:TakeDamageInfo(dmg)
                target:SetVelocity(self:GetForward() * 290 + Vector(0, 0, 165))
                self:EmitSound("npc/fast_zombie/claw_strike3.wav", 82, 122, 0.9)
            end
        end
        if elapsed >= 0.65 then
            self:EnterState(ST_SKITTER)
            self.NextActionAt = now + 1.1
        end
        return true
    end

    if IsValid(target) then
        local flat = target:GetPos() - pos
        flat.z = 0
        local fd = flat:Length()
        if fd > 84 then
            local nextP = pos + flat:GetNormalized() * (225 * dt)
            local tr = util.TraceHull({
                start = pos + Vector(0, 0, 36),
                endpos = nextP + Vector(0, 0, 36),
                mins = Vector(-28, -28, -30),
                maxs = Vector(28, 28, 30),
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
                self:EnterState(ST_SLASH)
                self:EmitSound("npc/fast_zombie/claw_miss1.wav", 78, 128, 0.85)
            elseif fd >= 170 and fd <= 820 and now >= self.NextWebAt then
                self:EnterState(ST_WEB_CHARGE)
                self:EmitSound("npc/antlion/idle2.wav", 78, 152, 0.8)
            end
        end
    end
    return true
end
