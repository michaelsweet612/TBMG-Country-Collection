include("shared.lua")

local WhiteMat = Material("models/debug/debugwhite")

surface.CreateFont("TBMG_HotdogSignBig", {
    font      = "Trebuchet MS",
    size      = 34,
    weight    = 900,
    antialias = true,
})

surface.CreateFont("TBMG_HotdogSignSub", {
    font      = "Trebuchet MS",
    size      = 22,
    weight    = 800,
    antialias = true,
})

surface.CreateFont("TBMG_HotdogSignTiny", {
    font      = "Trebuchet MS",
    size      = 16,
    weight    = 700,
    antialias = true,
})

function ENT:Initialize()
    self:SetRenderBounds(Vector(-72, -60, -8), Vector(72, 60, 165))
    self.CubeMdl   = nil
    self.HotdogMdl = nil
end

function ENT:OnRemove()
    if IsValid(self.CubeMdl)   then self.CubeMdl:Remove()   end
    if IsValid(self.HotdogMdl) then self.HotdogMdl:Remove() end
end

local function EnsureModels(self)
    if not IsValid(self.CubeMdl) then
        self.CubeMdl = ClientsideModel("models/hunter/blocks/cube025x025x025.mdl", RENDERGROUP_OPAQUE)
        if IsValid(self.CubeMdl) then
            self.CubeMdl:SetNoDraw(true)
            self.CubeMdl:SetMaterial("models/debug/debugwhite")
        end
    end
    if not IsValid(self.HotdogMdl) then
        self.HotdogMdl = ClientsideModel("models/food/hotdog.mdl", RENDERGROUP_OPAQUE)
        if IsValid(self.HotdogMdl) then
            self.HotdogMdl:SetNoDraw(true)
        end
    end
end

function ENT:DrawBox(localPos, localAng, scaleVec, r, g, b)
    if not IsValid(self.CubeMdl) then return end
    local m = Matrix()
    m:Scale(scaleVec)
    self.CubeMdl:SetPos(self:LocalToWorld(localPos))
    self.CubeMdl:SetAngles(self:LocalToWorldAngles(localAng))
    self.CubeMdl:EnableMatrix("RenderMultiply", m)
    render.SetColorModulation(r, g, b)
    self.CubeMdl:DrawModel()
end

function ENT:Draw()
    EnsureModels(self)
    local now  = CurTime()
    local ang0 = Angle(0, 0, 0)

    -- 1. Stainless-Steel & Red/Yellow Striped Street Hot Dog Cart
    render.MaterialOverride(WhiteMat)
    -- Main lower cart body + steel serving counter
    self:DrawBox(Vector(0, 0, 26), ang0, Vector(6.8, 4.0, 2.8), 0.84, 0.14, 0.12)  -- Bright carnival red body
    self:DrawBox(Vector(0, 0, 26), ang0, Vector(7.0, 4.1, 0.75), 0.98, 0.80, 0.14) -- Mustard yellow stripe
    self:DrawBox(Vector(0, 0, 44), ang0, Vector(7.4, 4.5, 0.35), 0.82, 0.85, 0.88) -- Stainless steel counter top
    -- Grill pan & sneeze guard
    self:DrawBox(Vector(-10, 0, 47), ang0, Vector(3.2, 2.4, 0.25), 0.20, 0.21, 0.24)
    -- Ketchup & Mustard bottles on counter!
    self:DrawBox(Vector(22, 10, 50), ang0, Vector(0.32, 0.32, 0.95), 0.88, 0.10, 0.10) -- Ketchup
    self:DrawBox(Vector(28, 10, 50), ang0, Vector(0.32, 0.32, 0.95), 0.98, 0.82, 0.10) -- Mustard
    -- Push-handle bar & 4 cart wheels
    self:DrawBox(Vector(-44, 0, 44), ang0, Vector(0.25, 3.6, 0.25), 0.76, 0.78, 0.82)
    for _, wx in ipairs({ -28, 28 }) do
        for _, wy in ipairs({ -20, 20 }) do
            self:DrawBox(Vector(wx, wy, 7), ang0, Vector(1.15, 0.35, 1.15), 0.12, 0.12, 0.14)
        end
    end

    -- 4 Chrome Canopy Poles + Red/Yellow Striped Street Umbrella Roof
    for _, px in ipairs({ -38, 38 }) do
        for _, py in ipairs({ -22, 22 }) do
            self:DrawBox(Vector(px, py, 74), ang0, Vector(0.22, 0.22, 5.2), 0.80, 0.82, 0.86)
        end
    end
    for i = 0, 6 do
        local sx = -36 + i * 12
        local isRed = (i % 2 == 0)
        self:DrawBox(Vector(sx, 0, 105), ang0, Vector(1.05, 5.0, 0.45), isRed and 0.88 or 0.98, isRed and 0.14 or 0.82, isRed and 0.12 or 0.14)
    end
    -- Pedestal post for the giant roof hot dog
    self:DrawBox(Vector(0, 0, 114), ang0, Vector(0.45, 0.45, 1.4), 0.78, 0.80, 0.84)

    -- 2. GIANT Rotating `models/food/hotdog.mdl` on top of the cart roof so everyone spots the hot dog cart!
    render.MaterialOverride(nil)
    if IsValid(self.HotdogMdl) then
        local hm = Matrix()
        hm:Scale(Vector(4.8, 4.8, 4.8))
        self.HotdogMdl:EnableMatrix("RenderMultiply", hm)
        self.HotdogMdl:SetPos(self:LocalToWorld(Vector(0, 0, 128 + math.sin(now * 2.2) * 2.0)))
        self.HotdogMdl:SetAngles(self:LocalToWorldAngles(Angle(0, (now * 38) % 360, 0)))
        render.SetColorModulation(1, 1, 1)
        self.HotdogMdl:DrawModel()
    end

    render.SetColorModulation(1, 1, 1)
end

function ENT:DrawTranslucent()
    local vendorUp = self:GetVendorAvailable()

    -- Front signboard facing customers (+Y outward -> Angle(0, 180, 90))!
    local signPos = self:LocalToWorld(Vector(0, 27.4, 26))
    local signAng = self:LocalToWorldAngles(Angle(0, 180, 90))
    cam.Start3D2D(signPos, signAng, 0.14)
        if vendorUp then
            draw.RoundedBox(8, -260, -82, 520, 164, Color(24, 16, 14, 240))
            surface.SetDrawColor(255, 210, 45, 255)
            surface.DrawOutlinedRect(-254, -76, 508, 152, 4)
            draw.SimpleText("HOT DOGS — 50% OFF!!", "TBMG_HotdogSignBig", 0, -44, Color(255, 225, 55), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            draw.SimpleText("WAS $100.00  ->  NOW $20.99!!", "TBMG_HotdogSignSub", 0, 4, Color(255, 95, 75), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            draw.SimpleText("(Press [E] to Order  |  100% Real Math!)", "TBMG_HotdogSignTiny", 0, 46, Color(235, 242, 250), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        else
            draw.RoundedBox(8, -260, -82, 520, 164, Color(34, 14, 14, 245))
            surface.SetDrawColor(255, 95, 65, 255)
            surface.DrawOutlinedRect(-254, -76, 508, 152, 4)
            draw.SimpleText("NO VENDOR AVAILABLE", "TBMG_HotdogSignBig", 0, -44, Color(255, 110, 85), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            draw.SimpleText("WALK BEHIND COUNTER -> FREE!", "TBMG_HotdogSignSub", 0, 4, Color(120, 255, 155), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            draw.SimpleText("Press [E] behind grill to make your own Hot Dog!", "TBMG_HotdogSignTiny", 0, 46, Color(245, 242, 225), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
    cam.End3D2D()

    -- Upper canopy front banner so it's readable from down the street too!
    local topPos = self:LocalToWorld(Vector(0, 31.4, 105))
    cam.Start3D2D(topPos, signAng, 0.14)
        if vendorUp then
            draw.RoundedBox(6, -240, -28, 480, 56, Color(165, 22, 18, 245))
            draw.SimpleText("50% OFF! $100 -> $20.99 HOT DOGS!", "TBMG_HotdogSignSub", 0, 0, Color(255, 232, 65), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        else
            draw.RoundedBox(6, -240, -28, 480, 56, Color(24, 92, 42, 245))
            draw.SimpleText("UNMANNED — FREE SELF-SERVE BEHIND COUNTER!", "TBMG_HotdogSignTiny", 0, 0, Color(175, 255, 185), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
    cam.End3D2D()

    -- Rear behind-the-counter Self-Serve Grill prompt (faces -Y outward -> Angle(0, 0, 90))!
    if not vendorUp then
        local backPos = self:LocalToWorld(Vector(0, -27.4, 30))
        local backAng = self:LocalToWorldAngles(Angle(0, 0, 90))
        cam.Start3D2D(backPos, backAng, 0.13)
            draw.RoundedBox(8, -245, -56, 490, 112, Color(16, 42, 24, 242))
            surface.SetDrawColor(105, 255, 145, 255)
            surface.DrawOutlinedRect(-239, -50, 478, 100, 4)
            draw.SimpleText("SELF-SERVE HOT DOG GRILL", "TBMG_HotdogSignSub", 0, -20, Color(135, 255, 165), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            draw.SimpleText("Press [E] to make a FREE Hot Dog!", "TBMG_HotdogSignTiny", 0, 22, Color(255, 245, 185), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        cam.End3D2D()
    end
end
