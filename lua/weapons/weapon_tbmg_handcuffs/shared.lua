--[[===========================================================================
    Handcuffs SWEP (`weapon_tbmg_handcuffs`)
    ---------------------------------------------------------------------------
    Part of "TbMg's Country Collection" (Q -> Weapons).
      • Stand BEHIND someone with the cuffs out and press [E] (or left click).
        They are cuffed and you are holding them straight away.
      • While holding: [LMB] take to jail, [RMB] teleport them where you aim,
        [R] uncuff, [E] let go (press [E] on them to grab them again).
    The rules live in sh_tbmg_handcuffs.lua / sv_tbmg_handcuffs.lua.
===========================================================================--]]

AddCSLuaFile()

SWEP.PrintName          = "Handcuffs"
SWEP.Author             = "TbMg's Country Collection"
SWEP.Instructions       = "Stand behind someone and press E. Holding them: Left click = jail, Right click = teleport, R = uncuff, E = let go."
SWEP.Category           = "TbMg's Country Collection"
SWEP.Spawnable          = true
SWEP.AdminOnly          = false

SWEP.Slot               = 4
SWEP.SlotPos            = 2
SWEP.DrawAmmo           = false
SWEP.DrawCrosshair      = true
SWEP.AutoSwitchTo       = false
SWEP.AutoSwitchFrom     = false
SWEP.Weight             = 1

SWEP.ViewModel          = "models/weapons/c_smg1.mdl"
SWEP.WorldModel         = ""
SWEP.UseHands           = true
SWEP.ViewModelFOV       = 68
SWEP.HoldType           = "slam"

SWEP.Primary.ClipSize       = -1
SWEP.Primary.DefaultClip    = -1
SWEP.Primary.Automatic      = false
SWEP.Primary.Ammo           = "none"

SWEP.Secondary.ClipSize     = -1
SWEP.Secondary.DefaultClip  = -1
SWEP.Secondary.Automatic    = false
SWEP.Secondary.Ammo         = "none"

function SWEP:Initialize()
    self:SetHoldType(self.HoldType)
end

function SWEP:Deploy()
    self:SetHoldType(self.HoldType)
    return true
end

function SWEP:PrimaryAttack()
    self:SetNextPrimaryFire(CurTime() + 0.6)
    if CLIENT then return end
    local ply = self:GetOwner()
    if not IsValid(ply) or not ply:IsPlayer() then return end

    local held = TBMG_CUFFS.Held(ply)
    if IsValid(held) then
        TBMG_CUFFS.Jail(ply, held)
        return
    end
    local ent = TBMG_CUFFS.LookTarget(ply)
    if not IsValid(ent) then return end
    if TBMG_CUFFS.IsCuffed(ent) then TBMG_CUFFS.Grab(ply, ent)
    else TBMG_CUFFS.Cuff(ply, ent) end
end

function SWEP:SecondaryAttack()
    self:SetNextSecondaryFire(CurTime() + 0.6)
    if CLIENT then return end
    local ply = self:GetOwner()
    if not IsValid(ply) or not ply:IsPlayer() then return end
    local held = TBMG_CUFFS.Held(ply)
    if IsValid(held) then TBMG_CUFFS.Teleport(ply, held) end
end

function SWEP:Reload()
    if CLIENT or CurTime() < (self.NextUncuff or 0) then return end
    self.NextUncuff = CurTime() + 0.8
    local ply = self:GetOwner()
    if not IsValid(ply) or not ply:IsPlayer() then return end
    local ent = TBMG_CUFFS.Held(ply)
    if not IsValid(ent) then ent = TBMG_CUFFS.LookTarget(ply) end
    if IsValid(ent) then TBMG_CUFFS.Uncuff(ent) end
end

if CLIENT then
    local Steel = Material("cable/cable2")
    local SteelColor = Color(205, 212, 224)

    local function Ring(center, side, up, radius)
        render.StartBeam(17)
        for i = 0, 16 do
            local a = math.rad(i * 22.5)
            render.AddBeam(center + side * (math.cos(a) * radius) + up * (math.sin(a) * radius), 0.45, i / 4, SteelColor)
        end
        render.EndBeam()
    end

    -- two rings and a short chain
    local function DrawCuffs(pos, ang)
        local side, up = ang:Right(), ang:Up()
        render.SetMaterial(Steel)
        Ring(pos - side * 2.6, side, up, 1.9)
        Ring(pos + side * 2.6, side, up, 1.9)
        render.DrawBeam(pos - side * 0.8, pos + side * 0.8, 0.6, 0, 1, SteelColor)
    end

    -- the gun is shrunk away so only the hands are left
    local function HideGun(vm, hide)
        local bone = IsValid(vm) and vm:LookupBone("ValveBiped.base")
        if bone then vm:ManipulateBoneScale(bone, hide and Vector(0.009, 0.009, 0.009) or Vector(1, 1, 1)) end
    end

    function SWEP:PreDrawViewModel(vm)
        HideGun(vm, true)
    end

    function SWEP:PostDrawViewModel()
        local ang = EyeAngles()
        DrawCuffs(EyePos() + ang:Forward() * 16 + ang:Right() * 3 - ang:Up() * 6, ang)
    end

    function SWEP:Holster()
        local ply = self:GetOwner()
        if IsValid(ply) and ply == LocalPlayer() then HideGun(ply:GetViewModel(), false) end
        return true
    end

    function SWEP:OnRemove()
        self:Holster()
    end

    function SWEP:DrawWorldModel()
        local ply = self:GetOwner()
        if not IsValid(ply) then return end
        local bone = ply:LookupBone("ValveBiped.Bip01_R_Hand")
        if not bone then return end
        local pos, ang = ply:GetBonePosition(bone)
        DrawCuffs(pos + ang:Forward() * 3, ang)
    end

    local function Prompt(text, color)
        local x, y = ScrW() * 0.5, ScrH() * 0.62
        surface.SetFont("DermaLarge")
        local w, h = surface.GetTextSize(text)
        draw.RoundedBox(8, x - w * 0.5 - 16, y - h * 0.5 - 8, w + 32, h + 16, Color(12, 16, 24, 215))
        draw.SimpleText(text, "DermaLarge", x, y, color, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end

    function SWEP:DrawHUD()
        local ply = LocalPlayer()
        local white = Color(240, 248, 255)
        if IsValid(ply:GetNWEntity("TBMG_Escorting")) then
            Prompt("Left click: Jail   •   Right click: Teleport   •   R: Uncuff   •   E: Let go", white)
            return
        end
        local ent = TBMG_CUFFS.LookTarget(ply)
        if not IsValid(ent) then return end
        if ent:GetNWBool("TBMG_Cuffed", false) then
            Prompt("Press E to grab   •   R: Uncuff", white)
        elseif TBMG_CUFFS.IsBehind(ply, ent) then
            Prompt("Press E to handcuff", Color(110, 240, 150))
        else
            Prompt("Get behind them to handcuff", Color(255, 190, 90))
        end
    end
end
