--[[===========================================================================
    Ultra Minigun (Custom Sculpted 3D 6-Barrel Rotary Gatling Gun)
    ---------------------------------------------------------------------------
    Part of "TbMg's Country Collection" (Q -> Weapons -> TbMg's Country Collection).
      • 200-round drum magazine, high-RPM rotating 6-barrel cluster, arched top
        chainsaw handle, underslung 200-round ammo drum with brass feed chute,
        muzzle heat glow, and full NPC compatibility (used by MCPD Juggernauts!).
      • Separate Player & NPC damage ConVars (editable in Hold-C -> TBMG Settings):
          - tbmg_minigun_player_damage : default 30, max 50 (adjustable 1-50)
          - tbmg_minigun_npc_damage    : default 15 (adjustable 1-50)
===========================================================================--]]

AddCSLuaFile()

CreateConVar("tbmg_minigun_player_damage", "30", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Ultra Minigun damage per round when held by a player (default 30, max 50).", 1, 50)
CreateConVar("tbmg_minigun_npc_damage",    "15", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Ultra Minigun damage per round when held by an NPC such as an MCPD Juggernaut (default 15, max 50).", 1, 50)

SWEP.PrintName       = "Ultra Minigun"
SWEP.Author          = "TbMg's Country Collection"
SWEP.Category        = "TbMg's Country Collection"
SWEP.Instructions    = "[LMB] Fire 6-Barrel Rotary Minigun • [R] Reload 200-Round Drum • Adjust damage in Hold-C -> TBMG Settings"
SWEP.Purpose         = "Heavy 6-barrel rotary minigun with a 200-round drum magazine. Player damage defaults to 30 (max 50); NPC damage defaults to 15."

SWEP.Spawnable       = true
SWEP.AdminOnly       = false

SWEP.Slot            = 3
SWEP.SlotPos         = 4
SWEP.DrawAmmo        = true
SWEP.DrawCrosshair   = true
SWEP.AutoSwitchTo    = false
SWEP.AutoSwitchFrom  = false

SWEP.ViewModel       = "models/weapons/c_irifle.mdl"
SWEP.WorldModel      = "models/weapons/w_irifle.mdl"
SWEP.ViewModelFOV    = 60
SWEP.UseHands        = true
SWEP.HoldType        = "crossbow"

local MAG_SIZE       = 200
local FIRE_DELAY_PLY = 0.068
local FIRE_DELAY_NPC = 0.095
local HEAT_COOL      = 1.15

SWEP.Primary.ClipSize      = MAG_SIZE
SWEP.Primary.DefaultClip   = MAG_SIZE * 3
SWEP.Primary.Automatic     = true
SWEP.Primary.Ammo          = "AR2"

SWEP.Secondary.ClipSize    = -1
SWEP.Secondary.DefaultClip = -1
SWEP.Secondary.Automatic   = false
SWEP.Secondary.Ammo        = "none"

if CLIENT then
    SWEP.WepSelectIcon = surface.GetTextureID("entities/weapon_tbmg_ultra_minigun")
end

-- Register with Garry's Mod's NPCUsableWeapons list so NPCs (and Juggernauts) can use it cleanly
local function RegisterUltraMinigunForNPCs()
    for _, v in pairs(list.Get("NPCUsableWeapons")) do
        if v.class == "weapon_tbmg_ultra_minigun" then return end
    end
    list.Add("NPCUsableWeapons", {
        class    = "weapon_tbmg_ultra_minigun",
        title    = "Ultra Minigun",
        category = "TbMg's Country Collection",
    })
end
RegisterUltraMinigunForNPCs()

function SWEP:SetupDataTables()
    self:NetworkVar("Float", 0, "ReloadFinishTime")
    self:NetworkVar("Float", 1, "LastShotTime")
    self:NetworkVar("Float", 2, "BarrelHeat")
end

function SWEP:CanBePickedUpByNPCs()
    return true
end

function SWEP:GetCapabilities()
    return bit.bor(CAP_WEAPON_RANGE_ATTACK1, CAP_INNATE_RANGE_ATTACK1)
end

function SWEP:GetNPCBurstSettings()
    return 6, 12, FIRE_DELAY_NPC
end

function SWEP:GetNPCRestTimes()
    return 0.55, 1.15
end

function SWEP:GetNPCBulletSpread(proficiency)
    return 4.5
end

function SWEP:ApplyOwnerHoldType()
    local owner = self:GetOwner()
    if IsValid(owner) and owner:IsNPC() then
        -- npc_combine_s / npc_metropolice / npc_citizen all have clean ar2 / shotgun hip-fire animations
        self:SetHoldType("ar2")
    else
        self:SetHoldType("crossbow")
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
    self:SetReloadFinishTime(0)
    self:SetLastShotTime(0)
    self:SetBarrelHeat(0)
    self:SetColor(Color(255, 255, 255, 255))
    self._SpinAngle = 0
    self._SpinSpeed = 0
    self._LastFrame = CurTime()
end

function SWEP:Deploy()
    self:ApplyOwnerHoldType()
    self:SendWeaponAnim(ACT_VM_DRAW)
    self:SetNextPrimaryFire(CurTime() + 0.42)
    self:EmitSound("weapons/ar2/ar2_deploy.wav", 72, 78, 0.85, CHAN_WEAPON)
    return true
end

function SWEP:Holster()
    return true
end

function SWEP:GetConfiguredDamage(isPlayer)
    if isPlayer then
        local cv = GetConVar("tbmg_minigun_player_damage")
        return math.Clamp(cv and cv:GetInt() or 30, 1, 50)
    end
    local cv = GetConVar("tbmg_minigun_npc_damage")
    return math.Clamp(cv and cv:GetInt() or 15, 1, 50)
end

function SWEP:StartDrumReload()
    local owner = self:GetOwner()
    if not IsValid(owner) or not owner:IsPlayer() then return end
    local now = CurTime()
    if now < self:GetReloadFinishTime() then return end
    if self:Clip1() >= MAG_SIZE then return end
    if owner:GetAmmoCount(self.Primary.Ammo) <= 0 then return end

    self:SendWeaponAnim(ACT_VM_RELOAD)
    owner:SetAnimation(PLAYER_RELOAD)
    self:EmitSound("weapons/ar2/ar2_reload_rotate.wav", 80, 76, 0.95, CHAN_WEAPON)

    local finish = now + 2.15
    self:SetReloadFinishTime(finish)
    self:SetNextPrimaryFire(finish)

    if SERVER then
        local wepRef = self
        local plyRef = owner
        timer.Simple(1.20, function()
            if not IsValid(wepRef) or not IsValid(plyRef) or wepRef:GetOwner() ~= plyRef then return end
            wepRef:EmitSound("weapons/ar2/ar2_reload_push.wav", 80, 72, 0.95, CHAN_WEAPON)
        end)
        timer.Simple(2.05, function()
            if not IsValid(wepRef) or not IsValid(plyRef) or wepRef:GetOwner() ~= plyRef then return end
            local cur  = wepRef:Clip1()
            local res  = plyRef:GetAmmoCount(wepRef.Primary.Ammo)
            local take = math.min(math.max(0, MAG_SIZE - cur), res)
            if take > 0 then
                plyRef:RemoveAmmo(take, wepRef.Primary.Ammo)
                wepRef:SetClip1(cur + take)
            end
        end)
    end
end

function SWEP:Reload()
    self:StartDrumReload()
end

function SWEP:PrimaryAttack(npcShootPos, npcShootDir)
    local now = CurTime()
    if now < self:GetReloadFinishTime() then return end

    local owner = self:GetOwner()
    if not IsValid(owner) then return end

    local isPly = owner:IsPlayer()

    if self:Clip1() <= 0 then
        if not isPly then
            -- NPCs smoothly reload their 200-round drum automatically
            self:EmitSound("weapons/ar2/ar2_reload_rotate.wav", 78, 76, 0.9, CHAN_WEAPON)
            self:SetClip1(MAG_SIZE)
            self:SetReloadFinishTime(now + 2.0)
            self:SetNextPrimaryFire(now + 2.0)
            return
        end
        self:EmitSound("weapons/ar2/ar2_empty.wav", 74, 86, 0.9, CHAN_WEAPON)
        self:SetNextPrimaryFire(now + 0.30)
        self:StartDrumReload()
        return
    end

    self:SetNextPrimaryFire(now + (isPly and FIRE_DELAY_PLY or FIRE_DELAY_NPC))

    local spread = isPly and 0.036 or 0.055
    if isPly then
        self.TBMG_Heat = math.max(0, (self.TBMG_Heat or 0) - (now - (self.TBMG_HeatAt or now)) * HEAT_COOL)
        spread = 0.018 + 0.032 * math.min(1, self.TBMG_Heat)
        self.TBMG_Heat, self.TBMG_HeatAt = math.min(1, self.TBMG_Heat + 0.14), now
    end

    local srcPos = npcShootPos or owner:GetShootPos()
    local aimDir = npcShootDir
    if not aimDir or aimDir:LengthSqr() < 0.01 then
        if (not isPly) and IsValid(owner:GetEnemy()) then
            aimDir = (owner:GetEnemy():WorldSpaceCenter() - srcPos):GetNormalized()
        else
            aimDir = owner:GetAimVector()
        end
    end

    local dmg = self:GetConfiguredDamage(isPly)
    local bullet = {
        Num        = 1,
        Src        = srcPos,
        Dir        = aimDir,
        Spread     = Vector(spread, spread, 0),
        Tracer     = 1,
        TracerName = "Tracer",
        Force      = isPly and 6 or 3,
        Damage     = dmg,
        AmmoType   = self.Primary.Ammo,
    }

    if isPly then owner:LagCompensation(true) end
    owner:FireBullets(bullet)
    if isPly then owner:LagCompensation(false) end

    self:TakePrimaryAmmo(1)
    self:SetLastShotTime(now)
    local nextHeat = math.min(1, math.max(0, self:GetBarrelHeat() - (now - (self._LastHeatTick or now)) * 0.35) + 0.065)
    self._LastHeatTick = now
    self:SetBarrelHeat(nextHeat)

    if isPly then
        self:SendWeaponAnim(ACT_VM_PRIMARYATTACK)
        owner:SetAnimation(PLAYER_ATTACK1)
        owner:ViewPunch(Angle(-0.48, math.Rand(-0.22, 0.22), 0))
    end
    owner:MuzzleFlash()

    -- Deep rotary Gatling bark (clean one-shots, never looping EmitSound!)
    self:EmitSound("weapons/airboat/airboat_gun_energy1.wav", 86, math.random(76, 86), 0.72, CHAN_WEAPON)
    self:EmitSound("weapons/smg1/smg1_fire1.wav", 84, math.random(64, 74), 0.85, CHAN_AUTO)
end

function SWEP:SecondaryAttack()
    -- Spin barrels cleanly without firing for dramatic intimidation
    local now = CurTime()
    self:SetNextSecondaryFire(now + 0.14)
    self:SetLastShotTime(now)
    self:EmitSound("npc/turret_floor/click1.wav", 70, 128, 0.45, CHAN_ITEM)
end

function SWEP:NPCShoot_Primary(shootPos, shootDir)
    if not IsValid(self) then return end
    self:PrimaryAttack(shootPos, shootDir)
end

function SWEP:Think()
    if SERVER then
        local now = CurTime()
        local curHeat = self:GetBarrelHeat()
        if curHeat > 0 and (now - self:GetLastShotTime()) > 0.25 then
            local dt = now - (self._LastHeatTick or now)
            self._LastHeatTick = now
            self:SetBarrelHeat(math.max(0, curHeat - dt * 0.38))
        end
    end
end

-- ============================================================================
-- CLIENT: CUSTOM SCULPTED 3D ROTARY 6-BARREL MINIGUN (VIEWMODEL & WORLDMODEL)
-- ============================================================================
if CLIENT then
    local InvisMat = CreateMaterial("tbmg_ultra_minigun_invis_v1", "UnlitGeneric", {
        ["$basetexture"] = "color/white",
        ["$alpha"]       = "0",
        ["$translucent"] = "1",
        ["$no_draw"]     = "1",
    })

    local GunMat = CreateMaterial("tbmg_ultra_minigun_mat_v1", "UnlitGeneric", {
        ["$basetexture"] = "color/white",
        ["$vertexcolor"] = "1",
        ["$nocull"]      = "1",
    })

    local IconMat = Material("entities/weapon_tbmg_ultra_minigun.png", "smooth mips")

    local MinigunMeshes = nil

    local function BuildMinigunMeshes()
        local PAL = {
            receiver     = {  38,  42,  50 }, -- Matte gunmetal steel drive housing
            receiverDark = {  22,  25,  31 }, -- Recessed cooling vents & rear housing
            steelLight   = { 116, 124, 138 }, -- Machined steel clamps, rails & bolts
            barrel       = {  52,  57,  66 }, -- Blued heavy Gatling barrel steel
            barrelTip    = { 154, 162, 176 }, -- Machined stainless muzzle crowns
            bore         = {   7,   8,  10 }, -- Deep dark bore interior
            motor        = {  30,  34,  42 }, -- Electric rotary drive motor pod
            handle       = {  28,  30,  35 }, -- Rubberized steel chainsaw grip bar
            drum         = {  42,  48,  40 }, -- Olive-charcoal 200-round ammo drum
            drumRim      = {  70,  76,  84 }, -- Heavy reinforced drum endcaps
            chute        = {  62,  66,  74 }, -- Articulated steel ammo feed chute
            brass        = { 216, 174,  68 }, -- Visible 7.62mm brass cartridges & accent rivets
            ledGreen     = {  72, 245, 130 }, -- Armed / ready status LED
            ledHot       = { 255, 110,  28 }, -- Heated muzzle ring glow
        }

        local KEY_DIR  = Vector(0.35, 0.55, 0.76):GetNormalized()
        local FILL_DIR = Vector(-0.55, -0.45, 0.40):GetNormalized()
        local VIEW_DIR = Vector(-0.62, 0.45, 0.42):GetNormalized()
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
            local mul = 0.46 + math.pow(d1, 1.15) * 0.56 + d2 + upLift + botBounce
            return
                math.Clamp(math.floor(col[1] * mul + spec * 210), 0, 255),
                math.Clamp(math.floor(col[2] * mul + spec * 220), 0, 255),
                math.Clamp(math.floor(col[3] * mul + spec * 235), 0, 255),
                255
        end

        local function PushTri(tris, p1, n1, p2, n2, p3, n3, col, spec, emissive)
            local r1, g1, b1, a1 = ShadeVert(col, n1, spec, emissive)
            local r2, g2, b2, a2 = ShadeVert(col, n2, spec, emissive)
            local r3, g3, b3, a3 = ShadeVert(col, n3, spec, emissive)
            tris[#tris + 1] = { p1, n1, r1, g1, b1, a1, p2, n2, r2, g2, b2, a2, p3, n3, r3, g3, b3, a3 }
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

        -- Cylinder along X axis (center at y=cy, z=cz, from x0 to x1)
        local function AddCylX(tris, x0, x1, cy, cz, r0, r1, segs, col, spec, capBack, capFront, emissive)
            r1 = r1 or r0
            local c0 = Vector(x0, cy, cz)
            local c1 = Vector(x1, cy, cz)
            for i = 0, segs - 1 do
                local a0 = (i / segs) * math.pi * 2
                local a1 = ((i + 1) / segs) * math.pi * 2
                local ny0, nz0 = math.cos(a0), math.sin(a0)
                local ny1, nz1 = math.cos(a1), math.sin(a1)
                local p00 = Vector(x0, cy + ny0 * r0, cz + nz0 * r0)
                local p01 = Vector(x0, cy + ny1 * r0, cz + nz1 * r0)
                local p10 = Vector(x1, cy + ny0 * r1, cz + nz0 * r1)
                local p11 = Vector(x1, cy + ny1 * r1, cz + nz1 * r1)
                local n0 = Vector(0, ny0, nz0)
                local n1 = Vector(0, ny1, nz1)
                PushTri(tris, p00, n0, p10, n0, p11, n1, col, spec, emissive)
                PushTri(tris, p00, n0, p11, n1, p01, n1, col, spec, emissive)
                if capBack then
                    PushTri(tris, c0, Vector(-1, 0, 0), p01, Vector(-1, 0, 0), p00, Vector(-1, 0, 0), col, spec, emissive)
                end
                if capFront then
                    PushTri(tris, c1, Vector(1, 0, 0), p10, Vector(1, 0, 0), p11, Vector(1, 0, 0), col, spec, emissive)
                end
            end
        end

        -- Cylinder along Y axis (for horizontal ammo drum underneath!)
        local function AddCylY(tris, cx, cz, y0, y1, r, segs, col, spec)
            local c0 = Vector(cx, y0, cz)
            local c1 = Vector(cx, y1, cz)
            for i = 0, segs - 1 do
                local a0 = (i / segs) * math.pi * 2
                local a1 = ((i + 1) / segs) * math.pi * 2
                local nx0, nz0 = math.cos(a0), math.sin(a0)
                local nx1, nz1 = math.cos(a1), math.sin(a1)
                local p00 = Vector(cx + nx0 * r, y0, cz + nz0 * r)
                local p01 = Vector(cx + nx1 * r, y0, cz + nz1 * r)
                local p10 = Vector(cx + nx0 * r, y1, cz + nz0 * r)
                local p11 = Vector(cx + nx1 * r, y1, cz + nz1 * r)
                local n0 = Vector(nx0, 0, nz0)
                local n1 = Vector(nx1, 0, nz1)
                PushTri(tris, p00, n0, p01, n1, p11, n1, col, spec)
                PushTri(tris, p00, n0, p11, n1, p10, n0, col, spec)
                PushTri(tris, c0, Vector(0, -1, 0), p00, Vector(0, -1, 0), p01, Vector(0, -1, 0), col, spec)
                PushTri(tris, c1, Vector(0,  1, 0), p11, Vector(0,  1, 0), p10, Vector(0,  1, 0), col, spec)
            end
        end

        -- ====================================================================
        -- 1. STATIC BODY MESH (Receiver, Drive Motor, Chainsaw Handle, 200-Rd Drum, Brass Feed Chute)
        -- Local space: +X = forward toward muzzle, +Y = left, +Z = up; barrel cluster centerline = (Y=0, Z=0)
        -- ====================================================================
        local bodyTris = {}

        -- Main cylindrical heavy breech receiver
        AddCylX(bodyTris, -11.5, 4.5, 0, 0, 3.35, 3.35, 16, PAL.receiver, 0.25, true, true)
        -- Front heavy steel shroud collar
        AddCylX(bodyTris, 4.3, 7.6, 0, 0, 3.65, 3.45, 16, PAL.receiverDark, 0.30, true, true)
        AddCylX(bodyTris, 7.4, 8.2, 0, 0, 3.55, 3.25, 16, PAL.steelLight, 0.45, false, true)
        -- Rear armored cap & dual spade grip frame
        AddCylX(bodyTris, -13.2, -11.4, 0, 0, 2.85, 3.25, 14, PAL.receiverDark, 0.22, true, false)
        AddBox(bodyTris, -15.4, -12.6, -2.5, 2.5, -1.6, 2.0, PAL.receiverDark, 0.18)
        AddBox(bodyTris, -16.8, -14.8, -2.2, -1.3, -2.4, 1.8, PAL.handle, 0.10)
        AddBox(bodyTris, -16.8, -14.8,  1.3,  2.2, -2.4, 1.8, PAL.handle, 0.10)
        AddBox(bodyTris, -16.2, -15.2, -1.4,  1.4,  0.9, 1.6, PAL.brass, 0.45) -- trigger bar

        -- Electric rotary drive motor pod mounted on top-left
        AddCylX(bodyTris, -10.0, 2.8, 1.4, 3.4, 1.45, 1.45, 12, PAL.motor, 0.28, true, true)
        AddCylX(bodyTris, 2.6, 3.9, 1.4, 3.4, 1.55, 1.25, 12, PAL.steelLight, 0.45, false, true)
        -- Cooling ribs along motor
        for rx = -8.8, 1.4, 1.7 do
            AddCylX(bodyTris, rx, rx + 0.42, 1.4, 3.4, 1.62, 1.62, 12, PAL.steelLight, 0.35, true, true)
        end

        -- Top tactical rail & arched heavy chainsaw carry handle
        AddBox(bodyTris, -9.5, 5.2, -1.0, 1.0, 3.1, 4.1, PAL.receiverDark, 0.20)
        AddBox(bodyTris, -8.8, -7.2, -0.7, 0.7, 3.9, 7.6, PAL.steelLight, 0.35) -- rear upright
        AddBox(bodyTris,  3.2,  4.8, -0.7, 0.7, 3.9, 7.6, PAL.steelLight, 0.35) -- front upright
        AddBox(bodyTris, -8.8,  4.8, -0.85, 0.85, 7.2, 8.5, PAL.handle, 0.15)   -- main top grip bar
        AddBox(bodyTris, -5.0,  1.0, -0.95, 0.95, 7.1, 8.6, PAL.receiverDark, 0.10) -- ribbed grip sleeve

        -- Side reinforcement rails & gold status accents
        for _, side in ipairs({ -1, 1 }) do
            AddBox(bodyTris, -9.6, 4.4, side * 3.1, side * 3.85, -1.1, 1.1, PAL.receiverDark, 0.24)
            AddBox(bodyTris, -7.5, 2.5, side * 3.7, side * 4.0, -0.4, 0.4, PAL.brass, 0.50)
        end
        -- Glowing armed indicator LED on rear left
        AddBox(bodyTris, -11.4, -10.2, 2.6, 3.6, 1.6, 2.4, PAL.ledGreen, 0, true)

        -- Underslung 200-round heavy cylindrical ammo drum + articulated brass feed chute
        AddBox(bodyTris, -7.8, -0.8, -1.8, 1.8, -4.4, -2.8, PAL.receiverDark, 0.20) -- drum cradle
        AddCylY(bodyTris, -4.4, -7.6, -5.2, 5.2, 3.55, 16, PAL.drum, 0.18)          -- 200-rd drum body
        AddCylY(bodyTris, -4.4, -7.6, -5.5, -4.9, 3.78, 16, PAL.drumRim, 0.35)      -- right cap
        AddCylY(bodyTris, -4.4, -7.6,  4.9,  5.5, 3.78, 16, PAL.drumRim, 0.35)      -- left cap
        AddCylY(bodyTris, -4.4, -7.6, -0.6,  0.6, 3.72, 16, PAL.steelLight, 0.40)   -- center strap
        -- Brass ammunition belt feeding up left side into receiver
        for k = 0, 5 do
            local zStep = -5.6 + k * 0.95
            local yStep = 3.95 - k * 0.14
            AddBox(bodyTris, -6.2, -2.4, yStep - 0.55, yStep + 0.55, zStep - 0.35, zStep + 0.35, PAL.chute, 0.28)
            AddBox(bodyTris, -5.7, -2.9, yStep + 0.45, yStep + 0.72, zStep - 0.18, zStep + 0.18, PAL.brass, 0.55)
        end

        -- ====================================================================
        -- 2. SPINNING 6-BARREL GATLING CLUSTER MESH (Rotates live around X!)
        -- ====================================================================
        local barrelTris = {}
        local hotTris    = {}

        -- Central rotary drive shaft
        AddCylX(barrelTris, 4.0, 27.2, 0, 0, 0.72, 0.72, 10, PAL.steelLight, 0.40, false, true)

        -- 6 heavy cylindrical barrels arranged in an exact hex ring (radius 1.88 around center)
        local RING_R = 1.88
        for i = 0, 5 do
            local ang = (i / 6) * math.pi * 2
            local by = math.cos(ang) * RING_R
            local bz = math.sin(ang) * RING_R
            AddCylX(barrelTris, 4.2, 29.0, by, bz, 0.56, 0.54, 10, PAL.barrel, 0.38, false, false)
            AddCylX(barrelTris, 29.0, 30.6, by, bz, 0.62, 0.58, 10, PAL.barrelTip, 0.55, false, true)
            AddCylX(barrelTris, 30.55, 30.68, by, bz, 0.36, 0.36, 8, PAL.bore, 0, false, true)
            -- Heated orange glow sleeve near each muzzle tip (blended by BarrelHeat)
            AddCylX(hotTris, 26.5, 30.4, by, bz, 0.65, 0.62, 10, PAL.ledHot, 0, false, false, true)
        end

        -- 3 heavy machined barrel clamp rings (rotate with the 6 barrels!)
        for _, cx in ipairs({ 11.2, 19.6, 27.6 }) do
            AddCylX(barrelTris, cx, cx + 1.35, 0, 0, 2.72, 2.72, 16, PAL.steelLight, 0.48, true, true)
            AddCylX(barrelTris, cx + 0.25, cx + 1.10, 0, 0, 2.86, 2.86, 16, PAL.receiverDark, 0.30, true, true)
        end

        return {
            body   = Compile(bodyTris),
            barrel = Compile(barrelTris),
            hot    = Compile(hotTris),
        }
    end

    local function GetMinigunMeshes()
        if not MinigunMeshes then
            MinigunMeshes = BuildMinigunMeshes()
        end
        return MinigunMeshes
    end

    local function UpdateBarrelSpin(wep)
        local now = CurTime()
        local dt = math.Clamp(now - (wep._LastFrame or now), 0, 0.08)
        wep._LastFrame = now
        local firing = (now - wep:GetLastShotTime()) < 0.16
        local targetSpeed = firing and 1180 or 0
        local rate = firing and 10.0 or 2.4
        wep._SpinSpeed = Lerp(math.min(1, dt * rate), wep._SpinSpeed or 0, targetSpeed)
        wep._SpinAngle = ((wep._SpinAngle or 0) + wep._SpinSpeed * dt) % 360
        return wep._SpinAngle
    end

    local function DrawCustomMinigun(wep, gunMatrix, isVM)
        local meshes = GetMinigunMeshes()
        if not meshes then return end

        local spin = UpdateBarrelSpin(wep)
        local owner = wep:GetOwner()
        local lightPos = IsValid(owner) and (owner:GetPos() + Vector(0, 0, 46)) or wep:GetPos()
        local lit = render.GetLightColor(lightPos)
        local lr = math.Clamp(0.45 + lit.x * 0.72, 0.35, 1.15)
        local lg = math.Clamp(0.45 + lit.y * 0.72, 0.35, 1.15)
        local lb = math.Clamp(0.46 + lit.z * 0.72, 0.35, 1.15)

        render.SetMaterial(GunMat)
        render.SetColorModulation(lr, lg, lb)

        cam.PushModelMatrix(gunMatrix)
            meshes.body:Draw()
        cam.PopModelMatrix()

        local spinMat = Matrix()
        spinMat:Rotate(Angle(0, 0, spin))
        local barrelMat = gunMatrix * spinMat

        cam.PushModelMatrix(barrelMat)
            meshes.barrel:Draw()
        cam.PopModelMatrix()

        local heat = wep:GetBarrelHeat()
        if heat > 0.18 then
            render.SetBlend(math.Clamp((heat - 0.18) * 0.85, 0, 0.72))
            render.SetColorModulation(1, 1, 1)
            cam.PushModelMatrix(barrelMat)
                meshes.hot:Draw()
            cam.PopModelMatrix()
            render.SetBlend(1)
        end

        render.SetColorModulation(1, 1, 1)
    end

    -- Viewmodel placement: sits comfortably low-right like a true hip-fired rotary minigun
    local VM_OFFSET = Matrix()
    VM_OFFSET:Translate(Vector(10.5, -1.6, -4.8))
    VM_OFFSET:Rotate(Angle(4, -3, 180))
    VM_OFFSET:Scale(Vector(0.78, 0.78, 0.78))

    -- Worldmodel placement on Player / NPC right hand (held low & forward)
    local WM_HAND_OFFSET = Matrix()
    WM_HAND_OFFSET:Translate(Vector(8.5, -1.2, -3.2))
    WM_HAND_OFFSET:Rotate(Angle(8, -2, 180))
    WM_HAND_OFFSET:Scale(Vector(0.88, 0.88, 0.88))

    -- Dropped on the floor
    local WM_DROP_OFFSET = Matrix()
    WM_DROP_OFFSET:Translate(Vector(-6.0, 0, 7.5))
    WM_DROP_OFFSET:Scale(Vector(0.85, 0.85, 0.85))

    function SWEP:PreDrawViewModel(vm, wep, ply)
        render.SetBlend(0)
        render.MaterialOverride(InvisMat)
        render.OverrideDepthEnable(true, false)
    end

    hook.Add("PreDrawPlayerHands", "TBMG_UltraMinigun_RestoreHands", function(hands, vm, ply, wep)
        if IsValid(wep) and wep:GetClass() == "weapon_tbmg_ultra_minigun" then
            render.OverrideDepthEnable(false, false)
            render.MaterialOverride(nil)
            render.SetBlend(1)
            render.SetColorModulation(1, 1, 1)
        end
    end)

    function SWEP:PostDrawViewModel(vm, wep, ply)
        render.OverrideDepthEnable(false, false)
        render.MaterialOverride(nil)
        render.SetBlend(1)
        render.SetColorModulation(1, 1, 1)

        if not IsValid(vm) then return end
        local handBone = vm:LookupBone("ValveBiped.Bip01_R_Hand")
        if not handBone then return end
        local handMat = vm:GetBoneMatrix(handBone)
        if not handMat then return end

        local gunMatrix = handMat * VM_OFFSET
        DrawCustomMinigun(self, gunMatrix, true)
    end

    function SWEP:DrawWorldModel()
        local owner = self:GetOwner()
        local gunMatrix = nil
        if IsValid(owner) then
            local handBone = owner:LookupBone("ValveBiped.Bip01_R_Hand")
            if handBone then
                local handMat = owner:GetBoneMatrix(handBone)
                if handMat then
                    gunMatrix = handMat * WM_HAND_OFFSET
                end
            end
        end
        if not gunMatrix then
            local baseMat = Matrix()
            baseMat:Translate(self:GetPos())
            baseMat:Rotate(self:GetAngles())
            gunMatrix = baseMat * WM_DROP_OFFSET
        end
        DrawCustomMinigun(self, gunMatrix, false)
    end

    function SWEP:DrawWeaponSelection(x, y, wide, tall, alpha)
        draw.RoundedBox(8, x + 6, y + 6, wide - 12, tall - 12, Color(18, 22, 28, math.floor(alpha * 0.9)))
        surface.SetDrawColor(255, 255, 255, alpha)
        surface.SetMaterial(IconMat)
        local sz = math.min(wide - 24, tall - 24)
        surface.DrawTexturedRect(x + (wide - sz) * 0.5, y + (tall - sz) * 0.5, sz, sz)
    end

    function SWEP:DrawHUD()
        local sw, sh = ScrW(), ScrH()
        local sc = math.Clamp(sh / 480, 1.0, 2.5)
        local boxW = math.Round(136 * sc)
        local boxH = math.Round(24 * sc)
        local bx   = sw - math.Round(152 * sc)
        local by   = sh - math.Round(80 * sc)
        draw.RoundedBox(math.Round(5 * sc), bx, by, boxW, boxH, Color(0, 0, 0, 86))
        local dmg = self:GetConfiguredDamage(true)
        draw.SimpleText("ULTRA MINIGUN • " .. dmg .. " DMG", "DermaDefaultBold", bx + boxW * 0.5, by + boxH * 0.5, Color(255, 214, 52, 240), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end
end
