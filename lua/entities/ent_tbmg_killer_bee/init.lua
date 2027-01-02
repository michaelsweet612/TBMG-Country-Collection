AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- ============================================================================
-- KILLER BEE MINION (ent_tbmg_killer_bee) — Summoned by Queen Bee!
--   • Sculpted 3D hovering bee warrior (models/tbmg/echidna/killer_bee.mdl)
--   • Wiki-accurate behavior:
--       - Hovers at jumping distance around target
--       - Flashes golden '!' rush telegraph before diving in!
--       - Swarm pack synergy: when 2+ Killer Bees swarm a player, they coat
--         them in sticky Honey Slow and drag/nudge them toward the Queen Bee!
-- ============================================================================

local MODEL = "models/tbmg/echidna/killer_bee.mdl"

local BSTATE_HOVER     = 0
local BSTATE_CHASE     = 1
local BSTATE_STING     = 2
local BSTATE_DEAD      = 3
local BSTATE_TELEGRAPH = 4

function ENT:Initialize()
    util.PrecacheModel(MODEL)
    self:SetModel(MODEL)
    self:PhysicsInitBox(Vector(-16, -16, 4), Vector(16, 16, 46))
    self:SetSolid(SOLID_BBOX)
    self:SetMoveType(MOVETYPE_NONE)
    self:SetCollisionBounds(Vector(-16, -16, 4), Vector(16, 16, 46))
    self:SetCollisionGroup(COLLISION_GROUP_NPC)

    self:SetMaxHealth(80)
    self:SetHealth(80)
    self.IsDead = false
    self.NextStingAt = CurTime() + 1.0
    self.HoverHeight = 60 + math.Rand(-6, 14)
    self.OrbitSide = (math.random(0, 1) == 0) and 1 or -1
    self.BaseYaw = self:GetAngles().y

    self:SetBeeState(BSTATE_HOVER)
    self:SetStateStart(CurTime())
    self:SetAimYaw(self.BaseYaw)
end

function ENT:GetGroundZ(pos)
    local tr = util.TraceLine({
        start  = pos + Vector(0, 0, 80),
        endpos = pos - Vector(0, 0, 400),
        filter = self,
        mask   = MASK_SOLID_BRUSHONLY,
    })
    return tr.Hit and tr.HitPos.z or pos.z
end

function ENT:OnTakeDamage(dmginfo)
    if self.IsDead then return end
    local dmg = dmginfo:GetDamage()
    if dmg <= 0 then return end
    self:SetHealth(self:Health() - dmg)
    self:EmitSound("npc/antlion/pain1.wav", 68, math.random(145, 175), 0.7)
    if self:Health() <= 0 then
        self:Die(dmginfo)
    end
end

function ENT:Die(dmginfo)
    if self.IsDead then return end
    self.IsDead = true
    self:SetBeeState(BSTATE_DEAD)
    self:SetStateStart(CurTime())
    self:SetSolid(SOLID_NONE)
    self:EmitSound("npc/antlion/distract1.wav", 72, 165, 0.85)
    local ef = EffectData()
    ef:SetOrigin(self:GetPos() + Vector(0, 0, 24))
    util.Effect("AntlionGib", ef, true, true)
    SafeRemoveEntityDelayed(self, 1.4)
end

function ENT:CountNearbySwarm(pos)
    local n = 0
    for _, bee in ipairs(ents.FindByClass("ent_tbmg_killer_bee")) do
        if IsValid(bee) and not bee.IsDead and bee:GetPos():DistToSqr(pos) <= (280 * 280) then
            n = n + 1
        end
    end
    return n
end

function ENT:Think()
    local now = CurTime()
    local dt = 0.05
    self:NextThink(now + dt)

    if self.IsDead then
        local pos = self:GetPos()
        local gz = self:GetGroundZ(pos)
        if pos.z > gz + 4 then
            self:SetPos(Vector(pos.x, pos.y, math.max(gz + 2, pos.z - 220 * dt)))
        end
        return true
    end

    local target, dist = TBMG_ECHIDNA.FindNearestTarget(self, 1400, true)
    local pos = self:GetPos()

    if not IsValid(target) then
        if self:GetBeeState() ~= BSTATE_HOVER then
            self:SetBeeState(BSTATE_HOVER)
            self:SetStateStart(now)
        end
        local gz = self:GetGroundZ(pos)
        local targetZ = gz + self.HoverHeight + math.sin(now * 3.2) * 8
        self:SetPos(Vector(pos.x, pos.y, Lerp(dt * 4, pos.z, targetZ)))
        return true
    end

    local tPos = target:GetPos() + Vector(0, 0, 44)
    local toT = tPos - pos
    local flat = Vector(toT.x, toT.y, 0)
    local flatDist = flat:Length()
    local wantYaw = flat:Angle().y
    local curYaw = self:GetAimYaw()
    local newYaw = math.ApproachAngle(curYaw, wantYaw, 290 * dt)
    self:SetAimYaw(newYaw)
    self:SetAngles(Angle(0, newYaw, 0))

    local state = self:GetBeeState()

    -- Wiki '!' rush telegraph pause before lunging!
    if state == BSTATE_TELEGRAPH then
        local elapsed = now - self:GetStateStart()
        if elapsed >= 0.42 then
            self.DidStingHit = false
            self:SetBeeState(BSTATE_STING)
            self:SetStateStart(now)
            self:EmitSound("npc/antlion/fly1.wav", 75, math.random(150, 175), 0.8)
        end
        return true
    end

    if state == BSTATE_STING then
        local elapsed = now - self:GetStateStart()
        local dir = toT:GetNormalized()
        local moveStep = dir * (470 * dt)
        local nextPos = pos + moveStep
        local tr = util.TraceHull({
            start = pos + Vector(0, 0, 20),
            endpos = nextPos + Vector(0, 0, 20),
            mins = Vector(-12, -12, -12),
            maxs = Vector(12, 12, 12),
            filter = self,
            mask = MASK_SOLID_BRUSHONLY,
        })
        if not tr.Hit then
            self:SetPos(nextPos)
        end
        if pos:Distance(tPos) < 64 and not self.DidStingHit then
            self.DidStingHit = true
            local dmg = DamageInfo()
            dmg:SetDamage(11)
            dmg:SetDamageType(DMG_SLASH)
            dmg:SetAttacker(IsValid(self.QueenOwner) and self.QueenOwner or self)
            dmg:SetInflictor(self)
            dmg:SetDamagePosition(tPos)
            target:TakeDamageInfo(dmg)
            self:EmitSound("npc/fast_zombie/claw_strike1.wav", 72, 152, 0.8)

            -- Wiki pack-harass synergy: 2+ bees swarming slow & tug player toward Queen Bee!
            if target:IsPlayer() and self:CountNearbySwarm(tPos) >= 2 then
                TBMG_ECHIDNA.ApplyHoneyDebuff(target, 3.0)
                if IsValid(self.QueenOwner) and not self.QueenOwner.IsDead then
                    local toQ = self.QueenOwner:GetPos() - target:GetPos()
                    toQ.z = 0
                    if toQ:LengthSqr() > 64 then
                        target:SetVelocity(toQ:GetNormalized() * 145 + Vector(0, 0, 55))
                    end
                end
            end
        end
        if elapsed > 0.62 then
            self:SetBeeState(BSTATE_CHASE)
            self:SetStateStart(now)
            self.NextStingAt = now + math.Rand(1.5, 2.4)
        end
        return true
    end

    -- Hover at jumping distance & circle target
    if state ~= BSTATE_CHASE then
        self:SetBeeState(BSTATE_CHASE)
        self:SetStateStart(now)
    end
    local dirFlat = (flatDist > 1) and (flat / flatDist) or self:GetForward()
    local side = Vector(-dirFlat.y, dirFlat.x, 0) * self.OrbitSide
    local speed = (flatDist > 145) and 245 or 85
    local desiredXY = pos + (dirFlat * speed + side * 82) * dt
    local gz = self:GetGroundZ(desiredXY)
    local wantZ = math.max(gz + 52, tPos.z + 22 + math.sin(now * 4.5) * 10)
    local nextPos = Vector(desiredXY.x, desiredXY.y, Lerp(dt * 4.5, pos.z, wantZ))

    local tr = util.TraceHull({
        start = pos + Vector(0, 0, 20),
        endpos = nextPos + Vector(0, 0, 20),
        mins = Vector(-14, -14, -14),
        maxs = Vector(14, 14, 14),
        filter = self,
        mask = MASK_SOLID_BRUSHONLY,
    })
    if not tr.Hit then
        self:SetPos(nextPos)
    end

    if flatDist < 235 and now >= self.NextStingAt then
        self:SetBeeState(BSTATE_TELEGRAPH)
        self:SetStateStart(now)
        self:EmitSound("npc/antlion/idle1.wav", 70, 175, 0.7)
    end

    return true
end
