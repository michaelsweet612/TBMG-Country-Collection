include("shared.lua")

local WhiteMat = Material("models/debug/debugwhite")

function ENT:Initialize()
    self.EyeSphere = nil
end

function ENT:OnRemove()
    if IsValid(self.EyeSphere) then self.EyeSphere:Remove() end
end

function ENT:Draw()
    self:DrawModel()

    -- Googly derpy eyes on the Dumb Headcrab so you can tell it's the goofy one!
    if not IsValid(self.EyeSphere) then
        self.EyeSphere = ClientsideModel("models/hunter/misc/sphere025x025.mdl", RENDERGROUP_OPAQUE)
        if IsValid(self.EyeSphere) then
            self.EyeSphere:SetNoDraw(true)
            self.EyeSphere:SetMaterial("models/debug/debugwhite")
        end
    end
    if not IsValid(self.EyeSphere) then return end

    local pos, ang = self:GetPos(), self:GetAngles()
    local now = CurTime()
    local wobble = math.sin(now * (self:GetIsAirborneFail() and 24 or 5)) * 0.8

    render.MaterialOverride(WhiteMat)
    for _, side in ipairs({ 1, -1 }) do
        local ePos = LocalToWorld(Vector(10.2, side * 3.8, 9.6), Angle(0, 0, 0), pos, ang)
        self.EyeSphere:SetPos(ePos)
        self.EyeSphere:SetAngles(ang)
        local m = Matrix()
        m:Scale(Vector(0.26, 0.26, 0.26))
        self.EyeSphere:EnableMatrix("RenderMultiply", m)
        render.SetColorModulation(1, 1, 1)
        self.EyeSphere:DrawModel()

        -- Crossed goofy pupils!
        local pPos = LocalToWorld(Vector(11.6, side * (3.1 - wobble * 0.4), 9.6 + side * wobble * 0.4), Angle(0, 0, 0), pos, ang)
        self.EyeSphere:SetPos(pPos)
        local pm = Matrix()
        pm:Scale(Vector(0.11, 0.11, 0.11))
        self.EyeSphere:EnableMatrix("RenderMultiply", pm)
        render.SetColorModulation(0.05, 0.05, 0.06)
        self.EyeSphere:DrawModel()
    end
    render.SetColorModulation(1, 1, 1)
    render.MaterialOverride(nil)
end
