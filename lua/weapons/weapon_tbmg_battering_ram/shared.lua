--[[===========================================================================
    SWAT Battering Ram (Heavy Steel Two-Handed Door Breaching Ram)
    ---------------------------------------------------------------------------
    Part of "TbMg's Country Collection" (Q -> Weapons -> TbMg's Country Collection).
      • Studio-shaded procedural 3D IMesh steel SWAT Battering Ram with:
          - 18-sided powder-coated black steel ram body hanging directly below
            the two top handles
          - Heavy chamfered brushed-steel front impact face with perimeter bolts
            & high-vis tactical yellow warning band
          - Rear steel counterweight endcap & welded steel handle posts
          - Dual knurled rubber top handles mathematically locked directly into
            BOTH first-person `c_hands` palms (`Bip01_L_Hand` & `Bip01_R_Hand`)!
      • [LMB] Heavy Ram Slam:
          - Pulls back, SLAMS straight forward into doors/targets, then follows
            through up-and-left and back down!
          - Instantly unlocks & smashes locked/barricaded doors wide open and
            shoves barricade props inward!
      • [RMB] Quick Tactical Shove Bash.
===========================================================================--]]

AddCSLuaFile()

SWEP.PrintName       = "SWAT Battering Ram"
SWEP.Author          = "TbMg's Country Collection"
SWEP.Category        = "TbMg's Country Collection"
SWEP.Instructions    = "[LMB] Slam Locked Doors / Heavy Ram • [RMB] Quick Bash • Instantly unlocks & blasts doors open!"
SWEP.Purpose         = "Heavy steel two-handed SWAT breaching ram for smashing locked or barricaded doors wide open."

SWEP.Spawnable       = true
SWEP.AdminOnly       = false

SWEP.Slot            = 0
SWEP.SlotPos         = 6
SWEP.DrawAmmo        = false
SWEP.DrawCrosshair   = true
SWEP.DrawWeaponInfoBox = false
SWEP.BounceWeaponIcon  = false
SWEP.AutoSwitchTo    = false
SWEP.AutoSwitchFrom  = false

SWEP.ViewModel       = "models/weapons/c_smg1.mdl"
SWEP.WorldModel      = "models/weapons/w_shotgun.mdl"
SWEP.ViewModelFOV    = 72
SWEP.UseHands        = true
SWEP.HoldType        = "shotgun"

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

local function ShoveBarricadeProps(origin, inwardDir, power)
    for _, ent in ipairs(ents.FindInSphere(origin, 125)) do
        if IsValid(ent) and (ent:GetClass() == "prop_physics" or ent:GetClass() == "prop_physics_multiplayer") then
            local phys = ent:GetPhysicsObject()
            if IsValid(phys) then
                if not phys:IsMotionEnabled() then
                    phys:EnableMotion(true)
                end
                phys:Wake()
                phys:SetVelocity(inwardDir * power + Vector(math.Rand(-70, 70), math.Rand(-70, 70), 175))
            end
        end
    end
end

function SWEP:SetupDataTables()
    self:NetworkVar("Float", 0, "LastSwingTime")
    self:NetworkVar("Bool",  0, "HeavySwing")
    self:NetworkVar("Bool",  1, "HitSwing")
end

function SWEP:Initialize()
    self:SetHoldType(self.HoldType)
    self:SetColor(Color(255, 255, 255, 255))
end

function SWEP:Deploy()
    self:SetHoldType(self.HoldType)
    self:SetNextPrimaryFire(CurTime() + 0.45)
    self:SetNextSecondaryFire(CurTime() + 0.45)
    return true
end

function SWEP:Holster()
    if CLIENT then
        local owner = self:GetOwner()
        if IsValid(owner) then
            local vm = owner:GetViewModel()
            if IsValid(vm) and self.ResetRamBones then
                self:ResetRamBones(vm)
            end
        end
    end
    return true
end

function SWEP:OnRemove()
    self:Holster()
end

function SWEP:DoRamStrike(isHeavy)
    local owner = self:GetOwner()
    if not IsValid(owner) then return end

    local now = CurTime()
    local delay = isHeavy and 0.95 or 0.65
    self:SetNextPrimaryFire(now + delay)
    self:SetNextSecondaryFire(now + delay)

    -- Check synchronously whether a door/target is in front so the swing plays a hard forward slam vs open air arc!
    local eye = owner:EyePos()
    local dir = owner:GetAimVector()
    local preTr = util.TraceHull({
        start  = eye,
        endpos = eye + dir * (isHeavy and 110 or 88),
        mins   = Vector(-12, -12, -12),
        maxs   = Vector(12, 12, 12),
        filter = owner,
    })

    if self.SetLastSwingTime then self:SetLastSwingTime(now) end
    if self.SetHeavySwing then self:SetHeavySwing(isHeavy) end
    if self.SetHitSwing then self:SetHitSwing(preTr.Hit) end

    owner:SetAnimation(PLAYER_ATTACK1)
    if IsFirstTimePredicted() then
        self:EmitSound("weapons/iceaxe/swing1.wav", 80, isHeavy and 68 or 88)
    end

    if owner:IsPlayer() then
        owner:ViewPunch(Angle(isHeavy and -3.5 or -2.0, math.Rand(-1.0, 1.0), 0))
    end

    if not SERVER then return end

    local wepRef = self
    local impactDelay = isHeavy and 0.21 or 0.14
    timer.Simple(impactDelay, function()
        if not IsValid(wepRef) or not IsValid(owner) or not owner:Alive() then return end

        local sEye = owner:EyePos()
        local sDir = owner:GetAimVector()
        local tr = util.TraceHull({
            start  = sEye,
            endpos = sEye + sDir * (isHeavy and 110 or 88),
            mins   = Vector(-12, -12, -12),
            maxs   = Vector(12, 12, 12),
            filter = owner,
        })

        if not tr.Hit then return end

        local ent = tr.Entity
        local flatDir = Vector(sDir.x, sDir.y, 0)
        if flatDir:LengthSqr() < 0.01 then flatDir = Vector(1, 0, 0) else flatDir:Normalize() end

        if IsValid(ent) and DOOR_CLASSES[ent:GetClass()] then
            ent.TBMG_PlayerLocked = false
            ent.TBMG_SiegeBreachedUntil = CurTime() + 45
            ent.TBMG_BreachedUntil = CurTime() + 45
            ent:Fire("Unlock")

            if ent:GetClass() == "prop_door_rotating" then
                ent:Fire("SetSpeed", "860")
                ent:Fire("OpenAwayFrom", "!activator", 0, owner, owner)
                timer.Simple(2.5, function()
                    if IsValid(ent) then ent:Fire("SetSpeed", "100") end
                end)
            else
                ent:Fire("Open", "", 0, owner, owner)
            end

            ent:EmitSound("physics/metal/metal_solid_impact_hard4.wav", 104, 82)
            ent:EmitSound("physics/wood/wood_panel_break1.wav", 98, 86)
            ent:EmitSound("physics/wood/wood_crate_break2.wav", 96, 92)
            util.ScreenShake(tr.HitPos, 11, 10, 0.48, 460)

            local ed = EffectData()
            ed:SetOrigin(tr.HitPos)
            ed:SetNormal(tr.HitNormal)
            ed:SetScale(2.6)
            ed:SetMagnitude(3)
            util.Effect("MetalSpark", ed, true, true)
            util.Effect("GlassImpact", ed, true, true)

            ShoveBarricadeProps(ent:WorldSpaceCenter(), flatDir, 460)
            if owner:IsPlayer() then
                owner:ViewPunch(Angle(8.5, math.Rand(-2.8, 2.8), -2.2))
            end
            return
        end

        if IsValid(ent) and (ent:IsNPC() or ent:IsPlayer()) then
            local dmg = DamageInfo()
            dmg:SetDamage(isHeavy and 85 or 50)
            dmg:SetDamageType(DMG_CLUB)
            dmg:SetAttacker(owner)
            dmg:SetInflictor(wepRef)
            dmg:SetDamageForce(flatDir * (isHeavy and 54000 or 32000) + Vector(0, 0, 14000))
            dmg:SetDamagePosition(tr.HitPos)
            ent:TakeDamageInfo(dmg)
            if ent:IsPlayer() then
                ent:SetVelocity(flatDir * (isHeavy and 460 or 300) + Vector(0, 0, 180))
            end
            ent:EmitSound("physics/body/body_medium_impact_hard6.wav", 94, 84)
            ent:EmitSound("physics/metal/metal_canister_impact_hard2.wav", 86, 88)
        elseif IsValid(ent) then
            local phys = ent:GetPhysicsObject()
            if IsValid(phys) then
                phys:Wake()
                phys:SetVelocity(sDir * (isHeavy and 640 or 380) + Vector(0, 0, 150))
            end
            ent:EmitSound("physics/metal/metal_solid_impact_hard4.wav", 94, 88)
        else
            sound.Play("physics/metal/metal_solid_impact_hard1.wav", tr.HitPos, 92, 84, 1.0)
        end

        local ed = EffectData()
        ed:SetOrigin(tr.HitPos)
        ed:SetNormal(tr.HitNormal)
        util.Effect("MetalSpark", ed, true, true)
        if owner:IsPlayer() then
            owner:ViewPunch(Angle(6.0, math.Rand(-2.0, 2.0), -1.5))
        end
    end)
end

function SWEP:PrimaryAttack()
    self:DoRamStrike(true)
end

function SWEP:SecondaryAttack()
    self:DoRamStrike(false)
end

-- ============================================================================
-- CLIENT: STUDIO-SHADED 3D SWAT BATTERING RAM + TWO-HANDED TOP-HANDLE GRIP!
-- ============================================================================
if CLIENT then
    local SelectIconMat = Material("entities/weapon_tbmg_battering_ram.png", "noclamp smooth")
    function SWEP:DrawWeaponSelection(x, y, wide, tall, alpha)
        local size = math.min(wide, tall) - 8
        local ix = x + math.floor((wide - size) * 0.5)
        local iy = y + math.floor((tall - size) * 0.5)
        surface.SetDrawColor(255, 255, 255, alpha)
        surface.SetMaterial(SelectIconMat)
        surface.DrawTexturedRect(ix, iy, size, size)
    end

    local InvisMat = CreateMaterial("tbmg_ram_invis_v2", "UnlitGeneric", {
        ["$basetexture"] = "color/white",
        ["$alpha"]       = "0",
        ["$translucent"] = "1",
    })
    local RamMat = CreateMaterial("tbmg_ram_sculpt_v2", "UnlitGeneric", {
        ["$basetexture"] = "color/white",
        ["$vertexcolor"] = "1",
        ["$nocull"]      = "1",
    })

    -- Two-handed bone pose for c_smg1.mdl: BOTH hands grip the TWO TOP HANDLES cleanly!
    -- Left hand forward on Front Top Handle, Right hand behind on Rear Top Handle!
    local RAM_BONE_MODS = {
        ["ValveBiped.base"]             = { scale = Vector(0.009, 0.009, 0.009), pos = Vector(0, 0, 0), angle = Angle(0, 0, 0) },
        -- Left arm reaches forward-right holding the FRONT top handle palm-down
        ["ValveBiped.Bip01_L_UpperArm"] = { scale = Vector(1, 1, 1), pos = Vector(3.5, 2.5, -2.8), angle = Angle(-6, 10, 12) },
        ["ValveBiped.Bip01_L_Forearm"]  = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(4, 10, -18) },
        ["ValveBiped.Bip01_L_Hand"]     = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(-10, -14, -68) },
        -- Right arm grips the REAR top handle palm-down behind the left hand
        ["ValveBiped.Bip01_R_UpperArm"] = { scale = Vector(1, 1, 1), pos = Vector(2.0, -2.5, -3.5), angle = Angle(6, -12, -8) },
        ["ValveBiped.Bip01_R_Forearm"]  = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(-8, -8, 12) },
        ["ValveBiped.Bip01_R_Hand"]     = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(8, 12, 62) },
        -- Tight fist curl around both top handle bars!
        ["ValveBiped.Bip01_L_Finger0"]  = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(18, -14, 0) },
        ["ValveBiped.Bip01_L_Finger1"]  = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, -58, 0) },
        ["ValveBiped.Bip01_L_Finger11"] = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, -78, 0) },
        ["ValveBiped.Bip01_L_Finger2"]  = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, -64, 0) },
        ["ValveBiped.Bip01_L_Finger21"] = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, -82, 0) },
        ["ValveBiped.Bip01_L_Finger3"]  = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, -66, 0) },
        ["ValveBiped.Bip01_L_Finger31"] = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, -80, 0) },
        ["ValveBiped.Bip01_L_Finger4"]  = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, -60, 0) },
        ["ValveBiped.Bip01_L_Finger41"] = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, -76, 0) },
        ["ValveBiped.Bip01_R_Finger0"]  = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(-18, -14, 0) },
        ["ValveBiped.Bip01_R_Finger1"]  = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, -58, 0) },
        ["ValveBiped.Bip01_R_Finger11"] = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, -78, 0) },
        ["ValveBiped.Bip01_R_Finger2"]  = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, -64, 0) },
        ["ValveBiped.Bip01_R_Finger21"] = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, -82, 0) },
        ["ValveBiped.Bip01_R_Finger3"]  = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, -66, 0) },
        ["ValveBiped.Bip01_R_Finger31"] = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, -80, 0) },
        ["ValveBiped.Bip01_R_Finger4"]  = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, -60, 0) },
        ["ValveBiped.Bip01_R_Finger41"] = { scale = Vector(1, 1, 1), pos = Vector(0, 0, 0), angle = Angle(0, -76, 0) },
    }

    function SWEP:ResetRamBones(vm)
        if not IsValid(vm) then return end
        local n = vm:GetBoneCount() or 0
        for i = 0, n - 1 do
            vm:ManipulateBoneScale(i, Vector(1, 1, 1))
            vm:ManipulateBonePosition(i, Vector(0, 0, 0))
            vm:ManipulateBoneAngles(i, Angle(0, 0, 0))
        end
    end

    -- Smooth two-handed swing animation moving BOTH arms + ram as one heavy unit!
    function SWEP:GetViewModelPosition(pos, ang)
        local now = CurTime()
        local last = (self.GetLastSwingTime and self:GetLastSwingTime()) or 0
        local heavy = (self.GetHeavySwing and self:GetHeavySwing()) or false
        local didHit = (self.GetHitSwing and self:GetHitSwing()) or false
        local dt = now - last

        local fwdOff, rightOff, upOff = 2.0, 2.2, -2.5
        local pitchOff, yawOff, rollOff = 2.0, -4.0, 0

        -- Subtle heavy idle breath sway
        local sway = math.sin(now * 1.9) * 0.35
        upOff = upOff + sway

        if dt >= 0 and dt < 0.90 then
            if didHit then
                -- SLAMMING INTO A DOOR / TARGET:
                -- 0.00..0.14: Heavy pull-back load
                -- 0.14..0.28: Violent straight FORWARD slam!
                -- 0.28..0.52: Recoil follow-through UP and to the LEFT
                -- 0.52..0.90: Settle smoothly back DOWN into two-handed carry
                if dt < 0.14 then
                    local t = dt / 0.14
                    local e = t * t
                    fwdOff   = fwdOff   - 5.5 * e
                    rightOff = rightOff + 2.8 * e
                    upOff    = upOff    - 1.2 * e
                    yawOff   = yawOff   - 8.0 * e
                elseif dt < 0.28 then
                    local t = (dt - 0.14) / 0.14
                    local e = 1 - (1 - t) * (1 - t)
                    fwdOff   = fwdOff   + Lerp(e, -5.5, heavy and 16.0 or 11.5)
                    rightOff = rightOff + Lerp(e,  2.8, -1.8)
                    upOff    = upOff    + Lerp(e, -1.2,  1.2)
                    pitchOff = pitchOff + Lerp(e,  0.0, -5.0)
                    yawOff   = yawOff   + Lerp(e, -8.0,  6.0)
                elseif dt < 0.54 then
                    local t = (dt - 0.28) / 0.26
                    local e = math.sin(t * math.pi * 0.5)
                    fwdOff   = fwdOff   + Lerp(e, heavy and 16.0 or 11.5, 4.0)
                    rightOff = rightOff + Lerp(e, -1.8, -5.8)
                    upOff    = upOff    + Lerp(e,  1.2,  4.6)
                    pitchOff = pitchOff + Lerp(e, -5.0, -11.0)
                    yawOff   = yawOff   + Lerp(e,  6.0,  16.0)
                    rollOff  = rollOff  + Lerp(e,  0.0, -10.0)
                else
                    local t = (dt - 0.54) / 0.36
                    local e = t * t * (3 - 2 * t)
                    fwdOff   = fwdOff   + Lerp(e,  4.0, 0)
                    rightOff = rightOff + Lerp(e, -5.8, 0)
                    upOff    = upOff    + Lerp(e,  4.6, 0)
                    pitchOff = pitchOff + Lerp(e, -11.0, 0)
                    yawOff   = yawOff   + Lerp(e,  16.0, 0)
                    rollOff  = rollOff  + Lerp(e, -10.0, 0)
                end
            else
                -- OPEN SWING: Forward -> Up and to the Left -> Back Down!
                if dt < 0.13 then
                    local t = dt / 0.13
                    fwdOff   = fwdOff   - 4.2 * t
                    rightOff = rightOff + 2.4 * t
                    upOff    = upOff    - 1.0 * t
                elseif dt < 0.42 then
                    local t = (dt - 0.13) / 0.29
                    local e = math.sin(t * math.pi * 0.5)
                    fwdOff   = fwdOff   + Lerp(e, -4.2, 11.0)
                    rightOff = rightOff + Lerp(e,  2.4, -7.8)
                    upOff    = upOff    + Lerp(e, -1.0,  5.6)
                    pitchOff = pitchOff + Lerp(e,  0.0, -13.0)
                    yawOff   = yawOff   + Lerp(e,  0.0,  22.0)
                    rollOff  = rollOff  + Lerp(e,  0.0, -14.0)
                else
                    local t = (dt - 0.42) / 0.48
                    local e = t * t * (3 - 2 * t)
                    fwdOff   = fwdOff   + Lerp(e,  11.0, 0)
                    rightOff = rightOff + Lerp(e, -7.8, 0)
                    upOff    = upOff    + Lerp(e,  5.6, 0)
                    pitchOff = pitchOff + Lerp(e, -13.0, 0)
                    yawOff   = yawOff   + Lerp(e,  22.0, 0)
                    rollOff  = rollOff  + Lerp(e, -14.0, 0)
                end
            end
        end

        local rAng = Angle(ang.p, ang.y, ang.r)
        rAng:RotateAroundAxis(rAng:Right(),   pitchOff)
        rAng:RotateAroundAxis(rAng:Up(),      yawOff)
        rAng:RotateAroundAxis(rAng:Forward(), rollOff)

        local rPos = pos + ang:Forward() * fwdOff + ang:Right() * rightOff + ang:Up() * upOff
        return rPos, rAng
    end

    -- Studio-shaded procedural 3D SWAT Battering Ram IMesh!
    -- Coordinate convention:
    --   Top handle grip centerline is at Z = 0, Y = 0!
    --   Front Top Handle centered at X = +4.6 (inside Left Hand)
    --   Rear  Top Handle centered at X = -4.6 (inside Right Hand)
    --   Heavy steel cylinder body hangs directly BELOW handles at Z = -3.8!
    local RAM_MESH = nil

    local function BuildRamMesh()
        local PAL = {
            steelCoat   = {  30,  34,  40 }, -- Powder-coated tactical black steel cylinder
            steelDark   = {  20,  22,  26 }, -- Welded gussets, endcap recessed ring, inner struts
            steelImpact = { 108, 116, 128 }, -- Heavy chamfered brushed-steel front impact head
            steelBolt   = { 166, 174, 186 }, -- Recessed hex bolts & weld wear highlight
            rubberGrip  = {  18,  20,  22 }, -- Knurled rubber grip sleeves on both top handles
            rubberRib   = {  34,  37,  42 }, -- Grip knurling ribs
            hazardYel   = { 242, 188,  28 }, -- High-vis tactical yellow warning band near nose
            hazardBlk   = {  22,  24,  28 }, -- Dark collar ring border
        }

        local KEY_DIR  = Vector(0.32, 0.56, 0.76):GetNormalized()
        local FILL_DIR = Vector(-0.52, -0.46, 0.42):GetNormalized()
        local VIEW_DIR = Vector(-0.66, 0.42, 0.40):GetNormalized()
        local HALF_KEY = (KEY_DIR + VIEW_DIR):GetNormalized()

        local function ShadeVert(col, norm, specBoost)
            local n = norm:GetNormalized()
            local d1 = math.Clamp(n:Dot(KEY_DIR) * 0.5 + 0.5, 0, 1)
            local d2 = math.max(0, n:Dot(FILL_DIR)) * 0.28
            local upLift = math.max(0, n.z) * 0.16
            local botBounce = math.max(0, -n.z) * 0.11
            local spec = (specBoost and specBoost > 0) and (math.pow(math.max(0, n:Dot(HALF_KEY)), 16) * specBoost) or 0
            local mul = 0.44 + math.pow(d1, 1.12) * 0.58 + d2 + upLift + botBounce
            return math.Clamp(math.floor(col[1] * mul + spec * 212), 0, 255),
                   math.Clamp(math.floor(col[2] * mul + spec * 218), 0, 255),
                   math.Clamp(math.floor(col[3] * mul + spec * 228), 0, 255),
                   255
        end

        local tris = {}
        local function PushTri(p1, n1, p2, n2, p3, n3, col, spec)
            local r1, g1, b1, a1 = ShadeVert(col, n1, spec)
            local r2, g2, b2, a2 = ShadeVert(col, n2, spec)
            local r3, g3, b3, a3 = ShadeVert(col, n3, spec)
            tris[#tris + 1] = { p1, n1, r1, g1, b1, a1, p2, n2, r2, g2, b2, a2, p3, n3, r3, g3, b3, a3 }
        end

        local function PushQuad(p1, p2, p3, p4, n, col, spec)
            PushTri(p1, n, p2, n, p3, n, col, spec)
            PushTri(p1, n, p3, n, p4, n, col, spec)
        end

        local function AddBox(x0, x1, y0, y1, z0, z1, col, spec)
            local p000, p100 = Vector(x0, y0, z0), Vector(x1, y0, z0)
            local p110, p010 = Vector(x1, y1, z0), Vector(x0, y1, z0)
            local p001, p101 = Vector(x0, y0, z1), Vector(x1, y0, z1)
            local p111, p011 = Vector(x1, y1, z1), Vector(x0, y1, z1)
            PushQuad(p001, p101, p111, p011, Vector( 0,  0,  1), col, spec)
            PushQuad(p010, p110, p100, p000, Vector( 0,  0, -1), col, spec)
            PushQuad(p100, p110, p111, p101, Vector( 1,  0,  0), col, spec)
            PushQuad(p010, p000, p001, p011, Vector(-1,  0,  0), col, spec)
            PushQuad(p010, p011, p111, p110, Vector( 0,  1,  0), col, spec)
            PushQuad(p100, p101, p001, p000, Vector( 0, -1,  0), col, spec)
        end

        local function AddCylX(x0, x1, cy, cz, r0, r1, sides, cap0, cap1, col, spec)
            local dx, dr = x1 - x0, r0 - r1
            local sLen = math.sqrt(dx * dx + dr * dr)
            local nxS = (sLen > 1e-5) and (dr / sLen) or 0
            local nrS = (sLen > 1e-5) and (dx / sLen) or 1
            local c0, c1 = Vector(x0, cy, cz), Vector(x1, cy, cz)
            for i = 0, sides - 1 do
                local a0, a1 = (i / sides) * math.pi * 2, ((i + 1) / sides) * math.pi * 2
                local ca0, sa0, ca1, sa1 = math.cos(a0), math.sin(a0), math.cos(a1), math.sin(a1)
                local p00, p01 = Vector(x0, cy + ca0 * r0, cz + sa0 * r0), Vector(x0, cy + ca1 * r0, cz + sa1 * r0)
                local p10, p11 = Vector(x1, cy + ca0 * r1, cz + sa0 * r1), Vector(x1, cy + ca1 * r1, cz + sa1 * r1)
                local na, nb = Vector(nxS, ca0 * nrS, sa0 * nrS):GetNormalized(), Vector(nxS, ca1 * nrS, sa1 * nrS):GetNormalized()
                PushTri(p00, na, p01, nb, p11, nb, col, spec)
                PushTri(p00, na, p11, nb, p10, na, col, spec)
                if cap0 then PushTri(c0, Vector(-1, 0, 0), p01, Vector(-1, 0, 0), p00, Vector(-1, 0, 0), col, spec) end
                if cap1 then PushTri(c1, Vector( 1, 0, 0), p10, Vector( 1, 0, 0), p11, Vector( 1, 0, 0), col, spec) end
            end
        end

        local bodyZ = -3.85

        -- 1. Main 18-sided powder-coated heavy steel cylinder body
        AddCylX(-10.8, 10.6, 0, bodyZ, 2.25, 2.25, 18, true, true, PAL.steelCoat, 0.55)
        -- High-vis tactical yellow collar & black border rings near front impact head
        AddCylX(7.9,  8.25, 0, bodyZ, 2.34, 2.34, 18, true, true, PAL.hazardBlk, 0.35)
        AddCylX(8.25, 9.85, 0, bodyZ, 2.33, 2.33, 18, true, true, PAL.hazardYel, 0.32)
        AddCylX(9.85, 10.2, 0, bodyZ, 2.34, 2.34, 18, true, true, PAL.hazardBlk, 0.35)

        -- 2. Heavy chamfered brushed-steel FRONT IMPACT HEAD with 8 perimeter bolts!
        AddCylX(10.6, 11.4, 0, bodyZ, 2.35, 2.68, 18, true, false, PAL.steelDark, 0.62)
        AddCylX(11.4, 13.4, 0, bodyZ, 2.68, 2.68, 18, false, false, PAL.steelImpact, 0.85)
        AddCylX(13.4, 13.9, 0, bodyZ, 2.68, 2.35, 18, false, true, PAL.steelBolt, 0.90)
        for bi = 0, 7 do
            local a = (bi / 8) * math.pi * 2
            local by, bz = math.cos(a) * 1.95, bodyZ + math.sin(a) * 1.95
            AddCylX(13.82, 14.08, by, bz, 0.18, 0.16, 6, false, true, PAL.steelDark, 0.72)
        end

        -- 3. Rear welded steel counterbalance flange & endcap
        AddCylX(-11.8, -10.8, 0, bodyZ, 2.48, 2.42, 18, true, true, PAL.steelDark, 0.58)
        AddCylX(-12.2, -11.75, 0, bodyZ, 1.85, 2.42, 18, true, false, PAL.steelImpact, 0.78)

        -- 4. TWO HEAVY TOP WELDED U-BAR HANDLES centered at Z = 0 (directly inside BOTH hands!)
        local handleCenters = { -4.6, 4.6 }
        for _, hx in ipairs(handleCenters) do
            -- Welded mounting plate on top of cylinder
            AddBox(hx - 3.3, hx + 3.3, -0.88, 0.88, bodyZ + 2.0, bodyZ + 2.55, PAL.steelDark, 0.48)
            -- Front & rear steel vertical U-bar risers
            AddBox(hx - 2.9, hx - 2.15, -0.46, 0.46, bodyZ + 2.45, 0.48, PAL.steelImpact, 0.72)
            AddBox(hx + 2.15, hx + 2.9, -0.46, 0.46, bodyZ + 2.45, 0.48, PAL.steelImpact, 0.72)
            -- Top steel crossbar & knurled dark rubber grip sleeve centered RIGHT at Z = 0!
            AddCylX(hx - 2.85, hx + 2.85, 0, 0, 0.44, 0.44, 12, true, true, PAL.steelDark, 0.55)
            AddCylX(hx - 2.1,  hx + 2.1,  0, 0, 0.62, 0.62, 12, true, true, PAL.rubberGrip, 0.22)
            for rx = hx - 1.75, hx + 1.55, 0.58 do
                AddCylX(rx, rx + 0.26, 0, 0, 0.67, 0.67, 12, true, true, PAL.rubberRib, 0.25)
            end
        end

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

    local function EnsureRamMesh()
        if not RAM_MESH then RAM_MESH = BuildRamMesh() end
        return RAM_MESH
    end

    function TBMG_GetRamMesh()
        return EnsureRamMesh(), RamMat
    end

    function SWEP:PreDrawViewModel(vm)
        if IsValid(vm) then
            for boneName, mod in pairs(RAM_BONE_MODS) do
                local idx = vm:LookupBone(boneName)
                if idx then
                    vm:ManipulateBoneScale(idx, mod.scale)
                    vm:ManipulateBonePosition(idx, mod.pos)
                    vm:ManipulateBoneAngles(idx, mod.angle)
                end
            end
        end
        render.SetBlend(0)
        render.MaterialOverride(InvisMat)
        render.OverrideDepthEnable(true, false)
    end

    hook.Add("PreDrawPlayerHands", "TBMG_Ram_RestoreHands", function(hands, vm, ply, wep)
        if IsValid(wep) and wep:GetClass() == "weapon_tbmg_battering_ram" then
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
        local meshObj = EnsureRamMesh()
        if not meshObj then return end

        local bL = vm:LookupBone("ValveBiped.Bip01_L_Hand")
        local bR = vm:LookupBone("ValveBiped.Bip01_R_Hand")
        if not (bL and bR) then return end
        local mL, mR = vm:GetBoneMatrix(bL), vm:GetBoneMatrix(bR)
        if not (mL and mR) then return end

        -- Lock BOTH top handles mathematically into Left Hand (front) & Right Hand (rear)!
        local pL = mL:GetTranslation() + mL:GetForward() * 2.2 - mL:GetUp() * 0.4
        local pR = mR:GetTranslation() + mR:GetForward() * 2.2 - mR:GetUp() * 0.4
        local mid = (pL + pR) * 0.5
        local axisX = pL - pR
        local handDist = axisX:Length()
        if handDist < 0.5 then return end
        axisX:Normalize()

        -- Keep ram upright relative to view up so the heavy steel cylinder ALWAYS hangs straight under both top handles!
        local owner = self:GetOwner()
        local refUp = IsValid(owner) and owner:EyeAngles():Up() or Vector(0, 0, 1)
        local axisY = refUp:Cross(axisX)
        if axisY:LengthSqr() < 0.001 then axisY = Vector(0, 1, 0) else axisY:Normalize() end
        local axisZ = axisX:Cross(axisY):GetNormalized()

        -- Scale length cleanly so the two top handles (spaced 9.2u apart) fit hand-to-hand seamlessly
        local fitScale = math.Clamp(handDist / 9.2, 0.72, 1.18)

        local ramMat = Matrix()
        ramMat:SetForward(axisX * fitScale)
        ramMat:SetRight(-axisY * fitScale)
        ramMat:SetUp(axisZ * fitScale)
        ramMat:SetTranslation(mid)

        render.SetMaterial(RamMat)
        render.SetColorModulation(1, 1, 1)
        cam.PushModelMatrix(ramMat)
            meshObj:Draw()
        cam.PopModelMatrix()
    end

    function SWEP:DrawWorldModel()
        local meshObj = EnsureRamMesh()
        if not meshObj then return end
        local owner = self:GetOwner()
        local ramMat = Matrix()

        if IsValid(owner) then
            local bL = owner:LookupBone("ValveBiped.Bip01_L_Hand")
            local bR = owner:LookupBone("ValveBiped.Bip01_R_Hand")
            local mL = bL and owner:GetBoneMatrix(bL)
            local mR = bR and owner:GetBoneMatrix(bR)
            if mL and mR then
                local pL, pR = mL:GetTranslation(), mR:GetTranslation()
                local axisX = (pL - pR)
                if axisX:LengthSqr() > 4 then
                    axisX:Normalize()
                    local axisY = Vector(0, 0, 1):Cross(axisX)
                    if axisY:LengthSqr() < 0.001 then axisY = Vector(0, 1, 0) else axisY:Normalize() end
                    local axisZ = axisX:Cross(axisY):GetNormalized()
                    ramMat:SetForward(axisX * 0.95)
                    ramMat:SetRight(-axisY * 0.95)
                    ramMat:SetUp(axisZ * 0.95)
                    ramMat:SetTranslation((pL + pR) * 0.5)
                end
            elseif mR then
                ramMat:Translate(mR:GetTranslation() + mR:GetForward() * 6)
                ramMat:Rotate(mR:GetAngles())
                ramMat:Scale(Vector(0.92, 0.92, 0.92))
            end
        else
            ramMat:Translate(self:GetPos() + Vector(0, 0, 6))
            ramMat:Rotate(self:GetAngles())
            ramMat:Scale(Vector(0.95, 0.95, 0.95))
        end

        render.SetMaterial(RamMat)
        render.SetColorModulation(1, 1, 1)
        cam.PushModelMatrix(ramMat)
            meshObj:Draw()
        cam.PopModelMatrix()
    end
end
