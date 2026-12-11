--[[===========================================================================
    npc_grigori_brother — Client UI, Closed Captions, & Real-Time Lip Sync
    ---------------------------------------------------------------------------
    Handles:
      1. Join-game welcome message ("Your TbMg's Country Collection is installed!")
      2. Spawn Derma popup prompt with solid GREEN YES / solid RED NO buttons
         and bold black text, cleanly closing on click or Esc.
      3. Native Closed Captions display via gui.AddCaption() with timed
         multi-segment support and clean cancellation on speech interruption.
      4. Real-time audio-driven facial flex lip sync using 10 Hz amplitude
         envelopes so his lips & jaw move naturally with every voice clip.
===========================================================================--]]

if not CLIENT then return end

NPC_GRIGORI_BROTHER = NPC_GRIGORI_BROTHER or {}
local CONFIG = NPC_GRIGORI_BROTHER.Config

-- ============================================================================
-- CLIENT ENTITY NAME SYNC (FOR THIRD-PARTY HUD / NAME-DETECTOR MODS)
-- ============================================================================

local function SyncBrotherClientName(ent)
    if not IsValid(ent) then return end
    if ent:GetNWBool("IsGrigoriBrother", false) then
        local cleanName = ent:GetNWString("PrintName", "")
        if cleanName == "" then
            cleanName = ent:GetNWBool("IsGrigoriBrotherHostile", false)
                and (CONFIG.HostileName or "Father Brother Hostile")
                or  (CONFIG.FriendlyName or "Father Brother Friendly")
        end
        local npcKey = ent:GetNWString("NPCName", "")
        if npcKey == "" then
            npcKey = ent:GetNWBool("IsGrigoriBrotherHostile", false)
                and (CONFIG.HostileClassKey or "npc_grigori_brother_hostile")
                or  (CONFIG.OfficialName or "npc_grigori_brother")
        end
        ent.IsGrigoriBrother = true
        ent.IsGrigoriBrotherHostile = ent:GetNWBool("IsGrigoriBrotherHostile", false)
        ent.PrintName = cleanName
        ent.NPCName = npcKey
    end
end

hook.Add("OnEntityCreated", "GrigoriBrother_ClientNameSync", function(ent)
    if not IsValid(ent) then return end
    timer.Simple(0.2, function()
        SyncBrotherClientName(ent)
    end)
    timer.Simple(1.0, function()
        SyncBrotherClientName(ent)
    end)
end)

-- ============================================================================
-- JOIN-GAME WELCOME NOTIFICATION
-- ============================================================================

hook.Add("InitPostEntity", "GrigoriBrother_JoinWelcome", function()
    timer.Simple(2.0, function()
        local msg = (CONFIG and CONFIG.JoinMessage) or "Your TbMg's Country Collection is installed! Enjoy our add-on!"
        chat.AddText(
            Color(255, 220, 130), "[TbMg's Country Collection] ",
            Color(255, 255, 255), msg
        )
        MsgC(Color(255, 220, 130), "[TbMg's Country Collection] ", Color(255, 255, 255), msg .. "\n")
    end)
end)

-- ============================================================================
-- CUSTOM FONTS FOR SPAWN POPUP
-- ============================================================================

surface.CreateFont("GrigoriBrother_TitleFont", {
    font      = "Roboto",
    size      = 17,
    weight    = 700,
    antialias = true,
})

surface.CreateFont("GrigoriBrother_PromptFont", {
    font      = "Roboto",
    size      = 18,
    weight    = 600,
    antialias = true,
})

surface.CreateFont("GrigoriBrother_ButtonFont", {
    font      = "Roboto",
    size      = 22,
    weight    = 900,
    antialias = true,
})

-- ============================================================================
-- SPAWN POPUP PROMPT (GREEN YES / RED NO BUTTONS WITH BOLD BLACK TEXT)
-- ============================================================================

local ActivePromptFrame = nil

local function SendFollowChoice(npc, accepted)
    if not IsValid(npc) then return end
    net.Start("GrigoriBrother_FollowChoice")
        net.WriteEntity(npc)
        net.WriteBool(accepted)
    net.SendToServer()
end

local function OpenFollowPrompt(npc)
    if not IsValid(npc) then return end

    if IsValid(ActivePromptFrame) then
        ActivePromptFrame:Close()
    end

    local choiceSent = false
    local function SubmitChoice(accepted)
        if choiceSent then return end
        choiceSent = true
        SendFollowChoice(npc, accepted)
    end

    local frameW, frameH = 480, 195
    local frame = vgui.Create("DFrame")
    frame:SetSize(frameW, frameH)
    frame:Center()
    frame:SetTitle("")
    frame:SetDraggable(true)
    frame:ShowCloseButton(true)
    frame:MakePopup()
    frame:SetKeyboardInputEnabled(true)
    frame:SetMouseInputEnabled(true)

    ActivePromptFrame = frame

    frame.Paint = function(self, w, h)
        draw.RoundedBox(8, 0, 0, w, h, Color(24, 26, 30, 245))
        draw.RoundedBoxEx(8, 0, 0, w, 32, Color(38, 42, 48, 255), true, true, false, false)
        surface.SetDrawColor(255, 220, 130, 180)
        surface.DrawRect(0, 31, w, 2)

        draw.SimpleText(
            CONFIG.DisplayName,
            "GrigoriBrother_TitleFont",
            14,
            16,
            Color(255, 220, 130),
            TEXT_ALIGN_LEFT,
            TEXT_ALIGN_CENTER
        )
    end

    frame.OnKeyCodePressed = function(self, keyCode)
        if keyCode == KEY_ESCAPE then
            SubmitChoice(false)
            self:Close()
        end
    end

    frame.Think = function(self)
        if not IsValid(npc) then
            self:Close()
            return
        end
        if gui.IsGameUIVisible() then
            SubmitChoice(false)
            self:Close()
        end
    end

    frame.OnClose = function(self)
        if ActivePromptFrame == self then
            ActivePromptFrame = nil
        end
        SubmitChoice(false)
    end

    local promptLabel = vgui.Create("DLabel", frame)
    promptLabel:SetPos(20, 44)
    promptLabel:SetSize(frameW - 40, 56)
    promptLabel:SetFont("GrigoriBrother_PromptFont")
    promptLabel:SetTextColor(Color(242, 244, 248))
    promptLabel:SetText(CONFIG.SpawnPromptText)
    promptLabel:SetWrap(true)
    promptLabel:SetAutoStretchVertical(false)
    promptLabel:SetContentAlignment(5)

    local btnY = 114
    local btnH = 58
    local btnGap = 18
    local btnMargin = 22
    local btnW = math.floor((frameW - (btnMargin * 2) - btnGap) / 2)

    -- YES Button: Solid GREEN background across entire button + bold BLACK letters
    local yesBtn = vgui.Create("DButton", frame)
    yesBtn:SetPos(btnMargin, btnY)
    yesBtn:SetSize(btnW, btnH)
    yesBtn:SetText("")
    yesBtn:SetCursor("hand")
    yesBtn.Paint = function(self, w, h)
        local bgCol = Color(34, 197, 94)
        if self:IsDown() then
            bgCol = Color(22, 163, 74)
        elseif self:IsHovered() then
            bgCol = Color(52, 218, 112)
        end

        surface.SetDrawColor(bgCol)
        surface.DrawRect(0, 0, w, h)

        surface.SetDrawColor(0, 0, 0, 120)
        surface.DrawOutlinedRect(0, 0, w, h, 2)

        draw.SimpleText(
            "YES",
            "GrigoriBrother_ButtonFont",
            w * 0.5,
            h * 0.5,
            Color(0, 0, 0),
            TEXT_ALIGN_CENTER,
            TEXT_ALIGN_CENTER
        )
    end
    yesBtn.DoClick = function()
        surface.PlaySound("ui/buttonclick.wav")
        SubmitChoice(true)
        if IsValid(frame) then
            frame:Close()
        end
    end

    -- NO Button: Solid RED background across entire button + bold BLACK letters
    local noBtn = vgui.Create("DButton", frame)
    noBtn:SetPos(btnMargin + btnW + btnGap, btnY)
    noBtn:SetSize(btnW, btnH)
    noBtn:SetText("")
    noBtn:SetCursor("hand")
    noBtn.Paint = function(self, w, h)
        local bgCol = Color(220, 38, 38)
        if self:IsDown() then
            bgCol = Color(185, 28, 28)
        elseif self:IsHovered() then
            bgCol = Color(242, 62, 62)
        end

        surface.SetDrawColor(bgCol)
        surface.DrawRect(0, 0, w, h)

        surface.SetDrawColor(0, 0, 0, 120)
        surface.DrawOutlinedRect(0, 0, w, h, 2)

        draw.SimpleText(
            "NO",
            "GrigoriBrother_ButtonFont",
            w * 0.5,
            h * 0.5,
            Color(0, 0, 0),
            TEXT_ALIGN_CENTER,
            TEXT_ALIGN_CENTER
        )
    end
    noBtn.DoClick = function()
        surface.PlaySound("ui/buttonclick.wav")
        SubmitChoice(false)
        if IsValid(frame) then
            frame:Close()
        end
    end
end

net.Receive("GrigoriBrother_SpawnPrompt", function()
    local npc = net.ReadEntity()
    OpenFollowPrompt(npc)
end)

-- ============================================================================
-- E-KEY COMMAND MENU ("Make this NPC do...")
-- Screen 1: "Make this NPC do..." -> [Follow Me] / [Cool Features]
-- Screen 2: "Follow Me Now"       -> [FOLLOW ME NOW] (+ [STOP FOLLOWING] if active)
-- Screen 3: "Cool Features"       -> [MAKE HIM DANCE] (+ [STOP DANCING] if active)
-- ============================================================================

local ActiveCommandFrame = nil

local function SendNPCCommand(npc, cmd)
    if not IsValid(npc) then return end
    net.Start("GrigoriBrother_Command")
        net.WriteEntity(npc)
        net.WriteString(cmd)
    net.SendToServer()
end

local function CreateStyledButton(parent, x, y, w, h, label, baseCol, hoverCol, downCol, textCol, onClick)
    local btn = vgui.Create("DButton", parent)
    btn:SetPos(x, y)
    btn:SetSize(w, h)
    btn:SetText("")
    btn:SetCursor("hand")
    btn.Paint = function(self, bw, bh)
        local col = baseCol
        if self:IsDown() then
            col = downCol
        elseif self:IsHovered() then
            col = hoverCol
        end
        draw.RoundedBox(5, 0, 0, bw, bh, col)
        surface.SetDrawColor(0, 0, 0, 120)
        surface.DrawOutlinedRect(0, 0, bw, bh, 2)
        draw.SimpleText(
            label,
            "GrigoriBrother_ButtonFont",
            bw * 0.5,
            bh * 0.5,
            textCol,
            TEXT_ALIGN_CENTER,
            TEXT_ALIGN_CENTER
        )
    end
    btn.DoClick = function()
        surface.PlaySound("ui/buttonclick.wav")
        if onClick then onClick() end
    end
    return btn
end

local function OpenCommandMenu(npc, isFollowing, isDancing)
    if not IsValid(npc) then return end

    if IsValid(ActiveCommandFrame) then
        ActiveCommandFrame:Close()
    end

    local frameW, frameH = 490, 260
    local frame = vgui.Create("DFrame")
    frame:SetSize(frameW, frameH)
    frame:Center()
    frame:SetTitle("")
    frame:SetDraggable(true)
    frame:ShowCloseButton(true)
    frame:MakePopup()
    frame:SetKeyboardInputEnabled(true)
    frame:SetMouseInputEnabled(true)

    ActiveCommandFrame = frame

    frame.Paint = function(self, w, h)
        draw.RoundedBox(8, 0, 0, w, h, Color(24, 26, 30, 248))
        draw.RoundedBoxEx(8, 0, 0, w, 32, Color(38, 42, 48, 255), true, true, false, false)
        surface.SetDrawColor(255, 220, 130, 180)
        surface.DrawRect(0, 31, w, 2)

        draw.SimpleText(
            CONFIG.FriendlyName or "Father Brother Friendly",
            "GrigoriBrother_TitleFont",
            14,
            16,
            Color(255, 220, 130),
            TEXT_ALIGN_LEFT,
            TEXT_ALIGN_CENTER
        )
    end

    frame.OnKeyCodePressed = function(self, keyCode)
        if keyCode == KEY_ESCAPE then
            self:Close()
        end
    end

    frame.Think = function(self)
        if not IsValid(npc) or gui.IsGameUIVisible() then
            self:Close()
        end
    end

    frame.OnClose = function(self)
        if ActiveCommandFrame == self then
            ActiveCommandFrame = nil
        end
    end

    local content = vgui.Create("DPanel", frame)
    content:SetPos(0, 34)
    content:SetSize(frameW, frameH - 34)
    content.Paint = function() end

    local statusText = (isFollowing and "Status: Following You" or "Status: Independent")
        .. (isDancing and "  |  Dancing" or "")

    local ShowMainScreen, ShowFollowScreen, ShowCoolFeaturesScreen

    -- Screen 1: "Make this NPC do..." -> [FOLLOW ME] | [COOL FEATURES]
    ShowMainScreen = function()
        content:Clear()

        local lbl = vgui.Create("DLabel", content)
        lbl:SetPos(20, 10)
        lbl:SetSize(frameW - 40, 30)
        lbl:SetFont("GrigoriBrother_PromptFont")
        lbl:SetTextColor(Color(242, 244, 248))
        lbl:SetText("Make this NPC do...")
        lbl:SetContentAlignment(5)

        local sub = vgui.Create("DLabel", content)
        sub:SetPos(20, 38)
        sub:SetSize(frameW - 40, 22)
        sub:SetFont("GrigoriBrother_TitleFont")
        sub:SetTextColor(Color(190, 200, 215))
        sub:SetText(statusText)
        sub:SetContentAlignment(5)

        local margin, gap = 22, 18
        local bw = math.floor((frameW - margin * 2 - gap) / 2)

        CreateStyledButton(
            content, margin, 78, bw, 74,
            "FOLLOW ME",
            Color(34, 197, 94), Color(52, 218, 112), Color(22, 163, 74),
            Color(0, 0, 0),
            function() ShowFollowScreen() end
        )

        CreateStyledButton(
            content, margin + bw + gap, 78, bw, 74,
            "COOL FEATURES",
            Color(250, 204, 21), Color(253, 224, 71), Color(202, 138, 4),
            Color(0, 0, 0),
            function() ShowCoolFeaturesScreen() end
        )
    end

    -- Screen 2: "Follow Me Now" -> ALWAYS shows both [FOLLOW ME NOW] & [STOP FOLLOWING]
    ShowFollowScreen = function()
        content:Clear()

        local lbl = vgui.Create("DLabel", content)
        lbl:SetPos(20, 10)
        lbl:SetSize(frameW - 40, 30)
        lbl:SetFont("GrigoriBrother_PromptFont")
        lbl:SetTextColor(Color(242, 244, 248))
        lbl:SetText("Follow Me Now")
        lbl:SetContentAlignment(5)

        local sub = vgui.Create("DLabel", content)
        sub:SetPos(20, 38)
        sub:SetSize(frameW - 40, 22)
        sub:SetFont("GrigoriBrother_TitleFont")
        sub:SetTextColor(isFollowing and Color(110, 231, 183) or Color(190, 200, 215))
        sub:SetText(isFollowing and "Currently following you" or "Currently independent")
        sub:SetContentAlignment(5)

        local margin, gap = 22, 16
        local bw = math.floor((frameW - margin * 2 - gap) / 2)

        CreateStyledButton(
            content, margin, 72, bw, 68,
            "FOLLOW ME NOW",
            Color(34, 197, 94), Color(52, 218, 112), Color(22, 163, 74),
            Color(0, 0, 0),
            function()
                SendNPCCommand(npc, "follow_now")
                if IsValid(frame) then frame:Close() end
            end
        )

        CreateStyledButton(
            content, margin + bw + gap, 72, bw, 68,
            "STOP FOLLOWING",
            Color(220, 38, 38), Color(242, 62, 62), Color(185, 28, 28),
            Color(0, 0, 0),
            function()
                SendNPCCommand(npc, "stop_follow")
                if IsValid(frame) then frame:Close() end
            end
        )

        local backBtn = vgui.Create("DButton", content)
        backBtn:SetPos(margin, 166)
        backBtn:SetSize(110, 36)
        backBtn:SetText("")
        backBtn:SetCursor("hand")
        backBtn.Paint = function(self, bbw, bbh)
            local col = self:IsHovered() and Color(78, 84, 96) or Color(58, 63, 74)
            draw.RoundedBox(4, 0, 0, bbw, bbh, col)
            draw.SimpleText("<- Back", "GrigoriBrother_TitleFont", bbw * 0.5, bbh * 0.5, Color(240, 242, 246), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
        backBtn.DoClick = function()
            surface.PlaySound("ui/buttonclick.wav")
            ShowMainScreen()
        end
    end

    -- Screen 3: "Cool Features" -> ALWAYS shows [MAKE HIM DANCE] + [STOP DANCING] + [GIVE MY WEAPON]
    ShowCoolFeaturesScreen = function()
        content:Clear()

        local lbl = vgui.Create("DLabel", content)
        lbl:SetPos(20, 8)
        lbl:SetSize(frameW - 40, 28)
        lbl:SetFont("GrigoriBrother_PromptFont")
        lbl:SetTextColor(Color(242, 244, 248))
        lbl:SetText("Cool Features")
        lbl:SetContentAlignment(5)

        local margin, gap = 22, 16
        local bw = math.floor((frameW - margin * 2 - gap) / 2)

        CreateStyledButton(
            content, margin, 44, bw, 58,
            isDancing and "NEXT DANCE" or "MAKE HIM DANCE",
            Color(250, 204, 21), Color(253, 224, 71), Color(202, 138, 4),
            Color(0, 0, 0),
            function()
                SendNPCCommand(npc, "dance")
                if IsValid(frame) then frame:Close() end
            end
        )

        CreateStyledButton(
            content, margin + bw + gap, 44, bw, 58,
            "STOP DANCING",
            Color(220, 38, 38), Color(242, 62, 62), Color(185, 28, 28),
            Color(0, 0, 0),
            function()
                SendNPCCommand(npc, "stop_dance")
                if IsValid(frame) then frame:Close() end
            end
        )

        CreateStyledButton(
            content, margin, 112, frameW - margin * 2, 46,
            "GIVE MY WEAPON TO INVENTORY",
            Color(56, 189, 248), Color(96, 209, 255), Color(14, 165, 233),
            Color(0, 0, 0),
            function()
                SendNPCCommand(npc, "give_weapon")
                if IsValid(frame) then frame:Close() end
            end
        )

        local backBtn = vgui.Create("DButton", content)
        backBtn:SetPos(margin, 172)
        backBtn:SetSize(110, 36)
        backBtn:SetText("")
        backBtn:SetCursor("hand")
        backBtn.Paint = function(self, bbw, bbh)
            local col = self:IsHovered() and Color(78, 84, 96) or Color(58, 63, 74)
            draw.RoundedBox(4, 0, 0, bbw, bbh, col)
            draw.SimpleText("<- Back", "GrigoriBrother_TitleFont", bbw * 0.5, bbh * 0.5, Color(240, 242, 246), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
        backBtn.DoClick = function()
            surface.PlaySound("ui/buttonclick.wav")
            ShowMainScreen()
        end
    end

    ShowMainScreen()
end

net.Receive("GrigoriBrother_OpenCommandMenu", function()
    local npc = net.ReadEntity()
    local isFollowing = net.ReadBool()
    local isDancing = net.ReadBool()
    OpenCommandMenu(npc, isFollowing, isDancing)
end)

-- ============================================================================
-- REAL-TIME AUDIO-DRIVEN FACIAL FLEX LIP SYNC
-- Drives models/monk.mdl (or any HL2-rigged custom model) facial flexes
-- directly from the pre-baked 10 Hz amplitude envelope for every voice clip.
-- ============================================================================

local ActiveLipSync = {}
local FlexCacheByModel = {}

local function GetModelMouthFlexes(ent)
    local mdl = ent:GetModel()
    if not mdl then return nil end

    local cached = FlexCacheByModel[mdl]
    if cached ~= nil then return cached end

    local flexes = { jaw = {}, part = {}, shape = {} }
    local numFlexes = ent:GetFlexNum() or 0

    for i = 0, numFlexes - 1 do
        local name = string.lower(ent:GetFlexName(i) or "")
        if name == "jaw_drop" or name == "mouth_drop" or name == "open" or name == "mouth_open"
            or name == "right_mouth_drop" or name == "left_mouth_drop"
        then
            flexes.jaw[#flexes.jaw + 1] = i
        elseif name == "lip_part" or name == "right_part" or name == "left_part"
            or name == "right_drop" or name == "left_drop"
            or string.find(name, "lower_lip", 1, true)
            or string.find(name, "upper_lip", 1, true)
        then
            flexes.part[#flexes.part + 1] = i
        elseif string.find(name, "puckerer", 1, true)
            or string.find(name, "funneler", 1, true)
            or string.find(name, "stretcher", 1, true)
        then
            flexes.shape[#flexes.shape + 1] = i
        end
    end

    FlexCacheByModel[mdl] = flexes
    return flexes
end

local function ResetEntityMouthFlexes(ent)
    if not IsValid(ent) then return end
    local flexes = GetModelMouthFlexes(ent)
    if not flexes then return end

    for _, id in ipairs(flexes.jaw) do ent:SetFlexWeight(id, 0) end
    for _, id in ipairs(flexes.part) do ent:SetFlexWeight(id, 0) end
    for _, id in ipairs(flexes.shape) do ent:SetFlexWeight(id, 0) end
end

local function StopLipSyncForEntity(entIdx)
    if not ActiveLipSync[entIdx] then return end
    ActiveLipSync[entIdx] = nil
    local ent = Entity(entIdx)
    if IsValid(ent) then
        ResetEntityMouthFlexes(ent)
    end
end

local function SampleEnvelope(env, elapsed)
    if not env or #env == 0 then
        -- Fallback gentle wave if user adds a custom clip without a lipsync string
        return 0.45 + 0.35 * math.abs(math.sin(elapsed * 11.0))
    end

    local pos = elapsed * 10.0 -- 10 Hz samples
    local idx1 = math.floor(pos) + 1
    if idx1 < 1 then return 0 end
    if idx1 > #env then return 0 end

    local b1 = string.byte(env, idx1)
    local v1 = b1 and math.Clamp((b1 - 48) / 9.0, 0, 1) or 0

    local idx2 = idx1 + 1
    if idx2 <= #env then
        local b2 = string.byte(env, idx2)
        local v2 = b2 and math.Clamp((b2 - 48) / 9.0, 0, 1) or v1
        local frac = pos - math.floor(pos)
        return v1 + (v2 - v1) * frac
    end

    return v1
end

hook.Add("Think", "GrigoriBrother_LipSyncThink", function()
    if not next(ActiveLipSync) then return end

    local now = CurTime()
    local ft = math.min(FrameTime(), 0.1)

    for entIdx, data in pairs(ActiveLipSync) do
        local ent = Entity(entIdx)
        local elapsed = now - data.startTime

        if not IsValid(ent) or elapsed >= data.duration then
            if IsValid(ent) then
                ResetEntityMouthFlexes(ent)
            end
            ActiveLipSync[entIdx] = nil
        else
            local flexes = GetModelMouthFlexes(ent)
            if flexes then
                local targetAmp = SampleEnvelope(data.env, elapsed)
                data.smoothAmp = Lerp(math.min(ft * 20, 1), data.smoothAmp or 0, targetAmp)
                local amp = data.smoothAmp

                ent:SetFlexScale(1)

                -- Jaw / primary vertical opening
                local jawWeight = amp * 0.92
                for _, id in ipairs(flexes.jaw) do
                    ent:SetFlexWeight(id, jawWeight)
                end

                -- Lip parting
                local partWeight = amp * 0.68
                for _, id in ipairs(flexes.part) do
                    ent:SetFlexWeight(id, partWeight)
                end

                -- Subtle vowel / syllable lip shaping
                for k, id in ipairs(flexes.shape) do
                    local wave = math.max(0, math.sin(elapsed * 9.5 + k * 1.9))
                    ent:SetFlexWeight(id, amp * wave * 0.42)
                end
            end
        end
    end
end)

-- ============================================================================
-- NATIVE CLOSED CAPTIONS ENGINE (gui.AddCaption)
-- ============================================================================

local ActiveCaptionTimers = {}

local function CancelCaptionsForEntity(entIdx)
    local record = ActiveCaptionTimers[entIdx]
    if not record then return end

    for _, timerName in ipairs(record.timers) do
        timer.Remove(timerName)
    end
    ActiveCaptionTimers[entIdx] = nil
end

local function PushNativeCaption(text, duration)
    if not gui or not gui.AddCaption then return end
    if BARNACLE_GIANT and BARNACLE_GIANT.ShowDialogueCaptions and not BARNACLE_GIANT.ShowDialogueCaptions() then return end
    if not text or text == "" then return end

    local formatted = string.format(
        "<clr:%s>%s: %s",
        CONFIG.CaptionColor or "255,220,130",
        CONFIG.CaptionSpeaker or "Father's Brother",
        text
    )
    gui.AddCaption(formatted, math.max(duration or 4.0, 1.5), false)
end

net.Receive("GrigoriBrother_StopCaption", function()
    local entIdx = net.ReadUInt(16)
    local _speechID = net.ReadUInt(16)
    CancelCaptionsForEntity(entIdx)
    StopLipSyncForEntity(entIdx)
end)

net.Receive("GrigoriBrother_Caption", function()
    local entIdx = net.ReadUInt(16)
    local speechID = net.ReadUInt(16)
    local category = net.ReadString()
    local lineIndex = net.ReadUInt(8)

    local lines = CONFIG.VoiceLines and CONFIG.VoiceLines[category]
    if not lines then return end

    local line = lines[lineIndex]
    if not line then return end

    -- Start real-time facial flex lip sync for this speaking NPC
    ActiveLipSync[entIdx] = {
        startTime = CurTime(),
        duration  = line.duration or 6.0,
        env       = line.lipsync,
        speechID  = speechID,
        smoothAmp = 0,
    }

    -- Clear any lingering caption timers from this entity's prior voice line
    CancelCaptionsForEntity(entIdx)

    local record = {
        speechID = speechID,
        timers = {},
    }
    ActiveCaptionTimers[entIdx] = record

    if istable(line.captions) and #line.captions > 0 then
        for segIdx, seg in ipairs(line.captions) do
            local delay = seg.delay or 0
            local dur = seg.duration or 4.5
            local txt = seg.text

            if txt and txt ~= "" then
                if delay <= 0.01 then
                    PushNativeCaption(txt, dur)
                else
                    local timerName = string.format("GrigoriBrother_CC_%d_%d_%d", entIdx, speechID, segIdx)
                    record.timers[#record.timers + 1] = timerName
                    timer.Create(timerName, delay, 1, function()
                        local cur = ActiveCaptionTimers[entIdx]
                        if not cur or cur.speechID ~= speechID then return end
                        PushNativeCaption(txt, dur)
                    end)
                end
            end
        end
    elseif isstring(line.caption) and line.caption ~= "" then
        PushNativeCaption(line.caption, line.duration or 5.0)
    end
end)
