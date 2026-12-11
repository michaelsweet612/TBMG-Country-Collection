include("shared.lua")

local GlowMat = Material("sprites/light_glow02_add")

function ENT:Draw()
    self:DrawModel()

    local armed = self:GetArmed()
    local ledPos = self:LocalToWorld(Vector(0, 0, 2.2))

    if armed then
        local left = math.max(0, self:GetDetonateTime() - CurTime())
        local rate = math.Clamp(16 - left * 2.4, 4, 18)
        local blink = (math.sin(CurTime() * rate * math.pi) > 0)
        if blink then
            render.SetMaterial(GlowMat)
            render.DrawSprite(ledPos, 18, 18, Color(255, 35, 35, 255))
        end
    else
        render.SetMaterial(GlowMat)
        render.DrawSprite(ledPos, 10, 10, Color(65, 255, 110, 200))
    end

    local ply = LocalPlayer()
    if not IsValid(ply) or ply:GetPos():DistToSqr(self:GetPos()) > (260 * 260) then return end

    local ang = (ply:EyePos() - self:GetPos()):Angle()
    ang:RotateAroundAxis(ang:Forward(), 90)
    ang:RotateAroundAxis(ang:Right(), -90)

    cam.Start3D2D(self:GetPos() + Vector(0, 0, 10), Angle(0, ang.y, 90), 0.10)
        if armed then
            local left = math.max(0, self:GetDetonateTime() - CurTime())
            draw.RoundedBox(6, -78, -22, 156, 40, Color(160, 18, 18, 225))
            draw.SimpleText(string.format("C4 ARMED: %.1fs", left), "DermaDefaultBold", 0, -2, Color(255, 245, 120), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        else
            draw.RoundedBox(6, -72, -20, 144, 34, Color(18, 24, 32, 210))
            draw.SimpleText("C4  [E] ARM", "DermaDefaultBold", 0, -3, Color(120, 255, 155), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
    cam.End3D2D()
end
