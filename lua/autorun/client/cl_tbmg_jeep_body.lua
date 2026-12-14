--[[===========================================================================
    TBMG vehicle drawing (client)
    ---------------------------------------------------------------------------
    Every vehicle is a real compiled model (models/tbmg/vehicles/, built by
    tools/vehicles/build.py). That model is the entity's own model, so it is
    also what you collide with. This file adds what moves: spinning and
    steering wheels, the seated driver, the steering wheel, light bar flashes,
    opening ambulance doors, and the head / tail / signal / siren glows.
    The driving camera and speed HUD are at the bottom.

    Vehicle space (cars and vans): +Y = nose, +X = right, +Z = up.
    Semi tractor and trailer: +X = nose, +Y = left.
===========================================================================--]]

if not CLIENT then return end

TBMG_JEEP_BODY = TBMG_JEEP_BODY or {}
local VB = TBMG_JEEP_BODY

-- Speed and distance units (hold C > TBMG Settings > Speedometer). One map unit is an inch.
local UseKm = CreateClientConVar("tbmg_speed_kmh", "1", true, true, "TBMG speed and distance: 1 = kilometers, 0 = miles")

function TBMG_SpeedText(unitsPerSec)
    if UseKm:GetBool() then return math.floor(unitsPerSec * 0.09144 + 0.5) .. " KM/H" end
    return math.floor(unitsPerSec * 0.0568 + 0.5) .. " MPH"
end

function TBMG_DistanceText(units)
    if UseKm:GetBool() then
        local m = units * 0.0254
        if m >= 1000 then return string.format("%.1f km", m / 1000) end
        return math.floor(m) .. " m"
    end
    if units >= 12000 then return string.format("%.1f mi", units / 63360) end
    return math.floor(units / 12) .. " ft"
end

function TBMG_AddUnitsForm(parent)
    local form = vgui.Create("DForm", parent)
    form:Dock(TOP)
    form:DockMargin(4, 4, 4, 8)
    form:SetName("Speedometer (your own setting)")
    local box = form:ComboBox("Show speed in")
    box:SetSortItems(false)
    box:AddChoice("Kilometers (km/h)", "1", UseKm:GetBool())
    box:AddChoice("Miles (mph)", "0", not UseKm:GetBool())
    box.OnSelect = function(_, _, _, data) RunConsoleCommand("tbmg_speed_kmh", data) end
    form:SetExpanded(false)          -- closed until clicked, like every other section
end

-- Semis are moved by script and have no engine velocity, so ask them how fast they are going
local function VehicleSpeed(veh)
    if veh.GetCabSpeed then return math.abs(veh:GetCabSpeed()) end
    return veh:GetVelocity():Length2D()
end

local GlowMat = Material("sprites/light_glow02_add")
local WHITE   = Color(255, 255, 255)

surface.CreateFont("TBMG_MCPD_Rear", { font = "Arial Black", size = 36, weight = 900, antialias = true })

-- Clientside models shared by every vehicle (wheels, steering wheel, doors)
local pool = {}
local function Pooled(path)
    local m = pool[path]
    if IsValid(m) then return m end
    m = ClientsideModel(path, RENDERGROUP_OPAQUE)
    if not IsValid(m) then return nil end
    m:SetNoDraw(true)
    pool[path] = m
    return m
end

local function DrawProp(m, pos, ang, scale)
    if scale then
        local mx = Matrix()
        mx:Scale(scale)
        m:EnableMatrix("RenderMultiply", mx)
    end
    m:SetPos(pos)
    m:SetAngles(ang)
    m:SetupBones()
    m:DrawModel()
end

local function EnsureDriver(ent, mdlPath)
    if IsValid(ent.DriverMdl) then
        if ent.DriverWant == mdlPath then return ent.DriverMdl end
        ent.DriverMdl:Remove()                  -- someone else is at the wheel now
    end
    ent.DriverWant = mdlPath
    -- Models without a driving animation would T-pose, so fall back to the police player model
    local function TrySeat(path)
        local m = ClientsideModel(path, RENDERGROUP_OPAQUE)
        if not IsValid(m) then return nil end
        for _, name in ipairs({ "drive_jeep", "drive_airboat", "sit_rollercoaster", "sit" }) do
            local seq = m:LookupSequence(name)
            if seq and seq >= 0 then
                m:ResetSequence(seq)
                m:SetCycle(0.5)
                m:SetNoDraw(true)
                return m
            end
        end
        m:Remove()
        return nil
    end
    ent.DriverMdl = TrySeat(mdlPath or "models/player/police.mdl") or TrySeat("models/player/police.mdl")
    return ent.DriverMdl
end

--[[
    opts: col (paint, only used when the body is not the entity itself), skin, driverModel,
          hasDriver, sirenOn, steer (degrees), speed (signed, forward), bull (ram bar)
--]]
function VB.Draw(ent, variant, opts)
    local info = TBMG_VehInfo(variant)
    if not info then
        if ent.DrawModel then ent:DrawModel() end
        return
    end

    -- The entity normally carries the model itself. Stand-ins (spawn icons) borrow a shared one.
    local body, own = ent, true
    if not (isentity(ent) and string.lower(ent:GetModel() or "") == info.model) then
        body, own = Pooled(info.model), false
        if not body then return end
        body:SetPos(ent:GetPos())
        body:SetAngles(ent:GetAngles())
    end

    local now = CurTime()
    local dt  = FrameTime()
    local speed = opts.speed
    if not speed then speed = ent:GetVelocity():Dot(-ent:GetRight()) end
    local steer = opts.steer or (ent:GetNWFloat("TBMG_Steer", 0) * 30)
    if ent.TBMG_LastDraw ~= now then          -- Draw can run more than once per frame
        ent.TBMG_LastDraw = now
        ent.TBMG_SteerDeg = Lerp(math.min(1, dt * 10), ent.TBMG_SteerDeg or steer, steer)
        ent.TBMG_Dist     = (ent.TBMG_Dist or 0) + speed * dt
    end
    local steerDeg = ent.TBMG_SteerDeg or steer
    local baseYaw  = info.xnose and -90 or 0

    -- a blown-up wreck is burnt black, wheels and doors and all
    local burnt = own and ent:GetNWInt("TBMG_DamageStage", 0) >= 3
    if burnt then render.SetColorModulation(0.2, 0.18, 0.17) end

    -- a long way off, the body with its built-in wheels is all anyone can make out
    local far = own and ent:GetPos():DistToSqr(EyePos()) > 2800 * 2800

    -- Driver and steering wheel go first so the window glass tints them
    if not far and opts.hasDriver and not ent:GetNWBool("TBMG_PlayerDriven", false) then
        local drv = EnsureDriver(ent, opts.driverModel)
        if IsValid(drv) then
            if ent.TBMG_Dress and not drv.TBMG_Dressed then
                drv.TBMG_Dressed = true
                ent.TBMG_Dress(drv)
            end
            if ent.TBMG_Uniform and drv.TBMG_Uniform ~= ent.TBMG_Uniform then
                drv.TBMG_Uniform = ent.TBMG_Uniform
                TBMG_GUARD.Dress(drv, ent.TBMG_Uniform)
            end
            drv:SetPoseParameter("vehicle_steer", -steerDeg / 30)
            drv:FrameAdvance(dt)
            drv:SetPos(ent:LocalToWorld(info.seat))
            drv:SetAngles(ent:LocalToWorldAngles(Angle(0, info.xnose and 0 or 90, 0)))
            drv:SetupBones()
            drv:DrawModel()
        end
    end
    if info.steer and not far then
        local sw = Pooled(TBMG_VEHMODEL_STEER)
        if sw then
            local ang = ent:LocalToWorldAngles(Angle(0, baseYaw, -22))
            ang:RotateAroundAxis(-ang:Right(), -steerDeg * 2.4)
            DrawProp(sw, ent:LocalToWorld(info.steer), ang)
        end
    end

    local skin = opts.skin
    if not skin and not own then skin = TBMG_VehSkin(info, opts.col) end
    if skin and body:GetSkin() ~= skin then body:SetSkin(skin) end

    if info.hasBar then
        local group = body:FindBodygroupByName("lightbar")
        local state = opts.bar or 0
        if opts.sirenOn then state = (math.floor(now * 8.5) % 2 == 0) and 2 or 1 end
        if group >= 0 then body:SetBodygroup(group, state) end
    end
    if info.hasBull then
        local group = body:FindBodygroupByName("bull")
        if group >= 0 then body:SetBodygroup(group, opts.bull and 1 or 0) end
    end

    -- The model has parked wheels built in (seen in shadows); hide them and draw turning ones
    local wheelGroup = not far and info.wheels and body:FindBodygroupByName("wheels") or -1
    if wheelGroup >= 0 then body:SetBodygroup(wheelGroup, 1) end
    if not own then body:SetupBones() end
    body:DrawModel()
    if wheelGroup >= 0 then body:SetBodygroup(wheelGroup, 0) end

    for _, wh in ipairs(not far and info.wheels or {}) do
        local m = Pooled(TBMG_VEHMODEL_WHEELS[wh.style])
        if m then
            local spin = math.deg((ent.TBMG_Dist or 0) / wh.r) % 360
            local yaw  = baseYaw + (wh.left and 180 or 0) + (wh.front and steerDeg or 0)
            DrawProp(m, ent:LocalToWorld(wh.pos), ent:LocalToWorldAngles(Angle(0, yaw, wh.left and spin or -spin)),
                Vector(wh.w / 5, wh.r / 16, wh.r / 16))
        end
    end

    if info.doors then
        -- the empty stretcher rides in the back until the paramedics take it out
        if (ent.TBMG_DoorFrac or 0) > 0 and not ent:GetNWBool("TBMG_StretcherOut", false) then
            local m = Pooled("models/tbmg/vehicles/stretcher_low.mdl")
            if m then DrawProp(m, ent:LocalToWorld(Vector(-11, -68, 39)), ent:GetAngles()) end
        end

        local target = ent:GetNWBool("TBMG_RearDoors", false) and 1 or 0
        ent.TBMG_DoorFrac = math.Approach(ent.TBMG_DoorFrac or target, target, dt * 1.6)
        local frac = math.EaseInOut(ent.TBMG_DoorFrac, 0.3, 0.3)
        for _, door in ipairs(info.doors) do
            local m = Pooled(door.model)
            if m then
                DrawProp(m, ent:LocalToWorld(door.hinge), ent:LocalToWorldAngles(Angle(0, door.swing * frac, 0)))
            end
        end
    end

    if burnt then render.SetColorModulation(1, 1, 1) end
end

-- Same call the entities have always used
function VB.DrawFilledJeep(ent, variant, bodyCol, driverModel, hasDriver, sirenOn)
    VB.Draw(ent, variant, { col = bodyCol or WHITE, driverModel = driverModel, hasDriver = hasDriver, sirenOn = sirenOn })
end

function VB.Cleanup(ent)
    if IsValid(ent.DriverMdl) then ent.DriverMdl:Remove() end
end

function VB.DrawLights(ent, hasDriver, sirenOn, variant)
    if ent:GetNWInt("TBMG_DamageStage", 0) >= 3 then return end          -- nothing on a burnt-out wreck works
    local info = TBMG_VehInfo(variant or ent:GetNWString("TBMG_ModelKey", "civilian"))
    if not info then return end
    render.SetMaterial(GlowMat)

    local function Glow(p, size, col)
        render.DrawSprite(ent:LocalToWorld(p), size, size, col)
    end

    if hasDriver or ent:GetNWBool("TBMG_PlayerDriven", false) then
        local spd = VehicleSpeed(ent)
        local lastSpd = ent.LastClientSpeed or spd
        ent.LastClientSpeed = spd
        local braking = ent:GetNWBool("TBMG_Braking", false) or (spd < lastSpd - 3.5) or (spd < 38)

        for _, p in ipairs(info.head) do Glow(p, 32, Color(255, 248, 215, 225)) end
        for _, p in ipairs(info.tail) do Glow(p, braking and 38 or 22, Color(255, 30, 26, braking and 250 or 175)) end
        if ent:GetNWBool("TBMG_Reversing", false) then
            for _, p in ipairs(info.rev) do Glow(p, 24, Color(245, 250, 255, 235)) end
        end
    end

    local sig = ent:GetNWInt("TBMG_TurnSignal", 0)
    if sig > 0 and math.floor(CurTime() * 2.7) % 2 == 0 then
        local amber = Color(255, 168, 20, 245)
        for _, list in ipairs({ info.turnf, info.turnr }) do
            for _, p in ipairs(list) do
                local isLeft
                if info.xnose then isLeft = p.y > 0 else isLeft = p.x < 0 end
                if sig == 3 or (sig == 1 and isLeft) or (sig == 2 and not isLeft) then Glow(p, 32, amber) end
            end
        end
    end

    if sirenOn then
        local phase = (math.floor(CurTime() * 8.5) % 2 == 0) and 2 or 1
        for _, s in ipairs(info.strobes or {}) do
            if s.phase == phase then Glow(s.pos, s.pos.z > 66 and 60 or 30, s.col) end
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
        if vehSeat:GetNWBool("TBMG_IsTaxiSeat", false) then
            view.origin = parentVeh:LocalToWorld(Vector(14, -40, 50))     -- rider's eyes, under the roof
        end
        -- Crisp First-Person Cockpit View looking right over the detailed dashboard & spinning wheel!
        return view
    end

    local vType = parentVeh:GetNWString("TBMG_VehicleType", "")
    local cls   = parentVeh:GetClass()
    local isBig = (cls == "ent_tbmg_truck_driver" or cls == "ent_mcpd_semi" or cls == "ent_mcpd_apc")
    local isVan = (cls == "ent_tbmg_dot_truck" or cls == "ent_tbmg_van" or cls == "ent_tbmg_ambulance" or cls == "ent_tbmg_firetruck"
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
    if not IsValid(veh) or seat:GetNWBool("TBMG_IsTaxiSeat", false) then return end   -- riders get the meter instead

    local spdU   = VehicleSpeed(veh)
    local isRev  = veh:GetNWBool("TBMG_Reversing", false)
    local gear   = isRev and "R" or ((spdU >= 35) and "D" or "P")
    local camTxt = TBMG_ThirdPersonVeh and "3RD PERSON" or "1ST PERSON"

    local w, h = 264, 78
    local x, y = ScrW() - w - 24, ScrH() - h - 24
    draw.RoundedBox(8, x, y, w, h, Color(12, 16, 24, 210))
    surface.SetDrawColor(56, 148, 245, 190)
    surface.DrawOutlinedRect(x, y, w, h, 1)

    draw.SimpleText(TBMG_SpeedText(spdU), "TBMG_MCPD_Rear", x + 16, y + 26, Color(240, 248, 255), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    draw.SimpleText("GEAR: " .. gear, "DermaDefaultBold", x + w - 14, y + 18, isRev and Color(255, 168, 72) or Color(102, 238, 152), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
    draw.SimpleText(camTxt .. " [CTRL / V]", "DermaDefaultBold", x + w - 14, y + 38, Color(138, 206, 255), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
    draw.SimpleText("W/A/S/D Drive • SPACE Brake • SHIFT Boost • R Siren", "DermaDefault", x + w * 0.5, y + 62, Color(190, 205, 224), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end)
