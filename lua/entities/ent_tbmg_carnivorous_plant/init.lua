AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- ============================================================================
-- CARNIVOROUS PLANT: a great flytrap lying wide open on the ground.
--   Step on it and it trembles for a moment (your chance to jump off), then it
--   snaps shut around you. Punch and kick (click / E / space) to break out.
-- ============================================================================

local OPEN, WARN, SNAP, HOLD, OPENING, EMPTY, DEAD = 0, 1, 2, 3, 4, 5, 6

local STRUGGLES_NEEDED = 10
local TRIGGER_RADIUS   = 66          -- how near the middle somebody has to stand
local WARN_TIME        = 0.8         -- the trembling before it closes
local SNAP_TIME        = 0.2
local OPEN_TIME        = 1.2
local REARM            = 2.0         -- it will not close again this soon after opening
local EXIT_DIST        = 140         -- where an escaping victim lands, clear of the leaves

local OPEN_MINS, OPEN_MAXS = Vector(-92, -92, 0), Vector(92, 92, 10)
local SHUT_MINS, SHUT_MAXS = Vector(-60, -44, 0), Vector(60, 44, 112)

-- the taller plant on a stalk (ent_tbmg_stalk_plant) changes these
ENT.Trigger  = TRIGGER_RADIUS
ENT.ExitDist = EXIT_DIST
ENT.OpenMins, ENT.OpenMaxs = OPEN_MINS, OPEN_MAXS
ENT.ShutMins, ENT.ShutMaxs = SHUT_MINS, SHUT_MAXS
ENT.PlantName = "Carnivorous Plant"

--- where somebody it has caught is kept
function ENT:HoldPos() return self:GetPos() + Vector(0, 0, 24) end

function ENT:SpawnFunction(ply, tr, ClassName)
    if not tr.Hit then return end
    local ent = ents.Create(ClassName)
    ent:SetPos(tr.HitPos)
    ent:SetAngles(Angle(0, ply:EyeAngles().y + 90, 0))
    ent:Spawn()
    ent:Activate()
    return ent
end

function ENT:SnapToFloor()
    local pos = self:GetPos()
    local me = self
    local tr = util.TraceLine({
        start  = pos + Vector(0, 0, 64),
        endpos = pos - Vector(0, 0, 256),
        filter = function(e) return e ~= me and not e:IsPlayer() and not TBMG_IsNPC(e) end,
        mask   = MASK_SOLID,
    })
    if tr.Hit and not tr.StartSolid then self:SetPos(tr.HitPos) end
end

function ENT:Initialize()
    self.IsDead      = false
    self.PrintName   = "Carnivorous Plant"
    self.TrappedEnt  = NULL
    self.NextScan    = 0
    self.ReadyAt     = CurTime() + 1.5
    self.NextChewDmg = 0
    self.NextStruggleAt = 0

    self:SetModel("models/hunter/plates/plate3x3.mdl")
    self:SetSolid(SOLID_BBOX)
    self:SetMoveType(MOVETYPE_NONE)
    self:SetCollisionGroup(COLLISION_GROUP_WEAPON)          -- walked over, but bullets still hit it
    self:SetCollisionBounds(self.OpenMins, self.OpenMaxs)
    self:DrawShadow(false)
    self:SetMaxHealth(360)
    self:SetHealth(360)

    self:SetTrapState(OPEN)
    self:SetStateStart(CurTime())
    self:SetStruggleCount(0)
    self:SetBumpSeq(0)
    self:SetLastBumpTime(0)
    self:SetTrappedVictim(NULL)
    self:SetAimYaw(self:GetAngles().y)            -- looks at the laced seam, end on
    self:SnapToFloor()
    timer.Simple(0, function()
        if IsValid(self) and not self.IsDead then self:SnapToFloor() end
    end)
end

function ENT:Enter(state)
    self:SetTrapState(state)
    self:SetStateStart(CurTime())
    if state == HOLD or state == EMPTY then
        self:SetCollisionBounds(self.ShutMins, self.ShutMaxs)
    elseif state == OPEN or state == OPENING or state == DEAD then
        self:SetCollisionBounds(self.OpenMins, self.OpenMaxs)
    end
end

--- Whoever is standing on the leaves, nearest the middle first.
function ENT:FindStepper(radius)
    local base = self:GetPos()
    local ignorePly = TBMG_IgnorePlayers and TBMG_IgnorePlayers() or false
    local best, bestD2 = nil, radius * radius

    for _, ent in ipairs(ents.FindInSphere(base, radius + 40)) do
        if IsValid(ent) and ent ~= self then
            local ok = false
            if ent:IsPlayer() then
                ok = (not ignorePly) and ent:Alive() and ent:GetMoveType() ~= MOVETYPE_NOCLIP
                    and not ent:GetNWBool("TBMG_VenusTrapped", false)
                    and not (BARNACLE_GIANT and BARNACLE_GIANT.IsPlayerTrappedAnywhere and BARNACLE_GIANT.IsPlayerTrappedAnywhere(ent))
                    and not (BARNACLE_GIANT and BARNACLE_GIANT.IsPlayerSwallowed(ent))
            elseif TBMG_IsNPC(ent) then
                local mins, maxs = ent:OBBMins(), ent:OBBMaxs()
                ok = ent:Health() > 0 and not ent.BG_BullseyeOwner and not ent.TBMG_VenusCaptured
                    and ent:GetClass() ~= "npc_barnacle" and ent:GetClass() ~= "npc_bullseye"
                    and maxs.x - mins.x <= 70 and maxs.z - mins.z <= 90          -- only what would fit
                    and not (BARNACLE_GIANT and BARNACLE_GIANT.IsNPCSwallowed(ent))
            end
            if ok then
                local at = ent:GetPos()
                local dx, dy, dz = at.x - base.x, at.y - base.y, at.z - base.z
                local d2 = dx * dx + dy * dy
                if d2 < bestD2 and dz > -12 and dz < 24 then            -- feet on it, not flying over
                    best, bestD2 = ent, d2
                end
            end
        end
    end
    return best
end

--- Somebody to shoot at while it has someone in it, so others can free them.
function ENT:MakeBullseye()
    if IsValid(self.Bullseye) then return end
    local bull = ents.Create("npc_bullseye")
    if not IsValid(bull) then return end
    bull:SetPos(self:GetPos() + Vector(0, 0, 60))
    bull:SetKeyValue("spawnflags", "65536")
    bull:Spawn()
    bull:Activate()
    bull:SetNoDraw(true)
    bull:SetCollisionGroup(COLLISION_GROUP_WEAPON)
    bull:SetMaxHealth(99999)
    bull:SetHealth(99999)
    bull.BG_BullseyeOwner = self
    bull.DoNotDuplicate = true
    self.Bullseye = bull
    for _, npc in ipairs(ents.FindInSphere(self:GetPos(), 900)) do
        if IsValid(npc) and npc:IsNPC() and npc ~= bull and npc ~= self.TrappedEnt and npc:GetClass() == "npc_metropolice" then
            npc:AddEntityRelationship(bull, D_HT, 92)
        end
    end
end

function ENT:DropBullseye()
    if IsValid(self.Bullseye) then self.Bullseye:Remove() end
    self.Bullseye = nil
end

function ENT:CaptureVictim(ent)
    if not IsValid(ent) or IsValid(self.TrappedEnt) then return false end

    self.TrappedEnt = ent
    self:SetTrappedVictim(ent)
    self:SetStruggleCount(0)
    self:Enter(HOLD)
    self.NextChewDmg = CurTime() + 1.45
    self:EmitSound("npc/barnacle/barnacle_gulp1.wav", 92, 90, 1.0, CHAN_VOICE)

    ent:SetNoDraw(true)
    ent:SetNotSolid(true)
    ent:SetPos(self:HoldPos())

    if ent:IsPlayer() then
        ent:SetMoveType(MOVETYPE_NONE)
        ent:SetNWBool("TBMG_VenusTrapped", true)
        ent:SetNWEntity("TBMG_VenusTrapEnt", self)
        ent.TBMG_VenusLastBtns = 0
        local wep = ent:GetActiveWeapon()
        if IsValid(wep) then
            wep:SetNextPrimaryFire(CurTime() + 999)
            wep:SetNextSecondaryFire(CurTime() + 999)
        end
        ent:ViewPunch(Angle(10, math.Rand(-8, 8), 0))
        if TBMG_SendGuide then
            TBMG_SendGuide(ent, "[" .. self.PlantName .. "] It snapped shut on you! Mash [CLICK], [E], or [SPACE] to punch your way out!")
        end
    else
        local wep = ent:GetActiveWeapon()
        if IsValid(wep) then wep:SetNoDraw(true) end
        ent.TBMG_VenusCaptured = true
    end
    self:MakeBullseye()
    return true
end

--- A clear spot beside the plant for someone coming out of it.
function ENT:ExitSpot(ent)
    local base = self:GetPos()
    local yaw = math.rad(self:GetAimYaw())
    for k = 0, 7 do
        local turn = yaw + math.ceil(k / 2) * (k % 2 == 0 and -1 or 1) * math.pi / 4
        local dir = Vector(math.cos(turn), math.sin(turn), 0)
        local at = base + dir * self.ExitDist + Vector(0, 0, 8)
        local tr = util.TraceHull({
            start  = base + Vector(0, 0, 40),
            endpos = at,
            mins   = Vector(-16, -16, 0),
            maxs   = Vector(16, 16, 72),
            filter = { self, self.Bullseye, ent },
            mask   = MASK_PLAYERSOLID,
        })
        if not tr.Hit then return at, dir end
    end
    return base + Vector(0, 0, 90), Vector(math.cos(yaw), math.sin(yaw), 0)
end

function ENT:ReleaseVictim(escapedByStruggle)
    local ent = self.TrappedEnt
    self.TrappedEnt = NULL
    self:SetTrappedVictim(NULL)
    self:SetStruggleCount(0)
    self:DropBullseye()

    if IsValid(ent) then
        local at, dir = self:ExitSpot(ent)
        ent:SetNoDraw(false)
        ent:SetNotSolid(false)
        if ent:IsPlayer() then
            ent:SetNWBool("TBMG_VenusTrapped", false)
            ent:SetNWEntity("TBMG_VenusTrapEnt", NULL)
            ent.TBMG_VenusLastBtns = nil
            local wep = ent:GetActiveWeapon()
            if IsValid(wep) then
                wep:SetNextPrimaryFire(CurTime() + 0.25)
                wep:SetNextSecondaryFire(CurTime() + 0.25)
            end
            ent:SetMoveType(MOVETYPE_WALK)
            ent:SetPos(at)
            ent:SetVelocity(dir * 220 + Vector(0, 0, 220))
            if escapedByStruggle and TBMG_SendNotice then
                TBMG_SendNotice(ent, "[Carnivorous Plant] You punched your way out!", "165,255,120", 2.8)
            end
        else
            ent.TBMG_VenusCaptured = nil
            local wep = ent:GetActiveWeapon()
            if IsValid(wep) then wep:SetNoDraw(false) end
            ent:SetPos(at)
            ent:SetVelocity(dir * 180 + Vector(0, 0, 160))
        end
    end

    if not self.IsDead then
        self:Enter(OPENING)
        self:EmitSound("npc/barnacle/barnacle_bark2.wav", 90, 76, 1.0, CHAN_VOICE)
    end
end

function ENT:TriggerStruggleBump(ply)
    if self.IsDead or self:GetTrapState() ~= HOLD then return end
    if ply and self.TrappedEnt ~= ply then return end
    local now = CurTime()
    if now < (self.NextStruggleAt or 0) then return end
    self.NextStruggleAt = now + 0.13

    self:SetBumpSeq(self:GetBumpSeq() + 1)
    self:SetLastBumpTime(now)
    self:EmitSound("physics/rubber/rubber_tire_impact_soft" .. math.random(1, 3) .. ".wav", 90, math.random(95, 114), 0.95, CHAN_AUTO)
    self:EmitSound("physics/cardboard/cardboard_box_impact_hard" .. math.random(1, 5) .. ".wav", 84, math.random(84, 98), 0.65, CHAN_WEAPON)

    local cnt = self:GetStruggleCount() + 1
    self:SetStruggleCount(cnt)
    if cnt >= STRUGGLES_NEEDED then self:ReleaseVictim(true) end
end

--- With "creatures may eat players" switched off it only bites.
function ENT:Bite(ply)
    local dmg = DamageInfo()
    dmg:SetDamage(45)
    dmg:SetDamageType(DMG_SLASH)
    dmg:SetAttacker(self)
    dmg:SetInflictor(self)
    ply:TakeDamageInfo(dmg)
    if ply:Alive() then
        local at, dir = self:ExitSpot(ply)
        ply:SetPos(at)
        ply:SetVelocity(dir * 260 + Vector(0, 0, 200))
        ply:ViewPunch(Angle(10, math.Rand(-9, 9), 0))
        if TBMG_SendNotice then
            TBMG_SendNotice(ply, "[Carnivorous Plant] CHOMP! It bit you for 45 damage!", "140,255,110", 2.6)
        end
    end
end

function ENT:Chew(victim, now)
    self.NextChewDmg = now + 1.35
    self:EmitSound("npc/barnacle/barnacle_crunch2.wav", 86, math.random(92, 106), 0.9, CHAN_AUTO)
    local dmg = DamageInfo()
    dmg:SetDamage(victim:IsPlayer() and 6 or 18)
    dmg:SetDamageType(DMG_SLASH)
    dmg:SetAttacker(self)
    dmg:SetInflictor(self)
    victim:TakeDamageInfo(dmg)
end

function ENT:Think()
    local now = CurTime()
    if self.IsDead or (TBMG_IsAIDisabled and TBMG_IsAIDisabled()) then
        self:NextThink(now + 0.25)
        return true
    end

    local state = self:GetTrapState()
    local elapsed = now - self:GetStateStart()
    local wait = 0.05

    if state == OPEN then
        wait = 0.1
        if now >= self.ReadyAt and self:FindStepper(self.Trigger) then
            self:Enter(WARN)
            self:EmitSound("npc/barnacle/barnacle_tongue_pull1.wav", 80, 68, 1.0, CHAN_AUTO)
            if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
                BARNACLE_GIANT.EmitCaption(self, "[The thorns start rattling]", 1.6, 700, "165,255,120", "carn_warn", 1)
            end
        end

    elseif state == WARN then
        if elapsed >= (self.WarnTime or WARN_TIME) then
            if self.AlwaysCloses or self:FindStepper(self.Trigger + 8) then
                self:Enter(SNAP)
                self:EmitSound("npc/barnacle/barnacle_crunch2.wav", 95, 82, 1.0, CHAN_WEAPON)
            else
                self:Enter(OPEN)                          -- got off in time
                self.ReadyAt = now + 0.5
            end
        end

    elseif state == SNAP then
        wait = 0.02
        if elapsed >= SNAP_TIME then
            local victim = self:FindStepper(self.Trigger + 14)
            if victim and victim:IsPlayer() and not (BARNACLE_GIANT and BARNACLE_GIANT.IsPlayerEatingEnabled()) then
                self:Bite(victim)
                self:Enter(EMPTY)
            elseif not (victim and self:CaptureVictim(victim)) then
                self:Enter(EMPTY)
            end
        end

    elseif state == HOLD then
        local victim = self.TrappedEnt
        local alive = IsValid(victim) and ((victim:IsPlayer() and victim:Alive()) or (TBMG_IsNPC(victim) and victim:Health() > 0))
        if not alive then
            self:ReleaseVictim(false)
        else
            victim:SetPos(self:HoldPos())
            if not victim:IsPlayer() and now >= self.NextStruggleAt + 0.35 then
                self:TriggerStruggleBump(nil)             -- creatures and people kick on their own
            end
            if self:GetTrapState() == HOLD and now >= self.NextChewDmg then self:Chew(victim, now) end
        end

    elseif state == EMPTY then
        if elapsed >= 1.2 then self:Enter(OPENING) end

    elseif state == OPENING then
        if elapsed >= OPEN_TIME then
            self:Enter(OPEN)
            self.ReadyAt = now + REARM
        end
    end

    self:NextThink(now + wait)
    return true
end

function ENT:OnTakeDamage(dmginfo)
    if self.IsDead then return end
    local att, inf = dmginfo:GetAttacker(), dmginfo:GetInflictor()
    -- whoever is inside can only punch and kick
    if IsValid(self.TrappedEnt) and (att == self.TrappedEnt or inf == self.TrappedEnt) then return end

    local dmg = dmginfo:GetDamage()
    if dmg <= 0 then return end
    self:SetHealth(self:Health() - dmg)

    local ed = EffectData()
    ed:SetOrigin(dmginfo:GetDamagePosition())
    ed:SetColor(1)
    util.Effect("BloodImpact", ed, true, true)

    if self:Health() <= 0 then
        self.IsDead = true
        if IsValid(self.TrappedEnt) then self:ReleaseVictim(false) end
        self:DropBullseye()
        self:Enter(DEAD)
        self:SetSolid(SOLID_NONE)
        self:EmitSound("npc/barnacle/barnacle_die1.wav", 94, 96, 1.0, CHAN_VOICE)
        timer.Simple(3.2, function() if IsValid(self) then self:Remove() end end)
    end
end

function ENT:OnRemove()
    if IsValid(self.TrappedEnt) then self:ReleaseVictim(false) end
    self:DropBullseye()
end
