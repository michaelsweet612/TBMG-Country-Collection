include("shared.lua")

local MAT_MISSING = Material("debug/debugempty")

function ENT:Initialize()
    self.NextGlitch = CurTime() + math.Rand(1.5, 4.5)
    self.GlitchUntil = 0
    self.GlitchOffset = Vector(0, 0, 0)
end

function ENT:Draw()
    local now = CurTime()
    if now >= (self.NextGlitch or 0) then
        self.NextGlitch = now + math.Rand(1.8, 5.2)
        self.GlitchUntil = now + 0.07
        self.GlitchOffset = Vector(math.Rand(-2.2, 2.2), math.Rand(-2.2, 2.2), math.Rand(-0.8, 0.8))
    end

    render.MaterialOverride(MAT_MISSING)

    if now < (self.GlitchUntil or 0) then
        local origPos = self:GetPos()
        self:SetRenderOrigin(origPos + self.GlitchOffset)
        self:DrawModel()
        self:SetRenderOrigin(nil)
    else
        self:DrawModel()
    end

    render.MaterialOverride(nil)
end
