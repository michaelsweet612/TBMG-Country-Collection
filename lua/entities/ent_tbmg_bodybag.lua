--[[===========================================================================
    The Coroner's black body bag
    ---------------------------------------------------------------------------
    Lies where the body was, then lifts off the ground by itself and glides in
    through the back of The Coroner's van. Model: tools/vehicles (body_bag).
===========================================================================--]]

AddCSLuaFile()

ENT.Type      = "anim"
ENT.Base      = "base_anim"
ENT.PrintName = "Body Bag"
ENT.Author    = "TbMg's Country Collection"
ENT.Spawnable = false

if CLIENT then return end

local LIE, RISE, FLY, LIFT = 1.2, 1.2, 1.6, 50

function ENT:Initialize()
    self:SetModel("models/tbmg/vehicles/body_bag.mdl")
    self:SetMoveType(MOVETYPE_NONE)
    self:SetSolid(SOLID_NONE)
    self.DoNotDuplicate = true
end

--- Start the trip. Without a van it just rises and is gone.
function ENT:Launch(van)
    self.Van, self.Born = van, CurTime()
    self.From, self.FromYaw = self:GetPos(), self:GetAngles().y
end

local function Ease(t)
    t = math.Clamp(t, 0, 1)
    return t * t * (3 - 2 * t)
end

function ENT:Think()
    if not self.Born then return end
    local t, van = CurTime() - self.Born - LIE, self.Van
    if t > 0 then
        local top = self.From + Vector(0, 0, LIFT)
        local turn = Ease(t / (RISE + FLY * 0.5))
        if IsValid(van) then
            self:SetAngles(Angle(0, self.FromYaw + math.AngleDifference(van:GetAngles().y, self.FromYaw) * turn, 0))
        end
        if t < RISE then
            self:SetPos(LerpVector(Ease(t / RISE), self.From, top))
        else
            local k = Ease((t - RISE) / FLY)
            if not IsValid(van) then
                self:SetPos(top + Vector(0, 0, 40 * k))
            elseif k < 0.65 then                                        -- round to the back doors
                self:SetPos(LerpVector(k / 0.65, top, van:LocalToWorld(Vector(0, -158, 42))))
            else                                                        -- and in, head first
                self:SetPos(LerpVector((k - 0.65) / 0.35, van:LocalToWorld(Vector(0, -158, 42)), van:LocalToWorld(Vector(0, -70, 42))))
            end
            if t >= RISE + FLY then
                if IsValid(van) then van:EmitSound("doors/door_metal_medium_close1.wav", 80, 92, 0.9) end
                self:Remove()
                return
            end
        end
    end
    self:NextThink(CurTime())
    return true
end
