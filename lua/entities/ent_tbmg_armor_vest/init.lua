AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

function ENT:SpawnFunction(ply, tr, class)
    if not tr.Hit then return end
    local ent = ents.Create(class)
    ent:SetPos(tr.HitPos + Vector(0, 0, 4))
    ent:SetAngles(Angle(0, IsValid(ply) and ply:EyeAngles().y + 180 or 0, 0))
    ent:Spawn()
    ent:Activate()
    return ent
end

function ENT:Initialize()
    self:SetModel("models/hunter/blocks/cube025x025x025.mdl")
    self:SetMoveType(MOVETYPE_NONE)
    self:SetSolid(SOLID_BBOX)
    self:SetCollisionBounds(Vector(-14, -14, 0), Vector(14, 14, 54))
    self:SetCollisionGroup(COLLISION_GROUP_WEAPON)
    self:SetUseType(SIMPLE_USE)
    self:DrawShadow(false)
    self:SetBroken(false)
end

--- somebody's vest that gave out: now it is a thing that falls
function ENT:BecomeBroken(vel)
    self:SetBroken(true)
    self:SetDieAt(CurTime() + 7)
    self:PhysicsInit(SOLID_VPHYSICS)
    self:SetMoveType(MOVETYPE_VPHYSICS)
    self:SetSolid(SOLID_VPHYSICS)
    self:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
    local phys = self:GetPhysicsObject()
    if IsValid(phys) then
        phys:Wake()
        phys:SetVelocity(vel or Vector(0, 0, 100))
        phys:AddAngleVelocity(Vector(math.Rand(-260, 260), math.Rand(-260, 260), math.Rand(-260, 260)))
    end
    self:NextThink(CurTime() + 0.5)
end

function ENT:Use(ply)
    if self:GetBroken() or not (IsValid(ply) and ply:IsPlayer() and ply:Alive()) then return end
    if TBMG_ARMOR.Get(ply) > 0 then
        ply:ChatPrint("You already have a vest on.")
        return
    end
    if TBMG_ARMOR.Put(ply, self.Style) then self:Remove() end
end

function ENT:Think()
    if self:GetBroken() and CurTime() >= self:GetDieAt() then
        self:Remove()
        return
    end
    self:NextThink(CurTime() + 0.5)
    return true
end
