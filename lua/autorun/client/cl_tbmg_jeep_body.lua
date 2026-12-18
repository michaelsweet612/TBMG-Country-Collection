--[[===========================================================================
    TBMG vehicle drawing (client)
    ---------------------------------------------------------------------------
    Every vehicle is a real compiled model (models/tbmg/vehicles/, built by
    tools/vehicles/build.py). That model is the entity's own model, so it is
    also what you collide with. It is ONE piece: wheels built in, black
    windows, no interior and no driver, so lots of vehicles stay smooth.
    This file adds the light bar flashes, the opening ambulance doors and the
    head / tail / signal / siren lights. Headlights come on by themselves when
    it is dark. The driving camera (third person only) is at the bottom; the
    speedometer is in cl_tbmg_speedo.lua.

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

-- Clientside models shared by every vehicle (ambulance doors, stretcher, spawn icons)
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

local function DrawProp(m, pos, ang)
    m:SetPos(pos)
    m:SetAngles(ang)
    m:SetupBones()
    m:DrawModel()
end

-- The wheels are bones of the one model: they roll by how far the vehicle has moved, and the front pair steer with the turn.
local function TurnWheels(ent, info)
    local wheels = info.wheels
    if not wheels then return end
    local model = ent:GetModel()
    if ent.TBMG_WheelModel ~= model then
        ent.TBMG_WheelModel, ent.TBMG_Bones = model, {}
        for i = 1, #wheels do ent.TBMG_Bones[i] = ent:LookupBone("wheel" .. (i - 1)) or -1 end
        ent.TBMG_Spin, ent.TBMG_Steer, ent.TBMG_LastPos, ent.TBMG_LastYaw = 0, 0, ent:GetPos(), ent:GetAngles().y
    end

    local pos, yaw = ent:GetPos(), ent:GetAngles().y
    local nose = info.xnose and ent:GetForward() or -ent:GetRight()
    local moved = (pos - ent.TBMG_LastPos):Dot(nose)
    if math.abs(moved) < 0.4 then return end                             -- standing still: leave them as they are
    local turned = math.AngleDifference(yaw, ent.TBMG_LastYaw)
    ent.TBMG_LastPos, ent.TBMG_LastYaw = pos, yaw
    if math.abs(moved) > 300 then return end                             -- picked up and put somewhere else

    ent.TBMG_Spin = (ent.TBMG_Spin + math.deg(moved / wheels[1].r)) % 360
    local steer = math.Clamp(math.deg(math.atan(math.rad(turned) * 125 / moved)), -30, 30)
    ent.TBMG_Steer = Lerp(math.min(1, FrameTime() * 9), ent.TBMG_Steer, steer)

    for i, wh in ipairs(wheels) do
        local bone = ent.TBMG_Bones[i]
        if bone >= 0 then
            local turn = wh.front and ent.TBMG_Steer or 0
            ent:ManipulateBoneAngles(bone, info.xnose and Angle(0, turn, ent.TBMG_Spin) or Angle(ent.TBMG_Spin, turn, 0))
        end
    end
end

-- Is the camera inside the body?  Then the body is not drawn: you see out, never the inside of the model.
local function CameraInside(ent, body)
    local mins, maxs = body:GetModelBounds()
    local p = ent:WorldToLocal(EyePos())
    return p.x > mins.x + 4 and p.x < maxs.x - 4 and p.y > mins.y + 4 and p.y < maxs.y - 4 and p.z > 18 and p.z < maxs.z - 3
end

--[[
    opts: col (paint, only used when the body is not the entity itself), skin, bar, sirenOn, bull (ram bar)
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

    -- a blown-up wreck is burnt black, wheels and doors and all
    local burnt = own and ent:GetNWInt("TBMG_DamageStage", 0) >= 3
    if burnt then render.SetColorModulation(0.2, 0.18, 0.17) end

    local skin = opts.skin
    if not skin and not own then skin = TBMG_VehSkin(info, opts.col) end
    if skin and body:GetSkin() ~= skin then body:SetSkin(skin) end

    if info.hasBar then
        local group = body:FindBodygroupByName("lightbar")
        local state = opts.bar or 0
        if opts.sirenOn then state = (math.floor(CurTime() * 8.5) % 2 == 0) and 2 or 1 end
        if group >= 0 then body:SetBodygroup(group, state) end
    end
    if info.hasBull then
        local group = body:FindBodygroupByName("bull")
        if group >= 0 then body:SetBodygroup(group, opts.bull and 1 or 0) end
    end

    -- the ambulance's shut doors are part of the body; the swinging ones only exist while they are open
    local frac = 0
    if info.doors then
        local target = ent:GetNWBool("TBMG_RearDoors", false) and 1 or 0
        ent.TBMG_DoorFrac = math.Approach(ent.TBMG_DoorFrac or target, target, FrameTime() * 1.6)
        frac = ent.TBMG_DoorFrac
        local group = body:FindBodygroupByName("doors")
        if group >= 0 then body:SetBodygroup(group, frac > 0 and 1 or 0) end
    end

    if own then TurnWheels(ent, info) else body:SetupBones() end
    if not (own and CameraInside(ent, body)) then body:DrawModel() end

    if frac > 0 then
        -- the inside only exists while the doors are open
        local inside = Pooled("models/tbmg/vehicles/amb_inside.mdl")
        if inside then DrawProp(inside, ent:GetPos(), ent:GetAngles()) end

        -- the empty stretcher rides in the back until the paramedics take it out
        if not ent:GetNWBool("TBMG_StretcherOut", false) then
            local m = Pooled("models/tbmg/vehicles/stretcher_low.mdl")
            if m then DrawProp(m, ent:LocalToWorld(Vector(-11, -68, 39)), ent:GetAngles()) end
        end
        local swing = math.EaseInOut(frac, 0.3, 0.3)
        for _, door in ipairs(info.doors) do
            local m = Pooled(door.model)
            if m then
                DrawProp(m, ent:LocalToWorld(door.hinge), ent:LocalToWorldAngles(Angle(0, door.swing * swing, 0)))
            end
        end
    end

    if burnt then render.SetColorModulation(1, 1, 1) end
end

-- Same call the entities have always used
function VB.DrawFilledJeep(ent, variant, bodyCol, driverModel, hasDriver, sirenOn)
    VB.Draw(ent, variant, { col = bodyCol or WHITE, driverModel = driverModel, hasDriver = hasDriver, sirenOn = sirenOn })
end

function VB.Cleanup() end          -- nothing per vehicle to throw away any more

-- ---- headlights come on by themselves when it is dark
local DarkBelow = CreateClientConVar("tbmg_headlight_dark", "0.06", true, false,
    "TBMG vehicles switch their headlights on when the light around them is under this (0 = never)")

local function Brightness(c) return c.x * 0.2126 + c.y * 0.7152 + c.z * 0.0722 end

function VB.IsDark(ent)
    if not isentity(ent) then return false end          -- spawn icon stand-ins keep them off
    if GetGlobalBool("tbmg_night", false) then return true end      -- the night switch on tbmg_main_city
    local now = CurTime()
    if now >= (ent.TBMG_DarkNext or 0) then
        ent.TBMG_DarkNext = now + 0.5 + math.Rand(0, 0.25)
        local at = ent:GetPos()
        local light = math.max(Brightness(render.GetLightColor(at + Vector(0, 0, 90))),
                               Brightness(render.GetLightColor(at + Vector(0, 0, 170))))
        -- a bit of slack so they do not flicker at dusk or under street lamps
        ent.TBMG_Dark = light < DarkBelow:GetFloat() * (ent.TBMG_Dark and 1.5 or 1)
    end
    return ent.TBMG_Dark == true
end

--- Lighting up the road is expensive, so only do it in the dark and close to you
function VB.NightNear(ent)
    return VB.IsDark(ent) and ent:GetPos():DistToSqr(EyePos()) < 1400 * 1400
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

        local dark = VB.IsDark(ent)
        if dark then
            for _, p in ipairs(info.head) do Glow(p, 32, Color(255, 248, 215, 225)) end
        end
        if dark or braking then
            for _, p in ipairs(info.tail) do Glow(p, braking and 38 or 22, Color(255, 30, 26, braking and 250 or 175)) end
        end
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
-- PLAYER DRIVING CAMERA (third person only: the vehicles have no inside)
-- ============================================================================

local TBMG_PrevCamToggle = false
local TBMG_CamDistSmooth = 245

-- trying to go to first person just shows a tip at the side
hook.Add("Think", "TBMG_VehicleCameraToggleKey", function()
    local ply = LocalPlayer()
    if not IsValid(ply) or not ply:InVehicle() then
        TBMG_PrevCamToggle = false
        return
    end
    local seat = ply:GetVehicle()
    if not IsValid(seat) or not seat:GetNWBool("TBMG_IsTBMGSeat", false) then return end

    local pressed = input.IsKeyDown(KEY_V) or input.IsKeyDown(KEY_LCONTROL) or input.IsKeyDown(KEY_RCONTROL)
    if pressed and not TBMG_PrevCamToggle and not IsValid(vgui.GetKeyboardFocus()) and not gui.IsGameUIVisible() then
        notification.AddLegacy("Hint: First person is unavailable due to optimization reasons.", NOTIFY_HINT, 5)
        surface.PlaySound("ambient/water/drip" .. math.random(1, 4) .. ".wav")
    end
    TBMG_PrevCamToggle = pressed
end)

hook.Add("CalcVehicleView", "TBMG_VehicleThirdPersonCam", function(vehSeat, ply, view)
    if not IsValid(vehSeat) or not vehSeat:GetNWBool("TBMG_IsTBMGSeat", false) then return end
    local parentVeh = vehSeat:GetNWEntity("TBMG_ParentVehicle")
    if not IsValid(parentVeh) then return end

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
    view.drawviewer = false           -- you are behind black glass; no need to draw you
    return view
end)
