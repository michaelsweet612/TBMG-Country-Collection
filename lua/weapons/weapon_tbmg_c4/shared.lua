--[[===========================================================================
    Breaching C4 (Player-Usable Tactical SWAT Breaching Charge & Clacker)
    ---------------------------------------------------------------------------
    Part of "TbMg's Country Collection" (Q -> Weapons -> TbMg's Country Collection).
      • [LMB] Plant C4 charge onto any door, wall, floor, or prop (up to 96u).
      • [RMB] Trigger the handheld detonator clacker to blow all planted C4!
      • Instantly unlocks and blasts locked/barricaded doors violently wide open,
        shoving barricade props inward and dealing a heavy directional blast!
===========================================================================--]]

AddCSLuaFile()

game.AddAmmoType({
    name     = "TBMG_BreachingC4",
    dmgtype  = DMG_BLAST,
    tracer   = TRACER_NONE,
    plydmg   = 280,
    npcdmg   = 280,
    force    = 3200,
    maxcarry = 10,
})

SWEP.PrintName       = "Breaching C4"
SWEP.Author          = "TbMg's Country Collection"
SWEP.Category        = "TbMg's Country Collection"
SWEP.Instructions    = "[LMB] Plant C4 on Door/Wall • [RMB] Detonate Planted Charges • Unlocks & blasts doors wide open!"
SWEP.Purpose         = "Tactical SWAT breaching C4 charge with remote detonator. Sticks to doors and surfaces."

SWEP.Spawnable       = true
SWEP.AdminOnly       = false

SWEP.Slot            = 4
SWEP.SlotPos         = 7
SWEP.DrawAmmo        = true
SWEP.DrawCrosshair   = true
SWEP.AutoSwitchTo    = false
SWEP.AutoSwitchFrom  = false

SWEP.ViewModel       = "models/weapons/c_slam.mdl"
SWEP.WorldModel      = "models/weapons/w_slam.mdl"
SWEP.ViewModelFOV    = 62
SWEP.UseHands        = true
SWEP.HoldType        = "slam"

SWEP.Primary.ClipSize      = -1
SWEP.Primary.DefaultClip   = 4
SWEP.Primary.Automatic     = false
SWEP.Primary.Ammo          = "TBMG_BreachingC4"

SWEP.Secondary.ClipSize    = -1
SWEP.Secondary.DefaultClip = -1
SWEP.Secondary.Automatic   = false
SWEP.Secondary.Ammo        = "none"

if CLIENT then
    SWEP.WepSelectIcon = surface.GetTextureID("entities/weapon_tbmg_c4")
end

local DOOR_CLASSES = {
    prop_door_rotating = true,
    func_door_rotating = true,
    func_door          = true,
}

function SWEP:SetupDataTables()
    self:NetworkVar("Int", 0, "PlantedCount")
end

function SWEP:Initialize()
    self:SetHoldType(self.HoldType)
    self:SetColor(Color(255, 255, 255, 255))
end

function SWEP:SyncPlantedCount()
    if not SERVER then return end
    local owner = self:GetOwner()
    local list = IsValid(owner) and owner._TBMG_PlantedC4 or {}
    local clean = {}
    for _, ent in ipairs(list) do
        if IsValid(ent) and not ent.Detonated then
            clean[#clean + 1] = ent
        end
    end
    if IsValid(owner) then owner._TBMG_PlantedC4 = clean end
    if self.SetPlantedCount then
        self:SetPlantedCount(#clean)
    end
end

function SWEP:Deploy()
    self:SetHoldType(self.HoldType)
    self:SendWeaponAnim(ACT_SLAM_TRIPMINE_DRAW)
    self:SetNextPrimaryFire(CurTime() + 0.45)
    self:SetNextSecondaryFire(CurTime() + 0.35)
    if SERVER then self:SyncPlantedCount() end
    return true
end

function SWEP:PrimaryAttack()
    local owner = self:GetOwner()
    if not IsValid(owner) or not owner:IsPlayer() then return end
    if owner:GetAmmoCount(self.Primary.Ammo) <= 0 then
        if IsFirstTimePredicted() then
            self:EmitSound("buttons/button10.wav", 65, 110)
        end
        self:SetNextPrimaryFire(CurTime() + 0.4)
        return
    end

    local tr = util.TraceLine({
        start  = owner:EyePos(),
        endpos = owner:EyePos() + owner:GetAimVector() * 102,
        filter = owner,
    })

    if not tr.Hit or tr.HitSky then
        if IsFirstTimePredicted() then
            self:EmitSound("buttons/button10.wav", 65, 95)
        end
        self:SetNextPrimaryFire(CurTime() + 0.35)
        return
    end

    local now = CurTime()
    self:SetNextPrimaryFire(now + 0.85)
    self:SetNextSecondaryFire(now + 0.4)
    self:SendWeaponAnim(ACT_SLAM_TRIPMINE_ATTACH)
    owner:SetAnimation(PLAYER_ATTACK1)

    if IsFirstTimePredicted() then
        self:EmitSound("buttons/button17.wav", 80, 112)
        self:EmitSound("physics/plastic/plastic_box_impact_hard2.wav", 72, 108)
    end

    if not SERVER then return end

    local c4 = ents.Create("ent_tbmg_c4")
    if not IsValid(c4) then return end

    local ang = tr.HitNormal:Angle()
    ang:RotateAroundAxis(ang:Right(), -90)
    c4:SetPos(tr.HitPos + tr.HitNormal * 2.2)
    c4:SetAngles(ang)
    c4:SetOwner(owner)
    c4.Planter = owner
    c4.SurfaceNormal = tr.HitNormal
    c4:Spawn()

    if IsValid(tr.Entity) and not tr.Entity:IsWorld() then
        if DOOR_CLASSES[tr.Entity:GetClass()] then
            c4.AttachedDoor = tr.Entity
            c4:SetParent(tr.Entity)
        elseif tr.Entity:GetClass() == "prop_physics" or tr.Entity:GetClass() == "prop_physics_multiplayer" then
            c4:SetParent(tr.Entity)
        end
    end

    owner:RemoveAmmo(1, self.Primary.Ammo)
    owner._TBMG_PlantedC4 = owner._TBMG_PlantedC4 or {}
    owner._TBMG_PlantedC4[#owner._TBMG_PlantedC4 + 1] = c4
    self:SyncPlantedCount()

    -- Switch to detonator pose
    local wepRef = self
    timer.Simple(0.32, function()
        if IsValid(wepRef) and IsValid(owner) and owner:GetActiveWeapon() == wepRef then
            wepRef:SendWeaponAnim(ACT_SLAM_DETONATOR_IDLE)
        end
    end)
end

function SWEP:SecondaryAttack()
    local owner = self:GetOwner()
    if not IsValid(owner) or not owner:IsPlayer() then return end

    local now = CurTime()
    self:SetNextSecondaryFire(now + 0.65)
    self:SetNextPrimaryFire(now + 0.5)

    local count = (self.GetPlantedCount and self:GetPlantedCount()) or 0
    if SERVER then
        self:SyncPlantedCount()
        count = (self.GetPlantedCount and self:GetPlantedCount()) or 0
    end

    if count <= 0 then
        if IsFirstTimePredicted() then
            self:EmitSound("buttons/button10.wav", 65, 95)
        end
        return
    end

    self:SendWeaponAnim(ACT_SLAM_DETONATOR_DETONATE)
    owner:SetAnimation(PLAYER_ATTACK1)
    if IsFirstTimePredicted() then
        self:EmitSound("buttons/button15.wav", 78, 130)
    end

    if not SERVER then return end

    local toBlow = {}
    for _, ent in ipairs(owner._TBMG_PlantedC4 or {}) do
        if IsValid(ent) and not ent.Detonated then
            ent:SetNWBool("TBMG_C4Triggered", true)
            toBlow[#toBlow + 1] = ent
        end
    end

    for idx, c4 in ipairs(toBlow) do
        local delay = 0.22 + (idx - 1) * 0.08
        timer.Simple(delay, function()
            if IsValid(c4) and not c4.Detonated then
                c4:Detonate(owner)
            end
        end)
    end
end

function SWEP:Reload()
    self:SecondaryAttack()
end

if CLIENT then
    function SWEP:DrawHUD()
        local owner = self:GetOwner()
        if not IsValid(owner) then return end
        local planted = (self.GetPlantedCount and self:GetPlantedCount()) or 0
        local tr = util.TraceLine({
            start  = owner:EyePos(),
            endpos = owner:EyePos() + owner:GetAimVector() * 102,
            filter = owner,
        })
        local onDoor = tr.Hit and IsValid(tr.Entity) and DOOR_CLASSES[tr.Entity:GetClass()]
        local sw, sh = ScrW(), ScrH()
        local y = sh - 122

        local text
        local col
        if planted > 0 then
            text = string.format("BREACHING C4 ARMED (%d)  •  [RMB] DETONATE  |  [LMB] PLANT ANOTHER", planted)
            col = Color(255, 115, 65)
        elseif onDoor then
            text = "DOOR TARGETED  •  [LMB] PLANT BREACHING C4"
            col = Color(255, 205, 70)
        elseif tr.Hit and not tr.HitSky then
            text = "[LMB] PLANT BREACHING C4  •  [RMB] DETONATE"
            col = Color(220, 228, 238)
        else
            text = "MOVE CLOSER TO A DOOR OR WALL TO PLANT C4"
            col = Color(165, 175, 190)
        end

        surface.SetFont("DermaDefaultBold")
        local tw = surface.GetTextSize(text)
        local bw = tw + 28
        draw.RoundedBox(6, math.floor((sw - bw) * 0.5), y, bw, 30, Color(14, 18, 24, 210))
        draw.SimpleText(text, "DermaDefaultBold", sw * 0.5, y + 15, col, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end
end
