include("shared.lua")

local TONGUE_BONES = {
    "Barnacle.tongue1", "Barnacle.tongue2", "Barnacle.tongue3", "Barnacle.tongue4",
    "Barnacle.tongue5", "Barnacle.tongue6", "Barnacle.tongue7", "Barnacle.tongue8",
}

-- Looks virtually identical to Normal Plant — until someone steps inside and jaws burst out!
function ENT:Initialize()
    self:SetRenderBounds(Vector(-76, -76, -10), Vector(76, 76, 110))
    self.ExtraShrub = nil
    self.JawModel   = nil
end

function ENT:OnRemove()
    if IsValid(self.ExtraShrub) then self.ExtraShrub:Remove() end
    if IsValid(self.JawModel) then self.JawModel:Remove() end
end

function ENT:Draw()
    if not IsValid(self.ExtraShrub) then
        self.ExtraShrub = ClientsideModel("models/props_foliage/shrub_01a.mdl", RENDERGROUP_BOTH)
        if IsValid(self.ExtraShrub) then self.ExtraShrub:SetNoDraw(true) end
    end

    local now = CurTime()
    local pos = self:GetPos()
    local baseYaw = self:GetAngles().y
    local ambushing = now < (self:GetAmbushEnd() or 0)
    local flinching = now < (self:GetPunchFlinchEnd() or 0)
    local sway = ambushing and (math.sin(now * 26) * 8) or (math.sin(now * 1.6 + self:EntIndex()) * 1.4)
    local shake = flinching and Vector(math.Rand(-3, 3), math.Rand(-3, 3), 0) or Vector(0, 0, 0)

    -- Nearly identical lush green foliage to Normal Plant!
    render.SetColorModulation(0.70, 0.94, 0.63)
    if IsValid(self.ExtraShrub) then
        local m = Matrix()
        local sc = 1.22 + (self:GetBellyFullness() or 0) * 0.14
        m:Scale(Vector(sc, sc, 1.18))
        self.ExtraShrub:EnableMatrix("RenderMultiply", m)
        for i = 0, 2 do
            local yaw = baseYaw + i * 120
            local off = Vector(math.cos(math.rad(yaw)) * 14, math.sin(math.rad(yaw)) * 14, 0)
            self.ExtraShrub:SetPos(pos + off + shake)
            self.ExtraShrub:SetAngles(Angle(sway, yaw, 0))
            self.ExtraShrub:DrawModel()
        end
    else
        self:DrawModel()
    end

    -- Burst hidden snapping toothy jaws upward ONLY during ambush snap!
    if ambushing then
        if not IsValid(self.JawModel) then
            self.JawModel = ClientsideModel("models/barnacle.mdl", RENDERGROUP_OPAQUE)
            if IsValid(self.JawModel) then
                self.JawModel:SetNoDraw(true)
                self.JawModel:SetModelScale(1.65, 0)
                for _, bName in ipairs(TONGUE_BONES) do
                    local b = self.JawModel:LookupBone(bName)
                    if b then self.JawModel:ManipulateBoneScale(b, Vector(0, 0, 0)) end
                end
            end
        end
        if IsValid(self.JawModel) then
            render.SetColorModulation(0.45, 0.80, 0.38)
            self.JawModel:SetPos(pos + Vector(0, 0, 12))
            self.JawModel:SetAngles(Angle(180, baseYaw, 0)) -- Gaping teeth bursting straight UP out of the leaves!
            self.JawModel:DrawModel()
        end
    end

    render.SetColorModulation(1, 1, 1)
end
