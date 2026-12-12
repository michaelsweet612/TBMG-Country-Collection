AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

local PSTATE_IDLE        = 0
local PSTATE_COIL        = 1
local PSTATE_LUNGE       = 2
local PSTATE_SWALLOW     = 3
local PSTATE_DIGEST_IDLE = 4
local PSTATE_CHEWING     = 5
local PSTATE_SPIT_OUT    = 6
local PSTATE_DEAD        = 7
local PSTATE_RETRACT     = 8  -- Missed lunge -> retracts back smoothly!
local PSTATE_SPIT_ACID   = 9  -- Target too far -> spits native HL2 Antlion Worker `grenade_spit`!
local PSTATE_BURP        = 10 -- Surprise: satisfied burp + skull/bone regurgitation after digesting!

local function IsExplosiveBait(ent)
    if not IsValid(ent) then return false end
    local cls = ent:GetClass()
    if cls == "npc_grenade_frag" then return true end
    if cls == "prop_physics" or cls == "prop_physics_multiplayer" then
        local mdl = string.lower(ent:GetModel() or "")
        if string.find(mdl, "explosive", 1, true) or string.find(mdl, "gascan", 1, true) or string.find(mdl, "propane", 1, true) then
            return true
        end
    end
    return false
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
                self.Bullseye:SetPos(tr.HitPos + Vector(0, 0, 76))
            end
            return
        end
    end
end

function ENT:Initialize()
    local cfg = BARNACLE_GIANT and BARNACLE_GIANT.Config or {}
    local maxHP = cfg.PlantHealth or 450

    self.IsGiantBarnacle    = true
    self.IsDead             = false
    self.SwallowedLarge     = {} -- Up to 2 Players / regular NPCs
    self.SwallowedHeadcrabs = {} -- Up to 15 Headcrabs
    self.ActiveSwallowEnt   = nil
    self.SwallowingBomb     = false
    self.LungeTarget        = nil
    self.LungeWillMiss      = false
    self.AcidTarget         = nil
    self.AcidFired          = false
    self.Stomach            = nil
    self.Bullseye           = nil
    -- Wait patiently 3.0s after spawning so it doesn't immediately lunge in your face on spawn!
    self.CooldownUntil      = CurTime() + 3.0
    self.NextAcidSpit       = CurTime() + 3.5
    self.NextRelRefresh     = 0
    self.FirePanicDone      = false

    self:SetModel("models/hunter/misc/sphere175x175.mdl")
    self:SetSolid(SOLID_BBOX)
    self:SetMoveType(MOVETYPE_NONE)
    self:SetCollisionBounds(Vector(-46, -46, 0), Vector(46, 46, 152))
    self:SetCollisionGroup(COLLISION_GROUP_NONE)
    self:DrawShadow(true)

    self:SetMaxHealth(maxHP)
    self:SetHealth(maxHP)

    -- Per-Barnacle Hold-C Context Menu toggles
    self:SetNWBool("BG_OptEatNPCs",  true)
    self:SetNWBool("BG_OptAcidSpit", true)
    self:SetNWBool("BG_OptCanMiss",  true)

    self:SetPlantState(PSTATE_IDLE)
    self:SetStateStart(CurTime())
    self:SetAimYaw(self:GetAngles().y)
    self:SetSwallowProgress(0)
    self:SetPunchFlinchEnd(0)
    self:SetBellyFullness(0)
    self:SetStrikeTargetPos(self:GetPos() + self:GetForward() * 100 + Vector(0, 0, 50))

    self:CreateStomachChamber()
    -- Defer Bullseye past Sandbox's TryFixPropPosition() so its upward OBB trace NEVER buries the plant!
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

--- Spawns a hidden HL2 `npc_bullseye` inside the Plant Barnacle's torso so ALL combat NPCs
--- (Combine, Metrocops, Rebels, Father's Brother, MCPD, Zombies) actually SEE and SHOOT it!
function ENT:CreateNPCTargetBullseye()
    if IsValid(self.Bullseye) then return end

    local bull = ents.Create("npc_bullseye")
    if not IsValid(bull) then return end

    bull:SetPos(self:GetPos() + Vector(0, 0, 76))
    bull:SetAngles(self:GetAngles())
    bull:SetKeyValue("spawnflags", "65536") -- Not Solid (bullets still hit Plant Barnacle & bullseye)
    bull:SetKeyValue("health", "99999")
    bull:Spawn()
    bull:Activate()
    bull:SetNoDraw(true)
    bull:SetHealth(99999)
    bull:SetMaxHealth(99999)
    bull.BG_BullseyeOwner = self
    bull.DoNotDuplicate   = true

    self.Bullseye = bull
    self:RefreshNPCHostility()
end

function ENT:RefreshNPCHostility()
    if self.IsDead or not IsValid(self.Bullseye) then return end
    local bull = self.Bullseye
    local pos = self:GetPos()

    for _, npc in ipairs(ents.FindInSphere(pos, 1600)) do
        if IsValid(npc) and npc:IsNPC() and npc ~= bull and npc:Health() > 0 then
            if not BARNACLE_GIANT.IsNPCSwallowed(npc) and not npc.BG_BullseyeOwner then
                local cls = npc:GetClass()
                if cls ~= "npc_barnacle" and cls ~= "npc_bullseye" then
                    npc:AddEntityRelationship(bull, D_HT, 95)
                    if npc:GetPos():DistToSqr(pos) <= (950 * 950) and not IsValid(npc:GetEnemy()) then
                        npc:UpdateEnemyMemory(bull, bull:GetPos())
                    end
                end
            end
        end
    end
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

-- ============================================================================
-- MULTI-VICTIM CAPACITY HELPERS (MAX 2 PLAYERS/NPCs + MAX 15 HEADCRABS!)
-- ============================================================================

function ENT:PruneSwallowedLists()
    for ent, _ in pairs(self.SwallowedLarge) do
        local ok = IsValid(ent) and ((ent:IsPlayer() and ent:Alive()) or (TBMG_IsNPC(ent) and ent:Health() > 0))
        if not ok then self.SwallowedLarge[ent] = nil end
    end
    for ent, _ in pairs(self.SwallowedHeadcrabs) do
        if not IsValid(ent) or ent:Health() <= 0 then
            self.SwallowedHeadcrabs[ent] = nil
        end
    end
end

function ENT:GetCapacityCounts()
    self:PruneSwallowedLists()
    local large = table.Count(self.SwallowedLarge)
    local crabs = table.Count(self.SwallowedHeadcrabs)
    return large, crabs
end

function ENT:HasCapacityFor(ent)
    if not IsValid(ent) then return false end
    local cfg = BARNACLE_GIANT and BARNACLE_GIANT.Config or {}
    local large, crabs = self:GetCapacityCounts()
    if TBMG_IsNPC(ent) and BARNACLE_GIANT.IsHeadcrabClass(ent:GetClass()) then
        return crabs < (cfg.MaxHeadcrabCapacity or 15)
    else
        return large < (cfg.MaxLargeCapacity or 2)
    end
end

function ENT:IsCompletelyFull()
    local cfg = BARNACLE_GIANT and BARNACLE_GIANT.Config or {}
    local large, crabs = self:GetCapacityCounts()
    return large >= (cfg.MaxLargeCapacity or 2) and crabs >= (cfg.MaxHeadcrabCapacity or 15)
end

function ENT:UpdateBellyFullness()
    local cfg = BARNACLE_GIANT and BARNACLE_GIANT.Config or {}
    local large, crabs = self:GetCapacityCounts()
    local full = math.Clamp((large / (cfg.MaxLargeCapacity or 2)) * 0.85 + (crabs / (cfg.MaxHeadcrabCapacity or 15)) * 0.55, 0, 1.25)
    self:SetBellyFullness(full)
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

function ENT:UnregisterSwallowedVictim(ent, diedInside)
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
    local list = {}
    for ent, _ in pairs(self.SwallowedLarge) do list[#list + 1] = ent end
    for ent, _ in pairs(self.SwallowedHeadcrabs) do list[#list + 1] = ent end
    return list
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

-- ============================================================================
-- TRANSFORMS, CHEW/BURP/ESCAPE CALLBACKS, & SURPRISE BONE SPIT-OUT!
-- ============================================================================

function ENT:GetMouthHoldPos()
    local yawRad = math.rad(self:GetAimYaw())
    return self:GetPos() + Vector(math.cos(yawRad) * 44, math.sin(yawRad) * 44, 118)
end

function ENT:GetSpitOutTransform()
    local yawRad = math.rad(self:GetAimYaw())
    local fwd = Vector(math.cos(yawRad), math.sin(yawRad), 0)
    local startPos = self:GetPos() + Vector(0, 0, 62)
    local desired  = self:GetPos() + fwd * 120 + Vector(0, 0, 26)

    local tr = util.TraceHull({
        start  = startPos,
        endpos = desired,
        mins   = Vector(-16, -16, 0),
        maxs   = Vector(16, 16, 72),
        filter = { self, self.Bullseye },
        mask   = MASK_PLAYERSOLID,
    })

    local exitPos = tr.Hit and (tr.HitPos - fwd * 18) or desired
    local floorTr = util.TraceHull({
        start  = exitPos + Vector(0, 0, 32),
        endpos = exitPos - Vector(0, 0, 96),
        mins   = Vector(-16, -16, 0),
        maxs   = Vector(16, 16, 72),
        filter = { self, self.Bullseye },
        mask   = MASK_PLAYERSOLID,
    })
    if floorTr.Hit and not floorTr.StartSolid then
        exitPos = floorTr.HitPos + Vector(0, 0, 6)
    end

    local ejectVel = fwd * 310 + Vector(0, 0, 180)
    return exitPos, ejectVel
end

function ENT:SetState(newState)
    self:SetPlantState(newState)
    self:SetStateStart(CurTime())
end

function ENT:OnChewStart()
    if self.IsDead then return end
    local st = self:GetPlantState()
    if st == PSTATE_IDLE or st == PSTATE_DIGEST_IDLE then
        self:SetState(PSTATE_CHEWING)
    end
end

function ENT:OnChewStop()
    if self.IsDead then return end
    if self:GetPlantState() == PSTATE_CHEWING then
        self:SetState(PSTATE_IDLE)
    end
end

function ENT:OnVictimPunch()
    if self.IsDead then return end
    self:SetPunchFlinchEnd(CurTime() + 0.35)
end

function ENT:OnVictimEscaped()
    if self.IsDead then return end
    self.CooldownUntil = CurTime() + 1.1
    self:SetSwallowProgress(0)
    self:SetState(PSTATE_SPIT_OUT)
    timer.Simple(0.95, function()
        if IsValid(self) and not self.IsDead and self:GetPlantState() == PSTATE_SPIT_OUT then
            self:SetState(PSTATE_IDLE)
        end
    end)
end

--- Surprise: After fully digesting a large victim, belches loudly & spits out HL2 skull & rib bones!
function ENT:OnVictimFullyDigested(wasLarge)
    if self.IsDead or not wasLarge then return end
    local cfg = BARNACLE_GIANT and BARNACLE_GIANT.Config or {}

    self:EmitSound(BARNACLE_GIANT.PickRandom(cfg.Sounds.gulp), 94, 68, 1.0, CHAN_VOICE)
    BARNACLE_GIANT.EmitCaption(self, "[Plant Barnacle belches & spits out bones]", 2.8, 1150, "240,210,130", "plant_burp", 1.5)
    if self:GetPlantState() == PSTATE_IDLE or self:GetPlantState() == PSTATE_DIGEST_IDLE or self:GetPlantState() == PSTATE_CHEWING then
        self:SetState(PSTATE_BURP)
        timer.Simple(1.05, function()
            if IsValid(self) and not self.IsDead and self:GetPlantState() == PSTATE_BURP then
                self:SetState(PSTATE_IDLE)
            end
        end)
    end

    local mouth = self:GetMouthHoldPos()
    local yawRad = math.rad(self:GetAimYaw())
    local fwd = Vector(math.cos(yawRad), math.sin(yawRad), 0)

    for i = 1, 3 do
        local mdl = cfg.BoneGibModels[((i - 1) % #cfg.BoneGibModels) + 1]
        local bone = ents.Create("prop_physics")
        if IsValid(bone) then
            bone:SetModel(mdl)
            bone:SetPos(mouth + fwd * 18 + Vector(math.Rand(-10, 10), math.Rand(-10, 10), math.Rand(-4, 8)))
            bone:SetAngles(AngleRand())
            bone:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
            bone:Spawn()
            bone:Activate()
            local phys = bone:GetPhysicsObject()
            if IsValid(phys) then
                phys:SetVelocity(fwd * math.Rand(170, 290) + Vector(math.Rand(-70, 70), math.Rand(-70, 70), math.Rand(60, 150)))
                phys:AddAngleVelocity(VectorRand() * 260)
            end
            timer.Simple(18, function()
                if IsValid(bone) then bone:Remove() end
            end)
        end
    end
end

-- ============================================================================
-- OUTSIDE DAMAGE, FIRE PANIC VOMIT, & EXPLOSIVE BARREL DETONATION!
-- ============================================================================

function ENT:OnTakeDamage(dmginfo)
    if self.IsDead then return end

    local dmg = dmginfo:GetDamage()
    if dmg <= 0 then return end

    -- Immune to its own Antlion acid spit splash damage!
    local atk = dmginfo:GetAttacker()
    local inf = dmginfo:GetInflictor()
    if (IsValid(inf) and inf:GetClass() == "grenade_spit" and (inf:GetOwner() == self or atk == self))
        or ((atk == self or atk == self.Bullseye or inf == self) and not dmginfo:IsDamageType(DMG_BLAST))
    then
        dmginfo:SetDamage(0)
        return
    end

    -- Surprise: Setting the Plant Barnacle on fire makes it panic & vomit everyone inside out!
    if (dmginfo:IsDamageType(DMG_BURN) or self:IsOnFire()) and not self.FirePanicDone then
        local large, crabs = self:GetCapacityCounts()
        if large > 0 or crabs > 0 then
            self.FirePanicDone = true
            BARNACLE_GIANT.EmitCaption(self, "[Plant Barnacle panics from fire & spits everyone out!]", 2.8, 1200, "255,130,95", "fire_panic", 2.0)
            self:ForceSpitOutAll()
            timer.Simple(4.0, function()
                if IsValid(self) then self.FirePanicDone = false end
            end)
        end
    end

    local newHP = self:Health() - dmg
    self:SetHealth(newHP)
    self:SetPunchFlinchEnd(CurTime() + 0.25)

    local ed = EffectData()
    ed:SetOrigin(dmginfo:GetDamagePosition())
    ed:SetColor(1)
    util.Effect("BloodImpact", ed, true, true)

    if newHP <= 0 then
        self:DiePlant(false)
    end
end

function ENT:DiePlant(explodedFromInside)
    if self.IsDead then return end
    self.IsDead = true
    self:SetState(PSTATE_DEAD)
    self:SetSolid(SOLID_NONE)

    if IsValid(self.Bullseye) then
        self.Bullseye:Remove()
        self.Bullseye = nil
    end

    for _, v in ipairs(self:GetAllSwallowed()) do
        BARNACLE_GIANT.ReleaseAnyVictim(v, false, false)
    end
    self.SwallowedLarge     = {}
    self.SwallowedHeadcrabs = {}

    if IsValid(self.Stomach) then
        self.Stomach:Remove()
        self.Stomach = nil
    end

    local cfg = BARNACLE_GIANT and BARNACLE_GIANT.Config or {}
    self:EmitSound(BARNACLE_GIANT.PickRandom(cfg.Sounds.die), 94, math.random(82, 95), 1.0, CHAN_VOICE)

    if explodedFromInside then
        BARNACLE_GIANT.EmitCaption(self, "[Plant Barnacle explodes from the inside!]", 3.2, 1650, "255,155,85")
        local expPos = self:GetPos() + Vector(0, 0, 44)
        local expl = ents.Create("env_explosion")
        if IsValid(expl) then
            expl:SetPos(expPos)
            expl:SetKeyValue("iMagnitude", "110")
            expl:Spawn()
            expl:Fire("Explode", "", 0)
        end
        self:EmitSound(cfg.Sounds.explode, 100, 100, 1.0, CHAN_AUTO)
        self:Remove()
        return
    end

    BARNACLE_GIANT.EmitCaption(self, "[Plant Barnacle death groan]", 2.8, 1250, "240,210,130")

    timer.Simple(4.8, function()
        if IsValid(self) then self:Remove() end
    end)
end

function ENT:OnRemove()
    if IsValid(self.Bullseye) then
        self.Bullseye:Remove()
        self.Bullseye = nil
    end
    for _, v in ipairs(self:GetAllSwallowed()) do
        BARNACLE_GIANT.ReleaseAnyVictim(v, false, false)
    end
    if IsValid(self.Stomach) then
        self.Stomach:Remove()
        self.Stomach = nil
    end
end

-- ============================================================================
-- TARGET FINDING & NATIVE HL2 ANTLION WORKER ACID SPIT (`grenade_spit`)
-- ============================================================================

function ENT:FindNearestPrey(maxRange)
    local pos = self:GetPos()
    local eyeOrigin = pos + Vector(0, 0, 112)
    local best, bestDist = nil, maxRange + 1

    for _, ent in ipairs(ents.FindInSphere(pos, maxRange)) do
        local isBait = (not self.SwallowingBomb) and IsExplosiveBait(ent) and pos:DistToSqr(ent:GetPos()) <= (215 * 215)
        if isBait or BARNACLE_GIANT.CanGrabTarget(ent, self) then
            local d = pos:Distance(ent:GetPos())
            if d < bestDist then
                local tr = util.TraceLine({
                    start  = eyeOrigin,
                    endpos = ent:WorldSpaceCenter(),
                    filter = { self, self.Bullseye, ent },
                    mask   = MASK_SOLID_BRUSHONLY,
                })
                if not tr.Hit then
                    bestDist = d
                    best = ent
                end
            end
        end
    end
    return best, bestDist
end

--- Launches the REAL built-in Half-Life 2 Antlion Worker acid spit (`grenade_spit`)!
function ENT:LaunchHL2AntlionAcid(target)
    if not IsValid(target) then return end
    local cfg = BARNACLE_GIANT and BARNACLE_GIANT.Config or {}

    local startPos = self:GetMouthHoldPos() + Vector(0, 0, 8)
    local tgtPos   = target:WorldSpaceCenter()
    if target:IsPlayer() or TBMG_IsNPC(target) then
        tgtPos = tgtPos + target:GetVelocity() * 0.22
    end

    self:EmitSound(BARNACLE_GIANT.PickRandom(cfg.Sounds.acid_spit), 94, math.random(88, 102), 1.0, CHAN_WEAPON)
    BARNACLE_GIANT.EmitCaption(self, "[Plant Barnacle acid spit sound]", 2.4, 1250, "175,235,140", "acid_spit", 1.5)

    local gravity = 600
    local diff = tgtPos - startPos
    local horizDist = Vector(diff.x, diff.y, 0):Length()
    local flightTime = math.Clamp(horizDist / 740, 0.42, 1.35)

    -- Authentic Antlion Worker burst (2-3 arcing HL2 `grenade_spit` globs!)
    local count = math.random(2, 3)
    for i = 1, count do
        local spit = ents.Create("grenade_spit")
        if IsValid(spit) then
            local spread = (i == 1) and Vector(0, 0, 0) or Vector(math.Rand(-55, 55), math.Rand(-55, 55), math.Rand(-10, 30))
            local aim = (tgtPos + spread) - startPos
            local vx = aim.x / flightTime
            local vy = aim.y / flightTime
            local vz = (aim.z + 0.5 * gravity * flightTime * flightTime) / flightTime
            local launchVel = Vector(vx, vy, math.Clamp(vz, 90, 620))

            spit:SetPos(startPos + Vector(math.Rand(-5, 5), math.Rand(-5, 5), 0))
            spit:SetOwner(self)
            spit:SetSaveValue("m_flDamage", 15)
            spit:Spawn()
            spit:Activate()

            local phys = spit:GetPhysicsObject()
            if IsValid(phys) then
                phys:SetVelocity(launchVel)
            else
                spit:SetVelocity(launchVel)
            end
        end
    end
end

function ENT:CanAcidSpitNow()
    local cv = GetConVar("barnacle_acid_spit")
    if cv and not cv:GetBool() then return false end
    return self:GetNWBool("BG_OptAcidSpit", true)
end

function ENT:CanMissLunge()
    local cv = GetConVar("barnacle_can_miss")
    if cv and not cv:GetBool() then return false end
    return self:GetNWBool("BG_OptCanMiss", true)
end

function ENT:RollLungeMiss(prey)
    if not self:CanMissLunge() then return false end
    if IsExplosiveBait(prey) then return false end

    local cfg = BARNACLE_GIANT and BARNACLE_GIANT.Config or {}
    -- Point-blank safety: if prey is crouching/standing right next to the Plant Barnacle, NEVER miss!
    local pbDist = cfg.PointBlankNoMissDist or 125
    if IsValid(prey) and self:GetPos():DistToSqr(prey:GetPos()) <= (pbDist * pbDist) then
        return false
    end

    local eatChance
    if prey:IsPlayer() then
        eatChance = cfg.PlayerEatChance or 0.70 -- 70% hit / 30% miss
    elseif TBMG_IsNPC(prey) and BARNACLE_GIANT.IsHeadcrabClass(prey:GetClass()) then
        eatChance = cfg.HeadcrabEatChance or 0.90
    else
        eatChance = cfg.NPCEatChance or 0.80 -- 80% hit / 20% miss on NPCs
    end
    return math.random() >= eatChance
end

-- ============================================================================
-- MAIN THINK LOOP
-- ============================================================================

function ENT:Think()

    if TBMG_IsAIDisabled and TBMG_IsAIDisabled() then
        self:NextThink(CurTime() + 0.25)
        return true
    end
    local now = CurTime()
    local cfg = BARNACLE_GIANT and BARNACLE_GIANT.Config or {}

    if self.IsDead then
        self:NextThink(now + 0.1)
        return true
    end

    -- Keep nearby combat NPCs aware of our hidden `npc_bullseye` so they shoot us!
    if now >= (self.NextRelRefresh or 0) then
        self.NextRelRefresh = now + 1.4
        self:RefreshNPCHostility()
    end

    -- Fire panic check even if ignited via igniter/fire entity
    if self:IsOnFire() and not self.FirePanicDone then
        local large, crabs = self:GetCapacityCounts()
        if large > 0 or crabs > 0 then
            self.FirePanicDone = true
            BARNACLE_GIANT.EmitCaption(self, "[Plant Barnacle panics from fire & spits everyone out!]", 2.8, 1200, "255,130,95", "fire_panic", 2.0)
            self:ForceSpitOutAll()
            timer.Simple(4.0, function()
                if IsValid(self) then self.FirePanicDone = false end
            end)
        end
    end

    local st = self:GetPlantState()
    local elapsed = now - (self:GetStateStart() or now)

    if st == PSTATE_IDLE or st == PSTATE_DIGEST_IDLE then
        local maxSearch = cfg.PlantAcidMaxRange or 980
        local prey, dist = self:FindNearestPrey(maxSearch)

        if IsValid(prey) then
            local targetYaw = (prey:GetPos() - self:GetPos()):Angle().y
            self:SetAimYaw(math.ApproachAngle(self:GetAimYaw(), targetYaw, 7.5))

            local lungeRange = cfg.PlantLungeRange or 240
            local zDiff = math.abs(prey:GetPos().z - self:GetPos().z)
            local isBait = IsExplosiveBait(prey)
            local canEatThis = isBait or self:HasCapacityFor(prey)

            if canEatThis and dist <= lungeRange and zDiff <= 135 and now >= (self.CooldownUntil or 0) then
                -- Close ambush range -> coil & lunge!
                self.LungeTarget   = prey
                self.LungeWillMiss = self:RollLungeMiss(prey)

                local strikePos = prey:WorldSpaceCenter()
                if self.LungeWillMiss then
                    local sideSign = (math.random() < 0.5) and 1 or -1
                    local toPrey = (strikePos - self:GetPos()):GetNormalized()
                    local sideVec = toPrey:Cross(Vector(0, 0, 1)):GetNormalized()
                    strikePos = strikePos + sideVec * (60 * sideSign) - toPrey * 22
                end

                self:SetStrikeTargetPos(strikePos)
                self:SetState(PSTATE_COIL)
                self:EmitSound(BARNACLE_GIANT.PickRandom(cfg.Sounds.bark), 90, math.random(84, 96), 1.0, CHAN_VOICE)
                BARNACLE_GIANT.EmitCaption(self, "[Plant Barnacle coiling to attack]", 2.0, 1100, "255,180,95", "plant_coil", 0.8)

            elseif not isBait and dist >= (cfg.PlantAcidMinRange or 255) and dist <= maxSearch
                and self:CanAcidSpitNow() and now >= (self.NextAcidSpit or 0)
            then
                -- Too far to lunge -> spit native HL2 Antlion Worker `grenade_spit`!
                self.AcidTarget   = prey
                self.AcidFired    = false
                self.NextAcidSpit = now + math.Rand(cfg.PlantAcidCooldownMin or 3.2, cfg.PlantAcidCooldownMax or 4.6)
                self:SetStrikeTargetPos(prey:WorldSpaceCenter())
                self:SetState(PSTATE_SPIT_ACID)
            end
        end

    elseif st == PSTATE_COIL then
        -- Lock strictly onto the LAST standing spot after brief 0.12s windup (NO aimbot tracking!)
        local tgt = self.LungeTarget
        local validTgt = IsValid(tgt) and (IsExplosiveBait(tgt) or BARNACLE_GIANT.CanGrabTarget(tgt, self))
        if elapsed <= 0.12 and validTgt and not self.LungeWillMiss then
            self:SetAimYaw((tgt:GetPos() - self:GetPos()):Angle().y)
            self:SetStrikeTargetPos(tgt:WorldSpaceCenter())
        end

        local coilDur = math.max(0.48, cfg.PlantCoilDuration or 0.48)
        if elapsed >= coilDur then
            -- Always lunge straight at the LOCKED last spot so dodging sideways visibly whiffs!
            self:SetState(PSTATE_LUNGE)
            self:EmitSound(BARNACLE_GIANT.PickRandom(cfg.Sounds.tongue_grab), 92, math.random(86, 98), 1.0, CHAN_AUTO)
            BARNACLE_GIANT.EmitCaption(self, "[Plant Barnacle attack sound]", 2.4, 1150, "255,115,90", "plant_lunge", 0.6)
        end

    elseif st == PSTATE_LUNGE then
        local dur = cfg.PlantLungeDuration or 0.28
        -- NEVER update StrikeTargetPos during the lunge — strikes strictly at the locked last spot!

        if elapsed >= dur then
            local lockedPos = self:GetStrikeTargetPos()
            local caught = nil

            if not self.LungeWillMiss then
                local bestD2 = 64 * 64 -- Must still be inside the jaw at the locked last standing spot!
                for _, ent in ipairs(ents.FindInSphere(lockedPos, 76)) do
                    if ent ~= self and (IsExplosiveBait(ent) or BARNACLE_GIANT.CanGrabTarget(ent, self)) then
                        local d2 = ent:WorldSpaceCenter():DistToSqr(lockedPos)
                        if d2 <= bestD2 then
                            bestD2 = d2
                            caught = ent
                        end
                    end
                end
            end

            if IsValid(caught) then
                if IsExplosiveBait(caught) then
                    -- Surprise: Greedily swallows the explosive barrel / frag grenade!
                    self.SwallowingBomb = true
                    self.ActiveSwallowEnt = caught
                    caught:SetMoveType(MOVETYPE_NONE)
                    caught:SetNotSolid(true)
                    caught:SetNoDraw(true)
                    self:EmitSound(BARNACLE_GIANT.PickRandom(cfg.Sounds.crunch), 92, 92, 1.0, CHAN_WEAPON)
                    self:EmitSound(BARNACLE_GIANT.PickRandom(cfg.Sounds.gulp), 94, 86, 1.0, CHAN_VOICE)
                    BARNACLE_GIANT.EmitCaption(self, "[Plant Barnacle swallows explosive!]", 2.6, 1250, "255,165,80")
                    self:SetSwallowProgress(0)
                    self:SetState(PSTATE_SWALLOW)
                elseif caught:IsPlayer() and not (BARNACLE_GIANT and BARNACLE_GIANT.IsPlayerEatingEnabled()) then
                    -- Global Eating OFF: Plant Barnacle bites the player for 50 damage instead of swallowing!
                    local dmg = DamageInfo()
                    dmg:SetDamage(50)
                    dmg:SetDamageType(DMG_SLASH)
                    dmg:SetAttacker(self)
                    dmg:SetInflictor(self)
                    dmg:SetDamagePosition(caught:WorldSpaceCenter())
                    caught:TakeDamageInfo(dmg)

                    local push = caught:GetPos() - self:GetPos()
                    push.z = 0
                    if push:LengthSqr() > 1 then push:Normalize() else push = Vector(1, 0, 0) end
                    caught:SetVelocity(push * 240 + Vector(0, 0, 135))
                    caught:ViewPunch(Angle(-11, math.Rand(-8, 8), 0))

                    local ed = EffectData()
                    ed:SetOrigin(caught:WorldSpaceCenter())
                    ed:SetColor(0)
                    util.Effect("BloodImpact", ed, true, true)

                    self:EmitSound(BARNACLE_GIANT.PickRandom(cfg.Sounds.crunch), 94, math.random(84, 96), 1.0, CHAN_WEAPON)
                    BARNACLE_GIANT.EmitCaption(self, "[Plant Barnacle bite sound]", 2.2, 1200, "255,120,95", "plant_bite", 0.5)
                    self.CooldownUntil = now + 1.65
                    self.LungeTarget = nil
                    self:SetState(PSTATE_RETRACT)
                else
                    local sw
                    if caught:IsPlayer() then
                        sw = BARNACLE_GIANT.BeginGrab(caught, self)
                    else
                        sw = BARNACLE_GIANT.BeginNPCGrab(caught, self)
                    end

                    if sw then
                        self.SwallowingBomb = false
                        self.ActiveSwallowEnt = caught
                        caught:SetNoDraw(true)
                        if TBMG_IsNPC(caught) then
                            local w = caught:GetActiveWeapon()
                            if IsValid(w) then w:SetNoDraw(true) end
                        end
                        caught:SetPos(self:GetMouthHoldPos())
                        self:EmitSound(BARNACLE_GIANT.PickRandom(cfg.Sounds.crunch), 92, math.random(86, 96), 1.0, CHAN_WEAPON)
                        self:EmitSound(BARNACLE_GIANT.PickRandom(cfg.Sounds.gulp), 94, math.random(84, 94), 1.0, CHAN_VOICE)
                        BARNACLE_GIANT.EmitCaption(self, "[Plant Barnacle swallow sound]", 2.6, 1200, "255,120,95", "plant_swallow", 0.5)
                        self:SetSwallowProgress(0)
                        self:SetState(PSTATE_SWALLOW)
                    else
                        self.LungeTarget = nil
                        self:SetState(PSTATE_RETRACT)
                    end
                end
            else
                -- MISSED LUNGE (Dodged out of the locked spot!) -> Snap empty air & smoothly retract!
                self:EmitSound(BARNACLE_GIANT.PickRandom(cfg.Sounds.crunch), 88, math.random(106, 118), 0.9, CHAN_WEAPON)
                self:EmitSound(BARNACLE_GIANT.PickRandom(cfg.Sounds.bark), 86, math.random(78, 90), 0.85, CHAN_VOICE)
                BARNACLE_GIANT.EmitCaption(self, "[Plant Barnacle jaws snap empty air]", 2.2, 1050, "175,235,140", "plant_whiff", 1.0)
                self.CooldownUntil = now + 1.85
                self.LungeTarget = nil
                self:SetState(PSTATE_RETRACT)
            end
        end

    elseif st == PSTATE_RETRACT then
        if elapsed >= (cfg.PlantRetractDuration or 0.55) then
            self:SetState(PSTATE_IDLE)
        end

    elseif st == PSTATE_SPIT_ACID then
        local tgt = self.AcidTarget
        if IsValid(tgt) then
            self:SetAimYaw(math.ApproachAngle(self:GetAimYaw(), (tgt:GetPos() - self:GetPos()):Angle().y, 12))
            self:SetStrikeTargetPos(tgt:WorldSpaceCenter())
        end

        if not self.AcidFired and elapsed >= 0.34 then
            self.AcidFired = true
            if IsValid(tgt) then
                self:LaunchHL2AntlionAcid(tgt)
            end
        end

        if elapsed >= 0.78 then
            self.AcidTarget = nil
            self:SetState(PSTATE_IDLE)
        end

    elseif st == PSTATE_SWALLOW then
        local victim = self.ActiveSwallowEnt
        local dur = cfg.PlantSwallowDuration or 0.85
        local prog = math.Clamp(elapsed / dur, 0, 1)
        self:SetSwallowProgress(prog)

        if self.SwallowingBomb then
            if prog >= 1.0 then
                self.SwallowingBomb = false
                if IsValid(victim) then victim:Remove() end
                self.ActiveSwallowEnt = nil
                -- BOOM! Explodes violently from the inside out!
                self:DiePlant(true)
                return true
            end
        else
            local alive = IsValid(victim) and ((victim:IsPlayer() and victim:Alive()) or (TBMG_IsNPC(victim) and victim:Health() > 0))
            if not alive then
                self.ActiveSwallowEnt = nil
                self:SetSwallowProgress(0)
                self:SetState(PSTATE_IDLE)
            else
                local basePos = self:GetPos()
                local mouthPos = self:GetMouthHoldPos()
                victim:SetPos(LerpVector(prog, mouthPos, basePos + Vector(0, 0, 26)))

                if prog >= 1.0 then
                    self.ActiveSwallowEnt = nil
                    self:SetSwallowProgress(0)
                    self:SetState(PSTATE_IDLE)
                    local stomach = self:CreateStomachChamber()
                    local largeCnt = self:GetCapacityCounts()
                    if victim:IsPlayer() then
                        BARNACLE_GIANT.EnterEatenState(victim, self, stomach, largeCnt)
                    else
                        BARNACLE_GIANT.EnterNPCEaten(victim, self, stomach)
                    end
                end
            end
        end
    end

    self:NextThink(now + 0.03)
    return true
end
