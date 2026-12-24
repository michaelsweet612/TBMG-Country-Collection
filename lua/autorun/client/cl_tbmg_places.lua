--[[===========================================================================
    What you see and hear of TbMg City's working places: the fountain's water, the bank's alarm, the
    bedroom in the Haunted Mansion, and the circle in its back room.

    The server half is sv_tbmg_places.lua.
===========================================================================--]]

if not CLIENT then return end

local ours
local function ourMap()
    if ours == nil then ours = string.StartWith(game.GetMap(), "tbmg_main_city") end
    return ours
end

local function within(pos, a, b)
    return pos.x >= math.min(a.x, b.x) and pos.x <= math.max(a.x, b.x)
        and pos.y >= math.min(a.y, b.y) and pos.y <= math.max(a.y, b.y)
        and pos.z >= math.min(a.z, b.z) and pos.z <= math.max(a.z, b.z)
end

-- ============================================================================
-- THE FOUNTAIN AND THE ALARM
-- ============================================================================
local water, alarm, waterAt, alarmAt, nextDrop, emitter

local function speaker(pos)
    local e = ClientsideModel("models/hunter/plates/plate.mdl")
    e:SetPos(pos)
    e:SetNoDraw(true)
    return e
end

local function loop(current, holder, on, pos, path, level, volume)
    if on and not current then
        if not IsValid(holder) then holder = speaker(pos) end
        current = CreateSound(holder, path)
        current:SetSoundLevel(level)
        current:PlayEx(volume, 100)
    elseif not on and current then
        current:Stop()
        current = nil
    end
    return current, holder
end

hook.Add("Think", "TBMG_PlacesSounds", function()
    if not ourMap() then return end
    local now = CurTime()
    local fountain = GetGlobalVector("tbmg_fountain_pos", vector_origin)
    local running = GetGlobalBool("tbmg_fountain", false)
    water, waterAt = loop(water, waterAt, running, fountain, "ambient/water/water_flow_loop1.wav", 75, 1)

    local ringing = now < GetGlobalFloat("tbmg_alarm_until", 0)
    local vault = GetGlobalVector("tbmg_vault_pos", vector_origin)
    alarm, alarmAt = loop(alarm, alarmAt, ringing, vault, "ambient/alarms/combine_bank_alarm_loop4.wav", 95, 1)
    if ringing then
        local light = DynamicLight(4571)
        if light then
            light.pos = vault
            light.r, light.g, light.b = 255, 20, 10
            light.brightness = (math.sin(now * 8) > 0) and 4 or 0
            light.Size, light.Decay, light.DieTime = 600, 0, now + 0.1
        end
    end

    local lp = LocalPlayer()
    if running and now >= (nextDrop or 0) and IsValid(lp) and lp:GetPos():DistToSqr(fountain) < 3000 * 3000 then
        nextDrop = now + 0.04
        emitter = emitter or ParticleEmitter(fountain)
        if not emitter then return end
        for _ = 1, 5 do
            local a = math.Rand(0, math.pi * 2)
            local p = emitter:Add("effects/splash2", fountain)
            if p then
                p:SetVelocity(Vector(math.cos(a) * math.Rand(25, 70), math.sin(a) * math.Rand(25, 70), math.Rand(90, 180)))
                p:SetGravity(Vector(0, 0, -420))
                p:SetDieTime(1.15)
                p:SetStartSize(3)
                p:SetEndSize(9)
                p:SetStartAlpha(190)
                p:SetEndAlpha(0)
                p:SetColor(190, 215, 240)
            end
        end
    end
end)

-- ============================================================================
-- THE BEDROOM: covered in blood, until you have left it and looked away. Then it never was.
-- ============================================================================
local blood = { round = -1, entered = false, gone = false }
local bloodMat
local splats

local function makeSplats(a, b)
    local rng = 1
    local function rand(lo, hi)
        rng = (rng * 16807) % 2147483647
        return lo + (hi - lo) * (rng / 2147483647)
    end
    local x0, x1 = math.min(a.x, b.x), math.max(a.x, b.x)
    local y0, y1 = math.min(a.y, b.y), math.max(a.y, b.y)
    local z0, z1 = a.z, b.z
    local out = {}
    local function add(pos, normal, size) out[#out + 1] = { pos = pos, normal = normal, size = size, turn = rand(0, 360) } end
    for i = 1, 26 do add(Vector(rand(x0 + 20, x1 - 20), rand(y0 + 20, y1 - 20), z0 + 1.2 + i * 0.01), Vector(0, 0, 1), rand(40, 110)) end
    for i = 1, 10 do add(Vector(rand(x0 + 30, x1 - 30), rand(y0 + 30, y1 - 30), z1 - 1 - i * 0.01), Vector(0, 0, -1), rand(30, 90)) end
    for i = 1, 14 do
        add(Vector(rand(x0 + 20, x1 - 20), y0 + 1 + i * 0.01, rand(z0 + 20, z1 - 20)), Vector(0, 1, 0), rand(36, 100))
        add(Vector(rand(x0 + 20, x1 - 20), y1 - 1 - i * 0.01, rand(z0 + 20, z1 - 20)), Vector(0, -1, 0), rand(36, 100))
        add(Vector(x1 - 1 - i * 0.01, rand(y0 + 20, y1 - 20), rand(z0 + 20, z1 - 20)), Vector(-1, 0, 0), rand(36, 100))
        add(Vector(x0 + 1 + i * 0.01, rand(y0 + 20, y1 - 20), rand(z0 + 20, z1 - 20)), Vector(1, 0, 0), rand(36, 100))
    end
    return out
end

hook.Add("PostDrawTranslucentRenderables", "TBMG_Blood", function(depth, sky)
    if depth or sky or not ourMap() then return end
    local a, b = GetGlobalVector("tbmg_blood_a", vector_origin), GetGlobalVector("tbmg_blood_b", vector_origin)
    if a == vector_origin then return end
    local round = GetGlobalInt("tbmg_haunt_round", 0)
    if blood.round ~= round then blood.round, blood.entered, blood.gone, splats = round, false, false, nil end
    if blood.gone then return end
    local eye = EyePos()
    local mid = (a + b) / 2
    if eye:DistToSqr(mid) > 900 * 900 then
        if blood.entered then blood.gone = true end
        return
    end
    if within(eye, a, b) then
        blood.entered = true
    elseif blood.entered and EyeAngles():Forward():Dot((mid - eye):GetNormalized()) < 0.35 then
        blood.gone = true                                   -- out of the room and looking elsewhere
        return
    end
    bloodMat = bloodMat or Material("tbmg/fx/blood")
    splats = splats or makeSplats(a, b)
    local c = render.GetLightColor(mid)
    local glow = math.Clamp((c.x + c.y + c.z) / 3 * 2.2 + 0.35, 0.3, 1)
    local tint = Color(255 * glow, 255 * glow, 255 * glow, 255)
    render.SetMaterial(bloodMat)
    for _, s in ipairs(splats) do
        render.DrawQuadEasy(s.pos, s.normal, s.size, s.size, tint, s.turn)
    end
end)

-- ============================================================================
-- THE CIRCLE IN THE BACK ROOM: keep looking at it and something comes
-- ============================================================================
local stare, asked = 0, 0

timer.Create("TBMG_CircleStare", 0.25, 0, function()
    if not ourMap() then return end
    local ply = LocalPlayer()
    local spot = GetGlobalVector("tbmg_ritual_spot", vector_origin)
    if spot == vector_origin or not IsValid(ply) or not ply:Alive()
        or not within(ply:GetPos(), GetGlobalVector("tbmg_ritual_a", vector_origin), GetGlobalVector("tbmg_ritual_b", vector_origin))
        or EyeAngles():Forward():Dot((spot - EyePos()):GetNormalized()) < 0.9 then
        stare = 0
        return
    end
    stare = stare + 0.25
    if stare >= 4.5 and CurTime() > asked then
        asked = CurTime() + 20
        net.Start("tbmg_ghost_stare")
        net.SendToServer()
    end
end)

-- ============================================================================
-- RICH MANSION FRONT GATE KEYPAD UI
-- ============================================================================
local keypadFrame, keypadStatus, keypadStatusColor, keypadStatusUntil

local function openMansionKeypad()
    if IsValid(keypadFrame) then keypadFrame:Remove() end
    local code = ""
    keypadStatus, keypadStatusColor, keypadStatusUntil = nil, nil, 0

    local f = vgui.Create("DFrame")
    keypadFrame = f
    f:SetSize(232, 316)
    f:Center()
    f:SetTitle("GATE KEYPAD")
    f:SetDraggable(true)
    f:MakePopup()
    f.Paint = function(_, w, h)
        draw.RoundedBox(8, 0, 0, w, h, Color(26, 30, 36, 248))
        surface.SetDrawColor(88, 96, 108, 255)
        surface.DrawOutlinedRect(0, 0, w, h, 2)
    end

    local screen = vgui.Create("DPanel", f)
    screen:SetPos(16, 36)
    screen:SetSize(200, 46)
    screen.Paint = function(_, w, h)
        draw.RoundedBox(4, 0, 0, w, h, Color(10, 26, 18, 255))
        surface.SetDrawColor(60, 82, 72, 255)
        surface.DrawOutlinedRect(0, 0, w, h, 1)
        local txt, col
        if keypadStatus and CurTime() < keypadStatusUntil then
            txt, col = keypadStatus, keypadStatusColor
        else
            txt = (#code > 0) and code or "----"
            col = Color(95, 245, 140)
        end
        draw.SimpleText(txt, "DermaLarge", w / 2, h / 2, col, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end

    local function pressDigit(ch)
        if #code >= 4 then return end
        surface.PlaySound("buttons/button15.wav")
        code = code .. ch
    end

    local function submit()
        if #code == 0 then return end
        net.Start("tbmg_mansion_keypad_code")
        net.WriteString(code)
        net.SendToServer()
        code = ""
    end

    local keys = { "1", "2", "3", "4", "5", "6", "7", "8", "9", "CLR", "0", "OK" }
    for idx, label in ipairs(keys) do
        local col = (idx - 1) % 3
        local row = math.floor((idx - 1) / 3)
        local b = vgui.Create("DButton", f)
        b:SetPos(16 + col * 68, 96 + row * 50)
        b:SetSize(64, 44)
        b:SetText(label)
        b:SetFont("DermaDefaultBold")
        b:SetTextColor(Color(240, 242, 245))
        b.Paint = function(self, w, h)
            local bg = label == "OK" and Color(30, 112, 54)
                or label == "CLR" and Color(136, 36, 36)
                or Color(58, 64, 74)
            if self:IsHovered() then
                bg = Color(math.min(255, bg.r + 22), math.min(255, bg.g + 22), math.min(255, bg.b + 22))
            end
            draw.RoundedBox(4, 0, 0, w, h, bg)
        end
        b.DoClick = function()
            if label == "CLR" then
                surface.PlaySound("buttons/button16.wav")
                code = ""
            elseif label == "OK" then
                submit()
            else
                pressDigit(label)
            end
        end
    end

    f.OnKeyCodePressed = function(_, key)
        if key >= KEY_0 and key <= KEY_9 then
            pressDigit(tostring(key - KEY_0))
        elseif key >= KEY_PAD_0 and key <= KEY_PAD_9 then
            pressDigit(tostring(key - KEY_PAD_0))
        elseif key == KEY_BACKSPACE then
            code = string.sub(code, 1, math.max(0, #code - 1))
        elseif key == KEY_ENTER or key == KEY_PAD_ENTER then
            submit()
        elseif key == KEY_ESCAPE then
            f:Close()
        end
    end
end

net.Receive("tbmg_mansion_keypad_open", openMansionKeypad)

net.Receive("tbmg_mansion_keypad_result", function()
    local ok = net.ReadBool()
    keypadStatus = ok and "ACCESS GRANTED" or "ACCESS DENIED"
    keypadStatusColor = ok and Color(80, 255, 130) or Color(255, 75, 75)
    keypadStatusUntil = CurTime() + 1.1
    if ok and IsValid(keypadFrame) then
        timer.Simple(0.8, function()
            if IsValid(keypadFrame) then keypadFrame:Close() end
        end)
    end
end)
