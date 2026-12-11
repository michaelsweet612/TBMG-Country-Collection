include("shared.lua")

local WhiteMat = Material("models/debug/debugwhite")
local GlowMat  = Material("sprites/light_glow02_add")
local MatBankLogo     = Material("tbmg/logo_bank_of_tbmg.png", "smooth")
local MatTransferLogo = Material("tbmg/logo_tbmg_transfer.png", "smooth")
local MatPayWatchLogo = Material("tbmg/logo_tbmg_paywatch.png", "smooth")
local MatCoinLogo     = Material("tbmg/logo_tbmg_coin.png", "smooth")

surface.CreateFont("TBMG_ATM_Header", {
    font      = "Roboto",
    size      = 42,
    weight    = 900,
    antialias = true,
})

surface.CreateFont("TBMG_ATM_ScreenTitle", {
    font      = "Roboto",
    size      = 24,
    weight    = 800,
    antialias = true,
})

surface.CreateFont("TBMG_ATM_ScreenSub", {
    font      = "Roboto",
    size      = 17,
    weight    = 600,
    antialias = true,
})

function ENT:Initialize()
    self:SetRenderBounds(Vector(-24, -28, 0), Vector(24, 28, 92))
    self.BoxMdl = nil
end

function ENT:OnRemove()
    if IsValid(self.BoxMdl) then
        self.BoxMdl:Remove()
        self.BoxMdl = nil
    end
end

function ENT:EnsureModel()
    if not IsValid(self.BoxMdl) then
        self.BoxMdl = ClientsideModel("models/hunter/blocks/cube025x025x025.mdl", RENDERGROUP_OPAQUE)
        if IsValid(self.BoxMdl) then
            self.BoxMdl:SetNoDraw(true)
            self.BoxMdl:SetMaterial("models/debug/debugwhite")
        end
    end
end

function ENT:DrawBox(lPos, lAng, scaleVec, r, g, b)
    local mdl = self.BoxMdl
    if not IsValid(mdl) then return end
    local m = Matrix()
    m:Scale(scaleVec)
    mdl:EnableMatrix("RenderMultiply", m)
    mdl:SetPos(self:LocalToWorld(lPos))
    mdl:SetAngles(self:LocalToWorldAngles(lAng))
    render.SetColorModulation(r, g, b)
    mdl:DrawModel()
end

function ENT:Draw()
    self:EnsureModel()
    if not IsValid(self.BoxMdl) then return end

    local ang0 = Angle(0, 0, 0)
    render.MaterialOverride(WhiteMat)

    -- 1. Heavy Armored Base Pedestal & Main Navy Steel Cabinet (+X = Front Face)
    self:DrawBox(Vector( 0, 0,  3), ang0, Vector(2.45, 3.45, 0.50), 0.10, 0.12, 0.16)
    self:DrawBox(Vector(-2, 0, 38), ang0, Vector(2.10, 3.10, 5.95), 0.11, 0.17, 0.27) -- Deep bank navy body
    -- Brushed steel side accent trim strips
    self:DrawBox(Vector( 9.8, -18.2, 42), ang0, Vector(0.28, 0.20, 5.4), 0.62, 0.68, 0.76)
    self:DrawBox(Vector( 9.8,  18.2, 42), ang0, Vector(0.28, 0.20, 5.4), 0.62, 0.68, 0.76)

    -- 2. Illuminated Top Marquee Sign Canopy
    self:DrawBox(Vector( 2.0, 0, 77), ang0, Vector(2.45, 3.25, 0.92), 0.08, 0.13, 0.22)
    self:DrawBox(Vector(14.5, 0, 77), ang0, Vector(0.14, 2.95, 0.68), 0.08, 0.42, 0.72)

    -- 3. Recessed Brushed-Steel Upper Screen Bezel & Sun Hood
    self:DrawBox(Vector(10.6, 0, 58), ang0, Vector(0.32, 2.72, 1.85), 0.58, 0.62, 0.68)
    self:DrawBox(Vector(12.8, 0, 69.2), Angle(10, 0, 0), Vector(0.70, 2.85, 0.16), 0.12, 0.16, 0.22) -- Screen glare hood
    self:DrawBox(Vector(12.2, 0, 58), ang0, Vector(0.12, 2.22, 1.38), 0.06, 0.14, 0.22) -- Dark LCD panel backing

    -- 4. Sloped Stainless-Steel Keypad Shelf, Tactile Keys, Card Reader & Receipt Slot
    --    (All mounted cleanly on the sloped keyboard deck, well below the z=50.64 LCD screen!)
    self:DrawBox(Vector(12.2, 0, 42.5), Angle(24, 0, 0), Vector(0.95, 2.82, 0.35), 0.64, 0.68, 0.74)
    self:DrawBox(Vector(13.6, -2.0, 44.2), Angle(24, 0, 0), Vector(0.45, 0.92, 0.12), 0.16, 0.18, 0.22) -- Keypad plate
    -- Green/Yellow/Red ATM function buttons
    self:DrawBox(Vector(14.0, 5.2, 44.4), Angle(24, 0, 0), Vector(0.14, 0.26, 0.10), 0.16, 0.82, 0.34)
    self:DrawBox(Vector(12.2, 5.2, 43.6), Angle(24, 0, 0), Vector(0.14, 0.26, 0.10), 0.92, 0.76, 0.12)
    self:DrawBox(Vector(10.4, 5.2, 42.8), Angle(24, 0, 0), Vector(0.14, 0.26, 0.10), 0.88, 0.18, 0.16)

    -- 5. Glowing Green Card Reader Slot + Receipt Slot (on Keyboard Shelf flanks) + Cash Dispenser Tray
    self:DrawBox(Vector(13.2,  11.6, 44.4), Angle(24, 0, 0), Vector(0.32, 0.46, 0.28), 0.12, 0.86, 0.42) -- Card reader bezel
    self:DrawBox(Vector(14.0,  11.6, 44.8), Angle(24, 0, 0), Vector(0.12, 0.30, 0.06), 0.05, 0.06, 0.08) -- Card slit
    self:DrawBox(Vector(13.2, -11.6, 44.4), Angle(24, 0, 0), Vector(0.26, 0.46, 0.20), 0.22, 0.24, 0.28) -- Receipt printer
    self:DrawBox(Vector(13.9, -11.6, 44.7), Angle(24, 0, 0), Vector(0.10, 0.32, 0.05), 0.05, 0.06, 0.08) -- Receipt slit
    self:DrawBox(Vector(11.0,   0.0, 32.5), ang0, Vector(0.36, 1.85, 0.48), 0.12, 0.14, 0.18) -- Cash dispenser slot

    render.SetColorModulation(1, 1, 1)
    render.MaterialOverride(nil)
end

function ENT:DrawTranslucent()
    local now = CurTime()
    local pulse = 0.65 + 0.35 * math.sin(now * 3.5)

    -- Glowing green card reader LED (mounted on right flank of keyboard shelf)
    render.SetMaterial(GlowMat)
    render.DrawSprite(self:LocalToWorld(Vector(14.6, 11.6, 45.2)), 11, 11, Color(65, 255, 130, math.floor(190 * pulse)))

    -- Top Illuminated Header Sign (Official BANK OF TBMG Logo Marquee!)
    local topPos = self:LocalToWorld(Vector(15.5, 0, 77))
    local topAng = self:LocalToWorldAngles(Angle(0, 90, 90))
    cam.Start3D2D(topPos, topAng, 0.085)
        draw.RoundedBox(6, -182, -46, 364, 92, Color(255, 255, 255, 250))
        if MatBankLogo and not MatBankLogo:IsError() then
            surface.SetDrawColor(255, 255, 255, 255)
            surface.SetMaterial(MatBankLogo)
            surface.DrawTexturedRect(-172, -42, 344, 84)
        else
            draw.SimpleText("BANK OF TBMG", "TBMG_ATM_Header", 0, 0, Color(12, 42, 102, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
    cam.End3D2D()

    -- Live Front LCD Screen with all 4 Official TBMG Financial Services + Live TBMG Coin Price!
    local liveCoin = math.floor((tonumber(GetGlobalString("TBMG_CoinPriceStr", "")) or GetGlobalFloat("TBMG_CoinPrice", 1250)) + 0.5)
    local coinTxt  = TBMG_FormatMoney and TBMG_FormatMoney(liveCoin) or ("$" .. string.Comma(liveCoin))
    local scrPos = self:LocalToWorld(Vector(13.2, 0, 58))
    local scrAng = self:LocalToWorldAngles(Angle(0, 90, 90))
    cam.Start3D2D(scrPos, scrAng, 0.08)
        draw.RoundedBox(6, -155, -92, 310, 184, Color(10, 26, 44, 248))
        surface.SetDrawColor(55, 185, 245, 225)
        surface.DrawOutlinedRect(-155, -92, 310, 184, 3)

        draw.SimpleText("BANK OF TBMG  •  ATM", "TBMG_ATM_ScreenTitle", 0, -72, Color(135, 228, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        draw.SimpleText("TBMG Coin Live: " .. coinTxt .. " / TBC", "TBMG_ATM_ScreenSub", 0, -48, Color(255, 220, 78), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

        -- Mini Partner Service Badges Row (TBMG-Transfer | TBMG PayWatch | TBMG Coin)
        draw.RoundedBox(4, -142, -32, 62, 56, Color(245, 198, 12, 255))
        if MatTransferLogo and not MatTransferLogo:IsError() then
            surface.SetDrawColor(255, 255, 255, 255)
            surface.SetMaterial(MatTransferLogo)
            surface.DrawTexturedRect(-140, -30, 58, 52)
        end

        draw.RoundedBox(4, -72, -32, 102, 56, Color(255, 255, 255, 255))
        if MatPayWatchLogo and not MatPayWatchLogo:IsError() then
            surface.SetDrawColor(255, 255, 255, 255)
            surface.SetMaterial(MatPayWatchLogo)
            surface.DrawTexturedRect(-70, -24, 98, 40)
        end

        draw.RoundedBox(4, 38, -32, 104, 56, Color(255, 255, 255, 255))
        if MatCoinLogo and not MatCoinLogo:IsError() then
            surface.SetDrawColor(255, 255, 255, 255)
            surface.SetMaterial(MatCoinLogo)
            surface.DrawTexturedRect(40, -24, 100, 40)
        end

        draw.RoundedBox(4, -132, 34, 264, 42, Color(22, 74, 118, 240))
        draw.SimpleText("PRESS [E] TO ACCESS", "TBMG_ATM_ScreenTitle", 0, 55, Color(255, 245, 185), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    cam.End3D2D()
end
