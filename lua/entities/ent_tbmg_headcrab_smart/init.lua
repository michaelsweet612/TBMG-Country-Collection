AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- ============================================================================
-- SMART HEADCRAB (100% Standalone Custom Entity — Stock npc_headcrab untouched!)
-- Intelligently predicts movement, leaps onto your head, clamps on, and controls
-- your body like a regular HL2 Zombie while keeping you ALIVE so you can
-- struggle & break free!
-- ============================================================================

local ZOMBIE_GROANS = {
    "npc/zombie/zombie_voice_idle1.wav",
    "npc/zombie/zombie_voice_idle2.wav",
    "npc/zombie/zombie_voice_idle4.wav",
    "npc/zombie/zombie_voice_idle6.wav",
    "npc/zombie/zombie_voice_idle9.wav",
}

local BREAK_STRUGGLES_NEEDED = 10

function ENT:Initialize()
    self.IsDead          = false
    self.IsSmartHeadcrab = true
    self.PrintName       = "Smart Headcrab"
    self.State           = "stalk" -- "stalk" | "leap" | "latched" | "stunned"
    self.StateStart      = CurTime()
    self.WalkYaw         = math.Rand(0, 360)
    self.TargetYaw       = self.WalkYaw
    self.AirVel          = Vector(0, 0, 0)
    self.Host            = NULL
    self.NextDecision    = CurTime() + 1.0
    self.NextBiteTime    = 0
    self.NextGroanTime   = 0
    self.NextStruggleAt  = 0
    self.StunEnd         = 0
    self.Bullseye        = nil

    self:SetModel("models/headcrabclassic.mdl")
    self:SetColor(Color(195, 115, 110)) -- Distinct sharp dark-crimson smart hue!
    self:SetSolid(SOLID_BBOX)
    self:SetMoveType(MOVETYPE_NONE)
    self:SetCollisionBounds(Vector(-12, -12, 0), Vector(12, 12, 16))
    self:SetHealth(55)
    self:SetMaxHealth(55)

    self:SetHostEntity(NULL)
    self:SetBreakProgress(0)
    self:SetBreakNeeded(BREAK_STRUGGLES_NEEDED)
    self:SetZombieYaw(self.WalkYaw)

    local tr = util.TraceLine({
        start  = self:GetPos() + Vector(0, 0, 24),
        endpos = self:GetPos() - Vector(0, 0, 180),
        filter = { self },
        mask   = MASK_NPCSOLID_BRUSHONLY,
    })
    if tr.Hit then self:SetPos(tr.HitPos) end

    local runSeq = self:LookupSequence("Run1")
    if runSeq and runSeq >= 0 then self:ResetSequence(runSeq) end
end

function ENT:LatchOntoHost(host)
    if not IsValid(host) then return end
    self.State        = "latched"
    self.StateStart   = CurTime()
    self.Host         = host
    self.NextBiteTime = CurTime() + 1.8
    self.NextGroanTime = CurTime() + 0.4

    self:SetHostEntity(host)
    self:SetBreakProgress(0)
    self:SetBreakNeeded(BREAK_STRUGGLES_NEEDED)
    self:SetSolid(SOLID_NONE)
    self:SetCollisionGroup(COLLISION_GROUP_IN_VEHICLE)
    self:EmitSound("npc/headcrab/headbite.wav", 92, 96, 1.0, CHAN_WEAPON)

    if host:IsPlayer() then
        host:SetNWBool("TBMG_HeadcrabControlled", true)
        host:SetNWEntity("TBMG_AttachedHeadcrab", self)
        host:ViewPunch(Angle(-14, math.Rand(-10, 10), math.Rand(-8, 8)))
        if TBMG_SendGuide then TBMG_SendGuide(host, "[Smart Headcrab] Rapidly press [LMB], [E], or [SPACE] to break free!") end
        if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
            BARNACLE_GIANT.EmitCaption(self, "[Headcrab shriek]", 2.6, 1100, "255,110,95", "smart_latch", 0.5)
        end
    end
end

function ENT:DetachFromHost(forcedByPlayer)
    local host = self.Host
    self.Host = NULL
    self:SetHostEntity(NULL)
    self:SetBreakProgress(0)

    if IsValid(host) and host:IsPlayer() then
        host:SetNWBool("TBMG_HeadcrabControlled", false)
        host:SetNWEntity("TBMG_AttachedHeadcrab", NULL)
        host.TBMG_SmartCrabImmuneUntil = CurTime() + 3.2
        if forcedByPlayer then
            if TBMG_NotifyEvent then TBMG_NotifyEvent(host, "[Smart Headcrab] You pried the Smart Headcrab off your head!") end
        end
    end

    if not self.IsDead then
        local ejectDir = IsValid(host) and host:GetForward() or Angle(0, self.WalkYaw, 0):Forward()
        ejectDir.z = 0
        if ejectDir:LengthSqr() < 0.01 then ejectDir = Vector(1, 0, 0) else ejectDir:Normalize() end

        self.State      = "stunned"
        self.StunEnd    = CurTime() + 2.4
        self.StateStart = CurTime()
        self.AirVel     = ejectDir * 240 + Vector(0, 0, 180)
        self:SetSolid(SOLID_BBOX)
        self:SetCollisionGroup(COLLISION_GROUP_NONE)
        if IsValid(host) then
            self:SetPos(host:EyePos() + ejectDir * 32)
        end
        self:EmitSound("npc/headcrab/pain1.wav", 88, 106, 1.0, CHAN_VOICE)
    end
end

function ENT:RegisterPlayerStruggle(ply)
    if self.IsDead or self.State ~= "latched" or self.Host ~= ply then return end
    local now = CurTime()
    if now < (self.NextStruggleAt or 0) then return end
    self.NextStruggleAt = now + 0.14

    local prog = self:GetBreakProgress() + 1
    self:SetBreakProgress(prog)
    ply:EmitSound("physics/flesh/flesh_squishy_impact_hard" .. math.random(1, 4) .. ".wav", 80, math.random(98, 114), 0.9, CHAN_AUTO)
    ply:ViewPunch(Angle(math.Rand(-4, 4), math.Rand(-6, 6), math.Rand(-5, 5)))

    if prog >= BREAK_STRUGGLES_NEEDED then
        self:DetachFromHost(true)
    end
end

hook.Add("KeyPress", "TBMG_SmartHeadcrabBreakFree", function(ply, key)
    if key ~= IN_ATTACK and key ~= IN_USE and key ~= IN_JUMP then return end
    if not IsValid(ply) or not ply:Alive() or not ply:GetNWBool("TBMG_HeadcrabControlled", false) then return end
    local crab = ply:GetNWEntity("TBMG_AttachedHeadcrab", NULL)
    if IsValid(crab) and crab.RegisterPlayerStruggle then
        crab:RegisterPlayerStruggle(ply)
    end
end)

hook.Add("PlayerDeath", "TBMG_SmartHeadcrabReleaseOnDeath", function(ply)
    if not IsValid(ply) or not ply:GetNWBool("TBMG_HeadcrabControlled", false) then return end
    local crab = ply:GetNWEntity("TBMG_AttachedHeadcrab", NULL)
    if IsValid(crab) and crab.DetachFromHost then
        crab:DetachFromHost(false)
    else
        ply:SetNWBool("TBMG_HeadcrabControlled", false)
        ply:SetNWEntity("TBMG_AttachedHeadcrab", NULL)
    end
end)

function ENT:OnTakeDamage(dmginfo)
    if self.IsDead then return end
    self:SetHealth(self:Health() - dmginfo:GetDamage())
    self:EmitSound("npc/headcrab/pain2.wav", 84, 96, 0.9, CHAN_VOICE)
    if self:Health() <= 0 then
        self.IsDead = true
        if IsValid(self.Host) then self:DetachFromHost(false) end
        self:EmitSound("npc/headcrab/die2.wav", 88, 94, 1.0, CHAN_VOICE)
        local ed = EffectData()
        ed:SetOrigin(self:GetPos() + Vector(0, 0, 8))
        ed:SetColor(1)
        util.Effect("BloodImpact", ed, true, true)
        self:Remove()
    end
end

function ENT:OnRemove()
    if IsValid(self.Host) then
        local h = self.Host
        self.Host = NULL
        if h:IsPlayer() then
            h:SetNWBool("TBMG_HeadcrabControlled", false)
            h:SetNWEntity("TBMG_AttachedHeadcrab", NULL)
        end
    end
end

function ENT:FindSmartTarget(pos)
    local best, bestD2 = nil, 1050 * 1050
    for _, ply in ipairs(player.GetAll()) do
        if IsValid(ply) and ply:Alive()
            and not ply:GetNWBool("TBMG_HeadcrabControlled", false)
            and not ply:GetNWBool("TBMG_HiddenInBush", false)
            and not (BARNACLE_GIANT and BARNACLE_GIANT.IsPlayerSwallowed(ply))
            and CurTime() >= (ply.TBMG_SmartCrabImmuneUntil or 0)
        then
            local d2 = ply:GetPos():DistToSqr(pos)
            if d2 < bestD2 then
                local tr = util.TraceLine({
                    start  = pos + Vector(0, 0, 16),
                    endpos = ply:EyePos(),
                    filter = { self, ply },
                    mask   = MASK_SOLID_BRUSHONLY,
                })
                if not tr.Hit then
                    bestD2 = d2
                    best = ply
                end
            end
        end
    end
    return best, math.sqrt(bestD2)
end

function ENT:Think()

    if TBMG_IsAIDisabled and TBMG_IsAIDisabled() then
        self:NextThink(CurTime() + 0.25)
        return true
    end
    if self.IsDead then return end
    local now = CurTime()
    local dt  = 0.03
    local pos = self:GetPos()

    if self.State == "latched" then
        local host = self.Host
        local alive = IsValid(host) and ((host:IsPlayer() and host:Alive()) or (host:IsNPC() and host:Health() > 0))
        if not alive or (host:IsPlayer() and BARNACLE_GIANT and BARNACLE_GIANT.IsPlayerSwallowed(host)) then
            self:DetachFromHost(false)
            self:NextThink(now + dt)
            return true
        end

        -- Mount visibly right on top of the host's head!
        local headBone = host:LookupBone("ValveBiped.Bip01_Head1")
        local headPos = host:EyePos() + Vector(0, 0, 4)
        if headBone then
            local m = host:GetBoneMatrix(headBone)
            if m and m:GetTranslation():LengthSqr() > 1 then
                headPos = m:GetTranslation() + Vector(0, 0, 4)
            end
        end
        self:SetPos(headPos)
        self:SetAngles(Angle(0, host:EyeAngles().y, 0))

        -- Pick a creepy zombie-shamble direction (toward nearest living bystander/NPC, or wandering forward!)
        local bestAimYaw = self:GetZombieYaw()
        local hostPos = host:GetPos()
        local nearBystander, bestD2 = nil, 900 * 900
        for _, ent in ipairs(ents.FindInSphere(hostPos, 900)) do
            if IsValid(ent) and ent ~= host and ent ~= self and ((((not (TBMG_IgnorePlayers and TBMG_IgnorePlayers())) and ent:IsPlayer() and ent:Alive())) or (ent:IsNPC() and ent:Health() > 0 and not ent.BG_BullseyeOwner)) then
                local d2 = ent:GetPos():DistToSqr(hostPos)
                if d2 < bestD2 then
                    bestD2 = d2
                    nearBystander = ent
                end
            end
        end
        if IsValid(nearBystander) then
            bestAimYaw = (nearBystander:GetPos() - hostPos):Angle().y
        else
            bestAimYaw = bestAimYaw + math.sin(now * 0.9) * 35 * dt
        end
        self:SetZombieYaw(bestAimYaw)

        -- Authentic HL2 Zombie groans from your controlled body!
        if now >= (self.NextGroanTime or 0) then
            self.NextGroanTime = now + math.Rand(2.4, 4.2)
            host:EmitSound(ZOMBIE_GROANS[math.random(1, #ZOMBIE_GROANS)], 84, math.random(92, 108), 0.9, CHAN_VOICE)
        end

        -- Gentle head-nibbling damage while keeping you alive long enough to fight back & break free!
        if now >= (self.NextBiteTime or 0) then
            self.NextBiteTime = now + 2.2
            host:EmitSound("npc/headcrab/headbite.wav", 78, math.random(92, 106), 0.8, CHAN_AUTO)
            local dmg = DamageInfo()
            dmg:SetDamage(4)
            dmg:SetDamageType(DMG_SLASH)
            dmg:SetAttacker(self)
            dmg:SetInflictor(self)
            host:TakeDamageInfo(dmg)
        end

    elseif self.State == "stunned" then
        self.AirVel.z = self.AirVel.z - 620 * dt
        local nextPos = pos + self.AirVel * dt
        local tr = util.TraceHull({
            start  = pos + Vector(0, 0, 6),
            endpos = nextPos + Vector(0, 0, 6),
            mins   = Vector(-10, -10, -4),
            maxs   = Vector( 10,  10, 12),
            filter = { self },
            mask   = MASK_SOLID_BRUSHONLY,
        })
        if tr.Hit then
            self:SetPos(tr.HitPos)
            self.AirVel = Vector(0, 0, 0)
        else
            self:SetPos(nextPos)
        end
        if now >= (self.StunEnd or 0) then
            self.State = "stalk"
        end

    elseif self.State == "leap" then
        self.AirVel.z = self.AirVel.z - 600 * dt
        local nextPos = pos + self.AirVel * dt

        -- Check if we reached a living player's head/body mid-air!
        for _, ply in ipairs(player.GetAll()) do
            if IsValid(ply) and ply:Alive()
                and not ply:GetNWBool("TBMG_HeadcrabControlled", false)
                and CurTime() >= (ply.TBMG_SmartCrabImmuneUntil or 0)
            then
                if nextPos:DistToSqr(ply:EyePos()) <= (38 * 38) or nextPos:DistToSqr(ply:WorldSpaceCenter()) <= (36 * 36) then
                    self:LatchOntoHost(ply)
                    self:NextThink(now + dt)
                    return true
                end
            end
        end

        local tr = util.TraceHull({
            start  = pos + Vector(0, 0, 6),
            endpos = nextPos + Vector(0, 0, 6),
            mins   = Vector(-10, -10, -4),
            maxs   = Vector( 10,  10, 12),
            filter = { self },
            mask   = MASK_SOLID_BRUSHONLY,
        })
        if tr.Hit and (now - self.StateStart) >= 0.14 then
            -- Smart Headcrab lands cleanly on its feet and immediately stalks again!
            self:SetPos(tr.HitPos)
            self.State = "stalk"
            local runSeq = self:LookupSequence("Run1")
            if runSeq and runSeq >= 0 then self:ResetSequence(runSeq) end
        else
            self:SetPos(nextPos)
        end

    else -- "stalk"
        local tgt, dist = self:FindSmartTarget(pos)
        local speed = 135
        if IsValid(tgt) then
            -- Predict player velocity so the Smart Headcrab leads its jump cleanly onto their head!
            local predPos = tgt:EyePos() + tgt:GetVelocity() * 0.25
            self.TargetYaw = (predPos - pos):Angle().y
            speed = 195

            if dist <= 275 and dist >= 32 then
                local diff = predPos - (pos + Vector(0, 0, 12))
                local horiz = Vector(diff.x, diff.y, 0):Length()
                local flightT = math.Clamp(horiz / 460, 0.28, 0.72)
                local vx = diff.x / flightT
                local vy = diff.y / flightT
                local vz = (diff.z + 0.5 * 600 * flightT * flightT) / flightT
                self.State      = "leap"
                self.StateStart = now
                self.AirVel     = Vector(vx, vy, math.Clamp(vz, 175, 480))
                self.WalkYaw    = self.TargetYaw
                self:SetAngles(Angle(0, self.WalkYaw, 0))
                self:EmitSound("npc/headcrab/attack1.wav", 88, math.random(86, 98), 1.0, CHAN_VOICE)
                local jSeq = self:LookupSequence("Jumpattack_broadcast")
                if jSeq and jSeq >= 0 then self:ResetSequence(jSeq) end
                self:NextThink(now + dt)
                return true
            end
        elseif now >= self.NextDecision then
            self.NextDecision = now + math.Rand(1.8, 3.6)
            self.TargetYaw = self.WalkYaw + math.Rand(-95, 95)
        end

        local yawDiff = math.AngleDifference(self.TargetYaw, self.WalkYaw)
        self.WalkYaw = self.WalkYaw + math.Clamp(yawDiff, -380 * dt, 380 * dt)
        self:SetAngles(Angle(0, self.WalkYaw, 0))

        local fwd = Angle(0, self.WalkYaw, 0):Forward()
        local step = fwd * (speed * dt)
        local wallTr = util.TraceHull({
            start  = pos + Vector(0, 0, 10),
            endpos = pos + Vector(0, 0, 10) + fwd * 22,
            mins   = Vector(-10, -10, 0),
            maxs   = Vector( 10,  10, 14),
            filter = { self },
            mask   = MASK_NPCSOLID_BRUSHONLY,
        })
        if wallTr.Hit then
            self.TargetYaw = self.WalkYaw + 110
        else
            local groundTr = util.TraceLine({
                start  = pos + step + Vector(0, 0, 24),
                endpos = pos + step - Vector(0, 0, 48),
                filter = { self },
                mask   = MASK_NPCSOLID_BRUSHONLY,
            })
            if groundTr.Hit and not groundTr.StartSolid then
                self:SetPos(groundTr.HitPos)
            else
                self.TargetYaw = self.WalkYaw + 140
            end
        end
    end

    self:FrameAdvance(dt)
    self:NextThink(now + dt)
    return true
end
