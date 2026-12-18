AddCSLuaFile()

-- The ghost that comes out of the ritual circle in the Haunted Mansion. It is weak (15 health), but whoever
-- it touches dies on the spot.
ENT.Type        = "anim"
ENT.Base        = "base_anim"
ENT.PrintName   = "Mansion Ghost"
ENT.Author      = "TbMg's Country Collection"
ENT.Spawnable   = false
ENT.RenderGroup = RENDERGROUP_TRANSLUCENT

local SPEED = 115

if SERVER then
    function ENT:Initialize()
        self:SetModel("models/player/corpse1.mdl")
        self:SetMoveType(MOVETYPE_NONE)
        self:SetSolid(SOLID_BBOX)
        self:SetCollisionBounds(Vector(-14, -14, 0), Vector(14, 14, 72))
        self:SetCollisionGroup(COLLISION_GROUP_DEBRIS_TRIGGER)      -- walks through things; bullets still hit it
        self:SetHealth(15)
        self:ResetSequence(self:LookupSequence("walk_all"))
        self.Born = CurTime()
        self:EmitSound("ambient/creatures/town_moan1.wav", 90, 70)
    end

    function ENT:OnTakeDamage(info)
        self:SetHealth(self:Health() - info:GetDamage())
        if self:Health() <= 0 then
            self:EmitSound("ambient/creatures/town_child_scream1.wav", 85, 70)
            self:Remove()
        end
    end

    function ENT:Think()
        local who = self.Target
        if not IsValid(who) or not who:Alive() or CurTime() - self.Born > 30 or who:GetPos():DistToSqr(self:GetPos()) > 900 * 900 then
            self:Remove()
            return
        end
        -- it gives you a moment to see it before it comes
        if CurTime() - self.Born > 1.2 then
            local dir = who:GetPos() - self:GetPos()
            local dist = dir:Length()
            dir:Normalize()
            self:SetPos(self:GetPos() + dir * math.min(dist, SPEED * FrameTime() * 2))
            self:SetAngles(Angle(0, dir:Angle().y, 0))
        end
        local d = who:GetPos() - self:GetPos()
        if d:Length2DSqr() < 30 * 30 and math.abs(d.z) < 60 then
            who:Kill()                                          -- no warning, no second chance
            self:Remove()
            return
        end
        self:NextThink(CurTime() + 0.03)
        return true
    end
else
    function ENT:DrawTranslucent()
        render.SetBlend(0.45 + 0.15 * math.sin(CurTime() * 9))
        render.SetColorModulation(0.6, 0.75, 1)
        self:DrawModel()
        render.SetColorModulation(1, 1, 1)
        render.SetBlend(1)
    end

    function ENT:Draw()
        self:DrawTranslucent()
    end
end
