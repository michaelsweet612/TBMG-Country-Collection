--[[===========================================================================
    Head Rubs (`headrubs`) — Real First-Person c_hands Petting SWEP!
    ---------------------------------------------------------------------------
    Part of "TbMg's Country Collection".
    • Real first-person `c_hands` arm & open-palm head-rubbing animation
      (and matching third-person reaching/patting arm pose!).
    • Auto-equipped automatically when looking at Angel's head and pressing [E]
      (your previous weapon is tucked away and smoothly restored afterward!).
    • Also spawnable & usable manually anytime (Q -> Weapons -> TbMg's Country
      Collection -> Head Rubs): hold Left Click to pet Angel OR any random NPC
      on the head!
===========================================================================--]]

AddCSLuaFile()

SWEP.PrintName          = "Head Rubs"
SWEP.Author             = "TbMg's Country Collection"
SWEP.Instructions       = "Hold Left Click near Angel or any NPC's head to give them head rubs!"
SWEP.Category           = "TbMg's Country Collection"
SWEP.Spawnable          = true
SWEP.AdminOnly          = false

SWEP.Slot               = 4
SWEP.SlotPos            = 2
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
SWEP.ViewModelFOV       = 92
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
    local SelectIconMat = Material("entities/headrubs.png", "noclamp smooth")
    function SWEP:DrawWeaponSelection(x, y, wide, tall, alpha)
        local size = math.min(wide, tall) - 8
        local ix = x + math.floor((wide - size) * 0.5)
        local iy = y + math.floor((tall - size) * 0.5)
        surface.SetDrawColor(255, 255, 255, alpha)
        surface.SetMaterial(SelectIconMat)
        surface.DrawTexturedRect(ix, iy, size, size)
    end
end

-- Real c_hands bone pose: hides SMG mesh cleanly, poses right hand into a soft open petting hand
-- and tucks the left arm smoothly down out of frame!
SWEP.ViewModelBoneMods = {
    ["ValveBiped.base"]             = { scale = Vector(0.009, 0.009, 0.009), pos = Vector(0, 0, 0), angle = Angle(0, 0, 0) },
    -- Hide/tuck left arm far below camera so only the petting right c_hand is visible
    ["ValveBiped.Bip01_L_UpperArm"] = { scale = Vector(0.01, 0.01, 0.01), pos = Vector(-20, -45, -35), angle = Angle(0, 0, 0) },
    ["ValveBiped.Bip01_L_Forearm"]  = { scale = Vector(0.01, 0.01, 0.01), pos = Vector(0, 0, 0), angle = Angle(0, 0, 0) },
    ["ValveBiped.Bip01_L_Hand"]     = { scale = Vector(0.01, 0.01, 0.01), pos = Vector(0, 0, 0), angle = Angle(0, 0, 0) },
    -- Right arm dynamically posed in PreDrawViewModel
    ["ValveBiped.Bip01_R_UpperArm"] = { scale = Vector(1, 1, 1), pos = Vector(2, -18, -12), angle = Angle(8, -28, 12) },
    ["ValveBiped.Bip01_R_Forearm"]  = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(-6, 18, -14) },
    ["ValveBiped.Bip01_R_Hand"]     = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(14, -22, -62) },
    -- Soft slightly-curved open palm fingers (gentle head-patting posture!)
    ["ValveBiped.Bip01_R_Finger0"]  = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(-8, 14, 10) },
    ["ValveBiped.Bip01_R_Finger01"] = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, -10, 0) },
    ["ValveBiped.Bip01_R_Finger1"]  = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(2, -16, 0) },
    ["ValveBiped.Bip01_R_Finger11"] = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, -18, 0) },
    ["ValveBiped.Bip01_R_Finger12"] = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, -12, 0) },
    ["ValveBiped.Bip01_R_Finger2"]  = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, -18, 0) },
    ["ValveBiped.Bip01_R_Finger21"] = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, -20, 0) },
    ["ValveBiped.Bip01_R_Finger22"] = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, -14, 0) },
    ["ValveBiped.Bip01_R_Finger3"]  = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(-2, -20, 0) },
    ["ValveBiped.Bip01_R_Finger31"] = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, -22, 0) },
    ["ValveBiped.Bip01_R_Finger32"] = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, -14, 0) },
    ["ValveBiped.Bip01_R_Finger4"]  = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(-5, -22, 0) },
    ["ValveBiped.Bip01_R_Finger41"] = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, -24, 0) },
    ["ValveBiped.Bip01_R_Finger42"] = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, -14, 0) },
}

local CITIZEN_MALE_HAPPY = {
    "vo/npc/male01/fantastic01.wav",
    "vo/npc/male01/yeah02.wav",
    "vo/npc/male01/hi01.wav",
    "vo/npc/male01/hi02.wav",
    "vo/npc/male01/nice.wav",
}

local CITIZEN_FEMALE_HAPPY = {
    "vo/npc/female01/fantastic01.wav",
    "vo/npc/female01/yeah02.wav",
    "vo/npc/female01/hi01.wav",
    "vo/npc/female01/hi02.wav",
    "vo/npc/female01/nice01.wav",
}

local COP_CONFUSED_CLIPS = {
    "npc/metropolice/vo/what.wav",
    "npc/metropolice/vo/holdit.wav",
    "npc/metropolice/vo/movealong.wav",
}

function SWEP:SetupDataTables()
    self:NetworkVar("Float",  0, "RubBlend")
    self:NetworkVar("Float",  1, "AutoRubUntil")
    self:NetworkVar("Entity", 0, "AutoRubTarget")
end

local function ApplyThirdPersonPetArm(ply, frac, wave)
    if not IsValid(ply) or not ply:IsPlayer() then return end
    local rUpper = ply:LookupBone("ValveBiped.Bip01_R_UpperArm")
    local rFore  = ply:LookupBone("ValveBiped.Bip01_R_Forearm")
    local rHand  = ply:LookupBone("ValveBiped.Bip01_R_Hand")
    if rUpper and rUpper >= 0 then
        ply:ManipulateBoneAngles(rUpper, Angle(18 * frac, (-82 + wave * 9) * frac, (-18 + wave * 6) * frac))
    end
    if rFore and rFore >= 0 then
        ply:ManipulateBoneAngles(rFore, Angle(0, (-28 + wave * 12) * frac, 0))
    end
    if rHand and rHand >= 0 then
        ply:ManipulateBoneAngles(rHand, Angle(0, (-18 + wave * 14) * frac, 18 * frac))
    end
end

local function ResetThirdPersonPetArm(ply)
    ApplyThirdPersonPetArm(ply, 0, 0)
end

function SWEP:Initialize()
    self:SetHoldType("normal")
    self.NextPetTick = 0
    self.NextNpcChat = 0
    self.RubBlendVal = 0
end

function SWEP:Deploy()
    self:SetHoldType("normal")
    self:SendWeaponAnim(ACT_VM_IDLE)
    self.RubBlendVal = 0
    if SERVER then
        self:SetRubBlend(0)
        ResetThirdPersonPetArm(self:GetOwner())
    end
    return true
end

function SWEP:FindPetTarget(ply)
    if not IsValid(ply) then return nil end
    local tr = util.TraceHull({
        start  = ply:EyePos(),
        endpos = ply:EyePos() + ply:GetAimVector() * 112,
        mins   = Vector(-10, -10, -10),
        maxs   = Vector(10, 10, 10),
        filter = { ply },
    })
    local ent = tr.Entity
    if not IsValid(ent) then return nil end
    if ent:GetClass() == "ent_tbmg_angel"
        or ent:GetClass() == "ent_tbmg_angel_police"
        or ent:GetClass() == "ent_tbmg_furry"
        or ent:GetClass() == "ent_tbmg_furry_hostile"
        or ent:IsNPC()
        or ent:IsNextBot()
    then
        return ent, tr.HitPos
    end
    return nil
end

function SWEP:ApplyPetEffect(ply, target, hitPos)
    if not SERVER or not IsValid(ply) or not IsValid(target) then return end
    local now = CurTime()
    local cls = target:GetClass()

    -- Soft tactile head-pat sound
    target:EmitSound("physics/body/body_medium_impact_soft" .. math.random(1, 3) .. ".wav", 62, math.random(138, 158), 0.35, CHAN_AUTO)

    -- 1. Petting Angel (Normal or Police K-9)!
    if cls == "ent_tbmg_angel" or cls == "ent_tbmg_angel_police" then
        target:SetPatUntil(math.max(target:GetPatUntil(), now + 0.55))
        target:SetHappyUntil(now + 7.5)
        local hungerOn = target.IsHungerSystemActive and target:IsHungerSystemActive() or false
        if hungerOn then
            target:SetHunger(math.max(0, target:GetHunger() - 5.5))
        end
        if target:GetAskingGoodJob() then
            target:SetAskingGoodJob(false)
            if target.NotifyOwner then
                target:NotifyOwner(ply, "[Angel] *tail wags super fast!* Yay!! Good boy K-9 Angel reporting for duty!!")
            end
        elseif now >= (self.NextNpcChat or 0) then
            self.NextNpcChat = now + 3.2
            if target.NotifyOwner then
                if hungerOn then
                    target:NotifyOwner(ply, string.format("[Angel] *happy wolf tail wags!* Hehe, thank you for the head rubs! (Hunger: %d%%)", math.floor(target:GetHunger())))
                else
                    target:NotifyOwner(ply, "[Angel] *happy wolf tail wags!* Hehe, thank you for the head rubs!")
                end
            end
        end
        return
    end

    -- 2. Petting The Furry!
    if cls == "ent_tbmg_furry" and target.PraiseGoodBoy then
        if now >= (self.NextNpcChat or 0) then
            self.NextNpcChat = now + 2.8
            target:PraiseGoodBoy(ply, false)
        end
        return
    end

    -- 3. Petting ANY random NPC on the head!
    if target:IsNPC() then
        -- Cute subtle nod on their head bone if they have one!
        local headIdx = target:LookupBone("ValveBiped.Bip01_Head1")
        if headIdx and headIdx >= 0 then
            target:ManipulateBoneAngles(headIdx, Angle(0, math.Rand(-10, 10), math.Rand(6, 14)))
            timer.Simple(0.32, function()
                if IsValid(target) then
                    target:ManipulateBoneAngles(headIdx, Angle(0, 0, 0))
                end
            end)
        end

        -- Network floating hearts over this NPC briefly for clients!
        target:SetNWFloat("TBMG_HeadRubbedUntil", now + 1.2)

        if now >= (self.NextNpcChat or 0) then
            self.NextNpcChat = now + 2.8
            local mdl   = string.lower(target:GetModel() or "")
            local isFem = string.find(mdl, "female", 1, true) or string.find(mdl, "alyx", 1, true) or string.find(mdl, "mossman", 1, true)
            if cls == "npc_metropolice" or cls == "npc_combine_s" then
                target:EmitSound(COP_CONFUSED_CLIPS[math.random(#COP_CONFUSED_CLIPS)], 76, math.random(96, 104), 0.75, CHAN_VOICE)
                ply:ChatPrint("[Head Rubs] *You pat the officer's helmet.* Officer: \"...Uh, watch the visor, citizen!\"")
            elseif cls == "npc_dog" or cls == "npc_vortigaunt" then
                target:EmitSound("garrysmod/balloon_pop_cute.wav", 70, 118, 0.45, CHAN_AUTO)
                ply:ChatPrint("[Head Rubs] *They seem unexpectedly happy about the head rubs!*")
            else
                local pool = isFem and CITIZEN_FEMALE_HAPPY or CITIZEN_MALE_HAPPY
                target:EmitSound(pool[math.random(#pool)], 78, math.random(96, 106), 0.85, CHAN_VOICE)
                local lines = {
                    "[Head Rubs] Citizen: \"Aw, thanks! That actually made my day!\"",
                    "[Head Rubs] Citizen: \"Hehe, hey—watch the hair!\"",
                    "[Head Rubs] Citizen: \"Oh! Uh, appreciate the pat!\"",
                    "[Head Rubs] Citizen: \"Haha, feeling a lot better now!\"",
                }
                ply:ChatPrint(lines[math.random(#lines)])
            end
        end
    end
end

function SWEP:TriggerAutoPat(angelEnt, duration)
    if not SERVER then return end
    local now = CurTime()
    local dur = math.Clamp(duration or 2.45, 1.0, 4.0)
    self:SetAutoRubTarget(angelEnt or NULL)
    self:SetAutoRubUntil(now + dur)
end

function SWEP:Think()
    local ply = self:GetOwner()
    if not IsValid(ply) or not ply:IsPlayer() then return end

    local now      = CurTime()
    local dt       = math.min(FrameTime(), 0.08)
    local autoOn   = now < self:GetAutoRubUntil()
    local manualOn = ply:KeyDown(IN_ATTACK)
    local isRub    = autoOn or manualOn

    local cur      = SERVER and (self.RubBlendVal or 0) or self:GetRubBlend()
    local nextB    = Lerp(math.Clamp(dt * 11, 0, 1), cur, isRub and 1 or 0)
    self.RubBlendVal = nextB

    if SERVER then
        self:SetRubBlend(nextB)
        local wave = math.sin(now * 10.5)
        ApplyThirdPersonPetArm(ply, nextB, wave)

        if isRub and now >= (self.NextPetTick or 0) then
            self.NextPetTick = now + 0.36
            local target = autoOn and self:GetAutoRubTarget() or nil
            local hitPos = nil
            if not IsValid(target) then
                target, hitPos = self:FindPetTarget(ply)
            end
            if IsValid(target) and target:GetPos():DistToSqr(ply:GetPos()) <= (135 * 135) then
                self:ApplyPetEffect(ply, target, hitPos)
            end
        end

        -- When an auto-triggered Angel [E] head-rub event finishes, smoothly swap back to their previous weapon!
        if self:GetAutoRubUntil() > 0 and now >= self:GetAutoRubUntil() then
            self:SetAutoRubUntil(0)
            self:SetAutoRubTarget(NULL)
            if not manualOn then
                local prevClass = ply._TBMG_PreHeadRubWep
                ply._TBMG_PreHeadRubWep = nil
                if prevClass and prevClass ~= "" and prevClass ~= "headrubs" and ply:HasWeapon(prevClass) then
                    ply:SelectWeapon(prevClass)
                end
            end
        end
    end
end

function SWEP:PrimaryAttack()
    -- Continuous smooth rubbing handled in Think()
end

function SWEP:SecondaryAttack()
    -- Quick single gentle pat!
    local now = CurTime()
    self:SetNextSecondaryFire(now + 0.85)
    if SERVER then
        local ply = self:GetOwner()
        if IsValid(ply) then
            local target = self:FindPetTarget(ply)
            self:SetAutoRubTarget(target or NULL)
            self:SetAutoRubUntil(now + 0.72)
        end
    end
end

function SWEP:Reload() end

function SWEP:Holster()
    local ply = self:GetOwner()
    if IsValid(ply) then
        if SERVER then
            self.RubBlendVal = 0
            self:SetRubBlend(0)
            self:SetAutoRubUntil(0)
            self:SetAutoRubTarget(NULL)
            ResetThirdPersonPetArm(ply)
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
    local HeartGlowMat = Material("sprites/light_glow02_add")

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
        local now  = CurTime()
        local rub  = math.Clamp(self:GetRubBlend(), 0, 1)

        -- Smooth organic head-rubbing figure-8 / gentle pat motion in real first-person c_hands!
        local strokeX = math.sin(now * 9.5) * 3.4 * rub
        local strokeY = math.cos(now * 9.5) * 2.0 * rub
        local strokeZ = math.sin(now * 19.0) * 1.15 * rub
        local wristW  = math.sin(now * 9.5) * 12.0 * rub
        local fingerW = math.sin(now * 11.5) * 7.5 * rub

        -- Idle: relaxed right c_hand resting slightly lower-right -> Rubbing: smoothly extends forward & center!
        self.ViewModelBoneMods["ValveBiped.Bip01_R_UpperArm"].pos   = Vector(
            Lerp(rub, 1.5, -6.5) + strokeX * 0.45,
            Lerp(rub, -24.0, -7.5) + strokeY * 0.5,
            Lerp(rub, -14.5, -2.5) + strokeZ
        )
        self.ViewModelBoneMods["ValveBiped.Bip01_R_UpperArm"].angle = Angle(
            Lerp(rub, 14, -10) + strokeZ * 3.5,
            Lerp(rub, -22, -48) + strokeX * 2.2,
            Lerp(rub, 18, -8) + wristW * 0.4
        )
        self.ViewModelBoneMods["ValveBiped.Bip01_R_Forearm"].angle  = Angle(
            Lerp(rub, -4, -14),
            Lerp(rub, 16, 26) + strokeX * 1.4,
            Lerp(rub, -10, -24)
        )
        self.ViewModelBoneMods["ValveBiped.Bip01_R_Hand"].angle     = Angle(
            Lerp(rub, 10, 22) + strokeZ * 4.5,
            Lerp(rub, -16, -28) + wristW,
            Lerp(rub, -54, -76)
        )
        -- Gentle soft finger curl as the hand strokes hair/fur
        self.ViewModelBoneMods["ValveBiped.Bip01_R_Finger11"].angle = Angle(0, -18 - fingerW, 0)
        self.ViewModelBoneMods["ValveBiped.Bip01_R_Finger21"].angle = Angle(0, -20 - fingerW, 0)
        self.ViewModelBoneMods["ValveBiped.Bip01_R_Finger31"].angle = Angle(0, -22 - fingerW * 0.8, 0)
        self.ViewModelBoneMods["ValveBiped.Bip01_R_Finger41"].angle = Angle(0, -24 - fingerW * 0.7, 0)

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
        -- Bare hands only
    end

    -- Subtle floating sparkles over any random NPC currently being head-rubbed!
    hook.Add("PostDrawTranslucentRenderables", "TBMG_HeadRubs_NPCSparkles", function(bDepth, bSkybox)
        if bSkybox then return end
        local now = CurTime()
        render.SetMaterial(HeartGlowMat)
        for _, npc in ipairs(ents.FindByClass("npc_*")) do
            if IsValid(npc) and npc:GetNWFloat("TBMG_HeadRubbedUntil", 0) > now then
                local headPos = npc:EyePos() + Vector(0, 0, 10)
                for k = 1, 2 do
                    local t = now * 3.5 + k * 2.1
                    local off = Vector(math.cos(t) * 10, math.sin(t) * 10, ((now * 16 + k * 6) % 14))
                    render.DrawSprite(headPos + off, 7, 7, Color(255, 175, 220, 210))
                end
            end
        end
    end)
end

if SERVER then
    hook.Add("PlayerDeath", "TBMG_ClearHeadRubsOnDeath", function(ply)
        if not IsValid(ply) then return end
        ply._TBMG_PreHeadRubWep = nil
        ResetThirdPersonPetArm(ply)
    end)
end
