--[[===========================================================================
    Handcuffs SWEP (`weapon_tbmg_handcuffs`)
    ---------------------------------------------------------------------------
    Part of "TbMg's Country Collection" (Q -> Weapons).
      • Stand BEHIND someone with the cuffs out and press [E] (or left click).
        They are cuffed and you are holding them straight away.
      • Held up like a pistol. Once on, the cuffs are on their wrists and you have them by the arms.
      • While holding: [LMB] take to jail, [RMB] teleport them where you aim,
        [R] uncuff, [E] let go (press [E] on them to grab them again).
    The rules live in sh_tbmg_handcuffs.lua / sv_tbmg_handcuffs.lua.
===========================================================================--]]

AddCSLuaFile()

SWEP.PrintName          = "Handcuffs"
SWEP.Author             = "TbMg's Country Collection"
SWEP.Instructions       = "Stand behind someone and press E. Holding them: Left click = jail, Right click = teleport, R = uncuff, E = let go."
SWEP.Category           = "TbMg's Country Collection: Tools"
SWEP.Spawnable          = true
SWEP.AdminOnly          = false

SWEP.Slot               = 4
SWEP.SlotPos            = 2
SWEP.DrawAmmo           = false
SWEP.DrawCrosshair      = true
SWEP.AutoSwitchTo       = false
SWEP.AutoSwitchFrom     = false
SWEP.Weight             = 1

SWEP.ViewModel          = "models/weapons/c_pistol.mdl"
SWEP.WorldModel         = ""
SWEP.UseHands           = true
SWEP.ViewModelFOV       = 68
SWEP.HoldType           = "pistol"

SWEP.Primary.ClipSize       = -1
SWEP.Primary.DefaultClip    = -1
SWEP.Primary.Automatic      = false
SWEP.Primary.Ammo           = "none"

SWEP.Secondary.ClipSize     = -1
SWEP.Secondary.DefaultClip  = -1
SWEP.Secondary.Automatic    = false
SWEP.Secondary.Ammo         = "none"

local GRAB_VIEWMODEL = "models/weapons/c_arms.mdl"

function SWEP:Initialize()
    self:SetHoldType(self.HoldType)
end

function SWEP:Deploy()
    self:SetHoldType(self.HoldType)
    self.Grabbing = false
    return true
end

-- Cuffs in the hand until they are on someone; then both hands hold that person
function SWEP:Think()
    if CLIENT then return end
    local ply = self:GetOwner()
    if not IsValid(ply) or not ply:IsPlayer() then return end
    local grabbing = IsValid(ply:GetNWEntity("TBMG_Escorting"))
    if grabbing == (self.Grabbing == true) then return end
    self.Grabbing = grabbing
    self:SetHoldType(grabbing and "duel" or "pistol")
    local vm = ply:GetViewModel()
    if not IsValid(vm) then return end
    vm:SetWeaponModel(grabbing and GRAB_VIEWMODEL or self.ViewModel, self)
    local seq = grabbing and vm:LookupSequence("fists_idle_01") or vm:SelectWeightedSequence(ACT_VM_DRAW)
    if seq and seq >= 0 then vm:SendViewModelMatchingSequence(seq) end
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

    local InvisMat = CreateMaterial("tbmg_cuffs_invis_v1", "UnlitGeneric", {
        ["$basetexture"] = "color/white",
        ["$alpha"]       = "0",
        ["$translucent"] = "1",
    })

    local function RestoreRender()
        render.OverrideDepthEnable(false, false)
        render.MaterialOverride(nil)
        render.SetBlend(1)
    end

    local function Escorting(ply)
        return IsValid(ply) and IsValid(ply:GetNWEntity("TBMG_Escorting"))
    end

    -- the pistol still animates, it just isn't seen
    function SWEP:PreDrawViewModel()
        if Escorting(LocalPlayer()) then return end
        render.SetBlend(0)
        render.MaterialOverride(InvisMat)
        render.OverrideDepthEnable(true, false)
    end

    hook.Add("PreDrawPlayerHands", "TBMG_Cuffs_Hands", function(_, _, _, wep)
        if IsValid(wep) and wep:GetClass() == "weapon_tbmg_handcuffs" then RestoreRender() end
    end)

    -- one ring in the fist, held up, the other swinging under it
    local function DrawHeldCuffs(pos, ang)
        local side, up = ang:Right(), ang:Up()
        local swing = math.sin(CurTime() * 2.2) * 0.4
        local low = pos - up * 6.2 + side * swing
        render.SetMaterial(Steel)
        Ring(pos, side, up, 2.1)
        Ring(low, side, up, 2.1)
        render.DrawBeam(pos - up * 2.1, low + up * 2.1, 0.55, 0, 1, SteelColor)
    end

    function SWEP:PostDrawViewModel()
        RestoreRender()
        if Escorting(LocalPlayer()) then return end     -- they're on the suspect now
        local ang = EyeAngles()
        DrawHeldCuffs(EyePos() + ang:Forward() * 17 + ang:Right() * 5 - ang:Up() * 1.5, ang)
    end

    function SWEP:DrawWorldModel()
        local ply = self:GetOwner()
        if not IsValid(ply) or Escorting(ply) then return end
        local bone = ply:LookupBone("ValveBiped.Bip01_R_Hand")
        if not bone then return end
        local pos = ply:GetBonePosition(bone)
        local ang = Angle(0, ply:EyeAngles().y, 0)
        DrawHeldCuffs(pos + Vector(0, 0, 4), ang)
    end

    -- ---- cuffs around the wrists of anyone who is cuffed
    local cuffed, nextLook = {}, 0

    hook.Add("PostDrawOpaqueRenderables", "TBMG_Cuffs_OnWrists", function(depth, sky)
        if sky then return end
        if CurTime() >= nextLook then
            nextLook = CurTime() + 0.25
            cuffed = {}
            for _, ent in ipairs(ents.GetAll()) do
                if IsValid(ent) and ent:GetNWBool("TBMG_Cuffed", false) then cuffed[#cuffed + 1] = ent end
            end
        end
        for _, ent in ipairs(cuffed) do
            if IsValid(ent) and ent ~= LocalPlayer() then
                local wrists = {}
                for _, hand in ipairs({ "R", "L" }) do
                    local h = ent:LookupBone("ValveBiped.Bip01_" .. hand .. "_Hand")
                    local f = ent:LookupBone("ValveBiped.Bip01_" .. hand .. "_Forearm")
                    local hp = h and ent:GetBonePosition(h)
                    local fp = f and ent:GetBonePosition(f)
                    if hp and fp then
                        local along = (hp - fp):GetNormalized()
                        local side = along:Cross(Vector(0, 0, 1)):GetNormalized()
                        local up = side:Cross(along)
                        render.SetMaterial(Steel)
                        Ring(hp - along * 0.6, side, up, 2.2)
                        wrists[#wrists + 1] = hp - along * 0.6
                    end
                end
                if #wrists == 2 then
                    render.DrawBeam(wrists[1], wrists[2], 0.55, 0, 1, SteelColor)
                end
            end
        end
    end)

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
