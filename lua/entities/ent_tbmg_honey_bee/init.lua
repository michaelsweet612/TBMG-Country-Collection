AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- ============================================================================
-- HONEY BEE (ent_tbmg_honey_bee) — Hive Swarm Minion (Echidna Wars DX)
--   • Small ~44u unarmed hive worker (models/tbmg/echidna/honey_bee.mdl)
--   • Wiki-accurate behavior:
--       - Flashes pink Heart -> golden '!' rush telegraph
--       - Maintains full speed while diving & circling
--       - 2+ bee Pack Hug & Wing-Heat Swarm inflicts sticky Honey Slow!
--       - Occasionally swoops in carrying a Delta and drops it into battle!
-- ============================================================================

local MODEL = "models/tbmg/echidna/honey_bee.mdl"
local ST_HOVER, ST_CHASE, ST_HEART, ST_ALERT, ST_DIVE, ST_HUG, ST_DEAD = 0, 1, 2, 3, 4, 5, 6

function ENT:Initialize()
    util.PrecacheModel(MODEL)
    self:SetModel(MODEL)
    self:PhysicsInitBox(Vector(-14, -14, 2), Vector(14, 14, 46))
    self:SetSolid(SOLID_BBOX)
    self:SetMoveType(MOVETYPE_NONE)
    self:SetCollisionBounds(Vector(-14, -14, 2), Vector(14, 14, 46))
    self:SetCollisionGroup(COLLISION_GROUP_NPC)

    self:SetMaxHealth(65)
    self:SetHealth(65)
    self:SetBeeState(ST_HOVER)
    self:SetStateStart(CurTime())
    self:SetStruggleNeeded(5)
    self:SetAimYaw(self:GetAngles().y)

    self.IsDead = false
    self.HoverHeight = 62 + math.Rand(-8, 16)
    self.OrbitSide = (math.random(0, 1) == 0) and 1 or -1
    self.NextRushAt = CurTime() + 1.0
    self.NextTickAt = 0
    self.CarryDelta = nil

    -- Wiki `carry_delta.jpg` cameo: 18% chance to carry a Delta minion into battle (capped!)
    if not IsValid(self.QueenOwner) and math.random() < 0.18 and #ents.FindByClass("ent_tbmg_delta") < 6 then
        local d = ents.Create("ent_tbmg_delta")
        if IsValid(d) then
            d:SetPos(self:GetPos() - Vector(0, 0, 26))
            d:Spawn()
            self.CarryDelta = d
        end
    end
end

function ENT:EnterState(st)
    self:SetBeeState(st)
    self:SetStateStart(CurTime())
    self.DidHit = false
end

function ENT:OnTakeDamage(dmginfo)
    if self.IsDead then return end
    local dmg = dmginfo:GetDamage()
    if dmg <= 0 then return end
    self:SetHealth(self:Health() - dmg)
    self:EmitSound("npc/antlion/pain1.wav", 66, math.random(155, 185), 0.65)
    if self:Health() <= 0 then self:Die(dmginfo) end
end

function ENT:OnVictimStruggle(ply)
    if self:GetBeeState() ~= ST_HUG or ply ~= self:GetTrappedVictim() then return end
    local c = self:GetStruggleCount() + 1
    self:SetStruggleCount(c)
    self:EmitSound("npc/antlion/fly1.wav", 70, 175, 0.75)
    if c >= self:GetStruggleNeeded() then
        self:ReleaseTrappedVictim(true, false)
    end
end

function ENT:ReleaseTrappedVictim(escaped, silent)
    TBMG_ECHIDNA.ReleaseMobTrap(self, escaped, { pushFwd = 220, pushUp = 165, ejectDist = 60, honeyOnEscape = 3.0 })
    if not silent and not self.IsDead then
        self:EnterState(ST_CHASE)
        self.NextRushAt = CurTime() + 1.8
    end
end

function ENT:DropCarriedDelta()
    if IsValid(self.CarryDelta) and not self.CarryDelta.IsDead then
        local d = self.CarryDelta
        self.CarryDelta = nil
        d:SnapToFloor()
    else
        self.CarryDelta = nil
    end
end

function ENT:Die(dmginfo)
    if self.IsDead then return end
    self.IsDead = true
    self:DropCarriedDelta()
    self:ReleaseTrappedVictim(false, true)
    self:EnterState(ST_DEAD)
    self:SetSolid(SOLID_NONE)
    self:EmitSound("npc/antlion/distract1.wav", 70, 172, 0.8)
    local ef = EffectData()
    ef:SetOrigin(self:GetPos() + Vector(0, 0, 22))
    util.Effect("AntlionGib", ef, true, true)
    SafeRemoveEntityDelayed(self, 1.4)
end

function ENT:OnRemove()
    self:DropCarriedDelta()
    self:ReleaseTrappedVictim(false, true)
end

function ENT:CountNearbyHiveBees(pos)
    local n = 0
    for _, cls in ipairs({ "ent_tbmg_honey_bee", "ent_tbmg_killer_bee" }) do
        for _, bee in ipairs(ents.FindByClass(cls)) do
            if IsValid(bee) and not bee.IsDead and bee:GetPos():DistToSqr(pos) <= (280 * 280) then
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
            self:SetPos(Vector(pos.x, pos.y, math.max(gz + 2, pos.z - 220 * dt)))
        end
        return true
    end

    local state = self:GetBeeState()
    local elapsed = now - self:GetStateStart()

    if state == ST_HUG then
        local vic = self:GetTrappedVictim()
        if not IsValid(vic) or not vic:Alive() then
            self:ReleaseTrappedVictim(false, false)
            return true
        end
        vic:SetPos(pos + self:GetForward() * 16 + Vector(0, 0, 18))
        if now >= self.NextTickAt then
            self.NextTickAt = now + 0.72
            local dmg = DamageInfo()
            dmg:SetDamage(6)
            dmg:SetDamageType(DMG_BURN)
            dmg:SetAttacker(IsValid(self.QueenOwner) and self.QueenOwner or self)
            dmg:SetInflictor(self)
            vic:TakeDamageInfo(dmg)
            self:EmitSound("npc/antlion/fly1.wav", 74, 185, 0.75)
        end
        return true
    end

    local target = TBMG_ECHIDNA.FindNearestTarget(self, 1450, true)
    if not IsValid(target) then
        if state ~= ST_HOVER then self:EnterState(ST_HOVER) end
        local gz = TBMG_ECHIDNA.GetGroundZ(self, pos)
        self:SetPos(Vector(pos.x, pos.y, Lerp(dt * 4, pos.z, gz + self.HoverHeight + math.sin(now * 3.5) * 7)))
        if IsValid(self.CarryDelta) then self.CarryDelta:SetPos(self:GetPos() - Vector(0, 0, 26)) end
        return true
    end

    local tPos = target:GetPos() + Vector(0, 0, 42)
    local toT = tPos - pos
    local flat = Vector(toT.x, toT.y, 0)
    local flatDist = flat:Length()
    local newYaw = math.ApproachAngle(self:GetAimYaw(), flat:Angle().y, 320 * dt)
    self:SetAimYaw(newYaw)
    self:SetAngles(Angle(0, newYaw, 0))

    -- Carry Delta dangling underneath until within drop range!
    if IsValid(self.CarryDelta) then
        self.CarryDelta:SetPos(self:GetPos() - Vector(0, 0, 26))
        if flatDist < 195 then
            self:DropCarriedDelta()
            self:EmitSound("npc/antlion/idle1.wav", 70, 182, 0.7)
        end
    end

    -- Authentic Pink Heart -> Golden '!' two-step rush telegraph!
    if state == ST_HEART then
        if elapsed >= 0.32 then
            self:EnterState(ST_ALERT)
            self:EmitSound("npc/antlion/idle1.wav", 72, 188, 0.75)
        end
        return true
    end

    if state == ST_ALERT then
        if elapsed >= 0.28 then
            self:EnterState(ST_DIVE)
            self:EmitSound("npc/antlion/fly1.wav", 75, 170, 0.8)
        end
        return true
    end

    if state == ST_DIVE then
        local dir = toT:GetNormalized()
        local nextP = pos + dir * (485 * dt)
        local tr = util.TraceHull({
            start = pos + Vector(0, 0, 20),
            endpos = nextP + Vector(0, 0, 20),
            mins = Vector(-12, -12, -12),
            maxs = Vector(12, 12, 12),
            filter = self,
            mask = MASK_SOLID_BRUSHONLY,
        })
        if not tr.Hit then self:SetPos(nextP) end

        if not self.DidHit and self:GetPos():Distance(tPos) < 58 then
            self.DidHit = true
            local pack = self:CountNearbyHiveBees(tPos)
            if target:IsPlayer() and pack >= 2 then
                TBMG_ECHIDNA.ApplyHoneyDebuff(target, 3.5)
            end
            if target:IsPlayer() and pack >= 2 and math.random() < 0.42
                and TBMG_ECHIDNA.BeginMobTrap(self, target, "HONEY BEE — WING-HEAT SWARM HUG!", 5, Vector(16, 0, 18))
            then
                self.NextTickAt = now + 0.65
                self:EnterState(ST_HUG)
                return true
            else
                local dmg = DamageInfo()
                dmg:SetDamage(9)
                dmg:SetDamageType(DMG_SLASH)
                dmg:SetAttacker(IsValid(self.QueenOwner) and self.QueenOwner or self)
                dmg:SetInflictor(self)
                target:TakeDamageInfo(dmg)
                self:EmitSound("npc/fast_zombie/claw_strike1.wav", 70, 168, 0.75)
            end
        end
        if elapsed >= 0.62 then
            self:EnterState(ST_CHASE)
            self.NextRushAt = now + math.Rand(1.4, 2.2)
        end
        return true
    end

    if state ~= ST_CHASE then self:EnterState(ST_CHASE) end
    local dirFlat = (flatDist > 1) and (flat / flatDist) or self:GetForward()
    local side = Vector(-dirFlat.y, dirFlat.x, 0) * self.OrbitSide
    local spd = (flatDist > 140) and 270 or 100
    local desiredXY = pos + (dirFlat * spd + side * 95) * dt
    local gz = TBMG_ECHIDNA.GetGroundZ(self, desiredXY)
    local wantZ = math.max(gz + 52, tPos.z + 24 + math.sin(now * 5.0) * 10)
    local nextP = Vector(desiredXY.x, desiredXY.y, Lerp(dt * 4.5, pos.z, wantZ))
    local tr = util.TraceHull({
        start = pos + Vector(0, 0, 20),
        endpos = nextP + Vector(0, 0, 20),
        mins = Vector(-14, -14, -14),
        maxs = Vector(14, 14, 14),
        filter = self,
        mask = MASK_SOLID_BRUSHONLY,
    })
    if not tr.Hit then self:SetPos(nextP) end

    if flatDist < 245 and now >= self.NextRushAt then
        self:EnterState(ST_HEART)
    end
    return true
end
