include("shared.lua")

-- a regular grenade with a very silly label on it
local font = "TBMG_Grenade50_Label"
surface.CreateFont(font, { font = "Arial", size = 64, weight = 900, antialias = true })

local function Lines(list, x, y, color, step)
    for _, l in ipairs(list) do
        draw.SimpleText(l, font, x, y, color, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        y = y + step
    end
end

function ENT:Draw()
    self:DrawModel()
    if self:GetNWBool("Mini", false) then return end
    if EyePos():DistToSqr(self:GetPos()) > 400 * 400 then return end
    local pos, ang = self:GetPos(), self:GetAngles()
    for side = 1, 2 do
        local a = Angle(ang.p, ang.y, ang.r)
        local sign = side == 1 and 1 or -1
        a:RotateAroundAxis(a:Forward(), 90)
        if side == 2 then a:RotateAroundAxis(a:Right(), 180) end
        cam.Start3D2D(pos + self:GetRight() * (2.2 * sign) + self:GetUp() * 0.2, a, 0.012)
            if side == 1 then
                draw.SimpleText("TBMG COMPANY PRODUCT", font, 0, -60, Color(255, 255, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                draw.SimpleText("$50 GRENADE", font, 0, -10, Color(255, 60, 40), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                draw.SimpleText("THROW AND THEN RUN", font, 0, 45, Color(255, 40, 30), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            else
                Lines(self.LabelBack, 0, -110, Color(240, 240, 240), 32)
            end
        cam.End3D2D()
    end
end
