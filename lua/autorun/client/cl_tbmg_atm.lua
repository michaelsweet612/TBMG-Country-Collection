--[[===========================================================================
    Bank of TBMG ATM — Complete 4-Service Financial UI & Steam Cloud Sync
    ---------------------------------------------------------------------------
    Part of "TbMg's Country Collection" (bundled inside npc_grigori_brother).

    Services & Official Logos:
      • Bank of TBMG   (materials/tbmg/logo_bank_of_tbmg.png)
      • TBMG-Transfer  (materials/tbmg/logo_tbmg_transfer.png)
      • TBMG PayWatch  (materials/tbmg/logo_tbmg_paywatch.png)
      • TBMG Coin      (materials/tbmg/logo_tbmg_coin.png)

    Privacy & Persistence:
      • NEVER displays any SteamID anywhere in the UI!
      • Automatically syncs your signed personal wallet snapshot into your
        Steam Cloud archived ConVar (`tbmg_cloud_wallet`, FCVAR_ARCHIVE) plus
        local `cl.db` cookie so your money travels with your Steam account and
        also works offline on your PC!
===========================================================================--]]

if not CLIENT then return end

-- Steam Cloud backed personal wallet ConVar (`FCVAR_ARCHIVE` -> synced by Steam Cloud in cfg/config.cfg!)
local cvCloudWallet = CreateClientConVar("tbmg_cloud_wallet", "", true, false, "Steam Cloud backed personal Bank of TBMG wallet snapshot")

local MAT_BANK_LOGO     = Material("tbmg/logo_bank_of_tbmg.png", "smooth")
local MAT_TRANSFER_LOGO = Material("tbmg/logo_tbmg_transfer.png", "smooth")
local MAT_PAYWATCH_LOGO = Material("tbmg/logo_tbmg_paywatch.png", "smooth")
local MAT_COIN_LOGO     = Material("tbmg/logo_tbmg_coin.png", "smooth")

local ActiveATMFrame       = nil
local ActiveExportBox      = nil
local ActiveOwnerGiveFrame = nil
local LastActiveTabName    = "Bank of TBMG"

local function FmtMoney(n)
    if TBMG_FormatMoney then return TBMG_FormatMoney(n) end
    return "$" .. string.Comma(math.floor(tonumber(n) or 0))
end

local function FmtCoin(c)
    return string.format("%.4f TBC", math.max(0, tonumber(c) or 0))
end

local function ParseDollarInput(raw)
    local cleaned = string.gsub(tostring(raw or ""), "[^%d%.]", "")
    return math.max(0, math.floor(tonumber(cleaned) or 0))
end

local function SendATMAction(atmEnt, action, amount, targetIdx)
    if not IsValid(atmEnt) then return end
    net.Start("TBMG_ATM_Action")
        net.WriteEntity(atmEnt)
        net.WriteString(action)
        net.WriteDouble(tonumber(amount) or 0)
        net.WriteUInt(tonumber(targetIdx) or 0, 16)
    net.SendToServer()
end

local function DrawLogoCard(mat, x, y, w, h, bgCol, borderCol)
    draw.RoundedBox(6, x, y, w, h, bgCol or Color(255, 255, 255, 255))
    if mat and not mat:IsError() then
        surface.SetDrawColor(255, 255, 255, 255)
        surface.SetMaterial(mat)
        surface.DrawTexturedRect(x + 4, y + 3, w - 8, h - 6)
    end
    if borderCol then
        surface.SetDrawColor(borderCol)
        surface.DrawOutlinedRect(x, y, w, h, 1)
    end
end

-- ============================================================================
-- 0. STEAM CLOUD & LOCAL PC WALLET SYNC (ZERO STEAMID VISIBLE!)
-- ============================================================================

net.Receive("TBMG_BankCloudSync", function()
    local token = net.ReadString() or ""
    if token == "" then return end
    if cvCloudWallet then
        RunConsoleCommand("tbmg_cloud_wallet", token)
    end
    cookie.Set("tbmg_local_wallet_v2", token)
end)

hook.Add("InitPostEntity", "TBMG_SendCloudWalletOnJoin", function()
    timer.Simple(1.6, function()
        local token = ""
        if cvCloudWallet then
            token = string.Trim(cvCloudWallet:GetString() or "")
        end
        if token == "" then
            token = string.Trim(cookie.GetString("tbmg_local_wallet_v2", "") or "")
        end
        if token ~= "" then
            net.Start("TBMG_BankCloudRestore")
                net.WriteString(token)
            net.SendToServer()
        end
    end)
end)

net.Receive("TBMG_ATM_ExportData", function()
    local len = net.ReadUInt(16)
    if len <= 0 then return end
    local comp = net.ReadData(len)
    local jsonStr = util.Decompress(comp) or ""
    if jsonStr == "" then return end

    SetClipboardText(jsonStr)
    if IsValid(ActiveExportBox) then
        ActiveExportBox:SetText(jsonStr)
    end
    surface.PlaySound("buttons/button14.wav")
    chat.AddText(Color(115, 235, 165), "[Bank of TBMG] Copied portable Bank of TBMG backup JSON to your clipboard!")
end)

-- ============================================================================
-- 1. BANK OF TBMG ATM — 4-SERVICE FINANCIAL HUB DERMA UI
-- ============================================================================

net.Receive("TBMG_OpenATM", function()
    local atmEnt         = net.ReadEntity()
    local acctMask       = net.ReadString()
    local isSteamOnline  = net.ReadBool()
    local limitEnabled   = net.ReadBool()
    local pocket         = net.ReadDouble()
    local maxPocket      = math.max(1000, net.ReadDouble())
    local bankBal        = net.ReadDouble()
    local paywatchBal    = net.ReadDouble()
    local coinBal        = net.ReadDouble()
    local coinPrice      = math.max(1, net.ReadDouble())
    local coinPrev       = math.max(1, net.ReadDouble())
    local totalDeposited = net.ReadDouble()

    local cHistCnt = net.ReadUInt(8)
    local coinHistory = {}
    for i = 1, cHistCnt do
        coinHistory[i] = net.ReadDouble()
    end

    local histCount = net.ReadUInt(8)
    local history = {}
    for i = 1, histCount do
        history[i] = {
            time    = net.ReadString(),
            kind    = net.ReadString(),
            amount  = net.ReadDouble(),
            note    = net.ReadString(),
            balance = net.ReadDouble(),
        }
    end

    local depCount = net.ReadUInt(8)
    local depositors = {}
    for i = 1, depCount do
        depositors[i] = {
            name     = net.ReadString(),
            bank     = net.ReadDouble(),
            paywatch = net.ReadDouble(),
            coin     = net.ReadDouble(),
            lastSeen = net.ReadString(),
        }
    end

    local peerCount = net.ReadUInt(8)
    local peers = {}
    for i = 1, peerCount do
        peers[i] = {
            entIdx = net.ReadUInt(16),
            name   = net.ReadString(),
        }
    end

    if IsValid(ActiveATMFrame) then
        ActiveATMFrame:Remove()
        ActiveATMFrame = nil
    end

    local lpNick     = IsValid(LocalPlayer()) and LocalPlayer():Nick() or "Account Holder"
    local coinUSD    = math.floor(coinBal * coinPrice + 0.5)
    local pctDelta   = ((coinPrice - coinPrev) / math.max(1, coinPrev)) * 100
    local isUp       = (pctDelta >= 0)

    local frame = vgui.Create("DFrame")
    frame:SetSize(646, 594)
    frame:Center()
    frame:SetTitle("Bank of TBMG ATM — TBMG-Transfer  |  TBMG PayWatch  |  TBMG Coin")
    frame:SetIcon("icon16/tbmg_logo.png")
    frame:MakePopup()
    frame:SetDeleteOnClose(true)
    frame.Paint = function(_, w, h)
        draw.RoundedBox(8, 0, 0, w, h, Color(12, 20, 32, 250))
        draw.RoundedBoxEx(8, 0, 0, w, 28, Color(14, 48, 96, 255), true, true, false, false)
        surface.SetDrawColor(65, 165, 240, 215)
        surface.DrawOutlinedRect(0, 0, w, h, 2)
    end
    ActiveATMFrame = frame

    -- ========================================================================
    -- TOP HEADER BAR: BANK OF TBMG LOGO + MASKED PRIVACY STATUS + 4 BALANCES!
    -- (ZERO SteamID displayed anywhere!)
    -- ========================================================================
    local topCard = vgui.Create("DPanel", frame)
    topCard:SetPos(14, 34)
    topCard:SetSize(618, 122)
    topCard.Paint = function(_, w, h)
        draw.RoundedBox(6, 0, 0, w, h, Color(18, 30, 48, 244))
        surface.SetDrawColor(55, 130, 195, 190)
        surface.DrawOutlinedRect(0, 0, w, h, 1)

        -- Bank of TBMG Official Logo Card (top-left)
        DrawLogoCard(MAT_BANK_LOGO, 10, 8, 168, 52, Color(255, 255, 255, 255), Color(180, 205, 235, 220))

        -- Masked Privacy Header (NO SteamID!)
        draw.SimpleText("Account Holder: " .. lpNick .. "   •   Acct #" .. acctMask, "DermaDefaultBold", 190, 20, Color(230, 240, 255), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        local cloudTxt = isSteamOnline and "● Steam Cloud Synced (Private)" or "● Local PC Offline Wallet"
        local cloudCol = isSteamOnline and Color(105, 245, 155) or Color(255, 210, 95)
        draw.SimpleText(cloudTxt .. "   |   Lifetime Deposited: " .. FmtMoney(totalDeposited), "DermaDefault", 190, 42, cloudCol, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

        -- 4-Currency Summary Strip along bottom of Header Card
        local cards = {
            { title = "BANK OF TBMG",  val = FmtMoney(bankBal),                              sub = "Primary Checking",    col = Color(110, 245, 155) },
            { title = "TBMG PAYWATCH", val = FmtMoney(paywatchBal),                          sub = "Digital Wallet",      col = Color(90, 205, 255) },
            { title = "TBMG COIN",     val = FmtCoin(coinBal),                               sub = "≈ " .. FmtMoney(coinUSD), col = Color(255, 212, 72) },
            { title = "POCKET CASH",   val = FmtMoney(pocket),                               sub = limitEnabled and ("Max " .. FmtMoney(maxPocket)) or "Unlimited Pocket", col = Color(255, 232, 165) },
        }
        local cw = 146
        for i, c in ipairs(cards) do
            local cx = 10 + (i - 1) * (cw + 4)
            draw.RoundedBox(5, cx, 66, cw, 48, Color(12, 22, 36, 235))
            surface.SetDrawColor(48, 86, 128, 175)
            surface.DrawOutlinedRect(cx, 66, cw, 48, 1)
            draw.SimpleText(c.title, "DermaDefaultBold", cx + 8, 76, Color(165, 192, 220), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            draw.SimpleText(c.val,   "DermaDefaultBold", cx + 8, 93, c.col, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            draw.SimpleText(c.sub,   "DermaDefault",     cx + 8, 106, Color(145, 168, 192), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        end
    end

    local sheet = vgui.Create("DPropertySheet", frame)
    sheet:SetPos(14, 162)
    sheet:SetSize(618, 420)

    local function TrackTab(name)
        LastActiveTabName = name
    end

    -- ========================================================================
    -- TAB 1: BANK OF TBMG (DEPOSIT & WITHDRAW CASH)
    -- ========================================================================
    local bankTab = vgui.Create("DPanel", sheet)
    bankTab.Paint = function(_, w, h)
        draw.RoundedBox(4, 0, 0, w, h, Color(16, 26, 40, 248))
        DrawLogoCard(MAT_BANK_LOGO, 14, 10, 186, 54, Color(255, 255, 255, 255), Color(180, 205, 235, 220))
        draw.SimpleText("BANK OF TBMG — PRIMARY ACCOUNT", "DermaDefaultBold", 214, 24, Color(135, 210, 255), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        draw.SimpleText("Deposit physical pocket cash or withdraw anytime. Connected to TBMG-Transfer & Police Payments.", "DermaDefault", 214, 44, Color(195, 212, 232), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end

    local depHdr = vgui.Create("DLabel", bankTab)
    depHdr:SetPos(14, 72)
    depHdr:SetSize(576, 18)
    depHdr:SetFont("DermaDefaultBold")
    depHdr:SetTextColor(Color(115, 240, 155))
    depHdr:SetText("DEPOSIT PHYSICAL CASH INTO BANK OF TBMG:")

    local depButtons = {
        { label = "Deposit $1,000",  amt = 1000 },
        { label = "Deposit $10,000", amt = 10000 },
        { label = "Deposit $50,000", amt = 50000 },
        { label = "Deposit ALL (" .. FmtMoney(pocket) .. ")", amt = pocket },
    }
    for i, b in ipairs(depButtons) do
        local btn = vgui.Create("DButton", bankTab)
        btn:SetPos(14 + ((i - 1) % 2) * 290, 94 + math.floor((i - 1) / 2) * 40)
        btn:SetSize(280, 34)
        btn:SetFont("DermaDefaultBold")
        btn:SetText(b.label)
        btn:SetTextColor(Color(255, 255, 255))
        btn.Paint = function(self, w, h)
            draw.RoundedBox(5, 0, 0, w, h, self:IsHovered() and Color(46, 168, 92) or Color(32, 132, 70))
        end
        btn.DoClick = function()
            TrackTab("Bank of TBMG")
            SendATMAction(atmEnt, "deposit", b.amt, 0)
        end
    end

    local wdHdr = vgui.Create("DLabel", bankTab)
    wdHdr:SetPos(14, 182)
    wdHdr:SetSize(576, 18)
    wdHdr:SetFont("DermaDefaultBold")
    wdHdr:SetTextColor(Color(120, 205, 255))
    wdHdr:SetText(limitEnabled and ("WITHDRAW FROM BANK OF TBMG TO POCKET (Max " .. FmtMoney(maxPocket) .. " Held):") or "WITHDRAW FROM BANK OF TBMG TO POCKET (Unlimited Pocket Mode):")

    local fillRoom = limitEnabled and math.max(0, maxPocket - pocket) or bankBal
    local wdButtons = {
        { label = "Withdraw $1,000",  amt = 1000 },
        { label = "Withdraw $10,000", amt = 10000 },
        { label = "Withdraw $50,000", amt = 50000 },
        { label = (limitEnabled and "Fill Pocket (+" or "Withdraw ALL (+") .. FmtMoney(math.min(bankBal, fillRoom)) .. ")", amt = math.min(bankBal, fillRoom) },
    }
    for i, b in ipairs(wdButtons) do
        local btn = vgui.Create("DButton", bankTab)
        btn:SetPos(14 + ((i - 1) % 2) * 290, 204 + math.floor((i - 1) / 2) * 40)
        btn:SetSize(280, 34)
        btn:SetFont("DermaDefaultBold")
        btn:SetText(b.label)
        btn:SetTextColor(Color(255, 255, 255))
        btn.Paint = function(self, w, h)
            draw.RoundedBox(5, 0, 0, w, h, self:IsHovered() and Color(52, 126, 205) or Color(36, 98, 168))
        end
        btn.DoClick = function()
            TrackTab("Bank of TBMG")
            SendATMAction(atmEnt, "withdraw", b.amt, 0)
        end
    end

    local custLbl = vgui.Create("DLabel", bankTab)
    custLbl:SetPos(14, 294)
    custLbl:SetSize(576, 18)
    custLbl:SetFont("DermaDefaultBold")
    custLbl:SetTextColor(Color(230, 235, 245))
    custLbl:SetText("CUSTOM AMOUNT ($):")

    local amtEntry = vgui.Create("DTextEntry", bankTab)
    amtEntry:SetPos(14, 316)
    amtEntry:SetSize(230, 36)
    amtEntry:SetNumeric(true)
    amtEntry:SetText("5000")

    local custDepBtn = vgui.Create("DButton", bankTab)
    custDepBtn:SetPos(254, 316)
    custDepBtn:SetSize(160, 36)
    custDepBtn:SetFont("DermaDefaultBold")
    custDepBtn:SetText("Deposit Custom")
    custDepBtn:SetTextColor(Color(255, 255, 255))
    custDepBtn.Paint = function(self, w, h)
        draw.RoundedBox(5, 0, 0, w, h, self:IsHovered() and Color(48, 175, 96) or Color(34, 138, 74))
    end
    custDepBtn.DoClick = function()
        TrackTab("Bank of TBMG")
        SendATMAction(atmEnt, "deposit", ParseDollarInput(amtEntry:GetValue()), 0)
    end

    local custWdBtn = vgui.Create("DButton", bankTab)
    custWdBtn:SetPos(424, 316)
    custWdBtn:SetSize(160, 36)
    custWdBtn:SetFont("DermaDefaultBold")
    custWdBtn:SetText("Withdraw Custom")
    custWdBtn:SetTextColor(Color(255, 255, 255))
    custWdBtn.Paint = function(self, w, h)
        draw.RoundedBox(5, 0, 0, w, h, self:IsHovered() and Color(58, 136, 215) or Color(40, 102, 174))
    end
    custWdBtn.DoClick = function()
        TrackTab("Bank of TBMG")
        SendATMAction(atmEnt, "withdraw", ParseDollarInput(amtEntry:GetValue()), 0)
    end

    local sBank = sheet:AddSheet("Bank of TBMG", bankTab, "icon16/building.png")

    -- ========================================================================
    -- TAB 2: TBMG-TRANSFER (INSTANT e-TRANSFER TO PLAYERS!)
    -- ========================================================================
    local sendTab = vgui.Create("DPanel", sheet)
    sendTab.Paint = function(_, w, h)
        draw.RoundedBox(4, 0, 0, w, h, Color(16, 26, 40, 248))
        DrawLogoCard(MAT_TRANSFER_LOGO, 14, 10, 74, 74, Color(245, 198, 12, 255), Color(255, 225, 75, 240))
        draw.SimpleText("TBMG-TRANSFER® — INSTANT e-TRANSFER", "DermaDefaultBold", 102, 26, Color(255, 224, 75), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        draw.SimpleText("Watched and Secured. Send money straight from your Bank of TBMG account", "DermaDefault", 102, 46, Color(215, 226, 240), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        draw.SimpleText("directly into another player's Bank of TBMG account (zero fees!).", "DermaDefault", 102, 62, Color(180, 198, 220), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end

    local peerList = vgui.Create("DListView", sendTab)
    peerList:SetPos(14, 94)
    peerList:SetSize(570, 144)
    peerList:SetMultiSelect(false)
    peerList:AddColumn("Select Online Recipient (Bank of TBMG)")
    local chosenPeerIdx = 0
    local firstPeerLine = nil
    for _, p in ipairs(peers) do
        local ln = peerList:AddLine(p.name)
        ln.PeerEntIdx = p.entIdx
        if not firstPeerLine then
            firstPeerLine = ln
            chosenPeerIdx = p.entIdx
        end
    end
    if #peers == 0 then
        peerList:AddLine("(No other players currently online on the server)")
    elseif IsValid(firstPeerLine) then
        peerList:SelectItem(firstPeerLine)
    end
    peerList.OnRowSelected = function(_, _, pnl)
        if IsValid(pnl) and pnl.PeerEntIdx then chosenPeerIdx = pnl.PeerEntIdx end
    end

    local sendAmtLbl = vgui.Create("DLabel", sendTab)
    sendAmtLbl:SetPos(14, 246)
    sendAmtLbl:SetSize(560, 18)
    sendAmtLbl:SetFont("DermaDefaultBold")
    sendAmtLbl:SetTextColor(Color(255, 228, 95))
    sendAmtLbl:SetText("e-TRANSFER AMOUNT ($) — Draws from Bank of TBMG (or Pocket Cash automatically):")

    local sendAmtBox = vgui.Create("DTextEntry", sendTab)
    sendAmtBox:SetPos(14, 268)
    sendAmtBox:SetSize(240, 38)
    sendAmtBox:SetNumeric(true)
    sendAmtBox:SetText("5000")

    local quickXfers = { 500, 1000, 5000, 25000 }
    for idx, qAmt in ipairs(quickXfers) do
        local qb = vgui.Create("DButton", sendTab)
        qb:SetPos(14 + (idx - 1) * 144, 314)
        qb:SetSize(136, 30)
        qb:SetFont("DermaDefaultBold")
        qb:SetText("Set " .. FmtMoney(qAmt))
        qb:SetTextColor(Color(245, 232, 170))
        qb.Paint = function(self, w, h)
            draw.RoundedBox(5, 0, 0, w, h, self:IsHovered() and Color(72, 62, 26) or Color(42, 38, 22))
        end
        qb.DoClick = function()
            sendAmtBox:SetText(tostring(qAmt))
        end
    end

    local sendBtn = vgui.Create("DButton", sendTab)
    sendBtn:SetPos(266, 268)
    sendBtn:SetSize(318, 38)
    sendBtn:SetFont("DermaDefaultBold")
    sendBtn:SetText("Send Instant TBMG-Transfer")
    sendBtn:SetTextColor(Color(15, 18, 24))
    sendBtn.Paint = function(self, w, h)
        local ok = (chosenPeerIdx > 0)
        local bg = ok and (self:IsHovered() and Color(255, 218, 48) or Color(240, 194, 18)) or Color(66, 74, 86)
        draw.RoundedBox(5, 0, 0, w, h, bg)
    end
    sendBtn.DoClick = function()
        if chosenPeerIdx <= 0 then return end
        local val = ParseDollarInput(sendAmtBox:GetValue())
        if val <= 0 then
            chat.AddText(Color(255, 95, 95), "[TBMG-Transfer] Please enter an amount greater than $0!")
            return
        end
        TrackTab("TBMG-Transfer")
        SendATMAction(atmEnt, "transfer_player", val, chosenPeerIdx)
    end

    local sTransfer = sheet:AddSheet("TBMG-Transfer", sendTab, "icon16/lightning.png")

    -- ========================================================================
    -- TAB 3: TBMG PAYWATCH (PAYPAL — WATCHED BY THE GOVERNMENT!)
    -- ========================================================================
    local pwTab = vgui.Create("DPanel", sheet)
    pwTab.Paint = function(_, w, h)
        draw.RoundedBox(4, 0, 0, w, h, Color(16, 26, 40, 248))
        DrawLogoCard(MAT_PAYWATCH_LOGO, 14, 10, 224, 72, Color(255, 255, 255, 255), Color(75, 175, 245, 230))
        draw.SimpleText("TBMG PAYWATCH WALLET BALANCE", "DermaDefaultBold", 252, 24, Color(95, 208, 255), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        draw.SimpleText(FmtMoney(paywatchBal), "DermaLarge", 252, 50, Color(255, 255, 255), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        draw.SimpleText("Main City Treasury Surveillance: ACTIVE (Watched without your permission!)", "DermaDefault", 252, 74, Color(255, 195, 105), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end

    local pwAmtLbl = vgui.Create("DLabel", pwTab)
    pwAmtLbl:SetPos(14, 92)
    pwAmtLbl:SetSize(200, 18)
    pwAmtLbl:SetFont("DermaDefaultBold")
    pwAmtLbl:SetTextColor(Color(195, 225, 250))
    pwAmtLbl:SetText("PAYWATCH AMOUNT ($):")

    local pwAmtBox = vgui.Create("DTextEntry", pwTab)
    pwAmtBox:SetPos(14, 112)
    pwAmtBox:SetSize(186, 34)
    pwAmtBox:SetNumeric(true)
    pwAmtBox:SetText("2500")

    local pwActions = {
        { label = "Load from Bank",   act = "paywatch_topup_bank", col = Color(24, 118, 202), hov = Color(42, 148, 236) },
        { label = "Load from Cash",   act = "paywatch_topup_cash", col = Color(32, 138, 78),  hov = Color(48, 172, 98) },
        { label = "Cash Out -> Bank", act = "paywatch_withdraw",   col = Color(62, 92, 146),  hov = Color(86, 120, 184) },
    }
    for i, actInfo in ipairs(pwActions) do
        local b = vgui.Create("DButton", pwTab)
        b:SetPos(208 + (i - 1) * 128, 112)
        b:SetSize(122, 34)
        b:SetFont("DermaDefaultBold")
        b:SetText(actInfo.label)
        b:SetTextColor(Color(255, 255, 255))
        b.Paint = function(self, w, h)
            draw.RoundedBox(5, 0, 0, w, h, self:IsHovered() and actInfo.hov or actInfo.col)
        end
        b.DoClick = function()
            TrackTab("TBMG PayWatch")
            SendATMAction(atmEnt, actInfo.act, tonumber(pwAmtBox:GetValue()) or 0, 0)
        end
    end

    local pwQuick = {
        { label = "+$1,000 (Bank)", amt = 1000, act = "paywatch_topup_bank" },
        { label = "+$10,000 (Bank)", amt = 10000, act = "paywatch_topup_bank" },
        { label = "Cash Out ALL (" .. FmtMoney(paywatchBal) .. ")", amt = paywatchBal, act = "paywatch_withdraw" },
    }
    for i, q in ipairs(pwQuick) do
        local qb = vgui.Create("DButton", pwTab)
        qb:SetPos(14 + (i - 1) * 194, 154)
        qb:SetSize(184, 28)
        qb:SetFont("DermaDefaultBold")
        qb:SetText(q.label)
        qb:SetTextColor(Color(235, 245, 255))
        qb.Paint = function(self, w, h)
            draw.RoundedBox(5, 0, 0, w, h, self:IsHovered() and Color(46, 94, 152) or Color(28, 56, 94))
        end
        qb.DoClick = function()
            TrackTab("TBMG PayWatch")
            SendATMAction(atmEnt, q.act, q.amt, 0)
        end
    end

    local pwSendLbl = vgui.Create("DLabel", pwTab)
    pwSendLbl:SetPos(14, 192)
    pwSendLbl:SetSize(570, 18)
    pwSendLbl:SetFont("DermaDefaultBold")
    pwSendLbl:SetTextColor(Color(115, 215, 255))
    pwSendLbl:SetText("SEND TBMG PAYWATCH PAYMENT TO ONLINE PLAYER:")

    local pwPeerList = vgui.Create("DListView", pwTab)
    pwPeerList:SetPos(14, 212)
    pwPeerList:SetSize(570, 102)
    pwPeerList:SetMultiSelect(false)
    pwPeerList:AddColumn("Online PayWatch Recipient")
    local chosenPWPeer = 0
    local firstPWLine = nil
    for _, p in ipairs(peers) do
        local ln = pwPeerList:AddLine(p.name)
        ln.PeerEntIdx = p.entIdx
        if not firstPWLine then
            firstPWLine = ln
            chosenPWPeer = p.entIdx
        end
    end
    if #peers == 0 then
        pwPeerList:AddLine("(No other players currently online on the server)")
    elseif IsValid(firstPWLine) then
        pwPeerList:SelectItem(firstPWLine)
    end
    pwPeerList.OnRowSelected = function(_, _, pnl)
        if IsValid(pnl) and pnl.PeerEntIdx then chosenPWPeer = pnl.PeerEntIdx end
    end

    local pwSendBtn = vgui.Create("DButton", pwTab)
    pwSendBtn:SetPos(14, 320)
    pwSendBtn:SetSize(570, 36)
    pwSendBtn:SetFont("DermaDefaultBold")
    pwSendBtn:SetText("Send TBMG PayWatch Payment (Uses Amount Above)")
    pwSendBtn:SetTextColor(Color(255, 255, 255))
    pwSendBtn.Paint = function(self, w, h)
        local ok = (chosenPWPeer > 0)
        local bg = ok and (self:IsHovered() and Color(32, 162, 232) or Color(18, 122, 198)) or Color(62, 72, 86)
        draw.RoundedBox(5, 0, 0, w, h, bg)
    end
    pwSendBtn.DoClick = function()
        if chosenPWPeer <= 0 then return end
        TrackTab("TBMG PayWatch")
        SendATMAction(atmEnt, "paywatch_send", ParseDollarInput(pwAmtBox:GetValue()), chosenPWPeer)
    end

    local sPayWatch = sheet:AddSheet("TBMG PayWatch", pwTab, "icon16/eye.png")

    -- ========================================================================
    -- TAB 4: TBMG COIN (BITCOIN — LIVE FLUCTUATING GOLD CRYPTO MARKET!)
    -- ========================================================================
    local coinTab = vgui.Create("DPanel", sheet)
    coinTab.Paint = function(_, w, h)
        draw.RoundedBox(4, 0, 0, w, h, Color(16, 24, 36, 248))
        DrawLogoCard(MAT_COIN_LOGO, 14, 10, 214, 68, Color(255, 255, 255, 255), Color(245, 195, 55, 240))

        -- Live Price Ticker (full 64-bit precision via synced GlobalString so uncapped moon prices stay exact!)
        local liveP    = tonumber(GetGlobalString("TBMG_CoinPriceStr", "")) or GetGlobalFloat("TBMG_CoinPrice", coinPrice)
        local livePrev = tonumber(GetGlobalString("TBMG_CoinPrevPriceStr", "")) or GetGlobalFloat("TBMG_CoinPrevPrice", coinPrev)
        local dPct     = ((liveP - livePrev) / math.max(1, livePrev)) * 100
        local up       = (dPct >= 0)
        local liveUSD  = math.floor(coinBal * liveP + 0.5)

        local priceFont = (liveP >= 10000000) and "DermaDefaultBold" or "DermaLarge"
        draw.SimpleText("LIVE TBMG COIN MARKET PRICE", "DermaDefaultBold", 242, 22, Color(255, 218, 92), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        draw.SimpleText(FmtMoney(liveP) .. " / TBC", priceFont, 242, 46, Color(255, 244, 185), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        draw.SimpleText((up and "▲ +" or "▼ ") .. string.format("%.1f%%", dPct), "DermaDefaultBold", 580, 22, up and Color(95, 245, 135) or Color(255, 95, 85), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
        draw.SimpleText("Your Holdings: " .. FmtCoin(coinBal) .. "  (Worth " .. FmtMoney(liveUSD) .. ")", "DermaDefaultBold", 242, 70, Color(220, 232, 248), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

        -- 24-Point Live Sparkline Chart!
        local cx, cy, cw, ch = 14, 86, 570, 96
        draw.RoundedBox(6, cx, cy, cw, ch, Color(10, 16, 26, 240))
        surface.SetDrawColor(235, 185, 48, 150)
        surface.DrawOutlinedRect(cx, cy, cw, ch, 1)

        if #coinHistory >= 2 then
            local minP, maxP = coinHistory[1], coinHistory[1]
            for _, v in ipairs(coinHistory) do
                if v < minP then minP = v end
                if v > maxP then maxP = v end
            end
            if maxP - minP < 25 then
                minP = minP - 15
                maxP = maxP + 15
            end
            -- Grid lines & min/max labels
            surface.SetDrawColor(255, 255, 255, 18)
            surface.DrawLine(cx + 8, cy + ch * 0.5, cx + cw - 8, cy + ch * 0.5)
            draw.SimpleText("High: " .. FmtMoney(maxP), "DermaDefault", cx + 8, cy + 10, Color(165, 188, 210), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            draw.SimpleText("Low: "  .. FmtMoney(minP), "DermaDefault", cx + 8, cy + ch - 10, Color(165, 188, 210), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

            local px0, py0 = nil, nil
            local padL, padR, padT, padB = 96, 14, 14, 14
            for i, val in ipairs(coinHistory) do
                local t  = (i - 1) / math.max(1, #coinHistory - 1)
                local ny = 1 - ((val - minP) / math.max(1, maxP - minP))
                local px = cx + padL + t * (cw - padL - padR)
                local py = cy + padT + ny * (ch - padT - padB)
                if px0 then
                    surface.SetDrawColor(255, 206, 56, 255)
                    surface.DrawLine(px0, py0, px, py)
                    surface.DrawLine(px0, py0 + 1, px, py + 1)
                end
                px0, py0 = px, py
            end
            if px0 then
                draw.RoundedBox(4, px0 - 3, py0 - 3, 7, 7, Color(255, 236, 118, 255))
            end
        end
    end

    local buyHdr = vgui.Create("DLabel", coinTab)
    buyHdr:SetPos(14, 190)
    buyHdr:SetSize(570, 18)
    buyHdr:SetFont("DermaDefaultBold")
    buyHdr:SetTextColor(Color(255, 220, 88))
    buyHdr:SetText("BUY TBMG COIN (Spend Dollars from Bank of TBMG or Cash):")

    local coinBuyEntry = vgui.Create("DTextEntry", coinTab)
    coinBuyEntry:SetPos(14, 210)
    coinBuyEntry:SetSize(180, 34)
    coinBuyEntry:SetNumeric(true)
    coinBuyEntry:SetText("2500")

    local btnBuyBank = vgui.Create("DButton", coinTab)
    btnBuyBank:SetPos(202, 210)
    btnBuyBank:SetSize(186, 34)
    btnBuyBank:SetFont("DermaDefaultBold")
    btnBuyBank:SetText("Buy with Bank of TBMG")
    btnBuyBank:SetTextColor(Color(16, 18, 22))
    btnBuyBank.Paint = function(self, w, h)
        draw.RoundedBox(5, 0, 0, w, h, self:IsHovered() and Color(255, 218, 72) or Color(238, 188, 36))
    end
    btnBuyBank.DoClick = function()
        TrackTab("TBMG Coin")
        SendATMAction(atmEnt, "coin_buy_bank", tonumber(coinBuyEntry:GetValue()) or 0, 0)
    end

    local btnBuyCash = vgui.Create("DButton", coinTab)
    btnBuyCash:SetPos(396, 210)
    btnBuyCash:SetSize(188, 34)
    btnBuyCash:SetFont("DermaDefaultBold")
    btnBuyCash:SetText("Buy with Pocket Cash")
    btnBuyCash:SetTextColor(Color(255, 255, 255))
    btnBuyCash.Paint = function(self, w, h)
        draw.RoundedBox(5, 0, 0, w, h, self:IsHovered() and Color(46, 174, 96) or Color(32, 136, 74))
    end
    btnBuyCash.DoClick = function()
        TrackTab("TBMG Coin")
        SendATMAction(atmEnt, "coin_buy_cash", tonumber(coinBuyEntry:GetValue()) or 0, 0)
    end

    local quickBuys = {
        { label = "Buy $500",    amt = 500 },
        { label = "Buy $2,500",  amt = 2500 },
        { label = "Buy $10,000", amt = 10000 },
        { label = "Buy $50,000", amt = 50000 },
    }
    for i, qb in ipairs(quickBuys) do
        local b = vgui.Create("DButton", coinTab)
        b:SetPos(14 + (i - 1) * 144, 250)
        b:SetSize(136, 28)
        b:SetFont("DermaDefaultBold")
        b:SetText(qb.label)
        b:SetTextColor(Color(255, 236, 150))
        b.Paint = function(self, w, h)
            draw.RoundedBox(5, 0, 0, w, h, self:IsHovered() and Color(116, 92, 26) or Color(76, 60, 20))
        end
        b.DoClick = function()
            TrackTab("TBMG Coin")
            SendATMAction(atmEnt, "coin_buy_bank", qb.amt, 0)
        end
    end

    local sellHdr = vgui.Create("DLabel", coinTab)
    sellHdr:SetPos(14, 288)
    sellHdr:SetSize(570, 18)
    sellHdr:SetFont("DermaDefaultBold")
    sellHdr:SetTextColor(Color(115, 235, 165))
    sellHdr:SetText("SELL TBMG COIN -> CASH OUT TO BANK OF TBMG:")

    local sellBtns = {
        { label = "Sell 25%",  pct = 25 },
        { label = "Sell 50%",  pct = 50 },
        { label = "Sell 100% ALL (" .. FmtMoney(coinUSD) .. ")", pct = 100 },
    }
    local sx = 14
    for i, sb in ipairs(sellBtns) do
        local bw = (i == 3) and 278 or 138
        local b = vgui.Create("DButton", coinTab)
        b:SetPos(sx, 312)
        b:SetSize(bw, 38)
        b:SetFont("DermaDefaultBold")
        b:SetText(sb.label)
        b:SetTextColor(Color(255, 255, 255))
        b.Paint = function(self, w, h)
            local ok = (coinBal > 0)
            local bg = ok and (self:IsHovered() and Color(224, 78, 62) or Color(178, 52, 42)) or Color(62, 68, 78)
            draw.RoundedBox(5, 0, 0, w, h, bg)
        end
        b.DoClick = function()
            if coinBal <= 0 then return end
            TrackTab("TBMG Coin")
            SendATMAction(atmEnt, "coin_sell_pct", sb.pct, 0)
        end
        sx = sx + bw + 8
    end

    local sCoin = sheet:AddSheet("TBMG Coin", coinTab, "icon16/coins.png")

    -- ========================================================================
    -- TAB 5: HISTORY & STEAM CLOUD PRIVACY (ZERO STEAMIDs DISPLAYED!)
    -- ========================================================================
    local ledTab = vgui.Create("DPanel", sheet)
    ledTab.Paint = function(_, w, h) draw.RoundedBox(4, 0, 0, w, h, Color(16, 26, 40, 248)) end

    local depListLbl = vgui.Create("DLabel", ledTab)
    depListLbl:SetPos(12, 8)
    depListLbl:SetSize(574, 18)
    depListLbl:SetFont("DermaDefaultBold")
    depListLbl:SetTextColor(Color(135, 215, 255))
    depListLbl:SetText("BANK OF TBMG ACCOUNT HOLDERS (Private — SteamIDs Hidden)")

    local depList = vgui.Create("DListView", ledTab)
    depList:SetPos(12, 28)
    depList:SetSize(574, 118)
    depList:AddColumn("Name"):SetFixedWidth(135)
    depList:AddColumn("Bank of TBMG"):SetFixedWidth(120)
    depList:AddColumn("PayWatch"):SetFixedWidth(105)
    depList:AddColumn("TBMG Coin"):SetFixedWidth(105)
    depList:AddColumn("Last Seen")
    for _, d in ipairs(depositors) do
        depList:AddLine(d.name, FmtMoney(d.bank), FmtMoney(d.paywatch), FmtCoin(d.coin), d.lastSeen)
    end

    local histLbl = vgui.Create("DLabel", ledTab)
    histLbl:SetPos(12, 152)
    histLbl:SetSize(574, 18)
    histLbl:SetFont("DermaDefaultBold")
    histLbl:SetTextColor(Color(255, 225, 135))
    histLbl:SetText("YOUR RECENT TRANSACTIONS (ALL 4 CURRENCIES)")

    local histList = vgui.Create("DListView", ledTab)
    histList:SetPos(12, 172)
    histList:SetSize(574, 128)
    histList:AddColumn("Time"):SetFixedWidth(84)
    histList:AddColumn("Service / Action"):SetFixedWidth(240)
    histList:AddColumn("Amount"):SetFixedWidth(115)
    histList:AddColumn("Bank Balance")
    for _, h in ipairs(history) do
        histList:AddLine(h.time, h.kind, FmtMoney(h.amount), FmtMoney(h.balance))
    end

    local cloudNote = vgui.Create("DLabel", ledTab)
    cloudNote:SetPos(12, 306)
    cloudNote:SetSize(574, 52)
    cloudNote:SetWrap(true)
    cloudNote:SetTextColor(Color(175, 225, 200))
    cloudNote:SetText(
        "Privacy & Steam Cloud Protection: Your SteamID is NEVER displayed or shared in this ATM. " ..
        "Your Bank of TBMG, PayWatch, TBMG Coin, and Pocket Cash are automatically saved to your PC and synced through Garry's Mod Steam Cloud (with full offline support when Steam is offline)."
    )

    local sHist = sheet:AddSheet("History & Cloud", ledTab, "icon16/book_open.png")

    -- Restore whichever tab the player just interacted with so clicking Buy/Deposit never jumps away!
    local tabLookup = {
        ["Bank of TBMG"]    = sBank.Tab,
        ["TBMG-Transfer"]   = sTransfer.Tab,
        ["TBMG PayWatch"]   = sPayWatch.Tab,
        ["TBMG Coin"]       = sCoin.Tab,
        ["History & Cloud"] = sHist.Tab,
    }
    if tabLookup[LastActiveTabName] then
        sheet:SetActiveTab(tabLookup[LastActiveTabName])
    end
end)

-- ============================================================================
-- 2. SERVER OWNER "GIVE PLAYER MONEY" UI (Cash / Bank of TBMG / PayWatch)
-- ============================================================================

net.Receive("TBMG_OpenOwnerGiveMoney", function()
    local limitEnabled = net.ReadBool()
    local maxPocket    = net.ReadDouble()
    local count        = net.ReadUInt(8)
    local playersList  = {}
    for i = 1, count do
        playersList[i] = {
            entIdx   = net.ReadUInt(16),
            name     = net.ReadString(),
            pocket   = net.ReadDouble(),
            bank     = net.ReadDouble(),
            paywatch = net.ReadDouble(),
        }
    end

    if IsValid(ActiveOwnerGiveFrame) then
        ActiveOwnerGiveFrame:Remove()
        ActiveOwnerGiveFrame = nil
    end

    local frame = vgui.Create("DFrame")
    frame:SetSize(560, 480)
    frame:Center()
    frame:SetTitle("Server Owner — Give Player Money (Cash / Bank of TBMG / PayWatch)")
    frame:SetIcon("icon16/tbmg_logo.png")
    frame:MakePopup()
    frame:SetDeleteOnClose(true)
    frame.Paint = function(_, w, h)
        draw.RoundedBox(8, 0, 0, w, h, Color(16, 22, 32, 248))
        draw.RoundedBoxEx(8, 0, 0, w, 28, Color(24, 62, 108, 255), true, true, false, false)
        surface.SetDrawColor(75, 175, 245, 210)
        surface.DrawOutlinedRect(0, 0, w, h, 2)
    end
    ActiveOwnerGiveFrame = frame

    local hdr = vgui.Create("DLabel", frame)
    hdr:SetPos(16, 34)
    hdr:SetSize(528, 34)
    hdr:SetWrap(true)
    hdr:SetFont("DermaDefaultBold")
    hdr:SetTextColor(Color(225, 238, 250))
    hdr:SetText("Select any player on the server, enter ANY dollar amount, and send physical Cash, Bank of TBMG (TBMG-Transfer), or TBMG PayWatch." .. (limitEnabled and (" (Pocket Cap: " .. FmtMoney(maxPocket) .. ")") or " (Pocket Limit: OFF — Unlimited!)"))

    local listView = vgui.Create("DListView", frame)
    listView:SetPos(16, 74)
    listView:SetSize(528, 170)
    listView:SetMultiSelect(false)
    listView:AddColumn("Player Name"):SetFixedWidth(165)
    listView:AddColumn("Pocket Cash"):SetFixedWidth(120)
    listView:AddColumn("Bank of TBMG"):SetFixedWidth(120)
    listView:AddColumn("PayWatch")

    local selectedIdx  = 0
    local selectedName = ""
    local firstLine    = nil

    for _, row in ipairs(playersList) do
        local ln = listView:AddLine(row.name, FmtMoney(row.pocket), FmtMoney(row.bank), FmtMoney(row.paywatch))
        ln.TargetEntIdx = row.entIdx
        ln.TargetName   = row.name
        if not firstLine then firstLine = ln end
    end

    local amtLbl = vgui.Create("DLabel", frame)
    amtLbl:SetPos(16, 254)
    amtLbl:SetSize(528, 18)
    amtLbl:SetFont("DermaDefaultBold")
    amtLbl:SetTextColor(Color(255, 225, 130))
    amtLbl:SetText("ENTER AMOUNT TO GIVE ($):")

    local amtEntry = vgui.Create("DTextEntry", frame)
    amtEntry:SetPos(16, 276)
    amtEntry:SetSize(528, 32)
    amtEntry:SetNumeric(true)
    amtEntry:SetText("50000")

    local presets = {
        { label = "$1,000",   val = 1000 },
        { label = "$10,000",  val = 10000 },
        { label = "$50,000",  val = 50000 },
        { label = "$250,000", val = 250000 },
        { label = "$999,999", val = 999999 },
    }
    for i, p in ipairs(presets) do
        local pb = vgui.Create("DButton", frame)
        pb:SetPos(16 + (i - 1) * 107, 316)
        pb:SetSize(100, 28)
        pb:SetFont("DermaDefaultBold")
        pb:SetText(p.label)
        pb:SetTextColor(Color(235, 245, 255))
        pb.Paint = function(self, w, h)
            draw.RoundedBox(5, 0, 0, w, h, self:IsHovered() and Color(56, 98, 148) or Color(34, 58, 92))
        end
        pb.DoClick = function() amtEntry:SetText(tostring(p.val)) end
    end

    local givePocketBtn = vgui.Create("DButton", frame)
    givePocketBtn:SetPos(16, 356)
    givePocketBtn:SetSize(170, 50)
    givePocketBtn:SetFont("DermaDefaultBold")
    givePocketBtn:SetTextColor(Color(255, 255, 255))
    givePocketBtn.Paint = function(self, w, h)
        local ok = (selectedIdx > 0)
        draw.RoundedBox(6, 0, 0, w, h, ok and (self:IsHovered() and Color(46, 172, 92) or Color(32, 136, 72)) or Color(66, 72, 82))
    end

    local giveBankBtn = vgui.Create("DButton", frame)
    giveBankBtn:SetPos(195, 356)
    giveBankBtn:SetSize(170, 50)
    giveBankBtn:SetFont("DermaDefaultBold")
    giveBankBtn:SetTextColor(Color(255, 255, 255))
    giveBankBtn.Paint = function(self, w, h)
        local ok = (selectedIdx > 0)
        draw.RoundedBox(6, 0, 0, w, h, ok and (self:IsHovered() and Color(48, 138, 224) or Color(32, 102, 178)) or Color(66, 72, 82))
    end

    local givePWBtn = vgui.Create("DButton", frame)
    givePWBtn:SetPos(374, 356)
    givePWBtn:SetSize(170, 50)
    givePWBtn:SetFont("DermaDefaultBold")
    givePWBtn:SetTextColor(Color(255, 255, 255))
    givePWBtn.Paint = function(self, w, h)
        local ok = (selectedIdx > 0)
        draw.RoundedBox(6, 0, 0, w, h, ok and (self:IsHovered() and Color(28, 168, 232) or Color(16, 126, 192)) or Color(66, 72, 82))
    end

    local function RefreshBtns()
        local who = (selectedName ~= "") and selectedName or "Player"
        givePocketBtn:SetText("Give Cash -> " .. who)
        giveBankBtn:SetText("Bank of TBMG -> " .. who)
        givePWBtn:SetText("PayWatch -> " .. who)
    end

    listView.OnRowSelected = function(_, _, pnl)
        if IsValid(pnl) then
            selectedIdx  = pnl.TargetEntIdx or 0
            selectedName = pnl.TargetName or ""
            RefreshBtns()
        end
    end

    if IsValid(firstLine) then listView:SelectItem(firstLine) else RefreshBtns() end

    local function SendGrant(mode)
        if selectedIdx <= 0 then return end
        local val = math.floor(tonumber(amtEntry:GetValue()) or 0)
        if val <= 0 then return end
        net.Start("TBMG_OwnerGiveMoney")
            net.WriteUInt(selectedIdx, 16)
            net.WriteString(mode)
            net.WriteDouble(val)
        net.SendToServer()
        frame:Close()
    end

    givePocketBtn.DoClick = function() SendGrant("pocket") end
    giveBankBtn.DoClick   = function() SendGrant("bank") end
    givePWBtn.DoClick     = function() SendGrant("paywatch") end

    local closeBtn = vgui.Create("DButton", frame)
    closeBtn:SetPos(16, 420)
    closeBtn:SetSize(528, 36)
    closeBtn:SetFont("DermaDefaultBold")
    closeBtn:SetText("Cancel")
    closeBtn:SetTextColor(Color(235, 238, 245))
    closeBtn.Paint = function(self, w, h)
        draw.RoundedBox(6, 0, 0, w, h, self:IsHovered() and Color(86, 92, 102) or Color(60, 66, 74))
    end
    closeBtn.DoClick = function() frame:Close() end
end)
