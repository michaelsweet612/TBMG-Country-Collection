--[[===========================================================================
    SWAT Battering Ram (Heavy Steel Tactical Door Breaching Ram)
    ---------------------------------------------------------------------------
    Part of "TbMg's Country Collection" (Q -> Weapons -> TbMg's Country Collection).
      • Heavy sculpted 3D matte-black steel SWAT battering ram with dual side
        grip handles, yellow hazard collar, and reinforced impact head.
      • [LMB] Heavy Ram Thrust:
          - Smashes ANY closed or locked door wide open immediately (unlocks
            locked doors + shoves barricade props inward!).
          - Deals heavy blunt knockback (80 DMG) to enemies or blasts props!
      • [RMB] Quick Shove Bash (50 DMG + strong knockback).
      • Also used by MCPD SWAT breach teams!
===========================================================================--]]

AddCSLuaFile()

SWEP.PrintName       = "SWAT Battering Ram"
SWEP.Author          = "TbMg's Country Collection"
SWEP.Category        = "TbMg's Country Collection"
SWEP.Instructions    = "[LMB] Smash Locked Doors / Heavy Ram • [RMB] Quick Bash • Instantly unlocks & blasts doors open!"
SWEP.Purpose         = "Heavy steel SWAT breaching ram for smashing locked or barricaded doors wide open."

SWEP.Spawnable       = true
SWEP.AdminOnly       = false

SWEP.Slot            = 0
SWEP.SlotPos         = 6
SWEP.DrawAmmo        = false
SWEP.DrawCrosshair   = true
SWEP.AutoSwitchTo    = false
SWEP.AutoSwitchFrom  = false

SWEP.ViewModel       = "models/weapons/c_shotgun.mdl"
SWEP.WorldModel      = "models/weapons/w_shotgun.mdl"
SWEP.ViewModelFOV    = 62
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

if CLIENT then
    SWEP.WepSelectIcon = surface.GetTextureID("entities/weapon_tbmg_battering_ram")
end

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
    self:NetworkVar("Bool", 0, "HeavySwing")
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

function SWEP:DoRamStrike(isHeavy)
    local owner = self:GetOwner()
    if not IsValid(owner) then return end

    local now = CurTime()
    local delay = isHeavy and 0.92 or 0.62
    self:SetNextPrimaryFire(now + delay)
    self:SetNextSecondaryFire(now + delay)
    if self.SetLastSwingTime then self:SetLastSwingTime(now) end
    if self.SetHeavySwing then self:SetHeavySwing(isHeavy) end

    owner:SetAnimation(PLAYER_ATTACK1)
    if IsFirstTimePredicted() then
        self:EmitSound("weapons/iceaxe/swing1.wav", 78, isHeavy and 72 or 92)
    end

    if owner:IsPlayer() then
        owner:ViewPunch(Angle(isHeavy and -4.5 or -2.5, math.Rand(-1.2, 1.2), 0))
    end

    if not SERVER then return end

    local wepRef = self
    local impactDelay = isHeavy and 0.16 or 0.11
    timer.Simple(impactDelay, function()
        if not IsValid(wepRef) or not IsValid(owner) or not owner:Alive() then return end

        local eye = owner:EyePos()
        local dir = owner:GetAimVector()
        local tr = util.TraceHull({
            start  = eye,
            endpos = eye + dir * (isHeavy and 104 or 84),
            mins   = Vector(-12, -12, -12),
            maxs   = Vector(12, 12, 12),
            filter = owner,
        })

        if not tr.Hit then return end

        local ent = tr.Entity
        local flatDir = Vector(dir.x, dir.y, 0)
        if flatDir:LengthSqr() < 0.01 then flatDir = Vector(1, 0, 0) else flatDir:Normalize() end

        -- Smashing a Door!
        if IsValid(ent) and DOOR_CLASSES[ent:GetClass()] then
            ent.TBMG_PlayerLocked = false
            ent.TBMG_SiegeBreachedUntil = CurTime() + 45
            ent.TBMG_BreachedUntil = CurTime() + 45
            ent:Fire("Unlock")

            if ent:GetClass() == "prop_door_rotating" then
                ent:Fire("SetSpeed", "840")
                ent:Fire("OpenAwayFrom", "!activator", 0, owner, owner)
                timer.Simple(2.5, function()
                    if IsValid(ent) then ent:Fire("SetSpeed", "100") end
                end)
            else
                ent:Fire("Open", "", 0, owner, owner)
            end

            ent:EmitSound("physics/metal/metal_solid_impact_hard4.wav", 102, 84)
            ent:EmitSound("physics/wood/wood_panel_break1.wav", 98, 86)
            ent:EmitSound("physics/wood/wood_crate_break2.wav", 95, 92)
            util.ScreenShake(tr.HitPos, 9, 10, 0.45, 420)

            local ed = EffectData()
            ed:SetOrigin(tr.HitPos)
            ed:SetNormal(tr.HitNormal)
            ed:SetScale(2.5)
            ed:SetMagnitude(3)
            util.Effect("MetalSpark", ed, true, true)
            util.Effect("GlassImpact", ed, true, true)

            ShoveBarricadeProps(ent:WorldSpaceCenter(), flatDir, 440)
            if owner:IsPlayer() then
                owner:ViewPunch(Angle(7, math.Rand(-2.5, 2.5), 0))
            end
            return
        end

        -- Hitting an NPC, Player, Prop, or Wall
        if IsValid(ent) and (ent:IsNPC() or ent:IsPlayer()) then
            local dmg = DamageInfo()
            dmg:SetDamage(isHeavy and 80 or 48)
            dmg:SetDamageType(DMG_CLUB)
            dmg:SetAttacker(owner)
            dmg:SetInflictor(wepRef)
            dmg:SetDamageForce(flatDir * (isHeavy and 52000 or 32000) + Vector(0, 0, 14000))
            dmg:SetDamagePosition(tr.HitPos)
            ent:TakeDamageInfo(dmg)
            if ent:IsPlayer() then
                ent:SetVelocity(flatDir * (isHeavy and 460 or 300) + Vector(0, 0, 180))
            end
            ent:EmitSound("physics/body/body_medium_impact_hard6.wav", 92, 86)
            ent:EmitSound("physics/metal/metal_canister_impact_hard2.wav", 85, 90)
        elseif IsValid(ent) then
            local phys = ent:GetPhysicsObject()
            if IsValid(phys) then
                phys:Wake()
                phys:SetVelocity(dir * (isHeavy and 620 or 380) + Vector(0, 0, 140))
            end
            ent:EmitSound("physics/metal/metal_solid_impact_hard4.wav", 94, 88)
        else
            sound.Play("physics/metal/metal_solid_impact_hard1.wav", tr.HitPos, 90, 86, 1.0)
        end

        local ed = EffectData()
        ed:SetOrigin(tr.HitPos)
        ed:SetNormal(tr.HitNormal)
        util.Effect("MetalSpark", ed, true, true)
    end)
end

function SWEP:PrimaryAttack()
    self:DoRamStrike(true)
end

function SWEP:SecondaryAttack()
    self:DoRamStrike(false)
end

-- ============================================================================
-- CUSTOM SCULPTED 3D SWAT BATTERING RAM (VIEWMODEL & WORLDMODEL)
-- ============================================================================
if CLIENT then
    local Parts = nil
    local GUN_BASIS = Matrix({
        { 0, 1, 0, 0 },
        { 0, 0, 1, 0 },
        { 1, 0, 0, 0 },
        { 0, 0, 0, 1 },
    })

    local function EnsureParts()
        if Parts then return Parts end
        local function mk(mdl)
            local e = ClientsideModel(mdl, RENDERGROUP_OPAQUE)
            if IsValid(e) then
                e:SetNoDraw(true)
                e:SetMaterial("models/debug/debugwhite")
            end
            return e
        end
        Parts = {
            box  = mk("models/hunter/blocks/cube025x025x025.mdl"),
            tube = mk("models/hunter/tubes/tube1x1x1.mdl"),
        }
        return Parts
    end

    local function DrawPiece(ent, basePos, baseAng, lPos, lAng, scale, r, g, b)
        if not IsValid(ent) then return end
        local p, a = LocalToWorld(lPos, lAng, basePos, baseAng)
        local m = Matrix()
        m:Scale(scale)
        ent:EnableMatrix("RenderMultiply", m)
        ent:SetPos(p)
        ent:SetAngles(a)
        ent:SetupBones()
        render.SetColorModulation(r, g, b)
        ent:DrawModel()
    end

    local function DrawRamModel(basePos, baseAng, s)
        local p = EnsureParts()
        if not p then return end

        -- Main heavy black steel cylinder body
        DrawPiece(p.tube, basePos, baseAng, Vector(4.0 * s, 0, 0), Angle(90, 0, 0), Vector(0.095 * s, 0.095 * s, 0.42 * s), 0.12, 0.13, 0.15)
        -- Reinforced flattened impact head (front)
        DrawPiece(p.tube, basePos, baseAng, Vector(15.2 * s, 0, 0), Angle(90, 0, 0), Vector(0.115 * s, 0.115 * s, 0.075 * s), 0.24, 0.26, 0.30)
        DrawPiece(p.box, basePos, baseAng, Vector(16.6 * s, 0, 0), Angle(0, 0, 0), Vector(0.16 * s, 0.38 * s, 0.38 * s), 0.18, 0.19, 0.21)
        -- High-vis tactical yellow collar stripe near front impact head
        DrawPiece(p.tube, basePos, baseAng, Vector(12.2 * s, 0, 0), Angle(90, 0, 0), Vector(0.100 * s, 0.100 * s, 0.036 * s), 0.92, 0.72, 0.12)
        -- Rear steel counter-weight cap
        DrawPiece(p.tube, basePos, baseAng, Vector(-7.2 * s, 0, 0), Angle(90, 0, 0), Vector(0.105 * s, 0.105 * s, 0.055 * s), 0.22, 0.24, 0.28)
        -- Front top/side wrap-around tactical grip handle
        DrawPiece(p.box, basePos, baseAng, Vector(8.2 * s, 0, 3.2 * s), Angle(0, 0, 0), Vector(0.42 * s, 0.10 * s, 0.10 * s), 0.08, 0.08, 0.09)
        DrawPiece(p.box, basePos, baseAng, Vector(6.0 * s, 0, 2.0 * s), Angle(0, 0, 0), Vector(0.09 * s, 0.09 * s, 0.26 * s), 0.20, 0.21, 0.24)
        DrawPiece(p.box, basePos, baseAng, Vector(10.4 * s, 0, 2.0 * s), Angle(0, 0, 0), Vector(0.09 * s, 0.09 * s, 0.26 * s), 0.20, 0.21, 0.24)
        -- Rear grip handle
        DrawPiece(p.box, basePos, baseAng, Vector(-1.2 * s, 0, 3.2 * s), Angle(0, 0, 0), Vector(0.42 * s, 0.10 * s, 0.10 * s), 0.08, 0.08, 0.09)
        DrawPiece(p.box, basePos, baseAng, Vector(-3.4 * s, 0, 2.0 * s), Angle(0, 0, 0), Vector(0.09 * s, 0.09 * s, 0.26 * s), 0.20, 0.21, 0.24)
        DrawPiece(p.box, basePos, baseAng, Vector(1.0 * s, 0, 2.0 * s), Angle(0, 0, 0), Vector(0.09 * s, 0.09 * s, 0.26 * s), 0.20, 0.21, 0.24)

        render.SetColorModulation(1, 1, 1)
    end

    function SWEP:PreDrawViewModel(vm)
        if IsValid(vm) then vm:SetMaterial("engine/occlusionproxy") end
    end

    function SWEP:PostDrawViewModel(vm)
        if IsValid(vm) then vm:SetMaterial("") end
        if not IsValid(vm) then return end

        local bone = vm:LookupBone("ValveBiped.Gun")
        if not bone then return end
        local bm = vm:GetBoneMatrix(bone)
        if not bm then return end

        local aligned = bm * GUN_BASIS
        local pos, ang = aligned:GetTranslation(), aligned:GetAngles()

        -- Procedural ramming thrust animation!
        local lastSwing = (self.GetLastSwingTime and self:GetLastSwingTime()) or 0
        local heavy = (self.GetHeavySwing and self:GetHeavySwing()) or false
        local dt = CurTime() - lastSwing
        local thrust = 0
        local pitchOff = 0
        if dt >= 0 and dt < 0.72 then
            if dt < 0.12 then
                -- Wind back
                thrust = -(dt / 0.12) * (heavy and 6.5 or 3.8)
                pitchOff = -(dt / 0.12) * 8
            elseif dt < 0.26 then
                -- Violent forward slam!
                local u = (dt - 0.12) / 0.14
                thrust = Lerp(u, heavy and -6.5 or -3.8, heavy and 13.5 or 8.5)
                pitchOff = Lerp(u, -8, 4)
            else
                -- Recover smoothly
                local u = (dt - 0.26) / 0.46
                thrust = Lerp(u, heavy and 13.5 or 8.5, 0)
                pitchOff = Lerp(u, 4, 0)
            end
        end

        local rPos = pos + ang:Forward() * (3.5 + thrust) + ang:Right() * 1.0 + ang:Up() * -2.2
        local rAng = Angle(ang.p + pitchOff, ang.y, ang.r)
        DrawRamModel(rPos, rAng, 0.85)
    end

    function SWEP:DrawWorldModel()
        local owner = self:GetOwner()
        if not IsValid(owner) then
            DrawRamModel(self:GetPos(), self:GetAngles(), 0.95)
            return
        end
        local bone = owner:LookupBone("ValveBiped.Bip01_R_Hand")
        if not bone then return end
        local bm = owner:GetBoneMatrix(bone)
        if not bm then return end
        local pos, ang = bm:GetTranslation(), bm:GetAngles()
        ang:RotateAroundAxis(ang:Right(), 8)
        ang:RotateAroundAxis(ang:Forward(), 180)
        DrawRamModel(pos + ang:Forward() * 6.0 + ang:Up() * -2.2 + ang:Right() * -1.8, ang, 0.92)
    end
end
