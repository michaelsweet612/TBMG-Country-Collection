--[[===========================================================================
    MCPD Taser Pro 7 (TASER 7 CQ / Ready or Not Inspired Police CEW)
    ---------------------------------------------------------------------------
    Part of "TbMg's Country Collection" (Q -> Weapons -> TbMg's Country Collection).
      • High-visibility Law Enforcement Safety-Yellow MCPD Taser Pro 7 custom
        sculpted 3D IMesh model with open-C front shroud, ribbed lower chin
        cradle, triangular matte-black ARC switch pad, matte charcoal-black
        upper rear spine & detachable lower battery pack, bright yellow
        diamond-textured upper grip, winged thumb safety, live rear CID OLED
        display, dual red+green targeting lasers, "MCPD TASER PRO 7" side
        stencils, and detachable 2x2 stacked matte-black dual-bay cartridges.
      • Uses HL2 Revolver (`c_357.mdl` / `revolver` holdtype) stance for holding
        with 100% normal un-tinted `c_hands`, plus a full custom procedural
        reload animation:
          1. Points the yellow TASER upwards into view
          2. Free `c_hands` hand reaches up, grabs the spent black cartridge off
             the front, pulls it straight out off the brass contact pins, and
             swaps it away
          3. Brings up a fresh sealed black dual-bay cartridge and snaps it
             firmly onto the front of the yellow TASER
          4. Re-aims smoothly forward, ready to shoot again!
      • 100% Real-Life Police TASER Mechanics:
          - 2 Shots per black dual-bay cartridge (Bay 1 + Bay 2)
          - Each shot deploys 2 visible yellow-bodied barbed prongs (7-deg NMI
            vertical spread) trailed by 2 taut insulated micro-wires + fluttering
            yellow AFID confetti tags!
          - Prongs stay attached to the NPC/player (up to wire tether range).
          - While attached, re-energize / tase them a couple more times (up to 3
            extra 5-second NMI shock cycles per attached cartridge!) using [RMB]
            (ARC Switch) — or [LMB] when both bays are deployed!
          - [RMB] with no prongs attached triggers a real-life Warning Arc /
            Drive-Stun spark display across the front steel electrodes!
          - [R] detaches spent wires and performs the custom cartridge reload.
===========================================================================--]]

AddCSLuaFile()

-- Dedicated non-conflicting TASER cartridge ammo type (never steals Glock Pistol ammo!)
game.AddAmmoType({
    name       = "MCPD_TaserCart",
    dmgtype    = DMG_SHOCK,
    tracer     = TRACER_NONE,
    plydmg     = 0,
    npcdmg     = 0,
    force      = 0,
    maxcarry   = 20,
    minsplash  = 0,
    maxsplash  = 0,
})

if CLIENT then
    language.Add("MCPD_TaserCart_ammo", "TASER Cartridges")
end

SWEP.PrintName       = "MCPD Taser Pro 7"
SWEP.Author          = "TbMg's Country Collection"
SWEP.Category        = "TbMg's Country Collection"
SWEP.Instructions    = "[LMB] Fire Prongs (2 Shots, fire again on a hit to re-shock) • [RMB] Aim • [R] Swap Cartridge"
SWEP.Purpose         = "MCPD Taser Pro 7 (TASER 7 CQ inspired) with 2x2 stacked black dual-bay cartridges, attached yellow prongs & wires, re-energize ARC switch, dual lasers, and custom cartridge reload."

SWEP.Spawnable       = true
SWEP.AdminOnly       = false

SWEP.Slot            = 1
SWEP.SlotPos         = 3
SWEP.DrawAmmo        = true
SWEP.DrawCrosshair   = true            -- the engine then asks DoDrawCrosshair, which draws our own sight
SWEP.AutoSwitchTo    = false
SWEP.AutoSwitchFrom  = false

SWEP.ViewModel       = "models/weapons/c_357.mdl"
SWEP.WorldModel      = "models/weapons/w_357.mdl"
SWEP.ViewModelFOV    = 58
SWEP.UseHands        = true
SWEP.HoldType        = "revolver"

local TASER_CLIP_SIZE     = 2
local TASER_MAX_RANGE     = 420   -- ~25 ft real-life Axon X2 Smart Cartridge reach
local TASER_TETHER_MAX    = 485   -- Max wire tether distance before wires snap free
local TASER_SLACK         = 130   -- get this much further off than where you were hit and the prongs pull out
local TASER_SHOCK_DUR     = 5.0   -- Authentic real-life 5-second Axon NMI cycle!
local TASER_MAX_RESHOCKS  = 1     -- one more burst down the wires; it uses up the second of the two shots
local TASER_RELOAD_DUR    = 2.95  -- Full Ready-or-Not two-handed right-turn cartridge swap duration
local TASER_WARN_ARC_DUR  = 1.15  -- Warning spark display / drive-stun duration

SWEP.Primary.ClipSize      = TASER_CLIP_SIZE
SWEP.Primary.DefaultClip   = 12   -- 2 loaded + 10 spare (5 fresh black dual-cartridge packs!)
SWEP.Primary.Automatic     = false
SWEP.Primary.Ammo          = "MCPD_TaserCart"

SWEP.Secondary.ClipSize    = -1
SWEP.Secondary.DefaultClip = -1
SWEP.Secondary.Automatic   = false
SWEP.Secondary.Ammo        = "none"

function SWEP:SetupDataTables()
    self:NetworkVar("Float", 0, "ReloadStartTime")
    self:NetworkVar("Float", 1, "ReloadEndTime")
    self:NetworkVar("Float", 2, "ShockEndTime")
    self:NetworkVar("Float", 3, "WarnArcEndTime")
    self:NetworkVar("Float", 4, "LastFireTime")
    self:NetworkVar("Int",   0, "Bay1State")       -- 0 = Loaded, 1 = Deployed (Attached), 2 = Spent/Detached
    self:NetworkVar("Int",   1, "Bay2State")       -- 0 = Loaded, 1 = Deployed (Attached), 2 = Spent/Detached
    self:NetworkVar("Int",   2, "ReShocksAvail")   -- Remaining re-energize cycles on currently attached prongs
end

MCPD_TASER = MCPD_TASER or {}

-- Register with Garry's Mod's NPCUsableWeapons list (adds the Spawnmenu monkey badge & NPC Weapon Override entry!)
local function RegisterMCPDTaserForNPCs()
    for _, v in pairs(list.Get("NPCUsableWeapons")) do
        if v.class == "weapon_mcpd_taser" then return end
    end
    list.Add("NPCUsableWeapons", {
        class    = "weapon_mcpd_taser",
        title    = "MCPD Taser Pro 7",
        category = "TbMg's Country Collection",
    })
end
RegisterMCPDTaserForNPCs()

function SWEP:CanBePickedUpByNPCs()
    return true
end

function SWEP:GetCapabilities()
    return bit.bor(CAP_WEAPON_RANGE_ATTACK1, CAP_INNATE_RANGE_ATTACK1)
end

function SWEP:GetNPCBurstSettings()
    return 1, 1, 1.25
end

function SWEP:GetNPCRestTimes()
    return 1.2, 2.0
end

function SWEP:GetNPCBulletSpread(proficiency)
    return 1.5
end

function SWEP:ApplyOwnerHoldType()
    local owner = self:GetOwner()
    -- Combine Soldiers use "smg", Metrocops/Citizens use "pistol", and Players use "revolver"!
    if IsValid(owner) and owner:IsNPC() then
        if owner:GetClass() == "npc_combine_s" then
            self:SetHoldType("smg")
        else
            self:SetHoldType("pistol")
        end
    else
        self:SetHoldType("revolver")
    end
end

function SWEP:Equip()
    self:ApplyOwnerHoldType()
end

function SWEP:OwnerChanged()
    self:ApplyOwnerHoldType()
end

function SWEP:Initialize()
    self:ApplyOwnerHoldType()
    self:SetColor(Color(255, 255, 255, 255))
    self:SetReloadStartTime(0)
    self:SetReloadEndTime(0)
    self:SetShockEndTime(0)
    self:SetWarnArcEndTime(0)
    self:SetLastFireTime(0)
    self:SetBay1State(0)
    self:SetBay2State(0)
    self:SetReShocksAvail(0)

    if SERVER then
        self._Bays = {} -- [1] and [2] active tether tables
    end
end

function SWEP:Deploy()
    self:ApplyOwnerHoldType()
    local owner = self:GetOwner()
    if IsValid(owner) and owner:IsPlayer() then
        self:SendWeaponAnim(ACT_VM_DRAW)
    end
    self:SetNextPrimaryFire(CurTime() + 0.38)
    self:SetNextSecondaryFire(CurTime() + 0.38)
    if SERVER then
        -- Sync Bay states cleanly with Clip1 on deploy
        local c = self:Clip1()
        if c >= 2 then
            self:SetBay1State(0)
            self:SetBay2State(0)
        elseif c == 1 then
            if self:GetBay1State() == 0 then self:SetBay1State(2) end
            self:SetBay2State(0)
        else
            if self:GetBay1State() == 0 then self:SetBay1State(2) end
            if self:GetBay2State() == 0 then self:SetBay2State(2) end
        end
        self:SyncAllBaysToClients()
    end
    return true
end

function SWEP:Holster()
    if SERVER then
        self:DetachAllBays(true)
        self:SetReloadStartTime(0)
        self:SetReloadEndTime(0)
        self:SetShockEndTime(0)
        self:SetWarnArcEndTime(0)
    end
    if CLIENT then
        local owner = self:GetOwner()
        if IsValid(owner) and owner == LocalPlayer() then
            local vm = owner:GetViewModel()
            if IsValid(vm) then
                self:ResetViewModelBones(vm)
            end
        end
    end
    return true
end

function SWEP:OnRemove()
    if SERVER then
        self:DetachAllBays(true)
    end
    if CLIENT then
        local owner = self:GetOwner()
        if IsValid(owner) and owner == LocalPlayer() then
            local vm = owner:GetViewModel()
            if IsValid(vm) then
                self:ResetViewModelBones(vm)
            end
        end
    end
end

function SWEP:OnDrop()
    if SERVER then
        self:DetachAllBays(true)
    end
end

-- ============================================================================
-- SERVER: REAL-LIFE PRONG DEPLOYMENT, TETHER WIRES, NMI STUN & RE-SHOCKING
-- ============================================================================

if SERVER then
    util.AddNetworkString("MCPD_Taser_Prongs")
    util.AddNetworkString("MCPD_Taser_BurstFX")

    local TASER_CONVULSE_BONES = {
        "ValveBiped.Bip01_Spine1",
        "ValveBiped.Bip01_Spine2",
        "ValveBiped.Bip01_Head1",
        "ValveBiped.Bip01_L_UpperArm",
        "ValveBiped.Bip01_R_UpperArm",
        "ValveBiped.Bip01_L_Forearm",
        "ValveBiped.Bip01_R_Forearm",
    }

    local PAIN_CITIZEN_M = {
        "vo/npc/male01/pain07.wav",
        "vo/npc/male01/pain08.wav",
        "vo/npc/male01/pain09.wav",
        "vo/npc/male01/ow01.wav",
        "vo/npc/male01/ow02.wav",
    }
    local PAIN_CITIZEN_F = {
        "vo/npc/female01/pain07.wav",
        "vo/npc/female01/pain08.wav",
        "vo/npc/female01/pain09.wav",
        "vo/npc/female01/ow01.wav",
        "vo/npc/female01/ow02.wav",
    }
    local PAIN_POLICE = {
        "npc/metropolice/pain1.wav",
        "npc/metropolice/pain2.wav",
        "npc/metropolice/pain3.wav",
        "npc/metropolice/pain4.wav",
    }
    local SPARK_SOUNDS = {
        "weapons/stunstick/spark1.wav",
        "weapons/stunstick/spark2.wav",
        "weapons/stunstick/spark3.wav",
    }

    -- Track globally active tased targets so convulsions, movement lock & cleanup are rock-solid
    local ACTIVE_TASED = {} -- [ent] = { endTime, nextPulse, nextVoice, attacker, wep, savedWalk, savedRun, savedJump }

    local function ResetEntityTaseBones(ent)
        if not IsValid(ent) then return end
        for _, bName in ipairs(TASER_CONVULSE_BONES) do
            local idx = ent:LookupBone(bName)
            if idx and idx >= 0 then
                ent:ManipulateBoneAngles(idx, Angle(0, 0, 0))
            end
        end
    end

    local function EmitTasedVoice(ent)
        if not IsValid(ent) then return end
        local cls = string.lower(ent:GetClass() or "")
        local mdl = string.lower(ent:GetModel() or "")
        if cls == "npc_metropolice" or cls == "npc_combine_s" then
            ent:EmitSound(PAIN_POLICE[math.random(#PAIN_POLICE)], 78, math.random(96, 108), 0.9, CHAN_VOICE)
        elseif string.find(mdl, "female", 1, true) or string.find(mdl, "alyx", 1, true) or string.find(mdl, "mossman", 1, true) then
            ent:EmitSound(PAIN_CITIZEN_F[math.random(#PAIN_CITIZEN_F)], 78, math.random(98, 110), 0.9, CHAN_VOICE)
        elseif ent:IsPlayer() or cls == "npc_citizen" or string.find(mdl, "male", 1, true) or string.find(mdl, "barney", 1, true) or string.find(mdl, "kleiner", 1, true) then
            ent:EmitSound(PAIN_CITIZEN_M[math.random(#PAIN_CITIZEN_M)], 78, math.random(96, 108), 0.9, CHAN_VOICE)
        else
            ent:EmitSound("ambient/energy/zap" .. math.random(1, 3) .. ".wav", 74, math.random(110, 130), 0.75, CHAN_AUTO)
        end
    end

    local function EndEntityTase(ent)
        local st = ACTIVE_TASED[ent]
        if not st then return end
        ACTIVE_TASED[ent] = nil
        if not IsValid(ent) then return end

        ent:SetNWFloat("MCPD_TasedUntil", 0)
        ResetEntityTaseBones(ent)

        if ent:IsPlayer() then
            TBMG_SLOW.Clear(ent, "taser")
            ent:Freeze(false)
        elseif ent:IsNPC() then
            -- Brief realistic post-tase recovery stagger (~1.5s) before resuming normal AI
            ent.MCPD_TasedUntil = nil
            if ent:Health() > 0 then
                ent:SetSchedule(SCHED_COWER)
                timer.Simple(1.4, function()
                    if IsValid(ent) and ent:Health() > 0 and not ACTIVE_TASED[ent] then
                        ent:ClearSchedule()
                    end
                end)
            end
        end
    end

    local function ApplyNMIShock(ent, attacker, wep, duration)
        if not IsValid(ent) then return end
        local now = CurTime()
        local dur = duration or TASER_SHOCK_DUR

        local st = ACTIVE_TASED[ent]
        if not st then
            st = {
                endTime   = now + dur,
                nextPulse = now,
                nextVoice = now + 0.05,
                attacker  = attacker,
                wep       = wep,
            }
            if ent:IsPlayer() then TBMG_SLOW.Apply(ent, "taser", 20, 20, 0) end
            ACTIVE_TASED[ent] = st
        else
            st.endTime  = math.max(st.endTime, now + dur)
            st.attacker = attacker
            st.wep      = wep
        end

        ent:SetNWFloat("MCPD_TasedUntil", st.endTime)
        if ent:IsNPC() then
            ent.MCPD_TasedUntil = st.endTime
            -- Immediately stop NPC attack / movement so NMI feels instant!
            ent:StopMoving()
            ent:ClearSchedule()
            ent:SetSchedule(SCHED_FLINCH_PHYSICS)
        end

        -- Crisp initial Tesla visual hit
        local ed = EffectData()
        ed:SetEntity(ent)
        ed:SetMagnitude(2)
        ed:SetScale(1.2)
        util.Effect("TeslaHitboxes", ed, true, true)

        -- Notify non-lethal arrest & resist controller cleanly!
        hook.Run("MCPD_OnTaserShock", ent, attacker, wep, dur)
    end

    -- Public server API so our non-lethal resist system can query & cleanly snap Taser NMI!
    function MCPD_TASER.IsEntityTased(ent)
        local st = ACTIVE_TASED[ent]
        return st ~= nil and CurTime() < st.endTime
    end

    function MCPD_TASER.GetTaseState(ent)
        return ACTIVE_TASED[ent]
    end

    function MCPD_TASER.EndEntityTase(ent, detachBays)
        local st = ACTIVE_TASED[ent]
        if detachBays and st and IsValid(st.wep) and st.wep.DetachAllBays then
            st.wep:DetachAllBays(false)
        end
        EndEntityTase(ent)
    end

    -- Stop tased players from shooting or moving smoothly during NMI incapacitation
    -- (Allows the 5-press [SPACE] Resist System to sample IN_JUMP cleanly BEFORE suppressing jump!)
    hook.Add("StartCommand", "MCPD_Taser_LockPlayerNMI", function(ply, cmd)
        local st = ACTIVE_TASED[ply]
        if not st or CurTime() >= st.endTime then return end
        hook.Run("MCPD_Taser_ResistJumpTick", ply, cmd)
        cmd:ClearMovement()
        cmd:RemoveKey(IN_ATTACK)
        cmd:RemoveKey(IN_ATTACK2)
        cmd:RemoveKey(IN_JUMP)
        cmd:RemoveKey(IN_RELOAD)
    end)

    -- Main server NMI shock driver (convulsions, rapid 19Hz TASER crackle pulses, Tesla arcs, cleanup)
    hook.Add("Think", "MCPD_Taser_NMIDriver", function()
        local now = CurTime()
        for ent, st in pairs(ACTIVE_TASED) do
            if not IsValid(ent) then
                ACTIVE_TASED[ent] = nil
            elseif (ent:IsPlayer() and not ent:Alive()) or (ent:IsNPC() and ent:Health() <= 0) or now >= st.endTime then
                EndEntityTase(ent)
            else
                -- Continuous muscular convulsions & rigid lockup!
                if ent:IsNPC() then
                    ent:StopMoving()
                    local vel = ent:GetVelocity()
                    if vel:Length2DSqr() > 16 then
                        ent:SetVelocity(-Vector(vel.x * 0.65, vel.y * 0.65, 0))
                    end
                    if now >= (st.nextSched or 0) then
                        st.nextSched = now + 0.35
                        ent:ClearSchedule()
                        ent:SetSchedule(SCHED_FLINCH_PHYSICS)
                    end
                end

                -- Rapid high-voltage neuromuscular bone twitching
                if now >= (st.nextTwitch or 0) then
                    st.nextTwitch = now + 0.055
                    local sign = ((math.floor(now * 24) % 2) == 0) and 1 or -1
                    for i, bName in ipairs(TASER_CONVULSE_BONES) do
                        local idx = ent:LookupBone(bName)
                        if idx and idx >= 0 then
                            if i <= 2 then
                                ent:ManipulateBoneAngles(idx, Angle(math.Rand(-14, 18), math.Rand(-10, 10), sign * math.Rand(6, 14)))
                            elseif i == 3 then
                                ent:ManipulateBoneAngles(idx, Angle(math.Rand(-22, 16), math.Rand(-16, 16), math.Rand(-14, 14)))
                            else
                                ent:ManipulateBoneAngles(idx, Angle(math.Rand(-24, 24), math.Rand(-32, 18), sign * math.Rand(12, 34)))
                            end
                        end
                    end
                end

                -- Authentic rapid TASER pulse crackle & non-lethal shock tick (every 0.11s)
                if now >= st.nextPulse then
                    st.nextPulse = now + 0.115
                    ent:EmitSound(SPARK_SOUNDS[math.random(#SPARK_SOUNDS)], 72, math.random(138, 168), 0.58, CHAN_AUTO)

                    if ent:IsPlayer() then
                        ent:ViewPunch(Angle(math.Rand(-2.2, 2.2), math.Rand(-2.2, 2.2), math.Rand(-1.8, 1.8)))
                    end

                    -- Tiny non-lethal shock tick (won't kill healthy targets — leaves at least 2 HP unless already 1 HP)
                    if ent:Health() > 5 and math.random(1, 3) == 1 then
                        local dmg = DamageInfo()
                        dmg:SetDamage(1)
                        dmg:SetDamageType(DMG_SHOCK)
                        dmg:SetAttacker(IsValid(st.attacker) and st.attacker or ent)
                        dmg:SetInflictor(IsValid(st.wep) and st.wep or ent)
                        ent:TakeDamageInfo(dmg)
                    end

                    -- Periodic TeslaHitboxes blue electric sparkle across body
                    if math.random(1, 3) == 1 then
                        local ed = EffectData()
                        ed:SetEntity(ent)
                        ed:SetMagnitude(1)
                        ed:SetScale(0.85)
                        util.Effect("TeslaHitboxes", ed, true, true)
                    end
                end

                -- Pain / shock outcry every ~1.35s
                if now >= st.nextVoice then
                    st.nextVoice = now + math.Rand(1.25, 1.75)
                    EmitTasedVoice(ent)
                end
            end
        end
    end)

    hook.Add("EntityRemoved", "MCPD_Taser_CleanupRemoved", function(ent)
        ACTIVE_TASED[ent] = nil
    end)

    --- pull every taser's prongs out of `ent`
    local function PullProngs(ent)
        for _, wep in ipairs(ents.FindByClass("weapon_mcpd_taser")) do
            local pulled = false
            for b = 1, 2 do
                local bay = wep._Bays and wep._Bays[b]
                if bay and bay.ent == ent then
                    wep:DetachBay(b, true)
                    pulled = true
                end
            end
            if pulled then wep:SyncAllBaysToClients() end
        end
        EndEntityTase(ent)
    end
    hook.Add("PlayerDeath", "MCPD_Taser_PullOnDeath", PullProngs)
    hook.Add("PlayerSilentDeath", "MCPD_Taser_PullOnDeath", PullProngs)
    hook.Add("PlayerSpawn", "MCPD_Taser_PullOnSpawn", PullProngs)
    hook.Add("OnNPCKilled", "MCPD_Taser_PullOnKill", PullProngs)

    -- A taser only watches its own wires while it is the one in a player's hands, and an
    -- officer's never does, so keep an eye on all of them from here.
    timer.Create("MCPD_Taser_WireWatch", 0.25, 0, function()
        local now = CurTime()
        for _, wep in ipairs(ents.FindByClass("weapon_mcpd_taser")) do
            local owner, changed = wep:GetOwner(), false
            for b = 1, 2 do
                local bay = wep._Bays and wep._Bays[b]
                if bay and bay.attached then
                    local ent = bay.ent
                    local gone = not IsValid(owner) or not (IsValid(ent) or ent == game.GetWorld())
                        or (IsValid(ent) and ((ent:IsPlayer() and not ent:Alive()) or (ent:IsNPC() and ent:Health() <= 0)))
                        or (IsValid(owner) and owner:IsNPC() and now > (bay.shockEnd or 0) + 1.0)
                    local pulled = not gone and IsValid(owner) and IsValid(ent) and owner:GetPos():Distance(ent:GetPos()) > (bay.snapAt or TASER_TETHER_MAX)
                    if pulled then
                        gone = true
                        wep:EmitSound("physics/metal/metal_chainlink_impact_soft1.wav", 68, 155, 0.65, CHAN_AUTO)
                    end
                    if gone then
                        wep:DetachBay(b, true)
                        changed = true
                    end
                end
            end
            if changed then wep:SyncAllBaysToClients() end
        end
    end)

    hook.Add("PlayerDeath", "MCPD_Taser_DetachOnOfficerDeath", function(ply)
        if not IsValid(ply) then return end
        for _, wep in ipairs(ply:GetWeapons()) do
            if IsValid(wep) and wep:GetClass() == "weapon_mcpd_taser" and wep.DetachAllBays then
                wep:DetachAllBays(true)
            end
        end
    end)

    -- Helper: Compute live world position of an attached probe
    local function GetProbeWorldPos(ent, boneId, lpos)
        if not IsValid(ent) then return lpos end
        if boneId and boneId >= 0 then
            local bPos, bAng = ent:GetBonePosition(boneId)
            if bPos and bAng and bPos ~= ent:GetPos() then
                return LocalToWorld(lpos, angle_zero, bPos, bAng)
            end
        end
        return ent:LocalToWorld(lpos)
    end

    -- Helper: Store a hit position cleanly in target bone-local or entity-local coordinates
    local function MakeAttachmentAnchor(tr)
        local ent = tr.Entity
        if IsValid(ent) and not ent:IsWorld() then
            local boneId = -1
            if tr.PhysicsBone and tr.PhysicsBone >= 0 then
                boneId = ent:TranslatePhysBoneToBone(tr.PhysicsBone) or -1
            end
            if boneId < 0 then
                boneId = ent:LookupBone("ValveBiped.Bip01_Spine2") or -1
            end
            if boneId >= 0 then
                local bPos, bAng = ent:GetBonePosition(boneId)
                if bPos and bAng and bPos ~= ent:GetPos() then
                    local lp = WorldToLocal(tr.HitPos, angle_zero, bPos, bAng)
                    local ln = WorldToLocal(bPos + tr.HitNormal, angle_zero, bPos, bAng):GetNormalized()
                    return ent, boneId, lp, ln
                end
            end
            local lp = ent:WorldToLocal(tr.HitPos)
            local ln = (ent:WorldToLocal(ent:GetPos() + tr.HitNormal)):GetNormalized()
            return ent, -1, lp, ln
        end
        return game.GetWorld(), -1, tr.HitPos, tr.HitNormal
    end

    function SWEP:SyncAllBaysToClients()
        self._Bays = self._Bays or {}
        local bestReShocks = 0
        for b = 1, 2 do
            local bay = self._Bays[b]
            if bay and bay.attached then
                bestReShocks = math.max(bestReShocks, bay.reShocksLeft or 0)
            end
        end
        self:SetReShocksAvail(self:Clip1() > 0 and bestReShocks or 0)

        net.Start("MCPD_Taser_Prongs")
        net.WriteEntity(self)
        for b = 1, 2 do
            local bay = self._Bays[b]
            local valid = bay and bay.attached
            net.WriteBool(valid and true or false)
            if valid then
                net.WriteEntity(IsValid(bay.ent) and bay.ent or game.GetWorld())
                net.WriteInt(bay.boneA or -1, 10)
                net.WriteVector(bay.lposA or vector_origin)
                net.WriteVector(bay.lnormA or Vector(0, 0, 1))
                net.WriteInt(bay.boneB or -1, 10)
                net.WriteVector(bay.lposB or vector_origin)
                net.WriteVector(bay.lnormB or Vector(0, 0, 1))
                net.WriteFloat(bay.shockEnd or 0)
                net.WriteUInt(math.Clamp(bay.reShocksLeft or 0, 0, 7), 4)
            end
        end
        net.Broadcast()
    end

    function SWEP:BroadcastBurstFX(kind, bayNum)
        net.Start("MCPD_Taser_BurstFX")
        net.WriteEntity(self)
        net.WriteUInt(kind, 4) -- 1 = Cartridge Fire (AFID confetti + flash), 2 = Warning Arc / Re-Shock flash
        net.WriteUInt(bayNum or 1, 3)
        net.Broadcast()
    end

    function SWEP:DetachBay(bayIdx, stopShock)
        self._Bays = self._Bays or {}
        local bay = self._Bays[bayIdx]
        if bay and stopShock and IsValid(bay.ent) and ACTIVE_TASED[bay.ent] and ACTIVE_TASED[bay.ent].wep == self then
            EndEntityTase(bay.ent)
        end
        self._Bays[bayIdx] = nil
        if bayIdx == 1 then
            if self:GetBay1State() == 1 then self:SetBay1State(2) end
        elseif bayIdx == 2 then
            if self:GetBay2State() == 1 then self:SetBay2State(2) end
        end
    end

    function SWEP:DetachAllBays(stopShock)
        self:DetachBay(1, stopShock)
        self:DetachBay(2, stopShock)
        self:SetReShocksAvail(0)
        self:SetShockEndTime(0)
        self:SyncAllBaysToClients()
    end

    function SWEP:HasAttachedLivingTarget()
        self._Bays = self._Bays or {}
        for b = 1, 2 do
            local bay = self._Bays[b]
            if bay and bay.attached and (bay.reShocksLeft or 0) > 0 then
                if IsValid(bay.ent) and (bay.ent:IsNPC() or bay.ent:IsPlayer() or bay.ent:IsScripted()) then
                    return true
                end
            end
        end
        return false
    end

    function SWEP:HasAnyAttachedBay()
        self._Bays = self._Bays or {}
        for b = 1, 2 do
            if self._Bays[b] and self._Bays[b].attached then
                return true
            end
        end
        return false
    end

    function SWEP:ReEnergizeAttachedBays()
        local owner = self:GetOwner()
        if not IsValid(owner) or self:Clip1() <= 0 then return false end      -- both shots are gone: reload
        local now = CurTime()
        self._Bays = self._Bays or {}

        local zappedAny = false
        for b = 1, 2 do
            local bay = self._Bays[b]
            if bay and bay.attached and (bay.reShocksLeft or 0) > 0 then
                bay.reShocksLeft = bay.reShocksLeft - 1
                bay.shockEnd     = now + TASER_SHOCK_DUR
                zappedAny        = true

                if IsValid(bay.ent) and not bay.ent:IsWorld() then
                    if bay.ent:IsNPC() or bay.ent:IsPlayer() then
                        ApplyNMIShock(bay.ent, owner, self, TASER_SHOCK_DUR)
                    else
                        -- Sparks on prop/custom entity
                        local pA = GetProbeWorldPos(bay.ent, bay.boneA, bay.lposA)
                        local ed = EffectData()
                        ed:SetOrigin(pA)
                        ed:SetMagnitude(2)
                        ed:SetScale(1.1)
                        util.Effect("ElectricSpark", ed, true, true)
                    end
                else
                    local ed = EffectData()
                    ed:SetOrigin(bay.lposA or owner:EyePos())
                    ed:SetMagnitude(1.6)
                    ed:SetScale(0.9)
                    util.Effect("ElectricSpark", ed, true, true)
                end
            end
        end

        if zappedAny then
            self:TakePrimaryAmmo(1)                                    -- the burst is the second shot
            if self:Clip1() <= 0 then
                if self:GetBay1State() == 0 then self:SetBay1State(2) end
                if self:GetBay2State() == 0 then self:SetBay2State(2) end
            end
            self:SetShockEndTime(now + TASER_SHOCK_DUR)
            self:EmitSound("weapons/stunstick/spark1.wav", 78, 132, 0.90, CHAN_WEAPON)
            self:BroadcastBurstFX(2, 1)
            self:SyncAllBaysToClients()
            self:SetNextSecondaryFire(now + 0.65)
            self:SetNextPrimaryFire(now + 0.45)

            if owner:IsPlayer() then
                owner:PrintMessage(HUD_PRINTCENTER, "TASER: Second burst! Press [R] to reload.")
            end
            return true
        end
        return false
    end

    function SWEP:FireCartridgeBay(aimDirOverride, targetHint)
        local owner = self:GetOwner()
        if not IsValid(owner) then return false end
        local now = CurTime()
        local isPly = owner:IsPlayer()

        if self:Clip1() <= 0 then
            if not isPly then
                -- NPC officer smoothly reloads fresh yellow Axon dual-bay cartridge!
                self:DetachAllBays(false)
                self:SetClip1(TASER_CLIP_SIZE)
                self:SetBay1State(0)
                self:SetBay2State(0)
                self:SetReShocksAvail(0)
                self:SyncAllBaysToClients()
                self:EmitSound("weapons/pistol/pistol_clipin.wav", 74, 126, 0.85, CHAN_WEAPON)
                self:SetNextPrimaryFire(now + 1.35)
            end
            return false
        end

        local bayIdx = (self:Clip1() >= 2) and 1 or 2
        self:TakePrimaryAmmo(1)
        self:SetLastFireTime(now)
        self:SetNextPrimaryFire(now + 0.52)
        self:SetNextSecondaryFire(now + 0.45)

        if isPly then
            owner:SetAnimation(PLAYER_ATTACK1)
            owner:ViewPunch(Angle(math.Rand(-2.2, -1.4), math.Rand(-0.4, 0.4), 0))
        end

        -- Authentic compressed-nitrogen Axon cartridge POP + crisp arc crack!
        self:EmitSound("weapons/pistol/pistol_fire3.wav", 82, math.random(138, 152), 0.88, CHAN_WEAPON)
        self:EmitSound("weapons/stunstick/spark2.wav", 76, math.random(142, 160), 0.78, CHAN_AUTO)
        self:BroadcastBurstFX(1, bayIdx)

        -- Dual-probe real-life TASER X2 ballistic trajectory:
        --   Top Probe (Probe A): Straight along crosshair / officer aim
        --   Bottom Probe (Probe B): ~5.5 deg downward for ideal NMI neuromuscular spread!
        local shootPos = owner:GetShootPos()
        local eyeAng
        if aimDirOverride and aimDirOverride:LengthSqr() > 0.01 then
            eyeAng = aimDirOverride:Angle()
        elseif not isPly and IsValid(targetHint) then
            local aimPos = targetHint:WorldSpaceCenter() + Vector(0, 0, 5)
            eyeAng = (aimPos - shootPos):Angle()
        elseif not isPly and IsValid(owner:GetEnemy()) then
            local aimPos = owner:GetEnemy():WorldSpaceCenter() + Vector(0, 0, 5)
            eyeAng = (aimPos - shootPos):Angle()
        else
            eyeAng = owner:EyeAngles()
        end

        local dirTop = eyeAng:Forward()
        local dirBot = (eyeAng + Angle(5.5, 0, 0)):Forward()

        if isPly then owner:LagCompensation(true) end
        local trA = util.TraceLine({
            start  = shootPos,
            endpos = shootPos + dirTop * TASER_MAX_RANGE,
            filter = TBMG_ShotFilter(owner, self),
            mask   = MASK_SHOT,
        })
        local trB = util.TraceLine({
            start  = shootPos,
            endpos = shootPos + dirBot * TASER_MAX_RANGE,
            filter = TBMG_ShotFilter(owner, self),
            mask   = MASK_SHOT,
        })
        if isPly then owner:LagCompensation(false) end

        local hitA = IsValid(trA.Entity) and not trA.Entity:IsWorld() and (trA.Entity:IsNPC() or trA.Entity:IsPlayer() or trA.Entity:IsScripted())
        local hitB = IsValid(trB.Entity) and not trB.Entity:IsWorld() and (trB.Entity:IsNPC() or trB.Entity:IsPlayer() or trB.Entity:IsScripted())

        local targetEnt = nil
        local boneA, lposA, lnormA = -1, trA.HitPos, trA.HitNormal
        local boneB, lposB, lnormB = -1, trB.HitPos, trB.HitNormal

        if hitA then
            targetEnt = trA.Entity
            _, boneA, lposA, lnormA = MakeAttachmentAnchor(trA)
            if trB.Entity == targetEnt then
                _, boneB, lposB, lnormB = MakeAttachmentAnchor(trB)
            else
                -- Keep lower yellow prong neatly pinned ~11 units lower on the same suspect so NMI circuit completes!
                local lowerWorld = trA.HitPos - Vector(0, 0, 11)
                local trFix = { Entity = targetEnt, HitPos = lowerWorld, HitNormal = trA.HitNormal, PhysicsBone = trA.PhysicsBone }
                _, boneB, lposB, lnormB = MakeAttachmentAnchor(trFix)
            end
        elseif hitB then
            targetEnt = trB.Entity
            _, boneB, lposB, lnormB = MakeAttachmentAnchor(trB)
            local upperWorld = trB.HitPos + Vector(0, 0, 10)
            local trFix = { Entity = targetEnt, HitPos = upperWorld, HitNormal = trB.HitNormal, PhysicsBone = trB.PhysicsBone }
            _, boneA, lposA, lnormA = MakeAttachmentAnchor(trFix)
        else
            -- Missed target: both yellow prongs still physically embed into the wall/prop with trailing wires!
            if trA.Hit then
                targetEnt, boneA, lposA, lnormA = MakeAttachmentAnchor(trA)
            end
            if trB.Hit then
                local eB, bB, pB, nB = MakeAttachmentAnchor(trB)
                if eB == targetEnt then
                    boneB, lposB, lnormB = bB, pB, nB
                else
                    boneB, lposB, lnormB = -1, trB.HitPos, trB.HitNormal
                end
            end
        end

        self._Bays = self._Bays or {}
        local attached = trA.Hit or trB.Hit
        if attached then
            self._Bays[bayIdx] = {
                attached     = true,
                ent          = targetEnt or game.GetWorld(),
                boneA        = boneA,
                lposA        = lposA,
                lnormA       = lnormA,
                boneB        = boneB,
                lposB        = lposB,
                lnormB       = lnormB,
                shockEnd     = now + TASER_SHOCK_DUR,
                reShocksLeft = TASER_MAX_RESHOCKS,
                snapAt       = math.min(TASER_TETHER_MAX, shootPos:Distance(trA.Hit and trA.HitPos or trB.HitPos) + TASER_SLACK),
            }
            if bayIdx == 1 then self:SetBay1State(1) else self:SetBay2State(1) end

            if IsValid(targetEnt) and (targetEnt:IsNPC() or targetEnt:IsPlayer()) then
                ApplyNMIShock(targetEnt, owner, self, TASER_SHOCK_DUR)
                self:SetShockEndTime(now + TASER_SHOCK_DUR)
            else
                -- Sparks at wall/prop impact
                local ed = EffectData()
                ed:SetOrigin(trA.HitPos)
                ed:SetNormal(trA.HitNormal)
                ed:SetMagnitude(1.8)
                ed:SetScale(0.9)
                util.Effect("ElectricSpark", ed, true, true)
                self:SetShockEndTime(now + 1.2)
            end
        else
            -- Fired into open sky/beyond max range -> spent empty bay
            self._Bays[bayIdx] = nil
            if bayIdx == 1 then self:SetBay1State(2) else self:SetBay2State(2) end
        end

        self:SyncAllBaysToClients()
        return IsValid(targetEnt) and (targetEnt:IsNPC() or targetEnt:IsPlayer())
    end

    function SWEP:NPCShoot_Primary(shootPos, shootDir)
        if CurTime() < self:GetNextPrimaryFire() then return end
        if self:Clip1() > 0 and self:HasAttachedLivingTarget() and self:ReEnergizeAttachedBays() then return end
        self:FireCartridgeBay(shootDir) -- with both shots gone this is the NPC's reload
    end

    function SWEP:TriggerWarningArc()
        local owner = self:GetOwner()
        if not IsValid(owner) then return end
        local now = CurTime()

        self:SetWarnArcEndTime(now + TASER_WARN_ARC_DUR)
        self:SetNextSecondaryFire(now + 1.25)
        self:BroadcastBurstFX(2, 1)

        -- Rapid authentic TASER X2 warning spark bursts (non-looping short pulses!)
        for i = 0, 6 do
            timer.Simple(i * 0.14, function()
                if not IsValid(self) or not IsValid(owner) or owner:GetActiveWeapon() ~= self then return end
                if CurTime() > self:GetWarnArcEndTime() then return end
                self:EmitSound(SPARK_SOUNDS[(i % #SPARK_SOUNDS) + 1], 76, math.random(136, 162), 0.72, CHAN_AUTO)
            end)
        end

        -- Point-blank Drive-Stun contact (real-life TASER contact stun if pressed right against a suspect!)
        local tr = util.TraceLine({
            start  = owner:GetShootPos(),
            endpos = owner:GetShootPos() + owner:GetAimVector() * 68,
            filter = { owner, self },
            mask   = MASK_SHOT,
        })
        if self:Clip1() > 0 and tr.Hit and IsValid(tr.Entity) and (tr.Entity:IsNPC() or tr.Entity:IsPlayer()) then
            self:TakePrimaryAmmo(1)
            ApplyNMIShock(tr.Entity, owner, self, 3.5)
            local ed = EffectData()
            ed:SetOrigin(tr.HitPos)
            ed:SetNormal(tr.HitNormal)
            ed:SetMagnitude(2.4)
            ed:SetScale(1.1)
            util.Effect("ElectricSpark", ed, true, true)
        end
    end

    function SWEP:StartCustomCartridgeReload()
        local owner = self:GetOwner()
        if not IsValid(owner) or not owner:IsPlayer() then return end
        local now = CurTime()
        if now < self:GetReloadEndTime() then return end

        local curClip = self:Clip1()
        local reserve = owner:GetAmmoCount(self.Primary.Ammo)
        local hasProngs = self:HasAnyAttachedBay()

        -- Allow reload if missing shots (with reserve) OR if detaching spent wires
        if curClip >= TASER_CLIP_SIZE and not hasProngs then return end
        if curClip < TASER_CLIP_SIZE and reserve <= 0 then
            if hasProngs then
                -- Detach spent wires cleanly even with 0 spare cartridges
                self:DetachAllBays(true)
                self:EmitSound("weapons/pistol/pistol_empty.wav", 68, 118, 0.75, CHAN_WEAPON)
                owner:PrintMessage(HUD_PRINTCENTER, "TASER: Spent Wires Detached (No Spare Cartridges)")
            end
            return
        end

        -- Detach active tether wires immediately as officer tilts TASER up to swap cartridge
        self:DetachAllBays(true)
        self:SetWarnArcEndTime(0)

        -- NOTE: Do NOT play c_357's stock revolver ACT_VM_RELOAD!
        -- Keep c_357 in ACT_VM_IDLE so our 100% custom upward-tilt + hand-swap animation plays cleanly!
        owner:SetAnimation(PLAYER_RELOAD)
        self:SetReloadStartTime(now)
        self:SetReloadEndTime(now + TASER_RELOAD_DUR)
        self:SetNextPrimaryFire(now + TASER_RELOAD_DUR + 0.05)
        self:SetNextSecondaryFire(now + TASER_RELOAD_DUR + 0.05)

        -- Timed tactile reload foley synchronized to our Ready-or-Not 2-handed reload phases (2.95s)!
        local wepRef, plyRef = self, owner
        -- Phase 1 (0.16s): Safety switch click as Taser lifts up into left hand
        timer.Simple(0.16, function()
            if not IsValid(wepRef) or not IsValid(plyRef) or plyRef:GetActiveWeapon() ~= wepRef then return end
            wepRef:EmitSound("weapons/smg1/switch_single.wav", 68, 128, 0.65, CHAN_WEAPON)
        end)
        -- Phase 3 (0.96s / t=0.325): Right hand pinches & pulls spent black 2x2 cartridge straight out!
        timer.Simple(0.96, function()
            if not IsValid(wepRef) or not IsValid(plyRef) or plyRef:GetActiveWeapon() ~= wepRef then return end
            wepRef:EmitSound("weapons/pistol/pistol_clipout.wav", 74, 134, 0.88, CHAN_WEAPON)
        end)
        -- Phase 6 (2.28s / t=0.773): Right hand pushes fresh black 2x2 cartridge flush onto front of Taser!
        timer.Simple(2.28, function()
            if not IsValid(wepRef) or not IsValid(plyRef) or plyRef:GetActiveWeapon() ~= wepRef then return end
            wepRef:EmitSound("weapons/pistol/pistol_clipin.wav", 76, 126, 0.92, CHAN_WEAPON)
            timer.Simple(0.12, function()
                if IsValid(wepRef) and IsValid(plyRef) and plyRef:GetActiveWeapon() == wepRef then
                    wepRef:EmitSound("buttons/blip1.wav", 64, 168, 0.45, CHAN_AUTO)
                end
            end)

            -- Refill up to 2 shots from reserve
            local cur  = wepRef:Clip1()
            local res  = plyRef:GetAmmoCount(wepRef.Primary.Ammo)
            local take = math.min(math.max(0, TASER_CLIP_SIZE - cur), res)
            if take > 0 then
                plyRef:RemoveAmmo(take, wepRef.Primary.Ammo)
                wepRef:SetClip1(cur + take)
            end
            wepRef:SetBay1State(0)
            wepRef:SetBay2State(0)
            wepRef:SetReShocksAvail(0)
            wepRef:SyncAllBaysToClients()
        end)
    end
end

-- ============================================================================
-- SHARED INPUT HANDLERS ([LMB], [RMB], [R], THINK)
-- ============================================================================

function SWEP:PrimaryAttack()
    local now = CurTime()
    if now < self:GetReloadEndTime() then return end

    if SERVER then
        if self:Clip1() > 0 then
            -- wires in somebody: the second shot is another burst. Missed: aim and fire the other cartridge.
            if not (self:HasAttachedLivingTarget() and self:ReEnergizeAttachedBays()) then self:FireCartridgeBay() end
        else
            self:EmitSound("weapons/pistol/pistol_empty.wav", 70, 118, 0.80, CHAN_WEAPON)
            self:SetNextPrimaryFire(now + 0.30)
            local owner = self:GetOwner()
            if IsValid(owner) and owner:IsPlayer() and owner:GetAmmoCount(self.Primary.Ammo) > 0 then
                self:StartCustomCartridgeReload()
            end
        end
    end
end

--- [RMB] is the sight (held), drawn and zoomed on the client. Re-shocking is [LMB] on a hit.
function SWEP:SecondaryAttack() end

function SWEP:Reload()
    if SERVER then
        self:StartCustomCartridgeReload()
    end
end

function SWEP:Think()
    if not SERVER then return end
    local owner = self:GetOwner()
    if not IsValid(owner) then return end

    -- Monitor wire tether range & target validity; snap wires cleanly if pulled too far or target dies
    self._Bays = self._Bays or {}
    local changed = false
    local ownerPos = owner:GetShootPos()

    for b = 1, 2 do
        local bay = self._Bays[b]
        if bay and bay.attached then
            local ent = bay.ent
            local broken = false
            if not IsValid(ent) then
                broken = true
            elseif (ent:IsPlayer() and not ent:Alive()) or (ent:IsNPC() and ent:Health() <= 0) then
                broken = true
            else
                local pWorld = ent:IsWorld() and bay.lposA or ent:GetPos()
                local far = bay.snapAt or TASER_TETHER_MAX
                if ownerPos:DistToSqr(pWorld) > far * far then
                    broken = true
                    self:EmitSound("physics/metal/metal_chainlink_impact_soft1.wav", 68, 155, 0.65, CHAN_AUTO)
                end
            end
            if broken then
                self:DetachBay(b, true)
                changed = true
            end
        end
    end

    if changed then
        self:SyncAllBaysToClients()
    end
end

-- ============================================================================
-- CLIENT: CUSTOM 3D MCPD TASER PRO 7, CUSTOM RELOAD ANIMATION, PRONGS & HUD
-- ============================================================================

if CLIENT then
    local GlowMat  = Material("sprites/light_glow02_add")
    local WireMat  = Material("cable/cable2")
    local LaserMat = Material("cable/redlaser")
    local BoltMat  = Material("effects/tool_tracer")

    -- Invisible override used ONLY while engine draws stock c_357.mdl so bones animate
    -- cleanly without drawing a single pixel or depth value of the stock revolver!
    local InvisMat = CreateMaterial("mcpd_taser_invis_override_v1", "UnlitGeneric", {
        ["$basetexture"] = "color/white",
        ["$alpha"]       = "0",
        ["$translucent"] = "1",
    })

    local TaserMat = CreateMaterial("mcpd_taser_sculpt_opaque_v1", "UnlitGeneric", {
        ["$basetexture"] = "color/white",
        ["$vertexcolor"] = "1",
        ["$nocull"]      = "1",
    })

    surface.CreateFont("MCPD_Taser_CIDBig", {
        font      = "Consolas",
        size      = 34,
        weight    = 900,
        antialias = true,
    })
    surface.CreateFont("MCPD_Taser_CIDSmall", {
        font      = "Consolas",
        size      = 13,
        weight    = 800,
        antialias = true,
    })
    surface.CreateFont("MCPD_Taser_HUDFont", {
        font      = "Verdana",
        size      = 12,
        weight    = 900,
        antialias = true,
    })
    surface.CreateFont("MCPD_Taser_SideStencil", {
        font      = "Trebuchet MS",
        size      = 42,
        weight    = 900,
        italic    = true,
        antialias = true,
    })

    -- Client-side live prong & AFID confetti state
    local CLIENT_PRONGS   = {} -- [wep] = { [1]=bayData, [2]=bayData }
    local CLIENT_CONFETTI = {} -- Floating yellow-white AFID tags!

    net.Receive("MCPD_Taser_Prongs", function()
        local wep = net.ReadEntity()
        local bays = {}
        for b = 1, 2 do
            local valid = net.ReadBool()
            if valid then
                bays[b] = {
                    attached     = true,
                    ent          = net.ReadEntity(),
                    boneA        = net.ReadInt(10),
                    lposA        = net.ReadVector(),
                    lnormA       = net.ReadVector(),
                    boneB        = net.ReadInt(10),
                    lposB        = net.ReadVector(),
                    lnormB       = net.ReadVector(),
                    shockEnd     = net.ReadFloat(),
                    reShocksLeft = net.ReadUInt(4),
                }
            end
        end
        if IsValid(wep) then
            CLIENT_PRONGS[wep] = bays
        end
    end)

    net.Receive("MCPD_Taser_BurstFX", function()
        local wep    = net.ReadEntity()
        local kind   = net.ReadUInt(4)
        local bayNum = net.ReadUInt(3)
        if not IsValid(wep) then return end

        local owner = wep:GetOwner()
        local origin, dir
        if IsValid(owner) then
            origin = owner:GetShootPos() + owner:GetAimVector() * 18 + owner:EyeAngles():Right() * 4 - owner:EyeAngles():Up() * 4
            dir    = owner:GetAimVector()
        else
            origin = wep:GetPos()
            dir    = wep:GetForward()
        end

        -- Real-life Axon AFID (Anti-Felon Identification) tiny yellow-white confetti burst!
        if kind == 1 then
            local now = CurTime()
            for i = 1, 14 do
                local vel = dir * math.Rand(45, 130) + Vector(math.Rand(-45, 45), math.Rand(-45, 45), math.Rand(-10, 45))
                CLIENT_CONFETTI[#CLIENT_CONFETTI + 1] = {
                    pos   = origin + Vector(math.Rand(-2, 2), math.Rand(-2, 2), math.Rand(-2, 2)),
                    vel   = vel,
                    ang   = Angle(math.random(0, 360), math.random(0, 360), math.random(0, 360)),
                    spin  = Angle(math.Rand(-260, 260), math.Rand(-260, 260), math.Rand(-260, 260)),
                    born  = now,
                    life  = math.Rand(1.8, 3.2),
                    col   = (i % 3 == 0) and Color(255, 245, 200) or Color(255, 212, 28),
                }
            end
            wep._ClientFlashUntil = now + 0.14
            wep._ClientFlashBay   = bayNum
        end
    end)

    -- ------------------------------------------------------------------------
    -- PROCEDURAL 3D MCPD TASER PRO 7 IMESH BUILDER (TASER 7 CQ SILHOUETTE!)
    -- Taser-local coordinate system (mapped cleanly onto c_357 Python bone):
    --   +X = Forward out muzzle (-4.30 rear CID .. +6.28 open-C yellow shroud .. +6.32 2x2 cartridges)
    --   +Y = Left side of TASER (visible in first-person); -Y = Right side; Y = 0 centerline
    --   +Z = Up (-5.32 black battery base .. -1.68 chin cradle .. +2.04 top shroud .. +2.26 front sight)
    -- ------------------------------------------------------------------------
    local TASER_MESHES = nil

    local function BuildTaserMeshes()
        local PAL = {
            yellow       = { 246, 206,  22 }, -- Iconic High-Visibility Safety Yellow polymer (TASER 7 CQ tone!)
            yellowShade  = { 216, 174,  12 }, -- Molded yellow ribs, chin cradle channels & grip stipple frame
            yellowStip   = { 230, 188,  16 }, -- Diamond-textured bright yellow upper grip insert
            charcoal     = {  36,  40,  46 }, -- Matte charcoal-black upper rear spine & detachable lower battery pack
            charcoalDark = {  22,  25,  30 }, -- Recessed battery seams, trigger recess, rear CID bezel
            gripStipple  = {  18,  20,  25 }, -- Textured black rubber ARC switch pad & ribbed trigger
            trimBlack    = {  30,  34,  40 }, -- Front spark bridge, top vent pad, winged thumb safety lever
            cartBlack    = {  24,  27,  32 }, -- Matte-black 2x2 stacked dual-bay cartridge body
            cartCap      = {  38,  42,  48 }, -- Circular matte-black blast cap faces & beveled rims
            cartTab      = {  48,  52,  60 }, -- Subtle chamfer ridges on stacked cartridge pods
            bayHollow    = {   7,   8,  10 }, -- Deep hollow spent circular bore after firing
            brassPin     = { 206, 166,  68 }, -- Exposed internal brass high-voltage contact pins
            steelElec    = { 176, 186, 202 }, -- Front stainless steel spark-gap arc electrodes
            laserRed     = { 255,  42,  42 }, -- Top RED laser emitter lens
            laserGreen   = {  48, 255, 118 }, -- Bottom GREEN dual-laser emitter lens
            armedRed     = { 255,  36,  36 }, -- Subtle red ARMED indicator dot
            sightDot     = { 255, 250, 235 }, -- High-contrast white iron sight dots
            cidGlass     = {  10,  14,  18 }, -- Rear CID OLED glass backing
            prongYellow  = { 255, 212,  22 }, -- Bright yellow barbed TASER dart shroud
            prongSteel   = { 210, 218, 230 }, -- Stainless barbed metal probe dart
        }

        local KEY_DIR  = Vector(0.32, 0.56, 0.76):GetNormalized()
        local FILL_DIR = Vector(-0.52, -0.46, 0.42):GetNormalized()
        local VIEW_DIR = Vector(-0.64, 0.44, 0.40):GetNormalized()
        local HALF_KEY = (KEY_DIR + VIEW_DIR):GetNormalized()

        local function ShadeVert(col, norm, specBoost, emissive)
            if emissive then
                return col[1], col[2], col[3], 255
            end
            local n = norm:GetNormalized()
            local d1 = math.Clamp(n:Dot(KEY_DIR) * 0.5 + 0.5, 0, 1)
            local d2 = math.max(0, n:Dot(FILL_DIR)) * 0.28
            local upLift = math.max(0, n.z) * 0.14
            local botBounce = math.max(0, -n.z) * 0.12
            local spec = 0
            if specBoost and specBoost > 0 then
                spec = math.pow(math.max(0, n:Dot(HALF_KEY)), 18) * specBoost
            end
            local mul = 0.46 + math.pow(d1, 1.12) * 0.56 + d2 + upLift + botBounce
            local r = math.Clamp(math.floor(col[1] * mul + spec * 210), 0, 255)
            local g = math.Clamp(math.floor(col[2] * mul + spec * 218), 0, 255)
            local b = math.Clamp(math.floor(col[3] * mul + spec * 228), 0, 255)
            return r, g, b, 255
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

        local function AddChamferBox(tris, x0, x1, y0, y1, z0, z1, topBy, topBz, botBy, botBz, col, spec)
            local prof = {
                { y0 + botBy, z0 },
                { y1 - botBy, z0 },
                { y1,         z0 + botBz },
                { y1,         z1 - topBz },
                { y1 - topBy, z1 },
                { y0 + topBy, z1 },
                { y0,         z1 - topBz },
                { y0,         z0 + botBz },
            }
            local cy = (y0 + y1) * 0.5
            local cz = (z0 + z1) * 0.5
            local cBack  = Vector(x0, cy, cz)
            local cFront = Vector(x1, cy, cz)
            local nBack  = Vector(-1, 0, 0)
            local nFront = Vector( 1, 0, 0)
            for i = 1, 8 do
                local j = (i % 8) + 1
                local ay, az = prof[i][1], prof[i][2]
                local by, bz = prof[j][1], prof[j][2]
                local dy, dz = by - ay, bz - az
                if (dy * dy + dz * dz) > 1e-6 then
                    local nSide = Vector(0, dz, -dy):GetNormalized()
                    local a0 = Vector(x0, ay, az)
                    local b0 = Vector(x0, by, bz)
                    local b1 = Vector(x1, by, bz)
                    local a1 = Vector(x1, ay, az)
                    PushQuad(tris, a0, b0, b1, a1, nSide, col, spec)
                    PushTri(tris, cBack,  nBack,  b0, nBack,  a0, nBack,  col, spec)
                    PushTri(tris, cFront, nFront, a1, nFront, b1, nFront, col, spec)
                end
            end
        end

        local function AddSlantedPrism(tris, xb0, xb1, xt0, xt1, y0, y1, zb, zt, col, spec)
            local b00 = Vector(xb0, y0, zb) local b10 = Vector(xb1, y0, zb)
            local b11 = Vector(xb1, y1, zb) local b01 = Vector(xb0, y1, zb)
            local t00 = Vector(xt0, y0, zt) local t10 = Vector(xt1, y0, zt)
            local t11 = Vector(xt1, y1, zt) local t01 = Vector(xt0, y1, zt)
            local dz = zt - zb
            local nRear  = Vector(-dz, 0, (xt0 - xb0)):GetNormalized()
            local nFront = Vector( dz, 0, -(xt1 - xb1)):GetNormalized()
            PushQuad(tris, t00, t10, t11, t01, Vector(0,  0,  1), col, spec)
            PushQuad(tris, b01, b11, b10, b00, Vector(0,  0, -1), col, spec)
            PushQuad(tris, b01, t01, t11, b11, Vector(0,  1,  0), col, spec)
            PushQuad(tris, b10, t10, t00, b00, Vector(0, -1,  0), col, spec)
            PushQuad(tris, b00, b01, t01, t00, nRear,             col, spec)
            PushQuad(tris, b11, b10, t10, t11, nFront,            col, spec)
        end

        local function AddCylX(tris, x0, x1, cy, cz, r0, r1, sides, cap0, cap1, col, spec, emissive)
            local dx = x1 - x0
            local dr = r0 - r1
            local slopeLen = math.sqrt(dx * dx + dr * dr)
            local nxSlope = (slopeLen > 1e-5) and (dr / slopeLen) or 0
            local nrSlope = (slopeLen > 1e-5) and (dx / slopeLen) or 1
            local c0 = Vector(x0, cy, cz)
            local c1 = Vector(x1, cy, cz)
            local n0 = Vector(-1, 0, 0)
            local n1 = Vector( 1, 0, 0)
            for i = 0, sides - 1 do
                local a0 = (i / sides) * math.pi * 2
                local a1 = ((i + 1) / sides) * math.pi * 2
                local ca0, sa0 = math.cos(a0), math.sin(a0)
                local ca1, sa1 = math.cos(a1), math.sin(a1)
                local p00 = Vector(x0, cy + ca0 * r0, cz + sa0 * r0)
                local p01 = Vector(x0, cy + ca1 * r0, cz + sa1 * r0)
                local p10 = Vector(x1, cy + ca0 * r1, cz + sa0 * r1)
                local p11 = Vector(x1, cy + ca1 * r1, cz + sa1 * r1)
                local na  = Vector(nxSlope, ca0 * nrSlope, sa0 * nrSlope):GetNormalized()
                local nb  = Vector(nxSlope, ca1 * nrSlope, sa1 * nrSlope):GetNormalized()
                PushTri(tris, p00, na, p01, nb, p11, nb, col, spec, emissive)
                PushTri(tris, p00, na, p11, nb, p10, na, col, spec, emissive)
                if cap0 then PushTri(tris, c0, n0, p01, n0, p00, n0, col, spec, emissive) end
                if cap1 then PushTri(tris, c1, n1, p10, n1, p11, n1, col, spec, emissive) end
            end
        end

        -- ====================================================================
        -- 1. MAIN MCPD TASER PRO 7 (TASER 7 CQ SILHOUETTE — READY OR NOT STYLE!)
        -- ====================================================================
        local bodyTris = {}

        -- 1A. CHUNKY HIGH-VIS SAFETY-YELLOW FRONT & MID HOUSING (TALL MODERN PROFILE!)
        -- Solid yellow mid-body behind the open front cartridge bay (-0.35 -> +3.75)
        -- Tight lower chamfer (0.14) keeps the entire lower side bezel flat at y = +/-1.04 down to z = -1.34 for crisp branding!
        AddChamferBox(bodyTris, -0.35, 3.75, -1.04, 1.04, -1.48, 2.00, 0.24, 0.22, 0.14, 0.14, PAL.yellow, 0.24)
        -- Tapered yellow upper-front deck stepping cleanly over the top cartridge (+3.75 -> +6.28)
        AddChamferBox(bodyTris,  3.75, 6.28,  0.74, 1.04,  1.34, 2.04, 0.14, 0.14, 0.10, 0.10, PAL.yellow, 0.26) -- Left upper wing
        AddChamferBox(bodyTris,  3.75, 6.28, -1.04, -0.74, 1.34, 2.04, 0.14, 0.14, 0.10, 0.10, PAL.yellow, 0.26) -- Right upper wing
        AddBox(bodyTris,         3.75, 4.72, -0.86,  0.86, 1.66, 2.04, PAL.yellow, 0.24)                         -- Top front bridge behind wings
        -- Angled yellow top-front sight hood right behind the black center spark bridge
        AddSlantedPrism(bodyTris, 3.85, 4.78, 4.18, 4.72, -0.44, 0.44, 2.00, 2.24, PAL.yellow, 0.26)
        -- Black notched center top spark-bridge / front sight block nestled cleanly between the yellow wings!
        AddBox(bodyTris, 4.70, 6.18, -0.36, 0.36, 1.72, 2.18, PAL.trimBlack, 0.24)
        AddBox(bodyTris, 4.95, 5.88, -0.14, 0.14, 2.14, 2.26, PAL.trimBlack, 0.24)
        AddBox(bodyTris, 4.92, 4.98, -0.08, 0.08, 2.16, 2.24, PAL.sightDot,  0, true) -- Front white sight dot!
        -- Matte-black textured oval top vent/status pad midway along top of yellow housing!
        AddChamferBox(bodyTris, 1.38, 2.74, -0.46, 0.46, 1.98, 2.08, 0.12, 0.04, 0.04, 0.04, PAL.trimBlack, 0.16)

        -- 1B. ICONIC OPEN-C FRONT YELLOW CHIN CRADLE & LOWER CHEEKS (EXPOSES 2x2 BLACK CARTRIDGES!)
        -- Sweeping angled lower yellow chin floor underneath bottom black cartridge (+2.40 -> +6.24)
        AddChamferBox(bodyTris, 2.40, 6.24, -1.00, 1.00, -1.68, -1.24, 0.14, 0.10, 0.24, 0.22, PAL.yellow, 0.24)
        -- Lower curved yellow front side cheeks hugging bottom of front C-opening (+3.70 -> +6.18)
        AddSlantedPrism(bodyTris, 3.70, 6.18, 3.70, 4.35,  0.84,  1.04, -1.50, -0.35, PAL.yellow, 0.24) -- Left lower cheek
        AddSlantedPrism(bodyTris, 3.70, 6.18, 3.70, 4.35, -1.04, -0.84, -1.50, -0.35, PAL.yellow, 0.24) -- Right lower cheek
        -- Front vertical curled yellow lip tips at very bottom-front corners (+5.78 -> +6.26)
        AddBox(bodyTris, 5.78, 6.26,  0.76,  1.02, -1.52, -0.68, PAL.yellow, 0.26)
        AddBox(bodyTris, 5.78, 6.26, -1.02, -0.76, -1.52, -0.68, PAL.yellow, 0.26)
        -- 5 molded yellow horizontal interior ribs inside the lower chin cradle (matching the Ready or Not photo!)
        for ri = 0, 4 do
            local rx = 4.10 + ri * 0.38
            AddBox(bodyTris, rx, rx + 0.18, -0.84, 0.84, -1.28, -1.16, PAL.yellowShade, 0.16)
        end

        -- Internal dark recessed bay wall & gleaming brass contact pins (revealed cleanly on reload!)
        AddBox(bodyTris, 3.72, 3.92, -0.88, 0.88, -1.22, 1.72, PAL.bayHollow, 0.08)
        AddBox(bodyTris, 3.78, 4.10, -0.86, 0.86,  0.18, 0.42, PAL.trimBlack, 0.18) -- Horizontal shelf between Bay 1 & Bay 2!
        AddCylX(bodyTris, 3.88, 4.32,  0.42,  1.04, 0.09, 0.08, 8, false, true, PAL.brassPin, 0.58)
        AddCylX(bodyTris, 3.88, 4.32, -0.42,  1.04, 0.09, 0.08, 8, false, true, PAL.brassPin, 0.58)
        AddCylX(bodyTris, 3.88, 4.32,  0.42, -0.44, 0.09, 0.08, 8, false, true, PAL.brassPin, 0.58)
        AddCylX(bodyTris, 3.88, 4.32, -0.42, -0.44, 0.09, 0.08, 8, false, true, PAL.brassPin, 0.58)
        -- Front upper twin stainless spark-gap arc electrodes + concealed dual laser emitters!
        AddBox(bodyTris, 6.12, 6.38,  0.42,  0.56, 1.74, 1.94, PAL.steelElec, 0.62)
        AddBox(bodyTris, 6.12, 6.38, -0.56, -0.42, 1.74, 1.94, PAL.steelElec, 0.62)
        AddCylX(bodyTris, 6.18, 6.28,  0.22, -1.46, 0.10, 0.10, 10, false, true, PAL.laserRed,   0, true)
        AddCylX(bodyTris, 6.18, 6.28, -0.22, -1.46, 0.10, 0.10, 10, false, true, PAL.laserGreen, 0, true)

        -- 1C. SIGNATURE ROUNDED-TRIANGULAR BLACK TEXTURED ARC SWITCH PAD (BOTH SIDES!)
        -- Molded raised yellow surround collar right above rear of lower chin
        AddSlantedPrism(bodyTris, -0.28, 1.24,  0.04, 1.18,  0.96,  1.10, -1.04,  0.08, PAL.yellowShade, 0.22)
        AddSlantedPrism(bodyTris, -0.28, 1.24,  0.04, 1.18, -1.10, -0.96, -1.04,  0.08, PAL.yellowShade, 0.22)
        -- Matte-black textured triangular ARC pad nestled cleanly inside yellow collar
        AddSlantedPrism(bodyTris, -0.14, 1.12,  0.14, 1.06,  1.06,  1.15, -0.92, -0.04, PAL.gripStipple, 0.14)
        AddSlantedPrism(bodyTris, -0.14, 1.12,  0.14, 1.06, -1.15, -1.06, -0.92, -0.04, PAL.gripStipple, 0.14)

        -- 1D. MATTE CHARCOAL-BLACK UPPER REAR SPINE (SLEEK TWO-TONE BREAK!)
        AddChamferBox(bodyTris, -4.18, -0.20, -0.84, 0.84, 0.74, 2.00, 0.20, 0.18, 0.12, 0.12, PAL.charcoal, 0.24)
        -- Angled diagonal black transition fairing meeting the yellow front housing seamlessly
        AddSlantedPrism(bodyTris, -0.60, 0.15, -0.20, 0.45, -0.92, 0.92, 0.72, 1.98, PAL.charcoal, 0.22)
        -- Rear hooded CID (Central Information Display) OLED bezel facing shooter (-X face)
        AddChamferBox(bodyTris, -4.28, -3.90, -0.72, 0.72, 0.82, 1.92, 0.12, 0.12, 0.10, 0.10, PAL.charcoalDark, 0.18)
        AddBox(bodyTris, -4.30, -4.22, -0.58, 0.58, 0.94, 1.82, PAL.cidGlass, 0.35)
        -- Low-profile rear U-notch iron sight integrated cleanly on top of black rear deck
        AddBox(bodyTris, -3.65, -2.95,  0.16,  0.46, 1.98, 2.18, PAL.trimBlack, 0.24)
        AddBox(bodyTris, -3.65, -2.95, -0.46, -0.16, 1.98, 2.18, PAL.trimBlack, 0.24)
        AddBox(bodyTris, -3.68, -3.62,  0.22,  0.38, 2.03, 2.14, PAL.sightDot,  0, true)
        AddBox(bodyTris, -3.68, -3.62, -0.38, -0.22, 2.03, 2.14, PAL.sightDot,  0, true)

        -- 1E. INTEGRATED HORIZONTAL YELLOW TRIGGER GUARD & RECESSED BLACK RIBBED TRIGGER
        AddBox(bodyTris, -2.30, -0.15, -0.48, 0.48, -1.36, -0.98, PAL.yellow, 0.22) -- Sleek flush horizontal yellow guard
        AddBox(bodyTris, -1.42, -0.64, -0.22, 0.22, -0.96,  0.64, PAL.gripStipple, 0.16) -- Chunky black trigger blade
        for tz = -0.78, 0.42, 0.30 do
            AddBox(bodyTris, -0.70, -0.56, -0.20, 0.20, tz, tz + 0.12, PAL.charcoal, 0.20) -- Tactile trigger ribs
        end

        -- 1F. ICONIC TWO-TONE GRIP: BRIGHT YELLOW UPPER GRIP + MATTE CHARCOAL-BLACK LOWER BATTERY PACK!
        -- Bright Safety-Yellow Upper Grip (exact TASER 7 CQ photo — hugs c_hands cleanly!)
        AddSlantedPrism(bodyTris, -3.95, -1.78, -3.38, -1.28, -0.66, 0.66, -2.65, 0.86, PAL.yellow, 0.22)
        -- Recessed/beveled bright-yellow diamond-stippled grip side panels on BOTH sides!
        AddSlantedPrism(bodyTris, -3.72, -2.04, -3.24, -1.62,  0.64,  0.72, -2.42, 0.38, PAL.yellowStip, 0.12)
        AddSlantedPrism(bodyTris, -3.72, -2.04, -3.24, -1.62, -0.72, -0.64, -2.42, 0.38, PAL.yellowStip, 0.12)
        for gi = 0, 5 do
            local gz = -2.25 + gi * 0.42
            local gxOff = (gz + 2.65) * 0.15
            AddBox(bodyTris, -3.48 + gxOff, -2.20 + gxOff,  0.70,  0.74, gz, gz + 0.14, PAL.yellowShade, 0.10)
            AddBox(bodyTris, -3.48 + gxOff, -2.20 + gxOff, -0.74, -0.70, gz, gz + 0.14, PAL.yellowShade, 0.10)
        end

        -- Matte Charcoal-Black Detachable Lower Battery Pack (-5.25 -> -2.62, matching the photo 100%!)
        AddSlantedPrism(bodyTris, -4.62, -2.34, -3.96, -1.78, -0.68, 0.68, -5.06, -2.62, PAL.charcoal, 0.22)
        -- Sleek horizontal seam line & recessed side battery latch notch!
        AddSlantedPrism(bodyTris, -4.16, -1.94, -4.08, -1.86, -0.70, 0.70, -3.26, -3.14, PAL.charcoalDark, 0.10)
        AddBox(bodyTris, -3.62, -2.78,  0.64,  0.74, -3.86, -3.54, PAL.charcoalDark, 0.16)
        AddBox(bodyTris, -3.62, -2.78, -0.74, -0.64, -3.86, -3.54, PAL.charcoalDark, 0.16)
        -- Signature angled heel bevel cap at very bottom of black battery pack!
        AddSlantedPrism(bodyTris, -4.40, -2.72, -4.62, -2.36, -0.62, 0.62, -5.32, -5.04, PAL.charcoalDark, 0.18)

        -- 1G. AMBIDEXTROUS MATTE-BLACK WINGED SERRATED THUMB SAFETY LEVER (ABOVE YELLOW GRIP!)
        AddSlantedPrism(bodyTris, -3.15, -2.32, -2.78, -2.14,  0.78,  0.98, 0.62, 1.38, PAL.trimBlack, 0.28) -- Left wing lever
        AddSlantedPrism(bodyTris, -3.15, -2.32, -2.78, -2.14, -0.98, -0.78, 0.62, 1.38, PAL.trimBlack, 0.28) -- Right wing lever
        for si = 0, 2 do
            local sz = 0.78 + si * 0.20
            AddBox(bodyTris, -3.02 + si * 0.12, -2.42 + si * 0.12,  0.96,  1.03, sz, sz + 0.08, PAL.cartTab, 0.34)
            AddBox(bodyTris, -3.02 + si * 0.12, -2.42 + si * 0.12, -1.03, -0.96, sz, sz + 0.08, PAL.cartTab, 0.34)
        end
        -- Subtle red ARMED indicator dot beneath lever
        AddBox(bodyTris, -2.92, -2.72,  0.84,  0.90, 0.42, 0.56, PAL.armedRed, 0, true)
        AddBox(bodyTris, -2.92, -2.72, -0.90, -0.84, 0.42, 0.56, PAL.armedRed, 0, true)

        -- ====================================================================
        -- 2. DETACHABLE 2x2 STACKED MATTE-BLACK TWIN CARTRIDGES (READY OR NOT LOOK!)
        --    Bay 1 = TOP Twin-Cap Black Cartridge (z = +1.04)
        --    Bay 2 = BOTTOM Twin-Cap Black Cartridge (z = -0.44)
        --    Slides straight out & fresh one snaps straight back in on [R] reload!
        -- ====================================================================
        local function BuildCartridgeMesh(bay1Loaded, bay2Loaded)
            local ct = {}

            -- Rear spine bridge linking Top & Bottom cartridges into one crisp reload pack!
            AddBox(ct, 3.88, 4.35, -0.72, 0.72, -0.94, 1.54, PAL.charcoalDark, 0.14)

            local function BuildTwinPod(cz, loaded)
                -- Matte-black octagonal twin-pod outer cartridge casing (x = 4.02 -> 6.18)
                AddChamferBox(ct, 4.02, 6.18, -0.86, 0.86, cz - 0.50, cz + 0.50, 0.16, 0.16, 0.16, 0.16, PAL.cartBlack, 0.22)
                -- Crisp center vertical divider groove between Left & Right circular barrels
                AddBox(ct, 5.10, 6.24, -0.05, 0.05, cz - 0.48, cz + 0.48, PAL.charcoalDark, 0.14)
                -- Side octagonal bevel ribs matching the TASER 7 CQ cartridge profile!
                AddBox(ct, 4.35, 5.95,  0.82,  0.92, cz - 0.28, cz + 0.28, PAL.cartTab, 0.24)
                AddBox(ct, 4.35, 5.95, -0.92, -0.82, cz - 0.28, cz + 0.28, PAL.cartTab, 0.24)

                -- TWO SIDE-BY-SIDE CIRCULAR MATTE-BLACK BLAST CAPS (LEFT +Y=+0.42, RIGHT -Y=-0.42!)
                for _, cy in ipairs({ 0.42, -0.42 }) do
                    -- Raised circular black cartridge barrel rim
                    AddCylX(ct, 6.08, 6.26, cy, cz, 0.39, 0.37, 14, false, true, PAL.cartBlack, 0.24)
                    if loaded then
                        -- Sealed matte-black circular blast cap with crisp inner bevel ring (100% like photo!)
                        AddCylX(ct, 6.22, 6.30, cy, cz, 0.33, 0.31, 14, false, true, PAL.cartCap, 0.28)
                        AddCylX(ct, 6.28, 6.32, cy, cz, 0.26, 0.26, 14, false, true, PAL.cartBlack, 0.18)
                    else
                        -- Spent bay: deep dark hollow circular probe bore!
                        AddCylX(ct, 6.14, 6.30, cy, cz, 0.28, 0.28, 12, false, true, PAL.bayHollow, 0.02)
                    end
                end
            end

            -- BAY 1: TOP Dual-Circular Black Cartridge (z = +1.04)
            BuildTwinPod( 1.04, bay1Loaded)
            -- BAY 2: BOTTOM Dual-Circular Black Cartridge (z = -0.44) — distinct air gap between them!
            BuildTwinPod(-0.44, bay2Loaded)

            return Compile(ct)
        end

        -- ====================================================================
        -- 3. LITTLE YELLOW EMBEDDED TASER PRONG DART (ATTACHED TO TARGET!)
        -- ====================================================================
        local prongTris = {}
        -- Thin stainless barbed steel dart entering the target (-X -> 0)
        AddCylX(prongTris, -0.55, 0.10, 0, 0, 0.055, 0.055, 8, true, false, PAL.prongSteel, 0.65)
        -- Bright high-vis YELLOW polymer prong shroud sticking cleanly out of target (+X)
        AddCylX(prongTris,  0.08, 1.05, 0, 0, 0.18, 0.14, 10, true, true, PAL.prongYellow, 0.25)
        -- Tiny dark black wire crimp collar at back tail of yellow prong
        AddCylX(prongTris,  1.04, 1.24, 0, 0, 0.10, 0.08, 8, false, true, PAL.trimBlack, 0.20)

        return {
            body      = Compile(bodyTris),
            cartFull  = BuildCartridgeMesh(true,  true),  -- Both yellow blast doors sealed!
            cartOne   = BuildCartridgeMesh(false, true),  -- Bay 1 fired, Bay 2 sealed!
            cartEmpty = BuildCartridgeMesh(false, false), -- Both bays spent!
            prong     = Compile(prongTris),
        }
    end

    local function EnsureTaserMeshes()
        if not TASER_MESHES then
            TASER_MESHES = BuildTaserMeshes()
        end
        return TASER_MESHES
    end

    -- Smoothstep easing helper for silky custom reload animation curves
    local function Smooth01(x)
        x = math.Clamp(x, 0, 1)
        return x * x * (3 - 2 * x)
    end

    local function Segment01(t, t0, t1)
        return Smooth01((t - t0) / math.max(0.001, t1 - t0))
    end

    -- Compute exact live Ready-or-Not two-handed reload choreography state (t in [0..1]):
    --   0.00..0.17 : Gun starts pointed forward, lifts UPWARDS in frame as LEFT hand rises to hold it
    --   0.15..0.31 : Held firmly by LEFT hand, Taser slowly turns RIGHT (-42 deg) so front box faces right
    --   0.19..0.32 : RIGHT hand lifts off yellow grip & reaches cleanly onto front black 2x2 cartridge box
    --   0.32..0.46 : RIGHT hand pulls spent black cartridge box straight out off the front (+4.2 units)
    --   0.46..0.56 : RIGHT hand carries spent box cleanly down-right off screen
    --   0.56..0.69 : RIGHT hand returns back onto screen holding a brand-new sealed black cartridge box
    --   0.69..0.79 : RIGHT hand pushes & snaps new black cartridge box straight onto the front of the Taser
    --   0.79..0.90 : RIGHT hand returns smoothly back onto the yellow grip
    --   0.83..1.00 : LEFT hand lowers away & Taser slowly turns back forward to aiming position!
    local function GetReloadAnimState(wep)
        local now    = CurTime()
        local rEnd   = wep:GetReloadEndTime()
        local rStart = wep:GetReloadStartTime()
        if rEnd <= now or rStart <= 0 or rEnd <= rStart then
            return {
                active      = false,
                t           = 0,
                liftUp      = 0,
                turnRight   = 0,
                leftHoldW   = 0,
                rReach      = 0,
                seatKick    = 0,
                isFreshCart = true,
                cartSlideX  = 0,
                cartDropY   = 0,
                cartDropZ   = 0,
            }
        end

        local t = math.Clamp((now - rStart) / (rEnd - rStart), 0, 1)

        -- 1. Lift gun gently upwards & into center-left of screen (NEVER leaves viewport!)
        local liftUp
        if t < 0.17 then
            liftUp = Segment01(t, 0.00, 0.17)
        elseif t < 0.85 then
            liftUp = 1.0
        else
            liftUp = 1.0 - Segment01(t, 0.85, 1.00)
        end

        -- 2. Slow smooth turn to the RIGHT (held by left hand) -> slow return forward!
        local turnRight
        if t < 0.15 then
            turnRight = 0
        elseif t < 0.31 then
            turnRight = Segment01(t, 0.15, 0.31)
        elseif t < 0.82 then
            turnRight = 1.0
        else
            turnRight = 1.0 - Segment01(t, 0.82, 0.99)
        end

        -- 3. LEFT hand comes up smoothly to hold & support the Taser body through the whole swap
        local leftHoldW
        if t < 0.04 then
            leftHoldW = 0
        elseif t < 0.17 then
            leftHoldW = Segment01(t, 0.04, 0.17)
        elseif t < 0.84 then
            leftHoldW = 1.0
        elseif t < 0.97 then
            leftHoldW = 1.0 - Segment01(t, 0.84, 0.97)
        else
            leftHoldW = 0
        end

        -- 4. RIGHT hand lifts off yellow grip -> grabs front black cartridge box -> returns to grip!
        local rReach
        if t < 0.19 then
            rReach = 0
        elseif t < 0.32 then
            rReach = Segment01(t, 0.19, 0.32)
        elseif t < 0.79 then
            rReach = 1.0
        elseif t < 0.90 then
            rReach = 1.0 - Segment01(t, 0.79, 0.90)
        else
            rReach = 0
        end

        -- 5. Subtle tactile seating kick right as the fresh black cartridge box clicks home
        local seatKick = 0
        if t >= 0.77 and t <= 0.84 then
            seatKick = math.sin(((t - 0.77) / 0.07) * math.pi)
        end

        -- 6. Black 2x2 cartridge box slide-out, drop off bottom-right, return fresh, push back in!
        local cartSlideX  = 0
        local cartDropY   = 0 -- Negative = RIGHT side (-Y in Taser space)
        local cartDropZ   = 0 -- Negative = DOWN off bottom-right of screen
        local isFreshCart = (t >= 0.56)

        if t < 0.32 then
            cartSlideX = 0
        elseif t < 0.46 then
            -- Pull spent black cartridge box straight out off the front of the Taser
            cartSlideX = Segment01(t, 0.32, 0.46) * 4.2
        elseif t < 0.56 then
            -- Carry spent black box down-right off screen
            local k    = Segment01(t, 0.46, 0.56)
            cartSlideX = 4.2 - k * 1.4
            cartDropY  = -k * 7.2
            cartDropZ  = -k * 13.5
        elseif t < 0.69 then
            -- Right hand returns back onto screen holding a brand-new black cartridge box!
            local k    = 1.0 - Segment01(t, 0.56, 0.69)
            cartSlideX = 4.2 - k * 1.4
            cartDropY  = -k * 7.2
            cartDropZ  = -k * 13.5
        elseif t < 0.79 then
            -- Push fresh black cartridge box straight back onto the front of the Taser (SNAP!)
            local k    = 1.0 - Segment01(t, 0.69, 0.79)
            cartSlideX = k * 4.2
        else
            cartSlideX = 0
        end

        return {
            active      = true,
            t           = t,
            liftUp      = liftUp,
            turnRight   = turnRight,
            leftHoldW   = leftHoldW,
            rReach      = rReach,
            seatKick    = seatKick,
            isFreshCart = isFreshCart,
            cartSlideX  = cartSlideX,
            cartDropY   = cartDropY,
            cartDropZ   = cartDropZ,
        }
    end

    -- Right-handed transform from c_357.mdl Python (Bone 39) -> Taser-local (X=Fwd, Y=Left, Z=Up)
    -- Rotate FIRST, then Translate in Taser-local coords so the yellow grip tang seats deep & flush
    -- into the player's c_hands palm webbing (right beneath the black rear spine & thumb safety)!
    local VM_TASER_OFFSET = Matrix()
    VM_TASER_OFFSET:Rotate(Angle(-90, 0, -90))
    VM_TASER_OFFSET:Translate(Vector(0.45, 0.00, -1.65))

    -- Build exact live viewmodel Taser matrix pivoting AROUND THE TASER'S OWN BODY CENTER!
    -- Guarantees the Taser NEVER swings off-screen during reload!
    local function BuildReloadTaserMatrix(pyMat, rel)
        local baseMat = pyMat * VM_TASER_OFFSET
        if not rel or not rel.active then
            return baseMat
        end

        local lu   = rel.liftUp
        local tr   = rel.turnRight
        local kick = rel.seatKick

        -- Translate gently into center-left of viewport (+X slightly further for full visibility, +Y left, +Z up)
        local moveMat = Matrix()
        moveMat:Translate(Vector(
            2.10 * lu - 0.55 * kick,
            3.35 * lu,
            1.75 * lu - 0.25 * kick
        ))
        -- Pivot cleanly around Taser body: negative pitch = nose UP (+24 deg), negative yaw = turn RIGHT (-42 deg)!
        moveMat:Rotate(Angle(
            -24.0 * lu - 2.5 * kick,
            -42.0 * tr,
             14.0 * tr
        ))
        return baseMat * moveMat
    end

    -- Worldmodel transform when held in player's ValveBiped.Bip01_R_Hand
    local WM_HAND_OFFSET = Matrix()
    WM_HAND_OFFSET:Translate(Vector(5.15, -1.65, -2.65))
    WM_HAND_OFFSET:Rotate(Angle(0, 0, 180))

    -- Worldmodel transform when dropped on floor (centered inside w_357.mdl physics hull)
    local WM_DROP_OFFSET = Matrix()
    WM_DROP_OFFSET:Translate(Vector(-1.10, 0.00, 0.80))

    -- ------------------------------------------------------------ aiming ([RMB] held)
    local AIM_TIME = 0.18
    -- how far the pistol comes in toward the middle of the screen when aimed (view space: right, up, forward)
    local AIM_SHIFT = { right = -2.3, up = 0.7, forward = 1.4 }
    local AIM_ZOOM  = 0.82


    --- Raise the gun until its own sights sit right in front of the eye: the view model is moved (hands and all) so that
    --- `sight`, a point in the gun's own space, lands on the eye and the gun points exactly where you look.
    local function AimedViewModel(wep, a, pos, ang, sight)
        local LI = wep._AimLI
        if not LI or a <= 0 then return pos, ang end
        local G = Matrix()
        G:Translate(EyePos())
        G:Rotate(ang)
        G:Translate(-sight)
        local V = G * LI
        return LerpVector(a, pos, V:GetTranslation()), LerpAngle(a, ang, V:GetAngles())
    end

    --- remember where the view model sits relative to the gun, so the move above knows what to do
    local function RememberGun(wep, vm, gunMat)
        local inv = gunMat:GetInverseTR() or gunMat:GetInverse()
        if inv then wep._AimLI = inv * vm:GetWorldTransformMatrix() end
    end

    local function AimOf(wep)
        local now = RealTime()
        local dt = math.min(now - (wep.TBMG_AimAt or now), 0.1)
        wep.TBMG_AimAt = now
        local owner = wep:GetOwner()
        local want = IsValid(owner) and owner == LocalPlayer() and owner:KeyDown(IN_ATTACK2) and CurTime() >= wep:GetReloadEndTime()
        wep.TBMG_Aim = math.Approach(wep.TBMG_Aim or 0, want and 1 or 0, dt / AIM_TIME)
        local t = wep.TBMG_Aim
        return t * t * (3 - 2 * t)
    end

    function SWEP:TranslateFOV(fov) return Lerp(AimOf(self), fov, fov * AIM_ZOOM) end
    function SWEP:AdjustMouseSensitivity() return 1 - 0.35 * AimOf(self) end

    local function Ring(x, y, r, segs)
        local step = math.pi * 2 / segs
        for i = 0, segs - 1 do
            surface.DrawLine(x + math.cos(i * step) * r, y + math.sin(i * step) * r,
                x + math.cos((i + 1) * step) * r, y + math.sin((i + 1) * step) * r)
        end
    end

    --- a clean sight: four ticks and a dot; aimed, it tightens into a ring and turns green on a target in reach
    function SWEP:DoDrawCrosshair(x, y)
        local aim = AimOf(self)
        local owner = self:GetOwner()
        local sc = math.Clamp(ScrH() / 720, 0.8, 2.2)
        local col = Color(255, 232, 80, 230)                        -- Taser yellow
        if IsValid(owner) then
            local tr = util.TraceLine({ start = owner:GetShootPos(), endpos = owner:GetShootPos() + owner:GetAimVector() * TASER_MAX_RANGE,
                filter = owner, mask = MASK_SHOT })
            local hit = tr.Entity
            if IsValid(hit) and (hit:IsPlayer() or hit:IsNPC()) then col = Color(110, 255, 150, 240) end   -- in range
        end
        if self:Clip1() <= 0 or CurTime() < self:GetReloadEndTime() then col = Color(255, 110, 80, 230) end

        local gap = math.Round((11 - 6 * aim) * sc)
        local len = math.Round((8 - 3 * aim) * sc)
        for _, c in ipairs({ { Color(0, 0, 0, 150), 1 }, { col, 0 } }) do
            surface.SetDrawColor(c[1])
            local o = c[2]
            surface.DrawRect(x - 1 - o, y - gap - len - o, 2, len + o * 2)          -- up
            surface.DrawRect(x - 1 - o, y + gap - o, 2, len + o * 2)                -- down
            surface.DrawRect(x - gap - len - o, y - 1 - o, len + o * 2, 2)         -- left
            surface.DrawRect(x + gap - o, y - 1 - o, len + o * 2, 2)                -- right
            surface.DrawRect(x - 1 - o, y - 1 - o, 2 + o * 2, 2 + o * 2)            -- dot
        end
        if aim > 0.02 then
            surface.SetDrawColor(col.r, col.g, col.b, math.floor(190 * aim))
            Ring(x, y, math.Round((24 - 8 * aim) * sc), 40)
        end
        return true
    end

    -- Natural lower-right stance + subtle nitrogen shot kick (NO camera-origin pitch fling during reload!)
    function SWEP:GetViewModelPosition(pos, ang)
        local now = CurTime()
        local aim = AimOf(self)
        -- Natural relaxed pistol/Taser viewmodel height (c_357's default magnum stance sits too high!)
        pos = pos
            - ang:Up()      * 1.35
            + ang:Right()   * 0.55
            - ang:Forward() * 0.35

        -- Subtle crisp nitrogen cartridge recoil pulse (authentic TASER pop, NOT magnum ceiling kick!)
        local fireAge = now - self:GetLastFireTime()
        if fireAge >= 0 and fireAge < 0.16 then
            local kick = math.sin((fireAge / 0.16) * math.pi)
            ang:RotateAroundAxis(ang:Right(), 4.8 * kick)
            pos = pos - ang:Forward() * (0.95 * kick) + ang:Up() * (0.35 * kick)
        end

        -- aiming: lift it to the face so the rear notch and front dot line up in front of the eye
        if aim > 0 then
            pos, ang = AimedViewModel(self, aim, pos, ang, Vector(-10.2, 0, 2.18))
        end
        return pos, ang
    end

    function SWEP:ResetViewModelBones(vm)
        if not IsValid(vm) then return end
        local cnt = vm:GetBoneCount()
        if not cnt or cnt <= 0 then return end
        for i = 0, cnt - 1 do
            vm:ManipulateBonePosition(i, vector_origin)
            vm:ManipulateBoneAngles(i, angle_zero)
            vm:ManipulateBoneScale(i, Vector(1, 1, 1))
        end
        self._TaserBonesDirty = false
    end

    -- Draw crackling blue-white electric lightning bolt between two world points!
    local function DrawElectricArc(pStart, pEnd, segments, jitter, width, col)
        render.SetMaterial(BoltMat)
        local prev = pStart
        local dir  = pEnd - pStart
        local right = dir:Angle():Right()
        local up    = dir:Angle():Up()
        for i = 1, segments do
            local frac = i / segments
            local nxt  = LerpVector(frac, pStart, pEnd)
            if i < segments then
                local env = math.sin(frac * math.pi)
                nxt = nxt + right * (math.Rand(-jitter, jitter) * env) + up * (math.Rand(-jitter, jitter) * env)
            end
            render.DrawBeam(prev, nxt, width, 0, 1, col)
            prev = nxt
        end
    end

    -- Render complete 3D MCPD Taser Pro 7 + Detachable 2x2 Black Cartridges + Rear Live CID Screen!
    local function DrawCustomTaser(wep, taserMat, cartMat, isViewModel, isFreshOverride, isReloading)
        local meshes = EnsureTaserMeshes()
        if not meshes then return end

        local now    = CurTime()
        local tPos   = taserMat:GetTranslation()
        local tAng   = taserMat:GetAngles()
        local lc     = render.GetLightColor(tPos)
        local lr     = math.Clamp(0.36 + lc.x * 1.12, 0.36, 1.28)
        local lg     = math.Clamp(0.36 + lc.y * 1.12, 0.36, 1.28)
        local lb     = math.Clamp(0.38 + lc.z * 1.12, 0.38, 1.28)

        -- Select exact black cartridge bay door visual state (sealed yellow doors vs blown open dark bores!)
        local cartMesh
        if isFreshOverride == true then
            cartMesh = meshes.cartFull
        elseif isFreshOverride == false then
            local c = wep:Clip1()
            cartMesh = (c >= 2) and meshes.cartFull or ((c == 1) and meshes.cartOne or meshes.cartEmpty)
        else
            local c = wep:Clip1()
            cartMesh = (c >= 2) and meshes.cartFull or ((c == 1) and meshes.cartOne or meshes.cartEmpty)
        end

        render.SetMaterial(TaserMat)
        render.SetColorModulation(lr, lg, lb)

        -- 1. Main Safety-Yellow MCPD Taser Pro 7 Chassis, Charcoal Rear Spine, Grip, Battery Pack & Brass Pins
        cam.PushModelMatrix(taserMat)
            meshes.body:Draw()
        cam.PopModelMatrix()

        -- 2. Detachable Matte-Black 2x2 Stacked Dual-Bay Cartridges (moves smoothly in player's hand during reload!)
        if cartMat then
            cam.PushModelMatrix(cartMat)
                cartMesh:Draw()
            cam.PopModelMatrix()
        end

        render.SetColorModulation(1, 1, 1)

        -- 2B. CRISP SIDE BRANDING ON BOTH YELLOW LOWER BEZELS: "MCPD TASER PRO 7"!
        --     Left (+Y):  Angle(0, 180, 90) -> Forward=-X (reads L->R from muzzle to rear), Right=-Z (down), Up=+Y (outward)
        --     Right (-Y): Angle(0,   0, 90) -> Forward=+X (reads L->R from rear to muzzle), Right=-Z (down), Up=-Y (outward)
        local lPos, lAng = LocalToWorld(Vector(3.10,  1.09, -1.06), Angle(0, 180, 90), tPos, tAng)
        cam.Start3D2D(lPos, lAng, 0.0082)
            draw.SimpleText("MCPD TASER PRO 7", "MCPD_Taser_SideStencil", 0, 0, Color(42, 46, 52, 242), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        cam.End3D2D()

        local rPos, rAng = LocalToWorld(Vector(3.10, -1.09, -1.06), Angle(0, 0, 90), tPos, tAng)
        cam.Start3D2D(rPos, rAng, 0.0082)
            draw.SimpleText("MCPD TASER PRO 7", "MCPD_Taser_SideStencil", 0, 0, Color(42, 46, 52, 242), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        cam.End3D2D()

        -- 3. LIVE REAR CID (CENTRAL INFORMATION DISPLAY) DIGITAL OLED SCREEN IN FIRST-PERSON!
        if isViewModel then
            local cidPos, cidAng = LocalToWorld(Vector(-4.31, 0.00, 1.38), Angle(0, -90, 90), tPos, tAng)

            cam.Start3D2D(cidPos, cidAng, 0.0145)
                -- Dark OLED background
                surface.SetDrawColor(8, 13, 18, 250)
                surface.DrawRect(-38, -30, 76, 60)

                local b1       = wep:GetBay1State()
                local b2       = wep:GetBay2State()
                local clips    = wep:Clip1()
                local shockRem = wep:GetShockEndTime() - now
                local warnRem  = wep:GetWarnArcEndTime() - now
                local pulsing  = (math.floor(now * 8) % 2) == 0

                -- Bay 1 (Left) & Bay 2 (Right) live status bars!
                local function BayCol(st)
                    if st == 0 then return Color(46, 240, 96) end
                    if st == 1 then return pulsing and Color(80, 225, 255) or Color(30, 155, 220) end
                    return Color(185, 38, 38)
                end
                surface.SetDrawColor(BayCol(b1))
                surface.DrawRect(-33, -24, 9, 40)
                surface.SetDrawColor(BayCol(b2))
                surface.DrawRect(24, -24, 9, 40)

                -- Center OLED readout: Live 5..4..3..2..1 shock countdown, ARC, SWAP, or shots remaining!
                if isReloading then
                    draw.SimpleText("LOAD", "MCPD_Taser_CIDSmall", 0, -4, Color(255, 214, 38), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                elseif shockRem > 0 then
                    local sec = math.Clamp(math.ceil(shockRem), 1, 5)
                    draw.SimpleText(tostring(sec), "MCPD_Taser_CIDBig", 0, -4, pulsing and Color(110, 238, 255) or Color(255, 235, 80), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                elseif warnRem > 0 then
                    draw.SimpleText("ARC", "MCPD_Taser_CIDSmall", 0, -4, Color(120, 238, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                elseif clips <= 0 and wep:GetReShocksAvail() <= 0 then
                    draw.SimpleText("0", "MCPD_Taser_CIDBig", 0, -4, pulsing and Color(255, 65, 65) or Color(160, 35, 35), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                else
                    draw.SimpleText(tostring(clips), "MCPD_Taser_CIDBig", 0, -4, Color(248, 222, 46), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                end

                -- Tiny green battery indicator bar along bottom of OLED
                surface.SetDrawColor(48, 232, 108, 235)
                surface.DrawRect(-20, 21, 34, 4)
                surface.SetDrawColor(48, 232, 108, 70)
                surface.DrawOutlinedRect(-21, 20, 42, 6, 1)
            cam.End3D2D()
        end

        -- 4. CRACKLING FRONT SPARK-GAP ELECTRIC ARCS (On Warning Arc, Active Shock, or Fire!)
        local sparking = (now < wep:GetWarnArcEndTime()) or (now < (wep._ClientFlashUntil or 0))
        if sparking and not isReloading then
            local eL = LocalToWorld(Vector(6.36,  0.49, 1.84), angle_zero, tPos, tAng)
            local eR = LocalToWorld(Vector(6.36, -0.49, 1.84), angle_zero, tPos, tAng)
            DrawElectricArc(eL, eR, 5, 0.24, isViewModel and 0.22 or 0.55, Color(150, 235, 255, 255))
            DrawElectricArc(eL, eR, 4, 0.14, isViewModel and 0.12 or 0.30, Color(255, 255, 255, 255))
            render.SetMaterial(GlowMat)
            local mid = (eL + eR) * 0.5
            local gs  = isViewModel and math.Rand(3.2, 5.4) or math.Rand(8, 13)
            render.DrawSprite(mid, gs, gs, Color(145, 230, 255, 210))
        end

        -- 5. MCPD TASER PRO 7 DUAL LASERS (Red Top Probe Sight + Green Bottom Probe Sight!)
        if isViewModel and not isReloading and wep:Clip1() > 0 then
            local owner = wep:GetOwner()
            if IsValid(owner) then
                local shootPos = owner:GetShootPos()
                local eyeAng   = owner:EyeAngles()
                local trTop = util.TraceLine({
                    start  = shootPos,
                    endpos = shootPos + eyeAng:Forward() * TASER_MAX_RANGE,
                    filter = { owner, wep },
                    mask   = MASK_SHOT,
                })
                local trBot = util.TraceLine({
                    start  = shootPos,
                    endpos = shootPos + (eyeAng + Angle(5.5, 0, 0)):Forward() * TASER_MAX_RANGE,
                    filter = { owner, wep },
                    mask   = MASK_SHOT,
                })

                -- Subtle tiny glowing diodes on front chin laser emitters
                local diodeR = LocalToWorld(Vector(6.28,  0.22, -1.46), angle_zero, tPos, tAng)
                local diodeG = LocalToWorld(Vector(6.28, -0.22, -1.46), angle_zero, tPos, tAng)
                render.SetMaterial(GlowMat)
                render.DrawSprite(diodeR, 0.75, 0.75, Color(255, 40, 40, 190))
                render.DrawSprite(diodeG, 0.75, 0.75, Color(45, 255, 110, 190))

                -- Store live world laser hit dots so PostDrawTranslucentRenderables renders crisp world-space dots!
                wep._LaserDotTop = trTop.Hit and (trTop.HitPos + trTop.HitNormal * 0.6) or nil
                wep._LaserDotBot = trBot.Hit and (trBot.HitPos + trBot.HitNormal * 0.6) or nil
            end
        else
            wep._LaserDotTop = nil
            wep._LaserDotBot = nil
        end
    end

    -- Helper: Closed-loop clavicle-space hand IK solver (lands targetBone dead-on desiredWorld!)
    local function SolveArmToWorld(vm, clavBone, upBone, gripBone, desiredWorld)
        vm:SetupBones()
        local clavMat = vm:GetBoneMatrix(clavBone)
        local gripMat = vm:GetBoneMatrix(gripBone)
        if not clavMat or not gripMat then return end

        local clavPos    = clavMat:GetTranslation()
        local clavAng    = clavMat:GetAngles()
        local worldDelta = desiredWorld - gripMat:GetTranslation()
        local localDelta = WorldToLocal(clavPos + worldDelta, angle_zero, clavPos, clavAng)
        vm:ManipulateBonePosition(upBone, localDelta)
        vm:SetupBones()

        -- One-pass residual refinement guarantees sub-millimeter precision on every frame
        local checkMat = vm:GetBoneMatrix(gripBone)
        if checkMat then
            local errWorld = desiredWorld - checkMat:GetTranslation()
            if errWorld:LengthSqr() > 0.09 then
                local fixLocal = WorldToLocal(clavPos + errWorld, angle_zero, clavPos, clavAng)
                vm:ManipulateBonePosition(upBone, localDelta + fixLocal)
                vm:SetupBones()
            end
        end
    end

    -- 1. PreDrawViewModel: Pose BOTH c_hands arms cleanly for our Ready-or-Not reload:
    --      • LEFT hand rises to cradle & hold the Taser while it lifts up & turns right!
    --      • RIGHT hand lifts off the grip, pulls out spent black box, drops it off-screen,
    --        returns with fresh black box, snaps it onto the front, and returns to the grip!
    function SWEP:PreDrawViewModel(vm, wep, ply)
        if IsValid(vm) then
            local rel = GetReloadAnimState(self)
            if rel.active then
                self._TaserBonesDirty = true

                local pyBone    = vm:LookupBone("Python")
                local lClavBone = vm:LookupBone("ValveBiped.Bip01_L_Clavicle")
                local lUpBone   = vm:LookupBone("ValveBiped.Bip01_L_UpperArm")
                local lForeBone = vm:LookupBone("ValveBiped.Bip01_L_Forearm")
                local lHandBone = vm:LookupBone("ValveBiped.Bip01_L_Hand")
                local lGripBone = vm:LookupBone("ValveBiped.Bip01_L_Finger2") or lHandBone

                local rClavBone = vm:LookupBone("ValveBiped.Bip01_R_Clavicle")
                local rUpBone   = vm:LookupBone("ValveBiped.Bip01_R_UpperArm")
                local rForeBone = vm:LookupBone("ValveBiped.Bip01_R_Forearm")
                local rHandBone = vm:LookupBone("ValveBiped.Bip01_R_Hand")
                local rGripBone = vm:LookupBone("ValveBiped.Bip01_R_Finger2") or rHandBone

                if pyBone and lClavBone and lUpBone and lForeBone and lHandBone
                   and rClavBone and rUpBone and rForeBone and rHandBone then

                    -- First measure unmodified ACT_VM_IDLE right-hand grip anchor on the Taser (zero pop!)
                    vm:ManipulateBonePosition(lUpBone, vector_origin)
                    vm:ManipulateBoneAngles(lUpBone,   angle_zero)
                    vm:ManipulateBoneAngles(lForeBone, angle_zero)
                    vm:ManipulateBoneAngles(lHandBone, angle_zero)
                    vm:ManipulateBonePosition(rUpBone, vector_origin)
                    vm:ManipulateBoneAngles(rUpBone,   angle_zero)
                    vm:ManipulateBoneAngles(rForeBone, angle_zero)
                    vm:ManipulateBoneAngles(rHandBone, angle_zero)
                    vm:SetupBones()

                    local pyMat        = vm:GetBoneMatrix(pyBone)
                    local rGripIdleMat = vm:GetBoneMatrix(rGripBone)

                    if pyMat and rGripIdleMat then
                        local idleTaserMat   = pyMat * VM_TASER_OFFSET
                        local rGripIdleLocal = WorldToLocal(
                            rGripIdleMat:GetTranslation(), angle_zero,
                            idleTaserMat:GetTranslation(), idleTaserMat:GetAngles()
                        )

                        local taserMat = BuildReloadTaserMatrix(pyMat, rel)
                        local tPos     = taserMat:GetTranslation()
                        local tAng     = taserMat:GetAngles()

                        -- ------------------------------------------------------------
                        -- A. LEFT HAND: Rises smoothly to cradle & hold the Taser body!
                        -- ------------------------------------------------------------
                        local lw = rel.leftHoldW
                        if lw > 0.001 then
                            local lCurl = math.Clamp((lw - 0.25) / 0.75, 0, 1)
                            vm:ManipulateBoneAngles(lUpBone,   Angle(-10 * lw,  22 * lw,  14 * lw))
                            vm:ManipulateBoneAngles(lForeBone, Angle( 12 * lw, -26 * lw,  18 * lw))
                            vm:ManipulateBoneAngles(lHandBone, Angle( 16 * lw,  12 * lw, -36 * lw))

                            local lfMods = {
                                ["ValveBiped.Bip01_L_Finger0"]  = Angle( 12 * lCurl, -16 * lCurl,  10 * lCurl),
                                ["ValveBiped.Bip01_L_Finger01"] = Angle(  0,         -18 * lCurl,   0),
                                ["ValveBiped.Bip01_L_Finger1"]  = Angle(  4 * lCurl, -34 * lCurl,   0),
                                ["ValveBiped.Bip01_L_Finger11"] = Angle(  0,         -36 * lCurl,   0),
                                ["ValveBiped.Bip01_L_Finger2"]  = Angle(  0,         -40 * lCurl,   0),
                                ["ValveBiped.Bip01_L_Finger21"] = Angle(  0,         -42 * lCurl,   0),
                                ["ValveBiped.Bip01_L_Finger3"]  = Angle( -4 * lCurl, -44 * lCurl,   0),
                                ["ValveBiped.Bip01_L_Finger31"] = Angle(  0,         -44 * lCurl,   0),
                                ["ValveBiped.Bip01_L_Finger4"]  = Angle( -6 * lCurl, -48 * lCurl,   0),
                            }
                            for bName, bAng in pairs(lfMods) do
                                local bi = vm:LookupBone(bName)
                                if bi and bi >= 0 then vm:ManipulateBoneAngles(bi, bAng) end
                            end

                            -- Cradles lower-left of yellow mid-body (leaving grip & front cartridge wide open!)
                            local lStartLocal  = Vector(-2.2, 6.8, -13.0)
                            local lHoldLocal   = Vector( 0.70, 1.38, -1.45)
                            local lTargetLocal = LerpVector(lw, lStartLocal, lHoldLocal)
                            local lDesiredW    = LocalToWorld(lTargetLocal, angle_zero, tPos, tAng)
                            SolveArmToWorld(vm, lClavBone, lUpBone, lGripBone, lDesiredW)
                        end

                        -- ------------------------------------------------------------
                        -- B. RIGHT HAND: Lifts off grip, pulls spent black box off front,
                        --    drops off-screen, brings new box back & snaps it in, then
                        --    returns smoothly back onto the yellow grip!
                        -- ------------------------------------------------------------
                        local rr = rel.rReach
                        local lu = rel.liftUp
                        local tr = rel.turnRight

                        -- Natural wrist follow while on grip (rr=0) -> crisp front-box pinch pose (rr=1)
                        local onGripW = 1.0 - rr
                        vm:ManipulateBoneAngles(rUpBone, Angle(
                            -10 * rr - 6 * lu * onGripW,
                            -18 * rr - 8 * tr * onGripW,
                            -12 * rr
                        ))
                        vm:ManipulateBoneAngles(rForeBone, Angle(
                            -8  * rr,
                             24 * rr,
                            -16 * rr
                        ))
                        vm:ManipulateBoneAngles(rHandBone, Angle(
                            -14 * rr - 14 * lu * onGripW,
                            -22 * rr - 20 * tr * onGripW,
                             34 * rr +  8 * tr * onGripW
                        ))

                        local rPinch = math.Clamp((rr - 0.30) / 0.70, 0, 1)
                        local rfMods = {
                            ["ValveBiped.Bip01_R_Finger0"]  = Angle( 10 * rPinch,  14 * rPinch, -14 * rPinch),
                            ["ValveBiped.Bip01_R_Finger01"] = Angle(  0,          -18 * rPinch,   0),
                            ["ValveBiped.Bip01_R_Finger1"]  = Angle( -4 * rPinch, -24 * rPinch,   0),
                            ["ValveBiped.Bip01_R_Finger11"] = Angle(  0,          -28 * rPinch,   0),
                            ["ValveBiped.Bip01_R_Finger2"]  = Angle(  0,          -32 * rPinch,   0),
                            ["ValveBiped.Bip01_R_Finger21"] = Angle(  0,          -34 * rPinch,   0),
                            ["ValveBiped.Bip01_R_Finger3"]  = Angle(  4 * rPinch, -38 * rPinch,   0),
                            ["ValveBiped.Bip01_R_Finger31"] = Angle(  0,          -38 * rPinch,   0),
                            ["ValveBiped.Bip01_R_Finger4"]  = Angle(  6 * rPinch, -42 * rPinch,   0),
                        }
                        for bName, bAng in pairs(rfMods) do
                            local bi = vm:LookupBone(bName)
                            if bi and bi >= 0 then vm:ManipulateBoneAngles(bi, bAng) end
                        end

                        -- Smooth path: exact yellow grip -> clean outward-up arc -> right side of front black box!
                        local cartGripLocal = Vector(
                            5.35 + rel.cartSlideX,
                           -0.96 + rel.cartDropY,
                            0.25 + rel.cartDropZ
                        )
                        local rTargetLocal = LerpVector(rr, rGripIdleLocal, cartGripLocal)
                        local clearArc     = math.sin(rr * math.pi)
                        rTargetLocal = rTargetLocal + Vector(0.0, -2.4 * clearArc, 2.2 * clearArc)

                        local rDesiredW = LocalToWorld(rTargetLocal, angle_zero, tPos, tAng)
                        SolveArmToWorld(vm, rClavBone, rUpBone, rGripBone, rDesiredW)
                    end
                end
            elseif self._TaserBonesDirty then
                self:ResetViewModelBones(vm)
            end
        end

        -- Hide ONLY stock c_357.mdl invisibly while leaving c_hands completely untouched!
        render.SetBlend(0)
        render.MaterialOverride(InvisMat)
        render.OverrideDepthEnable(true, false)
    end

    -- 2. IMMEDIATELY restore clean render state BEFORE c_hands draw so hands stay 100% normal color!
    hook.Add("PreDrawPlayerHands", "MCPD_Taser_RestoreHandsRender", function(hands, vm, ply, wep)
        if IsValid(wep) and wep:GetClass() == "weapon_mcpd_taser" then
            render.OverrideDepthEnable(false, false)
            render.MaterialOverride(nil)
            render.SetBlend(1)
            render.SetColorModulation(1, 1, 1)
        end
    end)

    -- 3. PostDrawViewModel: Draw our custom sculpted MCPD Taser Pro 7 & animated 2x2 black cartridges!
    function SWEP:PostDrawViewModel(vm, wep, ply)
        render.OverrideDepthEnable(false, false)
        render.MaterialOverride(nil)
        render.SetBlend(1)
        render.SetColorModulation(1, 1, 1)

        if not IsValid(vm) then return end
        local pyBone = vm:LookupBone("Python")
        if not pyBone then return end
        local pyMat = vm:GetBoneMatrix(pyBone)
        if not pyMat then return end

        RememberGun(self, vm, pyMat * VM_TASER_OFFSET)
        local rel      = GetReloadAnimState(self)
        local taserMat = BuildReloadTaserMatrix(pyMat, rel)

        -- Compute detached black 2x2 cartridge box matrix during reload (slides straight out & fresh one snaps in!)
        local cartMat = taserMat
        if rel.active and (math.abs(rel.cartSlideX) > 0.001 or math.abs(rel.cartDropY) > 0.001 or math.abs(rel.cartDropZ) > 0.001) then
            local cOff = Matrix()
            cOff:Translate(Vector(rel.cartSlideX, rel.cartDropY, rel.cartDropZ))
            cartMat = taserMat * cOff
        end

        -- Cache first-person muzzle bay world origins (Bay 1 = TOP stacked cartridge, Bay 2 = BOTTOM stacked cartridge!)
        local tPos, tAng = taserMat:GetTranslation(), taserMat:GetAngles()
        self._VMBay1Pos = LocalToWorld(Vector(6.30, 0.00,  1.04), angle_zero, tPos, tAng)
        self._VMBay2Pos = LocalToWorld(Vector(6.30, 0.00, -0.44), angle_zero, tPos, tAng)
        self._VMLastFrame = FrameNumber()

        DrawCustomTaser(self, taserMat, cartMat, true, rel.active and rel.isFreshCart or nil, rel.active)
    end

    function SWEP:DrawWorldModel()
        local owner = self:GetOwner()
        local taserMat = nil

        if IsValid(owner) then
            local handBone = owner:LookupBone("ValveBiped.Bip01_R_Hand")
            if handBone then
                local handMat = owner:GetBoneMatrix(handBone)
                if handMat then
                    taserMat = handMat * WM_HAND_OFFSET
                end
            end
        end

        if not taserMat then
            local baseMat = Matrix()
            baseMat:Translate(self:GetPos())
            baseMat:Rotate(self:GetAngles())
            taserMat = baseMat * WM_DROP_OFFSET
        end

        local tPos, tAng = taserMat:GetTranslation(), taserMat:GetAngles()
        self._WMBay1Pos = LocalToWorld(Vector(6.30, 0.00,  1.04), angle_zero, tPos, tAng)
        self._WMBay2Pos = LocalToWorld(Vector(6.30, 0.00, -0.44), angle_zero, tPos, tAng)

        DrawCustomTaser(self, taserMat, taserMat, false, nil, CurTime() < self:GetReloadEndTime())
    end

    -- Helper: Resolve live client-side attached yellow prong world position & outward normal
    local function ResolveClientProng(ent, boneId, lpos, lnorm)
        if IsValid(ent) and not ent:IsWorld() then
            if boneId and boneId >= 0 then
                local bPos, bAng = ent:GetBonePosition(boneId)
                if bPos and bAng and bPos ~= ent:GetPos() then
                    local wp = LocalToWorld(lpos, angle_zero, bPos, bAng)
                    local wn = (LocalToWorld(lnorm, angle_zero, bPos, bAng) - bPos):GetNormalized()
                    return wp, wn
                end
            end
            local wp = ent:LocalToWorld(lpos)
            local wn = (ent:LocalToWorld(lnorm) - ent:GetPos()):GetNormalized()
            return wp, wn
        end
        return lpos, (lnorm and lnorm:LengthSqr() > 0.01) and lnorm:GetNormalized() or Vector(0, 0, 1)
    end

    -- Draw curved catenary TASER micro-wire from muzzle bay to embedded yellow prong!
    local function DrawTaserWire(pStart, pEnd, activeShock)
        render.SetMaterial(WireMat)
        local dist  = pStart:Distance(pEnd)
        local sag   = math.Clamp(dist * 0.075, 1.5, 18.0)
        local col   = activeShock and Color(255, 226, 75, 240) or Color(215, 185, 58, 205)
        local segs  = 10
        local prev  = pStart
        local now   = CurTime()

        for i = 1, segs do
            local f   = i / segs
            local pt  = LerpVector(f, pStart, pEnd)
            local arc = math.sin(f * math.pi)
            pt.z = pt.z - sag * arc
            if activeShock then
                pt.x = pt.x + math.sin(now * 68 + i * 2.1) * 0.55 * arc
                pt.y = pt.y + math.cos(now * 64 + i * 2.5) * 0.55 * arc
            end
            render.DrawBeam(prev, pt, 0.32, 0, 1, col)
            prev = pt
        end
    end

    -- Render ALL embedded yellow prongs, taut trailing wires, inter-prong lightning arcs,
    -- dual laser sight dots, and fluttering AFID confetti tags in 3D world space!
    hook.Add("PostDrawTranslucentRenderables", "MCPD_Taser_WorldProngsAndWires", function(bDepth, bSkybox)
        if bSkybox then return end
        local now    = CurTime()
        local lp     = LocalPlayer()
        local meshes = EnsureTaserMeshes()

        -- 1. Embedded Yellow Prongs + Twin Wires + Inter-Prong Electric Arcs!
        for wep, bays in pairs(CLIENT_PRONGS) do
            if not IsValid(wep) then
                CLIENT_PRONGS[wep] = nil
            else
                local owner = wep:GetOwner()
                local isLocalFP = IsValid(owner) and owner == lp and not lp:ShouldDrawLocalPlayer() and lp:GetActiveWeapon() == wep
                for b = 1, 2 do
                    local bay = bays[b]
                    if bay and bay.attached then
                        local pA, nA = ResolveClientProng(bay.ent, bay.boneA, bay.lposA, bay.lnormA)
                        local pB, nB = ResolveClientProng(bay.ent, bay.boneB, bay.lposB, bay.lnormB)
                        local shocking = now < (bay.shockEnd or 0)

                        -- Draw both bright YELLOW barbed prongs physically embedded on the target!
                        if meshes and meshes.prong then
                            render.SetMaterial(TaserMat)
                            render.SetColorModulation(1, 1, 1)
                            for _, pr in ipairs({ { pA, nA }, { pB, nB } }) do
                                local pm = Matrix()
                                pm:Translate(pr[1])
                                pm:Rotate(pr[2]:Angle())
                                cam.PushModelMatrix(pm)
                                    meshes.prong:Draw()
                                cam.PopModelMatrix()
                            end
                        end

                        -- Compute wire start point cleanly from TASER muzzle (Bay 1 = TOP stacked cartridge, Bay 2 = BOTTOM stacked cartridge!)
                        local wireOrigin
                        if isLocalFP then
                            local eyePos    = owner:EyePos()
                            local eyeAng    = owner:EyeAngles()
                            local vertShift = (b == 1) and -3.3 or -4.6
                            wireOrigin = eyePos + eyeAng:Forward() * 14.5 + eyeAng:Right() * 4.2 + eyeAng:Up() * vertShift
                        elseif b == 1 and wep._WMBay1Pos then
                            wireOrigin = wep._WMBay1Pos
                        elseif b == 2 and wep._WMBay2Pos then
                            wireOrigin = wep._WMBay2Pos
                        elseif IsValid(owner) then
                            wireOrigin = owner:GetShootPos() + owner:GetAimVector() * 16 - Vector(0, 0, 6)
                        else
                            wireOrigin = wep:GetPos()
                        end

                        -- Draw both insulated micro-wires connecting TASER directly to both yellow prongs!
                        local tailA = pA + nA * 1.15
                        local tailB = pB + nB * 1.15
                        DrawTaserWire(wireOrigin + Vector(0, 0, 0.35), tailA, shocking)
                        DrawTaserWire(wireOrigin - Vector(0, 0, 0.35), tailB, shocking)

                        -- During active NMI shock: jagged electric lightning jumping between both embedded yellow prongs!
                        if shocking then
                            DrawElectricArc(pA + nA * 0.4, pB + nB * 0.4, 6, 1.35, 1.15, Color(125, 225, 255, 245))
                            DrawElectricArc(pA + nA * 0.4, pB + nB * 0.4, 5, 0.75, 0.55, Color(255, 255, 255, 255))
                            render.SetMaterial(GlowMat)
                            local s = math.Rand(4.5, 8.5)
                            render.DrawSprite(pA + nA * 0.45, s, s, Color(145, 235, 255, 215))
                            render.DrawSprite(pB + nB * 0.45, s, s, Color(145, 235, 255, 215))
                        end
                    end
                end
            end
        end

        -- 2. Active Dual Laser Targeting Dots (RED top probe + GREEN bottom probe!)
        if IsValid(lp) then
            local active = lp:GetActiveWeapon()
            if IsValid(active) and active:GetClass() == "weapon_mcpd_taser" then
                render.SetMaterial(GlowMat)
                if active._LaserDotTop then
                    render.DrawSprite(active._LaserDotTop, 3.8, 3.8, Color(255, 36, 36, 240))
                    render.DrawSprite(active._LaserDotTop, 1.6, 1.6, Color(255, 215, 215, 255))
                end
                if active._LaserDotBot then
                    render.DrawSprite(active._LaserDotBot, 3.8, 3.8, Color(42, 255, 112, 240))
                    render.DrawSprite(active._LaserDotBot, 1.6, 1.6, Color(220, 255, 232, 255))
                end
            end
        end

        -- 3. Fluttering Yellow-White Axon AFID Confetti Tags!
        if #CLIENT_CONFETTI > 0 then
            local ft = math.Clamp(FrameTime(), 0.001, 0.05)
            render.SetMaterial(TaserMat)
            for i = #CLIENT_CONFETTI, 1, -1 do
                local cf = CLIENT_CONFETTI[i]
                if now - cf.born >= cf.life then
                    table.remove(CLIENT_CONFETTI, i)
                else
                    cf.vel = cf.vel * math.max(0, 1 - ft * 2.8)
                    cf.vel.z = math.max(cf.vel.z - 42 * ft, -26)
                    cf.pos = cf.pos + (cf.vel + Vector(math.sin(now * 9 + i) * 14, math.cos(now * 8 + i) * 14, 0)) * ft
                    cf.ang = cf.ang + cf.spin * ft
                    render.DrawBox(cf.pos, cf.ang, Vector(-0.32, -0.18, -0.02), Vector(0.32, 0.18, 0.02), cf.col)
                end
            end
        end
    end)

    -- Electric shock screen overlay if LocalPlayer is currently being tased!
    hook.Add("HUDPaint", "MCPD_Taser_LocalShockOverlay", function()
        local lp = LocalPlayer()
        if not IsValid(lp) then return end
        local tUntil = lp:GetNWFloat("MCPD_TasedUntil", 0)
        if CurTime() >= tUntil then return end

        local sw, sh = ScrW(), ScrH()
        local pulse  = 0.5 + 0.5 * math.sin(CurTime() * 48)
        surface.SetDrawColor(95, 210, 255, math.floor(32 + pulse * 48))
        surface.DrawRect(0, 0, sw, sh)
        draw.SimpleText("⚡ ELECTROCUTED BY TASER — INCAPACITATED ⚡", "MCPD_Taser_HUDFont", sw * 0.5, sh * 0.24, Color(165, 242, 255, 235), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end)

    -- Compact Classic HL2-Styled Status Cluster Sitting Cleanly Above Default HL2 AMMO Box!
    function SWEP:DrawHUD()
        local sw, sh = ScrW(), ScrH()
        local sc = math.Clamp(sh / 480, 1.0, 2.5)

        local boxW = math.Round(136 * sc)
        local boxH = math.Round(32 * sc)
        local bx   = sw - math.Round(152 * sc)
        local by   = sh - math.Round(88 * sc)
        local midY = by + boxH * 0.5

        draw.RoundedBox(math.Round(6 * sc), bx, by, boxW, boxH, Color(0, 0, 0, 82))

        local now      = CurTime()
        local b1       = self:GetBay1State()
        local b2       = self:GetBay2State()
        local reShocks = self:GetReShocksAvail()
        local shockRem = math.max(0, self:GetShockEndTime() - now)
        local hl2Gold  = Color(255, 220, 0, 245)

        -- 1. Left: Bay 1 & Bay 2 Yellow Smart Cartridge Icons
        local function DrawBayCartIcon(cx, cy, state)
            local w = math.Round(8.5 * sc)
            local h = math.Round(17 * sc)
            local col
            if state == 0 then
                col = Color(255, 215, 18, 248)      -- Ready yellow cartridge
            elseif state == 1 then
                col = Color(85, 232, 255, 250)      -- Prongs attached / tethered!
            else
                col = Color(255, 200, 0, 48)        -- Spent empty bay
            end
            surface.SetDrawColor(col)
            surface.DrawRect(math.Round(cx - w * 0.5), math.Round(cy - h * 0.5), w, h)
            -- Top black cap
            surface.SetDrawColor(20, 22, 26, 220)
            surface.DrawRect(math.Round(cx - w * 0.5), math.Round(cy - h * 0.5), w, math.Round(4 * sc))
        end

        DrawBayCartIcon(bx + math.Round(18 * sc), midY, b1)
        DrawBayCartIcon(bx + math.Round(33 * sc), midY, b2)

        -- Divider
        surface.SetDrawColor(255, 220, 0, 38)
        surface.DrawRect(bx + math.Round(48 * sc), by + math.Round(6 * sc), 1, boxH - math.Round(12 * sc))

        -- 2. Right: Live Status (Active 5s Shock Bar, Attached Re-Shock Count [RMB], Reloading, or Dual-Laser Ready!)
        local rx = bx + math.Round(92 * sc)
        if now < self:GetReloadEndTime() then
            draw.SimpleText("RELOADING", "MCPD_Taser_HUDFont", rx, midY, hl2Gold, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        elseif shockRem > 0 then
            draw.SimpleText(string.format("SHOCK %.1fs", shockRem), "MCPD_Taser_HUDFont", rx, midY - math.Round(4 * sc), Color(115, 238, 255, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            local barW = math.Round(72 * sc)
            local barH = math.max(3, math.Round(3.5 * sc))
            surface.SetDrawColor(20, 40, 52, 200)
            surface.DrawRect(rx - barW * 0.5, midY + math.Round(4 * sc), barW, barH)
            surface.SetDrawColor(105, 235, 255, 255)
            surface.DrawRect(rx - barW * 0.5, midY + math.Round(4 * sc), math.Round(barW * math.Clamp(shockRem / TASER_SHOCK_DUR, 0, 1)), barH)
        elseif (b1 == 1 or b2 == 1) and reShocks > 0 then
            draw.SimpleText("SHOCK AGAIN", "MCPD_Taser_HUDFont", rx, midY, Color(115, 238, 255, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        elseif self:Clip1() <= 0 then
            draw.SimpleText("[R] RELOAD", "MCPD_Taser_HUDFont", rx, midY, Color(255, 110, 75, 245), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        else
            draw.SimpleText("PRO 7 ARMED", "MCPD_Taser_HUDFont", rx, midY, hl2Gold, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
    end
end
