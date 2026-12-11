--[[===========================================================================
    MCPD Non-Lethal Arrest Client HUD:
      1. Standoff & 5-Press [SPACE] Resist Bar (clean Barnacle-style prompt!)
      2. Dramatic GTA-Style "BUSTED" Screen Overlay before Prison Teleport!
    ---------------------------------------------------------------------------
    Part of "TbMg's Country Collection".
===========================================================================--]]

if not CLIENT then return end

surface.CreateFont("MCPD_NL_Title", {
    font      = "Trebuchet MS",
    size      = 24,
    weight    = 900,
    antialias = true,
})

surface.CreateFont("MCPD_NL_Sub", {
    font      = "Trebuchet MS",
    size      = 17,
    weight    = 700,
    antialias = true,
})

surface.CreateFont("MCPD_NL_BustedHuge", {
    font      = "Trebuchet MS",
    size      = 96,
    weight    = 1000,
    antialias = true,
})

surface.CreateFont("MCPD_NL_BustedSub", {
    font      = "Trebuchet MS",
    size      = 24,
    weight    = 800,
    antialias = true,
})

local NLState = {
    active      = false,
    phase       = 0,
    resistCount = 0,
    resistGoal  = 5,
    cuffFrac    = 0,
    statusText  = "",
}

local BustedState = {
    active    = false,
    startTime = 0,
    endTime   = 0,
    reason    = "",
}

net.Receive("MCPD_NonLethal_State", function()
    NLState.active      = net.ReadBool()
    NLState.phase       = net.ReadUInt(4)
    NLState.resistCount = net.ReadUInt(4)
    NLState.resistGoal  = math.max(1, net.ReadUInt(4))
    NLState.cuffFrac    = net.ReadFloat()
    NLState.statusText  = net.ReadString()
end)

net.Receive("MCPD_NonLethal_Busted", function()
    local dur    = net.ReadFloat()
    local reason = net.ReadString()
    local now    = CurTime()

    NLState.active        = false
    BustedState.active    = true
    BustedState.startTime = now
    BustedState.endTime   = now + math.max(1.5, dur)
    BustedState.reason    = reason or "Arrested by MCPD"

    -- Dramatic arrest impact boom + police radio chirp!
    surface.PlaySound("ambient/explosions/exp2.wav")
    timer.Simple(0.22, function()
        surface.PlaySound("npc/metropolice/vo/off1.wav")
    end)
end)

hook.Add("HUDPaint", "MCPD_NonLethal_HUDAndBusted", function()
    local lp = LocalPlayer()
    if not IsValid(lp) then return end

    local now    = CurTime()
    local sw, sh = ScrW(), ScrH()

    -- ========================================================================
    -- 1. DRAMATIC "BUSTED" SCREEN OVERLAY (BEFORE TELEPORTING TO PRISON!)
    -- ========================================================================
    if BustedState.active then
        if now >= BustedState.endTime + 0.45 then
            BustedState.active = false
        else
            local fadeIn  = math.Clamp((now - BustedState.startTime) / 0.30, 0, 1)
            local fadeOut = (now > BustedState.endTime) and math.Clamp(1 - (now - BustedState.endTime) / 0.45, 0, 1) or 1
            local alpha   = fadeIn * fadeOut

            -- Dark cinematic desaturation backdrop
            surface.SetDrawColor(6, 10, 18, math.floor(195 * alpha))
            surface.DrawRect(0, 0, sw, sh)

            -- Flashing Red & Blue MCPD Patrol Lightbar Glow along top & bottom edges!
            local strobe = math.floor(now * 9) % 2 == 0
            local barH   = math.Round(sh * 0.055)
            surface.SetDrawColor(strobe and 235 or 28, 35, strobe and 35 or 245, math.floor(165 * alpha))
            surface.DrawRect(0, 0, sw, barH)
            surface.SetDrawColor(strobe and 28 or 235, 35, strobe and 245 or 35, math.floor(165 * alpha))
            surface.DrawRect(0, sh - barH, sw, barH)

            -- Sleek centered banner strip behind "BUSTED"
            local bandH = 178
            local bandY = math.Round(sh * 0.5 - bandH * 0.5)
            surface.SetDrawColor(0, 0, 0, math.floor(210 * alpha))
            surface.DrawRect(0, bandY, sw, bandH)
            surface.SetDrawColor(230, 50, 50, math.floor(220 * alpha))
            surface.DrawRect(0, bandY, sw, 4)
            surface.SetDrawColor(45, 130, 255, math.floor(220 * alpha))
            surface.DrawRect(0, bandY + bandH - 4, sw, 4)

            -- Giant bold "BUSTED" title with drop shadow
            local cx, cy = sw * 0.5, sh * 0.5 - 16
            draw.SimpleText("BUSTED", "MCPD_NL_BustedHuge", cx + 4, cy + 4, Color(0, 0, 0, math.floor(240 * alpha)), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            draw.SimpleText("BUSTED", "MCPD_NL_BustedHuge", cx, cy, Color(255, 68, 68, math.floor(255 * alpha)), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

            -- Subtitle: Handcuffed & Teleporting to MCPD Prison
            draw.SimpleText("HANDCUFFED BY MCPD — TRANSPORTING TO PRISON...", "MCPD_NL_BustedSub", cx, cy + 62, Color(230, 238, 250, math.floor(245 * alpha)), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            return
        end
    end

    -- ========================================================================
    -- 2. NON-LETHAL STANDOFF BANNER & 5-PRESS [SPACE] RESIST PROMPT!
    -- ========================================================================
    if not NLState.active then return end

    local phase = NLState.phase

    if phase == 3 then
        -- PHASE_SUBDUED: Prominent Barnacle-style 5-Press [SPACE] Resist Bar!
        local pulse  = 0.5 + 0.5 * math.sin(now * 16)
        local strobe = math.floor(now * 8) % 2 == 0

        -- Subtle flashing red/blue edge tint
        surface.SetDrawColor(strobe and 220 or 35, 45, strobe and 45 or 230, math.floor(26 + pulse * 20))
        surface.DrawRect(0, 0, sw, 10)
        surface.DrawRect(0, sh - 10, sw, 10)

        local boxW = 490
        local boxH = 128
        local bx   = math.Round(sw * 0.5 - boxW * 0.5)
        local by   = math.Round(sh * 0.72)

        draw.RoundedBox(10, bx, by, boxW, boxH, Color(10, 14, 22, 228))
        surface.SetDrawColor(strobe and 255 or 70, strobe and 75 or 165, strobe and 75 or 255, 225)
        surface.DrawOutlinedRect(bx, by, boxW, boxH, 2)

        -- Main Resist Prompt (5 Spacebar presses!)
        local count = NLState.resistCount or 0
        local goal  = NLState.resistGoal or 5
        local promptCol = Color(255, math.floor(215 + pulse * 40), 75, 255)
        draw.SimpleText("SPAM [SPACE] TO RESIST ARREST! (" .. count .. " / " .. goal .. ")", "MCPD_NL_Title", sw * 0.5, by + 26, promptCol, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

        -- 5 Segmented Resist Progress Pips!
        local barW  = boxW - 44
        local pipGap = 8
        local pipW  = math.floor((barW - pipGap * (goal - 1)) / goal)
        local pipH  = 22
        local pipX0 = bx + 22
        local pipY  = by + 50
        for i = 1, goal do
            local px = pipX0 + (i - 1) * (pipW + pipGap)
            local filled = (i <= count)
            draw.RoundedBox(4, px, pipY, pipW, pipH, filled and Color(72, 232, 128, 250) or Color(36, 44, 58, 220))
            if filled then
                surface.SetDrawColor(195, 255, 215, 190)
                surface.DrawOutlinedRect(px, pipY, pipW, pipH, 1)
            end
        end

        -- Officer Handcuffing Progress Bar underneath
        local cuffFrac = math.Clamp(NLState.cuffFrac or 0, 0, 1)
        local cBarY = by + 84
        draw.RoundedBox(4, pipX0, cBarY, barW, 12, Color(30, 20, 24, 230))
        if cuffFrac > 0.005 then
            draw.RoundedBox(4, pipX0, cBarY, math.Round(barW * cuffFrac), 12, Color(242, 68, 68, 245))
        end

        draw.SimpleText(NLState.statusText ~= "" and NLState.statusText or "OFFICER APPLYING HANDCUFFS...", "MCPD_NL_Sub", sw * 0.5, by + 111, Color(215, 226, 240, 235), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    elseif phase == 4 then
        -- PHASE_CUFFING (Voluntary surrender -> handcuffs)
        local boxW = 440
        local boxH = 74
        local bx   = math.Round(sw * 0.5 - boxW * 0.5)
        local by   = math.Round(sh * 0.74)

        draw.RoundedBox(8, bx, by, boxW, boxH, Color(10, 16, 26, 220))
        draw.SimpleText(NLState.statusText ~= "" and NLState.statusText or "PLACING YOU IN HANDCUFFS...", "MCPD_NL_Sub", sw * 0.5, by + 24, Color(135, 212, 255, 250), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        local barW = boxW - 40
        draw.RoundedBox(4, bx + 20, by + 46, barW, 12, Color(24, 34, 48, 230))
        draw.RoundedBox(4, bx + 20, by + 46, math.Round(barW * math.Clamp(NLState.cuffFrac or 0, 0, 1)), 12, Color(85, 175, 255, 250))
    elseif phase == 1 or phase == 2 then
        -- PHASE_STANDOFF / PHASE_ESCALATE: Compact realistic MCPD standoff alert!
        local boxW = 540
        local boxH = 44
        local bx   = math.Round(sw * 0.5 - boxW * 0.5)
        local by   = math.Round(sh * 0.16)
        local isEsc = (phase == 2)
        draw.RoundedBox(8, bx, by, boxW, boxH, Color(10, 14, 22, 205))
        surface.SetDrawColor(isEsc and 255 or 65, isEsc and 155 or 155, isEsc and 40 or 255, 220)
        surface.DrawOutlinedRect(bx, by, boxW, boxH, 2)
        draw.SimpleText(NLState.statusText, "MCPD_NL_Sub", sw * 0.5, by + boxH * 0.5, isEsc and Color(255, 200, 95, 250) or Color(155, 215, 255, 250), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end
end)
