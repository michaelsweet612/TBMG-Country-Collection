--[[===========================================================================
    Lockpick (`weapon_tbmg_lockpick`) — Tactical Steel Pick & Tension Wrench
    ---------------------------------------------------------------------------
    Part of "TbMg's Country Collection" (Q -> Weapons -> TbMg's Country Collection).
      • Studio-shaded procedural 3D IMesh steel Hook Pick (right hand) &
        L-shaped Tension Wrench (left hand) held naturally with `c_hands`.
      • Default mode (`tbmg_lockpick_minigame 0` — OFF by default in Hold-C ->
        TBMG Settings): Look at a locked door and press [LMB]. Your hands reach
        up to the lock, visibly pick the pins with metallic clicks, and unlock
        the door automatically!
      • Optional Pin Minigame (`tbmg_lockpick_minigame 1` in Hold-C Context
        Menu): Sleek 5-pin tumbler cutaway where you press [LMB] / [SPACE] as
        each brass pin crosses the green shear line to set all 5 pins!
      • [RMB] Quick-locks an unlocked door.
===========================================================================--]]

AddCSLuaFile()

CreateConVar("tbmg_lockpick_minigame", "0", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Enable the 5-pin lockpicking minigame for the Lockpick tool (0 = OFF [default: automatic hand-pick unlock], 1 = ON).", 0, 1)

if SERVER then
    util.AddNetworkString("TBMG_Lockpick_StartMini")
    util.AddNetworkString("TBMG_Lockpick_Result")
end

SWEP.PrintName       = "Lockpick"
SWEP.Author          = "TbMg's Country Collection"
SWEP.Category        = "TbMg's Country Collection"
SWEP.Instructions    = "[LMB] Unlock Locked Door (Hands pick lock automatically; optional Pin Minigame in Hold-C -> TBMG Settings) • [RMB] Lock Door"
SWEP.Purpose         = "Tactical stainless-steel hook pick and tension wrench for quietly unlocking doors."

SWEP.Spawnable       = true
SWEP.AdminOnly       = false

SWEP.Slot            = 5
SWEP.SlotPos         = 6
SWEP.DrawAmmo        = false
SWEP.DrawCrosshair   = true
SWEP.DrawWeaponInfoBox = false
SWEP.BounceWeaponIcon  = false
SWEP.AutoSwitchTo    = false
SWEP.AutoSwitchFrom  = false

SWEP.ViewModel       = "models/weapons/c_smg1.mdl"
SWEP.WorldModel      = "models/weapons/w_crowbar.mdl"
SWEP.ViewModelFOV    = 68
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

local PICK_RANGE = 98
local AUTO_PICK_DURATION = 2.25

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

function SWEP:Deploy()
    self:SetHoldType(self.HoldType)
    self:SetNextPrimaryFire(CurTime() + 0.35)
    self:SetNextSecondaryFire(CurTime() + 0.35)
    if SERVER then
        self._PickToken = (self._PickToken or 0) + 1
        self._PickDoor = nil
        if self.SetPicking then self:SetPicking(false) end
    end
    return true
end

function SWEP:CancelPicking()
    if SERVER then
        self._PickToken = (self._PickToken or 0) + 1
        self._PickDoor = nil
        if self.SetPicking then self:SetPicking(false) end
    end
end

function SWEP:Holster()
    self:CancelPicking()
    if CLIENT then
        if self.CloseMinigame then self:CloseMinigame() end
        local owner = self:GetOwner()
        if IsValid(owner) then
            local vm = owner:GetViewModel()
            if IsValid(vm) and self.ResetPickBones then
                self:ResetPickBones(vm)
            end
        end
    end
    return true
end

function SWEP:OnRemove()
    self:Holster()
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

local function UnlockDoorClean(door, ply)
    if not IsValid(door) then return end
    door.TBMG_PlayerLocked = false
    door:Fire("Unlock")
    door:EmitSound("doors/door_latch3.wav", 78, 108)
    if IsValid(ply) and ply:IsPlayer() then
        if TBMG_NotifyEvent then
            TBMG_NotifyEvent(ply, "[Lockpick] Door UNLOCKED quietly!")
        else
            ply:PrintMessage(HUD_PRINTCENTER, "Door UNLOCKED!")
        end
    end
end

function SWEP:PrimaryAttack()
    local owner = self:GetOwner()
    if not IsValid(owner) or not owner:IsPlayer() then return end

    local now = CurTime()
    self:SetNextPrimaryFire(now + 0.35)

    -- If already picking, ignore repeat clicks (minigame handles LMB on client)
    if self.GetPicking and self:GetPicking() then return end

    if not SERVER then return end

    local door = FindTargetDoor(owner)
    if not IsValid(door) then
        self:EmitSound("buttons/lightswitch2.wav", 60, 90)
        return
    end

    local cv = GetConVar("tbmg_lockpick_minigame")
    local useMinigame = cv and cv:GetBool() or false

    self._PickToken = (self._PickToken or 0) + 1
    local tok = self._PickToken
    self._PickDoor = door
    if self.SetPicking then self:SetPicking(true) end
    if self.SetPickStartTime then self:SetPickStartTime(now) end
    owner:SetAnimation(PLAYER_ATTACK1)

    if useMinigame then
        if self.SetPickEndTime then self:SetPickEndTime(now + 45) end
        net.Start("TBMG_Lockpick_StartMini")
            net.WriteEntity(self)
            net.WriteEntity(door)
        net.Send(owner)
        door:EmitSound("buttons/lightswitch2.wav", 70, 118)
        return
    end

    -- DEFAULT MODE (Minigame OFF): Hands reach to the door, pick pins visibly, and unlock automatically!
    if self.SetPickEndTime then self:SetPickEndTime(now + AUTO_PICK_DURATION) end
    door:EmitSound("buttons/lightswitch2.wav", 70, 116)

    local wepRef = self
    local clickTimes = { 0.42, 0.88, 1.32, 1.78 }
    for idx, dt in ipairs(clickTimes) do
        timer.Simple(dt, function()
            if not IsValid(wepRef) or not IsValid(owner) or not owner:Alive() or not IsValid(door) then return end
            if wepRef._PickToken ~= tok then return end
            if owner:GetPos():DistToSqr(door:WorldSpaceCenter()) > (PICK_RANGE + 55) * (PICK_RANGE + 55) then
                wepRef:CancelPicking()
                return
            end
            door:EmitSound("buttons/lightswitch2.wav", 72, 108 + idx * 9)
        end)
    end

    timer.Simple(AUTO_PICK_DURATION, function()
        if not IsValid(wepRef) or not IsValid(owner) or not owner:Alive() or not IsValid(door) then return end
        if wepRef._PickToken ~= tok then return end
        if owner:GetPos():DistToSqr(door:WorldSpaceCenter()) > (PICK_RANGE + 65) * (PICK_RANGE + 65) then
            wepRef:CancelPicking()
            return
        end
        wepRef:CancelPicking()
        UnlockDoorClean(door, owner)
    end)
end

function SWEP:SecondaryAttack()
    local owner = self:GetOwner()
    if not IsValid(owner) or not owner:IsPlayer() then return end
    self:SetNextSecondaryFire(CurTime() + 0.5)

    if not SERVER then return end
    if self.GetPicking and self:GetPicking() then
        self:CancelPicking()
        return
    end

    local door = FindTargetDoor(owner)
    if not IsValid(door) then return end
    door.TBMG_PlayerLocked = true
    door:Fire("Close")
    door:Fire("Lock")
    door:EmitSound("doors/door_latch1.wav", 76, 94)
    if TBMG_NotifyEvent then
        TBMG_NotifyEvent(owner, "[Lockpick] Door LOCKED.")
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
        or owner:GetPos():DistToSqr(door:WorldSpaceCenter()) > (PICK_RANGE + 65) * (PICK_RANGE + 65) then
        self:CancelPicking()
    end
end

if SERVER then
    net.Receive("TBMG_Lockpick_Result", function(_, ply)
        local wep = net.ReadEntity()
        local door = net.ReadEntity()
        local success = net.ReadBool()
        if not (IsValid(ply) and ply:Alive() and IsValid(wep) and wep:GetClass() == "weapon_tbmg_lockpick") then return end
        if wep:GetOwner() ~= ply then return end

        wep:CancelPicking()
        if success and IsValid(door) and DOOR_CLASSES[door:GetClass()]
            and ply:GetPos():DistToSqr(door:WorldSpaceCenter()) <= (PICK_RANGE + 75) * (PICK_RANGE + 75) then
            UnlockDoorClean(door, ply)
        end
    end)
end

-- ============================================================================
-- CLIENT: STUDIO-SHADED 3D METAL HOOK PICK & TENSION WRENCH + OPTIONAL MINIGAME
-- ============================================================================
if CLIENT then
    local SelectIconMat = Material("entities/weapon_tbmg_lockpick.png", "noclamp smooth")
    function SWEP:DrawWeaponSelection(x, y, wide, tall, alpha)
        local size = math.min(wide, tall) - 8
        local ix = x + math.floor((wide - size) * 0.5)
        local iy = y + math.floor((tall - size) * 0.5)
        surface.SetDrawColor(255, 255, 255, alpha)
        surface.SetMaterial(SelectIconMat)
        surface.DrawTexturedRect(ix, iy, size, size)
    end

    local InvisMat = CreateMaterial("tbmg_lockpick_invis_v1", "UnlitGeneric", {
        ["$basetexture"] = "color/white",
        ["$alpha"]       = "0",
        ["$translucent"] = "1",
    })
    local PickMat = CreateMaterial("tbmg_lockpick_sculpt_v1", "UnlitGeneric", {
        ["$basetexture"] = "color/white",
        ["$vertexcolor"] = "1",
        ["$nocull"]      = "1",
    })

    -- Natural two-handed c_hands pose: Left hand holds Tension Wrench, Right hand holds Steel Hook Pick!
    local PICK_BONE_MODS = {
        ["ValveBiped.base"]             = { scale = Vector(0.009, 0.009, 0.009), pos = Vector(0, 0, 0), angle = Angle(0, 0, 0) },
        ["ValveBiped.Bip01_L_UpperArm"] = { scale = Vector(1, 1, 1), pos = Vector(2.5, 4.5, -2.5), angle = Angle(-8, 12, 8) },
        ["ValveBiped.Bip01_L_Forearm"]  = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(6, 12, -10) },
        ["ValveBiped.Bip01_L_Hand"]     = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(-6, -12, -32) },
        ["ValveBiped.Bip01_R_UpperArm"] = { scale = Vector(1, 1, 1), pos = Vector(2.5, -4.5, -2.2), angle = Angle(6, -12, -8) },
        ["ValveBiped.Bip01_R_Forearm"]  = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(-6, -8, 12) },
        ["ValveBiped.Bip01_R_Hand"]     = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(8, 10, 34) },
        -- Pinching grip on both tools!
        ["ValveBiped.Bip01_L_Finger0"]  = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(14, -18, 0) },
        ["ValveBiped.Bip01_L_Finger1"]  = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, -48, 0) },
        ["ValveBiped.Bip01_L_Finger11"] = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, -58, 0) },
        ["ValveBiped.Bip01_L_Finger2"]  = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, -68, 0) },
        ["ValveBiped.Bip01_L_Finger3"]  = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, -76, 0) },
        ["ValveBiped.Bip01_L_Finger4"]  = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, -78, 0) },
        ["ValveBiped.Bip01_R_Finger0"]  = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(-14, -18, 0) },
        ["ValveBiped.Bip01_R_Finger1"]  = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, -44, 0) },
        ["ValveBiped.Bip01_R_Finger11"] = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, -52, 0) },
        ["ValveBiped.Bip01_R_Finger2"]  = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, -64, 0) },
        ["ValveBiped.Bip01_R_Finger3"]  = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, -74, 0) },
        ["ValveBiped.Bip01_R_Finger4"]  = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, -78, 0) },
    }

    function SWEP:ResetPickBones(vm)
        if not IsValid(vm) then return end
        local n = vm:GetBoneCount() or 0
        for i = 0, n - 1 do
            vm:ManipulateBoneScale(i, Vector(1, 1, 1))
            vm:ManipulateBonePosition(i, Vector(0, 0, 0))
            vm:ManipulateBoneAngles(i, Angle(0, 0, 0))
        end
    end

    -- Studio-shaded IMesh builder for Hook Pick (right hand) & L-Shaped Tension Wrench (left hand)
    local PICK_MESHES = nil
    local function EnsurePickMeshes()
        if PICK_MESHES then return PICK_MESHES end

        local PAL = {
            steelBright = { 188, 198, 210 }, -- Polished spring-steel hook pick & tension bar
            steelMid    = { 132, 142, 154 }, -- Brushed steel handle tang & rivets
            gripMatte   = {  24,  28,  34 }, -- Slim ergonomic dark polymer pick handle
            gripAccent  = {  52, 128, 212 }, -- Subtle tactical blue grip band
        }

        local KEY_DIR  = Vector(0.32, 0.56, 0.76):GetNormalized()
        local FILL_DIR = Vector(-0.52, -0.46, 0.42):GetNormalized()
        local VIEW_DIR = Vector(-0.66, 0.42, 0.40):GetNormalized()
        local HALF_KEY = (KEY_DIR + VIEW_DIR):GetNormalized()

        local function ShadeVert(col, norm, specBoost)
            local n = norm:GetNormalized()
            local d1 = math.Clamp(n:Dot(KEY_DIR) * 0.5 + 0.5, 0, 1)
            local d2 = math.max(0, n:Dot(FILL_DIR)) * 0.28
            local spec = (specBoost and specBoost > 0) and (math.pow(math.max(0, n:Dot(HALF_KEY)), 18) * specBoost) or 0
            local mul = 0.46 + math.pow(d1, 1.1) * 0.56 + d2
            return math.Clamp(math.floor(col[1] * mul + spec * 218), 0, 255),
                   math.Clamp(math.floor(col[2] * mul + spec * 224), 0, 255),
                   math.Clamp(math.floor(col[3] * mul + spec * 234), 0, 255),
                   255
        end

        local function PushTri(tris, p1, n1, p2, n2, p3, n3, col, spec)
            local r1, g1, b1, a1 = ShadeVert(col, n1, spec)
            local r2, g2, b2, a2 = ShadeVert(col, n2, spec)
            local r3, g3, b3, a3 = ShadeVert(col, n3, spec)
            tris[#tris + 1] = { p1, n1, r1, g1, b1, a1, p2, n2, r2, g2, b2, a2, p3, n3, r3, g3, b3, a3 }
        end

        local function PushQuad(tris, p1, p2, p3, p4, n, col, spec)
            PushTri(tris, p1, n, p2, n, p3, n, col, spec)
            PushTri(tris, p1, n, p3, n, p4, n, col, spec)
        end

        local function AddBox(tris, x0, x1, y0, y1, z0, z1, col, spec)
            local p000, p100 = Vector(x0, y0, z0), Vector(x1, y0, z0)
            local p110, p010 = Vector(x1, y1, z0), Vector(x0, y1, z0)
            local p001, p101 = Vector(x0, y0, z1), Vector(x1, y0, z1)
            local p111, p011 = Vector(x1, y1, z1), Vector(x0, y1, z1)
            PushQuad(tris, p001, p101, p111, p011, Vector( 0,  0,  1), col, spec)
            PushQuad(tris, p010, p110, p100, p000, Vector( 0,  0, -1), col, spec)
            PushQuad(tris, p100, p110, p111, p101, Vector( 1,  0,  0), col, spec)
            PushQuad(tris, p010, p000, p001, p011, Vector(-1,  0,  0), col, spec)
            PushQuad(tris, p010, p011, p111, p110, Vector( 0,  1,  0), col, spec)
            PushQuad(tris, p100, p101, p001, p000, Vector( 0, -1,  0), col, spec)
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

        -- 1. Stainless Steel Hook Pick (+X = forward tip)
        local pick = {}
        -- Flat matte-polymer handle with blue accent collar & steel rivets
        AddBox(pick, -4.4, 1.4, -0.22, 0.22, -0.44, 0.44, PAL.gripMatte, 0.24)
        AddBox(pick,  0.6, 1.35, -0.24, 0.24, -0.46, 0.46, PAL.gripAccent, 0.35)
        AddBox(pick, -3.4, -3.0, -0.26, 0.26, -0.14, 0.14, PAL.steelMid, 0.78)
        AddBox(pick, -1.2, -0.8, -0.26, 0.26, -0.14, 0.14, PAL.steelMid, 0.78)
        -- Thin tapered polished spring-steel shaft
        AddBox(pick, 1.4, 5.4, -0.08, 0.08, -0.22, 0.22, PAL.steelBright, 0.92)
        AddBox(pick, 5.4, 7.6, -0.07, 0.07, -0.12, 0.12, PAL.steelBright, 0.95)
        -- Classic curved lockpick hook tip lifting pins up!
        AddBox(pick, 7.35, 7.95, -0.07, 0.07, 0.08, 0.56, PAL.steelBright, 0.96)
        AddBox(pick, 7.65, 8.20, -0.07, 0.07, 0.36, 0.64, PAL.steelBright, 0.96)

        -- 2. L-Shaped Spring-Steel Tension Wrench (+X = forward into keyhole)
        local wrench = {}
        AddBox(wrench, -3.8, 3.4, -0.10, 0.10, -0.24, 0.24, PAL.steelBright, 0.90)
        AddBox(wrench, -3.6, -0.6, -0.14, 0.14, -0.32, 0.32, PAL.steelMid, 0.75)
        -- 90-degree bent torsion blade tip that inserts into the bottom of the keyhole
        AddBox(wrench, 3.2, 5.6, -0.10, 0.10, -0.20, 0.20, PAL.steelBright, 0.92)
        AddBox(wrench, 5.3, 5.85, -0.95, 0.10, -0.18, 0.18, PAL.steelBright, 0.95)

        PICK_MESHES = {
            pick   = Compile(pick),
            wrench = Compile(wrench),
        }
        return PICK_MESHES
    end

    -- Hands physically reach forward to the lock & actively jiggle/turn when picking!
    local ReachLerp = 0
    function SWEP:GetViewModelPosition(pos, ang)
        local picking = (self.GetPicking and self:GetPicking()) or false
        ReachLerp = Lerp(FrameTime() * 9, ReachLerp, picking and 1 or 0)
        local now = CurTime()

        local jiggleX = picking and (math.sin(now * 26) * 0.55) or 0
        local jiggleZ = picking and (math.sin(now * 19 + 1.1) * 0.45) or 0
        local torqueRoll = picking and (math.sin(now * 6.5) * 6.5) or 0

        local rAng = Angle(ang.p - ReachLerp * 5 + jiggleZ * 2, ang.y, ang.r + torqueRoll)
        local rPos = pos + ang:Forward() * (ReachLerp * 6.8 + jiggleX) + ang:Up() * (-1.5 + ReachLerp * 2.2 + jiggleZ)
        return rPos, rAng
    end

    function SWEP:PreDrawViewModel(vm)
        if IsValid(vm) then
            local picking = (self.GetPicking and self:GetPicking()) or false
            local now = CurTime()
            for boneName, mod in pairs(PICK_BONE_MODS) do
                local idx = vm:LookupBone(boneName)
                if idx then
                    local extraPos = Vector(0, 0, 0)
                    local extraAng = Angle(0, 0, 0)
                    if picking then
                        if boneName == "ValveBiped.Bip01_R_Hand" then
                            -- Active raking / pin-lifting motion on the Hook Pick hand!
                            extraAng = Angle(math.sin(now * 28) * 14, math.cos(now * 22) * 8, 0)
                            extraPos = Vector(math.sin(now * 24) * 0.8, 0, math.sin(now * 18) * 0.6)
                        elseif boneName == "ValveBiped.Bip01_L_Hand" then
                            -- Subtle twisting torque on the Tension Wrench hand!
                            extraAng = Angle(0, 0, math.sin(now * 7.5) * 12)
                        end
                    end
                    vm:ManipulateBoneScale(idx, mod.scale)
                    vm:ManipulateBonePosition(idx, mod.pos + extraPos)
                    vm:ManipulateBoneAngles(idx, mod.angle + extraAng)
                end
            end
        end
        render.SetBlend(0)
        render.MaterialOverride(InvisMat)
        render.OverrideDepthEnable(true, false)
    end

    hook.Add("PreDrawPlayerHands", "TBMG_Lockpick_RestoreHands", function(hands, vm, ply, wep)
        if IsValid(wep) and wep:GetClass() == "weapon_tbmg_lockpick" then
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
        local meshes = EnsurePickMeshes()
        if not meshes then return end

        render.SetMaterial(PickMat)
        render.SetColorModulation(1, 1, 1)

        -- Right Hand: Brushed Stainless Steel Hook Pick
        local bR = vm:LookupBone("ValveBiped.Bip01_R_Hand")
        local mR = bR and vm:GetBoneMatrix(bR)
        if mR then
            local off = Matrix()
            off:Translate(Vector(4.2, -1.0, -0.3))
            off:Rotate(Angle(-8, 12, 0))
            cam.PushModelMatrix(mR * off)
                meshes.pick:Draw()
            cam.PopModelMatrix()
        end

        -- Left Hand: L-Shaped Steel Tension Wrench
        local bL = vm:LookupBone("ValveBiped.Bip01_L_Hand")
        local mL = bL and vm:GetBoneMatrix(bL)
        if mL then
            local off = Matrix()
            off:Translate(Vector(4.0, 1.0, -0.3))
            off:Rotate(Angle(-6, -14, 180))
            cam.PushModelMatrix(mL * off)
                meshes.wrench:Draw()
            cam.PopModelMatrix()
        end
    end

    function SWEP:DrawWorldModel()
        local meshes = EnsurePickMeshes()
        if not meshes then return end
        local owner = self:GetOwner()
        local m = Matrix()
        if IsValid(owner) then
            local bR = owner:LookupBone("ValveBiped.Bip01_R_Hand")
            local mR = bR and owner:GetBoneMatrix(bR)
            if mR then
                local off = Matrix()
                off:Translate(Vector(3.8, -0.8, -0.2))
                off:Rotate(Angle(0, 10, 0))
                m = mR * off
            end
        else
            m:Translate(self:GetPos() + Vector(0, 0, 2))
            m:Rotate(self:GetAngles())
        end
        render.SetMaterial(PickMat)
        render.SetColorModulation(1, 1, 1)
        cam.PushModelMatrix(m)
            meshes.pick:Draw()
        cam.PopModelMatrix()
    end

    -- ========================================================================
    -- OPTIONAL 5-PIN TUMBLER LOCKPICKING MINIGAME (ONLY WHEN CONVAR == 1!)
    -- ========================================================================
    local Mini = {
        active   = false,
        wep      = nil,
        door     = nil,
        curPin   = 1,
        pins     = {},
        wasDown  = false,
        flashMsg = "",
        flashCol = Color(255, 255, 255),
        flashEnd = 0,
    }

    function SWEP:CloseMinigame()
        Mini.active = false
        Mini.wep = nil
        Mini.door = nil
    end

    net.Receive("TBMG_Lockpick_StartMini", function()
        local wep = net.ReadEntity()
        local door = net.ReadEntity()
        if not (IsValid(wep) and IsValid(door)) then return end

        Mini.active = true
        Mini.wep = wep
        Mini.door = door
        Mini.curPin = 1
        Mini.wasDown = true
        Mini.flashMsg = "HIT [LMB] OR [SPACE] WHEN PIN CROSSES THE GREEN SHEAR LINE!"
        Mini.flashCol = Color(130, 245, 175)
        Mini.flashEnd = CurTime() + 3.0
        Mini.pins = {}
        for i = 1, 5 do
            Mini.pins[i] = {
                set   = false,
                pos   = math.Rand(0.15, 0.85),
                dir   = (i % 2 == 0) and 1 or -1,
                speed = 1.15 + i * 0.22,
            }
        end
    end)

    function SWEP:DrawHUD()
        local owner = self:GetOwner()
        if not IsValid(owner) then return end
        local sw, sh = ScrW(), ScrH()
        local now = CurTime()

        -- 1. Optional Pin Minigame UI (only active when tbmg_lockpick_minigame == 1)
        if Mini.active and Mini.wep == self then
            if not IsValid(Mini.door) or owner:GetPos():DistToSqr(Mini.door:WorldSpaceCenter()) > (PICK_RANGE + 75) * (PICK_RANGE + 75) then
                Mini.active = false
                net.Start("TBMG_Lockpick_Result")
                    net.WriteEntity(self)
                    net.WriteEntity(Mini.door or NULL)
                    net.WriteBool(false)
                net.SendToServer()
                return
            end

            -- Cancel on Right Click
            if input.IsMouseDown(MOUSE_RIGHT) then
                Mini.active = false
                surface.PlaySound("buttons/lightswitch2.wav")
                net.Start("TBMG_Lockpick_Result")
                    net.WriteEntity(self)
                    net.WriteEntity(Mini.door)
                    net.WriteBool(false)
                net.SendToServer()
                return
            end

            -- Update active pin bobbing
            local p = Mini.pins[Mini.curPin]
            local ft = math.Clamp(FrameTime(), 0.001, 0.05)
            if p and not p.set then
                p.pos = p.pos + p.dir * p.speed * ft
                if p.pos >= 0.94 then p.pos = 0.94 p.dir = -1 end
                if p.pos <= 0.06 then p.pos = 0.06 p.dir =  1 end
            end

            -- Handle pin hit input ([LMB] or [SPACE])
            local down = input.IsMouseDown(MOUSE_LEFT) or input.IsKeyDown(KEY_SPACE)
            if down and not Mini.wasDown and p then
                local distFromShear = math.abs(p.pos - 0.5)
                if distFromShear <= 0.14 then
                    p.set = true
                    p.pos = 0.5
                    surface.PlaySound("buttons/button15.wav")
                    Mini.curPin = Mini.curPin + 1
                    if Mini.curPin > 5 then
                        Mini.active = false
                        net.Start("TBMG_Lockpick_Result")
                            net.WriteEntity(self)
                            net.WriteEntity(Mini.door)
                            net.WriteBool(true)
                        net.SendToServer()
                        return
                    else
                        Mini.flashMsg = string.format("PIN %d SET! (%d / 5)", Mini.curPin - 1, 5)
                        Mini.flashCol = Color(110, 255, 165)
                        Mini.flashEnd = now + 1.2
                    end
                else
                    surface.PlaySound("physics/metal/metal_box_impact_soft2.wav")
                    p.pos = 0.12
                    p.dir = 1
                    Mini.flashMsg = "MISSED SHEAR LINE — TRY AGAIN!"
                    Mini.flashCol = Color(255, 115, 85)
                    Mini.flashEnd = now + 1.0
                end
            end
            Mini.wasDown = down

            -- Draw sleek 5-Pin Cutaway Cylinder Panel
            local boxW, boxH = 420, 210
            local bx, by = math.floor((sw - boxW) * 0.5), math.floor((sh - boxH) * 0.5)
            draw.RoundedBox(10, bx, by, boxW, boxH, Color(14, 18, 24, 238))
            surface.SetDrawColor(95, 195, 255, 210)
            surface.DrawOutlinedRect(bx, by, boxW, boxH, 2)

            draw.SimpleText("LOCKPICKING TUMBLER  •  HIT [LMB] / [SPACE] ON GREEN LINE", "DermaDefaultBold", bx + boxW * 0.5, by + 16, Color(165, 220, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

            local trackTop = by + 44
            local trackH = 114
            local shearY = trackTop + math.floor(trackH * 0.5)

            -- Glowing Green Shear Line Band
            surface.SetDrawColor(55, 235, 125, 42)
            surface.DrawRect(bx + 26, shearY - 14, boxW - 52, 28)
            surface.SetDrawColor(85, 255, 145, 225)
            surface.DrawRect(bx + 26, shearY - 1, boxW - 52, 2)

            -- Draw 5 brass tumbler pin shafts
            for i = 1, 5 do
                local pin = Mini.pins[i]
                local px = bx + 54 + (i - 1) * 78
                local isActive = (i == Mini.curPin)

                -- Pin chamber slot
                draw.RoundedBox(4, px - 14, trackTop, 28, trackH, Color(24, 28, 36, 255))
                if isActive then
                    surface.SetDrawColor(255, 210, 75, 220)
                    surface.DrawOutlinedRect(px - 15, trackTop - 1, 30, trackH + 2, 2)
                end

                local pinY = trackTop + math.floor(pin.pos * (trackH - 22))
                local pinCol = pin.set and Color(85, 245, 145) or (isActive and Color(245, 198, 62) or Color(156, 132, 72))
                draw.RoundedBox(4, px - 10, pinY, 20, 22, pinCol)
                surface.SetDrawColor(255, 245, 210, 200)
                surface.DrawRect(px - 8, pinY + 10, 16, 2)
            end

            local subMsg = (now < Mini.flashEnd) and Mini.flashMsg or "[RMB] CANCEL"
            local subCol = (now < Mini.flashEnd) and Mini.flashCol or Color(175, 185, 200)
            draw.SimpleText(subMsg, "DermaDefaultBold", bx + boxW * 0.5, by + boxH - 22, subCol, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            return
        end

        -- 2. Default Automatic Unlock Progress Bar (when picking with minigame OFF)
        local picking = (self.GetPicking and self:GetPicking()) or false
        if picking then
            local st = (self.GetPickStartTime and self:GetPickStartTime()) or now
            local en = (self.GetPickEndTime and self:GetPickEndTime()) or (now + 1)
            local frac = math.Clamp((now - st) / math.max(0.05, en - st), 0, 1)
            local bw, bh = 280, 38
            local bx, by = math.floor((sw - bw) * 0.5), sh - 132
            draw.RoundedBox(6, bx, by, bw, bh, Color(14, 18, 24, 225))
            draw.SimpleText("PICKING DOOR LOCK...", "DermaDefaultBold", sw * 0.5, by + 11, Color(130, 225, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            draw.RoundedBox(3, bx + 14, by + 23, bw - 28, 8, Color(34, 42, 54, 255))
            draw.RoundedBox(3, bx + 14, by + 23, math.floor((bw - 28) * frac), 8, Color(85, 235, 155, 255))
            return
        end

        -- 3. Subtle prompt when looking at a door
        local door = FindTargetDoor(owner)
        if IsValid(door) then
            local msg = "DOOR READY  •  [LMB] PICK LOCK  |  [RMB] LOCK DOOR"
            surface.SetFont("DermaDefaultBold")
            local tw = surface.GetTextSize(msg)
            local bw = tw + 28
            draw.RoundedBox(6, math.floor((sw - bw) * 0.5), sh - 120, bw, 30, Color(14, 18, 24, 210))
            draw.SimpleText(msg, "DermaDefaultBold", sw * 0.5, sh - 105, Color(140, 220, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
    end
end
