include("shared.lua")

-- ============================================================================
-- MCPD POLICE SEMI TRUCK — CLIENT RENDERER (EXACT IMAGE 4 LIVERY!)
--   • Gloss White Peterbilt-style Aero Sleeper Tractor Cab
--   • Black vertical-slat grille + Heavy Matte-Black Steel Front Bullbar
--   • 6 Matte-Black `models/props_silo/tire2.mdl` wheels (2 steerable + 4 tandem)
--   • Blue / White / Red Roof LED Lightbar + Mirror Spotlights + Whip Antennas
--   • Chrome Side Diesel Tanks + Aluminum Battery-Box Step (`MCPD`)
--   • NYPD Royal Blue & Gold Side Stripes + Official MCPD Shield Patch on doors +
--     Giant `MCPD` & `CONTAIN / PROSECUTION / RESISTING` on tall white sleeper +
--     `POLICE` on hood + `TBMG` on hood cowl!
-- ============================================================================

local WhiteMat             = Material("models/debug/debugwhite")
local GlowMat              = Material("sprites/light_glow02_add")
local MCPDBadgeMat         = Material("tbmg/mcpd_badge.png", "smooth")
local WHEEL_MODEL          = "models/props_silo/tire2.mdl"
local WHEEL_MODEL_FALLBACK = "models/props_vehicles/tire001b_truck.mdl"
util.PrecacheModel(WHEEL_MODEL)

surface.CreateFont("TBMG_SemiMCPD_Huge", {
    font      = "Arial Black",
    size      = 106,
    weight    = 900,
    antialias = true,
})

surface.CreateFont("TBMG_SemiMCPD_Motto", {
    font      = "Trebuchet MS",
    size      = 34,
    weight    = 900,
    antialias = true,
})

surface.CreateFont("TBMG_SemiMCPD_Hood", {
    font      = "Arial Black",
    size      = 48,
    weight    = 900,
    antialias = true,
})

surface.CreateFont("TBMG_SemiMCPD_Tag", {
    font      = "Arial Black",
    size      = 36,
    weight    = 900,
    antialias = true,
})

local COL_NYPD_BLUE = Color(14, 82, 198, 255)

function ENT:Initialize()
    self.IsTBMGTruckPart = true
    self:SetRenderBounds(Vector(-140, -76, -12), Vector(176, 76, 184))
    self.CubeMdl      = nil
    self.TireMdl      = nil
    self.DriverMdl    = nil
    self.WheelMdl     = nil
    self.WheelSpinDeg = 0
    self.ClientSteer  = 0
end

function ENT:OnRemove()
    if IsValid(self.CubeMdl)   then self.CubeMdl:Remove()   end
    if IsValid(self.TireMdl)   then self.TireMdl:Remove()   end
    if IsValid(self.DriverMdl) then self.DriverMdl:Remove() end
    if IsValid(self.WheelMdl)  then self.WheelMdl:Remove()  end
end

local function EnsureClientsideModels(self)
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
    if not IsValid(self.DriverMdl) then
        self.DriverMdl = ClientsideModel("models/player/police.mdl", RENDERGROUP_OPAQUE)
        if IsValid(self.DriverMdl) then
            self.DriverMdl:SetNoDraw(true)
            local seq = self.DriverMdl:LookupSequence("drive_jeep")
            if seq < 0 then seq = self.DriverMdl:LookupSequence("drive_airboat") end
            if seq >= 0 then
                self.DriverMdl:ResetSequence(seq)
                self.DriverMdl:SetCycle(0.5)
            end
        end
    end
    if not IsValid(self.WheelMdl) then
        self.WheelMdl = ClientsideModel("models/props_vehicles/carparts_wheel01a.mdl", RENDERGROUP_OPAQUE)
        if IsValid(self.WheelMdl) then
            self.WheelMdl:SetNoDraw(true)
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

function ENT:DrawPoliceTruckTire(localPos, isRight, steerYawDeg, spinDeg)
    if not IsValid(self.TireMdl) then return end
    local m = Matrix()
    if self.UsingSiloTire ~= false then
        local sxy, sz = 0.945, 0.86
        m:Scale(Vector(sxy, sxy, sz))
        self.TireMdl:EnableMatrix("RenderMultiply", m)

        local localAng = Angle(0, isRight and -spinDeg or spinDeg, 0)
        localAng:RotateAroundAxis(Vector(1, 0, 0), isRight and 90 or -90)
        if steerYawDeg ~= 0 then
            localAng:RotateAroundAxis(Vector(0, 0, 1), steerYawDeg)
        end
        local outAxis = localAng:Up()
        self.TireMdl:SetPos(self:LocalToWorld(localPos - outAxis * (7.88 * sz)))
        self.TireMdl:SetAngles(self:LocalToWorldAngles(localAng))
    else
        m:Scale(Vector(0.95, 0.92, 0.92))
        self.TireMdl:EnableMatrix("RenderMultiply", m)
        self.TireMdl:SetPos(self:LocalToWorld(localPos))
        self.TireMdl:SetAngles(self:LocalToWorldAngles(Angle(0, 90 + steerYawDeg, spinDeg)))
    end
    -- Matte-black MCPD heavy truck wheels!
    render.SetColorModulation(0.14, 0.14, 0.16)
    self.TireMdl:DrawModel()
    render.SetColorModulation(1, 1, 1)
end

function ENT:Think()
    local now = CurTime()
    if self:GetDriverPresent() or self:GetNWBool("TBMG_PlayerDriven", false) then
        local hlight = DynamicLight(self:EntIndex() + 8600)
        if hlight then
            hlight.pos        = self:LocalToWorld(Vector(172, 0, 44))
            hlight.r          = 255
            hlight.g          = 248
            hlight.b          = 225
            hlight.brightness = 2.0
            hlight.Decay      = 1000
            hlight.Size       = 320
            hlight.DieTime    = now + 0.12
        end
    end

    if not self:GetSirenActive() then return end
    local flashRight = (math.floor(now * 8.5) % 2 == 0)
    local dlight = DynamicLight(self:EntIndex() + 7600)
    if dlight then
        dlight.pos        = self:LocalToWorld(Vector(42, flashRight and -22 or 22, 138))
        dlight.r          = flashRight and 255 or 30
        dlight.g          = 30
        dlight.b          = flashRight and 35 or 255
        dlight.brightness = 4.0
        dlight.Decay      = 1000
        dlight.Size       = 460
        dlight.DieTime    = now + 0.12
    end
end

function ENT:Draw()
    EnsureClientsideModels(self)

    local dt   = FrameTime()
    local spd  = self:GetCabSpeed()
    local now  = CurTime()
    local ang0 = Angle(0, 0, 0)
    local sirenOn = self:GetSirenActive()
    local flashRight = (math.floor(now * 8.5) % 2 == 0)

    self.ClientSteer  = Lerp(math.min(1, dt * 8), self.ClientSteer or 0, self:GetSteerAngle())
    self.WheelSpinDeg = ((self.WheelSpinDeg or 0) + (spd * dt / 22.0) * (180 / math.pi)) % 360

    -- Gloss White NYPD MCPD Paint + Royal Blue & Gold Trim!
    local r, g, b = 0.95, 0.96, 0.98
    local bR, bG, bB = 0.06, 0.34, 0.78
    local gR, gG, gB = 0.92, 0.76, 0.24

    -- 1. 6 Matte-Black Big-Rig Wheels (`models/props_silo/tire2.mdl`)
    render.MaterialOverride(nil)
    local steerDeg = self.ClientSteer * 28
    self:DrawPoliceTruckTire(Vector(100,  46, 22), false, steerDeg, self.WheelSpinDeg)
    self:DrawPoliceTruckTire(Vector(100, -46, 22), true,  steerDeg, self.WheelSpinDeg)
    self:DrawPoliceTruckTire(Vector(-55,  46, 22), false, 0, self.WheelSpinDeg)
    self:DrawPoliceTruckTire(Vector(-55, -46, 22), true,  0, self.WheelSpinDeg)
    self:DrawPoliceTruckTire(Vector(-98,  46, 22), false, 0, self.WheelSpinDeg)
    self:DrawPoliceTruckTire(Vector(-98, -46, 22), true,  0, self.WheelSpinDeg)

    -- 2. Seated MCPD Officer Driver inside the cab (hidden while player drives!)
    if self:GetDriverPresent() and not self:GetNWBool("TBMG_PlayerDriven", false) then
        if IsValid(self.DriverMdl) then
            self.DriverMdl:SetPoseParameter("vehicle_steer", -self.ClientSteer)
            self.DriverMdl:FrameAdvance(dt)
            self.DriverMdl:SetPos(self:LocalToWorld(Vector(22, 20, 62)))
            self.DriverMdl:SetAngles(self:LocalToWorldAngles(Angle(0, 0, 0)))
            render.SetColorModulation(1, 1, 1)
            self.DriverMdl:DrawModel()
        end
        if IsValid(self.WheelMdl) then
            local wm = Matrix()
            wm:Scale(Vector(0.32, 0.32, 0.32))
            self.WheelMdl:EnableMatrix("RenderMultiply", wm)
            self.WheelMdl:SetPos(self:LocalToWorld(Vector(42, 20, 84)))
            self.WheelMdl:SetAngles(self:LocalToWorldAngles(Angle(62, 0, -self.ClientSteer * 48)))
            render.SetColorModulation(0.14, 0.14, 0.16)
            self.WheelMdl:DrawModel()
            render.SetColorModulation(1, 1, 1)
        end
    end

    render.MaterialOverride(WhiteMat)

    -- 3. Heavy Frame Rails, 5th Wheel Plate, & Rear Tandem Mud-Flaps/Fenders
    self:DrawBox(Vector( 12,  0, 34), ang0, Vector(21.5, 4.4, 1.0), 0.11, 0.12, 0.14)
    self:DrawBox(Vector(-66,  0, 42), ang0, Vector( 3.2, 3.6, 0.45), 0.16, 0.17, 0.20)
    self:DrawBox(Vector(-76,  45, 46), ang0, Vector(6.2, 1.4, 0.35), 0.72, 0.74, 0.78) -- Chrome rear half-fender
    self:DrawBox(Vector(-76, -45, 46), ang0, Vector(6.2, 1.4, 0.35), 0.72, 0.74, 0.78)

    -- 4. Gloss White Peterbilt-Style Aero Hood & Sweeping Front Wheel Fenders
    self:DrawBox(Vector( 96,  0, 62), ang0, Vector( 8.8, 5.4, 3.8), r, g, b)
    self:DrawBox(Vector( 96,  0, 86), Angle(4, 0, 0), Vector(8.6, 5.2, 0.65), r, g, b)
    self:DrawBox(Vector(100,  42, 48), ang0, Vector( 5.0, 1.55, 1.65), r, g, b)
    self:DrawBox(Vector(100, -42, 48), ang0, Vector( 5.0, 1.55, 1.65), r, g, b)
    -- Clean headlights inset on lower front fenders
    self:DrawBox(Vector(142,  38, 42), ang0, Vector(0.65, 1.35, 0.85), 0.94, 0.96, 1.00)
    self:DrawBox(Vector(142, -38, 42), ang0, Vector(0.65, 1.35, 0.85), 0.94, 0.96, 1.00)

    -- 5. Matte-Black Peterbilt Vertical-Slat Grille + Heavy Matte-Black Steel Front Bullbar (Image 4!)
    self:DrawBox(Vector(149,  0, 62), ang0, Vector( 0.6, 4.6, 3.6), 0.09, 0.10, 0.12)
    for gy = -20, 20, 6 do
        self:DrawBox(Vector(152.5, gy, 62), ang0, Vector(0.22, 0.20, 3.3), 0.17, 0.18, 0.21)
    end
    self:DrawBox(Vector(154,  0, 28), ang0, Vector( 1.1, 8.6, 1.4), 0.10, 0.11, 0.13) -- Matte-black front bumper
    self:DrawBox(Vector(159,  0, 28), ang0, Vector( 0.16, 1.4, 0.65), 0.90, 0.92, 0.94) -- License plate
    -- Heavy Matte-Black Bullbar
    self:DrawBox(Vector(161,  0, 48), ang0, Vector( 0.38, 7.6, 0.38), 0.10, 0.11, 0.13)
    self:DrawBox(Vector(161,  0, 66), ang0, Vector( 0.38, 6.2, 0.38), 0.10, 0.11, 0.13)
    self:DrawBox(Vector(161,  26, 50), ang0, Vector(0.45, 0.45, 3.5), 0.10, 0.11, 0.13)
    self:DrawBox(Vector(161, -26, 50), ang0, Vector(0.45, 0.45, 3.5), 0.10, 0.11, 0.13)

    -- 6. Gloss White Cab Doors, Tall White Sleeper Cabin, & Sweeping Aero Roof Fairing (Image 4!)
    self:DrawBox(Vector( 24,  0, 56), ang0, Vector( 5.8, 7.8, 3.2), r, g, b)
    self:DrawBox(Vector(-22,  0, 84), ang0, Vector( 5.2, 7.8, 7.8), r, g, b)               -- Tall white sleeper cab
    self:DrawBox(Vector(  8,  0, 125), ang0, Vector( 9.2, 7.6, 0.55), r, g, b)             -- Cab roof
    self:DrawBox(Vector(-10,  0, 142), Angle(-18, 0, 0), Vector(6.8, 7.2, 2.4), r, g, b)   -- High white aero roof fairing
    self:DrawBox(Vector(-48,  0, 146), ang0, Vector( 1.2, 7.2, 2.6), r, g, b)              -- Rear fairing cap

    -- 7. NYPD Royal Blue & Gold Sweeping Side Stripes (Hood Cowl -> Door -> Tall Sleeper Cab!)
    for _, sideSign in ipairs({ 1, -1 }) do
        local syCab  = sideSign * 47.0
        local syHood = sideSign * 32.8
        -- Sleeper & Cab main horizontal royal-blue + gold underline stripe
        self:DrawBox(Vector( -4, syCab, 78), ang0, Vector(10.6, 0.08, 0.36), bR, bG, bB)
        self:DrawBox(Vector( -4, syCab, 75.5), ang0, Vector(10.6, 0.08, 0.12), gR, gG, gB)
        -- Sweeping hood blue/gold accent stripe
        self:DrawBox(Vector( 92, syHood, 76), Angle(7, 0, 0), Vector(7.6, 0.08, 0.32), bR, bG, bB)
        self:DrawBox(Vector( 92, syHood, 73.8), Angle(7, 0, 0), Vector(7.6, 0.08, 0.10), gR, gG, gB)
    end

    -- 8. Windshield Pillars, White Side Mirrors, Mirror Spotlights, & 3 Police Whip Antennas!
    self:DrawBox(Vector( 52,  43, 98), ang0, Vector(0.55, 0.55, 4.4), r, g, b)
    self:DrawBox(Vector( 52, -43, 98), ang0, Vector(0.55, 0.55, 4.4), r, g, b)
    self:DrawBox(Vector( 56,   0, 121), Angle(14, 0, 0), Vector(1.1, 7.6, 0.34), r, g, b) -- White sun visor
    -- White side mirrors + Round Black Police Mirror Spotlights (exact Image 4!)
    self:DrawBox(Vector( 46,  54, 94), ang0, Vector(0.40, 0.52, 2.0), r, g, b)
    self:DrawBox(Vector( 46, -54, 94), ang0, Vector(0.40, 0.52, 2.0), r, g, b)
    self:DrawBox(Vector( 56,  49, 89), ang0, Vector(0.55, 0.55, 0.55), 0.10, 0.11, 0.13) -- Left spotlight
    self:DrawBox(Vector( 56, -49, 89), ang0, Vector(0.55, 0.55, 0.55), 0.10, 0.11, 0.13) -- Right spotlight
    -- 3 Tall Police Radio Whip Antennas
    self:DrawBox(Vector( 44,  52, 136), ang0, Vector(0.06, 0.06, 4.6), 0.14, 0.15, 0.18)
    self:DrawBox(Vector( 44, -52, 136), ang0, Vector(0.06, 0.06, 4.6), 0.14, 0.15, 0.18)
    self:DrawBox(Vector(-32,  26, 168), ang0, Vector(0.06, 0.06, 3.2), 0.14, 0.15, 0.18)

    -- 9. Brushed Aluminum Battery Step Box + Chrome Cylindrical Side Diesel Tanks!
    for _, sideSign in ipairs({ 1, -1 }) do
        self:DrawBox(Vector( 24, sideSign * 46, 32), ang0, Vector(3.4, 1.5, 1.8), 0.78, 0.80, 0.84) -- Step box
        self:DrawBox(Vector(-18, sideSign * 45, 32), ang0, Vector(5.8, 1.7, 1.7), 0.74, 0.76, 0.80) -- Chrome fuel tank
    end

    -- 10. Sleek Blue / White / Red Police Roof LED Lightbar mounted on Cab Roof (Image 4!)
    local rB = sirenOn and (flashRight and 1.0 or 0.22) or 0.48
    local bBright = sirenOn and ((not flashRight) and 1.0 or 0.22) or 0.48
    self:DrawBox(Vector(42,   0, 130.0), ang0, Vector(1.0, 5.8, 0.24), 0.10, 0.11, 0.14)
    self:DrawBox(Vector(42,  18, 132.6), ang0, Vector(0.85, 2.2, 0.44), 0.06, 0.22, bBright) -- Blue driver side (+Y)
    self:DrawBox(Vector(42,   0, 132.6), ang0, Vector(0.85, 1.0, 0.44), 0.92, 0.95, 1.00)    -- White center
    self:DrawBox(Vector(42, -18, 132.6), ang0, Vector(0.85, 2.2, 0.44), rB, 0.06, 0.06)      -- Red passenger side (-Y)

    render.SetColorModulation(1, 1, 1)
    render.MaterialOverride(nil)
end

function ENT:DrawTranslucent()
    -- 1. AUTHENTIC IMAGE 4 3D2D LIVERIES ON BOTH SIDES, HOOD, STEP, & REAR!
    -- Verified Semi axes: LEFT (+Y) = Angle(0, 180, 90), RIGHT (-Y) = Angle(0, 0, 90)
    for _, sideSign in ipairs({ 1, -1 }) do
        -- On LEFT (+Y, sideSign=1): +X_2d = -X (nose -> tail), so front is at -X_2d (`frontDir = -1`)
        -- On RIGHT (-Y, sideSign=-1): +X_2d = +X (tail -> nose), so front is at +X_2d (`frontDir = +1`)
        local frontDir = -sideSign
        local sideAng  = self:LocalToWorldAngles(Angle(0, (sideSign == 1) and 180 or 0, 90))

        -- A) Main Cab Door (Official MCPD Shield) + Tall White Sleeper (`MCPD` + `CONTAIN / PROSECUTION / RESISTING`)!
        local cabPos = self:LocalToWorld(Vector(-4, sideSign * 47.4, 84))
        cam.Start3D2D(cabPos, sideAng, 0.16)
            -- Official MCPD Shield Patch on the front cab door below the window!
            surface.SetDrawColor(255, 255, 255, 255)
            surface.SetMaterial(MCPDBadgeMat)
            local bX = frontDir * 190
            surface.DrawTexturedRect(bX - 74, 18, 148, 148)

            -- Huge Bold NYPD Royal-Blue `MCPD` on the upper tall white sleeper!
            local sX = -frontDir * 115
            draw.SimpleText("MCPD", "TBMG_SemiMCPD_Huge", sX, -82, COL_NYPD_BLUE, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

            -- Stacked `CONTAIN / PROSECUTION / RESISTING` right below the blue/gold sleeper stripe!
            draw.SimpleText("CONTAIN",     "TBMG_SemiMCPD_Motto", sX, 82,  COL_NYPD_BLUE, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            draw.SimpleText("PROSECUTION", "TBMG_SemiMCPD_Motto", sX, 114, COL_NYPD_BLUE, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            draw.SimpleText("RESISTING",   "TBMG_SemiMCPD_Motto", sX, 146, COL_NYPD_BLUE, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        cam.End3D2D()

        -- B) `TBMG` on hood cowl side (Image 4 detail!)
        local cowlPos = self:LocalToWorld(Vector(66, sideSign * 33.1, 82))
        cam.Start3D2D(cowlPos, sideAng, 0.14)
            draw.SimpleText("TBMG", "TBMG_SemiMCPD_Tag", 0, 0, COL_NYPD_BLUE, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        cam.End3D2D()

        -- C) `MCPD` stamped on the aluminum side step box!
        local stepPos = self:LocalToWorld(Vector(24, sideSign * 55.3, 33))
        cam.Start3D2D(stepPos, sideAng, 0.12)
            draw.SimpleText("MCPD", "TBMG_SemiMCPD_Tag", 0, 0, COL_NYPD_BLUE, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        cam.End3D2D()
    end

    -- D) Front Hood `POLICE` marking (+Z outward, readable from front +X -> Angle(0, 90, 4))!
    local hoodPos = self:LocalToWorld(Vector(122, 0, 88.6))
    local hoodAng = self:LocalToWorldAngles(Angle(0, 90, 4))
    cam.Start3D2D(hoodPos, hoodAng, 0.18)
        draw.SimpleText("POLICE", "TBMG_SemiMCPD_Hood", 0, 0, COL_NYPD_BLUE, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    cam.End3D2D()

    -- E) Rear Sleeper Wall `MCPD` + Official Shield (-X outward -> Angle(0, -90, 90))!
    local rearPos = self:LocalToWorld(Vector(-53.8, 0, 96))
    local rearAng = self:LocalToWorldAngles(Angle(0, -90, 90))
    cam.Start3D2D(rearPos, rearAng, 0.18)
        draw.SimpleText("MCPD", "TBMG_SemiMCPD_Hood", 0, -54, COL_NYPD_BLUE, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        surface.SetDrawColor(255, 255, 255, 255)
        surface.SetMaterial(MCPDBadgeMat)
        surface.DrawTexturedRect(-52, -16, 104, 104)
    cam.End3D2D()

    -- 2. Headlights, Clearance Markers, Turn Signals, & Police Roof Lightbar Glow Sprites!
    render.SetMaterial(GlowMat)
    local honking = CurTime() < (self:GetHornUntil() or 0)
    local headSz  = honking and 54 or 38

    render.DrawSprite(self:LocalToWorld(Vector(148,  38, 42)), headSz, headSz, Color(255, 248, 220, 235))
    render.DrawSprite(self:LocalToWorld(Vector(148, -38, 42)), headSz, headSz, Color(255, 248, 220, 235))

    for _, my in ipairs({ -30, -15, 0, 15, 30 }) do
        render.DrawSprite(self:LocalToWorld(Vector(55, my, 126)), 16, 16, Color(255, 175, 35, 220))
    end

    local braking = self:GetNWBool("TBMG_Braking", false)
    local tSz = braking and 34 or 22
    render.DrawSprite(self:LocalToWorld(Vector(-118,  34, 34)), tSz, tSz, Color(255, 35, 30, braking and 245 or 195))
    render.DrawSprite(self:LocalToWorld(Vector(-118, -34, 34)), tSz, tSz, Color(255, 35, 30, braking and 245 or 195))

    local sig = self:GetNWInt("TBMG_TurnSignal", 0)
    if sig > 0 and (math.floor(CurTime() * 2.7) % 2 == 0) then
        local amb = Color(255, 168, 20, 245)
        if sig == 1 or sig == 3 then
            render.DrawSprite(self:LocalToWorld(Vector(148,  44, 46)), 34, 34, amb)
            render.DrawSprite(self:LocalToWorld(Vector( 45,  54, 48)), 24, 24, amb)
        end
        if sig == 2 or sig == 3 then
            render.DrawSprite(self:LocalToWorld(Vector(148, -44, 46)), 34, 34, amb)
            render.DrawSprite(self:LocalToWorld(Vector( 45, -54, 48)), 24, 24, amb)
        end
    end

    if self:GetSirenActive() then
        local flashRight = (math.floor(CurTime() * 8.5) % 2 == 0)
        if flashRight then
            render.DrawSprite(self:LocalToWorld(Vector(43, -20, 134)), 72, 72, Color(255, 45, 45, 245))
            render.DrawSprite(self:LocalToWorld(Vector(162, -16, 56)), 32, 32, Color(255, 45, 45, 225))
        else
            render.DrawSprite(self:LocalToWorld(Vector(43,  20, 134)), 72, 72, Color(45, 128, 255, 245))
            render.DrawSprite(self:LocalToWorld(Vector(162,  16, 56)), 32, 32, Color(45, 128, 255, 225))
        end
    end
end
