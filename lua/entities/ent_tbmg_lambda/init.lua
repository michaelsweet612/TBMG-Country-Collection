AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- ============================================================================
-- LAMBDA (ent_tbmg_lambda) — Lime-Green Spitting Slug (Echidna Wars DX)
--   • Walks on twin stubby feet to mid-range (~200–480u)
--   • Fires parabolic lime-green Saliva Glob (`ProjKind = 1`) inflicting Slimy!
--   • Close-range Slime Devour grab if target walks right up to it!
-- ============================================================================

local MODEL = "models/tbmg/echidna/lambda.mdl"
local ST_WALK, ST_SPIT, ST_HOLD, ST_DEAD = 0, 1, 2, 3

function ENT:SnapToFloor()
    local gz, hit = TBMG_ECHIDNA.GetGroundZ(self, self:GetPos(), 90, 420)
    if hit then self:SetPos(Vector(self:GetPos().x, self:GetPos().y, gz)) end
end

function ENT:Initialize()
    util.PrecacheModel(MODEL)
    self:SetModel(MODEL)
    self:PhysicsInitBox(Vector(-14, -14, 0), Vector(16, 14, 38))
    self:SetSolid(SOLID_BBOX)
    self:SetMoveType(MOVETYPE_NONE)
    self:SetCollisionBounds(Vector(-14, -14, 0), Vector(16, 14, 38))
    self:SetCollisionGroup(COLLISION_GROUP_NPC)

    self:SetMaxHealth(90)
    self:SetHealth(90)
    self:SetMobState(ST_WALK)
    self:SetStateStart(CurTime())
    self:SetStruggleNeeded(6)
    self.IsDead = false
    self.NextAttackAt = CurTime() + 1.0
    self.NextTickAt = 0
    self:SnapToFloor()
end

function ENT:EnterState(st)
    self:SetMobState(st)
    self:SetStateStart(CurTime())
    self.DidShot = false
end

function ENT:OnTakeDamage(dmginfo)
    if self.IsDead then return end
    local dmg = dmginfo:GetDamage()
    if dmg <= 0 then return end
    self:SetHealth(self:Health() - dmg)
    self:SetFlinchEnd(CurTime() + 0.14)
    self:EmitSound("npc/antlion_grub/squashed.wav", 68, math.random(120, 145), 0.7)
    if self:Health() <= 0 then self:Die(dmginfo) end
end

function ENT:OnVictimStruggle(ply)
    if self:GetMobState() ~= ST_HOLD or ply ~= self:GetTrappedVictim() then return end
    local c = self:GetStruggleCount() + 1
    self:SetStruggleCount(c)
    self:EmitSound("physics/flesh/flesh_squishy_impact_hard" .. math.random(1, 4) .. ".wav", 74, 120, 0.8)
    if c >= self:GetStruggleNeeded() then
        self:ReleaseTrappedVictim(true, false)
    end
end

function ENT:ReleaseTrappedVictim(escaped, silent)
    TBMG_ECHIDNA.ReleaseMobTrap(self, escaped, { pushFwd = 230, pushUp = 170, ejectDist = 62, slimyOnEscape = 3.2 })
    if not silent and not self.IsDead then
        self:EnterState(ST_WALK)
        self.NextAttackAt = CurTime() + 1.6
    end
end

function ENT:Die(dmginfo)
    if self.IsDead then return end
    self.IsDead = true
    self:ReleaseTrappedVictim(false, true)
    self:EnterState(ST_DEAD)
    self:SetSolid(SOLID_NONE)
    self:EmitSound("npc/antlion_grub/squashed.wav", 76, 108, 0.85)
    local ef = EffectData()
    ef:SetOrigin(self:GetPos() + Vector(0, 0, 18))
    util.Effect("AntlionGib", ef, true, true)
    SafeRemoveEntityDelayed(self, 2.2)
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
        vic:SetPos(pos + self:GetForward() * 14 + Vector(0, 0, 18))
        if now >= self.NextTickAt then
            self.NextTickAt = now + 0.8
            local dmg = DamageInfo()
            dmg:SetDamage(7)
            dmg:SetDamageType(DMG_ACID)
            dmg:SetAttacker(self)
            dmg:SetInflictor(self)
            vic:TakeDamageInfo(dmg)
            self:EmitSound("npc/barnacle/barnacle_gulp2.wav", 72, 128, 0.75)
        end
        return true
    end

    local target, dist = TBMG_ECHIDNA.FindNearestTarget(self, 1300, true)
    if IsValid(target) then
        local flat = target:GetPos() - pos
        flat.z = 0
        if flat:LengthSqr() > 4 then
            self:SetAngles(Angle(0, math.ApproachAngle(self:GetAngles().y, flat:Angle().y, 210 * dt), 0))
        end
    end

    if state == ST_SPIT then
        if elapsed >= 0.34 and not self.DidShot and IsValid(target) then
            self.DidShot = true
            local muzzle = pos + self:GetForward() * 16 + Vector(0, 0, 33)
            local toT = (target:GetPos() + Vector(0, 0, 34)) - muzzle
            local horiz = Vector(toT.x, toT.y, 0)
            local hd = math.max(horiz:Length(), 60)
            local tFlight = math.Clamp(hd / 520, 0.25, 1.05)
            local vel = horiz / tFlight + Vector(0, 0, (toT.z / tFlight) + 0.5 * 560 * tFlight)
            TBMG_ECHIDNA.FireProjectile(self, 1, muzzle, vel)
            self:EmitSound("npc/antlion/attack_single1.wav", 76, 148, 0.85)
        end
        if elapsed >= 0.78 then
            self:EnterState(ST_WALK)
            self.NextAttackAt = now + math.Rand(1.6, 2.5)
        end
        return true
    end

    if IsValid(target) then
        local flat = target:GetPos() - pos
        flat.z = 0
        local fd = flat:Length()
        -- Prefers to keep spitting distance (~220u), creeps closer if further!
        if fd > 220 then
            local nextP = pos + flat:GetNormalized() * (98 * dt)
            local tr = util.TraceHull({
                start = pos + Vector(0, 0, 18),
                endpos = nextP + Vector(0, 0, 18),
                mins = Vector(-13, -13, -14),
                maxs = Vector(13, 13, 14),
                filter = self,
                mask = MASK_SOLID_BRUSHONLY,
            })
            if not tr.Hit then
                local gz, hitG = TBMG_ECHIDNA.GetGroundZ(self, nextP, 60, 140)
                if hitG then self:SetPos(Vector(nextP.x, nextP.y, gz)) end
            end
        end

        if now >= self.NextAttackAt then
            if fd <= 68 and target:IsPlayer() and TBMG_ECHIDNA.BeginMobTrap(self, target, "LAMBDA — COATED & ENGULFED IN SLIME!", 6, Vector(14, 0, 18)) then
                self.NextTickAt = now + 0.72
                self:EnterState(ST_HOLD)
                self:EmitSound("npc/barnacle/barnacle_tongue_pull1.wav", 76, 122, 0.85)
                return true
            elseif fd <= 620 then
                self:EnterState(ST_SPIT)
                self:EmitSound("npc/antlion_grub/squashed.wav", 66, 165, 0.6)
            end
        end
    end

    return true
end
