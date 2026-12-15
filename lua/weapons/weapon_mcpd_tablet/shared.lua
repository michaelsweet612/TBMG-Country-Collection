--[[===========================================================================
    MCPD Portable MDT Tablet ("Little iPad") SWEP — Slot 6
    ---------------------------------------------------------------------------
    Part of "TbMg's Country Collection".
      • Categorized in Slot 6 (SWEP.Slot = 5, alongside Camera & Flashlight).
      • Held dead-center in the frame like the Medkit with a perfectly aligned
        3D2D glowing MDT display flush inside the tablet bezel!
      • Automatically given & equipped when joining MCPD (!joinmcpd / Hold-C),
        and also accessible from Q -> Weapons -> TbMg's Country Collection.
      • Controls:
          [LMB] Open full MCPD Command Terminal UI
          [RMB] Request Code-3 MCPD Backup (uses configurable Backup ETA)
          [R]   Report Dead Body (if looking at one) or Suspicious Civilian
===========================================================================--]]

AddCSLuaFile()

SWEP.PrintName       = "MCPD iPad Portable Terminal"
SWEP.Author          = "TbMg's Country Collection"
SWEP.Category        = "TbMg's Country Collection: Tools"
SWEP.Instructions    = "[LMB] Open Terminal • [RMB] Request Backup • [R] Report Body/Suspect • 2x [R] Check Records (Lethal Auth)"
SWEP.Purpose         = "MCPD iPad Portable Terminal for on-duty officers."

SWEP.Spawnable       = true
SWEP.AdminOnly       = false

-- Slot 6 (0-indexed: 5 = Slot 6 right next to Camera & Flashlight!)
SWEP.Slot            = 5
SWEP.SlotPos         = 2
SWEP.DrawAmmo        = false
SWEP.DrawCrosshair   = true
SWEP.AutoSwitchTo    = false
SWEP.AutoSwitchFrom  = false

SWEP.ViewModel       = "models/weapons/c_medkit.mdl"
SWEP.WorldModel      = "models/weapons/w_medkit.mdl"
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

function SWEP:Initialize()
    self:SetHoldType("slam")
    self.NextReloadReport = 0
    self._RTapCount       = 0
    self._RLastTap        = 0
end

function SWEP:Deploy()
    self:SetHoldType("slam")
    self._RTapCount = 0
    self._RLastTap  = 0
    if CLIENT then
        self.DeployTime = CurTime()
    end
    return true
end

function SWEP:PrimaryAttack()
    self:SetNextPrimaryFire(CurTime() + 0.65)
    if not SERVER then return end

    local owner = self:GetOwner()
    if not IsValid(owner) or not owner:IsPlayer() then return end

    if MCPD_POLICE and MCPD_POLICE.CmdOpenTerminal then
        MCPD_POLICE.CmdOpenTerminal(owner)
    end
end

function SWEP:SecondaryAttack()
    self:SetNextSecondaryFire(CurTime() + 1.0)
    if not SERVER then return end

    local owner = self:GetOwner()
    if not IsValid(owner) or not owner:IsPlayer() then return end

    if MCPD_POLICE and MCPD_POLICE.CmdRequestBackup then
        MCPD_POLICE.CmdRequestBackup(owner)
    end
end

function SWEP:DoSingleReloadReport(owner)
    if not IsValid(owner) or not owner:IsPlayer() then return end
    if not MCPD_POLICE then return end

    local tr = owner:GetEyeTrace()
    if IsValid(tr.Entity) and tr.Entity:GetClass() == "prop_ragdoll" and tr.HitPos:DistToSqr(owner:GetPos()) <= (680 * 680) then
        if MCPD_POLICE.CmdReportBody then
            MCPD_POLICE.CmdReportBody(owner)
        end
        return
    end

    if IsValid(tr.Entity) and tr.Entity:IsNPC() and tr.HitPos:DistToSqr(owner:GetPos()) <= (900 * 900) then
        if MCPD_POLICE.CmdReportSuspect then
            MCPD_POLICE.CmdReportSuspect(owner)
        end
        return
    end

    local pPos = owner:GetPos()
    for _, rag in ipairs(ents.FindByClass("prop_ragdoll")) do
        if IsValid(rag) and rag:GetPos():DistToSqr(pPos) <= (320 * 320) then
            if MCPD_POLICE.CmdReportBody then
                MCPD_POLICE.CmdReportBody(owner)
            end
            return
        end
    end

    if MCPD_POLICE.CmdReportSuspect then
        MCPD_POLICE.CmdReportSuspect(owner)
    end
end

-- Handled cleanly in SWEP:Think() so 1x [R] = Report Body/Suspect and 2x [R] = Check Records (Lethal Force Auth)!
function SWEP:Reload()
end

function SWEP:Think()
    if not SERVER then return end
    local owner = self:GetOwner()
    if not IsValid(owner) or not owner:IsPlayer() then return end

    local now = CurTime()
    if owner:KeyPressed(IN_RELOAD) then
        if (now - (self._RLastTap or 0)) <= 0.38 then
            self._RTapCount = (self._RTapCount or 0) + 1
        else
            self._RTapCount = 1
        end
        self._RLastTap = now

        if self._RTapCount >= 2 then
            self._RTapCount = 0
            if MCPD_POLICE and MCPD_POLICE.CmdCheckRecords then
                MCPD_POLICE.CmdCheckRecords(owner)
            end
            return
        end
    end

    -- Single click window expired without a 2nd tap -> run normal Report Body / Suspect!
    if (self._RTapCount or 0) == 1 and (now - (self._RLastTap or 0)) > 0.35 then
        self._RTapCount = 0
        if now >= (self.NextReloadReport or 0) then
            self.NextReloadReport = now + 0.9
            self:DoSingleReloadReport(owner)
        end
    end
end

-- ============================================================================
-- CLIENT: CENTERED MEDKIT-STYLE 3D MCPD IPAD WITH MATHEMATICALLY FLUSH SCREEN
-- ============================================================================

if CLIENT then
    local WhiteMat = Material("models/debug/debugwhite")

    surface.CreateFont("MCPD_Pad_Head",  { font = "Roboto", size = 24, weight = 900, antialias = true })
    surface.CreateFont("MCPD_Pad_Sub",   { font = "Roboto", size = 18, weight = 700, antialias = true })
    surface.CreateFont("MCPD_Pad_Small", { font = "Roboto", size = 15, weight = 700, antialias = true })

    -- Unified coordinate frame:
    --   scrAng:Forward() = +X across the screen (Right)
    --   scrAng:Right()   = +Y across the screen (Down)
    --   scrAng:Up()      = Normal pointing directly out of the screen toward viewer
    -- Drawing BOTH the 3D bezel AND the 3D2D screen in this EXACT angle guarantees
    -- zero offset or drift at any camera angle, pitch, or FOV!
    local function DrawTabletInScreenFrame(centerPos, scrAng, scale, owner)
        local s = scale or 1.0
        local W, H = 400, 260
        local pxScale = 0.024 * s
        local halfW = (W * pxScale) * 0.5 -- 4.8 * s
        local halfH = (H * pxScale) * 0.5 -- 3.12 * s
        local padX  = 0.52 * s
        local padY  = 0.48 * s

        -- 1. Rugged dark aluminum tablet body directly behind the glass (z from -0.58 to -0.02)
        render.SetMaterial(WhiteMat)
        render.DrawBox(
            centerPos, scrAng,
            Vector(-(halfW + padX), -(halfH + padY), -0.58 * s),
            Vector( (halfW + padX),  (halfH + padY), -0.02 * s),
            Color(26, 30, 38, 255)
        )
        -- Inner matte black screen bezel frame
        render.DrawBox(
            centerPos, scrAng,
            Vector(-(halfW + 0.16 * s), -(halfH + 0.16 * s), -0.06 * s),
            Vector( (halfW + 0.16 * s),  (halfH + 0.16 * s),  0.00 * s),
            Color(10, 12, 18, 255)
        )
        -- Tactical MCPD blue corner bumpers
        for _, sx in ipairs({ -(halfW + padX - 0.35 * s), (halfW + padX - 0.35 * s) }) do
            for _, sy in ipairs({ -(halfH + padY - 0.35 * s), (halfH + padY - 0.35 * s) }) do
                render.DrawBox(
                    centerPos, scrAng,
                    Vector(sx - 0.42 * s, sy - 0.42 * s, -0.64 * s),
                    Vector(sx + 0.42 * s, sy + 0.42 * s,  0.04 * s),
                    Color(38, 122, 232, 255)
                )
            end
        end
        -- Subtle side grip handles (like holding a medkit / rugged field tablet in both hands)
        for _, sideX in ipairs({ -(halfW + padX + 0.12 * s), (halfW + padX + 0.12 * s) }) do
            render.DrawBox(
                centerPos, scrAng,
                Vector(sideX - 0.18 * s, -1.65 * s, -0.56 * s),
                Vector(sideX + 0.18 * s,  1.65 * s,  0.02 * s),
                Color(18, 22, 28, 255)
            )
        end

        -- 2. Live 3D2D MDT glass display flush on the front (+0.03 * s along scrAng:Up())
        local scrTopLeft = centerPos
            - scrAng:Forward() * halfW
            - scrAng:Right()   * halfH
            + scrAng:Up()      * (0.03 * s)

        local onDuty = IsValid(owner) and owner:GetNWBool("MCPD_PlayerOnDuty", false)
        local warns  = IsValid(owner) and owner:GetNWInt("MCPD_ROEWarnings", 0) or 0
        local etaCV  = GetConVar("tbmg_mcpd_backup_eta")
        local etaSec = etaCV and etaCV:GetInt() or 15
        local codeCV = GetConVar("tbmg_mcpd_radio_codes")
        local useCodes = codeCV and codeCV:GetBool()

        cam.Start3D2D(scrTopLeft, scrAng, pxScale)
            draw.RoundedBox(8, 0, 0, W, H, Color(10, 18, 32, 254))
            draw.RoundedBoxEx(8, 0, 0, W, 44, onDuty and Color(22, 86, 178, 255) or Color(152, 28, 34, 255), true, true, false, false)

            draw.SimpleText("MCPD iPad TERMINAL", "MCPD_Pad_Head", 14, 22, Color(245, 250, 255), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            draw.SimpleText(onDuty and "ON DUTY" or "OFF DUTY", "MCPD_Pad_Sub", W - 14, 22, onDuty and Color(120, 255, 165) or Color(255, 185, 185), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)

            -- Status bar
            draw.RoundedBox(6, 12, 52, W - 24, 34, Color(18, 30, 52, 248))
            local warnCol = (warns >= 3) and Color(255, 95, 95) or Color(130, 215, 255)
            draw.SimpleText("ROE: " .. warns .. "/5", "MCPD_Pad_Sub", 22, 69, warnCol, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            draw.SimpleText(useCodes and "RADIO: 10-CODES" or "RADIO: NORMAL", "MCPD_Pad_Small", W * 0.5, 69, Color(185, 225, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            draw.SimpleText("ETA: " .. etaSec .. "s", "MCPD_Pad_Sub", W - 22, 69, Color(255, 215, 110), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)

            -- 4 Tactile Action Tiles (including 2x [R] Check Records / Lethal Force Auth!)
            draw.RoundedBox(6, 12, 92, W - 24, 34, Color(24, 66, 130, 240))
            draw.SimpleText("[LMB]   OPEN MCPD COMMAND TERMINAL", "MCPD_Pad_Small", W * 0.5, 109, Color(242, 248, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

            draw.RoundedBox(6, 12, 132, W - 24, 34, Color(28, 96, 70, 240))
            draw.SimpleText("[RMB]   REQUEST CODE-3 MCPD BACKUP", "MCPD_Pad_Small", W * 0.5, 149, Color(230, 255, 240), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

            draw.RoundedBox(6, 12, 172, W - 24, 34, Color(118, 70, 26, 240))
            draw.SimpleText("[1x R]  REPORT BODY / SUSPICIOUS CIVILIAN", "MCPD_Pad_Small", W * 0.5, 189, Color(255, 242, 218), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

            draw.RoundedBox(6, 12, 212, W - 24, 36, Color(142, 32, 42, 245))
            draw.SimpleText("[2x R]  CHECK RECORDS (2★ LETHAL AUTH)", "MCPD_Pad_Small", W * 0.5, 230, Color(255, 235, 235), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        cam.End3D2D()
    end

    -- Hide placeholder medkit mesh cleanly via SetBlend(0) while keeping its smooth sway/hold rhythm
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

        -- Dead-center in the frame (medkit posture, centered X = 0.0, tilted slightly up toward eyes!)
        local centerPos = eyePos
            + eyeAng:Forward() * 14.2
            + eyeAng:Right()   * bobX
            + eyeAng:Up()      * (-3.4 + raiseZ + bobZ)

        local scrAng = Angle(eyeAng.p, eyeAng.y, eyeAng.r)
        scrAng:RotateAroundAxis(scrAng:Up(), -90)
        scrAng:RotateAroundAxis(scrAng:Forward(), 78) -- 12 deg natural upward viewing tilt

        DrawTabletInScreenFrame(centerPos, scrAng, 0.88, ply)
    end

    function SWEP:DrawWorldModel()
        local owner = self:GetOwner()
        if not IsValid(owner) then
            local a = self:GetAngles()
            a:RotateAroundAxis(a:Up(), -90)
            a:RotateAroundAxis(a:Forward(), 90)
            DrawTabletInScreenFrame(self:GetPos() + Vector(0, 0, 6), a, 0.90, nil)
            return
        end

        local bone = owner:LookupBone("ValveBiped.Bip01_R_Hand")
        if bone then
            local m = owner:GetBoneMatrix(bone)
            if m then
                local pos = m:GetTranslation()
                local ang = m:GetAngles()
                pos = pos + ang:Forward() * 4.2 + ang:Right() * 1.2 + ang:Up() * -0.8
                ang:RotateAroundAxis(ang:Up(), -90)
                ang:RotateAroundAxis(ang:Forward(), 72)
                DrawTabletInScreenFrame(pos, ang, 0.72, owner)
                return
            end
        end

        local a = self:GetAngles()
        a:RotateAroundAxis(a:Up(), -90)
        a:RotateAroundAxis(a:Forward(), 90)
        DrawTabletInScreenFrame(self:GetPos(), a, 0.75, owner)
    end

    function SWEP:DrawHUD()
        local sw, sh = ScrW(), ScrH()
        local ply = LocalPlayer()
        if not IsValid(ply) then return end
        local onDuty = ply:GetNWBool("MCPD_PlayerOnDuty", false)
        local tip = onDuty
            and "MCPD iPad Portable Terminal  |  [LMB] Terminal   [RMB] Backup   [1x R] Report   [2x R] Check Records"
            or  "MCPD iPad Portable Terminal (LOCKED — Join MCPD via !joinmcpd or Hold-C -> Player Police)"
        draw.RoundedBox(6, sw * 0.5 - 375, sh - 54, 750, 30, Color(14, 18, 28, 205))
        draw.SimpleText(tip, "MCPD_Pad_Small", sw * 0.5, sh - 39, onDuty and Color(185, 228, 255) or Color(255, 115, 115), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end
end
