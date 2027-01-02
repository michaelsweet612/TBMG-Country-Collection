AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- ============================================================================
-- GIANT FROG NPC (ent_tbmg_giant_frog)
--   • Sculpted bone-rigged realistic Giant Bullfrog (models/tbmg/frog/giant_frog.mdl)
--   • Sees a player -> locks golden eyes on them & stares for a couple seconds (~2.2s)
--   • Suddenly shoots its glossy red tongue out VERY fast & whips them right
--     into its mouth like a real frog catching prey!
--   • Against PLAYERS:
--       - Stage 1 (In Mouth): Slowly opens and closes its mouth while keeping the
--         player inside — damage goes down VERY slowly (1 HP / 1.5s).
--       - Stage 2 (Swallowed): After ~8.5s in the mouth, the frog gulps the player
--         down into its bloated belly — THAT is when all the heavy damage starts!
--       - NO interior stomach room — Venus Flytrap-style punch & kick mechanic!
--   • Against NPCs / ENEMIES:
--       - Quickly swallows them straight down right after the tongue snatch
--         (skips holding them in its mouth!) and rapidly digests them.
--   • On DEATH:
--       - Does a little jump up into the air with hind legs kicking out and lands
--         back on the ground sprawled dead!
-- ============================================================================

local FSTATE_IDLE       = 0
local FSTATE_STARE      = 1
local FSTATE_TONGUE_OUT = 2
local FSTATE_TONGUE_REEL= 3
local FSTATE_IN_MOUTH   = 4
local FSTATE_SWALLOWING = 5
local FSTATE_SWALLOWED  = 6
local FSTATE_SPITOUT    = 7
local FSTATE_DEAD       = 8
local FSTATE_HOPPING    = 9

local DETECT_RANGE      = 980
local TONGUE_RANGE      = 440
local HOP_DURATION      = 0.72   -- 0.20s crouch + 0.52s parabolic leap!
local HOP_COOLDOWN      = 1.15
local STARE_DURATION    = 2.20   -- Waits a couple seconds staring directly at the target
local TONGUE_OUT_DUR    = 0.12   -- Blistering fast red tongue strike!
local TONGUE_REEL_DUR   = 0.18   -- Instant whip-reel straight into the frog's mouth!
local MOUTH_HOLD_DUR    = 4.20   -- Holds player briefly opening/closing mouth before swallowing quicker
local SWALLOW_DUR_PLY   = 0.70   -- Crisp gulp transition down the throat into belly (players)
local SWALLOW_DUR_NPC   = 0.45   -- Quick gulp straight down for NPCs / enemies!
local SPITOUT_DUR       = 1.10   -- Gagging recovery after spitting victim out

local MOUTH_DMG_INT     = 1.50   -- Very slow damage interval in mouth
local MOUTH_DMG_PLY     = 1      -- Very slow damage per tick in mouth

local BELLY_DMG_INT_PLY = 0.65   -- Heavy digestion damage once player is swallowed!
local BELLY_DMG_PLY     = 7
local BELLY_DMG_INT_NPC = 0.42   -- Rapid digestion for swallowed NPCs / enemies!
local BELLY_DMG_NPC     = 45

local STRUGGLES_MOUTH   = 10     -- Punches/kicks needed to burst out of the mouth
local STRUGGLES_BELLY   = 14     -- Total struggles needed once swallowed (at least +6 after gulp)

function ENT:IsVictimSelfImmune(ent, now)
    return ent.TBMG_FrogSelfImmuneEnt == self and now < (ent.TBMG_FrogSelfImmuneUntil or 0)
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
    for _, zOff in ipairs({ 64, 140, 240 }) do
        local tr = util.TraceLine({
            start  = Vector(pos.x, pos.y, pos.z + zOff),
            endpos = Vector(pos.x, pos.y, pos.z - 256),
            filter = floorFilter,
            mask   = MASK_SOLID,
        })
        if tr.Hit and not tr.StartSolid then
            self:SetPos(tr.HitPos)
            if IsValid(self.Bullseye) then
                self.Bullseye:SetPos(tr.HitPos + Vector(0, 0, 50))
            end
            return
        end
    end
end

function ENT:Initialize()
    self.IsGiantFrog       = true
    self.IsDead            = false
    self.PrintName         = "Giant Frog"
    self.Bullseye          = nil
    self.TrappedEnt        = NULL
    self.HookedVictim      = NULL
    self.ReelStartPos      = Vector(0, 0, 0)
    self.SwallowDur        = SWALLOW_DUR_PLY
    self.SpawnGraceUntil   = CurTime() + 2.5
    self.NextStrikeAllowed = CurTime() + 2.5
    self.NextIdleCroak     = CurTime() + math.Rand(3.5, 7.5)
    self.NextDmgAt         = 0
    self.NextStruggleAt    = 0
    self.NextRelRefresh    = CurTime() + math.Rand(0.6, 1.8)
    self.NextPreyScan      = 0
    self.CachedPrey        = NULL
    self.CachedPreyDist    = 99999
    self.StareLostSince    = 0
    self.SavedMoveType     = MOVETYPE_WALK

    self:SetModel("models/hunter/misc/sphere075x075.mdl")
    self:SetSolid(SOLID_BBOX)
    self:SetMoveType(MOVETYPE_NONE)
    self:SetCollisionBounds(Vector(-56, -56, 0), Vector(56, 56, 84))
    self:SetCollisionGroup(COLLISION_GROUP_NONE)
    self:DrawShadow(false)
    self:SetMaxHealth(550)
    self:SetHealth(550)

    self:SetFrogState(FSTATE_IDLE)
    self:SetStateStart(CurTime())
    self:SetAimYaw(self:GetAngles().y)
    self:SetAimPitch(0)
    self:SetJawOpen(0.0)
    self:SetStruggleCount(0)
    self:SetStruggleNeeded(STRUGGLES_MOUTH)
    self:SetLastBumpZone(1)
    self:SetBumpSeq(0)
    self:SetLastBumpTime(0)
    self:SetFlinchEnd(0)
    self:SetTrappedVictim(NULL)
    self:SetStareTarget(NULL)
    self:SetTongueTarget(self:GetPos() + self:GetForward() * 140 + Vector(0, 0, 48))
    self:SetHopStart(self:GetPos())
    self:SetHopEnd(self:GetPos())
    self.NextHopAt = CurTime() + 1.5

    self:SnapToFloor()
    timer.Simple(0, function()
        if IsValid(self) and not self.IsDead then
            self:SnapToFloor()
        end
    end)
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
    bull:SetPos(self:GetPos() + Vector(0, 0, 50))
    bull:SetAngles(self:GetAngles())
    bull:SetKeyValue("spawnflags", "65536")
    bull:SetKeyValue("health", "99999")
    bull:Spawn()
    bull:Activate()
    bull:SetSolid(SOLID_BBOX)
    bull:SetCollisionBounds(Vector(-36, -36, -24), Vector(36, 36, 34))
    bull:SetCollisionGroup(COLLISION_GROUP_WEAPON)
    bull:SetNoDraw(true)
    bull:SetHealth(99999)
    bull:SetMaxHealth(99999)
    bull.BG_BullseyeOwner = self
    bull.DoNotDuplicate   = true
    self.Bullseye = bull
end

function ENT:GetMouthWorldPos()
    local yawRad = math.rad(self:GetAimYaw())
    local fwd = Vector(math.cos(yawRad), math.sin(yawRad), 0)
    return self:GetPos() + fwd * 42 + Vector(0, 0, 46)
end

function ENT:GetBellyWorldPos()
    local yawRad = math.rad(self:GetAimYaw())
    local fwd = Vector(math.cos(yawRad), math.sin(yawRad), 0)
    return self:GetPos() - fwd * 4 + Vector(0, 0, 34)
end

function ENT:IsTargetValidPrey(ent, now)
    if not IsValid(ent) or ent == self or ent == self.Bullseye then return false end
    local ignorePly = TBMG_IgnorePlayers and TBMG_IgnorePlayers() or false
    if ent:IsPlayer() then
        return (not ignorePly) and ent:Alive()
            and not ent:GetNWBool("TBMG_FrogTrapped", false)
            and not ent:GetNWBool("TBMG_EchidnaTrapped", false)
            and not ent:GetNWBool("TBMG_BigFurryTrapped", false)
            and not ent:GetNWBool("TBMG_FurryGrabbed", false)
            and not ent:GetNWBool("TBMG_VenusTrapped", false)
            and not ent:GetNWBool("TBMG_FireBabaTrapped", false)
            and not ent:GetNWBool("TBMG_DekuTrapped", false)
            and not ent:GetNWBool("TBMG_GobblerGrabbed", false)
            and not ent:GetNWBool("TBMG_HiddenInBush", false)
            and not (BARNACLE_GIANT and BARNACLE_GIANT.IsPlayerSwallowed(ent))
            and not self:IsVictimSelfImmune(ent, now)
    elseif TBMG_IsNPC(ent) then
        return ent:Health() > 0
            and not ent.BG_BullseyeOwner
            and not ent.TBMG_FrogCaptured
            and not ent.TBMG_VenusCaptured
            and ent:GetClass() ~= "npc_barnacle"
            and ent:GetClass() ~= "npc_bullseye"
            and not (BARNACLE_GIANT and BARNACLE_GIANT.IsNPCSwallowed(ent))
            and not self:IsVictimSelfImmune(ent, now)
    end
    return false
end

function ENT:HasLineOfSight(ent)
    if not IsValid(ent) then return false end
    local eyeStart = self:GetPos() + Vector(0, 0, 68)
    local tr = util.TraceLine({
        start  = eyeStart,
        endpos = ent:WorldSpaceCenter(),
        filter = { self, self.Bullseye, ent },
        mask   = MASK_SOLID_BRUSHONLY,
    })
    return not tr.Hit
end

function ENT:FindNearestPrey(maxRange)
    local pos = self:GetPos()
    local now = CurTime()
    local best, bestD2 = nil, maxRange * maxRange

    for _, ent in ipairs(ents.FindInSphere(pos, maxRange)) do
        if self:IsTargetValidPrey(ent, now) then
            local d2 = pos:DistToSqr(ent:GetPos())
            if d2 < bestD2 and self:HasLineOfSight(ent) then
                bestD2 = d2
                best = ent
            end
        end
    end
    return best, best and math.sqrt(bestD2) or (maxRange + 1)
end

-- Lock victim onto the retracting red tongue the instant it slaps them!
function ENT:HookVictimOnTongue(ent, now)
    if not IsValid(ent) or IsValid(self.TrappedEnt) then return false end

    if ent:IsPlayer() and not (BARNACLE_GIANT and BARNACLE_GIANT.IsPlayerEatingEnabled()) then
        self:EmitSound("physics/flesh/flesh_squishy_impact_hard" .. math.random(1, 4) .. ".wav", 95, math.random(95, 112), 1.0, CHAN_WEAPON)
        local pullDir = self:GetMouthWorldPos() - ent:WorldSpaceCenter()
        pullDir.z = 0
        if pullDir:LengthSqr() > 4 then pullDir:Normalize() else pullDir = Vector(1, 0, 0) end
        local dmg = DamageInfo()
        dmg:SetDamage(35)
        dmg:SetDamageType(DMG_CLUB)
        dmg:SetAttacker(self)
        dmg:SetInflictor(self)
        dmg:SetDamagePosition(ent:WorldSpaceCenter())
        ent:TakeDamageInfo(dmg)
        if ent:Alive() then
            ent:SetVelocity(pullDir * 360 + Vector(0, 0, 175))
            ent:ViewPunch(Angle(-10, math.Rand(-9, 9), 0))
        end
        if TBMG_SendNotice then
            TBMG_SendNotice(ent, "[Giant Frog] SLAP! The Giant Frog whipped you with its tongue for 35 damage!", "120,235,95", 2.6)
        end
        if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
            BARNACLE_GIANT.EmitCaption(self, "[Giant Frog tongue slap]", 2.2, 1200, "120,235,95", "frog_slap", 0.5)
        end
        self.HookedVictim = NULL
        self:SetFrogState(FSTATE_TONGUE_REEL)
        self:SetStateStart(now)
        return true
    end

    self.HookedVictim = ent
    self.TrappedEnt   = ent
    self.ReelStartPos = ent:GetPos()
    self:SetTrappedVictim(ent)
    self:SetTongueTarget(ent:WorldSpaceCenter())
    self:SetFrogState(FSTATE_TONGUE_REEL)
    self:SetStateStart(now)
    self:SetJawOpen(1.0)
    self:SetStruggleCount(0)
    self:SetStruggleNeeded(STRUGGLES_MOUTH)

    self:EmitSound("physics/flesh/flesh_squishy_impact_hard" .. math.random(1, 4) .. ".wav", 95, math.random(92, 108), 1.0, CHAN_WEAPON)
    self:EmitSound("npc/barnacle/barnacle_tongue_pull1.wav", 94, 128, 1.0, CHAN_AUTO)

    if ent:IsPlayer() then
        self.SavedMoveType = ent:GetMoveType()
        ent:SetMoveType(MOVETYPE_NONE)
        -- Keep player visible during the fast whip-reel into the mouth; hide once inside EnterMouthStage!
        ent:SetNoDraw(false)
        ent:SetNotSolid(true)
        ent:SetNWBool("TBMG_FrogTrapped", true)
        ent:SetNWEntity("TBMG_FrogEnt", self)
        ent.TBMG_FrogLastBtns = 0
        local wep = ent:GetActiveWeapon()
        if IsValid(wep) then
            wep:SetNextPrimaryFire(now + 999)
            wep:SetNextSecondaryFire(now + 999)
        end
        ent:ViewPunch(Angle(12, math.Rand(-10, 10), 0))
    elseif TBMG_IsNPC(ent) then
        ent:SetNotSolid(true)
        ent.TBMG_FrogCaptured = true
    end

    if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
        BARNACLE_GIANT.EmitCaption(self, "[Giant Frog tongue snatches prey!]", 2.2, 1300, "120,235,95", "frog_snatch", 0.5)
    end
    return true
end

function ENT:EnterMouthStage(now)
    local ent = self.TrappedEnt
    if not IsValid(ent) then
        self:SetFrogState(FSTATE_IDLE)
        self:SetStateStart(now)
        self:SetJawOpen(0.0)
        return
    end

    self.HookedVictim = NULL
    local mouthPos = self:GetMouthWorldPos()

    -- ENEMIES / NPCs: skip holding them in the mouth — swallow them straight down immediately!
    if not ent:IsPlayer() then
        ent:SetNoDraw(true)
        ent:SetNotSolid(true)
        local w = ent:GetActiveWeapon()
        if IsValid(w) then w:SetNoDraw(true) end
        ent:SetPos(mouthPos - Vector(0, 0, 24))
        self:StartSwallowStage(now, true)
        return
    end

    -- PLAYERS: Stage 1 held in the mouth — slowly opening & closing jaw, very slow damage!
    self:SetFrogState(FSTATE_IN_MOUTH)
    self:SetStateStart(now)
    self:SetJawOpen(0.32)
    self:SetStruggleCount(0)
    self:SetStruggleNeeded(STRUGGLES_MOUTH)
    self.NextDmgAt = now + MOUTH_DMG_INT

    self:EmitSound("npc/barnacle/barnacle_crunch2.wav", 90, 76, 0.9, CHAN_WEAPON)
    self:EmitSound("ambient/water/water_splash2.wav", 86, 86, 0.85, CHAN_AUTO)

    ent:SetNoDraw(true)
    ent:SetNotSolid(true)
    ent:SetMoveType(MOVETYPE_NONE)
    ent:SetPos(mouthPos - Vector(0, 0, 28))
    if TBMG_SendGuide then
        TBMG_SendGuide(ent, "[Giant Frog] Held in its mouth! Mash [CLICK], [E], [R], or [SPACE] to punch & kick out before it swallows you!")
    end
end

function ENT:StartSwallowStage(now, fastForNPC)
    local ent = self.TrappedEnt
    if not IsValid(ent) then
        self:ReleaseVictim(false)
        return
    end

    self.SwallowDur = fastForNPC and SWALLOW_DUR_NPC or SWALLOW_DUR_PLY
    self:SetFrogState(FSTATE_SWALLOWING)
    self:SetStateStart(now)
    self:SetJawOpen(0.0)

    self:EmitSound("npc/barnacle/barnacle_gulp1.wav", 96, fastForNPC and 84 or 74, 1.0, CHAN_VOICE)
    self:EmitSound("npc/barnacle/barnacle_gulp2.wav", 92, fastForNPC and 78 or 68, 0.95, CHAN_AUTO)

    if ent:IsPlayer() then
        ent:ViewPunch(Angle(16, math.Rand(-6, 6), 0))
        if TBMG_SendNotice then
            TBMG_SendNotice(ent, "[Giant Frog] GULP! The Giant Frog swallowed you down — HEAVY damage starting! Punch & kick to escape!", "255,115,90", 3.6)
        end
    end
    if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
        BARNACLE_GIANT.EmitCaption(self, "[Giant Frog swallows prey whole!]", 2.6, 1300, "255,130,95", "frog_gulp", 0.5)
    end
end

function ENT:EnterSwallowedStage(now)
    local ent = self.TrappedEnt
    if not IsValid(ent) then
        self:ReleaseVictim(false)
        return
    end

    self:SetFrogState(FSTATE_SWALLOWED)
    self:SetStateStart(now)
    self:SetJawOpen(0.0)

    local curStruggles = self:GetStruggleCount()
    self:SetStruggleNeeded(math.max(STRUGGLES_BELLY, curStruggles + 6))
    self.NextDmgAt = now + (ent:IsPlayer() and 0.55 or 0.35)

    self:EmitSound("ambient/levels/canals/toxic_slime_gurgle4.wav", 88, 78, 0.9, CHAN_AUTO)
end

function ENT:ReleaseVictim(escapedByStruggle)
    local ent = self.TrappedEnt
    self.TrappedEnt   = NULL
    self.HookedVictim = NULL
    self:SetTrappedVictim(NULL)
    self:SetStruggleCount(0)

    local yawRad = math.rad(self:GetAimYaw())
    local fwd = Vector(math.cos(yawRad), math.sin(yawRad), 0)
    local spitOrigin = self:GetPos() + fwd * 98 + Vector(0, 0, 42)

    local tr = util.TraceHull({
        start  = self:GetPos() + Vector(0, 0, 52),
        endpos = spitOrigin,
        mins   = Vector(-16, -16, 0),
        maxs   = Vector(16, 16, 72),
        filter = { self, self.Bullseye, ent },
        mask   = MASK_PLAYERSOLID,
    })
    local exitPos = tr.Hit and (tr.HitPos - fwd * 18) or spitOrigin

    local now = CurTime()
    if IsValid(ent) then
        if ent:IsPlayer() then
            ent:SetNWBool("TBMG_FrogTrapped", false)
            ent:SetNWEntity("TBMG_FrogEnt", NULL)
            ent.TBMG_FrogLastBtns = nil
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
                ent:SetVelocity(fwd * 360 + Vector(0, 0, 225))
            end
            ent.TBMG_FrogSelfImmuneEnt   = self
            ent.TBMG_FrogSelfImmuneUntil = now + 2.4
            if escapedByStruggle and TBMG_SendNotice then
                TBMG_SendNotice(ent, "[Giant Frog] You punched and kicked your way out of the Giant Frog!", "145,255,115", 3.0)
            end
        elseif TBMG_IsNPC(ent) then
            ent.TBMG_FrogCaptured = nil
            ent:SetNoDraw(false)
            ent:SetNotSolid(false)
            local w = ent:GetActiveWeapon()
            if IsValid(w) then w:SetNoDraw(false) end
            ent:SetPos(exitPos)
            ent:SetVelocity(fwd * 300 + Vector(0, 0, 175))
            ent.TBMG_FrogSelfImmuneEnt   = self
            ent.TBMG_FrogSelfImmuneUntil = now + 2.4
        end
    end

    if not self.IsDead then
        if escapedByStruggle then
            self.NextStrikeAllowed = now + 3.2
            self:SetFrogState(FSTATE_SPITOUT)
            self:SetStateStart(now)
            self:SetJawOpen(1.0)
            self:EmitSound("npc/barnacle/barnacle_bark2.wav", 95, 68, 1.0, CHAN_VOICE)
            self:EmitSound("ambient/water/water_splash1.wav", 92, math.random(84, 98), 0.95, CHAN_AUTO)
            if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
                BARNACLE_GIANT.EmitCaption(self, "[Giant Frog coughs up prey!]", 2.4, 1200, "145,255,115", "frog_spit", 0.5)
            end
        else
            -- Victim finished digesting inside -> satisfied burp & return to idle!
            self.NextStrikeAllowed = now + 1.8
            self:SetJawOpen(0.0)
            self:SetStareTarget(NULL)
            self:SetFrogState(FSTATE_IDLE)
            self:SetStateStart(now)
            self:EmitSound("npc/barnacle/barnacle_gulp2.wav", 86, 64, 0.85, CHAN_VOICE)
        end
    end
end

function ENT:TriggerStruggleBump(ply)
    local st = self:GetFrogState()
    if self.IsDead then return end
    if st ~= FSTATE_IN_MOUTH and st ~= FSTATE_SWALLOWING and st ~= FSTATE_SWALLOWED then return end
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
    self:SetFlinchEnd(now + 0.24)

    self:EmitSound("physics/rubber/rubber_tire_impact_soft" .. math.random(1, 3) .. ".wav", 90, math.random(82, 102), 0.95, CHAN_AUTO)
    self:EmitSound("physics/flesh/flesh_squishy_impact_hard" .. math.random(1, 4) .. ".wav", 82, math.random(76, 94), 0.65, CHAN_WEAPON)

    local cnt = self:GetStruggleCount() + 1
    self:SetStruggleCount(cnt)

    if cnt >= self:GetStruggleNeeded() then
        self:ReleaseVictim(true)
    end
end

-- Suppress weapon attacks while inside the Giant Frog & route punch/kick keys purely to struggle!
local STRUGGLE_MASK = bit.bor(IN_ATTACK, IN_ATTACK2, IN_USE, IN_JUMP, IN_RELOAD)

hook.Add("StartCommand", "TBMG_GiantFrogBlockWeapons", function(ply, cmd)
    if not IsValid(ply) or not ply:Alive() or not ply:GetNWBool("TBMG_FrogTrapped", false) then return end
    local btns = cmd:GetButtons()
    local prev = ply.TBMG_FrogLastBtns or 0
    local newlyPressed = bit.band(btns, bit.bnot(prev))
    ply.TBMG_FrogLastBtns = btns

    if bit.band(newlyPressed, STRUGGLE_MASK) ~= 0 then
        local frog = ply:GetNWEntity("TBMG_FrogEnt", NULL)
        if IsValid(frog) and frog.TriggerStruggleBump then
            frog:TriggerStruggleBump(ply)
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

hook.Add("PlayerSwitchWeapon", "TBMG_GiantFrogLockSwitch", function(ply)
    if IsValid(ply) and ply:GetNWBool("TBMG_FrogTrapped", false) then
        return true
    end
end)

hook.Add("KeyPress", "TBMG_GiantFrogStruggleKey", function(ply, key)
    if key ~= IN_USE and key ~= IN_JUMP then return end
    if not IsValid(ply) or not ply:Alive() or not ply:GetNWBool("TBMG_FrogTrapped", false) then return end
    local frog = ply:GetNWEntity("TBMG_FrogEnt", NULL)
    if IsValid(frog) and frog.TriggerStruggleBump then
        frog:TriggerStruggleBump(ply)
    end
end)

local function ClearFrogTrapState(ply)
    if not IsValid(ply) then return end
    if ply:GetNWBool("TBMG_FrogTrapped", false) then
        local frog = ply:GetNWEntity("TBMG_FrogEnt", NULL)
        if IsValid(frog) and frog.ReleaseVictim then
            frog:ReleaseVictim(false)
        end
        ply:SetNWBool("TBMG_FrogTrapped", false)
        ply:SetNWEntity("TBMG_FrogEnt", NULL)
        ply.TBMG_FrogLastBtns = nil
        ply:SetNoDraw(false)
        ply:SetNotSolid(false)
        if ply:Alive() and ply:GetMoveType() == MOVETYPE_NONE then
            ply:SetMoveType(MOVETYPE_WALK)
        end
    end
end

hook.Add("PlayerDeath", "TBMG_GiantFrogReleaseOnDeath", ClearFrogTrapState)
hook.Add("PlayerSilentDeath", "TBMG_GiantFrogReleaseOnSilentDeath", ClearFrogTrapState)
hook.Add("PlayerSpawn", "TBMG_GiantFrogClearOnSpawn", ClearFrogTrapState)
hook.Add("PlayerDisconnected", "TBMG_GiantFrogClearOnDisconnect", ClearFrogTrapState)

function ENT:OnTakeDamage(dmginfo)
    if self.IsDead then return end
    local att = dmginfo:GetAttacker()
    local inf = dmginfo:GetInflictor()
    if IsValid(self.TrappedEnt) and (att == self.TrappedEnt or inf == self.TrappedEnt) then
        return
    end
    if IsValid(att) and att:IsPlayer() and att:GetNWBool("TBMG_FrogTrapped", false) then
        return
    end

    local dmg = dmginfo:GetDamage()
    if dmg <= 0 then return end

    self:SetHealth(self:Health() - dmg)
    self:SetFlinchEnd(CurTime() + 0.28)

    local ed = EffectData()
    ed:SetOrigin(dmginfo:GetDamagePosition())
    ed:SetColor(1)
    util.Effect("BloodImpact", ed, true, true)

    if self:Health() <= 0 then
        self.IsDead = true
        self:SetFrogState(FSTATE_DEAD)
        self:SetStateStart(CurTime())
        self:SetSolid(SOLID_NONE)
        if IsValid(self.TrappedEnt) then
            self:ReleaseVictim(false)
        end
        if IsValid(self.Bullseye) then
            self.Bullseye:Remove()
            self.Bullseye = nil
        end
        -- Death jump launch sound + wet thud when it lands back on the ground dead!
        self:EmitSound("npc/barnacle/barnacle_die1.wav", 95, 76, 1.0, CHAN_VOICE)
        self:EmitSound("physics/flesh/flesh_squishy_impact_hard2.wav", 86, 108, 0.8, CHAN_AUTO)
        timer.Simple(0.62, function()
            if IsValid(self) then
                self:EmitSound("physics/body/body_medium_impact_soft" .. math.random(1, 7) .. ".wav", 90, 82, 0.95, CHAN_AUTO)
                self:EmitSound("physics/flesh/flesh_squishy_impact_hard4.wav", 84, 78, 0.85, CHAN_WEAPON)
            end
        end)
        timer.Simple(5.5, function() if IsValid(self) then self:Remove() end end)
    end
end

function ENT:OnRemove()
    if IsValid(self.TrappedEnt) then
        self:ReleaseVictim(false)
    end
    if IsValid(self.Bullseye) then
        self.Bullseye:Remove()
        self.Bullseye = nil
    end
end

function ENT:AimTowardPoint(pt, turnRate)
    local eyeOrigin = self:GetPos() + Vector(0, 0, 56)
    local delta = pt - eyeOrigin
    local ang = delta:Angle()
    local nextYaw = math.ApproachAngle(self:GetAimYaw(), ang.y, turnRate)
    self:SetAimYaw(nextYaw)
    self:SetAngles(Angle(0, nextYaw, 0))
    local pitch = math.NormalizeAngle(ang.p)
    self:SetAimPitch(math.Clamp(pitch, -28, 22))
end

function ENT:TryStartHopToward(targetPos, now)
    if now < (self.NextHopAt or 0) then return false end
    local startPos = self:GetPos()
    local toTgt = targetPos - startPos
    toTgt.z = 0
    local flatDist = toTgt:Length()
    if flatDist < 80 then return false end

    local dir = toTgt / flatDist
    local hopDist = math.Clamp(flatDist - 240, 150, 270)
    local mins, maxs = Vector(-44, -44, 0), Vector(44, 44, 78)
    local me, bull = self, self.Bullseye
    local function hopFilter(e)
        return e ~= me and e ~= bull and not e:IsPlayer() and not TBMG_IsNPC(e)
    end

    -- Try straight toward target, then slight left/right detours if blocked
    for _, angOff in ipairs({ 0, 28, -28, 55, -55 }) do
        local radOff = math.rad(angOff)
        local c, s = math.cos(radOff), math.sin(radOff)
        local tryDir = Vector(dir.x * c - dir.y * s, dir.x * s + dir.y * c, 0)
        local apexMid = startPos + tryDir * (hopDist * 0.5) + Vector(0, 0, 72)
        local endProbe = startPos + tryDir * hopDist + Vector(0, 0, 72)

        local arcTr1 = util.TraceHull({
            start = startPos + Vector(0, 0, 24), endpos = apexMid,
            mins = mins, maxs = maxs, filter = hopFilter, mask = MASK_NPCSOLID_BRUSHONLY,
        })
        if not arcTr1.Hit then
            local arcTr2 = util.TraceHull({
                start = apexMid, endpos = endProbe,
                mins = mins, maxs = maxs, filter = hopFilter, mask = MASK_NPCSOLID_BRUSHONLY,
            })
            if not arcTr2.Hit then
                local floorTr = util.TraceHull({
                    start = endProbe, endpos = endProbe - Vector(0, 0, 190),
                    mins = mins, maxs = maxs, filter = hopFilter, mask = MASK_NPCSOLID_BRUSHONLY,
                })
                if floorTr.Hit and not floorTr.StartSolid and math.abs(floorTr.HitPos.z - startPos.z) <= 84 then
                    local landPos = floorTr.HitPos
                    local yaw = tryDir:Angle().y
                    self:SetAimYaw(yaw)
                    self:SetAngles(Angle(0, yaw, 0))
                    self:SetHopStart(startPos)
                    self:SetHopEnd(landPos)
                    self:SetFrogState(FSTATE_HOPPING)
                    self:SetStateStart(now)
                    self.NextHopAt = now + HOP_DURATION + HOP_COOLDOWN
                    self.HopLaunchedSound = false
                    return true
                end
            end
        end
    end
    self.NextHopAt = now + 0.9
    return false
end

function ENT:FindTongueHitAt(tipPos, radius, now)
    local best, bestD2 = nil, radius * radius
    for _, ent in ipairs(ents.FindInSphere(tipPos, radius + 44)) do
        if self:IsTargetValidPrey(ent, now) then
            local nearPt = ent:NearestPoint(tipPos)
            local d2 = nearPt:DistToSqr(tipPos)
            if d2 < bestD2 then
                bestD2 = d2
                best = ent
            end
        end
    end
    return best
end

function ENT:Think()
    local now = CurTime()
    local dt  = 0.04
    if self.IsDead or (TBMG_IsAIDisabled and TBMG_IsAIDisabled()) then
        self:NextThink(now + 0.25)
        return true
    end

    if now >= (self.NextRelRefresh or 0) and IsValid(self.Bullseye) then
        self.NextRelRefresh = now + math.Rand(2.6, 3.6)
        for _, npc in ipairs(ents.FindInSphere(self:GetPos(), 1200)) do
            if IsValid(npc) and npc:IsNPC() and npc ~= self.Bullseye and npc:Health() > 0 and not npc.BG_BullseyeOwner then
                npc:AddEntityRelationship(self.Bullseye, D_HT, 92)
            end
        end
    end

    local st      = self:GetFrogState()
    local elapsed = now - (self:GetStateStart() or now)

    if st == FSTATE_IDLE then
        self:SetJawOpen(Lerp(0.25, self:GetJawOpen(), 0.0))
        self:SetAimPitch(Lerp(0.15, self:GetAimPitch(), 0.0))

        if now >= (self.NextIdleCroak or 0) then
            self.NextIdleCroak = now + math.Rand(5.5, 10.5)
            self:EmitSound("npc/barnacle/barnacle_bark1.wav", 78, math.random(46, 56), 0.52, CHAN_VOICE)
        end

        if now >= (self.NextPreyScan or 0) or not IsValid(self.CachedPrey) then
            self.NextPreyScan = now + 0.16
            self.CachedPrey, self.CachedPreyDist = self:FindNearestPrey(DETECT_RANGE)
        elseif IsValid(self.CachedPrey) then
            self.CachedPreyDist = self:GetPos():Distance(self.CachedPrey:GetPos())
            if self.CachedPreyDist > DETECT_RANGE + 40 then
                self.CachedPrey = NULL
            end
        end

        local prey, dist = self.CachedPrey, self.CachedPreyDist
        if IsValid(prey) and self:IsTargetValidPrey(prey, now) then
            dt = 0.05
            self:AimTowardPoint(prey:WorldSpaceCenter(), 12.0)
            if now >= (self.SpawnGraceUntil or 0) and now >= (self.NextStrikeAllowed or 0) then
                if dist <= TONGUE_RANGE + 35 then
                    self:SetStareTarget(prey)
                    self:SetFrogState(FSTATE_STARE)
                    self:SetStateStart(now)
                    self.StareLostSince = 0
                    self:EmitSound("npc/barnacle/barnacle_bark1.wav", 86, 54, 0.80, CHAN_VOICE)
                    if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
                        BARNACLE_GIANT.EmitCaption(self, "[Giant Frog croaks and locks eyes...]", 2.0, 1100, "135,230,100", "frog_stare", 0.5)
                    end
                elseif dist > TONGUE_RANGE + 20 and dist <= DETECT_RANGE then
                    -- Hop closer to get within tongue range!
                    if self:TryStartHopToward(prey:GetPos(), now) then
                        dt = 0.03
                    end
                end
            end
        else
            dt = 0.14
        end

    elseif st == FSTATE_HOPPING then
        dt = 0.03
        local crouchDur = 0.20
        local leapDur   = HOP_DURATION - crouchDur
        if elapsed >= crouchDur then
            if not self.HopLaunchedSound then
                self.HopLaunchedSound = true
                self:EmitSound("physics/flesh/flesh_squishy_impact_hard2.wav", 84, math.random(92, 106), 0.78, CHAN_BODY)
            end
            local u = math.Clamp((elapsed - crouchDur) / leapDur, 0, 1)
            local p = LerpVector(u, self:GetHopStart(), self:GetHopEnd())
            local arcZ = 4.0 * 62.0 * u * (1.0 - u)
            self:SetPos(Vector(p.x, p.y, p.z + arcZ))
            if IsValid(self.Bullseye) then
                self.Bullseye:SetPos(Vector(p.x, p.y, p.z + arcZ + 50))
            end
            if u >= 1.0 then
                self:SetPos(self:GetHopEnd())
                self:SnapToFloor()
                self:EmitSound("physics/body/body_medium_impact_soft" .. math.random(1, 5) .. ".wav", 86, math.random(76, 88), 0.88, CHAN_BODY)
                self:SetFrogState(FSTATE_IDLE)
                self:SetStateStart(now)
            end
        end

    elseif st == FSTATE_STARE then
        dt = 0.035
        local target = self:GetStareTarget()
        if not self:IsTargetValidPrey(target, now) then
            self:SetStareTarget(NULL)
            self:SetFrogState(FSTATE_IDLE)
            self:SetStateStart(now)
            self:NextThink(now + 0.06)
            return true
        end

        local dist = self:GetPos():Distance(target:GetPos())
        if dist > (TONGUE_RANGE + 90) or not self:HasLineOfSight(target) then
            if self.StareLostSince == 0 then
                self.StareLostSince = now
            elseif (now - self.StareLostSince) > 0.45 then
                self:SetStareTarget(NULL)
                self:SetFrogState(FSTATE_IDLE)
                self:SetStateStart(now)
                self:NextThink(now + 0.08)
                return true
            end
        else
            self.StareLostSince = 0
            local aimPt = target:WorldSpaceCenter()
            self:AimTowardPoint(aimPt, 18.0)
            self:SetTongueTarget(aimPt)
        end

        -- Players get the full ~2.2s tense stare; NPCs get a slightly snappier ~1.1s lock-on!
        local waitDur = target:IsPlayer() and STARE_DURATION or 1.10
        if elapsed >= (waitDur - 0.14) then
            self:SetJawOpen(math.Clamp((elapsed - (waitDur - 0.14)) / 0.14, 0, 0.35))
        else
            self:SetJawOpen(0.0)
        end

        if elapsed >= waitDur then
            if dist <= TONGUE_RANGE + 24 and self:HasLineOfSight(target) then
                local strikePt = target:WorldSpaceCenter() + target:GetVelocity() * 0.06
                self:AimTowardPoint(strikePt, 45.0)
                self:SetTongueTarget(strikePt)
                self:SetFrogState(FSTATE_TONGUE_OUT)
                self:SetStateStart(now)
                self:SetJawOpen(1.0)
                self:EmitSound("npc/barnacle/barnacle_tongue_pull2.wav", 95, 145, 1.0, CHAN_WEAPON)
                self:EmitSound("weapons/crossbow/bolt_fly4.wav", 88, 128, 0.75, CHAN_AUTO)
                dt = 0.02
            elseif elapsed >= waitDur + 1.2 then
                self:SetStareTarget(NULL)
                self:SetFrogState(FSTATE_IDLE)
                self:SetStateStart(now)
            end
        end

    elseif st == FSTATE_TONGUE_OUT then
        dt = 0.02
        self:SetJawOpen(1.0)
        local target = self:GetStareTarget()
        if IsValid(target) and self:IsTargetValidPrey(target, now) then
            local livePt = target:WorldSpaceCenter()
            if self:GetPos():Distance(livePt) <= TONGUE_RANGE + 45 then
                self:SetTongueTarget(livePt)
                self:AimTowardPoint(livePt, 45.0)
            end
        end

        local frac = math.Clamp(elapsed / TONGUE_OUT_DUR, 0, 1)
        local mouthPos = self:GetMouthWorldPos()
        local tgtPos   = self:GetTongueTarget()
        local curTip   = LerpVector(frac, mouthPos, tgtPos)

        local hit = nil
        if frac >= 0.35 then
            hit = self:FindTongueHitAt(curTip, 66, now)
        end
        if not IsValid(hit) and frac >= 1.0 then
            hit = self:FindTongueHitAt(tgtPos, 86, now)
            if not IsValid(hit) and IsValid(target) and self:IsTargetValidPrey(target, now) then
                if target:NearestPoint(tgtPos):Distance(tgtPos) <= 92 then
                    hit = target
                end
            end
        end

        if IsValid(hit) then
            self:HookVictimOnTongue(hit, now)
            self:NextThink(now + 0.02)
            return true
        elseif frac >= 1.0 then
            self.HookedVictim = NULL
            self:SetFrogState(FSTATE_TONGUE_REEL)
            self:SetStateStart(now)
            self:NextThink(now + 0.02)
            return true
        end

    elseif st == FSTATE_TONGUE_REEL then
        dt = 0.02
        local frac = math.Clamp(elapsed / TONGUE_REEL_DUR, 0, 1)
        local mouthPos = self:GetMouthWorldPos()
        local victim = self.HookedVictim

        if IsValid(victim) then
            local alive = (victim:IsPlayer() and victim:Alive()) or (TBMG_IsNPC(victim) and victim:Health() > 0)
            if not alive then
                self:ReleaseVictim(false)
                self:NextThink(now + 0.04)
                return true
            end
            local eased = frac * frac * (3 - 2 * frac)
            local pullPos = LerpVector(eased, self.ReelStartPos, mouthPos - Vector(0, 0, 28))
            victim:SetPos(pullPos)
            self:SetTongueTarget(pullPos + Vector(0, 0, 28))
            self:SetJawOpen(Lerp(frac, 1.0, 0.55))
        else
            self:SetJawOpen(Lerp(frac, 1.0, 0.0))
        end

        if frac >= 1.0 then
            if IsValid(victim) then
                self:EnterMouthStage(now)
            else
                self.NextStrikeAllowed = now + 2.2
                self:SetStareTarget(NULL)
                self:SetJawOpen(0.0)
                self:SetFrogState(FSTATE_IDLE)
                self:SetStateStart(now)
            end
        end

    elseif st == FSTATE_IN_MOUTH then
        -- Stage 1 (Players only): Slowly opens and closes mouth, VERY SLOW damage!
        dt = 0.04
        local victim = self.TrappedEnt
        local alive = IsValid(victim) and victim:IsPlayer() and victim:Alive()
        if not alive then
            self:ReleaseVictim(false)
            self:NextThink(now + dt)
            return true
        end

        local slowWave = 0.5 - 0.5 * math.cos(elapsed * 2.55)
        self:SetJawOpen(0.06 + slowWave * 0.44)
        victim:SetPos(self:GetMouthWorldPos() - Vector(0, 0, 28))

        if now >= (self.NextDmgAt or 0) then
            self.NextDmgAt = now + MOUTH_DMG_INT
            local dmg = DamageInfo()
            dmg:SetDamage(MOUTH_DMG_PLY)
            dmg:SetDamageType(DMG_GENERIC)
            dmg:SetAttacker(self)
            dmg:SetInflictor(self)
            victim:TakeDamageInfo(dmg)
        end

        if elapsed >= MOUTH_HOLD_DUR then
            self:StartSwallowStage(now, false)
        end

    elseif st == FSTATE_SWALLOWING then
        dt = 0.035
        local victim = self.TrappedEnt
        local alive = IsValid(victim) and ((victim:IsPlayer() and victim:Alive()) or (TBMG_IsNPC(victim) and victim:Health() > 0))
        if not alive then
            self:ReleaseVictim(false)
            self:NextThink(now + dt)
            return true
        end

        local dur  = self.SwallowDur or SWALLOW_DUR_PLY
        local frac = math.Clamp(elapsed / dur, 0, 1)
        self:SetJawOpen(0.0)
        local slidePos = LerpVector(frac, self:GetMouthWorldPos() - Vector(0, 0, 28), self:GetBellyWorldPos() - Vector(0, 0, 24))
        victim:SetPos(slidePos)

        if frac >= 1.0 then
            self:EnterSwallowedStage(now)
        end

    elseif st == FSTATE_SWALLOWED then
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

        -- Swallowed NPCs occasionally kick inside before rapidly digesting
        if TBMG_IsNPC(victim) and now >= (self.NextStruggleAt or 0) + 0.55 then
            self:SetLastBumpZone(math.random(1, 6))
            self:SetBumpSeq(self:GetBumpSeq() + 1)
            self:SetLastBumpTime(now)
            self.NextStruggleAt = now
        end

        if now >= (self.NextDmgAt or 0) then
            local isPly = victim:IsPlayer()
            self.NextDmgAt = now + (isPly and BELLY_DMG_INT_PLY or BELLY_DMG_INT_NPC)
            local dmgAmount = isPly and BELLY_DMG_PLY or BELLY_DMG_NPC
            if math.random() < 0.45 then
                self:EmitSound("ambient/levels/canals/toxic_slime_sizzle" .. math.random(2, 4) .. ".wav", 82, math.random(84, 102), 0.72, CHAN_AUTO)
            end
            local dmg = DamageInfo()
            dmg:SetDamage(dmgAmount)
            dmg:SetDamageType(DMG_ACID)
            dmg:SetAttacker(self)
            local willKill = (victim:Health() <= dmgAmount)
            dmg:SetInflictor((willKill and TBMG_DigestMark) and TBMG_DigestMark(self) or self)
            victim:TakeDamageInfo(dmg)
        end

    elseif st == FSTATE_SPITOUT then
        dt = 0.04
        local frac = math.Clamp(elapsed / SPITOUT_DUR, 0, 1)
        self:SetJawOpen(Lerp(frac, 1.0, 0.0))
        if frac >= 1.0 then
            self:SetJawOpen(0.0)
            self:SetStareTarget(NULL)
            self:SetFrogState(FSTATE_IDLE)
            self:SetStateStart(now)
        end
    end

    self:NextThink(now + dt)
    return true
end
