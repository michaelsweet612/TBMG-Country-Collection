AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- ============================================================================
-- GREEN EYED VENUS FLYTRAP (Luigi's Mansion 2 Style!)
--   • Vibrant green leafy plant with expressive tracking eyes, interlocking
--     white teeth, deep pink-crimson mouth, and a dangling UVULA at the back
--     of its throat!
--   • Chomps players cleanly into its closed head, switching them into a
--     locked 3rd-person camera framing the plant's bulging head!
--   • Pressing Click (LMB), Punch (E/R), or Jump (SPACE) makes dramatic
--     bulging bumps push outward on the roof, sides, and bottom of its head
--     until you burst free!
-- ============================================================================

local VSTATE_IDLE     = 0
local VSTATE_COIL     = 1
local VSTATE_LUNGE    = 2
local VSTATE_CHOMPING = 3
local VSTATE_SPITOUT  = 4
local VSTATE_DIZZY    = 5
local VSTATE_DEAD     = 6

local STRUGGLES_NEEDED = 10
local MAX_NECK_REACH   = 265   -- Extended articulated zig-zag vine lunge reach!
local LUNGE_RANGE      = 265
local COOLDOWN_CLOSE   = 9.0   -- 9s when target is right up close (<= 110u)
local COOLDOWN_FAR     = 15.0  -- 15s when target is at outer neck reach (>= 265u)
local CD_DIST_CLOSE    = 110
local CD_DIST_FAR      = 265

function ENT:GetDynamicLungeCooldown(dist)
    local frac = math.Clamp((dist - CD_DIST_CLOSE) / (CD_DIST_FAR - CD_DIST_CLOSE), 0, 1)
    return Lerp(frac, COOLDOWN_CLOSE, COOLDOWN_FAR)
end

function ENT:IsVictimSelfImmune(ent, now)
    return ent.TBMG_VenusSelfImmuneTrap == self and now < (ent.TBMG_VenusSelfImmuneUntil or 0)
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
    self.IsVenusFlytrap   = true
    self.IsDead           = false
    self.PrintName        = "Venus Flytrap"
    self.Bullseye         = nil
    self.LungeTarget      = nil
    self.TrappedEnt       = NULL
    self.WatchingVictim   = NULL
    self.WatchingTrap     = NULL
    self.AmbushLunge      = false
    -- Wait patiently on fresh spawn (3.0s grace) so it doesn't immediately lunge the instant you spawn it!
    self.SpawnGraceUntil  = CurTime() + 3.0
    self.LastLungeEndTime = CurTime() - 16.0
    self.NextChewDmg      = 0
    self.NextStruggleAt   = 0
    self.NextRelRefresh   = CurTime() + math.Rand(0.5, 1.8)
    self.NextPreyScan     = 0
    self.CachedPrey       = NULL
    self.CachedPreyDist   = 99999
    self.SavedMoveType    = MOVETYPE_WALK
    self.SavedWeapon      = nil

    self:SetModel("models/hunter/misc/sphere075x075.mdl")
    self:SetSolid(SOLID_BBOX)
    self:SetMoveType(MOVETYPE_NONE)
    self:SetCollisionBounds(Vector(-38, -38, 0), Vector(38, 38, 108))
    self:SetCollisionGroup(COLLISION_GROUP_NONE)
    self:DrawShadow(false)
    self:SetMaxHealth(380)
    self:SetHealth(380)

    self:SetTrapState(VSTATE_IDLE)
    self:SetStateStart(CurTime())
    self:SetAimYaw(self:GetAngles().y)
    self:SetJawOpen(0.02)
    self:SetStruggleCount(0)
    self:SetStruggleNeeded(STRUGGLES_NEEDED)
    self:SetLastBumpZone(1)
    self:SetBumpSeq(0)
    self:SetLastBumpTime(0)
    self:SetFlinchEnd(0)
    self:SetTrappedVictim(NULL)
    self:SetStrikePos(self:GetPos() + self:GetForward() * 90 + Vector(0, 0, 72))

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
    bull:SetPos(self:GetPos() + Vector(0, 0, 76))
    bull:SetAngles(self:GetAngles())
    bull:SetKeyValue("spawnflags", "65536")
    bull:SetKeyValue("health", "99999")
    bull:Spawn()
    bull:Activate()
    bull:SetSolid(SOLID_BBOX)
    bull:SetCollisionBounds(Vector(-30, -30, -28), Vector(30, 30, 38))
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
    if self:GetTrapState() == VSTATE_CHOMPING then
        -- Lays its head down lower while gently chewing & containing prey
        return self:GetPos() + fwd * 48 + Vector(0, 0, 56)
    end
    return self:GetPos() + fwd * 54 + Vector(0, 0, 92)
end

function ENT:CaptureVictim(ent)
    if not IsValid(ent) then return false end
    if IsValid(self.TrappedEnt) then return false end
    if ent:IsPlayer() and not (BARNACLE_GIANT and BARNACLE_GIANT.IsPlayerEatingEnabled()) then return false end

    self.TrappedEnt = ent
    self:SetTrappedVictim(ent)
    self:SetTrapState(VSTATE_CHOMPING)
    self:SetStateStart(CurTime())
    self:SetJawOpen(0.0)
    self:SetStruggleCount(0)
    self:SetStruggleNeeded(STRUGGLES_NEEDED)
    self.NextChewDmg = CurTime() + 1.45

    self:EmitSound("npc/barnacle/barnacle_crunch2.wav", 95, 92, 1.0, CHAN_WEAPON)
    self:EmitSound("npc/barnacle/barnacle_gulp1.wav", 92, 98, 1.0, CHAN_VOICE)

    if ent:IsPlayer() then
        self.SavedMoveType = ent:GetMoveType()
        ent:SetMoveType(MOVETYPE_NONE)
        ent:SetNoDraw(true)
        ent:SetNotSolid(true)
        ent:SetPos(self:GetHeadWorldPos() - Vector(0, 0, 32))
        ent:SetNWBool("TBMG_VenusTrapped", true)
        ent:SetNWEntity("TBMG_VenusTrapEnt", self)
        ent.TBMG_VenusLastBtns = 0
        -- Prevent active weapon from firing while trapped inside (punch & kick ONLY!)
        local wep = ent:GetActiveWeapon()
        if IsValid(wep) then
            wep:SetNextPrimaryFire(CurTime() + 999)
            wep:SetNextSecondaryFire(CurTime() + 999)
        end
        ent:ViewPunch(Angle(10, math.Rand(-8, 8), 0))
        if TBMG_SendGuide then
            TBMG_SendGuide(ent, "[Venus Flytrap] Mash [CLICK], [E], or [SPACE] to punch and kick out of its jaws!")
        end
        if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
            BARNACLE_GIANT.EmitCaption(self, "[Venus Flytrap chomp]", 2.4, 1200, "140,255,110", "vft_chomp", 0.5)
        end
    elseif TBMG_IsNPC(ent) then
        ent:SetNoDraw(true)
        ent:SetNotSolid(true)
        local w = ent:GetActiveWeapon()
        if IsValid(w) then w:SetNoDraw(true) end
        ent:SetPos(self:GetHeadWorldPos() - Vector(0, 0, 28))
        ent.TBMG_VenusCaptured = true
    end

    return true
end

function ENT:ReleaseVictim(escapedByStruggle)
    local ent = self.TrappedEnt
    self.TrappedEnt = NULL
    self:SetTrappedVictim(NULL)
    self:SetStruggleCount(0)

    local yawRad = math.rad(self:GetAimYaw())
    local fwd = Vector(math.cos(yawRad), math.sin(yawRad), 0)
    local spitOrigin = self:GetPos() + fwd * 82 + Vector(0, 0, 42)

    local tr = util.TraceHull({
        start  = self:GetPos() + Vector(0, 0, 56),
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
            ent:SetNWBool("TBMG_VenusTrapped", false)
            ent:SetNWEntity("TBMG_VenusTrapEnt", NULL)
            ent.TBMG_VenusLastBtns = nil
            local wep = ent:GetActiveWeapon()
            if IsValid(wep) then
                wep:SetNextPrimaryFire(now + 0.25)
                wep:SetNextSecondaryFire(now + 0.25)
            end
            ent:SetNoDraw(false)
            ent:SetNotSolid(false)
            ent:SetMoveType(MOVETYPE_WALK)
            ent:SetPos(exitPos)
            ent:SetVelocity(fwd * 340 + Vector(0, 0, 210))
            -- Only immune to THIS flytrap briefly while flying out of the jaws (0.95s) -> zero hesitation once landed!
            ent.TBMG_VenusSelfImmuneTrap  = self
            ent.TBMG_VenusSelfImmuneUntil = now + 0.95
            ent.TBMG_VenusLastSpitTime    = now
            ent.TBMG_VenusLastSpitBy      = self
            if escapedByStruggle and TBMG_SendNotice then
                TBMG_SendNotice(ent, "[Venus Flytrap] You burst free out of the Venus Flytrap's jaws!", "165,255,120", 2.8)
            end
        elseif TBMG_IsNPC(ent) then
            ent.TBMG_VenusCaptured = nil
            ent:SetNoDraw(false)
            ent:SetNotSolid(false)
            local w = ent:GetActiveWeapon()
            if IsValid(w) then w:SetNoDraw(false) end
            ent:SetPos(exitPos)
            ent:SetVelocity(fwd * 280 + Vector(0, 0, 160))
            ent.TBMG_VenusSelfImmuneTrap  = self
            ent.TBMG_VenusSelfImmuneUntil = now + 1.2
            ent.TBMG_VenusLastSpitTime    = now
            ent.TBMG_VenusLastSpitBy      = self
        end

        -- Alert any nearby idle Venus Flytraps waiting patiently so they ambush on the very next tick!
        for _, other in ipairs(ents.FindByClass("ent_tbmg_venus_flytrap")) do
            if IsValid(other) and other ~= self and not other.IsDead and other:GetTrapState() == VSTATE_IDLE then
                if other:GetPos():DistToSqr(exitPos) <= 560 * 560 then
                    other.NextPreyScan = 0
                end
            end
        end
    end

    if not self.IsDead then
        self.LastLungeEndTime = now
        self:SetTrapState(VSTATE_SPITOUT)
        self:SetStateStart(now)
        self:SetJawOpen(1.0)
        self:EmitSound("npc/barnacle/barnacle_bark2.wav", 94, 82, 1.0, CHAN_VOICE)
        self:EmitSound("ambient/water/water_splash1.wav", 90, math.random(96, 108), 0.92, CHAN_AUTO)
        if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
            BARNACLE_GIANT.EmitCaption(self, "[Venus Flytrap spits saliva]", 2.2, 1100, "165,255,120", "vft_spit", 0.5)
        end
    end
end

function ENT:TriggerStruggleBump(ply)
    if self.IsDead or self:GetTrapState() ~= VSTATE_CHOMPING then return end
    if ply and self.TrappedEnt ~= ply then return end
    local now = CurTime()
    if now < (self.NextStruggleAt or 0) then return end
    self.NextStruggleAt = now + 0.13

    -- Cycle/randomize bump location across Roof (1), Left Side (2), Right Side (3), Bottom Jaw (4), Upper-Left (5), Upper-Right (6)!
    local prevZone = self:GetLastBumpZone()
    local nextZone = math.random(1, 6)
    if nextZone == prevZone then nextZone = (nextZone % 6) + 1 end

    self:SetLastBumpZone(nextZone)
    self:SetBumpSeq(self:GetBumpSeq() + 1)
    self:SetLastBumpTime(now)
    self:SetFlinchEnd(now + 0.24)

    -- Muffled taut-leather/cloth drum thump (NOT fleshy!) when punching out of the green plant's jaws!
    self:EmitSound("physics/rubber/rubber_tire_impact_soft" .. math.random(1, 3) .. ".wav", 90, math.random(95, 114), 0.95, CHAN_AUTO)
    self:EmitSound("physics/cardboard/cardboard_box_impact_hard" .. math.random(1, 5) .. ".wav", 84, math.random(84, 98), 0.65, CHAN_WEAPON)

    local cnt = self:GetStruggleCount() + 1
    self:SetStruggleCount(cnt)

    if cnt >= STRUGGLES_NEEDED then
        self:ReleaseVictim(true)
    end
end

-- Suppress weapon attacks while inside the Venus Flytrap & route punch/kick keys purely to struggle!
local STRUGGLE_MASK = bit.bor(IN_ATTACK, IN_ATTACK2, IN_USE, IN_JUMP, IN_RELOAD)

hook.Add("StartCommand", "TBMG_VenusFlytrapBlockWeapons", function(ply, cmd)
    if not IsValid(ply) or not ply:Alive() or not ply:GetNWBool("TBMG_VenusTrapped", false) then return end
    local btns = cmd:GetButtons()
    local prev = ply.TBMG_VenusLastBtns or 0
    local newlyPressed = bit.band(btns, bit.bnot(prev))
    ply.TBMG_VenusLastBtns = btns

    if bit.band(newlyPressed, STRUGGLE_MASK) ~= 0 then
        local trap = ply:GetNWEntity("TBMG_VenusTrapEnt", NULL)
        if IsValid(trap) and trap.TriggerStruggleBump then
            trap:TriggerStruggleBump(ply)
        end
    end

    -- Block shooting/meleeing while swallowed so the victim can ONLY punch & kick to escape, never injure the plant!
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

hook.Add("PlayerSwitchWeapon", "TBMG_VenusFlytrapLockSwitch", function(ply)
    if IsValid(ply) and ply:GetNWBool("TBMG_VenusTrapped", false) then
        return true
    end
end)

hook.Add("KeyPress", "TBMG_VenusFlytrapStruggleKey", function(ply, key)
    if key ~= IN_USE and key ~= IN_JUMP then return end
    if not IsValid(ply) or not ply:Alive() or not ply:GetNWBool("TBMG_VenusTrapped", false) then return end
    local trap = ply:GetNWEntity("TBMG_VenusTrapEnt", NULL)
    if IsValid(trap) and trap.TriggerStruggleBump then
        trap:TriggerStruggleBump(ply)
    end
end)

local function ClearVenusTrappedPlayer(ply)
    if not IsValid(ply) or not ply:GetNWBool("TBMG_VenusTrapped", false) then return end
    local trap = ply:GetNWEntity("TBMG_VenusTrapEnt", NULL)
    if IsValid(trap) and trap.ReleaseVictim then
        trap:ReleaseVictim(false)
    else
        ply:SetNWBool("TBMG_VenusTrapped", false)
        ply:SetNWEntity("TBMG_VenusTrapEnt", NULL)
        ply:SetNoDraw(false)
        ply:SetNotSolid(false)
    end
end

hook.Add("PlayerDeath",        "TBMG_VenusFlytrapReleaseOnDeath",       ClearVenusTrappedPlayer)
hook.Add("PlayerSilentDeath",  "TBMG_VenusFlytrapReleaseOnSilentDeath", ClearVenusTrappedPlayer)
hook.Add("PlayerSpawn",        "TBMG_VenusFlytrapClearOnSpawn",         ClearVenusTrappedPlayer)
hook.Add("PlayerDisconnected", "TBMG_VenusFlytrapClearOnDisconnect",    ClearVenusTrappedPlayer)

function ENT:OnTakeDamage(dmginfo)
    if self.IsDead then return end
    -- Trapped victims inside the Venus Flytrap CANNOT injure it (only punch & kick to escape!)
    local att = dmginfo:GetAttacker()
    local inf = dmginfo:GetInflictor()
    if IsValid(self.TrappedEnt) and (att == self.TrappedEnt or inf == self.TrappedEnt) then
        return
    end
    if IsValid(att) and att:IsPlayer() and att:GetNWBool("TBMG_VenusTrapped", false) then
        return
    end

    local dmg = dmginfo:GetDamage()
    if dmg <= 0 then return end

    self:SetHealth(self:Health() - dmg)
    self:SetFlinchEnd(CurTime() + 0.26)

    local ed = EffectData()
    ed:SetOrigin(dmginfo:GetDamagePosition())
    ed:SetColor(1)
    util.Effect("BloodImpact", ed, true, true)

    if self:Health() <= 0 then
        self.IsDead = true
        self:SetTrapState(VSTATE_DEAD)
        self:SetStateStart(CurTime())
        self:SetSolid(SOLID_NONE)
        if IsValid(self.TrappedEnt) then
            self:ReleaseVictim(false)
        end
        if IsValid(self.Bullseye) then
            self.Bullseye:Remove()
            self.Bullseye = nil
        end
        self:EmitSound("npc/barnacle/barnacle_die1.wav", 94, 96, 1.0, CHAN_VOICE)
        timer.Simple(3.2, function() if IsValid(self) then self:Remove() end end)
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

function ENT:FindNearestPrey(maxRange)
    local pos = self:GetPos()
    local now = CurTime()
    local best, bestD2 = nil, maxRange * maxRange
    local eyeStart = Vector(pos.x, pos.y, pos.z + 96)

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
                            and not ent:GetNWBool("TBMG_VenusTrapped", false)
                            and not ent:GetNWBool("TBMG_FrogTrapped", false)
                            and not ent:GetNWBool("TBMG_HiddenInBush", false)
                            and not (BARNACLE_GIANT and BARNACLE_GIANT.IsPlayerTrappedAnywhere and BARNACLE_GIANT.IsPlayerTrappedAnywhere(ent))
                            and not (BARNACLE_GIANT and BARNACLE_GIANT.IsPlayerSwallowed(ent))
                            and not self:IsVictimSelfImmune(ent, now)
                    else
                        valid = ent:Health() > 0
                            and not ent.BG_BullseyeOwner
                            and not ent.TBMG_VenusCaptured
                            and not ent.TBMG_FrogCaptured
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

-- Find another nearby Venus Flytrap currently chewing a victim so we can patiently wait for the spit-out!
function ENT:FindTrappedPreyTrap(maxRange)
    local pos = self:GetPos()
    local bestTrap, bestVictim, bestD2 = nil, nil, maxRange * maxRange
    local ignorePly = TBMG_IgnorePlayers and TBMG_IgnorePlayers() or false

    for _, other in ipairs(ents.FindByClass("ent_tbmg_venus_flytrap")) do
        if IsValid(other) and other ~= self and not other.IsDead and other:GetTrapState() == VSTATE_CHOMPING then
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
    return bestTrap, bestVictim
end

-- Reliable nearest-point bite hitbox check (catches standing, crouching, or close-up targets without missing!)
function ENT:FindBiteVictimAt(centerPos, radius, now)
    local caught = nil
    local bestD2 = radius * radius
    local ignorePly = TBMG_IgnorePlayers and TBMG_IgnorePlayers() or false

    for _, ent in ipairs(ents.FindInSphere(centerPos, radius + 48)) do
        if IsValid(ent) and ent ~= self and ent ~= self.Bullseye then
            local okPly = ent:IsPlayer() and (not ignorePly) and ent:Alive()
                and not ent:GetNWBool("TBMG_VenusTrapped", false)
                and not ent:GetNWBool("TBMG_FrogTrapped", false)
                and not ent:GetNWBool("TBMG_EchidnaTrapped", false)
                and not ent:GetNWBool("TBMG_BigFurryTrapped", false)
                and not ent:GetNWBool("TBMG_FurryGrabbed", false)
                and not ent:GetNWBool("TBMG_FireBabaTrapped", false)
                and not ent:GetNWBool("TBMG_DekuTrapped", false)
                and not ent:GetNWBool("TBMG_GobblerGrabbed", false)
                and not ent:GetNWBool("TBMG_HiddenInBush", false)
                and not (BARNACLE_GIANT and BARNACLE_GIANT.IsPlayerSwallowed(ent))
                and not self:IsVictimSelfImmune(ent, now)
            local okNpc = (not ent:IsPlayer()) and TBMG_IsNPC(ent) and ent:Health() > 0
                and not ent.BG_BullseyeOwner
                and not ent.TBMG_VenusCaptured
                and not ent.TBMG_FrogCaptured
                and ent:GetClass() ~= "npc_barnacle"
                and ent:GetClass() ~= "npc_bullseye"
                and not (BARNACLE_GIANT and BARNACLE_GIANT.IsNPCSwallowed(ent))
                and not self:IsVictimSelfImmune(ent, now)

            if okPly or okNpc then
                local nearPt = ent:NearestPoint(centerPos)
                local d2 = nearPt:DistToSqr(centerPos)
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
        -- Global Eating OFF -> vicious 45-damage bite + knockback instead of eating!
        self:EmitSound("npc/barnacle/barnacle_crunch2.wav", 95, math.random(90, 102), 1.0, CHAN_WEAPON)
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
        end
        if TBMG_SendNotice then
            TBMG_SendNotice(caught, "[Venus Flytrap] CHOMP! The Venus Flytrap bit you for 45 damage!", "140,255,110", 2.6)
        end
        if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
            BARNACLE_GIANT.EmitCaption(self, "[Venus Flytrap bite sound]", 2.4, 1200, "140,255,110", "vft_bite", 0.5)
        end
        self.LastLungeEndTime = now
        self:SetJawOpen(0.0)
        self:SetTrapState(VSTATE_IDLE)
        self:SetStateStart(now)
        return true
    elseif IsValid(caught) and self:CaptureVictim(caught) then
        -- Now in VSTATE_CHOMPING!
        return true
    end
    return false
end

function ENT:ComputeTrackedStrikePos(prey, isAmbush)
    local rootPos = self:GetPos() + Vector(0, 0, 5)
    local aimPos  = prey:WorldSpaceCenter()
    if isAmbush then
        local vel = prey:GetVelocity()
        aimPos = aimPos + Vector(vel.x, vel.y, vel.z * 0.45) * 0.12
    end
    aimPos.z = math.Clamp(aimPos.z, rootPos.z + 22, rootPos.z + 115)
    -- Strictly clamp lunge strike within true physical vine neck length (MAX_NECK_REACH)!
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
    self:SetTrapState(VSTATE_COIL)
    self:SetStateStart(now)
    self:EmitSound("npc/barnacle/barnacle_bark1.wav", 90, isAmbush and 106 or 96, 1.0, CHAN_VOICE)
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

    local st      = self:GetTrapState()
    local elapsed = now - (self:GetStateStart() or now)

    if st == VSTATE_IDLE then
        -- 1. INSTANT AMBUSH CHECK: if a victim we were patiently waiting on just got spat out by ANOTHER flytrap, strike immediately!
        local wv = self.WatchingVictim
        if IsValid(wv) then
            local stillTrapped = (wv:IsPlayer() and wv:GetNWBool("TBMG_VenusTrapped", false)) or (TBMG_IsNPC(wv) and wv.TBMG_VenusCaptured)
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

        -- 2. Throttle sphere + LOS prey scan to ~6.5 Hz (or immediately when woken up by a neighbor's spit-out!)
        if now >= (self.NextPreyScan or 0) or not IsValid(self.CachedPrey) then
            self.NextPreyScan = now + 0.15
            self.CachedPrey, self.CachedPreyDist = self:FindNearestPrey(520)
        elseif IsValid(self.CachedPrey) then
            self.CachedPreyDist = self:GetPos():Distance(self.CachedPrey:GetPos())
            if self.CachedPreyDist > 540 then
                self.CachedPrey = NULL
            end
        end

        local prey, dist = self.CachedPrey, self.CachedPreyDist
        if IsValid(prey) then
            dt = 0.06
            local wantYaw = (prey:GetPos() - self:GetPos()):Angle().y
            self:SetAimYaw(math.ApproachAngle(self:GetAimYaw(), wantYaw, 13.0))

            -- Check if this prey was JUST spat out by ANOTHER Venus Flytrap -> instant ambush (within physical neck reach!)
            local justSpatByOther = (prey.TBMG_VenusLastSpitBy ~= self) and ((now - (prey.TBMG_VenusLastSpitTime or 0)) <= 1.8)
            if now >= (self.SpawnGraceUntil or 0) and justSpatByOther and dist <= (MAX_NECK_REACH + 25) and math.abs(prey:GetPos().z - self:GetPos().z) <= 135 then
                self.WatchingVictim = NULL
                self.WatchingTrap   = NULL
                self:StartLungeAt(prey, now, true)
                self:NextThink(now + 0.03)
                return true
            end

            -- Distance-scaled lunge cooldown: 9s when close -> 16s when farther away (shortens dynamically as target approaches!)
            local dynCooldown = self:GetDynamicLungeCooldown(dist)
            local timeSinceLunge = now - (self.LastLungeEndTime or 0)
            local readyFrac = math.Clamp(timeSinceLunge / dynCooldown, 0, 1)

            -- Keep teeth cleanly interlocked when resting/cooling down, parting slightly as ready to strike!
            local idleOpen = (readyFrac > 0.72) and Lerp(math.Clamp((dist - 115) / 260, 0, 1), 0.16, 0.06) or 0.0
            self:SetJawOpen(Lerp(dt * 8, self:GetJawOpen(), idleOpen))

            if now >= (self.SpawnGraceUntil or 0) and dist <= LUNGE_RANGE and math.abs(prey:GetPos().z - self:GetPos().z) <= 145 and timeSinceLunge >= dynCooldown then
                self.WatchingVictim = NULL
                self.WatchingTrap   = NULL
                self:StartLungeAt(prey, now, false)
                dt = 0.03
            end
        else
            -- 3. No free prey nearby -> check if another Venus Flytrap is currently chewing someone so we can patiently wait!
            local otherTrap, trappedVictim = self:FindTrappedPreyTrap(520)
            if IsValid(otherTrap) and IsValid(trappedVictim) then
                dt = 0.06
                self.WatchingTrap   = otherTrap
                self.WatchingVictim = trappedVictim
                -- Aim patiently right in front of the other flytrap's mouth where the victim will be spat out!
                local oYaw = math.rad(otherTrap:GetAimYaw() or 0)
                local watchPt = otherTrap:GetPos() + Vector(math.cos(oYaw), math.sin(oYaw), 0) * 65
                local wantYaw = (watchPt - self:GetPos()):Angle().y
                self:SetAimYaw(math.ApproachAngle(self:GetAimYaw(), wantYaw, 10.0))
                self:SetJawOpen(Lerp(dt * 6, self:GetJawOpen(), 0.16))
            else
                dt = 0.16
                self.WatchingTrap   = NULL
                self.WatchingVictim = NULL
                -- Closed interlocking zig-zag grin when completely idle!
                if self:GetJawOpen() > 0.005 then
                    self:SetJawOpen(Lerp(0.45, self:GetJawOpen(), 0.0))
                else
                    self:SetJawOpen(0.0)
                end
            end
        end

    elseif st == VSTATE_COIL then
        -- Coils back and opens jaws SUPER WIDE revealing the focused black throat & green back uvula!
        -- Track target through 90% of coil wind-up so walking closer or strafing never makes it overshoot!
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
        self:SetJawOpen(math.Clamp(elapsed / (coilDur * 0.72), 0.35, 1.0))
        if elapsed >= coilDur then
            self:SetTrapState(VSTATE_LUNGE)
            self:SetStateStart(now)
            self:EmitSound("npc/barnacle/barnacle_tongue_pull2.wav", 92, 102, 1.0, CHAN_AUTO)
        end

    elseif st == VSTATE_LUNGE then
        -- Sweeps jaws way out forward and slams shut — checks CONTINUOUSLY along the extended lunge path!
        dt = 0.025
        local lungeDur = 0.26
        local frac = math.Clamp(elapsed / lungeDur, 0, 1)
        self:SetJawOpen(Lerp(frac, 1.0, 0.02))

        local basePos   = self:GetPos()
        local yawRad    = math.rad(self:GetAimYaw())
        local fwd       = Vector(math.cos(yawRad), math.sin(yawRad), 0)
        local strikePos = self:GetStrikePos()
        local startPos  = basePos + fwd * 4 + Vector(0, 0, 92)
        local curHead   = LerpVector(frac, startPos, strikePos)

        -- Mid-sweep contact grab: if the lunging head passes through a close-up player/NPC, chomp immediately!
        if frac >= 0.18 then
            local midHit = self:FindBiteVictimAt(curHead, 74, now)
            if IsValid(midHit) and self:HandleBiteHit(midHit, now) then
                self:NextThink(now + 0.04)
                return true
            end
        end

        if elapsed >= lungeDur then
            -- Final snap check at BOTH the lunge endpoint AND the close-front bite zone directly in front of the plant!
            local caught = self:FindBiteVictimAt(strikePos, 96, now)
            if not IsValid(caught) then
                caught = self:FindBiteVictimAt(basePos + fwd * 68 + Vector(0, 0, 44), 88, now)
            end
            if not IsValid(caught) and IsValid(self.LungeTarget) then
                local lt = self.LungeTarget
                local ok = (lt:IsPlayer() and lt:Alive() and not lt:GetNWBool("TBMG_VenusTrapped", false)
                    and not (BARNACLE_GIANT and BARNACLE_GIANT.IsPlayerTrappedAnywhere and BARNACLE_GIANT.IsPlayerTrappedAnywhere(lt)))
                    or (TBMG_IsNPC(lt) and lt:Health() > 0 and not lt.TBMG_VenusCaptured)
                if ok and not self:IsVictimSelfImmune(lt, now) then
                    local nearStrike = lt:NearestPoint(strikePos):Distance(strikePos)
                    local nearBase   = lt:NearestPoint(basePos + fwd * 50 + Vector(0, 0, 48)):Distance(basePos + fwd * 50 + Vector(0, 0, 48))
                    if nearStrike <= 102 or nearBase <= 94 then
                        caught = lt
                    end
                end
            end

            if IsValid(caught) and self:HandleBiteHit(caught, now) then
                -- Successfully bit or captured!
            else
                self.AmbushLunge = false
                self:EmitSound("npc/barnacle/barnacle_crunch3.wav", 88, 108, 0.9, CHAN_WEAPON)
                self.LastLungeEndTime = now
                self:SetJawOpen(0.0)
                self:SetTrapState(VSTATE_IDLE)
                self:SetStateStart(now)
            end
        end

    elseif st == VSTATE_CHOMPING then
        local victim = self.TrappedEnt
        local alive = IsValid(victim) and ((victim:IsPlayer() and victim:Alive()) or (TBMG_IsNPC(victim) and victim:Health() > 0))
        if not alive then
            self:ReleaseVictim(false)
            self:NextThink(now + dt)
            return true
        end

        -- Keeps jaws mostly closed, chewing very lightly to keep the victim tightly contained!
        local chewWave = 0.5 - 0.5 * math.cos(now * 4.4)
        self:SetJawOpen(0.015 + chewWave * 0.085)
        victim:SetPos(self:GetHeadWorldPos() - Vector(0, 0, 30))

        -- NPCs automatically struggle & make visible bumps on the plant's head!
        if TBMG_IsNPC(victim) and now >= (self.NextStruggleAt or 0) + 0.35 then
            self:TriggerStruggleBump(nil)
        end

        -- Periodic chomp damage while held inside the closed jaws
        if now >= (self.NextChewDmg or 0) then
            self.NextChewDmg = now + 1.35
            self:EmitSound("npc/barnacle/barnacle_crunch2.wav", 86, math.random(92, 106), 0.9, CHAN_AUTO)
            local dmg = DamageInfo()
            dmg:SetDamage(victim:IsPlayer() and 6 or 18)
            dmg:SetDamageType(DMG_SLASH)
            dmg:SetAttacker(self)
            dmg:SetInflictor(self)
            victim:TakeDamageInfo(dmg)
        end

    elseif st == VSTATE_SPITOUT then
        self:SetJawOpen(Lerp(math.Clamp(elapsed / 0.55, 0, 1), 1.0, 0.0))
        if elapsed >= 0.55 then
            -- Immediately ready after spitting out — ZERO awkward hesitation if prey stays in range!
            self.LastLungeEndTime = now - COOLDOWN_FAR
            self:SetJawOpen(0.0)
            self:SetTrapState(VSTATE_IDLE)
            self:SetStateStart(now)
        end

    elseif st == VSTATE_DIZZY then
        -- Legacy state fallback: recover smoothly back to IDLE without dancing
        dt = 0.06
        self:SetJawOpen(0.0)
        if elapsed >= 0.6 then
            self.LastLungeEndTime = now
            self:SetTrapState(VSTATE_IDLE)
            self:SetStateStart(now)
        end
    end

    self:NextThink(now + dt)
    return true
end
