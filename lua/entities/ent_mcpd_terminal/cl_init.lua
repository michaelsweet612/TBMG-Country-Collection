--[[===========================================================================
    MCPD Command Terminal — Custom 3D Procedural Dispatch Console & Live 3D2D
    ---------------------------------------------------------------------------
    Renders a heavy armored MCPD Dispatch Computer Console with:
      • Navy/gunmetal tactical chassis + brushed steel trim
      • Sloped backlit control keyboard deck + status indicator LEDs
      • Overhead flashing beacon bar (Police Blue in normal mode, pulsing
        Crimson during Civil War / Judgment Waiver!)
      • Live 3D2D Tactical Status Screen with MCPD badge & live telemetry
===========================================================================--]]

include("shared.lua")

local WhiteMat    = Material("models/debug/debugwhite")
local GlowMat     = Material("sprites/light_glow02_add")
local MatBadge    = Material("tbmg/mcpd_badge.png", "smooth mips")

local BoxMesh     = nil

surface.CreateFont("MCPD_Term3D_Head", { font = "Roboto", size = 24, weight = 900, antialias = true })
surface.CreateFont("MCPD_Term3D_Sub",  { font = "Roboto", size = 16, weight = 700, antialias = true })
surface.CreateFont("MCPD_Term3D_Stat", { font = "Roboto", size = 18, weight = 800, antialias = true })
surface.CreateFont("MCPD_Term3D_Hint", { font = "Roboto", size = 14, weight = 800, antialias = true })

local function EnsureBoxMesh()
    if IsValid(BoxMesh) then return BoxMesh end
    BoxMesh = ClientsideModel("models/hunter/blocks/cube025x025x025.mdl", RENDERGROUP_OPAQUE)
    if IsValid(BoxMesh) then BoxMesh:SetNoDraw(true) end
    return BoxMesh
end

function ENT:DrawBox(localPos, localAng, scaleVec, r, g, b)
    local mdl = EnsureBoxMesh()
    if not IsValid(mdl) then return end
    mdl:SetPos(self:LocalToWorld(localPos))
    mdl:SetAngles(self:LocalToWorldAngles(localAng))
    local m = Matrix()
    m:Scale(scaleVec)
    mdl:EnableMatrix("RenderMultiply", m)
    render.SetColorModulation(r, g, b)
    mdl:DrawModel()
end

function ENT:Draw()
    local ang0 = Angle(0, 0, 0)
    local isCW = GetGlobalBool("MCPD_CivilWarActive", false) or self:GetCivilWarActive()
    local now  = CurTime()
    local pulse = 0.5 + 0.5 * math.sin(now * (isCW and 9.0 or 3.2))

    render.MaterialOverride(WhiteMat)

    -- 1. Heavy Armored Floor Pedestal & Lower Server Tower (+X = Front Face)
    self:DrawBox(Vector( 0, 0,  2.5), ang0, Vector(2.70, 3.85, 0.44), 0.08, 0.10, 0.14)
    self:DrawBox(Vector(-2, 0, 21.0), ang0, Vector(2.15, 3.30, 3.15), 0.10, 0.13, 0.19)
    -- Front armored cooling louvers + MCPD blue/crimson accent stripes
    for i = 0, 3 do
        self:DrawBox(Vector(10.8, 0, 9.5 + i * 3.6), ang0, Vector(0.14, 2.20, 0.16), 0.05, 0.07, 0.10)
    end
    local ar = isCW and (0.78 + 0.20 * pulse) or 0.10
    local ag = isCW and 0.10 or (0.42 + 0.18 * pulse)
    local ab = isCW and 0.12 or (0.92 + 0.08 * pulse)
    self:DrawBox(Vector(10.6, -19.0, 36.0), ang0, Vector(0.28, 0.22, 5.10), ar, ag, ab)
    self:DrawBox(Vector(10.6,  19.0, 36.0), ang0, Vector(0.28, 0.22, 5.10), ar, ag, ab)

    -- 2. Sloped Tactical Keyboard & Command Switch Deck
    self:DrawBox(Vector( 9.5,  0.0, 37.5), Angle(20, 0, 0), Vector(1.55, 3.55, 0.42), 0.16, 0.20, 0.26)
    self:DrawBox(Vector(12.2, -3.5, 39.2), Angle(20, 0, 0), Vector(0.68, 1.85, 0.12), 0.06, 0.08, 0.11) -- Backlit keyboard plate
    self:DrawBox(Vector(13.0,  11.5, 39.6), Angle(20, 0, 0), Vector(0.32, 0.44, 0.18), 0.85, 0.14, 0.14) -- Red Judgment Waiver Big Button
    self:DrawBox(Vector( 9.8,  11.5, 38.4), Angle(20, 0, 0), Vector(0.28, 0.44, 0.14), 0.14, 0.65, 0.95) -- Blue Dispatch Button
    self:DrawBox(Vector(13.2, -16.0, 39.6), Angle(20, 0, 0), Vector(0.28, 0.36, 0.14), 0.12, 0.82, 0.38) -- Green Clear Button

    -- 3. Upper Armored Monitor Hood & Wide Tactical Display Frame
    self:DrawBox(Vector(-3.0,  0.0, 54.0), ang0, Vector(1.95, 3.60, 2.55), 0.11, 0.14, 0.20)
    self:DrawBox(Vector( 8.6,  0.0, 54.0), Angle(-8, 0, 0), Vector(0.36, 3.45, 2.30), 0.24, 0.28, 0.34) -- Brushed bezel
    self:DrawBox(Vector(10.0,  0.0, 54.0), Angle(-8, 0, 0), Vector(0.14, 3.05, 1.92), 0.04, 0.07, 0.12) -- Screen backing
    self:DrawBox(Vector(11.4,  0.0, 67.2), Angle( 6, 0, 0), Vector(0.75, 3.55, 0.18), 0.09, 0.12, 0.17) -- Glare visor

    -- 4. Overhead Police Beacon Lightbar (Flashes Red/Blue normally, Solid Crimson Pulse in Civil War!)
    self:DrawBox(Vector( 1.0,  0.0, 70.0), ang0, Vector(0.75, 3.20, 0.36), 0.08, 0.10, 0.14)
    local flashAlt = (math.floor(now * (isCW and 8 or 4)) % 2 == 0)
    if isCW then
        self:DrawBox(Vector(1.8, -10.5, 71.8), ang0, Vector(0.42, 0.95, 0.32), 0.98, 0.12, 0.12)
        self:DrawBox(Vector(1.8,  10.5, 71.8), ang0, Vector(0.42, 0.95, 0.32), 0.98, 0.12, 0.12)
    else
        self:DrawBox(Vector(1.8, -10.5, 71.8), ang0, Vector(0.42, 0.95, 0.32), flashAlt and 0.95 or 0.15, 0.15, flashAlt and 0.18 or 0.95)
        self:DrawBox(Vector(1.8,  10.5, 71.8), ang0, Vector(0.42, 0.95, 0.32), flashAlt and 0.15 or 0.95, 0.15, flashAlt and 0.95 or 0.18)
    end
    self:DrawBox(Vector(1.8, 0.0, 71.8), ang0, Vector(0.42, 0.60, 0.30), 0.86, 0.90, 0.96)

    render.SetColorModulation(1, 1, 1)
    render.MaterialOverride(nil)
end

function ENT:DrawTranslucent()
    local isCW   = GetGlobalBool("MCPD_CivilWarActive", false) or self:GetCivilWarActive()
    local wanted = GetGlobalInt("MCPD_CivilWarWantedCount", self:GetWantedCount())
    local police = GetGlobalInt("MCPD_ActiveCount", self:GetPoliceCount())
    local now    = CurTime()
    local pulse  = 0.55 + 0.45 * math.sin(now * (isCW and 8.5 or 3.5))

    -- Overhead Beacon Glow Sprites
    render.SetMaterial(GlowMat)
    if isCW then
        local c = Color(255, 45, 45, math.floor(220 * pulse))
        render.DrawSprite(self:LocalToWorld(Vector(3.5, -10.5, 72.5)), 24, 24, c)
        render.DrawSprite(self:LocalToWorld(Vector(3.5,  10.5, 72.5)), 24, 24, c)
    else
        local flashAlt = (math.floor(now * 4) % 2 == 0)
        render.DrawSprite(self:LocalToWorld(Vector(3.5, -10.5, 72.5)), 18, 18, flashAlt and Color(255, 48, 48, 195) or Color(45, 130, 255, 195))
        render.DrawSprite(self:LocalToWorld(Vector(3.5,  10.5, 72.5)), 18, 18, flashAlt and Color(45, 130, 255, 195) or Color(255, 48, 48, 195))
    end

    -- Live Front Tactical Monitor 3D2D
    local scrPos = self:LocalToWorld(Vector(11.1, 0, 54.0))
    local scrAng = self:LocalToWorldAngles(Angle(0, 90, 82))

    cam.Start3D2D(scrPos, scrAng, 0.085)
        local bgCol   = isCW and Color(34, 8, 10, 250) or Color(8, 18, 34, 250)
        local borderC = isCW and Color(255, 55, 55, math.floor(180 + 75 * pulse)) or Color(55, 165, 255, 235)
        draw.RoundedBox(6, -210, -130, 420, 260, bgCol)
        surface.SetDrawColor(borderC.r, borderC.g, borderC.b, borderC.a)
        surface.DrawOutlinedRect(-210, -130, 420, 260, 3)

        -- Header bar
        draw.RoundedBox(4, -200, -120, 400, 42, isCW and Color(155, 18, 22, 240) or Color(18, 56, 118, 240))
        if MatBadge and not MatBadge:IsError() then
            surface.SetDrawColor(255, 255, 255, 255)
            surface.SetMaterial(MatBadge)
            surface.DrawTexturedRect(-194, -116, 34, 34)
        end
        draw.SimpleText("MCPD COMMAND TERMINAL", "MCPD_Term3D_Head", 12, -99, Color(245, 250, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

        if isCW then
            draw.RoundedBox(4, -194, -66, 388, 62, Color(195, 22, 26, math.floor(165 + 80 * pulse)))
            draw.SimpleText("CIVIL WAR HAS STARTED", "MCPD_Term3D_Head", 0, -48, Color(255, 245, 175), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            draw.SimpleText("JUDGMENT WAIVER NOW IN EFFECT", "MCPD_Term3D_Sub", 0, -21, Color(255, 255, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        else
            draw.RoundedBox(4, -194, -66, 388, 52, Color(14, 34, 62, 230))
            draw.SimpleText("STATUS: NORMAL DISPATCH", "MCPD_Term3D_Stat", 0, -48, Color(90, 225, 145), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            draw.SimpleText("FREE WARRANTS  •  ENTITY SEARCH  •  JUDGMENT WAIVER", "MCPD_Term3D_Hint", 0, -26, Color(170, 212, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end

        -- Live Telemetry Boxes
        draw.RoundedBox(4, -194, 8, 188, 56, Color(16, 26, 42, 235))
        draw.SimpleText("WANTED SUSPECTS", "MCPD_Term3D_Hint", -100, 24, Color(185, 200, 220), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        draw.SimpleText(tostring(wanted) .. (isCW and " (4★ LOCKED)" or " / 15 AUTO"), "MCPD_Term3D_Stat", -100, 46, wanted > 0 and Color(255, 195, 65) or Color(115, 225, 155), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

        draw.RoundedBox(4, 6, 8, 188, 56, Color(16, 26, 42, 235))
        draw.SimpleText("ACTIVE MCPD UNITS", "MCPD_Term3D_Hint", 100, 24, Color(185, 200, 220), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        draw.SimpleText(tostring(police) .. " ON DUTY", "MCPD_Term3D_Stat", 100, 46, Color(105, 195, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

        -- Bottom Admin Prompt Bar
        draw.RoundedBox(4, -194, 78, 388, 38, Color(20, 32, 52, 245))
        draw.SimpleText("ADMIN RESTRICTED  •  PRESS [E] TO ACCESS TERMINAL", "MCPD_Term3D_Hint", 0, 97, Color(255, 220, 95), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    cam.End3D2D()
end
