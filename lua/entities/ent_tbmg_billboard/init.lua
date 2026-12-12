AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- A roadside billboard on two posts with a random advert. Press [E] for another one.

function ENT:SpawnFunction(ply, tr, className)
    if not tr.Hit then return end
    local ent = ents.Create(className)
    if not IsValid(ent) then return end
    local yaw = IsValid(ply) and (ply:EyeAngles().y + 180) or 0
    ent:SetPos(tr.HitPos)
    ent:SetAngles(Angle(0, yaw, 0))
    ent:Spawn()
    ent:Activate()
    return ent
end

local function Box(mins, maxs)
    local pts = {}
    for _, x in ipairs({ mins.x, maxs.x }) do
        for _, y in ipairs({ mins.y, maxs.y }) do
            for _, z in ipairs({ mins.z, maxs.z }) do pts[#pts + 1] = Vector(x, y, z) end
        end
    end
    return pts
end

function ENT:NewAd()
    local old = self:GetAdSeed()
    local seed = math.random(1, 2000000000)
    while seed == old do seed = math.random(1, 2000000000) end
    self:SetAdSeed(seed)
end

function ENT:Initialize()
    local w, bottom, top, d, post = self.BoardWidth / 2, self.BoardBottom, self.BoardBottom + self.BoardHeight, self.BoardDepth, self.PostY
    self:SetModel("models/hunter/blocks/cube025x025x025.mdl")
    self:PhysicsInitMultiConvex({
        Box(Vector(-d, -w - 6, bottom - 6), Vector(2, w + 6, top + 6)),
        Box(Vector(-d, -post - 6, 0), Vector(0, -post + 6, bottom)),
        Box(Vector(-d, post - 6, 0), Vector(0, post + 6, bottom)),
    })
    self:SetSolid(SOLID_VPHYSICS)
    self:SetMoveType(MOVETYPE_VPHYSICS)
    self:EnableCustomCollisions(true)
    self:SetCollisionBounds(Vector(-d, -w - 6, 0), Vector(2, w + 6, top + 6))
    self:SetUseType(SIMPLE_USE)
    if self:GetAdSeed() == 0 then self:NewAd() end

    local phys = self:GetPhysicsObject()
    if IsValid(phys) then
        phys:SetMass(1500)
        phys:EnableMotion(false)          -- stays put; physgun it to move it
    end
end

function ENT:Use(activator)
    if not IsValid(activator) or not activator:IsPlayer() or CurTime() < (self.NextAd or 0) then return end
    self.NextAd = CurTime() + 0.6
    self:NewAd()
    self:EmitSound("buttons/lightswitch2.wav", 65)
end
