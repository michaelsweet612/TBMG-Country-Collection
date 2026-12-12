AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

local CL_IDLE        = 0
local CL_HESITATE    = 1 -- 2.4s pre-lunge hesitation with glowing orange-pink tongue weak point exposed!
local CL_LUNGE       = 2
local CL_SWALLOW     = 3
local CL_DIGEST_IDLE = 4
local CL_CHEWING     = 5
local CL_STAGGER     = 6 -- Hit in the tongue! Cancels lunge & stays exposed for 1.5s follow-up window!
local CL_SPIT_OUT    = 7
local CL_DEAD        = 8

local HESITATE_DURATION = 2.45
local HESITATE_LOCK_AT  = 1.65 -- Freezes StrikeTargetPos 0.80s before lunge so dodging out of the way ALWAYS escapes!
local LUNGE_DURATION    = 0.30
local SWALLOW_DURATION  = 0.85
local STAGGER_DURATION  = 1.55
local TONGUE_MAX_HP     = 180

local WATCH_HORIZ_RANGE = 560  -- Looks & tracks you menacingly BEFORE you even enter grab range!
local WATCH_VERT_RANGE  = 520
local GRAB_HORIZ_RANGE  = 175  -- Realistic close danger zone beneath its huge jaws (NOT 50 feet away!)
local GRAB_VERT_RANGE   = 325
local LUNGE_HIT_RADIUS  = 72   -- Must still be standing at the locked last spot to get caught!

function ENT:SnapToCeiling()
    local startPos = self:GetPos() - Vector(0, 0, 12)
    local tr = util.TraceLine({
        start  = startPos,
        endpos = startPos + Vector(0, 0, 120),
        filter = { self },
        mask   = MASK_SOLID_BRUSHONLY,
    })

    if tr.Hit and not tr.HitSky and tr.HitNormal.z <= -0.5 then
        self:SetPos(tr.HitPos - Vector(0, 0, 2))
        self.MountedOnCeiling = true
        return true
    end
    return false
end

function ENT:Initialize()
    self.IsGiantBarnacle    = true
    self.IsCeilingLikeLike  = true
    self.IsDead             = false
    self.SwallowedLarge     = {}
    self.SwallowedHeadcrabs = {}
    self.ActiveSwallowEnt   = nil
    self.LungeTarget        = nil
    self.Stomach            = nil
    self.TongueBullseye     = nil
    self.TongueOrbHitbox    = nil
    self.CooldownUntil      = 0
    self.NextRelRefresh     = 0

    self:SetModel("models/hunter/misc/sphere175x175.mdl")
    self:SetSolid(SOLID_BBOX)
    self:SetMoveType(MOVETYPE_NONE)
    -- Massive boss-scale bounds hanging downward from ceiling anchor (`z = 0` at ceiling down to `z = -225`)!
    self:SetCollisionBounds(Vector(-78, -78, -225), Vector(78, 78, 0))
    self:SetCollisionGroup(COLLISION_GROUP_NONE)
    self:DrawShadow(true)

    self:SetMaxHealth(999999)
    self:SetHealth(999999)

    self:SetNWBool("BG_OptEatNPCs",  true)
    self:SetNWBool("BG_OptAcidSpit", false)
    self:SetNWBool("BG_OptCanMiss",  false)

    -- Strictly Ceiling-Only (just like stock HL2 Barnacle!)
    if not self:SnapToCeiling() then
        self.IsDead = true
        timer.Simple(0, function()
            if IsValid(self) then self:Remove() end
        end)
        return
    end

    self:SetCLState(CL_IDLE)
    self:SetStateStart(CurTime())
    self:SetAimYaw(self:GetAngles().y)
    self:SetTongueHP(TONGUE_MAX_HP)
    self:SetTongueMaxHP(TONGUE_MAX_HP)
    self:SetTongueExposed(false)
    self:SetBellyFullness(0)
    self:SetPunchFlinchEnd(0)
    self:SetTongueHurtEnd(0)
    self:SetStrikeTargetPos(self:GetPos() - Vector(0, 0, 240))
    self:SetExposedTonguePos(self:GetPos() - Vector(0, 0, 200))
    self:SetWatchPos(self:GetPos() - Vector(0, 0, 240))
    self:SetHasWatchTarget(false)
    self.StrikeLocked = false

    self:CreateStomachChamber()
    self:CreateTongueWeakpointTargets()
end

function ENT:CreateStomachChamber()
    if IsValid(self.Stomach) then return self.Stomach end
    local stomach = ents.Create("ent_barnacle_stomach")
    if not IsValid(stomach) then return nil end
    local chamberPos = stomach:FindSafeChamberPos(self:GetPos())
    stomach:SetPos(chamberPos)
    stomach:SetAngles(Angle(0, 0, 0))
    stomach:Spawn()
    stomach:Activate()
    stomach:SetOwnerBarnacle(self)
    self.Stomach = stomach
    self:SetStomachEnt(stomach)
    return stomach
end

--- Spawns BOTH a live bullet-hittable weak-point sphere (`TongueOrbHitbox`) AND an NPC `TongueBullseye`
--- snapped directly onto the glowing orange-pink Tongue Orb ONLY while exposed!
function ENT:CreateTongueWeakpointTargets()
    if not IsValid(self.TongueBullseye) then
        local bull = ents.Create("npc_bullseye")
        if IsValid(bull) then
            bull:SetPos(self:GetPos() - Vector(0, 0, 108))
            bull:SetKeyValue("spawnflags", "65536")
            bull:SetKeyValue("health", "99999")
            bull:Spawn()
            bull:Activate()
            bull:SetNoDraw(true)
            bull:SetHealth(99999)
            bull:SetMaxHealth(99999)
            bull.CL_Owner               = self
            bull.IsCeilingLikeLikeTongue = true
            bull.DoNotDuplicate         = true
            self.TongueBullseye = bull
        end
    end

    if not IsValid(self.TongueOrbHitbox) then
        local orb = ents.Create("prop_physics")
        if IsValid(orb) then
            -- Verified stock GMod model (`sphere05x05` does not exist; `sphere075x075` is 100% built-in!)
            orb:SetModel("models/hunter/misc/sphere075x075.mdl")
            orb:SetPos(self:GetPos() - Vector(0, 0, 108))
            orb:Spawn()
            orb:Activate()
            orb:SetNoDraw(true)
            orb:DrawShadow(false)
            orb:SetCollisionGroup(COLLISION_GROUP_WEAPON)
            orb:SetNotSolid(true) -- Only solid to bullets while tongue is actively exposed!
            local phys = orb:GetPhysicsObject()
            if IsValid(phys) then
                phys:EnableMotion(false)
                phys:Sleep()
            end
            orb.CL_Owner               = self
            orb.IsCeilingLikeLikeTongue = true
            orb.PhysgunDisabled        = true
            orb.DoNotDuplicate         = true
            self.TongueOrbHitbox = orb
        end
    end
end

function ENT:UpdateExposedTonguePosition(targetPos)
    local origin = self:GetPos()
    local down = Vector(0, 0, -1)
    if targetPos then
        local dir = (targetPos - (origin - Vector(0, 0, 96)))
        if dir:LengthSqr() > 4 then
            dir:Normalize()
            down = Vector(dir.x * 0.42, dir.y * 0.42, math.min(-0.65, dir.z)):GetNormalized()
        end
    end
    local tonguePos = origin + Vector(0, 0, -86) + down * 124
    self:SetExposedTonguePos(tonguePos)
    local exposed = self:GetTongueExposed()
    if IsValid(self.TongueBullseye) then
        self.TongueBullseye:SetPos(tonguePos)
    end
    if IsValid(self.TongueOrbHitbox) then
        self.TongueOrbHitbox:SetNotSolid(not exposed)
        self.TongueOrbHitbox:SetPos(exposed and tonguePos or origin)
    end
    return tonguePos
end

function ENT:RefreshNPCHostility()
    if self.IsDead or not IsValid(self.TongueBullseye) then return end
    local bull = self.TongueBullseye
    local exposed = self:GetTongueExposed()
    local pos = self:GetPos()
    for _, npc in ipairs(ents.FindInSphere(pos, 1100)) do
        if IsValid(npc) and npc:IsNPC() and npc ~= bull and npc:Health() > 0 then
            if not BARNACLE_GIANT.IsNPCSwallowed(npc) and not npc.BG_BullseyeOwner then
                local cls = npc:GetClass()
                if cls ~= "npc_barnacle" and cls ~= "npc_bullseye" then
                    npc:AddEntityRelationship(bull, exposed and D_HT or D_NU, 95)
                end
            end
        end
    end
end

-- ============================================================================
-- SWALLOWED VICTIM CAPACITY & STOMACH CALLBACKS (SHARED BARNACLE STOMACH!)
-- ============================================================================

function ENT:PruneSwallowedLists()
    for ent, _ in pairs(self.SwallowedLarge) do
        local ok = IsValid(ent) and ((ent:IsPlayer() and ent:Alive()) or (TBMG_IsNPC(ent) and ent:Health() > 0))
        if not ok then self.SwallowedLarge[ent] = nil end
    end
    for ent, _ in pairs(self.SwallowedHeadcrabs) do
        if not IsValid(ent) or ent:Health() <= 0 then self.SwallowedHeadcrabs[ent] = nil end
    end
end

function ENT:GetCapacityCounts()
    self:PruneSwallowedLists()
    return table.Count(self.SwallowedLarge), table.Count(self.SwallowedHeadcrabs)
end

function ENT:HasCapacityFor(ent)
    if not IsValid(ent) then return false end
    local large, crabs = self:GetCapacityCounts()
    if TBMG_IsNPC(ent) and BARNACLE_GIANT.IsHeadcrabClass(ent:GetClass()) then
        return crabs < 12
    end
    return large < 2
end

function ENT:UpdateBellyFullness()
    local large, crabs = self:GetCapacityCounts()
    self:SetBellyFullness(math.Clamp(large * 0.45 + crabs * 0.05, 0, 1.15))
end

function ENT:RegisterSwallowedVictim(ent)
    if not IsValid(ent) then return end
    if TBMG_IsNPC(ent) and BARNACLE_GIANT.IsHeadcrabClass(ent:GetClass()) then
        self.SwallowedHeadcrabs[ent] = true
    else
        self.SwallowedLarge[ent] = true
    end
    self:UpdateBellyFullness()
end

function ENT:UnregisterSwallowedVictim(ent)
    self.SwallowedLarge[ent] = nil
    self.SwallowedHeadcrabs[ent] = nil
    self:UpdateBellyFullness()
    local large, crabs = self:GetCapacityCounts()
    if large == 0 and crabs == 0 and IsValid(self.Stomach) then
        self.Stomach:SetChewing(false)
    end
end

function ENT:GetAllSwallowed()
    self:PruneSwallowedLists()
    local out = {}
    for ent, _ in pairs(self.SwallowedLarge) do out[#out + 1] = ent end
    for ent, _ in pairs(self.SwallowedHeadcrabs) do out[#out + 1] = ent end
    return out
end

function ENT:ForceSpitOutAll()
    local victims = self:GetAllSwallowed()
    for _, v in ipairs(victims) do
        BARNACLE_GIANT.ReleaseAnyVictim(v, true, false)
    end
    if #victims > 0 and not self.IsDead then
        self:OnVictimEscaped()
    end
end

function ENT:GetMouthHoldPos()
    return self:GetExposedTonguePos()
end

function ENT:GetSpitOutTransform()
    local origin = self:GetPos()
    local floorTr = util.TraceHull({
        start  = origin - Vector(0, 0, 96),
        endpos = origin - Vector(0, 0, 620),
        mins   = Vector(-16, -16, 0),
        maxs   = Vector(16, 16, 72),
        filter = { self, self.TongueBullseye },
        mask   = MASK_PLAYERSOLID,
    })
    local exitPos = floorTr.Hit and (floorTr.HitPos + Vector(0, 0, 8)) or (origin - Vector(0, 0, 150))
    local yawRad = math.rad(self:GetAimYaw())
    local fwd = Vector(math.cos(yawRad), math.sin(yawRad), 0)
    return exitPos, fwd * 260 + Vector(0, 0, 90)
end

function ENT:SetState(newState)
    self:SetCLState(newState)
    self:SetStateStart(CurTime())
end

function ENT:OnChewStart()
    if self.IsDead then return end
    local st = self:GetCLState()
    if st == CL_IDLE or st == CL_DIGEST_IDLE then
        self:SetState(CL_CHEWING)
    end
end

function ENT:OnChewStop()
    if self.IsDead then return end
    if self:GetCLState() == CL_CHEWING then
        self:SetState(CL_IDLE)
    end
end

function ENT:OnVictimPunch()
    if self.IsDead then return end
    self:SetPunchFlinchEnd(CurTime() + 0.35)
end

function ENT:OnVictimEscaped()
    if self.IsDead then return end
    self.CooldownUntil = CurTime() + 3.5
    self:SetTongueExposed(false)
    self:SetState(CL_SPIT_OUT)
    timer.Simple(0.95, function()
        if IsValid(self) and not self.IsDead and self:GetCLState() == CL_SPIT_OUT then
            self:SetState(CL_IDLE)
        end
    end)
end

function ENT:OnVictimFullyDigested()
    if self.IsDead then return end
    self:EmitSound("npc/barnacle/barnacle_gulp2.wav", 92, 68, 1.0, CHAN_VOICE)
    if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
        BARNACLE_GIANT.EmitCaption(self, "[Ceiling Like Like satisfied gulp]", 2.6, 1150, "255,185,75", "cl_digested", 1.5)
    end
end

-- ============================================================================
-- INVINCIBLE ARMORED GREY BODY + EXPOSED ORANGE TONGUE WEAK-POINT DAMAGE!
-- ============================================================================

function ENT:DamageTongueWeakPoint(dmginfo)
    if self.IsDead or not self:GetTongueExposed() then return false end

    local rawDmg = (dmginfo and dmginfo:GetDamage()) or 25
    if rawDmg <= 0 then return false end

    -- Generous 2x weak-point crit multiplier (makes shooting/exploding the exposed tongue feel super crisp & fair!)
    local isBlast = dmginfo and (dmginfo:IsExplosionDamage() or dmginfo:IsDamageType(DMG_BLAST))
    local finalDmg = rawDmg * (isBlast and 2.5 or 2.0)

    local newHP = math.max(0, (self:GetTongueHP() or TONGUE_MAX_HP) - finalDmg)
    self:SetTongueHP(newHP)
    self:SetTongueHurtEnd(CurTime() + 0.30)

    local tPos = self:GetExposedTonguePos()
    local ed = EffectData()
    ed:SetOrigin(tPos)
    util.Effect("BloodImpact", ed, true, true)
    self:EmitSound("physics/flesh/flesh_squishy_impact_hard" .. math.random(1, 4) .. ".wav", 92, math.random(112, 126), 1.0, CHAN_AUTO)

    local atk = dmginfo and dmginfo:GetAttacker() or NULL
    if newHP <= 0 then
        self:BlowUpAndDie(atk)
        return true
    end

    -- Stagger & interrupt the lunge so players get a rewarding follow-up window!
    local st = self:GetCLState()
    if st == CL_HESITATE or st == CL_LUNGE then
        self.LungeTarget = nil
        self:SetState(CL_STAGGER)
        self:EmitSound("npc/barnacle/barnacle_crunch2.wav", 95, 125, 1.0, CHAN_VOICE)
        if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
            BARNACLE_GIANT.EmitCaption(self, "[Ceiling Like Like shriek]", 2.4, 1200, "135,245,165", "cl_stagger", 0.8)
        end
    elseif BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
        BARNACLE_GIANT.EmitCaption(self, "[Ceiling Like Like fleshy hit]", 2.0, 1100, "135,245,165", "cl_weak_hit", 1.4)
    end
    return true
end

function ENT:OnTakeDamage(dmginfo)
    if self.IsDead then return end

    local atk = dmginfo:GetAttacker()
    if IsValid(atk) and atk:IsPlayer() and BARNACLE_GIANT.IsPlayerSwallowed(atk) then return end

    local hitPos = dmginfo:GetDamagePosition()
    if not hitPos or hitPos:LengthSqr() < 1 then
        hitPos = self:GetPos() - Vector(0, 0, 56)
    end

    -- Check if the hit struck the exposed glowing orange-pink Tongue Orb!
    if self:GetTongueExposed() then
        local tPos = self:GetExposedTonguePos()
        local isBlast = dmginfo:IsExplosionDamage() or dmginfo:IsDamageType(DMG_BLAST)
        local hitRadius = isBlast and 185 or 62
        if hitPos:DistToSqr(tPos) <= (hitRadius * hitRadius) then
            self:DamageTongueWeakPoint(dmginfo)
            return
        end
    end

    -- EVERY PART OF ITS GREY ARMORED BODY IS 100% INVINCIBLE!
    local ed = EffectData()
    ed:SetOrigin(hitPos)
    ed:SetNormal(VectorRand())
    util.Effect("MetalSpark", ed, true, true)
    self:EmitSound("physics/concrete/concrete_impact_bullet" .. math.random(1, 4) .. ".wav", 88, math.random(84, 102), 0.95, CHAN_AUTO)
    if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
        BARNACLE_GIANT.EmitCaption(self, "[Ceiling Like Like armor deflects shot]", 2.0, 950, "195,205,215", "cl_armor", 2.0)
    end
    dmginfo:SetDamage(0)
end

function ENT:BlowUpAndDie(killer)
    if self.IsDead then return end
    self.IsDead = true
    self:SetTongueExposed(false)
    self:SetState(CL_DEAD)

    -- Immediately release any swallowed victims safely!
    for _, v in ipairs(self:GetAllSwallowed()) do
        BARNACLE_GIANT.ReleaseAnyVictim(v, true, false)
    end
    if IsValid(self.Stomach) then self.Stomach:Remove() end
    if IsValid(self.TongueBullseye) then self.TongueBullseye:Remove() end
    if IsValid(self.TongueOrbHitbox) then self.TongueOrbHitbox:Remove() end

    local boomPos = self:GetExposedTonguePos()
    self:EmitSound("ambient/explosions/explode_4.wav", 100, 105, 1.0, CHAN_STATIC)
    self:EmitSound("npc/barnacle/barnacle_die1.wav", 98, 78, 1.0, CHAN_VOICE)
    if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
        BARNACLE_GIANT.EmitCaption(self, "[Ceiling Like Like explodes!]", 3.2, 1650, "135,245,165")
    end

    local ed = EffectData()
    ed:SetOrigin(boomPos)
    ed:SetScale(1.2)
    util.Effect("Explosion", ed, true, true)

    -- Rewarding loot drop from defeating the Ceiling Like Like weak point!
    for _ = 1, 2 do
        local bat = ents.Create("item_battery")
        if IsValid(bat) then
            bat:SetPos(boomPos + Vector(math.Rand(-24, 24), math.Rand(-24, 24), -12))
            bat:Spawn()
            bat:Activate()
        end
    end
    local kit = ents.Create("item_healthkit")
    if IsValid(kit) then
        kit:SetPos(boomPos + Vector(0, 0, -16))
        kit:Spawn()
        kit:Activate()
    end

    self:Remove()
end

function ENT:OnRemove()
    for _, v in ipairs(self:GetAllSwallowed()) do
        BARNACLE_GIANT.ReleaseAnyVictim(v, false, false)
    end
    if IsValid(self.Stomach) then self.Stomach:Remove() end
    if IsValid(self.TongueBullseye) then self.TongueBullseye:Remove() end
    if IsValid(self.TongueOrbHitbox) then self.TongueOrbHitbox:Remove() end
end

-- ============================================================================
-- AI LOOP: WATCH BEFORE RANGE -> 2.45s HESITATION (LOCKS LAST SPOT!) -> LUNGE
-- ============================================================================

function ENT:FindPreyInZone(horizMax, vertMax)
    local origin = self:GetPos()
    local best, bestScore = nil, math.huge
    local searchRad = math.max(horizMax, vertMax) + 80
    local h2Max = horizMax * horizMax

    for _, ent in ipairs(ents.FindInSphere(origin - Vector(0, 0, vertMax * 0.5), searchRad)) do
        if ent ~= self and BARNACLE_GIANT.CanGrabTarget(ent, self) then
            local ePos = ent:WorldSpaceCenter()
            local dx, dy = ePos.x - origin.x, ePos.y - origin.y
            local horiz2 = dx * dx + dy * dy
            local vertBelow = origin.z - ePos.z
            if horiz2 <= h2Max and vertBelow >= 28 and vertBelow <= vertMax then
                local tr = util.TraceLine({
                    start  = origin - Vector(0, 0, 68),
                    endpos = ePos,
                    filter = { self, self.TongueBullseye, self.TongueOrbHitbox, ent },
                    mask   = MASK_SOLID_BRUSHONLY,
                })
                if not tr.Hit and horiz2 < bestScore then
                    bestScore = horiz2
                    best = ent
                end
            end
        end
    end
    return best
end

function ENT:Think()

    if TBMG_IsAIDisabled and TBMG_IsAIDisabled() then
        self:NextThink(CurTime() + 0.25)
        return true
    end
    if self.IsDead then return end
    local now = CurTime()
    local st  = self:GetCLState()
    local elapsed = now - (self:GetStateStart() or now)

    if now >= (self.NextRelRefresh or 0) then
        self.NextRelRefresh = now + 0.8
        self:RefreshNPCHostility()
    end

    -- 1. IDLE / DIGESTING: watch approaching targets BEFORE they even enter grab range!
    if st == CL_IDLE or st == CL_DIGEST_IDLE or st == CL_CHEWING then
        self:SetTongueExposed(false)
        self.StrikeLocked = false
        self:UpdateExposedTonguePosition(nil)

        local watchPrey = self:FindPreyInZone(WATCH_HORIZ_RANGE, WATCH_VERT_RANGE)
        if IsValid(watchPrey) then
            local wPos = watchPrey:WorldSpaceCenter()
            local desiredYaw = (wPos - self:GetPos()):Angle().y
            self:SetAimYaw(math.ApproachAngle(self:GetAimYaw(), desiredYaw, 10))
            self:SetWatchPos(wPos)
            self:SetHasWatchTarget(true)
        else
            self:SetHasWatchTarget(false)
        end

        if now >= (self.CooldownUntil or 0) then
            local grabPrey = self:FindPreyInZone(GRAB_HORIZ_RANGE, GRAB_VERT_RANGE)
            if IsValid(grabPrey) then
                self.LungeTarget  = grabPrey
                self.StrikeLocked = false
                local pPos = grabPrey:WorldSpaceCenter()
                self:SetAimYaw((pPos - self:GetPos()):Angle().y)
                self:SetStrikeTargetPos(pPos)
                self:SetWatchPos(pPos)
                self:SetHasWatchTarget(true)
                self:SetTongueExposed(true)
                self:UpdateExposedTonguePosition(pPos)
                self:SetState(CL_HESITATE)
                self:EmitSound("npc/barnacle/barnacle_bark2.wav", 95, 72, 1.0, CHAN_VOICE)
                if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
                    BARNACLE_GIANT.EmitCaption(self, "[Ceiling Like Like jaws opening]", 2.4, 1250, "255,185,75", "cl_hesitate", 1.0)
                end
            end
        end

    -- 2. HESITATE (2.45s TELEGRAPH — LOCKS ONTO LAST STANDING SPOT 0.8s BEFORE LUNGE!)
    elseif st == CL_HESITATE then
        local prey = self.LungeTarget

        if not self.StrikeLocked then
            -- Track target ONLY up until the lock-in moment (1.65s), then FREEZE on the last spot they stood!
            if IsValid(prey) and BARNACLE_GIANT.CanGrabTarget(prey, self) then
                local pPos = prey:WorldSpaceCenter()
                local dx, dy = pPos.x - self:GetPos().x, pPos.y - self:GetPos().y
                local horizDist = math.sqrt(dx * dx + dy * dy)
                local vertBelow = self:GetPos().z - pPos.z
                if horizDist <= (GRAB_HORIZ_RANGE + 55) and vertBelow >= 20 and vertBelow <= (GRAB_VERT_RANGE + 50) then
                    self:SetAimYaw((pPos - self:GetPos()):Angle().y)
                    self:SetStrikeTargetPos(pPos)
                    self:SetWatchPos(pPos)
                end
            end
            if elapsed >= HESITATE_LOCK_AT then
                self.StrikeLocked = true
                -- Audio cue: jaw locks onto that exact last ground spot right before snapping!
                self:EmitSound("npc/barnacle/barnacle_bark1.wav", 88, 96, 0.85, CHAN_AUTO)
                if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
                    BARNACLE_GIANT.EmitCaption(self, "[Ceiling Like Like hissing]", 2.0, 1200, "255,150,70", "cl_lockon", 0.8)
                end
            end
        end

        self:SetTongueExposed(true)
        self:UpdateExposedTonguePosition(self:GetStrikeTargetPos())

        -- After full 2.45s hesitation -> LUNGE strictly at the LOCKED last standing spot (NO aimbot!)
        if elapsed >= HESITATE_DURATION then
            self:SetTongueExposed(false)
            self:SetState(CL_LUNGE)
            self:EmitSound("npc/barnacle/barnacle_tongue_pull" .. math.random(1, 3) .. ".wav", 96, 86, 1.0, CHAN_VOICE)
            if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
                BARNACLE_GIANT.EmitCaption(self, "[Ceiling Like Like attack sound]", 2.4, 1250, "255,105,95", "cl_lunge", 0.6)
            end
        end

    -- 3. STAGGER (Shot in the tongue! Cancels lunge & stays wide open for 1.55s follow-up window!)
    elseif st == CL_STAGGER then
        self:SetTongueExposed(true)
        self.StrikeLocked = false
        self:UpdateExposedTonguePosition(self:GetPos() - Vector(0, 0, 150))
        if elapsed >= STAGGER_DURATION then
            self:SetTongueExposed(false)
            self.CooldownUntil = now + 2.0
            self:SetState(CL_IDLE)
        end

    -- 4. LUNGE (Snaps strictly at the frozen last-standing StrikeTargetPos — 100% dodgeable!)
    elseif st == CL_LUNGE then
        self:SetTongueExposed(false)
        if elapsed >= LUNGE_DURATION then
            local strikePos = self:GetStrikeTargetPos()
            self.LungeTarget  = nil
            self.StrikeLocked = false

            -- Only catches someone who is STILL standing at that locked strike area (60u radius)!
            local caught = nil
            local bestD2 = LUNGE_HIT_RADIUS * LUNGE_HIT_RADIUS
            for _, ent in ipairs(ents.FindInSphere(strikePos, LUNGE_HIT_RADIUS + 12)) do
                if ent ~= self and BARNACLE_GIANT.CanGrabTarget(ent, self) then
                    local d2 = ent:WorldSpaceCenter():DistToSqr(strikePos)
                    if d2 <= bestD2 then
                        bestD2 = d2
                        caught = ent
                    end
                end
            end

            if IsValid(caught) then
                if caught:IsPlayer() and not (BARNACLE_GIANT and BARNACLE_GIANT.IsPlayerEatingEnabled()) then
                    -- Global Eating OFF: Ceiling Like Like bites the player directly instead of swallowing!
                    local dmg = DamageInfo()
                    dmg:SetDamage(45)
                    dmg:SetDamageType(DMG_CRUSH)
                    dmg:SetAttacker(self)
                    dmg:SetInflictor(self)
                    dmg:SetDamagePosition(caught:WorldSpaceCenter())
                    caught:TakeDamageInfo(dmg)

                    local push = caught:GetPos() - self:GetPos()
                    push.z = 0
                    if push:LengthSqr() > 1 then push:Normalize() else push = Vector(1, 0, 0) end
                    caught:SetVelocity(push * 230 + Vector(0, 0, 120))
                    caught:ViewPunch(Angle(-12, math.Rand(-8, 8), 0))
                    self:EmitSound("npc/barnacle/barnacle_crunch2.wav", 95, 84, 1.0, CHAN_WEAPON)
                    if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
                        BARNACLE_GIANT.EmitCaption(self, "[Ceiling Like Like bite sound]", 2.2, 1250, "255,105,95", "cl_bite", 0.5)
                    end
                    self.CooldownUntil = now + 2.0
                    self:SetState(CL_IDLE)
                else
                    self.ActiveSwallowEnt = caught
                    if caught:IsPlayer() then
                        BARNACLE_GIANT.BeginGrab(caught, self)
                    else
                        local stomach = self:CreateStomachChamber()
                        BARNACLE_GIANT.BeginNPCGrab(caught, self)
                        BARNACLE_GIANT.EnterNPCEaten(caught, self, stomach)
                    end
                    self:EmitSound("npc/barnacle/barnacle_gulp1.wav", 95, 82, 1.0, CHAN_VOICE)
                    if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
                        BARNACLE_GIANT.EmitCaption(self, "[Ceiling Like Like swallow sound]", 2.6, 1250, "255,105,95", "cl_swallow", 0.5)
                    end
                    self:SetState(CL_SWALLOW)
                end
            else
                -- Clean WHIFF! Player dodged out of the way -> snaps empty air & retracts!
                self:EmitSound("npc/barnacle/barnacle_crunch3.wav", 88, 112, 0.9, CHAN_WEAPON)
                if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
                    BARNACLE_GIANT.EmitCaption(self, "[Ceiling Like Like jaws snap empty air]", 2.2, 1150, "195,205,215", "cl_whiff", 1.0)
                end
                self.CooldownUntil = now + 2.0
                self:SetState(CL_IDLE)
            end
        end

    -- 5. SWALLOW -> Teleports grabbed player straight into the stomach chamber!
    elseif st == CL_SWALLOW then
        self:SetTongueExposed(false)
        local v = self.ActiveSwallowEnt
        if IsValid(v) and v:IsPlayer() and v:Alive() then
            local frac = math.Clamp(elapsed / SWALLOW_DURATION, 0, 1)
            local pullPos = LerpVector(frac, self:GetStrikeTargetPos(), self:GetPos() - Vector(0, 0, 68))
            v:SetPos(pullPos - Vector(0, 0, 32))
            v:SetVelocity(Vector(0, 0, 0))
        end

        if elapsed >= SWALLOW_DURATION then
            if IsValid(v) and v:IsPlayer() and v:Alive() then
                local stomach = self:CreateStomachChamber()
                BARNACLE_GIANT.EnterEatenState(v, self, stomach, 0)
            end
            self.ActiveSwallowEnt = nil
            self.CooldownUntil = now + 2.5
            self:SetState(CL_DIGEST_IDLE)
        end
    end

    self:NextThink(now + 0.05)
    return true
end

-- Forward direct hits on the exposed `TongueOrbHitbox` / `TongueBullseye` straight to `DamageTongueWeakPoint`!
hook.Add("EntityTakeDamage", "CeilingLikeLike_TongueBullseyeBridge", function(target, dmginfo)
    if IsValid(target) and target.IsCeilingLikeLikeTongue and IsValid(target.CL_Owner) then
        local owner = target.CL_Owner
        if owner:GetTongueExposed() then
            owner:DamageTongueWeakPoint(dmginfo)
        end
        if target:IsNPC() then target:SetHealth(99999) end
        dmginfo:SetDamage(0)
        return true
    end
end)
