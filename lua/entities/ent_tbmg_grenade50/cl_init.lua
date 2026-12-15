include("shared.lua")

-- The label is painted on the grenade's own texture (tools/weapons/grenade50.py), so there is nothing to draw here.
function ENT:Draw()
    self:DrawModel()
end
