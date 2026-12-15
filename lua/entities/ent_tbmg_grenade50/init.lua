AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

local MINIS = 10

function ENT:Initialize()
    self:SetModel("models/weapons/w_grenade.mdl")
    self:PhysicsInit(SOLID_VPHYSICS)
    self:SetMoveType(MOVETYPE_VPHYSICS)
    self:SetSolid(SOLID_VPHYSICS)
    self:SetMaterial("models/tbmg/grenade50/world")
    if self.Mini then self:SetModelScale(0.7, 0) end
    self:SetNWBool("Mini", self.Mini == true)
    local phys = self:GetPhysicsObject()
    if IsValid(phys) then phys:Wake() end
    self.Born = CurTime()
    -- the little ones go off after a moment; the big one when it lands (or, failing that, after a few seconds)
    self.Fuse = CurTime() + (self.Mini and math.Rand(0.9, 1.7) or 3)
    self:SetNWFloat("FuseAt", self.Fuse)
end

function ENT:PhysicsCollide(data)
    if self.Mini or self.Done then return end
    if CurTime() - self.Born < 0.15 then return end
    local hit = data.HitEntity
    if IsValid(hit) and not hit:IsWorld() and not hit:IsNPC() and not hit:IsPlayer() and data.Speed < 120 then return end
    self.Fuse = 0
end

function ENT:Think()
    if self.Done then return end
    if CurTime() >= self.Fuse then self:Blow() end
    self:NextThink(CurTime() + 0.05)
    return true
end

function ENT:Blow()
    if self.Done then return end
    self.Done = true
    local pos = self:GetPos() + Vector(0, 0, 8)
    local who = IsValid(self.Thrower) and self.Thrower or self
    local ed = EffectData()
    ed:SetOrigin(pos)
    util.Effect(self.Mini and "HelicopterMegaBomb" or "Explosion", ed, true, true)
    self:EmitSound("weapons/explode" .. math.random(3, 5) .. ".wav", self.Mini and 80 or 95, self.Mini and 120 or 100)
    util.BlastDamage(self, who, pos, self.Mini and 130 or 230, self.Mini and 55 or 120)
    util.ScreenShake(pos, self.Mini and 3 or 8, 8, 0.5, 600)
    if not self.Mini then
        for _ = 1, MINIS do
            local mini = ents.Create("ent_tbmg_grenade50")
            if IsValid(mini) then
                mini.Mini = true
                mini.Thrower = who
                mini:SetPos(pos)
                mini:SetAngles(AngleRand())
                mini:Spawn()
                local phys = mini:GetPhysicsObject()
                if IsValid(phys) then
                    local dir = (Vector(math.Rand(-1, 1), math.Rand(-1, 1), math.Rand(0.5, 1.6))):GetNormalized()
                    phys:SetVelocity(dir * math.Rand(350, 650))
                    phys:AddAngleVelocity(VectorRand() * 400)
                end
            end
        end
    end
    SafeRemoveEntity(self)
end
