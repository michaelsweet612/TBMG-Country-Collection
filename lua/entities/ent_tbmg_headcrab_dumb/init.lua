AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- ============================================================================
-- DUMB HEADCRAB (100% Standalone Custom Entity — Stock npc_headcrab untouched!)
-- Scuttles eagerly toward prey, purposely launches its lunge WILDLY off-target,
-- tumbles helplessly through the air, and DIES INSTANTLY on touching the ground!
-- ============================================================================

function ENT:Initialize()
    self.IsDead         = false
    self.IsDumbHeadcrab = true
    self.PrintName      = "Dumb Headcrab"
    self.State          = "scuttle" -- "scuttle" | "windup" | "airborne"
    self.StateStart     = CurTime()
    self.WalkYaw        = math.Rand(0, 360)
    self.TargetYaw      = self.WalkYaw
    self.NextDecision   = CurTime() + 1.0
    self.AirVel         = Vector(0, 0, 0)
    self.TumbleAng      = Angle(0, 0, 0)
    self.TumbleRate     = Angle(0, 0, 0)

    self:SetModel("models/headcrabclassic.mdl")
    self:SetSolid(SOLID_BBOX)
    self:SetMoveType(MOVETYPE_NONE)
    self:SetCollisionBounds(Vector(-12, -12, 0), Vector(12, 12, 16))
    self:SetHealth(25)
    self:SetMaxHealth(25)
    self:SetIsAirborneFail(false)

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

function ENT:DieSplat(fromFailLanding)
    if self.IsDead then return end
    self.IsDead = true
    self:SetSolid(SOLID_NONE)

    local pos = self:GetPos()
    self:EmitSound("npc/headcrab/die1.wav", 86, fromFailLanding and 126 or 100, 1.0, CHAN_VOICE)
    if fromFailLanding then
        self:EmitSound("physics/flesh/flesh_squishy_impact_hard2.wav", 88, 112, 1.0, CHAN_AUTO)
        if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
            BARNACLE_GIANT.EmitCaption(self, "[Headcrab splat]", 2.2, 1100, "255,210,115", "dumb_crab_splat", 0.5)
        end
    end

    local ed = EffectData()
    ed:SetOrigin(pos + Vector(0, 0, 8))
    ed:SetColor(1)
    util.Effect("BloodImpact", ed, true, true)

    -- Leave a brief ragdoll-like squished pose or spawn quick gibs & remove cleanly
    local rag = ents.Create("prop_ragdoll")
    if IsValid(rag) then
        rag:SetModel("models/headcrabclassic.mdl")
        rag:SetPos(pos + Vector(0, 0, 6))
        rag:SetAngles(Angle(180, self:GetAngles().y, 0))
        rag:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
        rag:Spawn()
        rag:Activate()
        timer.Simple(12, function() if IsValid(rag) then rag:Remove() end end)
    end

    self:Remove()
end

function ENT:OnTakeDamage(dmginfo)
    if self.IsDead then return end
    self:SetHealth(self:Health() - dmginfo:GetDamage())
    if self:Health() <= 0 then
        self:DieSplat(false)
    end
end

function ENT:FindNearestTarget(pos)
    local best, bestD2 = nil, 900 * 900
    if not (TBMG_IgnorePlayers and TBMG_IgnorePlayers()) then
        for _, ply in ipairs(player.GetAll()) do
            if IsValid(ply) and ply:Alive() and not ply:GetNWBool("TBMG_HiddenInBush", false) then
                local d2 = ply:GetPos():DistToSqr(pos)
                if d2 < bestD2 then
                    bestD2 = d2
                    best = ply
                end
            end
        end
    end
    if not IsValid(best) then
        for _, ent in ipairs(ents.FindInSphere(pos, 750)) do
            if IsValid(ent) and ent:IsNPC() and ent:Health() > 0 and not ent.BG_BullseyeOwner and ent:GetClass() ~= "npc_headcrab" then
                local d2 = ent:GetPos():DistToSqr(pos)
                if d2 < bestD2 then
                    bestD2 = d2
                    best = ent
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

    if self.State == "scuttle" then
        local tgt, dist = self:FindNearestTarget(pos)
        local speed = 110
        if IsValid(tgt) then
            self.TargetYaw = (tgt:GetPos() - pos):Angle().y
            speed = 148
            if dist <= 235 and dist >= 36 then
                -- Wind up a terribly aimed jump!
                self.State      = "windup"
                self.StateStart = now
                self.LungeTargetYaw = self.TargetYaw
                self:EmitSound("npc/headcrab/attack1.wav", 86, math.random(126, 144), 1.0, CHAN_VOICE)
                local seq = self:LookupSequence("Idle01")
                if seq and seq >= 0 then self:ResetSequence(seq) end
                self:NextThink(now + dt)
                return true
            end
        elseif now >= self.NextDecision then
            self.NextDecision = now + math.Rand(1.8, 3.8)
            self.TargetYaw = self.WalkYaw + math.Rand(-110, 110)
        end

        local yawDiff = math.AngleDifference(self.TargetYaw, self.WalkYaw)
        self.WalkYaw = self.WalkYaw + math.Clamp(yawDiff, -340 * dt, 340 * dt)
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
            self.TargetYaw = self.WalkYaw + 125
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
                self.TargetYaw = self.WalkYaw + 145
            end
        end

    elseif self.State == "windup" then
        if (now - self.StateStart) >= 0.30 then
            -- PURPOSEFULLY MISS WILDLY (45 to 78 degrees off-target sideways + goofy high arc!)
            local missSign = (math.random() < 0.5) and 1 or -1
            local botchedYaw = (self.LungeTargetYaw or self.WalkYaw) + missSign * math.Rand(46, 78)
            local launchDir = Angle(0, botchedYaw, 0):Forward()

            self.State      = "airborne"
            self.StateStart = now
            self.AirVel     = launchDir * math.Rand(290, 410) + Vector(0, 0, math.Rand(290, 385))
            self.TumbleAng  = Angle(0, botchedYaw, 0)
            self.TumbleRate = Angle(math.Rand(320, 520), math.Rand(-260, 260), math.Rand(380, 620) * missSign)
            self:SetIsAirborneFail(true)
            self:EmitSound("npc/headcrab/attack2.wav", 88, math.random(135, 152), 1.0, CHAN_VOICE)

            local seq = self:LookupSequence("Jumpattack_broadcast")
            if seq and seq >= 0 then self:ResetSequence(seq) end
        end

    elseif self.State == "airborne" then
        self.AirVel.z = self.AirVel.z - 620 * dt
        local nextPos = pos + self.AirVel * dt
        self.TumbleAng = self.TumbleAng + self.TumbleRate * dt
        self:SetAngles(self.TumbleAng)

        local tr = util.TraceHull({
            start  = pos + Vector(0, 0, 6),
            endpos = nextPos + Vector(0, 0, 6),
            mins   = Vector(-10, -10, -4),
            maxs   = Vector( 10,  10, 12),
            filter = { self },
            mask   = MASK_SOLID_BRUSHONLY,
        })

        if tr.Hit and (now - self.StateStart) >= 0.14 then
            -- Hit ground (or wall-splat!) -> INSTANT DEATH!!
            self:SetPos(tr.HitPos)
            self:DieSplat(true)
            return true
        else
            self:SetPos(nextPos)
        end
    end

    self:FrameAdvance(dt)
    self:NextThink(now + dt)
    return true
end
