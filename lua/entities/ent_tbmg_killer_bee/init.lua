AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- ============================================================================
-- KILLER BEE (ent_tbmg_killer_bee) — Royal Hive Spear-Guard (Echidna Wars DX)
--   • Upgraded ~68u armored hive guard wielding her iconic white-shafted
--     Golden Honey-Spear / Lance (models/tbmg/echidna/killer_bee.mdl)
--   • Wiki-accurate combat:
--       - Patrols aggressively at low-mid combat hover height
--       - Flashes golden '!' telegraph while drawing back her Golden Spear
--       - Spear Thrust (mid-close quick forward skewer lunge)
--       - Diving Lance Charge (high-speed diving skewer straight through target)
--       - Pack synergy with Honey Bees / Killer Bees (applies Honey Slow!)
-- ============================================================================

local MODEL = "models/tbmg/echidna/killer_bee.mdl"

local BSTATE_HOVER     = 0
local BSTATE_CHASE     = 1
local BSTATE_DIVE      = 2
local BSTATE_DEAD      = 3
local BSTATE_TELEGRAPH = 4
local BSTATE_THRUST    = 5

function ENT:Initialize()
    util.PrecacheModel(MODEL)
    self:SetModel(MODEL)
    self:PhysicsInitBox(Vector(-24, -24, 4), Vector(34, 24, 68))
    self:SetSolid(SOLID_BBOX)
    self:SetMoveType(MOVETYPE_NONE)
    self:SetCollisionBounds(Vector(-24, -24, 4), Vector(34, 24, 68))
    self:SetCollisionGroup(COLLISION_GROUP_NPC)

    self:SetMaxHealth(135)
    self:SetHealth(135)
    self.IsDead = false
    self.NextAttackAt = CurTime() + 0.9
    self.HoverHeight = 46 + math.Rand(-6, 12)
    self.OrbitSide = (math.random(0, 1) == 0) and 1 or -1
    self.PendingMove = BSTATE_THRUST
    self.BaseYaw = self:GetAngles().y

    self:SetBeeState(BSTATE_HOVER)
    self:SetStateStart(CurTime())
    self:SetAimYaw(self.BaseYaw)
end

function ENT:OnTakeDamage(dmginfo)
    if self.IsDead then return end
    local dmg = dmginfo:GetDamage()
    if dmg <= 0 then return end
    self:SetHealth(self:Health() - dmg)
    self:EmitSound("npc/antlion/pain1.wav", 70, math.random(130, 155), 0.75)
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
    self:EmitSound("npc/antlion/distract1.wav", 75, 148, 0.85)
    local ef = EffectData()
    ef:SetOrigin(self:GetPos() + Vector(0, 0, 34))
    util.Effect("AntlionGib", ef, true, true)
    SafeRemoveEntityDelayed(self, 1.5)
end

function ENT:CountNearbyHiveBees(pos)
    local n = 0
    for _, cls in ipairs({ "ent_tbmg_killer_bee", "ent_tbmg_honey_bee" }) do
        for _, bee in ipairs(ents.FindByClass(cls)) do
            if IsValid(bee) and not bee.IsDead and bee:GetPos():DistToSqr(pos) <= (300 * 300) then
                n = n + 1
            end
        end
    end
    return n
end

function ENT:Think()
    local now = CurTime()
    local dt = 0.05
    self:NextThink(now + dt)

    local pos = self:GetPos()
    if self.IsDead then
        local gz = TBMG_ECHIDNA.GetGroundZ(self, pos)
        if pos.z > gz + 4 then
            self:SetPos(Vector(pos.x, pos.y, math.max(gz + 2, pos.z - 240 * dt)))
        end
        return true
    end

    local target = TBMG_ECHIDNA.FindNearestTarget(self, 1500, true)
    if not IsValid(target) then
        if self:GetBeeState() ~= BSTATE_HOVER then
            self:SetBeeState(BSTATE_HOVER)
            self:SetStateStart(now)
        end
        local gz = TBMG_ECHIDNA.GetGroundZ(self, pos)
        local targetZ = gz + self.HoverHeight + math.sin(now * 3.0) * 7
        self:SetPos(Vector(pos.x, pos.y, Lerp(dt * 4, pos.z, targetZ)))
        return true
    end

    local tPos = target:GetPos() + Vector(0, 0, 42)
    local toT = tPos - pos
    local flat = Vector(toT.x, toT.y, 0)
    local flatDist = flat:Length()
    local wantYaw = flat:Angle().y
    local newYaw = math.ApproachAngle(self:GetAimYaw(), wantYaw, 310 * dt)
    self:SetAimYaw(newYaw)
    self:SetAngles(Angle(0, newYaw, 0))

    local state = self:GetBeeState()
    local elapsed = now - self:GetStateStart()

    -- Golden '!' spear wind-up telegraph
    if state == BSTATE_TELEGRAPH then
        if elapsed >= 0.42 then
            self.DidAttackHit = false
            self:SetBeeState(self.PendingMove or BSTATE_DIVE)
            self:SetStateStart(now)
            self:EmitSound("npc/antlion/fly1.wav", 78, math.random(135, 160), 0.85)
        end
        return true
    end

    -- Spear Thrust (sharp horizontal skewer lunge!) & Diving Lance Charge!
    if state == BSTATE_DIVE or state == BSTATE_THRUST then
        local isThrust = (state == BSTATE_THRUST)
        local moveDir = isThrust and self:GetForward() or toT:GetNormalized()
        local spd = isThrust and 560 or 520
        local nextPos = pos + moveDir * (spd * dt)
        local tr = util.TraceHull({
            start  = pos + Vector(0, 0, 28),
            endpos = nextPos + Vector(0, 0, 28),
            mins   = Vector(-16, -16, -16),
            maxs   = Vector(16, 16, 16),
            filter = self,
            mask   = MASK_SOLID_BRUSHONLY,
        })
        if not tr.Hit then self:SetPos(nextPos) end

        -- Extended spear tip hitbox (+42u ahead!)
        local tipPos = self:GetPos() + self:GetForward() * 44 + Vector(0, 0, 34)
        if not self.DidAttackHit and tipPos:Distance(tPos) < 62 then
            self.DidAttackHit = true
            local dmg = DamageInfo()
            dmg:SetDamage(isThrust and 18 or 21)
            dmg:SetDamageType(DMG_SLASH)
            dmg:SetAttacker(IsValid(self.QueenOwner) and self.QueenOwner or self)
            dmg:SetInflictor(self)
            dmg:SetDamagePosition(tPos)
            target:TakeDamageInfo(dmg)
            target:SetVelocity(self:GetForward() * 240 + Vector(0, 0, 110))
            self:EmitSound("weapons/crossbow/hitbod1.wav", 78, 128, 0.9)

            if target:IsPlayer() and self:CountNearbyHiveBees(tPos) >= 2 then
                TBMG_ECHIDNA.ApplyHoneyDebuff(target, 3.2)
            end
        end

        if elapsed >= (isThrust and 0.44 or 0.64) then
            self:SetBeeState(BSTATE_CHASE)
            self:SetStateStart(now)
            self.NextAttackAt = now + math.Rand(1.25, 2.0)
        end
        return true
    end

    -- Combat hover & strafe pursuit
    if state ~= BSTATE_CHASE then
        self:SetBeeState(BSTATE_CHASE)
        self:SetStateStart(now)
    end
    local dirFlat = (flatDist > 1) and (flat / flatDist) or self:GetForward()
    local side = Vector(-dirFlat.y, dirFlat.x, 0) * self.OrbitSide
    local speed = (flatDist > 175) and 275 or 95
    local desiredXY = pos + (dirFlat * speed + side * 90) * dt
    local gz = TBMG_ECHIDNA.GetGroundZ(self, desiredXY)
    local wantZ = math.max(gz + 34, tPos.z + 10 + math.sin(now * 4.2) * 8)
    local nextPos = Vector(desiredXY.x, desiredXY.y, Lerp(dt * 4.5, pos.z, wantZ))

    local tr = util.TraceHull({
        start  = pos + Vector(0, 0, 28),
        endpos = nextPos + Vector(0, 0, 28),
        mins   = Vector(-18, -18, -18),
        maxs   = Vector(18, 18, 18),
        filter = self,
        mask   = MASK_SOLID_BRUSHONLY,
    })
    if not tr.Hit then self:SetPos(nextPos) end

    if flatDist < 285 and now >= self.NextAttackAt then
        self.PendingMove = (flatDist < 170 and math.random() < 0.58) and BSTATE_THRUST or BSTATE_DIVE
        self:SetBeeState(BSTATE_TELEGRAPH)
        self:SetStateStart(now)
        self:EmitSound("npc/antlion/idle1.wav", 74, 152, 0.78)
    end

    return true
end
