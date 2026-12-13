AddCSLuaFile("cl_init.lua")
AddCSLuaFile("cl_model.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- Fur detail texture used by the client-side model (cl_model.lua)
resource.AddSingleFile("materials/tbmg/angel_fur.png")

-- ============================================================================
-- ANGEL — Friendly Blue Wolf Companion & MCPD K-9 Partner (`ent_tbmg_angel`)
--   • Organic, non-robotic companion AI (50 Hz physics-smoothed momentum,
--     natural side-flank follow positioning, smooth turn banking, curiosity
--     head tilts, & live LookTarget tracking!)
--   • Walks upright on 2 legs normally; drops smoothly onto all fours to
--     gallop fast when catching up, fetching props/grenades, or hunting!
--   • Auto-teleports to owner cleanly if left behind / lost out of sight.
--   • Hunger system (respects Global Eating; NEVER eats owner on MCPD duty!).
--   • MCPD K-9 Duty Mode: wears sculpted MCPD vest + thigh holster, hunts
--     & swallows wanted suspects (90% win + +$200 bonus), then trots back
--     asking "Did I do a good job?"
--   • Real c_hands Head Rubs Event: looking at Angel's head & pressing [E]
--     automatically stows your held weapon, snaps to `headrubs` (real first-
--     person c_hands head-rubbing), pets Angel, and swaps back afterward!
--   • Play Catch & Live Grenade Trick!
-- ============================================================================

local FOOD_PROP_KEYWORDS = {
    "watermelon", "melon", "hotdog", "burger", "pizza", "bread",
    "apple", "orange", "banana", "takeout", "food", "popcan",
    "soda", "milk", "meat", "steak", "fish", "cheese", "pie", "cake",
}

local function AngelCvarOn(name, defaultOn)
    local cv = GetConVar(name)
    if not cv then return defaultOn == true end
    return cv:GetBool()
end

-- Live Threat Tracker: whenever ANY NPC shoots/damages a player or MCPD officer (or an on-duty officer shoots a suspect),
-- flag that hostile immediately so K-9 Angel sprints in to help!
hook.Add("EntityTakeDamage", "TBMG_Angel_TrackThreats", function(target, dmginfo)
    if not IsValid(target) or not dmginfo or dmginfo:GetDamage() <= 0 then return end
    local attacker = dmginfo:GetAttacker()
    if not IsValid(attacker) then return end

    local now = CurTime()
    -- Case 1: Hostile NPC damaged a player or MCPD officer -> immediate K-9 target!
    if attacker:IsNPC() and attacker:Health() > 0
        and not attacker.IsMCPDUnit and not attacker.IsMCPDMilitary and not attacker.MCPD_IsPrisonGuard
        and not attacker.IsEMSParamedic and not attacker.IsFirefighter and not attacker.IsCoronerOfficer and not attacker.IsDetective
        and not attacker.IsAngelWolf
    then
        if target:IsPlayer() or target.IsMCPDUnit or target:GetClass() == "npc_metropolice" then
            attacker._AngelThreatUntil  = now + 22.0
            attacker._AngelThreatVictim = target
        end
    end

    -- Case 2: On-duty player damaged a wanted/hostile NPC -> K-9 Angel assists immediately!
    if attacker:IsPlayer() and attacker:GetNWBool("MCPD_PlayerOnDuty", false)
        and target:IsNPC() and target:Health() > 0
        and not target.IsMCPDUnit and not target.IsMCPDMilitary and not target.MCPD_IsPrisonGuard
        and not target.IsEMSParamedic and not target.IsFirefighter and not target.IsCoronerOfficer and not target.IsDetective
    then
        local isBad = (target:GetNWInt("MCPD_WantedStars", 0) >= 1)
            or target.IsTBMGCriminal or target.IsTBMGRPGGang or target.MCPD_LethalForceAuthorized
            or target.MCPD_RandomWantedSpawn or target.IsFleeingChaseSuspect or target.MCPD_HostileTrapCriminal
        if isBad then
            target._AngelThreatUntil  = now + 18.0
            target._AngelThreatVictim = attacker
        end
    end
end)

local function IsFoodProp(ent)
    if not IsValid(ent) then return false end
    local cls = string.lower(ent:GetClass() or "")
    if string.find(cls, "hotdog", 1, true) or string.find(cls, "food", 1, true) then
        return true
    end
    local mdl = string.lower(ent:GetModel() or "")
    for _, kw in ipairs(FOOD_PROP_KEYWORDS) do
        if string.find(mdl, kw, 1, true) then return true end
    end
    return false
end

local function IsWantedCriminalTarget(ent, ownerPly)
    if not IsValid(ent) or ent:IsPlayer() then return false end
    if not (ent:IsNPC() or ent.IsTBMGHostile or ent.IsCivilianGobbler) then return false end
    if ent:Health() <= 0 or ent.IsDead then return false end
    if ent.BG_Swallowed or ent.AngelSwallowed then return false end
    if ent.IsMCPDUnit or ent.IsMCPDMilitary or ent.MCPD_IsPrisonGuard or ent.IsMCPDOfficer or ent.IsMCPDPolice then return false end
    if ent.IsEMSParamedic or ent.IsFirefighter or ent.IsCoronerOfficer or ent.IsDetective or ent.IsMCPDMedic or ent.IsMCPDCoroner then return false end
    if ent.IsAngelWolf or ent:GetClass() == "ent_tbmg_angel" or ent:GetClass() == "ent_tbmg_angel_police" then return false end
    if ent.MCPD_GoodSamaritan then return false end
    if ent:GetClass() == "npc_metropolice" or ent:GetClass() == "npc_bullseye" then return false end

    local nwStars = ent:GetNWInt("MCPD_WantedStars", 0) or 0
    if nwStars >= 1
        or (ent._AngelThreatUntil and ent._AngelThreatUntil > CurTime())
        or ent.IsTBMGCriminal
        or ent.IsTBMGRPGGang
        or ent.MCPD_RandomWantedSpawn
        or ent.IsFleeingChaseSuspect
        or ent.MCPD_LethalForceAuthorized
        or ent.MCPD_HostileTrapCriminal
        or ent.MCPD_HostileReport
        or ent.IsTBMGHostile
        or ent.IsCivilianGobbler
    then
        return true
    end
    if IsValid(ownerPly) and ent:IsNPC() then
        if (ent.GetEnemy and ent:GetEnemy() == ownerPly) or (ent.Disposition and ent:Disposition(ownerPly) == D_HT) then
            return true
        end
    end
    return false
end

function ENT:IsEatingAbilityEnabled()
    return AngelCvarOn("tbmg_angel_can_eat_player", false)
end

function ENT:IsHungerSystemActive()
    -- Hunger is linked directly to Angel's eat-player ability: if he can't eat, his hunger system doesn't exist!
    return self:IsEatingAbilityEnabled() and AngelCvarOn("tbmg_angel_hunger", false)
end

function ENT:Initialize()
    self.MaxHP              = 450
    self.IsDead             = false
    self.IsGiantBarnacle    = true
    self.IsTBMGFurry        = true
    self.IsAngelWolf        = true
    self.IsTBMGCivilian     = false
    self.PrintName          = "Angel"

    self.SwallowedLarge     = {}
    self.SwallowedHeadcrabs = {}
    self.Stomach            = nil
    self.WalkYaw            = self:GetAngles().y
    self.CurSpeed           = 0
    self.CurVel             = Vector(0, 0, 0)
    self.FlankSide          = (math.random() < 0.5) and 1 or -1
    self.NextFlankFlipAt    = CurTime() + math.Rand(10, 22)
    self.NextTiltAt         = CurTime() + math.Rand(3.5, 7.5)
    self.GoalTilt           = 0
    self.LastThinkAt        = CurTime()
    self.LastOwnerSeenAt    = CurTime()
    self.NextStarveWarnAt   = 0
    self.NextStarveAttackAt = 0
    self.NextBarkAt         = CurTime() + 1.0
    self.NextFetchScanAt    = CurTime() + 0.5
    self.NextSuspectScanAt  = CurTime() + 0.5
    self.FetchTarget        = NULL
    self.HeldProp           = NULL
    self.HeldPropOrigColl   = nil
    self.HeldGrenade        = NULL
    self.ActiveSuspect      = NULL
    self.DigestingSuspect   = nil
    self.DropCooldown       = {}
    self.SwallowEventKey    = nil
    self.JoinDecision       = nil
    self.JoinStartedAt      = 0
    self.VoluntaryStomach   = NULL
    self.VoluntaryPredator  = NULL
    self.GaveLonelyPat      = false
    self.NextComfortPatAt   = 0
    self.CaughtBy           = nil   -- creature that has hold of him
    self.PreyImmuneUntil    = 0
    self.FleeUntil          = 0
    self.FallVel            = nil   -- set while he is in the air
    self.GroundFilter       = function(e)
        -- What he can stand on: the world and props, never people or what he carries
        return e ~= self and not e:IsPlayer() and not e:IsNPC() and not e:IsWeapon()
            and not e.IsAngelWolf and e ~= self.HeldProp and e ~= self.HeldGrenade
    end

    self:SetModel("models/hunter/blocks/cube05x05x05.mdl")
    self:SetNoDraw(false)
    self:DrawShadow(false)
    self:PhysicsInitBox(Vector(-14, -14, 0), Vector(14, 14, 82))
    self:SetSolid(SOLID_BBOX)
    self:SetMoveType(MOVETYPE_NONE)
    self:SetCollisionBounds(Vector(-14, -14, 0), Vector(14, 14, 82))
    self:SetCollisionGroup(COLLISION_GROUP_NPC)
    self:SetUseType(SIMPLE_USE)

    local phys = self:GetPhysicsObject()
    if IsValid(phys) then
        phys:EnableMotion(false)
        phys:Sleep()
    end

    self:SetMaxHealth(self.MaxHP)
    self:SetHealth(self.MaxHP)

    self:SetMoveSpeed(0)
    self:SetHunger(0)
    self:SetBellyFullness(0)
    self:SetPatUntil(0)
    self:SetHappyUntil(CurTime() + 2.5)
    self:SetHopStart(0)
    self:SetStruggleUntil(0)
    self:SetTurnRate(0)
    self:SetHeadTilt(0)
    self:SetPattingOwnerUntil(0)
    self:SetIsQuadruped(false)
    self:SetMCPDMode(self.IsPoliceAngelVariant == true)
    self:SetIsSitting(false)
    self:SetIsFollowing(false) -- Waits on initial spawn until player presses [E] on Angel to follow!
    self:SetIsPoliceVariant(self.IsPoliceAngelVariant == true)
    self:SetHoldingGrenade(false)
    self:SetHoldingProp(false)
    self:SetAskingGoodJob(false)
    self:SetLookTarget(NULL)
    self:SetHeldPropModel("")
    self:SetCustomCollisionCheck(true)

    local tr = util.TraceLine({
        start  = self:GetPos() + Vector(0, 0, 48),
        endpos = self:GetPos() - Vector(0, 0, 260),
        filter = { self },
        mask   = MASK_NPCSOLID_BRUSHONLY,
    })
    if tr.Hit and not tr.StartSolid then
        self:SetPos(tr.HitPos)
    end

    timer.Simple(0.08, function()
        if not IsValid(self) then return end
        local creator = self.GetCreator and self:GetCreator() or NULL
        if IsValid(creator) and creator:IsPlayer() then
            self:SetOwnerPlayer(creator)
        elseif not IsValid(self:GetOwnerPlayer()) then
            local nearest, bestD2 = nil, 2400 * 2400
            for _, ply in ipairs(player.GetAll()) do
                if IsValid(ply) and ply:Alive() then
                    local d2 = ply:GetPos():DistToSqr(self:GetPos())
                    if d2 < bestD2 then bestD2 = d2; nearest = ply end
                end
            end
            if IsValid(nearest) then self:SetOwnerPlayer(nearest) end
        end
        local own = self:GetOwnerPlayer()
        if IsValid(own) then
            self:SetLookTarget(own)
            if self:GetIsPoliceVariant() then
                self:NotifyOwner(own, "[Angel K-9] *stands ready in MCPD gear!* Press [E] on me to have me follow you on patrol, or aim at my head & press [E] for Head Rubs!")
            else
                self:NotifyOwner(own, "[Angel] *wags tail happily* Hi! Press [E] on me to make me follow you, or aim at my head & press [E] for Head Rubs!")
            end
        end
    end)
end

-- ============================================================================
-- CAUGHT BY A CREATURE: punch like mad, burst out, run for it
-- ============================================================================
local PUNCH_GAP   = 0.09 -- other NPCs manage a punch every 0.35s or so
local PUNCHES_OUT = 14

-- Creatures handle what they catch like an NPC; these are the NPC calls they make
function ENT:GetActiveWeapon() return NULL end
function ENT:ClearSchedule() end
function ENT:SetNPCState() end
function ENT:StopMoving() end

function ENT:TickCaptured(now)
    local holder, canBreak = TBMG_FindHolder(self)
    if not IsValid(holder) then
        if self.CaughtBy ~= nil then self:FinishEscape(now) end
        return false
    end

    if self.CaughtBy ~= holder then
        self.CaughtBy    = holder
        self.CaughtAt    = now
        self.Punches     = 0
        self.NextPunchAt = now + 0.2
        self.CurSpeed    = 0
        self.FallVel     = nil
        self.FleeUntil   = 0
        self:SetMoveSpeed(0)
        self:SetTurnRate(0)
        self:SetIsQuadruped(false)
        self:SetIsSitting(false)
        self:SetAskingGoodJob(false)
        self:DropHeldObject(false)
        local own = self:GetOwnerPlayer()
        if IsValid(own) then self:NotifyOwner(own, "[Angel] HEY!! Let go of me!") end
    end

    if now >= self.NextPunchAt then
        self.NextPunchAt = now + PUNCH_GAP
        self.Punches     = self.Punches + 1
        self:SetStruggleUntil(now + 0.2)
        self:EmitSound("physics/body/body_medium_impact_soft" .. math.random(1, 7) .. ".wav", 82, math.random(125, 150), 0.8, CHAN_AUTO)
        if holder.TriggerStruggleBump then
            holder.NextStruggleAt = 0
            holder:TriggerStruggleBump(nil)
        elseif holder.OnVictimPunch then
            holder:OnVictimPunch()
        end
    end

    -- The time limit frees him if a creature never finishes reeling him in
    if (canBreak and self.Punches >= PUNCHES_OUT) or now - self.CaughtAt > 6 then
        if BARNACLE_GIANT and BARNACLE_GIANT.IsNPCSwallowed(self) then
            BARNACLE_GIANT.ReleaseNPCVictim(self, false)
        elseif holder.ReleaseVictim then
            holder:ReleaseVictim(true)
        end
        self:FinishEscape(now)
    end
    return true
end

function ENT:FinishEscape(now)
    local holder = self.CaughtBy
    self.CaughtBy        = nil
    self.PreyImmuneUntil = now + 6 -- time to get away
    self.BG_ImmuneUntil  = now + 6
    self:SetNoDraw(false)
    self:DrawShadow(false)
    self:SetNotSolid(false)
    self:SetMoveType(MOVETYPE_NONE)
    self:SetStruggleUntil(0)

    local away = IsValid(holder) and (self:GetPos() - holder:GetPos()) or self:GetForward()
    away.z = 0
    if away:LengthSqr() < 1 then away = self:GetForward() end
    away:Normalize()

    -- Leap clear, then sprint off
    self.FleeDir   = away
    self.FleeUntil = now + 2.5
    self.WalkYaw   = away:Angle().y
    self.FallVel   = away * 240 + Vector(0, 0, 260)
    self:SetAngles(Angle(0, self.WalkYaw, 0))
    self:SetHopStart(now)
    self:EmitAngelBark(150, 175, 0.6)
    local own = self:GetOwnerPlayer()
    if IsValid(own) then self:NotifyOwner(own, "[Angel] *bursts out* Ha! Too slow!") end
end

-- ============================================================================
-- GRAVITY: he is moved by script, so he has to be made to fall like an NPC
-- ============================================================================
local STEP_DOWN = 20 -- gaps up to this are just a step, not a fall

function ENT:GroundUnder(pos, depth)
    local data = {
        start  = pos + Vector(0, 0, 8),
        endpos = pos - Vector(0, 0, depth),
        mins   = Vector(-10, -10, 0),
        maxs   = Vector(10, 10, 4),
        filter = self.GroundFilter,
        mask   = MASK_NPCSOLID,
    }
    local tr = util.TraceHull(data)
    -- Brushing a wall or prop must not hold him up, so look straight down instead
    if tr.StartSolid then tr = util.TraceLine(data) end
    return tr
end

-- Returns true while he is airborne
function ENT:TickGravity(dt)
    -- Stomach floors are placed by script, not solid ground
    if IsValid(self.VoluntaryStomach) then
        self.FallVel = nil
        return false
    end

    local pos = self:GetPos()
    if not self.FallVel then
        local tr = self:GroundUnder(pos, STEP_DOWN)
        if tr.Hit then
            if not tr.StartSolid and tr.HitPos.z < pos.z - 0.5 then
                self:SetPos(Vector(pos.x, pos.y, math.max(tr.HitPos.z, pos.z - 220 * dt)))
            end
            return false
        end
        self.FallVel = Vector(0, 0, 0)
    end

    local vel = self.FallVel
    vel.z = math.max(vel.z + physenv.GetGravity().z * dt, -3000)
    local nextPos = pos + vel * dt

    if vel.x ~= 0 or vel.y ~= 0 then
        local side = util.TraceHull({
            start  = pos + Vector(0, 0, 22),
            endpos = Vector(nextPos.x, nextPos.y, pos.z + 22),
            mins   = Vector(-14, -14, 0),
            maxs   = Vector(14, 14, 46),
            filter = self.GroundFilter,
            mask   = MASK_NPCSOLID,
        })
        if side.Hit then
            nextPos.x, nextPos.y = pos.x, pos.y
            vel.x, vel.y = 0, 0
        end
    end

    if vel.z <= 0 then
        local tr = self:GroundUnder(Vector(nextPos.x, nextPos.y, pos.z), pos.z - nextPos.z)
        if tr.Hit then
            self.FallVel = nil
            self:SetPos(Vector(nextPos.x, nextPos.y, tr.StartSolid and pos.z or tr.HitPos.z))
            return false
        end
    else
        local roof = util.TraceLine({
            start  = pos + Vector(0, 0, 82),
            endpos = nextPos + Vector(0, 0, 82),
            filter = self.GroundFilter,
            mask   = MASK_NPCSOLID,
        })
        if roof.Hit then
            vel.z = 0
            nextPos.z = pos.z
        end
    end

    self:SetPos(nextPos)
    return true
end

local function AngelPickedUp(ply, ent)
    if IsValid(ent) and ent.IsAngelWolf then ent.HeldByGun = ply end
end

local function AngelDropped(ply, ent)
    if not IsValid(ent) or not ent.IsAngelWolf then return end
    ent.HeldByGun = nil
    ent.FallVel   = nil
    ent.CurSpeed  = 0
    ent.WalkYaw   = ent:GetAngles().y
    ent:SetAngles(Angle(0, ent.WalkYaw, 0))
    local phys = ent:GetPhysicsObject()
    if IsValid(phys) then
        phys:EnableMotion(false)
        phys:Sleep()
    end
end

hook.Add("OnPhysgunPickup", "TBMG_Angel_PickedUp", AngelPickedUp)
hook.Add("GravGunOnPickedUp", "TBMG_Angel_PickedUp", AngelPickedUp)
hook.Add("PhysgunDrop", "TBMG_Angel_Dropped", AngelDropped)
hook.Add("GravGunOnDropped", "TBMG_Angel_Dropped", AngelDropped)

-- ============================================================================
-- STOMACH CHAMBER INTERFACE (for starving eat-player & Global Eating support)
-- ============================================================================

function ENT:CreateStomachChamber()
    if IsValid(self.Stomach) then return self.Stomach end
    local stomach = ents.Create("ent_angel_stomach")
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

--- Inspects whether a player is currently inside ANY stomach chamber (and who ate them!)
function ENT:GetOwnerSwallowInfo(ply)
    if not IsValid(ply) or not ply:IsPlayer() then return false, nil, nil end
    local swState = BARNACLE_GIANT and BARNACLE_GIANT.GetSwallowState and BARNACLE_GIANT.GetSwallowState(ply) or nil
    if swState and (swState.phase == "eaten" or swState.phase == "grabbed") then
        local pred = IsValid(swState.barnacle) and swState.barnacle or nil
        local stom = IsValid(swState.stomach) and swState.stomach or nil
        return true, pred, stom, swState
    end
    if ply:GetNWBool("BG_Swallowed", false) then
        local stom = ply:GetNWEntity("BG_ActiveStomach", NULL)
        local pred = (IsValid(stom) and stom.GetOwnerBarnacle) and stom:GetOwnerBarnacle() or nil
        return true, IsValid(pred) and pred or nil, IsValid(stom) and stom or nil, nil
    end
    return false, nil, nil, nil
end

--- Compute a safe side-by-side floor position BESIDE the player inside another creature's stomach
--- so Angel NEVER spawns overlapping / stuck inside the player!
function ENT:ComputeSafeStomachSidePos(stom, owner)
    if not IsValid(stom) then return self:GetPos() end
    local stomPos = stom:GetPos()
    local floorZ  = stomPos.z + (stom.GetExploreFloorZ and stom:GetExploreFloorZ() or 6)
    local maxR    = 58

    if not IsValid(owner) then
        return Vector(stomPos.x + 36, stomPos.y, floorZ)
    end

    local ownPos = owner:GetPos()
    -- Try offsets 56u away from player, preferring directions pointing back toward the open center of the stomach!
    local toCenter = Vector(stomPos.x - ownPos.x, stomPos.y - ownPos.y, 0)
    local baseDir
    if toCenter:LengthSqr() > 25 then
        baseDir = toCenter:GetNormalized()
    else
        local r = Angle(0, owner:EyeAngles().y, 0):Right()
        r.z = 0
        baseDir = (r:LengthSqr() > 0.01) and r:GetNormalized() or Vector(1, 0, 0)
    end

    local bestPos, bestScore = nil, -999999
    for _, angOff in ipairs({ 0, 45, -45, 90, -90, 135, -135, 180 }) do
        local dir  = Angle(0, baseDir:Angle().y + angOff, 0):Forward()
        local cand = Vector(ownPos.x + dir.x * 56, ownPos.y + dir.y * 56, floorZ)
        local rel  = Vector(cand.x - stomPos.x, cand.y - stomPos.y, 0)
        if rel:Length() > maxR then
            rel  = rel:GetNormalized() * maxR
            cand = Vector(stomPos.x + rel.x, stomPos.y + rel.y, floorZ)
        end
        local sep = Vector(cand.x - ownPos.x, cand.y - ownPos.y, 0):Length()
        local score = sep * 2.0 - rel:Length() * 0.35
        if score > bestScore then
            bestScore = score
            bestPos   = cand
        end
    end
    return bestPos or Vector(stomPos.x + 42, stomPos.y, floorZ)
end

function ENT:ExitVoluntaryStomach(owner)
    if not IsValid(self.VoluntaryStomach) and not IsValid(self:GetNWEntity("BG_ActiveStomach", NULL)) then return end
    local pred = self.VoluntaryPredator
    self.VoluntaryStomach  = NULL
    self.VoluntaryPredator = NULL
    self.GaveLonelyPat     = false
    self:SetPattingOwnerUntil(0)
    self:SetNWEntity("BG_ActiveStomach", NULL)
    self:SetCollisionGroup(COLLISION_GROUP_NPC)

    if IsValid(owner) and owner:Alive() and not self:GetOwnerSwallowInfo(owner) then
        self:TeleportToOwner(owner)
        self:SetHappyUntil(CurTime() + 6.0)
        self:NotifyOwner(owner, "[Angel] *hops out happily* Yay!! We made it out together!!")
    elseif IsValid(pred) and pred.GetSpitOutTransform then
        local outPos = pred:GetSpitOutTransform()
        self:SetPos(outPos)
        self:SetHopStart(CurTime())
    end
end

function ENT:PruneSwallowedLists()
    for ent, _ in pairs(self.SwallowedLarge) do
        local ok = IsValid(ent) and ((ent:IsPlayer() and ent:Alive()) or (ent:IsNPC() and ent:Health() > 0))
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
    local large = self:GetCapacityCounts()
    return large < 2
end

function ENT:UpdateBellyFullness()
    local large = self:GetCapacityCounts()
    local digestBonus = self.DigestingSuspect and 1.05 or 0
    self:SetBellyFullness(math.Clamp(large * 0.95 + digestBonus, 0, 1.35))
end

function ENT:RegisterSwallowedVictim(ent)
    if not IsValid(ent) then return end
    self.SwallowedLarge[ent] = true
    self:UpdateBellyFullness()
end

function ENT:UnregisterSwallowedVictim(ent)
    self.SwallowedLarge[ent] = nil
    self.SwallowedHeadcrabs[ent] = nil
    self:UpdateBellyFullness()
end

function ENT:GetAllSwallowed()
    self:PruneSwallowedLists()
    local out = {}
    for ent, _ in pairs(self.SwallowedLarge) do out[#out + 1] = ent end
    return out
end

function ENT:GetSpitOutTransform()
    local fwd = Angle(0, self.WalkYaw or 0, 0):Forward()
    local exitPos = self:GetPos() + fwd * 72 + Vector(0, 0, 16)
    local tr = util.TraceHull({
        start  = self:GetPos() + Vector(0, 0, 34),
        endpos = exitPos,
        mins   = Vector(-16, -16, 0),
        maxs   = Vector(16, 16, 72),
        filter = { self },
        mask   = MASK_PLAYERSOLID,
    })
    if tr.Hit then exitPos = tr.HitPos - fwd * 14 end
    return exitPos, fwd * 250 + Vector(0, 0, 145)
end

function ENT:OnVictimPunch()
    self:SetStruggleUntil(CurTime() + 0.45)
    self:EmitSound("npc/dog/dog_pneumatic2.wav", 78, math.random(128, 148), 0.7, CHAN_VOICE)
end

function ENT:OnVictimEscaped()
    self.NextStarveAttackAt = CurTime() + 8.0
    if self:IsHungerSystemActive() then
        self:SetHunger(math.max(0, self:GetHunger() - 35))
    else
        self:SetHunger(0)
    end
    self:SetHopStart(CurTime())
    local own = self:GetOwnerPlayer()
    if IsValid(own) then
        self:NotifyOwner(own, "[Angel] *whines softly* Sorry!! Hope I didn't startle you...")
    end
end

-- ============================================================================
-- HELPER ACTIONS (Voice, Feed, Teleport, & Auto-Swap c_hands `headrubs`!)
-- ============================================================================

function ENT:NotifyOwner(ply, msg)
    if not IsValid(ply) or not ply:IsPlayer() then return end
    ply:ChatPrint(msg)
end

function ENT:EmitAngelBark(pitchMin, pitchMax, vol)
    local now = CurTime()
    if now < (self.NextBarkAt or 0) then return end
    self.NextBarkAt = now + 0.65
    self:EmitSound("npc/antlion_grub/squashed.wav", 68, math.random(pitchMin or 145, pitchMax or 175), 0.25, CHAN_AUTO)
    self:EmitSound("npc/fast_zombie/fz_alert_far1.wav", 74, math.random(168, 195), vol or 0.42, CHAN_VOICE)
end

function ENT:FeedAngel(amount, feederPly)
    local hungerOn = self:IsHungerSystemActive()
    local newH = 0
    if hungerOn then
        local oldH = self:GetHunger()
        newH = math.Clamp(oldH - (amount or 45), 0, 100)
        self:SetHunger(newH)
    else
        self:SetHunger(0)
    end
    self:SetHappyUntil(CurTime() + 6.5)
    self:SetHopStart(CurTime())
    self:SetHealth(math.min(self.MaxHP, self:Health() + 45))
    self:EmitSound("npc/barnacle/barnacle_crunch2.wav", 80, math.random(112, 132), 0.85, CHAN_AUTO)
    if IsValid(feederPly) then
        if hungerOn then
            self:NotifyOwner(feederPly, string.format("[Angel] *nom nom!* Thank you!! (Hunger: %d%%)", math.floor(newH)))
        else
            self:NotifyOwner(feederPly, "[Angel] *nom nom!* Thank you for the treat!!")
        end
    end
end

function ENT:ToggleFollow(ply)
    if not IsValid(ply) or not ply:IsPlayer() then return end
    self:SetOwnerPlayer(ply)
    local nextFollow = not self:GetIsFollowing()
    self:SetIsFollowing(nextFollow)
    if nextFollow then
        self:SetIsSitting(false)
        self:SetHappyUntil(CurTime() + 4.0)
        self:SetHopStart(CurTime())
        self:SetLookTarget(ply)
        self.LastOwnerSeenAt = CurTime()
        self:EmitSound("garrysmod/balloon_pop_cute.wav", 68, 126, 0.4, CHAN_AUTO)
        if self:GetIsPoliceVariant() or self:GetMCPDMode() then
            self:NotifyOwner(ply, "[Angel K-9] *perks ears up!* Right behind you, Officer! Following you on patrol!")
        else
            self:NotifyOwner(ply, "[Angel] *wags tail happily!* Yay! I'll follow you!")
        end
    else
        self:SetIsQuadruped(false)
        self:SetHappyUntil(CurTime() + 2.0)
        self:NotifyOwner(ply, "[Angel] Okay! I'll wait right here — press [E] on me anytime to follow again!")
    end
end

function ENT:RequestEatOwner(ply)
    if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return end
    local eatSettingOn = self:IsEatingAbilityEnabled()
    local globalEatOn  = BARNACLE_GIANT and BARNACLE_GIANT.IsPlayerEatingEnabled and BARNACLE_GIANT.IsPlayerEatingEnabled()

    -- Gate strictly behind context-menu setting (deliberately do NOT say which section inside the context menu!)
    if (not eatSettingOn) or (not globalEatOn) then
        ply:EmitSound("buttons/button10.wav", 74, 92)
        local errMsg = "[Error] You do not have the ability for Angel to eat you enabled! To turn this setting on, go into the context menu and turn it on."
        if MCPD_POLICE and MCPD_POLICE.SendRedChat then
            MCPD_POLICE.SendRedChat(ply, errMsg)
        else
            ply:ChatPrint(errMsg)
        end
        return
    end

    if ply:InVehicle() or ply:GetMoveType() == MOVETYPE_NOCLIP then
        self:NotifyOwner(ply, "[Angel] Step out of your vehicle / noclip first!")
        return
    end
    if BARNACLE_GIANT and BARNACLE_GIANT.IsPlayerSwallowed and BARNACLE_GIANT.IsPlayerSwallowed(ply) then
        return
    end
    if not self:HasCapacityFor(ply) then
        self:NotifyOwner(ply, "[Angel] *pat pat* My belly is already full right now!")
        return
    end

    self:SetOwnerPlayer(ply)
    local sw = BARNACLE_GIANT.BeginGrab(ply, self)
    if sw then
        local stomach  = self:CreateStomachChamber()
        local largeCnt = self:GetCapacityCounts()
        self:EmitSound("npc/barnacle/barnacle_gulp1.wav", 92, math.random(96, 108), 0.95, CHAN_VOICE)
        if self:IsHungerSystemActive() then self:SetHunger(15) end
        self:SetHappyUntil(CurTime() + 5.0)
        if TBMG_SendGuide then
            TBMG_SendGuide(ply, "[Angel] You asked Angel to swallow you! Punch with Fists anytime to hop back out.")
        end
        BARNACLE_GIANT.EnterEatenState(ply, self, stomach, largeCnt)
    end
end

function ENT:TeleportToOwner(ply)
    ply = IsValid(ply) and ply or self:GetOwnerPlayer()
    if not IsValid(ply) or not ply:Alive() then return false end

    -- NEVER teleport inside ANY stomach! (Especially NEVER inside Angel's own stomach!)
    local isSw, pred, stom = self:GetOwnerSwallowInfo(ply)
    if isSw then
        if pred == self or (IsValid(stom) and stom == self.Stomach) then
            self:NotifyOwner(ply, "[Angel] *muffled voice from outside* Silly, you're inside MY stomach! Punch with Fists to get back out!")
        end
        return false
    end

    local basePos = ply:GetPos()
    local yaw     = ply:EyeAngles().y
    local offsets = {
        Angle(0, yaw + 90, 0):Forward() * 88,
        Angle(0, yaw - 90, 0):Forward() * 88,
        Angle(0, yaw + 180, 0):Forward() * 96,
        Angle(0, yaw, 0):Forward() * 96,
    }
    local chosen = nil
    for _, off in ipairs(offsets) do
        local cand = basePos + off
        local trG = util.TraceLine({
            start  = cand + Vector(0, 0, 64),
            endpos = cand - Vector(0, 0, 180),
            filter = { self, ply },
            mask   = MASK_NPCSOLID_BRUSHONLY,
        })
        if trG.Hit and not trG.StartSolid then
            local hull = util.TraceHull({
                start  = trG.HitPos + Vector(0, 0, 4),
                endpos = trG.HitPos + Vector(0, 0, 6),
                mins   = Vector(-16, -16, 0),
                maxs   = Vector(16, 16, 68),
                filter = { self, ply },
                mask   = MASK_NPCSOLID_BRUSHONLY,
            })
            if not hull.Hit then
                chosen = trG.HitPos
                break
            end
        end
    end
    if not chosen then chosen = basePos + Vector(0, 0, 4) end

    self:SetPos(chosen)
    self.CurSpeed = 0
    self.CurVel   = Vector(0, 0, 0)
    self:SetMoveSpeed(0)
    self:SetIsSitting(false)
    self:SetHappyUntil(CurTime() + 3.0)
    self:SetHopStart(CurTime())
    self.LastOwnerSeenAt = CurTime()
    self:EmitSound("ambient/machines/teleport1.wav", 68, 138, 0.45, CHAN_AUTO)
    return true
end

function ENT:StartHeadPat(ply)
    if not IsValid(ply) or not ply:IsPlayer() then return end
    local now = CurTime()
    if now < self:GetPatUntil() then return end

    local dur = 2.45
    self:SetPatUntil(now + dur)
    self:SetHappyUntil(now + 8.0)
    self:SetHopStart(now)
    local hungerOn = self:IsHungerSystemActive()
    if hungerOn then
        self:SetHunger(math.max(0, self:GetHunger() - 22))
    else
        self:SetHunger(0)
    end
    self:SetLookTarget(ply)

    local wasAsking = self:GetAskingGoodJob()
    self:SetAskingGoodJob(false)

    -- Gently face the player for head rubs
    local toPly = ply:GetPos() - self:GetPos()
    toPly.z = 0
    if toPly:LengthSqr() > 4 then
        self.WalkYaw = toPly:Angle().y
        self:SetAngles(Angle(0, self.WalkYaw, 0))
    end

    self:EmitSound("garrysmod/balloon_pop_cute.wav", 72, math.random(112, 128), 0.55, CHAN_AUTO)

    -- Auto-stow currently held weapon & snap to real c_hands `headrubs` SWEP!
    if AngelCvarOn("tbmg_angel_headpat_cutscene", true) then
        local active = ply:GetActiveWeapon()
        if IsValid(active) and active:GetClass() ~= "headrubs" then
            ply._TBMG_PreHeadRubWep = active:GetClass()
        end
        if not ply:HasWeapon("headrubs") then
            ply:Give("headrubs")
        end
        ply:SelectWeapon("headrubs")
        timer.Simple(0.05, function()
            if not IsValid(ply) or not IsValid(self) then return end
            local hr = ply:GetWeapon("headrubs")
            if IsValid(hr) and hr.TriggerAutoPat then
                ply:SelectWeapon("headrubs")
                hr:TriggerAutoPat(self, dur)
            end
        end)
    end

    if wasAsking then
        self:NotifyOwner(ply, "[Angel] *tail wags super fast!* Yay!! Good boy K-9 Angel reporting for duty!!")
    elseif hungerOn then
        self:NotifyOwner(ply, string.format("[Angel] *happy wolf tail wags!* Hehe, thanks for the head rubs! (Hunger: %d%%)", math.floor(self:GetHunger())))
    else
        self:NotifyOwner(ply, "[Angel] *happy wolf tail wags!* Hehe, thanks for the head rubs!")
    end
end

function ENT:Use(activator)
    if self.IsDead or not IsValid(activator) or not activator:IsPlayer() then return end
    if not IsValid(self:GetOwnerPlayer()) then
        self:SetOwnerPlayer(activator)
    end

    local tr = activator:GetEyeTrace()
    local headMinZ = self:GetPos().z + (self:GetIsQuadruped() and 23 or 61)
    local hitHead = false
    if tr.Entity == self and tr.HitPos.z >= headMinZ then
        hitHead = true
    else
        local headPos = self:GetPos() + Vector(0, 0, self:GetIsQuadruped() and 32 or 71)
        local aimDir = activator:GetAimVector()
        local toHead = (headPos - activator:EyePos()):GetNormalized()
        if aimDir:Dot(toHead) > 0.965 and activator:EyePos():Distance(headPos) < 125 then
            hitHead = true
        end
    end

    if hitHead then
        self:StartHeadPat(activator)
    else
        -- Pressing [E] on Angel's body toggles Follow / Wait!
        self:ToggleFollow(activator)
    end
end

-- ============================================================================
-- PLAY CATCH (PROPS + LIVE GRENADE TRICK!)
-- ============================================================================

function ENT:GetMouthWorldPos()
    local fwd = Angle(0, self.WalkYaw or 0, 0):Forward()
    if self:GetIsQuadruped() then
        return self:GetPos() + fwd * 31 + Vector(0, 0, 24.5)
    end
    return self:GetPos() + fwd * 12 + Vector(0, 0, 63.5)
end

function ENT:DropHeldObject(atOwner)
    local dropPos = self:GetMouthWorldPos() + Angle(0, self.WalkYaw or 0, 0):Forward() * 14
    local now = CurTime()

    if IsValid(self.HeldProp) then
        local p = self.HeldProp
        p:SetNoDraw(false)
        p:SetNotSolid(false)
        if self.HeldPropOrigColl then p:SetCollisionGroup(self.HeldPropOrigColl) end
        p:SetPos(dropPos)
        local phys = p:GetPhysicsObject()
        if IsValid(phys) then
            phys:EnableMotion(true)
            phys:Wake()
            phys:SetVelocity(Angle(0, self.WalkYaw or 0, 0):Forward() * 85 + Vector(0, 0, 55))
        end
        self.DropCooldown[p] = now + 4.5
        self.HeldProp = NULL
    end

    if IsValid(self.HeldGrenade) then
        local g = self.HeldGrenade
        g:SetPos(dropPos)
        g:SetCollisionGroup(COLLISION_GROUP_NONE)
        local phys = g:GetPhysicsObject()
        if IsValid(phys) then
            phys:EnableMotion(true)
            phys:Wake()
            phys:SetVelocity(Angle(0, self.WalkYaw or 0, 0):Forward() * 65 + Vector(0, 0, 40))
        end
        self.DropCooldown[g] = now + 5.0
        self.HeldGrenade = NULL
    end

    self:SetHoldingProp(false)
    self:SetHoldingGrenade(false)
    self:SetHeldPropModel("")
    self.FetchTarget = NULL

    if atOwner then
        self:SetHappyUntil(now + 4.5)
        self:SetHopStart(now)
        self:EmitSound("garrysmod/balloon_pop_cute.wav", 68, 124, 0.4, CHAN_AUTO)
    end
end

function ENT:ScanForFetchTarget()
    if not AngelCvarOn("tbmg_angel_play_catch", true) then return end
    if IsValid(self.HeldProp) or IsValid(self.HeldGrenade) or IsValid(self.FetchTarget) then return end
    if self.DigestingSuspect or IsValid(self.ActiveSuspect) then return end

    local now = CurTime()
    if now < (self.NextFetchScanAt or 0) then return end
    self.NextFetchScanAt = now + 0.25

    local myPos = self:GetPos()
    local best, bestScore = nil, 999999

    for _, ent in ipairs(ents.FindInSphere(myPos, 920)) do
        if IsValid(ent) and ent ~= self and (self.DropCooldown[ent] or 0) < now then
            local cls = ent:GetClass()
            if cls == "npc_grenade_frag" then
                local d = ent:GetPos():Distance(myPos)
                if d < bestScore then
                    best = ent
                    bestScore = d * 0.25
                end
            elseif cls == "prop_physics" or cls == "prop_physics_multiplayer" then
                local phys = ent:GetPhysicsObject()
                if IsValid(phys) then
                    local speed = phys:GetVelocity():Length()
                    local mass  = phys:GetMass()
                    local rad   = ent:BoundingRadius()
                    local thrownOk = (speed >= 150) and (mass <= 70) and (rad <= 34)
                    local foodOk   = self:IsHungerSystemActive() and (self:GetHunger() >= 35) and IsFoodProp(ent) and (rad <= 32)
                    if thrownOk or foodOk then
                        local d = ent:GetPos():Distance(myPos)
                        if d < bestScore then
                            best = ent
                            bestScore = d
                        end
                    end
                end
            end
        end
    end

    if IsValid(best) then
        self.FetchTarget = best
        self:SetIsSitting(false)
        self:SetHappyUntil(now + 4.0)
        self:SetHopStart(now)
        if best:GetClass() == "npc_grenade_frag" then
            local own = self:GetOwnerPlayer()
            if IsValid(own) then
                self:NotifyOwner(own, "[Angel] *ears perk up!* OOOH! A shiny beeping ball!! I'll get it!!")
            end
        end
    end
end

function ENT:PickupFetchTarget(target)
    if not IsValid(target) then return end
    local now = CurTime()
    local cls = target:GetClass()

    if cls == "npc_grenade_frag" then
        self.HeldGrenade = target
        self.FetchTarget = NULL
        self:SetHoldingGrenade(true)
        self:SetHoldingProp(false)
        self:SetHeldPropModel("")
        target:SetCollisionGroup(COLLISION_GROUP_IN_VEHICLE)
        local phys = target:GetPhysicsObject()
        if IsValid(phys) then phys:EnableMotion(false) end
        self:SetHopStart(now)
        self:SetHappyUntil(now + 4.0)
        local own = self:GetOwnerPlayer()
        if IsValid(own) then
            self:NotifyOwner(own, "[Angel] *muffled bark* I caught the shiny ball!! Bringing it right back to you!!")
        end
        return
    end

    if self:IsHungerSystemActive() and self:GetHunger() >= 35 and IsFoodProp(target) then
        self.FetchTarget = NULL
        local own = self:GetOwnerPlayer()
        self:FeedAngel(55, own)
        target:Remove()
        return
    end

    self.HeldProp = target
    self.HeldPropOrigColl = target:GetCollisionGroup()
    self.FetchTarget = NULL
    target:SetNoDraw(true)
    target:SetNotSolid(true)
    target:SetCollisionGroup(COLLISION_GROUP_IN_VEHICLE)
    local phys = target:GetPhysicsObject()
    if IsValid(phys) then phys:EnableMotion(false) end

    self:SetHoldingProp(true)
    self:SetHoldingGrenade(false)
    self:SetHeldPropModel(target:GetModel() or "")
    self:SetHopStart(now)
    self:SetHappyUntil(now + 5.0)
    self:EmitSound("garrysmod/balloon_pop_cute.wav", 66, 132, 0.35, CHAN_AUTO)
end

-- ============================================================================
-- MCPD K-9 SUSPECT HUNTING & EATING (90% WIN + "Did I do a good job?")
-- ============================================================================

function ENT:StartSwallowSuspect(npc)
    if not IsValid(npc) or self.DigestingSuspect then return false end
    local now = CurTime()
    local label = npc.PrintName or npc:GetClass()

    npc.AngelSwallowed = true
    npc.BG_Swallowed   = true
    npc:SetNoDraw(true)
    npc:SetNotSolid(true)
    npc:SetMoveType(MOVETYPE_NONE)
    if npc:IsNPC() and npc.SetSchedule then
        npc:SetSchedule(SCHED_NONE)
    end
    npc:SetPos(self:GetPos() + Vector(0, 0, -4000))

    local willWin = (math.random() < 0.90)
    self.DigestingSuspect = {
        ent        = npc,
        name       = label,
        finishAt   = now + math.Rand(2.6, 3.6),
        nextKickAt = now + 0.42,
        willWin    = willWin,
    }
    self.ActiveSuspect = NULL
    self:SetStruggleUntil(now + 2.8)
    self:UpdateBellyFullness()

    self:EmitSound("npc/barnacle/barnacle_gulp1.wav", 90, math.random(96, 110), 0.95, CHAN_VOICE)
    self:EmitSound("npc/barnacle/barnacle_crunch2.wav", 86, math.random(102, 118), 0.8, CHAN_WEAPON)

    local own = self:GetOwnerPlayer()
    if IsValid(own) then
        self:NotifyOwner(own, "[Angel K-9] *GULP!* Got the suspect! They're punching and kicking inside, hold on!!")
    end
    return true
end

function ENT:TickDigestingSuspect(now)
    local ds = self.DigestingSuspect
    if not ds then return end

    if now >= (ds.nextKickAt or 0) then
        ds.nextKickAt = now + math.Rand(0.45, 0.72)
        self:SetStruggleUntil(now + 0.42)
        self:EmitSound("physics/body/body_medium_impact_soft" .. math.random(1, 7) .. ".wav", 82, math.random(92, 112), 0.85, CHAN_AUTO)
    end

    if now < ds.finishAt then return end

    local npc = ds.ent
    local own = self:GetOwnerPlayer()
    self.DigestingSuspect = nil

    if ds.willWin then
        if IsValid(npc) then npc:Remove() end
        if self:IsHungerSystemActive() then
            self:SetHunger(math.max(0, self:GetHunger() - 35))
        else
            self:SetHunger(0)
        end
        self:SetHappyUntil(now + 9.0)
        self:SetHopStart(now)
        self:SetAskingGoodJob(true)
        self:UpdateBellyFullness()
        self:EmitSound("npc/barnacle/barnacle_gulp2.wav", 84, math.random(102, 116), 0.75, CHAN_VOICE)

        if IsValid(own) and own:IsPlayer() then
            if TBMG_AddMoney then
                TBMG_AddMoney(own, 200, "MCPD K-9 Assist (Angel)")
            end
            self:NotifyOwner(own, "[Angel] *trots back proudly* Did I do a good job? (+$200 K-9 Assist — look at my head & press [E] for Head Rubs!)")
        end
    else
        if IsValid(npc) then
            local exitPos = self:GetSpitOutTransform()
            npc.AngelSwallowed = false
            npc.BG_Swallowed   = false
            npc:SetPos(exitPos)
            npc:SetNoDraw(false)
            npc:SetNotSolid(false)
            npc:SetMoveType(MOVETYPE_STEP)
            local dmg = DamageInfo()
            dmg:SetDamage(40)
            dmg:SetDamageType(DMG_CLUB)
            dmg:SetAttacker(self)
            dmg:SetInflictor(self)
            npc:TakeDamageInfo(dmg)
        end
        self:SetHopStart(now)
        self:UpdateBellyFullness()
        if IsValid(own) then
            self:NotifyOwner(own, "[Angel] *cough!* Ow!! That suspect punched hard and got loose!!")
        end
    end
end

-- ============================================================================
-- STARVING EAT-PLAYER BEHAVIOR (Respects Global Eating & Never on MCPD Duty!)
-- ============================================================================

function ENT:TryStarvingEatPlayer(ply)
    if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return end
    if self:GetMCPDMode() then return end
    if not self:IsHungerSystemActive() then return end
    if ply:InVehicle() or ply:GetMoveType() == MOVETYPE_NOCLIP then return end
    if BARNACLE_GIANT and BARNACLE_GIANT.IsPlayerSwallowed and BARNACLE_GIANT.IsPlayerSwallowed(ply) then return end

    local now = CurTime()
    if now < (self.NextStarveAttackAt or 0) then return end
    self.NextStarveAttackAt = now + 2.4

    local eatOn = BARNACLE_GIANT and BARNACLE_GIANT.IsPlayerEatingEnabled and BARNACLE_GIANT.IsPlayerEatingEnabled()
    if eatOn and self:HasCapacityFor(ply) then
        local sw = BARNACLE_GIANT.BeginGrab(ply, self)
        if sw then
            local stomach  = self:CreateStomachChamber()
            local largeCnt = self:GetCapacityCounts()
            self:EmitSound("npc/barnacle/barnacle_gulp1.wav", 92, math.random(96, 108), 0.95, CHAN_VOICE)
            self:SetHunger(30)
            if TBMG_SendGuide then
                TBMG_SendGuide(ply, "[Angel] Angel got way too hungry and swallowed you! Punch with Fists to make him spit you out!")
            end
            BARNACLE_GIANT.EnterEatenState(ply, self, stomach, largeCnt)
            return
        end
    end

    self:EmitSound("npc/barnacle/barnacle_crunch2.wav", 90, math.random(98, 114), 0.9, CHAN_WEAPON)
    local dmg = DamageInfo()
    dmg:SetDamage(45)
    dmg:SetDamageType(DMG_SLASH)
    dmg:SetAttacker(self)
    dmg:SetInflictor(self)
    ply:TakeDamageInfo(dmg)
    ply:ViewPunch(Angle(10, math.Rand(-8, 8), 0))
    self:SetHunger(math.max(20, self:GetHunger() - 35))
    self:NotifyOwner(ply, "[Angel] *CHOMP!* S-sorry!! You forgot to feed me!!")
end

-- ============================================================================
-- ORGANIC PHYSICS-SMOOTHED MOVEMENT (Smooth Accel/Decel, Curved Turns & Lean!)
-- ============================================================================

function ENT:SteerToward(targetPos, maxSpeed, arriveDist, dt)
    local pos  = self:GetPos()
    local diff = targetPos - pos
    diff.z = 0
    local dist = diff:Length()

    -- Smooth ease-out as Angel approaches arriveDist (zero sudden robotic stops!)
    local desiredSpeed = 0
    if dist > arriveDist then
        local ramp = math.Clamp((dist - arriveDist) / 95, 0.14, 1.0)
        desiredSpeed = maxSpeed * ramp
    end

    -- Smooth acceleration/deceleration momentum
    local accelRate = (desiredSpeed > self.CurSpeed) and 480 or 620
    self.CurSpeed   = math.Approach(self.CurSpeed or 0, desiredSpeed, accelRate * dt)

    local prevYaw = self.WalkYaw
    if dist > 6 and self.CurSpeed > 4 then
        local goalYaw  = diff:Angle().y
        local turnSpd  = (self.CurSpeed > 220) and 380 or 290
        self.WalkYaw   = math.ApproachAngle(self.WalkYaw, goalYaw, turnSpd * dt)
    end
    local yawRate = math.AngleDifference(self.WalkYaw, prevYaw) / math.max(dt, 0.01)
    self:SetTurnRate(Lerp(math.Clamp(dt * 10, 0, 1), self:GetTurnRate() or 0, yawRate))
    self:SetAngles(Angle(0, self.WalkYaw, 0))

    if self.CurSpeed <= 3 then
        self:SetMoveSpeed(0)
        return dist
    end

    local fwd     = Angle(0, self.WalkYaw, 0):Forward()
    local step    = math.min(self.CurSpeed * dt, math.max(dist, 1))
    local nextPos = pos + fwd * step

    -- Smooth obstacle avoidance steering
    local wallTr = util.TraceHull({
        start  = pos + Vector(0, 0, 22),
        endpos = nextPos + Vector(0, 0, 22),
        mins   = Vector(-14, -14, 0),
        maxs   = Vector(14, 14, 46),
        filter = { self, self:GetOwnerPlayer(), self.HeldProp, self.HeldGrenade },
        mask   = MASK_NPCSOLID_BRUSHONLY,
    })
    if wallTr.Hit then
        local right = Angle(0, self.WalkYaw, 0):Right()
        local bestAlt = nil
        for _, angOff in ipairs({ 38, -38, 72, -72 }) do
            local tryDir = Angle(0, self.WalkYaw + angOff, 0):Forward()
            local cand   = pos + tryDir * step
            local trAlt  = util.TraceHull({
                start  = pos + Vector(0, 0, 22),
                endpos = cand + Vector(0, 0, 22),
                mins   = Vector(-14, -14, 0),
                maxs   = Vector(14, 14, 46),
                filter = { self, self:GetOwnerPlayer() },
                mask   = MASK_NPCSOLID_BRUSHONLY,
            })
            if not trAlt.Hit then
                bestAlt = cand
                self.WalkYaw = math.ApproachAngle(self.WalkYaw, tryDir:Angle().y, 420 * dt)
                break
            end
        end
        if bestAlt then
            nextPos = bestAlt
        else
            self.CurSpeed = math.max(0, self.CurSpeed - 800 * dt)
            self:SetMoveSpeed(self.CurSpeed)
            return dist
        end
    end

    -- Follow steps and slopes; bigger drops are left to gravity
    local gTr = util.TraceLine({
        start  = nextPos + Vector(0, 0, 26),
        endpos = nextPos - Vector(0, 0, 26),
        filter = self.GroundFilter,
        mask   = MASK_NPCSOLID,
    })
    if gTr.Hit and not gTr.StartSolid then
        nextPos.z = Lerp(math.Clamp(dt * 18, 0, 1), pos.z, gTr.HitPos.z)
    end

    self:SetPos(nextPos)
    self:SetMoveSpeed(self.CurSpeed)
    return dist
end

-- ============================================================================
-- MAIN 50 Hz ORGANIC AI THINK LOOP
-- ============================================================================

function ENT:Think()
    if self.IsDead then return end
    local now = CurTime()
    local dt  = math.Clamp(now - (self.LastThinkAt or now), 0.008, 0.06)
    self.LastThinkAt = now

    -- 1. Owner lookup
    local owner = self:GetOwnerPlayer()
    if not IsValid(owner) or not owner:IsPlayer() then
        for _, ply in ipairs(player.GetAll()) do
            if IsValid(ply) and ply:Alive() then
                owner = ply
                self:SetOwnerPlayer(ply)
                break
            end
        end
    end

    -- 2. Sync MCPD K-9 Mode (Police Angel is ALWAYS in K-9 mode; Normal Angel enters K-9 mode when owner is on MCPD duty!)
    local isPoliceVar = self:GetIsPoliceVariant()
    local onDuty = IsValid(owner) and (owner:GetNWBool("MCPD_PlayerOnDuty", false) or owner.MCPD_PlayerOnDuty)
    local wantMCPD = isPoliceVar or (onDuty and AngelCvarOn("tbmg_angel_mcpd_mode", true))
    if self:GetMCPDMode() ~= wantMCPD then
        self:SetMCPDMode(wantMCPD)
        if wantMCPD and not isPoliceVar and IsValid(owner) then
            self:NotifyOwner(owner, "[Angel] *puts on MCPD vest & thigh holster!* K-9 Officer Angel reporting for duty!")
            self:SetHappyUntil(now + 4.0)
        end
    end

    -- 3. Hunger tick (ONLY exists when BOTH tbmg_angel_can_eat_player AND tbmg_angel_hunger are ON!)
    local hungerActive = self:IsHungerSystemActive()
    if hungerActive then
        local hRate = wantMCPD and 0.22 or 0.55
        local nextH = math.Clamp(self:GetHunger() + hRate * dt, 0, 100)
        self:SetHunger(nextH)
        if nextH >= 90 and not wantMCPD and now >= (self.NextStarveWarnAt or 0) then
            self.NextStarveWarnAt = now + 12.0
            if IsValid(owner) then
                self:NotifyOwner(owner, "[Angel] *stomach growls loudly!* Hey... I'm REALLY hungry! Feed me or give me head rubs soon!!")
            end
        end
    else
        if self:GetHunger() ~= 0 then self:SetHunger(0) end
    end

    -- 4. Curious wolf head-tilt when idle near owner
    if now >= (self.NextTiltAt or 0) then
        self.NextTiltAt = now + math.Rand(3.2, 6.8)
        self.GoalTilt   = (self.CurSpeed < 20 and math.random() < 0.65) and math.Rand(-12, 12) or 0
    end
    self:SetHeadTilt(Lerp(math.Clamp(dt * 4.5, 0, 1), self:GetHeadTilt() or 0, self.GoalTilt or 0))

    -- 5. Keep carried prop or live grenade pinned cleanly to Angel's mouth
    local mouthPos = self:GetMouthWorldPos()
    if IsValid(self.HeldProp) then
        self.HeldProp:SetPos(mouthPos)
    elseif self:GetHoldingProp() then
        self:SetHoldingProp(false)
        self:SetHeldPropModel("")
    end
    if IsValid(self.HeldGrenade) then
        self.HeldGrenade:SetPos(mouthPos)
        self.HeldGrenade:SetAngles(Angle(0, self.WalkYaw, 0))
    elseif self:GetHoldingGrenade() then
        self:SetHoldingGrenade(false)
    end

    -- 6. Tick active suspect digestion struggle
    self:TickDigestingSuspect(now)

    -- Caught by a creature: nothing else matters until he is out
    if self:TickCaptured(now) then
        self:NextThink(now + 0.02)
        return true
    end

    -- On the physgun or falling: no walking in mid air
    if IsValid(self.HeldByGun) or self:TickGravity(dt) then
        self.CurSpeed = 0
        self:SetMoveSpeed(0)
        self:SetTurnRate(0)
        self:NextThink(now + 0.02)
        return true
    end

    -- Pause walking smoothly while receiving head rubs!
    if now < self:GetPatUntil() then
        self.CurSpeed = math.Approach(self.CurSpeed or 0, 0, 750 * dt)
        self:SetMoveSpeed(self.CurSpeed)
        self:SetTurnRate(0)
        if IsValid(owner) then self:SetLookTarget(owner) end
        self:NextThink(now + 0.02)
        return true
    end

    -- 7. MCPD K-9 Suspect Scan (2200u radius; prioritizes anyone actively shooting at the owner/MCPD!)
    if wantMCPD and not self.DigestingSuspect and not IsValid(self.HeldGrenade) then
        if not IsValid(self.ActiveSuspect) or not IsWantedCriminalTarget(self.ActiveSuspect, owner) then
            self.ActiveSuspect = NULL
            if now >= (self.NextSuspectScanAt or 0) then
                self.NextSuspectScanAt = now + 0.22
                local best, bestScore = nil, 999999999
                local myPos = self:GetPos()
                local scanCenter = (self:GetIsFollowing() and IsValid(owner)) and owner:GetPos() or myPos
                for _, ent in ipairs(ents.FindInSphere(scanCenter, 2200)) do
                    if IsWantedCriminalTarget(ent, owner) then
                        local d = ent:GetPos():Distance(myPos)
                        local prio = (ent._AngelThreatUntil and ent._AngelThreatUntil > now and ent._AngelThreatVictim == owner) and 0.35 or 1.0
                        local sc = d * prio
                        if sc < bestScore then
                            bestScore = sc
                            best = ent
                        end
                    end
                end
                if IsValid(best) then
                    self.ActiveSuspect = best
                    self:SetIsSitting(false)
                    self:SetAskingGoodJob(false)
                    self:SetHopStart(now)
                    self:EmitAngelBark(150, 175, 0.5)
                end
            end
        end
    else
        self.ActiveSuspect = NULL
    end

    -- 8. Play Catch Scan
    self:ScanForFetchTarget()

    local allowQuad = AngelCvarOn("tbmg_angel_quadruped", true)
    local function SetQuadSmooth(wantQ)
        if wantQ and not self:GetIsQuadruped() and self.CurSpeed > 40 then
            self:SetHopStart(now) -- playful spring-launch into gallop!
        end
        self:SetIsQuadruped(wantQ)
    end

    -- Just escaped: run!
    if now < (self.FleeUntil or 0) then
        self:SetIsSitting(false)
        SetQuadSmooth(allowQuad)
        self:SteerToward(self:GetPos() + self.FleeDir * 200, allowQuad and 430 or 260, 10, dt)
        self:NextThink(now + 0.02)
        return true
    end

    -- (A) Returning caught prop or live grenade!
    if (IsValid(self.HeldProp) or IsValid(self.HeldGrenade)) and IsValid(owner) and owner:Alive() then
        self:SetLookTarget(owner)
        SetQuadSmooth(allowQuad)
        local dist = self:SteerToward(owner:GetPos(), allowQuad and 340 or 215, 72, dt)
        if dist <= 88 then
            self:DropHeldObject(true)
        end
        self:NextThink(now + 0.02)
        return true
    end

    -- (B) Sprinting to catch thrown prop or live grenade!
    if IsValid(self.FetchTarget) then
        local dToTarget = self:GetPos():Distance(self.FetchTarget:GetPos())
        if dToTarget > 1400 then
            self.FetchTarget = NULL
        else
            self:SetLookTarget(self.FetchTarget)
            SetQuadSmooth(allowQuad)
            local dist = self:SteerToward(self.FetchTarget:GetPos(), allowQuad and 360 or 220, 24, dt)
            if dist <= 64 then
                self:PickupFetchTarget(self.FetchTarget)
            end
            self:NextThink(now + 0.02)
            return true
        end
    end

    -- (C) MCPD K-9 Hunting Wanted Suspect / Hostile Attacker!
    if IsValid(self.ActiveSuspect) then
        self:SetLookTarget(self.ActiveSuspect)
        SetQuadSmooth(allowQuad)
        local dist = self:SteerToward(self.ActiveSuspect:GetPos(), allowQuad and 390 or 245, 30, dt)
        if dist <= 78 then
            self:StartSwallowSuspect(self.ActiveSuspect)
        end
        self:NextThink(now + 0.02)
        return true
    end

    -- (D) Starving (>= 95% hunger, ONLY when linked hunger+eat-player are ON & off MCPD duty) -> chase owner to eat!
    local starvingEat = hungerActive
        and (self:GetHunger() >= 95)
        and (not wantMCPD)
        and IsValid(owner) and owner:Alive()

    if starvingEat then
        self:SetLookTarget(owner)
        self:SetIsSitting(false)
        SetQuadSmooth(allowQuad)
        local dist = self:SteerToward(owner:GetPos(), allowQuad and 315 or 195, 36, dt)
        if dist <= 68 then
            self:TryStarvingEatPlayer(owner)
        end
        self:NextThink(now + 0.02)
        return true
    end

    -- (E) SWALLOW-AWARE COMPANION LOGIC:
    --     1. NEVER teleport into Angel's OWN stomach!
    --     2. If owner is inside ANOTHER creature's stomach, randomly (~55%) decide to
    --        get eaten on purpose to join them, pat them on the head, and comfort them!
    --     3. Otherwise, natural organic companion following!
    if IsValid(self.VoluntaryStomach) then
        local ownerAlive = IsValid(owner) and owner:Alive()
        local ownerSwallowed, swStomach = false, nil
        if ownerAlive then
            local isSw, _, stom = self:GetOwnerSwallowInfo(owner)
            ownerSwallowed = isSw
            swStomach      = stom
        end
        if (not ownerAlive) or (not ownerSwallowed) or swStomach ~= self.VoluntaryStomach then
            self:ExitVoluntaryStomach(owner)
            self:NextThink(now + 0.02)
            return true
        end

        -- Inside the other creature's stomach keeping the player company (cleanly BESIDE player, non-blocking!)
        self:SetLookTarget(owner)
        SetQuadSmooth(false)
        self:SetIsSitting(false)
        if self:GetCollisionGroup() ~= COLLISION_GROUP_PASSABLE_DOOR then
            self:SetCollisionGroup(COLLISION_GROUP_PASSABLE_DOOR)
        end
        local myPos   = self:GetPos()
        local ownPos  = owner:GetPos()
        local flatSep = Vector(myPos.x - ownPos.x, myPos.y - ownPos.y, 0):Length()
        local stomPos = self.VoluntaryStomach:GetPos()
        local floorZ  = stomPos.z + (self.VoluntaryStomach.GetExploreFloorZ and self.VoluntaryStomach:GetExploreFloorZ() or 6)

        -- Keep Angel safely grounded inside this stomach's floor plane and cleanly BESIDE the player (never overlapping!)
        if myPos:DistToSqr(stomPos) > (220 * 220) or flatSep < 34 then
            local sidePos = self:ComputeSafeStomachSidePos(self.VoluntaryStomach, owner)
            self:SetPos(sidePos)
        elseif flatSep > 64 then
            local goal = self:ComputeSafeStomachSidePos(self.VoluntaryStomach, owner)
            self:SteerToward(goal, 130, 14, dt)
            local p = self:GetPos()
            self:SetPos(Vector(p.x, p.y, floorZ))
        else
            self.CurSpeed = math.Approach(self.CurSpeed or 0, 0, 620 * dt)
            self:SetMoveSpeed(self.CurSpeed)
            local toOwn = ownPos - myPos
            toOwn.z = 0
            if toOwn:LengthSqr() > 16 then
                self.WalkYaw = math.ApproachAngle(self.WalkYaw, toOwn:Angle().y, 240 * dt)
                self:SetAngles(Angle(0, self.WalkYaw, 0))
            end
            self:SetTurnRate(0)

            -- Gently pat the player on the head and comfort them!
            if not self.GaveLonelyPat then
                self.GaveLonelyPat    = true
                self.NextComfortPatAt = now + 9.0
                self:SetPattingOwnerUntil(now + 3.4)
                self:SetHappyUntil(now + 7.0)
                self:EmitSound("garrysmod/balloon_pop_cute.wav", 66, 118, 0.4, CHAN_AUTO)
                self:NotifyOwner(owner, "[Angel] *gently pats you on the head* Hey, don't worry! I came with you so you wouldn't be lonely!")
            elseif now >= (self.NextComfortPatAt or 0) then
                self.NextComfortPatAt = now + 9.5
                self:SetPattingOwnerUntil(now + 2.4)
                self:SetHappyUntil(now + 5.0)
                self:EmitSound("physics/body/body_medium_impact_soft1.wav", 60, 145, 0.3, CHAN_AUTO)
            end
        end

        self:NextThink(now + 0.02)
        return true
    end

    if IsValid(owner) and owner:Alive() then
        local ownerSwallowed, swPred, swStomach, swState = self:GetOwnerSwallowInfo(owner)

        if ownerSwallowed then
            local inMyOwnStomach = (swPred == self) or (IsValid(swStomach) and swStomach == self.Stomach)
            if inMyOwnStomach then
                -- Owner is inside ANGEL'S OWN STOMACH! Stay calmly outside — NEVER teleport inside!
                self:SetIsQuadruped(false)
                self.CurSpeed = math.Approach(self.CurSpeed or 0, 0, 560 * dt)
                self:SetMoveSpeed(self.CurSpeed)
                self:SetTurnRate(0)
                self:SetLookTarget(NULL)
                self:NextThink(now + 0.02)
                return true
            elseif IsValid(swStomach) and IsValid(swPred) and swPred ~= self
                and (self:GetIsFollowing() or self:GetPos():DistToSqr(swPred:GetPos()) <= (900 * 900)) then
                -- Owner was eaten by ANOTHER creature that HAS a stomach!
                local evKey = tostring(swStomach) .. "_" .. tostring(math.floor((swState and swState.eatenAt) or 0))
                if self.SwallowEventKey ~= evKey then
                    self.SwallowEventKey = evKey
                    self.JoinStartedAt   = now
                    -- Randomly (~55%) decide to get eaten on purpose so the player isn't lonely!
                    if math.random() < 0.55 then
                        self.JoinDecision = "join"
                        self:SetIsSitting(false)
                        self:SetHopStart(now)
                        self:NotifyOwner(owner, "[Angel] *sees you get swallowed!* Hold on, I'm jumping in there so you're not alone!!")
                    else
                        self.JoinDecision = "wait"
                    end
                end

                if self.JoinDecision == "join" then
                    -- Voluntarily sprint straight into the predator's mouth to join the player inside its stomach!
                    self:SetLookTarget(swPred)
                    SetQuadSmooth(allowQuad)
                    local predPos = swPred:GetPos()
                    local distP   = self:SteerToward(predPos, allowQuad and 345 or 210, 48, dt)
                    if distP <= 98 or (now - (self.JoinStartedAt or now)) >= 3.2 then
                        -- Voluntarily eaten on purpose! Enter that exact stomach chamber cleanly BESIDE the player!
                        swPred:EmitSound("npc/barnacle/barnacle_gulp1.wav", 90, math.random(92, 108), 0.9, CHAN_VOICE)
                        self.VoluntaryStomach  = swStomach
                        self.VoluntaryPredator = swPred
                        self.GaveLonelyPat     = false
                        self:SetNWEntity("BG_ActiveStomach", swStomach)
                        self:SetCollisionGroup(COLLISION_GROUP_PASSABLE_DOOR)
                        self:SetCustomCollisionCheck(true)
                        if IsValid(owner) then owner:SetCustomCollisionCheck(true) end
                        local spawnPt = self:ComputeSafeStomachSidePos(swStomach, owner)
                        self:SetPos(spawnPt)
                        self.CurSpeed = 0
                        self:SetMoveSpeed(0)
                        self:SetIsQuadruped(false)
                        self:SetHopStart(now)
                    end
                    self:NextThink(now + 0.02)
                    return true
                else
                    -- Decided to stay outside: faithfully wait near the predator (NEVER teleport into stomach!)
                    self:SetLookTarget(swPred)
                    local distP = self:GetPos():Distance(swPred:GetPos())
                    if distP > 145 and distP < 1200 then
                        SetQuadSmooth(false)
                        self:SteerToward(swPred:GetPos(), 165, 115, dt)
                    else
                        SetQuadSmooth(false)
                        self.CurSpeed = math.Approach(self.CurSpeed or 0, 0, 560 * dt)
                        self:SetMoveSpeed(self.CurSpeed)
                        local toP = swPred:GetPos() - self:GetPos()
                        toP.z = 0
                        if toP:LengthSqr() > 25 then
                            self.WalkYaw = math.ApproachAngle(self.WalkYaw, toP:Angle().y, 180 * dt)
                            self:SetAngles(Angle(0, self.WalkYaw, 0))
                        end
                    end
                    self:NextThink(now + 0.02)
                    return true
                end
            else
                -- Owner is mid-grab or swallowed without a valid stomach yet: NEVER teleport!
                self:SetIsQuadruped(false)
                self.CurSpeed = math.Approach(self.CurSpeed or 0, 0, 560 * dt)
                self:SetMoveSpeed(self.CurSpeed)
                self:SetTurnRate(0)
                self:NextThink(now + 0.02)
                return true
            end
        else
            -- Owner is safely outside any stomach -> reset swallow tracking!
            self.SwallowEventKey = nil
            self.JoinDecision    = nil
        end
    end

    -- Normal Companion Follow when owner is outside any stomach (ONLY when player told Angel to follow via [E]!)
    if IsValid(owner) and owner:Alive() and self:GetIsFollowing() and AngelCvarOn("tbmg_angel_follow", true) and not self:GetIsSitting() then
        self:SetLookTarget(owner)
        local myPos   = self:GetPos()
        local ownPos  = owner:GetPos()
        local distOwn = myPos:Distance(ownPos)
        local ownVel  = owner:GetVelocity()
        local ownSpd  = ownVel:Length2D()

        -- Track LOS for lost-companion auto-teleport
        local losTr = util.TraceLine({
            start  = myPos + Vector(0, 0, 48),
            endpos = owner:WorldSpaceCenter(),
            filter = { self, owner },
            mask   = MASK_SOLID_BRUSHONLY,
        })
        if not losTr.Hit and distOwn < 1300 then
            self.LastOwnerSeenAt = now
        end

        if AngelCvarOn("tbmg_angel_teleport", true) then
            local lostLong = (now - (self.LastOwnerSeenAt or now)) > 7.5 and distOwn > 480
            if distOwn > 1600 or lostLong then
                self:TeleportToOwner(owner)
                self:NextThink(now + 0.02)
                return true
            end
        end

        -- Occasionally drift gently between left/right flank side so he feels alive!
        if now >= (self.NextFlankFlipAt or 0) and ownSpd > 80 then
            self.NextFlankFlipAt = now + math.Rand(12, 24)
            if math.random() < 0.35 then self.FlankSide = -self.FlankSide end
        end

        -- Pick natural companion spot: slightly beside & behind when owner moves, cozy side-front when stopped!
        local moveYaw = (ownSpd > 30) and ownVel:Angle().y or owner:EyeAngles().y
        local fwdDir  = Angle(0, moveYaw, 0):Forward()
        local sideDir = Angle(0, moveYaw, 0):Right() * self.FlankSide
        local goalSpot
        if self:GetAskingGoodJob() then
            goalSpot = ownPos + Angle(0, owner:EyeAngles().y, 0):Forward() * 76 + sideDir * 16
        elseif ownSpd > 45 then
            goalSpot = ownPos - fwdDir * 58 + sideDir * 64
        else
            goalSpot = ownPos + sideDir * 78 + fwdDir * 24
        end

        local distGoal = myPos:Distance(goalSpot)
        local deadZone = self:GetAskingGoodJob() and 24 or 42

        if distGoal > deadZone and distOwn > 62 then
            -- Hysteresis for quadruped sprinting (avoids rapid flipping back & forth!)
            local curQ = self:GetIsQuadruped()
            local wantQ = allowQuad and (
                (not curQ and (distOwn > 275 or ownSpd > 225))
                or (curQ and (distOwn > 175 or ownSpd > 175))
                or self:GetAskingGoodJob()
            )
            SetQuadSmooth(wantQ)
            local topSpd = wantQ and 335 or math.Clamp(math.max(155, ownSpd * 1.05), 145, 225)
            self:SteerToward(goalSpot, topSpd, deadZone * 0.7, dt)
        else
            -- Smooth settle to idle & softly turn to face owner!
            SetQuadSmooth(false)
            self.CurSpeed = math.Approach(self.CurSpeed or 0, 0, 560 * dt)
            self:SetMoveSpeed(self.CurSpeed)
            local toOwn = ownPos - myPos
            toOwn.z = 0
            if toOwn:LengthSqr() > 25 then
                local prevYaw = self.WalkYaw
                self.WalkYaw  = math.ApproachAngle(self.WalkYaw, toOwn:Angle().y, 175 * dt)
                self:SetAngles(Angle(0, self.WalkYaw, 0))
                self:SetTurnRate(math.AngleDifference(self.WalkYaw, prevYaw) / math.max(dt, 0.01))
            else
                self:SetTurnRate(0)
            end
        end
    else
        self:SetIsQuadruped(false)
        self.CurSpeed = math.Approach(self.CurSpeed or 0, 0, 560 * dt)
        self:SetMoveSpeed(self.CurSpeed)
        self:SetTurnRate(0)
        if IsValid(owner) then self:SetLookTarget(owner) end
    end

    self:NextThink(now + 0.02)
    return true
end

-- ============================================================================
-- DAMAGE & DEATH HANDLING
-- ============================================================================

function ENT:OnTakeDamage(dmginfo)
    if self.IsDead then return end
    local dmg = dmginfo:GetDamage()
    if dmg <= 0 then return end

    if bit.band(dmginfo:GetDamageType(), DMG_BLAST) ~= 0 and (self:GetHoldingGrenade() or (CurTime() - (self.LastGrenadeBlastAt or 0)) < 0.3) then
        dmg = math.min(dmg, 15)
        self.LastGrenadeBlastAt = CurTime()
        self:SetHopStart(CurTime())
        self:SetHoldingGrenade(false)
        self.HeldGrenade = NULL
        local own = self:GetOwnerPlayer()
        if IsValid(own) then
            self:NotifyOwner(own, "[Angel] *YELP!! puffs out cartoon smoke* W-WOAH! That shiny ball was SPICY!!")
        end
    end

    self:SetHealth(self:Health() - dmg)
    self:SetHopStart(CurTime())

    if self:Health() <= 0 then
        self.IsDead = true
        self:DropHeldObject(false)
        if self.DigestingSuspect and IsValid(self.DigestingSuspect.ent) then
            local npc = self.DigestingSuspect.ent
            npc.AngelSwallowed = false
            npc.BG_Swallowed   = false
            npc:SetPos(self:GetPos() + Vector(0, 0, 12))
            npc:SetNoDraw(false)
            npc:SetNotSolid(false)
            npc:SetMoveType(MOVETYPE_STEP)
        end
        for _, v in ipairs(self:GetAllSwallowed()) do
            if BARNACLE_GIANT and BARNACLE_GIANT.ReleaseAnyVictim then
                BARNACLE_GIANT.ReleaseAnyVictim(v, false, false)
            end
        end
        if IsValid(self.Stomach) then self.Stomach:Remove() end
        self:EmitSound("npc/dog/dog_scared1.wav", 84, 130, 0.85, CHAN_VOICE)
        self:Remove()
    end
end

function ENT:OnRemove()
    self:DropHeldObject(false)
    if self.DigestingSuspect and IsValid(self.DigestingSuspect.ent) then
        local npc = self.DigestingSuspect.ent
        npc.AngelSwallowed = false
        npc.BG_Swallowed   = false
        npc:SetPos(self:GetPos() + Vector(0, 0, 12))
        npc:SetNoDraw(false)
        npc:SetNotSolid(false)
        npc:SetMoveType(MOVETYPE_STEP)
    end
    for _, v in ipairs(self:GetAllSwallowed()) do
        if BARNACLE_GIANT and BARNACLE_GIANT.ReleaseAnyVictim then
            BARNACLE_GIANT.ReleaseAnyVictim(v, false, false)
        end
    end
    if IsValid(self.Stomach) then self.Stomach:Remove() end
end
