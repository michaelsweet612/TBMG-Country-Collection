--[[ The SUIT 2 box (see autorun/sh_tbmg_armor.lua): drawn like the Half-Life 2 HUD, a little to the right of SUIT,
     and only while you are wearing a vest. It goes away when the vest breaks. ]]

local A = TBMG_ARMOR

local FG, BG, LOW = Color(255, 220, 0, 220), Color(0, 0, 0, 90), Color(255, 48, 48, 235)

local function Scale(v) return math.Round(v * (ScrH() / 480)) end

local function Fonts()
    surface.CreateFont("TBMG_Suit2_Number", { font = "HalfLife2", size = math.max(16, Scale(32)), weight = 0, antialias = true, additive = true })
    surface.CreateFont("TBMG_Suit2_Label", { font = "Verdana", size = math.max(8, Scale(9)), weight = 700, antialias = true })
end
Fonts()
hook.Add("OnScreenSizeChanged", "TBMG_Suit2_Fonts", Fonts)

local lastValue, flashUntil = 0, 0

hook.Add("HUDPaint", "TBMG_Suit2_Draw", function()
    local ply = LocalPlayer()
    if not (IsValid(ply) and ply:Alive()) then lastValue = 0 return end
    local value = A and A.Get(ply) or 0
    if value <= 0 then lastValue = 0 return end

    local drawHud = GetConVar("cl_drawhud")
    if drawHud and not drawHud:GetBool() then return end
    if hook.Run("HUDShouldDraw", "CHudBattery") == false then return end

    if value < lastValue then flashUntil = CurTime() + 0.45 end          -- just took a hit
    lastValue = value

    -- the HL2 layout: SUIT is at x 140 and 108 wide; this one sits to its right, expanding cleanly for 4-digit armor (e.g. 2000)
    local numText = tostring(value)
    surface.SetFont("TBMG_Suit2_Number")
    local tw = surface.GetTextSize(numText)
    local x, y, w, h = Scale(273), Scale(432), math.max(Scale(108), Scale(58) + tw), Scale(36)
    draw.RoundedBox(math.max(4, Scale(4)), x, y, w, h, BG)

    local color = (value <= A.Max(ply) * 0.25 or CurTime() < flashUntil) and LOW or FG
    surface.SetFont("TBMG_Suit2_Label")
    surface.SetTextColor(color.r, color.g, color.b, color.a)
    surface.SetTextPos(x + Scale(8), y + Scale(20))
    surface.DrawText("SUIT 2")

    surface.SetFont("TBMG_Suit2_Number")
    surface.SetTextColor(color.r, color.g, color.b, color.a)
    surface.SetTextPos(x + Scale(50), y + Scale(2))
    surface.DrawText(numText)
end)
