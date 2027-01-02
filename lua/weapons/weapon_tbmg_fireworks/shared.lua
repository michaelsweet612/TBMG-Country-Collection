AddCSLuaFile()

-- The Fireworks Launcher: fires rockets that go off in a big coloured burst. Has a little sight.
SWEP.PrintName     = "Fireworks Launcher"
SWEP.Author        = "TbMg's Country Collection"
SWEP.Category      = "TbMg's Country Collection"
SWEP.Instructions  = "[LMB] Fire a firework.  [RMB] Look through the sight."
SWEP.Spawnable     = true
SWEP.AdminOnly     = false
SWEP.Slot          = 4
SWEP.SlotPos       = 6
SWEP.ViewModel     = "models/weapons/c_rpg.mdl"
SWEP.WorldModel    = "models/weapons/w_rocket_launcher.mdl"
SWEP.UseHands      = true
SWEP.HoldType      = "rpg"
SWEP.DrawCrosshair = false
SWEP.IconOverride  = "entities/weapon_tbmg_fireworks.png"

SWEP.Primary.ClipSize    = 1
SWEP.Primary.DefaultClip = 1
SWEP.Primary.Automatic   = false
SWEP.Primary.Ammo        = "RPG_Round"
SWEP.Secondary.ClipSize    = -1
SWEP.Secondary.DefaultClip = -1
SWEP.Secondary.Automatic   = false
SWEP.Secondary.Ammo        = "none"

function SWEP:SetupDataTables() self:NetworkVar("Bool", 0, "Sighting") end

function SWEP:Initialize() self:SetHoldType(self.HoldType) end

function SWEP:Deploy()
    self:SendWeaponAnim(ACT_VM_DRAW)
    return true
end

function SWEP:Holster()
    self:SetSighting(false)
    return true
end

function SWEP:PrimaryAttack()
    local owner = self:GetOwner()
    if not IsValid(owner) or self:Clip1() <= 0 then return end
    self:SetNextPrimaryFire(CurTime() + 1.0)
    self:TakePrimaryAmmo(1)
    self:SendWeaponAnim(ACT_VM_PRIMARYATTACK)
    owner:SetAnimation(PLAYER_ATTACK1)
    self:EmitSound("weapons/rpg/rocketfire1.wav", 75, 140)
    if SERVER then
        local rocket = ents.Create("ent_tbmg_firework")
        if IsValid(rocket) then
            rocket:SetPos(owner:GetShootPos() + owner:GetAimVector() * 40 - Vector(0, 0, 4))
            rocket:SetAngles(owner:EyeAngles())
            rocket:SetOwner(owner)
            rocket.Shooter = owner
            rocket:Spawn()
            local phys = rocket:GetPhysicsObject()
            if IsValid(phys) then
                phys:SetVelocity(owner:GetAimVector() * 1500)
            end
        end
    end
    owner:ViewPunch(Angle(-2, 0, 0))
    timer.Simple(0.9, function()
        if IsValid(self) and IsValid(owner) and owner:GetActiveWeapon() == self then
            self:SendWeaponAnim(ACT_VM_RELOAD)
            self:SetNextPrimaryFire(CurTime() + 1.4)
        end
    end)
    timer.Simple(1.5, function()
        if IsValid(self) and SERVER then self:SetClip1(1) end
    end)
end

function SWEP:SecondaryAttack()
    if not IsFirstTimePredicted() then return end
    self:SetSighting(not self:GetSighting())
    self:SetNextSecondaryFire(CurTime() + 0.25)
end

function SWEP:TranslateFOV(fov)
    return self:GetSighting() and fov * 0.6 or fov
end

function SWEP:AdjustMouseSensitivity()
    return self:GetSighting() and 0.6 or nil
end

function SWEP:Reload() end

if CLIENT then
    -- the little sight: a ring, a dot and short ticks
    function SWEP:DrawHUD()
        local x, y = ScrW() / 2, ScrH() / 2
        local r = self:GetSighting() and 26 or 15
        local col = Color(255, 90, 210, 230)
        surface.SetDrawColor(col)
        surface.DrawCircle(x, y, r, col.r, col.g, col.b, col.a)
        surface.DrawRect(x - 1, y - 1, 3, 3)
        surface.DrawRect(x - r - 8, y, 8, 1)
        surface.DrawRect(x + r, y, 8, 1)
        surface.DrawRect(x, y - r - 8, 1, 8)
        surface.DrawRect(x, y + r, 1, 8)
    end
end
