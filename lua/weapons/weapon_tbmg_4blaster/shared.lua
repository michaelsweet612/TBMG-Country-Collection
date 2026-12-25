--[[===========================================================================
    4 Blaster (Custom Sculpted 3D Quad Rocket Launcher — M202-Style Salvo)
    ---------------------------------------------------------------------------
    Part of "TbMg's Country Collection" (Q -> Weapons -> TbMg's Country Collection).
      • Fires ALL 4 ROCKETS AT ONCE in a devastating simultaneous quad salvo,
        each dealing 200 blast damage (for BOTH Players AND NPCs!) with massive
        realistic multi-layer fireball, mushroom smoke, shockwave & debris VFX.
      • Custom sculpted 3D quad-tube launcher with full custom reload animation:
          1. Launcher lowers & tilts so the rear loading chamber is clearly seen
          2. Rear chamber hatch/door swings wide open
          3. Empty 4-tube rocket rack slides straight out the back & drops away
          4. Fresh 4-tube rack loaded with 4 real HL2 rocket models
             (`models/weapons/w_missile_closed.mdl`) slides back into the chamber
          5. Rear door slams shut & locks with crisp metallic latches
          6. Launcher smoothly lifts back up ready to fire!
      • Full NPC compatibility (`NPCUsableWeapons` + `NPCShoot_Primary`)!
===========================================================================--]]

AddCSLuaFile()

game.AddAmmoType({
    name     = "TBMG_4BlasterRocket",
    dmgtype  = DMG_BLAST,
    tracer   = TRACER_NONE,
    plydmg   = 200,
    npcdmg   = 200,
    force    = 2000,
    maxcarry = 48,
})

SWEP.PrintName       = "4 Blaster"
SWEP.Author          = "TbMg's Country Collection"
SWEP.Category        = "TbMg's Country Collection"
SWEP.Instructions    = "[LMB] Launch All 4 Rockets At Once (200 DMG each!) • [R] Open Rear Chamber & Swap 4-Rocket Rack"
SWEP.Purpose         = "Heavy 4-tube quad rocket launcher that unleashes 4 explosive rockets simultaneously for a massive detonation."

SWEP.Spawnable       = true
SWEP.AdminOnly       = false

SWEP.Slot            = 4
SWEP.SlotPos         = 3
SWEP.DrawAmmo        = true
SWEP.DrawCrosshair   = true
SWEP.AutoSwitchTo    = false
SWEP.AutoSwitchFrom  = false

SWEP.ViewModel       = "models/weapons/c_shotgun.mdl"
SWEP.WorldModel      = "models/weapons/w_shotgun.mdl"
SWEP.ViewModelFOV    = 60
SWEP.UseHands        = true
SWEP.HoldType        = "rpg"

local CLIP_SIZE      = 4
local RELOAD_DUR     = 3.10
local ROCKET_DAMAGE  = 200
local ROCKET_RADIUS  = 350

SWEP.Primary.ClipSize      = CLIP_SIZE
SWEP.Primary.DefaultClip   = CLIP_SIZE * 5
SWEP.Primary.Automatic     = false
SWEP.Primary.Ammo          = "TBMG_4BlasterRocket"

SWEP.Secondary.ClipSize    = -1
SWEP.Secondary.DefaultClip = -1
SWEP.Secondary.Automatic   = false
SWEP.Secondary.Ammo        = "none"

if CLIENT then
    SWEP.WepSelectIcon = surface.GetTextureID("entities/weapon_tbmg_4blaster")
end

-- Register with Garry's Mod's NPCUsableWeapons list so NPCs can equip & fire the 4 Blaster!
local function Register4BlasterForNPCs()
    for _, v in pairs(list.Get("NPCUsableWeapons")) do
        if v.class == "weapon_tbmg_4blaster" then return end
    end
    list.Add("NPCUsableWeapons", {
        class    = "weapon_tbmg_4blaster",
        title    = "4 Blaster",
        category = "TbMg's Country Collection",
    })
end
Register4BlasterForNPCs()

function SWEP:SetupDataTables()
    self:NetworkVar("Float", 0, "ReloadStartTime")
    self:NetworkVar("Float", 1, "ReloadFinishTime")
    self:NetworkVar("Float", 2, "LastShotTime")
    self:NetworkVar("Bool",  0, "HasRocketsLoaded")
end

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
    return 2.8, 4.2
end

function SWEP:GetNPCBulletSpread(proficiency)
    return 3.0
end

function SWEP:ApplyOwnerHoldType()
    local owner = self:GetOwner()
    if IsValid(owner) and owner:IsNPC() then
        local cls = owner:GetClass()
        -- Metrocops & Combine Soldiers lack native rpg animations -> ar2/smg prevents T-posing!
        if cls == "npc_metropolice" then
            self:SetHoldType("smg")
        elseif cls == "npc_combine_s" then
            self:SetHoldType("ar2")
        else
            self:SetHoldType("rpg")
        end
    else
        self:SetHoldType("rpg")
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
    if self.SetReloadStartTime then self:SetReloadStartTime(0) end
    if self.SetReloadFinishTime then self:SetReloadFinishTime(0) end
    if self.SetLastShotTime then self:SetLastShotTime(0) end
    if self.SetHasRocketsLoaded then self:SetHasRocketsLoaded(true) end
    self:SetColor(Color(255, 255, 255, 255))
end

function SWEP:Deploy()
    self:ApplyOwnerHoldType()
    self:SendWeaponAnim(ACT_VM_DRAW)
    self:SetNextPrimaryFire(CurTime() + 0.50)
    self:EmitSound("weapons/ar2/ar2_deploy.wav", 74, 72, 0.85, CHAN_WEAPON)
    return true
end

function SWEP:Holster()
    self._ReloadToken = (self._ReloadToken or 0) + 1
    if self.SetReloadStartTime then self:SetReloadStartTime(0) end
    if self.SetReloadFinishTime then self:SetReloadFinishTime(0) end
    return true
end

function SWEP:StartQuadRackReload()
    local owner = self:GetOwner()
    if not IsValid(owner) then return end
    local now = CurTime()
    if now < ((self.GetReloadFinishTime and self:GetReloadFinishTime()) or 0) then return end

    local isPly = owner:IsPlayer()
    if isPly then
        if self:Clip1() >= CLIP_SIZE then return end
        if owner:GetAmmoCount(self.Primary.Ammo) <= 0 then return end
        owner:SetAnimation(PLAYER_RELOAD)
    end

    local finish = now + RELOAD_DUR
    if self.SetReloadStartTime then self:SetReloadStartTime(now) end
    if self.SetReloadFinishTime then self:SetReloadFinishTime(finish) end
    self:SetNextPrimaryFire(finish)

    -- Synchronized mechanical sound cues matching every step of the custom animation!
    if SERVER then
        self._ReloadToken = (self._ReloadToken or 0) + 1
        local tok    = self._ReloadToken
        local wepRef = self
        local ownRef = owner
        -- 1. Open rear chamber door (u = 0.16)
        timer.Simple(RELOAD_DUR * 0.16, function()
            if not IsValid(wepRef) or not IsValid(ownRef) or wepRef:GetOwner() ~= ownRef then return end
            if wepRef._ReloadToken ~= tok then return end
            wepRef:EmitSound("doors/door_metal_thin_open1.wav", 76, 118, 0.85, CHAN_ITEM)
        end)
        -- 2. Pull empty 4-tube rack out (u = 0.34)
        timer.Simple(RELOAD_DUR * 0.34, function()
            if not IsValid(wepRef) or not IsValid(ownRef) or wepRef:GetOwner() ~= ownRef then return end
            if wepRef._ReloadToken ~= tok then return end
            wepRef:EmitSound("weapons/ar2/ar2_reload_rotate.wav", 78, 82, 0.90, CHAN_WEAPON)
        end)
        -- 3. Slide fresh loaded 4-rocket rack in (u = 0.62)
        timer.Simple(RELOAD_DUR * 0.62, function()
            if not IsValid(wepRef) or not IsValid(ownRef) or wepRef:GetOwner() ~= ownRef then return end
            if wepRef._ReloadToken ~= tok then return end
            wepRef:EmitSound("weapons/ar2/ar2_reload_push.wav", 82, 74, 0.95, CHAN_WEAPON)
        end)
        -- 4. Slam rear chamber door closed & lock! (u = 0.84)
        timer.Simple(RELOAD_DUR * 0.84, function()
            if not IsValid(wepRef) or not IsValid(ownRef) or wepRef:GetOwner() ~= ownRef then return end
            if wepRef._ReloadToken ~= tok then return end
            wepRef:EmitSound("doors/door_metal_thin_close2.wav", 80, 115, 0.92, CHAN_ITEM)
            wepRef:EmitSound("weapons/smg1/switch_single.wav", 78, 80, 0.95, CHAN_AUTO)
        end)
        -- 5. Complete reload & fill all 4 tubes!
        timer.Simple(RELOAD_DUR - 0.10, function()
            if not IsValid(wepRef) or not IsValid(ownRef) or wepRef:GetOwner() ~= ownRef then return end
            if wepRef._ReloadToken ~= tok then return end
            if isPly then
                local cur  = wepRef:Clip1()
                local res  = ownRef:GetAmmoCount(wepRef.Primary.Ammo)
                local take = math.min(math.max(0, CLIP_SIZE - cur), res)
                if take > 0 then
                    ownRef:RemoveAmmo(take, wepRef.Primary.Ammo)
                    wepRef:SetClip1(cur + take)
                end
            else
                wepRef:SetClip1(CLIP_SIZE)
            end
            if wepRef.SetHasRocketsLoaded then wepRef:SetHasRocketsLoaded(wepRef:Clip1() > 0) end
        end)
    end
end

function SWEP:Reload()
    self:StartQuadRackReload()
end

-- 2x2 tube muzzle offsets (right, up) for simultaneous 4-rocket launch!
local QUAD_TUBE_OFFSETS = {
    { -3.8,  3.8, -0.016,  0.014 }, -- Top-left tube
    {  3.8,  3.8,  0.016,  0.014 }, -- Top-right tube
    { -3.8, -3.8, -0.016, -0.014 }, -- Bottom-left tube
    {  3.8, -3.8,  0.016, -0.014 }, -- Bottom-right tube
}

function SWEP:PrimaryAttack(npcShootPos, npcShootDir)
    local now = CurTime()
    if now < ((self.GetReloadFinishTime and self:GetReloadFinishTime()) or 0) then return end

    local owner = self:GetOwner()
    if not IsValid(owner) then return end
    local isPly = owner:IsPlayer()

    local curClip = self:Clip1()
    if curClip <= 0 then
        if isPly then
            self:EmitSound("weapons/ar2/ar2_empty.wav", 74, 82, 0.9, CHAN_WEAPON)
            self:SetNextPrimaryFire(now + 0.30)
            self:StartQuadRackReload()
        else
            self:StartQuadRackReload()
        end
        return
    end

    -- Fire ALL loaded rockets (all 4 at once!) simultaneously!
    local rocketsToFire = isPly and math.min(curClip, CLIP_SIZE) or CLIP_SIZE
    self:SetNextPrimaryFire(now + 0.95)
    if self.SetLastShotTime then self:SetLastShotTime(now) end

    if SERVER then
        local srcPos = npcShootPos or owner:GetShootPos()
        local aimDir = npcShootDir
        if not aimDir or aimDir:LengthSqr() < 0.01 then
            if (not isPly) and IsValid(owner:GetEnemy()) then
                aimDir = (owner:GetEnemy():WorldSpaceCenter() - srcPos):GetNormalized()
            else
                aimDir = owner:GetAimVector()
            end
        else
            aimDir = aimDir:GetNormalized()
        end

        local aimAng = aimDir:Angle()
        local right  = aimAng:Right()
        local up     = aimAng:Up()

        -- Base launch origin slightly ahead of muzzle (with wall-safe trace so rockets never spawn inside walls!)
        local baseStart = srcPos + right * (isPly and 8 or 6) - up * 3
        local clearTr = util.TraceLine({
            start  = srcPos,
            endpos = baseStart + aimDir * 34,
            filter = { owner, self },
            mask   = MASK_SOLID_BRUSHONLY,
        })
        local muzzleCenter = clearTr.Hit and (clearTr.HitPos - aimDir * 6) or (baseStart + aimDir * 30)

        for i = 1, rocketsToFire do
            local off = QUAD_TUBE_OFFSETS[((i - 1) % 4) + 1]
            local spawnPos = muzzleCenter + right * off[1] + up * off[2]
            local spreadDir = (aimDir + right * (off[3] + math.Rand(-0.008, 0.008)) + up * (off[4] + math.Rand(-0.008, 0.008))):GetNormalized()

            local rocket = ents.Create("ent_tbmg_4blaster_rocket")
            if IsValid(rocket) then
                rocket:SetPos(spawnPos)
                rocket:SetAngles(spreadDir:Angle())
                rocket:SetOwner(owner)
                rocket.LauncherEnt = self
                rocket.RocketDmg   = ROCKET_DAMAGE
                rocket.RocketRad   = ROCKET_RADIUS
                rocket.SalvoIndex  = i
                rocket:Spawn()
                rocket:Activate()
            end
        end
    end

    if isPly then
        self:TakePrimaryAmmo(rocketsToFire)
        owner:SetAnimation(PLAYER_ATTACK1)
        owner:ViewPunch(Angle(-7.5, math.Rand(-2.2, 2.2), 0))
    else
        self:SetClip1(0)
    end
    if self.SetHasRocketsLoaded then self:SetHasRocketsLoaded(self:Clip1() > 0) end
    owner:MuzzleFlash()

    -- Massive quad-tube rocket launch roar!
    self:EmitSound("weapons/rpg/rocketfire1.wav", 105, 86, 1.0, CHAN_WEAPON)
    self:EmitSound("weapons/stinger_fire1.wav", 98, 92, 0.85, CHAN_AUTO)

    -- Auto-start the custom quad-rack reload cleanly if an NPC just emptied all 4 tubes
    if (not isPly) and SERVER then
        local wepRef = self
        timer.Simple(0.85, function()
            if IsValid(wepRef) and IsValid(wepRef:GetOwner()) and not wepRef:GetOwner():IsPlayer() then
                wepRef:StartQuadRackReload()
            end
        end)
    end
end

function SWEP:SecondaryAttack()
    return
end

function SWEP:NPCShoot_Primary(shootPos, shootDir)
    if not IsValid(self) then return end
    self:PrimaryAttack(shootPos, shootDir)
end

-- ============================================================================
-- CLIENT: SCULPTED 3D QUAD LAUNCHER + REAR DOOR + 4 REAL ROCKET MODELS RELOAD
-- ============================================================================
if CLIENT then
    local InvisMat = CreateMaterial("tbmg_4blaster_invis_v1", "UnlitGeneric", {
        ["$basetexture"] = "color/white",
        ["$alpha"]       = "0",
        ["$translucent"] = "1",
        ["$no_draw"]     = "1",
    })

    local GunMat = CreateMaterial("tbmg_4blaster_mat_v1", "UnlitGeneric", {
        ["$basetexture"] = "color/white",
        ["$vertexcolor"] = "1",
        ["$nocull"]      = "1",
    })

    local IconMat = Material("entities/weapon_tbmg_4blaster.png", "smooth mips")
    local ROCKET_MDL = "models/weapons/w_missile_closed.mdl"
    util.PrecacheModel(ROCKET_MDL)

    local BlasterMeshes = nil

    -- 2x2 internal tube centers in Blaster-local space (+X forward, +Y left, +Z up)
    local TUBE_CENTERS = {
        {  2.05,  2.05 }, -- Top-Left
        { -2.05,  2.05 }, -- Top-Right
        {  2.05, -2.05 }, -- Bottom-Left
        { -2.05, -2.05 }, -- Bottom-Right
    }

    local function Build4BlasterMeshes()
        local PAL = {
            olive        = {  62,  82,  52 }, -- Military OD green quad-launcher housing
            oliveDark    = {  40,  54,  34 }, -- Recessed armor panels & rear door frame
            gunmetal     = {  42,  46,  54 }, -- Heavy steel reinforcement bands & tubes
            steelLight   = { 126, 134, 148 }, -- Hinges, locking latches, sight posts & clamps
            bore         = {   7,   8,  10 }, -- Deep hollow rocket tube interior
            grip         = {  26,  28,  32 }, -- Rubberized pistol grip & shoulder pad
            hazard       = { 242, 194,  36 }, -- High-vis yellow hazard band & "4" trim
            redCap       = { 205,  42,  36 }, -- Rear latch release lever & warhead accents
            rackSteel    = {  76,  82,  92 }, -- Removable 4-tube aluminum/steel rocket rack
            rackDark     = {  46,  50,  58 }, -- Spent dark scorched rack tubes
        }

        local KEY_DIR  = Vector(0.35, 0.55, 0.76):GetNormalized()
        local FILL_DIR = Vector(-0.55, -0.45, 0.40):GetNormalized()
        local VIEW_DIR = Vector(-0.62, 0.45, 0.42):GetNormalized()
        local HALF_KEY = (KEY_DIR + VIEW_DIR):GetNormalized()

        local function ShadeVert(col, norm, specBoost, emissive)
            if emissive then return col[1], col[2], col[3], 255 end
            local n = norm:GetNormalized()
            local d1 = math.Clamp(n:Dot(KEY_DIR) * 0.5 + 0.5, 0, 1)
            local d2 = math.max(0, n:Dot(FILL_DIR)) * 0.28
            local upLift = math.max(0, n.z) * 0.14
            local botBounce = math.max(0, -n.z) * 0.12
            local spec = (specBoost and specBoost > 0) and (math.pow(math.max(0, n:Dot(HALF_KEY)), 18) * specBoost) or 0
            local mul = 0.46 + math.pow(d1, 1.15) * 0.56 + d2 + upLift + botBounce
            return
                math.Clamp(math.floor(col[1] * mul + spec * 205), 0, 255),
                math.Clamp(math.floor(col[2] * mul + spec * 215), 0, 255),
                math.Clamp(math.floor(col[3] * mul + spec * 230), 0, 255),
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

        local function AddCylX(tris, x0, x1, cy, cz, r0, r1, segs, col, spec, capBack, capFront)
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
                PushTri(tris, p00, n0, p10, n0, p11, n1, col, spec)
                PushTri(tris, p00, n0, p11, n1, p01, n1, col, spec)
                if capBack then
                    PushTri(tris, c0, Vector(-1, 0, 0), p01, Vector(-1, 0, 0), p00, Vector(-1, 0, 0), col, spec)
                end
                if capFront then
                    PushTri(tris, c1, Vector(1, 0, 0), p10, Vector(1, 0, 0), p11, Vector(1, 0, 0), col, spec)
                end
            end
        end

        -- ====================================================================
        -- 1. MAIN QUAD LAUNCHER HOUSING (Hollow Rear Breech Chamber!)
        -- Local space: X = -12 (rear breech) .. +26 (front quad muzzle)
        -- ====================================================================
        local bodyTris = {}

        -- Outer rectangular OD-green shell (4 separate walls so the rear breech opening is hollow!)
        AddBox(bodyTris, -12.0, 24.5, -4.6,  4.6,  4.0,  4.8, PAL.olive, 0.16)   -- Top wall
        AddBox(bodyTris, -12.0, 24.5, -4.6,  4.6, -4.8, -4.0, PAL.olive, 0.16)   -- Bottom wall
        AddBox(bodyTris, -12.0, 24.5,  4.0,  4.8, -4.6,  4.6, PAL.olive, 0.16)   -- Left wall (+Y)
        AddBox(bodyTris, -12.0, 24.5, -4.8, -4.0, -4.6,  4.6, PAL.olive, 0.16)   -- Right wall (-Y)

        -- Dark recessed chamber interior floor/divider so opening the rear door looks deep & solid
        AddBox(bodyTris, -11.5, 24.0, -4.0, 4.0, -0.35, 0.35, PAL.bore, 0)
        AddBox(bodyTris, -11.5, 24.0, -0.35, 0.35, -4.0, 4.0, PAL.bore, 0)

        -- Heavy steel armor reinforcement bands wrapping the quad body
        for _, bx in ipairs({ -11.6, -2.5, 9.5, 22.8 }) do
            AddBox(bodyTris, bx, bx + 1.5, -5.05, 5.05,  4.2,  5.05, PAL.gunmetal, 0.34)
            AddBox(bodyTris, bx, bx + 1.5, -5.05, 5.05, -5.05, -4.2, PAL.gunmetal, 0.34)
            AddBox(bodyTris, bx, bx + 1.5,  4.2,  5.05, -4.9,  4.9, PAL.gunmetal, 0.34)
            AddBox(bodyTris, bx, bx + 1.5, -5.05, -4.2, -4.9,  4.9, PAL.gunmetal, 0.34)
        end

        -- High-visibility yellow military hazard stripe near front muzzle
        AddBox(bodyTris, 19.2, 21.4,  4.72,  4.92, -3.6, 3.6, PAL.hazard, 0.25)
        AddBox(bodyTris, 19.2, 21.4, -4.92, -4.72, -3.6, 3.6, PAL.hazard, 0.25)
        AddBox(bodyTris, 19.2, 21.4, -3.6, 3.6,  4.72,  4.92, PAL.hazard, 0.25)

        -- 4 distinct protruding gunmetal launch tube muzzles at the front (+X)
        for _, tc in ipairs(TUBE_CENTERS) do
            AddCylX(bodyTris, 23.6, 26.8, tc[1], tc[2], 1.78, 1.72, 14, PAL.gunmetal, 0.42, false, true)
            AddCylX(bodyTris, 26.6, 26.95, tc[1], tc[2], 1.48, 1.48, 12, PAL.bore, 0, false, true)
        end

        -- Top carry handle & flip-up combat iron sight
        AddBox(bodyTris, 0.5, 1.9, -0.7, 0.7, 4.8, 7.6, PAL.steelLight, 0.35)
        AddBox(bodyTris, 11.5, 12.9, -0.7, 0.7, 4.8, 7.6, PAL.steelLight, 0.35)
        AddBox(bodyTris, 0.2, 13.2, -0.85, 0.85, 7.2, 8.3, PAL.grip, 0.14)
        -- Side reflex sight box on left (+Y)
        AddBox(bodyTris, 13.5, 17.5, 4.8, 6.9, 1.4, 3.8, PAL.gunmetal, 0.32)
        AddBox(bodyTris, 14.0, 17.0, 5.1, 6.6, 1.8, 3.4, PAL.redCap, 0.1, true)

        -- Bottom pistol grip, trigger guard & forward support handle
        AddBox(bodyTris, 3.8, 6.4, -1.1, 1.1, -9.8, -4.8, PAL.grip, 0.10)
        AddBox(bodyTris, 6.4, 9.6, -0.6, 0.6, -7.8, -7.2, PAL.gunmetal, 0.30)
        AddBox(bodyTris, 9.0, 9.6, -0.6, 0.6, -7.8, -4.8, PAL.gunmetal, 0.30)
        AddBox(bodyTris, 14.2, 16.4, -1.0, 1.0, -8.8, -4.8, PAL.grip, 0.10)

        -- Rear hinge knuckles along the bottom edge of the rear opening (X = -12.0, Z = -4.6)
        AddCylX(bodyTris, -12.6, -11.4, -2.8, -4.6, 0.55, 0.55, 10, PAL.steelLight, 0.50, true, true)
        AddCylX(bodyTris, -12.6, -11.4,  2.8, -4.6, 0.55, 0.55, 10, PAL.steelLight, 0.50, true, true)

        -- ====================================================================
        -- 2. HINGED REAR CHAMBER DOOR MESH (Pivots around hinge at X=-12.2, Z=-4.6!)
        -- Built in door-local space where (0, 0, 0) IS the bottom hinge line!
        -- ====================================================================
        local doorTris = {}
        -- Door panel extending UP from z=0 to z=+9.2 relative to hinge
        AddBox(doorTris, -1.1, 0.0, -4.65, 4.65, 0.0, 9.2, PAL.oliveDark, 0.20)
        -- Outer rim & reinforced X-brace ribs on the back of the door
        AddBox(doorTris, -1.45, -1.05, -4.8, 4.8, 0.0, 0.85, PAL.gunmetal, 0.35)
        AddBox(doorTris, -1.45, -1.05, -4.8, 4.8, 8.35, 9.2, PAL.gunmetal, 0.35)
        AddBox(doorTris, -1.45, -1.05, -4.8, -3.95, 0.8, 8.4, PAL.gunmetal, 0.35)
        AddBox(doorTris, -1.45, -1.05,  3.95,  4.8, 0.8, 8.4, PAL.gunmetal, 0.35)
        -- Red locking latch handle at the top of the door + 4 blast-vent ports
        AddBox(doorTris, -1.85, -1.10, -2.0, 2.0, 8.55, 9.55, PAL.redCap, 0.35)
        AddBox(doorTris, -1.70, -1.25, -1.4, 1.4, 7.6, 8.5, PAL.steelLight, 0.45)
        for _, tc in ipairs(TUBE_CENTERS) do
            AddCylX(doorTris, -1.55, -1.05, tc[1], tc[2] + 4.6, 1.35, 1.35, 10, PAL.bore, 0, true, false)
        end

        -- ====================================================================
        -- 3. REMOVABLE 4-ROCKET RACK CLIP MESH (Slides straight out/in the rear!)
        -- Built in launcher space so (0, 0, 0) = seated inside the chamber
        -- ====================================================================
        local rackTris = {}
        -- Rear carrier plate & pull handle
        AddBox(rackTris, -11.6, -10.5, -3.85, 3.85, -3.85, 3.85, PAL.rackSteel, 0.42)
        AddBox(rackTris, -12.1, -11.5, -1.9, 1.9, -0.55, 0.55, PAL.hazard, 0.35) -- yellow pull handle!
        -- Front alignment collar plate
        AddBox(rackTris, 3.8, 4.8, -3.75, 3.75, -3.75, 3.75, PAL.rackSteel, 0.38)
        -- 4 lightweight skeletal sleeve tubes holding the 4 rockets in a 2x2 quad pack
        for _, tc in ipairs(TUBE_CENTERS) do
            AddCylX(rackTris, -10.6, 4.6, tc[1], tc[2], 1.48, 1.48, 10, PAL.rackDark, 0.25, false, false)
            AddCylX(rackTris, -11.65, -10.45, tc[1], tc[2], 1.15, 1.15, 10, PAL.bore, 0, true, false)
        end
        -- Connecting side rails
        AddBox(rackTris, -10.8, 4.4, -3.85, -3.35, -0.5, 0.5, PAL.rackSteel, 0.40)
        AddBox(rackTris, -10.8, 4.4,  3.35,  3.85, -0.5, 0.5, PAL.rackSteel, 0.40)

        return {
            body = Compile(bodyTris),
            door = Compile(doorTris),
            rack = Compile(rackTris),
        }
    end

    local function GetBlasterMeshes()
        if not BlasterMeshes then
            BlasterMeshes = Build4BlasterMeshes()
        end
        return BlasterMeshes
    end

    -- 4 reusable HL2 rocket ClientsideModels (`models/weapons/w_missile_closed.mdl`) for the loaded rack!
    local RocketProps = nil
    local function GetRocketProps()
        if RocketProps then
            local allValid = true
            for i = 1, 4 do
                if not IsValid(RocketProps[i]) then allValid = false break end
            end
            if allValid then return RocketProps end
        end
        RocketProps = {}
        for i = 1, 4 do
            local m = ClientsideModel(ROCKET_MDL, RENDERGROUP_OPAQUE)
            if IsValid(m) then
                m:SetNoDraw(true)
                m:SetModelScale(0.62, 0)
            end
            RocketProps[i] = m
        end
        return RocketProps
    end

    local function SmoothStep(t)
        t = math.Clamp(t, 0, 1)
        return t * t * (3 - 2 * t)
    end

    -- Full 7-stage custom reload choreography:
    --   0.00..0.16 : Lower & angle the RPG down so the rear chamber door is clearly visible
    --   0.16..0.30 : Swing the little rear chamber door open (0 -> 108 deg)
    --   0.30..0.50 : Pull the empty 4-tube rack straight out the back & drop it away
    --   0.50..0.58 : Brief off-screen swap for a fresh loaded rack
    --   0.58..0.78 : Slide fresh rack WITH 4 real HL2 rocket models straight into the chamber!
    --   0.78..0.90 : Slam the rear chamber door shut & lock it!
    --   0.90..1.00 : Lift launcher back up to ready firing stance!
    local function ComputeBlasterReloadAnim(wep)
        local now = CurTime()
        local t0 = (wep.GetReloadStartTime and wep:GetReloadStartTime()) or 0
        local t1 = (wep.GetReloadFinishTime and wep:GetReloadFinishTime()) or 0
        local loaded = (wep.GetHasRocketsLoaded and wep:GetHasRocketsLoaded()) == true

        if t1 <= t0 or now >= t1 or now < t0 then
            return nil, 0, nil, true, loaded
        end

        local u = math.Clamp((now - t0) / (t1 - t0), 0, 1)

        -- 1. Lower & angle launcher so the rear end & door face cleanly toward the player!
        local lowerEnv
        if u < 0.16 then
            lowerEnv = SmoothStep(u / 0.16)
        elseif u < 0.90 then
            lowerEnv = 1.0
        else
            lowerEnv = 1.0 - SmoothStep((u - 0.90) / 0.10)
        end

        -- Subtle mechanical lock thump when door slams shut (u = 0.85..0.92)
        local lockThump = (u >= 0.85 and u <= 0.92) and math.sin(((u - 0.85) / 0.07) * math.pi) or 0

        local gunOff = Matrix()
        gunOff:Translate(Vector(4.5 * lowerEnv, 2.2 * lowerEnv, -5.2 * lowerEnv + lockThump * 0.7))
        gunOff:Rotate(Angle(18.0 * lowerEnv - lockThump * 2.5, -24.0 * lowerEnv, -12.0 * lowerEnv))

        -- 2. Rear chamber door angle (0 = closed, 108 = swung wide open downward!)
        local doorAngle = 0
        if u >= 0.16 and u < 0.30 then
            doorAngle = 108.0 * SmoothStep((u - 0.16) / 0.14)
        elseif u >= 0.30 and u < 0.78 then
            doorAngle = 108.0
        elseif u >= 0.78 and u < 0.90 then
            doorAngle = 108.0 * (1.0 - SmoothStep((u - 0.78) / 0.12))
        end

        -- 3. Rack visibility, position & whether the 4 real HL2 rockets are inside it!
        if u >= 0.50 and u < 0.58 then
            return gunOff, doorAngle, nil, false, false
        end

        local rackOff = Matrix()
        local showRockets = false

        if u < 0.30 then
            -- Empty rack still sitting inside while door opens
            showRockets = false
        elseif u < 0.50 then
            -- Pull empty rack straight out the back (-X), then dip down & away!
            local p = SmoothStep((u - 0.30) / 0.20)
            local pullX = -19.5 * p
            local dropZ = -9.5 * math.max(0, (p - 0.45) / 0.55)
            rackOff:Translate(Vector(pullX, 0, dropZ))
            rackOff:Rotate(Angle(-12 * math.max(0, (p - 0.45) / 0.55), 0, 0))
            showRockets = false
        elseif u < 0.78 then
            -- Bring NEW rack WITH 4 REAL ROCKET MODELS up behind chamber and push straight in!
            local p = 1.0 - SmoothStep((u - 0.58) / 0.20)
            local pullX = -19.5 * p
            local dropZ = -8.5 * math.max(0, (p - 0.45) / 0.55)
            rackOff:Translate(Vector(pullX, 0, dropZ))
            rackOff:Rotate(Angle(-10 * math.max(0, (p - 0.45) / 0.55), 0, 0))
            showRockets = true
        else
            -- Seated inside chamber while door closes & locks!
            showRockets = true
        end

        return gunOff, doorAngle, rackOff, true, showRockets
    end

    local HINGE_POS = Vector(-12.2, 0, -4.6)

    local function DrawCustom4Blaster(wep, baseMatrix, isVM)
        local meshes = GetBlasterMeshes()
        if not meshes then return end

        local gunOff, doorAngle, rackOff, rackVisible, showRockets = ComputeBlasterReloadAnim(wep)
        local gunMatrix = gunOff and (baseMatrix * gunOff) or baseMatrix

        -- Heavy recoil punch back along -X when firing the 4-rocket salvo
        local lastShot = (wep.GetLastShotTime and wep:GetLastShotTime()) or 0
        local shotAge = CurTime() - lastShot
        if shotAge >= 0 and shotAge < 0.22 then
            local k = math.sin((shotAge / 0.22) * math.pi)
            local kick = Matrix()
            kick:Translate(Vector(-3.4 * k, 0, 0.5 * k))
            kick:Rotate(Angle(-4.5 * k, 0, 0))
            gunMatrix = gunMatrix * kick
        end

        local owner = wep:GetOwner()
        local lightPos = IsValid(owner) and (owner:GetPos() + Vector(0, 0, 48)) or wep:GetPos()
        local lit = render.GetLightColor(lightPos)
        local lr = math.Clamp(0.46 + lit.x * 0.72, 0.36, 1.15)
        local lg = math.Clamp(0.46 + lit.y * 0.72, 0.36, 1.15)
        local lb = math.Clamp(0.47 + lit.z * 0.72, 0.36, 1.15)

        render.SetMaterial(GunMat)
        render.SetColorModulation(lr, lg, lb)

        -- 1. Main quad housing
        cam.PushModelMatrix(gunMatrix)
            meshes.body:Draw()
        cam.PopModelMatrix()

        -- 2. Hinged rear chamber door (swings down & open around bottom hinge!)
        local doorLocal = Matrix()
        doorLocal:Translate(HINGE_POS)
        doorLocal:Rotate(Angle(-doorAngle, 0, 0))
        cam.PushModelMatrix(gunMatrix * doorLocal)
            meshes.door:Draw()
        cam.PopModelMatrix()

        -- 3. Removable 4-rocket rack + 4 actual HL2 rocket models (`models/weapons/w_missile_closed.mdl`)!
        if rackVisible then
            local rackMat = rackOff and (gunMatrix * rackOff) or gunMatrix
            cam.PushModelMatrix(rackMat)
                meshes.rack:Draw()
            cam.PopModelMatrix()

            if showRockets then
                render.SetColorModulation(1, 1, 1)
                local props = GetRocketProps()
                local rackPos = rackMat:GetTranslation()
                local rackAng = rackMat:GetAngles()
                local rFwd    = rackAng:Forward()
                local rLeft   = -rackAng:Right()
                local rUp     = rackAng:Up()
                local scale   = math.Clamp(rackMat:GetScale().x, 0.5, 1.2)
                for i = 1, 4 do
                    local rp = props[i]
                    if IsValid(rp) then
                        local tc = TUBE_CENTERS[i]
                        -- Sit each HL2 rocket cleanly inside its tube (warhead poking cleanly forward, tail inside rack!)
                        local pos = rackPos + rFwd * (2.5 * scale) + rLeft * (tc[1] * scale) + rUp * (tc[2] * scale)
                        rp:SetPos(pos)
                        rp:SetAngles(rackAng)
                        rp:SetModelScale(0.62 * scale, 0)
                        rp:SetupBones()
                        rp:DrawModel()
                    end
                end
            end
        end

        render.SetColorModulation(1, 1, 1)
    end

    -- Dead-straight ValveBiped.Gun alignment (same proven basis as weapon_mcpd_rifle & Ultra Minigun!)
    local VM_GUN_BASIS = Matrix({
        { 0, 1, 0, 0 },
        { 0, 0, 1, 0 },
        { 1, 0, 0, 0 },
        { 0, 0, 0, 1 },
    })
    local VM_LOCAL_OFFSET = Matrix()
    VM_LOCAL_OFFSET:Translate(Vector(6.5, -1.6, -1.6))
    VM_LOCAL_OFFSET:Scale(Vector(0.76, 0.76, 0.76))
    local VM_COMBINED = VM_GUN_BASIS * VM_LOCAL_OFFSET

    -- Worldmodel dead-straight on ValveBiped.Bip01_R_Hand (shoulder/hip-carried cleanly by players & NPCs!)
    local WM_HAND_OFFSET = Matrix()
    WM_HAND_OFFSET:Translate(Vector(10.5, -1.4, 2.2))
    WM_HAND_OFFSET:Rotate(Angle(-11, 2, 180))
    WM_HAND_OFFSET:Scale(Vector(0.88, 0.88, 0.88))

    local WM_DROP_OFFSET = Matrix()
    WM_DROP_OFFSET:Translate(Vector(-6.0, 0, 5.2))
    WM_DROP_OFFSET:Scale(Vector(0.88, 0.88, 0.88))

    function SWEP:PreDrawViewModel(vm, wep, ply)
        render.SetBlend(0)
        render.MaterialOverride(InvisMat)
        render.OverrideDepthEnable(true, false)
    end

    hook.Add("PreDrawPlayerHands", "TBMG_4Blaster_RestoreHands", function(hands, vm, ply, wep)
        if IsValid(wep) and wep:GetClass() == "weapon_tbmg_4blaster" then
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
        local gunBone = vm:LookupBone("ValveBiped.Gun")
        local gunBoneMat = gunBone and vm:GetBoneMatrix(gunBone)
        if not gunBoneMat then return end

        DrawCustom4Blaster(self, gunBoneMat * VM_COMBINED, true)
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
        DrawCustom4Blaster(self, gunMatrix, false)
    end

    function SWEP:DrawWeaponSelection(x, y, wide, tall, alpha)
        draw.RoundedBox(8, x + 6, y + 6, wide - 12, tall - 12, Color(18, 22, 26, math.floor(alpha * 0.9)))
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
        local loaded = self:Clip1()
        local col = (loaded > 0) and Color(255, 198, 52, 240) or Color(255, 78, 58, 240)
        local txt = (loaded > 0) and ("4 BLASTER • " .. loaded .. "x SALVO") or "4 BLASTER • RELOAD [R]"
        draw.SimpleText(txt, "DermaDefaultBold", bx + boxW * 0.5, by + boxH * 0.5, col, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end
end
