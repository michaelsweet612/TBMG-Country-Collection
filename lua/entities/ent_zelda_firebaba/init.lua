AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- ============================================================================
-- FIRE BABA (The Legend of Zelda: Phantom Hourglass / Spirit Tracks)
--   • Same core chewing & lunge logic as Venus Flytrap (NO custom stomach!):
--       - Stationary rooted crouched-over bent-stick plant (physical neck tether!)
--       - Distance-scaled lunge cooldown (9s close -> 16s far)
--       - Continuous sweeping zero-miss lunge bite + patient spit-out ambush
--       - Locked 3rd-person camera while chewed; mash [CLICK], [E], or [SPACE]
--         to punch & kick free with dual hand+leg bumps!
--   • Signature Fire Baba Ranged Attack: spits flaming fireballs at targets
--     beyond physical lunge reach (`200..640u`)!
-- ============================================================================

local FSTATE_IDLE        = 0
local FSTATE_COIL        = 1
local FSTATE_LUNGE       = 2
local FSTATE_CHOMPING    = 3
local FSTATE_SPITOUT     = 4
local FSTATE_FIRE_CHARGE = 5
local FSTATE_DEAD        = 6
local FSTATE_STEM_CUT    = 7
local FSTATE_REGROW      = 8

local STRUGGLES_NEEDED = 10
local MAX_NECK_REACH   = 192
local LUNGE_RANGE      = 192
local COOLDOWN_CLOSE   = 9.0
local COOLDOWN_FAR     = 16.0
local CD_DIST_CLOSE    = 95
local CD_DIST_FAR      = 192
local FIRE_MIN_RANGE   = 205
local FIRE_MAX_RANGE   = 640
local SPIT_WINDUP      = 0.55  -- swells up, then pops the victim out the top
local SPIT_TOTAL       = 1.10
local FIRE_LAUNCH      = 0.56  -- rears back, snaps forward, fireball leaves
local FIRE_TOTAL       = 0.80

function ENT:GetDynamicLungeCooldown(dist)
    local frac = math.Clamp((dist - CD_DIST_CLOSE) / (CD_DIST_FAR - CD_DIST_CLOSE), 0, 1)
    return Lerp(frac, COOLDOWN_CLOSE, COOLDOWN_FAR)
end

function ENT:IsVictimSelfImmune(ent, now)
    return ent.TBMG_BabaSelfImmuneTrap == self and now < (ent.TBMG_BabaSelfImmuneUntil or 0)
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
                self.Bullseye:SetPos(tr.HitPos + Vector(0, 0, 96))
            end
            return
        end
    end
end

function ENT:Initialize()
    self.IsFireBaba       = true
    self.IsDead           = false
    self.PrintName        = "Fire Baba"
    self.Bullseye         = nil
    self.LungeTarget      = nil
    self.TrappedEnt       = NULL
    self.WatchingVictim   = NULL
    self.WatchingTrap     = NULL
    self.AmbushLunge      = false
    -- Wait patiently on fresh spawn (3.0s grace) so it doesn't immediately lunge the instant you spawn it!
    self.SpawnGraceUntil  = CurTime() + 3.0
    self.LastLungeEndTime = CurTime() - 16.0
    self.NextFireSpit     = CurTime() + math.Rand(3.2, 4.5)
    self.NextChewDmg      = 0
    self.NextStruggleAt   = 0
    self.NextRelRefresh   = CurTime() + math.Rand(0.5, 1.8)
    self.NextPreyScan     = 0
    self.CachedPrey       = NULL
    self.CachedPreyDist   = 99999
    self.SavedMoveType    = MOVETYPE_WALK

    self:SetModel("models/hunter/misc/sphere075x075.mdl")
    self:SetSolid(SOLID_BBOX)
    self:SetMoveType(MOVETYPE_NONE)
    self:SetCollisionBounds(Vector(-36, -36, 0), Vector(36, 36, 108))
    self:SetCollisionGroup(COLLISION_GROUP_NONE)
    self:DrawShadow(false)
    self:SetMaxHealth(360)
    self:SetHealth(360)

    self:SetBabaState(FSTATE_IDLE)
    self:SetStateStart(CurTime())
    self:SetAimYaw(self:GetAngles().y)
    self:SetMouthOpen(0.35)
    self:SetStruggleCount(0)
    self:SetStruggleNeeded(STRUGGLES_NEEDED)
    self:SetLastBumpZone(1)
    self:SetBumpSeq(0)
    self:SetLastBumpTime(0)
    self:SetFlinchEnd(0)
    self:SetRegrowFrac(1.0)
    self:SetTrappedVictim(NULL)
    self:SetDetachedHead(NULL)
    self.DetachedHead = NULL
    self:SetStrikePos(self:GetPos() + self:GetForward() * 90 + Vector(0, 0, 16))

    -- Defer Bullseye spawn past Sandbox's TryFixPropPosition() so its upward OBB trace NEVER shoves us underground!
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
    bull:SetPos(self:GetPos() + Vector(0, 0, 78))
    bull:SetAngles(self:GetAngles())
    bull:SetKeyValue("spawnflags", "65536")
    bull:SetKeyValue("health", "99999")
    bull:Spawn()
    bull:Activate()
    bull:SetSolid(SOLID_BBOX)
    bull:SetCollisionBounds(Vector(-28, -28, -24), Vector(28, 28, 36))
    bull:SetCollisionGroup(COLLISION_GROUP_WEAPON)
    bull:SetNoDraw(true)
    bull:SetHealth(99999)
    bull:SetMaxHealth(99999)
    bull.BG_BullseyeOwner = self
    bull.DoNotDuplicate   = true
    self.Bullseye = bull
end

function ENT:GetHeadWorldPos()
    local yawRad = math.rad(self:GetAimYaw())
    local fwd = Vector(math.cos(yawRad), math.sin(yawRad), 0)
    local st = self:GetBabaState()
    if st == FSTATE_CHOMPING or (st == FSTATE_SPITOUT and IsValid(self.TrappedEnt)) then
        return self:GetPos() + fwd * 8 + Vector(0, 0, 82)
    end
    return self:GetPos() + fwd * 52 + Vector(0, 0, 88)
end

-- Signature Fire Baba ranged fireball spit!
function ENT:LaunchFireballAt(target)
    if not IsValid(target) then return end
    local headPos = self:GetHeadWorldPos()
    local aimPos  = target:WorldSpaceCenter()
    local dir     = aimPos - headPos
    local dist    = dir:Length()
    if dist < 10 then return end
    dir = dir / dist

    local orb = ents.Create("ent_tbmg_fireball")
    if not IsValid(orb) then return end
    orb:SetPos(headPos + dir * 24)
    orb:SetAngles(dir:Angle())
    orb:SetOwner(self)
    orb:Spawn()
    orb:Launch(self, dir)

    self:EmitSound("ambient/fire/mtov_flame2.wav", 92, math.random(96, 110), 1.0, CHAN_WEAPON)
    if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
        BARNACLE_GIANT.EmitCaption(self, "[Fire Baba spits fireball]", 2.0, 1100, "255,135,55", "fb_fire", 0.5)
    end
end

function ENT:CaptureVictim(ent)
    if not IsValid(ent) then return false end
    if IsValid(self.TrappedEnt) then return false end
    if ent:IsPlayer() and not (BARNACLE_GIANT and BARNACLE_GIANT.IsPlayerEatingEnabled()) then return false end

    local now = CurTime()
    self.TrappedEnt = ent
    -- Remember exact direction where the victim was eaten so we spit them back out in that general direction!
    local capDelta = ent:GetPos() - self:GetPos()
    capDelta.z = 0
    if capDelta:LengthSqr() > 4 then
        self.CaptureYaw = capDelta:Angle().y
        self:SetAimYaw(self.CaptureYaw)
    else
        self.CaptureYaw = self:GetAimYaw()
    end
    self:SetTrappedVictim(ent)
    self:SetBabaState(FSTATE_CHOMPING)
    self:SetStateStart(now)
    self:SetMouthOpen(0.0) -- Mouth stays SEALED CLOSED while chewing (Spirit Tracks style!)
    self:SetStruggleCount(0)
    self:SetStruggleNeeded(STRUGGLES_NEEDED)
    self.NextChewDmg = now + 1.4
    self.NextChewSound = now + 0.7

    self:EmitSound("npc/barnacle/barnacle_crunch2.wav", 95, 96, 1.0, CHAN_WEAPON)
    self:EmitSound("npc/barnacle/barnacle_gulp1.wav", 92, 102, 1.0, CHAN_VOICE)

    if ent:IsPlayer() then
        self.SavedMoveType = ent:GetMoveType()
        ent:SetMoveType(MOVETYPE_NONE)
        ent:SetNoDraw(true)
        ent:SetNotSolid(true)
        ent:SetPos(self:GetHeadWorldPos() - Vector(0, 0, 32))
        ent:SetNWBool("TBMG_FireBabaTrapped", true)
        ent:SetNWEntity("TBMG_FireBabaTrapEnt", self)
        ent.TBMG_FireBabaLastBtns = 0
        local wep = ent:GetActiveWeapon()
        if IsValid(wep) then
            wep:SetNextPrimaryFire(now + 999)
            wep:SetNextSecondaryFire(now + 999)
        end
        ent:ViewPunch(Angle(10, math.Rand(-8, 8), 0))
        if TBMG_SendGuide then
            TBMG_SendGuide(ent, "[Fire Baba] Mash [CLICK], [E], or [SPACE] to punch and kick out of its jaws!")
        end
        if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
            BARNACLE_GIANT.EmitCaption(self, "[Fire Baba chomp]", 2.4, 1200, "255,115,165", "fb_chomp", 0.5)
        end
    elseif TBMG_IsNPC(ent) then
        ent:SetNoDraw(true)
        ent:SetNotSolid(true)
        local w = ent:GetActiveWeapon()
        if IsValid(w) then w:SetNoDraw(true) end
        ent:SetPos(self:GetHeadWorldPos() - Vector(0, 0, 28))
        ent.TBMG_FireBabaCaptured = true
    end

    return true
end

function ENT:ReleaseVictim(escapedByStruggle, suppressSpitState)
    local ent = self.TrappedEnt
    self.TrappedEnt = NULL
    self:SetTrappedVictim(NULL)
    self:SetStruggleCount(0)

    local spitYaw = self.CaptureYaw or self:GetAimYaw()
    self:SetAimYaw(spitYaw)
    local yawRad = math.rad(spitYaw)
    local fwd = Vector(math.cos(yawRad), math.sin(yawRad), 0)
    -- Spit victim back out toward the general direction where they were eaten!
    local spitOrigin = self:GetPos() + fwd * 56 + Vector(0, 0, 96)

    local tr = util.TraceHull({
        start  = self:GetPos() + Vector(0, 0, 72),
        endpos = spitOrigin,
        mins   = Vector(-16, -16, 0),
        maxs   = Vector(16, 16, 72),
        filter = { self, self.Bullseye, ent },
        mask   = MASK_PLAYERSOLID,
    })
    local exitPos = tr.Hit and (tr.HitPos - fwd * 8) or spitOrigin

    local now = CurTime()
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
            -- Launch outward & upward right back toward where they were eaten!
            ent:SetVelocity(fwd * 420 + Vector(0, 0, 320))
            ent.TBMG_BabaSelfImmuneTrap  = self
            ent.TBMG_BabaSelfImmuneUntil = now + 1.15
            ent.TBMG_VenusLastSpitTime   = now
            ent.TBMG_VenusLastSpitBy     = self
            if escapedByStruggle and TBMG_SendNotice then
                TBMG_SendNotice(ent, "[Fire Baba] You burst free and were spat back out!", "255,140,185", 2.8)
            end
        elseif TBMG_IsNPC(ent) then
            ent.TBMG_FireBabaCaptured = nil
            ent:SetNoDraw(false)
            ent:SetNotSolid(false)
            local w = ent:GetActiveWeapon()
            if IsValid(w) then w:SetNoDraw(false) end
            ent:SetPos(exitPos)
            ent:SetVelocity(fwd * 360 + Vector(0, 0, 280))
            ent.TBMG_BabaSelfImmuneTrap  = self
            ent.TBMG_BabaSelfImmuneUntil = now + 1.15
            ent.TBMG_VenusLastSpitTime   = now
            ent.TBMG_VenusLastSpitBy     = self
        end

        -- Alert nearby idle Fire Babas & Venus Flytraps waiting patiently for the spit-out!
        for _, cls in ipairs({ "ent_zelda_firebaba", "ent_tbmg_venus_flytrap" }) do
            for _, other in ipairs(ents.FindByClass(cls)) do
                if IsValid(other) and other ~= self and not other.IsDead then
                    if other:GetPos():DistToSqr(exitPos) <= 560 * 560 then
                        other.NextPreyScan = 0
                    end
                end
            end
        end
    end

    if not self.IsDead and not suppressSpitState then
        self.LastLungeEndTime = now
        self:SetBabaState(FSTATE_SPITOUT)
        self:SetStateStart(now - SPIT_WINDUP)
        self:SetMouthOpen(1.0)
        self:SpitEffects()
    end
end

function ENT:SpitEffects()
    self:EmitSound("npc/barnacle/barnacle_bark2.wav", 94, 86, 1.0, CHAN_VOICE)
    self:EmitSound("physics/flesh/flesh_squishy_impact_hard" .. math.random(1, 4) .. ".wav", 90, math.random(84, 98), 1.0, CHAN_AUTO)
    if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
        BARNACLE_GIANT.EmitCaption(self, "[Fire Baba spits victim out]", 2.2, 1100, "150,235,90", "fb_spit", 0.5)
    end
end

-- Swell up first; the victim stays inside until the pop.
function ENT:BeginSpit(escaped)
    if self.IsDead or self:GetBabaState() ~= FSTATE_CHOMPING or not IsValid(self.TrappedEnt) then return end
    self.SpitEscaped = escaped
    self:SetBabaState(FSTATE_SPITOUT)
    self:SetStateStart(CurTime())
    self:EmitSound("npc/barnacle/barnacle_gulp2.wav", 92, 88, 1.0, CHAN_VOICE)
end

function ENT:TriggerStruggleBump(ply)
    if self.IsDead or self:GetBabaState() ~= FSTATE_CHOMPING then return end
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

    self:EmitSound("physics/rubber/rubber_tire_impact_soft" .. math.random(1, 3) .. ".wav", 90, math.random(95, 114), 0.95, CHAN_AUTO)
    self:EmitSound("physics/cardboard/cardboard_box_impact_hard" .. math.random(1, 5) .. ".wav", 84, math.random(84, 98), 0.65, CHAN_WEAPON)

    local cnt = self:GetStruggleCount() + 1
    self:SetStruggleCount(cnt)
    if cnt >= STRUGGLES_NEEDED then
        self:BeginSpit(true)
    end
end

local STRUGGLE_MASK = bit.bor(IN_ATTACK, IN_ATTACK2, IN_USE, IN_JUMP, IN_RELOAD)

hook.Add("StartCommand", "TBMG_FireBabaBlockWeapons", function(ply, cmd)
    if not IsValid(ply) or not ply:Alive() or not ply:GetNWBool("TBMG_FireBabaTrapped", false) then return end
    local btns = cmd:GetButtons()
    local prev = ply.TBMG_FireBabaLastBtns or 0
    local newlyPressed = bit.band(btns, bit.bnot(prev))
    ply.TBMG_FireBabaLastBtns = btns

    if bit.band(newlyPressed, STRUGGLE_MASK) ~= 0 then
        local trap = ply:GetNWEntity("TBMG_FireBabaTrapEnt", NULL)
        if IsValid(trap) and trap.TriggerStruggleBump then
            trap:TriggerStruggleBump(ply)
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

hook.Add("PlayerSwitchWeapon", "TBMG_FireBabaLockSwitch", function(ply)
    if IsValid(ply) and ply:GetNWBool("TBMG_FireBabaTrapped", false) then return true end
end)

hook.Add("KeyPress", "TBMG_FireBabaStruggleKey", function(ply, key)
    if key ~= IN_USE and key ~= IN_JUMP then return end
    if not IsValid(ply) or not ply:Alive() or not ply:GetNWBool("TBMG_FireBabaTrapped", false) then return end
    local trap = ply:GetNWEntity("TBMG_FireBabaTrapEnt", NULL)
    if IsValid(trap) and trap.TriggerStruggleBump then
        trap:TriggerStruggleBump(ply)
    end
end)

local function ClearFireBabaTrappedPlayer(ply)
    if not IsValid(ply) or not ply:GetNWBool("TBMG_FireBabaTrapped", false) then return end
    local trap = ply:GetNWEntity("TBMG_FireBabaTrapEnt", NULL)
    if IsValid(trap) and trap.ReleaseVictim then
        trap:ReleaseVictim(false)
    else
        ply:SetNWBool("TBMG_FireBabaTrapped", false)
        ply:SetNWEntity("TBMG_FireBabaTrapEnt", NULL)
        ply:SetNoDraw(false)
        ply:SetNotSolid(false)
    end
end

hook.Add("PlayerDeath",        "TBMG_FireBabaReleaseOnDeath",       ClearFireBabaTrappedPlayer)
hook.Add("PlayerSilentDeath",  "TBMG_FireBabaReleaseOnSilentDeath", ClearFireBabaTrappedPlayer)
hook.Add("PlayerSpawn",        "TBMG_FireBabaClearOnSpawn",         ClearFireBabaTrappedPlayer)
hook.Add("PlayerDisconnected", "TBMG_FireBabaClearOnDisconnect",    ClearFireBabaTrappedPlayer)

local function IsStemCuttingAttack(dmginfo)
    if dmginfo:IsDamageType(DMG_SLASH) or dmginfo:IsDamageType(DMG_CLUB) then
        return true
    end
    local att = dmginfo:GetAttacker()
    local inf = dmginfo:GetInflictor()
    local function CheckWepName(e)
        if not IsValid(e) then return false end
        local cls = string.lower(e:GetClass() or "")
        if string.find(cls, "crowbar", 1, true)
            or string.find(cls, "knife", 1, true)
            or string.find(cls, "sword", 1, true)
            or string.find(cls, "blade", 1, true)
            or string.find(cls, "katana", 1, true)
            or string.find(cls, "machete", 1, true)
            or string.find(cls, "axe", 1, true)
            or string.find(cls, "stunstick", 1, true)
            or string.find(cls, "melee", 1, true)
            or string.find(cls, "saw", 1, true)
        then
            return true
        end
        if e.GetHoldType then
            local ht = string.lower(e:GetHoldType() or "")
            if ht == "melee" or ht == "melee2" or ht == "knife" then
                return true
            end
        end
        return false
    end
    if CheckWepName(inf) then return true end
    if IsValid(att) and att:IsPlayer() and CheckWepName(att:GetActiveWeapon()) then return true end
    -- HL2 Gravity Gun Sawblade!
    if IsValid(inf) and inf:GetClass() == "prop_physics" then
        local mdl = string.lower(inf:GetModel() or "")
        if string.find(mdl, "sawblade", 1, true) then return true end
    end
    return false
end

function ENT:CutStemSplit(attacker)
    if self.IsDead then return end
    local st = self:GetBabaState()
    if st == FSTATE_STEM_CUT or st == FSTATE_REGROW then return end

    local now = CurTime()
    local headSpawnPos = self:GetHeadWorldPos()
    local curYaw = self:GetAimYaw()

    -- Release any trapped victim cleanly before splitting!
    if IsValid(self.TrappedEnt) then
        self:ReleaseVictim(false, true)
    end

    -- Keep rooted stem alive (cutting splits it into 2 parts instead of killing it!)
    self:SetHealth(math.max(self:Health(), 120))
    self:SetBabaState(FSTATE_STEM_CUT)
    self:SetStateStart(now)
    self:SetRegrowFrac(0.0)
    self:SetMouthOpen(0.0)
    self:SetCollisionBounds(Vector(-30, -30, 0), Vector(30, 30, 34))

    -- Temporarily remove parent's Bullseye while detached so MCPD shoots the active leaping head!
    if IsValid(self.Bullseye) then
        self.Bullseye:Remove()
        self.Bullseye = nil
    end

    -- Juicy stem-slice sound & green sap splatter
    self:EmitSound("weapons/crowbar/crowbar_impact2.wav", 90, 118, 0.9, CHAN_WEAPON)
    self:EmitSound("physics/flesh/flesh_squishy_impact_hard1.wav", 92, 108, 1.0, CHAN_AUTO)
    self:EmitSound("npc/barnacle/barnacle_bark1.wav", 92, 122, 1.0, CHAN_VOICE)

    local slicePos = self:GetPos() + Vector(0, 0, 34)
    for _ = 1, 3 do
        local ed = EffectData()
        ed:SetOrigin(slicePos + Vector(math.Rand(-10, 10), math.Rand(-10, 10), math.Rand(-4, 12)))
        ed:SetColor(1)
        util.Effect("BloodImpact", ed, true, true)
    end

    if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
        BARNACLE_GIANT.EmitCaption(self, "[Fire Baba stem sliced — head lunges loose!]", 2.8, 1200, "140,255,110", "fb_cut", 0.5)
    end

    -- Spawn the non-spawnmenu Detached Fire Baba Head linked to this stem!
    local head = ents.Create("ent_zelda_firebaba_head")
    if IsValid(head) then
        head:SetPos(headSpawnPos)
        head:SetAngles(Angle(0, curYaw, 0))
        head.ParentStem    = self
        head.InitialTarget = IsValid(attacker) and attacker or self.LungeTarget
        head:Spawn()
        head:Activate()
        head:SetParentStem(self)
        head:SetAimYaw(curYaw)
        self.DetachedHead = head
        self:SetDetachedHead(head)
    end
end

function ENT:BeginNeckRegrowth()
    if self.IsDead then return end
    local now = CurTime()
    self.DetachedHead = NULL
    self:SetDetachedHead(NULL)
    self:SetBabaState(FSTATE_REGROW)
    self:SetStateStart(now)
    self:SetRegrowFrac(0.0)
    self:SetMouthOpen(0.20)
    self:EmitSound("npc/barnacle/barnacle_tongue_pull2.wav", 90, 88, 1.0, CHAN_VOICE)
    if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
        BARNACLE_GIANT.EmitCaption(self, "[Fire Baba regrows its neck!]", 2.2, 1100, "140,255,110", "fb_regrow", 0.5)
    end
end

function ENT:KillFromDetachedHead()
    if self.IsDead then return end
    self.IsDead = true
    self.DetachedHead = NULL
    self:SetDetachedHead(NULL)
    self:SetNWBool("TBMG_DiedStemCut", true)
    self:SetBabaState(FSTATE_DEAD)
    self:SetStateStart(CurTime())
    self:SetSolid(SOLID_NONE)
    if IsValid(self.TrappedEnt) then self:ReleaseVictim(false, true) end
    if IsValid(self.Bullseye) then
        self.Bullseye:Remove()
        self.Bullseye = nil
    end
    self:EmitSound("npc/barnacle/barnacle_die1.wav", 92, 102, 1.0, CHAN_VOICE)
    timer.Simple(2.5, function() if IsValid(self) then self:Remove() end end)
end

function ENT:OnTakeDamage(dmginfo)
    if self.IsDead then return end
    local att = dmginfo:GetAttacker()
    local inf = dmginfo:GetInflictor()
    if IsValid(self.TrappedEnt) and (att == self.TrappedEnt or inf == self.TrappedEnt) then return end
    if IsValid(att) and att:IsPlayer() and att:GetNWBool("TBMG_FireBabaTrapped", false) then return end
    -- Fire Babas are naturally immune to fire/burn damage!
    if dmginfo:IsDamageType(DMG_BURN) then return end

    local dmg = dmginfo:GetDamage()
    if dmg <= 0 then return end

    local st = self:GetBabaState()
    -- STEM-CUTTING DETECTION: slashing/meleeing the stem splits the Fire Baba into two parts instead of killing it!
    if st ~= FSTATE_STEM_CUT and st ~= FSTATE_REGROW and IsStemCuttingAttack(dmginfo) then
        local baseZ  = self:GetPos().z
        local hitPos = dmginfo:GetDamagePosition()
        local hitStem = (hitPos == vector_origin) or (hitPos.z <= baseZ + 86)
        if not hitStem and IsValid(att) and att:IsPlayer() then
            local eyeTr = att:GetEyeTrace()
            if eyeTr and eyeTr.HitPos and eyeTr.HitPos.z <= baseZ + 88 then
                hitStem = true
            end
        end
        if hitStem then
            self:CutStemSplit(att)
            return
        end
    end

    self:SetHealth(self:Health() - dmg)
    self:SetFlinchEnd(CurTime() + 0.26)

    local ed = EffectData()
    ed:SetOrigin(dmginfo:GetDamagePosition())
    ed:SetColor(1)
    util.Effect("BloodImpact", ed, true, true)

    if self:Health() <= 0 then
        self.IsDead = true
        self:SetNWBool("TBMG_DiedStemCut", st == FSTATE_STEM_CUT)
        self:SetBabaState(FSTATE_DEAD)
        self:SetStateStart(CurTime())
        self:SetSolid(SOLID_NONE)
        if IsValid(self.TrappedEnt) then self:ReleaseVictim(false, true) end
        -- If the head was already detached, let it keep living independently as a stemless head (do NOT delete it in OnRemove!)
        if IsValid(self.DetachedHead) then
            self.DetachedHead.ParentStem = NULL
            self.DetachedHead:SetParentStem(NULL)
            self.DetachedHead = NULL
            self:SetDetachedHead(NULL)
        end
        if IsValid(self.Bullseye) then
            self.Bullseye:Remove()
            self.Bullseye = nil
        end
        self:EmitSound("npc/barnacle/barnacle_die1.wav", 94, 102, 1.0, CHAN_VOICE)
        timer.Simple(3.2, function() if IsValid(self) then self:Remove() end end)
    end
end

function ENT:OnRemove()
    if IsValid(self.TrappedEnt) then self:ReleaseVictim(false, true) end
    if IsValid(self.DetachedHead) then
        self.DetachedHead:Remove()
        self.DetachedHead = nil
    end
    if IsValid(self.Bullseye) then
        self.Bullseye:Remove()
        self.Bullseye = nil
    end
end

function ENT:FindNearestPrey(maxRange)
    local pos = self:GetPos()
    local now = CurTime()
    local best, bestD2 = nil, maxRange * maxRange
    local eyeStart = Vector(pos.x, pos.y, pos.z + 84)

    local ignorePly = TBMG_IgnorePlayers and TBMG_IgnorePlayers() or false
    for _, ent in ipairs(ents.FindInSphere(pos, maxRange)) do
        if IsValid(ent) and ent ~= self and ent ~= self.Bullseye then
            local isPly = ent:IsPlayer()
            local isNpc = (not isPly) and TBMG_IsNPC(ent)
            if isPly or isNpc then
                local d2 = pos:DistToSqr(ent:GetPos())
                if d2 < bestD2 then
                    local valid = false
                    if isPly then
                        valid = (not ignorePly) and ent:Alive()
                            and not ent:GetNWBool("TBMG_FireBabaTrapped", false)
                            and not ent:GetNWBool("TBMG_VenusTrapped", false)
                            and not ent:GetNWBool("TBMG_DekuTrapped", false)
                            and not ent:GetNWBool("TBMG_HiddenInBush", false)
                            and not (BARNACLE_GIANT and BARNACLE_GIANT.IsPlayerTrappedAnywhere and BARNACLE_GIANT.IsPlayerTrappedAnywhere(ent))
                            and not (BARNACLE_GIANT and BARNACLE_GIANT.IsPlayerSwallowed(ent))
                            and not self:IsVictimSelfImmune(ent, now)
                    else
                        valid = ent:Health() > 0
                            and not ent.BG_BullseyeOwner
                            and not ent.TBMG_FireBabaCaptured
                            and not ent.TBMG_VenusCaptured
                            and not ent.TBMG_DekuCaptured
                            and ent:GetClass() ~= "npc_barnacle"
                            and ent:GetClass() ~= "npc_bullseye"
                            and not (BARNACLE_GIANT and BARNACLE_GIANT.IsNPCSwallowed(ent))
                            and not self:IsVictimSelfImmune(ent, now)
                    end

                    if valid then
                        local tr = util.TraceLine({
                            start  = eyeStart,
                            endpos = ent:WorldSpaceCenter(),
                            filter = { self, self.Bullseye, ent },
                            mask   = MASK_SOLID_BRUSHONLY,
                        })
                        if not tr.Hit then
                            bestD2 = d2
                            best = ent
                        end
                    end
                end
            end
        end
    end
    return best, best and math.sqrt(bestD2) or (maxRange + 1)
end

function ENT:FindTrappedPreyTrap(maxRange)
    local pos = self:GetPos()
    local bestTrap, bestVictim, bestD2 = nil, nil, maxRange * maxRange
    local ignorePly = TBMG_IgnorePlayers and TBMG_IgnorePlayers() or false

    for _, cls in ipairs({ "ent_zelda_firebaba", "ent_tbmg_venus_flytrap" }) do
        for _, other in ipairs(ents.FindByClass(cls)) do
            if IsValid(other) and other ~= self and not other.IsDead then
                local v = other.TrappedEnt
                if IsValid(v) then
                    local ok = (v:IsPlayer() and (not ignorePly) and v:Alive()) or (TBMG_IsNPC(v) and v:Health() > 0)
                    if ok then
                        local d2 = pos:DistToSqr(other:GetPos())
                        if d2 < bestD2 then
                            bestD2 = d2
                            bestTrap = other
                            bestVictim = v
                        end
                    end
                end
            end
        end
    end
    return bestTrap, bestVictim
end

function ENT:FindBiteVictimAt(centerPos, radius, now)
    local caught = nil
    local bestD2 = radius * radius
    local ignorePly = TBMG_IgnorePlayers and TBMG_IgnorePlayers() or false

    for _, ent in ipairs(ents.FindInSphere(centerPos, radius + 48)) do
        if IsValid(ent) and ent ~= self and ent ~= self.Bullseye then
            local okPly = ent:IsPlayer() and (not ignorePly) and ent:Alive()
                and not ent:GetNWBool("TBMG_FireBabaTrapped", false)
                and not ent:GetNWBool("TBMG_VenusTrapped", false)
                and not ent:GetNWBool("TBMG_DekuTrapped", false)
                and not ent:GetNWBool("TBMG_HiddenInBush", false)
                and not (BARNACLE_GIANT and BARNACLE_GIANT.IsPlayerTrappedAnywhere and BARNACLE_GIANT.IsPlayerTrappedAnywhere(ent))
                and not (BARNACLE_GIANT and BARNACLE_GIANT.IsPlayerSwallowed(ent))
                and not self:IsVictimSelfImmune(ent, now)
            local okNpc = (not ent:IsPlayer()) and TBMG_IsNPC(ent) and ent:Health() > 0
                and not ent.BG_BullseyeOwner
                and not ent.TBMG_FireBabaCaptured
                and not ent.TBMG_VenusCaptured
                and not ent.TBMG_DekuCaptured
                and ent:GetClass() ~= "npc_barnacle"
                and ent:GetClass() ~= "npc_bullseye"
                and not (BARNACLE_GIANT and BARNACLE_GIANT.IsNPCSwallowed(ent))
                and not self:IsVictimSelfImmune(ent, now)

            if okPly or okNpc then
                local d2 = ent:NearestPoint(centerPos):DistToSqr(centerPos)
                if d2 < bestD2 then
                    bestD2 = d2
                    caught = ent
                end
            end
        end
    end
    return caught
end

function ENT:HandleBiteHit(caught, now)
    self.AmbushLunge = false
    if IsValid(caught) and caught:IsPlayer() and not (BARNACLE_GIANT and BARNACLE_GIANT.IsPlayerEatingEnabled()) then
        self:EmitSound("npc/barnacle/barnacle_crunch2.wav", 95, math.random(92, 106), 1.0, CHAN_WEAPON)
        local away = caught:GetPos() - self:GetPos()
        away.z = 0
        if away:LengthSqr() < 4 then
            local yawRad = math.rad(self:GetAimYaw())
            away = Vector(math.cos(yawRad), math.sin(yawRad), 0)
        else
            away:Normalize()
        end
        local dmg = DamageInfo()
        dmg:SetDamage(45)
        dmg:SetDamageType(DMG_SLASH)
        dmg:SetAttacker(self)
        dmg:SetInflictor(self)
        dmg:SetDamagePosition(caught:WorldSpaceCenter())
        caught:TakeDamageInfo(dmg)
        if caught:Alive() then
            caught:SetVelocity(away * 320 + Vector(0, 0, 180))
            caught:ViewPunch(Angle(10, math.Rand(-9, 9), 0))
            caught:Ignite(1.5)
        end
        if TBMG_SendNotice then
            TBMG_SendNotice(caught, "[Fire Baba] CHOMP! The Fire Baba bit you for 45 damage!", "255,120,165", 2.6)
        end
        if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
            BARNACLE_GIANT.EmitCaption(self, "[Fire Baba bite sound]", 2.4, 1200, "255,120,165", "fb_bite", 0.5)
        end
        self.LastLungeEndTime = now
        self:SetMouthOpen(0.35)
        self:SetBabaState(FSTATE_IDLE)
        self:SetStateStart(now)
        return true
    elseif IsValid(caught) and self:CaptureVictim(caught) then
        return true
    end
    return false
end

function ENT:ComputeTrackedStrikePos(prey, isAmbush)
    local rootPos = self:GetPos() + Vector(0, 0, 5)
    local aimPos  = prey:GetPos() + Vector(0, 0, 14) -- Spirit Tracks: lunge ALL THE WAY DOWN TO THE GROUND to scoop prey!
    if isAmbush then
        local vel = prey:GetVelocity()
        aimPos = aimPos + Vector(vel.x, vel.y, 0) * 0.12
    end
    aimPos.z = math.Clamp(aimPos.z, rootPos.z + 6, rootPos.z + 44)
    local delta = aimPos - rootPos
    local dist  = delta:Length()
    if dist > MAX_NECK_REACH then
        aimPos = rootPos + delta * (MAX_NECK_REACH / dist)
    end
    return aimPos
end

function ENT:StartLungeAt(prey, now, isAmbush)
    self.LungeTarget = prey
    self.AmbushLunge = isAmbush and true or false
    local aimPos = self:ComputeTrackedStrikePos(prey, isAmbush)
    self:SetAimYaw((aimPos - self:GetPos()):Angle().y)
    self:SetStrikePos(aimPos)
    self:SetBabaState(FSTATE_COIL)
    self:SetStateStart(now)
    self:EmitSound("npc/barnacle/barnacle_bark1.wav", 90, isAmbush and 110 or 100, 1.0, CHAN_VOICE)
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

    local st      = self:GetBabaState()
    local elapsed = now - (self:GetStateStart() or now)

    if st == FSTATE_IDLE then
        -- 1. Instant ambush when a watched victim gets spat out by another plant!
        local wv = self.WatchingVictim
        if IsValid(wv) then
            local stillTrapped = (wv:IsPlayer() and (wv:GetNWBool("TBMG_FireBabaTrapped", false) or wv:GetNWBool("TBMG_VenusTrapped", false)))
                or (TBMG_IsNPC(wv) and (wv.TBMG_FireBabaCaptured or wv.TBMG_VenusCaptured))
            local alive = (wv:IsPlayer() and wv:Alive()) or (TBMG_IsNPC(wv) and wv:Health() > 0)
            if not alive then
                self.WatchingVictim = NULL
                self.WatchingTrap   = NULL
            elseif not stillTrapped then
                local justSpatByOther = (wv.TBMG_VenusLastSpitBy ~= self) and ((now - (wv.TBMG_VenusLastSpitTime or 0)) <= 2.2)
                local wDist = self:GetPos():Distance(wv:GetPos())
                if now >= (self.SpawnGraceUntil or 0) and justSpatByOther and wDist <= (MAX_NECK_REACH + 35) and math.abs(wv:GetPos().z - self:GetPos().z) <= 135 and not self:IsVictimSelfImmune(wv, now) then
                    self.WatchingVictim = NULL
                    self.WatchingTrap   = NULL
                    self:StartLungeAt(wv, now, true)
                    self:NextThink(now + 0.03)
                    return true
                elseif (now - (wv.TBMG_VenusLastSpitTime or 0)) > 2.2 then
                    self.WatchingVictim = NULL
                    self.WatchingTrap   = NULL
                end
            end
        end

        -- 2. Scan for prey up to fireball range (640u)
        if now >= (self.NextPreyScan or 0) or not IsValid(self.CachedPrey) then
            self.NextPreyScan = now + 0.16
            self.CachedPrey, self.CachedPreyDist = self:FindNearestPrey(FIRE_MAX_RANGE)
        elseif IsValid(self.CachedPrey) then
            self.CachedPreyDist = self:GetPos():Distance(self.CachedPrey:GetPos())
            if self.CachedPreyDist > (FIRE_MAX_RANGE + 30) then
                self.CachedPrey = NULL
            end
        end

        local prey, dist = self.CachedPrey, self.CachedPreyDist
        if IsValid(prey) then
            dt = 0.06
            local wantYaw = (prey:GetPos() - self:GetPos()):Angle().y
            self:SetAimYaw(math.ApproachAngle(self:GetAimYaw(), wantYaw, 13.0))

            local justSpatByOther = (prey.TBMG_VenusLastSpitBy ~= self) and ((now - (prey.TBMG_VenusLastSpitTime or 0)) <= 1.8)
            if now >= (self.SpawnGraceUntil or 0) and justSpatByOther and dist <= (MAX_NECK_REACH + 25) and math.abs(prey:GetPos().z - self:GetPos().z) <= 135 then
                self.WatchingVictim = NULL
                self.WatchingTrap   = NULL
                self:StartLungeAt(prey, now, true)
                self:NextThink(now + 0.03)
                return true
            end

            local dynCooldown = self:GetDynamicLungeCooldown(dist)
            local timeSinceLunge = now - (self.LastLungeEndTime or 0)
            self:SetMouthOpen(Lerp(dt * 8, self:GetMouthOpen(), 0.45))

            if now >= (self.SpawnGraceUntil or 0) and dist <= LUNGE_RANGE and math.abs(prey:GetPos().z - self:GetPos().z) <= 135 and timeSinceLunge >= dynCooldown then
                self.WatchingVictim = NULL
                self.WatchingTrap   = NULL
                self:StartLungeAt(prey, now, false)
                dt = 0.03
            elseif dist >= FIRE_MIN_RANGE and dist <= FIRE_MAX_RANGE and now >= (self.NextFireSpit or 0) then
                -- Beyond physical neck reach -> charge and spit a blazing Fire Baba fireball!
                self.LungeTarget = prey
                self:SetBabaState(FSTATE_FIRE_CHARGE)
                self:SetStateStart(now)
                self:EmitSound("ambient/fire/ignite.wav", 84, 118, 0.85, CHAN_VOICE)
                dt = 0.04
            end
        else
            local otherTrap, trappedVictim = self:FindTrappedPreyTrap(520)
            if IsValid(otherTrap) and IsValid(trappedVictim) then
                dt = 0.06
                self.WatchingTrap   = otherTrap
                self.WatchingVictim = trappedVictim
                local oYaw = math.rad(otherTrap:GetAimYaw() or 0)
                local watchPt = otherTrap:GetPos() + Vector(math.cos(oYaw), math.sin(oYaw), 0) * 65
                self:SetAimYaw(math.ApproachAngle(self:GetAimYaw(), (watchPt - self:GetPos()):Angle().y, 10.0))
                self:SetMouthOpen(Lerp(dt * 6, self:GetMouthOpen(), 0.55))
            else
                dt = 0.16
                self.WatchingTrap   = NULL
                self.WatchingVictim = NULL
                self:SetMouthOpen(Lerp(0.35, self:GetMouthOpen(), 0.38))
            end
        end

    elseif st == FSTATE_FIRE_CHARGE then
        dt = 0.03
        if elapsed < FIRE_LAUNCH - 0.12 and IsValid(self.LungeTarget) then
            self:SetAimYaw(math.ApproachAngle(self:GetAimYaw(), (self.LungeTarget:GetPos() - self:GetPos()):Angle().y, 18))
        end
        self:SetMouthOpen(Lerp(math.Clamp(elapsed / FIRE_LAUNCH, 0, 1), 0.45, 0.95))
        if elapsed >= FIRE_LAUNCH and self.FireLaunched ~= self:GetStateStart() then
            self.FireLaunched = self:GetStateStart()
            if IsValid(self.LungeTarget) then
                self:LaunchFireballAt(self.LungeTarget)
            end
            self.NextFireSpit = now + math.Rand(4.6, 6.4)
        end
        if elapsed >= FIRE_TOTAL then
            self:SetBabaState(FSTATE_IDLE)
            self:SetStateStart(now)
            self:SetMouthOpen(0.40)
        end

    elseif st == FSTATE_COIL then
        dt = 0.03
        local coilDur = self.AmbushLunge and 0.22 or 0.34
        if elapsed <= (coilDur * 0.90) and IsValid(self.LungeTarget) then
            local alive = (self.LungeTarget:IsPlayer() and self.LungeTarget:Alive()) or (TBMG_IsNPC(self.LungeTarget) and self.LungeTarget:Health() > 0)
            if alive then
                local tgtPos = self:ComputeTrackedStrikePos(self.LungeTarget, self.AmbushLunge)
                self:SetAimYaw(math.ApproachAngle(self:GetAimYaw(), (tgtPos - self:GetPos()):Angle().y, 24))
                self:SetStrikePos(tgtPos)
            end
        end
        self:SetMouthOpen(math.Clamp(0.45 + (elapsed / (coilDur * 0.72)) * 0.55, 0.45, 1.0))
        if elapsed >= coilDur then
            self:SetBabaState(FSTATE_LUNGE)
            self:SetStateStart(now)
            self:EmitSound("npc/barnacle/barnacle_tongue_pull2.wav", 92, 106, 1.0, CHAN_AUTO)
        end

    elseif st == FSTATE_LUNGE then
        dt = 0.025
        local frac = math.Clamp(elapsed / 0.28, 0, 1)
        -- Stay wide blanket-open all the way down to the ground, snapping shut only right at the scoop!
        self:SetMouthOpen(frac < 0.85 and 1.0 or Lerp((frac - 0.85) / 0.15, 1.0, 0.0))

        local basePos   = self:GetPos()
        local yawRad    = math.rad(self:GetAimYaw())
        local fwd       = Vector(math.cos(yawRad), math.sin(yawRad), 0)
        local strikePos = self:GetStrikePos()
        local startPos  = basePos + fwd * 4 + Vector(0, 0, 96)
        local curHead   = LerpVector(frac, startPos, strikePos)

        if frac >= 0.35 then
            local midHit = self:FindBiteVictimAt(curHead, 74, now)
            if IsValid(midHit) and self:HandleBiteHit(midHit, now) then
                self:NextThink(now + 0.04)
                return true
            end
        end

        if elapsed >= 0.28 then
            local caught = self:FindBiteVictimAt(strikePos, 94, now)
            if not IsValid(caught) then
                caught = self:FindBiteVictimAt(basePos + fwd * 64 + Vector(0, 0, 24), 88, now)
            end
            if not IsValid(caught) and IsValid(self.LungeTarget) then
                local lt = self.LungeTarget
                local ok = (lt:IsPlayer() and lt:Alive() and not lt:GetNWBool("TBMG_FireBabaTrapped", false)
                    and not (BARNACLE_GIANT and BARNACLE_GIANT.IsPlayerTrappedAnywhere and BARNACLE_GIANT.IsPlayerTrappedAnywhere(lt)))
                    or (TBMG_IsNPC(lt) and lt:Health() > 0 and not lt.TBMG_FireBabaCaptured)
                if ok and not self:IsVictimSelfImmune(lt, now) then
                    if lt:NearestPoint(strikePos):Distance(strikePos) <= 98 then
                        caught = lt
                    end
                end
            end

            if IsValid(caught) and self:HandleBiteHit(caught, now) then
                -- Captured or bit!
            else
                self.AmbushLunge = false
                self:EmitSound("npc/barnacle/barnacle_crunch3.wav", 88, 110, 0.9, CHAN_WEAPON)
                self.LastLungeEndTime = now
                self:SetMouthOpen(0.35)
                self:SetBabaState(FSTATE_IDLE)
                self:SetStateStart(now)
            end
        end

    elseif st == FSTATE_CHOMPING then
        local victim = self.TrappedEnt
        local alive = IsValid(victim) and ((victim:IsPlayer() and victim:Alive()) or (TBMG_IsNPC(victim) and victim:Health() > 0))
        if not alive then
            self:ReleaseVictim(false)
            self:NextThink(now + dt)
            return true
        end

        -- Spirit Tracks chewing: mouth stays COMPLETELY CLOSED while head squeezes/pulses backward & forward!
        self:SetMouthOpen(0.0)
        victim:SetPos(self:GetHeadWorldPos() - Vector(0, 0, 32))

        if TBMG_IsNPC(victim) and now >= (self.NextStruggleAt or 0) + 0.35 then
            self:TriggerStruggleBump(nil)
        end

        if now >= (self.NextChewSound or 0) then
            self.NextChewSound = now + 0.7
            self:EmitSound("physics/flesh/flesh_squishy_impact_hard" .. math.random(1, 4) .. ".wav", 80, math.random(78, 92), 0.7, CHAN_BODY)
        end

        if now >= (self.NextChewDmg or 0) then
            self.NextChewDmg = now + 1.4
            self:EmitSound("npc/barnacle/barnacle_crunch2.wav", 86, math.random(96, 110), 0.9, CHAN_AUTO)
            local dmg = DamageInfo()
            dmg:SetDamage(victim:IsPlayer() and 6 or 18)
            dmg:SetDamageType(DMG_SLASH)
            dmg:SetAttacker(self)
            dmg:SetInflictor(self)
            victim:TakeDamageInfo(dmg)
        end

    elseif st == FSTATE_SPITOUT then
        dt = 0.03
        local held = self.TrappedEnt
        if IsValid(held) then
            local alive = (held:IsPlayer() and held:Alive()) or (TBMG_IsNPC(held) and held:Health() > 0)
            if not alive then
                self:ReleaseVictim(false)
            elseif elapsed >= SPIT_WINDUP then
                self.SpitTarget = held
                self:ReleaseVictim(self.SpitEscaped, true)
                self:SetMouthOpen(1.0)
                self:SpitEffects()
            else
                self:SetMouthOpen(0.0)
                held:SetPos(self:GetHeadWorldPos() - Vector(0, 0, 32))
            end
        else
            self:SetMouthOpen(Lerp(math.Clamp((elapsed - SPIT_WINDUP) / 0.55, 0, 1), 1.0, 0.35))
            if elapsed >= SPIT_TOTAL then
                self.LastLungeEndTime = now - COOLDOWN_FAR
                self:SetMouthOpen(0.35)
                self:SetStateStart(now)
                local tgt = self.SpitTarget
                self.SpitTarget = nil
                local alive = IsValid(tgt) and ((tgt:IsPlayer() and tgt:Alive()) or (TBMG_IsNPC(tgt) and tgt:Health() > 0))
                if alive and self:GetPos():Distance(tgt:GetPos()) <= FIRE_MAX_RANGE then
                    -- sit back for a moment after the fireball instead of grabbing again at once
                    self.SpawnGraceUntil = now + 3.0
                    self.LungeTarget = tgt
                    self:SetBabaState(FSTATE_FIRE_CHARGE)
                    self:EmitSound("ambient/fire/ignite.wav", 84, 118, 0.85, CHAN_VOICE)
                else
                    self:SetBabaState(FSTATE_IDLE)
                end
            end
        end

    elseif st == FSTATE_STEM_CUT then
        -- Waiting rooted in the ground as a cut stem stub until our detached head hops back!
        dt = 0.25
        if not IsValid(self.DetachedHead) then
            -- Fallback safety: if detached head vanished without calling KillFromDetachedHead, regrow after 8s!
            if elapsed >= 8.0 then
                self:BeginNeckRegrowth()
            end
        end

    elseif st == FSTATE_REGROW then
        dt = 0.04
        local frac = math.Clamp(elapsed / 1.15, 0, 1)
        self:SetRegrowFrac(frac)
        if frac >= 1.0 then
            self:SetCollisionBounds(Vector(-36, -36, 0), Vector(36, 36, 108))
            self:CreateNPCTargetBullseye()
            self.LastLungeEndTime = now - 6.0
            self:SetMouthOpen(0.35)
            self:SetBabaState(FSTATE_IDLE)
            self:SetStateStart(now)
            self:EmitSound("npc/barnacle/barnacle_bark1.wav", 90, 102, 0.95, CHAN_VOICE)
        end
    end

    self:NextThink(now + dt)
    return true
end
