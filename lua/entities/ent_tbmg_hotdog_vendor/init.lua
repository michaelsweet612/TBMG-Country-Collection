AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- ============================================================================
-- CUSTOM STATIONARY HOT DOG VENDOR NPC (`ent_tbmg_hotdog_vendor`)
--   • Built as a dedicated custom animated citizen entity with ZERO HL2
--     `npc_citizen` wander / follow / patrol AI!
--   • Forcefully planted behind the Hot Dog Stand counter — NEVER wanders off,
--     NEVER leaves his post, NEVER paces back and forth!
--   • Only turns slightly in place to face customers, plays natural idle
--     breathing animations, takes real damage (ragdolls on death), and ONLY
--     flees if someone shoots him or shoots the Hot Dog Stand!
-- ============================================================================

local VENDOR_MODELS = {
    "models/humans/group01/male_02.mdl",
    "models/humans/group01/male_04.mdl",
    "models/humans/group01/male_07.mdl",
    "models/humans/group01/female_02.mdl",
}

for _, m in ipairs(VENDOR_MODELS) do
    util.PrecacheModel(m)
end

function ENT:Initialize()
    local mdl = self.InitialModel or VENDOR_MODELS[math.random(1, #VENDOR_MODELS)]
    self:SetModel(mdl)
    self.IsFemale       = string.find(string.lower(mdl), "female", 1, true) ~= nil
    self.IsTBMGCivilian = true
    self.IsHotdogVendor = true
    self.PrintName      = "Hot Dog Vendor"
    self.Panicking      = false
    self.IsDead         = false
    self.FleeDir        = Vector(1, 0, 0)
    self.FleeEndTime    = 0
    self.NextPainSound  = 0

    self:SetSolid(SOLID_BBOX)
    self:SetMoveType(MOVETYPE_NONE)
    self:SetCollisionBounds(Vector(-15, -15, 0), Vector(15, 15, 72))
    self:SetUseType(SIMPLE_USE)
    self:SetMaxHealth(120)
    self:SetHealth(120)
    self:SetColor(Color(255, 248, 232))
    self:DrawShadow(true)

    self:SetNWString("PrintName", "Hot Dog Vendor")
    self:SetNWBool("IsTBMGCivilian", true)

    -- Play looping natural citizen idle standing animation
    local seq = self:LookupSequence("idle_subtle")
    if seq < 0 then seq = self:LookupSequence("lineidle01") end
    if seq < 0 then seq = self:LookupSequence("idle_angry") end
    if seq >= 0 then
        self:ResetSequence(seq)
        self:SetPlaybackRate(1.0)
    end
end

function ENT:Use(activator, caller)
    if self.IsDead or self.Panicking then return end
    if not IsValid(activator) or not activator:IsPlayer() or not activator:Alive() then return end
    local stand = self.TBMG_HotdogStand
    if IsValid(stand) and stand.OpenOrderMenuFor then
        stand:OpenOrderMenuFor(activator)
    end
end

function ENT:StartPanicFlee(attacker)
    if self.IsDead or self.Panicking then return end
    self.Panicking   = true
    self.FleeEndTime = CurTime() + 4.8

    local prefix = self.IsFemale and "vo/npc/female01/" or "vo/npc/male01/"
    self:EmitSound(prefix .. "help01.wav", 88, math.random(96, 104), 1.0, CHAN_VOICE)

    local away
    if IsValid(attacker) then
        away = self:GetPos() - attacker:GetPos()
    elseif IsValid(self.TBMG_HotdogStand) then
        away = -self.TBMG_HotdogStand:GetRight()
    else
        away = -self:GetForward()
    end
    away.z = 0
    if away:LengthSqr() > 4 then
        away:Normalize()
    else
        away = Vector(1, 0, 0)
    end
    self.FleeDir = away
    self:SetAngles(Angle(0, away:Angle().y, 0))

    local runSeq = self:LookupSequence("run_all")
    if runSeq < 0 then runSeq = self:LookupSequence("run_all_panicked") end
    if runSeq >= 0 then
        self:ResetSequence(runSeq)
        self:SetPlaybackRate(1.15)
    end
end

function ENT:OnTakeDamage(dmginfo)
    if self.IsDead then return end
    local dmg = dmginfo:GetDamage()
    if dmg <= 0 then return end

    local ed = EffectData()
    ed:SetOrigin(dmginfo:GetDamagePosition())
    ed:SetNormal(Vector(0, 0, 1))
    util.Effect("BloodImpact", ed, true, true)

    local now = CurTime()
    local prefix = self.IsFemale and "vo/npc/female01/" or "vo/npc/male01/"
    if now >= (self.NextPainSound or 0) then
        self.NextPainSound = now + 0.7
        self:EmitSound(prefix .. "pain0" .. math.random(1, 6) .. ".wav", 84, math.random(96, 104), 1.0, CHAN_VOICE)
    end

    self:SetHealth(self:Health() - dmg)
    local attacker = dmginfo:GetAttacker()
    local stand = self.TBMG_HotdogStand

    if self:Health() <= 0 then
        self.IsDead = true
        if IsValid(stand) and stand.AbandonStand then
            stand:AbandonStand(attacker, "vendor_killed")
        end
        if TBMG_BANK and TBMG_BANK.TrySpawnCashDrop then
            TBMG_BANK.TrySpawnCashDrop(self:GetPos(), 65, 210, 0.75, 2)
        end

        -- Spawn a real citizen ragdoll on death!
        local rag = ents.Create("prop_ragdoll")
        if IsValid(rag) then
            rag:SetModel(self:GetModel())
            rag:SetPos(self:GetPos())
            rag:SetAngles(self:GetAngles())
            rag:SetColor(self:GetColor())
            rag:Spawn()
            rag:Activate()
            local force = dmginfo:GetDamageForce()
            for i = 0, rag:GetPhysicsObjectCount() - 1 do
                local bonePhys = rag:GetPhysicsObjectNum(i)
                if IsValid(bonePhys) then
                    bonePhys:ApplyForceCenter(force * 0.12)
                end
            end
            timer.Simple(45, function()
                if IsValid(rag) then rag:Remove() end
            end)
        end
        self:Remove()
        return
    end

    -- Shot but still alive -> shuts down stand, triggers witnessed crime if cops watch, & runs away!
    if IsValid(stand) and stand.AbandonStand then
        stand:AbandonStand(attacker, "vendor_attacked")
    end
    self:StartPanicFlee(attacker)
end

function ENT:Think()
    local now = CurTime()
    local dt  = 0.05

    -- Keep idle / run sequence looping smoothly
    if self:GetCycle() >= 0.99 then
        self:SetCycle(0)
    end

    if TBMG_IsAIDisabled and TBMG_IsAIDisabled() then
        self:NextThink(now + 0.1)
        return true
    end

    if self.Panicking then
        -- Panic sprint away from the shot stand, then despawn once safely gone
        if now >= (self.FleeEndTime or 0) then
            self:Remove()
            return true
        end

        local curPos = self:GetPos()
        local step = self.FleeDir * (235 * dt)
        local wallTr = util.TraceHull({
            start  = curPos + Vector(0, 0, 20),
            endpos = curPos + step + Vector(0, 0, 20),
            mins   = Vector(-14, -14, 0),
            maxs   = Vector( 14,  14, 52),
            filter = { self, self.TBMG_HotdogStand },
            mask   = MASK_SOLID_BRUSHONLY,
        })
        if wallTr.Hit then
            -- Steer cleanly around wall instead of freezing
            local ang = self.FleeDir:Angle()
            ang.y = (ang.y + 65) % 360
            self.FleeDir = ang:Forward()
            self:SetAngles(Angle(0, ang.y, 0))
        else
            local nextPos = curPos + step
            local gTr = util.TraceLine({
                start  = nextPos + Vector(0, 0, 42),
                endpos = nextPos - Vector(0, 0, 90),
                filter = { self },
                mask   = MASK_SOLID_BRUSHONLY,
            })
            if gTr.Hit and not gTr.StartSolid then
                nextPos.z = gTr.HitPos.z
            end
            self:SetPos(nextPos)
        end

        self:NextThink(now + dt)
        return true
    end

    -- FORCEFULLY STATIONARY BEHIND THE HOT DOG STAND!
    -- Literally zero movement AI — stays locked to his counter spot 100% of the time!
    local stand = self.TBMG_HotdogStand
    if IsValid(stand) then
        local anchor = stand:LocalToWorld(Vector(0, -45, 0))
        local gTr = util.TraceLine({
            start  = anchor + Vector(0, 0, 44),
            endpos = anchor - Vector(0, 0, 96),
            filter = { self, stand },
            mask   = MASK_SOLID_BRUSHONLY,
        })
        if gTr.Hit and not gTr.StartSolid then
            anchor.z = gTr.HitPos.z
        end
        if self:GetPos():DistToSqr(anchor) > 1 then
            self:SetPos(anchor)
        end

        -- Base outward-facing yaw toward front customers, gently turning slightly toward closest customer in place!
        local baseYaw = (stand:GetAngles().y + 90) % 360
        local wantYaw = baseYaw
        local bestD2  = 240 * 240
        for _, ply in ipairs(player.GetAll()) do
            if IsValid(ply) and ply:Alive() then
                local d2 = anchor:DistToSqr(ply:GetPos())
                if d2 < bestD2 then
                    bestD2 = d2
                    local toPly = (ply:GetPos() - anchor):Angle().y
                    local diff  = math.AngleDifference(toPly, baseYaw)
                    wantYaw     = baseYaw + math.Clamp(diff, -42, 42)
                end
            end
        end

        local curYaw = self:GetAngles().y
        local newYaw = curYaw + math.AngleDifference(wantYaw, curYaw) * math.min(1, dt * 6)
        self:SetAngles(Angle(0, newYaw, 0))
    end

    self:NextThink(now + dt)
    return true
end
