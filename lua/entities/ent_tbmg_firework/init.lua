AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

util.AddNetworkString("TBMG_FireworkBurst")

local COLORS = { { 255, 60, 60 }, { 255, 200, 40 }, { 80, 255, 120 }, { 70, 160, 255 }, { 255, 80, 220 }, { 255, 255, 255 } }

function ENT:Initialize()
    self:SetModel("models/props_junk/PopCan01a.mdl")
    self:PhysicsInit(SOLID_VPHYSICS)
    self:SetMoveType(MOVETYPE_VPHYSICS)
    self:SetSolid(SOLID_VPHYSICS)
    local phys = self:GetPhysicsObject()
    if IsValid(phys) then phys:Wake() phys:EnableGravity(false) phys:SetMass(2) end
    self:SetColor(Color(255, 90, 90))
    self.Fuse = CurTime() + 1.6
    self.Born = CurTime()
end

function ENT:PhysicsCollide(data)
    if CurTime() - self.Born < 0.1 then return end
    self.Fuse = 0
end

function ENT:Think()
    if self.Done then return end
    local phys = self:GetPhysicsObject()
    if IsValid(phys) then self:SetAngles(phys:GetVelocity():Angle()) end
    if CurTime() >= self.Fuse then self:Burst() end
    self:NextThink(CurTime() + 0.05)
    return true
end

function ENT:Burst()
    if self.Done then return end
    self.Done = true
    local pos = self:GetPos()
    local who = IsValid(self.Shooter) and self.Shooter or self
    util.BlastDamage(self, who, pos, 190, 70)
    util.ScreenShake(pos, 5, 8, 0.4, 500)
    sound.Play("weapons/explode" .. math.random(3, 5) .. ".wav", pos, 90, 130)
    local c = COLORS[math.random(#COLORS)]
    net.Start("TBMG_FireworkBurst")
    net.WriteVector(pos)
    net.WriteUInt(c[1], 8) net.WriteUInt(c[2], 8) net.WriteUInt(c[3], 8)
    net.SendPVS(pos)
    SafeRemoveEntity(self)
end
