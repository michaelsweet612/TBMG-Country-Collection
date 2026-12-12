--[[===========================================================================
    TBMG Street Cars, NYPD-Style MCPD Police Fleet, Vans, & BearCat SWAT Renderer
    ---------------------------------------------------------------------------
    Replaces the rusty HL2 dune-buggy visual frame completely on the client
    with realistic, properly proportioned vehicles using spinning & steering
    full wheel+rim assemblies (`models/props_silo/tire2.mdl`) — matte black on
    ALL MCPD police vehicles — while preserving the 4-wheel suspension chassis!

    NYPD-Inspired MCPD Fleet Liveries (Official Shield Patch + MCPD +
    CONTAIN / PROSECUTION / RESISTING):
      • `police`           — White & Royal Blue MCPD Patrol Cruiser
      • `crown_vic`        — Classic White & Royal Blue MCPD Crown Vic
      • `foot_explorer`    — White & Royal Blue MCPD Foot Explorer SUV
      • `interceptor`      — White & Royal Blue MCPD Charger Street Interceptor
      • `pink_interceptor` — Bubblegum Pink + NYPD Blue/Gold MCPD Charger (+ dash plushie!)
      • `police_van`       — White & Royal Blue MCPD Police Transport Van
      • `swat_van`         — Matte-Black Armored BearCat MCPD SWAT Truck (+ turret cupola!)
      • `parking_enforce`  — White & Blue MCPD Parking Enforcement (+ Amber/Blue lightbar!)

    Coordinate System of `models/buggy.mdl`:
      +Y = Forward (nose/front bumper at +102, rear bumper at -106)
      +X = Right   (right side at +40, left/driver side at -40)
      +Z = Up      (ground at 0)
===========================================================================--]]

if not CLIENT then return end

TBMG_JEEP_BODY = TBMG_JEEP_BODY or {}

local GlowMat      = Material("sprites/light_glow02_add")
local WhiteMat     = Material("models/debug/debugwhite")
local MCPDBadgeMat = Material("tbmg/mcpd_badge.png", "smooth")

local WHEEL_MODEL          = "models/props_silo/tire2.mdl"
local WHEEL_MODEL_FALLBACK = "models/props_vehicles/tire001c_car.mdl"
util.PrecacheModel(WHEEL_MODEL)

-- Crisp bold NYPD-style 3D2D livery fonts (rendered in DrawTranslucent!)
surface.CreateFont("TBMG_MCPD_DoorBig", {
    font      = "Arial Black",
    size      = 84,
    weight    = 900,
    antialias = true,
})

surface.CreateFont("TBMG_MCPD_DoorMed", {
    font      = "Arial Black",
    size      = 54,
    weight    = 900,
    antialias = true,
})

surface.CreateFont("TBMG_MCPD_Motto", {
    font      = "Trebuchet MS",
    size      = 27,
    weight    = 900,
    antialias = true,
})

-- Tall condensed heavy face used for the big "MCPD" door lettering (matches the reference photos)
surface.CreateFont("TBMG_MCPD_DoorBig", {
    font      = "Impact",
    size      = 104,
    weight    = 500,
    antialias = true,
})

surface.CreateFont("TBMG_MCPD_Impact", {
    font      = "Impact",
    size      = 104,
    weight    = 500,
    antialias = true,
})

surface.CreateFont("TBMG_MCPD_Fender", {
    font      = "Arial Black",
    size      = 32,
    weight    = 900,
    antialias = true,
})

surface.CreateFont("TBMG_MCPD_Rear", {
    font      = "Arial Black",
    size      = 42,
    weight    = 900,
    antialias = true,
})

surface.CreateFont("TBMG_Coroner_Slogan", {
    font      = "Trebuchet MS",
    size      = 24,
    weight    = 800,
    italic    = true,
    antialias = true,
})

local function EnsureClientAssets(ent, driverModel, hasDriver)
    if not IsValid(ent.PartCube) then
        ent.PartCube = ClientsideModel("models/hunter/blocks/cube025x025x025.mdl", RENDERGROUP_OPAQUE)
        if IsValid(ent.PartCube) then
            ent.PartCube:SetNoDraw(true)
            ent.PartCube:SetMaterial("models/debug/debugwhite")
        end
    end
    if not IsValid(ent.TireMdl) then
        local useSilo = util.IsValidModel(WHEEL_MODEL)
        ent.UsingSiloTire = useSilo
        ent.TireMdl = ClientsideModel(useSilo and WHEEL_MODEL or WHEEL_MODEL_FALLBACK, RENDERGROUP_OPAQUE)
        if IsValid(ent.TireMdl) then
            ent.TireMdl:SetNoDraw(true)
        end
    end
    if hasDriver and not IsValid(ent.DriverMdl) then
        -- Seated driver: models without a driving/sitting animation would T-pose, so fall back to a player model
        local function TrySeat(mdl)
            for _, name in ipairs({ "drive_jeep", "drive_airboat", "sit_rollercoaster", "sit" }) do
                local seq = mdl:LookupSequence(name)
                if seq and seq >= 0 then
                    mdl:ResetSequence(seq)
                    mdl:SetCycle(0.5)
                    return true
                end
            end
            return false
        end
        ent.DriverMdl = ClientsideModel(driverModel or "models/player/police.mdl", RENDERGROUP_OPAQUE)
        if IsValid(ent.DriverMdl) and not TrySeat(ent.DriverMdl) then
            ent.DriverMdl:Remove()
            ent.DriverMdl = ClientsideModel("models/player/police.mdl", RENDERGROUP_OPAQUE)
            if IsValid(ent.DriverMdl) then TrySeat(ent.DriverMdl) end
        end
        if IsValid(ent.DriverMdl) then
            ent.DriverMdl:SetNoDraw(true)
        end
    end
    if hasDriver and not IsValid(ent.WheelMdl) then
        ent.WheelMdl = ClientsideModel("models/props_vehicles/carparts_wheel01a.mdl", RENDERGROUP_OPAQUE)
        if IsValid(ent.WheelMdl) then ent.WheelMdl:SetNoDraw(true) end
    end
end

local function DrawBox(cube, ent, localPos, localAng, scaleVec, r, g, b)
    if not IsValid(cube) then return end
    local m = Matrix()
    m:Scale(scaleVec)
    cube:SetPos(ent:LocalToWorld(localPos))
    cube:SetAngles(ent:LocalToWorldAngles(localAng))
    cube:EnableMatrix("RenderMultiply", m)
    render.SetColorModulation(r, g, b)
    cube:DrawModel()
end

local function DrawCarWheel(tire, ent, localPos, isRight, steerDeg, spinDeg, scaleXY, scaleZ, isBlack, usingSiloTire)
    if not IsValid(tire) then return end
    local m = Matrix()
    if usingSiloTire ~= false then
        -- `models/props_silo/tire2.mdl` is a full wheel+rim lying flat:
        --   Raw diameter = 46.55 (R = 23.28), tread width = 15.25 (Z = 0.25..15.5, center Z = 7.88),
        --   outer steel rim & lug-nut hub faces +Z!
        local sxy = scaleXY or 0.69
        local sz  = scaleZ or (sxy * 0.88)
        m:Scale(Vector(sxy, sxy, sz))
        tire:EnableMatrix("RenderMultiply", m)

        local localAng = Angle(0, isRight and -spinDeg or spinDeg, 0)
        localAng:RotateAroundAxis(Vector(0, 1, 0), isRight and 90 or -90)
        if steerDeg ~= 0 then
            localAng:RotateAroundAxis(Vector(0, 0, 1), steerDeg)
        end
        local outAxis = localAng:Up()
        tire:SetPos(ent:LocalToWorld(localPos - outAxis * (7.88 * sz)))
        tire:SetAngles(ent:LocalToWorldAngles(localAng))
    else
        local sc = (scaleXY or 0.69) * (23.28 / 13.91)
        m:Scale(Vector(sc * 1.15, sc, sc))
        tire:EnableMatrix("RenderMultiply", m)
        tire:SetPos(ent:LocalToWorld(localPos))
        tire:SetAngles(ent:LocalToWorldAngles(Angle(0, steerDeg, -spinDeg)))
    end

    if isBlack then
        render.SetColorModulation(0.14, 0.14, 0.16)
    else
        render.SetColorModulation(1, 1, 1)
    end
    tire:DrawModel()
    render.SetColorModulation(1, 1, 1)
end

local function UpdateWheelState(ent)
    local dt = FrameTime()
    local steer = ent:GetNWFloat("TBMG_Steer", 0)
    ent.ClientSteer = Lerp(math.min(1, dt * 10), ent.ClientSteer or 0, steer)

    local nose = -ent:GetRight()
    nose.z = 0
    if nose:LengthSqr() > 0.01 then nose:Normalize() end
    local vel = ent:GetVelocity()
    local fwdSpd = vel.x * nose.x + vel.y * nose.y
    ent.WheelSpinDeg = ((ent.WheelSpinDeg or 0) + (fwdSpd * dt / 16.0) * (180 / math.pi)) % 360
    return ent.ClientSteer, ent.WheelSpinDeg
end

local function DrawSeatedDriver(ent, seatOffset, wheelOffset, dt, showDriver)
    if showDriver and not ent:GetNWBool("TBMG_PlayerDriven", false) and IsValid(ent.DriverMdl) then
        ent.DriverMdl:SetPoseParameter("vehicle_steer", -(ent.ClientSteer or 0))
        ent.DriverMdl:FrameAdvance(dt)
        ent.DriverMdl:SetPos(ent:LocalToWorld(seatOffset))
        ent.DriverMdl:SetAngles(ent:LocalToWorldAngles(Angle(0, 90, 0)))
        render.SetColorModulation(1, 1, 1)
        ent.DriverMdl:DrawModel()
    end
    -- ALWAYS render the rotating steering wheel so player drivers see a real spinning wheel in 1st person!
    if IsValid(ent.WheelMdl) then
        local wm = Matrix()
        wm:Scale(Vector(0.28, 0.28, 0.28))
        ent.WheelMdl:EnableMatrix("RenderMultiply", wm)
        ent.WheelMdl:SetPos(ent:LocalToWorld(wheelOffset))
        ent.WheelMdl:SetAngles(ent:LocalToWorldAngles(Angle(65, 90, -(ent.ClientSteer or 0) * 52)))
        render.SetColorModulation(0.11, 0.12, 0.14)
        ent.WheelMdl:DrawModel()
        render.SetColorModulation(1, 1, 1)
    end
end

-- Sculpted bodies: find where the mirror, sun visors, gauge hood and dash laptop fit BEHIND the real windshield
-- (worked out once per body, then remembered on its spec)
local function CockpitFit(D, dashY, dashZ)
    if D.cockpit then return D.cockpit end
    local c = D.cab
    local function Glass(y) return TBMG_VEHMESH.Meta(D, y).T end
    local function Behind(y, front, zTop)          -- slide a part back until the glass clears its upper front edge
        while y > c.yWT - 6 and Glass(y + front) < zTop + 0.8 do y = y - 0.5 end
        return y
    end
    local mirY = c.yWT + (c.yWB - c.yWT) * 0.30
    D.cockpit = {
        hoodY  = Behind(dashY - 2, 2.4, dashZ + 10.7),
        mdtY   = Behind(dashY - 8, 2.4, dashZ + 15.2),
        mirY   = mirY,
        mirZ   = Glass(mirY + 1.4) - 3.6,
        visorY = c.yWT - 4.4,
        visorZ = c.roof - 1.9,
    }
    return D.cockpit
end

local function DrawCockpitInterior(ent, cube, isVan, isExplorer, isSwat, isEmergencyDash, isLow, D)
    local ang0 = Angle(0, 0, 0)
    render.MaterialOverride(WhiteMat)

    local dashY   = isVan and 46 or (isExplorer and 26 or 22)
    local dashZ   = isVan and 47 or (isExplorer and 44 or 38)
    local seatY   = isVan and 14 or (isExplorer and -10 or -15)
    local seatZ   = isVan and 29 or (isExplorer and 27 or 21)
    local roofZ   = isVan and 86 or (isExplorer and 76 or 68)
    local mirY    = isVan and 44 or (isExplorer and 16 or 12)
    if isSwat then roofZ = 100 end
    if isLow then   -- low-slung sports car (Lamborghini street interceptor): everything sits close to the floor
        dashY, dashZ, seatY, seatZ, roofZ, mirY = 26, 31, -12, 10, 56, 10
    end
    local cabW    = isVan and 6.4 or 6.0
    local fit     = D and D.cab and CockpitFit(D, dashY, dashZ) or nil
    local hoodY   = fit and fit.hoodY or (dashY - 2)
    local mdtY    = fit and fit.mdtY or (dashY - 8)

    -- Interior cabin floor mat + lower firewall
    DrawBox(cube, ent, Vector(0, seatY + 12, seatZ - 9), ang0, Vector(cabW, 5.4, 0.22), 0.12, 0.13, 0.15)

    -- Full textured matte-charcoal dashboard + upper glare hood
    DrawBox(cube, ent, Vector(0, dashY, dashZ), ang0, Vector(cabW, 1.35, 1.25), 0.14, 0.15, 0.18)
    DrawBox(cube, ent, Vector(-16, hoodY, dashZ + 7.2), ang0, Vector(2.1, 0.40, 0.58), 0.10, 0.11, 0.14)

    -- Illuminated Instrument Cluster (Speedometer + Tachometer glowing cyan/emerald dials!)
    DrawBox(cube, ent, Vector(-16, hoodY - 2.6, dashZ + 7.2), ang0, Vector(1.85, 0.08, 0.42), 0.05, 0.08, 0.12)
    DrawBox(cube, ent, Vector(-20, hoodY - 3.0, dashZ + 7.2), ang0, Vector(0.50, 0.06, 0.30), 0.12, 0.78, 0.92)
    DrawBox(cube, ent, Vector(-12, hoodY - 3.0, dashZ + 7.2), ang0, Vector(0.50, 0.06, 0.30), 0.16, 0.88, 0.48)

    -- Steering column shaft connecting dash to steering wheel
    DrawBox(cube, ent, Vector(-16, dashY - 6, dashZ + 3.0), Angle(0, 0, 22), Vector(0.32, 1.15, 0.32), 0.10, 0.11, 0.13)

    -- Center Console + Automatic Gear Shifter & Silver Knob + Infotainment Screen
    DrawBox(cube, ent, Vector(0, seatY + 14, seatZ + 6), ang0, Vector(1.15, 4.0, 1.15), 0.12, 0.13, 0.16)
    DrawBox(cube, ent, Vector(0, seatY + 19, seatZ + 14.5), Angle(0, 0, -10), Vector(0.14, 0.14, 0.78), 0.22, 0.24, 0.28)
    DrawBox(cube, ent, Vector(0, seatY + 20, seatZ + 19.2), ang0, Vector(0.34, 0.34, 0.26), 0.68, 0.70, 0.75)

    -- Center Dashboard Radio / Police MDT Laptop Screen
    if isEmergencyDash then
        -- Glowing Police / EMS Mobile Data Terminal (MDT) mounted on center dash!
        DrawBox(cube, ent, Vector(6, mdtY, dashZ + 9.2), Angle(0, -18, 12), Vector(1.25, 0.14, 0.95), 0.10, 0.12, 0.15)
        DrawBox(cube, ent, Vector(5.7, mdtY - 0.7, dashZ + 9.4), Angle(0, -18, 12), Vector(1.08, 0.06, 0.76), 0.14, 0.56, 0.95)
    else
        -- Civilian infotainment display + AC vents
        DrawBox(cube, ent, Vector(2, dashY - 8.2, dashZ + 3.6), ang0, Vector(1.25, 0.08, 0.52), 0.10, 0.36, 0.62)
    end

    -- Front Passenger Seat + Driver & Passenger Backrests & Headrests
    DrawBox(cube, ent, Vector( 17, seatY, seatZ + 2), ang0, Vector(1.75, 1.65, 0.52), 0.18, 0.19, 0.22)
    DrawBox(cube, ent, Vector( 17, seatY - 9, seatZ + 14), Angle(0, 0, -10), Vector(1.70, 0.45, 2.0), 0.18, 0.19, 0.22)
    DrawBox(cube, ent, Vector( 17, seatY - 11, seatZ + 28), ang0, Vector(0.95, 0.36, 0.65), 0.16, 0.17, 0.20)
    DrawBox(cube, ent, Vector(-16, seatY - 10, seatZ + 13), Angle(0, 0, -10), Vector(1.70, 0.45, 1.9), 0.18, 0.19, 0.22)

    -- Interior Door Armrest Trim Panels (Left & Right)
    local doorX = isVan and 37.5 or 36.5
    DrawBox(cube, ent, Vector(-doorX, seatY + 6, seatZ + 12), ang0, Vector(0.28, 3.8, 0.36), 0.16, 0.17, 0.20)
    DrawBox(cube, ent, Vector( doorX, seatY + 6, seatZ + 12), ang0, Vector(0.28, 3.8, 0.36), 0.16, 0.17, 0.20)

    -- Rearview Mirror + Sun Visors hanging from Upper Windshield Header
    if fit and not isSwat then
        DrawBox(cube, ent, Vector(0, fit.mirY - 0.4, fit.mirZ + 2.0), ang0, Vector(0.12, 0.12, 0.30), 0.10, 0.11, 0.13)
        DrawBox(cube, ent, Vector(0, fit.mirY, fit.mirZ), ang0, Vector(1.00, 0.18, 0.30), 0.12, 0.13, 0.16)
        DrawBox(cube, ent, Vector(0, fit.mirY - 1.1, fit.mirZ), ang0, Vector(0.90, 0.04, 0.22), 0.68, 0.74, 0.80)
        DrawBox(cube, ent, Vector(-15, fit.visorY, fit.visorZ), ang0, Vector(1.45, 0.50, 0.08), 0.24, 0.25, 0.28)
        DrawBox(cube, ent, Vector( 15, fit.visorY, fit.visorZ), ang0, Vector(1.45, 0.50, 0.08), 0.24, 0.25, 0.28)
    elseif not isSwat then
        DrawBox(cube, ent, Vector(0, mirY, roofZ - 4.5), ang0, Vector(0.12, 0.12, 0.55), 0.10, 0.11, 0.13)
        DrawBox(cube, ent, Vector(0, mirY, roofZ - 7.5), ang0, Vector(1.15, 0.18, 0.34), 0.12, 0.13, 0.16)
        DrawBox(cube, ent, Vector(0, mirY - 0.9, roofZ - 7.5), ang0, Vector(1.02, 0.04, 0.24), 0.68, 0.74, 0.80)
        DrawBox(cube, ent, Vector(-16, mirY + 2, roofZ - 2.2), ang0, Vector(1.55, 0.55, 0.10), 0.24, 0.25, 0.28)
        DrawBox(cube, ent, Vector( 16, mirY + 2, roofZ - 2.2), ang0, Vector(1.55, 0.55, 0.10), 0.24, 0.25, 0.28)
    end

    render.SetColorModulation(1, 1, 1)
    render.MaterialOverride(nil)
end

-- NYPD Royal Blue & Gold Trim Palette Constants
local NYPD_BLUE_R, NYPD_BLUE_G, NYPD_BLUE_B = 0.06, 0.34, 0.78
local NYPD_GOLD_R, NYPD_GOLD_G, NYPD_GOLD_B = 0.92, 0.76, 0.24

function TBMG_JEEP_BODY.DrawFilledJeep(ent, variant, bodyCol, driverModel, hasDriver, sirenOn)
    EnsureClientAssets(ent, driverModel, hasDriver)
    if not IsValid(ent.PartCube) then return end

    local dt = FrameTime()
    local steer, spinDeg = UpdateWheelState(ent)
    local steerDeg = steer * 30

    local isSwat       = (variant == "swat_van")
    local isPoliceVan  = (variant == "police_van")
    local isAmbulance  = (variant == "ambulance")
    local isFireTruck  = (variant == "fire_truck")
    local isCoroner    = (variant == "coroner_van")
    local isVan        = (variant == "van" or isSwat or isPoliceVan or isAmbulance or isFireTruck or isCoroner)
    local isExplorer   = (variant == "foot_explorer")
    local isCrownVic   = (variant == "crown_vic")
    local isIntercep   = (variant == "interceptor")
    local isPinkInter  = (variant == "pink_interceptor")
    local isParkingCar = (variant == "parking_enforce")
    local isAnyInter   = isIntercep or isPinkInter
    local isCop        = (variant == "police" or isExplorer or isCrownVic or isAnyInter or isParkingCar)
    local isPoliceWheel = isCop or isSwat or isPoliceVan or isAmbulance or isFireTruck or isCoroner

    -- 1. Spinning & Steering Full Wheel+Rim Assemblies (`models/props_silo/tire2.mdl`, BLACK on all MCPD/EMS vehicles!)
    render.MaterialOverride(nil)
    local wScaleXY = (isSwat or isFireTruck) and 0.80 or (isExplorer and 0.75 or (isVan and 0.73 or 0.69))
    local wScaleZ  = wScaleXY * 0.88
    local wZ       = (isSwat or isFireTruck) and 18.8 or (isExplorer and 17.5 or (isVan and 17.0 or 16.0))
    local wX       = (isVan or isExplorer) and 39.2 or 36.5
    local wFront   = isVan and 66 or 64
    local wRear    = isVan and -68 or -64

    -- The sculpted bodies bring their own wheel meshes (cl_tbmg_vehicle_mesh.lua); the old tire model is the fallback
    local VM = TBMG_VEHMESH and TBMG_VEHMESH.Get(variant)
    if VM and VM.wheels then
        TBMG_VEHMESH.DrawWheels(ent, VM, steerDeg, spinDeg)
    else
        DrawCarWheel(ent.TireMdl, ent, Vector(-wX, wFront, wZ), false, steerDeg, spinDeg, wScaleXY, wScaleZ, isPoliceWheel, ent.UsingSiloTire)
        DrawCarWheel(ent.TireMdl, ent, Vector( wX, wFront, wZ), true,  steerDeg, spinDeg, wScaleXY, wScaleZ, isPoliceWheel, ent.UsingSiloTire)
        DrawCarWheel(ent.TireMdl, ent, Vector(-wX, wRear,  wZ), false, 0,        spinDeg, wScaleXY, wScaleZ, isPoliceWheel, ent.UsingSiloTire)
        DrawCarWheel(ent.TireMdl, ent, Vector( wX, wRear,  wZ), true,  0,        spinDeg, wScaleXY, wScaleZ, isPoliceWheel, ent.UsingSiloTire)
    end

    -- 2. Seated NPC Driver + ALWAYS-Visible Rotating Steering Wheel & Detailed Cockpit Interior!
    local isEmergencyDash = isCop or isSwat or isPoliceVan or isAmbulance or isFireTruck or isCoroner
    if isVan then
        DrawSeatedDriver(ent, Vector(-16, 18, 28), Vector(-16, 36, 52), dt, hasDriver)
    elseif isExplorer then
        DrawSeatedDriver(ent, Vector(-15, -8, 27), Vector(-15, 12, 49), dt, hasDriver)
    elseif isIntercep then
        DrawSeatedDriver(ent, Vector(-15, -12, 9), Vector(-15, 8, 29), dt, hasDriver)
    else
        DrawSeatedDriver(ent, Vector(-15, -14, 21), Vector(-15, 6, 43), dt, hasDriver)
    end
    DrawCockpitInterior(ent, ent.PartCube, isVan, isExplorer, isSwat, isEmergencyDash, isIntercep, VM and VM.sp or nil)

    local cube = ent.PartCube
    local ang0 = Angle(0, 0, 0)

    -- Authentic Real-Life MCPD Paint Overrides!
    local r, g, b
    if isSwat then
        r, g, b = 0.11, 0.12, 0.14 -- Tactical Matte Charcoal-Black BearCat Armor!
    elseif isCoroner then
        r, g, b = 0.14, 0.15, 0.18 -- Official Dark Slate-Black MCPD Coroner Van!
    elseif isAmbulance then
        r, g, b = 0.96, 0.97, 0.99 -- Gloss EMS Ambulance White!
    elseif isFireTruck then
        r, g, b = 0.82, 0.08, 0.09 -- Bright Fire-Engine Crimson Red!
    elseif isPinkInter then
        r, g, b = 0.96, 0.64, 0.79 -- Image 5 Bubblegum Pink MCPD Charger Interceptor!
    elseif isCop or isPoliceVan then
        r, g, b = 0.95, 0.96, 0.98 -- NYPD Gloss White across all MCPD Police Vehicles!
    else
        r = (bodyCol and bodyCol.r or 30) / 255
        g = (bodyCol and bodyCol.g or 36) / 255
        b = (bodyCol and bodyCol.b or 52) / 255
    end

    -- New sculpted body shell (cl_tbmg_vehicle_mesh.lua). While it is still being built in the
    -- background (or if it ever fails) the old block body below is used as a fallback.
    render.MaterialOverride(WhiteMat)

    if VM then
        render.MaterialOverride(nil)
        TBMG_VEHMESH.Draw(ent, VM, variant, r, g, b, sirenOn)
        TBMG_VEHMESH.DrawGlass(ent, VM)
    elseif isSwat then
        -- ====================================================================
        -- REDESIGNED MCPD SWAT VAN — MATTE-BLACK ARMORED BEARCAT (IMAGE 6!)
        --   • Angular raised armored engine hood + slotted tactical grille
        --   • Steeply sloped 2-pane armored windshield + wipers
        --   • Integrated heavy steel ram bullbar + quad strobe pods
        --   • Circular roof turret cupola hatch + roof rails + steel running boards
        --   • Recessed armored troop-bay gun-slit windows + bright-blue SWAT livery!
        -- ====================================================================
        local flashRed = (math.floor(CurTime() * 9.0) % 2 == 0)

        -- Heavy armored underbody chassis & raised ground clearance
        DrawBox(cube, ent, Vector(0, -2, 22), ang0, Vector(6.4, 16.6, 0.95), 0.07, 0.08, 0.09)
        -- Angular raised BearCat armored hood + center hood louver scoop + grab handles
        DrawBox(cube, ent, Vector(0, 72, 45), Angle(0, 0, -6), Vector(6.6, 5.4, 2.5), r, g, b)
        DrawBox(cube, ent, Vector(0, 76, 59.5), Angle(0, 0, -6), Vector(2.4, 3.6, 0.42), 0.08, 0.09, 0.11)
        DrawBox(cube, ent, Vector(-32, 66, 60.5), ang0, Vector(0.18, 2.2, 0.22), 0.18, 0.19, 0.22)
        DrawBox(cube, ent, Vector( 32, 66, 60.5), ang0, Vector(0.18, 2.2, 0.22), 0.18, 0.19, 0.22)

        -- Heavy slotted matte-black tactical BearCat grille & stacked quad headlights + amber markers
        DrawBox(cube, ent, Vector(0, 103.5, 42), ang0, Vector(5.8, 0.55, 2.45), 0.06, 0.07, 0.08)
        for gz = 34, 50, 5 do
            DrawBox(cube, ent, Vector(0, 105.0, gz), ang0, Vector(4.2, 0.20, 0.22), 0.15, 0.16, 0.19)
        end
        DrawBox(cube, ent, Vector(-31, 104.0, 44), ang0, Vector(0.95, 0.35, 0.62), 0.88, 0.92, 0.98)
        DrawBox(cube, ent, Vector( 31, 104.0, 44), ang0, Vector(0.95, 0.35, 0.62), 0.88, 0.92, 0.98)
        DrawBox(cube, ent, Vector(-31, 104.0, 36), ang0, Vector(0.95, 0.35, 0.55), 0.86, 0.90, 0.96)
        DrawBox(cube, ent, Vector( 31, 104.0, 36), ang0, Vector(0.95, 0.35, 0.55), 0.86, 0.90, 0.96)
        DrawBox(cube, ent, Vector(-38, 103.0, 40), ang0, Vector(0.32, 0.32, 1.35), 0.95, 0.56, 0.08)
        DrawBox(cube, ent, Vector( 38, 103.0, 40), ang0, Vector(0.32, 0.32, 1.35), 0.95, 0.56, 0.08)

        -- Massive angular steel BearCat front & rear bumpers + integrated ram pushbar
        DrawBox(cube, ent, Vector(0,  106, 24), ang0, Vector(7.5, 1.35, 1.40), 0.08, 0.09, 0.10)
        DrawBox(cube, ent, Vector(0, -108, 24), ang0, Vector(7.5, 1.15, 1.30), 0.08, 0.09, 0.10)
        DrawBox(cube, ent, Vector(-20, 113, 39), ang0, Vector(0.55, 0.50, 2.85), 0.10, 0.11, 0.13)
        DrawBox(cube, ent, Vector( 20, 113, 39), ang0, Vector(0.55, 0.50, 2.85), 0.10, 0.11, 0.13)
        DrawBox(cube, ent, Vector(  0, 115, 48), ang0, Vector(3.8, 0.40, 0.42), 0.12, 0.13, 0.15)
        DrawBox(cube, ent, Vector(  0, 115, 30), ang0, Vector(3.8, 0.40, 0.42), 0.12, 0.13, 0.15)
        DrawBox(cube, ent, Vector(  0, 114, 39), ang0, Vector(2.4, 0.32, 1.60), 0.08, 0.09, 0.11) -- Center ram shield plate
        -- Integrated LED strobe pods on ram bullbar
        local rPod = sirenOn and (flashRed and 1.0 or 0.22) or 0.42
        local bPod = sirenOn and ((not flashRed) and 1.0 or 0.22) or 0.42
        DrawBox(cube, ent, Vector(-11, 116.5, 48), ang0, Vector(0.85, 0.22, 0.28), 0.06, 0.22, bPod)
        DrawBox(cube, ent, Vector( 11, 116.5, 48), ang0, Vector(0.85, 0.22, 0.28), rPod, 0.06, 0.06)

        -- Main Armored Troop Hull + Angular Wheel-Arch Armor Flares
        DrawBox(cube, ent, Vector(0, -34, 56), ang0, Vector(7.2, 12.6, 5.7), r, g, b)
        DrawBox(cube, ent, Vector(-40, 20, 38), ang0, Vector(0.58, 5.8, 2.7), r, g, b)
        DrawBox(cube, ent, Vector( 40, 20, 38), ang0, Vector(0.58, 5.8, 2.7), r, g, b)
        -- Bold angular armored fender flares framing the oversized black wheels
        for _, fy in ipairs({ 66, -68 }) do
            DrawBox(cube, ent, Vector(-44.0, fy, 42), ang0, Vector(0.45, 4.0, 0.52), 0.08, 0.09, 0.10)
            DrawBox(cube, ent, Vector( 44.0, fy, 42), ang0, Vector(0.45, 4.0, 0.52), 0.08, 0.09, 0.10)
        end

        -- Steeply Sloped Armored Two-Pane Windshield Frame + Center Armored Divider + Heavy Mirrors
        DrawBox(cube, ent, Vector(0, -18, 90), ang0, Vector(6.9, 14.4, 0.55), 0.09, 0.10, 0.12)
        DrawBox(cube, ent, Vector(-39, 46, 72), Angle(0, 0, -28), Vector(0.60, 0.65, 3.6), r, g, b)
        DrawBox(cube, ent, Vector( 39, 46, 72), Angle(0, 0, -28), Vector(0.60, 0.65, 3.6), r, g, b)
        DrawBox(cube, ent, Vector(  0, 46, 72), Angle(0, 0, -28), Vector(0.42, 0.55, 3.5), 0.07, 0.08, 0.10) -- Armored split-pane center pillar
        DrawBox(cube, ent, Vector(-47, 42, 62), ang0, Vector(0.42, 0.65, 1.55), 0.12, 0.13, 0.15)
        DrawBox(cube, ent, Vector( 47, 42, 62), ang0, Vector(0.42, 0.65, 1.55), 0.12, 0.13, 0.15)

        -- Brushed-Steel Heavy Side Running Boards (exact Image 6!)
        DrawBox(cube, ent, Vector(-46.8, -6, 18.5), ang0, Vector(0.85, 10.6, 0.30), 0.68, 0.70, 0.74)
        DrawBox(cube, ent, Vector( 46.8, -6, 18.5), ang0, Vector(0.85, 10.6, 0.30), 0.68, 0.70, 0.74)
        DrawBox(cube, ent, Vector(0, -110.5, 18.5), ang0, Vector(6.8, 0.85, 0.30), 0.68, 0.70, 0.74)

        -- Recessed Armored Side Gun-Slit Windows + Rear Double Armored Doors & Slit Windows
        for _, wy in ipairs({ -12, -56 }) do
            DrawBox(cube, ent, Vector(-43.4, wy, 75), ang0, Vector(0.16, 2.35, 1.05), 0.04, 0.05, 0.07)
            DrawBox(cube, ent, Vector( 43.4, wy, 75), ang0, Vector(0.16, 2.35, 1.05), 0.04, 0.05, 0.07)
            -- Small gun-port hatch beneath each slit window
            DrawBox(cube, ent, Vector(-43.4, wy, 63), ang0, Vector(0.16, 0.85, 0.95), 0.16, 0.17, 0.20)
            DrawBox(cube, ent, Vector( 43.4, wy, 63), ang0, Vector(0.16, 0.85, 0.95), 0.16, 0.17, 0.20)
        end
        DrawBox(cube, ent, Vector(0, -109.6, 58), ang0, Vector(0.24, 0.18, 5.2), 0.06, 0.07, 0.08)
        DrawBox(cube, ent, Vector(-18, -109.5, 75), ang0, Vector(2.2, 0.16, 1.05), 0.04, 0.05, 0.07)
        DrawBox(cube, ent, Vector( 18, -109.5, 75), ang0, Vector(2.2, 0.16, 1.05), 0.04, 0.05, 0.07)

        -- Circular Roof Tactical Turret Cupola Hatch + Roof Rails + Tactical Whip Antennas!
        DrawBox(cube, ent, Vector(0, -24, 96.5), Angle(0,  0, 0), Vector(3.2, 3.2, 0.95), 0.13, 0.14, 0.17)
        DrawBox(cube, ent, Vector(0, -24, 96.5), Angle(0, 45, 0), Vector(3.2, 3.2, 0.95), 0.13, 0.14, 0.17)
        DrawBox(cube, ent, Vector(0, -24, 102.0), Angle(0,  0, 0), Vector(2.7, 2.7, 0.30), 0.18, 0.19, 0.22)
        DrawBox(cube, ent, Vector(0, -24, 102.0), Angle(0, 45, 0), Vector(2.7, 2.7, 0.30), 0.18, 0.19, 0.22)
        -- Roof perimeter grab rails & twin tactical radio antennas
        DrawBox(cube, ent, Vector(-36, -34, 95.5), ang0, Vector(0.22, 11.4, 0.22), 0.18, 0.19, 0.22)
        DrawBox(cube, ent, Vector( 36, -34, 95.5), ang0, Vector(0.22, 11.4, 0.22), 0.18, 0.19, 0.22)
        DrawBox(cube, ent, Vector(-24, -76, 110), ang0, Vector(0.06, 0.06, 3.0), 0.16, 0.17, 0.20)
        DrawBox(cube, ent, Vector( 24, -76, 110), ang0, Vector(0.06, 0.06, 3.0), 0.16, 0.17, 0.20)

        -- Front Tactical Blue/White/Red Roof LED Lightbar + Corner Work Floodlights!
        DrawBox(cube, ent, Vector(  0, 32, 93.2), ang0, Vector(5.4, 0.95, 0.24), 0.08, 0.09, 0.11)
        DrawBox(cube, ent, Vector(-16, 32, 95.6), ang0, Vector(1.9, 0.82, 0.40), 0.06, 0.22, bPod) -- Blue driver side
        DrawBox(cube, ent, Vector(  0, 32, 95.6), ang0, Vector(0.85, 0.82, 0.40), 0.92, 0.95, 1.00)
        DrawBox(cube, ent, Vector( 16, 32, 95.6), ang0, Vector(1.9, 0.82, 0.40), rPod, 0.06, 0.06) -- Red passenger side
        -- Corner roof floodlight pods
        DrawBox(cube, ent, Vector(-34, 34, 95.8), ang0, Vector(0.55, 0.55, 0.48), 0.14, 0.15, 0.17)
        DrawBox(cube, ent, Vector( 34, 34, 95.8), ang0, Vector(0.55, 0.55, 0.48), 0.14, 0.15, 0.17)

    elseif isVan then
        -- ====================================================================
        -- FULL-SIZE NYPD-STYLE MCPD POLICE VAN (IMAGE 3!) OR CIVILIAN CARGO VAN
        -- ====================================================================
        DrawBox(cube, ent, Vector(0,  0, 22), ang0, Vector(6.2, 16.4, 0.9), 0.08, 0.09, 0.11)
        -- Short sloped front nose / engine hood
        DrawBox(cube, ent, Vector(0, 74, 38), Angle(0, 0, -9), Vector(7.0, 4.6, 2.5), r, g, b)
        -- Front grille & heavy bumper (Image 3 Express Van black front grille + amber lower turn bars!)
        DrawBox(cube, ent, Vector(0, 102, 34), ang0, Vector(5.4, 0.45, 1.55), isPoliceVan and 0.10 or 0.22, isPoliceVan and 0.11 or 0.24, isPoliceVan and 0.13 or 0.28)
        DrawBox(cube, ent, Vector(0, 105, 22), ang0, Vector(7.4, 1.1, 1.1), 0.11, 0.12, 0.14)
        DrawBox(cube, ent, Vector(0, -108, 22), ang0, Vector(7.4, 1.0, 1.1), 0.11, 0.12, 0.14)

        if isPoliceVan then
            -- Iconic square headlights + wide amber parking lights underneath (Image 3!)
            DrawBox(cube, ent, Vector(-30, 102.6, 38), ang0, Vector(1.15, 0.30, 0.72), 0.94, 0.96, 1.00)
            DrawBox(cube, ent, Vector( 30, 102.6, 38), ang0, Vector(1.15, 0.30, 0.72), 0.94, 0.96, 1.00)
            DrawBox(cube, ent, Vector(-30, 102.6, 30.5), ang0, Vector(1.25, 0.30, 0.42), 0.96, 0.62, 0.08)
            DrawBox(cube, ent, Vector( 30, 102.6, 30.5), ang0, Vector(1.25, 0.30, 0.42), 0.96, 0.62, 0.08)
        end

        -- Main tall van rear cargo/troop bay (ends cleanly behind the front cab seats at y = -10 so 1st-person cab is 100% open!)
        DrawBox(cube, ent, Vector(0, -60, 54), ang0, Vector(7.2, 8.2, 5.8), r, g, b)
        -- Cab lower doors & rear B-pillars flanking the open front cab
        DrawBox(cube, ent, Vector(-40, 22, 34), ang0, Vector(0.55, 5.6, 2.3), r, g, b)
        DrawBox(cube, ent, Vector( 40, 22, 34), ang0, Vector(0.55, 5.6, 2.3), r, g, b)
        DrawBox(cube, ent, Vector(-40, -10, 68), ang0, Vector(0.55, 0.70, 3.2), r, g, b)
        DrawBox(cube, ent, Vector( 40, -10, 68), ang0, Vector(0.55, 0.70, 3.2), r, g, b)
        -- Van roof + sleek front windshield frame + black side mirrors
        DrawBox(cube, ent, Vector(0, -16, 89), ang0, Vector(7.0, 14.8, 0.5), r * 0.96, g * 0.96, b * 0.96)
        DrawBox(cube, ent, Vector(-39, 50, 68), Angle(0, 0, -24), Vector(0.5, 0.55, 3.4), r, g, b)
        DrawBox(cube, ent, Vector( 39, 50, 68), Angle(0, 0, -24), Vector(0.5, 0.55, 3.4), r, g, b)
        DrawBox(cube, ent, Vector(-46, 50, 62), ang0, Vector(0.35, 0.5, 1.4), 0.12, 0.13, 0.15)
        DrawBox(cube, ent, Vector( 46, 50, 62), ang0, Vector(0.35, 0.5, 1.4), 0.12, 0.13, 0.15)

        -- Rear double door seam + dark tinted rear door windows + rear taillights
        DrawBox(cube, ent, Vector(0, -109.5, 58), ang0, Vector(0.22, 0.18, 5.2), 0.10, 0.11, 0.13)
        DrawBox(cube, ent, Vector(-18, -109.4, 71), ang0, Vector(2.4, 0.16, 1.8), 0.08, 0.10, 0.14)
        DrawBox(cube, ent, Vector( 18, -109.4, 71), ang0, Vector(2.4, 0.16, 1.8), 0.08, 0.10, 0.14)
        DrawBox(cube, ent, Vector(-38, -109.4, 46), ang0, Vector(0.60, 0.25, 1.8), 0.78, 0.08, 0.08)
        DrawBox(cube, ent, Vector( 38, -109.4, 46), ang0, Vector(0.60, 0.25, 1.8), 0.78, 0.08, 0.08)

        if isPoliceVan then
            local flashRed = (math.floor(CurTime() * 8.5) % 2 == 0)
            -- Heavy black steel wrap-around pushbar bumper (Image 3!)
            DrawBox(cube, ent, Vector(-20, 111, 34), ang0, Vector(0.42, 0.42, 2.5), 0.10, 0.11, 0.13)
            DrawBox(cube, ent, Vector( 20, 111, 34), ang0, Vector(0.42, 0.42, 2.5), 0.10, 0.11, 0.13)
            DrawBox(cube, ent, Vector(  0, 113, 42), ang0, Vector(4.2, 0.32, 0.34), 0.12, 0.13, 0.15)
            DrawBox(cube, ent, Vector(  0, 113, 28), ang0, Vector(4.2, 0.32, 0.34), 0.12, 0.13, 0.15)
            -- Twin NYPD Royal Blue horizontal side stripes running the ENTIRE length of the white van!
            for _, sx in ipairs({ -43.35, 43.35 }) do
                DrawBox(cube, ent, Vector(sx, -14, 53.0), ang0, Vector(0.06, 15.8, 0.32), NYPD_BLUE_R, NYPD_BLUE_G, NYPD_BLUE_B)
                DrawBox(cube, ent, Vector(sx, -24, 28.0), ang0, Vector(0.06, 13.8, 0.30), NYPD_BLUE_R, NYPD_BLUE_G, NYPD_BLUE_B)
                -- Front door vertical handle
                DrawBox(cube, ent, Vector(sx, 12, 50), ang0, Vector(0.14, 0.24, 0.68), 0.10, 0.11, 0.13)
            end
            -- Rear blue lower stripe matching side stripe
            DrawBox(cube, ent, Vector(0, -109.5, 28.0), ang0, Vector(7.0, 0.08, 0.30), NYPD_BLUE_R, NYPD_BLUE_G, NYPD_BLUE_B)
            -- Sleek NYPD Blue/White/Red Roof Lightbar + Whip Antenna!
            DrawBox(cube, ent, Vector(  0, 32, 92.4), ang0, Vector(5.2, 0.92, 0.22), 0.10, 0.11, 0.14)
            local rB = sirenOn and (flashRed and 1.0 or 0.22) or 0.48
            local bB = sirenOn and ((not flashRed) and 1.0 or 0.22) or 0.48
            DrawBox(cube, ent, Vector(-16, 32, 94.8), ang0, Vector(1.9, 0.80, 0.40), 0.06, 0.20, bB) -- Blue left
            DrawBox(cube, ent, Vector(  0, 32, 94.8), ang0, Vector(0.85, 0.80, 0.40), 0.92, 0.95, 1.00)
            DrawBox(cube, ent, Vector( 16, 32, 94.8), ang0, Vector(1.9, 0.80, 0.40), rB, 0.06, 0.06) -- Red right
            DrawBox(cube, ent, Vector(  0, -12, 108), ang0, Vector(0.06, 0.06, 2.8), 0.14, 0.15, 0.18)

        elseif isCoroner then
            -- ================================================================
            -- THE CORONER — Official MCPD Crime Scene & Body Recovery Van
            -- ================================================================
            local flashA = (math.floor(CurTime() * 7.5) % 2 == 0)
            local aBr = sirenOn and (flashA and 1.0 or 0.28) or 0.65
            local wBr = sirenOn and ((not flashA) and 1.0 or 0.30) or 0.72

            -- Front chrome/steel bumper accents + square headlights + amber markers
            DrawBox(cube, ent, Vector(0, 103.0, 34), ang0, Vector(5.2, 0.35, 1.40), 0.18, 0.19, 0.22)
            DrawBox(cube, ent, Vector(-30, 102.6, 38), ang0, Vector(1.15, 0.30, 0.72), 0.94, 0.96, 1.00)
            DrawBox(cube, ent, Vector( 30, 102.6, 38), ang0, Vector(1.15, 0.30, 0.72), 0.94, 0.96, 1.00)
            DrawBox(cube, ent, Vector(-30, 102.6, 30.5), ang0, Vector(1.25, 0.30, 0.42), 0.96, 0.64, 0.08)
            DrawBox(cube, ent, Vector( 30, 102.6, 30.5), ang0, Vector(1.25, 0.30, 0.42), 0.96, 0.64, 0.08)
            -- Rear loading step bumper (for gurney / body recovery loading!)
            DrawBox(cube, ent, Vector(0, -110.4, 19.5), ang0, Vector(7.2, 1.15, 0.36), 0.56, 0.58, 0.62)
            -- Official metallic silver-gold double trim stripes along both sides & rear
            for _, sx in ipairs({ -43.4, 43.4 }) do
                DrawBox(cube, ent, Vector(sx, -16, 49.0), ang0, Vector(0.08, 15.6, 0.24), 0.88, 0.74, 0.26)
                DrawBox(cube, ent, Vector(sx, -24, 28.5), ang0, Vector(0.08, 13.8, 0.30), 0.78, 0.80, 0.85)
                DrawBox(cube, ent, Vector(sx, 12, 50.0), ang0, Vector(0.14, 0.24, 0.68), 0.68, 0.70, 0.74)
            end
            DrawBox(cube, ent, Vector(0, -109.6, 28.5), ang0, Vector(7.0, 0.08, 0.30), 0.88, 0.74, 0.26)
            -- Amber / White Official Coroner Roof Flasher Lightbar!
            DrawBox(cube, ent, Vector(  0, 32, 92.4), ang0, Vector(5.2, 0.92, 0.22), 0.10, 0.11, 0.14)
            DrawBox(cube, ent, Vector(-16, 32, 94.8), ang0, Vector(1.9, 0.80, 0.40), aBr, aBr * 0.64, 0.05) -- Amber left
            DrawBox(cube, ent, Vector(  0, 32, 94.8), ang0, Vector(0.95, 0.80, 0.40), wBr, wBr, wBr)        -- White center
            DrawBox(cube, ent, Vector( 16, 32, 94.8), ang0, Vector(1.9, 0.80, 0.40), aBr, aBr * 0.64, 0.05) -- Amber right

        elseif isAmbulance then
            -- ================================================================
            -- TBMG EMS AMBULANCE (Remodeled Boxy Emergency Van + Red/White Strobes!)
            -- ================================================================
            local flashA = (math.floor(CurTime() * 9.0) % 2 == 0)
            local rBr = sirenOn and (flashA and 1.0 or 0.25) or 0.62
            local wBr = sirenOn and ((not flashA) and 1.0 or 0.32) or 0.78

            -- Raised boxy modular EMS patient compartment + rear aluminum step bumper
            DrawBox(cube, ent, Vector(0, -40, 62), ang0, Vector(7.45, 11.4, 5.4), 0.97, 0.98, 1.00)
            DrawBox(cube, ent, Vector(0, -40, 95.5), ang0, Vector(7.30, 11.2, 0.55), 0.95, 0.96, 0.98)
            DrawBox(cube, ent, Vector(0, -110.5, 19.5), ang0, Vector(7.2, 1.15, 0.35), 0.76, 0.78, 0.82)
            -- Bright chrome front grille + square headlights + amber markers
            DrawBox(cube, ent, Vector(0, 103.0, 34), ang0, Vector(5.2, 0.35, 1.40), 0.78, 0.80, 0.84)
            DrawBox(cube, ent, Vector(-30, 102.6, 38), ang0, Vector(1.15, 0.30, 0.72), 0.96, 0.98, 1.00)
            DrawBox(cube, ent, Vector( 30, 102.6, 38), ang0, Vector(1.15, 0.30, 0.72), 0.96, 0.98, 1.00)
            -- Bold Crimson-Red EMS horizontal stripes along sides & rear + red cab accent!
            for _, sx in ipairs({ -44.95, 44.95 }) do
                DrawBox(cube, ent, Vector(sx, -40, 44.0), ang0, Vector(0.08, 11.4, 0.85), 0.86, 0.08, 0.10)
                DrawBox(cube, ent, Vector(sx, -40, 34.5), ang0, Vector(0.08, 11.4, 0.26), 0.86, 0.08, 0.10)
                DrawBox(cube, ent, Vector(sx, -40, 88.5), ang0, Vector(0.08, 11.2, 0.35), 0.86, 0.08, 0.10)
                -- Side scene strobe pods on upper box corners
                DrawBox(cube, ent, Vector(sx,  16, 88.5), ang0, Vector(0.14, 0.85, 0.42), rBr, 0.08, 0.08)
                DrawBox(cube, ent, Vector(sx, -94, 88.5), ang0, Vector(0.14, 0.85, 0.42), rBr, 0.08, 0.08)
            end
            for _, sx in ipairs({ -43.4, 43.4 }) do
                DrawBox(cube, ent, Vector(sx, 32, 44.0), ang0, Vector(0.08, 5.4, 0.75), 0.86, 0.08, 0.10)
                DrawBox(cube, ent, Vector(sx, 12, 50.0), ang0, Vector(0.14, 0.24, 0.68), 0.10, 0.11, 0.13)
            end
            -- Rear crimson EMS stripe + upper rear red strobe pods
            DrawBox(cube, ent, Vector(0, -109.7, 44.0), ang0, Vector(7.2, 0.08, 0.85), 0.86, 0.08, 0.10)
            DrawBox(cube, ent, Vector(-28, -109.7, 89.5), ang0, Vector(1.1, 0.14, 0.48), rBr, 0.08, 0.08)
            DrawBox(cube, ent, Vector( 28, -109.7, 89.5), ang0, Vector(1.1, 0.14, 0.48), wBr, wBr, wBr)
            -- Front Cab Red/White Roof Lightbar + Front Box Emergency Strobes + Grille Strobes!
            DrawBox(cube, ent, Vector(  0, 32, 92.6), ang0, Vector(5.4, 0.92, 0.22), 0.12, 0.13, 0.15)
            DrawBox(cube, ent, Vector(-17, 32, 95.0), ang0, Vector(1.9, 0.82, 0.42), rBr, 0.06, 0.06)
            DrawBox(cube, ent, Vector(  0, 32, 95.0), ang0, Vector(1.1, 0.82, 0.42), wBr, wBr, wBr)
            DrawBox(cube, ent, Vector( 17, 32, 95.0), ang0, Vector(1.9, 0.82, 0.42), rBr, 0.06, 0.06)
            DrawBox(cube, ent, Vector(-14, 104.2, 34), ang0, Vector(0.72, 0.16, 0.28), rBr, 0.06, 0.06)
            DrawBox(cube, ent, Vector( 14, 104.2, 34), ang0, Vector(0.72, 0.16, 0.28), wBr, wBr, wBr)

        elseif isFireTruck then
            -- ================================================================
            -- TBMG FIRE ENGINE (Fire-Red Heavy Apparatus + Aluminum Roof Ladder!)
            -- ================================================================
            local flashA = (math.floor(CurTime() * 8.5) % 2 == 0)
            local rBr = sirenOn and (flashA and 1.0 or 0.24) or 0.65
            local wBr = sirenOn and ((not flashA) and 1.0 or 0.30) or 0.78

            -- Heavy Chrome Front Bumper + Chrome Slotted Fire-Engine Grille + Quad Headlights
            DrawBox(cube, ent, Vector(0,  106.5, 22), ang0, Vector(7.6, 1.35, 1.25), 0.82, 0.84, 0.88)
            DrawBox(cube, ent, Vector(0, -109.5, 21), ang0, Vector(7.6, 1.10, 1.15), 0.78, 0.80, 0.84)
            DrawBox(cube, ent, Vector(0,  103.0, 36), ang0, Vector(5.4, 0.40, 1.75), 0.80, 0.82, 0.86)
            for gz = 30, 42, 4 do
                DrawBox(cube, ent, Vector(0, 104.4, gz), ang0, Vector(4.8, 0.14, 0.16), 0.18, 0.19, 0.22)
            end
            DrawBox(cube, ent, Vector(-32, 103.0, 38), ang0, Vector(1.15, 0.32, 0.74), 0.96, 0.98, 1.00)
            DrawBox(cube, ent, Vector( 32, 103.0, 38), ang0, Vector(1.15, 0.32, 0.74), 0.96, 0.98, 1.00)
            -- Heavy Fire Apparatus Equipment Body + Brushed-Aluminum Roll-Up Equipment Bay Shutters!
            DrawBox(cube, ent, Vector(0, -38, 60), ang0, Vector(7.55, 11.8, 5.4), 0.82, 0.08, 0.09)
            DrawBox(cube, ent, Vector(0, -38, 93.5), ang0, Vector(7.40, 11.6, 0.50), 0.86, 0.88, 0.92) -- White-trimmed apparatus roof
            for _, sx in ipairs({ -45.5, 45.5 }) do
                -- High-visibility White + Gold reflective fire engine stripes!
                DrawBox(cube, ent, Vector(sx,  10, 45.0), ang0, Vector(0.08, 14.2, 0.58), 0.96, 0.97, 0.99)
                DrawBox(cube, ent, Vector(sx,  10, 41.2), ang0, Vector(0.08, 14.2, 0.24), 0.96, 0.78, 0.12)
                -- Three brushed-silver side equipment compartment roll-up doors!
                for _, by in ipairs({ -4, -44, -84 }) do
                    DrawBox(cube, ent, Vector(sx, by, 54), ang0, Vector(0.14, 2.75, 2.85), 0.74, 0.76, 0.80)
                    DrawBox(cube, ent, Vector(sx, by, 54), ang0, Vector(0.18, 2.55, 0.16), 0.25, 0.27, 0.30)
                    DrawBox(cube, ent, Vector(sx, by, 62), ang0, Vector(0.18, 2.55, 0.16), 0.25, 0.27, 0.30)
                end
            end
            -- Chrome side running boards + Rear reflective yellow/red chevron tailboard!
            DrawBox(cube, ent, Vector(-47.0, -8, 18.5), ang0, Vector(0.80, 10.2, 0.28), 0.78, 0.80, 0.84)
            DrawBox(cube, ent, Vector( 47.0, -8, 18.5), ang0, Vector(0.80, 10.2, 0.28), 0.78, 0.80, 0.84)
            DrawBox(cube, ent, Vector(0, -109.8, 42.0), ang0, Vector(7.2, 0.10, 1.35), 0.96, 0.82, 0.12)
            -- Mounted Aluminum Extension Ladder Rack on the Roof!
            DrawBox(cube, ent, Vector(-20, -34, 98.5), ang0, Vector(0.28, 13.8, 0.45), 0.82, 0.84, 0.88)
            DrawBox(cube, ent, Vector( 20, -34, 98.5), ang0, Vector(0.28, 13.8, 0.45), 0.82, 0.84, 0.88)
            for ly = -104, 34, 16 do
                DrawBox(cube, ent, Vector(0, ly, 98.5), ang0, Vector(3.2, 0.18, 0.22), 0.78, 0.80, 0.84)
            end
            -- Heavy Red/White/Red Fire-Engine Roof Lightbar + Chrome Air Horns + Bumper Strobes!
            DrawBox(cube, ent, Vector(  0, 38, 92.6), ang0, Vector(6.0, 0.95, 0.24), 0.12, 0.13, 0.15)
            DrawBox(cube, ent, Vector(-19, 38, 95.2), ang0, Vector(2.1, 0.84, 0.46), rBr, 0.05, 0.05)
            DrawBox(cube, ent, Vector(  0, 38, 95.2), ang0, Vector(1.1, 0.84, 0.46), wBr, wBr, wBr)
            DrawBox(cube, ent, Vector( 19, 38, 95.2), ang0, Vector(2.1, 0.84, 0.46), rBr, 0.05, 0.05)
            DrawBox(cube, ent, Vector(-26, 56, 91.5), ang0, Vector(0.28, 1.35, 0.28), 0.86, 0.88, 0.92) -- Chrome air horn L
            DrawBox(cube, ent, Vector( 26, 56, 91.5), ang0, Vector(0.28, 1.35, 0.28), 0.86, 0.88, 0.92) -- Chrome air horn R
            DrawBox(cube, ent, Vector(-16, 108.5, 28), ang0, Vector(0.75, 0.18, 0.30), rBr, 0.05, 0.05)
            DrawBox(cube, ent, Vector( 16, 108.5, 28), ang0, Vector(0.75, 0.18, 0.30), wBr, wBr, wBr)
        else
            -- Civilian Van black molding, side windows & sleek roof cargo rails
            DrawBox(cube, ent, Vector(-43.2, -16, 36), ang0, Vector(0.18, 13.8, 0.38), 0.12, 0.12, 0.14)
            DrawBox(cube, ent, Vector( 43.2, -16, 36), ang0, Vector(0.18, 13.8, 0.38), 0.12, 0.12, 0.14)
            DrawBox(cube, ent, Vector(-43.3, -24, 70), ang0, Vector(0.16, 8.6, 1.9), 0.10, 0.13, 0.18)
            DrawBox(cube, ent, Vector( 43.3, -24, 70), ang0, Vector(0.16, 8.6, 1.9), 0.10, 0.13, 0.18)
            DrawBox(cube, ent, Vector(-34, -22, 92.5), ang0, Vector(0.28, 12.2, 0.28), 0.20, 0.21, 0.24)
            DrawBox(cube, ent, Vector( 34, -22, 92.5), ang0, Vector(0.28, 12.2, 0.28), 0.20, 0.21, 0.24)
        end

    elseif isExplorer then
        -- ====================================================================
        -- MCPD "FOOT EXPLORER" — NYPD-STYLE WHITE & ROYAL BLUE INTERCEPTOR SUV!
        -- ====================================================================
        local flashRed = (math.floor(CurTime() * 8.5) % 2 == 0)

        -- High-clearance dark SUV underbody + silver front skid plate
        DrawBox(cube, ent, Vector(0, -2, 21), ang0, Vector(6.4, 16.4, 0.85), 0.08, 0.09, 0.11)
        DrawBox(cube, ent, Vector(0, 99, 17), Angle(0, 0, -22), Vector(4.2, 0.9, 0.25), 0.56, 0.58, 0.62)

        -- Gloss White SUV hood + Blacked-out Interceptor grille + White-trimmed bumper
        DrawBox(cube, ent, Vector(0, 62, 43), Angle(0, 0, -4), Vector(6.9, 6.2, 2.0), r, g, b)
        DrawBox(cube, ent, Vector(0, 101, 41), ang0, Vector(4.6, 0.45, 1.35), 0.10, 0.11, 0.13)
        DrawBox(cube, ent, Vector(0, 102, 43), ang0, Vector(4.4, 0.16, 0.18), 0.28, 0.30, 0.34)
        DrawBox(cube, ent, Vector(0, 102, 38), ang0, Vector(4.4, 0.16, 0.18), 0.28, 0.30, 0.34)
        DrawBox(cube, ent, Vector(0,  102, 27), ang0, Vector(7.2, 1.35, 1.45), r * 0.96, g * 0.96, b * 0.96)
        DrawBox(cube, ent, Vector(0,  103, 19), ang0, Vector(7.2, 1.25, 0.55), 0.11, 0.12, 0.14)
        DrawBox(cube, ent, Vector(0, -104, 26), ang0, Vector(7.2, 1.25, 1.45), r * 0.96, g * 0.96, b * 0.96)
        DrawBox(cube, ent, Vector(0, -105, 19), ang0, Vector(7.2, 1.15, 0.55), 0.11, 0.12, 0.14)

        -- Headlights, rear vertical SUV LED taillights, dual exhausts, & license plate
        DrawBox(cube, ent, Vector(-29,  101, 42), ang0, Vector(1.25, 0.38, 0.72), 0.94, 0.96, 1.0)
        DrawBox(cube, ent, Vector( 29,  101, 42), ang0, Vector(1.25, 0.38, 0.72), 0.94, 0.96, 1.0)
        DrawBox(cube, ent, Vector(-32, -103.5, 48), ang0, Vector(0.85, 0.38, 1.65), 0.78, 0.08, 0.08)
        DrawBox(cube, ent, Vector( 32, -103.5, 48), ang0, Vector(0.85, 0.38, 1.65), 0.78, 0.08, 0.08)
        DrawBox(cube, ent, Vector(  0, -104.5, 39), ang0, Vector(1.30, 0.14, 0.55), 0.90, 0.90, 0.85)
        DrawBox(cube, ent, Vector(-24, -106.0, 18), ang0, Vector(0.36, 0.55, 0.36), 0.74, 0.76, 0.80)
        DrawBox(cube, ent, Vector( 24, -106.0, 18), ang0, Vector(0.36, 0.55, 0.36), 0.74, 0.76, 0.80)

        -- Full Gloss White SUV Body + Twin NYPD Royal Blue Horizontal Stripes!
        DrawBox(cube, ent, Vector(-41, -8, 40), ang0, Vector(0.60, 8.2, 2.75), r, g, b)
        DrawBox(cube, ent, Vector( 41, -8, 40), ang0, Vector(0.60, 8.2, 2.75), r, g, b)
        DrawBox(cube, ent, Vector(-41,  64, 44), ang0, Vector(0.62, 6.2, 1.55), r, g, b)
        DrawBox(cube, ent, Vector( 41,  64, 44), ang0, Vector(0.62, 6.2, 1.55), r, g, b)
        DrawBox(cube, ent, Vector(-41, -76, 46), ang0, Vector(0.62, 5.4, 2.30), r, g, b)
        DrawBox(cube, ent, Vector( 41, -76, 46), ang0, Vector(0.62, 5.4, 2.30), r, g, b)
        -- Twin NYPD Royal Blue stripes running nose-to-tail across doors & fenders!
        for _, sx in ipairs({ -44.75, 44.75 }) do
            DrawBox(cube, ent, Vector(sx, -4, 52.5), ang0, Vector(0.06, 15.8, 0.32), NYPD_BLUE_R, NYPD_BLUE_G, NYPD_BLUE_B)
            DrawBox(cube, ent, Vector(sx, -8, 28.5), ang0, Vector(0.06, 8.4, 0.28), NYPD_BLUE_R, NYPD_BLUE_G, NYPD_BLUE_B)
            -- Black door handles
            DrawBox(cube, ent, Vector(sx, -16, 48.5), ang0, Vector(0.14, 0.62, 0.16), 0.12, 0.13, 0.15)
            DrawBox(cube, ent, Vector(sx,  22, 48.5), ang0, Vector(0.14, 0.62, 0.16), 0.12, 0.13, 0.15)
        end
        -- Black side lower sill trim
        DrawBox(cube, ent, Vector(-44.5, -8, 22), ang0, Vector(0.42, 8.8, 0.34), 0.11, 0.12, 0.14)
        DrawBox(cube, ent, Vector( 44.5, -8, 22), ang0, Vector(0.42, 8.8, 0.34), 0.11, 0.12, 0.14)

        -- Full-Length White SUV Roof + Squared Rear Cargo Hatch + Roof Spoiler + Roof Rails!
        DrawBox(cube, ent, Vector(  0, -34, 79), ang0, Vector(6.3, 10.6, 0.45), r, g, b)
        DrawBox(cube, ent, Vector(  0, -98, 79.5), Angle(0, 0, -6), Vector(6.2, 1.2, 0.35), 0.12, 0.13, 0.15)
        DrawBox(cube, ent, Vector(-32, -34, 82.2), ang0, Vector(0.24, 9.6, 0.24), 0.14, 0.15, 0.18)
        DrawBox(cube, ent, Vector( 32, -34, 82.2), ang0, Vector(0.24, 9.6, 0.24), 0.14, 0.15, 0.18)

        -- Rear Tailgate Lower Door + Tinted Rear Hatch Glass + Tinted Rear Cargo Side Windows
        DrawBox(cube, ent, Vector(  0, -101.5, 44), ang0, Vector(6.8, 0.55, 2.65), r, g, b)
        DrawBox(cube, ent, Vector(  0, -104.5, 52.5), ang0, Vector(6.8, 0.08, 0.32), NYPD_BLUE_R, NYPD_BLUE_G, NYPD_BLUE_B)
        DrawBox(cube, ent, Vector(  0, -99.5, 68), Angle(0, 0, 12), Vector(5.8, 0.22, 2.15), 0.07, 0.09, 0.13)
        DrawBox(cube, ent, Vector(-39, -74, 67), ang0, Vector(0.22, 4.4, 2.05), 0.07, 0.09, 0.13)
        DrawBox(cube, ent, Vector( 39, -74, 67), ang0, Vector(0.22, 4.4, 2.05), 0.07, 0.09, 0.13)
        -- SUV Pillars (A/B/C/D) & Black Side Mirrors
        DrawBox(cube, ent, Vector(-37,  24, 64), Angle(0, 0, -28), Vector(0.36, 0.46, 2.75), r, g, b)
        DrawBox(cube, ent, Vector( 37,  24, 64), Angle(0, 0, -28), Vector(0.36, 0.46, 2.75), r, g, b)
        DrawBox(cube, ent, Vector(-37, -14, 65), ang0, Vector(0.32, 0.44, 2.40), 0.12, 0.13, 0.16)
        DrawBox(cube, ent, Vector( 37, -14, 65), ang0, Vector(0.32, 0.44, 2.40), 0.12, 0.13, 0.16)
        DrawBox(cube, ent, Vector(-37, -50, 65), ang0, Vector(0.34, 0.44, 2.40), 0.12, 0.13, 0.16)
        DrawBox(cube, ent, Vector( 37, -50, 65), ang0, Vector(0.34, 0.44, 2.40), 0.12, 0.13, 0.16)
        DrawBox(cube, ent, Vector(-37, -96, 67), Angle(0, 0, 12), Vector(0.48, 0.72, 2.30), r, g, b)
        DrawBox(cube, ent, Vector( 37, -96, 67), Angle(0, 0, 12), Vector(0.48, 0.72, 2.30), r, g, b)
        DrawBox(cube, ent, Vector(-46,  20, 56), ang0, Vector(0.58, 0.38, 0.55), 0.12, 0.13, 0.16)
        DrawBox(cube, ent, Vector( 46,  20, 56), ang0, Vector(0.58, 0.38, 0.55), 0.12, 0.13, 0.16)

        -- Heavy Wrap-Around Black Push-Bar Bullbar + Spotlight + Sleek Blue/White/Red Roof LED Lightbar
        DrawBox(cube, ent, Vector(-19, 110, 36), ang0, Vector(0.36, 0.38, 2.55), 0.10, 0.11, 0.13)
        DrawBox(cube, ent, Vector( 19, 110, 36), ang0, Vector(0.36, 0.38, 2.55), 0.10, 0.11, 0.13)
        DrawBox(cube, ent, Vector(  0, 112, 46), ang0, Vector(5.80, 0.26, 0.28), 0.12, 0.13, 0.15)
        DrawBox(cube, ent, Vector(  0, 112, 30), ang0, Vector(5.80, 0.26, 0.28), 0.12, 0.13, 0.15)
        DrawBox(cube, ent, Vector(-43,  26, 60), ang0, Vector(0.46, 0.56, 0.46), 0.12, 0.13, 0.15)

        DrawBox(cube, ent, Vector(  0, -4, 82.4), ang0, Vector(4.8, 0.92, 0.22), 0.10, 0.11, 0.14)
        DrawBox(cube, ent, Vector(  0, -4, 84.6), ang0, Vector(0.85, 0.80, 0.38), 0.92, 0.95, 1.00)
        local rBright = sirenOn and (flashRed and 1.0 or 0.22) or 0.48
        local bBright = sirenOn and ((not flashRed) and 1.0 or 0.22) or 0.48
        DrawBox(cube, ent, Vector(-16, -4, 84.6), ang0, Vector(1.80, 0.80, 0.38), 0.06, 0.20, bBright) -- Blue left
        DrawBox(cube, ent, Vector( 16, -4, 84.6), ang0, Vector(1.80, 0.80, 0.38), rBright, 0.06, 0.06) -- Red right

    else
        -- ====================================================================
        -- SLEEK STREET SEDAN / CROWN VIC / WHITE & PINK CHARGER INTERCEPTORS /
        -- MCPD PARKING ENFORCEMENT CAR / CIVILIAN & GETAWAY SEDANS!
        -- ====================================================================
        DrawBox(cube, ent, Vector(0, -2, 18), ang0, Vector(5.8, 15.8, 0.75), 0.08, 0.09, 0.11)

        local hoodPitch = isCrownVic and -2 or -5
        local hoodLen   = isCrownVic and 6.6 or (isParkingCar and 5.6 or 6.2)
        local trunkLen  = isCrownVic and 5.9 or (isParkingCar and 4.6 or 5.4)
        DrawBox(cube, ent, Vector(0,  62, 36), Angle(0, 0, hoodPitch), Vector(isCrownVic and 6.7 or 6.4, hoodLen, 1.65), r, g, b)
        DrawBox(cube, ent, Vector(0, -74, 39), Angle(0, 0, isCrownVic and 1 or 3), Vector(isCrownVic and 6.7 or 6.5, trunkLen, 1.95), r, g, b)

        -- Color-matched bumpers (real NYPD Crown Vics, Chargers, & Parking cars have body-color painted bumpers!)
        local bR = isCop and (r * 0.96) or (r * 0.86)
        local bG = isCop and (g * 0.96) or (g * 0.86)
        local bB = isCop and (b * 0.96) or (b * 0.86)
        DrawBox(cube, ent, Vector(0,  100, 24), ang0, Vector(isCrownVic and 6.9 or 6.7, 1.25, 1.35), bR, bG, bB)
        DrawBox(cube, ent, Vector(0, -104, 24), ang0, Vector(isCrownVic and 6.9 or 6.7, 1.20, 1.35), bR, bG, bB)
        DrawBox(cube, ent, Vector(0,  101, 34), ang0, Vector(isCrownVic and 4.4 or 3.8, 0.40, 0.85), 0.10, 0.11, 0.13)

        if isCrownVic or variant == "police" then
            -- Classic Crown Vic black grille + amber corner signal housings (Images 2 & 7!)
            DrawBox(cube, ent, Vector(0, 102.2, 38.5), ang0, Vector(4.5, 0.16, 0.14), 0.14, 0.15, 0.17)
            DrawBox(cube, ent, Vector(0, 102.2, 29.5), ang0, Vector(4.5, 0.16, 0.14), 0.14, 0.15, 0.17)
            DrawBox(cube, ent, Vector(-36.5, 100.5, 34), ang0, Vector(0.55, 0.36, 0.62), 0.96, 0.62, 0.08)
            DrawBox(cube, ent, Vector( 36.5, 100.5, 34), ang0, Vector(0.55, 0.36, 0.62), 0.96, 0.62, 0.08)
        elseif isAnyInter then
            -- Dodge Charger widebody aggressive chin splitter + black hood air intake scoop (Image 5!)
            DrawBox(cube, ent, Vector(0, 104, 15.5), ang0, Vector(6.8, 0.85, 0.24), 0.09, 0.10, 0.12)
            DrawBox(cube, ent, Vector(0,  64, 46.5), Angle(0, 0, -5), Vector(2.1, 3.0, 0.42), r * 0.92, g * 0.92, b * 0.92)
            DrawBox(cube, ent, Vector(0,  78, 46.0), Angle(0, 0, -5), Vector(1.6, 0.35, 0.34), 0.07, 0.08, 0.09)
        else
            DrawBox(cube, ent, Vector(0,  102, 34), ang0, Vector(3.9, 0.16, 0.16), 0.78, 0.80, 0.84)
        end

        -- Headlights, taillights, license plate, & dual chrome exhausts
        DrawBox(cube, ent, Vector(-28,  100.5, 34), ang0, Vector(1.15, 0.35, 0.65), 0.94, 0.96, 1.00)
        DrawBox(cube, ent, Vector( 28,  100.5, 34), ang0, Vector(1.15, 0.35, 0.65), 0.94, 0.96, 1.00)
        DrawBox(cube, ent, Vector(-28, -104.5, 36), ang0, Vector(1.30, 0.35, 0.68), 0.76, 0.08, 0.08)
        DrawBox(cube, ent, Vector( 28, -104.5, 36), ang0, Vector(1.30, 0.35, 0.68), 0.76, 0.08, 0.08)
        DrawBox(cube, ent, Vector(  0, -105.2, 27), ang0, Vector(1.25, 0.12, 0.55), 0.90, 0.90, 0.85)
        DrawBox(cube, ent, Vector(-22, -106.5, 16), ang0, Vector(0.32, 0.55, 0.32), 0.74, 0.76, 0.80)
        DrawBox(cube, ent, Vector( 22, -106.5, 16), ang0, Vector(0.32, 0.55, 0.32), 0.74, 0.76, 0.80)

        -- Full Body-Color Side Doors & Fenders (NYPD White or Image 5 Pink — NO black-and-white panda splits!)
        DrawBox(cube, ent, Vector(-39, -12, 34), ang0, Vector(0.55, 7.6, 2.35), r, g, b)
        DrawBox(cube, ent, Vector( 39, -12, 34), ang0, Vector(0.55, 7.6, 2.35), r, g, b)
        DrawBox(cube, ent, Vector(-39,  64, 38), ang0, Vector(0.55, 6.2, 1.35), r, g, b)
        DrawBox(cube, ent, Vector( 39,  64, 38), ang0, Vector(0.55, 6.2, 1.35), r, g, b)
        DrawBox(cube, ent, Vector(-39, -74, 40), ang0, Vector(0.55, 5.4, 1.65), r, g, b)
        DrawBox(cube, ent, Vector( 39, -74, 40), ang0, Vector(0.55, 5.4, 1.65), r, g, b)

        -- Door handles
        local hCol = isCop and 0.12 or 0.78
        DrawBox(cube, ent, Vector(-42.2, -18, 41), ang0, Vector(0.16, 0.65, 0.18), hCol, hCol, hCol + 0.02)
        DrawBox(cube, ent, Vector( 42.2, -18, 41), ang0, Vector(0.16, 0.65, 0.18), hCol, hCol, hCol + 0.02)

        -- Cabin Roof + A/B/C Pillars + Tinted Rear Windows + Side Mirrors
        DrawBox(cube, ent, Vector(0, -18, 69), ang0, Vector(5.7, 6.0, 0.40), r * 0.96, g * 0.96, b * 0.96)
        DrawBox(cube, ent, Vector(-34,  21, 56), Angle(0, 0, -30), Vector(0.34, 0.42, 2.55), r, g, b)
        DrawBox(cube, ent, Vector( 34,  21, 56), Angle(0, 0, -30), Vector(0.34, 0.42, 2.55), r, g, b)
        DrawBox(cube, ent, Vector(-34, -18, 56), ang0, Vector(0.30, 0.40, 2.15), 0.11, 0.12, 0.14)
        DrawBox(cube, ent, Vector( 34, -18, 56), ang0, Vector(0.30, 0.40, 2.15), 0.11, 0.12, 0.14)
        DrawBox(cube, ent, Vector(-34, -54, 57), Angle(0, 0, 28), Vector(0.45, 0.65, 2.35), r, g, b)
        DrawBox(cube, ent, Vector( 34, -54, 57), Angle(0, 0, 28), Vector(0.45, 0.65, 2.35), r, g, b)
        DrawBox(cube, ent, Vector(  0, -54, 57), Angle(0, 0, 28), Vector(5.4, 0.18, 2.15), 0.08, 0.10, 0.14)
        DrawBox(cube, ent, Vector(-36, -36, 56), ang0, Vector(0.14, 2.6, 1.85), 0.08, 0.10, 0.14)
        DrawBox(cube, ent, Vector( 36, -36, 56), ang0, Vector(0.14, 2.6, 1.85), 0.08, 0.10, 0.14)
        local mirR = (isCop and not isPinkInter) and 0.12 or r
        local mirG = (isCop and not isPinkInter) and 0.13 or g
        local mirB = (isCop and not isPinkInter) and 0.15 or b
        DrawBox(cube, ent, Vector(-44,  18, 49), ang0, Vector(0.55, 0.35, 0.45), mirR, mirG, mirB)
        DrawBox(cube, ent, Vector( 44,  18, 49), ang0, Vector(0.55, 0.35, 0.45), mirR, mirG, mirB)

        if isCop then
            local flashA = (math.floor(CurTime() * 8.5) % 2 == 0)

            -- Twin NYPD Royal Blue Horizontal Side Stripes along ENTIRE body!
            for _, sx in ipairs({ -42.45, 42.45 }) do
                DrawBox(cube, ent, Vector(sx,  -4, 44.6), ang0, Vector(0.06, 15.6, 0.28), NYPD_BLUE_R, NYPD_BLUE_G, NYPD_BLUE_B)
                DrawBox(cube, ent, Vector(sx, -12, 24.4), ang0, Vector(0.06,  8.0, 0.26), NYPD_BLUE_R, NYPD_BLUE_G, NYPD_BLUE_B)
                -- Image 5 Pink Charger gold accent pinstripes under the blue stripes!
                if isPinkInter then
                    DrawBox(cube, ent, Vector(sx,  -4, 42.4), ang0, Vector(0.06, 15.2, 0.11), NYPD_GOLD_R, NYPD_GOLD_G, NYPD_GOLD_B)
                    DrawBox(cube, ent, Vector(sx, -12, 26.4), ang0, Vector(0.06,  7.8, 0.11), NYPD_GOLD_R, NYPD_GOLD_G, NYPD_GOLD_B)
                elseif isParkingCar then
                    -- Crisp traffic-amber lower accent pinstripe on Parking Enforcement car!
                    DrawBox(cube, ent, Vector(sx, -12, 26.6), ang0, Vector(0.06,  8.0, 0.16), 0.96, 0.72, 0.08)
                end
            end

            -- Rear trunk blue trim stripe
            DrawBox(cube, ent, Vector(0, -104.8, 44.6), ang0, Vector(6.5, 0.08, 0.26), NYPD_BLUE_R, NYPD_BLUE_G, NYPD_BLUE_B)

            if not isParkingCar then
                -- Heavy Black Steel Front Push-Bumper / Bullbar (on Patrol, Crown Vic, & Charger Interceptors!)
                DrawBox(cube, ent, Vector(-16, 107, 30), ang0, Vector(0.32, 0.34, 2.05), 0.10, 0.11, 0.13)
                DrawBox(cube, ent, Vector( 16, 107, 30), ang0, Vector(0.32, 0.34, 2.05), 0.10, 0.11, 0.13)
                DrawBox(cube, ent, Vector(  0, 109, 37), ang0, Vector(3.25, 0.24, 0.26), 0.12, 0.13, 0.15)
                DrawBox(cube, ent, Vector(  0, 109, 24), ang0, Vector(3.25, 0.24, 0.26), 0.12, 0.13, 0.15)
                -- A-Pillar Police Search Spotlight
                DrawBox(cube, ent, Vector(-41,  24, 53), ang0, Vector(0.45, 0.55, 0.45), 0.11, 0.12, 0.14)
            end

            -- Dual Rear Trunk Radio Whip Antennas
            DrawBox(cube, ent, Vector( 26, -94, 66), Angle(0, 0, 8), Vector(0.06, 0.06, 2.6), 0.14, 0.15, 0.18)
            DrawBox(cube, ent, Vector(-26, -94, 64), Angle(0, 0, 8), Vector(0.06, 0.06, 2.1), 0.14, 0.15, 0.18)

            -- Roof LED Lightbar (Parking Enforcement = AMBER & BLUE; All other MCPD = BLUE / WHITE / RED!)
            local barW = isCrownVic and 5.2 or 4.5
            local barZ = isCrownVic and 75.2 or 74.2
            DrawBox(cube, ent, Vector(  0, -14, barZ - 2.2), ang0, Vector(barW, 0.90, 0.22), 0.10, 0.11, 0.14)
            DrawBox(cube, ent, Vector(  0, -14, barZ), ang0, Vector(0.85, 0.78, isCrownVic and 0.46 or 0.38), 0.92, 0.95, 1.00)
            local leftBr  = sirenOn and ((not flashA) and 1.0 or 0.22) or 0.48
            local rightBr = sirenOn and (flashA and 1.0 or 0.22) or 0.48
            local sideX   = isCrownVic and 18 or 15
            local sideW   = isCrownVic and 2.0 or 1.65
            local barH    = isCrownVic and 0.46 or 0.38
            if isParkingCar then
                -- Blue driver side, Bright Traffic AMBER passenger side!
                DrawBox(cube, ent, Vector(-sideX, -14, barZ), ang0, Vector(sideW, 0.78, barH), 0.06, 0.22, leftBr)
                DrawBox(cube, ent, Vector( sideX, -14, barZ), ang0, Vector(sideW, 0.78, barH), rightBr, rightBr * 0.72, 0.05)
            else
                -- Blue driver side, Red passenger side (exact Images 2, 5, 7!)
                DrawBox(cube, ent, Vector(-sideX, -14, barZ), ang0, Vector(sideW, 0.78, barH), 0.06, 0.20, leftBr)
                DrawBox(cube, ent, Vector( sideX, -14, barZ), ang0, Vector(sideW, 0.78, barH), rightBr, 0.06, 0.06)
            end

            -- Charger Interceptor Trunk Spoiler + Visor Strobes (Pink lip spoiler on Pink Interceptor!)
            if isAnyInter then
                local spR = isPinkInter and r or 0.10
                local spG = isPinkInter and g or 0.11
                local spB = isPinkInter and b or 0.13
                DrawBox(cube, ent, Vector(-24, -96, 54), ang0, Vector(0.24, 0.32, 0.80), spR, spG, spB)
                DrawBox(cube, ent, Vector( 24, -96, 54), ang0, Vector(0.24, 0.32, 0.80), spR, spG, spB)
                DrawBox(cube, ent, Vector(  0, -98, 58.5), Angle(0, 0, 8), Vector(6.2, 0.86, 0.18), spR, spG, spB)
                DrawBox(cube, ent, Vector(-11,  22, 63), ang0, Vector(1.1, 0.30, 0.22), 0.06, 0.20, leftBr)
                DrawBox(cube, ent, Vector( 11,  22, 63), ang0, Vector(1.1, 0.30, 0.22), rightBr, 0.06, 0.06)

                -- Cute miniature Pink Kirby Dash Plushie inside the windshield of Pink Interceptor (Image 5 Easter Egg!)
                if isPinkInter then
                    DrawBox(cube, ent, Vector(-7, 21, 51), ang0, Vector(0.44, 0.42, 0.44), 0.98, 0.62, 0.78)
                    DrawBox(cube, ent, Vector(-8.2, 23.8, 52.0), ang0, Vector(0.08, 0.06, 0.14), 0.08, 0.08, 0.12)
                    DrawBox(cube, ent, Vector(-5.8, 23.8, 52.0), ang0, Vector(0.08, 0.06, 0.14), 0.08, 0.08, 0.12)
                end
            end
        else
            -- Non-police beltline molding
            DrawBox(cube, ent, Vector(-42.0, -12, 31), ang0, Vector(0.14, 7.4, 0.24), 0.14, 0.15, 0.18)
            DrawBox(cube, ent, Vector( 42.0, -12, 31), ang0, Vector(0.14, 7.4, 0.24), 0.14, 0.15, 0.18)

            if variant == "suspect" then
                DrawBox(cube, ent, Vector(0,  62, 46.2), Angle(0, 0, -5), Vector(1.0, 6.1, 0.08), 0.10, 0.10, 0.12)
                DrawBox(cube, ent, Vector(0, -18, 71.6), ang0,            Vector(1.0, 5.9, 0.08), 0.10, 0.10, 0.12)
                DrawBox(cube, ent, Vector(-24, -96, 54), ang0, Vector(0.24, 0.32, 0.85), 0.12, 0.12, 0.14)
                DrawBox(cube, ent, Vector( 24, -96, 54), ang0, Vector(0.24, 0.32, 0.85), 0.12, 0.12, 0.14)
                DrawBox(cube, ent, Vector(  0, -98, 59), Angle(0, 0, 8), Vector(6.0, 0.85, 0.16), 0.12, 0.12, 0.14)
            end
        end
    end

    render.SetColorModulation(1, 1, 1)
    render.MaterialOverride(nil)
end

-- ============================================================================
-- AUTHENTIC 3D2D NYPD-STYLE MCPD DECALS & OFFICIAL SHIELD PATCH ON ALL POLICE!
--   Verified basis on `models/buggy.mdl` (+Y=Nose, +X=Right, -X=Left, +Z=Up):
--     • LEFT  (-X outward): Angle(0, -90, 90) -> +X_2d = -Y (nose->tail, reads L->R!)
--     • RIGHT (+X outward): Angle(0,  90, 90) -> +X_2d = +Y (tail->nose, reads L->R!)
--     • REAR  (-Y outward): Angle(0,   0, 90) -> +X_2d = +X (reads L->R!)
--     • HOOD  (+Z outward): Angle(0, 180,  4) -> +X_2d = -X (readable from front!)
-- ============================================================================

local COL_NYPD_BLUE   = Color(14, 82, 198, 255)
local COL_SWAT_BLUE   = Color(34, 140, 255, 255)
local COL_WHITE_BG    = Color(242, 245, 250, 255)
local COL_PINK_BG     = Color(245, 163, 201, 255)
local COL_EMS_RED     = Color(215, 24, 30, 255)
local COL_FIRE_GOLD   = Color(252, 208, 42, 255)

local function DrawMedicalCross(cx, cy, sz, col)
    surface.SetDrawColor(col.r, col.g, col.b, col.a or 255)
    local arm = sz * 0.34
    surface.DrawRect(cx - arm * 0.5, cy - sz * 0.5, arm, sz)
    surface.DrawRect(cx - sz * 0.5, cy - arm * 0.5, sz, arm)
end

-- Blue six-armed EMS star with a white outline and the white staff + snake in the middle
local COL_EMS_BLUE = Color(20, 74, 168, 255)
local function DrawStarOfLife(cx, cy, sz)
    draw.NoTexture()
    local function Arms(len, wid)
        for k = 0, 2 do
            local a = math.rad(k * 60)
            local ux, uy, vx, vy = math.cos(a), math.sin(a), -math.sin(a), math.cos(a)
            local pts = {}
            for i, c in ipairs({ { -wid, -len }, { wid, -len }, { wid, len }, { -wid, len } }) do
                pts[i] = { x = cx + ux * c[1] + vx * c[2], y = cy + uy * c[1] + vy * c[2] }
            end
            surface.DrawPoly(pts)
        end
    end
    surface.SetDrawColor(255, 255, 255, 255)
    Arms(sz * 0.50, sz * 0.165)
    surface.SetDrawColor(COL_EMS_BLUE.r, COL_EMS_BLUE.g, COL_EMS_BLUE.b, 255)
    Arms(sz * 0.465, sz * 0.130)
    surface.SetDrawColor(255, 255, 255, 255)
    surface.DrawRect(cx - sz * 0.018, cy - sz * 0.36, sz * 0.036, sz * 0.74)
    local px, py
    for i = 0, 14 do
        local t = i / 14
        local x, y = cx + math.sin(t * math.pi * 3.2) * sz * (0.095 - 0.035 * t), cy + sz * (-0.26 + 0.52 * t)
        if px then surface.DrawRect(math.min(px, x) - sz * 0.016, py - sz * 0.004, math.abs(x - px) + sz * 0.032, (y - py) + sz * 0.008) end
        px, py = x, y
    end
end

local function DrawBadge(x, y, sz)
    surface.SetDrawColor(255, 255, 255, 255)
    surface.SetMaterial(MCPDBadgeMat)
    surface.DrawTexturedRect(x - sz * 0.5, y - sz * 0.5, sz, sz)
end

-- Livery for the sculpted bodies: every badge / text block is its own 3D2D plane placed on the real
-- body wall (position + wall x come from TBMG_VEHMESH), using the per-vehicle layout in `spec.dec`.
local function DrawLiveryOnMesh(ent, variant, D)
    local d   = D.dec
    local sc0 = d.scale
    local VM  = TBMG_VEHMESH
    local isAmb, isFire, isCor = (variant == "ambulance"), (variant == "fire_truck"), (variant == "coroner_van")
    local isSwat, isPVan = (variant == "swat_van"), (variant == "police_van")
    local isParking, isPink = (variant == "parking_enforce"), (variant == "pink_interceptor")
    local isCop = (variant == "police" or variant == "crown_vic" or variant == "foot_explorer" or variant == "interceptor"
        or isPink or isParking or isPVan or isSwat)
    if not (isCop or isAmb or isFire or isCor) then return end

    local textCol  = isSwat and COL_SWAT_BLUE or (isPink and Color(20, 74, 170) or COL_NYPD_BLUE)
    local colGold  = Color(246, 206, 72, 255)
    local colSub   = Color(216, 224, 236, 255)
    local C1 = TEXT_ALIGN_CENTER

    -- one flat 3D2D plane glued to the side wall at (y, z); drawing coordinates are centered on (0, 0)
    local function Item(sd, y, z, k, fn)
        local m   = VM.Meta(D, y)
        local pos = ent:LocalToWorld(Vector(sd * (m.hw + 0.2), y, z))
        local ang = ent:LocalToWorldAngles(Angle(0, sd * 90, 90))
        cam.Start3D2D(pos, ang, sc0 * (k or 1))
            fn()
        cam.End3D2D()
    end

    for _, sd in ipairs({ -1, 1 }) do
        if isCop then
            Item(sd, d.shieldY, d.shieldZ, 1, function() DrawBadge(0, 0, d.shieldS / sc0) end)
            if isParking then
                Item(sd, d.mcpdY, d.mcpdZ, d.mcpdK, function() draw.SimpleText("MCPD", "TBMG_MCPD_DoorBig", 0, 0, textCol, C1, C1) end)
                Item(sd, d.stackY, d.stackZ, d.stackK or 1, function()
                    draw.SimpleText("PARKING", "TBMG_MCPD_Motto", 0, -14, textCol, C1, C1)
                    draw.SimpleText("ENFORCEMENT", "TBMG_MCPD_Motto", 0, 16, textCol, C1, C1)
                end)
            else
                Item(sd, d.mcpdY, d.mcpdZ, d.mcpdK, function() draw.SimpleText("MCPD", d.mcpdFont or "TBMG_MCPD_DoorBig", 0, 0, textCol, C1, C1) end)
                Item(sd, d.stackY, d.stackZ, d.stackK, function()
                    local lines = d.stackLines or { d.word or "CONTAIN", "PROSECUTION", "RESISTING" }
                    local pitch = d.stackP or 28
                    for i, t in ipairs(lines) do
                        draw.SimpleText(t, "TBMG_MCPD_Motto", 0, (i - (#lines + 1) * 0.5) * pitch, textCol, C1, C1)
                    end
                end)
            end
            if d.fenderY then
                Item(sd, d.fenderY, d.fenderZ, d.fenderK or 1.3, function()
                    draw.SimpleText(d.fenderText or (isParking and "TRAFFIC" or "POLICE"), "TBMG_MCPD_Fender", 0, 0, textCol, C1, C1)
                end)
            end
            if d.quarterShield then
                local q = d.quarterShield
                Item(sd, q.y, q.z, 1, function() DrawBadge(0, 0, q.s / sc0) end)
            end
            if d.swatY then
                Item(sd, d.swatY, d.swatZ, d.swatK or 1, function() draw.SimpleText("MCPD SWAT", "TBMG_MCPD_Impact", 0, 0, textCol, C1, C1) end)
            end
            if d.plateY then
                Item(sd, d.plateY, d.plateZ, d.plateK or 0.9, function() draw.SimpleText("1B7 7CST", "TBMG_MCPD_Fender", 0, 0, textCol, C1, C1) end)
            end
        elseif isAmb then
            Item(sd, d.crossY, d.crossZ, 1, function() DrawStarOfLife(0, 0, d.crossS / sc0) end)
            Item(sd, d.textY, d.textZ, 1, function() draw.SimpleText("AMBULANCE", "TBMG_MCPD_DoorMed", 0, 0, COL_EMS_RED, C1, C1) end)
            Item(sd, d.textY, d.subZ, 1, function() draw.SimpleText("TBMG EMS  •  911", "TBMG_MCPD_Fender", 0, 0, Color(22, 62, 138), C1, C1) end)
        elseif isFire then
            Item(sd, d.titleY, d.titleZ, 1, function() draw.SimpleText("TBMG FIRE DEPT", "TBMG_MCPD_DoorMed", 0, 0, COL_FIRE_GOLD, C1, C1) end)
            Item(sd, d.unitY, d.unitZ, 0.95, function()
                draw.SimpleText("ENGINE 01", "TBMG_MCPD_Fender", 0, -16, COL_FIRE_GOLD, C1, C1)
                draw.SimpleText("RESCUE", "TBMG_MCPD_Fender", 0, 20, COL_WHITE_BG, C1, C1)
            end)
        elseif isCor then
            Item(sd, d.shieldY, d.shieldZ, 1, function() DrawBadge(0, 0, d.shieldS / sc0) end)
            Item(sd, d.textY, d.textZ, 1, function() draw.SimpleText("THE CORONER", "TBMG_MCPD_DoorMed", 0, 0, colGold, C1, C1) end)
            Item(sd, d.textY, d.subZ, 1, function() draw.SimpleText("Cleaning up scenes and crime scenes for MCPD", "TBMG_Coroner_Slogan", 0, 0, colSub, C1, C1) end)
        end
    end

    -- Hood marking: only where the reference picture has one; lies on the hood (height + slope from the body)
    local hoodTxt = d.hoodText
    if isAmb then hoodTxt = "AMBULANCE" elseif isFire then hoodTxt = "FIRE DEPT" elseif isCor then hoodTxt = "THE CORONER" end
    if hoodTxt and not d.noHood then
        local hy = d.hoodY
        local z0, z1 = VM.TopZ(D, hy + 3), VM.TopZ(D, hy - 3)
        local roll = -math.deg(math.atan2(z0 - z1, 6))
        local hoodPos = ent:LocalToWorld(Vector(d.hoodX or 0, hy, (z0 + z1) * 0.5 + 0.6))
        local hoodAng = ent:LocalToWorldAngles(Angle(0, 180, roll))
        local col = isAmb and COL_EMS_RED or (isFire and COL_FIRE_GOLD or (isCor and colGold or textCol))
        cam.Start3D2D(hoodPos, hoodAng, d.hoodScale or 0.13)
            draw.SimpleText(hoodTxt, "TBMG_MCPD_Rear", 0, 0, col, C1, C1)
        cam.End3D2D()
    end

    if isAmb then   -- lettering on the front of the box, above the cab
        cam.Start3D2D(ent:LocalToWorld(Vector(0, d.frontY, d.frontZ)), ent:LocalToWorldAngles(Angle(0, 180, 90)), 0.12)
            draw.SimpleText("AMBULANCE", "TBMG_MCPD_Rear", 0, 0, COL_EMS_RED, C1, C1)
        cam.End3D2D()
    end

    -- Rear marking on the flat rear face
    local rearPos = ent:LocalToWorld(Vector(0, D.y0 - 0.45, d.rearZ))
    local rearAng = ent:LocalToWorldAngles(Angle(0, 0, 90))
    cam.Start3D2D(rearPos, rearAng, 0.12)
        if isSwat then
            draw.SimpleText("MCPD", "TBMG_MCPD_Rear", 0, -38, textCol, C1, C1)
            draw.SimpleText("TACTICAL", "TBMG_MCPD_Motto", 0, -2, textCol, C1, C1)
            DrawBadge(0, 52, 80)
        elseif isParking then
            draw.SimpleText("TRAFFIC", "TBMG_MCPD_Fender", 0, -10, textCol, C1, C1)
        elseif isAmb then
            draw.SimpleText("AMBULANCE", "TBMG_MCPD_Rear", 0, 0, COL_EMS_RED, C1, C1)
            DrawStarOfLife(0, (d.rearZ - d.rearStarZ) / 0.12, d.rearStarS / 0.12)
        elseif isFire then
            draw.SimpleText("TBMG FIRE", "TBMG_MCPD_Rear", 0, 0, COL_FIRE_GOLD, C1, C1)
            draw.SimpleText("KEEP BACK 200 FT", "TBMG_MCPD_Fender", 0, 74, COL_WHITE_BG, C1, C1)
        elseif isCor then
            DrawBadge(0, -50, 72)
            draw.SimpleText("THE CORONER", "TBMG_MCPD_Rear", 0, 8, colGold, C1, C1)
        else
            draw.SimpleText("MCPD", "TBMG_MCPD_Rear", -38, 0, textCol, C1, C1)
            DrawBadge(56, 0, 54)
        end
    cam.End3D2D()
end

local function DrawMCPDLivery(ent, variant)
    local vm = TBMG_VEHMESH and TBMG_VEHMESH.Ready and TBMG_VEHMESH.Ready(variant)
    if vm and vm.sp and vm.sp.dec then
        DrawLiveryOnMesh(ent, variant, vm.sp)
        return
    end
    local isAmbulance  = (variant == "ambulance")
    local isFireTruck  = (variant == "fire_truck")
    local isCoroner    = (variant == "coroner_van")
    if isCoroner then
        local colGold  = Color(246, 206, 72, 255)
        local colWhite = Color(242, 246, 252, 255)
        local colSub   = Color(216, 224, 236, 255)
        for _, sideSign in ipairs({ -1, 1 }) do
            local frontDir = sideSign
            local sPos = ent:LocalToWorld(Vector(sideSign * 43.8, -22, 65.5))
            local sAng = ent:LocalToWorldAngles(Angle(0, sideSign * 90, 90))
            cam.Start3D2D(sPos, sAng, 0.135)
                DrawBadge(frontDir * 355, -8, 128)
                draw.SimpleText("THE CORONER", "TBMG_MCPD_DoorMed", -frontDir * 42, -32, colGold, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                draw.SimpleText("Cleaning up scenes and crime scenes for MCPD", "TBMG_Coroner_Slogan", -frontDir * 42, 16, colSub, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            cam.End3D2D()
        end

        local hoodPos = ent:LocalToWorld(Vector(0, 82, 54.6))
        local hoodAng = ent:LocalToWorldAngles(Angle(0, 180, 9))
        cam.Start3D2D(hoodPos, hoodAng, 0.14)
            draw.SimpleText("THE CORONER", "TBMG_MCPD_Rear", 0, 0, colGold, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        cam.End3D2D()

        local rearPos = ent:LocalToWorld(Vector(0, -110.2, 52))
        local rearAng = ent:LocalToWorldAngles(Angle(0, 0, 90))
        cam.Start3D2D(rearPos, rearAng, 0.12)
            DrawBadge(0, -56, 72)
            draw.SimpleText("THE CORONER", "TBMG_MCPD_Rear", 0, 6, colGold, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            draw.SimpleText("Cleaning up scenes and", "TBMG_Coroner_Slogan", 0, 44, colWhite, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            draw.SimpleText("crime scenes for MCPD", "TBMG_Coroner_Slogan", 0, 68, colWhite, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        cam.End3D2D()
        return
    end
    if isAmbulance or isFireTruck then
        local sideX = isFireTruck and 46.2 or 45.6
        for _, sideSign in ipairs({ -1, 1 }) do
            local frontDir = sideSign
            local sPos = ent:LocalToWorld(Vector(sideSign * sideX, -32, 68.5))
            local sAng = ent:LocalToWorldAngles(Angle(0, sideSign * 90, 90))
            cam.Start3D2D(sPos, sAng, 0.145)
                if isAmbulance then
                    DrawMedicalCross(frontDir * 245, 0, 126, COL_EMS_RED)
                    draw.SimpleText("AMBULANCE", "TBMG_MCPD_DoorMed", -frontDir * 60, -24, COL_EMS_RED, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                    draw.SimpleText("TBMG EMS  •  911", "TBMG_MCPD_Fender", -frontDir * 60, 26, Color(22, 62, 138), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                else
                    draw.SimpleText("TBMG FIRE DEPT", "TBMG_MCPD_DoorMed", 0, -56, COL_FIRE_GOLD, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                    draw.SimpleText("ENGINE 01  •  RESCUE", "TBMG_MCPD_Motto", 0, -16, COL_WHITE_BG, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                end
            cam.End3D2D()
        end

        -- Front hood marking
        local hoodPos = ent:LocalToWorld(Vector(0, 82, 54.6))
        local hoodAng = ent:LocalToWorldAngles(Angle(0, 180, 9))
        cam.Start3D2D(hoodPos, hoodAng, 0.15)
            if isAmbulance then
                draw.SimpleText("AMBULANCE", "TBMG_MCPD_Rear", 0, 0, COL_EMS_RED, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            else
                draw.SimpleText("FIRE DEPT", "TBMG_MCPD_Rear", 0, 0, COL_FIRE_GOLD, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            end
        cam.End3D2D()

        -- Rear marking
        local rearPos = ent:LocalToWorld(Vector(0, -110.5, 62))
        local rearAng = ent:LocalToWorldAngles(Angle(0, 0, 90))
        cam.Start3D2D(rearPos, rearAng, 0.14)
            if isAmbulance then
                DrawMedicalCross(0, 12, 86, COL_EMS_RED)
                draw.SimpleText("EMS 911", "TBMG_MCPD_Rear", 0, -68, COL_EMS_RED, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            else
                draw.SimpleText("TBMG FIRE", "TBMG_MCPD_Rear", 0, -48, COL_FIRE_GOLD, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                draw.SimpleText("KEEP BACK 200 FT", "TBMG_MCPD_Motto", 0, -8, COL_WHITE_BG, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            end
        cam.End3D2D()
        return
    end

    local isSwat       = (variant == "swat_van")
    local isPoliceVan  = (variant == "police_van")
    local isExplorer   = (variant == "foot_explorer")
    local isCrownVic   = (variant == "crown_vic")
    local isIntercep   = (variant == "interceptor")
    local isPinkInter  = (variant == "pink_interceptor")
    local isParkingCar = (variant == "parking_enforce")
    local isCop        = (variant == "police" or isCrownVic or isExplorer or isIntercep or isPinkInter or isParkingCar or isPoliceVan or isSwat)
    if not isCop then return end

    local textCol = isSwat and COL_SWAT_BLUE or COL_NYPD_BLUE
    local fenderBg = isPinkInter and COL_PINK_BG or COL_WHITE_BG

    -- Determine side-plane offset, vertical anchor, & scale per chassis!
    local sideX, sideZ, sideScale
    if isSwat then
        sideX, sideZ, sideScale = 43.8, 46.0, 0.145
    elseif isPoliceVan then
        sideX, sideZ, sideScale = 43.8, 40.5, 0.145
    elseif isExplorer then
        sideX, sideZ, sideScale = 45.3, 40.5, 0.135
    else
        sideX, sideZ, sideScale = 43.0, 34.5, 0.125
    end

    -- 1. LEFT (-X) & RIGHT (+X) SIDE LIVERIES (100% readable left-to-right on BOTH sides!)
    for _, sideSign in ipairs({ -1, 1 }) do
        -- On LEFT (-1): front nose (+Y) is toward -X_2d (`frontDir = -1`)
        -- On RIGHT (+1): front nose (+Y) is toward +X_2d (`frontDir = +1`)
        local frontDir = sideSign
        local sPos = ent:LocalToWorld(Vector(sideSign * sideX, -4, sideZ))
        local sAng = ent:LocalToWorldAngles(Angle(0, sideSign * 90, 90))

        cam.Start3D2D(sPos, sAng, sideScale)
            if isSwat then
                -- IMAGE 6: BearCat Armored SWAT Livery (Shield on front door + MCPD + CONTAIN/PROSECUTION/RESISTING + MCPD SWAT!)
                DrawBadge(frontDir * 255, 22, 138)
                draw.SimpleText("MCPD", "TBMG_MCPD_DoorBig", frontDir * 55, 6, textCol, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                draw.SimpleText("CONTAIN",     "TBMG_MCPD_Motto", frontDir * 55, 60, textCol, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                draw.SimpleText("PROSECUTION", "TBMG_MCPD_Motto", frontDir * 55, 86, textCol, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                draw.SimpleText("RESISTING",   "TBMG_MCPD_Motto", frontDir * 55, 112, textCol, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                draw.SimpleText("MCPD SWAT",   "TBMG_MCPD_DoorMed", -frontDir * 265, -72, textCol, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

            elseif isPoliceVan then
                -- IMAGE 3: NYPD White & Blue Police Transport Van!
                -- Front fender `POLICE` cutout over upper blue stripe
                draw.RoundedBox(2, frontDir * 440 - 74, -104, 148, 34, fenderBg)
                draw.SimpleText("POLICE", "TBMG_MCPD_Fender", frontDir * 440, -87, textCol, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                -- Large Official MCPD Shield on front cab door
                DrawBadge(frontDir * 245, -18, 152)
                -- Bold `MCPD` + `CONTAIN / PROSECUTION / RESISTING` on main cargo panel!
                draw.SimpleText("MCPD", "TBMG_MCPD_DoorBig", -frontDir * 35, 2, textCol, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                draw.SimpleText("CONTAIN",     "TBMG_MCPD_Motto", -frontDir * 285, -24, textCol, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                draw.SimpleText("PROSECUTION", "TBMG_MCPD_Motto", -frontDir * 285,   4, textCol, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                draw.SimpleText("RESISTING",   "TBMG_MCPD_Motto", -frontDir * 285,  32, textCol, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

            elseif isParkingCar then
                -- NYPD Parking Enforcement Patrol Car!
                draw.RoundedBox(2, frontDir * 425 - 82, -96, 164, 34, fenderBg)
                draw.SimpleText("TRAFFIC", "TBMG_MCPD_Fender", frontDir * 425, -79, textCol, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                DrawBadge(frontDir * 235, 0, 120)
                draw.SimpleText("MCPD", "TBMG_MCPD_DoorBig", frontDir * 25, -4, textCol, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                draw.SimpleText("PARKING",     "TBMG_MCPD_Motto", -frontDir * 225, -14, textCol, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                draw.SimpleText("ENFORCEMENT", "TBMG_MCPD_Motto", -frontDir * 225,  18, textCol, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

            else
                -- IMAGES 2, 5, & 7: Crown Vic / Patrol Cruiser / Foot Explorer / White & Pink Charger Interceptors!
                local fndY = isExplorer and -106 or -96
                draw.RoundedBox(2, frontDir * 425 - 74, fndY, 148, 34, fenderBg)
                draw.SimpleText("POLICE", "TBMG_MCPD_Fender", frontDir * 425, fndY + 17, textCol, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                -- Official MCPD Shield Patch on front fender/door leading edge!
                DrawBadge(frontDir * 238, 0, isExplorer and 130 or 122)
                -- Giant Bold Royal-Blue `MCPD` across center door!
                draw.SimpleText("MCPD", "TBMG_MCPD_DoorBig", frontDir * 20, -2, textCol, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                -- Stacked `CONTAIN / PROSECUTION / RESISTING` on rear door!
                draw.SimpleText("CONTAIN",     "TBMG_MCPD_Motto", -frontDir * 222, -26, textCol, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                draw.SimpleText("PROSECUTION", "TBMG_MCPD_Motto", -frontDir * 222,   2, textCol, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                draw.SimpleText("RESISTING",   "TBMG_MCPD_Motto", -frontDir * 222,  30, textCol, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            end
        cam.End3D2D()
    end

    -- 2. FRONT HOOD `POLICE` / `PARKING` MARKING (Faces +Z outward, readable from front!)
    if not isSwat then
        local hoodPos, hoodAng
        if isPoliceVan then
            hoodPos = ent:LocalToWorld(Vector(0, 82, 54.5))
            hoodAng = ent:LocalToWorldAngles(Angle(0, 180, 9))
        elseif isExplorer then
            hoodPos = ent:LocalToWorld(Vector(0, 80, 56.2))
            hoodAng = ent:LocalToWorldAngles(Angle(0, 180, 4))
        else
            hoodPos = ent:LocalToWorld(Vector(0, 82, 47.2))
            hoodAng = ent:LocalToWorldAngles(Angle(0, 180, isCrownVic and 2 or 5))
        end
        cam.Start3D2D(hoodPos, hoodAng, 0.16)
            draw.SimpleText(isParkingCar and "PARKING" or "POLICE", "TBMG_MCPD_Rear", 0, 0, textCol, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        cam.End3D2D()
    end

    -- 3. REAR TRUNK / TAILGATE / ARMORED DOORS MARKING (Faces -Y outward -> Angle(0, 0, 90)!)
    local rearY = (isSwat or isPoliceVan) and -110.2 or (isExplorer and -105.2 or -105.4)
    local rearZ = isSwat and 52 or (isPoliceVan and 52 or (isExplorer and 46 or 38))
    local rearPos = ent:LocalToWorld(Vector(0, rearY, rearZ))
    local rearAng = ent:LocalToWorldAngles(Angle(0, 0, 90))
    cam.Start3D2D(rearPos, rearAng, 0.14)
        if isSwat then
            draw.SimpleText("MCPD",     "TBMG_MCPD_Rear",  0, -48, textCol, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            draw.SimpleText("TACTICAL", "TBMG_MCPD_Motto", 0, -14, textCol, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            DrawBadge(0, 48, 86)
        elseif isParkingCar then
            draw.SimpleText("MCPD TRAFFIC", "TBMG_MCPD_Fender", 0, -14, textCol, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            DrawBadge(0, 30, 52)
        else
            draw.SimpleText("MCPD", "TBMG_MCPD_Rear", -38, 0, textCol, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            DrawBadge(56, 0, 54)
        end
    cam.End3D2D()
end

TBMG_JEEP_BODY.DrawLivery = DrawMCPDLivery

function TBMG_JEEP_BODY.DrawLights(ent, hasDriver, sirenOn, variant)
    -- Render authentic 3D2D NYPD-style MCPD decals & official shield patch first!
    DrawMCPDLivery(ent, variant)

    render.SetMaterial(GlowMat)
    local isSwat       = (variant == "swat_van")
    local isPoliceVan  = (variant == "police_van")
    local isAmbulance  = (variant == "ambulance")
    local isFireTruck  = (variant == "fire_truck")
    local isCoroner    = (variant == "coroner_van")
    local isVan        = (variant == "van" or isSwat or isPoliceVan or isAmbulance or isFireTruck or isCoroner)
    local isExplorer   = (variant == "foot_explorer")
    local isParkingCar = (variant == "parking_enforce")
    local active       = hasDriver or ent:GetNWBool("TBMG_PlayerDriven", false)
    local vmReady      = TBMG_VEHMESH and TBMG_VEHMESH.Ready and TBMG_VEHMESH.Ready(variant)
    local D            = vmReady and vmReady.sp or nil

    if active then
        local spd = ent:GetVelocity():Length2D()
        local lastSpd = ent.LastClientSpeed or spd
        ent.LastClientSpeed = spd
        local braking   = ent:GetNWBool("TBMG_Braking", false) or (spd < lastSpd - 3.5) or (spd < 38)
        local reversing = ent:GetNWBool("TBMG_Reversing", false)
        local tailSz    = braking and 38 or 22
        local tailA     = braking and 250 or 175

        local headZ = isExplorer and 42 or (isSwat and 42 or (isVan and 38 or 34))
        local tailZ = isExplorer and 48 or (isVan and 46 or 36)
        local tailY = isVan and -110.5 or -106
        local headY = isVan and 104.5 or 102
        local hxo, txo = 29, 32
        if D then
            headZ, tailZ, headY, tailY = D.headZ, D.tailZ, D.y1 + 1.5, D.y0 - 1.5
            hxo, txo = D.headX or D.hw * 0.64, D.tailX or D.hw * 0.62
        end

        render.DrawSprite(ent:LocalToWorld(Vector(-hxo, headY, headZ)), 32, 32, Color(255, 248, 215, 225))
        render.DrawSprite(ent:LocalToWorld(Vector( hxo, headY, headZ)), 32, 32, Color(255, 248, 215, 225))
        render.DrawSprite(ent:LocalToWorld(Vector(-txo, tailY, tailZ)), tailSz, tailSz, Color(255, 30, 26, tailA))
        render.DrawSprite(ent:LocalToWorld(Vector( txo, tailY, tailZ)), tailSz, tailSz, Color(255, 30, 26, tailA))

        if braking then
            local thirdZ = isVan and 85 or (isExplorer and 76 or 66)
            local thirdY = isVan and -110 or (isExplorer and -101 or -58)
            if D then thirdY, thirdZ = D.y0 - 1.5, D.thirdZ or (D.tailZ + 6) end
            render.DrawSprite(ent:LocalToWorld(Vector(0, thirdY, thirdZ)), 24, 16, Color(255, 35, 30, 235))
        end
        if reversing then
            local revX, revZ = D and D.revX or 18, D and D.revZ or (tailZ - 2)
            render.DrawSprite(ent:LocalToWorld(Vector(-revX, tailY, revZ)), 24, 24, Color(245, 250, 255, 235))
            render.DrawSprite(ent:LocalToWorld(Vector( revX, tailY, revZ)), 24, 24, Color(245, 250, 255, 235))
        end
    end

    -- Blinking Amber Turn Signals & Hazard Lights (-X = LEFT, +X = RIGHT!)
    local sig = ent:GetNWInt("TBMG_TurnSignal", 0)
    if sig > 0 then
        local blinkOn = (math.floor(CurTime() * 2.7) % 2 == 0)
        if blinkOn then
            local headZ = isExplorer and 42 or (isVan and 32 or 34)
            local tailZ = isExplorer and 46 or (isVan and 40 or 35)
            local tailY = isVan and -110.8 or -106.5
            local headY = isVan and 104.8 or 102.5
            local ambCol = Color(255, 168, 20, 245)
            local txF, txR = 36, 36
            if D and D.turnXF then
                headZ, tailZ, headY, tailY = D.turnZF, D.turnZR, D.y1 + 2, D.y0 - 2
                txF, txR = D.turnXF, D.turnXR
            end

            if sig == 1 or sig == 3 then
                render.DrawSprite(ent:LocalToWorld(Vector(-txF, headY, headZ)), 30, 30, ambCol)
                render.DrawSprite(ent:LocalToWorld(Vector(-txR, tailY, tailZ)), 32, 32, ambCol)
            end
            if sig == 2 or sig == 3 then
                render.DrawSprite(ent:LocalToWorld(Vector( txF, headY, headZ)), 30, 30, ambCol)
                render.DrawSprite(ent:LocalToWorld(Vector( txR, tailY, tailZ)), 32, 32, ambCol)
            end
        end
    end

    -- Emergency Strobe Sprites (Blue Left / Red Right on Police; Blue Left / AMBER Right on Parking; Red/White on EMS & Fire!)
    if sirenOn and vmReady and vmReady.lb then
        local lb = vmReady.lb
        local flashRight = (math.floor(CurTime() * (isSwat and 9.0 or 8.5)) % 2 == 0)
        local colL, colR = Color(45, 128, 255, 245), (isParkingCar and Color(255, 185, 25, 245) or Color(255, 45, 45, 245))
        local colC = Color(255, 250, 238, 240)
        if isCoroner then colL, colR = Color(255, 178, 24, 248), Color(255, 178, 24, 248)
        elseif isAmbulance or isFireTruck then colL, colR = Color(255, 38, 38, 248), Color(255, 38, 38, 248) end
        local both = isCoroner or isAmbulance or isFireTruck
        if both then
            if flashRight then
                render.DrawSprite(ent:LocalToWorld(Vector(-lb.hx, lb.y, lb.z)), 64, 64, colL)
                render.DrawSprite(ent:LocalToWorld(Vector( lb.hx, lb.y, lb.z)), 64, 64, colR)
            else
                render.DrawSprite(ent:LocalToWorld(Vector(0, lb.y, lb.z)), 58, 58, colC)
            end
        elseif flashRight then
            render.DrawSprite(ent:LocalToWorld(Vector( lb.hx, lb.y, lb.z)), 60, 60, colR)
        else
            render.DrawSprite(ent:LocalToWorld(Vector(-lb.hx, lb.y, lb.z)), 60, 60, colL)
        end
        -- body warning lights of the ambulance / fire engine (same beat as the lit modules on the mesh)
        if D and D.strobes and flashRight then
            for _, q in ipairs(D.strobes) do
                render.DrawSprite(ent:LocalToWorld(Vector(q[1], q[2], q[3])), 34, 34, q[4] and colC or colL)
            end
        end
        -- grille / bumper strobes
        local gz = D and (D.grilleZ + 1) or 34
        if flashRight then
            render.DrawSprite(ent:LocalToWorld(Vector( 14, (D and D.y1 or 106) + 2, gz)), 28, 28, both and colL or colR)
        else
            render.DrawSprite(ent:LocalToWorld(Vector(-14, (D and D.y1 or 106) + 2, gz)), 28, 28, both and colC or colL)
        end
    elseif sirenOn then
        local flashRight = (math.floor(CurTime() * (isSwat and 9.0 or 8.5)) % 2 == 0)
        local colBlue  = Color(45, 128, 255, 245)
        local colRight = isParkingCar and Color(255, 185, 25, 245) or Color(255, 45, 45, 245)

        if isCoroner then
            local colAmber = Color(255, 178, 24, 248)
            local colWhite = Color(255, 250, 236, 235)
            if flashRight then
                render.DrawSprite(ent:LocalToWorld(Vector(-17, 32, 96.0)), 62, 62, colAmber)
                render.DrawSprite(ent:LocalToWorld(Vector( 17, 32, 96.0)), 62, 62, colAmber)
            else
                render.DrawSprite(ent:LocalToWorld(Vector(  0, 32, 96.0)), 56, 56, colWhite)
            end
        elseif isAmbulance or isFireTruck then
            local barY = isFireTruck and 38 or 32
            local barZ = 96.4
            local colRed   = Color(255, 38, 38, 248)
            local colWhite = Color(255, 250, 238, 240)
            if flashRight then
                render.DrawSprite(ent:LocalToWorld(Vector(-18, barY, barZ)), 66, 66, colRed)
                render.DrawSprite(ent:LocalToWorld(Vector( 18, barY, barZ)), 66, 66, colRed)
                render.DrawSprite(ent:LocalToWorld(Vector(-14, 108, 32)), 32, 32, colRed)
                render.DrawSprite(ent:LocalToWorld(Vector(-28, -110.5, 90)), 38, 38, colRed)
            else
                render.DrawSprite(ent:LocalToWorld(Vector(  0, barY, barZ)), 62, 62, colWhite)
                render.DrawSprite(ent:LocalToWorld(Vector( 14, 108, 32)), 32, 32, colWhite)
                render.DrawSprite(ent:LocalToWorld(Vector( 28, -110.5, 90)), 38, 38, colWhite)
            end
        elseif isSwat or isPoliceVan then
            local barZ = isSwat and 96.5 or 95.8
            if flashRight then
                render.DrawSprite(ent:LocalToWorld(Vector( 17, 32, barZ)), 64, 64, colRight)
                render.DrawSprite(ent:LocalToWorld(Vector( 11, 116, 48)), 30, 30, colRight)
            else
                render.DrawSprite(ent:LocalToWorld(Vector(-17, 32, barZ)), 64, 64, colBlue)
                render.DrawSprite(ent:LocalToWorld(Vector(-11, 116, 48)), 30, 30, colBlue)
            end
        else
            local barY = isExplorer and -4 or -14
            local barZ = isExplorer and 86.5 or 76
            local grlZ = isExplorer and 41 or 34
            if flashRight then
                render.DrawSprite(ent:LocalToWorld(Vector( 15, barY, barZ)), 58, 58, colRight)
                render.DrawSprite(ent:LocalToWorld(Vector( 14, 108, grlZ)), 28, 28, colRight)
            else
                render.DrawSprite(ent:LocalToWorld(Vector(-15, barY, barZ)), 58, 58, colBlue)
                render.DrawSprite(ent:LocalToWorld(Vector(-14, 108, grlZ)), 28, 28, colBlue)
            end
        end
    end
end

-- ============================================================================
-- PLAYER DRIVING CAMERA (1ST-PERSON COCKPIT & 3RD-PERSON CHASE CAM + HUD!)
--   Press [CTRL] or [V] anytime while driving a TBMG vehicle to toggle view!
-- ============================================================================

local TBMG_ThirdPersonVeh = false
local TBMG_PrevCamToggle  = false
local TBMG_CamDistSmooth  = 245

hook.Add("Think", "TBMG_VehicleCameraToggleKey", function()
    local ply = LocalPlayer()
    if not IsValid(ply) or not ply:InVehicle() then
        TBMG_PrevCamToggle = false
        return
    end
    local seat = ply:GetVehicle()
    if not IsValid(seat) or not seat:GetNWBool("TBMG_IsTBMGSeat", false) then return end

    local pressed = input.IsKeyDown(KEY_V) or input.IsKeyDown(KEY_LCONTROL) or input.IsKeyDown(KEY_RCONTROL)
    if pressed and not TBMG_PrevCamToggle then
        TBMG_ThirdPersonVeh = not TBMG_ThirdPersonVeh
        surface.PlaySound("buttons/lightswitch2.wav")
    end
    TBMG_PrevCamToggle = pressed
end)

hook.Add("CalcVehicleView", "TBMG_VehicleThirdPersonCam", function(vehSeat, ply, view)
    if not IsValid(vehSeat) or not vehSeat:GetNWBool("TBMG_IsTBMGSeat", false) then return end
    local parentVeh = vehSeat:GetNWEntity("TBMG_ParentVehicle")
    if not IsValid(parentVeh) then return end

    if not TBMG_ThirdPersonVeh then
        -- Crisp First-Person Cockpit View looking right over the detailed dashboard & spinning wheel!
        return view
    end

    local vType = parentVeh:GetNWString("TBMG_VehicleType", "")
    local cls   = parentVeh:GetClass()
    local isBig = (cls == "ent_tbmg_truck_driver" or cls == "ent_mcpd_semi" or cls == "ent_mcpd_apc")
    local isVan = (cls == "ent_tbmg_van" or cls == "ent_tbmg_ambulance" or cls == "ent_tbmg_firetruck"
                or cls == "ent_tbmg_coroner_van" or cls == "ent_mcpd_swat_van"
                or vType == "police_van" or vType == "swat_van")

    local wantDist = isBig and 345 or (isVan and 280 or 235)
    local pivotZ   = isBig and 118 or (isVan and 92 or 68)
    local pivot    = parentVeh:GetPos() + Vector(0, 0, pivotZ)

    -- Free mouse orbit in 3rd person using view.angles!
    local camAng   = Angle(math.Clamp(view.angles.p, -25, 65), view.angles.y, 0)
    local backDir  = -camAng:Forward()
    local desired  = pivot + backDir * wantDist + Vector(0, 0, 22)

    local tr = util.TraceHull({
        start  = pivot,
        endpos = desired,
        mins   = Vector(-8, -8, -8),
        maxs   = Vector( 8,  8,  8),
        filter = { parentVeh, vehSeat, ply },
        mask   = MASK_SOLID_BRUSHONLY,
    })

    local hitDist = tr.Hit and (tr.Fraction * wantDist - 12) or wantDist
    TBMG_CamDistSmooth = Lerp(math.min(1, FrameTime() * 14), TBMG_CamDistSmooth, math.max(55, hitDist))

    view.origin = pivot + backDir * TBMG_CamDistSmooth + Vector(0, 0, 22 * (TBMG_CamDistSmooth / wantDist))
    view.angles = camAng
    view.drawviewer = true
    return view
end)

hook.Add("HUDPaint", "TBMG_VehicleDriverHUD", function()
    local ply = LocalPlayer()
    if not IsValid(ply) or not ply:InVehicle() then return end
    local seat = ply:GetVehicle()
    if not IsValid(seat) or not seat:GetNWBool("TBMG_IsTBMGSeat", false) then return end
    local veh = seat:GetNWEntity("TBMG_ParentVehicle")
    if not IsValid(veh) then return end

    local spdU   = veh:GetVelocity():Length2D()
    local mph    = math.floor(spdU * 0.0568 + 0.5)
    local isRev  = veh:GetNWBool("TBMG_Reversing", false)
    local gear   = isRev and "R" or ((mph >= 2) and "D" or "P")
    local camTxt = TBMG_ThirdPersonVeh and "3RD PERSON" or "1ST PERSON"

    local w, h = 264, 78
    local x, y = ScrW() - w - 24, ScrH() - h - 24
    draw.RoundedBox(8, x, y, w, h, Color(12, 16, 24, 210))
    surface.SetDrawColor(56, 148, 245, 190)
    surface.DrawOutlinedRect(x, y, w, h, 1)

    draw.SimpleText(tostring(mph) .. " MPH", "TBMG_MCPD_Rear", x + 16, y + 26, Color(240, 248, 255), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    draw.SimpleText("GEAR: " .. gear, "DermaDefaultBold", x + w - 14, y + 18, isRev and Color(255, 168, 72) or Color(102, 238, 152), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
    draw.SimpleText(camTxt .. " [CTRL / V]", "DermaDefaultBold", x + w - 14, y + 38, Color(138, 206, 255), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
    draw.SimpleText("W/A/S/D Drive • SPACE Brake • SHIFT Boost • R Siren", "DermaDefault", x + w * 0.5, y + 62, Color(190, 205, 224), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end)
