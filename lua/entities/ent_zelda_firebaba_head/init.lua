AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- ============================================================================
-- FIRE BABA HEAD (`ent_zelda_firebaba_head`) — STANDALONE OR STEM-SPLIT ENEMY
--   • Bounces on the little rear bump at the back of its head with its MOUTH
--     ALWAYS FACING UPWARD TOWARD THE SKY!
--   • If split from a cut Fire Baba stem: stays within 3 stacked player heights
--     (~216u) of its stem, then bounces back to regrow its neck!
--   • If spawned standalone (no stem): bounces freely as far as it wants!
--   • Attack sequence:
--     1. Opens mouth VERY WIDE while facing the sky (Windup)
--     2. Launches airborne blanket lunge onto the target
--     3. On catch: ROLLS TWO FULL TIMES before starting to chew!
--     4. Chews VERY QUICKLY & INTENSELY (NO ragdoll!), automatically spitting
--        the player out after 16 seconds!
-- ============================================================================

local HSTATE_WINDUP      = 0
local HSTATE_AIR_LUNGE   = 1
local HSTATE_ROLL_TWICE  = 2
local HSTATE_UPSIDE_CHEW = 3
local HSTATE_SPIT_UP     = 4
local HSTATE_HOP_BACK    = 5
local HSTATE_IDLE_HUNT   = 6
local HSTATE_HOP_CHASE   = 7
local HSTATE_RECOVER     = 8
local HSTATE_DEAD        = 9

local STRUGGLES_NEEDED  = 12
local MAX_LUNGES        = 2
local ROLL_DURATION     = 1.12  -- Two crisp 360-degree rolls before chewing!
local MAX_CHEW_SECONDS  = 16.0  -- Automatically spits the player out after 16 seconds!
local SPIT_WINDUP       = 0.55  -- swells up, then pops the victim out the top
local SPIT_TOTAL        = 1.17
local STEM_LEASH_RADIUS = 216   -- 3 stacked GMod player models (3 x 72u = 216u) from cut stem!

function ENT:SpawnFunction(ply, tr, ClassName)
    if not tr.Hit then return end
    local ent = ents.Create(ClassName)
    ent:SetPos(tr.HitPos + Vector(0, 0, 26))
    ent:SetAngles(Angle(0, ply:EyeAngles().y + 180, 0))
    ent:Spawn()
    ent:Activate()
    return ent
end

function ENT:TraceFloorZ(x, y, zStart)
    local tr = util.TraceLine({
        start  = Vector(x, y, zStart + 48),
        endpos = Vector(x, y, zStart - 340),
        filter = function(e) return e ~= self and e ~= self.Bullseye and e ~= self.ParentStem and not e:IsPlayer() and not TBMG_IsNPC(e) end,
        mask   = MASK_SOLID_BRUSHONLY,
    })
    if tr.Hit and not tr.StartSolid then
        return tr.HitPos.z
    end
    return zStart
end

function ENT:ClampToStemLeash(tx, ty)
    local stem = self.ParentStem
    if not IsValid(stem) or stem.IsDead then
        -- Standalone (no stem): can bounce as far as it wants!
        return tx, ty
    end
    local sp = stem:GetPos()
    local dx = tx - sp.x
    local dy = ty - sp.y
    local d2 = dx * dx + dy * dy
    if d2 > STEM_LEASH_RADIUS * STEM_LEASH_RADIUS then
        local d = math.sqrt(d2)
        local sc = STEM_LEASH_RADIUS / d
        return sp.x + dx * sc, sp.y + dy * sc
    end
    return tx, ty
end

function ENT:SnapToFloor()
    if IsValid(self.ParentStem) then return end
    local pos = self:GetPos()
    local floorZ = self:TraceFloorZ(pos.x, pos.y, pos.z)
    self:SetPos(Vector(pos.x, pos.y, floorZ + 26))
    if IsValid(self.Bullseye) then
        self.Bullseye:SetPos(self:GetPos() + Vector(0, 0, 14))
    end
end

function ENT:CreateNPCTargetBullseye()
    if IsValid(self.Bullseye) then return end
    local bull = ents.Create("npc_bullseye")
    if not IsValid(bull) then return end
    bull:SetPos(self:GetPos() + Vector(0, 0, 18))
    bull:SetKeyValue("spawnflags", "65536")
    bull:SetKeyValue("health", "99999")
    bull:Spawn()
    bull:Activate()
    bull:SetSolid(SOLID_BBOX)
    bull:SetCollisionBounds(Vector(-26, -26, -20), Vector(26, 26, 26))
    bull:SetCollisionGroup(COLLISION_GROUP_WEAPON)
    bull:SetNoDraw(true)
    bull:SetHealth(99999)
    bull:SetMaxHealth(99999)
    bull.BG_BullseyeOwner = self
    bull.DoNotDuplicate   = true
    self.Bullseye = bull
end

function ENT:Initialize()
    self.IsFireBabaHead   = true
    self.IsDead           = false
    self.PrintName        = "Fire Baba Head (No Stem)"
    self.TrappedEnt       = NULL
    self.Bullseye         = nil
    self.LungeCount       = 0
    self.NextChewDmg      = 0
    self.NextChewSound    = 0
    self.NextStruggleAt   = 0
    self.NextRelRefresh   = CurTime() + 0.35
    self.ArcStartPos      = self:GetPos()
    self.ArcEndPos        = self:GetPos()
    self.ArcDuration      = 0.65
    self.ArcHeight        = 92
    self.HopPhaseStart    = 0
    self.HopFromPos       = self:GetPos()
    self.HopToPos         = self:GetPos()
    self.HopDur           = 0.42
    self.RollStartPos     = self:GetPos()
    self.RollEndPos       = self:GetPos()
    self.RollThudCount    = 0
    self.PendingTarget    = NULL
    self.CaptureYaw       = self:GetAngles().y
    self.SavedMoveType    = MOVETYPE_WALK

    self:SetModel("models/hunter/misc/sphere075x075.mdl")
    self:SetSolid(SOLID_BBOX)
    self:SetMoveType(MOVETYPE_NONE)
    self:SetCollisionBounds(Vector(-32, -32, -10), Vector(32, 32, 44))
    self:SetCollisionGroup(COLLISION_GROUP_NONE)
    self:DrawShadow(false)
    self:SetMaxHealth(220)
    self:SetHealth(220)

    local now = CurTime()
    self:SetAimYaw(self:GetAngles().y)
    self:SetStruggleCount(0)
    self:SetStruggleNeeded(STRUGGLES_NEEDED)
    self:SetLastBumpZone(1)
    self:SetBumpSeq(0)
    self:SetLastBumpTime(0)
    self:SetFlinchEnd(0)
    self:SetTrappedVictim(NULL)
    self.SpawnGraceUntil  = now + 1.6
    self.NextLungeAllowed = now + 1.6
    if IsValid(self.ParentStem) then
        self:SetParentStem(self.ParentStem)
    end

    timer.Simple(0.04, function()
        if IsValid(self) and not self.IsDead then
            self:CreateNPCTargetBullseye()
        end
    end)

    if IsValid(self.ParentStem) then
        -- Split from a cut Fire Baba stem: open wide immediately & launch toward target (within 216u leash!)
        self:BeginAttackWindup(self.InitialTarget)
    else
        -- Standalone (no stem): snap to floor facing sky & begin bouncing hunt!
        self:SetHeadState(HSTATE_IDLE_HUNT)
        self:SetStateStart(now)
        self:SnapToFloor()
        timer.Simple(0, function()
            if IsValid(self) and not self.IsDead then
                self:SnapToFloor()
            end
        end)
    end
end

function ENT:FindNearestPrey(maxRange)
    local pos = self:GetPos()
    local best, bestD2 = nil, maxRange * maxRange
    local ignorePly = TBMG_IgnorePlayers and TBMG_IgnorePlayers() or false

    for _, ent in ipairs(ents.FindInSphere(pos, maxRange)) do
        if IsValid(ent) and ent ~= self and ent ~= self.Bullseye and ent ~= self.ParentStem then
            local ok = false
            if ent:IsPlayer() then
                ok = (not ignorePly) and ent:Alive()
                    and not ent:GetNWBool("TBMG_FireBabaTrapped", false)
                    and not ent:GetNWBool("TBMG_VenusTrapped", false)
                    and not ent:GetNWBool("TBMG_HiddenInBush", false)
                    and not (BARNACLE_GIANT and BARNACLE_GIANT.IsPlayerTrappedAnywhere and BARNACLE_GIANT.IsPlayerTrappedAnywhere(ent))
                    and not (BARNACLE_GIANT and BARNACLE_GIANT.IsPlayerSwallowed(ent))
            elseif TBMG_IsNPC(ent) then
                ok = ent:Health() > 0
                    and not ent.BG_BullseyeOwner
                    and not ent.TBMG_FireBabaCaptured
                    and ent:GetClass() ~= "npc_barnacle"
                    and ent:GetClass() ~= "npc_bullseye"
                    and not (BARNACLE_GIANT and BARNACLE_GIANT.IsNPCSwallowed(ent))
            end
            if ok then
                local d2 = pos:DistToSqr(ent:GetPos())
                if d2 < bestD2 then
                    bestD2 = d2
                    best = ent
                end
            end
        end
    end
    return best
end

function ENT:BeginAttackWindup(preferredTarget)
    local now = CurTime()
    self.PendingTarget = preferredTarget
    if IsValid(preferredTarget) then
        local d = preferredTarget:GetPos() - self:GetPos()
        if d:Length2DSqr() > 4 then
            self:SetAimYaw(d:Angle().y)
        end
    end
    self:SetHeadState(HSTATE_WINDUP)
    self:SetStateStart(now)
    self:EmitSound("npc/barnacle/barnacle_bark1.wav", 88, 126, 0.9, CHAN_VOICE)
end

function ENT:LaunchAirborneLunge(preferredTarget)
    local now = CurTime()
    local target = preferredTarget
    if not IsValid(target)
        or (target:IsPlayer() and (not target:Alive() or target:GetNWBool("TBMG_FireBabaTrapped", false)
            or (BARNACLE_GIANT and BARNACLE_GIANT.IsPlayerTrappedAnywhere and BARNACLE_GIANT.IsPlayerTrappedAnywhere(target))
            or (TBMG_IgnorePlayers and TBMG_IgnorePlayers())))
        or (TBMG_IsNPC(target) and (target:Health() <= 0 or target.BG_BullseyeOwner))
    then
        target = self:FindNearestPrey(IsValid(self.ParentStem) and 380 or 720)
    end

    local startPos = self:GetPos()
    local endX, endY, refZ
    if IsValid(target) then
        local tPos = target:GetPos()
        local vel  = target:GetVelocity()
        local leadX = tPos.x + vel.x * 0.14
        local leadY = tPos.y + vel.y * 0.14
        local dx, dy = leadX - startPos.x, leadY - startPos.y
        local d = math.sqrt(dx * dx + dy * dy)
        local maxJump = IsValid(self.ParentStem) and 216 or 340
        if d > maxJump then
            dx = dx * (maxJump / d)
            dy = dy * (maxJump / d)
            leadX = startPos.x + dx
            leadY = startPos.y + dy
        end
        endX, endY = self:ClampToStemLeash(leadX, leadY)
        refZ = math.max(startPos.z, tPos.z)
    else
        local yawRad = math.rad(self:GetAimYaw())
        local jumpLen = IsValid(self.ParentStem) and 130 or 165
        endX, endY = self:ClampToStemLeash(startPos.x + math.cos(yawRad) * jumpLen, startPos.y + math.sin(yawRad) * jumpLen)
        refZ = startPos.z
    end

    local wallTr = util.TraceHull({
        start  = startPos + Vector(0, 0, 18),
        endpos = Vector(endX, endY, startPos.z + 18),
        mins   = Vector(-22, -22, -8),
        maxs   = Vector(22, 22, 24),
        filter = { self, self.Bullseye, self.ParentStem, target },
        mask   = MASK_SOLID_BRUSHONLY,
    })
    if wallTr.Hit then
        endX, endY = wallTr.HitPos.x, wallTr.HitPos.y
    end
    local floorZ = self:TraceFloorZ(endX, endY, refZ)
    local endPos = Vector(endX, endY, floorZ + 26)
    local delta = endPos - startPos
    if delta:Length2DSqr() > 4 then
        self:SetAimYaw(delta:Angle().y)
    end

    self.LungeCount  = self.LungeCount + 1
    self.ArcStartPos = startPos
    self.ArcEndPos   = endPos
    local hDist = Vector(endPos.x - startPos.x, endPos.y - startPos.y, 0):Length()
    self.ArcDuration = math.Clamp(0.42 + hDist / 520, 0.44, 0.82)
    self.ArcHeight   = math.Clamp(72 + hDist * 0.28, 76, 150)

    self:SetHeadState(HSTATE_AIR_LUNGE)
    self:SetStateStart(now)
    self:EmitSound("npc/barnacle/barnacle_tongue_pull2.wav", 92, 118, 1.0, CHAN_VOICE)
end

function ENT:CaptureVictim(ent)
    if not IsValid(ent) or IsValid(self.TrappedEnt) then return false end
    local now = CurTime()

    -- If Global Eating is OFF -> bite for 35 dmg & knock back!
    if ent:IsPlayer() and not (BARNACLE_GIANT and BARNACLE_GIANT.IsPlayerEatingEnabled()) then
        self:EmitSound("npc/barnacle/barnacle_crunch2.wav", 94, math.random(96, 110), 1.0, CHAN_WEAPON)
        local dmg = DamageInfo()
        dmg:SetDamage(35)
        dmg:SetDamageType(DMG_SLASH)
        dmg:SetAttacker(self)
        dmg:SetInflictor(self)
        dmg:SetDamagePosition(ent:WorldSpaceCenter())
        ent:TakeDamageInfo(dmg)
        if ent:Alive() then
            local away = (ent:GetPos() - self:GetPos())
            away.z = 0
            if away:LengthSqr() < 4 then away = Vector(1, 0, 0) else away:Normalize() end
            ent:SetVelocity(away * 280 + Vector(0, 0, 260))
            ent:ViewPunch(Angle(10, math.Rand(-9, 9), 0))
        end
        if TBMG_SendNotice then
            TBMG_SendNotice(ent, "[Fire Baba Head] CHOMP! The Fire Baba head bit you for 35 damage!", "255,120,165", 2.6)
        end
        self:BeginHopBackToStem()
        return true
    end

    -- Snap cleanly onto the ground and prepare to ROLL TWO TIMES before chewing!
    local p = self:GetPos()
    local floorZ = self:TraceFloorZ(p.x, p.y, p.z)
    local startRollPos = Vector(p.x, p.y, floorZ + 26)
    self:SetPos(startRollPos)

    local capYaw = self:GetAimYaw()
    self.CaptureYaw = capYaw
    local yawRad = math.rad(capYaw)
    local rollDist = 92
    local rx, ry = self:ClampToStemLeash(startRollPos.x + math.cos(yawRad) * rollDist, startRollPos.y + math.sin(yawRad) * rollDist)
    local wallTr = util.TraceHull({
        start  = startRollPos + Vector(0, 0, 12),
        endpos = Vector(rx, ry, startRollPos.z + 12),
        mins   = Vector(-22, -22, -8),
        maxs   = Vector(22, 22, 24),
        filter = { self, self.Bullseye, self.ParentStem, ent },
        mask   = MASK_SOLID_BRUSHONLY,
    })
    if wallTr.Hit then
        rx, ry = wallTr.HitPos.x, wallTr.HitPos.y
    end
    local rFloorZ = self:TraceFloorZ(rx, ry, startRollPos.z)
    self.RollStartPos  = startRollPos
    self.RollEndPos    = Vector(rx, ry, rFloorZ + 26)
    self.RollThudCount = 0

    self.TrappedEnt = ent
    self:SetTrappedVictim(ent)
    self:SetHeadState(HSTATE_ROLL_TWICE)
    self:SetStateStart(now)
    self:SetStruggleCount(0)
    self:SetStruggleNeeded(STRUGGLES_NEEDED)
    self.NextChewDmg   = now + ROLL_DURATION + 1.4
    self.NextChewSound = now + ROLL_DURATION + 0.15

    self:EmitSound("npc/barnacle/barnacle_crunch2.wav", 95, 98, 1.0, CHAN_WEAPON)
    self:EmitSound("npc/barnacle/barnacle_gulp1.wav", 92, 108, 1.0, CHAN_VOICE)

    if ent:IsPlayer() then
        self.SavedMoveType = ent:GetMoveType()
        ent:SetMoveType(MOVETYPE_NONE)
        ent:SetNoDraw(true)
        ent:SetNotSolid(true)
        ent:SetPos(startRollPos + Vector(0, 0, 4))
        ent:SetNWBool("TBMG_FireBabaTrapped", true)
        ent:SetNWEntity("TBMG_FireBabaTrapEnt", self)
        ent.TBMG_FireBabaLastBtns = 0
        local wep = ent:GetActiveWeapon()
        if IsValid(wep) then
            wep:SetNextPrimaryFire(now + 999)
            wep:SetNextSecondaryFire(now + 999)
        end
        ent:ViewPunch(Angle(12, math.Rand(-8, 8), 0))
        if TBMG_SendGuide then
            TBMG_SendGuide(ent, "[Fire Baba Head] Caught! Mash [CLICK], [E], or [SPACE] to break free (auto-spits after 16s)!")
        end
        if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
            BARNACLE_GIANT.EmitCaption(self, "[Fire Baba head rolls & chews rapidly!]", 2.4, 1200, "255,115,165", "fbh_chomp", 0.5)
        end
    elseif TBMG_IsNPC(ent) then
        ent:SetNoDraw(true)
        ent:SetNotSolid(true)
        local w = ent:GetActiveWeapon()
        if IsValid(w) then w:SetNoDraw(true) end
        ent:SetPos(startRollPos + Vector(0, 0, 4))
        ent.TBMG_FireBabaCaptured = true
    end

    return true
end

function ENT:ReleaseVictim(escapedByStruggle, keepState)
    local ent = self.TrappedEnt
    self.TrappedEnt = NULL
    self:SetTrappedVictim(NULL)
    self:SetStruggleCount(0)

    local now = CurTime()
    local spitYaw = self.CaptureYaw or self:GetAimYaw()
    self:SetAimYaw(spitYaw)
    local yawRad = math.rad(spitYaw)
    local fwd = Vector(math.cos(yawRad), math.sin(yawRad), 0)
    -- Facing straight UP toward the sky -> launch victim upward & outward!
    local spitOrigin = self:GetPos() + Vector(0, 0, 64)
    local tr = util.TraceHull({
        start  = self:GetPos() + Vector(0, 0, 18),
        endpos = spitOrigin,
        mins   = Vector(-16, -16, 0),
        maxs   = Vector(16, 16, 72),
        filter = { self, self.Bullseye, ent },
        mask   = MASK_PLAYERSOLID,
    })
    local exitPos = tr.Hit and (tr.HitPos - Vector(0, 0, 6)) or spitOrigin

    if IsValid(ent) then
        if ent:IsPlayer() then
            ent:SetNWBool("TBMG_FireBabaTrapped", false)
            ent:SetNWEntity("TBMG_FireBabaTrapEnt", NULL)
            ent.TBMG_FireBabaLastBtns = nil
            local wep = ent:GetActiveWeapon()
            if IsValid(wep) then
                wep:SetNextPrimaryFire(now + 0.25)
                wep:SetNextSecondaryFire(now + 0.25)
            end
            ent:SetNoDraw(false)
            ent:SetNotSolid(false)
            ent:SetMoveType(MOVETYPE_WALK)
            ent:SetPos(exitPos)
            ent:SetVelocity(fwd * 330 + Vector(0, 0, 420))
            if TBMG_SendNotice then
                local msg = escapedByStruggle and "[Fire Baba Head] You broke free and got spat skyward!" or "[Fire Baba Head] Spat skyward out of the Fire Baba head!"
                TBMG_SendNotice(ent, msg, "255,140,185", 2.8)
            end
        elseif TBMG_IsNPC(ent) then
            ent.TBMG_FireBabaCaptured = nil
            ent:SetNoDraw(false)
            ent:SetNotSolid(false)
            local w = ent:GetActiveWeapon()
            if IsValid(w) then w:SetNoDraw(false) end
            ent:SetPos(exitPos)
            ent:SetVelocity(fwd * 290 + Vector(0, 0, 350))
        end
    end

    if not self.IsDead and not keepState then
        self:SetHeadState(HSTATE_SPIT_UP)
        self:SetStateStart(now - SPIT_WINDUP)
        self:SpitEffects()
    end
end

function ENT:SpitEffects()
    self:EmitSound("npc/barnacle/barnacle_bark2.wav", 94, 92, 1.0, CHAN_VOICE)
    self:EmitSound("physics/flesh/flesh_squishy_impact_hard" .. math.random(1, 4) .. ".wav", 90, math.random(88, 102), 1.0, CHAN_AUTO)
end

-- Swell up first; the victim stays inside until the pop.
function ENT:BeginSpit(escaped)
    if self.IsDead or self:GetHeadState() ~= HSTATE_UPSIDE_CHEW or not IsValid(self.TrappedEnt) then return end
    self.SpitEscaped = escaped
    self:SetHeadState(HSTATE_SPIT_UP)
    self:SetStateStart(CurTime())
    self:EmitSound("npc/barnacle/barnacle_gulp2.wav", 92, 94, 1.0, CHAN_VOICE)
end

function ENT:TriggerStruggleBump(ply)
    -- Only allow struggle punches during active chewing (let the 2 initial rolls finish first!)
    if self.IsDead or self:GetHeadState() ~= HSTATE_UPSIDE_CHEW then return end
    if ply and self.TrappedEnt ~= ply then return end
    local now = CurTime()
    if now < (self.NextStruggleAt or 0) then return end
    self.NextStruggleAt = now + 0.13

    local prevZone = self:GetLastBumpZone()
    local nextZone = math.random(1, 6)
    if nextZone == prevZone then nextZone = (nextZone % 6) + 1 end
    self:SetLastBumpZone(nextZone)
    self:SetBumpSeq(self:GetBumpSeq() + 1)
    self:SetLastBumpTime(now)
    self:SetFlinchEnd(now + 0.22)

    self:EmitSound("physics/rubber/rubber_tire_impact_soft" .. math.random(1, 3) .. ".wav", 90, math.random(96, 116), 0.95, CHAN_AUTO)

    local cnt = self:GetStruggleCount() + 1
    self:SetStruggleCount(cnt)
    if cnt >= STRUGGLES_NEEDED then
        self:BeginSpit(true)
    end
end

function ENT:StartNextHopStep(now)
    local stem = self.ParentStem
    if not IsValid(stem) or stem.IsDead then return false end
    local curPos  = self:GetPos()
    local stemPos = stem:GetPos() + Vector(0, 0, 26)
    local delta   = Vector(stemPos.x - curPos.x, stemPos.y - curPos.y, 0)
    local dist    = delta:Length()

    if dist <= 52 then
        -- Arrived back at the cut stem -> trigger neck regrowth & reset cycle!
        stem:BeginNeckRegrowth()
        self:Remove()
        return true
    end

    local dir = delta / dist
    local stepLen = math.min(dist, 92)
    local nextX = curPos.x + dir.x * stepLen
    local nextY = curPos.y + dir.y * stepLen
    local nextZ = self:TraceFloorZ(nextX, nextY, math.max(curPos.z, stemPos.z)) + 26

    self.HopFromPos    = curPos
    self.HopToPos      = Vector(nextX, nextY, nextZ)
    self.HopPhaseStart = now
    self.HopDur        = math.Clamp(0.32 + stepLen / 380, 0.34, 0.50)
    self:SetAimYaw(dir:Angle().y)
    self:EmitSound("physics/flesh/flesh_squishy_impact_hard" .. math.random(1, 4) .. ".wav", 82, math.random(106, 122), 0.85, CHAN_AUTO)
    return false
end

function ENT:BeginHopBackToStem()
    local now = CurTime()
    if not IsValid(self.ParentStem) or self.ParentStem.IsDead then
        -- Standalone (no stem) head: wait briefly then resume bouncing & hunting anywhere!
        self.LungeCount = 0
        self.NextLungeAllowed = now + 2.0
        self:SetHeadState(HSTATE_IDLE_HUNT)
        self:SetStateStart(now)
        return
    end
    self:SetHeadState(HSTATE_HOP_BACK)
    self:SetStateStart(now)
    self:StartNextHopStep(now)
end

function ENT:StartChaseHopToward(target, now)
    if not IsValid(target) then return false end
    local curPos = self:GetPos()
    local tPos   = target:GetPos()
    local delta  = Vector(tPos.x - curPos.x, tPos.y - curPos.y, 0)
    local dist   = delta:Length()
    if dist < 24 then return false end
    local dir = delta / dist
    local stepLen = math.min(dist * 0.65, 118)
    local rawX = curPos.x + dir.x * stepLen
    local rawY = curPos.y + dir.y * stepLen
    local nextX, nextY = self:ClampToStemLeash(rawX, rawY)

    local wallTr = util.TraceHull({
        start  = curPos + Vector(0, 0, 14),
        endpos = Vector(nextX, nextY, curPos.z + 14),
        mins   = Vector(-20, -20, -6),
        maxs   = Vector(20, 20, 20),
        filter = { self, self.Bullseye, self.ParentStem, target },
        mask   = MASK_SOLID_BRUSHONLY,
    })
    if wallTr.Hit then
        nextX, nextY = wallTr.HitPos.x, wallTr.HitPos.y
    end
    local nextZ = self:TraceFloorZ(nextX, nextY, math.max(curPos.z, tPos.z)) + 26

    self.HopFromPos    = curPos
    self.HopToPos      = Vector(nextX, nextY, nextZ)
    self.HopPhaseStart = now
    self.HopDur        = math.Clamp(0.32 + stepLen / 380, 0.34, 0.50)
    self:SetAimYaw(dir:Angle().y)
    self:SetHeadState(HSTATE_HOP_CHASE)
    self:SetStateStart(now)
    self:EmitSound("physics/flesh/flesh_squishy_impact_hard" .. math.random(1, 4) .. ".wav", 82, math.random(106, 122), 0.85, CHAN_AUTO)
    return true
end

function ENT:OnTakeDamage(dmginfo)
    if self.IsDead then return end
    local att = dmginfo:GetAttacker()
    local inf = dmginfo:GetInflictor()
    if IsValid(self.TrappedEnt) and (att == self.TrappedEnt or inf == self.TrappedEnt) then return end
    if IsValid(att) and att:IsPlayer() and att:GetNWBool("TBMG_FireBabaTrapped", false) then return end
    if dmginfo:IsDamageType(DMG_BURN) then return end

    local dmg = dmginfo:GetDamage()
    if dmg <= 0 then return end

    self:SetHealth(self:Health() - dmg)
    self:SetFlinchEnd(CurTime() + 0.24)

    local ed = EffectData()
    ed:SetOrigin(dmginfo:GetDamagePosition())
    ed:SetColor(1)
    util.Effect("BloodImpact", ed, true, true)

    if self:Health() <= 0 then
        self.IsDead = true
        self:SetHeadState(HSTATE_DEAD)
        self:SetStateStart(CurTime())
        self:SetSolid(SOLID_NONE)
        -- Snap dead head cleanly onto the floor so it never freezes or glitches mid-air!
        local p = self:GetPos()
        local floorZ = self:TraceFloorZ(p.x, p.y, p.z)
        self:SetPos(Vector(p.x, p.y, floorZ + 18))
        if IsValid(self.TrappedEnt) then self:ReleaseVictim(false) end
        if IsValid(self.Bullseye) then
            self.Bullseye:Remove()
            self.Bullseye = nil
        end
        if IsValid(self.ParentStem) and self.ParentStem.KillFromDetachedHead then
            self.ParentStem:KillFromDetachedHead()
        end
        self:EmitSound("npc/barnacle/barnacle_die1.wav", 94, 114, 1.0, CHAN_VOICE)
        timer.Simple(2.4, function() if IsValid(self) then self:Remove() end end)
    end
end

function ENT:OnRemove()
    if IsValid(self.TrappedEnt) then self:ReleaseVictim(false) end
    if IsValid(self.Bullseye) then
        self.Bullseye:Remove()
        self.Bullseye = nil
    end
end

function ENT:Think()
    local now = CurTime()
    local dt  = 0.03
    if self.IsDead or (TBMG_IsAIDisabled and TBMG_IsAIDisabled()) then
        self:NextThink(now + 0.25)
        return true
    end

    if IsValid(self.Bullseye) then
        self.Bullseye:SetPos(self:GetPos() + Vector(0, 0, 14))
        if now >= (self.NextRelRefresh or 0) then
            self.NextRelRefresh = now + 2.0
            for _, npc in ipairs(ents.FindInSphere(self:GetPos(), 1100)) do
                if IsValid(npc) and npc:IsNPC() and npc ~= self.Bullseye and npc:Health() > 0 and not npc.BG_BullseyeOwner then
                    npc:AddEntityRelationship(self.Bullseye, D_HT, 95)
                end
            end
        end
    end

    local st = self:GetHeadState()
    local elapsed = now - (self:GetStateStart() or now)

    if st == HSTATE_WINDUP then
        -- Mouth facing sky opens SUPER WIDE right before launching the attack!
        dt = 0.03
        if elapsed >= 0.42 then
            self:LaunchAirborneLunge(self.PendingTarget)
        end

    elseif st == HSTATE_AIR_LUNGE then
        dt = 0.025
        local frac = math.Clamp(elapsed / (self.ArcDuration or 0.65), 0, 1)
        local p = LerpVector(frac, self.ArcStartPos, self.ArcEndPos)
        p.z = p.z + math.sin(frac * math.pi) * (self.ArcHeight or 92)
        self:SetPos(p)

        -- Check if the descending wide blanket mouth scoops up a player or NPC!
        if frac >= 0.22 then
            local ignorePly = TBMG_IgnorePlayers and TBMG_IgnorePlayers() or false
            for _, ent in ipairs(ents.FindInSphere(p, 76)) do
                if IsValid(ent) and ent ~= self and ent ~= self.Bullseye and ent ~= self.ParentStem then
                    local ok = false
                    if ent:IsPlayer() then
                        ok = (not ignorePly) and ent:Alive()
                            and not ent:GetNWBool("TBMG_FireBabaTrapped", false)
                            and not ent:GetNWBool("TBMG_VenusTrapped", false)
                            and not ent:GetNWBool("TBMG_HiddenInBush", false)
                            and not (BARNACLE_GIANT and BARNACLE_GIANT.IsPlayerTrappedAnywhere and BARNACLE_GIANT.IsPlayerTrappedAnywhere(ent))
                            and not (BARNACLE_GIANT and BARNACLE_GIANT.IsPlayerSwallowed(ent))
                    elseif TBMG_IsNPC(ent) then
                        ok = ent:Health() > 0
                            and not ent.BG_BullseyeOwner
                            and not ent.TBMG_FireBabaCaptured
                            and ent:GetClass() ~= "npc_barnacle"
                            and ent:GetClass() ~= "npc_bullseye"
                            and not (BARNACLE_GIANT and BARNACLE_GIANT.IsNPCSwallowed(ent))
                    end
                    if ok and ent:NearestPoint(p):Distance(p) <= 58 then
                        if self:CaptureVictim(ent) then
                            self:NextThink(now + 0.03)
                            return true
                        end
                    end
                end
            end
        end

        if frac >= 1.0 then
            self:EmitSound("physics/flesh/flesh_squishy_impact_hard2.wav", 88, 102, 0.9, CHAN_AUTO)
            self:SetHeadState(HSTATE_RECOVER)
            self:SetStateStart(now)
        end

    elseif st == HSTATE_ROLL_TWICE then
        -- Rolls TWO FULL TIMES across the floor before beginning intense chewing!
        dt = 0.025
        local victim = self.TrappedEnt
        local alive = IsValid(victim) and ((victim:IsPlayer() and victim:Alive()) or (TBMG_IsNPC(victim) and victim:Health() > 0))
        if not alive then
            self:ReleaseVictim(false)
            self:NextThink(now + 0.04)
            return true
        end

        local rf = math.Clamp(elapsed / ROLL_DURATION, 0, 1)
        local p = LerpVector(rf, self.RollStartPos, self.RollEndPos)
        -- Two distinct bouncy roll arcs!
        p.z = p.z + math.abs(math.sin(rf * math.pi * 2)) * 22
        self:SetPos(p)
        victim:SetPos(p + Vector(0, 0, 4))

        if rf >= 0.48 and self.RollThudCount < 1 then
            self.RollThudCount = 1
            self:EmitSound("physics/flesh/flesh_squishy_impact_hard3.wav", 88, 96, 0.95, CHAN_AUTO)
        elseif rf >= 0.94 and self.RollThudCount < 2 then
            self.RollThudCount = 2
            self:EmitSound("physics/flesh/flesh_squishy_impact_hard4.wav", 90, 92, 0.95, CHAN_AUTO)
        end

        if rf >= 1.0 then
            self:SetPos(self.RollEndPos)
            self:SetHeadState(HSTATE_UPSIDE_CHEW)
            self:SetStateStart(now)
            self.NextChewDmg   = now + 1.5
            self.NextChewSound = now + 0.1
        end

    elseif st == HSTATE_UPSIDE_CHEW then
        -- VERY FAST, INTENSE CHEWING facing the sky -> auto-spits after 16 seconds!
        dt = 0.03
        local victim = self.TrappedEnt
        local alive = IsValid(victim) and ((victim:IsPlayer() and victim:Alive()) or (TBMG_IsNPC(victim) and victim:Health() > 0))
        if not alive then
            self:ReleaseVictim(false)
            self:NextThink(now + 0.04)
            return true
        end
        if elapsed >= MAX_CHEW_SECONDS then
            self:BeginSpit(false)
            self:NextThink(now + 0.03)
            return true
        end

        victim:SetPos(self:GetPos() + Vector(0, 0, 4))

        if TBMG_IsNPC(victim) and now >= (self.NextStruggleAt or 0) + 0.45 then
            self:TriggerStruggleBump(nil)
        end

        -- Rapid rhythmic chomp sound matching the super-fast chewing!
        if now >= (self.NextChewSound or 0) then
            self.NextChewSound = now + 0.34
            self:EmitSound("npc/barnacle/barnacle_crunch2.wav", 82, math.random(112, 128), 0.72, CHAN_AUTO)
        end

        -- Gentle damage tick so a player survives through the intense 16s chew & gets auto-spat!
        if now >= (self.NextChewDmg or 0) then
            self.NextChewDmg = now + 1.85
            local dmg = DamageInfo()
            dmg:SetDamage(victim:IsPlayer() and 3 or 14)
            dmg:SetDamageType(DMG_SLASH)
            dmg:SetAttacker(self)
            dmg:SetInflictor(self)
            victim:TakeDamageInfo(dmg)
        end

    elseif st == HSTATE_SPIT_UP then
        dt = 0.03
        local held = self.TrappedEnt
        if IsValid(held) then
            local alive = (held:IsPlayer() and held:Alive()) or (TBMG_IsNPC(held) and held:Health() > 0)
            if not alive then
                self:ReleaseVictim(false)
            elseif elapsed >= SPIT_WINDUP then
                self:ReleaseVictim(self.SpitEscaped, true)
                self:SpitEffects()
            else
                held:SetPos(self:GetPos() + Vector(0, 0, 4))
            end
        elseif elapsed >= SPIT_TOTAL then
            self:BeginHopBackToStem()
        end

    elseif st == HSTATE_RECOVER then
        dt = 0.05
        if elapsed >= 0.55 then
            if IsValid(self.ParentStem) and not self.ParentStem.IsDead then
                if self.LungeCount < MAX_LUNGES then
                    local nextPrey = self:FindNearestPrey(320)
                    if IsValid(nextPrey) then
                        self:BeginAttackWindup(nextPrey)
                        self:NextThink(now + 0.03)
                        return true
                    end
                end
                self:BeginHopBackToStem()
            else
                self.LungeCount = 0
                self.NextLungeAllowed = now + 1.2
                self:SetHeadState(HSTATE_IDLE_HUNT)
                self:SetStateStart(now)
            end
        end

    elseif st == HSTATE_IDLE_HUNT then
        dt = 0.06
        if now >= (self.SpawnGraceUntil or 0) then
            -- Standalone (no stem) scans far across the map; stem-linked stays within 3 player heights (~216u)!
            local scanRange = IsValid(self.ParentStem) and 320 or 1600
            local prey = self:FindNearestPrey(scanRange)
            if IsValid(prey) then
                local delta = prey:GetPos() - self:GetPos()
                local dist  = delta:Length2D()
                local targetYaw = delta:Angle().y
                self:SetAimYaw(math.ApproachAngle(self:GetAimYaw(), targetYaw, 20))
                if dist <= 290 and now >= (self.NextLungeAllowed or 0) then
                    self:BeginAttackWindup(prey)
                    self:NextThink(now + 0.03)
                    return true
                elseif dist > 220 and elapsed >= 0.36 then
                    if self:StartChaseHopToward(prey, now) then
                        self:NextThink(now + 0.03)
                        return true
                    end
                end
            end
        end

    elseif st == HSTATE_HOP_CHASE then
        dt = 0.025
        local hopFrac = math.Clamp((now - (self.HopPhaseStart or now)) / (self.HopDur or 0.40), 0, 1)
        local p = LerpVector(hopFrac, self.HopFromPos, self.HopToPos)
        p.z = p.z + math.sin(hopFrac * math.pi) * 52
        self:SetPos(p)
        if hopFrac >= 1.0 then
            self:SetHeadState(HSTATE_IDLE_HUNT)
            self:SetStateStart(now)
        end

    elseif st == HSTATE_HOP_BACK then
        dt = 0.025
        if not IsValid(self.ParentStem) or self.ParentStem.IsDead then
            self.LungeCount = 0
            self.NextLungeAllowed = now + 1.0
            self:SetHeadState(HSTATE_IDLE_HUNT)
            self:SetStateStart(now)
            self:NextThink(now + 0.08)
            return true
        end
        local hopFrac = math.Clamp((now - (self.HopPhaseStart or now)) / (self.HopDur or 0.42), 0, 1)
        local p = LerpVector(hopFrac, self.HopFromPos, self.HopToPos)
        p.z = p.z + math.sin(hopFrac * math.pi) * 52
        self:SetPos(p)

        if hopFrac >= 1.0 then
            local finished = self:StartNextHopStep(now)
            if finished then return true end
        end
    end

    self:NextThink(now + dt)
    return true
end
