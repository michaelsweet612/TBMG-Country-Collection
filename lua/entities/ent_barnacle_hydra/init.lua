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
local PSTATE_RETRACT     = 8
local PSTATE_SPIT_ACID   = 9
local PSTATE_BURP        = 10

local HYDRA_MAX_HP       = 10000
local MAX_LARGE_PREY     = 90
local MAX_HEADCRAB_PREY  = 90
local HYDRA_LUNGE_RANGE  = 540
local HYDRA_ACID_MIN     = 545
local HYDRA_ACID_MAX     = 1850
local HYDRA_REGEN_AMOUNT = 10
local HYDRA_REGEN_PAUSE  = 5.0

local HEAD_REST_OFFSETS  = { -52, 0, 52 } -- Left, Center Alpha, Right

local function GetHydraMaxHP()
    local cv = GetConVar("hydra_boss_health")
    return math.Clamp(cv and cv:GetInt() or HYDRA_MAX_HP, 500, 50000)
end

local function GetHydraCapacity()
    local cv = GetConVar("hydra_stomach_capacity")
    return math.Clamp(cv and cv:GetInt() or MAX_LARGE_PREY, 2, 150)
end

local function GetHydraGrabRange()
    local cv = GetConVar("hydra_grab_range")
    return math.Clamp(cv and cv:GetFloat() or HYDRA_LUNGE_RANGE, 180, 950)
end

local function IsHydraAutoWanted()
    local cv = GetConVar("hydra_auto_wanted")
    return (not cv) or cv:GetBool()
end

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

function ENT:SetHeadState(idx, st)
    local now = CurTime()
    if idx == 1 then self:SetHeadState1(st); self:SetHeadStart1(now)
    elseif idx == 2 then self:SetHeadState2(st); self:SetHeadStart2(now)
    else self:SetHeadState3(st); self:SetHeadStart3(now) end
end

function ENT:GetHeadState(idx)
    if idx == 1 then return self:GetHeadState1()
    elseif idx == 2 then return self:GetHeadState2()
    else return self:GetHeadState3() end
end

function ENT:GetHeadStart(idx)
    if idx == 1 then return self:GetHeadStart1()
    elseif idx == 2 then return self:GetHeadStart2()
    else return self:GetHeadStart3() end
end

function ENT:SetHeadYaw(idx, y)
    if idx == 1 then self:SetHeadYaw1(y)
    elseif idx == 2 then self:SetHeadYaw2(y)
    else self:SetHeadYaw3(y) end
end

function ENT:GetHeadYaw(idx)
    if idx == 1 then return self:GetHeadYaw1()
    elseif idx == 2 then return self:GetHeadYaw2()
    else return self:GetHeadYaw3() end
end

function ENT:SetHeadSwallow(idx, p)
    if idx == 1 then self:SetHeadSwallow1(p)
    elseif idx == 2 then self:SetHeadSwallow2(p)
    else self:SetHeadSwallow3(p) end
end

function ENT:SetHeadStrike(idx, v)
    if idx == 1 then self:SetHeadStrike1(v)
    elseif idx == 2 then self:SetHeadStrike2(v)
    else self:SetHeadStrike3(v) end
end

function ENT:GetHeadStrike(idx)
    if idx == 1 then return self:GetHeadStrike1()
    elseif idx == 2 then return self:GetHeadStrike2()
    else return self:GetHeadStrike3() end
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
                self.Bullseye:SetPos(tr.HitPos + Vector(0, 0, 128))
            end
            return
        end
    end
end

function ENT:Initialize()
    self.IsGiantBarnacle    = true
    self.IsHydraBoss        = true
    self.IsDead             = false
    self.PrintName          = "Hydra Plant Barnacle"
    self.SwallowedLarge     = {}
    self.SwallowedHeadcrabs = {}
    self.Stomach            = nil
    self.Bullseye           = nil
    self.NextRelRefresh     = 0
    self.FirePanicDone      = false
    self.EnragedAnnounced   = false
    self.SuperEnragedAnnounced = false
    self.NextPassiveRegen   = CurTime() + HYDRA_REGEN_PAUSE

    self:SetModel("models/hunter/misc/sphere375x375.mdl")
    self:SetSolid(SOLID_BBOX)
    self:SetMoveType(MOVETYPE_NONE)
    -- Keep solid bulb hull below z=82 so the elevated npc_bullseye (z=128) has 100% UNOCCLUDED 360-degree LOS for ALL NPCs!
    self:SetCollisionBounds(Vector(-68, -68, 0), Vector(68, 68, 82))
    self:SetCollisionGroup(COLLISION_GROUP_NONE)
    self:DrawShadow(true)

    local spawnHP = GetHydraMaxHP()
    self:SetMaxHealth(spawnHP)
    self:SetHealth(spawnHP)
    self:SetBossMaxHP(spawnHP)
    self:SetBossHP(spawnHP)
    self:SetBossDead(false)

    self:SetNWBool("BG_OptEatNPCs",  true)
    self:SetNWBool("BG_OptAcidSpit", true)
    self:SetNWBool("BG_OptCanMiss",  true)
    self:SetNWString("PrintName", "Hydra Plant Barnacle")

    self:SetBellyFullness(0)
    self:SetPunchFlinchEnd(0)
    self:SetAcidWaveStart(-100)
    self.NextAcidWave   = CurTime() + 1.5

    local baseYaw = self:GetAngles().y
    local now = CurTime()
    self.Heads = {}
    for i = 1, 3 do
        local restYaw = math.NormalizeAngle(baseYaw + HEAD_REST_OFFSETS[i])
        self.Heads[i] = {
            index          = i,
            restYaw        = restYaw,
            lungeTarget    = nil,
            lungeWillMiss  = false,
            acidTarget     = nil,
            acidFired      = false,
            swallowEnt     = nil,
            swallowingBomb = false,
            cooldownUntil  = now + 3.0 + (i - 1) * 0.45,
            nextAcidSpit   = now + 3.5 + (i - 1) * 0.85,
        }
        self:SetHeadState(i, PSTATE_IDLE)
        self:SetHeadYaw(i, restYaw)
        self:SetHeadSwallow(i, 0)
        local rad = math.rad(restYaw)
        self:SetHeadStrike(i, self:GetPos() + Vector(math.cos(rad) * 140, math.sin(rad) * 140, 80))
    end

    self:CreateStomachChamber()
    -- Defer Bullseye past Sandbox's TryFixPropPosition() so its upward OBB trace NEVER buries the Hydra!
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

    -- Dramatic boss spawn roar!
    self:EmitSound("npc/antlion_guard/angry1.wav", 105, 68, 1.0, CHAN_VOICE)
    if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
        BARNACLE_GIANT.EmitCaption(self, "[Hydra Plant Barnacle deep roar]", 4.0, 4500, "255,110,90")
    end
end

function ENT:CreateNPCTargetBullseye()
    if IsValid(self.Bullseye) then return end

    local bull = ents.Create("npc_bullseye")
    if not IsValid(bull) then return end

    -- Positioned cleanly ABOVE the z=82 bulb hull in the open center of the 3 towering necks!
    -- Uses SOLID_BBOX + COLLISION_GROUP_WEAPON (NO 65536 Not-Solid flag!) so:
    --   1. ALL NPCs get 100% unoccluded line-of-sight (`npc:Visible(bull) == true`) from any angle!
    --   2. Hitscan bullets, rockets, & grenades actually HIT it and forward 100% damage to the Hydra Boss!
    --   3. Players/NPCs never collide or get stuck on it!
    bull:SetPos(self:GetPos() + Vector(0, 0, 128))
    bull:SetAngles(self:GetAngles())
    bull:SetKeyValue("spawnflags", "131072") -- SF_BULLSEYE_PERFECTACC (keeps SOLID_BBOX hittable!)
    bull:SetKeyValue("health", "999999")
    bull:Spawn()
    bull:Activate()
    bull:SetSolid(SOLID_BBOX)
    bull:SetCollisionBounds(Vector(-48, -48, -32), Vector(48, 48, 56))
    bull:SetCollisionGroup(COLLISION_GROUP_WEAPON)
    bull:SetNoDraw(true)
    bull:SetHealth(999999)
    bull:SetMaxHealth(999999)
    bull.BG_BullseyeOwner = self
    bull.DoNotDuplicate   = true

    self.Bullseye = bull
    self:RefreshNPCHostility()

    -- Automatically tag the Hydra Boss as a constant 2-Star Wanted Threat (shoot-on-sight, NO arrest!)
    if IsHydraAutoWanted() and MCPD_POLICE and MCPD_POLICE.ForceNPCStars then
        MCPD_POLICE.ForceNPCStars(bull, 2, nil, true)
    end
end

function ENT:RefreshNPCHostility()
    if self.IsDead or not IsValid(self.Bullseye) then return end
    local bull = self.Bullseye
    local pos  = self:GetPos()
    local bPos = bull:GetPos()

    -- Keep constant 2-Star Wanted level locked onto the Hydra Boss's combat target so MCPD shoots it on sight!
    if IsHydraAutoWanted() and bull:GetNWInt("MCPD_WantedStars", 0) < 2 and MCPD_POLICE and MCPD_POLICE.ForceNPCStars then
        MCPD_POLICE.ForceNPCStars(bull, 2, nil, true)
    end

    -- Hostile to EVERY living NPC on the entire map (all factions, vanilla HL2, & third-party mods!)
    for _, npc in ipairs(ents.GetAll()) do
        if IsValid(npc) and npc:IsNPC() and npc ~= bull and npc:Health() > 0 then
            if (not BARNACLE_GIANT or not BARNACLE_GIANT.IsNPCSwallowed(npc)) and not npc.BG_BullseyeOwner and not npc.MCPD_IsPrisonGuard then
                local cls = npc:GetClass()
                if cls ~= "npc_barnacle" and cls ~= "npc_bullseye" then
                    npc:AddEntityRelationship(bull, D_HT, 99)
                    bull:AddEntityRelationship(npc, D_HT, 99)
                    npc:UpdateEnemyMemory(bull, bPos)
                    if not IsValid(npc:GetEnemy()) or npc:GetEnemy() ~= bull then
                        npc:SetEnemy(bull)
                    end
                    -- If this armed NPC is at safe standoff range with clear sight, actively open fire!
                    local d2 = npc:GetPos():DistToSqr(pos)
                    if d2 >= (560 * 560) and d2 <= (2400 * 2400) and npc:Visible(bull) then
                        local w = npc:GetActiveWeapon()
                        if IsValid(w) and w:GetClass() ~= "weapon_stunstick" and w:GetClass() ~= "weapon_crowbar" then
                            local curSched = npc.GetCurrentSchedule and npc:GetCurrentSchedule() or -1
                            if curSched == SCHED_IDLE_STAND or curSched == SCHED_ALERT_STAND or curSched == SCHED_FORCED_GO_RUN then
                                npc:SetSchedule(SCHED_RANGE_ATTACK1)
                            end
                        end
                    end
                end
            end
        end
    end
end

function ENT:CreateStomachChamber()
    if IsValid(self.Stomach) then return self.Stomach end

    local stomach = ents.Create("ent_barnacle_hydra_stomach")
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
-- MASSIVE BOSS CAPACITY (6 LARGE PREY + 30 HEADCRABS!)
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
    return table.Count(self.SwallowedLarge), table.Count(self.SwallowedHeadcrabs)
end

function ENT:HasCapacityFor(ent)
    if not IsValid(ent) then return false end
    local large, crabs = self:GetCapacityCounts()
    local cap = GetHydraCapacity()
    if TBMG_IsNPC(ent) and BARNACLE_GIANT and BARNACLE_GIANT.IsHeadcrabClass(ent:GetClass()) then
        return crabs < cap
    end
    return large < cap
end

function ENT:UpdateBellyFullness()
    local large, crabs = self:GetCapacityCounts()
    local cap = math.max(1, GetHydraCapacity())
    local full = math.Clamp((large / cap) * 0.90 + (crabs / cap) * 0.45, 0, 1.30)
    self:SetBellyFullness(full)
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

function ENT:GetHeadMouthPos(idx)
    local yawRad = math.rad(self:GetHeadYaw(idx))
    local height = (idx == 2) and 198 or 162
    local reach  = (idx == 2) and 68 or 78
    return self:GetPos() + Vector(math.cos(yawRad) * reach, math.sin(yawRad) * reach, height)
end

function ENT:GetSpitOutTransform()
    local yawRad = math.rad(self:GetHeadYaw(2))
    local fwd = Vector(math.cos(yawRad), math.sin(yawRad), 0)
    local startPos = self:GetPos() + Vector(0, 0, 78)
    local desired  = self:GetPos() + fwd * 165 + Vector(0, 0, 32)

    local tr = util.TraceHull({
        start  = startPos,
        endpos = desired,
        mins   = Vector(-16, -16, 0),
        maxs   = Vector(16, 16, 72),
        filter = { self, self.Bullseye },
        mask   = MASK_PLAYERSOLID,
    })

    local exitPos = tr.Hit and (tr.HitPos - fwd * 22) or desired
    local floorTr = util.TraceHull({
        start  = exitPos + Vector(0, 0, 40),
        endpos = exitPos - Vector(0, 0, 120),
        mins   = Vector(-16, -16, 0),
        maxs   = Vector(16, 16, 72),
        filter = { self, self.Bullseye },
        mask   = MASK_PLAYERSOLID,
    })
    if floorTr.Hit and not floorTr.StartSolid then
        exitPos = floorTr.HitPos + Vector(0, 0, 6)
    end
    return exitPos, fwd * 360 + Vector(0, 0, 210)
end

function ENT:OnChewStart()
    -- Hydra heads remain completely free to keep attacking while victims digest inside the stomach!
end

function ENT:OnChewStop()
    if self.IsDead then return end
    for i = 1, 3 do
        if self:GetHeadState(i) == PSTATE_CHEWING then
            self:SetHeadState(i, PSTATE_IDLE)
        end
    end
end

function ENT:OnVictimPunch()
    if self.IsDead then return end
    self:SetPunchFlinchEnd(CurTime() + 0.35)
end

function ENT:OnVictimEscaped()
    if self.IsDead then return end
    for i = 1, 3 do
        self.Heads[i].cooldownUntil = CurTime() + 2.4
        self:SetHeadSwallow(i, 0)
        if self:GetHeadState(i) ~= PSTATE_DEAD then
            self:SetHeadState(i, PSTATE_SPIT_OUT)
        end
    end
    timer.Simple(0.95, function()
        if not IsValid(self) or self.IsDead then return end
        for i = 1, 3 do
            if self:GetHeadState(i) == PSTATE_SPIT_OUT then
                self:SetHeadState(i, PSTATE_IDLE)
            end
        end
    end)
end

function ENT:OnVictimFullyDigested(wasLarge)
    if self.IsDead or not wasLarge then return end
    local cfg = BARNACLE_GIANT and BARNACLE_GIANT.Config or {}
    self:EmitSound(BARNACLE_GIANT.PickRandom(cfg.Sounds.gulp), 98, 56, 1.0, CHAN_VOICE)
    BARNACLE_GIANT.EmitCaption(self, "[Hydra Plant Barnacle belches & spits out bones]", 2.8, 1600, "255,195,120", "hydra_burp", 1.5)

    local mouth = self:GetHeadMouthPos(2)
    local yawRad = math.rad(self:GetHeadYaw(2))
    local fwd = Vector(math.cos(yawRad), math.sin(yawRad), 0)
    for i = 1, 4 do
        local mdl = cfg.BoneGibModels and cfg.BoneGibModels[((i - 1) % #cfg.BoneGibModels) + 1] or "models/gibs/hgibs.mdl"
        local bone = ents.Create("prop_physics")
        if IsValid(bone) then
            bone:SetModel(mdl)
            bone:SetPos(mouth + fwd * 20 + Vector(math.Rand(-16, 16), math.Rand(-16, 16), math.Rand(-6, 10)))
            bone:SetAngles(AngleRand())
            bone:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
            bone:Spawn()
            bone:Activate()
            local phys = bone:GetPhysicsObject()
            if IsValid(phys) then
                phys:SetVelocity(fwd * math.Rand(210, 340) + Vector(math.Rand(-90, 90), math.Rand(-90, 90), math.Rand(80, 180)))
                phys:AddAngleVelocity(VectorRand() * 280)
            end
            timer.Simple(18, function() if IsValid(bone) then bone:Remove() end end)
        end
    end
end

-- ============================================================================
-- 9,000 HP BOSS DAMAGE, ENRAGE PHASE (< 45% HP), & EPIC DEATH!
-- ============================================================================

function ENT:IsEnraged()
    local cvEn = GetConVar("hydra_enrage_enabled")
    if cvEn and not cvEn:GetBool() then return false end
    local cvPct = GetConVar("hydra_enrage_percent")
    local pct = math.Clamp(cvPct and cvPct:GetFloat() or 50, 10, 90) * 0.01
    local maxHP = math.max(1, self:GetBossMaxHP())
    return self:GetBossHP() <= math.floor(maxHP * pct)
end

function ENT:IsSuperEnraged()
    local cvEn = GetConVar("hydra_enrage_enabled")
    if cvEn and not cvEn:GetBool() then return false end
    local maxHP = math.max(1, self:GetBossMaxHP())
    local superThresh = math.min(4000, math.floor(maxHP * 0.40))
    return self:GetBossHP() <= superThresh
end

-- Normal Enraged (<= 50% HP, > 4,000 HP): Circular expanding ring of physical HL2 Antlion acid (`grenade_spit`)!
function ENT:LaunchPhysicalAcidRing(now)
    self:SetAcidWaveStart(now)
    self:EmitSound("npc/antlion_guard/angry1.wav", 102, 76, 1.0, CHAN_VOICE)
    self:EmitSound("ambient/levels/canals/toxic_slime_gurgle4.wav", 98, 84, 1.0, CHAN_AUTO)
    if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
        BARNACLE_GIANT.EmitCaption(self, "[Acid range attack]", 2.6, 2200, "140,255,85", "hydra_wave", 2.0)
    end

    local cvWDmg = GetConVar("hydra_wave_damage")
    local baseWDmg = math.Clamp(cvWDmg and cvWDmg:GetFloat() or 18, 1, 100)
    local basePos = self:GetPos()
    local count = 24

    for i = 1, count do
        local a = ((i - 1) / count) * (math.pi * 2)
        local dir = Vector(math.cos(a), math.sin(a), 0)
        local spit = ents.Create("grenade_spit")
        if IsValid(spit) then
            spit:SetPos(basePos + dir * 58 + Vector(0, 0, 34))
            spit:SetOwner(self)
            spit:SetSaveValue("m_flDamage", baseWDmg)
            spit:Spawn()
            spit:Activate()

            local launchVel = dir * 520 + Vector(0, 0, 175)
            local phys = spit:GetPhysicsObject()
            if IsValid(phys) then phys:SetVelocity(launchVel) else spit:SetVelocity(launchVel) end
        end
    end
end

-- Super Enraged / Furious (<= 4,000 HP): Stops ground ring & launches massive overhead sky-barrage of Antlion acid all around itself!
function ENT:LaunchSuperEnragedSkyBarrage(now)
    self:SetAcidWaveStart(now)
    self:EmitSound("npc/antlion_guard/angry2.wav", 105, 62, 1.0, CHAN_VOICE)
    self:EmitSound("ambient/levels/canals/toxic_slime_gurgle4.wav", 102, 74, 1.0, CHAN_AUTO)
    if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
        BARNACLE_GIANT.EmitCaption(self, "[Acid range attack]", 2.8, 2600, "255,140,70", "hydra_wave", 2.0)
    end

    local cvWDmg = GetConVar("hydra_wave_damage")
    local baseWDmg = math.Clamp(cvWDmg and cvWDmg:GetFloat() or 18, 1, 100)
    local basePos = self:GetPos()
    local rings = {
        { count = 12, speedMin = 135, speedMax = 240, vzMin = 640, vzMax = 760 },
        { count = 14, speedMin = 290, speedMax = 430, vzMin = 620, vzMax = 780 },
        { count = 16, speedMin = 470, speedMax = 640, vzMin = 580, vzMax = 820 },
    }

    for rIdx, ring in ipairs(rings) do
        local phaseOff = rIdx * 0.37
        for i = 1, ring.count do
            local a = ((i - 1) / ring.count) * (math.pi * 2) + phaseOff + math.Rand(-0.08, 0.08)
            local dir = Vector(math.cos(a), math.sin(a), 0)
            local spit = ents.Create("grenade_spit")
            if IsValid(spit) then
                spit:SetPos(basePos + dir * 42 + Vector(0, 0, 152 + math.Rand(-10, 18)))
                spit:SetOwner(self)
                spit:SetSaveValue("m_flDamage", baseWDmg)
                spit:Spawn()
                spit:Activate()

                local horizSpeed = math.Rand(ring.speedMin, ring.speedMax)
                local launchVel = dir * horizSpeed + Vector(0, 0, math.Rand(ring.vzMin, ring.vzMax))
                local phys = spit:GetPhysicsObject()
                if IsValid(phys) then phys:SetVelocity(launchVel) else spit:SetVelocity(launchVel) end
            end
        end
    end
end

function ENT:TriggerAcidWave(now)
    if self:IsSuperEnraged() then
        self:LaunchSuperEnragedSkyBarrage(now)
    else
        self:LaunchPhysicalAcidRing(now)
    end
end

function ENT:OnTakeDamage(dmginfo)
    if self.IsDead then return end
    local dmg = dmginfo:GetDamage()
    if dmg <= 0 then return end

    -- Strictly immune to its own acid spit, shockwaves, and bullseye splash (still allows swallowed explosive barrel DMG_BLAST!)
    local atk = dmginfo:GetAttacker()
    local inf = dmginfo:GetInflictor()
    local isOwnSpit = IsValid(inf) and inf:GetClass() == "grenade_spit" and (inf:GetOwner() == self or atk == self)
    local isOwnSelfAtk = (atk == self or atk == self.Bullseye or inf == self or inf == self.Bullseye) and not dmginfo:IsDamageType(DMG_BLAST)
    if isOwnSpit or isOwnSelfAtk then
        dmginfo:SetDamage(0)
        return
    end

    if (dmginfo:IsDamageType(DMG_BURN) or self:IsOnFire()) and not self.FirePanicDone then
        local large, crabs = self:GetCapacityCounts()
        if large > 0 or crabs > 0 then
            self.FirePanicDone = true
            BARNACLE_GIANT.EmitCaption(self, "[Hydra Plant Barnacle thrashes from fire & spits victims out!]", 3.0, 1800, "255,120,90", "hydra_fire", 2.0)
            self:ForceSpitOutAll()
            timer.Simple(5.0, function() if IsValid(self) then self.FirePanicDone = false end end)
        end
    end

    local newHP = math.max(0, self:Health() - dmg)
    self:SetHealth(newHP)
    self:SetBossHP(math.ceil(newHP))
    self:SetPunchFlinchEnd(CurTime() + 0.20)

    if not self.EnragedAnnounced and newHP > 0 and self:IsEnraged() then
        self.EnragedAnnounced = true
        self.NextAcidWave = CurTime() + 0.6
        self:EmitSound("npc/antlion_guard/angry2.wav", 105, 62, 1.0, CHAN_VOICE)
        BARNACLE_GIANT.EmitCaption(self, "[Hydra Plant Barnacle enraged roar]", 4.0, 4500, "255,80,75")
    end

    if not self.SuperEnragedAnnounced and newHP > 0 and self:IsSuperEnraged() then
        self.SuperEnragedAnnounced = true
        self.NextAcidWave = CurTime() + 0.5
        self:EmitSound("npc/antlion_guard/angry2.wav", 105, 54, 1.0, CHAN_VOICE)
        BARNACLE_GIANT.EmitCaption(self, "[Hydra Plant Barnacle furious roar]", 4.0, 4500, "255,60,40")
    end

    local hitPos = dmginfo:GetDamagePosition()
    if not hitPos or hitPos:LengthSqr() < 1 then hitPos = self:GetPos() + Vector(0, 0, 110) end
    local ed = EffectData()
    ed:SetOrigin(hitPos)
    ed:SetColor(1)
    util.Effect("BloodImpact", ed, true, true)

    if newHP <= 0 then
        self:DieHydra()
    end
end

function ENT:DieHydra()
    if self.IsDead then return end
    self.IsDead = true
    self:SetBossHP(0)
    self:SetBossDead(true)
    for i = 1, 3 do
        self:SetHeadState(i, PSTATE_DEAD)
    end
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
    self:EmitSound("npc/antlion_guard/antlion_guard_die1.wav", 105, 64, 1.0, CHAN_VOICE)
    self:EmitSound(cfg.Sounds and cfg.Sounds.explode or "ambient/explosions/explode_4.wav", 105, 86, 1.0, CHAN_AUTO)
    BARNACLE_GIANT.EmitCaption(self, "[Hydra Plant Barnacle death collapse]", 4.0, 5000, "125,245,145")

    local basePos = self:GetPos()
    local expl = ents.Create("env_explosion")
    if IsValid(expl) then
        expl:SetPos(basePos + Vector(0, 0, 72))
        expl:SetKeyValue("iMagnitude", "60")
        expl:SetKeyValue("spawnflags", "1") -- No damage blast (pure dramatic boss death burst!)
        expl:Spawn()
        expl:Fire("Explode", "", 0)
    end

    -- Boss Victory Loot Shower (3 Full Medkits + 4 Suit Batteries!)
    for i = 1, 3 do
        local kit = ents.Create("item_healthkit")
        if IsValid(kit) then
            kit:SetPos(basePos + Vector(math.Rand(-65, 65), math.Rand(-65, 65), 44))
            kit:Spawn()
            local phys = kit:GetPhysicsObject()
            if IsValid(phys) then phys:SetVelocity(Vector(math.Rand(-160, 160), math.Rand(-160, 160), math.Rand(140, 240))) end
        end
    end
    for i = 1, 4 do
        local bat = ents.Create("item_battery")
        if IsValid(bat) then
            bat:SetPos(basePos + Vector(math.Rand(-65, 65), math.Rand(-65, 65), 44))
            bat:Spawn()
            local phys = bat:GetPhysicsObject()
            if IsValid(phys) then phys:SetVelocity(Vector(math.Rand(-160, 160), math.Rand(-160, 160), math.Rand(140, 240))) end
        end
    end

    timer.Simple(5.2, function()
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
-- PER-HEAD TARGETING & ANTLION ACID BARRAGE
-- ============================================================================

function ENT:FindPreyForHead(head, maxRange)
    local pos = self:GetPos()
    local eyeOrigin = pos + Vector(0, 0, 175)
    local best, bestDist, bestScore = nil, maxRange + 1, -math.huge

    -- Prefer distinct targets across the 3 heads so they engage crowds simultaneously!
    local takenByOther = {}
    for i = 1, 3 do
        if i ~= head.index then
            local oh = self.Heads[i]
            if IsValid(oh.lungeTarget) then takenByOther[oh.lungeTarget] = true end
            if IsValid(oh.acidTarget) then takenByOther[oh.acidTarget] = true end
        end
    end

    for _, ent in ipairs(ents.FindInSphere(pos, maxRange)) do
        local isBait = (not head.swallowingBomb) and IsExplosiveBait(ent) and pos:DistToSqr(ent:GetPos()) <= (275 * 275)
        if isBait or (BARNACLE_GIANT and BARNACLE_GIANT.CanGrabTarget(ent, self)) then
            local d = pos:Distance(ent:GetPos())
            local tr = util.TraceLine({
                start  = eyeOrigin,
                endpos = ent:WorldSpaceCenter(),
                filter = { self, self.Bullseye, ent },
                mask   = MASK_SOLID_BRUSHONLY,
            })
            if not tr.Hit then
                local yawTo = (ent:GetPos() - pos):Angle().y
                local angDiff = math.abs(math.AngleDifference(head.restYaw, yawTo))
                local score = (maxRange - d) - angDiff * 3.0 - (takenByOther[ent] and 260 or 0)
                if score > bestScore then
                    bestScore = score
                    bestDist  = d
                    best      = ent
                end
            end
        end
    end
    return best, bestDist
end

function ENT:LaunchHeadAcid(idx, target)
    if not IsValid(target) then return end
    local cfg = BARNACLE_GIANT and BARNACLE_GIANT.Config or {}

    local startPos = self:GetHeadMouthPos(idx) + Vector(0, 0, 10)
    local tgtPos   = target:WorldSpaceCenter()
    if target:IsPlayer() or TBMG_IsNPC(target) then
        tgtPos = tgtPos + target:GetVelocity() * 0.25
    end

    self:EmitSound(BARNACLE_GIANT.PickRandom(cfg.Sounds.acid_spit), 96, math.random(74, 88), 1.0, CHAN_WEAPON)
    BARNACLE_GIANT.EmitCaption(self, "[Hydra Plant Barnacle spits venomous acid!]", 2.4, 1500, "175,235,140", "hydra_acid", 1.8)

    local gravity = 600
    local diff = tgtPos - startPos
    local horizDist = Vector(diff.x, diff.y, 0):Length()
    local flightTime = math.Clamp(horizDist / 780, 0.42, 1.55)

    -- Enraged (<50% HP) spits TRIPLE the acid globs everywhere around the arena!
    local count = self:IsEnraged() and 9 or 3
    for i = 1, count do
        local spit = ents.Create("grenade_spit")
        if IsValid(spit) then
            local spread
            if self:IsEnraged() then
                -- Wide chaotic multi-direction acid spray everywhere!
                spread = (i == 1) and Vector(0, 0, 0) or Vector(math.Rand(-240, 240), math.Rand(-240, 240), math.Rand(-10, 65))
            else
                spread = (i == 1) and Vector(0, 0, 0) or Vector(math.Rand(-72, 72), math.Rand(-72, 72), math.Rand(-12, 34))
            end
            local aim = (tgtPos + spread) - startPos
            local vx = aim.x / flightTime
            local vy = aim.y / flightTime
            local vz = (aim.z + 0.5 * gravity * flightTime * flightTime) / flightTime
            local launchVel = Vector(vx, vy, math.Clamp(vz, 95, 720))

            spit:SetPos(startPos + Vector(math.Rand(-8, 8), math.Rand(-8, 8), 0))
            spit:SetOwner(self)
            spit:SetSaveValue("m_flDamage", self:IsEnraged() and 12 or 16)
            spit:Spawn()
            spit:Activate()

            local phys = spit:GetPhysicsObject()
            if IsValid(phys) then phys:SetVelocity(launchVel) else spit:SetVelocity(launchVel) end
        end
    end
end

function ENT:CanAcidSpitNow()
    local cv = GetConVar("barnacle_acid_spit")
    if cv and not cv:GetBool() then return false end
    return self:GetNWBool("BG_OptAcidSpit", true)
end

function ENT:RollHeadMiss(prey)
    local cv = GetConVar("barnacle_can_miss")
    if (cv and not cv:GetBool()) or not self:GetNWBool("BG_OptCanMiss", true) then return false end
    if IsExplosiveBait(prey) then return false end
    if IsValid(prey) and self:GetPos():DistToSqr(prey:GetPos()) <= (155 * 155) then return false end
    local chance = prey:IsPlayer() and 0.72 or 0.85
    return math.random() >= chance
end

function ENT:ThinkHead(head, now)
    local idx = head.index
    local st = self:GetHeadState(idx)
    local elapsed = now - (self:GetHeadStart(idx) or now)
    local cfg = BARNACLE_GIANT and BARNACLE_GIANT.Config or {}
    local enraged = self:IsEnraged()

    if st == PSTATE_IDLE or st == PSTATE_DIGEST_IDLE then
        local prey, dist = self:FindPreyForHead(head, HYDRA_ACID_MAX)
        if IsValid(prey) then
            local targetYaw = (prey:GetPos() - self:GetPos()):Angle().y
            self:SetHeadYaw(idx, math.ApproachAngle(self:GetHeadYaw(idx), targetYaw, enraged and 10.5 or 7.5))

            local zDiff = math.abs(prey:GetPos().z - self:GetPos().z)
            local isBait = IsExplosiveBait(prey)
            local canEatThis = isBait or self:HasCapacityFor(prey)

            local grabR = GetHydraGrabRange()
            -- ENRAGED: Stops eating close targets & unleashes relentless TRIPLE acid barrages everywhere!
            if enraged then
                if not isBait and dist <= HYDRA_ACID_MAX and self:CanAcidSpitNow() and now >= (head.nextAcidSpit or 0) then
                    head.acidTarget   = prey
                    head.acidFired    = false
                    head.nextAcidSpit = now + math.Rand(1.45, 2.35)
                    self:SetHeadStrike(idx, prey:WorldSpaceCenter())
                    self:SetHeadState(idx, PSTATE_SPIT_ACID)
                end
            elseif canEatThis and dist <= grabR and zDiff <= 230 and now >= (head.cooldownUntil or 0) then
                head.lungeTarget   = prey
                head.lungeWillMiss = self:RollHeadMiss(prey)

                local strikePos = prey:WorldSpaceCenter()
                if head.lungeWillMiss then
                    local sideSign = (math.random() < 0.5) and 1 or -1
                    local toPrey = (strikePos - self:GetPos()):GetNormalized()
                    local sideVec = toPrey:Cross(Vector(0, 0, 1)):GetNormalized()
                    strikePos = strikePos + sideVec * (65 * sideSign) - toPrey * 24
                end

                self:SetHeadStrike(idx, strikePos)
                self:SetHeadState(idx, PSTATE_COIL)
                self:EmitSound(BARNACLE_GIANT.PickRandom(cfg.Sounds.bark), 94, math.random(68, 82), 1.0, CHAN_VOICE)
                BARNACLE_GIANT.EmitCaption(self, "[Hydra head coils to strike!]", 2.0, 1400, "255,160,90", "hydra_coil_" .. idx, 1.2)

            elseif not isBait and dist >= (grabR + 5) and dist <= HYDRA_ACID_MAX
                and self:CanAcidSpitNow() and now >= (head.nextAcidSpit or 0)
            then
                head.acidTarget   = prey
                head.acidFired    = false
                head.nextAcidSpit = now + math.Rand(2.6, 4.2)
                self:SetHeadStrike(idx, prey:WorldSpaceCenter())
                self:SetHeadState(idx, PSTATE_SPIT_ACID)
            end
        else
            -- Gently drift back toward natural tri-head fan angle
            self:SetHeadYaw(idx, math.ApproachAngle(self:GetHeadYaw(idx), head.restYaw, 2.2))
        end

    elseif st == PSTATE_COIL then
        local tgt = head.lungeTarget
        local validTgt = IsValid(tgt) and (IsExplosiveBait(tgt) or BARNACLE_GIANT.CanGrabTarget(tgt, self))
        if elapsed <= 0.14 and validTgt and not head.lungeWillMiss then
            self:SetHeadYaw(idx, (tgt:GetPos() - self:GetPos()):Angle().y)
            self:SetHeadStrike(idx, tgt:WorldSpaceCenter())
        end

        local coilDur = enraged and 0.34 or 0.45
        if elapsed >= coilDur then
            self:SetHeadState(idx, PSTATE_LUNGE)
            self:EmitSound(BARNACLE_GIANT.PickRandom(cfg.Sounds.tongue_grab), 96, math.random(70, 84), 1.0, CHAN_AUTO)
        end

    elseif st == PSTATE_LUNGE then
        local lungeDur = enraged and 0.22 or 0.27
        if elapsed >= lungeDur then
            local lockedPos = self:GetHeadStrike(idx)
            local caught = nil

            if not head.lungeWillMiss then
                local bestD2 = 96 * 96
                for _, ent in ipairs(ents.FindInSphere(lockedPos, 108)) do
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
                    head.swallowingBomb = true
                    head.swallowEnt = caught
                    caught:SetMoveType(MOVETYPE_NONE)
                    caught:SetNotSolid(true)
                    caught:SetNoDraw(true)
                    self:EmitSound(BARNACLE_GIANT.PickRandom(cfg.Sounds.crunch), 96, 76, 1.0, CHAN_WEAPON)
                    BARNACLE_GIANT.EmitCaption(self, "[Hydra head swallows an explosive!]", 2.8, 1500, "255,175,85")
                    self:SetHeadSwallow(idx, 0)
                    self:SetHeadState(idx, PSTATE_SWALLOW)
                elseif caught:IsPlayer() and not (BARNACLE_GIANT and BARNACLE_GIANT.IsPlayerEatingEnabled()) then
                    -- Global Eating OFF: Hydra bites the player for 80 damage instead of swallowing!
                    local dmg = DamageInfo()
                    dmg:SetDamage(80)
                    dmg:SetDamageType(DMG_SLASH)
                    dmg:SetAttacker(self)
                    dmg:SetInflictor(self)
                    dmg:SetDamagePosition(caught:WorldSpaceCenter())
                    caught:TakeDamageInfo(dmg)

                    local push = caught:GetPos() - self:GetPos()
                    push.z = 0
                    if push:LengthSqr() > 1 then push:Normalize() else push = Vector(1, 0, 0) end
                    caught:SetVelocity(push * 280 + Vector(0, 0, 155))
                    caught:ViewPunch(Angle(-14, math.Rand(-10, 10), math.Rand(-6, 6)))

                    local ed = EffectData()
                    ed:SetOrigin(caught:WorldSpaceCenter())
                    ed:SetColor(0)
                    util.Effect("BloodImpact", ed, true, true)

                    self:EmitSound(BARNACLE_GIANT.PickRandom(cfg.Sounds.crunch), 98, math.random(70, 82), 1.0, CHAN_WEAPON)
                    BARNACLE_GIANT.EmitCaption(self, "[Hydra Plant Barnacle savage bite]", 2.2, 1500, "255,95,85", "hydra_bite", 0.5)
                    head.cooldownUntil = now + (enraged and 1.15 or 1.45)
                    head.lungeTarget = nil
                    self:SetHeadState(idx, PSTATE_RETRACT)
                else
                    local sw = caught:IsPlayer() and BARNACLE_GIANT.BeginGrab(caught, self) or BARNACLE_GIANT.BeginNPCGrab(caught, self)
                    if sw then
                        head.swallowingBomb = false
                        head.swallowEnt = caught
                        caught:SetNoDraw(true)
                        if TBMG_IsNPC(caught) then
                            local w = caught:GetActiveWeapon()
                            if IsValid(w) then w:SetNoDraw(true) end
                        end
                        caught:SetPos(self:GetHeadMouthPos(idx))
                        self:EmitSound(BARNACLE_GIANT.PickRandom(cfg.Sounds.crunch), 96, math.random(72, 84), 1.0, CHAN_WEAPON)
                        self:EmitSound(BARNACLE_GIANT.PickRandom(cfg.Sounds.gulp), 98, math.random(68, 78), 1.0, CHAN_VOICE)
                        BARNACLE_GIANT.EmitCaption(self, "[Hydra Plant Barnacle swallows prey!]", 2.6, 1500, "255,115,90", "hydra_swallow", 0.6)
                        self:SetHeadSwallow(idx, 0)
                        self:SetHeadState(idx, PSTATE_SWALLOW)
                    else
                        head.lungeTarget = nil
                        self:SetHeadState(idx, PSTATE_RETRACT)
                    end
                end
            else
                self:EmitSound(BARNACLE_GIANT.PickRandom(cfg.Sounds.crunch), 90, math.random(90, 102), 0.9, CHAN_WEAPON)
                head.cooldownUntil = now + (enraged and 1.15 or 1.65)
                head.lungeTarget = nil
                self:SetHeadState(idx, PSTATE_RETRACT)
            end
        end

    elseif st == PSTATE_RETRACT then
        if elapsed >= 0.48 then
            self:SetHeadState(idx, PSTATE_IDLE)
        end

    elseif st == PSTATE_SPIT_ACID then
        local tgt = head.acidTarget
        if IsValid(tgt) then
            self:SetHeadYaw(idx, math.ApproachAngle(self:GetHeadYaw(idx), (tgt:GetPos() - self:GetPos()):Angle().y, 12))
            self:SetHeadStrike(idx, tgt:WorldSpaceCenter())
        end
        if not head.acidFired and elapsed >= 0.30 then
            head.acidFired = true
            if IsValid(tgt) then
                self:LaunchHeadAcid(idx, tgt)
            end
        end
        if elapsed >= 0.72 then
            head.acidTarget = nil
            self:SetHeadState(idx, PSTATE_IDLE)
        end

    elseif st == PSTATE_SWALLOW then
        local victim = head.swallowEnt
        local prog = math.Clamp(elapsed / 0.80, 0, 1)
        self:SetHeadSwallow(idx, prog)

        if head.swallowingBomb then
            if prog >= 1.0 then
                head.swallowingBomb = false
                if IsValid(victim) then victim:Remove() end
                head.swallowEnt = nil
                self:SetHeadSwallow(idx, 0)
                self:SetHeadState(idx, PSTATE_IDLE)
                -- Massive internal gut-blast damage (750 HP) without cheap 1-shotting the 10,000 HP Boss!
                self:EmitSound(cfg.Sounds and cfg.Sounds.explode or "ambient/explosions/explode_4.wav", 102, 90, 1.0, CHAN_AUTO)
                BARNACLE_GIANT.EmitCaption(self, "[Muffled internal explosion]", 3.0, 2200, "255,155,80")
                local d = DamageInfo()
                d:SetDamage(750)
                d:SetDamageType(DMG_BLAST)
                d:SetAttacker(self)
                d:SetInflictor(self)
                d:SetDamagePosition(self:GetPos() + Vector(0, 0, 75))
                self:TakeDamageInfo(d)
            end
        else
            local alive = IsValid(victim) and ((victim:IsPlayer() and victim:Alive()) or (TBMG_IsNPC(victim) and victim:Health() > 0))
            if not alive then
                head.swallowEnt = nil
                self:SetHeadSwallow(idx, 0)
                self:SetHeadState(idx, PSTATE_IDLE)
            else
                victim:SetPos(LerpVector(prog, self:GetHeadMouthPos(idx), self:GetPos() + Vector(0, 0, 42)))
                if prog >= 1.0 then
                    head.swallowEnt = nil
                    self:SetHeadSwallow(idx, 0)
                    self:SetHeadState(idx, PSTATE_IDLE)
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
end

function ENT:Think()

    if TBMG_IsAIDisabled and TBMG_IsAIDisabled() then
        self:NextThink(CurTime() + 0.25)
        return true
    end
    local now = CurTime()
    if self.IsDead then
        self:NextThink(now + 0.1)
        return true
    end

    if now >= (self.NextRelRefresh or 0) then
        self.NextRelRefresh = now + 1.2
        self:RefreshNPCHostility()
    end

    -- Very slow passive background regen (+10 HP every 5 seconds while alive; never interrupts combat!)
    if now >= (self.NextPassiveRegen or 0) then
        self.NextPassiveRegen = now + HYDRA_REGEN_PAUSE
        local curHP = self:Health()
        local maxHP = self:GetBossMaxHP()
        if curHP > 0 and curHP < maxHP then
            local healedHP = math.min(maxHP, curHP + HYDRA_REGEN_AMOUNT)
            self:SetHealth(healedHP)
            self:SetBossHP(math.ceil(healedHP))
        end
    end

    -- Enraged Phase: Circular physical Antlion acid ring (<= 50% HP) OR Furious overhead sky-barrage (<= 4,000 HP)!
    local cvWaves = GetConVar("hydra_acid_waves")
    local wavesOn = (not cvWaves) or cvWaves:GetBool()
    if self:IsEnraged() and wavesOn and now >= (self.NextAcidWave or 0) then
        local cvInt = GetConVar("hydra_wave_interval")
        self.NextAcidWave = now + math.Clamp(cvInt and cvInt:GetFloat() or 3.5, 1.0, 12.0)
        self:TriggerAcidWave(now)
    end

    for i = 1, 3 do
        self:ThinkHead(self.Heads[i], now)
    end

    self:NextThink(now + 0.03)
    return true
end
