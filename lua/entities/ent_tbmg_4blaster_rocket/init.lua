AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

util.AddNetworkString("TBMG_4Blaster_Boom")

local ROCKET_MODEL   = "models/weapons/w_missile_closed.mdl"
local ROCKET_SPEED   = 1550
local BLAST_DAMAGE   = 200
local BLAST_RADIUS   = 350
local MAX_FLIGHT_SEC = 7.5

util.PrecacheModel(ROCKET_MODEL)

function ENT:Initialize()
    self:SetModel(ROCKET_MODEL)
    self:PhysicsInitSphere(6, "metal")
    self:SetSolid(SOLID_BBOX)
    self:SetCollisionBounds(Vector(-6, -6, -6), Vector(6, 6, 6))
    self:SetMoveType(MOVETYPE_FLY)
    self:SetMoveCollide(MOVECOLLIDE_FLY_CUSTOM)
    self:SetCollisionGroup(COLLISION_GROUP_PROJECTILE)

    self.SpawnedAt   = CurTime()
    self.Detonated   = false
    self.RocketDmg   = self.RocketDmg or BLAST_DAMAGE
    self.RocketRad   = self.RocketRad or BLAST_RADIUS
    self.FlightDir   = self:GetForward()
    self.SalvoIndex  = self.SalvoIndex or 1

    self:SetVelocity(self.FlightDir * ROCKET_SPEED)

    -- Fiery rocket exhaust trail
    util.SpriteTrail(self, 0, Color(255, 195, 110, 210), true, 14, 2, 0.55, 1 / 16, "trails/smoke.vmt")

    -- Managed thruster sound (stopped cleanly on detonation / removal — never leaked!)
    self.ThrusterSnd = CreateSound(self, "weapons/rpg/rocket1.wav")
    if self.ThrusterSnd then
        self.ThrusterSnd:PlayEx(0.75, math.random(96, 106))
    end
end

function ENT:StopThruster()
    if self.ThrusterSnd then
        self.ThrusterSnd:Stop()
        self.ThrusterSnd = nil
    end
end

function ENT:Detonate(hitPos, hitNormal)
    if self.Detonated then return end
    self.Detonated = true
    self:StopThruster()

    local pos  = hitPos or self:GetPos()
    local norm = hitNormal or Vector(0, 0, 1)
    local attacker = IsValid(self:GetOwner()) and self:GetOwner() or self
    local inflictor = IsValid(self.LauncherEnt) and self.LauncherEnt or self

    -- 200 blast damage (same full 200 damage for both Players AND NPCs!)
    util.BlastDamage(inflictor, attacker, pos, self.RocketRad, self.RocketDmg)

    -- Heavy realistic outward physical blast wave on nearby props & ragdolls
    for _, ent in ipairs(ents.FindInSphere(pos, self.RocketRad * 1.15)) do
        if IsValid(ent) and ent ~= self and not ent:IsPlayer() then
            local phys = ent:GetPhysicsObject()
            if IsValid(phys) and phys:IsMoveEnabled() then
                local dir = (ent:WorldSpaceCenter() - pos)
                local dist = math.max(24, dir:Length())
                local falloff = math.Clamp(1 - dist / (self.RocketRad * 1.15), 0.1, 1)
                phys:ApplyForceCenter((dir / dist + Vector(0, 0, 0.45)):GetNormalized() * (32000 * falloff))
            end
        end
    end

    -- Scorch mark on impact geometry
    util.Decal("Scorch", pos + norm * 10, pos - norm * 28)

    -- Native Source explosive effects + shockwave dust
    local ed = EffectData()
    ed:SetOrigin(pos)
    ed:SetNormal(norm)
    ed:SetScale(2.4)
    ed:SetMagnitude(2.4)
    ed:SetRadius(self.RocketRad)
    util.Effect("Explosion", ed, true, true)
    util.Effect("HelicopterMegaBomb", ed, true, true)

    -- Heavy realistic screen shake felt across the whole block
    util.ScreenShake(pos, 18, 125, 1.35, 1450)

    -- Layered deep realistic explosion audio (bass thunder + sharp crack + distant rumble)
    local boomChoices = {
        "weapons/explode3.wav",
        "weapons/explode4.wav",
        "weapons/explode5.wav",
    }
    sound.Play(boomChoices[math.random(1, #boomChoices)], pos, 115, math.random(76, 88), 1.0)
    if self.SalvoIndex == 1 or math.random() < 0.55 then
        sound.Play("ambient/explosions/explode_" .. math.random(1, 4) .. ".wav", pos, 125, math.random(72, 86), 1.0)
    end

    -- Broadcast realistic multi-layer fireball, mushroom smoke plume, glowing sparks & shockwave ring to clients
    net.Start("TBMG_4Blaster_Boom")
        net.WriteVector(pos)
        net.WriteVector(norm)
        net.WriteUInt(math.Clamp(self.SalvoIndex or 1, 1, 4), 3)
    net.Broadcast()

    self:Remove()
end

function ENT:Touch(ent)
    if self.Detonated then return end
    if IsValid(ent) then
        if ent:GetClass() == "ent_tbmg_4blaster_rocket" then return end
        if ent == self:GetOwner() and (CurTime() - (self.SpawnedAt or 0)) < 0.25 then return end
    end
    self:Detonate(self:GetPos(), -self.FlightDir)
end

function ENT:Think()
    if self.Detonated then return end
    local now = CurTime()
    if (now - (self.SpawnedAt or now)) >= MAX_FLIGHT_SEC then
        self:Detonate(self:GetPos(), Vector(0, 0, 1))
        return
    end

    -- Keep velocity crisp & perform swept impact trace so fast rockets never tunnel through thin walls or NPCs
    local curPos = self:GetPos()
    local nextPos = curPos + self.FlightDir * (ROCKET_SPEED * 0.045)
    local filter = { self }
    if (now - (self.SpawnedAt or now)) < 0.22 and IsValid(self:GetOwner()) then
        filter[#filter + 1] = self:GetOwner()
    end
    local tr = util.TraceHull({
        start  = curPos,
        endpos = nextPos,
        mins   = Vector(-4, -4, -4),
        maxs   = Vector( 4,  4,  4),
        filter = function(e)
            if e == self or e:GetClass() == "ent_tbmg_4blaster_rocket" then return false end
            if (now - (self.SpawnedAt or now)) < 0.22 and e == self:GetOwner() then return false end
            return true
        end,
        mask   = MASK_SHOT,
    })

    if tr.Hit then
        self:Detonate(tr.HitPos, tr.HitNormal)
        return
    end

    self:SetVelocity(self.FlightDir * ROCKET_SPEED)
    self:SetAngles(self.FlightDir:Angle())
    self:NextThink(now + 0.03)
    return true
end

function ENT:OnRemove()
    self:StopThruster()
end
