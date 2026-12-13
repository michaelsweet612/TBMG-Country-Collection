ENT.Type      = "anim"
ENT.Base      = "base_anim"
ENT.PrintName = "DOT Worker (clean-up)"
ENT.Spawnable = false
ENT.AutomaticFrameAdvance = true

function ENT:SetupDataTables()
    self:NetworkVar("Bool", 0, "Walking")
    self:NetworkVar("Bool", 1, "Carrying")     -- both arms out in front
    self:NetworkVar("Int", 0, "Cones")         -- how many are stacked in his arms
end
