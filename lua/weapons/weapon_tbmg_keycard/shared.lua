--[[===========================================================================
    Bank Keycard (`weapon_tbmg_keycard`) — Bank of TBMG Security Access Card
    ---------------------------------------------------------------------------
    Part of "TbMg's Country Collection" (Q -> Weapons -> TbMg's Country Collection).
      • Studio-shaded procedural 3D IMesh Bank of TBMG Security Keycard held in
        `c_hands` (pearl-white card, crimson SECURITY banner, gold RFID chip,
        magnetic swipe strip, lanyard slot).
      • [LMB] Swipe / Tap against any Bank Keycard Reader or Bank Back Door to
        unlock & open it cleanly WITHOUT tripping the bank alarm!
      • [RMB] Lock a Bank Security Door behind you.
===========================================================================--]]

AddCSLuaFile()

SWEP.PrintName       = "Bank Keycard"
SWEP.Author          = "TbMg's Country Collection"
SWEP.Category        = "TbMg's Country Collection"
SWEP.Instructions    = "[LMB] Swipe on Bank Keycard Slot / Back Door to Unlock • [RMB] Re-lock Bank Door"
SWEP.Purpose         = "High-clearance Bank of TBMG security keycard that unlocks the locked bank back door and staff doors."

SWEP.Spawnable       = true
SWEP.AdminOnly       = false

SWEP.Slot            = 5
SWEP.SlotPos         = 8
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
    self:NetworkVar("Float", 0, "LastSwipeTime")
end

function SWEP:Initialize()
    self:SetHoldType(self.HoldType)
    self:SetColor(Color(255, 255, 255, 255))
end

function SWEP:Deploy()
    self:SetHoldType(self.HoldType)
    self:SetNextPrimaryFire(CurTime() + 0.3)
    self:SetNextSecondaryFire(CurTime() + 0.3)
    return true
end

function SWEP:PrimaryAttack()
    local owner = self:GetOwner()
    if not IsValid(owner) or not owner:IsPlayer() then return end

    local now = CurTime()
    self:SetNextPrimaryFire(now + 0.55)
    if self.SetLastSwipeTime then self:SetLastSwipeTime(now) end
    owner:SetAnimation(PLAYER_ATTACK1)

    if not SERVER then return end

    local tr = util.TraceLine({
        start  = owner:EyePos(),
        endpos = owner:EyePos() + owner:GetAimVector() * 115,
        filter = owner,
    })

    local ent = tr.Entity
    if IsValid(ent) and ent:GetClass() == "ent_tbmg_keycard_reader" and ent.SwipeKeycard then
        ent:SwipeKeycard(owner, false)
        return
    end

    -- Also allow swiping directly on a bank security door if standing near its reader!
    if IsValid(ent) and TBMG_BANK_HEIST and TBMG_BANK_HEIST.TryKeycardOnDoor then
        if TBMG_BANK_HEIST.TryKeycardOnDoor(owner, ent, false) then
            return
        end
    end

    -- Check nearest keycard reader within 95u in front of player
    if TBMG_BANK_HEIST and TBMG_BANK_HEIST.FindNearestReader then
        local reader = TBMG_BANK_HEIST.FindNearestReader(tr.HitPos, 72)
        if IsValid(reader) and reader.SwipeKeycard then
            reader:SwipeKeycard(owner, false)
            return
        end
    end

    self:EmitSound("buttons/lightswitch2.wav", 65, 118)
end

function SWEP:SecondaryAttack()
    local owner = self:GetOwner()
    if not IsValid(owner) or not owner:IsPlayer() then return end

    local now = CurTime()
    self:SetNextSecondaryFire(now + 0.55)
    if self.SetLastSwipeTime then self:SetLastSwipeTime(now) end

    if not SERVER then return end
    local tr = util.TraceLine({
        start  = owner:EyePos(),
        endpos = owner:EyePos() + owner:GetAimVector() * 115,
        filter = owner,
    })
    local ent = tr.Entity
    if IsValid(ent) and ent:GetClass() == "ent_tbmg_keycard_reader" and ent.SwipeKeycard then
        ent:SwipeKeycard(owner, true)
        return
    end
    if IsValid(ent) and TBMG_BANK_HEIST and TBMG_BANK_HEIST.TryKeycardOnDoor then
        TBMG_BANK_HEIST.TryKeycardOnDoor(owner, ent, true)
    end
end

if CLIENT then
    local SelectIconMat = Material("entities/weapon_tbmg_keycard.png", "noclamp smooth")
    function SWEP:DrawWeaponSelection(x, y, wide, tall, alpha)
        local size = math.min(wide, tall) - 8
        local ix = x + math.floor((wide - size) * 0.5)
        local iy = y + math.floor((tall - size) * 0.5)
        surface.SetDrawColor(255, 255, 255, alpha)
        surface.SetMaterial(SelectIconMat)
        surface.DrawTexturedRect(ix, iy, size, size)
    end

    local InvisMat = CreateMaterial("tbmg_keycard_invis_v1", "UnlitGeneric", {
        ["$basetexture"] = "color/white",
        ["$alpha"]       = "0",
        ["$translucent"] = "1",
    })
    local CardMat = CreateMaterial("tbmg_keycard_sculpt_v1", "UnlitGeneric", {
        ["$basetexture"] = "color/white",
        ["$vertexcolor"] = "1",
        ["$nocull"]      = "1",
    })

    local MESH = nil
    local function EnsureMesh()
        if MESH then return MESH end
        local PAL = {
            whiteCard  = { 236, 240, 246 }, -- Pearl-white RFID security badge body
            crimsonBar = { 196,  32,  38 }, -- High-clearance security header bar
            navyTrim   = {  24,  48,  92 }, -- Bank of TBMG navy footer accent
            goldChip   = { 228, 184,  58 }, -- Gold smart RFID chip
            magStripe  = {  22,  24,  28 }, -- Magnetic swipe stripe on back
            slotDark   = {  38,  42,  48 }, -- Lanyard punch slot
            ledGreen   = {  72, 255, 138 }, -- RFID indicator dot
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
            local mul = 0.48 + math.pow(d1, 1.05) * 0.54 + d2
            return math.Clamp(math.floor(col[1] * mul + spec * 210), 0, 255),
                   math.Clamp(math.floor(col[2] * mul + spec * 215), 0, 255),
                   math.Clamp(math.floor(col[3] * mul + spec * 225), 0, 255),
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

        -- Flat credit/keycard proportions (width 4.8, height 3.0, thin 0.14)
        AddBox(-2.4, 2.4, -0.07, 0.07, -1.5, 1.5, PAL.whiteCard, 0.45)
        -- Crimson BANK SECURITY header stripe on front (-Y facing player)
        AddBox(-2.36, 2.36, -0.09, -0.06, 0.85, 1.44, PAL.crimsonBar, 0.35)
        -- Navy lower bank security footer strip
        AddBox(-2.36, 2.36, -0.09, -0.06, -1.44, -1.06, PAL.navyTrim, 0.35)
        -- Embossed gold RFID chip
        AddBox(-1.85, -0.95, -0.10, -0.06, -0.12, 0.56, PAL.goldChip, 0.85)
        -- Photo badge silhouette & RFID status dot
        AddBox(0.95, 2.05, -0.09, -0.06, -0.65, 0.65, PAL.navyTrim, 0.35)
        AddBox(-1.95, -1.62, -0.10, -0.06, -0.78, -0.52, PAL.ledGreen, 0, true)
        -- Lanyard hole slot on top edge
        AddBox(-0.45, 0.45, -0.09, 0.09, 1.12, 1.28, PAL.slotDark, 0.1)
        -- Dark magnetic swipe stripe on back (+Y)
        AddBox(-2.38, 2.38, 0.06, 0.095, 0.55, 1.15, PAL.magStripe, 0.25)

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
        local dt = CurTime() - ((self.GetLastSwipeTime and self:GetLastSwipeTime()) or 0)
        local swipe = (dt >= 0 and dt < 0.42) and math.sin((dt / 0.42) * math.pi) or 0
        local rAng = Angle(ang.p - swipe * 12, ang.y + swipe * 8, ang.r)
        local rPos = pos + ang:Forward() * (swipe * 8.5) + ang:Up() * (swipe * 1.4)
        return rPos, rAng
    end

    function SWEP:PreDrawViewModel()
        render.SetBlend(0)
        render.MaterialOverride(InvisMat)
        render.OverrideDepthEnable(true, false)
    end

    hook.Add("PreDrawPlayerHands", "TBMG_Keycard_RestoreHands", function(hands, vm, ply, wep)
        if IsValid(wep) and wep:GetClass() == "weapon_tbmg_keycard" then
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

        local off = Matrix()
        off:Translate(Vector(4.6, -1.6, 0.6))
        off:Rotate(Angle(-14, -78, 175))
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

    function SWEP:DrawHUD()
        local owner = self:GetOwner()
        if not IsValid(owner) then return end
        local tr = util.TraceLine({
            start  = owner:EyePos(),
            endpos = owner:EyePos() + owner:GetAimVector() * 115,
            filter = owner,
        })
        if tr.Hit and IsValid(tr.Entity) and tr.Entity:GetClass() == "ent_tbmg_keycard_reader" then
            local sw, sh = ScrW(), ScrH()
            local msg = "BANK KEYCARD READER  •  [LMB] SWIPE TO UNLOCK  |  [RMB] LOCK"
            surface.SetFont("DermaDefaultBold")
            local tw = surface.GetTextSize(msg)
            local bw = tw + 28
            draw.RoundedBox(6, math.floor((sw - bw) * 0.5), sh - 120, bw, 30, Color(14, 18, 24, 215))
            draw.SimpleText(msg, "DermaDefaultBold", sw * 0.5, sh - 105, Color(120, 255, 165), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
    end
end
