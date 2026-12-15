include("shared.lua")

-- The label is painted on the grenade's own texture (tools/weapons/grenade50.py).
-- The little light on top blinks pink, faster and faster as the fuse runs down.
local glow = Material("sprites/redglow1")
local PINK = Color(255, 70, 200)

function ENT:Draw()
    self:DrawModel()
    local at = self:GetNWFloat("FuseAt", 0)
    local left = at - CurTime()
    local period = math.Clamp(left * 0.35, 0.12, 0.5)            -- slow beeps at first, then frantic
    local on = (CurTime() % period) < period * 0.5
    if left <= 0 then on = true end
    if not on then return end
    local mini = self:GetNWBool("Mini", false)
    local size = mini and 5 or 9
    render.SetMaterial(glow)
    render.DrawSprite(self:GetPos() + self:GetUp() * (mini and 3 or 4.6), size, size, PINK)
    render.DrawSprite(self:GetPos() + self:GetUp() * (mini and 3 or 4.6), size * 0.5, size * 0.5, Color(255, 200, 240))
end
