--[[===========================================================================
    TBMG Taxi (client): the destination map, the rider's meter and the
    destination marker.
===========================================================================--]]

if not CLIENT then return end

local MAP_SIZE = 1024
local frame, taxi, places, route
local view = { x = 0, y = 0, span = 7000 }
local mapDirty, rendering = false, false
local mapRT, mapMat

surface.CreateFont("TBMG_TaxiTitle", { font = "Arial Black", size = 24, weight = 900 })
surface.CreateFont("TBMG_TaxiText",  { font = "Arial", size = 17, weight = 700 })

local YELLOW, DARK, INK = Color(245, 186, 14), Color(18, 20, 26, 245), Color(236, 240, 246)

local function EnsureMapTarget()
    if mapRT then return end
    mapRT = GetRenderTarget("tbmg_taxi_map", MAP_SIZE, MAP_SIZE)
    mapMat = CreateMaterial("tbmg_taxi_map_mat", "UnlitGeneric", { ["$basetexture"] = mapRT:GetName(), ["$ignorez"] = 1 })
end

-- Height to photograph the map from: just under the sky above the taxi
local function CameraHeight()
    local from = IsValid(taxi) and taxi:GetPos() or LocalPlayer():GetPos()
    local tr = util.TraceLine({ start = from + Vector(0, 0, 80), endpos = from + Vector(0, 0, 32000), mask = MASK_SOLID_BRUSHONLY })
    if tr.HitSky then return math.min(tr.HitPos.z - 8, from.z + 5000) end
    return from.z + 2600
end

hook.Add("PostRender", "TBMG_TaxiMapShot", function()
    if not mapDirty or not IsValid(frame) then return end
    mapDirty, rendering = false, true
    EnsureMapTarget()
    local half = view.span / 2
    render.PushRenderTarget(mapRT)
    render.Clear(24, 30, 36, 255, true, true)
    render.RenderView({
        origin = Vector(view.x, view.y, CameraHeight()), angles = Angle(90, 90, 0),
        x = 0, y = 0, w = MAP_SIZE, h = MAP_SIZE,
        ortho = { left = -half, right = half, top = -half, bottom = half },
        znear = 4, zfar = 30000,
        drawhud = false, drawviewmodel = false, dopostprocess = false, drawmonitors = false,
    })
    render.PopRenderTarget()
    rendering = false
end)

hook.Add("PreDrawSkyBox", "TBMG_TaxiMapNoSky", function() if rendering then return true end end)
hook.Add("SetupWorldFog", "TBMG_TaxiMapNoFog", function()
    if not rendering then return end
    render.FogMode(MATERIAL_FOG_NONE)
    return true
end)

local function Order(pos, findGround)
    if not IsValid(taxi) then return end
    net.Start("TBMG_TaxiGo")
        net.WriteEntity(taxi)
        net.WriteVector(pos)
        net.WriteBool(findGround == true)
    net.SendToServer()
    surface.PlaySound("buttons/button14.wav")
    if IsValid(frame) then frame:Close() end
end

local function StyledButton(parent, text, onClick)
    local b = parent:Add("DButton")
    b:Dock(TOP)
    b:DockMargin(0, 0, 0, 6)
    b:SetTall(34)
    b:SetText("")
    b.Paint = function(self, w, h)
        draw.RoundedBox(6, 0, 0, w, h, self:IsHovered() and Color(60, 68, 84) or Color(38, 44, 56))
        draw.SimpleText(text, "TBMG_TaxiText", 10, h / 2, INK, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end
    b.DoClick = onClick
    return b
end

local function OpenMenu()
    if IsValid(frame) then frame:Remove() end
    local size = math.floor(math.min(ScrH() * 0.78, ScrW() * 0.6))

    frame = vgui.Create("DFrame")
    frame:SetSize(size + 276, size + 62)
    frame:Center()
    frame:SetTitle("")
    frame:MakePopup()
    frame:SetKeyboardInputEnabled(false)
    frame.Paint = function(_, w, h)
        draw.RoundedBox(10, 0, 0, w, h, DARK)
        draw.SimpleText("TBMG TAXI  -  Where to?", "TBMG_TaxiTitle", 12, 8, YELLOW)
        draw.SimpleText("Click the map to drive there  •  Scroll to zoom  •  Right-drag to move", "TBMG_TaxiText", 14, h - 20, Color(160, 172, 190))
    end

    local map = frame:Add("DPanel")
    map:SetPos(10, 34)
    map:SetSize(size, size)
    map:SetCursor("crosshair")

    local function ToScreen(p)
        return (p.x - view.x) / view.span * size + size / 2, size / 2 - (p.y - view.y) / view.span * size
    end
    local function ToWorld(sx, sy)
        return Vector(view.x + (sx / size - 0.5) * view.span, view.y - (sy / size - 0.5) * view.span, 0)
    end

    map.Paint = function(self, w, h)
        if mapMat then
            surface.SetDrawColor(255, 255, 255)
            surface.SetMaterial(mapMat)
            surface.DrawTexturedRect(0, 0, w, h)
        else
            draw.RoundedBox(0, 0, 0, w, h, Color(24, 30, 36))
        end

        if self.DragFrom then
            local mx, my = self:CursorPos()
            view.x = self.DragView.x - (mx - self.DragFrom.x) / size * view.span
            view.y = self.DragView.y + (my - self.DragFrom.y) / size * view.span
            if not input.IsMouseDown(MOUSE_RIGHT) then self.DragFrom, mapDirty = nil, true end
        end

        if route and IsValid(taxi) and taxi:GetTaxiState() == TBMG_TAXI_DRIVING then
            surface.SetDrawColor(70, 190, 255)
            for i = 2, #route do
                local x1, y1 = ToScreen(route[i - 1])
                local x2, y2 = ToScreen(route[i])
                for o = -1, 1 do surface.DrawLine(x1 + o, y1, x2 + o, y2) surface.DrawLine(x1, y1 + o, x2, y2 + o) end
            end
        end
        for _, place in ipairs(places or {}) do
            local x, y = ToScreen(place[2])
            draw.RoundedBox(4, x - 4, y - 4, 8, 8, Color(120, 230, 150))
            draw.SimpleTextOutlined(place[1], "DermaDefaultBold", x, y - 11, INK, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER, 1, color_black)
        end
        if IsValid(taxi) then
            local x, y = ToScreen(taxi:GetPos())
            local nose = -taxi:GetRight()
            surface.SetDrawColor(YELLOW)
            draw.NoTexture()
            surface.DrawPoly({
                { x = x + nose.x * 12, y = y - nose.y * 12 },
                { x = x - nose.x * 7 - nose.y * 7, y = y + nose.y * 7 - nose.x * 7 },
                { x = x - nose.x * 7 + nose.y * 7, y = y + nose.y * 7 + nose.x * 7 },
            })
            draw.SimpleTextOutlined("YOU", "DermaDefaultBold", x, y + 16, YELLOW, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER, 1, color_black)
        end
        local mx, my = self:CursorPos()
        if self:IsHovered() then
            surface.SetDrawColor(255, 255, 255, 140)
            surface.DrawLine(mx - 9, my, mx + 9, my)
            surface.DrawLine(mx, my - 9, mx, my + 9)
        end
    end
    map.OnMousePressed = function(self, code)
        local mx, my = self:CursorPos()
        if code == MOUSE_LEFT then
            Order(ToWorld(mx, my), true)
        elseif code == MOUSE_RIGHT then
            self.DragFrom, self.DragView = { x = mx, y = my }, { x = view.x, y = view.y }
        end
    end
    map.OnMouseWheeled = function(_, delta)
        view.span = math.Clamp(view.span * (delta > 0 and 0.75 or 1.33), 1500, 32000)
        mapDirty = true
        return true
    end

    local side = frame:Add("DScrollPanel")
    side:SetPos(size + 20, 34)
    side:SetSize(246, size)

    StyledButton(side, "Where I'm looking", function()
        local ply = LocalPlayer()
        local eye = ply:EyePos()
        local tr = util.TraceLine({ start = eye, endpos = eye + ply:EyeAngles():Forward() * 30000, mask = MASK_SOLID_BRUSHONLY })
        if tr.Hit and not tr.HitSky then Order(tr.HitPos, false) else surface.PlaySound("buttons/button10.wav") end
    end)
    StyledButton(side, "Surprise me", function()
        if not IsValid(taxi) then return end
        local a, r = math.Rand(0, math.pi * 2), math.Rand(2500, 6000)
        Order(taxi:GetPos() + Vector(math.cos(a) * r, math.sin(a) * r, 0), true)
    end)
    StyledButton(side, "Stop here", function()
        if not IsValid(taxi) then return end
        net.Start("TBMG_TaxiStop")
            net.WriteEntity(taxi)
        net.SendToServer()
        frame:Close()
    end)
    for _, place in ipairs(places or {}) do
        StyledButton(side, place[1], function() Order(place[2], false) end)
    end
end

net.Receive("TBMG_TaxiMenu", function()
    taxi = net.ReadEntity()
    places = {}
    for i = 1, net.ReadUInt(5) do places[i] = { net.ReadString(), net.ReadVector() } end
    if not IsValid(taxi) then return end
    local pos = taxi:GetPos()
    view.x, view.y = pos.x, pos.y
    mapDirty = true
    OpenMenu()
end)

net.Receive("TBMG_TaxiRoute", function()
    local ent = net.ReadEntity()
    local pts = {}
    for i = 1, net.ReadUInt(8) do pts[i] = net.ReadVector() end
    if ent == taxi then route = pts end
end)

local function RidingTaxi()
    local ply = LocalPlayer()
    if not IsValid(ply) or not ply:InVehicle() then return nil end
    local seat = ply:GetVehicle()
    if not IsValid(seat) or not seat:GetNWBool("TBMG_IsTaxiSeat", false) then return nil end
    local veh = seat:GetNWEntity("TBMG_ParentVehicle")
    return IsValid(veh) and veh or nil
end

hook.Add("Think", "TBMG_TaxiMenuClose", function()
    if IsValid(frame) and not RidingTaxi() then frame:Remove() end
end)

local STATE_TEXT = {
    [TBMG_TAXI_ASKING or 2]   = "Where to? Press [R]",
    [TBMG_TAXI_PLANNING or 3] = "Working out the route...",
    [TBMG_TAXI_DRIVING or 4]  = "On the way",
    [TBMG_TAXI_ARRIVED or 5]  = "You have arrived",
}

hook.Add("HUDPaint", "TBMG_TaxiMeter", function()
    local veh = RidingTaxi()
    if not veh or not veh.GetTaxiState then return end
    local w, h = 318, 108
    local x, y = ScrW() - w - 24, ScrH() - h - 24
    draw.RoundedBox(8, x, y, w, h, DARK)
    draw.RoundedBox(8, x, y, w, 6, YELLOW)
    draw.SimpleText("TBMG TAXI", "TBMG_TaxiTitle", x + 14, y + 14, YELLOW)
    draw.SimpleText(string.format("$%.2f", veh:GetFare()), "TBMG_TaxiTitle", x + w - 14, y + 14, Color(110, 240, 150), TEXT_ALIGN_RIGHT)
    local state = veh:GetTaxiState()
    local status = STATE_TEXT[state] or ""
    if state == 4 and veh:GetDistLeft() > 0 then status = status .. string.format("  -  %d m to go", math.floor(veh:GetDistLeft() * 0.019)) end
    draw.SimpleText(status, "TBMG_TaxiText", x + 14, y + 48, INK)
    draw.SimpleText("[R] Destination  •  [V] Camera  •  [E] Get out", "DermaDefault", x + 14, y + 80, Color(170, 184, 206))
end)

local Beam, Glow = Material("cable/physbeam"), Material("sprites/light_glow02_add")

hook.Add("PostDrawTranslucentRenderables", "TBMG_TaxiMarker", function(_, sky)
    if sky or rendering then return end
    local veh = RidingTaxi()
    if not veh or not veh.GetTaxiState then return end
    local state = veh:GetTaxiState()
    if state ~= 3 and state ~= 4 then return end
    local p = veh:GetDestination()
    render.SetMaterial(Beam)
    render.DrawBeam(p, p + Vector(0, 0, 900), 14, 0, 6, YELLOW)
    render.SetMaterial(Glow)
    render.DrawSprite(p + Vector(0, 0, 40), 120, 120, YELLOW)
end)
