include("shared.lua")

-- The vest is drawn on an invisible, standing person (so it is the very same vest the officers wear, built by
-- cl_tbmg_vest.lua). Whole and waiting it hovers and turns slowly; once broken it tumbles about, darker.

local MANNEQUIN = "models/player/kleiner.mdl"
local CHEST = 52                                       -- how high a standing person's chest is, so it sits on the pickup

function ENT:Initialize()
    self:SetRenderBounds(Vector(-40, -40, -40), Vector(40, 40, 70))
end

function ENT:Person()
    if IsValid(self.Dummy) then return self.Dummy end
    local dummy = ClientsideModel(MANNEQUIN, RENDERGROUP_OPAQUE)
    if not IsValid(dummy) then return nil end
    dummy:SetNoDraw(true)
    self.Dummy = dummy
    return dummy
end

function ENT:Draw()
    local V = TBMG_VEST
    local dummy = V and self:Person()
    local info = dummy and TBMG_ARMOR.VESTS[self.Tier]
    if not info then return end
    local now = CurTime()
    local ang, pos = self:GetAngles(), self:GetPos()
    if not self:GetBroken() then
        ang = Angle(0, now * 38 + self:EntIndex() * 40, 0)
        pos = pos + Vector(0, 0, 30 + math.sin(now * 2 + self:EntIndex()) * 3)
    end
    dummy:SetPos(LocalToWorld(Vector(0, 0, -CHEST), angle_zero, pos, ang))
    dummy:SetAngles(ang)
    dummy:SetupBones()
    local broken = self:GetBroken()
    if broken then render.SetBlend(math.Clamp((self:GetDieAt() - now) / 1.5, 0.15, 1)) end
    V.Wear(dummy, info.style, nil, nil, false)
    if broken then render.SetBlend(1) end
end

function ENT:OnRemove()
    if IsValid(self.Dummy) then self.Dummy:Remove() end
end
