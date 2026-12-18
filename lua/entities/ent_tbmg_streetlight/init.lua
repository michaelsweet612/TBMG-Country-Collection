AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- spawned standing on the ground, the arm reaching back towards whoever put it there
function ENT:SpawnFunction(ply, tr, class)
    if not tr.Hit then return end
    local ent = ents.Create(class)
    ent:SetPos(tr.HitPos)
    ent:SetAngles(Angle(0, ply:EyeAngles().y + 90, 0))     -- this model's arm reaches along its left
    ent:Spawn()
    return ent
end

function ENT:Initialize()
    self:SetModel("models/props_c17/lamppost03a_off.mdl")
    self:PhysicsInit(SOLID_VPHYSICS)
    self:SetMoveType(MOVETYPE_NONE)                  -- a post in the ground: things hit it, it stays put
    self:SetSolid(SOLID_VPHYSICS)
    local phys = self:GetPhysicsObject()
    if IsValid(phys) then phys:EnableMotion(false) end
end
