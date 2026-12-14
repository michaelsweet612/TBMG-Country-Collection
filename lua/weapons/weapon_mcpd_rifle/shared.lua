--[[===========================================================================
    MCPD SWAT Rifle (`weapon_mcpd_rifle`)
    ---------------------------------------------------------------------------
    Part of "TbMg's Country Collection" (Q -> Weapons).
    The blacked-out assault rifle MCPD SWAT carry. 30 rounds, full auto, uses
    SMG ammo. The gun model is in cl_tbmg_swat_rifle.lua and is drawn over the
    hidden stock shotgun model.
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
    if self.SetReloadStart then self:SetReloadStart(0) end
    return true
end

function SWEP:Holster()
    if self.SetReloadStart then self:SetReloadStart(0) end     -- putting it away drops the reload
    return true
end

function SWEP:SetupDataTables()
    self:NetworkVar("Float", 0, "ReloadStart")            -- when this magazine swap began, 0 = not reloading
end

local RELOAD_TIME = 2.1                                   -- matches TBMG_SWATGRIP.RELOAD_TIME

local function Reloading(self)
    local start = self.GetReloadStart and self:GetReloadStart() or 0
    return start > 0 and CurTime() - start < RELOAD_TIME
end

function SWEP:PrimaryAttack(npcShootPos, npcShootDir)
    local owner = self:GetOwner()
    if not IsValid(owner) then return end
    local isPly = owner:IsPlayer()
    if isPly and Reloading(self) then return end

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

-- A magazine swap of our own: the borrowed shotgun model only knows how to push in shells, which left
-- the gun tipped up afterwards. The gun stays level; the hands and magazine are moved by cl_tbmg_swat_grip.
function SWEP:Reload()
    local owner = self:GetOwner()
    if not IsValid(owner) or not owner:IsPlayer() then return end
    if Reloading(self) or self:Clip1() >= self.Primary.ClipSize or owner:GetAmmoCount(self.Primary.Ammo) <= 0 then return end
    self:SetReloadStart(CurTime())
    self:SetNextPrimaryFire(CurTime() + RELOAD_TIME)
    owner:SetAnimation(PLAYER_RELOAD)
    self:EmitSound("weapons/smg1/smg1_reload.wav", 72, 90)
end

function SWEP:Think()
    if (self.GetReloadStart and self:GetReloadStart() or 0) <= 0 or Reloading(self) then return end
    local owner = self:GetOwner()
    if not IsValid(owner) then return end
    local take = math.min(self.Primary.ClipSize - self:Clip1(), owner:GetAmmoCount(self.Primary.Ammo))
    if take > 0 then
        self:SetClip1(self:Clip1() + take)
        owner:RemoveAmmo(take, self.Primary.Ammo)
    end
    self:SetReloadStart(0)
end

if CLIENT then
    local InvisMat = CreateMaterial("tbmg_swat_rifle_invis_v1", "UnlitGeneric", {
        ["$basetexture"] = "color/white",
        ["$alpha"]       = "0",
        ["$translucent"] = "1",
    })

    local function DrawRifle(wep, matrix, mag)
        TBMG_SWATGUN.Draw(TBMG_SWATGUN.Kick(wep, matrix), mag)
    end

    --- where the magazine is right now: nil = in the gun, false = out of sight, else how far it has moved
    local function Magazine(wep)
        local t = TBMG_SWATGRIP and TBMG_SWATGRIP.ReloadAge(wep)
        if not t then return nil end
        local _, at = TBMG_SWATGRIP.Reload(t)
        return at or false
    end

    -- the gun slides up into view for the swap, without tipping
    function SWEP:GetViewModelPosition(pos, ang)
        local t = TBMG_SWATGRIP and TBMG_SWATGRIP.ReloadAge(self)
        if t then
            local _, _, lift = TBMG_SWATGRIP.Reload(t)
            pos = pos - ang:Right() * lift[1] + ang:Up() * lift[2] + ang:Forward() * lift[3]
        end
        return pos, ang
    end

    local function RestoreRender()
        render.OverrideDepthEnable(false, false)
        render.MaterialOverride(nil)
        render.SetBlend(1)
    end

    -- the stock shotgun still animates, it just isn't seen
    function SWEP:PreDrawViewModel()
        local hands = LocalPlayer():GetHands()
        if TBMG_SWATGRIP and IsValid(hands) then TBMG_SWATGRIP.WatchHands(hands) end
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
        if mat then DrawRifle(self, mat * TBMG_SWATGUN.ViewMatrix(), Magazine(self)) end
    end

    function SWEP:DrawWorldModel()
        local owner = self:GetOwner()
        if IsValid(owner) then
            if TBMG_SWATGRIP then TBMG_SWATGRIP.Watch(owner) end      -- the support hand takes its grip
            local bone = owner:LookupBone("ValveBiped.Bip01_R_Hand")
            local mat = bone and owner:GetBoneMatrix(bone)
            if mat then
                DrawRifle(self, mat * TBMG_SWATGUN.HandMatrix())
                return
            end
        end
        local lying = Matrix()
        lying:Translate(self:GetPos() + Vector(0, 0, 3))
        lying:Rotate(self:GetAngles())
        DrawRifle(self, lying)
    end
end
