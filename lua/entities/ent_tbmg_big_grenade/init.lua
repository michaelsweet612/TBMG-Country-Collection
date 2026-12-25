AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

util.AddNetworkString("TBMG_BigGrenade_Boom")

local FUSE_TIME    = 2.85
local BLAST_DAMAGE = 500
local BLAST_RADIUS = 580
local KILL_ZONE_R  = 460

function ENT:Initialize()
    self:SetModel("models/weapons/w_grenade.mdl")
    self:SetModelScale(2.55, 0)
    self:PhysicsInitSphere(13, "metal")
    self:SetMoveType(MOVETYPE_VPHYSICS)
    self:SetSolid(SOLID_VPHYSICS)
    self:SetCollisionGroup(COLLISION_GROUP_WEAPON)
    self:SetColor(Color(76, 108, 62))

    local phys = self:GetPhysicsObject()
    if IsValid(phys) then
        phys:SetMass(14)
        phys:Wake()
    end

    self.Born      = CurTime()
    self.FuseAt    = self.Born + FUSE_TIME
    self.NextBeep  = self.Born + 0.15
    self.Detonated = false
    self:SetNWFloat("FuseAt", self.FuseAt)
end

function ENT:PhysicsCollide(data)
    if data.Speed > 90 then
        self:EmitSound("physics/metal/metal_canister_impact_hard" .. math.random(1, 3) .. ".wav", 80, math.random(76, 88), 0.85, CHAN_BODY)
    end
end

function ENT:Think()
    if self.Detonated then return end
    local now = CurTime()
    local rem = self.FuseAt - now
    if rem <= 0 then
        self:Detonate()
        return
    end

    if now >= (self.NextBeep or 0) then
        local gap = (rem < 0.75) and 0.11 or ((rem < 1.5) and 0.22 or 0.38)
        self.NextBeep = now + gap
        self:EmitSound("weapons/grenade/tick1.wav", 84, (rem < 0.75) and 115 or 88, 0.95, CHAN_ITEM)
    end

    self:NextThink(now + 0.04)
    return true
end

function ENT:Detonate()
    if self.Detonated then return end
    self.Detonated = true

    local pos = self:GetPos() + Vector(0, 0, 14)
    local attacker = IsValid(self.Thrower) and self.Thrower or (IsValid(self:GetOwner()) and self:GetOwner() or self)
    local inflictor = IsValid(self.WeaponEnt) and self.WeaponEnt or self

    -- 500 blast damage across the massive blast zone + guaranteed lethal blast damage inside the kill zone!
    util.BlastDamage(inflictor, attacker, pos, BLAST_RADIUS, BLAST_DAMAGE)

    for _, ent in ipairs(ents.FindInSphere(pos, KILL_ZONE_R)) do
        if IsValid(ent) and ent ~= self then
            local isLiving = (ent:IsPlayer() and ent:Alive()) or ((ent:IsNPC() or ent:IsNextBot()) and ent:Health() > 0)
            if isLiving then
                local tr = util.TraceLine({
                    start  = pos + Vector(0, 0, 10),
                    endpos = ent:WorldSpaceCenter(),
                    filter = { self, ent },
                    mask   = MASK_SOLID_BRUSHONLY,
                })
                if not tr.Hit then
                    -- Full lethal 500-damage shockwave hit for anyone exposed in the blast zone!
                    local d = DamageInfo()
                    d:SetDamage(math.max(BLAST_DAMAGE, ent:Health() + 100))
                    d:SetDamageType(DMG_BLAST)
                    d:SetAttacker(attacker)
                    d:SetInflictor(inflictor)
                    d:SetDamagePosition(ent:WorldSpaceCenter())
                    d:SetDamageForce((ent:WorldSpaceCenter() - pos):GetNormalized() * 65000 + Vector(0, 0, 22000))
                    ent:TakeDamageInfo(d)
                end
            else
                local phys = ent:GetPhysicsObject()
                if IsValid(phys) and phys:IsMoveEnabled() then
                    local dir = (ent:WorldSpaceCenter() - pos)
                    local dist = math.max(24, dir:Length())
                    local falloff = math.Clamp(1 - dist / KILL_ZONE_R, 0.15, 1)
                    phys:ApplyForceCenter((dir / dist + Vector(0, 0, 0.55)):GetNormalized() * (75000 * falloff))
                end
            end
        end
    end

    util.Decal("Scorch", pos + Vector(0, 0, 12), pos - Vector(0, 0, 48))

    local ed = EffectData()
    ed:SetOrigin(pos)
    ed:SetNormal(Vector(0, 0, 1))
    ed:SetScale(4.0)
    ed:SetMagnitude(4.0)
    ed:SetRadius(BLAST_RADIUS)
    util.Effect("Explosion", ed, true, true)
    util.Effect("HelicopterMegaBomb", ed, true, true)

    util.ScreenShake(pos, 26, 145, 2.0, 2400)

    sound.Play("ambient/explosions/explode_1.wav", pos, 135, 70, 1.0)
    sound.Play("ambient/explosions/explode_4.wav", pos, 130, 78, 1.0)
    sound.Play("weapons/explode" .. math.random(3, 5) .. ".wav", pos, 125, 68, 1.0)

    net.Start("TBMG_BigGrenade_Boom")
        net.WriteVector(pos)
    net.Broadcast()

    SafeRemoveEntity(self)
end
