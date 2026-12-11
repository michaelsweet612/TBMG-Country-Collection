include("shared.lua")

-- Lush 3-cluster walk-inside HL2 bush (looks completely natural & identical to Suspicious Plant!)
function ENT:Initialize()
    self:SetRenderBounds(Vector(-72, -72, -10), Vector(72, 72, 100))
    self.ExtraShrub = nil
end

function ENT:OnRemove()
    if IsValid(self.ExtraShrub) then self.ExtraShrub:Remove() end
end

function ENT:Draw()
    if not IsValid(self.ExtraShrub) then
        self.ExtraShrub = ClientsideModel("models/props_foliage/shrub_01a.mdl", RENDERGROUP_BOTH)
        if IsValid(self.ExtraShrub) then self.ExtraShrub:SetNoDraw(true) end
    end

    local pos = self:GetPos()
    local baseYaw = self:GetAngles().y
    local sway = math.sin(CurTime() * 1.6 + self:EntIndex()) * 1.4

    render.SetColorModulation(0.72, 0.96, 0.65)
    if IsValid(self.ExtraShrub) then
        local m = Matrix()
        m:Scale(Vector(1.22, 1.22, 1.18))
        self.ExtraShrub:EnableMatrix("RenderMultiply", m)
        for i = 0, 2 do
            local yaw = baseYaw + i * 120
            local off = Vector(math.cos(math.rad(yaw)) * 14, math.sin(math.rad(yaw)) * 14, 0)
            self.ExtraShrub:SetPos(pos + off)
            self.ExtraShrub:SetAngles(Angle(sway, yaw, 0))
            self.ExtraShrub:DrawModel()
        end
    else
        self:DrawModel()
    end
    render.SetColorModulation(1, 1, 1)
end
