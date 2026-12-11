AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

local function PickGoodBoyLine(plyName)
    local lines = {
        "[The Furry] *wags fluffy tail super fast!* \"Who's a good boy, " .. plyName .. "? YOU are! Good boy, " .. plyName .. "!\"",
        "[The Furry] *bounces excitedly!* \"Aww, " .. plyName .. " is such a good boy!! Good boy, " .. plyName .. "!\"",
        "[The Furry] *happy ear twitches!* \"Good boy, " .. plyName .. "! Best good boy on Steam!\"",
        "[The Furry] *gives enthusiastic headpats!* \"Hehe, good boy, " .. plyName .. "! *boop*\"",
        "[The Furry] *spins in a happy circle!* \"Yay! Look how good of a boy " .. plyName .. " is!!\"",
    }
    return lines[math.random(1, #lines)]
end

local ZOOMIE_LINES = {
    "[The Furry] *SUDDEN ZOOMIES!!* \"NYOOOOM!! Can't catch me!!\"",
    "[The Furry] *blurs in joyful circles!* \"ZOOMIES TIME!! Rawr x3!\"",
}

function ENT:Initialize()
    self.MaxHP          = 150
    self.IsDead         = false
    self.IsTBMGFurry    = true
    self.PrintName      = "The Furry"
    self.WalkYaw        = math.Rand(0, 360)
    self.TargetYaw      = self.WalkYaw
    self.NextDecision   = CurTime() + math.Rand(1.5, 3.8)
    self.IsIdling       = false
    self.PanicFrom      = NULL
    self.FollowTarget   = NULL
    self.FetchProp      = NULL
    self.NextBoopTime   = 0
    self.NextAutoPraise = CurTime() + math.Rand(6.0, 12.0)
    self.NextZoomies    = CurTime() + math.Rand(18.0, 34.0)
    self.ZoomiesEnd     = 0
    self.NextTreatTime  = 0

    self:SetModel("models/hunter/blocks/cube025x025x025.mdl")
    self:SetNoDraw(false)
    self:PhysicsInit(SOLID_BBOX)
    self:SetCollisionBounds(Vector(-16, -16, 0), Vector(16, 16, 70))
    self:SetMoveType(MOVETYPE_NONE)
    self:SetSolid(SOLID_BBOX)
    self:SetUseType(SIMPLE_USE)
    self:SetHealth(self.MaxHP)
    self:SetMaxHealth(self.MaxHP)

    self:SetFurTheme(math.random(1, 5))
    self:SetIsSitting(false)
    self:SetIsZoomies(false)
    self:SetIsFollowing(false)
    self:SetMoveSpeed(0)
    self:SetHappyUntil(0)
    self:SetPanicUntil(0)
    self:SetHopStart(0)
    self:SetSpinStart(0)

    -- Drop cleanly onto the floor
    local tr = util.TraceLine({
        start  = self:GetPos() + Vector(0, 0, 36),
        endpos = self:GetPos() - Vector(0, 0, 220),
        filter = { self },
        mask   = MASK_NPCSOLID_BRUSHONLY,
    })
    if tr.Hit then self:SetPos(tr.HitPos) end
end

function ENT:PraiseGoodBoy(ply, withGift)
    if self.IsDead or not IsValid(ply) or not ply:IsPlayer() then return end
    local now = CurTime()
    local plyName = ply:Nick()

    local ang = (ply:GetPos() - self:GetPos()):Angle()
    self.WalkYaw   = ang.y
    self.TargetYaw = ang.y
    self:SetAngles(Angle(0, ang.y, 0))
    self:SetIsSitting(false)
    self:SetHappyUntil(now + 3.6)
    self:SetHopStart(now)
    if math.random() < 0.55 then
        self:SetSpinStart(now)
    end
    self.IsIdling     = true
    self.NextDecision = now + 3.6

    self:EmitSound("buttons/bell1.wav", 80, math.random(128, 148), 0.85, CHAN_VOICE)
    local msg = PickGoodBoyLine(plyName)
    if TBMG_NotifyEvent then TBMG_NotifyEvent(ply, msg) end
    if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
        BARNACLE_GIANT.EmitCaption(self, "[Playful bell chime]", 2.0, 950, "255,190,235", "furry_praise", 1.2)
    end

    if withGift and now >= (self.NextTreatTime or 0) then
        self:DropGoodBoyTreat(ply)
    end
end

function ENT:DropGoodBoyTreat(ply)
    local now = CurTime()
    self.NextTreatTime = now + 18.0
    local pos = self:GetPos() + self:GetForward() * 28 + Vector(0, 0, 32)
    local roll = math.random(1, 3)

    if roll == 1 and IsValid(ply) and MCPD_POLICE and MCPD_POLICE.AddPlayerCash then
        MCPD_POLICE.AddPlayerCash(ply, 50)
        ply:EmitSound("items/ammo_pickup.wav", 76, 120, 0.85, CHAN_ITEM)
        if TBMG_NotifyMoney then TBMG_NotifyMoney(ply, "[The Furry] Handed you +$50!") end
    else
        local cls = (roll == 2) and "item_healthvial" or "item_battery"
        local item = ents.Create(cls)
        if IsValid(item) then
            item:SetPos(pos)
            item:Spawn()
            item:Activate()
            local phys = item:GetPhysicsObject()
            if IsValid(phys) then
                phys:SetVelocity(self:GetForward() * 140 + Vector(0, 0, 150))
            end
            if IsValid(ply) then
                if TBMG_NotifyEvent then TBMG_NotifyEvent(ply, "[The Furry] Dropped a treat for you!") end
            end
        end
    end
end

function ENT:TriggerZoomies(duration)
    local now = CurTime()
    self:SetIsSitting(false)
    self:SetIsZoomies(true)
    self.ZoomiesEnd  = now + (duration or math.Rand(5.0, 7.5))
    self.NextZoomies = now + math.Rand(24.0, 42.0)
    self:SetHopStart(now)
    self:SetSpinStart(now)
    self:EmitSound("buttons/bell1.wav", 82, 155, 0.85, CHAN_VOICE)
    if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
        BARNACLE_GIANT.EmitCaption(self, "[Excited bell chime]", 2.0, 1050, "140,230,255")
    end
end

function ENT:ToggleFollow(ply)
    if not IsValid(ply) or not ply:IsPlayer() then return end
    if self.FollowTarget == ply then
        self.FollowTarget = NULL
        self:SetIsFollowing(false)
        if TBMG_NotifyEvent then TBMG_NotifyEvent(ply, "[The Furry] Staying right here.") end
        self:SetIsSitting(true)
    else
        self.FollowTarget = ply
        self:SetIsFollowing(true)
        self:SetIsSitting(false)
        self:PraiseGoodBoy(ply, false)
        if TBMG_NotifyEvent then TBMG_NotifyEvent(ply, "[The Furry] Following you!") end
    end
end

function ENT:Use(activator)
    if self.IsDead or not IsValid(activator) or not activator:IsPlayer() then return end
    local now = CurTime()
    if now < self.NextBoopTime then return end
    self.NextBoopTime = now + 1.4

    -- Press E -> boop nose, praise by real Steam username as a "good boy", 35% chance to drop a good-boy treat!
    self:PraiseGoodBoy(activator, math.random() < 0.35)
end

function ENT:OnTakeDamage(dmginfo)
    if self.IsDead then return end
    local dmg = dmginfo:GetDamage()
    if dmg <= 0 then return end

    self:SetHealth(self:Health() - dmg)
    self:SetIsSitting(false)
    self:SetIsZoomies(false)
    self:EmitSound("npc/headcrab/pain1.wav", 82, math.random(118, 134), 0.85, CHAN_VOICE)

    local attacker = dmginfo:GetAttacker()
    if IsValid(attacker) then
        self.PanicFrom = attacker
        self:SetPanicUntil(CurTime() + 8.5)
        self.IsIdling = false
        self.TargetYaw = (self:GetPos() - attacker:GetPos()):Angle().y
    end

    if self:Health() <= 0 then
        self.IsDead = true
        self:EmitSound("physics/flesh/flesh_squishy_impact_hard3.wav", 86, 110, 0.9, CHAN_VOICE)
        local ed = EffectData()
        ed:SetOrigin(self:GetPos() + Vector(0, 0, 36))
        ed:SetScale(1.2)
        util.Effect("balloon_pop", ed, true, true)
        self:Remove()
    end
end

function ENT:FindFetchableProp()
    local pos = self:GetPos()
    for _, prop in ipairs(ents.FindInSphere(pos, 380)) do
        if IsValid(prop) and (prop:GetClass() == "prop_physics" or prop:GetClass() == "prop_physics_multiplayer") then
            local phys = prop:GetPhysicsObject()
            if IsValid(phys) and phys:IsMotionEnabled() and phys:GetMass() <= 45 and prop:GetVelocity():LengthSqr() >= (95 * 95) then
                return prop
            end
        end
    end
    return NULL
end

function ENT:Think()

    if TBMG_IsAIDisabled and TBMG_IsAIDisabled() then
        self:NextThink(CurTime() + 0.25)
        return true
    end
    if self.IsDead then return end
    local now = CurTime()
    local dt  = 0.05
    local pos = self:GetPos()

    local panicking = now < self:GetPanicUntil()
    local happy     = now < self:GetHappyUntil()
    local zoomies   = now < (self.ZoomiesEnd or 0)
    if self:GetIsZoomies() ~= zoomies then self:SetIsZoomies(zoomies) end

    -- Nearest living player
    local nearPly, bestD2 = nil, 240 * 240
    for _, ply in ipairs(player.GetAll()) do
        if IsValid(ply) and ply:Alive() then
            local d2 = ply:GetPos():DistToSqr(pos)
            if d2 < bestD2 then
                bestD2  = d2
                nearPly = ply
            end
        end
    end

    -- Automatic "Good Boy, <SteamUsername>!" praise when standing near a player!
    if not panicking and not zoomies and IsValid(nearPly) and bestD2 <= (185 * 185) and now >= (self.NextAutoPraise or 0) then
        self.NextAutoPraise = now + math.Rand(15.0, 24.0)
        self:PraiseGoodBoy(nearPly, math.random() < 0.25)
        happy = true
    end

    -- Random spontaneous Zoomies!
    if not panicking and not happy and not zoomies and not self:GetIsSitting() and now >= (self.NextZoomies or 0) then
        self:TriggerZoomies()
        zoomies = true
    end

    -- Check for playful thrown props to fetch & boop back!
    if not panicking and not happy and not zoomies and not IsValid(self.FetchProp) then
        local fp = self:FindFetchableProp()
        if IsValid(fp) then
            self.FetchProp = fp
            self:SetIsSitting(false)
            self:SetHopStart(now)
        end
    end

    local speed = 0
    if panicking then
        self:SetIsSitting(false)
        speed = 225
        if IsValid(self.PanicFrom) then
            self.TargetYaw = (pos - self.PanicFrom:GetPos()):Angle().y
        end
    elseif zoomies then
        -- High-speed joyful figure-8 / circle zoomies!
        speed = 265
        self.TargetYaw = self.WalkYaw + math.sin(now * 2.4 + self:EntIndex()) * 32
        if math.random() < 0.08 then self:SetHopStart(now) end
    elseif happy then
        speed = 0
    elseif IsValid(self.FetchProp) then
        local fPos = self.FetchProp:GetPos()
        local d = pos:Distance(fPos)
        if d > 620 then
            self.FetchProp = NULL
        elseif d <= 52 then
            -- Playfully boops the prop back toward the nearest player!
            local phys = self.FetchProp:GetPhysicsObject()
            if IsValid(phys) then
                local tossDir = IsValid(nearPly) and (nearPly:GetPos() - fPos):GetNormalized() or self:GetForward()
                phys:Wake()
                phys:SetVelocity(tossDir * 340 + Vector(0, 0, 180))
            end
            self:EmitSound("buttons/bell1.wav", 78, 145, 0.8, CHAN_VOICE)
            self:SetHopStart(now)
            self.FetchProp = NULL
            if IsValid(nearPly) then
                if TBMG_NotifyEvent then TBMG_NotifyEvent(nearPly, "[The Furry] Booped the prop back to you!") end
            end
        else
            self.TargetYaw = (fPos - pos):Angle().y
            speed = 210
        end
    elseif IsValid(self.FollowTarget) and self.FollowTarget:Alive() then
        local fDist = pos:Distance(self.FollowTarget:GetPos())
        self.TargetYaw = (self.FollowTarget:GetPos() - pos):Angle().y
        if fDist > 125 then
            self:SetIsSitting(false)
            speed = (fDist > 290) and 215 or 135
        else
            speed = 0
        end
    elseif IsValid(nearPly) and bestD2 <= (165 * 165) then
        self.TargetYaw = (nearPly:GetPos() - pos):Angle().y
        speed = 0
    else
        if now >= self.NextDecision then
            local roll = math.random()
            if roll < 0.22 then
                self.IsIdling = true
                self:SetIsSitting(true)
                self.NextDecision = now + math.Rand(4.0, 7.5)
            elseif roll < 0.45 then
                self.IsIdling = true
                self:SetIsSitting(false)
                self.NextDecision = now + math.Rand(2.0, 4.0)
            else
                self.IsIdling = false
                self:SetIsSitting(false)
                self.NextDecision = now + math.Rand(3.2, 6.8)
                self.TargetYaw = self.WalkYaw + math.Rand(-95, 95)
            end
        end
        speed = self.IsIdling and 0 or 106
    end

    local yawDiff = math.AngleDifference(self.TargetYaw, self.WalkYaw)
    self.WalkYaw = self.WalkYaw + math.Clamp(yawDiff, -320 * dt, 320 * dt)
    self:SetAngles(Angle(0, self.WalkYaw, 0))

    local actualSpeed = 0
    if speed > 1 then
        local fwd = Angle(0, self.WalkYaw, 0):Forward()
        local step = fwd * (speed * dt)

        local wallTr = util.TraceHull({
            start  = pos + Vector(0, 0, 18),
            endpos = pos + Vector(0, 0, 18) + fwd * 32,
            mins   = Vector(-14, -14, 0),
            maxs   = Vector( 14,  14, 48),
            filter = { self },
            mask   = MASK_NPCSOLID_BRUSHONLY,
        })

        if wallTr.Hit then
            self.TargetYaw = self.WalkYaw + (math.random() < 0.5 and 115 or -115)
        else
            local groundTr = util.TraceLine({
                start  = pos + step + Vector(0, 0, 36),
                endpos = pos + step - Vector(0, 0, 56),
                filter = { self },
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
