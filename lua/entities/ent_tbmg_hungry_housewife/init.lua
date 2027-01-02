AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- ============================================================================
-- THE HUNGRY HOUSEWIFE (ent_tbmg_hungry_housewife) — Giant Feline Predator
--   • ~270u towering 3D articulated model with sculpted legs & 1950s red heels
--   • Authentic 2-stage grab-to-mouth gameplay from The Hungry Housewife:
--       1. Giant Hand Sweep Grab -> lifts victim to face (`escape_hand` struggle)
--       2. Mouth Drop -> wide-open jaw chew (`escape_mouth` struggle -> swallow)
--          (Strictly obeys `tbmg_global_eating` ConVar & all trap safety guards!)
--       3. Giant Fist Slam (`obj_fist`) telegraphed ground shockwave attack!
-- ============================================================================

local MODEL = "models/tbmg/housewife/hungry_housewife.mdl"
local ST_STALK, ST_SWEEP_GRAB, ST_FIST_SLAM, ST_HAND_HOLD, ST_MOUTH_HOLD, ST_SWALLOW, ST_DEAD = 0, 1, 2, 3, 4, 5, 6

function ENT:SnapToFloor()
    local gz, hit = TBMG_ECHIDNA.GetGroundZ(self, self:GetPos(), 160, 600)
    if hit then
        self:SetPos(Vector(self:GetPos().x, self:GetPos().y, gz))
    end
end

function ENT:Initialize()
    util.PrecacheModel(MODEL)
    self:SetModel(MODEL)
    self:PhysicsInitBox(Vector(-42, -42, 0), Vector(42, 42, 255))
    self:SetSolid(SOLID_BBOX)
    self:SetMoveType(MOVETYPE_NONE)
    self:SetCollisionBounds(Vector(-42, -42, 0), Vector(42, 42, 255))
    self:SetCollisionGroup(COLLISION_GROUP_NPC)

    self:SetMaxHealth(1400)
    self:SetHealth(1400)
    self:SetMobState(ST_STALK)
    self:SetStateStart(CurTime())
    self:SetStruggleNeeded(10)
    self:SetIsWalking(false)

    self.IsDead       = false
    self.NextAttackAt = CurTime() + 1.2
    self.NextStepAt   = CurTime() + 0.5
    self.NextTickAt   = 0
    self.DidHit       = false
    self:SnapToFloor()
end

function ENT:EnterState(st)
    self:SetMobState(st)
    self:SetStateStart(CurTime())
    self.DidHit = false
    if st ~= ST_STALK then
        self:SetIsWalking(false)
    end
end

function ENT:OnTakeDamage(dmginfo)
    if self.IsDead then return end
    local dmg = dmginfo:GetDamage()
    if dmg <= 0 then return end
    self:SetHealth(self:Health() - dmg)
    self:SetFlinchEnd(CurTime() + 0.16)
    self:EmitSound("physics/flesh/flesh_impact_bullet" .. math.random(1, 5) .. ".wav", 80, math.random(84, 96), 0.7)
    if self:Health() <= 0 then
        self:Die(dmginfo)
    end
end

function ENT:OnVictimStruggle(ply)
    local st = self:GetMobState()
    if (st ~= ST_HAND_HOLD and st ~= ST_MOUTH_HOLD) or ply ~= self:GetTrappedVictim() then return end
    local c = self:GetStruggleCount() + 1
    self:SetStruggleCount(c)
    self:EmitSound("physics/flesh/flesh_squishy_impact_hard" .. math.random(1, 4) .. ".wav", 82, 104, 0.85)
    if c >= self:GetStruggleNeeded() then
        self:ReleaseTrappedVictim(true, false)
    end
end

function ENT:ReleaseTrappedVictim(escaped, silent)
    TBMG_ECHIDNA.ReleaseMobTrap(self, escaped, {
        pushFwd   = 320,
        pushUp    = 210,
        ejectDist = 118,
        immunity  = 3.4,
    })
    if not silent and not self.IsDead then
        self:EnterState(ST_STALK)
        self.NextAttackAt = CurTime() + 1.8
    end
end

function ENT:Die(dmginfo)
    if self.IsDead then return end
    self.IsDead = true
    self:ReleaseTrappedVictim(false, true)
    self:EnterState(ST_DEAD)
    self:SetSolid(SOLID_NONE)
    self:EmitSound("npc/antlion_guard/antlion_guard_die1.wav", 92, 118, 0.9)
    util.ScreenShake(self:GetPos(), 7, 4, 1.1, 750)
    SafeRemoveEntityDelayed(self, 3.6)
end

function ENT:OnRemove()
    self:ReleaseTrappedVictim(false, true)
end

function ENT:FindTarget(maxRange)
    local myPos = self:GetPos()
    local best, bestDist = nil, maxRange or 2600
    local aiIgnore = GetConVar("ai_ignoreplayers")
    local ignorePlys = aiIgnore and aiIgnore:GetBool()

    if not ignorePlys then
        for _, ply in ipairs(player.GetAll()) do
            if IsValid(ply) and ply:Alive() and ply:GetMoveType() ~= MOVETYPE_NOCLIP
                and not ply:GetNWBool("TBMG_EchidnaTrapped", false)
                and not ply:GetNWBool("TBMG_FrogTrapped", false)
                and not ply:GetNWBool("BG_Swallowed", false)
                and not ply:GetNWBool("TBMG_VenusTrapped", false)
                and not ply:GetNWBool("TBMG_BigFurryTrapped", false)
                and not ply:GetNWBool("TBMG_FurryGrabbed", false)
                and not ply:GetNWBool("TBMG_DekuTrapped", false)
                and not ply:GetNWBool("TBMG_FireBabaTrapped", false)
                and not ply:GetNWBool("TBMG_GobblerGrabbed", false)
                and not ply:GetNWBool("TBMG_InDragon", false)
            then
                local d = myPos:Distance(ply:GetPos())
                if d < bestDist then
                    bestDist = d
                    best = ply
                end
            end
        end
    end

    for _, ent in ipairs(ents.FindInSphere(myPos, math.min(bestDist, 1600))) do
        if IsValid(ent) and ent ~= self and ent:GetClass() ~= self:GetClass()
            and (ent:IsNPC() or ent:IsNextBot()) and ent:Health() > 0
        then
            local d = myPos:Distance(ent:GetPos())
            if d < bestDist then
                bestDist = d
                best = ent
            end
        end
    end
    return best, bestDist
end

function ENT:Think()
    local now     = CurTime()
    local dt      = 0.05
    self:NextThink(now + dt)
    if self.IsDead then return true end

    local state   = self:GetMobState()
    local elapsed = now - self:GetStateStart()
    local pos     = self:GetPos()
    local fwd     = self:GetForward()
    local right   = self:GetRight()

    -- ---------------------------------------------------------------- PHASE 1: HELD IN GIANT HAND (LIFTING TO MOUTH!)
    if state == ST_HAND_HOLD then
        local vic = self:GetTrappedVictim()
        if not IsValid(vic) or not vic:Alive() then
            self:ReleaseTrappedVictim(false, false)
            return true
        end
        local lift = math.Clamp(elapsed / 4.0, 0, 1)
        local holdPos = pos + fwd * Lerp(lift, 68, 42) + right * Lerp(lift, 28, 6) + Vector(0, 0, Lerp(lift, 108, 222))
        vic:SetPos(holdPos)

        if elapsed >= 4.0 then
            -- Reached her wide-open mouth -> Phase 2 (`escape_mouth`)!
            self:SetStruggleCount(0)
            self:SetStruggleNeeded(12)
            vic:SetNWString("TBMG_EchidnaTrapLabel", "THE HUNGRY HOUSEWIFE — IN HER MOUTH! (MASH TO ESCAPE!)")
            self.NextTickAt = now + 0.75
            self:EnterState(ST_MOUTH_HOLD)
            self:EmitSound("npc/barnacle/barnacle_tongue_pull2.wav", 88, 92, 0.95)
        end
        return true
    end

    -- ---------------------------------------------------------------- PHASE 2: INSIDE GIANT OPEN MOUTH!
    if state == ST_MOUTH_HOLD then
        local vic = self:GetTrappedVictim()
        if not IsValid(vic) or not vic:Alive() then
            self:ReleaseTrappedVictim(false, false)
            self:EnterState(ST_SWALLOW)
            self:EmitSound("npc/barnacle/barnacle_gulp1.wav", 90, 86, 0.95)
            return true
        end
        vic:SetPos(pos + fwd * 22 + Vector(0, 0, 222))

        if now >= self.NextTickAt then
            self.NextTickAt = now + 0.85
            local dmg = DamageInfo()
            dmg:SetDamage(14)
            dmg:SetDamageType(DMG_CRUSH)
            dmg:SetAttacker(self)
            dmg:SetInflictor(self)
            vic:TakeDamageInfo(dmg)
            self:EmitSound("npc/barnacle/barnacle_crunch" .. math.random(2, 3) .. ".wav", 86, 94, 0.9)
            util.ScreenShake(pos, 4, 3, 0.25, 420)
        end

        -- Full swallow if victim fails to break free within 5.6 seconds!
        if elapsed >= 5.6 and IsValid(vic) and vic:Alive() then
            local lethal = DamageInfo()
            lethal:SetDamage(math.max(vic:Health() + 50, 250))
            lethal:SetDamageType(DMG_CRUSH)
            lethal:SetAttacker(self)
            lethal:SetInflictor(self)
            self:ReleaseTrappedVictim(false, true)
            vic:TakeDamageInfo(lethal)
            self:EnterState(ST_SWALLOW)
            self:EmitSound("npc/barnacle/barnacle_gulp2.wav", 92, 84, 1.0)
        end
        return true
    end

    -- ---------------------------------------------------------------- SWALLOW RECOVERY
    if state == ST_SWALLOW then
        if elapsed >= 1.55 then
            self:EnterState(ST_STALK)
            self.NextAttackAt = now + 1.6
        end
        return true
    end

    -- Track nearest target & turn towering body smoothly
    local target, dist = self:FindTarget(2600)
    if IsValid(target) then
        local flat = target:GetPos() - pos
        flat.z = 0
        if flat:LengthSqr() > 4 then
            self:SetAngles(Angle(0, math.ApproachAngle(self:GetAngles().y, flat:Angle().y, 135 * dt), 0))
        end
    end

    -- ---------------------------------------------------------------- GIANT HAND SWEEP GRAB
    if state == ST_SWEEP_GRAB then
        if elapsed >= 0.42 and not self.DidHit then
            self.DidHit = true
            self:EmitSound("weapons/iceaxe/iceaxe_swing1.wav", 88, 66, 0.9)
            local grabCenter = pos + self:GetForward() * 112 + Vector(0, 0, 42)
            local grabbedPly = false

            for _, ent in ipairs(ents.FindInSphere(grabCenter, 118)) do
                if IsValid(ent) and ent ~= self and ent:GetClass() ~= self:GetClass() then
                    if ent:IsPlayer() and not grabbedPly
                        and TBMG_ECHIDNA.BeginMobTrap(
                            self,
                            ent,
                            "THE HUNGRY HOUSEWIFE — GRABBED IN HER HAND! (MASH TO ESCAPE!)",
                            10,
                            Vector(68, 28, 108)
                        )
                    then
                        grabbedPly = true
                        self:EnterState(ST_HAND_HOLD)
                        self:EmitSound("npc/barnacle/barnacle_tongue_pull1.wav", 88, 96, 0.95)
                        return true
                    elseif ent:IsPlayer() or ent:IsNPC() or ent:IsNextBot() then
                        local dmg = DamageInfo()
                        dmg:SetDamage(28)
                        dmg:SetDamageType(DMG_CLUB)
                        dmg:SetAttacker(self)
                        dmg:SetInflictor(self)
                        ent:TakeDamageInfo(dmg)
                        local push = (ent:GetPos() - pos)
                        push.z = 0
                        if push:LengthSqr() < 1 then push = self:GetForward() end
                        ent:SetVelocity(push:GetNormalized() * 440 + Vector(0, 0, 220))
                    end
                end
            end
        end
        if elapsed >= 1.05 then
            self:EnterState(ST_STALK)
            self.NextAttackAt = now + math.Rand(1.4, 2.2)
        end
        return true
    end

    -- ---------------------------------------------------------------- GIANT FIST SLAM (`obj_fist`!)
    if state == ST_FIST_SLAM then
        if elapsed >= 0.56 and not self.DidHit then
            self.DidHit = true
            local impactPos = pos + self:GetForward() * 118
            self:EmitSound("physics/concrete/boulder_impact_hard" .. math.random(1, 4) .. ".wav", 95, 76, 1.0)
            util.ScreenShake(impactPos, 11, 6, 0.8, 920)
            local ef = EffectData()
            ef:SetOrigin(impactPos + Vector(0, 0, 6))
            ef:SetScale(3.0)
            util.Effect("ThumperDust", ef)

            for _, ent in ipairs(ents.FindInSphere(impactPos, 215)) do
                if IsValid(ent) and ent ~= self and ent:GetClass() ~= self:GetClass()
                    and (ent:IsPlayer() or ent:IsNPC() or ent:IsNextBot())
                then
                    local dmg = DamageInfo()
                    dmg:SetDamage(34)
                    dmg:SetDamageType(DMG_CRUSH)
                    dmg:SetAttacker(self)
                    dmg:SetInflictor(self)
                    ent:TakeDamageInfo(dmg)
                    local push = (ent:GetPos() - impactPos)
                    push.z = 0
                    if push:LengthSqr() < 1 then push = self:GetForward() end
                    ent:SetVelocity(push:GetNormalized() * 480 + Vector(0, 0, 265))
                end
            end
        end
        if elapsed >= 1.25 then
            self:EnterState(ST_STALK)
            self.NextAttackAt = now + math.Rand(1.8, 2.6)
        end
        return true
    end

    -- ---------------------------------------------------------------- GIANT STALKING STRIDE
    local walking = false
    if IsValid(target) then
        local flat = target:GetPos() - pos
        flat.z = 0
        local fd = flat:Length()
        if fd > 125 then
            local moveDir = flat:GetNormalized()
            local nextP = pos + moveDir * (162 * dt)
            local tr = util.TraceHull({
                start  = pos + Vector(0, 0, 64),
                endpos = nextP + Vector(0, 0, 64),
                mins   = Vector(-36, -36, -54),
                maxs   = Vector(36, 36, 160),
                filter = self,
                mask   = MASK_SOLID_BRUSHONLY,
            })
            if not tr.Hit then
                local gz, hitG = TBMG_ECHIDNA.GetGroundZ(self, nextP, 120, 260)
                if hitG then
                    self:SetPos(Vector(nextP.x, nextP.y, gz))
                    walking = true
                end
            end
        end

        if walking and now >= self.NextStepAt then
            self.NextStepAt = now + 0.62
            self:EmitSound("npc/antlion_guard/foot_heavy" .. math.random(1, 2) .. ".wav", 86, math.random(82, 92), 0.78)
            util.ScreenShake(self:GetPos(), 2.6, 2.5, 0.28, 620)
        end

        if now >= self.NextAttackAt and fd <= 215 then
            if math.random() < 0.60 then
                self:EnterState(ST_SWEEP_GRAB)
            else
                self:EnterState(ST_FIST_SLAM)
            end
        end
    end
    self:SetIsWalking(walking)
    return true
end
