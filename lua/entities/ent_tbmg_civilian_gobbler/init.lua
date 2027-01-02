AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- ============================================================================
-- CIVILIAN GOBBLER — Hungry Disguised Civilian Predator!
--   • Global Eating ENABLED:
--       1. Hunts & chases players (and NPCs if `barnacle_eat_npcs == 1`).
--       2. Grabs the full-size player into a face-to-face struggle grapple!
--          - Shrinks the grabbed player's head bone tiny (`0.06`) so their
--            head NEVER clips/phases through the Gobbler's character!
--          - Plays a custom full-size player pushing-against-NPC struggle
--            animation (arms/hands shoving back against the Gobbler's chest!).
--          - Mash [CLICK] / [E] / [SPACE] to break free -> shoves Gobbler
--            away and restores head/bones to normal!
--          - Fail to escape before timer runs out -> SWALLOWS PLAYER WHOLE
--            into an isolated fleshy stomach chamber (`ent_barnacle_stomach`),
--            inflating the Gobbler's belly!
--   • Global Eating DISABLED (`tbmg_global_eating == 1`):
--       - Closes into melee range, SUDDENLY inflates his head into a GIANT
--         chomping head (`~3.9x` scale!), takes a massive 150-damage bite
--         (lethal unarmored, survivable with suit armor!), then immediately
--         shrinks his head right back down to normal size!
-- ============================================================================

local GRAB_STRUGGLES_NEEDED = 12
local GRAB_SWALLOW_DURATION = 6.5
local BITE_DAMAGE           = 150
local BITE_WINDUP_SEC       = 0.24
local BITE_TOTAL_SEC        = 0.72
local BITE_COOLDOWN         = 2.35

local GOBBLER_MALE_MODELS = {
    "models/humans/group01/male_01.mdl",
    "models/humans/group01/male_02.mdl",
    "models/humans/group01/male_03.mdl",
    "models/humans/group01/male_04.mdl",
    "models/humans/group01/male_05.mdl",
    "models/humans/group01/male_06.mdl",
    "models/humans/group01/male_07.mdl",
    "models/humans/group01/male_08.mdl",
    "models/humans/group01/male_09.mdl",
}

local GOBBLER_FEMALE_MODELS = {
    "models/humans/group01/female_01.mdl",
    "models/humans/group01/female_02.mdl",
    "models/humans/group01/female_03.mdl",
    "models/humans/group01/female_04.mdl",
    "models/humans/group01/female_06.mdl",
    "models/humans/group01/female_07.mdl",
}

local HUNGRY_VOICE_CLIPS = {
    "question06.wav", -- "Sometimes I dream about cheese..."
    "question09.wav", -- "I could eat a horse, hooves and all..."
    "question28.wav", -- "I'm starving!"
    "question19.wav",
}

local STRUGGLE_BONES = {
    "ValveBiped.Bip01_Head1",
    "ValveBiped.Bip01_Spine",
    "ValveBiped.Bip01_Spine1",
    "ValveBiped.Bip01_Spine2",
    "ValveBiped.Bip01_L_Clavicle",
    "ValveBiped.Bip01_R_Clavicle",
    "ValveBiped.Bip01_L_UpperArm",
    "ValveBiped.Bip01_R_UpperArm",
    "ValveBiped.Bip01_L_Forearm",
    "ValveBiped.Bip01_R_Forearm",
    "ValveBiped.Bip01_L_Hand",
    "ValveBiped.Bip01_R_Hand",
}

local function ResetPlayerGobblerBones(ply)
    if not IsValid(ply) then return end
    for _, bName in ipairs(STRUGGLE_BONES) do
        local idx = ply:LookupBone(bName)
        if idx and idx >= 0 then
            ply:ManipulateBoneScale(idx, Vector(1, 1, 1))
            ply:ManipulateBoneAngles(idx, Angle(0, 0, 0))
            ply:ManipulateBonePosition(idx, Vector(0, 0, 0))
        end
    end
end

local function ApplyPlayerHeadShrinkServer(ply, shrunk)
    if not IsValid(ply) then return end
    local headIdx = ply:LookupBone("ValveBiped.Bip01_Head1")
    if headIdx and headIdx >= 0 then
        ply:ManipulateBoneScale(headIdx, shrunk and Vector(0.06, 0.06, 0.06) or Vector(1, 1, 1))
    end
end

function ENT:Initialize()
    self.MaxHP                     = 500
    self.IsDead                    = false
    self.IsGiantBarnacle           = true
    self.IsCivilianGobbler         = true
    self.IsTBMGCivilian            = false
    self.IsTBMGHostile             = true
    self.MCPD_LethalForceAuthorized = true
    self.PrintName                 = "Civilian Gobbler"
    self.SwallowedLarge     = {}
    self.SwallowedHeadcrabs = {}
    self.Stomach            = nil
    self.Bullseye           = nil
    self.GrabbedPlayer      = NULL
    self.NextGrabStruggle   = 0
    self.NextGrabTime       = CurTime() + 0.6
    self.NextBiteTime       = CurTime() + 0.5
    self.PendingBiteTarget  = NULL
    self.PendingBiteAt      = 0
    self.WalkYaw            = self:GetAngles().y
    self.TargetYaw          = self.WalkYaw
    self.NextDecision       = CurTime() + 1.4
    self.NextVoiceTime      = CurTime() + math.Rand(1.2, 2.8)
    self.NextRelRefresh     = 0
    self.CurrentAnimSeq     = ""

    local isFem = (math.random() < 0.35)
    local pool  = isFem and GOBBLER_FEMALE_MODELS or GOBBLER_MALE_MODELS
    local mdl   = pool[math.random(1, #pool)]

    self:SetModel(mdl)
    self:SetIsFemale(isFem)
    self:PhysicsInit(SOLID_BBOX)
    self:SetCollisionBounds(Vector(-16, -16, 0), Vector(16, 16, 72))
    self:SetMoveType(MOVETYPE_NONE)
    self:SetSolid(SOLID_BBOX)
    self:SetHealth(self.MaxHP)
    self:SetMaxHealth(self.MaxHP)
    self:DrawShadow(true)

    self:SetNWBool("BG_OptEatNPCs", true)
    self:SetNWString("PrintName", "Civilian Gobbler")
    self:SetMoveSpeed(0)
    self:SetBellyFullness(0)
    self:SetGrabStartTime(0)
    self:SetGrabDuration(GRAB_SWALLOW_DURATION)
    self:SetPushBurstUntil(0)
    self:SetBiteAnimStart(0)
    self:SetFlinchEnd(0)
    self:SetGrabStruggle(0)
    self:SetGrabNeeded(GRAB_STRUGGLES_NEEDED)
    self:SetIsChasing(false)
    self:SetGrabbedPlayer(NULL)

    self:PlayGobblerSequence("idle_subtle")

    local tr = util.TraceLine({
        start  = self:GetPos() + Vector(0, 0, 36),
        endpos = self:GetPos() - Vector(0, 0, 220),
        filter = { self },
        mask   = MASK_NPCSOLID_BRUSHONLY,
    })
    if tr.Hit and not tr.StartSolid then
        self:SetPos(tr.HitPos)
    end

    self:CreateStomachChamber()
    self:CreateNPCTargetBullseye()
end

function ENT:PlayGobblerSequence(seqName, rate)
    if self.CurrentAnimSeq == seqName then
        if rate then self:SetPlaybackRate(rate) end
        return
    end
    local seq = self:LookupSequence(seqName)
    if seq and seq >= 0 then
        self.CurrentAnimSeq = seqName
        self:ResetSequence(seq)
        self:SetPlaybackRate(rate or 1.0)
    end
end

function ENT:EmitGobblerVoice(clipName, pitchMin, pitchMax)
    local prefix = self:GetIsFemale() and "vo/npc/female01/" or "vo/npc/male01/"
    self:EmitSound(prefix .. clipName, 84, math.random(pitchMin or 92, pitchMax or 106), 0.92, CHAN_VOICE)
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

function ENT:CreateNPCTargetBullseye()
    if IsValid(self.Bullseye) then return end
    local bull = ents.Create("npc_bullseye")
    if not IsValid(bull) then return end
    bull:SetPos(self:GetPos() + Vector(0, 0, 58))
    bull:SetKeyValue("spawnflags", "131072")
    bull:SetKeyValue("health", "99999")
    bull:Spawn()
    bull:Activate()
    bull:SetSolid(SOLID_BBOX)
    bull:SetCollisionBounds(Vector(-16, -16, -16), Vector(16, 16, 20))
    bull:SetCollisionGroup(COLLISION_GROUP_WEAPON)
    bull:SetNoDraw(true)
    bull:SetHealth(99999)
    bull:SetMaxHealth(99999)
    bull.BG_BullseyeOwner = self
    bull.DoNotDuplicate   = true
    self.Bullseye = bull
end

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
    if TBMG_IsNPC(ent) and BARNACLE_GIANT and BARNACLE_GIANT.IsHeadcrabClass(ent:GetClass()) then
        return crabs < 10
    end
    return large < 3
end

function ENT:UpdateBellyFullness()
    local large, crabs = self:GetCapacityCounts()
    self:SetBellyFullness(math.Clamp((large / 3) * 1.0 + (crabs / 10) * 0.35, 0, 1.35))
end

function ENT:RegisterSwallowedVictim(ent)
    if not IsValid(ent) then return end
    if TBMG_IsNPC(ent) and BARNACLE_GIANT and BARNACLE_GIANT.IsHeadcrabClass(ent:GetClass()) then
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
    local l, c = self:GetCapacityCounts()
    if l == 0 and c == 0 and IsValid(self.Stomach) then self.Stomach:SetChewing(false) end
end

function ENT:GetAllSwallowed()
    self:PruneSwallowedLists()
    local list = {}
    for ent, _ in pairs(self.SwallowedLarge) do list[#list + 1] = ent end
    for ent, _ in pairs(self.SwallowedHeadcrabs) do list[#list + 1] = ent end
    return list
end

function ENT:GetSpitOutTransform()
    local fwd = Angle(0, self.WalkYaw or 0, 0):Forward()
    local exitPos = self:GetPos() + fwd * 76 + Vector(0, 0, 18)
    local tr = util.TraceHull({
        start  = self:GetPos() + Vector(0, 0, 36),
        endpos = exitPos,
        mins   = Vector(-16, -16, 0),
        maxs   = Vector(16, 16, 72),
        filter = { self, self.Bullseye },
        mask   = MASK_PLAYERSOLID,
    })
    if tr.Hit then exitPos = tr.HitPos - fwd * 16 end
    return exitPos, fwd * 290 + Vector(0, 0, 165)
end

function ENT:OnVictimPunch()
    if self.IsDead then return end
    self:SetFlinchEnd(CurTime() + 0.30)
    self:EmitGobblerVoice("pain0" .. math.random(1, 6) .. ".wav", 88, 102)
end

function ENT:OnVictimEscaped()
    self.NextGrabTime = CurTime() + 3.2
    self:SetFlinchEnd(CurTime() + 0.65)
end

function ENT:OnTakeDamage(dmginfo)
    if self.IsDead then return end
    local dmg = dmginfo:GetDamage()
    if dmg <= 0 then return end
    self:SetHealth(self:Health() - dmg)
    self:SetFlinchEnd(CurTime() + 0.24)
    if math.random() < 0.65 then
        self:EmitGobblerVoice("pain0" .. math.random(1, 6) .. ".wav", 86, 104)
    end

    if self:Health() <= 0 then
        self.IsDead = true
        self.PendingBiteTarget = NULL
        if IsValid(self.GrabbedPlayer) then self:ReleaseGrabbedPlayer(false, false) end
        if IsValid(self.Bullseye) then self.Bullseye:Remove() end
        for _, v in ipairs(self:GetAllSwallowed()) do
            BARNACLE_GIANT.ReleaseAnyVictim(v, false, false)
        end
        if IsValid(self.Stomach) then self.Stomach:Remove() end
        self:EmitGobblerVoice("pain09.wav", 80, 92)

        -- Spawn a clean citizen ragdoll on death
        local rag = ents.Create("prop_ragdoll")
        if IsValid(rag) then
            rag:SetModel(self:GetModel())
            rag:SetPos(self:GetPos())
            rag:SetAngles(self:GetAngles())
            rag:Spawn()
            rag:Activate()
            rag.PrintName = "Slain Civilian Gobbler"
            rag:SetNWString("PrintName", "Slain Civilian Gobbler")
            local force = dmginfo:GetDamageForce()
            if force:LengthSqr() > 10 then
                local bp = rag:GetPhysicsObject()
                if IsValid(bp) then bp:ApplyForceCenter(force * 0.25) end
            end
            TBMG_CleanupCorpse(rag)
        end
        self:Remove()
    end
end

function ENT:OnRemove()
    if IsValid(self.GrabbedPlayer) then self:ReleaseGrabbedPlayer(false, false) end
    if IsValid(self.Bullseye) then self.Bullseye:Remove() end
    for _, v in ipairs(self:GetAllSwallowed()) do
        BARNACLE_GIANT.ReleaseAnyVictim(v, false, false)
    end
    if IsValid(self.Stomach) then self.Stomach:Remove() end
end

-- ============================================================================
-- 1. GRAB & STRUGGLE GRAPPLE (Global Eating ENABLED)
--    • Holds full-size player face-to-face pushing against the Gobbler
--    • Shrinks player's head bone (`0.06`) so zero clipping/phasing occurs!
--    • Escape -> breaks free & shoves Gobbler back; Timeout -> SWALLOW WHOLE!
-- ============================================================================

function ENT:BeginGobblerGrab(ply)
    if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return false end
    if IsValid(self.GrabbedPlayer) then return false end
    if ply:GetNWBool("TBMG_GobblerGrabbed", false) then return false end
    if BARNACLE_GIANT and BARNACLE_GIANT.IsPlayerTrappedAnywhere and BARNACLE_GIANT.IsPlayerTrappedAnywhere(ply) then return false end
    if BARNACLE_GIANT and BARNACLE_GIANT.IsPlayerSwallowed and BARNACLE_GIANT.IsPlayerSwallowed(ply) then return false end
    local now = CurTime()
    if now < (ply.TBMG_GobblerImmuneUntil or 0) then return false end
    if not self:HasCapacityFor(ply) then return false end

    if ply:InVehicle() then ply:ExitVehicle() end

    self.GrabbedPlayer    = ply
    self.NextGrabStruggle = now + 0.14
    self:SetGrabbedPlayer(ply)
    self:SetGrabStartTime(now)
    self:SetGrabDuration(GRAB_SWALLOW_DURATION)
    self:SetGrabStruggle(0)
    self:SetGrabNeeded(GRAB_STRUGGLES_NEEDED)
    self:SetPushBurstUntil(0)

    ply:SetNWBool("TBMG_GobblerGrabbed", true)
    ply:SetNWEntity("TBMG_GobblerGrabber", self)
    ply:SetMoveType(MOVETYPE_NONE)
    ply:SetVelocity(Vector(0, 0, 0))
    ApplyPlayerHeadShrinkServer(ply, true)
    ply:ViewPunch(Angle(10, math.Rand(-8, 8), math.Rand(-6, 6)))

    self:EmitSound("physics/body/body_medium_impact_hard" .. math.random(1, 6) .. ".wav", 88, math.random(92, 106), 1.0, CHAN_WEAPON)
    self:EmitSound("npc/barnacle/barnacle_pull2.wav", 88, math.random(94, 108), 0.9, CHAN_AUTO)
    if TBMG_SendGuide then
        TBMG_SendGuide(ply, "[Civilian Gobbler] PUSH BACK! Mash [CLICK], [E], or [SPACE] before he swallows you whole!")
    end
    if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
        BARNACLE_GIANT.EmitCaption(self, "[Civilian Gobbler grabbing prey!]", 2.6, 1200, "255,145,95", "gobbler_grab", 0.5)
    end
    return true
end

function ENT:ReleaseGrabbedPlayer(escapedByStruggle, swallowedWhole)
    local ply = self.GrabbedPlayer
    self.GrabbedPlayer = NULL
    self:SetGrabbedPlayer(NULL)
    self:SetGrabStartTime(0)
    self:SetGrabStruggle(0)
    self:SetPushBurstUntil(0)

    if IsValid(ply) then
        ply:SetNWBool("TBMG_GobblerGrabbed", false)
        ply:SetNWEntity("TBMG_GobblerGrabber", NULL)
        ResetPlayerGobblerBones(ply)

        if not swallowedWhole then
            ply.TBMG_GobblerImmuneUntil = CurTime() + 3.8
            if ply:Alive() then
                ply:SetMoveType(MOVETYPE_WALK)
                local fwd = Angle(0, self.WalkYaw or 0, 0):Forward()
                local exitGoal = self:GetPos() + fwd * 74 + Vector(0, 0, 12)
                local tr = util.TraceHull({
                    start  = self:GetPos() + Vector(0, 0, 24),
                    endpos = exitGoal,
                    mins   = Vector(-16, -16, 0),
                    maxs   = Vector(16, 16, 72),
                    filter = { self, self.Bullseye, ply },
                    mask   = MASK_PLAYERSOLID,
                })
                ply:SetPos(tr.Hit and (tr.HitPos - fwd * 14) or exitGoal)
                if escapedByStruggle then
                    ply:SetVelocity(fwd * 330 + Vector(0, 0, 180))
                    if TBMG_NotifyEvent then
                        TBMG_NotifyEvent(ply, "[Civilian Gobbler] You pushed him off and broke free!")
                    end
                end
            end
        end
    end

    if not self.IsDead and not swallowedWhole then
        self.NextGrabTime = CurTime() + 3.2
        if escapedByStruggle then
            self:SetFlinchEnd(CurTime() + 0.75)
            self:EmitGobblerVoice("pain0" .. math.random(1, 5) .. ".wav", 88, 104)
        end
    end
end

function ENT:CompleteSwallowPlayer(ply)
    if not IsValid(ply) or not ply:Alive() or not BARNACLE_GIANT then
        self:ReleaseGrabbedPlayer(false, false)
        return false
    end

    -- Release grapple & restore player's head/arm bones to normal BEFORE entering stomach!
    self:ReleaseGrabbedPlayer(false, true)
    ply:SetMoveType(MOVETYPE_WALK)

    local sw = BARNACLE_GIANT.BeginGrab(ply, self)
    if not sw then
        ply.TBMG_GobblerImmuneUntil = CurTime() + 2.5
        return false
    end

    local stomach  = self:CreateStomachChamber()
    local largeCnt = self:GetCapacityCounts()
    self:EmitSound("npc/barnacle/barnacle_crunch2.wav", 94, math.random(84, 96), 1.0, CHAN_WEAPON)
    self:EmitSound("npc/barnacle/barnacle_gulp1.wav", 96, math.random(80, 92), 1.0, CHAN_VOICE)

    if TBMG_SendGuide then
        TBMG_SendGuide(ply, "[Civilian Gobbler] You were swallowed whole! Punch with Fists to force him to spit you out!")
    end
    BARNACLE_GIANT.EmitCaption(self, "[Civilian Gobbler gulp!]", 2.8, 1200, "255,110,85", "gobbler_gulp", 0.5)
    BARNACLE_GIANT.EnterEatenState(ply, self, stomach, largeCnt)
    self.NextGrabTime = CurTime() + 2.0
    return true
end

function ENT:SwallowNPC(npc)
    if not IsValid(npc) or not BARNACLE_GIANT then return false end
    local sw = BARNACLE_GIANT.BeginNPCGrab(npc, self)
    if not sw then return false end
    local stomach = self:CreateStomachChamber()
    self:EmitSound("npc/barnacle/barnacle_crunch2.wav", 92, math.random(86, 98), 0.95, CHAN_WEAPON)
    self:EmitSound("npc/barnacle/barnacle_gulp1.wav", 94, math.random(82, 94), 0.95, CHAN_VOICE)
    BARNACLE_GIANT.EmitCaption(self, "[Civilian Gobbler gulp]", 2.4, 1100, "255,120,90", "gobbler_gulp_npc", 1.2)
    BARNACLE_GIANT.EnterNPCEaten(npc, self, stomach)
    self.NextGrabTime = CurTime() + 1.8
    return true
end

function ENT:OnGrabStruggleInput(ply)
    if self.IsDead or not IsValid(self.GrabbedPlayer) or self.GrabbedPlayer ~= ply then return end
    local now = CurTime()
    if now < (self.NextGrabStruggle or 0) then return end
    self.NextGrabStruggle = now + 0.11

    local cnt = self:GetGrabStruggle() + 1
    self:SetGrabStruggle(cnt)
    self:SetPushBurstUntil(now + 0.22)
    self:SetFlinchEnd(now + 0.18)
    self:EmitSound("physics/body/body_medium_impact_soft" .. math.random(1, 7) .. ".wav", 86, math.random(96, 114), 0.92, CHAN_AUTO)
    ply:ViewPunch(Angle(-4.5, math.Rand(-5.5, 5.5), 0))

    if cnt >= GRAB_STRUGGLES_NEEDED then
        self:ReleaseGrabbedPlayer(true, false)
    end
end

-- ============================================================================
-- 2. GIANT-HEAD 150-DAMAGE BITE (Global Eating DISABLED!)
--    Suddenly inflates head to GIANT size, chomps for exact 150 DMG
--    (armored players survive!), then shrinks head right back to normal!
-- ============================================================================

function ENT:StartGiantHeadBite(ply)
    if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return false end
    local now = CurTime()
    if now < (self.NextBiteTime or 0) then return false end

    self.NextBiteTime      = now + BITE_COOLDOWN
    self.PendingBiteTarget = ply
    self.PendingBiteAt     = now + BITE_WINDUP_SEC
    self:SetBiteAnimStart(now)

    self:EmitSound("npc/barnacle/barnacle_pull2.wav", 90, math.random(76, 88), 0.95, CHAN_AUTO)
    if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
        BARNACLE_GIANT.EmitCaption(self, "[Civilian Gobbler giant chomp!]", 2.2, 1100, "255,95,85", "gobbler_bite", 1.2)
    end
    return true
end

function ENT:ExecuteGiantHeadBite()
    local ply = self.PendingBiteTarget
    self.PendingBiteTarget = NULL
    self.PendingBiteAt     = 0
    if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return end
    if ply:GetPos():DistToSqr(self:GetPos()) > (138 * 138) then return end

    self:EmitSound("npc/barnacle/barnacle_crunch2.wav", 96, math.random(76, 88), 1.0, CHAN_WEAPON)
    self:EmitSound("physics/flesh/flesh_squishy_impact_hard" .. math.random(1, 4) .. ".wav", 92, math.random(86, 100), 0.95, CHAN_AUTO)

    local hitPos = ply:WorldSpaceCenter() + Vector(0, 0, 10)
    local ed = EffectData()
    ed:SetOrigin(hitPos)
    util.Effect("BloodImpact", ed, true, true)

    local dmg = DamageInfo()
    dmg:SetDamage(BITE_DAMAGE) -- Exact 150 damage (unarmored 100 HP dies; HL2 suit armor absorbs 80% so armored players survive!)
    dmg:SetDamageType(DMG_SLASH)
    dmg:SetAttacker(self)
    dmg:SetInflictor(self)
    dmg:SetDamagePosition(hitPos)
    dmg:SetDamageForce((ply:GetPos() - self:GetPos()):GetNormalized() * 14000 + Vector(0, 0, 4500))
    ply:TakeDamageInfo(dmg)
    ply:ViewPunch(Angle(18, math.Rand(-14, 14), math.Rand(-10, 10)))
end

-- ============================================================================
-- 3. GLOBAL SAFETY HOOKS (Struggle Input + Zero Stuck Shrunk Heads!)
-- ============================================================================

hook.Add("KeyPress", "TBMG_CivilianGobblerStruggle", function(ply, key)
    if key ~= IN_ATTACK and key ~= IN_ATTACK2 and key ~= IN_USE and key ~= IN_JUMP and key ~= IN_RELOAD then return end
    if not IsValid(ply) or not ply:Alive() or not ply:GetNWBool("TBMG_GobblerGrabbed", false) then return end
    local grabber = ply:GetNWEntity("TBMG_GobblerGrabber", NULL)
    if IsValid(grabber) and grabber.OnGrabStruggleInput then
        grabber:OnGrabStruggleInput(ply)
    end
end)

local function ClearCivilianGobblerGrab(ply)
    if not IsValid(ply) then return end
    if ply:GetNWBool("TBMG_GobblerGrabbed", false) then
        local grabber = ply:GetNWEntity("TBMG_GobblerGrabber", NULL)
        if IsValid(grabber) and grabber.ReleaseGrabbedPlayer then
            grabber:ReleaseGrabbedPlayer(false, false)
        else
            ply:SetNWBool("TBMG_GobblerGrabbed", false)
            ply:SetNWEntity("TBMG_GobblerGrabber", NULL)
            ResetPlayerGobblerBones(ply)
        end
    end
end

hook.Add("PlayerDeath",       "TBMG_CivilianGobblerReleaseOnDeath",       ClearCivilianGobblerGrab)
hook.Add("PlayerSilentDeath", "TBMG_CivilianGobblerReleaseOnSilentDeath", ClearCivilianGobblerGrab)

hook.Add("PlayerSpawn", "TBMG_CivilianGobblerResetBonesOnSpawn", function(ply)
    if not IsValid(ply) then return end
    ply:SetNWBool("TBMG_GobblerGrabbed", false)
    ply:SetNWEntity("TBMG_GobblerGrabber", NULL)
    ResetPlayerGobblerBones(ply)
end)

hook.Add("PlayerDisconnected", "TBMG_CivilianGobblerReleaseOnDisc", function(ply)
    if not IsValid(ply) then return end
    local grabber = ply:GetNWEntity("TBMG_GobblerGrabber", NULL)
    if IsValid(grabber) and grabber.GrabbedPlayer == ply then
        grabber.GrabbedPlayer = NULL
        grabber:SetGrabbedPlayer(NULL)
        grabber:SetGrabStartTime(0)
        grabber:SetGrabStruggle(0)
    end
end)

-- ============================================================================
-- 4. PREY DETECTION & MAIN AI THINK LOOP
-- ============================================================================

function ENT:FindNearestPrey(pos, maxDist)
    local best, bestD2 = nil, maxDist * maxDist
    local now = CurTime()
    local eatOn = BARNACLE_GIANT and BARNACLE_GIANT.IsPlayerEatingEnabled()
    local ignorePly = TBMG_IgnorePlayers and TBMG_IgnorePlayers() or false

    for _, ent in ipairs(ents.FindInSphere(pos, maxDist)) do
        if IsValid(ent) and ent ~= self and ent ~= self.Bullseye then
            local validTarget = false
            if ent:IsPlayer() then
                if (not ignorePly) and ent:Alive() and not ent:InVehicle() and ent:GetMoveType() ~= MOVETYPE_NOCLIP then
                    if not ent:GetNWBool("TBMG_GobblerGrabbed", false)
                        and not (BARNACLE_GIANT and BARNACLE_GIANT.IsPlayerTrappedAnywhere and BARNACLE_GIANT.IsPlayerTrappedAnywhere(ent))
                        and not (BARNACLE_GIANT and BARNACLE_GIANT.IsPlayerSwallowed(ent))
                    then
                        local hiddenInBush = ent:GetNWBool("TBMG_HiddenInBush", false)
                            and not (ent.TBMG_BushExposedBy and ent.TBMG_BushExposedBy[self])
                        if not hiddenInBush then
                            if eatOn then
                                validTarget = (now >= (ent.TBMG_GobblerImmuneUntil or 0)) and self:HasCapacityFor(ent)
                            else
                                validTarget = true -- Global Eating OFF -> still chases to giant-head bite!
                            end
                        end
                    end
                end
            elseif TBMG_IsNPC(ent) and BARNACLE_GIANT and BARNACLE_GIANT.CanGrabNPC(ent, self) then
                validTarget = true
            end

            if validTarget then
                local d2 = ent:GetPos():DistToSqr(pos)
                if d2 < bestD2 then
                    local tr = util.TraceLine({
                        start  = pos + Vector(0, 0, 54),
                        endpos = ent:WorldSpaceCenter(),
                        filter = { self, self.Bullseye, ent },
                        mask   = MASK_SOLID_BRUSHONLY,
                    })
                    if not tr.Hit then
                        bestD2 = d2
                        best   = ent
                    end
                end
            end
        end
    end
    return best, math.sqrt(bestD2)
end

function ENT:Think()
    if self.IsDead then return end
    local now = CurTime()

    if TBMG_IsAIDisabled and TBMG_IsAIDisabled() then
        self:SetMoveSpeed(0)
        self:PlayGobblerSequence("idle_subtle")
        self:NextThink(now + 0.25)
        return true
    end

    local dt  = 0.04
    local pos = self:GetPos()

    if IsValid(self.Bullseye) then
        self.Bullseye:SetPos(pos + Vector(0, 0, 56))
    end

    -- Execute scheduled giant-head chomp hit right at peak jaw snap!
    if IsValid(self.PendingBiteTarget) and now >= (self.PendingBiteAt or 0) then
        self:ExecuteGiantHeadBite()
    end

    -- 1. Active Face-to-Face Grab & Push-Struggle Grapple Loop
    if IsValid(self.GrabbedPlayer) then
        local victim = self.GrabbedPlayer
        if not victim:Alive() or not victim:GetNWBool("TBMG_GobblerGrabbed", false) then
            self:ReleaseGrabbedPlayer(false, false)
        else
            local grabStart = self:GetGrabStartTime()
            local elapsed   = now - grabStart
            local swallowProgress = math.Clamp(elapsed / GRAB_SWALLOW_DURATION, 0, 1)

            self:SetMoveSpeed(0)
            self:SetIsChasing(true)
            self:PlayGobblerSequence("idle_subtle", 1.0)

            -- Keep full-size player standing right in front of the Gobbler, pushing back!
            local baseAng = Angle(0, self.WalkYaw or 0, 0)
            local fwd     = baseAng:Forward()
            local right   = baseAng:Right()
            local pushExtra = (now < (self:GetPushBurstUntil() or 0)) and 9.0 or 0.0
            local struggleSway = math.sin(now * 16) * 2.8
            -- Pulls player gradually closer as swallow timer nears 100%, pushed back when player mashes!
            local sepDist = Lerp(swallowProgress, 33, 21) + pushExtra
            local holdGoal = pos + fwd * sepDist + right * struggleSway

            local trHold = util.TraceHull({
                start  = pos + Vector(0, 0, 12),
                endpos = holdGoal,
                mins   = Vector(-16, -16, 0),
                maxs   = Vector(16, 16, 72),
                filter = { self, self.Bullseye, victim },
                mask   = MASK_PLAYERSOLID,
            })
            victim:SetPos(trHold.Hit and (trHold.HitPos - fwd * 6) or holdGoal)
            victim:SetMoveType(MOVETYPE_NONE)
            victim:SetVelocity(Vector(0, 0, 0))
            ApplyPlayerHeadShrinkServer(victim, true)

            -- Keep victim facing right toward the Gobbler so the pushing-against-NPC animation lines up cleanly!
            local faceAng = (pos - victim:GetPos()):Angle()
            victim:SetEyeAngles(Angle(math.Clamp(faceAng.p, -25, 25), faceAng.y, 0))
            self:SetAngles(Angle(0, self.WalkYaw or 0, 0))

            if elapsed >= GRAB_SWALLOW_DURATION then
                if BARNACLE_GIANT and BARNACLE_GIANT.IsPlayerEatingEnabled() then
                    self:CompleteSwallowPlayer(victim)
                else
                    self:ReleaseGrabbedPlayer(false, false)
                    self:StartGiantHeadBite(victim)
                end
            end

            self:NextThink(now + 0.025)
            return true
        end
    end

    -- Make nearby armed NPCs & MCPD officers treat Civilian Gobbler as hostile when he's hunting!
    if now >= (self.NextRelRefresh or 0) and IsValid(self.Bullseye) then
        self.NextRelRefresh = now + 1.5
        for _, npc in ipairs(ents.FindInSphere(pos, 1100)) do
            if IsValid(npc) and npc:IsNPC() and npc ~= self.Bullseye and npc:Health() > 0 and not npc.BG_BullseyeOwner then
                if npc.IsMCPDUnit or npc:GetClass() == "npc_metropolice" or npc:GetClass() == "npc_combine_s" then
                    npc:AddEntityRelationship(self.Bullseye, D_HT, 90)
                end
            end
        end
    end

    -- Brief pause while mid-bite animation finishes
    local midBite = (now - (self:GetBiteAnimStart() or 0)) < (BITE_TOTAL_SEC * 0.72)

    local prey, dist = self:FindNearestPrey(pos, 1250)
    local speed = 0

    if IsValid(prey) then
        self:SetIsChasing(true)
        self.TargetYaw = (prey:GetPos() - pos):Angle().y

        if now >= (self.NextVoiceTime or 0) then
            self.NextVoiceTime = now + math.Rand(4.0, 7.0)
            local clip = HUNGRY_VOICE_CLIPS[math.random(1, #HUNGRY_VOICE_CLIPS)]
            self:EmitGobblerVoice(clip, 90, 106)
        end

        if midBite then
            speed = 45
        elseif dist <= 78 and math.abs(prey:GetPos().z - pos.z) <= 84 then
            if prey:IsPlayer() then
                local eatOn = BARNACLE_GIANT and BARNACLE_GIANT.IsPlayerEatingEnabled()
                if eatOn then
                    if now >= (self.NextGrabTime or 0) then
                        self:BeginGobblerGrab(prey)
                    end
                else
                    self:StartGiantHeadBite(prey)
                end
            elseif now >= (self.NextGrabTime or 0) then
                self:SwallowNPC(prey)
            end
            speed = 0
        else
            speed = 232
        end
    else
        self:SetIsChasing(false)
        if now >= self.NextDecision then
            self.IsIdling = (math.random() < 0.28)
            self.NextDecision = now + math.Rand(2.4, 5.0)
            if not self.IsIdling then
                self.TargetYaw = self.WalkYaw + math.Rand(-115, 115)
            end
        end
        speed = self.IsIdling and 0 or 98
    end

    local yawDiff = math.AngleDifference(self.TargetYaw, self.WalkYaw)
    self.WalkYaw = self.WalkYaw + math.Clamp(yawDiff, -340 * dt, 340 * dt)
    self:SetAngles(Angle(0, self.WalkYaw, 0))

    local actualSpeed = 0
    if speed > 1 then
        local fwd  = Angle(0, self.WalkYaw, 0):Forward()
        local step = fwd * (speed * dt)
        local wallTr = util.TraceHull({
            start  = pos + Vector(0, 0, 20),
            endpos = pos + Vector(0, 0, 20) + fwd * 30,
            mins   = Vector(-16, -16, 0),
            maxs   = Vector( 16,  16, 52),
            filter = { self, self.Bullseye },
            mask   = MASK_NPCSOLID_BRUSHONLY,
        })
        if wallTr.Hit then
            self.TargetYaw = self.WalkYaw + (math.random() < 0.5 and 110 or -110)
        else
            local groundTr = util.TraceLine({
                start  = pos + step + Vector(0, 0, 38),
                endpos = pos + step - Vector(0, 0, 72),
                filter = { self, self.Bullseye },
                mask   = MASK_NPCSOLID_BRUSHONLY,
            })
            if groundTr.Hit and not groundTr.StartSolid then
                self:SetPos(groundTr.HitPos)
                actualSpeed = speed
            else
                self.TargetYaw = self.WalkYaw + 145
            end
        end
    end

    if actualSpeed > 165 then
        self:PlayGobblerSequence("run_all", 1.15)
    elseif actualSpeed > 15 then
        self:PlayGobblerSequence("walk_all", 1.05)
    else
        self:PlayGobblerSequence("idle_subtle", 1.0)
    end

    self:SetMoveSpeed(actualSpeed)
    self:NextThink(now + dt)
    return true
end
