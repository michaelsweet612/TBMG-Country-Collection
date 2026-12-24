--[[===========================================================================
    MCPD Rules of Engagement (ROE) Client UI & Red Dispatch Chat Receiver
    ---------------------------------------------------------------------------
    Part of "TbMg's Country Collection".
      • Renders vivid RED chat warnings (Officer friendly-fire, Dispatcher ROE
        crash-outs, and non-MCPD command rejections).
      • Shows the ROE excuse pop-up when an on-duty officer shoots an innocent
        civilian (excuses in sh_tbmg_roe_config.lua; click or press its key).
      • Clicking the [X] button immediately OR letting the timer expire reports
        `dismissed = true` to the server -> instant Warning #5 & 5 Stars Wanted!
===========================================================================--]]

if not CLIENT then return end

-- Per-player MCPD Radio Voice Chatter Volume (Default 40%, adjustable 0% = OFF to 100%)
CreateClientConVar("tbmg_mcpd_radio_volume", "40", true, true, "MCPD Police Radio voice chatter volume (0% = Off, 40% = Default, 100% = Max).", 0, 100)

surface.CreateFont("MCPD_ROE_Title", { font = "Roboto", size = 18, weight = 900, antialias = true })
surface.CreateFont("MCPD_ROE_Body",  { font = "Roboto", size = 14, weight = 600, antialias = true })
surface.CreateFont("MCPD_ROE_Small", { font = "Roboto", size = 12, weight = 700, antialias = true })

local ActiveROEFrame = nil

-- ============================================================================
-- 1. COLORED CHAT RECEIVERS
-- ============================================================================

net.Receive("MCPD_RedChat", function()
    local msg = net.ReadString()
    if not msg or msg == "" then return end
    chat.AddText(Color(255, 52, 52), msg)
end)

net.Receive("MCPD_DispatchChat", function()
    local tag    = net.ReadString()
    local msg    = net.ReadString()
    local isGood = net.ReadBool()
    chat.AddText(
        Color(75, 168, 255), tag,
        isGood and Color(225, 245, 255) or Color(255, 205, 110), msg
    )
end)

-- Receives MCPD Police Radio Dispatch chat + Metrocop radio voice clips
-- (Only sent by server to on-duty MCPD officers OR civilians with an ON `weapon_mcpd_scanner`!)
local NextRadioVoiceAt = 0
net.Receive("MCPD_RadioBroadcast", function()
    local tag       = net.ReadString()
    local msg       = net.ReadString()
    local voSound   = net.ReadString()
    local isScanner = net.ReadBool()

    if msg and msg ~= "" then
        local tagCol  = isScanner and Color(255, 165, 48) or Color(75, 170, 255)
        local textCol = isScanner and Color(255, 232, 195) or Color(225, 244, 255)
        chat.AddText(tagCol, tag, textCol, msg)
    end

    if voSound and voSound ~= "" then
        local cvVol  = GetConVar("tbmg_mcpd_radio_volume")
        local volPct = cvVol and math.Clamp(cvVol:GetFloat(), 0, 100) or 40
        if volPct > 0 and CurTime() >= NextRadioVoiceAt then
            NextRadioVoiceAt = CurTime() + 2.8
            local vol = math.Clamp(volPct / 100, 0.01, 1.0)
            local ply = LocalPlayer()
            if IsValid(ply) then
                -- Authentic shoulder-radio squelch chirp -> Metrocop voice -> squelch tail!
                ply:EmitSound("npc/metropolice/vo/on1.wav", 0, isScanner and 106 or 100, math.Clamp(vol * 0.65, 0.01, 1.0), CHAN_AUTO)
                timer.Simple(0.18, function()
                    local p = LocalPlayer()
                    if IsValid(p) then
                        local cvNow = GetConVar("tbmg_mcpd_radio_volume")
                        local vNow  = cvNow and math.Clamp(cvNow:GetFloat() / 100, 0, 1) or vol
                        if vNow > 0 then
                            p:EmitSound(voSound, 0, isScanner and 104 or 100, vNow, CHAN_AUTO)
                        end
                    end
                end)
                timer.Simple(1.85, function()
                    local p = LocalPlayer()
                    if IsValid(p) then
                        local cvNow = GetConVar("tbmg_mcpd_radio_volume")
                        local vNow  = cvNow and math.Clamp(cvNow:GetFloat() / 100, 0, 1) or vol
                        if vNow > 0 then
                            p:EmitSound("npc/metropolice/vo/off1.wav", 0, isScanner and 106 or 100, math.Clamp(vNow * 0.55, 0.01, 1.0), CHAN_AUTO)
                        end
                    end
                end)
            end
        end
    end
end)

-- ============================================================================
-- 2. DISPATCHER ROE JUSTIFICATION MODAL
-- ============================================================================

net.Receive("MCPD_ROE_ForceClose", function()
    if IsValid(ActiveROEFrame) then
        ActiveROEFrame._SilentClose = true
        ActiveROEFrame:Close()
        ActiveROEFrame = nil
    end
end)

-- number keys for the first excuses; they are slot binds, so the gun doesn't switch
local SLOT_KEYS = { slot1 = 1, slot2 = 2, slot3 = 3, slot4 = 4, slot5 = 5, slot6 = 6, slot7 = 7, slot8 = 8, slot9 = 9, slot0 = 10 }
local KEY_NAMES = { "1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "-", "=" }

hook.Add("PlayerBindPress", "MCPD_ROE_ExcuseKeys", function(_, bind, pressed)
    local index = SLOT_KEYS[string.lower(bind)]
    if not index or not IsValid(ActiveROEFrame) or not ActiveROEFrame.Choose then return end
    if pressed then ActiveROEFrame.Choose(index) end
    return true
end)

net.Receive("MCPD_ROE_OpenPopup", function()
    local popupId  = net.ReadUInt(16)
    local vicName  = net.ReadString()
    local curWarns = net.ReadUInt(4)
    local duration = math.max(5, net.ReadUInt(8))

    if IsValid(ActiveROEFrame) then
        ActiveROEFrame._SilentClose = true
        ActiveROEFrame:Close()
        ActiveROEFrame = nil
    end

    local openTime  = CurTime()
    local deadline  = openTime + duration
    local submitted = false
    local excuses   = TBMG_ROE.Excuses

    local function SendDecision(dismissed, index)
        if submitted then return end
        submitted = true
        net.Start("MCPD_ROE_SubmitReason")
            net.WriteUInt(popupId, 16)
            net.WriteBool(dismissed == true)
            net.WriteUInt(index or 0, 8)
        net.SendToServer()
    end

    local rows = math.ceil(#excuses / 2)
    local wide, tall = 640, 104 + rows * 38 + 28

    local frame = vgui.Create("DFrame")
    ActiveROEFrame = frame
    frame:SetSize(wide, tall)
    frame:SetPos((ScrW() - wide) * 0.5, math.max(20, ScrH() - tall - 140))     -- low, so you can still see
    frame:SetTitle("")
    frame:SetDraggable(true)
    frame:ShowCloseButton(true)
    frame:MakePopup()
    frame:SetKeyboardInputEnabled(false)    -- you can keep walking
    frame:SetMouseInputEnabled(true)

    frame.Choose = function(index)
        if submitted or not excuses[index] then return end
        surface.PlaySound("buttons/button14.wav")
        SendDecision(false, index)
        frame._SilentClose = true
        frame:Close()
    end

    frame.Paint = function(self, w, h)
        local pulse = 0.5 + 0.5 * math.sin(CurTime() * 8)
        draw.RoundedBox(8, 0, 0, w, h, Color(18, 20, 28, 244))
        draw.RoundedBoxEx(8, 0, 0, w, 40, Color(165 + math.floor(pulse * 55), 24, 28, 255), true, true, false, false)

        surface.SetDrawColor(255, 72, 72, 160 + math.floor(pulse * 80))
        surface.DrawOutlinedRect(0, 0, w, h, 2)

        draw.SimpleText("ROE VIOLATION WARNING — EXPLAIN REASON", "MCPD_ROE_Title", 14, 20,
            Color(255, 245, 245), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        draw.SimpleText(curWarns .. "/" .. TBMG_ROE.MaxWarnings .. " WARNINGS", "MCPD_ROE_Title", w - 110, 20,
            Color(255, 225, 140), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)

        -- Countdown progress bar
        local rem = math.max(0, deadline - CurTime())
        local frac = math.Clamp(rem / duration, 0, 1)
        local barX, barY, barW, barH = 16, 48, w - 32, 18
        draw.RoundedBox(4, barX, barY, barW, barH, Color(34, 38, 48))
        local barCol = (frac < 0.35) and Color(255, 58, 58) or Color(245, 165, 45)
        draw.RoundedBox(4, barX, barY, math.floor(barW * frac), barH, barCol)
        draw.SimpleText(string.format("ANSWER IN %.1fs", rem), "MCPD_ROE_Small", barX + barW * 0.5, barY + barH * 0.5,
            Color(16, 18, 24), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

        draw.SimpleText("You shot an innocent civilian (" .. vicName .. "). Why?", "MCPD_ROE_Body", 16, 84,
            Color(238, 242, 250), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        draw.SimpleText("Click or press the key. Closing this or running out of time gets you FIRED.", "MCPD_ROE_Small",
            16, h - 16, Color(255, 130, 130), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end

    local colW = (wide - 40) * 0.5
    for i, excuse in ipairs(excuses) do
        local col, row = math.floor((i - 1) / rows), (i - 1) % rows
        local btn = vgui.Create("DButton", frame)
        btn:SetPos(16 + col * (colW + 8), 100 + row * 38)
        btn:SetSize(colW, 34)
        btn:SetText("")
        btn.Paint = function(self, w, h)
            draw.RoundedBox(6, 0, 0, w, h, self:IsHovered() and Color(46, 128, 224) or Color(40, 48, 66))
            draw.SimpleText(KEY_NAMES[i] and ("[" .. KEY_NAMES[i] .. "]") or "", "MCPD_ROE_Body", 10, h * 0.5,
                Color(255, 200, 90), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            draw.SimpleText(excuse.text, "MCPD_ROE_Body", 40, h * 0.5,
                Color(255, 255, 255), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        end
        btn.DoClick = function()
            if CurTime() - openTime < 0.4 then return end      -- you were still firing when it popped up
            frame.Choose(i)
        end
    end

    -- Auto-timeout if the player leaves it open without answering
    local held = {}
    frame.Think = function(self)
        for key, index in pairs({ [KEY_MINUS] = 11, [KEY_EQUAL] = 12 }) do
            local down = input.IsKeyDown(key)
            if down and not held[key] and not gui.IsGameUIVisible() then self.Choose(index) end
            held[key] = down
        end
        if not submitted and CurTime() >= deadline then
            surface.PlaySound("buttons/button10.wav")
            SendDecision(true)
            self._SilentClose = true
            self:Close()
        end
    end

    -- Clicking the [X] button immediately fires you
    frame.OnClose = function(self)
        if ActiveROEFrame == self then ActiveROEFrame = nil end
        if not self._SilentClose and not submitted then
            surface.PlaySound("buttons/button10.wav")
            SendDecision(true)
        end
    end
end)

-- ============================================================================
-- 3. CIVILIAN ASSISTANCE POPUP ("Yeah, I'll help you" / "Nah, I'm too busy...")
-- ============================================================================

local ActiveAssistFrame = nil
local AssistWaypoint    = nil -- { pos, ent, label, isTarget }

net.Receive("MCPD_CivAssist_Open", function()
    local reqId = net.ReadUInt(16)
    local desc  = net.ReadString()

    if IsValid(ActiveAssistFrame) then
        ActiveAssistFrame._Answered = true
        ActiveAssistFrame:Close()
        ActiveAssistFrame = nil
    end

    local answered = false
    local function Respond(accept)
        if answered then return end
        answered = true
        net.Start("MCPD_CivAssist_Respond")
            net.WriteUInt(reqId, 16)
            net.WriteBool(accept == true)
        net.SendToServer()
    end

    local frame = vgui.Create("DFrame")
    ActiveAssistFrame = frame
    frame:SetSize(480, 224)
    frame:Center()
    frame:SetTitle("")
    frame:SetDraggable(true)
    frame:ShowCloseButton(true)
    frame:MakePopup()

    frame.Paint = function(self, w, h)
        draw.RoundedBox(8, 0, 0, w, h, Color(16, 22, 34, 248))
        draw.RoundedBoxEx(8, 0, 0, w, 38, Color(26, 92, 185, 255), true, true, false, false)
        surface.SetDrawColor(110, 185, 255, 165)
        surface.DrawOutlinedRect(0, 0, w, h, 2)
        draw.SimpleText("CITIZEN REQUESTING OFFICER ASSISTANCE", "MCPD_ROE_Title", 14, 19, Color(245, 250, 255), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end

    local bodyLbl = vgui.Create("DLabel", frame)
    bodyLbl:SetPos(18, 52)
    bodyLbl:SetSize(444, 62)
    bodyLbl:SetWrap(true)
    bodyLbl:SetFont("MCPD_ROE_Body")
    bodyLbl:SetTextColor(Color(235, 244, 255))
    bodyLbl:SetText(
        "A civilian needs your assistance!\n" ..
        "They spotted " .. tostring(desc or "something suspicious nearby") .. " and want to show you where it is."
    )

    -- GREEN BUTTON: "Yeah, I'll help you"
    local yesBtn = vgui.Create("DButton", frame)
    yesBtn:SetPos(18, 122)
    yesBtn:SetSize(444, 40)
    yesBtn:SetText("")
    yesBtn.Paint = function(self, w, h)
        local bg = self:IsHovered() and Color(38, 158, 92) or Color(26, 128, 72)
        draw.RoundedBox(6, 0, 0, w, h, bg)
        surface.SetDrawColor(140, 255, 185, 95)
        surface.DrawOutlinedRect(0, 0, w, h, 1)
        draw.SimpleText("Yeah, I'll help you", "MCPD_ROE_Title", w * 0.5, h * 0.5, Color(255, 255, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end
    yesBtn.DoClick = function()
        surface.PlaySound("buttons/button14.wav")
        Respond(true)
        frame._Answered = true
        frame:Close()
    end

    -- RED BUTTON: "Nah, I'm too busy, go ask somebody else"
    local noBtn = vgui.Create("DButton", frame)
    noBtn:SetPos(18, 170)
    noBtn:SetSize(444, 40)
    noBtn:SetText("")
    noBtn.Paint = function(self, w, h)
        local bg = self:IsHovered() and Color(208, 46, 46) or Color(168, 34, 34)
        draw.RoundedBox(6, 0, 0, w, h, bg)
        surface.SetDrawColor(255, 145, 145, 95)
        surface.DrawOutlinedRect(0, 0, w, h, 1)
        draw.SimpleText("Nah, I'm too busy, go ask somebody else", "MCPD_ROE_Body", w * 0.5, h * 0.5, Color(255, 245, 245), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end
    noBtn.DoClick = function()
        surface.PlaySound("buttons/button10.wav")
        Respond(false)
        frame._Answered = true
        frame:Close()
    end

    frame.OnClose = function(self)
        if ActiveAssistFrame == self then ActiveAssistFrame = nil end
        if not self._Answered and not answered then
            Respond(false)
        end
    end
end)

-- ============================================================================
-- 3B. ARMED ROBBERY STANDOFF & CORRUPT BRIBE MODALS
-- ============================================================================

local ActiveRobberyFrame = nil
local ActiveBribeFrame   = nil

net.Receive("MCPD_CivPopup_Close", function()
    local _reqId = net.ReadUInt(16)
    if IsValid(ActiveRobberyFrame) then
        ActiveRobberyFrame._Answered = true
        ActiveRobberyFrame:Close()
        ActiveRobberyFrame = nil
    end
    if IsValid(ActiveBribeFrame) then
        ActiveBribeFrame._Answered = true
        ActiveBribeFrame:Close()
        ActiveBribeFrame = nil
    end
    if IsValid(ActiveAssistFrame) then
        ActiveAssistFrame._Answered = true
        ActiveAssistFrame:Close()
        ActiveAssistFrame = nil
    end
end)

net.Receive("MCPD_CivRobbery_Open", function()
    local reqId    = net.ReadUInt(16)
    local amt      = net.ReadUInt(16)
    local duration = math.max(4, net.ReadUInt(8))

    if IsValid(ActiveRobberyFrame) then
        ActiveRobberyFrame._Answered = true
        ActiveRobberyFrame:Close()
        ActiveRobberyFrame = nil
    end

    local deadline = CurTime() + duration
    local answered = false
    local function Respond(pay)
        if answered then return end
        answered = true
        net.Start("MCPD_CivRobbery_Respond")
            net.WriteUInt(reqId, 16)
            net.WriteBool(pay == true)
        net.SendToServer()
    end

    local frame = vgui.Create("DFrame")
    ActiveRobberyFrame = frame
    frame:SetSize(480, 232)
    -- Place slightly lower so the player can clearly see the mugger aiming the revolver at them!
    frame:SetPos(math.floor((ScrW() - 480) * 0.5), math.floor(ScrH() * 0.62))
    frame:SetTitle("")
    frame:SetDraggable(true)
    frame:ShowCloseButton(true)
    frame:MakePopup()

    frame.Paint = function(self, w, h)
        local pulse = 0.5 + 0.5 * math.sin(CurTime() * 10)
        draw.RoundedBox(8, 0, 0, w, h, Color(22, 14, 16, 246))
        draw.RoundedBoxEx(8, 0, 0, w, 38, Color(168 + math.floor(pulse * 52), 26, 26, 255), true, true, false, false)
        surface.SetDrawColor(255, 85, 85, 190)
        surface.DrawOutlinedRect(0, 0, w, h, 2)
        draw.SimpleText("IT'S A TRAP! — ARMED ROBBERY AT GUNPOINT", "MCPD_ROE_Title", 14, 19, Color(255, 245, 245), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

        local rem  = math.max(0, deadline - CurTime())
        local frac = math.Clamp(rem / duration, 0, 1)
        draw.RoundedBox(4, 16, 46, w - 32, 14, Color(42, 24, 26))
        draw.RoundedBox(4, 16, 46, math.floor((w - 32) * frac), 14, Color(255, 78, 52))
        draw.SimpleText(string.format("MUGGER PATIENCE: %.1fs", rem), "MCPD_ROE_Small", w * 0.5, 53, Color(18, 12, 14), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end

    local bodyLbl = vgui.Create("DLabel", frame)
    bodyLbl:SetPos(18, 68)
    bodyLbl:SetSize(444, 54)
    bodyLbl:SetWrap(true)
    bodyLbl:SetFont("MCPD_ROE_Body")
    bodyLbl:SetTextColor(Color(255, 232, 232))
    bodyLbl:SetText(
        "The fake report was a setup! They drew a .357 Revolver demanding $" .. tostring(amt) .. "!\n" ..
        "Suspect is 3-Star Wanted — LETHAL FORCE IS AUTHORIZED."
    )

    -- RED BUTTON (Top / Quick Action): Refuse & Shoot!
    local fightBtn = vgui.Create("DButton", frame)
    fightBtn:SetPos(18, 128)
    fightBtn:SetSize(444, 42)
    fightBtn:SetText("")
    fightBtn.Paint = function(self, w, h)
        local bg = self:IsHovered() and Color(225, 52, 52) or Color(182, 34, 34)
        draw.RoundedBox(6, 0, 0, w, h, bg)
        surface.SetDrawColor(255, 160, 160, 110)
        surface.DrawOutlinedRect(0, 0, w, h, 1)
        draw.SimpleText("Refuse & Draw Weapon! (Lethal Force Authorized)", "MCPD_ROE_Title", w * 0.5, h * 0.5, Color(255, 255, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end
    fightBtn.DoClick = function()
        surface.PlaySound("buttons/button10.wav")
        Respond(false)
        frame._Answered = true
        frame:Close()
    end

    -- GOLD BUTTON: Hand Over Cash
    local payBtn = vgui.Create("DButton", frame)
    payBtn:SetPos(18, 178)
    payBtn:SetSize(444, 38)
    payBtn:SetText("")
    payBtn.Paint = function(self, w, h)
        local bg = self:IsHovered() and Color(186, 134, 34) or Color(148, 102, 24)
        draw.RoundedBox(6, 0, 0, w, h, bg)
        surface.SetDrawColor(255, 220, 130, 95)
        surface.DrawOutlinedRect(0, 0, w, h, 1)
        draw.SimpleText("Hand Over $" .. tostring(amt) .. " Cash (De-escalate)", "MCPD_ROE_Body", w * 0.5, h * 0.5, Color(255, 250, 235), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end
    payBtn.DoClick = function()
        surface.PlaySound("buttons/button14.wav")
        Respond(true)
        frame._Answered = true
        frame:Close()
    end

    frame.Think = function(self)
        if not answered and CurTime() >= deadline then
            Respond(false)
            self._Answered = true
            self:Close()
        end
    end

    frame.OnClose = function(self)
        if ActiveRobberyFrame == self then ActiveRobberyFrame = nil end
        if not self._Answered and not answered then
            Respond(false)
        end
    end
end)

net.Receive("MCPD_CivBribe_Open", function()
    local reqId   = net.ReadUInt(16)
    local amt     = net.ReadUInt(16)
    local tgtName = net.ReadString()

    if IsValid(ActiveBribeFrame) then
        ActiveBribeFrame._Answered = true
        ActiveBribeFrame:Close()
        ActiveBribeFrame = nil
    end

    local answered = false
    local function Respond(accept)
        if answered then return end
        answered = true
        net.Start("MCPD_CivBribe_Respond")
            net.WriteUInt(reqId, 16)
            net.WriteBool(accept == true)
        net.SendToServer()
    end

    local frame = vgui.Create("DFrame")
    ActiveBribeFrame = frame
    frame:SetSize(490, 238)
    frame:Center()
    frame:SetTitle("")
    frame:SetDraggable(true)
    frame:ShowCloseButton(true)
    frame:MakePopup()

    frame.Paint = function(self, w, h)
        draw.RoundedBox(8, 0, 0, w, h, Color(20, 22, 28, 248))
        draw.RoundedBoxEx(8, 0, 0, w, 38, Color(168, 114, 24, 255), true, true, false, false)
        surface.SetDrawColor(255, 200, 82, 180)
        surface.DrawOutlinedRect(0, 0, w, h, 2)
        draw.SimpleText("CORRUPT CITIZEN — BRIBE ATTEMPT ($" .. tostring(amt) .. ")", "MCPD_ROE_Title", 14, 19, Color(255, 250, 235), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end

    local bodyLbl = vgui.Create("DLabel", frame)
    bodyLbl:SetPos(18, 50)
    bodyLbl:SetSize(454, 72)
    bodyLbl:SetWrap(true)
    bodyLbl:SetFont("MCPD_ROE_Body")
    bodyLbl:SetTextColor(Color(245, 242, 232))
    bodyLbl:SetText(
        "\"Psst, Officer! Take $" .. tostring(amt) .. " cash and file a fake criminal report on " .. tostring(tgtName or "that citizen") .. " over there!\"\n" ..
        "Attempting to bribe an officer is a crime — you are authorized to refuse or use lethal force!"
    )

    -- BLUE/RED BUTTON: Refuse Bribe & Flag Suspect
    local refuseBtn = vgui.Create("DButton", frame)
    refuseBtn:SetPos(18, 130)
    refuseBtn:SetSize(454, 42)
    refuseBtn:SetText("")
    refuseBtn.Paint = function(self, w, h)
        local bg = self:IsHovered() and Color(46, 128, 225) or Color(30, 96, 182)
        draw.RoundedBox(6, 0, 0, w, h, bg)
        surface.SetDrawColor(150, 205, 255, 105)
        surface.DrawOutlinedRect(0, 0, w, h, 1)
        draw.SimpleText("Refuse Bribe & Flag Suspect (Lethal Force Authorized)", "MCPD_ROE_Title", w * 0.5, h * 0.5, Color(255, 255, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end
    refuseBtn.DoClick = function()
        surface.PlaySound("buttons/button10.wav")
        Respond(false)
        frame._Answered = true
        frame:Close()
    end

    -- GOLD BUTTON: Take the $500 Bribe
    local acceptBtn = vgui.Create("DButton", frame)
    acceptBtn:SetPos(18, 180)
    acceptBtn:SetSize(454, 40)
    acceptBtn:SetText("")
    acceptBtn.Paint = function(self, w, h)
        local bg = self:IsHovered() and Color(188, 134, 30) or Color(145, 100, 20)
        draw.RoundedBox(6, 0, 0, w, h, bg)
        surface.SetDrawColor(255, 215, 115, 95)
        surface.DrawOutlinedRect(0, 0, w, h, 1)
        draw.SimpleText("Accept $" .. tostring(amt) .. " Bribe (File Fake 3-Star Report on Target)", "MCPD_ROE_Body", w * 0.5, h * 0.5, Color(255, 250, 232), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end
    acceptBtn.DoClick = function()
        surface.PlaySound("buttons/button14.wav")
        Respond(true)
        frame._Answered = true
        frame:Close()
    end

    frame.OnClose = function(self)
        if ActiveBribeFrame == self then ActiveBribeFrame = nil end
        if not self._Answered and not answered then
            Respond(false)
        end
    end
end)

net.Receive("MCPD_CivAssist_Waypoint", function()
    local active = net.ReadBool()
    local pos    = net.ReadVector()
    local ent    = net.ReadEntity()
    local label  = net.ReadString()
    local isTgt  = net.ReadBool()

    if not active then
        AssistWaypoint = nil
        return
    end
    AssistWaypoint = {
        pos      = pos,
        ent      = ent,
        label    = label,
        isTarget = isTgt,
    }
end)

hook.Add("HUDPaint", "MCPD_CivAssist_DrawWaypoint", function()
    if not AssistWaypoint then return end
    local ply = LocalPlayer()
    if not IsValid(ply) or not ply:GetNWBool("MCPD_PlayerOnDuty", false) then
        AssistWaypoint = nil
        return
    end

    local wPos = AssistWaypoint.pos
    if IsValid(AssistWaypoint.ent) then
        wPos = AssistWaypoint.ent:GetPos() + Vector(0, 0, AssistWaypoint.isTarget and 40 or 76)
    end
    local scr = wPos:ToScreen()
    if not scr.visible then return end

    local distM = math.floor(ply:GetPos():Distance(wPos) / 52)
    local col = AssistWaypoint.isTarget and Color(255, 185, 55) or Color(80, 190, 255)
    local x, y = math.Clamp(scr.x, 48, ScrW() - 48), math.Clamp(scr.y, 48, ScrH() - 48)

    surface.SetDrawColor(col)
    draw.RoundedBox(4, x - 7, y - 7, 14, 14, col)
    draw.SimpleTextOutlined(
        (AssistWaypoint.label or "ASSIST") .. " (" .. distM .. "m)",
        "MCPD_ROE_Small",
        x, y - 16,
        Color(245, 250, 255),
        TEXT_ALIGN_CENTER,
        TEXT_ALIGN_BOTTOM,
        1,
        Color(0, 0, 0, 210)
    )
end)

-- ============================================================================
-- 4. GOOD SAMARITAN THANK-YOU POPUP & SURRENDERING SUSPECT / HELPER TAGS
-- ============================================================================

local ActiveGoodSamFrame = nil

net.Receive("MCPD_GoodSam_Open", function()
    local civ = net.ReadEntity()
    local tip = net.ReadUInt(16)
    if not IsValid(civ) then return end

    if IsValid(ActiveGoodSamFrame) then
        ActiveGoodSamFrame:Close()
        ActiveGoodSamFrame = nil
    end

    local answered = false
    local function Send(giveTip)
        if answered then return end
        answered = true
        net.Start("MCPD_GoodSam_Respond")
            net.WriteEntity(civ)
            net.WriteBool(giveTip == true)
        net.SendToServer()
    end

    local frame = vgui.Create("DFrame")
    ActiveGoodSamFrame = frame
    frame:SetSize(440, 210)
    frame:Center()
    frame:SetTitle("")
    frame:SetDraggable(true)
    frame:ShowCloseButton(true)
    frame:MakePopup()

    frame.Paint = function(self, w, h)
        draw.RoundedBox(8, 0, 0, w, h, Color(16, 24, 34, 248))
        draw.RoundedBoxEx(8, 0, 0, w, 38, Color(28, 128, 84, 255), true, true, false, false)
        surface.SetDrawColor(120, 240, 175, 165)
        surface.DrawOutlinedRect(0, 0, w, h, 2)
        draw.SimpleText("GOOD SAMARITAN HELPED YOU!", "MCPD_ROE_Title", 14, 19, Color(245, 255, 248), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end

    local lbl = vgui.Create("DLabel", frame)
    lbl:SetPos(18, 50)
    lbl:SetSize(404, 48)
    lbl:SetWrap(true)
    lbl:SetFont("MCPD_ROE_Body")
    lbl:SetTextColor(Color(232, 246, 240))
    lbl:SetText("This citizen stepped in and helped shoot the criminal for you! How would you like to thank them?")

    local tipBtn = vgui.Create("DButton", frame)
    tipBtn:SetPos(18, 108)
    tipBtn:SetSize(404, 40)
    tipBtn:SetText("")
    tipBtn.Paint = function(self, w, h)
        local bg = self:IsHovered() and Color(42, 165, 96) or Color(28, 132, 74)
        draw.RoundedBox(6, 0, 0, w, h, bg)
        draw.SimpleText("Give $" .. tostring(tip) .. " Reward Cash", "MCPD_ROE_Title", w * 0.5, h * 0.5, Color(255, 255, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end
    tipBtn.DoClick = function()
        surface.PlaySound("buttons/button14.wav")
        Send(true)
        frame:Close()
    end

    local praiseBtn = vgui.Create("DButton", frame)
    praiseBtn:SetPos(18, 156)
    praiseBtn:SetSize(404, 38)
    praiseBtn:SetText("")
    praiseBtn.Paint = function(self, w, h)
        local bg = self:IsHovered() and Color(46, 122, 212) or Color(30, 92, 168)
        draw.RoundedBox(6, 0, 0, w, h, bg)
        draw.SimpleText("Say \"Good job, citizen!\"", "MCPD_ROE_Body", w * 0.5, h * 0.5, Color(245, 250, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end
    praiseBtn.DoClick = function()
        surface.PlaySound("buttons/button14.wav")
        Send(false)
        frame:Close()
    end

    frame.OnClose = function(self)
        if ActiveGoodSamFrame == self then ActiveGoodSamFrame = nil end
    end
end)

-- Overhead prompts for Surrendering Suspects ([E] Arrest) & Good Samaritan Helpers ([E] Thank/Tip)!
local cachedRoeCitizens = {}
local nextRoeCitizenScan = 0

hook.Add("HUDPaint", "MCPD_SurrenderAndHelperTags", function()
    local lp = LocalPlayer()
    if not IsValid(lp) or not lp:GetNWBool("MCPD_PlayerOnDuty", false) then return end
    local now = CurTime()
    if now >= nextRoeCitizenScan then
        nextRoeCitizenScan = now + 0.25
        cachedRoeCitizens = {}
        for _, ent in ipairs(ents.FindByClass("npc_citizen")) do
            if IsValid(ent) and not ent:IsDormant() then
                if ent:GetNWBool("MCPD_NPCSurrendering", false) or (ent:GetNWBool("MCPD_GoodSamaritan", false) and not ent:GetNWBool("MCPD_GoodSamRewarded", false)) then
                    cachedRoeCitizens[#cachedRoeCitizens + 1] = ent
                end
            end
        end
    end
    if #cachedRoeCitizens == 0 then return end
    local lPos = lp:GetPos()
    for _, ent in ipairs(cachedRoeCitizens) do
        if IsValid(ent) and ent:GetPos():DistToSqr(lPos) <= (460 * 460) then
            local isSurr = ent:GetNWBool("MCPD_NPCSurrendering", false)
            local isGood = ent:GetNWBool("MCPD_GoodSamaritan", false) and not ent:GetNWBool("MCPD_GoodSamRewarded", false)
            if isSurr or isGood then
                local scr = (ent:GetPos() + Vector(0, 0, 82)):ToScreen()
                if scr.visible then
                    if isSurr then
                        draw.SimpleTextOutlined("HANDS UP — [E] ARREST", "MCPD_ROE_Small", scr.x, scr.y, Color(120, 215, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_BOTTOM, 1, Color(0, 0, 0, 220))
                    else
                        draw.SimpleTextOutlined("HELPER CITIZEN — [E] THANK / TIP", "MCPD_ROE_Small", scr.x, scr.y, Color(120, 255, 160), TEXT_ALIGN_CENTER, TEXT_ALIGN_BOTTOM, 1, Color(0, 0, 0, 220))
                    end
                end
            end
        end
    end
end)
