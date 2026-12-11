--[[===========================================================================
    MCPD Command Terminal — Client Derma Console & Civil War Audio/Caption Hook
    ---------------------------------------------------------------------------
    4-Tab Admin-Restricted Command Console:
      1. Suspect & Entity Search (FREE Wanted Assignment — Players, Civilians,
         Stock/Modded NPCs, AND all TBMG Custom Creatures!)
      2. Civil War ("Judgment Waiver") Command & Live Auto-Trigger Monitor
      3. Tactical Force Dispatch & City Controls
      4. Overwatch PA Broadcast Console & Prison Manager
===========================================================================--]]

if not CLIENT then return end

MCPD_POLICE = MCPD_POLICE or {}

surface.CreateFont("MCPD_Term_Title",   { font = "Roboto", size = 21, weight = 900, antialias = true })
surface.CreateFont("MCPD_Term_Tab",     { font = "Roboto", size = 15, weight = 800, antialias = true })
surface.CreateFont("MCPD_Term_Head",    { font = "Roboto", size = 17, weight = 800, antialias = true })
surface.CreateFont("MCPD_Term_Body",    { font = "Roboto", size = 14, weight = 600, antialias = true })
surface.CreateFont("MCPD_Term_Small",   { font = "Roboto", size = 12, weight = 600, antialias = true })
surface.CreateFont("MCPD_Term_BigBtn",  { font = "Roboto", size = 18, weight = 900, antialias = true })

local ActiveTerminalFrame = nil
local ActiveTerminalEnt   = NULL
local LatestSnapshot      = {
    civilWar   = false,
    totalW     = 0,
    npcW       = 0,
    livePolice = 0,
    prisoners  = {},
    rows       = {},
}

local CAT_LABELS = {
    all           = "All",
    wanted        = "Wanted Only",
    player        = "Players",
    npc           = "NPCs & Civs",
    tbmg_creature = "TBMG Creatures",
    vehicle       = "Vehicles",
    police        = "MCPD Police",
}

local CAT_COLORS = {
    player        = Color(90, 205, 255),
    npc           = Color(175, 230, 165),
    tbmg_creature = Color(255, 165, 95),
    vehicle       = Color(205, 185, 255),
    police        = Color(95, 155, 255),
    other         = Color(195, 200, 210),
}

local function SendTerminalAction(action, argInt, argStr)
    net.Start("MCPD_Terminal_Action")
        net.WriteEntity(IsValid(ActiveTerminalEnt) and ActiveTerminalEnt or NULL)
        net.WriteString(tostring(action or ""))
        net.WriteInt(tonumber(argInt) or 0, 32)
        net.WriteString(tostring(argStr or ""))
    net.SendToServer()
end

local function RequestTerminalRefresh()
    if not IsValid(ActiveTerminalFrame) then return end
    net.Start("MCPD_Terminal_RequestList")
        net.WriteEntity(IsValid(ActiveTerminalEnt) and ActiveTerminalEnt or NULL)
    net.SendToServer()
end

local function FormatTimeShort(secs)
    secs = math.max(0, math.floor(secs or 0))
    local m = math.floor(secs / 60)
    local s = secs % 60
    return string.format("%d:%02d", m, s)
end

local function MakeStyledButton(parent, label, colNormal, colHover, onClick)
    local btn = vgui.Create("DButton", parent)
    btn:SetText("")
    btn._label  = label
    btn._colN   = colNormal or Color(32, 68, 122)
    btn._colH   = colHover  or Color(46, 94, 166)
    btn._locked = false
    btn.Paint = function(self, w, h)
        local bg = self._locked and Color(42, 46, 54) or (self:IsHovered() and self._colH or self._colN)
        draw.RoundedBox(5, 0, 0, w, h, bg)
        surface.SetDrawColor(255, 255, 255, self._locked and 20 or 45)
        surface.DrawOutlinedRect(0, 0, w, h, 1)
        draw.SimpleText(self._label, self._font or "MCPD_Term_Body", w * 0.5, h * 0.5, self._locked and Color(130, 136, 148) or Color(245, 250, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end
    btn.DoClick = function(self)
        if self._locked then
            surface.PlaySound("buttons/button10.wav")
            return
        end
        surface.PlaySound("buttons/button14.wav")
        if onClick then onClick(self) end
    end
    return btn
end

-- ============================================================================
-- FULL 4-TAB MCPD COMMAND TERMINAL UI
-- ============================================================================

local function OpenMCPDTerminalUI()
    if IsValid(ActiveTerminalFrame) then
        if ActiveTerminalFrame.RefreshAll then ActiveTerminalFrame:RefreshAll() end
        return
    end

    local fw = math.min(ScrW() - 60, 920)
    local fh = math.min(ScrH() - 60, 620)

    local frame = vgui.Create("DFrame")
    frame:SetSize(fw, fh)
    frame:Center()
    frame:SetTitle("")
    frame:ShowCloseButton(false)
    frame:MakePopup()
    ActiveTerminalFrame = frame

    local activeTab     = "search"
    local activeCat     = "all"
    local searchText    = ""
    local selectedRow   = nil
    local nextAutoPoll  = CurTime() + 2.0

    frame.Paint = function(self, w, h)
        local isCW = LatestSnapshot.civilWar == true
        draw.RoundedBox(8, 0, 0, w, h, Color(10, 15, 24, 248))
        local accent = isCW and Color(225, 42, 46, 255) or Color(38, 130, 235, 255)
        draw.RoundedBoxEx(8, 0, 0, w, 54, isCW and Color(96, 14, 18, 255) or Color(16, 40, 78, 255), true, true, false, false)
        surface.SetDrawColor(accent.r, accent.g, accent.b, 220)
        surface.DrawOutlinedRect(0, 0, w, h, 2)
        surface.DrawRect(0, 52, w, 2)

        draw.SimpleText("MCPD COMMAND TERMINAL", "MCPD_Term_Title", 18, 16, Color(245, 250, 255), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        local subTxt = isCW
            and "ADMIN CLEARANCE  •  JUDGMENT WAIVER ACTIVE (CIVIL WAR IN PROGRESS)"
            or "ADMIN CLEARANCE  •  FREE WARRANTS • FULL ENTITY SEARCH • TACTICAL DISPATCH"
        draw.SimpleText(subTxt, "MCPD_Term_Small", 18, 38, isCW and Color(255, 210, 120) or Color(160, 205, 255), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

        local statStr = string.format("Wanted: %d   |   MCPD Units: %d", LatestSnapshot.totalW or 0, LatestSnapshot.livePolice or 0)
        draw.SimpleText(statStr, "MCPD_Term_Body", w - 102, 27, Color(235, 245, 255), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
    end

    frame.Think = function(self)
        if CurTime() >= nextAutoPoll then
            nextAutoPoll = CurTime() + 2.0
            RequestTerminalRefresh()
        end
    end

    frame.OnClose = function()
        ActiveTerminalFrame = nil
    end

    local closeBtn = MakeStyledButton(frame, "X", Color(150, 32, 36), Color(205, 48, 52), function()
        frame:Close()
    end)
    closeBtn:SetSize(34, 30)
    closeBtn:SetPos(fw - 46, 12)

    local refBtn = MakeStyledButton(frame, "Sync", Color(26, 62, 110), Color(42, 92, 158), function()
        RequestTerminalRefresh()
    end)
    refBtn:SetSize(44, 30)
    refBtn:SetPos(fw - 94, 12)

    -- Navigation Tabs Bar
    local tabBar = vgui.Create("DPanel", frame)
    tabBar:SetPos(14, 62)
    tabBar:SetSize(fw - 28, 36)
    tabBar.Paint = function() end

    local tabDefs = {
        { id = "search",   label = "1. Suspect & Entity Search (FREE)" },
        { id = "civilwar", label = "2. Civil War / Judgment Waiver" },
        { id = "dispatch", label = "3. Tactical Force & Dispatch" },
        { id = "pa",       label = "4. Overwatch PA & Prison" },
    }
    local tabPages = {}
    local tabButtons = {}

    local contentHolder = vgui.Create("DPanel", frame)
    contentHolder:SetPos(14, 106)
    contentHolder:SetSize(fw - 28, fh - 120)
    contentHolder.Paint = function(_, w, h)
        draw.RoundedBox(6, 0, 0, w, h, Color(14, 20, 32, 245))
        surface.SetDrawColor(50, 82, 128, 120)
        surface.DrawOutlinedRect(0, 0, w, h, 1)
    end

    local function SelectTab(id)
        activeTab = id
        for tid, page in pairs(tabPages) do
            page:SetVisible(tid == id)
        end
    end

    local tw = math.floor((fw - 28 - (#tabDefs - 1) * 6) / #tabDefs)
    for i, td in ipairs(tabDefs) do
        local tb = vgui.Create("DButton", tabBar)
        tb:SetPos((i - 1) * (tw + 6), 0)
        tb:SetSize(tw, 36)
        tb:SetText("")
        tb.Paint = function(self, w, h)
            local sel = (activeTab == td.id)
            local isCWTab = (td.id == "civilwar" and LatestSnapshot.civilWar)
            local bg = sel and (isCWTab and Color(180, 26, 30) or Color(32, 92, 178))
                or (isCWTab and Color(115, 20, 24) or (self:IsHovered() and Color(26, 42, 68) or Color(18, 28, 44)))
            draw.RoundedBox(5, 0, 0, w, h, bg)
            surface.SetDrawColor(sel and 130 or 60, sel and 205 or 95, 255, sel and 220 or 90)
            surface.DrawOutlinedRect(0, 0, w, h, 1)
            draw.SimpleText(td.label, "MCPD_Term_Tab", w * 0.5, h * 0.5, Color(245, 250, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
        tb.DoClick = function()
            surface.PlaySound("buttons/lightswitch2.wav")
            SelectTab(td.id)
        end
        tabButtons[td.id] = tb

        local pg = vgui.Create("DPanel", contentHolder)
        pg:Dock(FILL)
        pg:DockPadding(12, 12, 12, 12)
        pg.Paint = function() end
        pg:SetVisible(td.id == activeTab)
        tabPages[td.id] = pg
    end

    -- ========================================================================
    -- TAB 1: SUSPECT & ENTITY SEARCH (FREE WANTED ASSIGNMENT)
    -- ========================================================================
    local pgSearch = tabPages["search"]
    local cw = fw - 52
    local ch = fh - 144

    -- Top Search & Category Filter Row
    local searchRow = vgui.Create("DPanel", pgSearch)
    searchRow:Dock(TOP)
    searchRow:SetTall(32)
    searchRow:DockMargin(0, 0, 0, 8)
    searchRow.Paint = function() end

    local searchEntry = vgui.Create("DTextEntry", searchRow)
    searchEntry:Dock(LEFT)
    searchEntry:SetWide(260)
    searchEntry:SetPlaceholderText("Search name, class, Flytrap, Furry, NPC...")
    searchEntry:SetUpdateOnType(true)

    local catOrder = { "all", "wanted", "player", "npc", "tbmg_creature", "vehicle", "police" }
    local filterStrip = vgui.Create("DPanel", searchRow)
    filterStrip:Dock(FILL)
    filterStrip:DockMargin(8, 0, 0, 0)
    filterStrip.Paint = function() end

    local RebuildSearchList -- forward declaration

    for _, cid in ipairs(catOrder) do
        local fb = vgui.Create("DButton", filterStrip)
        fb:Dock(LEFT)
        fb:SetWide(cid == "tbmg_creature" and 106 or (cid == "wanted" and 88 or 78))
        fb:DockMargin(0, 0, 4, 0)
        fb:SetText("")
        fb.Paint = function(self, w, h)
            local sel = (activeCat == cid)
            draw.RoundedBox(4, 0, 0, w, h, sel and Color(36, 110, 205) or (self:IsHovered() and Color(30, 44, 68) or Color(20, 30, 48)))
            draw.SimpleText(CAT_LABELS[cid], "MCPD_Term_Small", w * 0.5, h * 0.5, Color(240, 248, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
        fb.DoClick = function()
            activeCat = cid
            if RebuildSearchList then RebuildSearchList() end
        end
    end

    searchEntry.OnValueChange = function(_, val)
        searchText = string.lower(string.Trim(val or ""))
        if RebuildSearchList then RebuildSearchList() end
    end

    -- Bottom Bulk Actions Bar
    local bulkBar = vgui.Create("DPanel", pgSearch)
    bulkBar:Dock(BOTTOM)
    bulkBar:SetTall(36)
    bulkBar:DockMargin(0, 8, 0, 0)
    bulkBar.Paint = function() end

    local b1 = MakeStyledButton(bulkBar, "Make Random Wanted (3★)", Color(150, 92, 22), Color(190, 120, 30), function()
        SendTerminalAction("make_random_wanted", 0, "3")
    end)
    b1:Dock(LEFT) b1:SetWide(192) b1:DockMargin(0, 0, 6, 0)

    local b2 = MakeStyledButton(bulkBar, "All Civilians Wanted (4★)", Color(165, 58, 24), Color(205, 76, 34), function()
        SendTerminalAction("make_all_civs_wanted", 0, "4")
    end)
    b2:Dock(LEFT) b2:SetWide(188) b2:DockMargin(0, 0, 6, 0)

    local b3 = MakeStyledButton(bulkBar, "All TBMG Creatures (4★)", Color(142, 46, 118), Color(182, 62, 152), function()
        SendTerminalAction("make_all_creatures_wanted", 0, "4")
    end)
    b3:Dock(LEFT) b3:SetWide(186) b3:DockMargin(0, 0, 6, 0)

    local b4 = MakeStyledButton(bulkBar, "Clear ALL Warrants", Color(24, 118, 72), Color(34, 152, 92), function()
        SendTerminalAction("clear_all_wanted", 0, "")
    end)
    b4:Dock(FILL)

    -- Right-side Selected Entity Action Inspector
    local rightPane = vgui.Create("DPanel", pgSearch)
    rightPane:Dock(RIGHT)
    rightPane:SetWide(285)
    rightPane:DockMargin(10, 0, 0, 0)
    rightPane:DockPadding(10, 10, 10, 10)
    rightPane.Paint = function(_, w, h)
        draw.RoundedBox(6, 0, 0, w, h, Color(18, 26, 40, 240))
        surface.SetDrawColor(60, 105, 165, 130)
        surface.DrawOutlinedRect(0, 0, w, h, 1)
    end

    local selInfoCard = vgui.Create("DPanel", rightPane)
    selInfoCard:Dock(TOP)
    selInfoCard:SetTall(94)
    selInfoCard:DockMargin(0, 0, 0, 8)
    selInfoCard.Paint = function(_, w, h)
        draw.RoundedBox(5, 0, 0, w, h, Color(12, 18, 30, 240))
        if not selectedRow then
            draw.SimpleText("Select any Entity / NPC", "MCPD_Term_Head", w * 0.5, 34, Color(155, 175, 200), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            draw.SimpleText("All wanted actions are FREE ($0)", "MCPD_Term_Small", w * 0.5, 58, Color(95, 225, 145), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            return
        end
        local col = CAT_COLORS[selectedRow.cat] or color_white
        draw.SimpleText(selectedRow.name, "MCPD_Term_Head", 10, 18, col, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        draw.SimpleText("Class: " .. selectedRow.cls, "MCPD_Term_Small", 10, 40, Color(175, 190, 210), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        draw.SimpleText(string.format("Distance: %du   |   ID #%d", selectedRow.dist, selectedRow.idx), "MCPD_Term_Small", 10, 58, Color(150, 170, 195), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        local starTxt = (selectedRow.stars > 0) and (string.rep("★", selectedRow.stars) .. " (" .. selectedRow.stars .. " Stars)") or "CLEAN (0 Stars)"
        draw.SimpleText(starTxt, "MCPD_Term_Body", 10, 78, selectedRow.stars > 0 and Color(255, 205, 65) or Color(105, 225, 150), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end

    local starTitle = vgui.Create("DLabel", rightPane)
    starTitle:Dock(TOP)
    starTitle:SetTall(20)
    starTitle:SetFont("MCPD_Term_Small")
    starTitle:SetTextColor(Color(185, 210, 240))
    starTitle:SetText("SET WANTED LEVEL (FREE — $0 COST):")

    local starGrid = vgui.Create("DPanel", rightPane)
    starGrid:Dock(TOP)
    starGrid:SetTall(112)
    starGrid:DockMargin(0, 4, 0, 8)
    starGrid.Paint = function() end

    local starButtons = {}
    for st = 1, 8 do
        local rowIdx = math.floor((st - 1) / 4)
        local colIdx = (st - 1) % 4
        local sb = MakeStyledButton(starGrid, st .. "★", st >= 6 and Color(148, 28, 36) or (st >= 4 and Color(168, 72, 22) or Color(40, 88, 158)), Color(210, 115, 36), function()
            if not selectedRow then return end
            SendTerminalAction("set_stars", selectedRow.idx, tostring(st))
        end)
        sb:SetSize(62, 32)
        sb:SetPos(colIdx * 67, rowIdx * 37)
        starButtons[st] = sb
    end

    local clearSelBtn = MakeStyledButton(starGrid, "CLEAR WANTED (0★)", Color(26, 128, 74), Color(38, 165, 96), function()
        if not selectedRow then return end
        SendTerminalAction("set_stars", selectedRow.idx, "0")
    end)
    clearSelBtn:SetSize(263, 30)
    clearSelBtn:SetPos(0, 76)

    local dispatchSelBtn = MakeStyledButton(rightPane, "Dispatch MCPD Squad to Target", Color(32, 86, 165), Color(48, 118, 215), function()
        if not selectedRow then return end
        SendTerminalAction("dispatch_to", selectedRow.idx, "")
    end)
    dispatchSelBtn:Dock(TOP)
    dispatchSelBtn:SetTall(34)
    dispatchSelBtn:DockMargin(0, 0, 0, 6)

    local prisonSelBtn = MakeStyledButton(rightPane, "Send Player to MCPD Prison", Color(138, 42, 48), Color(185, 58, 66), function()
        if not selectedRow or selectedRow.cat ~= "player" then return end
        SendTerminalAction("prison_imprison", selectedRow.idx, "")
    end)
    prisonSelBtn:Dock(TOP)
    prisonSelBtn:SetTall(32)

    -- Left-side Scrollable Live Entity List
    local listScroll = vgui.Create("DScrollPanel", pgSearch)
    listScroll:Dock(FILL)
    listScroll.Paint = function(_, w, h)
        draw.RoundedBox(5, 0, 0, w, h, Color(10, 14, 24, 235))
    end

    RebuildSearchList = function()
        if not IsValid(listScroll) then return end
        listScroll:Clear()

        local keepSelected = nil
        local shown = 0
        for _, row in ipairs(LatestSnapshot.rows or {}) do
            local catOk = (activeCat == "all")
                or (activeCat == "wanted" and row.stars > 0)
                or (row.cat == activeCat)
            local txtOk = (searchText == "")
                or string.find(string.lower(row.name), searchText, 1, true)
                or string.find(string.lower(row.cls), searchText, 1, true)
                or string.find(string.lower(row.cat), searchText, 1, true)

            if catOk and txtOk then
                shown = shown + 1
                if selectedRow and selectedRow.idx == row.idx then
                    keepSelected = row
                end

                local item = vgui.Create("DButton", listScroll)
                item:Dock(TOP)
                item:SetTall(32)
                item:DockMargin(4, 3, 4, 0)
                item:SetText("")
                item.Paint = function(self, w, h)
                    local isSel = selectedRow and selectedRow.idx == row.idx
                    local bg = isSel and Color(36, 78, 140, 245)
                        or (row.stars > 0 and Color(48, 22, 26, 225) or (self:IsHovered() and Color(24, 36, 56, 235) or Color(16, 23, 36, 225)))
                    draw.RoundedBox(4, 0, 0, w, h, bg)
                    if isSel then
                        surface.SetDrawColor(105, 195, 255, 235)
                        surface.DrawOutlinedRect(0, 0, w, h, 1)
                    end
                    local tagCol = CAT_COLORS[row.cat] or color_white
                    draw.RoundedBox(3, 6, 6, 8, h - 12, tagCol)
                    draw.SimpleText(row.name, "MCPD_Term_Body", 22, h * 0.5, Color(242, 248, 255), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
                    draw.SimpleText(row.cls, "MCPD_Term_Small", w - 165, h * 0.5, Color(135, 155, 180), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
                    draw.SimpleText(row.dist .. "u", "MCPD_Term_Small", w - 102, h * 0.5, Color(165, 185, 208), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
                    if row.stars > 0 then
                        draw.SimpleText(row.stars .. "★", "MCPD_Term_Tab", w - 12, h * 0.5, Color(255, 205, 65), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
                    else
                        draw.SimpleText("0★", "MCPD_Term_Small", w - 12, h * 0.5, Color(100, 125, 150), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
                    end
                end
                item.DoClick = function()
                    selectedRow = row
                    surface.PlaySound("buttons/lightswitch2.wav")
                    if frame.RefreshInspectorLocks then frame:RefreshInspectorLocks() end
                end
            end
        end

        if selectedRow and not keepSelected then
            -- Re-sync if still present in full snapshot
            for _, r in ipairs(LatestSnapshot.rows or {}) do
                if r.idx == selectedRow.idx then keepSelected = r break end
            end
        end
        selectedRow = keepSelected

        if shown == 0 then
            local emptyLbl = vgui.Create("DLabel", listScroll)
            emptyLbl:Dock(TOP)
            emptyLbl:SetTall(44)
            emptyLbl:SetContentAlignment(5)
            emptyLbl:SetFont("MCPD_Term_Body")
            emptyLbl:SetTextColor(Color(150, 165, 185))
            emptyLbl:SetText("No matching live entities found on the map.")
        end

        if frame.RefreshInspectorLocks then frame:RefreshInspectorLocks() end
    end

    frame.RefreshInspectorLocks = function()
        local isCW = LatestSnapshot.civilWar == true
        local isPolice = selectedRow and selectedRow.cat == "police"
        local hasTarget = selectedRow ~= nil
        for st = 1, 8 do
            local locked = (not hasTarget) or isPolice or (isCW and st > 4)
            starButtons[st]._locked = locked
            starButtons[st]._label = (isCW and st > 4) and (st .. "★ X") or (st .. "★")
        end
        clearSelBtn._locked = (not hasTarget) or isPolice
        dispatchSelBtn._locked = (not hasTarget) or isPolice
        prisonSelBtn._locked = (not hasTarget) or (selectedRow.cat ~= "player")
    end

    -- ========================================================================
    -- TAB 2: CIVIL WAR ("JUDGMENT WAIVER") COMMAND
    -- ========================================================================
    local pgCW = tabPages["civilwar"]

    local cwHero = vgui.Create("DPanel", pgCW)
    cwHero:Dock(TOP)
    cwHero:SetTall(132)
    cwHero:DockMargin(0, 0, 0, 10)
    cwHero.Paint = function(_, w, h)
        local isCW   = LatestSnapshot.civilWar == true
        local isPerm = LatestSnapshot.civilWarPermanent == true
        local pulse  = 0.5 + 0.5 * math.sin(CurTime() * 6)
        local bgCol  = isCW and (isPerm and Color(78, 8, 36, 248) or Color(86, 14, 18, 245)) or Color(16, 30, 50, 245)
        draw.RoundedBox(6, 0, 0, w, h, bgCol)
        surface.SetDrawColor(isCW and 255 or 65, isCW and math.floor(55 + 40 * pulse) or 155, (isCW and isPerm) and 145 or (isCW and 55 or 245), 220)
        surface.DrawOutlinedRect(0, 0, w, h, 2)

        if isCW then
            local hdrTxt = isPerm
                and "PERMANENT CIVIL WAR ACTIVE — WILL NEVER END!"
                or  "TEMPORARY CIVIL WAR ACTIVE — JUDGMENT WAIVER IN EFFECT"
            draw.SimpleText(hdrTxt, "MCPD_Term_Title", w * 0.5, 28, isPerm and Color(255, 190, 235) or Color(255, 235, 140), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            draw.SimpleText("• All civilians & players locked at 4★ (cannot exceed 4★)   • Cop cars disabled   • Police shoot on sight", "MCPD_Term_Body", w * 0.5, 58, Color(255, 215, 215), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            local modeLine = isPerm
                and "• PERMANENT MODE: Civil War will NEVER auto-end — press End Civil War below to restore normal city"
                or  "• TEMPORARY MODE: Auto-ends automatically once all wanted individuals are eliminated"
            draw.SimpleText(modeLine, "MCPD_Term_Body", w * 0.5, 80, isPerm and Color(255, 225, 165) or Color(255, 215, 215), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            draw.SimpleText(string.format("Wanted Individuals: %d  (Wanted NPCs/Rebels: %d)   |   Active MCPD Foot Units: %d", LatestSnapshot.totalW or 0, LatestSnapshot.npcW or 0, LatestSnapshot.livePolice or 0), "MCPD_Term_Head", w * 0.5, 108, Color(255, 245, 190), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        else
            draw.SimpleText("CITY STATUS: NORMAL DISPATCH (PEACETIME)", "MCPD_Term_Title", w * 0.5, 28, Color(105, 235, 155), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            draw.SimpleText("Choose Temporary Civil War (auto-ends when area cleared) OR Permanent Civil War (never ends)!", "MCPD_Term_Body", w * 0.5, 58, Color(195, 220, 248), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            local prog = math.Clamp((LatestSnapshot.totalW or 0) / 16, 0, 1)
            draw.RoundedBox(4, 90, 82, w - 180, 26, Color(10, 16, 26, 245))
            draw.RoundedBox(4, 92, 84, math.floor((w - 184) * prog), 22, prog >= 0.75 and Color(220, 62, 42) or Color(45, 145, 235))
            draw.SimpleText(string.format("Auto-Trigger Meter: %d / 16 Wanted Individuals Required", LatestSnapshot.totalW or 0), "MCPD_Term_Body", w * 0.5, 95, Color(245, 250, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
    end

    local cwBtnRow = vgui.Create("DPanel", pgCW)
    cwBtnRow:Dock(TOP)
    cwBtnRow:SetTall(50)
    cwBtnRow:DockMargin(0, 0, 0, 8)
    cwBtnRow.Paint = function() end

    local startCWBtn = MakeStyledButton(cwBtnRow, "START TEMPORARY CIVIL WAR", Color(178, 24, 28), Color(225, 38, 42), function()
        SendTerminalAction("civil_war_start", 0, "")
    end)
    startCWBtn._font = "MCPD_Term_BigBtn"
    startCWBtn:Dock(LEFT)
    startCWBtn:SetWide(math.floor(cw * 0.49))

    local startPermCWBtn = MakeStyledButton(cwBtnRow, "CIVIL WAR WILL NEVER END  (PERMANENT)", Color(135, 14, 62), Color(185, 24, 88), function()
        SendTerminalAction("civil_war_start_permanent", 0, "")
    end)
    startPermCWBtn._font = "MCPD_Term_BigBtn"
    startPermCWBtn:Dock(FILL)
    startPermCWBtn:DockMargin(10, 0, 0, 0)

    local cwStopRow = vgui.Create("DPanel", pgCW)
    cwStopRow:Dock(TOP)
    cwStopRow:SetTall(44)
    cwStopRow:DockMargin(0, 0, 0, 10)
    cwStopRow.Paint = function() end

    local stopCWBtn = MakeStyledButton(cwStopRow, "END CIVIL WAR  (RESTORE NORMAL)", Color(24, 132, 74), Color(36, 172, 98), function()
        SendTerminalAction("civil_war_stop", 0, "")
    end)
    stopCWBtn._font = "MCPD_Term_BigBtn"
    stopCWBtn:Dock(FILL)

    local cwOpts = vgui.Create("DPanel", pgCW)
    cwOpts:Dock(TOP)
    cwOpts:SetTall(170)
    cwOpts:DockPadding(14, 12, 14, 12)
    cwOpts.Paint = function(_, w, h)
        draw.RoundedBox(6, 0, 0, w, h, Color(18, 26, 40, 240))
        surface.SetDrawColor(60, 105, 165, 120)
        surface.DrawOutlinedRect(0, 0, w, h, 1)
    end

    local optLbl = vgui.Create("DLabel", cwOpts)
    optLbl:Dock(TOP)
    optLbl:SetTall(22)
    optLbl:SetFont("MCPD_Term_Head")
    optLbl:SetTextColor(Color(165, 212, 255))
    optLbl:SetText("Civil War Automation, Gear & Respawn Controls")

    local autoChk = vgui.Create("DCheckBoxLabel", cwOpts)
    autoChk:Dock(TOP)
    autoChk:DockMargin(0, 8, 0, 6)
    autoChk:SetText("Auto-Start Civil War when more than 15 wanted individuals exist on the map")
    autoChk:SetFont("MCPD_Term_Body")
    autoChk:SetTextColor(Color(235, 242, 252))
    local cvAuto = GetConVar("mcpd_civil_war_auto")
    autoChk:SetValue((not cvAuto) or cvAuto:GetBool())
    autoChk.OnChange = function(_, val)
        SendTerminalAction("set_civil_war_auto", val and 1 or 0, "")
    end

    local gearChk = vgui.Create("DCheckBoxLabel", cwOpts)
    gearChk:Dock(TOP)
    gearChk:DockMargin(0, 2, 0, 8)
    gearChk:SetText("Civil War MCPD Officers Spawn WITH Gear & Items  (Uncheck = Spawn WITHOUT Gear / Unarmed — Terminal Only)")
    gearChk:SetFont("MCPD_Term_Body")
    gearChk:SetTextColor(Color(255, 224, 148))
    local cvGear = GetConVar("mcpd_civil_war_cop_gear")
    gearChk:SetValue((cvGear and cvGear:GetBool()) or (not cvGear and GetGlobalBool("MCPD_CivilWarCopGear", true)))
    gearChk.OnChange = function(_, val)
        SendTerminalAction("set_civil_war_cop_gear", val and 1 or 0, "")
    end

    local capSlider = vgui.Create("DNumSlider", cwOpts)
    capSlider:Dock(TOP)
    capSlider:SetTall(34)
    capSlider:SetText("Max Continuous Civil War Police Foot Units")
    capSlider:SetMin(4)
    capSlider:SetMax(24)
    capSlider:SetDecimals(0)
    local cvCap = GetConVar("mcpd_civil_war_police_cap")
    capSlider:SetValue(cvCap and cvCap:GetInt() or 12)
    if IsValid(capSlider.Label) then
        capSlider.Label:SetFont("MCPD_Term_Body")
        capSlider.Label:SetTextColor(Color(235, 242, 252))
    end
    capSlider.OnValueChanged = function(_, val)
        timer.Create("MCPD_TermCapDebounce", 0.25, 1, function()
            SendTerminalAction("set_civil_war_cap", math.Round(val), "")
        end)
    end

    -- ========================================================================
    -- TAB 3: TACTICAL FORCE & DISPATCH
    -- ========================================================================
    local pgDisp = tabPages["dispatch"]

    local dispHdr = vgui.Create("DLabel", pgDisp)
    dispHdr:Dock(TOP)
    dispHdr:SetTall(24)
    dispHdr:SetFont("MCPD_Term_Head")
    dispHdr:SetTextColor(Color(165, 212, 255))
    dispHdr:SetText("Instant Free MCPD Unit & Vehicle Deployment (Spawns Near Terminal)")

    local unitGrid = vgui.Create("DIconLayout", pgDisp)
    unitGrid:Dock(TOP)
    unitGrid:SetTall(190)
    unitGrid:DockMargin(0, 8, 0, 12)
    unitGrid:SetSpaceX(8)
    unitGrid:SetSpaceY(8)

    local unitDefs = {
        { id = "patrol_squad",  label = "Deploy Patrol Squad (x3)",      col = Color(32, 82, 158),  veh = false },
        { id = "swat_squad",    label = "Deploy SWAT Strike Team (x3)",  col = Color(24, 62, 132),  veh = false },
        { id = "juggernaut",    label = "Deploy MCPD Juggernaut",        col = Color(56, 72, 118),  veh = false },
        { id = "undercover",    label = "Deploy Undercover Officer",     col = Color(62, 86, 112),  veh = false },
        { id = "manhack_swarm", label = "Release Manhack Swarm (x3)",    col = Color(86, 62, 138),  veh = false },
        { id = "cruiser",       label = "Deploy Patrol Cruiser",         col = Color(36, 98, 148),  veh = true  },
        { id = "swat_van",      label = "Deploy BearCat SWAT Van",       col = Color(28, 72, 120),  veh = true  },
        { id = "apc",           label = "Deploy Combine APC",            col = Color(82, 62, 98),   veh = true  },
        { id = "chopper",       label = "Deploy Hunter-Chopper",         col = Color(112, 54, 64),  veh = true  },
    }
    local vehUnitButtons = {}
    local tileW = math.floor((cw - 16) / 3)
    for _, ud in ipairs(unitDefs) do
        local ub = MakeStyledButton(unitGrid, ud.label, ud.col, Color(math.min(255, ud.col.r + 30), math.min(255, ud.col.g + 30), math.min(255, ud.col.b + 30)), function()
            SendTerminalAction("spawn_unit", 0, ud.id)
        end)
        ub:SetSize(tileW, 54)
        ub._baseLabel = ud.label
        if ud.veh then vehUnitButtons[#vehUnitButtons + 1] = ub end
    end

    local utilHdr = vgui.Create("DLabel", pgDisp)
    utilHdr:Dock(TOP)
    utilHdr:SetTall(24)
    utilHdr:SetFont("MCPD_Term_Head")
    utilHdr:SetTextColor(Color(165, 212, 255))
    utilHdr:SetText("Force Management & City-Wide Overrides")

    local utilRow = vgui.Create("DPanel", pgDisp)
    utilRow:Dock(TOP)
    utilRow:SetTall(48)
    utilRow:DockMargin(0, 8, 0, 0)
    utilRow.Paint = function() end

    local u1 = MakeStyledButton(utilRow, "Heal All Active Police", Color(26, 118, 86), Color(38, 155, 112), function()
        SendTerminalAction("heal_all_police", 0, "")
    end)
    u1:Dock(LEFT) u1:SetWide(196) u1:DockMargin(0, 0, 8, 0)

    local u2 = MakeStyledButton(utilRow, "Recall Reinforcements", Color(145, 86, 26), Color(188, 112, 36), function()
        SendTerminalAction("despawn_reinforcements", 0, "")
    end)
    u2:Dock(LEFT) u2:SetWide(196) u2:DockMargin(0, 0, 8, 0)

    local u3 = MakeStyledButton(utilRow, "Toggle Auto-Reinforcements", Color(42, 76, 134), Color(58, 104, 178), function()
        SendTerminalAction("toggle_reinforcements", 0, "")
    end)
    u3:Dock(LEFT) u3:SetWide(216) u3:DockMargin(0, 0, 8, 0)

    local u4 = MakeStyledButton(utilRow, "FULL CITY PEACE RESET", Color(24, 128, 66), Color(34, 168, 86), function()
        SendTerminalAction("peace_reset", 0, "")
    end)
    u4:Dock(FILL)

    local dutyRow = vgui.Create("DPanel", pgDisp)
    dutyRow:Dock(TOP)
    dutyRow:SetTall(44)
    dutyRow:DockMargin(0, 10, 0, 0)
    dutyRow.Paint = function() end

    local dutyBtn = MakeStyledButton(dutyRow, "", Color(24, 78, 152), Color(38, 112, 208), function()
        SendTerminalAction("toggle_mcpd_duty", 0, "")
    end)
    dutyBtn:Dock(FILL)
    dutyBtn.Think = function(self)
        local onDuty = IsValid(LocalPlayer()) and LocalPlayer():GetNWBool("MCPD_PlayerOnDuty", false)
        self:SetText(onDuty
            and "MCPD STATUS: ON DUTY  —  Click to Leave MCPD Force (Go Off Duty)"
            or  "MCPD STATUS: CIVILIAN  —  Click to Join MCPD Force (Go On Duty — Allies with Cops & Suspects Flee!)")
    end

    -- ========================================================================
    -- TAB 4: OVERWATCH PA CONSOLE & PRISON MANAGER
    -- ========================================================================
    local pgPA = tabPages["pa"]

    local paHdr = vgui.Create("DLabel", pgPA)
    paHdr:Dock(TOP)
    paHdr:SetTall(24)
    paHdr:SetFont("MCPD_Term_Head")
    paHdr:SetTextColor(Color(165, 212, 255))
    paHdr:SetText("Overwatch City Voice PA Broadcasts (Locked to Judgment Waiver during Civil War)")

    local paGrid = vgui.Create("DIconLayout", pgPA)
    paGrid:Dock(TOP)
    paGrid:SetTall(124)
    paGrid:DockMargin(0, 8, 0, 14)
    paGrid:SetSpaceX(8)
    paGrid:SetSpaceY(8)

    local paDefs = {
        { id = "judgment_waiver",       label = "Judgment Waiver Now In Effect", col = Color(168, 28, 32) },
        { id = "autonomous_judgment",   label = "Autonomous Judgment",           col = Color(135, 58, 28) },
        { id = "local_unrest",          label = "Local Unrest Detected",         col = Color(128, 82, 26) },
        { id = "anticitizen",           label = "Anti-Citizen Reported",         col = Color(110, 48, 82) },
        { id = "capital_malcompliance", label = "Capital Malcompliance",         col = Color(120, 42, 46) },
        { id = "socio_endangerment",    label = "Socio-Endangerment Level 5",    col = Color(102, 54, 34) },
        { id = "socio_restored",        label = "Socio-Stabilization Restored",  col = Color(26, 118, 72) },
    }
    local paButtons = {}
    for _, pd in ipairs(paDefs) do
        local pb = MakeStyledButton(paGrid, pd.label, pd.col, Color(math.min(255, pd.col.r + 32), math.min(255, pd.col.g + 32), math.min(255, pd.col.b + 32)), function()
            SendTerminalAction("broadcast_pa", 0, pd.id)
        end)
        pb:SetSize(math.floor((cw - 24) / 4), 52)
        pb._paId = pd.id
        paButtons[#paButtons + 1] = pb
    end

    local prisHdr = vgui.Create("DLabel", pgPA)
    prisHdr:Dock(TOP)
    prisHdr:SetTall(24)
    prisHdr:SetFont("MCPD_Term_Head")
    prisHdr:SetTextColor(Color(165, 212, 255))
    prisHdr:SetText("MCPD Prison Roster (Active Inmates)")

    local prisScroll = vgui.Create("DScrollPanel", pgPA)
    prisScroll:Dock(FILL)
    prisScroll:DockMargin(0, 6, 0, 0)
    prisScroll.Paint = function(_, w, h)
        draw.RoundedBox(5, 0, 0, w, h, Color(10, 14, 24, 235))
    end

    local function RebuildPrisonList()
        if not IsValid(prisScroll) then return end
        prisScroll:Clear()
        local list = LatestSnapshot.prisoners or {}
        if #list == 0 then
            local lbl = vgui.Create("DLabel", prisScroll)
            lbl:Dock(TOP)
            lbl:SetTall(44)
            lbl:SetContentAlignment(5)
            lbl:SetFont("MCPD_Term_Body")
            lbl:SetTextColor(Color(145, 165, 185))
            lbl:SetText("No players are currently imprisoned in MCPD Prison.")
            return
        end
        for _, pr in ipairs(list) do
            local row = vgui.Create("DPanel", prisScroll)
            row:Dock(TOP)
            row:SetTall(38)
            row:DockMargin(6, 5, 6, 0)
            row.Paint = function(_, w, h)
                draw.RoundedBox(4, 0, 0, w, h, Color(22, 32, 48, 235))
                draw.SimpleText(pr.name .. "   —   Remaining Sentence: " .. FormatTimeShort(pr.rem), "MCPD_Term_Body", 12, h * 0.5, Color(240, 246, 255), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            end
            local relBtn = MakeStyledButton(row, "Release Immediately", Color(26, 128, 74), Color(38, 168, 96), function()
                SendTerminalAction("prison_release", pr.idx, "")
            end)
            relBtn:Dock(RIGHT)
            relBtn:SetWide(165)
            relBtn:DockMargin(4, 4, 6, 4)
        end
    end

    -- Master refresh routine whenever fresh server telemetry arrives
    frame.RefreshAll = function()
        local isCW   = LatestSnapshot.civilWar == true
        local isPerm = LatestSnapshot.civilWarPermanent == true
        startCWBtn._locked     = isCW
        startPermCWBtn._locked = isCW and isPerm
        startPermCWBtn._label  = (isCW and not isPerm)
            and "UPGRADE TO PERMANENT  (NEVER ENDS)"
            or  "CIVIL WAR WILL NEVER END  (PERMANENT)"
        stopCWBtn._locked      = not isCW

        for _, vb in ipairs(vehUnitButtons) do
            vb._locked = isCW
            vb._label  = isCW and (vb._baseLabel .. " (NO COP CARS)") or vb._baseLabel
        end
        for _, pb in ipairs(paButtons) do
            pb._locked = isCW and (pb._paId ~= "judgment_waiver")
        end

        RebuildSearchList()
        RebuildPrisonList()
    end

    frame:RefreshAll()
end

-- ============================================================================
-- NETWORK RECEIVERS (SNAPSHOT, OPEN, CIVIL WAR AUDIO, PA CONSOLE)
-- ============================================================================

local function ReadTerminalSnapshot()
    ActiveTerminalEnt = net.ReadEntity()
    LatestSnapshot.civilWar          = net.ReadBool()
    LatestSnapshot.civilWarPermanent = net.ReadBool()
    LatestSnapshot.totalW            = net.ReadUInt(10)
    LatestSnapshot.npcW       = net.ReadUInt(10)
    LatestSnapshot.livePolice = net.ReadUInt(10)

    local pCount = net.ReadUInt(8)
    local prisoners = {}
    for i = 1, pCount do
        prisoners[i] = {
            idx  = net.ReadUInt(16),
            name = net.ReadString(),
            rem  = net.ReadUInt(16),
        }
    end
    LatestSnapshot.prisoners = prisoners

    local rCount = net.ReadUInt(9)
    local rows = {}
    for i = 1, rCount do
        rows[i] = {
            idx   = net.ReadUInt(16),
            name  = net.ReadString(),
            cls   = net.ReadString(),
            cat   = net.ReadString(),
            stars = net.ReadUInt(4),
            dist  = net.ReadUInt(16),
        }
    end
    LatestSnapshot.rows = rows
end

net.Receive("MCPD_Terminal_Open", function()
    ReadTerminalSnapshot()
    OpenMCPDTerminalUI()
end)

net.Receive("MCPD_Terminal_Snapshot", function()
    ReadTerminalSnapshot()
    if IsValid(ActiveTerminalFrame) and ActiveTerminalFrame.RefreshAll then
        ActiveTerminalFrame:RefreshAll()
    end
end)

local function ShowOverwatchCaption(caption, colTag, dur)
    if not caption or caption == "" then return end
    local showDialogue = (not BARNACLE_GIANT) or (not BARNACLE_GIANT.ShowDialogueCaptions) or BARNACLE_GIANT.ShowDialogueCaptions()
    if showDialogue and gui and gui.AddCaption then
        gui.AddCaption("<clr:" .. (colTag or "255,95,95") .. ">" .. caption, dur or 6.5, false)
    end
end

net.Receive("MCPD_CivilWarState", function()
    local active   = net.ReadBool()
    local isRepeat = net.ReadBool()
    local snd      = net.ReadString()
    local caption  = net.ReadString()
    local _reason  = net.ReadString()

    LatestSnapshot.civilWar = active

    if snd and snd ~= "" then
        surface.PlaySound(snd)
        ShowOverwatchCaption(caption, active and "255,95,95" or "125,235,165", active and 7.5 or 5.5)
    end

    if not isRepeat and active then
        surface.PlaySound("ambient/alarms/klaxon1.wav")
    end

    if IsValid(ActiveTerminalFrame) and ActiveTerminalFrame.RefreshAll then
        ActiveTerminalFrame:RefreshAll()
    end
end)

net.Receive("MCPD_Terminal_BroadcastPA", function()
    local snd     = net.ReadString()
    local caption = net.ReadString()
    if snd and snd ~= "" then
        surface.PlaySound(snd)
        ShowOverwatchCaption(caption, "140,210,255", 6.5)
    end
end)
