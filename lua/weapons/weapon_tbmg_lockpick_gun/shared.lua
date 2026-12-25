--[[===========================================================================
    Pick Lock Gun (`weapon_tbmg_lockpick_gun`) — Rapid Automatic Snap-Pick Gun
    ---------------------------------------------------------------------------
    Part of "TbMg's Country Collection" (Q -> Weapons -> TbMg's Country Collection).
      • Studio-shaded procedural 3D IMesh Tactical Electric/Snap Lockpick Gun:
          - Ergonomic dark polymer pistol grip & brushed stainless trigger
          - Machined matte-charcoal & anodized tactical-blue electric chassis
          - Glowing green power LED, knurled brass collet, & rapidly vibrating
            stainless-steel needle pick blade at the nozzle!
      • NO MINIGAME — always fast automatic door unlocking!
      • [LMB] Rapidly snaps/picks & unlocks any locked door in ~0.95s!
      • [RMB] Quick-locks an unlocked door.
===========================================================================--]]

AddCSLuaFile()

SWEP.PrintName       = "Pick Lock Gun"
SWEP.Author          = "TbMg's Country Collection"
SWEP.Category        = "TbMg's Country Collection"
SWEP.Instructions    = "[LMB] Rapid Automatic Door Unlock (No Minigame!) • [RMB] Lock Door"
SWEP.Purpose         = "Tactical automatic lockpick snap-gun that unlocks locked doors rapidly with no minigame."

SWEP.Spawnable       = true
SWEP.AdminOnly       = false

SWEP.Slot            = 5
SWEP.SlotPos         = 7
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
SWEP.HoldType        = "pistol"

SWEP.Primary.ClipSize      = -1
SWEP.Primary.DefaultClip   = -1
SWEP.Primary.Automatic     = false
SWEP.Primary.Ammo          = "none"

SWEP.Secondary.ClipSize    = -1
SWEP.Secondary.DefaultClip = -1
SWEP.Secondary.Automatic   = false
SWEP.Secondary.Ammo        = "none"

local DOOR_CLASSES = {
    prop_door_rotating = true,
    func_door_rotating = true,
    func_door          = true,
}

local PICK_RANGE    = 104
local GUN_PICK_TIME = 0.95

function SWEP:SetupDataTables()
    self:NetworkVar("Bool",  0, "Picking")
    self:NetworkVar("Float", 0, "PickStartTime")
    self:NetworkVar("Float", 1, "PickEndTime")
end

function SWEP:Initialize()
    self:SetHoldType(self.HoldType)
    self:SetColor(Color(255, 255, 255, 255))
    self._PickToken = 0
end

function SWEP:CancelPicking()
    if SERVER then
        self._PickToken = (self._PickToken or 0) + 1
        self._PickDoor = nil
        if self.SetPicking then self:SetPicking(false) end
    end
end

function SWEP:Deploy()
    self:SetHoldType(self.HoldType)
    self:SetNextPrimaryFire(CurTime() + 0.35)
    self:SetNextSecondaryFire(CurTime() + 0.35)
    self:CancelPicking()
    return true
end

function SWEP:Holster()
    self:CancelPicking()
    return true
end

local function FindTargetDoor(owner)
    if not IsValid(owner) then return nil end
    local tr = util.TraceLine({
        start  = owner:EyePos(),
        endpos = owner:EyePos() + owner:GetAimVector() * PICK_RANGE,
        filter = owner,
    })
    if tr.Hit and IsValid(tr.Entity) and DOOR_CLASSES[tr.Entity:GetClass()] then
        return tr.Entity
    end
    return nil
end

function SWEP:PrimaryAttack()
    local owner = self:GetOwner()
    if not IsValid(owner) or not owner:IsPlayer() then return end

    local now = CurTime()
    self:SetNextPrimaryFire(now + 0.35)
    if self.GetPicking and self:GetPicking() then return end
    if not SERVER then return end

    local door = FindTargetDoor(owner)
    if not IsValid(door) then
        self:EmitSound("buttons/button15.wav", 68, 145)
        return
    end

    self._PickToken = (self._PickToken or 0) + 1
    local tok = self._PickToken
    self._PickDoor = door
    if self.SetPicking then self:SetPicking(true) end
    if self.SetPickStartTime then self:SetPickStartTime(now) end
    if self.SetPickEndTime then self:SetPickEndTime(now + GUN_PICK_TIME) end
    owner:SetAnimation(PLAYER_ATTACK1)

    -- Rapid electric snap-gun bursts!
    door:EmitSound("buttons/blip1.wav", 74, 150)
    local wepRef = self
    for idx, dt in ipairs({ 0.16, 0.34, 0.52, 0.70 }) do
        timer.Simple(dt, function()
            if not IsValid(wepRef) or not IsValid(owner) or not owner:Alive() or not IsValid(door) then return end
            if wepRef._PickToken ~= tok then return end
            if owner:GetPos():DistToSqr(door:WorldSpaceCenter()) > (PICK_RANGE + 60) * (PICK_RANGE + 60) then
                wepRef:CancelPicking()
                return
            end
            door:EmitSound("weapons/smg1/switch_single.wav", 74, 130 + idx * 8)
        end)
    end

    timer.Simple(GUN_PICK_TIME, function()
        if not IsValid(wepRef) or not IsValid(owner) or not owner:Alive() or not IsValid(door) then return end
        if wepRef._PickToken ~= tok then return end
        if owner:GetPos():DistToSqr(door:WorldSpaceCenter()) > (PICK_RANGE + 70) * (PICK_RANGE + 70) then
            wepRef:CancelPicking()
            return
        end
        wepRef:CancelPicking()
        door.TBMG_PlayerLocked = false
        door:Fire("Unlock")
        door:EmitSound("doors/door_latch3.wav", 80, 114)
        if TBMG_NotifyEvent then
            TBMG_NotifyEvent(owner, "[Pick Lock Gun] Door UNLOCKED!")
        else
            owner:PrintMessage(HUD_PRINTCENTER, "Door UNLOCKED!")
        end
    end)
end

function SWEP:SecondaryAttack()
    local owner = self:GetOwner()
    if not IsValid(owner) or not owner:IsPlayer() then return end
    self:SetNextSecondaryFire(CurTime() + 0.45)
    if not SERVER then return end

    local door = FindTargetDoor(owner)
    if not IsValid(door) then return end
    self:CancelPicking()
    door.TBMG_PlayerLocked = true
    door:Fire("Close")
    door:Fire("Lock")
    door:EmitSound("doors/door_latch1.wav", 76, 96)
    if TBMG_NotifyEvent then
        TBMG_NotifyEvent(owner, "[Pick Lock Gun] Door LOCKED.")
    else
        owner:PrintMessage(HUD_PRINTCENTER, "Door LOCKED")
    end
end

function SWEP:Think()
    if not SERVER then return end
    if not (self.GetPicking and self:GetPicking()) then return end
    local owner = self:GetOwner()
    local door = self._PickDoor
    if not IsValid(owner) or not owner:Alive() or not IsValid(door)
        or owner:GetPos():DistToSqr(door:WorldSpaceCenter()) > (PICK_RANGE + 70) * (PICK_RANGE + 70) then
        self:CancelPicking()
    end
end

-- ============================================================================
-- CLIENT: STUDIO-SHADED 3D TACTICAL PICK LOCK GUN (ELECTRIC SNAP-PICKER)
-- ============================================================================
if CLIENT then
    local SelectIconMat = Material("entities/weapon_tbmg_lockpick_gun.png", "noclamp smooth")
    function SWEP:DrawWeaponSelection(x, y, wide, tall, alpha)
        local size = math.min(wide, tall) - 8
        local ix = x + math.floor((wide - size) * 0.5)
        local iy = y + math.floor((tall - size) * 0.5)
        surface.SetDrawColor(255, 255, 255, alpha)
        surface.SetMaterial(SelectIconMat)
        surface.DrawTexturedRect(ix, iy, size, size)
    end

    local InvisMat = CreateMaterial("tbmg_pickgun_invis_v1", "UnlitGeneric", {
        ["$basetexture"] = "color/white",
        ["$alpha"]       = "0",
        ["$translucent"] = "1",
    })
    local GunMat = CreateMaterial("tbmg_pickgun_sculpt_v1", "UnlitGeneric", {
        ["$basetexture"] = "color/white",
        ["$vertexcolor"] = "1",
        ["$nocull"]      = "1",
    })

    local MESHES = nil
    local function EnsureMeshes()
        if MESHES then return MESHES end

        local PAL = {
            chassis     = {  38,  44,  52 }, -- Matte dark anodized body
            blueAccent  = {  36, 108, 198 }, -- Tactical anodized SWAT blue top cover
            gripRubber  = {  18,  20,  24 }, -- Knurled rubber pistol handle
            gripRib     = {  32,  36,  42 }, -- Grip grooves
            steelBright = { 184, 194, 208 }, -- Stainless steel snap trigger & oscillating needle blade
            brassCollet = { 212, 172,  66 }, -- Knurled brass locking collet chuck
            darkVent    = {  16,  18,  22 }, -- Motor cooling slots
            ledGreen    = {  72, 255, 138 }, -- Power ready LED
        }

        local KEY_DIR  = Vector(0.32, 0.56, 0.76):GetNormalized()
        local FILL_DIR = Vector(-0.52, -0.46, 0.42):GetNormalized()
        local VIEW_DIR = Vector(-0.66, 0.42, 0.40):GetNormalized()
        local HALF_KEY = (KEY_DIR + VIEW_DIR):GetNormalized()

        local function ShadeVert(col, norm, specBoost, emissive)
            if emissive then return col[1], col[2], col[3], 255 end
            local n = norm:GetNormalized()
            local d1 = math.Clamp(n:Dot(KEY_DIR) * 0.5 + 0.5, 0, 1)
            local d2 = math.max(0, n:Dot(FILL_DIR)) * 0.28
            local spec = (specBoost and specBoost > 0) and (math.pow(math.max(0, n:Dot(HALF_KEY)), 18) * specBoost) or 0
            local mul = 0.45 + math.pow(d1, 1.12) * 0.56 + d2
            return math.Clamp(math.floor(col[1] * mul + spec * 212), 0, 255),
                   math.Clamp(math.floor(col[2] * mul + spec * 218), 0, 255),
                   math.Clamp(math.floor(col[3] * mul + spec * 228), 0, 255),
                   255
        end

        local function PushTri(tris, p1, n1, p2, n2, p3, n3, col, spec, emissive)
            local r1, g1, b1, a1 = ShadeVert(col, n1, spec, emissive)
            local r2, g2, b2, a2 = ShadeVert(col, n2, spec, emissive)
            local r3, g3, b3, a3 = ShadeVert(col, n3, spec, emissive)
            tris[#tris + 1] = { p1, n1, r1, g1, b1, a1, p2, n2, r2, g2, b2, a2, p3, n3, r3, g3, b3, a3 }
        end

        local function PushQuad(tris, p1, p2, p3, p4, n, col, spec, emissive)
            PushTri(tris, p1, n, p2, n, p3, n, col, spec, emissive)
            PushTri(tris, p1, n, p3, n, p4, n, col, spec, emissive)
        end

        local function AddBox(tris, x0, x1, y0, y1, z0, z1, col, spec, emissive)
            local p000, p100 = Vector(x0, y0, z0), Vector(x1, y0, z0)
            local p110, p010 = Vector(x1, y1, z0), Vector(x0, y1, z0)
            local p001, p101 = Vector(x0, y0, z1), Vector(x1, y0, z1)
            local p111, p011 = Vector(x1, y1, z1), Vector(x0, y1, z1)
            PushQuad(tris, p001, p101, p111, p011, Vector( 0,  0,  1), col, spec, emissive)
            PushQuad(tris, p010, p110, p100, p000, Vector( 0,  0, -1), col, spec, emissive)
            PushQuad(tris, p100, p110, p111, p101, Vector( 1,  0,  0), col, spec, emissive)
            PushQuad(tris, p010, p000, p001, p011, Vector(-1,  0,  0), col, spec, emissive)
            PushQuad(tris, p010, p011, p111, p110, Vector( 0,  1,  0), col, spec, emissive)
            PushQuad(tris, p100, p101, p001, p000, Vector( 0, -1,  0), col, spec, emissive)
        end

        local function AddCylX(tris, x0, x1, cy, cz, r0, r1, sides, cap0, cap1, col, spec)
            local dx, dr = x1 - x0, r0 - r1
            local sLen = math.sqrt(dx * dx + dr * dr)
            local nxS = (sLen > 1e-5) and (dr / sLen) or 0
            local nrS = (sLen > 1e-5) and (dx / sLen) or 1
            local c0, c1 = Vector(x0, cy, cz), Vector(x1, cy, cz)
            for i = 0, sides - 1 do
                local a0, a1 = (i / sides) * math.pi * 2, ((i + 1) / sides) * math.pi * 2
                local ca0, sa0, ca1, sa1 = math.cos(a0), math.sin(a0), math.cos(a1), math.sin(a1)
                local p00, p01 = Vector(x0, cy + ca0 * r0, cz + sa0 * r0), Vector(x0, cy + ca1 * r0, cz + sa1 * r0)
                local p10, p11 = Vector(x1, cy + ca0 * r1, cz + sa0 * r1), Vector(x1, cy + ca1 * r1, cz + sa1 * r1)
                local na, nb = Vector(nxS, ca0 * nrS, sa0 * nrS):GetNormalized(), Vector(nxS, ca1 * nrS, sa1 * nrS):GetNormalized()
                PushTri(tris, p00, na, p01, nb, p11, nb, col, spec)
                PushTri(tris, p00, na, p11, nb, p10, na, col, spec)
                if cap0 then PushTri(tris, c0, Vector(-1, 0, 0), p01, Vector(-1, 0, 0), p00, Vector(-1, 0, 0), col, spec) end
                if cap1 then PushTri(tris, c1, Vector( 1, 0, 0), p10, Vector( 1, 0, 0), p11, Vector( 1, 0, 0), col, spec) end
            end
        end

        local function Compile(tris)
            local m = Mesh()
            mesh.Begin(m, MATERIAL_TRIANGLES, #tris)
            for i = 1, #tris do
                local t = tris[i]
                mesh.Position(t[1])  mesh.Normal(t[2])  mesh.TexCoord(0, 0, 0) mesh.Color(t[3],  t[4],  t[5],  t[6])  mesh.AdvanceVertex()
                mesh.Position(t[7])  mesh.Normal(t[8])  mesh.TexCoord(0, 1, 0) mesh.Color(t[9],  t[10], t[11], t[12]) mesh.AdvanceVertex()
                mesh.Position(t[13]) mesh.Normal(t[14]) mesh.TexCoord(0, 1, 1) mesh.Color(t[15], t[16], t[17], t[18]) mesh.AdvanceVertex()
            end
            mesh.End()
            return m
        end

        -- 1. PICK LOCK GUN BODY
        local body = {}
        -- Pistol grip with finger grooves
        AddBox(body, -1.6, 0.7, -0.58, 0.58, -4.4, -0.35, PAL.gripRubber, 0.20)
        for gz = -3.8, -1.0, 0.65 do
            AddBox(body, -1.66, 0.76, -0.62, 0.62, gz, gz + 0.28, PAL.gripRib, 0.24)
        end
        -- Trigger guard & long steel snap-gun trigger lever
        AddBox(body, 0.65, 3.4, -0.22, 0.22, -2.05, -1.75, PAL.chassis, 0.42)
        AddBox(body, 3.15, 3.45, -0.22, 0.22, -2.05, -0.45, PAL.chassis, 0.42)
        AddBox(body, 1.35, 1.85, -0.14, 0.14, -1.68, -0.42, PAL.steelBright, 0.80)
        -- Main machined electric pick-gun housing + tactical anodized blue top shroud
        AddBox(body, -2.2, 5.4, -0.78, 0.78, -0.45, 1.15, PAL.chassis, 0.48)
        AddBox(body, -1.8, 5.1, -0.72, 0.72,  1.12, 1.62, PAL.blueAccent, 0.62)
        -- Motor vent slots & glowing rear green power LED
        for vx = -0.8, 3.6, 0.72 do
            AddBox(body, vx, vx + 0.32, -0.82, 0.82, 0.05, 0.82, PAL.darkVent, 0.15)
        end
        AddBox(body, -2.26, -2.14, -0.24, 0.24, 0.72, 1.06, PAL.ledGreen, 0, true)
        -- Front stainless nozzle sleeve + knurled brass collet tension nut
        AddCylX(body, 5.4, 6.8, 0, 0.55, 0.54, 0.44, 14, true, true, PAL.steelBright, 0.82)
        AddCylX(body, 6.7, 7.6, 0, 0.55, 0.48, 0.42, 12, true, true, PAL.brassCollet, 0.86)
        AddCylX(body, 7.6, 8.2, 0, 0.55, 0.26, 0.22, 12, true, true, PAL.steelBright, 0.85)

        -- 2. RAPIDLY VIBRATING STAINLESS STEEL PICK NEEDLE BLADE (oscillates when active!)
        local needle = {}
        AddBox(needle, 8.1, 12.8, -0.06, 0.06, 0.46, 0.64, PAL.steelBright, 0.96)
        AddBox(needle, 12.6, 13.15, -0.06, 0.06, 0.58, 0.94, PAL.steelBright, 0.98)

        MESHES = {
            body   = Compile(body),
            needle = Compile(needle),
        }
        return MESHES
    end

    local ReachLerp = 0
    function SWEP:GetViewModelPosition(pos, ang)
        local picking = (self.GetPicking and self:GetPicking()) or false
        ReachLerp = Lerp(FrameTime() * 12, ReachLerp, picking and 1 or 0)
        local now = CurTime()
        local buzz = picking and (math.sin(now * 68) * 0.28) or 0
        local rAng = Angle(ang.p + buzz * 1.4, ang.y, ang.r)
        local rPos = pos + ang:Forward() * (ReachLerp * 6.5 + buzz) + ang:Up() * (ReachLerp * 1.2)
        return rPos, rAng
    end

    function SWEP:PreDrawViewModel()
        render.SetBlend(0)
        render.MaterialOverride(InvisMat)
        render.OverrideDepthEnable(true, false)
    end

    hook.Add("PreDrawPlayerHands", "TBMG_PickGun_RestoreHands", function(hands, vm, ply, wep)
        if IsValid(wep) and wep:GetClass() == "weapon_tbmg_lockpick_gun" then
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
        local meshes = EnsureMeshes()
        if not meshes then return end

        local bR = vm:LookupBone("ValveBiped.Bip01_R_Hand")
        local mR = bR and vm:GetBoneMatrix(bR)
        if not mR then return end

        local picking = (self.GetPicking and self:GetPicking()) or false
        local buzzX = picking and (math.sin(CurTime() * 75) * 0.55) or 0
        local buzzZ = picking and (math.cos(CurTime() * 62) * 0.28) or 0

        local off = Matrix()
        off:Translate(Vector(3.1, -1.25, -0.5))
        off:Rotate(Angle(-4, -2, 180))
        off:Scale(Vector(0.88, 0.88, 0.88))
        local baseMat = mR * off

        render.SetMaterial(GunMat)
        render.SetColorModulation(1, 1, 1)
        cam.PushModelMatrix(baseMat)
            meshes.body:Draw()
        cam.PopModelMatrix()

        local nOff = Matrix()
        nOff:Translate(Vector(buzzX, 0, buzzZ))
        cam.PushModelMatrix(baseMat * nOff)
            meshes.needle:Draw()
        cam.PopModelMatrix()
    end

    function SWEP:DrawWorldModel()
        local meshes = EnsureMeshes()
        if not meshes then return end
        local owner = self:GetOwner()
        local m = Matrix()
        if IsValid(owner) then
            local bR = owner:LookupBone("ValveBiped.Bip01_R_Hand")
            local mR = bR and owner:GetBoneMatrix(bR)
            if mR then
                local off = Matrix()
                off:Translate(Vector(3.2, -1.2, -0.4))
                off:Rotate(Angle(0, 0, 180))
                off:Scale(Vector(0.92, 0.92, 0.92))
                m = mR * off
            end
        else
            m:Translate(self:GetPos() + Vector(0, 0, 2.5))
            m:Rotate(self:GetAngles())
        end
        render.SetMaterial(GunMat)
        render.SetColorModulation(1, 1, 1)
        cam.PushModelMatrix(m)
            meshes.body:Draw()
            meshes.needle:Draw()
        cam.PopModelMatrix()
    end

    function SWEP:DrawHUD()
        local owner = self:GetOwner()
        if not IsValid(owner) then return end
        local sw, sh = ScrW(), ScrH()
        local now = CurTime()

        local picking = (self.GetPicking and self:GetPicking()) or false
        if picking then
            local st = (self.GetPickStartTime and self:GetPickStartTime()) or now
            local en = (self.GetPickEndTime and self:GetPickEndTime()) or (now + 0.5)
            local frac = math.Clamp((now - st) / math.max(0.05, en - st), 0, 1)
            local bw, bh = 280, 38
            local bx, by = math.floor((sw - bw) * 0.5), sh - 132
            draw.RoundedBox(6, bx, by, bw, bh, Color(14, 18, 24, 225))
            draw.SimpleText("SNAP-PICKING LOCK...", "DermaDefaultBold", sw * 0.5, by + 11, Color(110, 215, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            draw.RoundedBox(3, bx + 14, by + 23, bw - 28, 8, Color(34, 42, 54, 255))
            draw.RoundedBox(3, bx + 14, by + 23, math.floor((bw - 28) * frac), 8, Color(80, 200, 255, 255))
            return
        end

        local door = FindTargetDoor(owner)
        if IsValid(door) then
            local msg = "DOOR READY  •  [LMB] AUTO-UNLOCK WITH PICK LOCK GUN  |  [RMB] LOCK"
            surface.SetFont("DermaDefaultBold")
            local tw = surface.GetTextSize(msg)
            local bw = tw + 28
            draw.RoundedBox(6, math.floor((sw - bw) * 0.5), sh - 120, bw, 30, Color(14, 18, 24, 210))
            draw.SimpleText(msg, "DermaDefaultBold", sw * 0.5, sh - 105, Color(110, 215, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
    end
end
