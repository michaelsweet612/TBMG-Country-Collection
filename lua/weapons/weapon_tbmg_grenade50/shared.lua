AddCSLuaFile()

-- The $50 Grenade, a TbMg Company product. See ent_tbmg_grenade50.
SWEP.PrintName     = "$50 Grenade"
SWEP.Author        = "TbMg's Country Collection"
SWEP.Category      = "TbMg's Country Collection: Weapons"
SWEP.Instructions  = "[LMB] Throw.  [RMB] Lob it gently.  It blows up when it hits the ground, and then there are more of them."
SWEP.Spawnable     = true
SWEP.AdminOnly     = false
SWEP.Slot          = 4
SWEP.SlotPos       = 5
SWEP.ViewModel     = "models/weapons/c_grenade.mdl"
SWEP.WorldModel    = "models/weapons/w_grenade.mdl"
SWEP.UseHands      = true
SWEP.HoldType      = "grenade"
SWEP.DrawAmmo      = true
SWEP.DrawCrosshair = true

SWEP.Primary.ClipSize    = -1
SWEP.Primary.DefaultClip = 3
SWEP.Primary.Automatic   = false
SWEP.Primary.Ammo        = "grenade"
SWEP.Secondary.ClipSize    = -1
SWEP.Secondary.DefaultClip = -1
SWEP.Secondary.Automatic   = false
SWEP.Secondary.Ammo        = "none"

SWEP.IconOverride = "entities/weapon_tbmg_grenade50.png"

function SWEP:Initialize()
    self:SetHoldType(self.HoldType)
    self:SetMaterial("models/tbmg/grenade50/world")
end

-- the label is painted on the first-person grenade too
function SWEP:PreDrawViewModel(vm)
    if not self.ViewSub then
        local mats = vm:GetMaterials()
        for i, m in ipairs(mats) do
            if string.find(m, "grenade body", 1, true) then self.ViewSub = i - 1 end
        end
    end
    if self.ViewSub then vm:SetSubMaterial(self.ViewSub, "models/tbmg/grenade50/view") end
end

function SWEP:ViewModelDrawn(vm) if self.ViewSub then vm:SetSubMaterial(self.ViewSub, nil) end end

function SWEP:Deploy()
    self:SendWeaponAnim(ACT_VM_DRAW)
    return true
end

function SWEP:Throw(speed, lift)
    local owner = self:GetOwner()
    if not IsValid(owner) or owner:GetAmmoCount(self.Primary.Ammo) <= 0 then return end
    self:SetNextPrimaryFire(CurTime() + 1.4)
    self:SetNextSecondaryFire(CurTime() + 1.4)
    self:SendWeaponAnim(ACT_VM_THROW)
    owner:SetAnimation(PLAYER_ATTACK1)
    if not SERVER then return end
    timer.Simple(0.4, function()
        if not (IsValid(self) and IsValid(owner) and owner:Alive()) then return end
        local nade = ents.Create("ent_tbmg_grenade50")
        if not IsValid(nade) then return end
        nade:SetPos(owner:GetShootPos() + owner:GetAimVector() * 18 + owner:GetRight() * 6 - Vector(0, 0, 4))
        nade:SetAngles(owner:EyeAngles())
        nade:SetOwner(owner)
        nade.Thrower = owner
        nade:Spawn()
        local phys = nade:GetPhysicsObject()
        if IsValid(phys) then
            phys:SetVelocity(owner:GetAimVector() * speed + owner:GetVelocity() + Vector(0, 0, lift))
            phys:AddAngleVelocity(Vector(math.Rand(-300, 300), math.Rand(-300, 300), math.Rand(-300, 300)))
        end
        owner:RemoveAmmo(1, self.Primary.Ammo)
        owner:EmitSound("weapons/slam/throw.wav", 70, 100)
        if owner:GetAmmoCount(self.Primary.Ammo) <= 0 then
            timer.Simple(0.3, function() if IsValid(owner) and IsValid(self) then owner:StripWeapon(self:GetClass()) end end)
        else
            self:SendWeaponAnim(ACT_VM_DRAW)
        end
    end)
end

function SWEP:PrimaryAttack() self:Throw(900, 90) end

-- right button: a light underarm lob
function SWEP:SecondaryAttack() self:Throw(320, 40) end
