include("shared.lua")

local WhiteMat             = Material("models/debug/debugwhite")
local GlowMat              = Material("sprites/light_glow02_add")
local WHEEL_MODEL          = "models/props_silo/tire2.mdl"
local WHEEL_MODEL_FALLBACK = "models/props_vehicles/tire001b_truck.mdl"
util.PrecacheModel(WHEEL_MODEL)

surface.CreateFont("TBMG_TruckAdBig", {
    font      = "Trebuchet MS",
    size      = 58,
    weight    = 900,
    antialias = true,
})

surface.CreateFont("TBMG_TruckAdSub", {
    font      = "Trebuchet MS",
    size      = 28,
    weight    = 700,
    antialias = true,
})

local TBMG_TRUCK_ADS = {
    { bg = Color(18, 72, 138),  fg = Color(255, 240, 90),  sub = Color(220, 245, 255), title = "WE SELL POISONED WATER!",              line = "100% CERTIFIED BEST WATER IN THE WORLD! (Totally Legal!)" },
    { bg = Color(148, 22, 22),  fg = Color(255, 228, 75),  sub = Color(255, 235, 220), title = "FREE MONEY INSIDE THIS TRUCK!",        line = "Do NOT step in front of truck. Zero refunds. No money inside." },
    { bg = Color(185, 32, 24),  fg = Color(255, 235, 65),  sub = Color(255, 255, 255), title = "HOT DOGS — 50% OFF!!",                 line = "ORIGINALLY $100.00 -> NOW $20.99!! (DON'T CHECK OUR MATH)" },
    { bg = Color(34, 38, 48),   fg = Color(115, 230, 255), sub = Color(235, 240, 248), title = "INVISIBLE BRICKS — $499 EACH!",        line = "IF YOU CAN'T SEE THEM, THAT MEANS THEY'RE WORKING!" },
    { bg = Color(165, 92, 18),  fg = Color(255, 248, 175), sub = Color(255, 235, 200), title = "EAT MORE ASBESTOS CEREAL!",            line = "DOCTOR APPROVED*  (*Our doctor is a Headcrab)" },
    { bg = Color(22, 54, 112),  fg = Color(255, 255, 255), sub = Color(255, 210, 80),  title = "TBMG AIRLINES: ONLY 2 CRASHES A WEEK!", line = "Voted #1 Safest Airline in Main City (By Ourselves!)" },
    { bg = Color(28, 92, 46),   fg = Color(255, 235, 72),  sub = Color(235, 255, 235), title = "BUY 1 CAR, PAY FOR 3!!",               line = "0% WORKING BRAKES GUARANTEED — MAIN CITY MOTORS" },
    { bg = Color(98, 22, 118),  fg = Color(155, 255, 80),  sub = Color(245, 230, 255), title = "BATTERY ACID ENERGY DRINK!",           line = "100% ORGANIC LEAD & RADIOACTIVE FLAVOR — LEGAL IN MAIN CITY!" },
}

function ENT:Initialize()
    self.IsTBMGTruckPart = true
    self:SetRenderBounds(Vector(-212, -72, -12), Vector(176, 72, 168))
    self.CubeMdl      = nil
    self.TireMdl      = nil
    self.WheelSpinDeg = 0
end

function ENT:OnRemove()
    if IsValid(self.CubeMdl) then self.CubeMdl:Remove() end
    if IsValid(self.TireMdl) then self.TireMdl:Remove() end
end

local function EnsureModels(self)
    if not IsValid(self.CubeMdl) then
        self.CubeMdl = ClientsideModel("models/hunter/blocks/cube025x025x025.mdl", RENDERGROUP_OPAQUE)
        if IsValid(self.CubeMdl) then
            self.CubeMdl:SetNoDraw(true)
            self.CubeMdl:SetMaterial("models/debug/debugwhite")
        end
    end
    if not IsValid(self.TireMdl) then
        local useSilo = util.IsValidModel(WHEEL_MODEL)
        self.UsingSiloTire = useSilo
        self.TireMdl = ClientsideModel(useSilo and WHEEL_MODEL or WHEEL_MODEL_FALLBACK, RENDERGROUP_OPAQUE)
        if IsValid(self.TireMdl) then
            self.TireMdl:SetNoDraw(true)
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

function ENT:DrawTrailerTire(localPos, isRight, spinDeg)
    if not IsValid(self.TireMdl) then return end
    local m = Matrix()
    if self.UsingSiloTire ~= false then
        -- `models/props_silo/tire2.mdl` (R = 23.28, tread center Z = 7.88, outer hub faces +Z)
        -- On trailer: +X = forward, +Y = left, -Y = right, +Z = up
        local sxy, sz = 0.945, 0.86
        m:Scale(Vector(sxy, sxy, sz))
        self.TireMdl:EnableMatrix("RenderMultiply", m)

        local localAng = Angle(0, isRight and -spinDeg or spinDeg, 0)
        localAng:RotateAroundAxis(Vector(1, 0, 0), isRight and 90 or -90)
        local outAxis = localAng:Up()
        self.TireMdl:SetPos(self:LocalToWorld(localPos - outAxis * (7.88 * sz)))
        self.TireMdl:SetAngles(self:LocalToWorldAngles(localAng))
    else
        m:Scale(Vector(0.95, 0.92, 0.92))
        self.TireMdl:EnableMatrix("RenderMultiply", m)
        self.TireMdl:SetPos(self:LocalToWorld(localPos))
        self.TireMdl:SetAngles(self:LocalToWorldAngles(Angle(0, 90, spinDeg)))
    end
    render.SetColorModulation(1, 1, 1)
    self.TireMdl:DrawModel()
end

function ENT:Draw()
    EnsureModels(self)

    local dt   = FrameTime()
    local cab  = self:GetCabEnt()
    local spd  = IsValid(cab) and cab:GetCabSpeed() or 0
    local ang0 = Angle(0, 0, 0)

    self.WheelSpinDeg = ((self.WheelSpinDeg or 0) + (spd * dt / 22.0) * (180 / math.pi)) % 360

    local paint = (TBMG_TRUCK_PAINTS and TBMG_TRUCK_PAINTS[math.Clamp(self:GetPaintStyle(), 1, #TBMG_TRUCK_PAINTS)]) or { 0.70, 0.08, 0.08 }
    local sr, sg, sb = paint[1], paint[2], paint[3]

    -- 1. 4 Real Spinning Tandem Rear Trailer Wheel+Rim Assemblies (`models/props_silo/tire2.mdl`)
    render.MaterialOverride(nil)
    self:DrawTrailerTire(Vector(-118,  46, 22), false, self.WheelSpinDeg)
    self:DrawTrailerTire(Vector(-118, -46, 22), true,  self.WheelSpinDeg)
    self:DrawTrailerTire(Vector(-162,  46, 22), false, self.WheelSpinDeg)
    self:DrawTrailerTire(Vector(-162, -46, 22), true,  self.WheelSpinDeg)

    -- 2. Full-Length 53-Foot Style Freight Box Trailer
    render.MaterialOverride(WhiteMat)

    -- Main white aluminum freight box (`X: -195..+158`, `Y: -52..+52`, `Z: 52..152`)
    self:DrawBox(Vector(-18, 0, 102), ang0, Vector(29.8, 8.8, 8.4), 0.90, 0.91, 0.93)
    -- Clean metallic roof cap (walkable!)
    self:DrawBox(Vector(-18, 0, 152.5), ang0, Vector(30.0, 9.0, 0.35), 0.80, 0.82, 0.86)

    -- Bold matching fleet racing stripe along both sides of the freight box!
    self:DrawBox(Vector(-18,  52.6, 102), ang0, Vector(29.4, 0.14, 1.8), sr, sg, sb)
    self:DrawBox(Vector(-18, -52.6, 102), ang0, Vector(29.4, 0.14, 1.8), sr, sg, sb)
    self:DrawBox(Vector(-18,  52.6,  86), ang0, Vector(29.4, 0.14, 0.45), 0.18, 0.19, 0.22)
    self:DrawBox(Vector(-18, -52.6,  86), ang0, Vector(29.4, 0.14, 0.45), 0.18, 0.19, 0.22)

    -- Under-trailer steel chassis beam, tandem bogie frame, & retracted front landing gear legs
    self:DrawBox(Vector(-18, 0, 48), ang0, Vector(29.2, 6.2, 0.9), 0.14, 0.15, 0.18)
    self:DrawBox(Vector(-140, 0, 32), ang0, Vector( 6.8, 5.2, 1.6), 0.16, 0.17, 0.20)
    -- Retracted landing gear legs near nose
    self:DrawBox(Vector( 82,  34, 34), ang0, Vector(0.65, 0.65, 2.6), 0.16, 0.17, 0.20)
    self:DrawBox(Vector( 82, -34, 34), ang0, Vector(0.65, 0.65, 2.6), 0.16, 0.17, 0.20)
    -- Kingpin hitch plate under nose
    self:DrawBox(Vector(135, 0, 45), ang0, Vector(2.4, 2.4, 0.55), 0.14, 0.15, 0.18)

    -- Rear Swing Doors, Vertical Chrome Locking Bars, & DOT Steel Underride Bumper
    self:DrawBox(Vector(-195.5,  0, 102), ang0, Vector(0.25, 0.22, 8.2), 0.22, 0.23, 0.26) -- Center door seam
    self:DrawBox(Vector(-196.2,  16, 102), ang0, Vector(0.22, 0.22, 7.6), 0.78, 0.80, 0.84)
    self:DrawBox(Vector(-196.2, -16, 102), ang0, Vector(0.22, 0.22, 7.6), 0.78, 0.80, 0.84)
    self:DrawBox(Vector(-194,  0, 26), ang0, Vector(0.75, 8.2, 0.65), 0.86, 0.14, 0.14) -- Red/white DOT bumper bar
    self:DrawBox(Vector(-194,  34, 36), ang0, Vector(0.55, 0.55, 1.8), 0.16, 0.17, 0.20)
    self:DrawBox(Vector(-194, -34, 36), ang0, Vector(0.55, 0.55, 1.8), 0.16, 0.17, 0.20)

    -- Rubber rear mudflaps behind tandem wheels
    self:DrawBox(Vector(-188,  44, 22), ang0, Vector(0.18, 1.9, 2.2), 0.08, 0.08, 0.09)
    self:DrawBox(Vector(-188, -44, 22), ang0, Vector(0.18, 1.9, 2.2), 0.08, 0.08, 0.09)

    render.SetColorModulation(1, 1, 1)
    render.MaterialOverride(nil)
end

function ENT:DrawTranslucent()
    render.SetMaterial(GlowMat)

    -- Amber side clearance marker lights along bottom rail
    for _, mx in ipairs({ 138, 0, -168 }) do
        render.DrawSprite(self:LocalToWorld(Vector(mx,  53, 56)), 16, 16, Color(255, 175, 35, 200))
        render.DrawSprite(self:LocalToWorld(Vector(mx, -53, 56)), 16, 16, Color(255, 175, 35, 200))
    end

    -- Bright Red Rear Taillights & Upper Clearance Markers (+ synced Cab Turn Signals!)
    local cab = self:GetCabEnt()
    local sig = IsValid(cab) and cab:GetNWInt("TBMG_TurnSignal", 0) or 0
    local brk = IsValid(cab) and cab:GetNWBool("TBMG_Braking", false) or false
    local tSz = brk and 38 or 28
    render.DrawSprite(self:LocalToWorld(Vector(-196,  42, 52)), tSz, tSz, Color(255, 35, 30, brk and 250 or 225))
    render.DrawSprite(self:LocalToWorld(Vector(-196, -42, 52)), tSz, tSz, Color(255, 35, 30, brk and 250 or 225))
    if sig > 0 and (math.floor(CurTime() * 2.7) % 2 == 0) then
        local amb = Color(255, 168, 20, 245)
        if sig == 1 or sig == 3 then
            render.DrawSprite(self:LocalToWorld(Vector(-196,  49, 44)), 36, 36, amb)
        end
        if sig == 2 or sig == 3 then
            render.DrawSprite(self:LocalToWorld(Vector(-196, -49, 44)), 36, 36, amb)
        end
    end
    for _, ry in ipairs({ -42, -10, 0, 10, 42 }) do
        render.DrawSprite(self:LocalToWorld(Vector(-196, ry, 148)), 16, 16, Color(255, 35, 30, 215))
    end

    -- Unhinged Main City False-Advertisement Billboards on BOTH sides of the freight trailer!
    local ad = TBMG_TRUCK_ADS[math.Clamp(self:GetAdVariant(), 1, #TBMG_TRUCK_ADS)] or TBMG_TRUCK_ADS[1]
    for _, sideSign in ipairs({ 1, -1 }) do
        local bPos = self:LocalToWorld(Vector(-18, sideSign * 53.6, 106))
        local bAng = self:LocalToWorldAngles(Angle(0, (sideSign == 1) and 180 or 0, 90))
        cam.Start3D2D(bPos, bAng, 0.28)
            draw.RoundedBox(10, -540, -110, 1080, 220, ad.bg)
            surface.SetDrawColor(ad.fg)
            surface.DrawOutlinedRect(-532, -102, 1064, 204, 6)
            draw.SimpleText(ad.title, "TBMG_TruckAdBig", 0, -28, ad.fg, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            draw.SimpleText(ad.line,  "TBMG_TruckAdSub", 0,  46, ad.sub, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        cam.End3D2D()
    end
end
