include("shared.lua")

local WhiteMat             = Material("models/debug/debugwhite")
local GlowMat              = Material("sprites/light_glow02_add")
local WHEEL_MODEL          = "models/props_silo/tire2.mdl"
local WHEEL_MODEL_FALLBACK = "models/props_vehicles/tire001b_truck.mdl"
util.PrecacheModel(WHEEL_MODEL)

local DRIVER_MODELS = {
    "models/player/group01/male_01.mdl",
    "models/player/group01/male_02.mdl",
    "models/player/group01/male_04.mdl",
    "models/player/group01/male_07.mdl",
    "models/player/group01/male_08.mdl",
    "models/player/group01/male_09.mdl",
}

function ENT:Initialize()
    self.IsTBMGTruckPart = true
    self:SetRenderBounds(Vector(-140, -76, -12), Vector(176, 76, 172))
    self.CubeMdl      = nil
    self.TireMdl      = nil
    self.DriverMdl    = nil
    self.WheelMdl     = nil
    self.WheelSpinDeg = 0
    self.ClientSteer  = 0
    self.NextSmokePuff = 0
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
        local idx = math.Clamp(self:GetDriverVariant(), 1, #DRIVER_MODELS)
        self.DriverMdl = ClientsideModel(DRIVER_MODELS[idx], RENDERGROUP_OPAQUE)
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

function ENT:DrawTruckTire(localPos, isRight, steerYawDeg, spinDeg)
    if not IsValid(self.TireMdl) then return end
    local m = Matrix()
    if self.UsingSiloTire ~= false then
        -- `models/props_silo/tire2.mdl` (R = 23.28, tread center Z = 7.88, outer hub faces +Z)
        -- On semi cab: +X = forward, +Y = left, -Y = right, +Z = up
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
    render.SetColorModulation(1, 1, 1)
    self.TireMdl:DrawModel()
end

function ENT:Draw()
    EnsureClientsideModels(self)

    local dt   = FrameTime()
    local spd  = self:GetCabSpeed()
    local now  = CurTime()
    local ang0 = Angle(0, 0, 0)

    self.ClientSteer  = Lerp(math.min(1, dt * 8), self.ClientSteer or 0, self:GetSteerAngle())
    self.WheelSpinDeg = ((self.WheelSpinDeg or 0) + (spd * dt / 22.0) * (180 / math.pi)) % 360

    local paint = TBMG_TRUCK_PAINTS[math.Clamp(self:GetPaintStyle(), 1, #TBMG_TRUCK_PAINTS)] or TBMG_TRUCK_PAINTS[1]
    local r, g, b = paint[1], paint[2], paint[3]

    -- 1. Real Spinning Big-Rig Wheel+Rim Assemblies (`models/props_silo/tire2.mdl`: 2 steerable front + 4 tandem rear!)
    render.MaterialOverride(nil)
    local steerDeg = self.ClientSteer * 28
    self:DrawTruckTire(Vector(100,  46, 22), false, steerDeg, self.WheelSpinDeg)
    self:DrawTruckTire(Vector(100, -46, 22), true,  steerDeg, self.WheelSpinDeg)
    self:DrawTruckTire(Vector(-55,  46, 22), false, 0, self.WheelSpinDeg)
    self:DrawTruckTire(Vector(-55, -46, 22), true,  0, self.WheelSpinDeg)
    self:DrawTruckTire(Vector(-98,  46, 22), false, 0, self.WheelSpinDeg)
    self:DrawTruckTire(Vector(-98, -46, 22), true,  0, self.WheelSpinDeg)

    -- 2. Seated Trucker NPC inside the cab holding & turning the steering wheel (hidden when driver killed/hijacked/player-driven!)
    local showAIDriver = (not self:GetNWBool("TBMG_PlayerDriven", false)) and (not self:GetDriverDead()) and self:GetDriverPresent()
    if showAIDriver then
        if IsValid(self.DriverMdl) then
            self.DriverMdl:SetPoseParameter("vehicle_steer", -self.ClientSteer)
            self.DriverMdl:FrameAdvance(dt)
            self.DriverMdl:SetPos(self:LocalToWorld(Vector(22, 20, 62)))
            self.DriverMdl:SetAngles(self:LocalToWorldAngles(Angle(0, 0, 0)))
            render.SetColorModulation(1, 1, 1)
            self.DriverMdl:DrawModel()
        end
    end
    if not self:GetNWBool("TBMG_PlayerDriven", false) and IsValid(self.WheelMdl) then
        local wm = Matrix()
        wm:Scale(Vector(0.32, 0.32, 0.32))
        self.WheelMdl:EnableMatrix("RenderMultiply", wm)
        self.WheelMdl:SetPos(self:LocalToWorld(Vector(42, 20, 84)))
        self.WheelMdl:SetAngles(self:LocalToWorldAngles(Angle(62, 0, -self.ClientSteer * 48)))
        render.SetColorModulation(0.14, 0.14, 0.16)
        self.WheelMdl:DrawModel()
        render.SetColorModulation(1, 1, 1)
    end

    -- 3. Heavy American Big-Rig Semi Cab Chassis & Body Panels
    render.MaterialOverride(WhiteMat)

    -- Steel ladder frame rails & rear deck
    self:DrawBox(Vector( 12,  0, 34), ang0, Vector(21.5, 4.4, 1.0), 0.12, 0.13, 0.15)
    -- 5th-Wheel Hitch Plate (right at X = -66, Z = 44 where the articulated trailer locks on!)
    self:DrawBox(Vector(-66,  0, 42), ang0, Vector( 3.2, 3.6, 0.45), 0.20, 0.21, 0.24)
    self:DrawBox(Vector(-66,  0, 45), ang0, Vector( 1.2, 1.2, 0.40), 0.08, 0.08, 0.09)

    -- Long American Big-Rig Engine Hood + Side Fenders
    self:DrawBox(Vector( 96,  0, 62), ang0, Vector( 8.8, 5.4, 3.8), r, g, b)
    self:DrawBox(Vector( 96,  0, 86), Angle(3, 0, 0), Vector(8.4, 5.1, 0.65), r * 0.94, g * 0.94, b * 0.94)
    -- Front wheel arch fenders
    self:DrawBox(Vector(100,  42, 48), ang0, Vector( 5.0, 1.5, 1.6), r * 0.92, g * 0.92, b * 0.92)
    self:DrawBox(Vector(100, -42, 48), ang0, Vector( 5.0, 1.5, 1.6), r * 0.92, g * 0.92, b * 0.92)

    -- Massive Chrome Grille & Heavy Steel Cowcatcher Bullbar (Unstoppable Ram Front!)
    self:DrawBox(Vector(149,  0, 62), ang0, Vector( 0.6, 4.6, 3.5), 0.78, 0.80, 0.84) -- Chrome grille frame
    for gy = -20, 20, 8 do
        self:DrawBox(Vector(152.5, gy, 62), ang0, Vector(0.25, 0.25, 3.2), 0.14, 0.15, 0.18) -- Grille slats
    end
    self:DrawBox(Vector(154,  0, 28), ang0, Vector( 1.1, 8.6, 1.4), 0.74, 0.76, 0.80) -- Heavy chrome front bumper
    -- Aggressive Truck Driver wears a heavy dark-steel ramming bullbar + hazard bumper trim;
    -- Peaceful Truck Driver has a clean chrome commercial bumper with NO ramming bullbar!
    if not self:GetIsPeaceful() then
        self:DrawBox(Vector(160,  0, 48), ang0, Vector( 0.38, 7.8, 0.38), 0.16, 0.17, 0.19)
        self:DrawBox(Vector(160,  0, 66), ang0, Vector( 0.38, 6.4, 0.38), 0.16, 0.17, 0.19)
        self:DrawBox(Vector(160,  26, 50), ang0, Vector(0.42, 0.42, 3.5), 0.16, 0.17, 0.19)
        self:DrawBox(Vector(160, -26, 50), ang0, Vector(0.42, 0.42, 3.5), 0.16, 0.17, 0.19)
        -- High-visibility hazard amber-yellow ram plates on Aggressive bullbar corners
        self:DrawBox(Vector(161.5,  36, 28), ang0, Vector(0.25, 1.4, 0.9), 0.96, 0.68, 0.08)
        self:DrawBox(Vector(161.5, -36, 28), ang0, Vector(0.25, 1.4, 0.9), 0.96, 0.68, 0.08)
    else
        -- Clean commercial fleet badge strip on Peaceful cab roof fairing
        self:DrawBox(Vector( 16,  0, 128), ang0, Vector(0.45, 5.6, 0.45), 0.16, 0.72, 0.34)
    end

    -- Main Cab Lower Body, Side Doors, & Raised Sleeper Cabin
    self:DrawBox(Vector( 24,  0, 56), ang0, Vector( 5.8, 7.8, 3.2), r, g, b)             -- Cab lower cockpit
    self:DrawBox(Vector(-20,  0, 84), ang0, Vector( 4.2, 7.8, 7.6), r, g, b)             -- Tall sleeper berth behind driver
    self:DrawBox(Vector( 10,  0, 124), ang0, Vector( 8.8, 7.6, 0.55), r * 0.92, g * 0.92, b * 0.92) -- Cab roof
    self:DrawBox(Vector( -8,  0, 136), Angle(-18, 0, 0), Vector(5.2, 7.2, 1.9), r * 0.95, g * 0.95, b * 0.95) -- Aerodynamic roof wind fairing

    -- Cab Windshield Pillars & Sun Visor (leaves front windshield open so seated trucker is clearly visible!)
    self:DrawBox(Vector( 52,  43, 98), ang0, Vector(0.55, 0.55, 4.4), r, g, b)
    self:DrawBox(Vector( 52, -43, 98), ang0, Vector(0.55, 0.55, 4.4), r, g, b)
    self:DrawBox(Vector( 52,   0, 98), ang0, Vector(0.45, 0.35, 4.4), 0.14, 0.15, 0.18) -- Split windshield center post
    self:DrawBox(Vector( 56,   0, 121), Angle(16, 0, 0), Vector(1.1, 7.6, 0.32), 0.78, 0.80, 0.84) -- Chrome sun visor

    -- Side Mirrors
    self:DrawBox(Vector( 46,  54, 94), ang0, Vector(0.35, 0.45, 1.9), 0.78, 0.80, 0.84)
    self:DrawBox(Vector( 46, -54, 94), ang0, Vector(0.35, 0.45, 1.9), 0.78, 0.80, 0.84)

    -- Twin Chrome Side Diesel Fuel Tanks + Side Steps
    self:DrawBox(Vector(  4,  45, 32), ang0, Vector( 6.8, 1.6, 1.6), 0.76, 0.78, 0.82)
    self:DrawBox(Vector(  4, -45, 32), ang0, Vector( 6.8, 1.6, 1.6), 0.76, 0.78, 0.82)

    -- Twin Tall Chrome Vertical Exhaust Smokestacks behind the cab!
    self:DrawBox(Vector(-40,  46, 94), ang0, Vector(0.65, 0.65, 9.6), 0.82, 0.84, 0.88)
    self:DrawBox(Vector(-40, -46, 94), ang0, Vector(0.65, 0.65, 9.6), 0.82, 0.84, 0.88)

    -- Roof Dual Air-Horn Trumpets
    self:DrawBox(Vector( 34,  24, 129), ang0, Vector(2.4, 0.35, 0.35), 0.84, 0.86, 0.90)
    self:DrawBox(Vector( 34, -24, 129), ang0, Vector(2.4, 0.35, 0.35), 0.84, 0.86, 0.90)

    -- Subtle diesel exhaust smoke puff from the twin stacks
    if now >= (self.NextSmokePuff or 0) and math.abs(spd) > 40 then
        local hornBoost = now < (self:GetHornUntil() or 0)
        self.NextSmokePuff = now + (hornBoost and 0.08 or 0.18)
        local emitter = ParticleEmitter(self:GetPos())
        if emitter then
            for _, sideY in ipairs({ 46, -46 }) do
                local p = emitter:Add("particle/smokesprites_000" .. math.random(1, 6), self:LocalToWorld(Vector(-40, sideY, 152)))
                if p then
                    p:SetVelocity(Vector(math.Rand(-18, 18), math.Rand(-18, 18), math.Rand(65, 115)))
                    p:SetDieTime(math.Rand(0.7, 1.25))
                    p:SetStartAlpha(hornBoost and 120 or 75)
                    p:SetEndAlpha(0)
                    p:SetStartSize(7)
                    p:SetEndSize(28)
                    p:SetColor(38, 38, 42)
                end
            end
            emitter:Finish()
        end
    end

    render.SetColorModulation(1, 1, 1)
    render.MaterialOverride(nil)
end

function ENT:DrawTranslucent()
    render.SetMaterial(GlowMat)
    local honking = CurTime() < (self:GetHornUntil() or 0)
    local headSz  = honking and 54 or 38

    local engineRunning = (not self:GetDriverDead()) or self:GetNWBool("TBMG_PlayerDriven", false)
    -- Bright Dual Semi Headlights (off when driver is dead and unoccupied)
    if engineRunning then
        render.DrawSprite(self:LocalToWorld(Vector(154,  38, 42)), headSz, headSz, Color(255, 248, 215, 235))
        render.DrawSprite(self:LocalToWorld(Vector(154, -38, 42)), headSz, headSz, Color(255, 248, 215, 235))
    end

    -- 5 Classic Amber Cab Roof Clearance Marker Lights
    local ambSz = honking and 24 or 16
    for _, my in ipairs({ -30, -15, 0, 15, 30 }) do
        render.DrawSprite(self:LocalToWorld(Vector(55, my, 126)), ambSz, ambSz, Color(255, 175, 35, 220))
    end

    -- Rear Frame Red Tail/Marker Lights
    local braking = self:GetNWBool("TBMG_Braking", false)
    local tSz = braking and 34 or 22
    render.DrawSprite(self:LocalToWorld(Vector(-118,  34, 34)), tSz, tSz, Color(255, 35, 30, braking and 245 or 195))
    render.DrawSprite(self:LocalToWorld(Vector(-118, -34, 34)), tSz, tSz, Color(255, 35, 30, braking and 245 or 195))

    -- Blinking Amber Front & Side Turn Signals (+Y = LEFT, -Y = RIGHT)
    local sig = self:GetNWInt("TBMG_TurnSignal", 0)
    if sig > 0 and (math.floor(CurTime() * 2.7) % 2 == 0) then
        local amb = Color(255, 168, 20, 245)
        if sig == 1 or sig == 3 then
            render.DrawSprite(self:LocalToWorld(Vector(154,  44, 46)), 34, 34, amb)
            render.DrawSprite(self:LocalToWorld(Vector( 45,  54, 48)), 24, 24, amb)
        end
        if sig == 2 or sig == 3 then
            render.DrawSprite(self:LocalToWorld(Vector(154, -44, 46)), 34, 34, amb)
            render.DrawSprite(self:LocalToWorld(Vector( 45, -54, 48)), 24, 24, amb)
        end
    end
end
