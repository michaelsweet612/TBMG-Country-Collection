--[[===========================================================================
    Bank of TBMG — Complete 4-Service Financial System & Steam Cloud Persistence
    ---------------------------------------------------------------------------
    Part of "TbMg's Country Collection" (bundled inside npc_grigori_brother).

    The 4 Official Financial Services:
      1. Bank of TBMG      (Bank of America) — Primary checking/savings account
      2. TBMG-Transfer     (e-Transfer)      — Instant player & MCPD transfers
      3. TBMG PayWatch     (PayPal)          — Government-watched digital wallet
      4. TBMG Coin         (Bitcoin)         — Live fluctuating gold crypto market

    Persistence & Privacy Architecture:
      • NEVER displays or broadcasts player SteamIDs in the ATM UI!
      • Fixes GMod's `util.JSONToTable` numeric-key bug forever using `"U_"` keys
        (+ auto-recovers any legacy mangled scientific-notation JSON balances!).
      • Triple-layer automatic sync:
          1. Server SQLite (`ply:SetPData("tbmg_bank_v2")`) tied to Steam auth
          2. Server JSON ledger (`garrysmod/data/tbmg_atm_accounts.json`)
          3. Client Steam Cloud (`FCVAR_ARCHIVE` ConVar `tbmg_cloud_wallet`) +
             local `cl.db` cookie (works online via Steam Cloud AND offline!)
===========================================================================--]]

if not SERVER then return end

TBMG_BANK = TBMG_BANK or {}

util.AddNetworkString("TBMG_OpenATM")
util.AddNetworkString("TBMG_ATM_Action")
util.AddNetworkString("TBMG_ATM_ExportData")
util.AddNetworkString("TBMG_ATM_ImportData")
util.AddNetworkString("TBMG_OpenOwnerGiveMoney")
util.AddNetworkString("TBMG_OwnerGiveMoney")
util.AddNetworkString("TBMG_BankCloudSync")
util.AddNetworkString("TBMG_BankCloudRestore")

local BANK_FILE    = "tbmg_atm_accounts.json"
local MAX_BANK_CAP = 1000000000000000 -- $1 quadrillion exact IEEE-754 integer!
local INT32_MAX    = 2147483647

TBMG_BANK.Ledger = TBMG_BANK.Ledger or { version = 2, accounts = {} }

-- ============================================================================
-- LIVE TBMG COIN (BITCOIN) FLUCTUATING GOLD CRYPTO MARKET
-- ============================================================================

TBMG_BANK.CoinPrice     = TBMG_BANK.CoinPrice     or 1250
TBMG_BANK.CoinPrevPrice = TBMG_BANK.CoinPrevPrice or 1250
TBMG_BANK.CoinHistory   = TBMG_BANK.CoinHistory   or {
    1140, 1175, 1160, 1190, 1225, 1205, 1240, 1265,
    1235, 1270, 1295, 1260, 1245, 1280, 1310, 1290,
    1255, 1220, 1240, 1275, 1260, 1238, 1248, 1250,
}
TBMG_BANK.CoinTrend = TBMG_BANK.CoinTrend or 0

local function SyncCoinPriceGlobals()
    SetGlobalFloat("TBMG_CoinPrice", TBMG_BANK.CoinPrice)
    SetGlobalFloat("TBMG_CoinPrevPrice", TBMG_BANK.CoinPrevPrice)
    SetGlobalString("TBMG_CoinPriceStr", string.format("%.2f", TBMG_BANK.CoinPrice or 1250))
    SetGlobalString("TBMG_CoinPrevPriceStr", string.format("%.2f", TBMG_BANK.CoinPrevPrice or 1250))
end
SyncCoinPriceGlobals()

--- Called when a Civilian or Rich Civilian deposits money into TBMG Coin (Bitcoin)!
---   • Regular civilian deposits gently nudge the market up
---   • Trillion-dollar whale deposits ($1,000,000,000,000) skyrocket TBMG Coin with ZERO upper cap!
function TBMG_BANK.RecordCivilianBitcoinDeposit(depositorName, depositAmount, isRichWhale)
    local amt = math.max(1, tonumber(depositAmount) or 1000)
    local cur = math.max(250, tonumber(TBMG_BANK.CoinPrice) or 1250)
    TBMG_BANK.CoinPrevPrice = cur

    local nextPrice
    if amt >= 1000000000000 then
        -- $1 Trillion Whale Deposit! Skyrockets Bitcoin to ~$6.857M+ (or surges even higher if already above!)
        if cur < 6857000 then
            nextPrice = math.Round(math.Rand(6845000, 6875000), 2)
        else
            nextPrice = math.Round(cur * math.Rand(1.22, 1.48) + math.Rand(4500000, 7500000), 2)
        end
        TBMG_BANK.CoinTrend = 0.08
    else
        -- Normal civilian crypto buy -> gentle realistic upward nudge
        local pctBump = math.Clamp(amt / 350000, 0.008, 0.065)
        nextPrice = math.Round(cur * (1 + pctBump) + math.Rand(8, 45), 2)
        TBMG_BANK.CoinTrend = math.Clamp((TBMG_BANK.CoinTrend or 0) + 0.015, -0.10, 0.14)
    end

    -- Uncapped by default (`tbmg_bitcoin_uncapped = 1`); turn OFF to soft-cap at $1,000,000.
    local cvUncapped = GetConVar("tbmg_bitcoin_uncapped")
    local maxPrice = (not cvUncapped or cvUncapped:GetBool()) and 1e15 or 1000000
    nextPrice = math.Clamp(nextPrice, 250, maxPrice)
    TBMG_BANK.CoinPrice = nextPrice

    TBMG_BANK.CoinHistory[#TBMG_BANK.CoinHistory + 1] = nextPrice
    while #TBMG_BANK.CoinHistory > 24 do
        table.remove(TBMG_BANK.CoinHistory, 1)
    end
    SyncCoinPriceGlobals()

    local cvAll = GetConVar("tbmg_all_notifications")
    local cvBtc = GetConVar("tbmg_bitcoin_notifications")
    local showNotifs = ((not cvAll) or cvAll:GetBool()) and ((not cvBtc) or cvBtc:GetBool())

    if showNotifs and amt >= 1000000000000 then
        local who = tostring(depositorName or (isRichWhale and "Rich Civilian" or "A Civilian"))
        local priceStr = TBMG_FormatMoney and TBMG_FormatMoney(math.floor(nextPrice)) or ("$" .. string.Comma(math.floor(nextPrice)))
        for _, ply in ipairs(player.GetAll()) do
            if IsValid(ply) then
                ply:EmitSound("buttons/button14.wav", 75, 132, 0.75, CHAN_AUTO)
                if TBMG_NotifyMoney then
                    TBMG_NotifyMoney(ply, "[TBMG Coin WHALE ALERT] " .. who .. " just deposited $1,000,000,000,000 into Bitcoin! 1 TBC is now worth " .. priceStr .. "!")
                end
                if TBMG_SendNotice then
                    TBMG_SendNotice(ply, "BITCOIN SURGE! " .. who .. " deposited $1 TRILLION! (" .. priceStr .. " / TBC)", "255,215,65", 5.5)
                end
            end
        end
    end
    return nextPrice
end

--- Called when a Civilian or Rich Civilian SELLS / cashes out Bitcoin (TBMG Coin)!
---   • Regular civilian sells gently nudge the market down
---   • Trillion-dollar whale sell-offs crash the price back down sharply (floored at $250)
function TBMG_BANK.RecordCivilianBitcoinWithdraw(sellerName, withdrawAmount, isRichWhale)
    local amt = math.max(1, tonumber(withdrawAmount) or 1000)
    local cur = math.max(250, tonumber(TBMG_BANK.CoinPrice) or 1250)
    TBMG_BANK.CoinPrevPrice = cur

    local nextPrice
    if amt >= 1000000000000 then
        -- $1 Trillion Whale Sell-Off! Crashes Bitcoin sharply!
        if cur > 100000 then
            nextPrice = math.Round(cur * math.Rand(0.10, 0.30), 2)
        else
            nextPrice = math.Round(cur * math.Rand(0.35, 0.60), 2)
        end
        TBMG_BANK.CoinTrend = -0.09
    else
        -- Normal civilian crypto sell -> gentle realistic downward nudge
        local pctDrop = math.Clamp(amt / 350000, 0.008, 0.065)
        nextPrice = math.Round(cur * (1 - pctDrop) - math.Rand(8, 45), 2)
        TBMG_BANK.CoinTrend = math.Clamp((TBMG_BANK.CoinTrend or 0) - 0.015, -0.12, 0.14)
    end

    nextPrice = math.Clamp(nextPrice, 250, 1e15)
    TBMG_BANK.CoinPrice = nextPrice

    TBMG_BANK.CoinHistory[#TBMG_BANK.CoinHistory + 1] = nextPrice
    while #TBMG_BANK.CoinHistory > 24 do
        table.remove(TBMG_BANK.CoinHistory, 1)
    end
    SyncCoinPriceGlobals()

    local cvAll = GetConVar("tbmg_all_notifications")
    local cvBtc = GetConVar("tbmg_bitcoin_notifications")
    local showNotifs = ((not cvAll) or cvAll:GetBool()) and ((not cvBtc) or cvBtc:GetBool())

    if showNotifs and amt >= 1000000000000 then
        local who = tostring(sellerName or (isRichWhale and "Rich Civilian" or "A Civilian"))
        local priceStr = TBMG_FormatMoney and TBMG_FormatMoney(math.floor(nextPrice)) or ("$" .. string.Comma(math.floor(nextPrice)))
        for _, ply in ipairs(player.GetAll()) do
            if IsValid(ply) then
                ply:EmitSound("buttons/button10.wav", 75, 92, 0.72, CHAN_AUTO)
                if TBMG_NotifyMoney then
                    TBMG_NotifyMoney(ply, "[TBMG Coin WHALE SELL-OFF] " .. who .. " just cashed out $1,000,000,000,000 from Bitcoin! 1 TBC dropped to " .. priceStr .. "!")
                end
                if TBMG_SendNotice then
                    TBMG_SendNotice(ply, "BITCOIN CRASH! " .. who .. " sold $1 TRILLION! (" .. priceStr .. " / TBC)", "255,95,95", 5.5)
                end
            end
        end
    end
    return nextPrice
end

timer.Create("TBMG_CoinMarketTick", 12.0, 0, function()
    if TBMG_BG and not TBMG_BG.On("market") then return end
    local cur = math.max(250, tonumber(TBMG_BANK.CoinPrice) or 1250)
    TBMG_BANK.CoinPrevPrice = cur

    -- Uncapped realistic crypto walk: gentle floor support ONLY if below $1,200 (never drags moon prices back down!)
    local pull = (cur < 1200) and ((1200 - cur) * 0.00018) or 0
    local trend = (TBMG_BANK.CoinTrend or 0) * 0.68
    if math.random() < 0.14 then
        -- Sudden gold rush or market dip!
        trend = trend + math.Rand(-0.075, 0.088)
    else
        trend = trend + math.Rand(-0.032, 0.035)
    end
    TBMG_BANK.CoinTrend = math.Clamp(trend, -0.10, 0.12)

    local pctMove = math.Clamp(pull + TBMG_BANK.CoinTrend + math.Rand(-0.025, 0.025), -0.14, 0.16)
    local nextPrice = math.Clamp(math.Round(cur * (1 + pctMove), 2), 250, 1e15)
    TBMG_BANK.CoinPrice = nextPrice

    TBMG_BANK.CoinHistory[#TBMG_BANK.CoinHistory + 1] = nextPrice
    while #TBMG_BANK.CoinHistory > 24 do
        table.remove(TBMG_BANK.CoinHistory, 1)
    end
    SyncCoinPriceGlobals()
end)

-- ============================================================================
-- HELPERS, SAFE KEY NORMALIZATION, & MASKED ACCOUNT NUMBERS (ZERO STEAMID!)
-- ============================================================================

local function FmtMoney(n)
    if TBMG_FormatMoney then return TBMG_FormatMoney(n) end
    return "$" .. string.Comma(math.floor(tonumber(n) or 0))
end

local function FmtCoin(c)
    return string.format("%.4f TBC", math.max(0, tonumber(c) or 0))
end

local function NormalizeAccountKey(rawKey, fallbackSid64)
    local s = tostring(rawKey or "")
    if string.StartWith(s, "U_") or string.StartWith(s, "OFFLINE_") then
        return s
    end
    local fb = tostring(fallbackSid64 or "")
    if fb ~= "" and fb ~= "0" and not string.find(fb, "e+", 1, true) then
        if string.StartWith(fb, "U_") or string.StartWith(fb, "OFFLINE_") then
            return fb
        end
        return "U_" .. fb
    end
    if s ~= "" and s ~= "0" and not string.find(s, "e+", 1, true) then
        return "U_" .. s
    end
    return nil
end

local function GetPlayerKey(ply)
    if not IsValid(ply) or not ply:IsPlayer() then return nil, false end
    if ply:IsBot() then
        return "BOT_" .. tostring(ply:EntIndex()) .. "_" .. util.CRC(ply:Nick() or "Bot"), false
    end
    local sid = ply:SteamID64()
    if sid and sid ~= "" and sid ~= "0" then
        return "U_" .. tostring(sid), true
    end
    return "OFFLINE_" .. util.CRC(ply:Nick() or "Player"), false
end

local function MakeMaskedAcct(acctKey)
    local crc = tostring(util.CRC("TBMG_MASK_V2|" .. tostring(acctKey or "0")))
    local tail = string.sub(crc .. "0000", 1, 4)
    return "••••-" .. tail
end

local function ComputeCloudSig(acctKey, scope, bank, paywatch, coin4, pocket, totalDep, ts)
    local payload = string.format("TBMG_CLOUD_V2|%s|%s|%.0f|%.0f|%d|%.0f|%.0f|%d",
        tostring(acctKey), tostring(scope), bank, paywatch, coin4, pocket, totalDep, ts)
    return tostring(util.CRC(payload))
end

local function BuildCloudToken(acctKey, isSteamOnline, acc)
    local scope    = isSteamOnline and "S" or "O"
    local bank     = math.Clamp(math.floor(tonumber(acc.bank) or 0), 0, MAX_BANK_CAP)
    local paywatch = math.Clamp(math.floor(tonumber(acc.paywatch) or 0), 0, MAX_BANK_CAP)
    local coin4    = math.max(0, math.floor((tonumber(acc.coin) or 0) * 10000 + 0.5))
    local pocket   = math.max(0, math.floor(tonumber(acc.pocket) or 0))
    local totalDep = math.max(0, math.floor(tonumber(acc.totalDeposited) or 0))
    local ts       = math.floor(tonumber(acc.lastUpdated) or os.time())
    local sig      = ComputeCloudSig(acctKey, scope, bank, paywatch, coin4, pocket, totalDep, ts)
    return string.format("v2|%s|%.0f|%.0f|%d|%.0f|%.0f|%d|%s", scope, bank, paywatch, coin4, pocket, totalDep, ts, sig)
end

local function SyncAllPlayerNW(ply, acc)
    if not IsValid(ply) or not ply:IsPlayer() or not acc then return end
    local bank = math.Clamp(math.floor(tonumber(acc.bank) or 0), 0, MAX_BANK_CAP)
    local pw   = math.Clamp(math.floor(tonumber(acc.paywatch) or 0), 0, MAX_BANK_CAP)
    local coin = math.max(0, math.Round(tonumber(acc.coin) or 0, 4))

    ply:SetNWInt("TBMG_BankBalance", math.min(bank, INT32_MAX))
    ply:SetNWString("TBMG_BankExact", string.format("%.0f", bank))
    ply:SetNWInt("TBMG_PayWatchBalance", math.min(pw, INT32_MAX))
    ply:SetNWString("TBMG_PayWatchExact", string.format("%.0f", pw))
    ply:SetNWString("TBMG_CoinExact", string.format("%.4f", coin))
end

local function SavePlayerPDataAndCloud(ply, acc, acctKey, isSteamOnline)
    if not IsValid(ply) or not ply:IsPlayer() or ply:IsBot() or not acc then return end
    acctKey = acctKey or select(1, GetPlayerKey(ply))
    if isSteamOnline == nil then isSteamOnline = select(2, GetPlayerKey(ply)) end

    -- Layer 1: GMod SQLite sv.db (keyed automatically by authenticated Steam user!)
    local snap = {
        bank           = math.Clamp(math.floor(tonumber(acc.bank) or 0), 0, MAX_BANK_CAP),
        paywatch       = math.Clamp(math.floor(tonumber(acc.paywatch) or 0), 0, MAX_BANK_CAP),
        coin           = math.max(0, math.Round(tonumber(acc.coin) or 0, 4)),
        pocket         = math.max(0, math.floor(tonumber(acc.pocket) or 0)),
        totalDeposited = math.max(0, math.floor(tonumber(acc.totalDeposited) or 0)),
        lastUpdated    = math.floor(tonumber(acc.lastUpdated) or os.time()),
    }
    local raw = util.TableToJSON(snap, false)
    if raw and raw ~= "" then
        pcall(ply.SetPData, ply, "tbmg_bank_v2", raw)
    end

    -- Layer 3: Private Steam Cloud ConVar (`FCVAR_ARCHIVE`) + local PC backup on the player's own PC!
    if acctKey then
        local token = BuildCloudToken(acctKey, isSteamOnline, acc)
        net.Start("TBMG_BankCloudSync")
            net.WriteString(token)
        net.Send(ply)
    end
end

-- ============================================================================
-- PERSISTENT LEDGER SAVE / LOAD + AUTOMATIC LEGACY CORRUPTION RECOVERY!
-- ============================================================================

function TBMG_BANK.SaveLedger()
    -- Ensure every single key in accounts is safely prefixed ("U_" / "OFFLINE_") so util.JSONToTable NEVER mangles it!
    local cleanAccounts = {}
    for k, rec in pairs(TBMG_BANK.Ledger.accounts or {}) do
        if istable(rec) then
            local normKey = NormalizeAccountKey(k, rec.steamid64)
            if normKey then
                rec.key       = normKey
                rec.acctMask  = rec.acctMask or MakeMaskedAcct(normKey)
                rec.bank      = math.Clamp(math.floor(tonumber(rec.bank) or 0), 0, MAX_BANK_CAP)
                rec.paywatch  = math.Clamp(math.floor(tonumber(rec.paywatch) or 0), 0, MAX_BANK_CAP)
                rec.coin      = math.max(0, math.Round(tonumber(rec.coin) or 0, 4))
                rec.pocket    = math.max(0, math.floor(tonumber(rec.pocket) or 0))
                rec.steamid64 = nil -- Never store raw SteamID fields in exported/shared JSON!
                cleanAccounts[normKey] = rec
            end
        end
    end
    TBMG_BANK.Ledger = { version = 2, accounts = cleanAccounts }

    local payload = util.TableToJSON(TBMG_BANK.Ledger, true)
    if payload and payload ~= "" then
        file.Write(BANK_FILE, payload)
    end
end

function TBMG_BANK.ScheduleSave()
    timer.Create("TBMG_BankDebouncedSave", 0.25, 1, function()
        TBMG_BANK.SaveLedger()
    end)
end

local function MergeAccountRecord(dst, src)
    if not dst then return src end
    local srcTs = tonumber(src.lastUpdated) or 0
    local dstTs = tonumber(dst.lastUpdated) or 0
    -- Prefer non-zero recovered legacy bank if the newer entry was an accidental $0 reset!
    local dstEmptyReset = ((dst.bank or 0) == 0 and (dst.paywatch or 0) == 0 and (dst.coin or 0) == 0 and (dst.totalDeposited or 0) == 0)
    local srcHasFunds   = ((src.bank or 0) > 0 or (src.paywatch or 0) > 0 or (src.coin or 0) > 0)

    if (dstEmptyReset and srcHasFunds) or (srcTs > dstTs and not (src.bank == 0 and (dst.bank or 0) > 0 and (src.totalDeposited or 0) == 0)) then
        dst.bank           = math.max(dst.bank or 0, src.bank or 0)
        dst.paywatch       = math.max(dst.paywatch or 0, src.paywatch or 0)
        dst.coin           = math.max(dst.coin or 0, src.coin or 0)
        dst.totalDeposited = math.max(dst.totalDeposited or 0, src.totalDeposited or 0)
        if src.pocket ~= nil then dst.pocket = src.pocket end
        if istable(src.history) and #src.history > #(dst.history or {}) then
            dst.history = src.history
        end
        dst.lastUpdated = math.max(dstTs, srcTs)
    elseif srcHasFunds and (src.bank or 0) > (dst.bank or 0) and (dst.totalDeposited or 0) == 0 then
        dst.bank           = src.bank
        dst.totalDeposited = math.max(dst.totalDeposited or 0, src.totalDeposited or 0)
    end
    return dst
end

function TBMG_BANK.LoadLedger()
    if not file.Exists(BANK_FILE, "DATA") then return end
    local raw = file.Read(BANK_FILE, "DATA")
    if not raw or raw == "" then return end

    local needsRewrite = false
    local recovered = {}

    -- Rescue any legacy duplicate scientific-notation blocks ("7.6561199...e+16") BEFORE util.JSONToTable collapses them!
    if string.find(raw, "e+", 1, true) then
        needsRewrite = true
        for block in string.gmatch(raw, "%b{}") do
            local sid = string.match(block, '"steamid64"%s*:%s*"(%d+)"')
            local bnk = tonumber(string.match(block, '"bank"%s*:%s*(%d+)'))
            if sid and bnk and bnk > 0 then
                local normKey = "U_" .. sid
                local nm  = string.match(block, '"name"%s*:%s*"([^"]+)"') or "Player"
                local pkt = tonumber(string.match(block, '"pocket"%s*:%s*(%d+)')) or 25000
                local td  = tonumber(string.match(block, '"totalDeposited"%s*:%s*(%d+)')) or bnk
                local ts  = tonumber(string.match(block, '"lastUpdated"%s*:%s*(%d+)')) or os.time()
                local ls  = string.match(block, '"lastSeen"%s*:%s*"([^"]+)"') or os.date("%Y-%m-%d %H:%M")
                local prev = recovered[normKey]
                if not prev or bnk > (prev.bank or 0) then
                    recovered[normKey] = {
                        key            = normKey,
                        acctMask       = MakeMaskedAcct(normKey),
                        name           = nm,
                        bank           = math.Clamp(bnk, 0, MAX_BANK_CAP),
                        paywatch       = 0,
                        coin           = 0,
                        pocket         = pkt,
                        totalDeposited = math.max(td, bnk),
                        lastUpdated    = ts,
                        lastSeen       = ls,
                        history        = {},
                    }
                end
            end
        end
    end

    local parsed = util.JSONToTable(raw)
    local cleanAccounts = {}
    for k, rec in pairs(recovered) do
        cleanAccounts[k] = rec
    end

    if istable(parsed) and istable(parsed.accounts) then
        for k, rec in pairs(parsed.accounts) do
            if istable(rec) then
                local normKey = NormalizeAccountKey(k, rec.steamid64)
                if tostring(k) ~= normKey then needsRewrite = true end
                if normKey then
                    local entry = {
                        key            = normKey,
                        acctMask       = rec.acctMask or MakeMaskedAcct(normKey),
                        name           = tostring(rec.name or "Player"),
                        bank           = math.Clamp(math.floor(tonumber(rec.bank) or 0), 0, MAX_BANK_CAP),
                        paywatch       = math.Clamp(math.floor(tonumber(rec.paywatch) or 0), 0, MAX_BANK_CAP),
                        coin           = math.max(0, math.Round(tonumber(rec.coin) or 0, 4)),
                        pocket         = math.max(0, math.floor(tonumber(rec.pocket) or 25000)),
                        totalDeposited = math.max(0, math.floor(tonumber(rec.totalDeposited) or 0)),
                        lastUpdated    = math.floor(tonumber(rec.lastUpdated) or os.time()),
                        lastSeen       = tostring(rec.lastSeen or os.date("%Y-%m-%d %H:%M")),
                        history        = istable(rec.history) and rec.history or {},
                    }
                    cleanAccounts[normKey] = MergeAccountRecord(cleanAccounts[normKey], entry)
                end
            end
        end
    end

    TBMG_BANK.Ledger = { version = 2, accounts = cleanAccounts }
    if needsRewrite or (parsed and (parsed.version or 1) < 2) then
        TBMG_BANK.SaveLedger()
    end
end

function TBMG_BANK.MergeExternalLedger(rawOrTbl)
    local parsed = istable(rawOrTbl) and rawOrTbl or (isstring(rawOrTbl) and util.JSONToTable(rawOrTbl) or nil)
    if not istable(parsed) then return 0 end
    local srcAccounts = istable(parsed.accounts) and parsed.accounts or parsed
    if not istable(srcAccounts) then return 0 end

    TBMG_BANK.Ledger.accounts = TBMG_BANK.Ledger.accounts or {}
    local merged = 0

    for rawKey, rec in pairs(srcAccounts) do
        if istable(rec) and (tonumber(rec.bank) ~= nil or tonumber(rec.paywatch) ~= nil or tonumber(rec.coin) ~= nil) then
            local normKey = NormalizeAccountKey(rawKey, rec.steamid64)
            if normKey then
                local existing   = TBMG_BANK.Ledger.accounts[normKey]
                local incomingTs = tonumber(rec.lastUpdated) or 0
                local existingTs = existing and (tonumber(existing.lastUpdated) or 0) or -1
                if (not existing) or incomingTs >= existingTs then
                    TBMG_BANK.Ledger.accounts[normKey] = {
                        key            = normKey,
                        acctMask       = rec.acctMask or MakeMaskedAcct(normKey),
                        name           = tostring(rec.name or "Unknown"),
                        bank           = math.Clamp(math.floor(tonumber(rec.bank) or 0), 0, MAX_BANK_CAP),
                        paywatch       = math.Clamp(math.floor(tonumber(rec.paywatch) or 0), 0, MAX_BANK_CAP),
                        coin           = math.max(0, math.Round(tonumber(rec.coin) or 0, 4)),
                        pocket         = math.max(0, math.floor(tonumber(rec.pocket) or 0)),
                        totalDeposited = math.max(0, math.floor(tonumber(rec.totalDeposited) or 0)),
                        lastUpdated    = incomingTs > 0 and incomingTs or os.time(),
                        lastSeen       = tostring(rec.lastSeen or os.date("%Y-%m-%d %H:%M")),
                        history        = istable(rec.history) and rec.history or {},
                    }
                    merged = merged + 1
                end
            end
        end
    end

    if merged > 0 then
        TBMG_BANK.SaveLedger()
        for _, ply in ipairs(player.GetAll()) do
            if IsValid(ply) then
                TBMG_BANK.SyncPlayerFromLedger(ply, false)
            end
        end
    end
    return merged
end

-- ============================================================================
-- ACCOUNT ACCESSORS, HISTORY, & DIRECT PAYMENT API
-- ============================================================================

function TBMG_BANK.GetOrCreateAccount(ply)
    local acctKey, isSteam = GetPlayerKey(ply)
    if not acctKey then return nil, nil, false end
    TBMG_BANK.Ledger.accounts = TBMG_BANK.Ledger.accounts or {}
    local acc = TBMG_BANK.Ledger.accounts[acctKey]
    if not acc then
        acc = {
            key            = acctKey,
            acctMask       = MakeMaskedAcct(acctKey),
            name           = ply:Nick() or "Player",
            bank           = 0,
            paywatch       = 0,
            coin           = 0,
            pocket         = ply.MCPD_Cash or ply:GetNWInt("MCPD_Cash", 25000),
            totalDeposited = 0,
            lastUpdated    = 0, -- 0 marks fresh uninitialized account so Steam Cloud / PData can restore cleanly!
            lastSeen       = os.date("%Y-%m-%d %H:%M"),
            history        = {},
        }
        TBMG_BANK.Ledger.accounts[acctKey] = acc
    else
        acc.key      = acctKey
        acc.acctMask = acc.acctMask or MakeMaskedAcct(acctKey)
        acc.paywatch = math.max(0, math.floor(tonumber(acc.paywatch) or 0))
        acc.coin     = math.max(0, math.Round(tonumber(acc.coin) or 0, 4))
        acc.name     = ply:Nick() or acc.name
        acc.lastSeen = os.date("%Y-%m-%d %H:%M")
    end
    return acc, acctKey, isSteam
end

function TBMG_BANK.GetBankBalance(ply)
    if not IsValid(ply) or not ply:IsPlayer() then return 0 end
    local acc = TBMG_BANK.GetOrCreateAccount(ply)
    return acc and math.max(0, math.floor(tonumber(acc.bank) or 0)) or 0
end

function TBMG_BANK.GetPayWatchBalance(ply)
    if not IsValid(ply) or not ply:IsPlayer() then return 0 end
    local acc = TBMG_BANK.GetOrCreateAccount(ply)
    return acc and math.max(0, math.floor(tonumber(acc.paywatch) or 0)) or 0
end

function TBMG_BANK.GetCoinBalance(ply)
    if not IsValid(ply) or not ply:IsPlayer() then return 0 end
    local acc = TBMG_BANK.GetOrCreateAccount(ply)
    return acc and math.max(0, math.Round(tonumber(acc.coin) or 0, 4)) or 0
end

function TBMG_BANK.PushHistory(acc, txType, amountStrOrNum)
    acc.history = istable(acc.history) and acc.history or {}
    local amtNum = tonumber(amountStrOrNum)
    table.insert(acc.history, 1, {
        time    = os.date("%m/%d %H:%M"),
        kind    = tostring(txType or "BANK"),
        amount  = amtNum or 0,
        note    = (amtNum == nil) and tostring(amountStrOrNum or "") or "",
        balance = math.floor(tonumber(acc.bank) or 0),
    })
    while #acc.history > 18 do
        table.remove(acc.history)
    end
end

local function CommitPlayerAccount(ply, acc, acctKey, isSteam, immediateDisk)
    if not IsValid(ply) or not acc then return end
    acc.lastUpdated = os.time()
    acc.lastSeen    = os.date("%Y-%m-%d %H:%M")
    SyncAllPlayerNW(ply, acc)
    SavePlayerPDataAndCloud(ply, acc, acctKey, isSteam)
    if immediateDisk then
        TBMG_BANK.SaveLedger()
    else
        TBMG_BANK.ScheduleSave()
    end
end

function TBMG_BANK.RecordPocketCash(ply, pocketAmt)
    if not IsValid(ply) or not ply:IsPlayer() then return end
    local acc, acctKey, isSteam = TBMG_BANK.GetOrCreateAccount(ply)
    if not acc then return end
    acc.pocket = math.max(0, math.floor(tonumber(pocketAmt) or 0))
    CommitPlayerAccount(ply, acc, acctKey, isSteam, false)
end

function TBMG_BANK.CreditDirectDeposit(ply, amount, note)
    if not IsValid(ply) or not ply:IsPlayer() then return 0, 0 end
    local amt = math.max(0, math.floor(tonumber(amount) or 0))
    if amt <= 0 then return 0, TBMG_BANK.GetBankBalance(ply) end
    local acc, acctKey, isSteam = TBMG_BANK.GetOrCreateAccount(ply)
    if not acc then return 0, 0 end

    local oldBank  = math.floor(tonumber(acc.bank) or 0)
    local newBank  = math.Clamp(oldBank + amt, 0, MAX_BANK_CAP)
    local credited = newBank - oldBank
    if credited <= 0 then return 0, oldBank end

    acc.bank           = newBank
    acc.totalDeposited = (acc.totalDeposited or 0) + credited
    TBMG_BANK.PushHistory(acc, note or "TBMG-TRANSFER IN", credited)
    CommitPlayerAccount(ply, acc, acctKey, isSteam, true)
    return credited, newBank
end

function TBMG_BANK.CreditPayWatch(ply, amount, note)
    if not IsValid(ply) or not ply:IsPlayer() then return 0, 0 end
    local amt = math.max(0, math.floor(tonumber(amount) or 0))
    if amt <= 0 then return 0, TBMG_BANK.GetPayWatchBalance(ply) end
    local acc, acctKey, isSteam = TBMG_BANK.GetOrCreateAccount(ply)
    if not acc then return 0, 0 end

    local oldPW    = math.floor(tonumber(acc.paywatch) or 0)
    local newPW    = math.Clamp(oldPW + amt, 0, MAX_BANK_CAP)
    local credited = newPW - oldPW
    if credited <= 0 then return 0, oldPW end

    acc.paywatch = newPW
    TBMG_BANK.PushHistory(acc, note or "PAYWATCH IN", credited)
    CommitPlayerAccount(ply, acc, acctKey, isSteam, true)
    return credited, newPW
end

--- Charges a player's Bank of TBMG account via instant TBMG-Transfer (used by MCPD Cops & Player e-Transfers!)
function TBMG_BANK.ChargeTBMGTransfer(ply, amount, reasonNote)
    if not IsValid(ply) or not ply:IsPlayer() then return false, 0 end
    local cost = math.max(0, math.floor(tonumber(amount) or 0))
    local acc, acctKey, isSteam = TBMG_BANK.GetOrCreateAccount(ply)
    if not acc then return false, 0 end

    local curBank = math.floor(tonumber(acc.bank) or 0)
    if cost <= 0 then return true, curBank end
    if curBank < cost then return false, curBank end

    local newBank = math.max(0, curBank - cost)
    acc.bank = newBank
    TBMG_BANK.PushHistory(acc, reasonNote or "TBMG-TRANSFER", -cost)
    CommitPlayerAccount(ply, acc, acctKey, isSteam, true)
    ply:EmitSound("buttons/button14.wav", 74, 118, 0.85, CHAN_ITEM)
    return true, newBank
end

function TBMG_BANK.ChargePayWatch(ply, amount, reasonNote)
    if not IsValid(ply) or not ply:IsPlayer() then return false, 0 end
    local cost = math.max(0, math.floor(tonumber(amount) or 0))
    local acc, acctKey, isSteam = TBMG_BANK.GetOrCreateAccount(ply)
    if not acc then return false, 0 end

    local curPW = math.floor(tonumber(acc.paywatch) or 0)
    if cost <= 0 then return true, curPW end
    if curPW < cost then return false, curPW end

    local newPW = math.max(0, curPW - cost)
    acc.paywatch = newPW
    TBMG_BANK.PushHistory(acc, reasonNote or "PAYWATCH", -cost)
    CommitPlayerAccount(ply, acc, acctKey, isSteam, true)
    ply:EmitSound("buttons/button14.wav", 74, 124, 0.85, CHAN_ITEM)
    return true, newPW
end

-- ============================================================================
-- RESTORE PLAYER FROM SERVER LEDGER + SQLITE PDATA + STEAM CLOUD SYNC!
-- ============================================================================

local function ApplyPocketToPlayer(ply, pocketAmt)
    local cap = TBMG_GetMaxPocketCash and TBMG_GetMaxPocketCash() or 999999
    local pAmt = math.Clamp(math.floor(tonumber(pocketAmt) or 0), 0, cap)
    ply.MCPD_Cash = pAmt
    ply:SetNWInt("MCPD_Cash", math.min(pAmt, INT32_MAX))
    ply:SetNWString("MCPD_CashExact", string.format("%.0f", pAmt))
end

function TBMG_BANK.SyncPlayerFromLedger(ply, restorePocket)
    if not IsValid(ply) or not ply:IsPlayer() then return false end
    local acctKey, isSteam = GetPlayerKey(ply)
    if not acctKey then return false end

    local acc = TBMG_BANK.Ledger.accounts and TBMG_BANK.Ledger.accounts[acctKey]

    -- Cross-check Layer 1: GMod SQLite sv.db PData (survives even if data/tbmg_atm_accounts.json was deleted!)
    local pdataRaw = nil
    local okPD, resPD = pcall(ply.GetPData, ply, "tbmg_bank_v2", "")
    if okPD and isstring(resPD) and resPD ~= "" then
        pdataRaw = util.JSONToTable(resPD)
    end

    if istable(pdataRaw) then
        local pdTs = tonumber(pdataRaw.lastUpdated) or 0
        local accTs = acc and (tonumber(acc.lastUpdated) or 0) or -1
        local accEmpty = (not acc) or ((acc.bank or 0) == 0 and (acc.paywatch or 0) == 0 and (acc.coin or 0) == 0 and accTs <= 0)
        if accEmpty or pdTs > accTs then
            acc = acc or {
                key      = acctKey,
                acctMask = MakeMaskedAcct(acctKey),
                name     = ply:Nick() or "Player",
                history  = {},
            }
            acc.bank           = math.Clamp(math.floor(tonumber(pdataRaw.bank) or 0), 0, MAX_BANK_CAP)
            acc.paywatch       = math.Clamp(math.floor(tonumber(pdataRaw.paywatch) or 0), 0, MAX_BANK_CAP)
            acc.coin           = math.max(0, math.Round(tonumber(pdataRaw.coin) or 0, 4))
            acc.pocket         = math.max(0, math.floor(tonumber(pdataRaw.pocket) or 25000))
            acc.totalDeposited = math.max(0, math.floor(tonumber(pdataRaw.totalDeposited) or 0))
            acc.lastUpdated    = pdTs > 0 and pdTs or os.time()
            acc.lastSeen       = os.date("%Y-%m-%d %H:%M")
            TBMG_BANK.Ledger.accounts = TBMG_BANK.Ledger.accounts or {}
            TBMG_BANK.Ledger.accounts[acctKey] = acc
            TBMG_BANK.ScheduleSave()
        end
    end

    if not acc then
        ply:SetNWInt("TBMG_BankBalance", 0)
        ply:SetNWString("TBMG_BankExact", "0")
        ply:SetNWInt("TBMG_PayWatchBalance", 0)
        ply:SetNWString("TBMG_PayWatchExact", "0")
        ply:SetNWString("TBMG_CoinExact", "0.0000")
        return false
    end

    acc.name     = ply:Nick() or acc.name
    acc.acctMask = acc.acctMask or MakeMaskedAcct(acctKey)
    acc.lastSeen = os.date("%Y-%m-%d %H:%M")
    SyncAllPlayerNW(ply, acc)

    if restorePocket and tonumber(acc.pocket) ~= nil then
        ApplyPocketToPlayer(ply, acc.pocket)
    end

    -- Push current authoritative balances to the player's Steam Cloud ConVar + local PC cookie!
    SavePlayerPDataAndCloud(ply, acc, acctKey, isSteam)
    return true
end

-- Client reports its Steam Cloud (`FCVAR_ARCHIVE` ConVar) / local PC backup right after joining!
net.Receive("TBMG_BankCloudRestore", function(_, ply)
    if not IsValid(ply) or not ply:IsPlayer() then return end
    if ply.TBMG_CloudChecked then return end
    ply.TBMG_CloudChecked = true

    local token = net.ReadString() or ""
    if token == "" or #token > 220 then return end

    local parts = string.Explode("|", token, false)
    if #parts ~= 9 or parts[1] ~= "v2" then return end

    local scope    = parts[2]
    local bank     = tonumber(parts[3])
    local paywatch = tonumber(parts[4])
    local coin4    = tonumber(parts[5])
    local pocket   = tonumber(parts[6])
    local totalDep = tonumber(parts[7])
    local ts       = tonumber(parts[8])
    local sig      = parts[9]
    if not bank or not paywatch or not coin4 or not pocket or not totalDep or not ts then return end

    local acctKey, isSteam = GetPlayerKey(ply)
    if not acctKey then return end

    -- Verify Steam-linked integrity signature (online SteamID64 or offline CRC)
    local expectedSig = ComputeCloudSig(acctKey, scope, bank, paywatch, coin4, pocket, totalDep, ts)
    if sig ~= expectedSig then return end

    local acc = TBMG_BANK.Ledger.accounts and TBMG_BANK.Ledger.accounts[acctKey]
    local serverEmpty = (not acc) or ((acc.lastUpdated or 0) == 0 and (acc.bank or 0) == 0 and (acc.paywatch or 0) == 0 and (acc.coin or 0) == 0)
    local isOwnerOrSP = game.SinglePlayer() or (TBMG_IsServerOwner and TBMG_IsServerOwner(ply))
    local serverTs    = acc and (tonumber(acc.lastUpdated) or 0) or 0

    -- Restore from Steam Cloud / Local PC if server has no record for this player yet (e.g. new PC / fresh server)
    -- OR if Singleplayer/Owner has a newer Steam Cloud snapshot!
    if serverEmpty or (isOwnerOrSP and ts > serverTs) then
        acc = acc or {
            key      = acctKey,
            acctMask = MakeMaskedAcct(acctKey),
            name     = ply:Nick() or "Player",
            history  = {},
        }
        acc.bank           = math.Clamp(math.floor(bank), 0, MAX_BANK_CAP)
        acc.paywatch       = math.Clamp(math.floor(paywatch), 0, MAX_BANK_CAP)
        acc.coin           = math.max(0, math.Round(coin4 / 10000, 4))
        acc.pocket         = math.max(0, math.floor(pocket))
        acc.totalDeposited = math.max(0, math.floor(totalDep))
        acc.lastUpdated    = math.floor(ts)
        acc.lastSeen       = os.date("%Y-%m-%d %H:%M")

        TBMG_BANK.Ledger.accounts = TBMG_BANK.Ledger.accounts or {}
        TBMG_BANK.Ledger.accounts[acctKey] = acc
        SyncAllPlayerNW(ply, acc)
        ApplyPocketToPlayer(ply, acc.pocket)
        TBMG_BANK.SaveLedger()
        SavePlayerPDataAndCloud(ply, acc, acctKey, isSteam)
    elseif acc then
        -- Server is newer -> refresh client's Steam Cloud token!
        SavePlayerPDataAndCloud(ply, acc, acctKey, isSteam)
    end
end)

-- ============================================================================
-- SEND ATM MENU (ZERO STEAMIDS TRANSMITTED!)
-- ============================================================================

function TBMG_BANK.SendATMMenu(ply, atmEnt)
    if not IsValid(ply) or not ply:IsPlayer() then return end
    local acc, acctKey, isSteam = TBMG_BANK.GetOrCreateAccount(ply)
    if not acc then return end

    local pocket = ply.MCPD_Cash
    if pocket == nil then pocket = TBMG_GetPlayerPocketExact and TBMG_GetPlayerPocketExact(ply) or 25000 end
    local limitEnabled = (TBMG_IsPocketLimitEnabled == nil) or TBMG_IsPocketLimitEnabled()
    local maxPocket    = TBMG_GetMaxPocketCash and TBMG_GetMaxPocketCash() or 999999
    local coinPrice    = TBMG_BANK.CoinPrice or 1250
    local coinPrev     = TBMG_BANK.CoinPrevPrice or coinPrice

    -- Top account holders (Names & balances ONLY — NEVER sends SteamIDs!)
    local depositors = {}
    for _, a in pairs(TBMG_BANK.Ledger.accounts or {}) do
        if istable(a) then
            local netWorth = (a.bank or 0) + (a.paywatch or 0) + math.floor((a.coin or 0) * coinPrice)
            if netWorth > 0 or (a.totalDeposited or 0) > 0 then
                depositors[#depositors + 1] = {
                    name           = tostring(a.name or "Account Holder"),
                    bank           = math.floor(tonumber(a.bank) or 0),
                    paywatch       = math.floor(tonumber(a.paywatch) or 0),
                    coin           = math.Round(tonumber(a.coin) or 0, 4),
                    totalDeposited = math.floor(tonumber(a.totalDeposited) or 0),
                    lastSeen       = tostring(a.lastSeen or ""),
                    netWorth       = netWorth,
                }
            end
        end
    end
    table.sort(depositors, function(a, b) return a.netWorth > b.netWorth end)

    local peers = {}
    for _, other in ipairs(player.GetAll()) do
        if IsValid(other) and other ~= ply then
            peers[#peers + 1] = { entIdx = other:EntIndex(), name = other:Nick() }
        end
    end
    table.sort(peers, function(a, b) return string.lower(a.name) < string.lower(b.name) end)

    local hist      = istable(acc.history) and acc.history or {}
    local histCount = math.min(#hist, 16)
    local depCount  = math.min(#depositors, 20)
    local peerCount = math.min(#peers, 64)
    local cHist     = TBMG_BANK.CoinHistory or { coinPrice }
    local cHistCnt  = math.min(#cHist, 24)

    net.Start("TBMG_OpenATM")
        net.WriteEntity(IsValid(atmEnt) and atmEnt or NULL)
        net.WriteString(tostring(acc.acctMask or MakeMaskedAcct(acctKey)))
        net.WriteBool(isSteam == true)
        net.WriteBool(limitEnabled)
        net.WriteDouble(math.floor(tonumber(pocket) or 0))
        net.WriteDouble(math.floor(tonumber(maxPocket) or 999999))
        net.WriteDouble(math.floor(tonumber(acc.bank) or 0))
        net.WriteDouble(math.floor(tonumber(acc.paywatch) or 0))
        net.WriteDouble(math.Round(tonumber(acc.coin) or 0, 4))
        net.WriteDouble(coinPrice)
        net.WriteDouble(coinPrev)
        net.WriteDouble(math.floor(tonumber(acc.totalDeposited) or 0))

        net.WriteUInt(cHistCnt, 8)
        for i = 1, cHistCnt do
            net.WriteDouble(tonumber(cHist[i]) or coinPrice)
        end

        net.WriteUInt(histCount, 8)
        for i = 1, histCount do
            local h = hist[i]
            net.WriteString(tostring(h.time or ""))
            net.WriteString(tostring(h.kind or h.type or "BANK"))
            net.WriteDouble(tonumber(h.amount or h.amt) or 0)
            net.WriteString(tostring(h.note or ""))
            net.WriteDouble(math.floor(tonumber(h.balance or h.bal) or 0))
        end

        net.WriteUInt(depCount, 8)
        for i = 1, depCount do
            local d = depositors[i]
            net.WriteString(d.name)
            net.WriteDouble(d.bank)
            net.WriteDouble(d.paywatch)
            net.WriteDouble(d.coin)
            net.WriteString(d.lastSeen)
        end

        net.WriteUInt(peerCount, 8)
        for i = 1, peerCount do
            net.WriteUInt(peers[i].entIdx, 16)
            net.WriteString(peers[i].name)
        end
    net.Send(ply)
end

-- ============================================================================
-- LIFECYCLE HOOKS (LOAD, RESTORE ON JOIN, SAVE ON DISCONNECT / SHUTDOWN!)
-- ============================================================================

TBMG_BANK.LoadLedger()
hook.Add("InitPostEntity", "TBMG_BankLoadOnInit", function()
    TBMG_BANK.LoadLedger()
end)

hook.Add("PlayerDisconnected", "TBMG_BankSaveOnLeave", function(ply)
    if IsValid(ply) then
        local acc, acctKey, isSteam = TBMG_BANK.GetOrCreateAccount(ply)
        if acc then
            if ply.MCPD_Cash ~= nil then
                acc.pocket = math.max(0, math.floor(tonumber(ply.MCPD_Cash) or 0))
            end
            acc.lastUpdated = os.time()
            acc.lastSeen    = os.date("%Y-%m-%d %H:%M")
            SavePlayerPDataAndCloud(ply, acc, acctKey, isSteam)
        end
        TBMG_BANK.SaveLedger()
    end
end)

hook.Add("ShutDown", "TBMG_BankSaveOnShutdown", function()
    for _, ply in ipairs(player.GetAll()) do
        if IsValid(ply) then
            local acc, acctKey, isSteam = TBMG_BANK.GetOrCreateAccount(ply)
            if acc and ply.MCPD_Cash ~= nil then
                acc.pocket = math.max(0, math.floor(tonumber(ply.MCPD_Cash) or 0))
                SavePlayerPDataAndCloud(ply, acc, acctKey, isSteam)
            end
        end
    end
    TBMG_BANK.SaveLedger()
end)

-- ============================================================================
-- ATM ACTION HANDLER (BANK OF TBMG / TBMG-TRANSFER / PAYWATCH / TBMG COIN)
-- ============================================================================

local function AdjustPocket(ply, delta)
    if MCPD_POLICE and MCPD_POLICE.AddPlayerCash then
        MCPD_POLICE.AddPlayerCash(ply, delta)
    else
        local cap = TBMG_GetMaxPocketCash and TBMG_GetMaxPocketCash() or 999999
        local cur = ply.MCPD_Cash or ply:GetNWInt("MCPD_Cash", 25000)
        ply.MCPD_Cash = math.Clamp(cur + delta, 0, cap)
        ply:SetNWInt("MCPD_Cash", math.min(ply.MCPD_Cash, INT32_MAX))
        ply:SetNWString("MCPD_CashExact", string.format("%.0f", ply.MCPD_Cash))
    end
end

function TBMG_BANK.TransferBetweenPlayers(sender, target, rawAmount, atmEnt)
    if not IsValid(sender) or not sender:IsPlayer() then return false end
    if not IsValid(target) or not target:IsPlayer() or target == sender then
        sender:EmitSound("buttons/button10.wav", 70, 95, 0.7)
        if TBMG_NotifyMoney then TBMG_NotifyMoney(sender, "[TBMG-Transfer] Could not find that recipient player!") end
        return false
    end

    local reqAmt = math.max(0, math.floor(tonumber(rawAmount) or 0))
    if reqAmt <= 0 then
        sender:EmitSound("buttons/button10.wav", 70, 95, 0.7)
        if TBMG_NotifyMoney then TBMG_NotifyMoney(sender, "[TBMG-Transfer] Transfer amount must be greater than $0!") end
        return false
    end

    local sAcc, sKey, sSteam = TBMG_BANK.GetOrCreateAccount(sender)
    local tAcc, tKey, tSteam = TBMG_BANK.GetOrCreateAccount(target)
    if not sAcc or not tAcc then return false end

    local sBank   = math.max(0, math.floor(tonumber(sAcc.bank) or 0))
    local sPocket = sender.MCPD_Cash
    if sPocket == nil then sPocket = TBMG_GetPlayerPocketExact and TBMG_GetPlayerPocketExact(sender) or 0 end
    sPocket = math.max(0, math.floor(tonumber(sPocket) or 0))

    local availTotal = sBank + sPocket
    if availTotal <= 0 then
        sender:EmitSound("buttons/button10.wav", 70, 95, 0.7)
        if TBMG_NotifyMoney then TBMG_NotifyMoney(sender, "[TBMG-Transfer] You don't have enough funds in your Bank of TBMG or Pocket Cash!") end
        return false
    end

    local tBank = math.max(0, math.floor(tonumber(tAcc.bank) or 0))
    local tRoom = math.max(0, MAX_BANK_CAP - tBank)
    if tRoom <= 0 then
        sender:EmitSound("buttons/button10.wav", 70, 95, 0.7)
        if TBMG_NotifyMoney then TBMG_NotifyMoney(sender, "[TBMG-Transfer] " .. target:Nick() .. "'s Bank of TBMG account is already at maximum capacity!") end
        return false
    end

    local sendAmt = math.min(reqAmt, availTotal, tRoom)
    if sendAmt <= 0 then
        sender:EmitSound("buttons/button10.wav", 70, 95, 0.7)
        return false
    end

    -- Draw from Bank of TBMG first, seamlessly topping up any remainder from Pocket Cash!
    local fromBank   = math.min(sendAmt, sBank)
    local fromPocket = sendAmt - fromBank

    if fromBank > 0 then
        sAcc.bank = math.max(0, sBank - fromBank)
    end
    if fromPocket > 0 then
        AdjustPocket(sender, -fromPocket)
        sAcc.pocket = math.max(0, math.floor(tonumber(sender.MCPD_Cash) or 0))
    end

    tAcc.bank           = math.Clamp(tBank + sendAmt, 0, MAX_BANK_CAP)
    tAcc.totalDeposited = (tonumber(tAcc.totalDeposited) or 0) + sendAmt

    TBMG_BANK.PushHistory(sAcc, "TBMG-TRANSFER -> " .. target:Nick(), -sendAmt)
    TBMG_BANK.PushHistory(tAcc, "TBMG-TRANSFER <- " .. sender:Nick(), sendAmt)

    CommitPlayerAccount(sender, sAcc, sKey, sSteam, false)
    CommitPlayerAccount(target, tAcc, tKey, tSteam, true)

    if IsValid(atmEnt) then
        atmEnt:EmitSound("buttons/button14.wav", 78, 122, 0.85)
    else
        sender:EmitSound("buttons/button14.wav", 74, 122, 0.85, CHAN_ITEM)
    end
    target:EmitSound("buttons/button14.wav", 74, 118, 0.85, CHAN_ITEM)

    local senderMsg = "[TBMG-Transfer] Sent " .. FmtMoney(sendAmt) .. " to " .. target:Nick() .. "! (Bank: " .. FmtMoney(sAcc.bank) .. " | Pocket: " .. FmtMoney(sender.MCPD_Cash or 0) .. ")"
    local targetMsg = "[TBMG-Transfer] " .. sender:Nick() .. " e-Transferred " .. FmtMoney(sendAmt) .. " into your Bank of TBMG account! (Bank: " .. FmtMoney(tAcc.bank) .. ")"
    if TBMG_NotifyMoney then
        TBMG_NotifyMoney(sender, senderMsg)
        TBMG_NotifyMoney(target, targetMsg)
    else
        sender:ChatPrint(senderMsg)
        target:ChatPrint(targetMsg)
    end
    return true, sendAmt
end

local function FindTransferTarget(sender, nameQuery)
    local q = string.lower(string.Trim(tostring(nameQuery or "")))
    if q == "" then return nil end
    local partial = nil
    for _, p in ipairs(player.GetAll()) do
        if IsValid(p) and p ~= sender then
            local low = string.lower(p:Nick() or "")
            if low == q then return p end
            if not partial and string.find(low, q, 1, true) then
                partial = p
            end
        end
    end
    return partial
end

concommand.Add("tbmg_transfer", function(ply, cmd, args)
    if not IsValid(ply) or not ply:IsPlayer() then return end
    if #args < 2 then
        ply:ChatPrint("[TBMG-Transfer] Usage: tbmg_transfer <player_name> <amount>  (or chat: !transfer <player> <amount>)")
        return
    end
    local rawAmt = string.gsub(tostring(args[#args] or ""), "[^%d%.]", "")
    local amt = math.floor(tonumber(rawAmt) or 0)
    local nameParts = {}
    for i = 1, #args - 1 do nameParts[i] = args[i] end
    local target = FindTransferTarget(ply, table.concat(nameParts, " "))
    if not IsValid(target) then
        ply:ChatPrint("[TBMG-Transfer] No online player found matching '" .. table.concat(nameParts, " ") .. "'.")
        return
    end
    TBMG_BANK.TransferBetweenPlayers(ply, target, amt, nil)
end)

hook.Add("PlayerSay", "TBMG_TransferChatCommand", function(ply, text)
    if not IsValid(ply) or not text then return end
    local trimmed = string.Trim(text)
    local low = string.lower(trimmed)
    if string.StartWith(low, "!transfer ") or string.StartWith(low, "/transfer ") or string.StartWith(low, "!tbmg_transfer ") then
        local rest = string.Trim(string.sub(trimmed, (string.find(trimmed, " ", 1, true) or #trimmed) + 1))
        local tokens = string.Explode(" ", rest)
        if #tokens < 2 then
            ply:ChatPrint("[TBMG-Transfer] Usage: !transfer <player_name> <amount>")
            return ""
        end
        local rawAmt = string.gsub(tostring(tokens[#tokens] or ""), "[^%d%.]", "")
        local amt = math.floor(tonumber(rawAmt) or 0)
        local nameParts = {}
        for i = 1, #tokens - 1 do nameParts[i] = tokens[i] end
        local target = FindTransferTarget(ply, table.concat(nameParts, " "))
        if not IsValid(target) then
            ply:ChatPrint("[TBMG-Transfer] No online player found matching '" .. table.concat(nameParts, " ") .. "'.")
            return ""
        end
        TBMG_BANK.TransferBetweenPlayers(ply, target, amt, nil)
        return ""
    end
end)

net.Receive("TBMG_ATM_Action", function(_, ply)
    if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return end
    local atmEnt    = net.ReadEntity()
    local action    = net.ReadString()
    local rawAmount = tonumber(net.ReadDouble()) or 0
    if rawAmount ~= rawAmount or rawAmount == math.huge or rawAmount == -math.huge then return end
    local amount    = math.max(0, math.floor(rawAmount))
    local targetIdx = net.ReadUInt(16)

    if not IsValid(atmEnt) or atmEnt:GetClass() ~= "ent_tbmg_atm" then return end
    if atmEnt:GetPos():DistToSqr(ply:GetPos()) > (280 * 280) then return end

    local acc, acctKey, isSteam = TBMG_BANK.GetOrCreateAccount(ply)
    if not acc then return end

    local pocket = ply.MCPD_Cash
    if pocket == nil then pocket = TBMG_GetPlayerPocketExact and TBMG_GetPlayerPocketExact(ply) or 25000 end
    local limitEnabled = (TBMG_IsPocketLimitEnabled == nil) or TBMG_IsPocketLimitEnabled()
    local maxPocket    = TBMG_GetMaxPocketCash and TBMG_GetMaxPocketCash() or 999999
    local coinPrice    = math.max(1, TBMG_BANK.CoinPrice or 1250)

    -- 1. BANK OF TBMG — DEPOSIT & WITHDRAW
    if action == "deposit" then
        local dep = math.min(math.Clamp(amount, 0, pocket), math.max(0, MAX_BANK_CAP - (acc.bank or 0)))
        if dep <= 0 then
            ply:EmitSound("buttons/button10.wav", 70, 95, 0.7)
            return
        end
        AdjustPocket(ply, -dep)
        acc.bank           = (acc.bank or 0) + dep
        acc.totalDeposited = (acc.totalDeposited or 0) + dep
        acc.pocket         = ply.MCPD_Cash or 0
        TBMG_BANK.PushHistory(acc, "BANK OF TBMG DEPOSIT", dep)
        CommitPlayerAccount(ply, acc, acctKey, isSteam, true)

        atmEnt:EmitSound("buttons/button14.wav", 76, 110, 0.85)
        if TBMG_NotifyMoney then
            TBMG_NotifyMoney(ply, "[Bank of TBMG] Deposited " .. FmtMoney(dep) .. " into your Bank of TBMG account! (Balance: " .. FmtMoney(acc.bank) .. ")")
        end

    elseif action == "withdraw" then
        local roomPocket = math.max(0, maxPocket - pocket)
        local wd = math.min(amount, acc.bank or 0, roomPocket)
        if wd <= 0 then
            ply:EmitSound("buttons/button10.wav", 70, 95, 0.7)
            if limitEnabled and roomPocket <= 0 and TBMG_NotifyMoney then
                TBMG_NotifyMoney(ply, "[Bank of TBMG] Your physical pocket wallet is already full (" .. FmtMoney(maxPocket) .. " max)!")
            end
            return
        end
        acc.bank = math.max(0, (acc.bank or 0) - wd)
        AdjustPocket(ply, wd)
        acc.pocket = ply.MCPD_Cash or 0
        TBMG_BANK.PushHistory(acc, "BANK OF TBMG WITHDRAW", -wd)
        CommitPlayerAccount(ply, acc, acctKey, isSteam, true)

        atmEnt:EmitSound("items/ammo_pickup.wav", 76, 118, 0.85)
        if TBMG_NotifyMoney then
            TBMG_NotifyMoney(ply, "[Bank of TBMG] Withdrew " .. FmtMoney(wd) .. " cash! (Bank: " .. FmtMoney(acc.bank) .. " | Pocket: " .. FmtMoney(acc.pocket) .. ")")
        end

    -- 2. TBMG-TRANSFER — INSTANT PLAYER-TO-PLAYER e-TRANSFER (Draws from Bank, with automatic Pocket fallback!)
    elseif action == "transfer_player" then
        local target = Entity(targetIdx)
        if not IsValid(target) or not target:IsPlayer() or target == ply then
            ply:EmitSound("buttons/button10.wav", 70, 95, 0.7)
            if TBMG_NotifyMoney then TBMG_NotifyMoney(ply, "[TBMG-Transfer] Please select a valid online player first!") end
            return
        end
        if amount <= 0 then
            ply:EmitSound("buttons/button10.wav", 70, 95, 0.7)
            if TBMG_NotifyMoney then TBMG_NotifyMoney(ply, "[TBMG-Transfer] Enter a valid dollar amount greater than $0!") end
            return
        end
        TBMG_BANK.TransferBetweenPlayers(ply, target, amount, atmEnt)

    -- 3. TBMG PAYWATCH (PAYPAL) — TOP UP, CASH OUT, & SEND PAYMENT
    elseif action == "paywatch_topup_bank" then
        local move = math.min(amount, acc.bank or 0, math.max(0, MAX_BANK_CAP - (acc.paywatch or 0)))
        if move <= 0 then
            ply:EmitSound("buttons/button10.wav", 70, 95, 0.7)
            return
        end
        acc.bank     = math.max(0, (acc.bank or 0) - move)
        acc.paywatch = (acc.paywatch or 0) + move
        TBMG_BANK.PushHistory(acc, "PAYWATCH TOP-UP (BANK)", move)
        CommitPlayerAccount(ply, acc, acctKey, isSteam, true)
        atmEnt:EmitSound("buttons/button14.wav", 76, 120, 0.85)
        if TBMG_NotifyMoney then
            TBMG_NotifyMoney(ply, "[TBMG PayWatch] Loaded " .. FmtMoney(move) .. " from Bank of TBMG! (PayWatch: " .. FmtMoney(acc.paywatch) .. " — Logged by Main City Treasury)")
        end

    elseif action == "paywatch_topup_cash" then
        local move = math.min(amount, pocket, math.max(0, MAX_BANK_CAP - (acc.paywatch or 0)))
        if move <= 0 then
            ply:EmitSound("buttons/button10.wav", 70, 95, 0.7)
            return
        end
        AdjustPocket(ply, -move)
        acc.paywatch = (acc.paywatch or 0) + move
        acc.pocket   = ply.MCPD_Cash or 0
        TBMG_BANK.PushHistory(acc, "PAYWATCH TOP-UP (CASH)", move)
        CommitPlayerAccount(ply, acc, acctKey, isSteam, true)
        atmEnt:EmitSound("buttons/button14.wav", 76, 120, 0.85)
        if TBMG_NotifyMoney then
            TBMG_NotifyMoney(ply, "[TBMG PayWatch] Deposited " .. FmtMoney(move) .. " cash into PayWatch! (PayWatch: " .. FmtMoney(acc.paywatch) .. ")")
        end

    elseif action == "paywatch_withdraw" then
        local move = math.min(amount, acc.paywatch or 0, math.max(0, MAX_BANK_CAP - (acc.bank or 0)))
        if move <= 0 then
            ply:EmitSound("buttons/button10.wav", 70, 95, 0.7)
            return
        end
        acc.paywatch = math.max(0, (acc.paywatch or 0) - move)
        acc.bank     = (acc.bank or 0) + move
        TBMG_BANK.PushHistory(acc, "PAYWATCH -> BANK OF TBMG", move)
        CommitPlayerAccount(ply, acc, acctKey, isSteam, true)
        atmEnt:EmitSound("buttons/button14.wav", 76, 114, 0.85)
        if TBMG_NotifyMoney then
            TBMG_NotifyMoney(ply, "[TBMG PayWatch] Cashed out " .. FmtMoney(move) .. " to Bank of TBMG! (Bank: " .. FmtMoney(acc.bank) .. " | PayWatch: " .. FmtMoney(acc.paywatch) .. ")")
        end

    elseif action == "paywatch_send" then
        local target = Entity(targetIdx)
        if not IsValid(target) or not target:IsPlayer() or target == ply then
            ply:EmitSound("buttons/button10.wav", 70, 95, 0.7)
            return
        end
        local tgtAcc = TBMG_BANK.GetOrCreateAccount(target)
        local tgtRoom = tgtAcc and math.max(0, MAX_BANK_CAP - math.floor(tonumber(tgtAcc.paywatch) or 0)) or 0
        local sendAmt = math.min(amount, math.floor(tonumber(acc.paywatch) or 0), tgtRoom)
        if sendAmt <= 0 then
            ply:EmitSound("buttons/button10.wav", 70, 95, 0.7)
            if TBMG_NotifyMoney then
                TBMG_NotifyMoney(ply, tgtRoom <= 0 and "[TBMG PayWatch] Recipient's PayWatch wallet is already at maximum capacity!" or "[TBMG PayWatch] Not enough funds in your PayWatch wallet!")
            end
            return
        end
        local ok, newPW = TBMG_BANK.ChargePayWatch(ply, sendAmt, "PAYWATCH -> " .. target:Nick())
        if ok then
            local credited, tgtPW = TBMG_BANK.CreditPayWatch(target, sendAmt, "PAYWATCH <- " .. ply:Nick())
            if credited <= 0 then
                TBMG_BANK.CreditPayWatch(ply, sendAmt, "PAYWATCH REFUND")
                return
            end
            atmEnt:EmitSound("buttons/button14.wav", 78, 126, 0.85)
            target:EmitSound("buttons/button14.wav", 74, 126, 0.85, CHAN_ITEM)
            if TBMG_NotifyMoney then
                TBMG_NotifyMoney(ply, "[TBMG PayWatch] Sent " .. FmtMoney(credited) .. " to " .. target:Nick() .. " (PayWatch: " .. FmtMoney(newPW) .. " — Watched & logged by Government!)")
                TBMG_NotifyMoney(target, "[TBMG PayWatch] " .. ply:Nick() .. " sent you " .. FmtMoney(credited) .. " via TBMG PayWatch! (PayWatch: " .. FmtMoney(tgtPW) .. ")")
            end
        end

    -- 4. TBMG COIN (BITCOIN) — BUY & SELL AT LIVE MARKET PRICE!
    elseif action == "coin_buy_bank" or action == "coin_buy_cash" then
        local fromCash = (action == "coin_buy_cash")
        local avail = fromCash and pocket or (acc.bank or 0)
        local spend = math.min(amount, avail)
        if spend < 10 then
            ply:EmitSound("buttons/button10.wav", 70, 95, 0.7)
            if TBMG_NotifyMoney then TBMG_NotifyMoney(ply, "[TBMG Coin] Minimum purchase is $10 (check your available balance)!") end
            return
        end
        local coinsBought = math.Round(spend / coinPrice, 4)
        if coinsBought <= 0 then return end

        if fromCash then
            AdjustPocket(ply, -spend)
            acc.pocket = ply.MCPD_Cash or 0
        else
            acc.bank = math.max(0, (acc.bank or 0) - spend)
        end
        acc.coin = math.Round((acc.coin or 0) + coinsBought, 4)
        TBMG_BANK.PushHistory(acc, "BUY " .. FmtCoin(coinsBought) .. " @" .. FmtMoney(coinPrice), -spend)
        CommitPlayerAccount(ply, acc, acctKey, isSteam, true)

        atmEnt:EmitSound("buttons/button14.wav", 78, 130, 0.85)
        if TBMG_NotifyMoney then
            TBMG_NotifyMoney(ply, "[TBMG Coin] Bought " .. FmtCoin(coinsBought) .. " for " .. FmtMoney(spend) .. " (@ " .. FmtMoney(coinPrice) .. "/TBC)! Total: " .. FmtCoin(acc.coin))
        end

    elseif action == "coin_sell_pct" or action == "coin_sell_exact" then
        local held = math.max(0, tonumber(acc.coin) or 0)
        local sellCoins
        if action == "coin_sell_pct" then
            local pct = math.Clamp(rawAmount, 1, 100) / 100
            sellCoins = (pct >= 0.999) and held or math.Round(held * pct, 4)
        else
            sellCoins = math.min(held, math.max(0, math.Round(rawAmount, 4)))
        end
        if sellCoins <= 0.00005 then
            ply:EmitSound("buttons/button10.wav", 70, 95, 0.7)
            if TBMG_NotifyMoney then TBMG_NotifyMoney(ply, "[TBMG Coin] You don't have any TBMG Coin to sell!") end
            return
        end
        local payout = math.max(1, math.floor(sellCoins * coinPrice + 0.5))
        acc.coin = math.max(0, math.Round(held - sellCoins, 4))
        if acc.coin < 0.0001 then acc.coin = 0 end
        acc.bank = math.Clamp((acc.bank or 0) + payout, 0, MAX_BANK_CAP)
        TBMG_BANK.PushHistory(acc, "SELL " .. FmtCoin(sellCoins) .. " @" .. FmtMoney(coinPrice), payout)
        CommitPlayerAccount(ply, acc, acctKey, isSteam, true)

        atmEnt:EmitSound("items/ammo_pickup.wav", 78, 126, 0.85)
        if TBMG_NotifyMoney then
            TBMG_NotifyMoney(ply, "[TBMG Coin] Sold " .. FmtCoin(sellCoins) .. " for " .. FmtMoney(payout) .. " into Bank of TBMG! (Remaining: " .. FmtCoin(acc.coin) .. ")")
        end
    end

    TBMG_BANK.SendATMMenu(ply, atmEnt)
end)

-- ============================================================================
-- SERVER OWNER "GIVE PLAYER MONEY" UI HANDLERS (Pocket / Bank of TBMG / PayWatch)
-- ============================================================================

net.Receive("TBMG_OpenOwnerGiveMoney", function(_, ply)
    if not (TBMG_IsServerOwner and TBMG_IsServerOwner(ply)) then return end

    local rows = {}
    for _, p in ipairs(player.GetAll()) do
        if IsValid(p) then
            rows[#rows + 1] = {
                entIdx   = p:EntIndex(),
                name     = p:Nick(),
                pocket   = TBMG_GetPlayerPocketExact and TBMG_GetPlayerPocketExact(p) or (p.MCPD_Cash or 0),
                bank     = TBMG_BANK.GetBankBalance(p),
                paywatch = TBMG_BANK.GetPayWatchBalance(p),
            }
        end
    end
    table.sort(rows, function(a, b) return string.lower(a.name) < string.lower(b.name) end)

    local limitEnabled = (TBMG_IsPocketLimitEnabled == nil) or TBMG_IsPocketLimitEnabled()
    local maxPocket    = TBMG_GetMaxPocketCash and TBMG_GetMaxPocketCash() or 999999

    net.Start("TBMG_OpenOwnerGiveMoney")
        net.WriteBool(limitEnabled)
        net.WriteDouble(maxPocket)
        net.WriteUInt(math.min(#rows, 128), 8)
        for i = 1, math.min(#rows, 128) do
            net.WriteUInt(rows[i].entIdx, 16)
            net.WriteString(rows[i].name)
            net.WriteDouble(rows[i].pocket)
            net.WriteDouble(rows[i].bank)
            net.WriteDouble(rows[i].paywatch)
        end
    net.Send(ply)
end)

net.Receive("TBMG_OwnerGiveMoney", function(_, ply)
    if not (TBMG_IsServerOwner and TBMG_IsServerOwner(ply)) then return end
    local targetIdx    = net.ReadUInt(16)
    local deliveryMode = net.ReadString() -- "pocket", "bank", or "paywatch"
    local rawAmount    = tonumber(net.ReadDouble()) or 0
    if rawAmount ~= rawAmount or rawAmount == math.huge or rawAmount == -math.huge then return end
    local amount       = math.Clamp(math.floor(rawAmount), 1, MAX_BANK_CAP)

    local target = Entity(targetIdx)
    if not IsValid(target) or not target:IsPlayer() then
        if TBMG_NotifyAdmin then TBMG_NotifyAdmin(ply, "[Money & Data] Selected player is no longer on the server!") end
        return
    end

    local ownerName = ply:Nick() or "Server Owner"

    if deliveryMode == "bank" then
        local credited, newBank = TBMG_BANK.CreditDirectDeposit(target, amount, "OWNER TBMG-TRANSFER (" .. ownerName .. ")")
        target:EmitSound("buttons/button14.wav", 78, 118, 0.9, CHAN_ITEM)

        local msg = "[Bank of TBMG] " .. ownerName .. " has deposited " .. FmtMoney(credited) .. " into your Bank of TBMG account via TBMG-Transfer! (Balance: " .. FmtMoney(newBank) .. ")"
        if TBMG_NotifyMoney then TBMG_NotifyMoney(target, msg) end
        if target ~= ply and TBMG_NotifyAdmin then
            TBMG_NotifyAdmin(ply, "[Money & Data] Deposited " .. FmtMoney(credited) .. " into " .. target:Nick() .. "'s Bank of TBMG account.")
        end
    elseif deliveryMode == "paywatch" then
        local credited, newPW = TBMG_BANK.CreditPayWatch(target, amount, "OWNER PAYWATCH (" .. ownerName .. ")")
        target:EmitSound("buttons/button14.wav", 78, 126, 0.9, CHAN_ITEM)

        local msg = "[TBMG PayWatch] " .. ownerName .. " sent " .. FmtMoney(credited) .. " into your TBMG PayWatch wallet! (PayWatch: " .. FmtMoney(newPW) .. ")"
        if TBMG_NotifyMoney then TBMG_NotifyMoney(target, msg) end
        if target ~= ply and TBMG_NotifyAdmin then
            TBMG_NotifyAdmin(ply, "[Money & Data] Sent " .. FmtMoney(credited) .. " to " .. target:Nick() .. "'s TBMG PayWatch wallet.")
        end
    else
        local limitEnabled = (TBMG_IsPocketLimitEnabled == nil) or TBMG_IsPocketLimitEnabled()
        local cap          = TBMG_GetMaxPocketCash and TBMG_GetMaxPocketCash() or 999999
        local before       = TBMG_GetPlayerPocketExact and TBMG_GetPlayerPocketExact(target) or (target.MCPD_Cash or 0)
        AdjustPocket(target, amount)
        local after = TBMG_GetPlayerPocketExact and TBMG_GetPlayerPocketExact(target) or (target.MCPD_Cash or 0)
        local given = math.max(0, after - before)
        target:EmitSound("items/ammo_pickup.wav", 78, 114, 0.9, CHAN_ITEM)

        local recipientMsg
        if limitEnabled and given < amount then
            recipientMsg = "[TBMG Money] " .. ownerName .. " has physically given you " .. FmtMoney(given) .. " (Pocket limit " .. FmtMoney(cap) .. " reached)! Go deposit your money at a nearby Bank of TBMG ATM!"
        else
            recipientMsg = "[TBMG Money] " .. ownerName .. " has physically given you " .. FmtMoney(given) .. "! Go deposit your money at a nearby Bank of TBMG ATM!"
        end
        if TBMG_NotifyMoney then TBMG_NotifyMoney(target, recipientMsg) end
        if target ~= ply and TBMG_NotifyAdmin then
            TBMG_NotifyAdmin(ply, "[Money & Data] Physically gave " .. FmtMoney(given) .. " pocket cash to " .. target:Nick() .. ".")
        end
    end
end)

-- Server-Owner Portable Bank JSON Export & Import (NO raw SteamIDs printed in UI!)
net.Receive("TBMG_ATM_ExportData", function(_, ply)
    if not (TBMG_IsServerOwner and TBMG_IsServerOwner(ply)) then return end
    TBMG_BANK.SaveLedger()
    local jsonStr = util.TableToJSON(TBMG_BANK.Ledger, false) or "{}"
    local comp = util.Compress(jsonStr) or ""
    net.Start("TBMG_ATM_ExportData")
        net.WriteUInt(#comp, 16)
        net.WriteData(comp, #comp)
    net.Send(ply)
end)

net.Receive("TBMG_ATM_ImportData", function(_, ply)
    if not (TBMG_IsServerOwner and TBMG_IsServerOwner(ply)) then return end
    local len = net.ReadUInt(16)
    if len <= 0 or len > 60000 then return end
    local comp = net.ReadData(len)
    local jsonStr = util.Decompress(comp)
    if not jsonStr or jsonStr == "" then return end

    local merged = TBMG_BANK.MergeExternalLedger(jsonStr)
    if TBMG_NotifyAdmin then
        TBMG_NotifyAdmin(ply, "[Bank of TBMG] Imported & merged " .. merged .. " player bank account(s) cleanly!")
    end
end)

-- ============================================================================
-- GTA-STYLE FLOATING GREEN CASH BRICK DROPS ON NPC DEATH!
-- ============================================================================

function TBMG_BANK.TrySpawnCashDrop(pos, minAmt, maxAmt, dropChance, maxStacks)
    local cv = GetConVar("tbmg_npc_cash_drops")
    if cv and not cv:GetBool() then return end
    if not pos then return end
    if math.random() > (dropChance or 0.55) then return end

    local stacks = math.random(1, math.max(1, maxStacks or 1))
    for i = 1, stacks do
        local drop = ents.Create("ent_tbmg_cash_drop")
        if IsValid(drop) then
            local ang = math.Rand(0, math.pi * 2)
            local rad = (stacks > 1) and math.Rand(14, 34) or math.Rand(0, 14)
            drop.InitialCash = math.random(minAmt or 20, maxAmt or 120)
            drop:SetPos(pos + Vector(math.cos(ang) * rad, math.sin(ang) * rad, 12))
            drop:Spawn()
            drop:Activate()
        end
    end
end

hook.Add("OnNPCKilled", "TBMG_GTACashDropOnKill", function(npc, attacker, inflictor)
    if not IsValid(npc) then return end
    if TBMG_IsStockCop(npc) then return end              -- HL2 metrocops drop what they always did
    local cv = GetConVar("tbmg_npc_cash_drops")
    if cv and not cv:GetBool() then return end

    local cls = npc:GetClass()
    if cls == "npc_bullseye" or cls == "npc_manhack" or cls == "npc_cscanner" or cls == "npc_clawscanner" or cls == "npc_pigeon" or cls == "npc_crow" or cls == "npc_seagull" then
        return
    end

    local pos = npc:GetPos()
    local cvRichDrop = GetConVar("tbmg_rich_civ_million_drop")
    if npc.IsRichCivilian and (not cvRichDrop or cvRichDrop:GetBool()) then
        -- Rich Civilian drops $1,000,000 -> immediately auto-deposited straight into killer's Bank of TBMG!
        if IsValid(attacker) and attacker:IsPlayer() then
            local credited, newBank = TBMG_BANK.CreditBank(attacker, 1000000, "RICH CIVILIAN ($1M DROP)")
            if credited > 0 then
                attacker:EmitSound("items/ammo_pickup.wav", 78, 128, 0.85, CHAN_ITEM)
                attacker:EmitSound("buttons/button14.wav", 74, 136, 0.72, CHAN_AUTO)
                local fmtBank = FmtMoney(newBank)
                if TBMG_SendNotice then
                    TBMG_SendNotice(attacker, "+$1,000,000 AUTO-DEPOSITED TO BANK OF TBMG! (Rich Civilian)", "255,218,72", 4.5)
                end
                if TBMG_NotifyMoney then
                    TBMG_NotifyMoney(attacker, "[Bank of TBMG] Rich Civilian dropped $1,000,000 — automatically deposited straight into your Bank account! (Bank: " .. fmtBank .. ")")
                end
            end
        else
            -- Killed by an NPC or environment -> drop a special $1,000,000 bank-direct stack anyone can pick up!
            local drop = ents.Create("ent_tbmg_cash_drop")
            if IsValid(drop) then
                drop.InitialCash  = 1000000
                drop.DirectToBank = true
                drop:SetPos(pos + Vector(0, 0, 12))
                drop:Spawn()
                drop:Activate()
            end
        end
    elseif npc.IsMCPDJuggernaut then
        TBMG_BANK.TrySpawnCashDrop(pos, 250, 550, 0.85, 3)
    elseif npc.IsMCPDSWAT or npc.IsMCPDMilitary then
        TBMG_BANK.TrySpawnCashDrop(pos, 110, 280, 0.72, 2)
    elseif npc.IsSketchyGunDealer or npc.IsGunDealer or npc.IsTBMGRPGGang then
        TBMG_BANK.TrySpawnCashDrop(pos, 120, 340, 0.75, 2)
    elseif npc.IsMCPDUnit or cls == "npc_combine_s" then
        TBMG_BANK.TrySpawnCashDrop(pos, 45, 165, 0.60, 2)
    elseif npc.IsTBMGCivilian or cls == "npc_citizen" then
        TBMG_BANK.TrySpawnCashDrop(pos, 18, 115, 0.58, 2)
    else
        TBMG_BANK.TrySpawnCashDrop(pos, 20, 95, 0.45, 1)
    end
end)

-- ============================================================================
-- GENERAL NPC AMMUNITION / WEAPON DROP TOGGLE (`tbmg_npc_ammo_drops`)
-- ============================================================================

local SF_NPC_NO_WEAPON_DROP = 8192
local RecentAmmoSuppressDeaths = {} -- { { pos = Vector, expire = t }, ... }

local AMMO_PICKUP_PREFIXES = {
    "item_ammo_",
    "item_box_",
    "item_rpg_round",
    "item_ar2_grenade",
}

local function IsAmmoDropClass(cls)
    if not isstring(cls) then return false end
    for i = 1, #AMMO_PICKUP_PREFIXES do
        if string.StartWith(cls, AMMO_PICKUP_PREFIXES[i]) then
            return true
        end
    end
    return false
end

local function ApplyAmmoDropFlagToNPC(npc)
    if not IsValid(npc) or not npc:IsNPC() then return end
    local cv = GetConVar("tbmg_npc_ammo_drops")
    local allow = (not cv) or cv:GetBool()
    local sf = npc:GetSpawnFlags()
    if allow then
        if npc._TBMG_ForcedNoWepDrop then
            npc._TBMG_ForcedNoWepDrop = nil
            npc:SetKeyValue("spawnflags", tostring(bit.band(sf, bit.bnot(SF_NPC_NO_WEAPON_DROP))))
        end
    else
        if bit.band(sf, SF_NPC_NO_WEAPON_DROP) == 0 then
            npc._TBMG_ForcedNoWepDrop = true
            npc:SetKeyValue("spawnflags", tostring(bit.bor(sf, SF_NPC_NO_WEAPON_DROP)))
        end
    end
end

cvars.AddChangeCallback("tbmg_npc_ammo_drops", function()
    for _, ent in ipairs(ents.GetAll()) do
        if IsValid(ent) and ent:IsNPC() then
            ApplyAmmoDropFlagToNPC(ent)
        end
    end
end, "TBMG_ToggleNPCAmmoDrops")

hook.Add("OnNPCKilled", "TBMG_SuppressNPCAmmoDropsOnKill", function(npc)
    if not IsValid(npc) then return end
    local cv = GetConVar("tbmg_npc_ammo_drops")
    if not cv or cv:GetBool() then return end

    local pos = npc:GetPos()
    local now = CurTime()
    RecentAmmoSuppressDeaths[#RecentAmmoSuppressDeaths + 1] = { pos = pos, expire = now + 0.6 }

    -- Clean up any weapon or ammo box already spawned right at the dying NPC's feet
    timer.Simple(0, function()
        for _, ent in ipairs(ents.FindInSphere(pos, 96)) do
            if IsValid(ent) then
                local cls = ent:GetClass()
                if IsAmmoDropClass(cls) or (ent:IsWeapon() and not IsValid(ent:GetOwner())) then
                    ent:Remove()
                end
            end
        end
    end)
end)

hook.Add("OnEntityCreated", "TBMG_NPCAmmoDropEnforcer", function(ent)
    if not IsValid(ent) then return end
    timer.Simple(0, function()
        if not IsValid(ent) then return end
        if ent:IsNPC() then
            ApplyAmmoDropFlagToNPC(ent)
            return
        end

        local cv = GetConVar("tbmg_npc_ammo_drops")
        if not cv or cv:GetBool() then return end

        local cls = ent:GetClass()
        local isDrop = IsAmmoDropClass(cls) or (ent:IsWeapon() and not IsValid(ent:GetOwner()))
        if not isDrop then return end

        local now = CurTime()
        local ePos = ent:GetPos()
        for i = #RecentAmmoSuppressDeaths, 1, -1 do
            local rec = RecentAmmoSuppressDeaths[i]
            if now >= rec.expire then
                table.remove(RecentAmmoSuppressDeaths, i)
            elseif rec.pos:DistToSqr(ePos) <= (110 * 110) then
                ent:Remove()
                return
            end
        end
    end)
end)
