--[[===========================================================================
    TBMG Civilians — Client Brick Phone Renderer & Super-Difficult "Good Boy"
    $5 Money Mini-Game!
===========================================================================--]]

if not CLIENT then return end

TBMG_CIVILIANS = TBMG_CIVILIANS or {}

-- ============================================================================
-- CLIENT ENTITY NAME SYNC
-- ============================================================================

hook.Add("OnEntityCreated", "TBMGCiv_ClientNameSync", function(ent)
    if not IsValid(ent) then return end
    timer.Simple(0.25, function()
        if not IsValid(ent) then return end
        if not ent:GetNWBool("IsTBMGCivilian", false) and not ent:GetNWBool("TBMG_IsCriminal", false) and not ent:GetNWBool("TBMG_RPGGang", false) and not ent:GetNWBool("TBMG_IsSketchyGunDealer", false) then return end
        local name = ent:GetNWString("PrintName", "")
        if name ~= "" then ent.PrintName = name end
        local key = ent:GetNWString("NPCName", "")
        if key ~= "" then ent.NPCName = key end
    end)
end)

-- ============================================================================
-- SKETCHY SNITCH BRICK PHONE HELD UP TO HIS EAR!
-- ============================================================================

local BrickPhoneModel = nil
local HardHatDome     = nil
local TopHatCyl       = nil
local CrowbarModel    = nil
local WhiteMat        = Material("models/debug/debugwhite")

local function DrawCivPiece(mdl, bonePos, boneAng, lPos, lAng, scaleVec, r, g, b)
    if not IsValid(mdl) then return end
    local wPos, wAng = LocalToWorld(lPos, lAng, bonePos, boneAng)
    mdl:SetPos(wPos)
    mdl:SetAngles(wAng)
    local m = Matrix()
    m:Scale(scaleVec)
    mdl:EnableMatrix("RenderMultiply", m)
    render.SetColorModulation(r, g, b)
    mdl:DrawModel()
end

hook.Add("PostDrawOpaqueRenderables", "TBMGCiv_DrawSnitchBrickPhone", function(bDepth, bSkybox)
    if bSkybox then return end

    local snitches  = {}
    local workers   = {}
    local richCivs  = {}
    local criminals = {}
    for _, ent in ipairs(ents.FindByClass("npc_citizen")) do
        if IsValid(ent) and not ent:IsDormant() and not ent:GetNoDraw() then
            if ent:GetNWBool("TBMG_OnBrickPhone", false) then
                snitches[#snitches + 1] = ent
            end
            if ent:GetNWBool("TBMG_IsConstructionWorker", false) then
                workers[#workers + 1] = ent
            end
            if ent:GetNWBool("TBMG_IsRichCivilian", false) then
                richCivs[#richCivs + 1] = ent
            end
            if ent:GetNWBool("TBMG_HoldingCrowbar", false) then
                criminals[#criminals + 1] = ent
            end
        end
    end
    if #snitches == 0 and #workers == 0 and #richCivs == 0 and #criminals == 0 then return end

    if not IsValid(BrickPhoneModel) then
        BrickPhoneModel = ClientsideModel("models/hunter/blocks/cube025x025x025.mdl", RENDERGROUP_OPAQUE)
        if IsValid(BrickPhoneModel) then
            BrickPhoneModel:SetNoDraw(true)
            BrickPhoneModel:SetMaterial("models/debug/debugwhite")
        end
    end
    if #workers > 0 and not IsValid(HardHatDome) then
        HardHatDome = ClientsideModel("models/hunter/misc/sphere025x025.mdl", RENDERGROUP_OPAQUE)
        if IsValid(HardHatDome) then
            HardHatDome:SetNoDraw(true)
            HardHatDome:SetMaterial("models/debug/debugwhite")
        end
    end
    if #richCivs > 0 and not IsValid(TopHatCyl) then
        TopHatCyl = ClientsideModel("models/props_c17/oildrum001.mdl", RENDERGROUP_OPAQUE)
        if IsValid(TopHatCyl) then
            TopHatCyl:SetNoDraw(true)
            TopHatCyl:SetMaterial("models/debug/debugwhite")
        end
    end
    if not IsValid(BrickPhoneModel) then return end

    render.MaterialOverride(WhiteMat)

    -- 1. Retro Brick Phone on Snitches / Creature Reporters
    for _, ent in ipairs(snitches) do
        local headBone = ent:LookupBone("ValveBiped.Bip01_Head1")
        if headBone then
            local hm = ent:GetBoneMatrix(headBone)
            if hm and hm:GetTranslation():LengthSqr() > 1 then
                local hPos, hAng = hm:GetTranslation(), hm:GetAngles()
                DrawCivPiece(BrickPhoneModel, hPos, hAng, Vector(2.2, 1.5, -5.2), Angle(15, 0, 10), Vector(0.58, 0.24, 0.16), 0.18, 0.20, 0.24)
            end
        end
    end

    -- 2. Bright Safety-Yellow Construction Hard Hat + High-Vis Reflective Vest on Construction Workers!
    -- (`Head1` +X=up, -Y=FORWARD face, +Y=back; `Spine2` +X=up, +Y=chest front, -Y=back!)
    for _, ent in ipairs(workers) do
        local headBone = ent:LookupBone("ValveBiped.Bip01_Head1")
        if headBone then
            local hm = ent:GetBoneMatrix(headBone)
            if hm and hm:GetTranslation():LengthSqr() > 1 then
                local hPos, hAng = hm:GetTranslation(), hm:GetAngles()
                -- Rounded Safety-Yellow Hard Hat Dome
                if IsValid(HardHatDome) then
                    DrawCivPiece(HardHatDome, hPos, hAng, Vector(4.7, 0.2, 0), Angle(0, 0, 0), Vector(0.76, 0.98, 0.96), 0.98, 0.80, 0.06)
                end
                -- Forward-Facing Hard Hat Brim (-Y = front over eyes!)
                DrawCivPiece(BrickPhoneModel, hPos, hAng, Vector(3.3, -4.8, 0), Angle(0, 0, 0), Vector(0.06, 0.36, 0.70), 0.96, 0.76, 0.05)
                -- Hard Hat Rim Lip Around Crown Base
                DrawCivPiece(BrickPhoneModel, hPos, hAng, Vector(3.2, 0.2, 0), Angle(0, 0, 0), Vector(0.05, 0.92, 0.90), 0.92, 0.72, 0.05)
                -- Signature Center Structural Ridge Along Top of Hard Hat
                DrawCivPiece(BrickPhoneModel, hPos, hAng, Vector(7.0, 0.0, 0), Angle(0, 0, 0), Vector(0.14, 0.62, 0.14), 1.00, 0.85, 0.12)
            end
        end

        local sp2 = ent:LookupBone("ValveBiped.Bip01_Spine2")
        if sp2 then
            local sm = ent:GetBoneMatrix(sp2)
            if sm and sm:GetTranslation():LengthSqr() > 1 then
                local p, a = sm:GetTranslation(), sm:GetAngles()
                -- High-Visibility Safety-Orange Vest Front & Back
                DrawCivPiece(BrickPhoneModel, p, a, Vector(1.6,  5.3, 0), Angle(0, 0, 0), Vector(0.88, 0.16, 0.92), 0.96, 0.40, 0.05)
                DrawCivPiece(BrickPhoneModel, p, a, Vector(1.5, -5.5, 0), Angle(0, 0, 0), Vector(0.88, 0.16, 0.90), 0.96, 0.40, 0.05)
                -- Neon-Yellow Reflective Safety Strips
                DrawCivPiece(BrickPhoneModel, p, a, Vector(3.2,  5.9, 0), Angle(0, 0, 0), Vector(0.08, 0.06, 0.92), 0.98, 0.98, 0.24)
                DrawCivPiece(BrickPhoneModel, p, a, Vector(-0.4, 5.9, 0), Angle(0, 0, 0), Vector(0.08, 0.06, 0.92), 0.98, 0.98, 0.24)
                DrawCivPiece(BrickPhoneModel, p, a, Vector(3.0, -6.1, 0), Angle(0, 0, 0), Vector(0.08, 0.06, 0.90), 0.98, 0.98, 0.24)
                DrawCivPiece(BrickPhoneModel, p, a, Vector(-0.5, -6.1, 0), Angle(0, 0, 0), Vector(0.08, 0.06, 0.90), 0.98, 0.98, 0.24)
            end
        end
    end

    -- 3. Classy Black Silk Top Hat with Bright Gold Hatband on Rich Civilians!
    if IsValid(TopHatCyl) then
        for _, ent in ipairs(richCivs) do
            local headBone = ent:LookupBone("ValveBiped.Bip01_Head1")
            if headBone then
                local hm = ent:GetBoneMatrix(headBone)
                if hm and hm:GetTranslation():LengthSqr() > 1 then
                    local hPos, hAng = hm:GetTranslation(), hm:GetAngles()
                    -- Wide circular brim sitting cleanly on top of head (`Head1` +X = up, oildrum +Z rotated by Angle(90,0,0) = +X!)
                    DrawCivPiece(TopHatCyl, hPos, hAng, Vector(5.2, 0.2, 0), Angle(90, 0, 0), Vector(0.46, 0.46, 0.024), 0.08, 0.08, 0.11)
                    -- Tall glossy black top-hat crown
                    DrawCivPiece(TopHatCyl, hPos, hAng, Vector(5.6, 0.2, 0), Angle(90, 0, 0), Vector(0.31, 0.31, 0.22),  0.07, 0.07, 0.10)
                    -- Gleaming solid gold ribbon band around the base of the crown
                    DrawCivPiece(TopHatCyl, hPos, hAng, Vector(6.2, 0.2, 0), Angle(90, 0, 0), Vector(0.326, 0.326, 0.042), 0.98, 0.78, 0.14)
                end
            end
        end
    end

    render.SetColorModulation(1, 1, 1)
    render.MaterialOverride(nil)

    -- 4. Real Textured HL2 Crowbar gripped in right hand of sneaking/roaming Criminals!
    if #criminals > 0 then
        if not IsValid(CrowbarModel) then
            CrowbarModel = ClientsideModel("models/weapons/w_crowbar.mdl", RENDERGROUP_OPAQUE)
            if IsValid(CrowbarModel) then
                CrowbarModel:SetNoDraw(true)
            end
        end
        if IsValid(CrowbarModel) then
            for _, ent in ipairs(criminals) do
                local wep = ent.GetActiveWeapon and ent:GetActiveWeapon() or NULL
                if IsValid(wep) and wep:GetClass() ~= "weapon_crowbar" then continue end
                local pos, ang = nil, nil
                local attId = ent:LookupAttachment("anim_attachment_RH")
                if attId and attId > 0 then
                    local att = ent:GetAttachment(attId)
                    if att and att.Pos then
                        pos, ang = att.Pos, att.Ang
                    end
                end
                if not pos then
                    local handBone = ent:LookupBone("ValveBiped.Bip01_R_Hand")
                    if handBone then
                        local hm = ent:GetBoneMatrix(handBone)
                        if hm and hm:GetTranslation():LengthSqr() > 1 then
                            pos, ang = hm:GetTranslation(), hm:GetAngles()
                        end
                    end
                end
                if pos and ang then
                    CrowbarModel:SetPos(pos)
                    CrowbarModel:SetAngles(ang)
                    CrowbarModel:DrawModel()
                end
            end
        end
    end
end)

-- ============================================================================
-- SUPER-DIFFICULT RIDICULOUS "GOOD BOY" $5 MINI-GAME (SKETCHY CIVILIAN)
-- Must click the exact ridiculous phrases + rapidly PET THE GOOD BOY before
-- the strict timer runs out (wrong click or timeout = FAIL!)
-- ============================================================================

local RIDICULOUS_PHRASES = {
    { target = "Say: \"I love you, Sketchy Guy!\"",    correct = "I love you, Sketchy Guy!",       decoys = { "I hate you!", "Call the cops!", "Give me $500!" } },
    { target = "Say: \"Good boy!\"",                   correct = "Good boy!",                      decoys = { "Bad boy!", "Who are you?", "No thanks!" } },
    { target = "Say: \"You are the bestest good boy!\"", correct = "You are the bestest good boy!", decoys = { "You look sketchy!", "Leave me alone!", "Nice brick!" } },
    { target = "Say: \"Please accept my headpats!\"",  correct = "Please accept my headpats!",     decoys = { "Stop talking!", "I'm leaving!", "Not today!" } },
    { target = "Say: \"Good boy deserves $5!\"",       correct = "Good boy deserves $5!",          decoys = { "I deserve $5!", "Bad dog!", "Nope!" } },
}

net.Receive("TBMG_OpenGoodBoyGame", function()
    local npc = net.ReadEntity()
    if not IsValid(npc) then return end

    local frame = vgui.Create("DFrame")
    frame:SetSize(460, 340)
    frame:Center()
    frame:SetTitle("Sketchy Civilian — Earn $5 (SUPER DIFFICULT!)")
    frame:SetIcon("icon16/tbmg_logo.png")
    frame:MakePopup()
    frame:SetDeleteOnClose(true)

    local stage       = 1
    local totalStages = 4 -- 3 rapid ridiculous phrases + final frantic "PET THE GOOD BOY" stage!
    local petsNeeded  = 12
    local petsDone    = 0
    local deadline    = CurTime() + 2.35
    local finished    = false

    local promptLbl = vgui.Create("DLabel", frame)
    promptLbl:SetPos(18, 36)
    promptLbl:SetSize(424, 38)
    promptLbl:SetFont("DermaDefaultBold")
    promptLbl:SetContentAlignment(5)

    local timerBar = vgui.Create("DPanel", frame)
    timerBar:SetPos(20, 80)
    timerBar:SetSize(420, 18)
    timerBar.Paint = function(self, w, h)
        draw.RoundedBox(4, 0, 0, w, h, Color(30, 34, 42))
        local maxT = (stage == totalStages) and 2.6 or 2.35
        local frac = math.Clamp((deadline - CurTime()) / maxT, 0, 1)
        local col = (frac < 0.35) and Color(235, 65, 65) or Color(245, 200, 45)
        draw.RoundedBox(4, 2, 2, math.max(0, (w - 4) * frac), h - 4, col)
    end

    local contentPanel = vgui.Create("DPanel", frame)
    contentPanel:SetPos(16, 108)
    contentPanel:SetSize(428, 214)
    contentPanel.Paint = function() end

    local function FinishGame(won)
        if finished then return end
        finished = true
        net.Start("TBMG_GoodBoyResult")
            net.WriteEntity(npc)
            net.WriteBool(won)
        net.SendToServer()
        if IsValid(frame) then frame:Close() end
    end

    local LoadStage

    LoadStage = function()
        contentPanel:Clear()

        if stage < totalStages then
            -- Ridiculous Phrase Stage (shuffled buttons, strict 2.35s timer!)
            local pick = RIDICULOUS_PHRASES[math.random(1, #RIDICULOUS_PHRASES)]
            deadline = CurTime() + 2.35
            promptLbl:SetText("STAGE " .. stage .. "/4 — FAST! " .. pick.target)

            local opts = { { text = pick.correct, isRight = true } }
            for _, d in ipairs(pick.decoys) do
                opts[#opts + 1] = { text = d, isRight = false }
            end
            -- Fisher-Yates shuffle so button order is always unpredictable!
            for i = #opts, 2, -1 do
                local j = math.random(1, i)
                opts[i], opts[j] = opts[j], opts[i]
            end

            for idx, opt in ipairs(opts) do
                local b = vgui.Create("DButton", contentPanel)
                b:SetPos(10, (idx - 1) * 50 + 6)
                b:SetSize(408, 42)
                b:SetFont("DermaDefaultBold")
                b:SetText(opt.text)
                b:SetTextColor(Color(255, 255, 255))
                b.Paint = function(self, w, h)
                    local bg = self:IsHovered() and Color(62, 74, 96) or Color(42, 48, 62)
                    draw.RoundedBox(6, 0, 0, w, h, bg)
                end
                b.DoClick = function()
                    if finished then return end
                    if opt.isRight then
                        surface.PlaySound("buttons/button14.wav")
                        stage = stage + 1
                        LoadStage()
                    else
                        surface.PlaySound("buttons/button10.wav")
                        FinishGame(false)
                    end
                end
            end
        else
            -- Final Stage: Frantically PET THE GOOD BOY 12 times in 2.6 seconds (button jumps around!)
            petsDone = 0
            deadline = CurTime() + 2.6
            promptLbl:SetText("FINAL STAGE! PET THE GOOD BOY 12 TIMES FAST! (0 / 12)")

            local petBtn = vgui.Create("DButton", contentPanel)
            petBtn:SetSize(168, 52)
            petBtn:SetPos(130, 80)
            petBtn:SetFont("DermaDefaultBold")
            petBtn:SetText("PET THE GOOD BOY!")
            petBtn:SetTextColor(Color(255, 255, 255))
            petBtn.Paint = function(self, w, h)
                local bg = self:IsHovered() and Color(65, 180, 95) or Color(42, 145, 72)
                draw.RoundedBox(8, 0, 0, w, h, bg)
            end
            petBtn.DoClick = function()
                if finished then return end
                petsDone = petsDone + 1
                surface.PlaySound("buttons/blip1.wav")
                promptLbl:SetText("FINAL STAGE! PET THE GOOD BOY! (" .. petsDone .. " / " .. petsNeeded .. ")")
                -- Moves slightly each pet to keep it genuinely challenging!
                petBtn:SetPos(math.random(12, 244), math.random(10, 150))
                if petsDone >= petsNeeded then
                    FinishGame(true)
                end
            end
        end
    end

    frame.Think = function(self)
        if not finished and CurTime() >= deadline then
            surface.PlaySound("buttons/button10.wav")
            FinishGame(false)
        end
    end

    LoadStage()
end)

-- ============================================================================
-- NORMAL & SKETCHY GUN DEALER OVERHEAD TAGS + [E] WEAPON SHOP MENU
-- ============================================================================

surface.CreateFont("TBMG_ShopTagFont", { font = "Roboto", size = 24, weight = 900, antialias = true })
surface.CreateFont("TBMG_ShopSubFont", { font = "Roboto", size = 16, weight = 700, antialias = true })

hook.Add("PostDrawTranslucentRenderables", "TBMGCiv_DrawGunDealerTags", function(bDepth, bSkybox)
    if bSkybox then return end
    local lp = LocalPlayer()
    if not IsValid(lp) then return end
    local lpPos = lp:GetPos()
    local eyeAng = EyeAngles()

    for _, ent in ipairs(ents.FindByClass("npc_citizen")) do
        if IsValid(ent) and not ent:IsDormant() and ent:GetNWBool("TBMG_IsGunDealer", false) then
            if ent:GetPos():DistToSqr(lpPos) <= (320 * 320) then
                local isSketchy = ent:GetNWBool("TBMG_IsSketchyGunDealer", false)
                local pos = ent:EyePos() + Vector(0, 0, 16)
                local ang = Angle(0, eyeAng.y - 90, 90)
                cam.Start3D2D(pos, ang, 0.12)
                    local title = isSketchy and "SKETCHY GUN DEALER [E]" or "GUN DEALER [E]"
                    local sub   = isSketchy and "Black Market Contraband (3★ Illegal!)" or "Licensed Firearms & Gear"
                    local bgCol = isSketchy and Color(32, 12, 16, 225) or Color(14, 24, 38, 225)
                    local bdCol = isSketchy and Color(255, 95, 70, 240) or Color(85, 185, 255, 240)
                    draw.RoundedBox(8, -165, -36, 330, 56, bgCol)
                    surface.SetDrawColor(bdCol)
                    surface.DrawOutlinedRect(-165, -36, 330, 56, 2)
                    draw.SimpleText(title, "TBMG_ShopTagFont", 0, -18, bdCol, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                    draw.SimpleText(sub,   "TBMG_ShopSubFont", 0,   6, Color(235, 238, 246), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                cam.End3D2D()
            end
        end
    end
end)

net.Receive("TBMG_OpenGunShop", function()
    local npc       = net.ReadEntity()
    local isSketchy = net.ReadBool()
    local cash      = net.ReadInt(32)
    if not IsValid(npc) then return end

    local cfg = TBMG_CIVILIANS.Config or {}
    local items = (cfg.GunShopItems and cfg.GunShopItems[isSketchy and "sketchy" or "normal"]) or {}

    local frame = vgui.Create("DFrame")
    frame:SetSize(480, 445)
    frame:Center()
    frame:SetTitle(isSketchy and "Sketchy Gun Dealer — Black Market Contraband" or "Normal Gun Dealer — Licensed Firearms Shop")
    frame:SetIcon("icon16/tbmg_logo.png")
    frame:MakePopup()
    frame:SetDeleteOnClose(true)

    local cashLbl = vgui.Create("DLabel", frame)
    cashLbl:SetPos(18, 32)
    cashLbl:SetSize(444, 34)
    cashLbl:SetFont("DermaDefaultBold")
    cashLbl:SetWrap(true)

    local function RefreshHeader()
        local curCash = (IsValid(LocalPlayer()) and TBMG_GetPlayerPocketExact) and TBMG_GetPlayerPocketExact(LocalPlayer()) or (IsValid(LocalPlayer()) and LocalPlayer():GetNWInt("MCPD_Cash", cash) or cash)
        local fmtCash = TBMG_FormatMoney and TBMG_FormatMoney(curCash) or ("$" .. string.Comma(curCash))
        if isSketchy then
            cashLbl:SetText("Sketchy Dealer: \"Psst... keep it quick, MCPD hates my guts!\"   |   Your Cash: " .. fmtCash)
        else
            cashLbl:SetText("Gun Dealer: \"Welcome! All licensed and legal here.\"   |   Your Cash: " .. fmtCash)
        end
    end
    RefreshHeader()
    frame.Think = function() RefreshHeader() end

    local scroll = vgui.Create("DScrollPanel", frame)
    scroll:SetPos(16, 72)
    scroll:SetSize(448, 322)

    for _, item in ipairs(items) do
        local btn = vgui.Create("DButton", scroll)
        btn:Dock(TOP)
        btn:DockMargin(0, 0, 0, 6)
        btn:SetTall(40)
        btn:SetFont("DermaDefaultBold")
        btn:SetText(item.name .. "   —   $" .. string.Comma(item.price))
        btn:SetTextColor(Color(255, 255, 255))
        btn.Paint = function(self, w, h)
            local baseCol  = isSketchy and Color(138, 38, 38) or Color(34, 96, 152)
            local hoverCol = isSketchy and Color(182, 52, 52) or Color(48, 128, 198)
            draw.RoundedBox(6, 0, 0, w, h, self:IsHovered() and hoverCol or baseCol)
        end
        btn.DoClick = function()
            surface.PlaySound("buttons/button14.wav")
            net.Start("TBMG_BuyGunShopItem")
                net.WriteEntity(npc)
                net.WriteString(item.id)
            net.SendToServer()
        end
    end

    local closeBtn = vgui.Create("DButton", frame)
    closeBtn:SetPos(16, 402)
    closeBtn:SetSize(448, 32)
    closeBtn:SetFont("DermaDefaultBold")
    closeBtn:SetText("Close Shop")
    closeBtn:SetTextColor(Color(235, 238, 245))
    closeBtn.Paint = function(self, w, h)
        draw.RoundedBox(6, 0, 0, w, h, self:IsHovered() and Color(86, 92, 102) or Color(64, 68, 76))
    end
    closeBtn.DoClick = function() frame:Close() end
end)

-- ============================================================================
-- PROP & CONTRABAND SHOP DEALER MENUS (NORMAL / COMPUTER / DETONATE / SKETCHY!)
-- ============================================================================

net.Receive("TBMG_OpenPropShop", function()
    local npc      = net.ReadEntity()
    local shopType = net.ReadString()
    local cash     = net.ReadInt(32)
    if not IsValid(npc) then return end

    local cfg     = TBMG_CIVILIANS and TBMG_CIVILIANS.Config or {}
    local metaMap = cfg.PropShopMeta or {}
    local meta    = metaMap[shopType] or metaMap.shop_normal or {
        title    = "TBMG Shop Dealer",
        greeting = "Shopkeeper: \"Browse our catalog!\"",
        accent   = Color(34, 108, 158),
        hover    = Color(48, 142, 206),
        header   = Color(135, 220, 255),
    }
    local items = (cfg.PropShopItems and cfg.PropShopItems[shopType]) or {}

    local frame = vgui.Create("DFrame")
    frame:SetSize(510, 480)
    frame:Center()
    frame:SetTitle(meta.title)
    frame:SetIcon("icon16/tbmg_logo.png")
    frame:MakePopup()
    frame:SetDeleteOnClose(true)

    local cashLbl = vgui.Create("DLabel", frame)
    cashLbl:SetPos(16, 32)
    cashLbl:SetSize(478, 34)
    cashLbl:SetFont("DermaDefaultBold")
    cashLbl:SetWrap(true)
    cashLbl:SetTextColor(meta.header or Color(145, 225, 255))

    local function RefreshShopHeader()
        local curCash = (IsValid(LocalPlayer()) and TBMG_GetPlayerPocketExact) and TBMG_GetPlayerPocketExact(LocalPlayer()) or (IsValid(LocalPlayer()) and LocalPlayer():GetNWInt("MCPD_Cash", cash) or cash)
        local fmtCash = TBMG_FormatMoney and TBMG_FormatMoney(curCash) or ("$" .. string.Comma(curCash))
        local cvFree  = GetConVar("tbmg_shops_free")
        local freeTag = (cvFree and cvFree:GetBool()) and "  [FREE SANDBOX MODE]" or ""
        cashLbl:SetText(meta.greeting .. "\nYour Cash: " .. fmtCash .. freeTag)
    end
    RefreshShopHeader()
    frame.Think = function() RefreshShopHeader() end

    local scroll = vgui.Create("DScrollPanel", frame)
    scroll:SetPos(16, 74)
    scroll:SetSize(478, 354)

    local cvFreeInit = GetConVar("tbmg_shops_free")
    local isFreeInit = cvFreeInit and cvFreeInit:GetBool() or false

    for _, item in ipairs(items) do
        local btn = vgui.Create("DButton", scroll)
        btn:Dock(TOP)
        btn:DockMargin(0, 0, 0, 6)
        btn:SetTall(38)
        btn:SetFont("DermaDefaultBold")
        local priceTxt = isFreeInit and "FREE ($0)" or ("$" .. string.Comma(item.price))
        btn:SetText(item.name .. "   —   " .. priceTxt)
        btn:SetTextColor(Color(255, 255, 255))
        btn.Paint = function(self, w, h)
            draw.RoundedBox(6, 0, 0, w, h, self:IsHovered() and (meta.hover or Color(56, 136, 202)) or (meta.accent or Color(34, 96, 152)))
        end
        btn.DoClick = function()
            surface.PlaySound("buttons/button14.wav")
            net.Start("TBMG_BuyPropShopItem")
                net.WriteEntity(npc)
                net.WriteString(item.id)
            net.SendToServer()
        end
    end

    local closeBtn = vgui.Create("DButton", frame)
    closeBtn:SetPos(16, 438)
    closeBtn:SetSize(478, 32)
    closeBtn:SetFont("DermaDefaultBold")
    closeBtn:SetText("Close Shop")
    closeBtn:SetTextColor(Color(235, 238, 245))
    closeBtn.Paint = function(self, w, h)
        draw.RoundedBox(6, 0, 0, w, h, self:IsHovered() and Color(86, 92, 102) or Color(64, 68, 76))
    end
    closeBtn.DoClick = function() frame:Close() end
end)

-- ============================================================================
-- HOT DOG STAND ORDER MENU ("50% OFF!! Originally $100 -> Now $20.99!!")
--   • Choose from a modifiable preset list OR enter any exact quantity (1–50)!
--   • Add / Update / Remove custom presets + live Total Charge ($20.99 each)!
-- ============================================================================

local HotdogPresets = {
    { label = "Single Hot Dog",   qty = 1  },
    { label = "Double Dog Combo", qty = 2  },
    { label = "Hungry 5-Pack",    qty = 5  },
    { label = "Street Party 10",  qty = 10 },
    { label = "Mega Feast 25",    qty = 25 },
}

net.Receive("TBMG_OpenHotdogMenu", function()
    local stand = net.ReadEntity()
    local cash  = net.ReadInt(32)
    if not IsValid(stand) then return end

    local UNIT_PRICE  = 20.99
    local selectedQty = 1

    local frame = vgui.Create("DFrame")
    frame:SetSize(500, 490)
    frame:Center()
    frame:SetTitle("Hot Dog Stand — 50% OFF!! (Was $100.00 -> Now $20.99!!)")
    frame:SetIcon("icon16/tbmg_logo.png")
    frame:MakePopup()
    frame:SetDeleteOnClose(true)

    local banner = vgui.Create("DLabel", frame)
    banner:SetPos(16, 30)
    banner:SetSize(468, 42)
    banner:SetFont("DermaDefaultBold")
    banner:SetWrap(true)
    banner:SetTextColor(Color(255, 222, 85))

    local function RefreshBanner()
        local curCash = (IsValid(LocalPlayer()) and TBMG_GetPlayerPocketExact) and TBMG_GetPlayerPocketExact(LocalPlayer()) or (IsValid(LocalPlayer()) and LocalPlayer():GetNWInt("MCPD_Cash", cash) or cash)
        local fmtCash = TBMG_FormatMoney and TBMG_FormatMoney(curCash) or ("$" .. string.Comma(curCash))
        banner:SetText("HOT DOGS: 50% OFF!! Originally $100.00, now $20.99 each! (Don't check our math!)\nYour Balance: " .. fmtCash)
    end
    RefreshBanner()
    frame.Think = function() RefreshBanner() end

    -- Modifiable Preset List
    local listView = vgui.Create("DListView", frame)
    listView:SetPos(16, 78)
    listView:SetSize(468, 175)
    listView:SetMultiSelect(false)
    listView:AddColumn("Preset Order Name")
    listView:AddColumn("Qty"):SetFixedWidth(58)
    listView:AddColumn("Total ($20.99 ea)"):SetFixedWidth(120)

    local qtyBox, totalLbl, buyBtn

    local function UpdateTotal()
        selectedQty = math.Clamp(math.Round(tonumber(selectedQty) or 1), 1, 50)
        local tot = selectedQty * UNIT_PRICE
        if IsValid(totalLbl) then
            totalLbl:SetText(string.format("Total Charge: %d x $20.99  =  $%.2f   (Was $%d.00!)", selectedQty, tot, selectedQty * 100))
        end
        if IsValid(buyBtn) then
            buyBtn:SetText(string.format("BUY %d HOT DOG%s  —  $%.2f", selectedQty, (selectedQty == 1) and "" or "S", tot))
        end
    end

    local function RebuildList()
        listView:Clear()
        for idx, p in ipairs(HotdogPresets) do
            local ln = listView:AddLine(p.label, tostring(p.qty), string.format("$%.2f", p.qty * UNIT_PRICE))
            ln.PresetIdx = idx
            ln.PresetQty = p.qty
        end
    end
    RebuildList()

    listView.OnRowSelected = function(_, _, pnl)
        if IsValid(pnl) and pnl.PresetQty then
            selectedQty = pnl.PresetQty
            if IsValid(qtyBox) then qtyBox:SetValue(selectedQty) end
            UpdateTotal()
        end
    end

    -- List Modification Controls (Add / Update / Remove rows!)
    local nameEntry = vgui.Create("DTextEntry", frame)
    nameEntry:SetPos(16, 260)
    nameEntry:SetSize(185, 26)
    nameEntry:SetPlaceholderText("Custom preset name...")

    local addBtn = vgui.Create("DButton", frame)
    addBtn:SetPos(208, 260)
    addBtn:SetSize(88, 26)
    addBtn:SetText("Add to List")
    addBtn.DoClick = function()
        local nm = string.Trim(nameEntry:GetValue() or "")
        if nm == "" then nm = "Custom " .. selectedQty .. "-Pack" end
        HotdogPresets[#HotdogPresets + 1] = { label = nm, qty = selectedQty }
        nameEntry:SetValue("")
        RebuildList()
    end

    local editBtn = vgui.Create("DButton", frame)
    editBtn:SetPos(302, 260)
    editBtn:SetSize(88, 26)
    editBtn:SetText("Update Row")
    editBtn.DoClick = function()
        local _, selLine = listView:GetSelectedLine()
        if IsValid(selLine) and selLine.PresetIdx and HotdogPresets[selLine.PresetIdx] then
            local nm = string.Trim(nameEntry:GetValue() or "")
            if nm ~= "" then HotdogPresets[selLine.PresetIdx].label = nm end
            HotdogPresets[selLine.PresetIdx].qty = selectedQty
            RebuildList()
        end
    end

    local delBtn = vgui.Create("DButton", frame)
    delBtn:SetPos(396, 260)
    delBtn:SetSize(88, 26)
    delBtn:SetText("Remove Row")
    delBtn.DoClick = function()
        local _, selLine = listView:GetSelectedLine()
        if IsValid(selLine) and selLine.PresetIdx and #HotdogPresets > 1 then
            table.remove(HotdogPresets, selLine.PresetIdx)
            RebuildList()
        end
    end

    -- Direct Custom Quantity Input (type or step any number 1..50!)
    local qLbl = vgui.Create("DLabel", frame)
    qLbl:SetPos(16, 302)
    qLbl:SetSize(250, 26)
    qLbl:SetFont("DermaDefaultBold")
    qLbl:SetText("Or Enter Exact Quantity (1 - 50):")

    qtyBox = vgui.Create("DNumberWang", frame)
    qtyBox:SetPos(270, 302)
    qtyBox:SetSize(96, 26)
    qtyBox:SetMin(1)
    qtyBox:SetMax(50)
    qtyBox:SetDecimals(0)
    qtyBox:SetValue(selectedQty)
    qtyBox.OnValueChanged = function(_, val)
        selectedQty = math.Clamp(math.Round(tonumber(val) or 1), 1, 50)
        UpdateTotal()
    end

    totalLbl = vgui.Create("DLabel", frame)
    totalLbl:SetPos(16, 342)
    totalLbl:SetSize(468, 28)
    totalLbl:SetFont("DermaDefaultBold")
    totalLbl:SetTextColor(Color(130, 245, 145))

    buyBtn = vgui.Create("DButton", frame)
    buyBtn:SetPos(16, 382)
    buyBtn:SetSize(468, 48)
    buyBtn:SetFont("DermaDefaultBold")
    buyBtn:SetTextColor(Color(255, 255, 255))
    buyBtn.Paint = function(self, w, h)
        draw.RoundedBox(6, 0, 0, w, h, self:IsHovered() and Color(220, 62, 42) or Color(186, 42, 28))
    end
    buyBtn.DoClick = function()
        net.Start("TBMG_BuyHotdogs")
            net.WriteEntity(stand)
            net.WriteUInt(math.Clamp(selectedQty, 1, 50), 8)
        net.SendToServer()
        frame:Close()
    end

    local closeBtn = vgui.Create("DButton", frame)
    closeBtn:SetPos(16, 438)
    closeBtn:SetSize(468, 34)
    closeBtn:SetFont("DermaDefaultBold")
    closeBtn:SetText("Close")
    closeBtn:SetTextColor(Color(235, 238, 245))
    closeBtn.Paint = function(self, w, h)
        draw.RoundedBox(6, 0, 0, w, h, self:IsHovered() and Color(86, 92, 102) or Color(64, 68, 76))
    end
    closeBtn.DoClick = function() frame:Close() end

    UpdateTotal()
end)
