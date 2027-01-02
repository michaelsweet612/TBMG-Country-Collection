AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- ============================================================================
-- THE BIG FURRY NPC (ent_tbmg_big_furry)
--   • Towering VRChat-avatar-style sculpted giant anthro wolf/fox (~240u tall)
--   • 5000 HP giant boss NPC
--   • Attack 1 (Pick Up -> Mouth Toss -> Slow Neck Swallow -> Belly):
--       - Picks up player in giant paw, puts them in mouth & tosses them around
--       - Stage 1 (Mouth):  10 punches to escape!
--       - Stage 2 (Neck):   Slowly slides down neck — 20 punches to escape!
--       - Stage 3 (Belly):  Finally lands in belly — 45 punches to escape!
--   • Attack 2 (Giant Sit):
--       - Drops into a seated pose right on top of the player, pinning them
--         underneath until they punch/shove free (12 punches) or it stands up!
-- ============================================================================

local BFSTATE_IDLE     = 0
local BFSTATE_CHASE    = 1
local BFSTATE_PICKUP   = 2
local BFSTATE_IN_MOUTH = 3
local BFSTATE_THROAT   = 4
local BFSTATE_BELLY    = 5
local BFSTATE_SPITOUT  = 6
local BFSTATE_SIT_DROP = 7
local BFSTATE_SITTING  = 8
local BFSTATE_STANDUP  = 9
local BFSTATE_DEAD     = 10

local MAX_HP           = 5000
local DETECT_RANGE     = 1400
local GRAB_RANGE       = 155
local WALK_SPEED       = 165

local PICKUP_DUR       = 0.95
local MOUTH_DUR_PLY    = 5.20   -- Tossed around in mouth before swallowed into neck
local THROAT_DUR_PLY   = 6.00   -- Slowly descends down the neck into the belly
local MOUTH_DUR_NPC    = 0.70
local THROAT_DUR_NPC   = 0.65
local SPITOUT_DUR      = 1.05
local SIT_DROP_DUR     = 0.52
local SIT_HOLD_DUR     = 7.00
local STANDUP_DUR      = 0.75

local STRUGGLES_MOUTH  = 10
local STRUGGLES_NECK   = 20
local STRUGGLES_BELLY  = 45
local STRUGGLES_SIT    = 12

local MOUTH_DMG_INT    = 1.40
local MOUTH_DMG_PLY    = 1
local THROAT_DMG_INT   = 1.15
local THROAT_DMG_PLY   = 2
local BELLY_DMG_INT    = 0.85
local BELLY_DMG_PLY    = 4
local BELLY_DMG_NPC    = 65
local SIT_IMPACT_DMG   = 18
local SIT_TICK_INT     = 1.00
local SIT_TICK_DMG     = 2

function ENT:IsVictimImmune(ent, now)
    return ent.TBMG_BigFurryImmuneEnt == self and now < (ent.TBMG_BigFurryImmuneUntil or 0)
end

function ENT:SpawnFunction(ply, tr, ClassName)
    if not tr.Hit then return end
    local ent = ents.Create(ClassName)
    ent:SetPos(tr.HitPos)
    ent:SetAngles(Angle(0, ply:EyeAngles().y + 180, 0))
    ent:Spawn()
    ent:Activate()
    return ent
end

function ENT:SnapToFloor()
    local pos = self:GetPos()
    local me, bull = self, self.Bullseye
    local function floorFilter(e)
        return e ~= me and e ~= bull and not e:IsPlayer() and not TBMG_IsNPC(e)
    end
    local tr = util.TraceLine({
        start  = Vector(pos.x, pos.y, pos.z + 96),
        endpos = Vector(pos.x, pos.y, pos.z - 256),
        filter = floorFilter,
        mask   = MASK_SOLID,
    })
    if tr.Hit and not tr.StartSolid then
        self:SetPos(tr.HitPos)
        if IsValid(self.Bullseye) then
            self.Bullseye:SetPos(tr.HitPos + Vector(0, 0, 125))
        end
    end
end

function ENT:Initialize()
    self.IsBigFurry       = true
    self.IsDead           = false
    self.PrintName        = "The Big Furry"
    self.Bullseye         = nil
    self.TrappedEnt       = NULL
    self.GrabStartPos     = Vector(0, 0, 0)
    self.SpawnGraceUntil  = CurTime() + 2.2
    self.NextAttackAt     = CurTime() + 2.2
    self.NextStepSound    = CurTime() + 0.5
    self.NextDmgAt        = 0
    self.NextStruggleAt   = 0
    self.NextRelRefresh   = CurTime() + math.Rand(0.8, 2.0)
    self.NextPreyScan     = 0
    self.CachedPrey       = NULL
    self.CachedPreyDist   = 99999
    self.SavedMoveType    = MOVETYPE_WALK
    self.DidSitImpact     = false

    self:SetModel("models/hunter/misc/sphere075x075.mdl")
    self:SetSolid(SOLID_BBOX)
    self:SetMoveType(MOVETYPE_NONE)
    self:SetCollisionBounds(Vector(-42, -42, 0), Vector(42, 42, 215))
    self:SetCollisionGroup(COLLISION_GROUP_NONE)
    self:DrawShadow(false)
    self:SetMaxHealth(MAX_HP)
    self:SetHealth(MAX_HP)

    self:SetFurryState(BFSTATE_IDLE)
    self:SetStateStart(CurTime())
    self:SetAimYaw(self:GetAngles().y)
    self:SetAimPitch(0)
    self:SetJawOpen(0)
    self:SetMoveSpeed(0)
    self:SetThroatProg(0)
    self:SetStruggleCount(0)
    self:SetStruggleNeeded(STRUGGLES_MOUTH)
    self:SetLastBumpZone(1)
    self:SetBumpSeq(0)
    self:SetLastBumpTime(0)
    self:SetFlinchEnd(0)
    self:SetTrappedVictim(NULL)
    self:SetTargetEnt(NULL)

    self:SnapToFloor()
    timer.Simple(0.05, function()
        if IsValid(self) and not self.IsDead then
            self:CreateNPCTargetBullseye()
        end
    end)
end

function ENT:CreateNPCTargetBullseye()
    if IsValid(self.Bullseye) then return end
    local bull = ents.Create("npc_bullseye")
    if not IsValid(bull) then return end
    bull:SetPos(self:GetPos() + Vector(0, 0, 125))
    bull:SetAngles(self:GetAngles())
    bull:SetKeyValue("spawnflags", "65536")
    bull:SetKeyValue("health", "99999")
    bull:Spawn()
    bull:Activate()
    bull:SetSolid(SOLID_BBOX)
    bull:SetCollisionBounds(Vector(-36, -36, -48), Vector(36, 36, 48))
    bull:SetCollisionGroup(COLLISION_GROUP_WEAPON)
    bull:SetNoDraw(true)
    bull:SetHealth(99999)
    bull:SetMaxHealth(99999)
    bull.BG_BullseyeOwner = self
    bull.DoNotDuplicate   = true
    self.Bullseye = bull
end

function ENT:GetFwdVec()
    local y = math.rad(self:GetAimYaw())
    return Vector(math.cos(y), math.sin(y), 0)
end

function ENT:GetMouthWorldPos()
    return self:GetPos() + self:GetFwdVec() * 28 + Vector(0, 0, 182)
end

function ENT:GetNeckWorldPos(prog)
    local p = math.Clamp(prog or 0, 0, 1)
    return self:GetPos() + self:GetFwdVec() * Lerp(p, 16, 10) + Vector(0, 0, Lerp(p, 174, 126))
end

function ENT:GetBellyWorldPos()
    return self:GetPos() + self:GetFwdVec() * 14 + Vector(0, 0, 112)
end

function ENT:IsTargetValidPrey(ent, now)
    if not IsValid(ent) or ent == self or ent == self.Bullseye then return false end
    local ignorePly = TBMG_IgnorePlayers and TBMG_IgnorePlayers() or false
    if ent:IsPlayer() then
        return (not ignorePly) and ent:Alive()
            and not ent:GetNWBool("TBMG_BigFurryTrapped", false)
            and not ent:GetNWBool("TBMG_FurryGrabbed", false)
            and not ent:GetNWBool("TBMG_EchidnaTrapped", false)
            and not ent:GetNWBool("TBMG_FrogTrapped", false)
            and not ent:GetNWBool("TBMG_VenusTrapped", false)
            and not ent:GetNWBool("TBMG_FireBabaTrapped", false)
            and not ent:GetNWBool("TBMG_DekuTrapped", false)
            and not ent:GetNWBool("TBMG_GobblerGrabbed", false)
            and not ent:GetNWBool("TBMG_HiddenInBush", false)
            and not (BARNACLE_GIANT and BARNACLE_GIANT.IsPlayerSwallowed(ent))
            and not self:IsVictimImmune(ent, now)
    elseif TBMG_IsNPC(ent) then
        return ent:Health() > 0
            and not ent.BG_BullseyeOwner
            and not ent.TBMG_BigFurryCaptured
            and not ent.TBMG_FrogCaptured
            and not ent.TBMG_VenusCaptured
            and ent:GetClass() ~= "npc_barnacle"
            and ent:GetClass() ~= "npc_bullseye"
            and not (BARNACLE_GIANT and BARNACLE_GIANT.IsNPCSwallowed(ent))
            and not self:IsVictimImmune(ent, now)
    end
    return false
end

function ENT:FindNearestPrey(maxRange)
    local pos = self:GetPos()
    local now = CurTime()
    local best, bestD2 = nil, maxRange * maxRange
    for _, ent in ipairs(ents.FindInSphere(pos, maxRange)) do
        if self:IsTargetValidPrey(ent, now) then
            local d2 = pos:DistToSqr(ent:GetPos())
            if d2 < bestD2 then
                bestD2 = d2
                best = ent
            end
        end
    end
    return best, best and math.sqrt(bestD2) or (maxRange + 1)
end

function ENT:LockVictim(ent, now, hideNow)
    self.TrappedEnt   = ent
    self.GrabStartPos = ent:GetPos()
    self:SetTrappedVictim(ent)
    self:SetStruggleCount(0)

    if ent:IsPlayer() then
        self.SavedMoveType = ent:GetMoveType()
        ent:SetMoveType(MOVETYPE_NONE)
        ent:SetNoDraw(hideNow and true or false)
        ent:SetNotSolid(true)
        ent:SetNWBool("TBMG_BigFurryTrapped", true)
        ent:SetNWEntity("TBMG_BigFurryEnt", self)
        ent.TBMG_BigFurryLastBtns = 0
        local wep = ent:GetActiveWeapon()
        if IsValid(wep) then
            wep:SetNextPrimaryFire(now + 999)
            wep:SetNextSecondaryFire(now + 999)
        end
    elseif TBMG_IsNPC(ent) then
        ent:SetNotSolid(true)
        ent.TBMG_BigFurryCaptured = true
        if hideNow then
            ent:SetNoDraw(true)
            local w = ent:GetActiveWeapon()
            if IsValid(w) then w:SetNoDraw(true) end
        end
    end
end

function ENT:StartPickupAttack(ent, now)
    if not IsValid(ent) or IsValid(self.TrappedEnt) then return end
    if ent:IsPlayer() and not (BARNACLE_GIANT and BARNACLE_GIANT.IsPlayerEatingEnabled()) then
        self:StartSitAttack(ent, now)
        return
    end

    self:LockVictim(ent, now, false)
    self:SetFurryState(BFSTATE_PICKUP)
    self:SetStateStart(now)
    self:SetMoveSpeed(0)
    self:SetJawOpen(0.35)
    self:SetThroatProg(0)
    self:SetStruggleNeeded(STRUGGLES_MOUTH)

    self:EmitSound("physics/body/body_medium_impact_soft" .. math.random(1, 5) .. ".wav", 92, 85, 0.9, CHAN_BODY)
    if ent:IsPlayer() then
        ent:ViewPunch(Angle(-10, math.Rand(-8, 8), 0))
        if TBMG_SendNotice then
            TBMG_SendNotice(ent, "[The Big Furry] Picked you up in its giant paw!", "95,220,255", 2.4)
        end
    end
end

function ENT:StartSitAttack(ent, now)
    if not IsValid(ent) or IsValid(self.TrappedEnt) then return end

    self:LockVictim(ent, now, false)
    self.DidSitImpact = false
    self:SetFurryState(BFSTATE_SIT_DROP)
    self:SetStateStart(now)
    self:SetMoveSpeed(0)
    self:SetJawOpen(0.15)
    self:SetStruggleCount(0)
    self:SetStruggleNeeded(STRUGGLES_SIT)
    self:SetCollisionBounds(Vector(-46, -46, 0), Vector(46, 46, 150))

    -- Move right over the victim to sit squarely on them
    local tgtPos = ent:GetPos()
    self:SetPos(Vector(tgtPos.x, tgtPos.y, self:GetPos().z))
    self:SnapToFloor()

    self:EmitSound("physics/body/body_medium_impact_soft2.wav", 90, 74, 0.85, CHAN_BODY)
    if ent:IsPlayer() and TBMG_SendNotice then
        TBMG_SendNotice(ent, "[The Big Furry] Watch out — The Big Furry is sitting right on you!", "130,225,255", 2.6)
    end
end

function ENT:EnterMouthStage(now)
    local ent = self.TrappedEnt
    if not IsValid(ent) then
        self:ReleaseVictim(false)
        return
    end

    self:SetFurryState(BFSTATE_IN_MOUTH)
    self:SetStateStart(now)
    self:SetJawOpen(0.65)
    self:SetThroatProg(0)
    self:SetStruggleCount(0)
    self:SetStruggleNeeded(STRUGGLES_MOUTH)
    self.NextDmgAt = now + MOUTH_DMG_INT

    ent:SetNoDraw(true)
    ent:SetNotSolid(true)
    if TBMG_IsNPC(ent) then
        local w = ent:GetActiveWeapon()
        if IsValid(w) then w:SetNoDraw(true) end
    end
    ent:SetPos(self:GetMouthWorldPos() - Vector(0, 0, 24))

    self:EmitSound("npc/barnacle/barnacle_crunch2.wav", 90, 82, 0.85, CHAN_WEAPON)
    if ent:IsPlayer() and TBMG_SendGuide then
        TBMG_SendGuide(ent, "[The Big Furry] In its mouth! Punch 10 times ([CLICK], [E], [R], or [SPACE]) to break out before it swallows you!")
    end
end

function ENT:EnterThroatStage(now)
    local ent = self.TrappedEnt
    if not IsValid(ent) then
        self:ReleaseVictim(false)
        return
    end

    self:SetFurryState(BFSTATE_THROAT)
    self:SetStateStart(now)
    self:SetJawOpen(0.0)
    self:SetThroatProg(0.0)
    -- Reset punch progress for the neck stage: 20 punches needed!
    self:SetStruggleCount(0)
    self:SetStruggleNeeded(STRUGGLES_NECK)
    self.NextDmgAt = now + THROAT_DMG_INT

    self:EmitSound("npc/barnacle/barnacle_gulp1.wav", 95, 76, 1.0, CHAN_VOICE)
    self:EmitSound("npc/barnacle/barnacle_gulp2.wav", 90, 70, 0.90, CHAN_AUTO)
    if ent:IsPlayer() then
        ent:ViewPunch(Angle(14, math.Rand(-5, 5), 0))
        if TBMG_SendNotice then
            TBMG_SendNotice(ent, "[The Big Furry] GULP! Sliding down its neck — 20 punches to escape!", "120,210,255", 3.2)
        end
    end
end

function ENT:EnterBellyStage(now)
    local ent = self.TrappedEnt
    if not IsValid(ent) then
        self:ReleaseVictim(false)
        return
    end

    self:SetFurryState(BFSTATE_BELLY)
    self:SetStateStart(now)
    self:SetJawOpen(0.0)
    self:SetThroatProg(1.0)
    -- Reset punch progress for the belly stage: 45 punches needed!
    self:SetStruggleCount(0)
    self:SetStruggleNeeded(STRUGGLES_BELLY)
    self.NextDmgAt = now + (ent:IsPlayer() and BELLY_DMG_INT or 0.40)

    self:EmitSound("ambient/levels/canals/toxic_slime_gurgle4.wav", 90, 74, 0.95, CHAN_AUTO)
    if ent:IsPlayer() then
        ent:ViewPunch(Angle(10, 0, 0))
        if TBMG_SendNotice then
            TBMG_SendNotice(ent, "[The Big Furry] Landed in its belly! Punch 45 times to break out!", "255,140,115", 3.6)
        end
    end
end

function ENT:ReleaseVictim(escapedByStruggle, wasSitting)
    local ent = self.TrappedEnt
    self.TrappedEnt = NULL
    self:SetTrappedVictim(NULL)
    self:SetStruggleCount(0)
    self:SetThroatProg(0)
    self:SetCollisionBounds(Vector(-42, -42, 0), Vector(42, 42, 215))

    local fwd = self:GetFwdVec()
    local launchZ = wasSitting and 28 or 120
    local exitOrigin = self:GetPos() + fwd * 95 + Vector(0, 0, launchZ)

    local tr = util.TraceHull({
        start  = self:GetPos() + Vector(0, 0, 64),
        endpos = exitOrigin,
        mins   = Vector(-16, -16, 0),
        maxs   = Vector(16, 16, 72),
        filter = { self, self.Bullseye, ent },
        mask   = MASK_PLAYERSOLID,
    })
    local exitPos = tr.Hit and (tr.HitPos - fwd * 18) or exitOrigin

    local now = CurTime()
    if IsValid(ent) then
        if ent:IsPlayer() then
            ent:SetNWBool("TBMG_BigFurryTrapped", false)
            ent:SetNWEntity("TBMG_BigFurryEnt", NULL)
            ent.TBMG_BigFurryLastBtns = nil
            local wep = ent:GetActiveWeapon()
            if IsValid(wep) then
                wep:SetNextPrimaryFire(now + 0.25)
                wep:SetNextSecondaryFire(now + 0.25)
            end
            ent:SetNoDraw(false)
            ent:SetNotSolid(false)
            if ent:Alive() then
                ent:SetMoveType(MOVETYPE_WALK)
                ent:SetPos(exitPos)
                ent:SetVelocity(fwd * 320 + Vector(0, 0, wasSitting and 160 or 210))
            end
            ent.TBMG_BigFurryImmuneEnt   = self
            ent.TBMG_BigFurryImmuneUntil = now + 2.8
            if escapedByStruggle and TBMG_SendNotice then
                local msg = wasSitting and "[The Big Furry] You shoved yourself free from underneath!" or "[The Big Furry] You punched your way out of The Big Furry!"
                TBMG_SendNotice(ent, msg, "120,255,165", 3.0)
            end
        elseif TBMG_IsNPC(ent) then
            ent.TBMG_BigFurryCaptured = nil
            ent:SetNoDraw(false)
            ent:SetNotSolid(false)
            local w = ent:GetActiveWeapon()
            if IsValid(w) then w:SetNoDraw(false) end
            ent:SetPos(exitPos)
            ent:SetVelocity(fwd * 280 + Vector(0, 0, 150))
            ent.TBMG_BigFurryImmuneEnt   = self
            ent.TBMG_BigFurryImmuneUntil = now + 2.8
        end
    end

    if not self.IsDead then
        if wasSitting then
            self.NextAttackAt = now + 2.8
            self:SetFurryState(BFSTATE_STANDUP)
            self:SetStateStart(now)
            self:SetJawOpen(0.0)
        elseif escapedByStruggle then
            self.NextAttackAt = now + 3.4
            self:SetFurryState(BFSTATE_SPITOUT)
            self:SetStateStart(now)
            self:SetJawOpen(0.90)
            self:EmitSound("npc/barnacle/barnacle_bark2.wav", 94, 76, 0.95, CHAN_VOICE)
        else
            self.NextAttackAt = now + 2.0
            self:SetFurryState(BFSTATE_IDLE)
            self:SetStateStart(now)
            self:SetJawOpen(0.0)
            self:EmitSound("npc/barnacle/barnacle_gulp2.wav", 86, 68, 0.85, CHAN_VOICE)
        end
    end
end

function ENT:TriggerStruggleBump(ply)
    local st = self:GetFurryState()
    if self.IsDead then return end
    if st ~= BFSTATE_IN_MOUTH and st ~= BFSTATE_THROAT and st ~= BFSTATE_BELLY and st ~= BFSTATE_SITTING then return end
    if ply and self.TrappedEnt ~= ply then return end

    local now = CurTime()
    if now < (self.NextStruggleAt or 0) then return end
    self.NextStruggleAt = now + 0.11

    local prevZone = self:GetLastBumpZone()
    local nextZone = math.random(1, 4)
    if nextZone == prevZone then nextZone = (nextZone % 4) + 1 end

    self:SetLastBumpZone(nextZone)
    self:SetBumpSeq(self:GetBumpSeq() + 1)
    self:SetLastBumpTime(now)
    self:SetFlinchEnd(now + 0.20)

    self:EmitSound("physics/rubber/rubber_tire_impact_soft" .. math.random(1, 3) .. ".wav", 88, math.random(86, 108), 0.9, CHAN_AUTO)
    self:EmitSound("physics/flesh/flesh_impact_hard" .. math.random(1, 4) .. ".wav", 80, math.random(84, 104), 0.6, CHAN_WEAPON)

    local cnt = self:GetStruggleCount() + 1
    self:SetStruggleCount(cnt)

    if cnt >= self:GetStruggleNeeded() then
        self:ReleaseVictim(true, st == BFSTATE_SITTING)
    end
end

local STRUGGLE_MASK = bit.bor(IN_ATTACK, IN_ATTACK2, IN_USE, IN_JUMP, IN_RELOAD)

hook.Add("StartCommand", "TBMG_BigFurryBlockWeapons", function(ply, cmd)
    if not IsValid(ply) or not ply:Alive() or not ply:GetNWBool("TBMG_BigFurryTrapped", false) then return end
    local btns = cmd:GetButtons()
    local prev = ply.TBMG_BigFurryLastBtns or 0
    local newlyPressed = bit.band(btns, bit.bnot(prev))
    ply.TBMG_BigFurryLastBtns = btns

    if bit.band(newlyPressed, STRUGGLE_MASK) ~= 0 then
        local furry = ply:GetNWEntity("TBMG_BigFurryEnt", NULL)
        if IsValid(furry) and furry.TriggerStruggleBump then
            furry:TriggerStruggleBump(ply)
        end
    end

    local wep = ply:GetActiveWeapon()
    if IsValid(wep) then
        local lockUntil = CurTime() + 1.0
        if wep:GetNextPrimaryFire() < lockUntil then wep:SetNextPrimaryFire(lockUntil) end
        if wep:GetNextSecondaryFire() < lockUntil then wep:SetNextSecondaryFire(lockUntil) end
    end
    cmd:RemoveKey(IN_ATTACK)
    cmd:RemoveKey(IN_ATTACK2)
    cmd:RemoveKey(IN_RELOAD)
end)

hook.Add("PlayerSwitchWeapon", "TBMG_BigFurryLockSwitch", function(ply)
    if IsValid(ply) and ply:GetNWBool("TBMG_BigFurryTrapped", false) then
        return true
    end
end)

hook.Add("KeyPress", "TBMG_BigFurryStruggleKey", function(ply, key)
    if key ~= IN_USE and key ~= IN_JUMP then return end
    if not IsValid(ply) or not ply:Alive() or not ply:GetNWBool("TBMG_BigFurryTrapped", false) then return end
    local furry = ply:GetNWEntity("TBMG_BigFurryEnt", NULL)
    if IsValid(furry) and furry.TriggerStruggleBump then
        furry:TriggerStruggleBump(ply)
    end
end)

local function ClearBigFurryTrapState(ply)
    if not IsValid(ply) then return end
    if ply:GetNWBool("TBMG_BigFurryTrapped", false) then
        local furry = ply:GetNWEntity("TBMG_BigFurryEnt", NULL)
        if IsValid(furry) and furry.ReleaseVictim then
            furry:ReleaseVictim(false, furry:GetFurryState() == BFSTATE_SITTING or furry:GetFurryState() == BFSTATE_SIT_DROP)
        end
        ply:SetNWBool("TBMG_BigFurryTrapped", false)
        ply:SetNWEntity("TBMG_BigFurryEnt", NULL)
        ply.TBMG_BigFurryLastBtns = nil
        ply:SetNoDraw(false)
        ply:SetNotSolid(false)
        if ply:Alive() and ply:GetMoveType() == MOVETYPE_NONE then
            ply:SetMoveType(MOVETYPE_WALK)
        end
    end
end

hook.Add("PlayerDeath", "TBMG_BigFurryReleaseOnDeath", ClearBigFurryTrapState)
hook.Add("PlayerSilentDeath", "TBMG_BigFurryReleaseOnSilentDeath", ClearBigFurryTrapState)
hook.Add("PlayerSpawn", "TBMG_BigFurryClearOnSpawn", ClearBigFurryTrapState)
hook.Add("PlayerDisconnected", "TBMG_BigFurryClearOnDisconnect", ClearBigFurryTrapState)

function ENT:OnTakeDamage(dmginfo)
    if self.IsDead then return end
    local att = dmginfo:GetAttacker()
    local inf = dmginfo:GetInflictor()
    if IsValid(self.TrappedEnt) and (att == self.TrappedEnt or inf == self.TrappedEnt) then return end
    if IsValid(att) and att:IsPlayer() and att:GetNWBool("TBMG_BigFurryTrapped", false) then return end

    local dmg = dmginfo:GetDamage()
    if dmg <= 0 then return end

    self:SetHealth(self:Health() - dmg)
    self:SetFlinchEnd(CurTime() + 0.22)

    local ed = EffectData()
    ed:SetOrigin(dmginfo:GetDamagePosition())
    ed:SetColor(0)
    util.Effect("BloodImpact", ed, true, true)

    if self:Health() <= 0 then
        self.IsDead = true
        self:SetFurryState(BFSTATE_DEAD)
        self:SetStateStart(CurTime())
        self:SetMoveSpeed(0)
        self:SetSolid(SOLID_NONE)
        if IsValid(self.TrappedEnt) then
            local st = self:GetFurryState()
            self:ReleaseVictim(false, st == BFSTATE_SITTING or st == BFSTATE_SIT_DROP)
        end
        if IsValid(self.Bullseye) then
            self.Bullseye:Remove()
            self.Bullseye = nil
        end
        self:EmitSound("npc/antlion_guard/antlion_guard_die1.wav", 98, 92, 1.0, CHAN_VOICE)
        timer.Simple(0.85, function()
            if IsValid(self) then
                self:EmitSound("physics/body/body_medium_impact_hard4.wav", 96, 65, 1.0, CHAN_BODY)
                util.ScreenShake(self:GetPos(), 8, 5, 0.9, 900)
            end
        end)
        timer.Simple(6.5, function() if IsValid(self) then self:Remove() end end)
    end
end

function ENT:OnRemove()
    if IsValid(self.TrappedEnt) then
        local st = self:GetFurryState()
        self:ReleaseVictim(false, st == BFSTATE_SITTING or st == BFSTATE_SIT_DROP)
    end
    if IsValid(self.Bullseye) then
        self.Bullseye:Remove()
        self.Bullseye = nil
    end
end

function ENT:StepToward(targetPos, dt, now)
    local pos = self:GetPos()
    local delta = targetPos - pos
    delta.z = 0
    local dist = delta:Length()
    if dist < 2 then
        self:SetMoveSpeed(0)
        return
    end

    local dir = delta / dist
    local targetYaw = dir:Angle().y
    local nextYaw = math.ApproachAngle(self:GetAimYaw(), targetYaw, 10.5)
    self:SetAimYaw(nextYaw)
    self:SetAngles(Angle(0, nextYaw, 0))

    local step = WALK_SPEED * dt
    local me, bull = self, self.Bullseye
    local function moveFilter(e)
        return e ~= me and e ~= bull and not e:IsPlayer() and not TBMG_IsNPC(e)
    end

    local tr = util.TraceHull({
        start  = pos + Vector(0, 0, 28),
        endpos = pos + dir * step + Vector(0, 0, 28),
        mins   = Vector(-36, -36, 0),
        maxs   = Vector(36, 36, 170),
        filter = moveFilter,
        mask   = MASK_NPCSOLID_BRUSHONLY,
    })

    local nextPos = tr.Hit and (tr.HitPos - Vector(0, 0, 28)) or (pos + dir * step)
    local fl = util.TraceLine({
        start  = nextPos + Vector(0, 0, 64),
        endpos = nextPos - Vector(0, 0, 128),
        filter = moveFilter,
        mask   = MASK_SOLID,
    })
    if fl.Hit and not fl.StartSolid then
        nextPos.z = fl.HitPos.z
    end

    local moved = nextPos:Distance(pos)
    self:SetPos(nextPos)
    if IsValid(self.Bullseye) then
        self.Bullseye:SetPos(nextPos + Vector(0, 0, 125))
    end
    self:SetMoveSpeed(moved / math.max(dt, 0.01))

    if moved > 2 and now >= (self.NextStepSound or 0) then
        self.NextStepSound = now + 0.62
        self:EmitSound("physics/concrete/concrete_impact_hard" .. math.random(1, 3) .. ".wav", 86, math.random(52, 64), 0.72, CHAN_BODY)
        util.ScreenShake(nextPos, 2.2, 4, 0.35, 520)
    end
end

function ENT:Think()
    local now = CurTime()
    local dt  = 0.04
    if self.IsDead or (TBMG_IsAIDisabled and TBMG_IsAIDisabled()) then
        self:NextThink(now + 0.25)
        return true
    end

    if now >= (self.NextRelRefresh or 0) and IsValid(self.Bullseye) then
        self.NextRelRefresh = now + math.Rand(2.6, 3.8)
        for _, npc in ipairs(ents.FindInSphere(self:GetPos(), 1300)) do
            if IsValid(npc) and npc:IsNPC() and npc ~= self.Bullseye and npc:Health() > 0 and not npc.BG_BullseyeOwner then
                npc:AddEntityRelationship(self.Bullseye, D_HT, 95)
            end
        end
    end

    local st      = self:GetFurryState()
    local elapsed = now - (self:GetStateStart() or now)

    if st == BFSTATE_IDLE or st == BFSTATE_CHASE then
        self:SetJawOpen(Lerp(0.2, self:GetJawOpen(), 0.0))

        if now >= (self.NextPreyScan or 0) or not IsValid(self.CachedPrey) then
            self.NextPreyScan = now + 0.20
            self.CachedPrey, self.CachedPreyDist = self:FindNearestPrey(DETECT_RANGE)
        elseif IsValid(self.CachedPrey) then
            self.CachedPreyDist = self:GetPos():Distance(self.CachedPrey:GetPos())
        end

        local prey, dist = self.CachedPrey, self.CachedPreyDist
        if IsValid(prey) and self:IsTargetValidPrey(prey, now) then
            self:SetTargetEnt(prey)
            local eyeTo = (prey:WorldSpaceCenter() - (self:GetPos() + Vector(0, 0, 185))):Angle()
            self:SetAimPitch(math.Clamp(math.NormalizeAngle(eyeTo.p), -32, 24))

            if dist <= GRAB_RANGE and now >= (self.SpawnGraceUntil or 0) and now >= (self.NextAttackAt or 0) then
                -- Choose between Picking Up & Swallowing (~62%) OR Sitting on the player (~38%)!
                if prey:IsPlayer() and math.random() < 0.38 then
                    self:StartSitAttack(prey, now)
                else
                    self:StartPickupAttack(prey, now)
                end
            else
                if st ~= BFSTATE_CHASE then
                    self:SetFurryState(BFSTATE_CHASE)
                    self:SetStateStart(now)
                end
                self:StepToward(prey:GetPos(), dt, now)
            end
        else
            self:SetTargetEnt(NULL)
            self:SetMoveSpeed(0)
            self:SetAimPitch(Lerp(0.15, self:GetAimPitch(), 0.0))
            if st ~= BFSTATE_IDLE then
                self:SetFurryState(BFSTATE_IDLE)
                self:SetStateStart(now)
            end
            dt = 0.14
        end

    elseif st == BFSTATE_PICKUP then
        dt = 0.03
        local victim = self.TrappedEnt
        local alive = IsValid(victim) and ((victim:IsPlayer() and victim:Alive()) or (TBMG_IsNPC(victim) and victim:Health() > 0))
        if not alive then
            self:ReleaseVictim(false)
            self:NextThink(now + dt)
            return true
        end

        local u = math.Clamp(elapsed / PICKUP_DUR, 0, 1)
        local ease = u * u * (3 - 2 * u)
        local liftPos = LerpVector(ease, self.GrabStartPos, self:GetMouthWorldPos() - Vector(0, 0, 26))
        victim:SetPos(liftPos)
        self:SetJawOpen(Lerp(ease, 0.25, 0.92))

        if u >= 1.0 then
            self:EnterMouthStage(now)
        end

    elseif st == BFSTATE_IN_MOUTH then
        dt = 0.04
        local victim = self.TrappedEnt
        local alive = IsValid(victim) and ((victim:IsPlayer() and victim:Alive()) or (TBMG_IsNPC(victim) and victim:Health() > 0))
        if not alive then
            self:ReleaseVictim(false)
            self:NextThink(now + dt)
            return true
        end

        -- Playfully tosses victim around inside mouth!
        local toss = 0.5 - 0.5 * math.cos(elapsed * 3.4)
        self:SetJawOpen(0.16 + toss * 0.48)
        victim:SetPos(self:GetMouthWorldPos() - Vector(0, 0, 24))

        if victim:IsPlayer() and now >= (self.NextDmgAt or 0) then
            self.NextDmgAt = now + MOUTH_DMG_INT
            local dmg = DamageInfo()
            dmg:SetDamage(MOUTH_DMG_PLY)
            dmg:SetDamageType(DMG_GENERIC)
            dmg:SetAttacker(self)
            dmg:SetInflictor(self)
            victim:TakeDamageInfo(dmg)
        end

        local dur = victim:IsPlayer() and MOUTH_DUR_PLY or MOUTH_DUR_NPC
        if elapsed >= dur then
            self:EnterThroatStage(now)
        end

    elseif st == BFSTATE_THROAT then
        dt = 0.035
        local victim = self.TrappedEnt
        local alive = IsValid(victim) and ((victim:IsPlayer() and victim:Alive()) or (TBMG_IsNPC(victim) and victim:Health() > 0))
        if not alive then
            self:ReleaseVictim(false)
            self:NextThink(now + dt)
            return true
        end

        local dur = victim:IsPlayer() and THROAT_DUR_PLY or THROAT_DUR_NPC
        local prog = math.Clamp(elapsed / dur, 0, 1)
        self:SetThroatProg(prog)
        self:SetJawOpen(0.0)
        victim:SetPos(self:GetNeckWorldPos(prog) - Vector(0, 0, 24))

        if victim:IsPlayer() and now >= (self.NextDmgAt or 0) then
            self.NextDmgAt = now + THROAT_DMG_INT
            local dmg = DamageInfo()
            dmg:SetDamage(THROAT_DMG_PLY)
            dmg:SetDamageType(DMG_CRUSH)
            dmg:SetAttacker(self)
            dmg:SetInflictor(self)
            victim:TakeDamageInfo(dmg)
        end

        if prog >= 1.0 then
            self:EnterBellyStage(now)
        end

    elseif st == BFSTATE_BELLY then
        dt = 0.04
        local victim = self.TrappedEnt
        local alive = IsValid(victim) and ((victim:IsPlayer() and victim:Alive()) or (TBMG_IsNPC(victim) and victim:Health() > 0))
        if not alive then
            self:ReleaseVictim(false)
            self:NextThink(now + dt)
            return true
        end

        self:SetJawOpen(0.0)
        victim:SetPos(self:GetBellyWorldPos() - Vector(0, 0, 24))

        if TBMG_IsNPC(victim) and now >= (self.NextStruggleAt or 0) + 0.55 then
            self:SetLastBumpZone(math.random(1, 4))
            self:SetBumpSeq(self:GetBumpSeq() + 1)
            self:SetLastBumpTime(now)
            self.NextStruggleAt = now
        end

        if now >= (self.NextDmgAt or 0) then
            local isPly = victim:IsPlayer()
            self.NextDmgAt = now + (isPly and BELLY_DMG_INT or 0.40)
            local dmgAmount = isPly and BELLY_DMG_PLY or BELLY_DMG_NPC
            if math.random() < 0.38 then
                self:EmitSound("ambient/levels/canals/toxic_slime_gurgle4.wav", 80, math.random(76, 94), 0.65, CHAN_AUTO)
            end
            local dmg = DamageInfo()
            dmg:SetDamage(dmgAmount)
            dmg:SetDamageType(DMG_ACID)
            dmg:SetAttacker(self)
            local willKill = (victim:Health() <= dmgAmount)
            dmg:SetInflictor((willKill and TBMG_DigestMark) and TBMG_DigestMark(self) or self)
            victim:TakeDamageInfo(dmg)
        end

    elseif st == BFSTATE_SIT_DROP then
        dt = 0.03
        local victim = self.TrappedEnt
        local alive = IsValid(victim) and ((victim:IsPlayer() and victim:Alive()) or (TBMG_IsNPC(victim) and victim:Health() > 0))
        if not alive then
            self:ReleaseVictim(false, true)
            self:NextThink(now + dt)
            return true
        end

        victim:SetPos(self:GetPos() + Vector(0, 0, 4))
        if elapsed >= SIT_DROP_DUR then
            if not self.DidSitImpact then
                self.DidSitImpact = true
                self:EmitSound("physics/body/body_medium_impact_hard6.wav", 96, 62, 1.0, CHAN_BODY)
                util.ScreenShake(self:GetPos(), 9, 6, 0.7, 750)
                local dmg = DamageInfo()
                dmg:SetDamage(SIT_IMPACT_DMG)
                dmg:SetDamageType(DMG_CRUSH)
                dmg:SetAttacker(self)
                dmg:SetInflictor(self)
                victim:TakeDamageInfo(dmg)
                if victim:IsPlayer() then
                    victim:ViewPunch(Angle(18, math.Rand(-8, 8), 0))
                    if TBMG_SendGuide then
                        TBMG_SendGuide(victim, "[The Big Furry] SQUISH! Sat right on you — mash [CLICK], [E], [R], or [SPACE] 12 times to shove out!")
                    end
                end
            end
            self:SetFurryState(BFSTATE_SITTING)
            self:SetStateStart(now)
            self.NextDmgAt = now + SIT_TICK_INT
        end

    elseif st == BFSTATE_SITTING then
        dt = 0.04
        local victim = self.TrappedEnt
        local alive = IsValid(victim) and ((victim:IsPlayer() and victim:Alive()) or (TBMG_IsNPC(victim) and victim:Health() > 0))
        if not alive then
            self:ReleaseVictim(false, true)
            self:NextThink(now + dt)
            return true
        end

        victim:SetPos(self:GetPos() + Vector(0, 0, 4))
        if now >= (self.NextDmgAt or 0) then
            self.NextDmgAt = now + SIT_TICK_INT
            local dmg = DamageInfo()
            dmg:SetDamage(SIT_TICK_DMG)
            dmg:SetDamageType(DMG_CRUSH)
            dmg:SetAttacker(self)
            dmg:SetInflictor(self)
            victim:TakeDamageInfo(dmg)
        end

        if elapsed >= SIT_HOLD_DUR then
            self:ReleaseVictim(false, true)
        end

    elseif st == BFSTATE_SPITOUT then
        dt = 0.04
        local frac = math.Clamp(elapsed / SPITOUT_DUR, 0, 1)
        self:SetJawOpen(Lerp(frac, 0.90, 0.0))
        if frac >= 1.0 then
            self:SetJawOpen(0.0)
            self:SetFurryState(BFSTATE_IDLE)
            self:SetStateStart(now)
        end

    elseif st == BFSTATE_STANDUP then
        dt = 0.04
        if elapsed >= STANDUP_DUR then
            self:SetFurryState(BFSTATE_IDLE)
            self:SetStateStart(now)
        end
    end

    self:NextThink(now + dt)
    return true
end
