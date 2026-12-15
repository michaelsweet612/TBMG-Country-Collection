--[[===========================================================================
    MCPD Scanner — Handheld Police Radio Scanner SWEP
    ---------------------------------------------------------------------------
    Part of "TbMg's Country Collection" (Q -> Weapons -> TbMg's Country Collection).
      • Lets off-duty / civilian players tune into MCPD Police Dispatch chat
        alerts (reported bodies, EMS/Coroner calls, witness reports) and live
        MCPD Metrocop radio voice chatter!
      • Click [LMB] to power the scanner ON or OFF:
          - ON:  Amber-orange backlit LCD screen lights up brightly ("SCANNER ON")
                 and continues intercepting police radio even while holstered!
          - OFF: Dark screen ("SCANNER OFF") — radio completely silenced.
      • Automatically removed when the player joins MCPD (officers already have
        a built-in MCPD duty radio!).
===========================================================================--]]

AddCSLuaFile()

SWEP.PrintName       = "MCPD Scanner"
SWEP.Author          = "TbMg's Country Collection"
SWEP.Category        = "TbMg's Country Collection: Tools"
SWEP.Instructions    = "[LMB] Power Scanner ON / OFF (Orange Screen = Active Police Dispatch & Radio Chatter)"
SWEP.Purpose         = "Handheld police frequency scanner for intercepting MCPD dispatches & Metrocop radio chatter."

SWEP.Spawnable       = true
SWEP.AdminOnly       = false

-- Slot 6 alongside MDT Tablet, Camera & Flashlight
SWEP.Slot            = 5
SWEP.SlotPos         = 3
SWEP.DrawAmmo        = false
SWEP.DrawCrosshair   = true
SWEP.AutoSwitchTo    = false
SWEP.AutoSwitchFrom  = false

SWEP.ViewModel       = "models/weapons/c_medkit.mdl"
SWEP.WorldModel      = "models/props_lab/reciever01d.mdl"
SWEP.UseHands        = false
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
    self:NetworkVar("Bool", 0, "ScannerOn")
end

function SWEP:Initialize()
    self:SetHoldType("slam")
    self:SetScannerOn(false)
end

function SWEP:Deploy()
    self:SetHoldType("slam")
    if CLIENT then
        self.DeployTime = CurTime()
    end
    if SERVER then
        local owner = self:GetOwner()
        if IsValid(owner) and owner:IsPlayer() then
            -- If already an MCPD officer, they don't need a civilian scanner — remove automatically!
            if MCPD_POLICE and MCPD_POLICE.IsPlayerOnDuty and MCPD_POLICE.IsPlayerOnDuty(owner) then
                owner:SetNWBool("MCPD_ScannerOn", false)
                owner:ChatPrint("[MCPD] You are already on MCPD duty — your built-in officer radio is active, so the MCPD Scanner was removed.")
                timer.Simple(0.05, function()
                    if IsValid(owner) and owner:HasWeapon("weapon_mcpd_scanner") then
                        owner:StripWeapon("weapon_mcpd_scanner")
                    end
                end)
                return false
            end
            -- Keep player's NWBool synced with this scanner's state
            owner:SetNWBool("MCPD_ScannerOn", self:GetScannerOn())
        end
    end
    return true
end

function SWEP:PrimaryAttack()
    self:SetNextPrimaryFire(CurTime() + 0.35)
    if not SERVER then return end

    local owner = self:GetOwner()
    if not IsValid(owner) or not owner:IsPlayer() then return end

    if MCPD_POLICE and MCPD_POLICE.IsPlayerOnDuty and MCPD_POLICE.IsPlayerOnDuty(owner) then
        owner:SetNWBool("MCPD_ScannerOn", false)
        owner:StripWeapon("weapon_mcpd_scanner")
        return
    end

    local nextOn = not self:GetScannerOn()
    self:SetScannerOn(nextOn)
    owner:SetNWBool("MCPD_ScannerOn", nextOn)

    if nextOn then
        self:EmitSound("npc/metropolice/vo/on1.wav", 72, 108, 0.85, CHAN_WEAPON)
        owner:EmitSound("buttons/blip1.wav", 65, 118, 0.55, CHAN_AUTO)
        if MCPD_POLICE and MCPD_POLICE.SendDispatchChat then
            MCPD_POLICE.SendDispatchChat(owner, "[MCPD Scanner] ", "Powered ON (460.450 MHz) — now intercepting MCPD dispatches & Metrocop radio chatter.", true)
        end
    else
        self:EmitSound("npc/metropolice/vo/off1.wav", 72, 104, 0.85, CHAN_WEAPON)
        if MCPD_POLICE and MCPD_POLICE.SendDispatchChat then
            MCPD_POLICE.SendDispatchChat(owner, "[MCPD Scanner] ", "Powered OFF — police frequency muted.", false)
        end
    end
end

function SWEP:SecondaryAttack()
    self:SetNextSecondaryFire(CurTime() + 0.35)
    self:PrimaryAttack()
end

function SWEP:OnRemove()
    if SERVER then
        local owner = self:GetOwner()
        if IsValid(owner) and owner:IsPlayer() and not owner:HasWeapon("weapon_mcpd_scanner") then
            owner:SetNWBool("MCPD_ScannerOn", false)
        end
    end
end

-- ============================================================================
-- CLIENT: 3D HANDHELD POLICE SCANNER WITH AMBER-ORANGE BACKLIT LCD SCREEN
-- ============================================================================

if CLIENT then
    local WhiteMat = Material("models/debug/debugwhite")

    surface.CreateFont("MCPD_Scan_Big",   { font = "Roboto", size = 24, weight = 900, antialias = true })
    surface.CreateFont("MCPD_Scan_Med",   { font = "Roboto", size = 18, weight = 800, antialias = true })
    surface.CreateFont("MCPD_Scan_Small", { font = "Roboto", size = 14, weight = 700, antialias = true })

    -- Unified screen coordinate frame (identical zero-drift math as the MDT Tablet):
    --   scrAng:Forward() = +X across the LCD (Right)
    --   scrAng:Right()   = +Y across the LCD (Down)
    --   scrAng:Up()      = Front face normal pointing directly at viewer
    local function DrawScannerBodyAndLCD(centerPos, scrAng, scale, isOn)
        local s = scale or 1.0
        local bodyHalfW = 2.65 * s
        local bodyHalfH = 4.35 * s

        render.SetMaterial(WhiteMat)

        -- 1. Main rugged matte charcoal handheld radio chassis
        render.DrawBox(
            centerPos, scrAng,
            Vector(-bodyHalfW, -bodyHalfH, -1.35 * s),
            Vector( bodyHalfW,  bodyHalfH, -0.02 * s),
            Color(24, 26, 30, 255)
        )
        -- Rubber side grip ridges
        for _, sideX in ipairs({ -bodyHalfW - 0.10 * s, bodyHalfW + 0.10 * s }) do
            render.DrawBox(
                centerPos, scrAng,
                Vector(sideX - 0.12 * s, -3.4 * s, -1.25 * s),
                Vector(sideX + 0.12 * s,  3.4 * s, -0.15 * s),
                Color(16, 18, 22, 255)
            )
        end
        -- Top rotary volume knob (right top)
        render.DrawBox(
            centerPos, scrAng,
            Vector(0.85 * s, -(bodyHalfH + 0.85 * s), -1.05 * s),
            Vector(1.75 * s, -bodyHalfH,              -0.25 * s),
            Color(34, 38, 44, 255)
        )
        -- Telescoping rubberized antenna rising from top-left (-Right is UP in scrAng!)
        render.DrawBox(
            centerPos, scrAng,
            Vector(-1.85 * s, -(bodyHalfH + 5.4 * s), -0.95 * s),
            Vector(-1.35 * s, -bodyHalfH,             -0.45 * s),
            Color(14, 16, 18, 255)
        )
        -- Antenna tip cap
        render.DrawBox(
            centerPos, scrAng,
            Vector(-1.92 * s, -(bodyHalfH + 5.7 * s), -1.02 * s),
            Vector(-1.28 * s, -(bodyHalfH + 5.3 * s), -0.38 * s),
            Color(46, 50, 58, 255)
        )

        -- Recessed black LCD bezel in the upper half of the radio face
        local lcdCenterY = -1.75 * s
        local lcdHalfW   = 2.18 * s
        local lcdHalfH   = 1.50 * s
        render.DrawBox(
            centerPos, scrAng,
            Vector(-(lcdHalfW + 0.14 * s), lcdCenterY - (lcdHalfH + 0.14 * s), -0.06 * s),
            Vector( (lcdHalfW + 0.14 * s), lcdCenterY + (lcdHalfH + 0.14 * s),  0.01 * s),
            Color(8, 10, 12, 255)
        )

        -- Glowing status LED dot just above the LCD bezel
        local ledCol = isOn and Color(255, 165, 25, 255) or Color(55, 26, 22, 255)
        render.DrawBox(
            centerPos, scrAng,
            Vector(1.55 * s, -3.72 * s, -0.04 * s),
            Vector(2.05 * s, -3.48 * s,  0.05 * s),
            ledCol
        )

        -- Lower speaker grille slats
        for i = 0, 3 do
            local gy = (0.30 + i * 0.44) * s
            render.DrawBox(
                centerPos, scrAng,
                Vector(-1.95 * s, gy - 0.10 * s, -0.04 * s),
                Vector( 1.95 * s, gy + 0.10 * s,  0.03 * s),
                Color(12, 14, 16, 255)
            )
        end

        -- 3x3 tactile keypad buttons near bottom
        for row = 0, 2 do
            for col = -1, 1 do
                local kx = col * 1.15 * s
                local ky = (2.35 + row * 0.62) * s
                render.DrawBox(
                    centerPos, scrAng,
                    Vector(kx - 0.38 * s, ky - 0.18 * s, -0.04 * s),
                    Vector(kx + 0.38 * s, ky + 0.18 * s,  0.08 * s),
                    (row == 0 and col == -1 and isOn) and Color(225, 125, 25, 255) or Color(44, 48, 56, 255)
                )
            end
        end

        -- 2. Live 3D2D Backlit LCD Screen (Bright Amber-Orange when ON, Dark Grey when OFF!)
        local W, H    = 240, 166
        local pxScale = (lcdHalfW * 2) / W
        local scrOrigin = centerPos
            - scrAng:Forward() * lcdHalfW
            + scrAng:Right()   * (lcdCenterY - lcdHalfH)
            + scrAng:Up()      * (0.04 * s)

        local cvVol  = GetConVar("tbmg_mcpd_radio_volume")
        local volPct = cvVol and math.Clamp(math.floor(cvVol:GetFloat()), 0, 100) or 40

        cam.Start3D2D(scrOrigin, scrAng, pxScale)
            if isOn then
                -- BRIGHT ORANGE BACKLIT LCD SCREEN!
                local pulse = 0.5 + 0.5 * math.sin(CurTime() * 5.0)
                draw.RoundedBox(6, 0, 0, W, H, Color(245, 138, 18, 255))
                draw.RoundedBox(4, 4, 4, W - 8, H - 8, Color(255, 162, 34, 255))

                -- Dark LCD header strip
                draw.RoundedBox(4, 8, 8, W - 16, 30, Color(42, 22, 4, 235))
                draw.SimpleText("MCPD SCANNER: ON", "MCPD_Scan_Med", W * 0.5, 23, Color(255, 195, 78), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

                -- Frequency & live listening indicator
                draw.SimpleText("CH 01  •  460.450 MHz", "MCPD_Scan_Med", W * 0.5, 58, Color(34, 18, 2), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                draw.SimpleText(pulse > 0.35 and "● RECEIVING MCPD..." or "○ SCANNING CHANNELS", "MCPD_Scan_Small", W * 0.5, 84, Color(52, 24, 4), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

                -- Animated orange/dark signal strength bars
                for b = 1, 8 do
                    local bh = 8 + b * 3
                    local activeBar = b <= (4 + math.floor(pulse * 4))
                    surface.SetDrawColor(activeBar and Color(38, 18, 4, 240) or Color(185, 104, 18, 160))
                    surface.DrawRect(28 + (b - 1) * 23, 128 - bh, 16, bh)
                end

                draw.SimpleText("VOL: " .. volPct .. "%   [LMB] OFF", "MCPD_Scan_Small", W * 0.5, 148, Color(38, 18, 4), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            else
                -- POWERED OFF: Dark unlit LCD screen
                draw.RoundedBox(6, 0, 0, W, H, Color(28, 30, 34, 255))
                draw.RoundedBox(4, 6, 6, W - 12, H - 12, Color(38, 40, 44, 255))

                draw.SimpleText("MCPD SCANNER", "MCPD_Scan_Med", W * 0.5, 44, Color(110, 114, 120), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                draw.SimpleText("POWER: OFF", "MCPD_Scan_Big", W * 0.5, 84, Color(135, 92, 62), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                draw.SimpleText("CLICK [LMB] TO TURN ON", "MCPD_Scan_Small", W * 0.5, 132, Color(130, 134, 142), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            end
        cam.End3D2D()
    end

    function SWEP:PreDrawViewModel(vm)
        render.SetBlend(0)
    end

    function SWEP:PostDrawViewModel(vm, wep, ply)
        render.SetBlend(1)
        if not IsValid(ply) then return end

        local eyePos = ply:EyePos()
        local eyeAng = ply:EyeAngles()

        local deployFrac = math.Clamp((CurTime() - (self.DeployTime or 0)) / 0.22, 0, 1)
        local raiseZ = Lerp(deployFrac, -7.0, 0)
        local spd    = ply:GetVelocity():Length2D()
        local bobX   = math.sin(CurTime() * 7.2) * math.min(spd / 260, 1) * 0.22
        local bobZ   = math.abs(math.cos(CurTime() * 7.2)) * math.min(spd / 260, 1) * 0.18

        -- Held comfortably in front of the player (centered-right upright radio stance!)
        local centerPos = eyePos
            + eyeAng:Forward() * 14.5
            + eyeAng:Right()   * (2.8 + bobX)
            + eyeAng:Up()      * (-3.2 + raiseZ + bobZ)

        local scrAng = Angle(eyeAng.p, eyeAng.y, eyeAng.r)
        scrAng:RotateAroundAxis(scrAng:Up(), -90)
        scrAng:RotateAroundAxis(scrAng:Forward(), 82)
        scrAng:RotateAroundAxis(scrAng:Right(), -8)

        DrawScannerBodyAndLCD(centerPos, scrAng, 0.92, self:GetScannerOn())
    end

    function SWEP:DrawWorldModel()
        local owner = self:GetOwner()
        if not IsValid(owner) then
            local a = self:GetAngles()
            a:RotateAroundAxis(a:Up(), -90)
            a:RotateAroundAxis(a:Forward(), 90)
            DrawScannerBodyAndLCD(self:GetPos() + Vector(0, 0, 6), a, 0.95, self:GetScannerOn())
            return
        end

        local bone = owner:LookupBone("ValveBiped.Bip01_R_Hand")
        if bone then
            local m = owner:GetBoneMatrix(bone)
            if m then
                local pos = m:GetTranslation()
                local ang = m:GetAngles()
                pos = pos + ang:Forward() * 3.8 + ang:Right() * 1.4 + ang:Up() * -0.5
                ang:RotateAroundAxis(ang:Up(), -90)
                ang:RotateAroundAxis(ang:Forward(), 76)
                DrawScannerBodyAndLCD(pos, ang, 0.78, self:GetScannerOn())
                return
            end
        end

        local a = self:GetAngles()
        a:RotateAroundAxis(a:Up(), -90)
        a:RotateAroundAxis(a:Forward(), 90)
        DrawScannerBodyAndLCD(self:GetPos(), a, 0.85, self:GetScannerOn())
    end

    function SWEP:DrawHUD()
        local sw, sh = ScrW(), ScrH()
        local isOn   = self:GetScannerOn()
        local cvVol  = GetConVar("tbmg_mcpd_radio_volume")
        local volPct = cvVol and math.Clamp(math.floor(cvVol:GetFloat()), 0, 100) or 40

        local tip = isOn
            and ("MCPD Scanner: ON (Listening to MCPD Dispatch & Radio • Vol: " .. volPct .. "%)  |  [LMB] Turn OFF")
            or  "MCPD Scanner: OFF  |  Click [LMB] to Turn ON and listen to MCPD Police Radio"

        draw.RoundedBox(6, sw * 0.5 - 335, sh - 54, 670, 30, Color(18, 16, 14, 210))
        draw.SimpleText(tip, "MCPD_Scan_Small", sw * 0.5, sh - 39, isOn and Color(255, 178, 52) or Color(180, 185, 195), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end
end
