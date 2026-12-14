--[[===========================================================================
    MCPD Less-Lethal 12-Gauge Beanbag Shotgun (`weapon_mcpd_beanbag`)
    ---------------------------------------------------------------------------
    Part of "TbMg's Country Collection".
    Custom sculpted 3D Remington-870 Police Less-Lethal Shotgun rendered via
    procedural IMesh directly onto `models/weapons/c_shotgun.mdl` bones with
    zero c_hands tinting:
      • High-Visibility SAFETY-ORANGE ribbed sliding pump forend (`ValveBiped.Pump`)
      • High-Visibility SAFETY-ORANGE shoulder buttstock with matte-black
        rubber recoil buttpad
      • Matte Tactical Black steel receiver, 18.5" smoothbore barrel, full-length
        under-barrel 6-round mag tube, barrel clamp, ghost-ring sights, & left
        side-saddle carrying 4 safety-orange & brass 12ga beanbag shells
      • Animated orange-and-brass 12ga beanbag shell on `ValveBiped.square`
        during shell-by-shell thumb-reloading
      • Fires visible high-velocity drag-stabilized Kevlar beanbag socks causing
        heavy kinetic knockback, stagger, daze, and surrender compliance without
        killing healthy suspects
      • Full NPC compatibility so MCPD Officers visibly hold, aim, and fire the
        Beanbag Shotgun during non-lethal arrest standoffs!
===========================================================================--]]

AddCSLuaFile()

game.AddAmmoType({
    name   = "MCPD_BeanbagShell",
    dmgtype = DMG_CLUB,
    tracer = TRACER_NONE,
    plydmg = 10,
    npcdmg = 10,
    force  = 1800,
    maxcarry = 48,
})

SWEP.PrintName          = "Beanbag Shotgun"
SWEP.Author             = "TbMg's Country Collection"
SWEP.Instructions       = "LMB: Fire Less-Lethal 12ga Beanbag Round (Heavy Knockback & Stagger)  |  R: Reload Shells  |  RMB: Shove / Ready"
SWEP.Category           = "TbMg's Country Collection"
SWEP.Spawnable          = true
SWEP.AdminOnly          = false

SWEP.Slot               = 3
SWEP.SlotPos            = 4
SWEP.DrawAmmo           = true
SWEP.DrawCrosshair      = true
SWEP.DrawWeaponInfoBox  = false
SWEP.BounceWeaponIcon   = false
SWEP.AutoSwitchTo       = false
SWEP.AutoSwitchFrom     = false
SWEP.Weight             = 6

SWEP.ViewModel          = "models/weapons/c_shotgun.mdl"
SWEP.WorldModel         = "models/weapons/w_shotgun.mdl"
SWEP.UseHands           = true
SWEP.ViewModelFOV       = 60
SWEP.ViewModelFlip      = false
SWEP.HoldType           = "shotgun"

SWEP.Primary.ClipSize       = 6
SWEP.Primary.DefaultClip    = 18
SWEP.Primary.Automatic      = false
SWEP.Primary.Ammo           = "MCPD_BeanbagShell"

SWEP.Secondary.ClipSize     = -1
SWEP.Secondary.DefaultClip  = -1
SWEP.Secondary.Automatic    = false
SWEP.Secondary.Ammo         = "none"

local BEANBAG_MAX_RANGE     = 1350
local BEANBAG_STAGGER_PLY   = 2.8
local BEANBAG_STAGGER_NPC   = 3.6
local BEANBAG_FIRE_DELAY    = 0.96
local BEANBAG_RELOAD_STEP   = 0.44

MCPD_BEANBAG = MCPD_BEANBAG or {}

function SWEP:SetupDataTables()
    self:NetworkVar("Bool",  0, "Reloading")
    self:NetworkVar("Float", 0, "NextShellTime")
    self:NetworkVar("Float", 1, "LastShotTime")
    self:NetworkVar("Float", 2, "PumpFinishTime")
end

-- ============================================================================
-- FULL GMOD NPC COMPATIBILITY (SO MCPD OFFICERS CAN HOLD & FIRE CLEANLY!)
-- ============================================================================

-- Register with Garry's Mod's NPCUsableWeapons list (adds the Spawnmenu monkey badge & NPC Weapon Override entry!)
local function RegisterMCPDBeanbagForNPCs()
    for _, v in pairs(list.Get("NPCUsableWeapons")) do
        if v.class == "weapon_mcpd_beanbag" then return end
    end
    list.Add("NPCUsableWeapons", {
        class    = "weapon_mcpd_beanbag",
        title    = "MCPD Beanbag Shotgun",
        category = "TbMg's Country Collection",
    })
end
RegisterMCPDBeanbagForNPCs()

function SWEP:CanBePickedUpByNPCs()
    return true
end

function SWEP:GetCapabilities()
    return bit.bor(CAP_WEAPON_RANGE_ATTACK1, CAP_INNATE_RANGE_ATTACK1)
end

function SWEP:GetNPCBurstSettings()
    return 1, 1, 1.35
end

function SWEP:GetNPCRestTimes()
    return 1.15, 1.85
end

function SWEP:GetNPCBulletSpread(proficiency)
    return 2.2
end

function SWEP:ApplyOwnerHoldType()
    local owner = self:GetOwner()
    -- HL2 npc_metropolice (models/police.mdl) natively supports two-handed "smg" long-gun aiming without T-posing!
    if IsValid(owner) and owner:IsNPC() and owner:GetClass() == "npc_metropolice" then
        self:SetHoldType("smg")
    else
        self:SetHoldType("shotgun")
    end
end

function SWEP:Initialize()
    self:ApplyOwnerHoldType()
    self:SetReloading(false)
    self:SetNextShellTime(0)
    self:SetLastShotTime(0)
    self:SetPumpFinishTime(0)
end

function SWEP:Equip()
    self:ApplyOwnerHoldType()
end

function SWEP:OwnerChanged()
    self:ApplyOwnerHoldType()
end

function SWEP:Deploy()
    self:ApplyOwnerHoldType()
    self:SetReloading(false)
    self:SetNextShellTime(0)
    local owner = self:GetOwner()
    if IsValid(owner) and owner:IsPlayer() then
        self:SendWeaponAnim(ACT_VM_DRAW)
        self:SetNextPrimaryFire(CurTime() + 0.55)
    end
    return true
end

function SWEP:Holster()
    self:SetReloading(false)
    return true
end

-- ============================================================================
-- SERVER: LESS-LETHAL BEANBAG BALLISTICS, KNOCKBACK & STAGGER ENGINE
-- ============================================================================

if SERVER then
    util.AddNetworkString("MCPD_Beanbag_ShotFX")

    local ACTIVE_DAZED = {} -- [ent] = { endTime, savedWalk, savedRun, savedJump, nextSched }

    local PAIN_M = {
        "vo/npc/male01/pain01.wav",
        "vo/npc/male01/pain04.wav",
        "vo/npc/male01/pain06.wav",
        "vo/npc/male01/ow01.wav",
        "vo/npc/male01/ow02.wav",
    }
    local PAIN_F = {
        "vo/npc/female01/pain01.wav",
        "vo/npc/female01/pain04.wav",
        "vo/npc/female01/pain06.wav",
        "vo/npc/female01/ow01.wav",
    }
    local PAIN_COP = {
        "npc/metropolice/pain1.wav",
        "npc/metropolice/pain2.wav",
        "npc/metropolice/pain3.wav",
    }

    local function EmitBeanbagGroan(ent)
        if not IsValid(ent) then return end
        local cls = string.lower(ent:GetClass() or "")
        local mdl = string.lower(ent:GetModel() or "")
        if cls == "npc_metropolice" or cls == "npc_combine_s" then
            ent:EmitSound(PAIN_COP[math.random(#PAIN_COP)], 78, math.random(92, 104), 0.9, CHAN_VOICE)
        elseif string.find(mdl, "female", 1, true) or string.find(mdl, "alyx", 1, true) then
            ent:EmitSound(PAIN_F[math.random(#PAIN_F)], 78, math.random(94, 106), 0.9, CHAN_VOICE)
        elseif ent:IsPlayer() or cls == "npc_citizen" or string.find(mdl, "male", 1, true) then
            ent:EmitSound(PAIN_M[math.random(#PAIN_M)], 78, math.random(92, 104), 0.9, CHAN_VOICE)
        end
    end

    local function EndEntityDaze(ent)
        local st = ACTIVE_DAZED[ent]
        if not st then return end
        ACTIVE_DAZED[ent] = nil
        if not IsValid(ent) then return end

        ent:SetNWFloat("MCPD_BeanbagDazeUntil", 0)
        if ent:IsPlayer() then
            -- Only restore speeds if player is not currently tased!
            if not (MCPD_TASER and MCPD_TASER.IsEntityTased and MCPD_TASER.IsEntityTased(ent)) then
                if st.savedWalk then ent:SetWalkSpeed(st.savedWalk) end
                if st.savedRun  then ent:SetRunSpeed(st.savedRun) end
                if st.savedJump then ent:SetJumpPower(st.savedJump) end
            end
        elseif ent:IsNPC() then
            ent.MCPD_BeanbagDazedUntil = nil
            if ent:Health() > 0 then
                ent:ClearSchedule()
            end
        end
    end

    function MCPD_BEANBAG.EndEntityDaze(ent)
        EndEntityDaze(ent)
    end

    function MCPD_BEANBAG.IsEntityDazed(ent)
        local st = ACTIVE_DAZED[ent]
        return st ~= nil and CurTime() < st.endTime
    end

    local function ApplyBeanbagImpact(target, attacker, wep, hitPos, shotDir, dist)
        if not IsValid(target) then return end
        local now = CurTime()

        -- Heavy rubberized Kevlar cloth thud impact sound
        target:EmitSound("physics/body/body_medium_impact_hard" .. math.random(1, 6) .. ".wav", 84, math.random(84, 98), 0.95, CHAN_AUTO)
        target:EmitSound("physics/flesh/flesh_impact_bullet" .. math.random(1, 5) .. ".wav", 78, math.random(78, 92), 0.72, CHAN_AUTO)

        -- Distance falloff for blunt energy (12 dmg close -> 6 dmg far; NEVER kills healthy targets in MCPD non-lethal mode!)
        local falloff = math.Clamp(1 - (dist / BEANBAG_MAX_RANGE) * 0.55, 0.45, 1.0)
        local rawDmg  = math.Round(12 * falloff)
        local isNonLethalCop = IsValid(attacker) and attacker:IsNPC() and attacker.IsMCPDUnit

        if target:IsPlayer() or target:IsNPC() then
            local curHP = target:Health()
            local safeDmg = rawDmg
            if isNonLethalCop then
                -- Clamp non-lethal MCPD beanbag rounds so suspects get knocked down & subdued instead of killed!
                safeDmg = math.max(0, math.min(rawDmg, curHP - 15))
            elseif curHP > 10 then
                safeDmg = math.min(rawDmg, math.max(1, curHP - 8))
            end

            if safeDmg > 0 then
                local dmg = DamageInfo()
                dmg:SetAttacker(IsValid(attacker) and attacker or wep)
                dmg:SetInflictor(IsValid(wep) and wep or attacker)
                dmg:SetDamage(safeDmg)
                dmg:SetDamageType(DMG_CLUB)
                dmg:SetDamageForce(shotDir * (1450 * falloff))
                dmg:SetDamagePosition(hitPos)
                target:TakeDamageInfo(dmg)
            end

            EmitBeanbagGroan(target)

            -- Massive less-lethal kinetic knockback shove!
            local shoveDir = Vector(shotDir.x, shotDir.y, 0)
            if shoveDir:LengthSqr() > 0.001 then shoveDir:Normalize() else shoveDir = Vector(1, 0, 0) end

            if target:IsPlayer() and target:Alive() then
                target:SetVelocity(shoveDir * (340 * falloff) + Vector(0, 0, 145))
                target:ViewPunch(Angle(math.Rand(-11, -7), math.Rand(-6, 6), math.Rand(-9, 9)))

                local dur = BEANBAG_STAGGER_PLY
                local st = ACTIVE_DAZED[target]
                if not st then
                    st = {
                        endTime   = now + dur,
                        savedWalk = target:GetWalkSpeed(),
                        savedRun  = target:GetRunSpeed(),
                        savedJump = target:GetJumpPower(),
                    }
                    ACTIVE_DAZED[target] = st
                    if not (MCPD_TASER and MCPD_TASER.IsEntityTased and MCPD_TASER.IsEntityTased(target)) then
                        target:SetWalkSpeed(math.min(st.savedWalk, 65))
                        target:SetRunSpeed(math.min(st.savedRun, 75))
                        target:SetJumpPower(0)
                    end
                else
                    st.endTime = math.max(st.endTime, now + dur)
                end
                target:SetNWFloat("MCPD_BeanbagDazeUntil", st.endTime)

                -- Notify non-lethal arrest system cleanly if fired by an MCPD officer!
                hook.Run("MCPD_OnBeanbagHit", target, attacker, wep, hitPos)
            elseif target:IsNPC() and target:Health() > 0 then
                target:SetVelocity(shoveDir * (390 * falloff) + Vector(0, 0, 130))
                target:StopMoving()
                target:ClearSchedule()
                target:SetSchedule(SCHED_FLINCH_PHYSICS)

                local dur = BEANBAG_STAGGER_NPC
                local st = ACTIVE_DAZED[target]
                if not st then
                    st = { endTime = now + dur, nextSched = now + 0.45 }
                    ACTIVE_DAZED[target] = st
                else
                    st.endTime = math.max(st.endTime, now + dur)
                end
                target.MCPD_BeanbagDazedUntil = st.endTime
                target:SetNWFloat("MCPD_BeanbagDazeUntil", st.endTime)

                hook.Run("MCPD_OnBeanbagHit", target, attacker, wep, hitPos)
            end
        else
            -- Physics prop / door / destructible object: punchy kinetic impulse!
            local phys = target:GetPhysicsObject()
            if IsValid(phys) then
                phys:ApplyForceOffset(shotDir * (12000 * falloff), hitPos)
            end
            local dmg = DamageInfo()
            dmg:SetAttacker(IsValid(attacker) and attacker or wep)
            dmg:SetInflictor(IsValid(wep) and wep or attacker)
            dmg:SetDamage(rawDmg)
            dmg:SetDamageType(DMG_CLUB)
            dmg:SetDamagePosition(hitPos)
            target:TakeDamageInfo(dmg)
        end
    end

    hook.Add("Think", "MCPD_Beanbag_DazeDriver", function()
        local now = CurTime()
        for ent, st in pairs(ACTIVE_DAZED) do
            if not IsValid(ent) then
                ACTIVE_DAZED[ent] = nil
            elseif (ent:IsPlayer() and not ent:Alive()) or (ent:IsNPC() and ent:Health() <= 0) or now >= st.endTime then
                EndEntityDaze(ent)
            elseif ent:IsNPC() then
                ent:StopMoving()
                if now >= (st.nextSched or 0) then
                    st.nextSched = now + 0.45
                    ent:ClearSchedule()
                    ent:SetSchedule(SCHED_COWER)
                end
            end
        end
    end)

    hook.Add("PlayerDeath", "MCPD_Beanbag_CleanDeadPly", function(ply)
        EndEntityDaze(ply)
    end)

    hook.Add("PlayerDisconnected", "MCPD_Beanbag_CleanDiscPly", function(ply)
        ACTIVE_DAZED[ply] = nil
    end)

    function SWEP:FireBeanbagRound(aimDirOverride, targetHint)
        local owner = self:GetOwner()
        if not IsValid(owner) then return false end
        local now = CurTime()

        if self:Clip1() <= 0 then
            if owner:IsNPC() then
                -- NPCs smoothly reload their 6-shell less-lethal tube automatically
                self:SetClip1(self.Primary.ClipSize)
                self:EmitSound("weapons/shotgun/shotgun_reload1.wav", 72, 102, 0.8, CHAN_WEAPON)
                self:SetNextPrimaryFire(now + 1.15)
                return false
            end
            self:EmitSound("weapons/shotgun/shotgun_empty.wav", 74, 100, 0.88, CHAN_WEAPON)
            self:SetNextPrimaryFire(now + 0.30)
            self:StartShellReload()
            return false
        end

        self:SetReloading(false)
        self:TakePrimaryAmmo(1)
        self:SetLastShotTime(now)
        self:SetPumpFinishTime(now + 0.88)
        self:SetNextPrimaryFire(now + BEANBAG_FIRE_DELAY)

        local isPly = owner:IsPlayer()
        if isPly then
            self:SendWeaponAnim(ACT_VM_PRIMARYATTACK)
            owner:MuzzleFlash()
            owner:SetAnimation(PLAYER_ATTACK1)
            owner:ViewPunch(Angle(math.Rand(-4.2, -3.1), math.Rand(-0.9, 0.9), math.Rand(-1.2, 1.2)))
            -- Authentic pump rack right after firing!
            timer.Simple(0.32, function()
                if not IsValid(self) or not IsValid(owner) or owner:GetActiveWeapon() ~= self then return end
                if self:GetReloading() then return end
                self:SendWeaponAnim(ACT_SHOTGUN_PUMP)
                self:EmitSound("weapons/shotgun/shotgun_cock.wav", 74, math.random(98, 105), 0.85, CHAN_AUTO)
            end)
        else
            owner:MuzzleFlash()
            timer.Simple(0.35, function()
                if IsValid(self) then
                    self:EmitSound("weapons/shotgun/shotgun_cock.wav", 74, math.random(98, 105), 0.78, CHAN_AUTO)
                end
            end)
        end

        -- Punchy low-velocity 12-gauge less-lethal thump!
        self:EmitSound("weapons/shotgun/shotgun_fire6.wav", 86, math.random(84, 92), 0.92, CHAN_WEAPON)

        local shootPos = owner:GetShootPos()
        local shotDir  = aimDirOverride
        if not shotDir or shotDir:LengthSqr() < 0.01 then
            if not isPly and IsValid(targetHint) then
                local aimPos = targetHint:WorldSpaceCenter()
                shotDir = (aimPos - shootPos):GetNormalized()
            elseif not isPly and IsValid(owner:GetEnemy()) then
                local aimPos = owner:GetEnemy():WorldSpaceCenter()
                shotDir = (aimPos - shootPos):GetNormalized()
            else
                shotDir = owner:GetAimVector()
            end
        else
            shotDir = shotDir:GetNormalized()
        end

        -- Subtle realistic drag-stabilized sock spread
        local spread = isPly and 0.016 or 0.032
        shotDir = (shotDir + Vector(math.Rand(-spread, spread), math.Rand(-spread, spread), math.Rand(-spread, spread))):GetNormalized()

        if isPly then owner:LagCompensation(true) end
        local tr = util.TraceHull({
            start  = shootPos,
            endpos = shootPos + shotDir * BEANBAG_MAX_RANGE,
            mins   = Vector(-2.5, -2.5, -2.5),
            maxs   = Vector( 2.5,  2.5,  2.5),
            filter = { owner, self },
            mask   = MASK_SHOT,
        })
        if isPly then owner:LagCompensation(false) end

        local hitPos = tr.HitPos
        local dist   = shootPos:Distance(hitPos)

        -- Broadcast visible flying white/orange Kevlar beanbag round + puff FX to all clients!
        net.Start("MCPD_Beanbag_ShotFX")
        net.WriteEntity(self)
        net.WriteVector(shootPos + shotDir * 24)
        net.WriteVector(hitPos)
        net.WriteVector(tr.HitNormal or -shotDir)
        net.WriteBool(tr.Hit)
        net.Broadcast()

        if tr.Hit and IsValid(tr.Entity) and not tr.Entity:IsWorld() then
            -- Slight travel delay matching visible flying beanbag projectile (~0.02..0.14s)
            local travelTime = math.Clamp(dist / 2600, 0.015, 0.14)
            local hitEnt = tr.Entity
            timer.Simple(travelTime, function()
                if IsValid(hitEnt) then
                    ApplyBeanbagImpact(hitEnt, owner, self, hitPos, shotDir, dist)
                end
            end)
        elseif tr.Hit then
            local travelTime = math.Clamp(dist / 2600, 0.015, 0.14)
            timer.Simple(travelTime, function()
                sound.Play("physics/body/body_medium_impact_soft" .. math.random(1, 7) .. ".wav", hitPos, 74, math.random(85, 100), 0.72)
            end)
        end

        return true
    end

    function SWEP:NPCShoot_Primary(shootPos, shootDir)
        if CurTime() < self:GetNextPrimaryFire() then return end
        self:FireBeanbagRound(shootDir)
    end
end

function SWEP:PrimaryAttack()
    if CurTime() < self:GetNextPrimaryFire() then return end

    -- Interrupt shell-by-shell reload instantly if player pulls trigger with shells in tube!
    if self:GetReloading() and self:Clip1() > 0 then
        self:SetReloading(false)
    end

    if SERVER then
        self:FireBeanbagRound()
    else
        if self:Clip1() > 0 then
            self:SetNextPrimaryFire(CurTime() + BEANBAG_FIRE_DELAY)
        end
    end
end

function SWEP:SecondaryAttack()
    -- Tactical muzzle-shove / warning bump for close-quarters spacing!
    local owner = self:GetOwner()
    if not IsValid(owner) or not owner:IsPlayer() then return end
    local now = CurTime()
    if now < self:GetNextSecondaryFire() then return end
    self:SetNextSecondaryFire(now + 0.85)
    self:SetReloading(false)

    self:EmitSound("weapons/iceaxe/iceaxe_swing1.wav", 74, 118, 0.75, CHAN_WEAPON)
    owner:ViewPunch(Angle(-2.2, 1.4, -1.8))

    if SERVER then
        local tr = util.TraceHull({
            start  = owner:GetShootPos(),
            endpos = owner:GetShootPos() + owner:GetAimVector() * 76,
            mins   = Vector(-8, -8, -8),
            maxs   = Vector( 8,  8,  8),
            filter = { owner, self },
            mask   = MASK_SHOT,
        })
        if tr.Hit and IsValid(tr.Entity) and not tr.Entity:IsWorld() then
            local ent = tr.Entity
            ent:EmitSound("physics/body/body_medium_impact_hard" .. math.random(1, 5) .. ".wav", 78, 96, 0.85, CHAN_AUTO)
            local dir = owner:GetAimVector()
            dir.z = 0
            if dir:LengthSqr() > 0.001 then dir:Normalize() end
            if ent:IsPlayer() or ent:IsNPC() then
                ent:SetVelocity(dir * 260 + Vector(0, 0, 110))
                if ent:IsNPC() then
                    ent:SetSchedule(SCHED_FLINCH_PHYSICS)
                end
            else
                local phys = ent:GetPhysicsObject()
                if IsValid(phys) then phys:ApplyForceOffset(dir * 6500, tr.HitPos) end
            end
        end
    end
end

function SWEP:StartShellReload()
    local owner = self:GetOwner()
    if not IsValid(owner) or not owner:IsPlayer() then return end
    if self:GetReloading() then return end
    if self:Clip1() >= self.Primary.ClipSize then return end
    if owner:GetAmmoCount(self.Primary.Ammo) <= 0 then return end

    local now = CurTime()
    self:SetReloading(true)
    self:SendWeaponAnim(ACT_SHOTGUN_RELOAD_START)
    self:SetNextShellTime(now + 0.36)
    self:SetNextPrimaryFire(now + 0.40)
end

function SWEP:Reload()
    if SERVER then
        self:StartShellReload()
    end
end

function SWEP:Think()
    if not SERVER then return end
    local owner = self:GetOwner()
    if not IsValid(owner) or not owner:IsPlayer() then return end

    if self:GetReloading() then
        local now = CurTime()
        if now >= self:GetNextShellTime() then
            if self:Clip1() >= self.Primary.ClipSize or owner:GetAmmoCount(self.Primary.Ammo) <= 0 then
                self:SetReloading(false)
                self:SendWeaponAnim(ACT_SHOTGUN_RELOAD_FINISH)
                self:EmitSound("weapons/shotgun/shotgun_cock.wav", 72, 102, 0.78, CHAN_AUTO)
                self:SetNextPrimaryFire(now + 0.45)
            else
                self:SendWeaponAnim(ACT_VM_RELOAD)
                self:EmitSound("weapons/shotgun/shotgun_reload" .. math.random(1, 3) .. ".wav", 72, math.random(97, 105), 0.85, CHAN_AUTO)
                self:SetClip1(self:Clip1() + 1)
                owner:RemoveAmmo(1, self.Primary.Ammo)
                self:SetNextShellTime(now + BEANBAG_RELOAD_STEP)
            end
        end
    end
end

-- ============================================================================
-- CLIENT: CUSTOM 3D SAFETY-ORANGE & MATTE-BLACK BEANBAG SHOTGUN IMESH
-- ============================================================================

if CLIENT then
    surface.CreateFont("MCPD_Beanbag_HUDFont", {
        font      = "Trebuchet MS",
        size      = 15,
        weight    = 800,
        antialias = true,
    })

    -- Invisible override material for hiding stock HL2 c_shotgun.mdl while leaving c_hands 100% untinted!
    local InvisMat = CreateMaterial("mcpd_beanbag_invis_override_v2", "UnlitGeneric", {
        ["$basetexture"] = "color/white",
        ["$alpha"]       = "0",
        ["$translucent"] = "1",
    })
    -- CRITICAL: Opaque UnlitGeneric with NO $vertexalpha so Source Engine keeps full hardware Z-buffer
    -- depth writing (ZWrite=ON) and $nocull=1 prevents any hollow backface-culled walls!
    local GunMat = CreateMaterial("mcpd_beanbag_sculpt_opaque_v2", "UnlitGeneric", {
        ["$basetexture"] = "color/white",
        ["$vertexcolor"] = "1",
        ["$nocull"]      = "1",
    })
    local SmokeMat = Material("particle/smokesprites_0001")

    -- Exact right-handed (det = +1) transform from c_shotgun ValveBiped.Gun -> Beanbag-local:
    --   ValveBiped.Gun: +Z = Forward out muzzle, +X = Left, +Y = Up
    --   Beanbag-local:  +X = Forward out muzzle, +Y = Left, +Z = Up
    local VM_GUN_TO_BEANBAG = Matrix({
        { 0, 1, 0, 0 },
        { 0, 0, 1, 0 },
        { 1, 0, 0, 0 },
        { 0, 0, 0, 1 },
    })

    -- Exact right-hand attachment transform for third-person players & MCPD Officers!
    local WM_HAND_OFFSET = Matrix()
    WM_HAND_OFFSET:Translate(Vector(12.2, -1.35, -3.15))
    WM_HAND_OFFSET:Rotate(Angle(-11, 2, 180))
    WM_HAND_OFFSET:Scale(Vector(0.92, 0.92, 0.92))

    local WM_DROP_OFFSET = Matrix()
    WM_DROP_OFFSET:Translate(Vector(0, 0, 2.2))
    WM_DROP_OFFSET:Scale(Vector(0.92, 0.92, 0.92))

    local PUMP_REST_GUN_Z = -2.14 -- Verified from c_shotgun.mdl binary ValveBiped.Pump rest position

    -- Live flying beanbag projectiles & ejected spent orange shells
    local FLYING_BEANBAGS = {}
    local EJECTED_SHELLS  = {}

    net.Receive("MCPD_Beanbag_ShotFX", function()
        local wep    = net.ReadEntity()
        local startP = net.ReadVector()
        local endP   = net.ReadVector()
        local hitN   = net.ReadVector()
        local didHit = net.ReadBool()

        local now  = CurTime()
        local dist = startP:Distance(endP)
        local dur  = math.Clamp(dist / 2600, 0.03, 0.22)
        FLYING_BEANBAGS[#FLYING_BEANBAGS + 1] = {
            startPos = startP,
            endPos   = endP,
            hitNorm  = hitN,
            didHit   = didHit,
            born     = now,
            dur      = dur,
            dir      = (endP - startP):GetNormalized(),
        }

        -- Schedule a spent bright safety-orange 12ga beanbag hull to pop out the ejection port on pump!
        if IsValid(wep) then
            timer.Simple(0.36, function()
                if not IsValid(wep) then return end
                local owner = wep:GetOwner()
                if not IsValid(owner) then return end
                local ejPos = wep._LastEjectPos or (owner:GetShootPos() + owner:EyeAngles():Right() * 6 + owner:GetAimVector() * 14 - Vector(0, 0, 4))
                local rDir  = owner:EyeAngles():Right()
                EJECTED_SHELLS[#EJECTED_SHELLS + 1] = {
                    pos  = ejPos,
                    vel  = rDir * math.Rand(75, 115) + Vector(0, 0, math.Rand(65, 105)) + owner:GetVelocity() * 0.4,
                    ang  = Angle(math.random(0, 360), math.random(0, 360), math.random(0, 360)),
                    spin = Angle(math.Rand(-540, 540), math.Rand(-480, 480), math.Rand(-420, 420)),
                    born = CurTime(),
                    life = 1.65,
                }
            end)
        end
    end)

    -- ------------------------------------------------------------------------
    -- PROCEDURAL 3D BEANBAG SHOTGUN IMESH BUILDER
    --   • High-Visibility SAFETY-ORANGE Pump Forend Handle (sliding on ValveBiped.Pump!)
    --   • High-Visibility SAFETY-ORANGE Shoulder Buttstock + matte-black rubber buttpad!
    --   • Matte Tactical Black receiver, barrel, mag tube, clamp, trigger guard, sights!
    -- ------------------------------------------------------------------------
    local BEANBAG_MESHES = nil

    local function BuildBeanbagMeshes()
        local PAL = {
            orange       = { 246, 104,  16 }, -- Iconic Law-Enforcement Less-Lethal Safety Orange!
            orangeGroove = { 208,  76,   8 }, -- Slightly deeper ribbed grooves on orange pump forend
            orangeBright = { 255, 128,  34 }, -- Subtle specular ridge highlights on orange polymer
            blackMatte   = {  28,  31,  36 }, -- Matte parkerized black steel receiver & chassis
            blackSteel   = {  40,  44,  50 }, -- Matte blued-black barrel & 6-round magazine tube
            blackDark    = {  18,  20,  24 }, -- Deep matte black rubber recoil buttpad, loading port, trigger guard
            boreBlack    = {   6,   7,   9 }, -- Deep 12-gauge hollow barrel bore
            boltSilver   = { 154, 162, 174 }, -- Brushed stainless reciprocating shotgun bolt & carrier
            steelPin     = { 102, 108, 118 }, -- Receiver cross-pins, sling swivel studs, action bars
            brassRim     = { 214, 174,  68 }, -- 12-gauge brass shotgun shell rim
            tritiumGreen = {  72, 255, 126 }, -- Glowing green ghost-ring night sights
            fiberOrange  = { 255, 138,  28 }, -- Glowing bright front fiber-optic sight bead
            safetyRed    = { 230,  42,  42 }, -- Trigger-guard crossbolt fire indicator ring
            sockWhite    = { 236, 232, 220 }, -- Flying Kevlar beanbag pouch cloth
        }

        local KEY_DIR  = Vector(0.32, 0.56, 0.76):GetNormalized()
        local FILL_DIR = Vector(-0.52, -0.46, 0.42):GetNormalized()
        local VIEW_DIR = Vector(-0.66, 0.42, 0.40):GetNormalized()
        local HALF_KEY = (KEY_DIR + VIEW_DIR):GetNormalized()

        local function ShadeVert(col, norm, specBoost, emissive)
            if emissive then return col[1], col[2], col[3], 255 end
            local n = norm:GetNormalized()
            local d1 = math.Clamp(n:Dot(KEY_DIR) * 0.5 + 0.5, 0, 1)
            local d2 = math.max(0, n:Dot(FILL_DIR)) * 0.28
            local upLift = math.max(0, n.z) * 0.14
            local botBounce = math.max(0, -n.z) * 0.11
            local spec = 0
            if specBoost and specBoost > 0 then
                spec = math.pow(math.max(0, n:Dot(HALF_KEY)), 18) * specBoost
            end
            local mul = 0.44 + math.pow(d1, 1.12) * 0.58 + d2 + upLift + botBounce
            return math.Clamp(math.floor(col[1] * mul + spec * 205), 0, 255),
                   math.Clamp(math.floor(col[2] * mul + spec * 212), 0, 255),
                   math.Clamp(math.floor(col[3] * mul + spec * 222), 0, 255),
                   255
        end

        local function PushTri(tris, p1, n1, p2, n2, p3, n3, col, spec, emissive)
            local r1, g1, b1, a1 = ShadeVert(col, n1, spec, emissive)
            local r2, g2, b2, a2 = ShadeVert(col, n2, spec, emissive)
            local r3, g3, b3, a3 = ShadeVert(col, n3, spec, emissive)
            tris[#tris + 1] = {
                p1, n1, r1, g1, b1, a1,
                p2, n2, r2, g2, b2, a2,
                p3, n3, r3, g3, b3, a3,
            }
        end

        local function PushQuad(tris, p1, p2, p3, p4, n, col, spec, emissive)
            PushTri(tris, p1, n, p2, n, p3, n, col, spec, emissive)
            PushTri(tris, p1, n, p3, n, p4, n, col, spec, emissive)
        end

        local function Compile(tris)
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

        local function AddBox(tris, x0, x1, y0, y1, z0, z1, col, spec, emissive)
            local p000 = Vector(x0, y0, z0) local p100 = Vector(x1, y0, z0)
            local p110 = Vector(x1, y1, z0) local p010 = Vector(x0, y1, z0)
            local p001 = Vector(x0, y0, z1) local p101 = Vector(x1, y0, z1)
            local p111 = Vector(x1, y1, z1) local p011 = Vector(x0, y1, z1)
            PushQuad(tris, p001, p101, p111, p011, Vector( 0,  0,  1), col, spec, emissive)
            PushQuad(tris, p010, p110, p100, p000, Vector( 0,  0, -1), col, spec, emissive)
            PushQuad(tris, p100, p110, p111, p101, Vector( 1,  0,  0), col, spec, emissive)
            PushQuad(tris, p010, p000, p001, p011, Vector(-1,  0,  0), col, spec, emissive)
            PushQuad(tris, p010, p011, p111, p110, Vector( 0,  1,  0), col, spec, emissive)
            PushQuad(tris, p100, p101, p001, p000, Vector( 0, -1,  0), col, spec, emissive)
        end

        -- Lofted tapered 8-point chamfered prism between x0 and x1 (ideal for sloped orange shoulder stock & receiver!)
        local function AddLoftedOct(tris, x0, y0a, y0b, z0a, z0b, b0, x1, y1a, y1b, z1a, z1b, b1, col, spec)
            local function MakeRing(x, ya, yb, za, zb, bv)
                return {
                    Vector(x, ya + bv, za),
                    Vector(x, yb - bv, za),
                    Vector(x, yb,      za + bv),
                    Vector(x, yb,      zb - bv),
                    Vector(x, yb - bv, zb),
                    Vector(x, ya + bv, zb),
                    Vector(x, ya,      zb - bv),
                    Vector(x, ya,      za + bv),
                }
            end
            local r0 = MakeRing(x0, y0a, y0b, z0a, z0b, b0)
            local r1 = MakeRing(x1, y1a, y1b, z1a, z1b, b1)
            local n  = #r0
            for i = 1, n do
                local j = (i % n) + 1
                local e1 = r1[i] - r0[i]
                local e2 = r0[j] - r0[i]
                -- Outward normal: e2 x e1 points OUT of the 8-point ring (e1=+X, e2=CCW around +X -> e2 x e1 = outward!)
                local fn = e2:Cross(e1):GetNormalized()
                PushQuad(tris, r0[i], r0[j], r1[j], r1[i], fn, col, spec)
            end
            local c0 = Vector(x0, (y0a + y0b) * 0.5, (z0a + z0b) * 0.5)
            local c1 = Vector(x1, (y1a + y1b) * 0.5, (z1a + z1b) * 0.5)
            for i = 1, n do
                local j = (i % n) + 1
                PushTri(tris, c0, Vector(-1, 0, 0), r0[j], Vector(-1, 0, 0), r0[i], Vector(-1, 0, 0), col, spec)
                PushTri(tris, c1, Vector( 1, 0, 0), r1[i], Vector( 1, 0, 0), r1[j], Vector( 1, 0, 0), col, spec)
            end
        end

        local function AddCylX(tris, x0, x1, cy, cz, r0, r1, sides, cap0, cap1, col, spec, emissive)
            local dx = x1 - x0
            local dr = r0 - r1
            local sLen = math.sqrt(dx * dx + dr * dr)
            local nxS = (sLen > 1e-5) and (dr / sLen) or 0
            local nrS = (sLen > 1e-5) and (dx / sLen) or 1
            local c0, c1 = Vector(x0, cy, cz), Vector(x1, cy, cz)
            local n0, n1 = Vector(-1, 0, 0), Vector(1, 0, 0)
            for i = 0, sides - 1 do
                local a0 = (i / sides) * math.pi * 2
                local a1 = ((i + 1) / sides) * math.pi * 2
                local ca0, sa0 = math.cos(a0), math.sin(a0)
                local ca1, sa1 = math.cos(a1), math.sin(a1)
                local p00 = Vector(x0, cy + ca0 * r0, cz + sa0 * r0)
                local p01 = Vector(x0, cy + ca1 * r0, cz + sa1 * r0)
                local p10 = Vector(x1, cy + ca0 * r1, cz + sa0 * r1)
                local p11 = Vector(x1, cy + ca1 * r1, cz + sa1 * r1)
                local na = Vector(nxS, ca0 * nrS, sa0 * nrS):GetNormalized()
                local nb = Vector(nxS, ca1 * nrS, sa1 * nrS):GetNormalized()
                PushTri(tris, p00, na, p01, nb, p11, nb, col, spec, emissive)
                PushTri(tris, p00, na, p11, nb, p10, na, col, spec, emissive)
                if cap0 then PushTri(tris, c0, n0, p01, n0, p00, n0, col, spec, emissive) end
                if cap1 then PushTri(tris, c1, n1, p10, n1, p11, n1, col, spec, emissive) end
            end
        end

        local function AddCylZ(tris, cx, cy, z0, z1, r, sides, col, spec)
            local c0, c1 = Vector(cx, cy, z0), Vector(cx, cy, z1)
            local n0, n1 = Vector(0, 0, -1), Vector(0, 0, 1)
            for i = 0, sides - 1 do
                local a0 = (i / sides) * math.pi * 2
                local a1 = ((i + 1) / sides) * math.pi * 2
                local ca0, sa0 = math.cos(a0), math.sin(a0)
                local ca1, sa1 = math.cos(a1), math.sin(a1)
                local p00 = Vector(cx + ca0 * r, cy + sa0 * r, z0)
                local p01 = Vector(cx + ca1 * r, cy + sa1 * r, z0)
                local p10 = Vector(cx + ca0 * r, cy + sa0 * r, z1)
                local p11 = Vector(cx + ca1 * r, cy + sa1 * r, z1)
                local na = Vector(ca0, sa0, 0)
                local nb = Vector(ca1, sa1, 0)
                PushTri(tris, p00, na, p11, nb, p01, nb, col, spec)
                PushTri(tris, p00, na, p10, na, p11, nb, col, spec)
                PushTri(tris, c0, n0, p00, n0, p01, n0, col, spec)
                PushTri(tris, c1, n1, p11, n1, p10, n1, col, spec)
            end
        end

        local function AddCylY(tris, cx, y0, y1, cz, r, sides, col, spec)
            local c0, c1 = Vector(cx, y0, cz), Vector(cx, y1, cz)
            local n0, n1 = Vector(0, -1, 0), Vector(0, 1, 0)
            for i = 0, sides - 1 do
                local a0 = (i / sides) * math.pi * 2
                local a1 = ((i + 1) / sides) * math.pi * 2
                local ca0, sa0 = math.cos(a0), math.sin(a0)
                local ca1, sa1 = math.cos(a1), math.sin(a1)
                local p00 = Vector(cx + ca0 * r, y0, cz + sa0 * r)
                local p01 = Vector(cx + ca1 * r, y0, cz + sa1 * r)
                local p10 = Vector(cx + ca0 * r, y1, cz + sa0 * r)
                local p11 = Vector(cx + ca1 * r, y1, cz + sa1 * r)
                local na = Vector(ca0, 0, sa0)
                local nb = Vector(ca1, 0, sa1)
                PushTri(tris, p00, na, p11, nb, p01, nb, col, spec)
                PushTri(tris, p00, na, p10, na, p11, nb, col, spec)
                PushTri(tris, c0, n0, p00, n0, p01, n0, col, spec)
                PushTri(tris, c1, n1, p11, n1, p10, n1, col, spec)
            end
        end

        -- ====================================================================
        -- 1. MAIN CHASSIS: MATTE-BLACK RECEIVER/BARREL/TUBE + SAFETY-ORANGE SHOULDER STOCK!
        -- ====================================================================
        local bodyTris = {}

        -- 1A. SAFETY-ORANGE SHOULDER BUTTSTOCK (Exact user spec: orange shoulder part!)
        -- Ergonomic safety-orange grip wrist curving smoothly from receiver rear (-10.6 -> -14.6)
        AddLoftedOct(bodyTris, -14.60, -0.78, 0.78, -2.55, -0.35, 0.24, -10.55, -0.84, 0.84, -1.28, 1.38, 0.24, PAL.orange, 0.22)
        -- Main tapered safety-orange shoulder buttstock body (-22.65 -> -14.60)
        AddLoftedOct(bodyTris, -22.65, -0.86, 0.86, -4.95, -0.15, 0.28, -14.60, -0.78, 0.78, -2.55, -0.35, 0.24, PAL.orange, 0.24)
        -- Subtle raised comb ridge along upper stock spine for extra realism
        AddLoftedOct(bodyTris, -22.55, -0.58, 0.58, -0.55,  0.04, 0.16, -15.20, -0.52, 0.52, -0.68, -0.22, 0.14, PAL.orangeBright, 0.28)
        -- Grip checkering accent panels on sides of orange wrist
        AddBox(bodyTris, -13.90, -11.40,  0.76,  0.84, -1.85, -0.82, PAL.orangeGroove, 0.10)
        AddBox(bodyTris, -13.90, -11.40, -0.84, -0.76, -1.85, -0.82, PAL.orangeGroove, 0.10)
        -- Matte-Black Textured Rubber Recoil Buttpad at rear shoulder end (-23.65 -> -22.65)
        AddLoftedOct(bodyTris, -23.65, -0.85, 0.85, -4.92, -0.18, 0.26, -22.65, -0.87, 0.87, -4.96, -0.14, 0.26, PAL.blackDark, 0.08)
        for rz = -4.55, -0.65, 0.52 do
            AddBox(bodyTris, -23.72, -23.62, -0.68, 0.68, rz, rz + 0.18, PAL.blackMatte, 0.05)
        end
        -- Rear matte-black steel sling swivel stud beneath orange stock
        AddCylZ(bodyTris, -20.80, 0, -4.82, -4.25, 0.18, 8, PAL.steelPin, 0.36)

        -- 1B. MATTE TACTICAL BLACK REMINGTON-870 STEEL RECEIVER (-10.75 -> -1.10)
        -- Rear solid receiver block
        AddLoftedOct(bodyTris, -10.75, -0.92, 0.92, -1.32, 1.64, 0.22, -7.50, -0.92, 0.92, -1.32, 1.64, 0.22, PAL.blackMatte, 0.28)
        -- Mid receiver left wall (opposite right-side ejection port cutout!)
        AddLoftedOct(bodyTris, -7.50, -0.15, 0.92, -1.32, 1.64, 0.16, -3.35, -0.15, 0.92, -1.32, 1.64, 0.16, PAL.blackMatte, 0.28)
        -- Mid receiver top bridge & lower-right rail framing the ejection port
        AddBox(bodyTris, -7.50, -3.35, -0.92, 0.92,  1.32,  1.64, PAL.blackMatte, 0.28)
        AddBox(bodyTris, -7.50, -3.35, -0.92, 0.92, -1.32,  0.16, PAL.blackMatte, 0.26)
        -- Dark recessed chamber interior behind the reciprocating bolt
        AddBox(bodyTris, -7.42, -3.42, -0.78, -0.10, 0.18,  1.30, PAL.boreBlack,  0.02)
        -- Front solid receiver collar tapering smoothly into barrel & mag tube
        AddLoftedOct(bodyTris, -3.35, -0.92, 0.92, -1.32, 1.64, 0.22, -1.05, -0.84, 0.84, -1.24, 1.56, 0.24, PAL.blackMatte, 0.30)
        -- Bottom shell loading gate (recessed dark bay + satin silver lifter spoon!)
        AddBox(bodyTris, -7.40, -2.50, -0.58, 0.58, -1.36, -1.18, PAL.blackDark,  0.08)
        AddBox(bodyTris, -6.90, -2.90, -0.44, 0.44, -1.32, -1.24, PAL.boltSilver, 0.45)
        -- 2 machined receiver cross-pins
        AddCylY(bodyTris, -9.20, -0.95, 0.95, -0.62, 0.14, 10, PAL.steelPin, 0.42)
        AddCylY(bodyTris, -7.85, -0.95, 0.95, -0.78, 0.12, 10, PAL.steelPin, 0.42)

        -- 1C. MATTE-BLACK TRIGGER GUARD, CURVED TRIGGER & CROSSBOLT SAFETY
        AddBox(bodyTris, -10.55, -7.15, -0.42, 0.42, -1.48, -1.26, PAL.blackDark, 0.16)
        AddBox(bodyTris, -10.55, -10.10, -0.40, 0.40, -2.52, -1.35, PAL.blackDark, 0.16)
        AddBox(bodyTris, -10.35, -7.15, -0.40, 0.40, -2.58, -2.26, PAL.blackDark, 0.16)
        AddBox(bodyTris, -7.52, -7.12, -0.40, 0.40, -2.52, -1.32, PAL.blackDark, 0.16)
        -- Curved trigger blade + red crossbolt safety button
        AddBox(bodyTris, -9.38, -9.04, -0.14, 0.14, -2.18, -1.36, PAL.blackSteel, 0.32)
        AddCylY(bodyTris, -9.95, -0.48, 0.48, -1.78, 0.15, 10, PAL.steelPin, 0.40)
        AddCylY(bodyTris, -9.95,  0.46, 0.52, -1.78, 0.15, 10, PAL.safetyRed, 0.20)

        -- 1D. LEFT-SIDE RECEIVER SHELL SADDLE (4 VISIBLE ORANGE & BRASS 12GA BEANBAG SHELLS!)
        AddBox(bodyTris, -9.55, -3.55, 0.90, 1.12, -0.68, 0.92, PAL.blackDark, 0.18)
        for i = 0, 3 do
            local sx = -8.75 + i * 1.48
            -- Matte-black shell retention loop
            AddBox(bodyTris, sx - 0.52, sx + 0.52, 1.06, 1.50, -0.32, 0.56, PAL.blackMatte, 0.18)
            -- Bright Safety-Orange 12ga beanbag hull
            AddCylZ(bodyTris, sx, 1.32, -0.78, 0.92, 0.36, 10, PAL.orange, 0.24)
            -- High-brass rim sitting cleanly at the top!
            AddCylZ(bodyTris, sx, 1.32,  0.90, 1.34, 0.37, 10, PAL.brassRim, 0.55)
            AddCylZ(bodyTris, sx, 1.32,  1.32, 1.40, 0.41, 10, PAL.brassRim, 0.58)
        end

        -- 1E. MATTE-BLACK 18.5" SMOOTHBORE BARREL + UNDER-BARREL 6-ROUND MAG TUBE + CLAMP
        -- Heavy matte-black barrel (cy = 0.00, cz = +0.92, length -1.2 -> +22.90)
        AddCylX(bodyTris, -1.20,  3.60, 0.00, 0.92, 0.68, 0.60, 16, false, false, PAL.blackSteel, 0.36)
        AddCylX(bodyTris,  3.60, 22.90, 0.00, 0.92, 0.60, 0.58, 16, false, true,  PAL.blackSteel, 0.38)
        -- Recessed black 12-gauge hollow bore at muzzle!
        AddCylX(bodyTris, 22.84, 22.93, 0.00, 0.92, 0.44, 0.44, 14, false, true,  PAL.boreBlack,  0.00)
        -- Barrel lug ring tying barrel cleanly onto magazine tube
        AddBox(bodyTris, 12.60, 13.75, -0.58, 0.58, -0.82, 0.92, PAL.blackMatte, 0.30)

        -- Full-length matte-black under-barrel 6-round magazine tube (cy = 0.00, cz = -0.56)
        AddCylX(bodyTris, -1.20, 20.60, 0.00, -0.56, 0.52, 0.52, 14, false, false, PAL.blackMatte, 0.30)
        -- Knurled matte-black magazine extension cap at front
        AddCylX(bodyTris, 20.60, 21.85, 0.00, -0.56, 0.57, 0.55, 14, true,  true,  PAL.blackDark,  0.26)
        -- Tactical matte-black barrel-to-mag-tube clamp near muzzle (+17.50 -> +18.95)
        AddBox(bodyTris, 17.50, 18.95, -0.66, 0.66, -1.16, 1.54, PAL.blackDark, 0.28)
        AddCylY(bodyTris, 18.22, -0.72, 0.72, 0.18, 0.16, 8, PAL.steelPin, 0.45) -- Clamp cross-bolt
        AddCylZ(bodyTris, 18.22,  0.00, -1.52, -1.12, 0.16, 8, PAL.steelPin, 0.36) -- Front sling stud

        -- 1F. TOP TACTICAL PICATINNY RAIL & GHOST-RING NIGHT SIGHTS (ALL MATTE BLACK + GLOWING DOTS!)
        AddBox(bodyTris, -9.90, -2.10, -0.44, 0.44, 1.62, 1.82, PAL.blackDark, 0.24)
        for rx = -9.50, -2.50, 0.65 do
            AddBox(bodyTris, rx, rx + 0.26, -0.48, 0.48, 1.78, 1.86, PAL.blackMatte, 0.20)
        end
        -- Rear Ghost-Ring Sight Protective Wings & Aperture (-9.70 -> -8.70)
        AddBox(bodyTris, -9.70, -8.70,  0.28,  0.50, 1.80, 2.48, PAL.blackDark, 0.28)
        AddBox(bodyTris, -9.70, -8.70, -0.50, -0.28, 1.80, 2.48, PAL.blackDark, 0.28)
        AddBox(bodyTris, -9.60, -8.80, -0.34,  0.34, 2.34, 2.52, PAL.blackDark, 0.28)
        -- Glowing twin green tritium rear sight dots facing the shooter (-X face)
        AddBox(bodyTris, -9.74, -9.66,  0.32,  0.46, 2.12, 2.26, PAL.tritiumGreen, 0, true)
        AddBox(bodyTris, -9.74, -9.66, -0.46, -0.32, 2.12, 2.26, PAL.tritiumGreen, 0, true)

        -- Heavy Winged Front Sight Ramp (+20.90 -> +22.45) + Glowing Bright Fiber-Optic Blade!
        AddLoftedOct(bodyTris, 20.85, -0.34, 0.34, 1.46, 1.86, 0.08, 22.45, -0.30, 0.30, 1.46, 2.14, 0.08, PAL.blackDark, 0.28)
        AddBox(bodyTris, 21.65, 22.30,  0.24,  0.38, 1.86, 2.42, PAL.blackDark, 0.26)
        AddBox(bodyTris, 21.65, 22.30, -0.38, -0.24, 1.86, 2.42, PAL.blackDark, 0.26)
        AddBox(bodyTris, 21.72, 22.24, -0.10,  0.10, 1.88, 2.38, PAL.blackSteel, 0.30)
        AddBox(bodyTris, 21.66, 22.28, -0.09,  0.09, 2.22, 2.40, PAL.fiberOrange, 0, true)

        -- ====================================================================
        -- 2. SLIDING SAFETY-ORANGE RIBBED PUMP FOREND HANDLE + ACTION BARS + BOLT!
        --    Moves smoothly along +X in exact 1-to-1 sync with ValveBiped.Pump!
        -- ====================================================================
        local pumpTris = {}

        -- Main High-Visibility SAFETY-ORANGE Tactical Pump Forend Handle (+1.45 -> +10.25)
        -- Sculpted contoured grip cylinder wrapping snugly around the black under-barrel mag tube!
        AddCylX(pumpTris,  1.45,  2.15, 0.00, -0.56, 0.88, 1.14, 16, true,  false, PAL.orange, 0.26)
        AddCylX(pumpTris,  2.15,  9.55, 0.00, -0.56, 1.14, 1.14, 16, false, false, PAL.orange, 0.24)
        AddCylX(pumpTris,  9.55, 10.25, 0.00, -0.56, 1.14, 0.90, 16, false, true,  PAL.orange, 0.26)
        -- Flared front & rear safety-orange hand-stop collars so grip never slips!
        AddCylX(pumpTris,  1.35,  1.80, 0.00, -0.56, 1.24, 1.24, 16, true,  true,  PAL.orangeBright, 0.28)
        AddCylX(pumpTris,  9.85, 10.32, 0.00, -0.56, 1.22, 1.22, 16, true,  true,  PAL.orangeBright, 0.28)
        -- 9 crisp tactile circumferential grip ribs carved right around the safety-orange pump!
        for i = 0, 8 do
            local gx = 2.45 + i * 0.78
            AddCylX(pumpTris, gx, gx + 0.34, 0.00, -0.56, 1.19, 1.19, 16, true, true, PAL.orangeGroove, 0.14)
        end
        -- Top matte-black collar wrap & twin steel action bars extending smoothly into the receiver!
        AddBox(pumpTris, -3.20, 2.20,  0.46,  0.64, -0.68, -0.34, PAL.steelPin, 0.42)
        AddBox(pumpTris, -3.20, 2.20, -0.64, -0.46, -0.68, -0.34, PAL.steelPin, 0.42)

        -- Reciprocating Brushed-Steel Shotgun Bolt (visible inside right ejection port, slides with pump!)
        AddBox(pumpTris, -7.35, -3.50, -0.88, -0.18, 0.24, 1.26, PAL.boltSilver, 0.56)
        AddBox(pumpTris, -6.20, -4.10, -0.92, -0.84, 0.52, 0.98, PAL.steelPin,   0.48) -- Extractor groove

        -- ====================================================================
        -- 3. SINGLE SAFETY-ORANGE & BRASS 12GA BEANBAG SHELL (FOR RELOAD & EJECT FX!)
        -- ====================================================================
        local shellTris = {}
        AddCylX(shellTris, -1.15, -0.42, 0, 0, 0.39, 0.39, 10, true,  false, PAL.brassRim, 0.58)
        AddCylX(shellTris, -1.22, -1.14, 0, 0, 0.43, 0.43, 10, true,  true,  PAL.brassRim, 0.62)
        AddCylX(shellTris, -0.42,  1.25, 0, 0, 0.38, 0.37, 10, false, true,  PAL.orange,   0.26)

        -- ====================================================================
        -- 4. FLYING DRAG-STABILIZED KEVLAR BEANBAG PROJECTILE (VISIBLE IN FLIGHT!)
        -- ====================================================================
        local bagTris = {}
        -- White Kevlar shot pouch nose
        AddLoftedOct(bagTris, -0.60, -0.65, 0.65, -0.45, 0.45, 0.22,  0.85, -0.42, 0.42, -0.32, 0.32, 0.16, PAL.sockWhite, 0.12)
        -- Bright safety-orange drag-stabilizing tail skirt!
        AddLoftedOct(bagTris, -2.10, -0.52, 0.52, -0.36, 0.36, 0.16, -0.60, -0.64, 0.64, -0.44, 0.44, 0.20, PAL.orange, 0.22)

        return {
            body  = Compile(bodyTris),
            pump  = Compile(pumpTris),
            shell = Compile(shellTris),
            bag   = Compile(bagTris),
        }
    end

    local function EnsureBeanbagMeshes()
        if not BEANBAG_MESHES then
            BEANBAG_MESHES = BuildBeanbagMeshes()
        end
        return BEANBAG_MESHES
    end

    local function DrawCustomBeanbag(wep, gunMat, pumpSlideX, isViewModel)
        local meshes = EnsureBeanbagMeshes()
        if not meshes then return end

        local pos = gunMat:GetTranslation()
        local lc  = render.GetLightColor(pos)
        local lr  = math.Clamp(0.38 + lc.x * 1.12, 0.38, 1.30)
        local lg  = math.Clamp(0.38 + lc.y * 1.12, 0.38, 1.30)
        local lb  = math.Clamp(0.40 + lc.z * 1.12, 0.40, 1.30)

        render.SetMaterial(GunMat)
        render.SetColorModulation(lr, lg, lb)

        -- 1. Main Matte-Black Receiver/Barrel/Mag-Tube + Safety-Orange Shoulder Stock
        cam.PushModelMatrix(gunMat)
            meshes.body:Draw()
        cam.PopModelMatrix()

        -- 2. Sliding Safety-Orange Pump Forend + Action Bars + Reciprocating Bolt
        local pumpMat = gunMat
        if math.abs(pumpSlideX or 0) > 0.002 then
            local pOff = Matrix()
            pOff:Translate(Vector(pumpSlideX, 0, 0))
            pumpMat = gunMat * pOff
        end
        cam.PushModelMatrix(pumpMat)
            meshes.pump:Draw()
        cam.PopModelMatrix()

        render.SetColorModulation(1, 1, 1)

        -- Cache live right-side ejection port position for ejected orange shell physics!
        local gAng = gunMat:GetAngles()
        wep._LastEjectPos = LocalToWorld(Vector(-5.4, -1.15, 0.85), angle_zero, pos, gAng)
    end

    -- 1. PreDrawViewModel: Hide ONLY stock HL2 c_shotgun.mdl invisibly while its bones animate!
    function SWEP:PreDrawViewModel(vm, wep, ply)
        render.SetBlend(0)
        render.MaterialOverride(InvisMat)
        render.OverrideDepthEnable(true, false)
    end

    -- 2. PreDrawPlayerHands: Immediately restore clean render state BEFORE c_hands draw so hands stay 100% untinted!
    hook.Add("PreDrawPlayerHands", "MCPD_Beanbag_RestoreHandsRender", function(hands, vm, ply, wep)
        if IsValid(wep) and wep:GetClass() == "weapon_mcpd_beanbag" then
            render.OverrideDepthEnable(false, false)
            render.MaterialOverride(nil)
            render.SetBlend(1)
            render.SetColorModulation(1, 1, 1)
        end
    end)

    -- 3. PostDrawViewModel: Draw our sculpted Safety-Orange & Matte-Black Beanbag Shotgun on ValveBiped.Gun & ValveBiped.Pump!
    function SWEP:PostDrawViewModel(vm, wep, ply)
        render.OverrideDepthEnable(false, false)
        render.MaterialOverride(nil)
        render.SetBlend(1)
        render.SetColorModulation(1, 1, 1)

        if not IsValid(vm) then return end
        local gunBone = vm:LookupBone("ValveBiped.Gun")
        if not gunBone then return end
        local rawGunMat = vm:GetBoneMatrix(gunBone)
        if not rawGunMat then return end

        local gunMat = rawGunMat * VM_GUN_TO_BEANBAG

        -- Measure exact 1-to-1 live pump slide travel from HL2 ValveBiped.Pump bone!
        local pumpSlideX = 0
        local pumpBone = vm:LookupBone("ValveBiped.Pump")
        local invRaw   = rawGunMat:GetInverseTR() or rawGunMat:GetInverse()
        if pumpBone and invRaw then
            local rawPumpMat = vm:GetBoneMatrix(pumpBone)
            if rawPumpMat then
                local relPump = (invRaw * rawPumpMat):GetTranslation()
                pumpSlideX = math.Clamp(relPump.z - PUMP_REST_GUN_Z, -5.8, 0.6)
            end
        end

        DrawCustomBeanbag(self, gunMat, pumpSlideX, true)

        -- During shell-by-shell thumb reload, render a bright Safety-Orange & Brass 12ga shell right on ValveBiped.square!
        if self:GetReloading() then
            local sqBone = vm:LookupBone("ValveBiped.square")
            if sqBone then
                local sqMat = vm:GetBoneMatrix(sqBone)
                if sqMat then
                    local meshes = EnsureBeanbagMeshes()
                    if meshes and meshes.shell then
                        local shMat = sqMat * VM_GUN_TO_BEANBAG
                        render.SetMaterial(GunMat)
                        render.SetColorModulation(1, 1, 1)
                        cam.PushModelMatrix(shMat)
                            meshes.shell:Draw()
                        cam.PopModelMatrix()
                    end
                end
            end
        end
    end

    -- 4. WorldModel (Third-person players, MCPD Officers, & ground drops!)
    function SWEP:DrawWorldModel()
        local owner  = self:GetOwner()
        local gunMat = nil

        if IsValid(owner) then
            if TBMG_SWATGRIP then TBMG_SWATGRIP.Watch(owner) end      -- officers shoulder it when aiming
            local handBone = owner:LookupBone("ValveBiped.Bip01_R_Hand")
            if handBone then
                local handMat = owner:GetBoneMatrix(handBone)
                if handMat then
                    gunMat = handMat * WM_HAND_OFFSET
                end
            end
        end

        if not gunMat then
            local baseMat = Matrix()
            baseMat:Translate(self:GetPos())
            baseMat:Rotate(self:GetAngles())
            gunMat = baseMat * WM_DROP_OFFSET
        end

        -- Crisp animated third-person pump rack after firing (visible on MCPD officers too!)
        local pumpSlideX = 0
        local dt = CurTime() - self:GetLastShotTime()
        if dt > 0.30 and dt < 0.78 then
            local k = math.sin(((dt - 0.30) / 0.48) * math.pi)
            pumpSlideX = -3.8 * k
        end

        DrawCustomBeanbag(self, gunMat, pumpSlideX, false)
    end

    -- 5. Render visible flying Kevlar beanbag socks & ejected safety-orange 12ga hulls in 3D world!
    hook.Add("PostDrawTranslucentRenderables", "MCPD_Beanbag_WorldFX", function(bDepth, bSkybox)
        if bSkybox then return end
        local now = CurTime()
        local meshes = EnsureBeanbagMeshes()
        if not meshes then return end

        -- Flying drag-stabilized beanbag rounds
        if #FLYING_BEANBAGS > 0 then
            for i = #FLYING_BEANBAGS, 1, -1 do
                local b = FLYING_BEANBAGS[i]
                local t = (now - b.born) / b.dur
                if t >= 1.18 then
                    table.remove(FLYING_BEANBAGS, i)
                elseif t <= 1.0 then
                    local curPos = LerpVector(t, b.startPos, b.endPos)
                    local m = Matrix()
                    m:Translate(curPos)
                    m:Rotate(b.dir:Angle())
                    m:Scale(Vector(1.5, 1.5, 1.5))
                    render.SetMaterial(GunMat)
                    render.SetColorModulation(1, 1, 1)
                    cam.PushModelMatrix(m)
                        meshes.bag:Draw()
                    cam.PopModelMatrix()

                    -- Subtle white puff trail behind the flying Kevlar sock
                    render.SetMaterial(SmokeMat)
                    render.DrawSprite(curPos - b.dir * 4.5, 6.5, 6.5, Color(240, 240, 240, 95))
                elseif b.didHit then
                    -- Brief cloth dust impact puff
                    local fade = 1 - ((t - 1.0) / 0.18)
                    render.SetMaterial(SmokeMat)
                    local sz = 10 + (1 - fade) * 18
                    render.DrawSprite(b.endPos + b.hitNorm * 3, sz, sz, Color(235, 225, 210, math.floor(140 * fade)))
                end
            end
        end

        -- Ejected spent safety-orange 12ga beanbag hulls tumbling from the ejection port!
        if #EJECTED_SHELLS > 0 then
            local ft = math.Clamp(FrameTime(), 0.001, 0.05)
            render.SetMaterial(GunMat)
            render.SetColorModulation(1, 1, 1)
            for i = #EJECTED_SHELLS, 1, -1 do
                local s = EJECTED_SHELLS[i]
                if now - s.born >= s.life then
                    table.remove(EJECTED_SHELLS, i)
                else
                    s.vel.z = s.vel.z - 520 * ft
                    s.pos = s.pos + s.vel * ft
                    s.ang = s.ang + s.spin * ft
                    local m = Matrix()
                    m:Translate(s.pos)
                    m:Rotate(s.ang)
                    cam.PushModelMatrix(m)
                        meshes.shell:Draw()
                    cam.PopModelMatrix()
                end
            end
        end
    end)

    -- 6. Brief blurred kinetic stun vignette when LocalPlayer is hit by a Beanbag round!
    hook.Add("HUDPaint", "MCPD_Beanbag_LocalDazeOverlay", function()
        local lp = LocalPlayer()
        if not IsValid(lp) then return end
        local dUntil = lp:GetNWFloat("MCPD_BeanbagDazeUntil", 0)
        local rem = dUntil - CurTime()
        if rem <= 0 then return end
        local alpha = math.Clamp(rem / BEANBAG_STAGGER_PLY, 0, 1)
        local sw, sh = ScrW(), ScrH()
        surface.SetDrawColor(255, 130, 32, math.floor(42 * alpha))
        surface.DrawRect(0, 0, sw, sh)
        draw.SimpleText("STAGGERED BY LESS-LETHAL BEANBAG ROUND!", "MCPD_Beanbag_HUDFont", sw * 0.5, sh * 0.28, Color(255, 198, 125, math.floor(235 * alpha)), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end)

    -- 7. Compact HL2-styled bottom-right 6-shell orange indicator sitting cleanly above AMMO box!
    function SWEP:DrawHUD()
        local sw, sh = ScrW(), ScrH()
        local sc = math.Clamp(sh / 480, 1.0, 2.5)

        local boxW = math.Round(136 * sc)
        local boxH = math.Round(32 * sc)
        local bx   = sw - math.Round(152 * sc)
        local by   = sh - math.Round(88 * sc)
        local midY = by + boxH * 0.5

        draw.RoundedBox(math.Round(6 * sc), bx, by, boxW, boxH, Color(0, 0, 0, 82))

        local clip = math.Clamp(self:Clip1(), 0, self.Primary.ClipSize)
        local swShell = math.Round(8 * sc)
        local shShell = math.Round(16 * sc)
        local gap     = math.Round(11.5 * sc)
        local startX  = bx + math.Round(14 * sc)

        for i = 1, self.Primary.ClipSize do
            local cx = startX + (i - 1) * gap
            local loaded = (i <= clip)
            surface.SetDrawColor(loaded and Color(248, 114, 24, 245) or Color(255, 180, 90, 40))
            surface.DrawRect(cx, math.Round(midY - shShell * 0.5), swShell, shShell)
            surface.SetDrawColor(loaded and Color(224, 184, 72, 245) or Color(180, 150, 70, 35))
            surface.DrawRect(cx, math.Round(midY + shShell * 0.5 - 4 * sc), swShell, math.Round(4 * sc))
        end

        local rx = bx + math.Round(109 * sc)
        if self:GetReloading() then
            draw.SimpleText("LOAD", "MCPD_Beanbag_HUDFont", rx, midY, Color(255, 220, 0, 245), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        else
            draw.SimpleText("L-L", "MCPD_Beanbag_HUDFont", rx, midY, Color(255, 148, 48, 245), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
    end
end
