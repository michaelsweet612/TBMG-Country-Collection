AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

function ENT:Initialize()
    self:SetModel("models/tbmg/vehicles/heart_monitor.mdl")
    self:SetMoveType(MOVETYPE_NONE)
    self:SetSolid(SOLID_NONE)
    self.ExpireAt = CurTime() + 90
    self:EmitSound("items/suitchargeok1.wav", 62, 130)
end

--- Change what the screen shows; keep = how long it stays if nothing else happens to it
function ENT:Show(mode, keep)
    self:SetMode(mode)
    self.ExpireAt = CurTime() + (keep or 90)
    self.BeepUntil = CurTime() + 12
    self.NextBeep = 0
    if mode == 3 then self:EmitSound("hl1/fvox/flatline.wav", 64, 100, 0.6) end
end

function ENT:Think()
    local now = CurTime()
    -- it goes when the body goes (loaded on the stretcher, taken by the coroner, cleaned up)
    if not IsValid(self:GetBody()) or now > (self.ExpireAt or 0) then
        self:Remove()
        return
    end
    local mode = self:GetMode()
    if (mode == 1 or mode == 2) and now < (self.BeepUntil or 0) and now >= (self.NextBeep or 0) then
        self.NextBeep = now + (mode == 2 and 0.85 or 1.3)
        self:EmitSound("buttons/blip1.wav", 56, mode == 2 and 150 or 115, 0.35)
    end
    self:NextThink(now + 0.1)
    return true
end
