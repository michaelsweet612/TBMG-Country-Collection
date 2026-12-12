include("shared.lua")

-- ============================================================================
-- MCPD POLICE SEMI TRUCK — CLIENT RENDERER
--   • The tractor itself is a sculpted mesh (cl_tbmg_vehicle_semi.lua, variant
--     "semi_tractor"): long white hood + fenders, tall sleeper with roof fairing,
--     black grille / bumper / bull bar, chrome wheels, polished fuel tanks,
--     aluminium steps, mirrors, sun visor and a blue / clear / red roof light bar.
--   • This file adds: spinning + steering wheels, the seated driver, the 3D2D
--     livery (shield, MCPD, CONTAIN / PROSECUTION / RESISTING, TBMG, POLICE,
--     plate), headlights / tail lights / turn signals and the siren flashes.
--   • Local layout (entity space): +X = nose, +Y = left (driver side), +Z = up.
--     Blue light-bar group = passenger side (-Y), red = driver side (+Y).
-- ============================================================================

local WhiteMat     = Material("models/debug/debugwhite")
local GlowMat      = Material("sprites/light_glow02_add")
local MCPDBadgeMat = Material("tbmg/mcpd_badge.png", "smooth")
local VARIANT      = "semi_tractor"
local WHEEL_R      = 21

surface.CreateFont("TBMG_SemiMCPD_Impact", { font = "Impact",      size = 104, weight = 500, antialias = true })
surface.CreateFont("TBMG_SemiMCPD_Hood",   { font = "Arial Black", size = 48,  weight = 900, antialias = true })
surface.CreateFont("TBMG_SemiMCPD_Tag",    { font = "Arial Black", size = 36,  weight = 900, antialias = true })

local COL_NYPD_BLUE = Color(14, 82, 198, 255)
local COL_PLATE     = Color(28, 38, 74, 255)

function ENT:Initialize()
    self.IsTBMGTruckPart = true
    self:SetRenderBounds(Vector(-150, -80, -12), Vector(180, 80, 190))
    self.CubeMdl      = nil
    self.DriverMdl    = nil
    self.WheelMdl     = nil
    self.WheelSpinDeg = 0
    self.ClientSteer  = 0
end

function ENT:OnRemove()
    if IsValid(self.CubeMdl)   then self.CubeMdl:Remove()   end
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

function ENT:Think()
    local now = CurTime()
    if self:GetDriverPresent() or self:GetNWBool("TBMG_PlayerDriven", false) then
        local hlight = DynamicLight(self:EntIndex() + 8600)
        if hlight then
            hlight.pos        = self:LocalToWorld(Vector(170, 0, 42))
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
        dlight.pos        = self:LocalToWorld(Vector(66, flashRight and -17 or 17, 130))
        dlight.r          = flashRight and 30 or 255      -- blue on the passenger side, red on the driver side
        dlight.g          = 30
        dlight.b          = flashRight and 255 or 35
        dlight.brightness = 4.0
        dlight.Decay      = 1000
        dlight.Size       = 460
        dlight.DieTime    = now + 0.12
    end
end

-- Plain box version of the truck, only shown for the instant the real mesh is still being built
local function DrawFallback(self)
    local ang0 = Angle(0, 0, 0)
    render.MaterialOverride(WhiteMat)
    self:DrawBox(Vector(118, 0, 58),  ang0, Vector(5.8, 7.6, 3.4), 0.95, 0.96, 0.98)
    self:DrawBox(Vector(24,  0, 92),  ang0, Vector(9.8, 7.8, 4.6), 0.95, 0.96, 0.98)
    self:DrawBox(Vector(-14, 0, 112), ang0, Vector(4.6, 7.8, 2.8), 0.95, 0.96, 0.98)
    self:DrawBox(Vector(12,  0, 38),  ang0, Vector(23.0, 4.4, 1.0), 0.11, 0.12, 0.14)
    render.SetColorModulation(1, 1, 1)
    render.MaterialOverride(nil)
end

function ENT:Draw()
    EnsureClientsideModels(self)

    local dt   = FrameTime()
    local spd  = self:GetCabSpeed()
    local sirenOn = self:GetSirenActive()

    self.ClientSteer  = Lerp(math.min(1, dt * 8), self.ClientSteer or 0, self:GetSteerAngle())
    self.WheelSpinDeg = ((self.WheelSpinDeg or 0) + (spd * dt / WHEEL_R) * (180 / math.pi)) % 360

    local vm = TBMG_VEHMESH and TBMG_VEHMESH.Get and TBMG_VEHMESH.Get(VARIANT)

    -- 1. Wheels (2 steering, 4 tandem duals per side), spinning with the truck's speed
    if vm then TBMG_VEHMESH.DrawWheels(self, vm, self.ClientSteer * 28, self.WheelSpinDeg) end

    -- 2. Seated MCPD officer driver inside the cab (hidden while a player drives)
    if self:GetDriverPresent() and not self:GetNWBool("TBMG_PlayerDriven", false) then
        if IsValid(self.DriverMdl) then
            self.DriverMdl:SetPoseParameter("vehicle_steer", -self.ClientSteer)
            self.DriverMdl:FrameAdvance(dt)
            self.DriverMdl:SetPos(self:LocalToWorld(Vector(52, 20.5, 62)))
            self.DriverMdl:SetAngles(self:LocalToWorldAngles(Angle(0, 0, 0)))
            render.SetColorModulation(1, 1, 1)
            self.DriverMdl:DrawModel()
        end
        if IsValid(self.WheelMdl) then
            local wm = Matrix()
            wm:Scale(Vector(0.42, 0.42, 0.42))
            self.WheelMdl:EnableMatrix("RenderMultiply", wm)
            self.WheelMdl:SetPos(self:LocalToWorld(Vector(74, 20.5, 86)))
            self.WheelMdl:SetAngles(self:LocalToWorldAngles(Angle(62, 0, -self.ClientSteer * 48)))
            render.SetColorModulation(0.14, 0.14, 0.16)
            self.WheelMdl:DrawModel()
            render.SetColorModulation(1, 1, 1)
        end
    end

    -- 3. The sculpted tractor body
    if vm then
        TBMG_VEHMESH.Draw(self, vm, VARIANT, 0.95, 0.96, 0.98, sirenOn)
    else
        DrawFallback(self)
    end
end

-- one flat 3D2D plane glued to the side wall at (x = along the truck, z = height); sd = +1 driver side / -1 passenger side
local function SideItem(self, sd, x, z, scale, fn, hw, tilt)
    local f = TBMG_VEHMESH and TBMG_VEHMESH.SemiHW
    local wall = hw or (f and f(x)) or 46.3
    local pos = self:LocalToWorld(Vector(x, sd * (wall + 0.22), z))
    -- tilt (degrees) lifts the reading direction toward the cab, so lettering can follow the sloping hood line
    local pitch = (tilt or 0) * ((sd > 0) and -1 or 1)
    local ang = self:LocalToWorldAngles(Angle(pitch, (sd > 0) and 180 or 0, 90))
    cam.Start3D2D(pos, ang, scale)
        fn()
    cam.End3D2D()
end

local function DrawShield(size)
    surface.SetDrawColor(255, 255, 255, 255)
    surface.SetMaterial(MCPDBadgeMat)
    surface.DrawTexturedRect(-size * 0.5, -size * 0.5, size, size)
end

function ENT:DrawTranslucent()
    local VM = TBMG_VEHMESH
    local vm = VM and VM.Ready and VM.Ready(VARIANT)
    if vm then VM.DrawGlass(self, vm) end
    local C1 = TEXT_ALIGN_CENTER

    -- 1. Livery on both sides: shield on the door, MCPD + motto on the sleeper, TBMG on the hood side, MCPD on the step box
    for _, sd in ipairs({ 1, -1 }) do
        SideItem(self, sd, 69, 65.5, 0.10, function() DrawShield(223) end)
        SideItem(self, sd, 6, 94.3, 0.145, function() draw.SimpleText("MCPD", "TBMG_SemiMCPD_Impact", 0, 0, COL_NYPD_BLUE, C1, C1) end)
        for i, t in ipairs({ "CONTAIN", "PROSECUTION", "RESISTING" }) do
            SideItem(self, sd, 6, 72.9 - (i - 1) * 4.8, 0.0415, function() draw.SimpleText(t, "TBMG_SemiMCPD_Impact", 0, 0, COL_NYPD_BLUE, C1, C1) end)
        end
        SideItem(self, sd, 125, 70.4, 0.105, function() draw.SimpleText("TBMG", "TBMG_SemiMCPD_Tag", 0, 0, COL_NYPD_BLUE, C1, C1) end, nil, 22)
        SideItem(self, sd, 55, 30.7, 0.039, function() draw.SimpleText("MCPD", "TBMG_SemiMCPD_Impact", 0, 0, COL_NYPD_BLUE, C1, C1) end, 48.0)
    end

    -- 2. POLICE on the hood (lies on the hood surface, tilted with its slope; readable from the front)
    if VM and VM.SemiTopZ then
        local z0, z1 = VM.SemiTopZ(142), VM.SemiTopZ(136)
        local roll   = -math.deg(math.atan2(z0 - z1, 6))
        cam.Start3D2D(self:LocalToWorld(Vector(139, 0, (z0 + z1) * 0.5 + 0.3)), self:LocalToWorldAngles(Angle(0, 90, roll)), 0.134)
            draw.SimpleText("POLICE", "TBMG_SemiMCPD_Hood", 0, 0, COL_NYPD_BLUE, C1, C1)
        cam.End3D2D()
    end

    -- 3. Licence plate on the front bumper
    cam.Start3D2D(self:LocalToWorld(Vector(153.9, 13.0, 20.5)), self:LocalToWorldAngles(Angle(0, 90, 90)), 0.052)
        draw.SimpleText("1ST TEST", "TBMG_SemiMCPD_Tag", 0, 0, COL_PLATE, C1, C1)
    cam.End3D2D()

    -- 4. Rear sleeper wall: MCPD + shield (-X outward)
    cam.Start3D2D(self:LocalToWorld(Vector(-32.9, 0, 96)), self:LocalToWorldAngles(Angle(0, -90, 90)), 0.18)
        draw.SimpleText("MCPD", "TBMG_SemiMCPD_Hood", 0, -70, COL_NYPD_BLUE, C1, C1)
        surface.SetDrawColor(255, 255, 255, 255)
        surface.SetMaterial(MCPDBadgeMat)
        surface.DrawTexturedRect(-50, -26, 100, 100)
    cam.End3D2D()

    -- 5. Headlights, visor clearance lights, turn signals, tail lights and the siren flashes
    render.SetMaterial(GlowMat)
    local honking = CurTime() < (self:GetHornUntil() or 0)
    local headSz  = honking and 54 or 38

    render.DrawSprite(self:LocalToWorld(Vector(151,  33, 41)), headSz, headSz, Color(255, 248, 220, 235))
    render.DrawSprite(self:LocalToWorld(Vector(151, -33, 41)), headSz, headSz, Color(255, 248, 220, 235))

    for _, my in ipairs({ -38, -19, 0, 19, 38 }) do
        render.DrawSprite(self:LocalToWorld(Vector(93.6, my, 121)), 16, 16, Color(255, 175, 35, 220))
    end

    local braking = self:GetNWBool("TBMG_Braking", false)
    local tSz = braking and 34 or 22
    render.DrawSprite(self:LocalToWorld(Vector(-126.5,  31, 36)), tSz, tSz, Color(255, 35, 30, braking and 245 or 195))
    render.DrawSprite(self:LocalToWorld(Vector(-126.5, -31, 36)), tSz, tSz, Color(255, 35, 30, braking and 245 or 195))

    local sig = self:GetNWInt("TBMG_TurnSignal", 0)
    if sig > 0 and (math.floor(CurTime() * 2.7) % 2 == 0) then
        local amb = Color(255, 168, 20, 245)
        if sig == 1 or sig == 3 then
            render.DrawSprite(self:LocalToWorld(Vector(147,  38.8, 37)), 34, 34, amb)
            render.DrawSprite(self:LocalToWorld(Vector(131,  47.0, 37)), 24, 24, amb)
        end
        if sig == 2 or sig == 3 then
            render.DrawSprite(self:LocalToWorld(Vector(147, -38.8, 37)), 34, 34, amb)
            render.DrawSprite(self:LocalToWorld(Vector(131, -47.0, 37)), 24, 24, amb)
        end
    end

    if self:GetSirenActive() then
        local flashRight = (math.floor(CurTime() * 8.5) % 2 == 0)
        if flashRight then
            render.DrawSprite(self:LocalToWorld(Vector(66, -17, 127)), 72, 72, Color(45, 128, 255, 245))
            render.DrawSprite(self:LocalToWorld(Vector(163, -16, 56)), 32, 32, Color(45, 128, 255, 225))
        else
            render.DrawSprite(self:LocalToWorld(Vector(66,  17, 127)), 72, 72, Color(255, 45, 45, 245))
            render.DrawSprite(self:LocalToWorld(Vector(163,  16, 56)), 32, 32, Color(255, 45, 45, 225))
        end
    end
end
