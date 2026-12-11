AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

resource.AddSingleFile("materials/tbmg/flags/tbmg_country_usa_flag.png")

local VJ_FLAG_SOUND   = "vj_base/ambience/flag_loop.wav"
local FALLBACK_SOUND  = "ambient/wind/wind_med1.wav"

function ENT:SpawnFunction(ply, tr, ClassName)
    if not tr.Hit then return end
    local ent = ents.Create(ClassName)
    if not IsValid(ent) then return end
    local ang = Angle(0, ply:EyeAngles().y + 90, 0)
    ent:SetPos(tr.HitPos + tr.HitNormal * 1)
    ent:SetAngles(ang)
    ent:Spawn()
    ent:Activate()
    local phys = ent:GetPhysicsObject()
    if IsValid(phys) then phys:EnableMotion(false) end -- Freeze upright cleanly on spawn!
    return ent
end

function ENT:Initialize()
    self:SetModel("models/hunter/blocks/cube025x025x025.mdl")
    self:PhysicsInitBox(Vector(-14, -14, 0), Vector(14, 14, 238))
    self:SetMoveType(MOVETYPE_VPHYSICS)
    self:SetSolid(SOLID_VPHYSICS)
    self:SetCollisionBounds(Vector(-14, -14, 0), Vector(14, 14, 238))
    self:SetUseType(SIMPLE_USE)
    self:SetHalfMast(false)

    local phys = self:GetPhysicsObject()
    if IsValid(phys) then
        phys:SetMass(240)
        phys:SetMaterial("metal")
        phys:Wake()
    end

    -- Authentic VJ Base Flag Flapping Ambient Sound Loop (with seamless fallback!)
    local sndPath = file.Exists("sound/" .. VJ_FLAG_SOUND, "GAME") and VJ_FLAG_SOUND or FALLBACK_SOUND
    self.FlagWindSound = CreateSound(self, sndPath)
    if self.FlagWindSound then
        self.FlagWindSound:SetSoundLevel(62)
        self.FlagWindSound:PlayEx(0.55, 100)
    end
end

function ENT:Use(activator)
    if not IsValid(activator) or not activator:IsPlayer() then return end
    local nextHalf = not self:GetHalfMast()
    self:SetHalfMast(nextHalf)
    self:EmitSound("physics/metal/metal_chainlink_impact_soft2.wav", 68, nextHalf and 92 or 112, 0.7)
    activator:ChatPrint("[TBMG Country USA Flagpole] Flag " .. (nextHalf and "lowered to Half-Mast." or "raised to Full-Mast!"))
end

function ENT:OnRemove()
    if self.FlagWindSound then
        self.FlagWindSound:Stop()
        self.FlagWindSound = nil
    end
end
