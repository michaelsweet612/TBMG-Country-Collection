--[[===========================================================================
    Surrender SWEP (`weapon_mcpd_surrender`)
    ---------------------------------------------------------------------------
    Part of "TbMg's Country Collection".
    Physical first-person c_hands & third-person hands-up / hands-down
    (matching the Handies "Surrender" SWEP pose & controls):
      • Hold Left Click  -> Physically raise both hands UP (1st & 3rd person)
                            -> MCPD officers immediately cease fire & arrest
                               you peacefully!
      • Release Click    -> Physically lower both hands back DOWN.
      • Right Click      -> Call out ("Don't shoot!" / "Help!").
    Auto-given to all players on spawn when `tbmg_auto_give_surrender == 1`
    (toggleable in Hold-C -> TBMG Settings -> Player Police).
    Also automatically hooks the Handies `surrender` SWEP if equipped!
===========================================================================--]]

AddCSLuaFile()

SWEP.PrintName          = "Surrender"
SWEP.Author             = "TbMg's Country Collection"
SWEP.Instructions       = "Hold Left Click to raise your hands and surrender to MCPD. Right Click to call out."
SWEP.Category           = "TbMg's Country Collection"
SWEP.Spawnable          = true
SWEP.AdminOnly          = false

SWEP.Slot               = 4
SWEP.SlotPos            = 1
SWEP.DrawAmmo           = false
SWEP.DrawCrosshair      = false
SWEP.DrawWeaponInfoBox  = false
SWEP.BounceWeaponIcon   = false
SWEP.AutoSwitchTo       = false
SWEP.AutoSwitchFrom     = false
SWEP.Weight             = 1

SWEP.ViewModel          = "models/weapons/c_smg1.mdl"
SWEP.WorldModel         = ""
SWEP.UseHands           = true
SWEP.ViewModelFOV       = 113
SWEP.ViewModelFlip      = false
SWEP.HoldType           = "normal"

SWEP.Primary.ClipSize       = -1
SWEP.Primary.DefaultClip    = -1
SWEP.Primary.Automatic      = true
SWEP.Primary.Ammo           = "none"

SWEP.Secondary.ClipSize     = -1
SWEP.Secondary.DefaultClip  = -1
SWEP.Secondary.Automatic    = false
SWEP.Secondary.Ammo         = "none"

if CLIENT then
    local SelectIconMat = Material("entities/weapon_mcpd_surrender.png", "noclamp smooth")
    function SWEP:DrawWeaponSelection(x, y, wide, tall, alpha)
        local size = math.min(wide, tall) - 8
        local ix = x + math.floor((wide - size) * 0.5)
        local iy = y + math.floor((tall - size) * 0.5)
        surface.SetDrawColor(255, 255, 255, alpha)
        surface.SetMaterial(SelectIconMat)
        surface.DrawTexturedRect(ix, iy, size, size)
    end
end

-- Exact c_hands finger & arm bone pose (hides SMG model via ValveBiped.base scale)
SWEP.ViewModelBoneMods = {
    ["ValveBiped.base"]            = { scale = Vector(0.009, 0.009, 0.009), pos = Vector(0, 0, 0), angle = Angle(0, 0, 0) },
    ["ValveBiped.Bip01_R_UpperArm"]= { scale = Vector(1, 1, 1), pos = Vector(0, -21, -6), angle = Angle(0, 0, 2) },
    ["ValveBiped.Bip01_L_UpperArm"]= { scale = Vector(1, 1, 1), pos = Vector(-5, -39, 1), angle = Angle(-99, 0, 54) },
    ["ValveBiped.Bip01_L_Hand"]    = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(-50, -58.889, 74.444) },
    ["ValveBiped.Bip01_R_Hand"]    = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(45.555, -12.223, -87.778) },
    ["ValveBiped.Bip01_L_Finger0"] = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, -1.111, 0) },
    ["ValveBiped.Bip01_L_Finger01"]= { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, 1.11, 0) },
    ["ValveBiped.Bip01_L_Finger1"] = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, 23.333, 0) },
    ["ValveBiped.Bip01_L_Finger11"]= { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, 114.444, 0) },
    ["ValveBiped.Bip01_L_Finger12"]= { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, 72.222, 0) },
    ["ValveBiped.Bip01_L_Finger2"] = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, 27.777, 0) },
    ["ValveBiped.Bip01_L_Finger21"]= { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, 85.555, 0) },
    ["ValveBiped.Bip01_L_Finger22"]= { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, 78.888, 0) },
    ["ValveBiped.Bip01_L_Finger3"] = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, 36.666, 0) },
    ["ValveBiped.Bip01_L_Finger31"]= { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, 72.222, 0) },
    ["ValveBiped.Bip01_L_Finger32"]= { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, 96.666, 0) },
    ["ValveBiped.Bip01_L_Finger4"] = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, 34.444, 0) },
    ["ValveBiped.Bip01_L_Finger41"]= { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, 65.555, 0) },
    ["ValveBiped.Bip01_L_Finger42"]= { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, 70, 0) },
    ["ValveBiped.Bip01_R_Finger0"] = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, -21.112, 0) },
    ["ValveBiped.Bip01_R_Finger1"] = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, -1.111, 0) },
    ["ValveBiped.Bip01_R_Finger11"]= { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, 43.333, 0) },
    ["ValveBiped.Bip01_R_Finger12"]= { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, 63.333, -18.889) },
    ["ValveBiped.Bip01_R_Finger2"] = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(7.777, 43.333, 0) },
    ["ValveBiped.Bip01_R_Finger21"]= { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, 70, 0) },
    ["ValveBiped.Bip01_R_Finger22"]= { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, 52.222, 0) },
    ["ValveBiped.Bip01_R_Finger3"] = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, 47.777, 0) },
    ["ValveBiped.Bip01_R_Finger31"]= { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, 45.555, 0) },
    ["ValveBiped.Bip01_R_Finger32"]= { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, 54.444, 0) },
    ["ValveBiped.Bip01_R_Finger4"] = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(-7.778, 47.777, 0) },
    ["ValveBiped.Bip01_R_Finger41"]= { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, 21.111, 0) },
    ["ValveBiped.Bip01_R_Finger42"]= { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(18.888, 78.888, 0) },
}

local function ApplyThirdPersonHandsPose(ply, frac)
    if not IsValid(ply) or not ply:IsPlayer() then return end
    local lFore  = ply:LookupBone("ValveBiped.Bip01_L_Forearm")
    local rFore  = ply:LookupBone("ValveBiped.Bip01_R_Forearm")
    local lUpper = ply:LookupBone("ValveBiped.Bip01_L_UpperArm")
    local rUpper = ply:LookupBone("ValveBiped.Bip01_R_UpperArm")
    if lFore  and lFore  >= 0 then ply:ManipulateBoneAngles(lFore,  Angle( 25 * frac, -65  * frac,  25 * frac)) end
    if rFore  and rFore  >= 0 then ply:ManipulateBoneAngles(rFore,  Angle(-25 * frac, -65  * frac, -25 * frac)) end
    if lUpper and lUpper >= 0 then ply:ManipulateBoneAngles(lUpper, Angle(-70 * frac, -180 * frac,  70 * frac)) end
    if rUpper and rUpper >= 0 then ply:ManipulateBoneAngles(rUpper, Angle( 70 * frac, -180 * frac, -70 * frac)) end
end

local function ResetThirdPersonHandsPose(ply)
    ApplyThirdPersonHandsPose(ply, 0)
end

function SWEP:Initialize()
    self:SetHoldType("normal")
    self.SurrenderFrac = 0
    self.NextHelpVoice = 0
end

function SWEP:Deploy()
    self:SetHoldType("normal")
    self.SurrenderFrac = 0
    local ply = self:GetOwner()
    if SERVER and IsValid(ply) then
        ply:SetNWFloat("TBMG_SurrenderFrac", 0)
        ply:SetNWBool("MCPD_HandsUp", false)
        ResetThirdPersonHandsPose(ply)
    end
    return true
end

function SWEP:Think()
    local ply = self:GetOwner()
    if not IsValid(ply) or not ply:IsPlayer() then return end

    local dt     = FrameTime()
    local target = ply:KeyDown(IN_ATTACK) and 1 or 0
    local cur    = SERVER and (self.SurrenderFrac or 0) or ply:GetNWFloat("TBMG_SurrenderFrac", 0)
    local nextF  = Lerp(math.Clamp(dt * 7, 0, 1), cur, target)
    self.SurrenderFrac = nextF

    if SERVER then
        ply:SetNWFloat("TBMG_SurrenderFrac", nextF)
        ApplyThirdPersonHandsPose(ply, nextF)

        local isUp  = nextF >= 0.45
        local wasUp = ply:GetNWBool("MCPD_HandsUp", false)
        if isUp ~= wasUp then
            ply:SetNWBool("MCPD_HandsUp", isUp)
            if isUp and MCPD_POLICE and MCPD_POLICE.OnPlayerRaisedHands then
                MCPD_POLICE.OnPlayerRaisedHands(ply)
            end
        end
    end
end

function SWEP:PrimaryAttack()
    -- Handled smoothly in Think() while holding Left Click
end

function SWEP:SecondaryAttack()
    local now = CurTime()
    if now < (self.NextHelpVoice or 0) then return end
    self.NextHelpVoice = now + 2.2
    self:SetNextSecondaryFire(now + 2.2)

    if SERVER then
        local ply = self:GetOwner()
        if IsValid(ply) then
            local mdl = string.lower(ply:GetModel() or "")
            local isFem = string.find(mdl, "female", 1, true) or string.find(mdl, "alyx", 1, true) or string.find(mdl, "mossman", 1, true)
            local clip = isFem and "vo/npc/female01/help01.wav" or "vo/npc/male01/help01.wav"
            ply:EmitSound(clip, 82, math.random(96, 105), 0.9, CHAN_VOICE)
        end
    end
end

function SWEP:Reload() end

function SWEP:Holster()
    local ply = self:GetOwner()
    if IsValid(ply) then
        if SERVER then
            self.SurrenderFrac = 0
            ply:SetNWFloat("TBMG_SurrenderFrac", 0)
            ply:SetNWBool("MCPD_HandsUp", false)
            ResetThirdPersonHandsPose(ply)
        end
        if CLIENT then
            local vm = ply:GetViewModel()
            if IsValid(vm) then self:ResetViewModelBones(vm) end
        end
    end
    return true
end

function SWEP:OnRemove()
    self:Holster()
end

if CLIENT then
    function SWEP:ResetViewModelBones(vm)
        if not IsValid(vm) then return end
        local count = vm:GetBoneCount()
        if not count or count <= 0 then return end
        for i = 0, count - 1 do
            vm:ManipulateBoneScale(i, Vector(1, 1, 1))
            vm:ManipulateBoneAngles(i, Angle(0, 0, 0))
            vm:ManipulateBonePosition(i, Vector(0, 0, 0))
        end
    end

    function SWEP:PreDrawViewModel(vm, wep, ply)
        if not IsValid(vm) or not IsValid(ply) then return end
        local ang1 = ply:GetNWFloat("TBMG_SurrenderFrac", 0)

        -- Dynamically lerp both physical first-person arms between Hands Down (0) and Hands Up (1)!
        self.ViewModelBoneMods["ValveBiped.Bip01_R_UpperArm"].angle = Angle(0, -45 * ang1, 2)
        self.ViewModelBoneMods["ValveBiped.Bip01_R_UpperArm"].pos   = Vector(0, -21 + (15 * ang1), -6)
        self.ViewModelBoneMods["ValveBiped.Bip01_L_UpperArm"].angle = Angle(-99, -63 * ang1, 54)
        self.ViewModelBoneMods["ValveBiped.Bip01_L_UpperArm"].pos   = Vector(-5, -39 + (32 * ang1), 1)

        for boneName, mod in pairs(self.ViewModelBoneMods) do
            local idx = vm:LookupBone(boneName)
            if idx and idx >= 0 then
                vm:ManipulateBoneScale(idx, mod.scale)
                vm:ManipulateBonePosition(idx, mod.pos)
                vm:ManipulateBoneAngles(idx, mod.angle)
            end
        end
    end

    function SWEP:DrawWorldModel()
        -- Bare hands only (no world weapon prop)
    end
end

if SERVER then
    -- Auto-give Surrender SWEP to every player on spawn (toggleable in Hold-C -> TBMG Settings)
    hook.Add("PlayerLoadout", "TBMG_AutoGiveSurrenderSWEP", function(ply)
        if not IsValid(ply) or not ply:IsPlayer() then return end
        local cv = GetConVar("tbmg_auto_give_surrender")
        if cv and not cv:GetBool() then return end
        timer.Simple(0.15, function()
            if not IsValid(ply) or not ply:Alive() then return end
            -- Prefer the workshop Handies "surrender" SWEP if installed, otherwise give our built-in copy!
            if weapons.GetStored("surrender") then
                if not ply:HasWeapon("surrender") then
                    ply:Give("surrender")
                end
            else
                if not ply:HasWeapon("weapon_mcpd_surrender") then
                    ply:Give("weapon_mcpd_surrender")
                end
            end
        end)
    end)

    -- Also seamlessly bridge the workshop Handies "surrender" SWEP with MCPD ceasefire!
    hook.Add("Think", "TBMG_BridgeHandiesSurrenderToMCPD", function()
        for _, ply in ipairs(player.GetAll()) do
            if IsValid(ply) and ply:Alive() then
                local wep = ply:GetActiveWeapon()
                if IsValid(wep) and wep:GetClass() == "surrender" then
                    local isUp  = ply:GetNWFloat("ang1", 0) >= 0.45
                    local wasUp = ply:GetNWBool("MCPD_HandsUp", false)
                    if isUp ~= wasUp then
                        ply:SetNWBool("MCPD_HandsUp", isUp)
                        if isUp and MCPD_POLICE and MCPD_POLICE.OnPlayerRaisedHands then
                            MCPD_POLICE.OnPlayerRaisedHands(ply)
                        end
                    end
                end
            end
        end
    end)

    hook.Add("PlayerDeath", "TBMG_ClearSurrenderOnDeath", function(ply)
        if not IsValid(ply) then return end
        ply:SetNWFloat("TBMG_SurrenderFrac", 0)
        ply:SetNWBool("MCPD_HandsUp", false)
        ResetThirdPersonHandsPose(ply)
    end)

    hook.Add("PlayerSpawn", "TBMG_ClearSurrenderOnSpawn", function(ply)
        if not IsValid(ply) then return end
        ply:SetNWFloat("TBMG_SurrenderFrac", 0)
        ply:SetNWBool("MCPD_HandsUp", false)
        ResetThirdPersonHandsPose(ply)
    end)
end
