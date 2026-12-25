--[[===========================================================================
    Breaching Shotgun (SWAT Masterkey / 870 Entry Door-Breacher)
    ---------------------------------------------------------------------------
    Part of "TbMg's Country Collection" (Q -> Weapons -> TbMg's Country Collection).
      • Compact custom 3D SWAT breaching shotgun with pistol grip, standoff
        serrated breaching choke, heat shield, and tactical shell saddle.
      • [LMB] Fires heavy frangible breaching buckshot:
          - Shooting any closed or locked door within 240u IMMEDIATELY unlocks
            it, blasts the lock with metal sparks, flings the door wide open,
            and shoves barricade props inward!
          - Also packs devastating close-quarters combat damage!
      • [R] Shell-by-shell tactical reload (interruptible by firing).
      • Full NPC & MCPD SWAT compatibility!
===========================================================================--]]

AddCSLuaFile()

SWEP.PrintName       = "Breaching Shotgun"
SWEP.Author          = "TbMg's Country Collection"
SWEP.Category        = "TbMg's Country Collection"
SWEP.Instructions    = "[LMB] Blast Door Locks / Fire Breaching Buckshot • [R] Reload • Unlocks & blows doors wide open!"
SWEP.Purpose         = "Compact SWAT tactical breaching shotgun that blasts locked doors open immediately."

SWEP.Spawnable       = true
SWEP.AdminOnly       = false

SWEP.Slot            = 3
SWEP.SlotPos         = 4
SWEP.DrawAmmo        = true
SWEP.DrawCrosshair   = true
SWEP.AutoSwitchTo    = false
SWEP.AutoSwitchFrom  = false

SWEP.ViewModel       = "models/weapons/c_shotgun.mdl"
SWEP.WorldModel      = "models/weapons/w_shotgun.mdl"
SWEP.ViewModelFOV    = 62
SWEP.UseHands        = true
SWEP.HoldType        = "shotgun"

SWEP.Primary.ClipSize      = 6
SWEP.Primary.DefaultClip   = 24
SWEP.Primary.Automatic     = false
SWEP.Primary.Ammo          = "Buckshot"
SWEP.Primary.Damage        = 16
SWEP.Primary.NumShots      = 10
SWEP.Primary.Spread        = 0.055
SWEP.Primary.Delay         = 0.78

SWEP.Secondary.ClipSize    = -1
SWEP.Secondary.DefaultClip = -1
SWEP.Secondary.Automatic   = false
SWEP.Secondary.Ammo        = "none"

if CLIENT then
    SWEP.WepSelectIcon = surface.GetTextureID("entities/weapon_tbmg_breaching_shotgun")
end

local DOOR_CLASSES = {
    prop_door_rotating = true,
    func_door_rotating = true,
    func_door          = true,
}

local function ShoveBarricadeProps(origin, inwardDir, power)
    for _, ent in ipairs(ents.FindInSphere(origin, 115)) do
        if IsValid(ent) and (ent:GetClass() == "prop_physics" or ent:GetClass() == "prop_physics_multiplayer") then
            local phys = ent:GetPhysicsObject()
            if IsValid(phys) then
                if not phys:IsMotionEnabled() then
                    phys:EnableMotion(true)
                end
                phys:Wake()
                phys:SetVelocity(inwardDir * power + Vector(math.Rand(-55, 55), math.Rand(-55, 55), 140))
            end
        end
    end
end

function SWEP:SetupDataTables()
    self:NetworkVar("Bool", 0, "Reloading")
    self:NetworkVar("Float", 0, "LastShotTime")
end

function SWEP:Initialize()
    self:SetHoldType(self.HoldType)
    self:SetColor(Color(255, 255, 255, 255))
    self._ReloadToken = 0
    if self.SetupWeaponHoldTypeForAI then
        self:SetupWeaponHoldTypeForAI("shotgun")
    end
end

function SWEP:CanBePickedUpByNPCs()
    return true
end

function SWEP:GetNPCBurstSettings()
    return 1, 2, 0.85
end

function SWEP:GetNPCRestTimes()
    return 0.75, 1.25
end

function SWEP:GetNPCBulletSpread()
    return 5
end

function SWEP:Deploy()
    self:SetHoldType(self.HoldType)
    self:SendWeaponAnim(ACT_VM_DRAW)
    self:SetNextPrimaryFire(CurTime() + 0.5)
    if SERVER then
        self._ReloadToken = (self._ReloadToken or 0) + 1
        if self.SetReloading then self:SetReloading(false) end
    end
    return true
end

function SWEP:Holster()
    if SERVER then
        self._ReloadToken = (self._ReloadToken or 0) + 1
        if self.SetReloading then self:SetReloading(false) end
    end
    return true
end

function SWEP:TryBreachDoor(owner)
    if not SERVER or not IsValid(owner) then return end
    local eyePos = owner.GetShootPos and owner:GetShootPos() or (owner:GetPos() + Vector(0, 0, 56))
    local aimDir = owner:GetAimVector()
    local tr = util.TraceLine({
        start  = eyePos,
        endpos = eyePos + aimDir * 240,
        filter = owner,
    })

    local door = tr.Entity
    if not (tr.Hit and IsValid(door) and DOOR_CLASSES[door:GetClass()]) then return end

    door.TBMG_PlayerLocked = false
    door.TBMG_SiegeBreachedUntil = CurTime() + 45
    door.TBMG_BreachedUntil = CurTime() + 45
    door:Fire("Unlock")

    local inward = Vector(aimDir.x, aimDir.y, 0)
    if inward:LengthSqr() < 0.01 then inward = Vector(1, 0, 0) else inward:Normalize() end

    if door:GetClass() == "prop_door_rotating" then
        door:Fire("SetSpeed", "780")
        door:Fire("OpenAwayFrom", "!activator", 0, owner, owner)
        timer.Simple(2.4, function()
            if IsValid(door) then
                door:Fire("SetSpeed", "100")
            end
        end)
    else
        door:Fire("Open", "", 0, owner, owner)
    end

    door:EmitSound("physics/metal/metal_box_impact_bullet1.wav", 95, 92)
    door:EmitSound("physics/wood/wood_panel_break1.wav", 94, 88)

    local ed = EffectData()
    ed:SetOrigin(tr.HitPos)
    ed:SetNormal(tr.HitNormal)
    ed:SetMagnitude(3)
    ed:SetScale(2)
    util.Effect("MetalSpark", ed, true, true)
    util.Effect("StunstickImpact", ed, true, true)

    ShoveBarricadeProps(door:WorldSpaceCenter(), inward, 360)
end

function SWEP:PrimaryAttack()
    local owner = self:GetOwner()
    if not IsValid(owner) then return end

    if self:Clip1() <= 0 then
        if owner:IsNPC() then
            self:SetClip1(self.Primary.ClipSize)
        else
            self:EmitSound("weapons/shotgun/shotgun_empty.wav", 75, 100)
            self:SetNextPrimaryFire(CurTime() + 0.35)
            self:Reload()
            return
        end
    end

    -- Interrupt reload immediately if player clicks fire
    if SERVER and self.GetReloading and self:GetReloading() then
        self._ReloadToken = (self._ReloadToken or 0) + 1
        self:SetReloading(false)
    end

    local now = CurTime()
    self:SetNextPrimaryFire(now + self.Primary.Delay)
    if self.SetLastShotTime then self:SetLastShotTime(now) end

    local isNPC = owner:IsNPC()
    local dmg = isNPC and 8 or self.Primary.Damage

    local bullet = {
        Num       = self.Primary.NumShots,
        Src       = owner.GetShootPos and owner:GetShootPos() or (owner:GetPos() + Vector(0, 0, 56)),
        Dir       = owner:GetAimVector(),
        Spread    = Vector(self.Primary.Spread, self.Primary.Spread, 0),
        Tracer    = 1,
        TracerName = "Tracer",
        Force     = 14,
        Damage    = dmg,
        AmmoType  = self.Primary.Ammo,
    }
    owner:FireBullets(bullet)

    self:TakePrimaryAmmo(1)
    self:SendWeaponAnim(ACT_VM_PRIMARYATTACK)
    owner:MuzzleFlash()
    owner:SetAnimation(PLAYER_ATTACK1)

    if owner:IsPlayer() then
        owner:ViewPunch(Angle(-5.5, math.Rand(-1.8, 1.8), 0))
    end

    if IsFirstTimePredicted() or isNPC then
        self:EmitSound("weapons/shotgun/shotgun_fire7.wav", 104, math.random(93, 100))
    end

    -- Check instant door lock breaching
    self:TryBreachDoor(owner)

    -- Crisp pump-action rack sound
    if SERVER and owner:IsPlayer() then
        local wepRef = self
        timer.Simple(0.28, function()
            if IsValid(wepRef) then
                wepRef:SendWeaponAnim(ACT_SHOTGUN_PUMP)
                wepRef:EmitSound("weapons/shotgun/shotgun_cock_back.wav", 72, 104)
            end
        end)
        timer.Simple(0.46, function()
            if IsValid(wepRef) then
                wepRef:EmitSound("weapons/shotgun/shotgun_cock_forward.wav", 72, 104)
            end
        end)
    end
end

function SWEP:SecondaryAttack()
    -- No secondary; keep clean
end

function SWEP:Reload()
    local owner = self:GetOwner()
    if not IsValid(owner) or not owner:IsPlayer() then return end
    if self.GetReloading and self:GetReloading() then return end
    if self:Clip1() >= self.Primary.ClipSize then return end
    if owner:GetAmmoCount(self.Primary.Ammo) <= 0 then return end

    if not SERVER then return end

    self._ReloadToken = (self._ReloadToken or 0) + 1
    local tok = self._ReloadToken
    if self.SetReloading then self:SetReloading(true) end
    self:SendWeaponAnim(ACT_SHOTGUN_RELOAD_START)
    owner:SetAnimation(PLAYER_RELOAD)

    local wepRef = self
    local function LoadNextShell()
        if not IsValid(wepRef) or not IsValid(owner) or not owner:Alive() then return end
        if wepRef._ReloadToken ~= tok then return end
        if wepRef:Clip1() >= wepRef.Primary.ClipSize or owner:GetAmmoCount(wepRef.Primary.Ammo) <= 0 then
            wepRef:SendWeaponAnim(ACT_SHOTGUN_RELOAD_FINISH)
            wepRef:EmitSound("weapons/shotgun/shotgun_cock_forward.wav", 72, 102)
            if wepRef.SetReloading then wepRef:SetReloading(false) end
            wepRef:SetNextPrimaryFire(CurTime() + 0.3)
            return
        end

        wepRef:SendWeaponAnim(ACT_VM_RELOAD)
        wepRef:EmitSound("weapons/shotgun/shotgun_reload" .. math.random(1, 3) .. ".wav", 75, 104)
        wepRef:SetClip1(wepRef:Clip1() + 1)
        owner:RemoveAmmo(1, wepRef.Primary.Ammo)

        timer.Simple(0.42, LoadNextShell)
    end

    timer.Simple(0.32, LoadNextShell)
end

-- ============================================================================
-- CUSTOM COMPACT TACTICAL SWAT BREACHING SHOTGUN 3D MODEL (CLIENT)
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

    local function DrawBreacherModel(basePos, baseAng, pumpSlide, scaleMul)
        local p = EnsureParts()
        if not p then return end
        local s = scaleMul or 1.0

        -- Matte tactical receiver
        DrawPiece(p.box, basePos, baseAng, Vector(2 * s, 0, 0.8 * s), Angle(0, 0, 0), Vector(0.95 * s, 0.22 * s, 0.26 * s), 0.14, 0.15, 0.17)
        -- Short thick barrel + perforated heat shield
        DrawPiece(p.tube, basePos, baseAng, Vector(11.5 * s, 0, 1.55 * s), Angle(90, 0, 0), Vector(0.032 * s, 0.032 * s, 0.28 * s), 0.16, 0.17, 0.19)
        -- Underbarrel magazine tube
        DrawPiece(p.tube, basePos, baseAng, Vector(10.2 * s, 0, 0.45 * s), Angle(90, 0, 0), Vector(0.028 * s, 0.028 * s, 0.22 * s), 0.13, 0.14, 0.16)
        -- Serrated standoff breaching muzzle choke (bright steel teeth at tip!)
        DrawPiece(p.tube, basePos, baseAng, Vector(18.2 * s, 0, 1.55 * s), Angle(90, 0, 0), Vector(0.045 * s, 0.045 * s, 0.065 * s), 0.36, 0.38, 0.42)
        -- Sliding tactical ribbed pump forend
        DrawPiece(p.box, basePos, baseAng, Vector((9.5 - pumpSlide * 3.0) * s, 0, 0.4 * s), Angle(0, 0, 0), Vector(0.55 * s, 0.26 * s, 0.22 * s), 0.09, 0.10, 0.11)
        -- Pistol grip
        DrawPiece(p.box, basePos, baseAng, Vector(-3.4 * s, 0, -2.0 * s), Angle(24, 0, 0), Vector(0.22 * s, 0.20 * s, 0.52 * s), 0.10, 0.10, 0.12)
        -- Side shell saddle with 4 red breaching shells!
        DrawPiece(p.box, basePos, baseAng, Vector(2.4 * s, -1.55 * s, 0.9 * s), Angle(0, 0, 0), Vector(0.52 * s, 0.05 * s, 0.18 * s), 0.08, 0.08, 0.09)
        for i = 0, 3 do
            DrawPiece(p.tube, basePos, baseAng, Vector((0.4 + i * 1.35) * s, -1.85 * s, 1.0 * s), Angle(0, 0, 0), Vector(0.018 * s, 0.018 * s, 0.052 * s), 0.78, 0.14, 0.14)
        end
        -- Top picatinny rail & iron sight
        DrawPiece(p.box, basePos, baseAng, Vector(2.5 * s, 0, 2.45 * s), Angle(0, 0, 0), Vector(0.75 * s, 0.12 * s, 0.06 * s), 0.18, 0.19, 0.22)
        DrawPiece(p.box, basePos, baseAng, Vector(16.6 * s, 0, 2.55 * s), Angle(0, 0, 0), Vector(0.08 * s, 0.08 * s, 0.12 * s), 0.95, 0.35, 0.15)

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

        local lastShot = (self.GetLastShotTime and self:GetLastShotTime()) or 0
        local dt = CurTime() - lastShot
        local pump = 0
        if dt > 0.22 and dt < 0.54 then
            pump = math.sin(((dt - 0.22) / 0.32) * math.pi)
        end

        DrawBreacherModel(pos + ang:Forward() * -1.0 + ang:Up() * -0.5, ang, pump, 0.88)
    end

    function SWEP:DrawWorldModel()
        local owner = self:GetOwner()
        if not IsValid(owner) then
            self:DrawModel()
            return
        end
        local bone = owner:LookupBone("ValveBiped.Bip01_R_Hand")
        if not bone then
            self:DrawModel()
            return
        end
        local bm = owner:GetBoneMatrix(bone)
        if not bm then
            self:DrawModel()
            return
        end
        local pos, ang = bm:GetTranslation(), bm:GetAngles()
        ang:RotateAroundAxis(ang:Right(), 10)
        ang:RotateAroundAxis(ang:Up(), 2)
        ang:RotateAroundAxis(ang:Forward(), 180)
        DrawBreacherModel(pos + ang:Forward() * 4.5 + ang:Up() * 1.2 + ang:Right() * -1.0, ang, 0, 0.92)
    end
end
