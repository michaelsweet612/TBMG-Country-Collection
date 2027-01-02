AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

local GRAB_STRUGGLES_NEEDED = 8
local GRAB_SHAKE_DMG        = 10
local GRAB_SHAKE_INTERVAL   = 0.75

function ENT:Initialize()
    self.MaxHP              = 340
    self.IsDead             = false
    self.IsGiantBarnacle    = true
    self.IsTBMGFurry        = true
    self.IsHostileFurry     = true
    self.PrintName          = "Hostile Furry"
    self.SwallowedLarge     = {}
    self.SwallowedHeadcrabs = {}
    self.Stomach            = nil
    self.Bullseye           = nil
    self.GrabbedPlayer      = NULL
    self.NextShakeDmg       = 0
    self.NextShakeSnarl     = 0
    self.NextGrabStruggle   = 0
    self.WalkYaw            = math.Rand(0, 360)
    self.TargetYaw          = self.WalkYaw
    self.NextDecision       = CurTime() + 1.5
    self.NextGrabTime       = CurTime() + 0.8
    self.NextGrowlTime      = CurTime() + 1.5
    self.NextRelRefresh     = 0

    self:SetModel("models/hunter/blocks/cube025x025x025.mdl")
    self:SetNoDraw(false)
    self:PhysicsInit(SOLID_BBOX)
    self:SetCollisionBounds(Vector(-18, -18, 0), Vector(18, 18, 62))
    self:SetMoveType(MOVETYPE_NONE)
    self:SetSolid(SOLID_BBOX)
    self:SetHealth(self.MaxHP)
    self:SetMaxHealth(self.MaxHP)

    self:SetNWBool("BG_OptEatNPCs", true)
    self:SetNWString("PrintName", "Hostile Furry")
    self:SetMoveSpeed(0)
    self:SetJawOpen(0)
    self:SetBellyFullness(0)
    self:SetLungeUntil(0)
    self:SetPunchFlinchEnd(0)
    self:SetIsChasing(false)
    self:SetGrabbedPlayer(NULL)
    self:SetGrabStruggle(0)
    self:SetGrabNeeded(GRAB_STRUGGLES_NEEDED)

    local tr = util.TraceLine({
        start  = self:GetPos() + Vector(0, 0, 36),
        endpos = self:GetPos() - Vector(0, 0, 220),
        filter = { self },
        mask   = MASK_NPCSOLID_BRUSHONLY,
    })
    if tr.Hit then self:SetPos(tr.HitPos) end

    self:CreateStomachChamber()
    self:CreateNPCTargetBullseye()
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
    bull:SetPos(self:GetPos() + Vector(0, 0, 74))
    bull:SetKeyValue("spawnflags", "131072")
    bull:SetKeyValue("health", "99999")
    bull:Spawn()
    bull:Activate()
    bull:SetSolid(SOLID_BBOX)
    bull:SetCollisionBounds(Vector(-18, -18, -16), Vector(18, 18, 20))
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
        return crabs < 12
    end
    return large < 4
end

function ENT:UpdateBellyFullness()
    local large, crabs = self:GetCapacityCounts()
    self:SetBellyFullness(math.Clamp((large / 4) * 0.95 + (crabs / 12) * 0.35, 0, 1.25))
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
    local exitPos = self:GetPos() + fwd * 85 + Vector(0, 0, 22)
    local tr = util.TraceHull({
        start  = self:GetPos() + Vector(0, 0, 36),
        endpos = exitPos,
        mins   = Vector(-16, -16, 0),
        maxs   = Vector(16, 16, 72),
        filter = { self, self.Bullseye },
        mask   = MASK_PLAYERSOLID,
    })
    if tr.Hit then exitPos = tr.HitPos - fwd * 18 end
    return exitPos, fwd * 300 + Vector(0, 0, 175)
end

function ENT:OnVictimPunch()
    if self.IsDead then return end
    self:SetPunchFlinchEnd(CurTime() + 0.32)
end

function ENT:OnVictimEscaped()
    self.NextGrabTime = CurTime() + 2.8
    self:SetJawOpen(1.0)
    self:SetLungeUntil(CurTime() + 0.65)
end

function ENT:OnTakeDamage(dmginfo)
    if self.IsDead then return end
    local dmg = dmginfo:GetDamage()
    if dmg <= 0 then return end
    self:SetHealth(self:Health() - dmg)
    self:SetPunchFlinchEnd(CurTime() + 0.22)
    self:EmitSound("npc/fast_zombie/wake1.wav", 86, math.random(92, 108), 0.9, CHAN_VOICE)

    if self:Health() <= 0 then
        self.IsDead = true
        if IsValid(self.GrabbedPlayer) then self:ReleaseGrabbedPlayer(false) end
        if IsValid(self.Bullseye) then self.Bullseye:Remove() end
        for _, v in ipairs(self:GetAllSwallowed()) do
            BARNACLE_GIANT.ReleaseAnyVictim(v, false, false)
        end
        if IsValid(self.Stomach) then self.Stomach:Remove() end
        self:EmitSound("npc/barnacle/barnacle_die1.wav", 92, 95, 1.0, CHAN_VOICE)
        local ed = EffectData()
        ed:SetOrigin(self:GetPos() + Vector(0, 0, 36))
        ed:SetScale(1.4)
        util.Effect("balloon_pop", ed, true, true)
        self:Remove()
    end
end

function ENT:OnRemove()
    if IsValid(self.GrabbedPlayer) then self:ReleaseGrabbedPlayer(false) end
    if IsValid(self.Bullseye) then self.Bullseye:Remove() end
    for _, v in ipairs(self:GetAllSwallowed()) do
        BARNACLE_GIANT.ReleaseAnyVictim(v, false, false)
    end
    if IsValid(self.Stomach) then self.Stomach:Remove() end
end

-- ============================================================================
-- GRAB & SHAKE GRAPPLE (used when Global Eating is OFF)
-- ============================================================================
function ENT:BeginGrabShake(ply)
    if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return false end
    if IsValid(self.GrabbedPlayer) then return false end
    if ply:GetNWBool("TBMG_FurryGrabbed", false) then return false end
    if BARNACLE_GIANT and BARNACLE_GIANT.IsPlayerTrappedAnywhere and BARNACLE_GIANT.IsPlayerTrappedAnywhere(ply) then return false end
    local now = CurTime()
    if now < (ply.TBMG_FurryGrabImmuneUntil or 0) then return false end

    if ply:InVehicle() then ply:ExitVehicle() end

    self.GrabbedPlayer    = ply
    self.NextShakeDmg     = now + 0.55
    self.NextShakeSnarl   = now + 0.1
    self.NextGrabStruggle = now + 0.12
    self:SetGrabbedPlayer(ply)
    self:SetGrabStruggle(0)
    self:SetGrabNeeded(GRAB_STRUGGLES_NEEDED)
    self:SetJawOpen(0.9)

    ply:SetNWBool("TBMG_FurryGrabbed", true)
    ply:SetNWEntity("TBMG_FurryGrabber", self)
    ply:SetMoveType(MOVETYPE_NONE)
    ply:ViewPunch(Angle(12, math.Rand(-10, 10), math.Rand(-8, 8)))

    self:EmitSound("npc/fast_zombie/fz_scream1.wav", 92, math.random(78, 92), 1.0, CHAN_VOICE)
    self:EmitSound("physics/body/body_medium_impact_hard" .. math.random(1, 6) .. ".wav", 90, math.random(92, 106), 1.0, CHAN_WEAPON)
    if TBMG_SendGuide then
        TBMG_SendGuide(ply, "[Hostile Furry] Mash [CLICK], [E], or [SPACE] to break free!")
    end
    if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
        BARNACLE_GIANT.EmitCaption(self, "[Hostile Furry growl]", 2.4, 1200, "255,95,95", "hfurry_grab", 0.5)
    end
    return true
end

function ENT:ReleaseGrabbedPlayer(escapedByStruggle)
    local ply = self.GrabbedPlayer
    self.GrabbedPlayer = NULL
    self:SetGrabbedPlayer(NULL)
    self:SetGrabStruggle(0)

    if IsValid(ply) then
        ply:SetNWBool("TBMG_FurryGrabbed", false)
        ply:SetNWEntity("TBMG_FurryGrabber", NULL)
        ply.TBMG_FurryGrabImmuneUntil = CurTime() + 3.2
        if ply:Alive() then
            ply:SetMoveType(MOVETYPE_WALK)
            local fwd = Angle(0, self.WalkYaw or 0, 0):Forward()
            local exitGoal = self:GetPos() + fwd * 76 + Vector(0, 0, 16)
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
                ply:SetVelocity(fwd * 320 + Vector(0, 0, 190))
                if TBMG_NotifyEvent then TBMG_NotifyEvent(ply, "[Hostile Furry] You broke free from the Hostile Furry's grip!") end
            end
        end
    end

    if not self.IsDead then
        self.NextGrabTime = CurTime() + 2.8
        self:SetJawOpen(0.35)
        if escapedByStruggle then
            self:SetPunchFlinchEnd(CurTime() + 0.55)
            self:EmitSound("npc/fast_zombie/wake1.wav", 90, 108, 1.0, CHAN_VOICE)
        end
    end
end

function ENT:OnGrabStruggleInput(ply)
    if self.IsDead or not IsValid(self.GrabbedPlayer) or self.GrabbedPlayer ~= ply then return end
    local now = CurTime()
    if now < (self.NextGrabStruggle or 0) then return end
    self.NextGrabStruggle = now + 0.12

    local cnt = self:GetGrabStruggle() + 1
    self:SetGrabStruggle(cnt)
    self:SetPunchFlinchEnd(now + 0.22)
    self:EmitSound("physics/body/body_medium_impact_soft" .. math.random(1, 7) .. ".wav", 86, math.random(98, 114), 0.9, CHAN_AUTO)
    ply:ViewPunch(Angle(-5, math.Rand(-6, 6), 0))

    if cnt >= GRAB_STRUGGLES_NEEDED then
        self:ReleaseGrabbedPlayer(true)
    end
end

hook.Add("KeyPress", "TBMG_HostileFurryGrabStruggle", function(ply, key)
    if key ~= IN_ATTACK and key ~= IN_ATTACK2 and key ~= IN_USE and key ~= IN_JUMP and key ~= IN_RELOAD then return end
    if not IsValid(ply) or not ply:Alive() or not ply:GetNWBool("TBMG_FurryGrabbed", false) then return end
    local grabber = ply:GetNWEntity("TBMG_FurryGrabber", NULL)
    if IsValid(grabber) and grabber.OnGrabStruggleInput then
        grabber:OnGrabStruggleInput(ply)
    end
end)

local function ClearHostileFurryGrab(ply)
    if not IsValid(ply) or not ply:GetNWBool("TBMG_FurryGrabbed", false) then return end
    local grabber = ply:GetNWEntity("TBMG_FurryGrabber", NULL)
    if IsValid(grabber) and grabber.ReleaseGrabbedPlayer then
        grabber:ReleaseGrabbedPlayer(false)
    else
        ply:SetNWBool("TBMG_FurryGrabbed", false)
        ply:SetNWEntity("TBMG_FurryGrabber", NULL)
        if ply:Alive() and ply:GetMoveType() == MOVETYPE_NONE then
            ply:SetMoveType(MOVETYPE_WALK)
        end
    end
end

hook.Add("PlayerDeath",       "TBMG_HostileFurryReleaseOnDeath",       ClearHostileFurryGrab)
hook.Add("PlayerSilentDeath", "TBMG_HostileFurryReleaseOnSilentDeath", ClearHostileFurryGrab)
hook.Add("PlayerSpawn",       "TBMG_HostileFurryClearOnSpawn",         ClearHostileFurryGrab)

hook.Add("PlayerDisconnected", "TBMG_HostileFurryReleaseOnDisc", function(ply)
    if not IsValid(ply) then return end
    local grabber = ply:GetNWEntity("TBMG_FurryGrabber", NULL)
    if IsValid(grabber) and grabber.GrabbedPlayer == ply then
        grabber.GrabbedPlayer = NULL
        grabber:SetGrabbedPlayer(NULL)
        grabber:SetGrabStruggle(0)
    end
end)

function ENT:FindNearestPrey(pos, maxDist)
    local best, bestD2 = nil, maxDist * maxDist
    local now = CurTime()
    local eatOn = BARNACLE_GIANT and BARNACLE_GIANT.IsPlayerEatingEnabled()
    for _, ent in ipairs(ents.FindInSphere(pos, maxDist)) do
        if IsValid(ent) and ent ~= self and ent ~= self.Bullseye and BARNACLE_GIANT and BARNACLE_GIANT.CanGrabTarget(ent, self) then
            if ent:IsPlayer() then
                if ent:GetNWBool("TBMG_FurryGrabbed", false) then continue end
                if not eatOn and now < (ent.TBMG_FurryGrabImmuneUntil or 0) then continue end
                -- Respect Normal Plant bush stealth if player wasn't spotted going inside!
                if ent:GetNWBool("TBMG_HiddenInBush", false) then
                    if not (ent.TBMG_BushExposedBy and ent.TBMG_BushExposedBy[self]) then
                        continue
                    end
                end
            end
            local d2 = ent:GetPos():DistToSqr(pos)
            if d2 < bestD2 then
                local tr = util.TraceLine({
                    start  = pos + Vector(0, 0, 52),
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
    return best, math.sqrt(bestD2)
end

function ENT:SwallowPrey(prey)
    if not IsValid(prey) or not BARNACLE_GIANT then return false end
    if prey:IsPlayer() and not BARNACLE_GIANT.IsPlayerEatingEnabled() then
        return self:BeginGrabShake(prey)
    end
    local sw = prey:IsPlayer() and BARNACLE_GIANT.BeginGrab(prey, self) or BARNACLE_GIANT.BeginNPCGrab(prey, self)
    if not sw then return false end

    local stomach = self:CreateStomachChamber()
    local largeCnt = self:GetCapacityCounts()
    self:SetJawOpen(1.0)
    self:SetLungeUntil(CurTime() + 0.75)
    self:EmitSound("npc/barnacle/barnacle_crunch2.wav", 94, math.random(84, 96), 1.0, CHAN_WEAPON)
    self:EmitSound("npc/barnacle/barnacle_gulp1.wav", 96, math.random(82, 92), 1.0, CHAN_VOICE)

    if prey:IsPlayer() then
        if TBMG_SendGuide then TBMG_SendGuide(prey, "[Hostile Furry] Punch with Fists to escape!") end
        BARNACLE_GIANT.EmitCaption(self, "[Hostile Furry gulp]", 2.6, 1200, "255,95,95", "hfurry_eat", 0.6)
        BARNACLE_GIANT.EnterEatenState(prey, self, stomach, largeCnt)
    else
        BARNACLE_GIANT.EmitCaption(self, "[Hostile Furry gulp]", 2.4, 1100, "255,110,95", "hfurry_eat_npc", 1.2)
        BARNACLE_GIANT.EnterNPCEaten(prey, self, stomach)
    end
    self.NextGrabTime = CurTime() + 1.65
    return true
end

function ENT:Think()
    if self.IsDead then return end
    local now = CurTime()
    if TBMG_IsAIDisabled and TBMG_IsAIDisabled() then
        self:SetMoveSpeed(0)
        self:NextThink(now + 0.25)
        return true
    end
    local dt  = 0.05
    local pos = self:GetPos()

    if IsValid(self.Bullseye) then
        self.Bullseye:SetPos(pos + Vector(0, 0, 74))
    end

    -- Active Grab-and-Shake grapple loop (Global Eating OFF)
    if IsValid(self.GrabbedPlayer) then
        local victim = self.GrabbedPlayer
        if not victim:Alive() or not victim:GetNWBool("TBMG_FurryGrabbed", false) then
            self:ReleaseGrabbedPlayer(false)
        else
            local shakePhase = math.sin(now * 22)
            local shakeBounce = math.abs(math.cos(now * 22))
            local baseAng = Angle(0, self.WalkYaw or 0, 0)
            local fwd   = baseAng:Forward()
            local right = baseAng:Right()

            self:SetMoveSpeed(0)
            self:SetIsChasing(true)
            self:SetJawOpen(0.55 + math.abs(shakePhase) * 0.45)
            self:SetAngles(Angle(0, (self.WalkYaw or 0) + shakePhase * 18, 0))

            local holdGoal = pos + fwd * 44 + right * (shakePhase * 14) + Vector(0, 0, 14 + shakeBounce * 8)
            local trHold = util.TraceHull({
                start  = pos + Vector(0, 0, 18),
                endpos = holdGoal,
                mins   = Vector(-16, -16, 0),
                maxs   = Vector(16, 16, 72),
                filter = { self, self.Bullseye, victim },
                mask   = MASK_PLAYERSOLID,
            })
            victim:SetPos(trHold.Hit and (trHold.HitPos - fwd * 8) or holdGoal)
            victim:SetMoveType(MOVETYPE_NONE)
            victim:ViewPunch(Angle(math.sin(now * 24) * 3.4, shakePhase * 4.8, shakePhase * 4.2))

            if now >= (self.NextShakeSnarl or 0) then
                self.NextShakeSnarl = now + 1.35
                self:EmitSound("npc/fast_zombie/fz_scream1.wav", 88, math.random(78, 96), 0.85, CHAN_VOICE)
            end

            if now >= (self.NextShakeDmg or 0) then
                self.NextShakeDmg = now + GRAB_SHAKE_INTERVAL
                self:EmitSound("physics/body/body_medium_impact_hard" .. math.random(1, 6) .. ".wav", 88, math.random(92, 108), 0.95, CHAN_WEAPON)
                local dmg = DamageInfo()
                dmg:SetDamage(GRAB_SHAKE_DMG)
                dmg:SetDamageType(DMG_CLUB)
                dmg:SetAttacker(self)
                dmg:SetInflictor(self)
                dmg:SetDamagePosition(victim:WorldSpaceCenter())
                victim:TakeDamageInfo(dmg)
            end

            self:NextThink(now + 0.03)
            return true
        end
    end

    if now >= (self.NextRelRefresh or 0) and IsValid(self.Bullseye) then
        self.NextRelRefresh = now + 1.5
        for _, npc in ipairs(ents.FindInSphere(pos, 1400)) do
            if IsValid(npc) and npc:IsNPC() and npc ~= self.Bullseye and npc:Health() > 0 and not npc.BG_BullseyeOwner then
                npc:AddEntityRelationship(self.Bullseye, D_HT, 95)
            end
        end
    end

    local prey, dist = self:FindNearestPrey(pos, 1350)
    local speed = 0

    if IsValid(prey) then
        self:SetIsChasing(true)
        self.TargetYaw = (prey:GetPos() - pos):Angle().y
        local jawGoal = math.Clamp(1.0 - ((dist - 70) / 280), 0.25, 1.0)
        self:SetJawOpen(jawGoal)

        if now >= (self.NextGrowlTime or 0) then
            self.NextGrowlTime = now + math.Rand(3.2, 5.4)
            self:EmitSound("npc/fast_zombie/fz_scream1.wav", 86, math.random(76, 92), 0.78, CHAN_VOICE)
            if prey:IsPlayer() and BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
                BARNACLE_GIANT.EmitCaption(self, "[Hostile Furry snarl]", 2.2, 1100, "255,105,95", "hfurry_snarl", 2.8)
            end
        end

        if dist <= 78 and math.abs(prey:GetPos().z - pos.z) <= 84 and now >= (self.NextGrabTime or 0) then
            self:SwallowPrey(prey)
            speed = 0
        else
            speed = 235
        end
    else
        self:SetIsChasing(false)
        self:SetJawOpen(now < self:GetLungeUntil() and 1.0 or 0.0)
        if now >= self.NextDecision then
            self.IsIdling = (math.random() < 0.25)
            self.NextDecision = now + math.Rand(2.5, 5.2)
            if not self.IsIdling then
                self.TargetYaw = self.WalkYaw + math.Rand(-110, 110)
            end
        end
        speed = self.IsIdling and 0 or 125
    end

    local yawDiff = math.AngleDifference(self.TargetYaw, self.WalkYaw)
    self.WalkYaw = self.WalkYaw + math.Clamp(yawDiff, -340 * dt, 340 * dt)
    self:SetAngles(Angle(0, self.WalkYaw, 0))

    local actualSpeed = 0
    if speed > 1 then
        local fwd  = Angle(0, self.WalkYaw, 0):Forward()
        local step = fwd * (speed * dt)
        local wallTr = util.TraceHull({
            start  = pos + Vector(0, 0, 18),
            endpos = pos + Vector(0, 0, 18) + fwd * 30,
            mins   = Vector(-16, -16, 0),
            maxs   = Vector( 16,  16, 48),
            filter = { self, self.Bullseye },
            mask   = MASK_NPCSOLID_BRUSHONLY,
        })
        if wallTr.Hit then
            self.TargetYaw = self.WalkYaw + (math.random() < 0.5 and 110 or -110)
        else
            local groundTr = util.TraceLine({
                start  = pos + step + Vector(0, 0, 38),
                endpos = pos + step - Vector(0, 0, 68),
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

    self:SetMoveSpeed(actualSpeed)
    self:NextThink(now + dt)
    return true
end
