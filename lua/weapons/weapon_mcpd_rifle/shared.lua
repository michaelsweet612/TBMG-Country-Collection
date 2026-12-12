--[[===========================================================================
    MCPD SWAT Rifle (`weapon_mcpd_rifle`)
    ---------------------------------------------------------------------------
    Part of "TbMg's Country Collection" (Q -> Weapons).
    The blacked-out assault rifle MCPD SWAT carry. 30 rounds, full auto, uses
    SMG ammo. The gun is built in code and drawn over the hidden stock shotgun
    model, the same way the MCPD Beanbag Shotgun is.
===========================================================================--]]

AddCSLuaFile()

SWEP.PrintName       = "MCPD SWAT Rifle"
SWEP.Author          = "TbMg's Country Collection"
SWEP.Category        = "TbMg's Country Collection"
SWEP.Instructions    = "[LMB] Full auto • [R] Reload"
SWEP.Spawnable       = true
SWEP.AdminOnly       = false

SWEP.Slot            = 2
SWEP.SlotPos         = 4
SWEP.DrawAmmo        = true
SWEP.DrawCrosshair   = true
SWEP.AutoSwitchTo    = false
SWEP.AutoSwitchFrom  = false
SWEP.Weight          = 6

SWEP.ViewModel       = "models/weapons/c_shotgun.mdl"
SWEP.WorldModel      = "models/weapons/w_shotgun.mdl"
SWEP.ViewModelFOV    = 60
SWEP.UseHands        = true
SWEP.HoldType        = "ar2"

SWEP.Primary.ClipSize      = 30
SWEP.Primary.DefaultClip   = 120
SWEP.Primary.Automatic     = true
SWEP.Primary.Ammo          = "SMG1"

SWEP.Secondary.ClipSize    = -1
SWEP.Secondary.DefaultClip = -1
SWEP.Secondary.Automatic   = false
SWEP.Secondary.Ammo        = "none"

local function RegisterForNPCs()
    for _, v in pairs(list.Get("NPCUsableWeapons")) do
        if v.class == "weapon_mcpd_rifle" then return end
    end
    list.Add("NPCUsableWeapons", { class = "weapon_mcpd_rifle", title = "MCPD SWAT Rifle", category = "TbMg's Country Collection" })
end
RegisterForNPCs()

function SWEP:CanBePickedUpByNPCs() return true end
function SWEP:GetCapabilities() return bit.bor(CAP_WEAPON_RANGE_ATTACK1, CAP_INNATE_RANGE_ATTACK1) end
function SWEP:GetNPCBurstSettings() return 3, 6, 0.09 end
function SWEP:GetNPCRestTimes() return 0.35, 0.7 end
function SWEP:GetNPCBulletSpread() return 3 end

function SWEP:ApplyOwnerHoldType()
    local owner = self:GetOwner()
    -- metrocops have no rifle animations, so they hold it like a submachine gun
    if IsValid(owner) and owner:IsNPC() and owner:GetClass() == "npc_metropolice" then
        self:SetHoldType("smg")
    else
        self:SetHoldType("ar2")
    end
end

function SWEP:Initialize() self:ApplyOwnerHoldType() end
function SWEP:Equip() self:ApplyOwnerHoldType() end
function SWEP:OwnerChanged() self:ApplyOwnerHoldType() end

function SWEP:Deploy()
    self:ApplyOwnerHoldType()
    return true
end

function SWEP:PrimaryAttack(npcShootPos, npcShootDir)
    local owner = self:GetOwner()
    if not IsValid(owner) then return end
    local isPly = owner:IsPlayer()

    if self:Clip1() <= 0 then
        if isPly then
            self:EmitSound("weapons/pistol/pistol_empty.wav", 70)
            self:SetNextPrimaryFire(CurTime() + 0.25)
            self:Reload()
        else
            self:EmitSound("weapons/smg1/smg1_reload.wav", 74, 90)
            self:SetClip1(self.Primary.ClipSize)
            self:SetNextPrimaryFire(CurTime() + 1.6)
        end
        return
    end
    self:SetNextPrimaryFire(CurTime() + 0.09)

    local spread = isPly and 0.018 or 0.045
    owner:FireBullets({
        Num      = 1,
        Src      = npcShootPos or owner:GetShootPos(),
        Dir      = npcShootDir or owner:GetAimVector(),
        Spread   = Vector(spread, spread, 0),
        Damage   = isPly and 14 or 6,
        Force    = 4,
        Tracer   = 1,
        AmmoType = "SMG1",
    })
    self:EmitSound("weapons/ar2/fire1.wav", 90, 112, 1, CHAN_WEAPON)
    self:TakePrimaryAmmo(1)
    owner:MuzzleFlash()
    self:SetNWFloat("TBMG_Kick", CurTime())
    if isPly then
        owner:SetAnimation(PLAYER_ATTACK1)
        owner:ViewPunch(Angle(-0.5, math.Rand(-0.25, 0.25), 0))
    end
end

function SWEP:NPCShoot_Primary(shootPos, shootDir)
    if CurTime() < self:GetNextPrimaryFire() then return end
    self:PrimaryAttack(shootPos, shootDir)
end

function SWEP:SecondaryAttack() end

function SWEP:Reload()
    if self:Clip1() >= self.Primary.ClipSize then return end
    if self:DefaultReload(ACT_VM_RELOAD) then
        self:EmitSound("weapons/smg1/smg1_reload.wav", 72, 90)
    end
end

if CLIENT then
    local GunMat = CreateMaterial("tbmg_swat_rifle_v1", "UnlitGeneric", {
        ["$basetexture"] = "color/white",
        ["$vertexcolor"] = "1",
        ["$nocull"]      = "1",
    })
    local InvisMat = CreateMaterial("tbmg_swat_rifle_invis_v1", "UnlitGeneric", {
        ["$basetexture"] = "color/white",
        ["$alpha"]       = "0",
        ["$translucent"] = "1",
    })

    local BLACK, DARK, STEEL, TAN, GLASS = { 34, 36, 40 }, { 24, 25, 28 }, { 70, 74, 82 }, { 58, 54, 46 }, { 90, 200, 255 }

    -- +X muzzle, +Z up; the pistol grip sits where the right hand is
    local PARTS = {
        { -16.0,  -1.0, -1.0, 1.0, -1.4,  1.6, BLACK },  -- receiver
        {  -1.0,   8.0, -1.2, 1.2, -0.9,  1.4, TAN },    -- handguard
        {   8.0,  15.0, -0.4, 0.4,  0.0,  0.8, STEEL },  -- barrel
        {  14.0,  17.0, -0.65, 0.65, -0.25, 1.05, DARK },-- muzzle brake
        { -21.0, -16.0, -0.5, 0.5,  0.0,  1.1, STEEL },  -- stock tube
        { -23.5, -19.5, -0.9, 0.9, -2.6,  1.4, BLACK },  -- butt
        { -14.0, -11.8, -0.75, 0.75, -5.4, -1.4, DARK }, -- pistol grip
        {  -7.6,  -4.6, -0.6, 0.6, -4.6, -1.4, DARK },   -- magazine
        {  -6.8,  -3.8, -0.6, 0.6, -7.4, -4.6, DARK },
        { -15.0,   6.0, -0.55, 0.55, 1.6,  2.0, STEEL }, -- top rail
        {  -9.0,  -6.0, -0.75, 0.75, 2.0,  2.5, DARK },  -- sight mount
        {  -8.6,  -6.4, -0.75, -0.55, 2.5, 4.1, DARK },  -- sight sides and top
        {  -8.6,  -6.4,  0.55, 0.75, 2.5,  4.1, DARK },
        {  -8.6,  -6.4, -0.75, 0.75, 4.1,  4.4, DARK },
        {  -7.6,  -7.4, -0.12, 0.12, 3.1,  3.35, GLASS },-- aiming dot
        {   5.0,   5.8, -0.25, 0.25, 2.0,  3.8, BLACK }, -- front sight
        {   1.5,   5.5, -0.5, 0.5, -2.2, -0.9, BLACK },  -- hand stop
    }

    local FACES = {
        { Vector(0, 0, 1),  { 1, 0, 1 }, { 2, 0, 1 }, { 2, 1, 1 }, { 1, 1, 1 }, 1.15 },
        { Vector(0, 0, -1), { 1, 1, 0 }, { 2, 1, 0 }, { 2, 0, 0 }, { 1, 0, 0 }, 0.55 },
        { Vector(1, 0, 0),  { 2, 0, 0 }, { 2, 1, 0 }, { 2, 1, 1 }, { 2, 0, 1 }, 0.95 },
        { Vector(-1, 0, 0), { 1, 1, 0 }, { 1, 0, 0 }, { 1, 0, 1 }, { 1, 1, 1 }, 0.75 },
        { Vector(0, 1, 0),  { 1, 1, 0 }, { 1, 1, 1 }, { 2, 1, 1 }, { 2, 1, 0 }, 0.9 },
        { Vector(0, -1, 0), { 2, 0, 0 }, { 2, 0, 1 }, { 1, 0, 1 }, { 1, 0, 0 }, 0.82 },
    }

    local gunMesh
    local function EnsureMesh()
        if gunMesh then return gunMesh end
        gunMesh = Mesh()
        mesh.Begin(gunMesh, MATERIAL_TRIANGLES, #PARTS * 12)
        for _, p in ipairs(PARTS) do
            local col = p[7]
            for _, face in ipairs(FACES) do
                local shade = face[6]
                local corner = {}
                for i = 1, 4 do
                    local c = face[i + 1]
                    corner[i] = Vector(p[c[1]], p[3 + c[2]], p[5 + c[3]])
                end
                for _, i in ipairs({ 1, 2, 3, 1, 3, 4 }) do
                    mesh.Position(corner[i])
                    mesh.Normal(face[1])
                    mesh.TexCoord(0, 0, 0)
                    mesh.Color(math.min(255, col[1] * shade), math.min(255, col[2] * shade), math.min(255, col[3] * shade), 255)
                    mesh.AdvanceVertex()
                end
            end
        end
        mesh.End()
        return gunMesh
    end

    local VM_GUN = Matrix({
        { 0, 1, 0, 0 },
        { 0, 0, 1, 0 },
        { 1, 0, 0, 0 },
        { 0, 0, 0, 1 },
    })
    local WM_HAND = Matrix()
    WM_HAND:Translate(Vector(12.2, -1.35, -3.15))
    WM_HAND:Rotate(Angle(-11, 2, 180))
    WM_HAND:Scale(Vector(0.92, 0.92, 0.92))

    local function DrawRifle(wep, matrix)
        local kick = math.max(0, 0.07 - (CurTime() - wep:GetNWFloat("TBMG_Kick", 0))) * 18
        if kick > 0 then
            local back = Matrix()
            back:SetTranslation(Vector(-kick, 0, 0))
            matrix = matrix * back
        end
        local light = render.GetLightColor(matrix:GetTranslation())
        render.SetMaterial(GunMat)
        render.SetColorModulation(math.Clamp(0.45 + light.x, 0.45, 1.3), math.Clamp(0.45 + light.y, 0.45, 1.3), math.Clamp(0.47 + light.z, 0.47, 1.3))
        cam.PushModelMatrix(matrix)
            EnsureMesh():Draw()
        cam.PopModelMatrix()
        render.SetColorModulation(1, 1, 1)
    end

    local function RestoreRender()
        render.OverrideDepthEnable(false, false)
        render.MaterialOverride(nil)
        render.SetBlend(1)
    end

    -- the stock shotgun still animates, it just isn't seen
    function SWEP:PreDrawViewModel()
        render.SetBlend(0)
        render.MaterialOverride(InvisMat)
        render.OverrideDepthEnable(true, false)
    end

    hook.Add("PreDrawPlayerHands", "TBMG_SwatRifle_Hands", function(_, _, _, wep)
        if IsValid(wep) and wep:GetClass() == "weapon_mcpd_rifle" then RestoreRender() end
    end)

    function SWEP:PostDrawViewModel(vm)
        RestoreRender()
        local bone = IsValid(vm) and vm:LookupBone("ValveBiped.Gun")
        local mat = bone and vm:GetBoneMatrix(bone)
        if mat then DrawRifle(self, mat * VM_GUN) end
    end

    function SWEP:DrawWorldModel()
        local owner = self:GetOwner()
        if IsValid(owner) then
            local bone = owner:LookupBone("ValveBiped.Bip01_R_Hand")
            local mat = bone and owner:GetBoneMatrix(bone)
            if mat then
                DrawRifle(self, mat * WM_HAND)
                return
            end
        end
        local lying = Matrix()
        lying:Translate(self:GetPos() + Vector(0, 0, 3))
        lying:Rotate(self:GetAngles())
        DrawRifle(self, lying)
    end
end
