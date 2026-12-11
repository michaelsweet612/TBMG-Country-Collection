include("shared.lua")

surface.CreateFont("TBMG_CrabWarnTitle", { font = "Roboto", size = 24, weight = 900, antialias = true })
surface.CreateFont("TBMG_CrabWarnSub",   { font = "Roboto", size = 16, weight = 700, antialias = true })

function ENT:Draw()
    -- Hide world model ONLY for the local player in first-person when clamped on THEIR OWN head
    -- (3rd-person & other players clearly see the Smart Headcrab latched right onto their skull!)
    local host = self:GetHostEntity()
    if IsValid(host) and host == LocalPlayer() and not host:ShouldDrawLocalPlayer() then
        return
    end
    self:DrawModel()
end

hook.Add("HUDPaint", "TBMG_SmartHeadcrabControlHUD", function()
    local lp = LocalPlayer()
    if not IsValid(lp) or not lp:Alive() then return end
    if not lp:GetNWBool("TBMG_HeadcrabControlled", false) then return end

    local crab = lp:GetNWEntity("TBMG_AttachedHeadcrab", NULL)
    local prog = IsValid(crab) and crab:GetBreakProgress() or 0
    local need = IsValid(crab) and math.max(1, crab:GetBreakNeeded()) or 10
    local frac = math.Clamp(prog / need, 0, 1)

    local sw, sh = ScrW(), ScrH()
    local pulse = math.sin(CurTime() * 10.0) * 14

    -- Organic fleshy crimson headcrab-on-your-head vignette & top claw shadow
    surface.SetDrawColor(115, 18, 18, 95 + math.floor(math.abs(pulse)))
    surface.DrawRect(0, 0, sw, math.floor(sh * 0.22))
    surface.SetDrawColor(85, 12, 12, 72)
    surface.DrawRect(0, 0, math.floor(sw * 0.08), sh)
    surface.DrawRect(sw - math.floor(sw * 0.08), 0, math.floor(sw * 0.08), sh)

    -- Break-Free Prompt & Struggle Bar
    local bw, bh = 460, 74
    local bx, by = math.floor((sw - bw) * 0.5), math.floor(sh * 0.14)
    draw.RoundedBox(8, bx, by, bw, bh, Color(20, 10, 12, 225))
    surface.SetDrawColor(235, 72, 62, 235)
    surface.DrawOutlinedRect(bx, by, bw, bh, 2)

    draw.SimpleText("SMART HEADCRAB CONTROLLING YOUR BODY!", "TBMG_CrabWarnTitle", bx + bw * 0.5, by + 18, Color(255, 105, 92), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    draw.SimpleText("MASH [LEFT CLICK], [E], OR [SPACE] TO PRY IT OFF!", "TBMG_CrabWarnSub", bx + bw * 0.5, by + 39, Color(255, 228, 130), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

    -- Struggle progress bar
    local px, py, pw, ph = bx + 24, by + 53, bw - 48, 12
    draw.RoundedBox(4, px, py, pw, ph, Color(42, 22, 24, 240))
    if frac > 0 then
        draw.RoundedBox(4, px, py, math.floor(pw * frac), ph, Color(95, 235, 105, 245))
    end
end)
