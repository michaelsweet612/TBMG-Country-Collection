--[[===========================================================================
    TBMG Credit Card (`weapon_tbmg_credit_card`) — Linked to Bank of TBMG!
    ---------------------------------------------------------------------------
    Part of "TbMg's Country Collection" (Q -> Weapons -> TbMg's Country Collection).
      • Studio-shaded procedural 3D IMesh Bank of TBMG Platinum Credit Card
        held cleanly in `c_hands` (metallic navy & gold trim, embossed gold
        EMV chip, contactless waves, back magnetic stripe).
      • ACTUALLY ATTACHED to your live Bank of TBMG account (`TBMG_BANK`):
          - Shows your real live Bank of TBMG balance, Cash, PayWatch, and
            TBMG Coin right on a sleek card readout when held!
          - [LMB] Tap / Swipe: Tapping any `ent_tbmg_atm` opens your live
            Bank of TBMG ATM account directly with a crisp card-reader chime!
            Away from an ATM, flashes your live account balance receipt.
          - [RMB] Flip Card over in your hand (front / magnetic-stripe back).
===========================================================================--]]

AddCSLuaFile()

SWEP.PrintName       = "TBMG Credit Card"
SWEP.Author          = "TbMg's Country Collection"
SWEP.Category        = "TbMg's Country Collection"
SWEP.Instructions    = "[LMB] Tap ATM / Check Live Bank of TBMG Account • [RMB] Flip Card • Linked directly to your Bank balance!"
SWEP.Purpose         = "Your personal Bank of TBMG Platinum Credit Card linked directly to your real bank balance."

SWEP.Spawnable       = true
SWEP.AdminOnly       = false

SWEP.Slot            = 5
SWEP.SlotPos         = 9
SWEP.DrawAmmo        = false
SWEP.DrawCrosshair   = true
SWEP.DrawWeaponInfoBox = false
SWEP.BounceWeaponIcon  = false
SWEP.AutoSwitchTo    = false
SWEP.AutoSwitchFrom  = false

SWEP.ViewModel       = "models/weapons/c_pistol.mdl"
SWEP.WorldModel      = "models/weapons/w_pistol.mdl"
SWEP.ViewModelFOV    = 62
SWEP.UseHands        = true
SWEP.HoldType        = "slam"

SWEP.Primary.ClipSize      = -1
SWEP.Primary.DefaultClip   = -1
SWEP.Primary.Automatic     = false
SWEP.Primary.Ammo          = "none"

SWEP.Secondary.ClipSize    = -1
SWEP.Secondary.DefaultClip = -1
SWEP.Secondary.Automatic   = false
SWEP.Secondary.Ammo        = "none"

function SWEP:SetupDataTables()
    self:NetworkVar("Float", 0, "LastTapTime")
    self:NetworkVar("Bool",  0, "CardFlipped")
end

function SWEP:Initialize()
    self:SetHoldType(self.HoldType)
    self:SetColor(Color(255, 255, 255, 255))
end

function SWEP:Deploy()
    self:SetHoldType(self.HoldType)
    self:SetNextPrimaryFire(CurTime() + 0.3)
    self:SetNextSecondaryFire(CurTime() + 0.3)
    if SERVER and TBMG_BANK and TBMG_BANK.SyncPlayerFromLedger then
        local owner = self:GetOwner()
        if IsValid(owner) and owner:IsPlayer() then
            TBMG_BANK.SyncPlayerFromLedger(owner, false)
        end
    end
    return true
end

function SWEP:PrimaryAttack()
    local owner = self:GetOwner()
    if not IsValid(owner) or not owner:IsPlayer() then return end

    local now = CurTime()
    self:SetNextPrimaryFire(now + 0.55)
    if self.SetLastTapTime then self:SetLastTapTime(now) end
    owner:SetAnimation(PLAYER_ATTACK1)

    if not SERVER then return end

    local tr = util.TraceLine({
        start  = owner:EyePos(),
        endpos = owner:EyePos() + owner:GetAimVector() * 120,
        filter = owner,
    })

    local ent = tr.Entity
    if IsValid(ent) and ent:GetClass() == "ent_tbmg_atm" then
        ent:EmitSound("buttons/button14.wav", 74, 132)
        if TBMG_BANK and TBMG_BANK.SendATMMenu then
            TBMG_BANK.SendATMMenu(owner, ent)
        elseif ent.Use then
            ent:Use(owner, owner, USE_ON, 1)
        end
        return
    end

    -- Check nearest ATM within 80u
    for _, atm in ipairs(ents.FindInSphere(tr.HitPos, 68)) do
        if IsValid(atm) and atm:GetClass() == "ent_tbmg_atm" then
            atm:EmitSound("buttons/button14.wav", 74, 132)
            if TBMG_BANK and TBMG_BANK.SendATMMenu then
                TBMG_BANK.SendATMMenu(owner, atm)
            end
            return
        end
    end

    -- Sync & report real Bank of TBMG balance on tap!
    if TBMG_BANK and TBMG_BANK.GetBankBalance then
        local bal = TBMG_BANK.GetBankBalance(owner) or 0
        local balStr = TBMG_FormatMoney and TBMG_FormatMoney(bal) or ("$" .. string.Comma(math.floor(bal)))
        self:EmitSound("buttons/blip1.wav", 66, 138)
        if TBMG_NotifyMoney then
            TBMG_NotifyMoney(owner, "[Bank of TBMG Card] Linked Account Balance: " .. balStr .. " (Tap any ATM with [LMB] to deposit/withdraw!)")
        else
            owner:PrintMessage(HUD_PRINTCENTER, "Bank of TBMG Balance: " .. balStr)
        end
    end
end

function SWEP:SecondaryAttack()
    local now = CurTime()
    self:SetNextSecondaryFire(now + 0.35)
    if IsFirstTimePredicted() then
        self:EmitSound("buttons/lightswitch2.wav", 60, 125)
    end
    if SERVER and self.GetCardFlipped and self.SetCardFlipped then
        self:SetCardFlipped(not self:GetCardFlipped())
    end
end

if CLIENT then
    local SelectIconMat = Material("entities/weapon_tbmg_credit_card.png", "noclamp smooth")
    function SWEP:DrawWeaponSelection(x, y, wide, tall, alpha)
        local size = math.min(wide, tall) - 8
        local ix = x + math.floor((wide - size) * 0.5)
        local iy = y + math.floor((tall - size) * 0.5)
        surface.SetDrawColor(255, 255, 255, alpha)
        surface.SetMaterial(SelectIconMat)
        surface.DrawTexturedRect(ix, iy, size, size)
    end

    local InvisMat = CreateMaterial("tbmg_ccard_invis_v1", "UnlitGeneric", {
        ["$basetexture"] = "color/white",
        ["$alpha"]       = "0",
        ["$translucent"] = "1",
    })
    local CardMat = CreateMaterial("tbmg_ccard_sculpt_v1", "UnlitGeneric", {
        ["$basetexture"] = "color/white",
        ["$vertexcolor"] = "1",
        ["$nocull"]      = "1",
    })

    local MESH = nil
    local FlipLerp = 0

    local function EnsureMesh()
        if MESH then return MESH end
        local PAL = {
            navyMetal  = {  20,  38,  76 }, -- Deep metallic Bank of TBMG Platinum Navy
            navyAccent = {  34,  66, 128 }, -- Diagonal sheen accent stripe
            goldTrim   = { 232, 188,  64 }, -- Embossed gold border & EMV smart chip
            goldBright = { 255, 218, 108 }, -- Chip contact lines & raised card numbers
            waveCyan   = {  98, 212, 255 }, -- Contactless tap icon
            magStripe  = {  18,  20,  24 }, -- Back magnetic stripe
            sigWhite   = { 232, 236, 240 }, -- Back white signature strip
        }
        local KEY_DIR = Vector(0.32, 0.56, 0.76):GetNormalized()
        local FILL_DIR = Vector(-0.52, -0.46, 0.42):GetNormalized()
        local HALF_KEY = (KEY_DIR + Vector(-0.66, 0.42, 0.40):GetNormalized()):GetNormalized()

        local tris = {}
        local function ShadeVert(col, norm, specBoost, emissive)
            if emissive then return col[1], col[2], col[3], 255 end
            local n = norm:GetNormalized()
            local d1 = math.Clamp(n:Dot(KEY_DIR) * 0.5 + 0.5, 0, 1)
            local d2 = math.max(0, n:Dot(FILL_DIR)) * 0.28
            local spec = (specBoost and specBoost > 0) and (math.pow(math.max(0, n:Dot(HALF_KEY)), 18) * specBoost) or 0
            local mul = 0.46 + math.pow(d1, 1.08) * 0.56 + d2
            return math.Clamp(math.floor(col[1] * mul + spec * 215), 0, 255),
                   math.Clamp(math.floor(col[2] * mul + spec * 220), 0, 255),
                   math.Clamp(math.floor(col[3] * mul + spec * 230), 0, 255),
                   255
        end
        local function PushTri(p1, n1, p2, n2, p3, n3, col, spec, emissive)
            local r1, g1, b1, a1 = ShadeVert(col, n1, spec, emissive)
            local r2, g2, b2, a2 = ShadeVert(col, n2, spec, emissive)
            local r3, g3, b3, a3 = ShadeVert(col, n3, spec, emissive)
            tris[#tris + 1] = { p1, n1, r1, g1, b1, a1, p2, n2, r2, g2, b2, a2, p3, n3, r3, g3, b3, a3 }
        end
        local function PushQuad(p1, p2, p3, p4, n, col, spec, emissive)
            PushTri(p1, n, p2, n, p3, n, col, spec, emissive)
            PushTri(p1, n, p3, n, p4, n, col, spec, emissive)
        end
        local function AddBox(x0, x1, y0, y1, z0, z1, col, spec, emissive)
            local p000, p100 = Vector(x0, y0, z0), Vector(x1, y0, z0)
            local p110, p010 = Vector(x1, y1, z0), Vector(x0, y1, z0)
            local p001, p101 = Vector(x0, y0, z1), Vector(x1, y0, z1)
            local p111, p011 = Vector(x1, y1, z1), Vector(x0, y1, z1)
            PushQuad(p001, p101, p111, p011, Vector( 0,  0,  1), col, spec, emissive)
            PushQuad(p010, p110, p100, p000, Vector( 0,  0, -1), col, spec, emissive)
            PushQuad(p100, p110, p111, p101, Vector( 1,  0,  0), col, spec, emissive)
            PushQuad(p010, p000, p001, p011, Vector(-1,  0,  0), col, spec, emissive)
            PushQuad(p010, p011, p111, p110, Vector( 0,  1,  0), col, spec, emissive)
            PushQuad(p100, p101, p001, p000, Vector( 0, -1,  0), col, spec, emissive)
        end

        -- Platinum metallic credit card body
        AddBox(-2.45, 2.45, -0.07, 0.07, -1.52, 1.52, PAL.navyMetal, 0.62)
        -- Gold metallic edge accent & upper bank header bar (-Y = front)
        AddBox(-2.40, 2.40, -0.085, -0.06,  1.05,  1.42, PAL.navyAccent, 0.55)
        AddBox(-2.40, 2.40, -0.090, -0.06,  0.96,  1.06, PAL.goldTrim, 0.85)
        -- Embossed gold EMV smart chip on left-middle
        AddBox(-1.95, -1.05, -0.105, -0.06, -0.08, 0.62, PAL.goldTrim, 0.90)
        AddBox(-1.62, -1.38, -0.112, -0.06,  0.02, 0.52, PAL.goldBright, 0.95)
        -- Contactless tap wave bars next to chip
        AddBox(-0.78, -0.68, -0.10, -0.06, 0.14, 0.40, PAL.waveCyan, 0, true)
        AddBox(-0.60, -0.50, -0.10, -0.06, 0.06, 0.48, PAL.waveCyan, 0, true)
        -- Raised metallic embossed 16-digit card number blocks
        for gi = 0, 3 do
            local gx = -1.95 + gi * 1.02
            AddBox(gx, gx + 0.78, -0.10, -0.06, -0.68, -0.44, PAL.goldBright, 0.85)
        end
        -- Cardholder name gold bar at bottom left
        AddBox(-1.95, 0.15, -0.095, -0.06, -1.24, -1.04, PAL.goldTrim, 0.72)
        -- Back face (+Y): black magnetic stripe & white signature/CVV strip
        AddBox(-2.42, 2.42, 0.06, 0.092, 0.62, 1.24, PAL.magStripe, 0.25)
        AddBox(-2.05, 1.35, 0.06, 0.092, -0.18, 0.28, PAL.sigWhite, 0.22)

        local m = Mesh()
        mesh.Begin(m, MATERIAL_TRIANGLES, #tris)
        for i = 1, #tris do
            local t = tris[i]
            mesh.Position(t[1])  mesh.Normal(t[2])  mesh.TexCoord(0, 0, 0) mesh.Color(t[3],  t[4],  t[5],  t[6])  mesh.AdvanceVertex()
            mesh.Position(t[7])  mesh.Normal(t[8])  mesh.TexCoord(0, 1, 0) mesh.Color(t[9],  t[10], t[11], t[12]) mesh.AdvanceVertex()
            mesh.Position(t[13]) mesh.Normal(t[14]) mesh.TexCoord(0, 1, 1) mesh.Color(t[15], t[16], t[17], t[18]) mesh.AdvanceVertex()
        end
        mesh.End()
        MESH = m
        return MESH
    end

    function SWEP:GetViewModelPosition(pos, ang)
        local dt = CurTime() - ((self.GetLastTapTime and self:GetLastTapTime()) or 0)
        local tap = (dt >= 0 and dt < 0.40) and math.sin((dt / 0.40) * math.pi) or 0
        local rAng = Angle(ang.p - tap * 10, ang.y + tap * 6, ang.r)
        local rPos = pos + ang:Forward() * (tap * 8.0) + ang:Up() * (tap * 1.2)
        return rPos, rAng
    end

    function SWEP:PreDrawViewModel()
        render.SetBlend(0)
        render.MaterialOverride(InvisMat)
        render.OverrideDepthEnable(true, false)
    end

    hook.Add("PreDrawPlayerHands", "TBMG_CreditCard_RestoreHands", function(hands, vm, ply, wep)
        if IsValid(wep) and wep:GetClass() == "weapon_tbmg_credit_card" then
            render.OverrideDepthEnable(false, false)
            render.MaterialOverride(nil)
            render.SetBlend(1)
            render.SetColorModulation(1, 1, 1)
        end
    end)

    function SWEP:PostDrawViewModel(vm)
        render.OverrideDepthEnable(false, false)
        render.MaterialOverride(nil)
        render.SetBlend(1)
        render.SetColorModulation(1, 1, 1)

        if not IsValid(vm) then return end
        local meshObj = EnsureMesh()
        if not meshObj then return end

        local bR = vm:LookupBone("ValveBiped.Bip01_R_Hand")
        local mR = bR and vm:GetBoneMatrix(bR)
        if not mR then return end

        local wantFlip = (self.GetCardFlipped and self:GetCardFlipped()) and 1 or 0
        FlipLerp = Lerp(FrameTime() * 10, FlipLerp, wantFlip)

        local off = Matrix()
        off:Translate(Vector(4.6, -1.6, 0.6))
        off:Rotate(Angle(-14, -78 + FlipLerp * 180, 175))
        off:Scale(Vector(0.95, 0.95, 0.95))

        render.SetMaterial(CardMat)
        render.SetColorModulation(1, 1, 1)
        cam.PushModelMatrix(mR * off)
            meshObj:Draw()
        cam.PopModelMatrix()
    end

    function SWEP:DrawWorldModel()
        local meshObj = EnsureMesh()
        if not meshObj then return end
        local owner = self:GetOwner()
        local m = Matrix()
        if IsValid(owner) then
            local bR = owner:LookupBone("ValveBiped.Bip01_R_Hand")
            local mR = bR and owner:GetBoneMatrix(bR)
            if mR then
                local off = Matrix()
                off:Translate(Vector(4.0, -1.2, 0.4))
                off:Rotate(Angle(0, -80, 175))
                m = mR * off
            end
        else
            m:Translate(self:GetPos() + Vector(0, 0, 1))
            m:Rotate(self:GetAngles() + Angle(90, 0, 0))
        end
        render.SetMaterial(CardMat)
        render.SetColorModulation(1, 1, 1)
        cam.PushModelMatrix(m)
            meshObj:Draw()
        cam.PopModelMatrix()
    end

    local function FmtNumStr(str)
        local n = tonumber(str) or 0
        if TBMG_FormatMoney then return TBMG_FormatMoney(n) end
        return "$" .. string.Comma(math.floor(n))
    end

    function SWEP:DrawHUD()
        local owner = self:GetOwner()
        if not IsValid(owner) then return end
        local sw, sh = ScrW(), ScrH()

        -- Live Bank of TBMG Linked Account Card Overlay (bottom-right)
        local bankStr = FmtNumStr(owner:GetNWString("TBMG_BankExact", "0"))
        local cashStr = FmtNumStr(owner:GetNWString("MCPD_CashExact", "0"))
        local pwStr   = FmtNumStr(owner:GetNWString("TBMG_PayWatchExact", "0"))
        local coinStr = owner:GetNWString("TBMG_CoinExact", "0.0000")

        local cw, ch = 290, 118
        local cx, cy = sw - cw - 28, sh - ch - 34
        draw.RoundedBox(10, cx, cy, cw, ch, Color(16, 28, 56, 232))
        surface.SetDrawColor(232, 188, 64, 230)
        surface.DrawOutlinedRect(cx, cy, cw, ch, 2)
        surface.DrawRect(cx + 12, cy + 28, cw - 24, 2)

        draw.SimpleText("BANK OF TBMG  •  PLATINUM", "DermaDefaultBold", cx + 14, cy + 10, Color(245, 206, 84), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        draw.SimpleText("BANK: " .. bankStr, "DermaDefaultBold", cx + 14, cy + 38, Color(125, 255, 165), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        draw.SimpleText("CASH: " .. cashStr .. "   |   PAYWATCH: " .. pwStr, "DermaDefault", cx + 14, cy + 60, Color(220, 230, 245), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        draw.SimpleText("TBMG COIN: " .. coinStr .. " TBC", "DermaDefault", cx + 14, cy + 78, Color(255, 214, 96), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        draw.SimpleText("HOLDER: " .. string.upper(string.sub(owner:Nick() or "CLIENT", 1, 22)), "DermaDefaultBold", cx + 14, cy + 96, Color(175, 198, 232), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)

        -- ATM tap prompt when looking at an ATM
        local tr = util.TraceLine({
            start  = owner:EyePos(),
            endpos = owner:EyePos() + owner:GetAimVector() * 120,
            filter = owner,
        })
        if tr.Hit and IsValid(tr.Entity) and tr.Entity:GetClass() == "ent_tbmg_atm" then
            local msg = "BANK OF TBMG ATM  •  [LMB] TAP CREDIT CARD TO ACCESS ACCOUNT"
            surface.SetFont("DermaDefaultBold")
            local tw = surface.GetTextSize(msg)
            local bw = tw + 28
            draw.RoundedBox(6, math.floor((sw - bw) * 0.5), sh - 120, bw, 30, Color(14, 22, 42, 225))
            draw.SimpleText(msg, "DermaDefaultBold", sw * 0.5, sh - 105, Color(255, 215, 85), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
    end
end
