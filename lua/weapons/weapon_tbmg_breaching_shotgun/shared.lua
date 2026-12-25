--[[===========================================================================
    Breaching Shotgun (Serbu Super-Shorty / SWAT Cut-Off Door Breacher)
    ---------------------------------------------------------------------------
    Part of "TbMg's Country Collection" (Q -> Weapons -> TbMg's Country Collection).
      • Studio-shaded procedural 3D IMesh model built directly onto c_shotgun.mdl
        with zero c_hands tinting (matching Beanbag Shotgun / Glock craft):
          - Thin, compact sawed-off 12-gauge barrel with serrated stainless
            steel standoff door-breaching crown at the muzzle
          - Stubby underbarrel mag tube with bolted steel barrel clamp
          - Sliding pump forend WITH a bottom folding vertical pump handle
            that slides 1:1 back and forth with `ValveBiped.Pump`!
          - Compact bird's-head / angled tactical pistol grip (no long stock)
          - Matte parkerized steel receiver, reciprocating brushed stainless
            bolt, red-and-brass 12ga breaching shells on left side-saddle,
            and animated loading shell on `ValveBiped.square`!
      • [LMB] Blasts locked/closed doors immediately wide open within 240u &
        shoves barricade props inward + lethal close-quarters buckshot!
      • [R] Shell-by-shell reload (interruptible by firing).
      • Full NPC & MCPD SWAT compatibility!
===========================================================================--]]

AddCSLuaFile()

SWEP.PrintName       = "Breaching Shotgun"
SWEP.Author          = "TbMg's Country Collection"
SWEP.Category        = "TbMg's Country Collection"
SWEP.Instructions    = "[LMB] Blast Door Locks / Fire Breaching Buckshot • [R] Reload • Unlocks & blows doors wide open!"
SWEP.Purpose         = "Compact sawed-off SWAT breaching shotgun with bottom vertical pump grip that blasts locked doors open."

SWEP.Spawnable       = true
SWEP.AdminOnly       = false

SWEP.Slot            = 3
SWEP.SlotPos         = 4
SWEP.DrawAmmo        = true
SWEP.DrawCrosshair   = true
SWEP.DrawWeaponInfoBox = false
SWEP.BounceWeaponIcon  = false
SWEP.AutoSwitchTo    = false
SWEP.AutoSwitchFrom  = false

SWEP.ViewModel       = "models/weapons/c_shotgun.mdl"
SWEP.WorldModel      = "models/weapons/w_shotgun.mdl"
SWEP.ViewModelFOV    = 60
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

local function RegisterBreacherForNPCs()
    for _, v in pairs(list.Get("NPCUsableWeapons")) do
        if v.class == "weapon_tbmg_breaching_shotgun" then return end
    end
    list.Add("NPCUsableWeapons", {
        class    = "weapon_tbmg_breaching_shotgun",
        title    = "Breaching Shotgun",
        category = "TbMg's Country Collection",
    })
end
RegisterBreacherForNPCs()

function SWEP:SetupDataTables()
    self:NetworkVar("Bool", 0, "Reloading")
    self:NetworkVar("Float", 0, "LastShotTime")
end

function SWEP:ApplyOwnerHoldType()
    local owner = self:GetOwner()
    if IsValid(owner) and owner:IsNPC() and owner:GetClass() == "npc_metropolice" then
        self:SetHoldType("smg")
    else
        self:SetHoldType("shotgun")
    end
end

function SWEP:Initialize()
    self:ApplyOwnerHoldType()
    self:SetColor(Color(255, 255, 255, 255))
    self._ReloadToken = 0
    if self.SetupWeaponHoldTypeForAI then
        self:SetupWeaponHoldTypeForAI("shotgun")
    end
end

function SWEP:Equip() self:ApplyOwnerHoldType() end
function SWEP:OwnerChanged() self:ApplyOwnerHoldType() end
function SWEP:CanBePickedUpByNPCs() return true end
function SWEP:GetCapabilities() return bit.bor(CAP_WEAPON_RANGE_ATTACK1, CAP_INNATE_RANGE_ATTACK1) end
function SWEP:GetNPCBurstSettings() return 1, 2, 0.85 end
function SWEP:GetNPCRestTimes() return 0.75, 1.25 end
function SWEP:GetNPCBulletSpread() return 5 end

function SWEP:Deploy()
    self:ApplyOwnerHoldType()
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
            if IsValid(door) then door:Fire("SetSpeed", "100") end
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

    if SERVER and self.GetReloading and self:GetReloading() then
        self._ReloadToken = (self._ReloadToken or 0) + 1
        self:SetReloading(false)
    end

    local now = CurTime()
    self:SetNextPrimaryFire(now + self.Primary.Delay)
    if self.SetLastShotTime then self:SetLastShotTime(now) end

    local isNPC = owner:IsNPC()
    local dmg = isNPC and 8 or self.Primary.Damage

    owner:FireBullets({
        Num        = self.Primary.NumShots,
        Src        = owner.GetShootPos and owner:GetShootPos() or (owner:GetPos() + Vector(0, 0, 56)),
        Dir        = owner:GetAimVector(),
        Spread     = Vector(self.Primary.Spread, self.Primary.Spread, 0),
        Tracer     = 1,
        TracerName = "Tracer",
        Force      = 14,
        Damage     = dmg,
        AmmoType   = self.Primary.Ammo,
    })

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

    self:TryBreachDoor(owner)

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

function SWEP:SecondaryAttack() end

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
-- CLIENT: STUDIO-SHADED PROCEDURAL 3D SAWED-OFF BREACHING SHOTGUN (IMESH)
-- ============================================================================
if CLIENT then
    local SelectIconMat = Material("entities/weapon_tbmg_breaching_shotgun.png", "noclamp smooth")
    function SWEP:DrawWeaponSelection(x, y, wide, tall, alpha)
        local size = math.min(wide, tall) - 8
        local ix = x + math.floor((wide - size) * 0.5)
        local iy = y + math.floor((tall - size) * 0.5)
        surface.SetDrawColor(255, 255, 255, alpha)
        surface.SetMaterial(SelectIconMat)
        surface.DrawTexturedRect(ix, iy, size, size)
    end

    local InvisMat = CreateMaterial("tbmg_breacher_invis_v2", "UnlitGeneric", {
        ["$basetexture"] = "color/white",
        ["$alpha"]       = "0",
        ["$translucent"] = "1",
    })
    local GunMat = CreateMaterial("tbmg_breacher_sculpt_v2", "UnlitGeneric", {
        ["$basetexture"] = "color/white",
        ["$vertexcolor"] = "1",
        ["$nocull"]      = "1",
    })

    -- Exact right-handed transform from c_shotgun ValveBiped.Gun -> Breacher-local (+X fwd, +Y left, +Z up)
    local VM_GUN_TO_LOCAL = Matrix({
        { 0, 1, 0, 0 },
        { 0, 0, 1, 0 },
        { 1, 0, 0, 0 },
        { 0, 0, 0, 1 },
    })

    local WM_HAND_OFFSET = Matrix()
    WM_HAND_OFFSET:Translate(Vector(10.8, -1.35, -3.15))
    WM_HAND_OFFSET:Rotate(Angle(-11, 2, 180))
    WM_HAND_OFFSET:Scale(Vector(0.92, 0.92, 0.92))

    local WM_DROP_OFFSET = Matrix()
    WM_DROP_OFFSET:Translate(Vector(0, 0, 2.2))
    WM_DROP_OFFSET:Scale(Vector(0.92, 0.92, 0.92))

    local PUMP_REST_GUN_Z = -2.14
    local MESHES = nil

    local function BuildBreacherMeshes()
        local PAL = {
            parkSteel   = {  36,  40,  46 }, -- Matte parkerized steel receiver
            bluedBarrel = {  48,  54,  62 }, -- Thin dark blued cut-off shotgun barrel
            chokeSteel  = { 128, 136, 148 }, -- Machined stainless serrated standoff breaching choke
            steelBright = { 164, 174, 186 }, -- Reciprocating stainless bolt & action bars
            steelDark   = {  24,  26,  30 }, -- Trigger guard, barrel clamp, rail, hinge
            rubberGrip  = {  20,  22,  25 }, -- Matte knurled pistol grip & vertical pump handle
            rubberRidge = {  34,  37,  42 }, -- Grip ribs
            boreBlack   = {   6,   7,   9 }, -- Deep 12ga barrel bore
            shellRed    = { 196,  32,  28 }, -- Tactical crimson frangible breaching shells
            brassRim    = { 216, 176,  68 }, -- 12ga brass hull rim
            tritium     = {  72, 255, 132 }, -- Rear ghost-ring tritium dots
            frontSight  = { 255, 120,  32 }, -- High-vis orange front bead
            safetyRed   = { 228,  42,  42 }, -- Fire safety indicator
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
            return math.Clamp(math.floor(col[1] * mul + spec * 210), 0, 255),
                   math.Clamp(math.floor(col[2] * mul + spec * 216), 0, 255),
                   math.Clamp(math.floor(col[3] * mul + spec * 226), 0, 255),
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
            local p000, p100 = Vector(x0, y0, z0), Vector(x1, y0, z0)
            local p110, p010 = Vector(x1, y1, z0), Vector(x0, y1, z0)
            local p001, p101 = Vector(x0, y0, z1), Vector(x1, y0, z1)
            local p111, p011 = Vector(x1, y1, z1), Vector(x0, y1, z1)
            PushQuad(tris, p001, p101, p111, p011, Vector( 0,  0,  1), col, spec, emissive)
            PushQuad(tris, p010, p110, p100, p000, Vector( 0,  0, -1), col, spec, emissive)
            PushQuad(tris, p100, p110, p111, p101, Vector( 1,  0,  0), col, spec, emissive)
            PushQuad(tris, p010, p000, p001, p011, Vector(-1,  0,  0), col, spec, emissive)
            PushQuad(tris, p010, p011, p111, p110, Vector( 0,  1,  0), col, spec, emissive)
            PushQuad(tris, p100, p101, p001, p000, Vector( 0, -1,  0), col, spec, emissive)
        end

        local function AddLoftedOct(tris, x0, y0a, y0b, z0a, z0b, b0, x1, y1a, y1b, z1a, z1b, b1, col, spec)
            local function MakeRing(x, ya, yb, za, zb, bv)
                return {
                    Vector(x, ya + bv, za), Vector(x, yb - bv, za),
                    Vector(x, yb, za + bv), Vector(x, yb, zb - bv),
                    Vector(x, yb - bv, zb), Vector(x, ya + bv, zb),
                    Vector(x, ya, zb - bv), Vector(x, ya, za + bv),
                }
            end
            local r0, r1 = MakeRing(x0, y0a, y0b, z0a, z0b, b0), MakeRing(x1, y1a, y1b, z1a, z1b, b1)
            local n = #r0
            for i = 1, n do
                local j = (i % n) + 1
                local fn = (r0[j] - r0[i]):Cross(r1[i] - r0[i]):GetNormalized()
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
                PushTri(tris, p00, na, p01, nb, p11, nb, col, spec, emissive)
                PushTri(tris, p00, na, p11, nb, p10, na, col, spec, emissive)
                if cap0 then PushTri(tris, c0, Vector(-1, 0, 0), p01, Vector(-1, 0, 0), p00, Vector(-1, 0, 0), col, spec, emissive) end
                if cap1 then PushTri(tris, c1, Vector( 1, 0, 0), p10, Vector( 1, 0, 0), p11, Vector( 1, 0, 0), col, spec, emissive) end
            end
        end

        local function AddCylZ(tris, cx, cy, z0, z1, r, sides, col, spec, emissive)
            local c0, c1 = Vector(cx, cy, z0), Vector(cx, cy, z1)
            for i = 0, sides - 1 do
                local a0, a1 = (i / sides) * math.pi * 2, ((i + 1) / sides) * math.pi * 2
                local ca0, sa0, ca1, sa1 = math.cos(a0), math.sin(a0), math.cos(a1), math.sin(a1)
                local p00, p01 = Vector(cx + ca0 * r, cy + sa0 * r, z0), Vector(cx + ca1 * r, cy + sa1 * r, z0)
                local p10, p11 = Vector(cx + ca0 * r, cy + sa0 * r, z1), Vector(cx + ca1 * r, cy + sa1 * r, z1)
                local na, nb = Vector(ca0, sa0, 0), Vector(ca1, sa1, 0)
                PushTri(tris, p00, na, p11, nb, p01, nb, col, spec, emissive)
                PushTri(tris, p00, na, p10, na, p11, nb, col, spec, emissive)
                PushTri(tris, c0, Vector(0, 0, -1), p00, Vector(0, 0, -1), p01, Vector(0, 0, -1), col, spec, emissive)
                PushTri(tris, c1, Vector(0, 0,  1), p11, Vector(0, 0,  1), p10, Vector(0, 0,  1), col, spec, emissive)
            end
        end

        -- 1. BODY MESH (Compact sawed-off Super-Shorty receiver, thin cut-off barrel, pistol grip, side saddle)
        local body = {}

        -- Chamfered matte parkerized steel receiver (x = -11.4..-1.8)
        AddLoftedOct(body, -11.4, -0.92, 0.92, -1.35, 1.82, 0.24, -1.8, -0.92, 0.92, -1.35, 1.82, 0.24, PAL.parkSteel, 0.42)
        -- Sloped receiver rear tang (no full stock — compact cut-off breacher!)
        AddLoftedOct(body, -13.2, -0.82, 0.82, -1.55, 1.25, 0.22, -11.4, -0.92, 0.92, -1.35, 1.78, 0.22, PAL.parkSteel, 0.38)
        -- Compact angled knurled tactical bird's-head pistol grip
        AddLoftedOct(body, -15.4, -0.68, 0.68, -4.45, -1.85, 0.18, -12.6, -0.78, 0.78, -1.75, 0.85, 0.20, PAL.rubberGrip, 0.18)
        AddLoftedOct(body, -16.2, -0.62, 0.62, -5.25, -4.15, 0.16, -14.8, -0.68, 0.68, -4.35, -1.95, 0.16, PAL.rubberRidge, 0.14)
        -- Rear steel sling loop stud on back of pistol grip
        AddCylX(body, -16.6, -15.6, 0, -4.65, 0.26, 0.26, 10, true, true, PAL.steelBright, 0.65)
        -- Trigger guard & curved steel trigger
        AddBox(body, -11.8, -7.8, -0.28, 0.28, -2.65, -2.32, PAL.steelDark, 0.35)
        AddBox(body, -8.1, -7.6, -0.28, 0.28, -2.65, -1.32, PAL.steelDark, 0.35)
        AddBox(body, -12.0, -11.4, -0.28, 0.28, -2.65, -1.32, PAL.steelDark, 0.35)
        AddBox(body, -10.3, -9.8, -0.14, 0.14, -2.28, -1.36, PAL.steelBright, 0.55)
        -- Red crossbolt fire safety pin
        AddBox(body, -11.2, -10.8, -0.96, 0.96, -1.15, -0.82, PAL.safetyRed, 0.2, true)
        -- Recessed ejection port + brushed stainless reciprocating bolt on right side (-Y)
        AddBox(body, -7.8, -4.2, -0.96, -0.84, 0.05, 1.18, PAL.boreBlack, 0.05)
        AddBox(body, -7.5, -4.6, -0.94, -0.72, 0.12, 1.08, PAL.steelBright, 0.78)
        -- Receiver cross-pins
        AddBox(body, -9.6, -9.2, -0.96, 0.96, -0.58, -0.24, PAL.steelBright, 0.55)
        AddBox(body, -6.2, -5.8, -0.96, 0.96, -0.58, -0.24, PAL.steelBright, 0.55)

        -- Top picatinny tactical rail + glowing green ghost-ring rear sight
        AddBox(body, -10.8, -2.2, -0.44, 0.44, 1.80, 2.08, PAL.steelDark, 0.32)
        for rx = -10.4, -2.8, 0.85 do
            AddBox(body, rx, rx + 0.42, -0.46, 0.46, 2.06, 2.18, PAL.parkSteel, 0.45)
        end
        AddBox(body, -10.6, -9.8, -0.42, -0.22, 2.16, 2.68, PAL.steelDark, 0.35)
        AddBox(body, -10.6, -9.8,  0.22,  0.42, 2.16, 2.68, PAL.steelDark, 0.35)
        AddBox(body, -10.65, -9.78, -0.37, -0.27, 2.40, 2.52, PAL.tritium, 0, true)
        AddBox(body, -10.65, -9.78,  0.27,  0.37, 2.40, 2.52, PAL.tritium, 0, true)

        -- THIN CUT-OFF 12-GAUGE BARREL (compact stubby breacher length: x = -1.8..10.2!)
        AddCylX(body, -1.8, 9.6, 0, 1.05, 0.52, 0.49, 16, false, true, PAL.bluedBarrel, 0.68)
        -- Hollow dark barrel bore at muzzle
        AddCylX(body, 9.4, 11.45, 0, 1.05, 0.34, 0.34, 12, false, true, PAL.boreBlack, 0.0)
        -- Machined stainless serrated STANDOFF BREACHING MUZZLE CROWN (x = 9.3..11.4)
        AddCylX(body, 9.2, 11.1, 0, 1.05, 0.62, 0.64, 14, true, true, PAL.chokeSteel, 0.82)
        -- 6 aggressive breaching teeth sticking out the cut-off muzzle tip!
        for ti = 0, 5 do
            local ang = (ti / 6) * math.pi * 2
            local ty, tz = math.cos(ang) * 0.54, 1.05 + math.sin(ang) * 0.54
            AddBox(body, 11.05, 11.72, ty - 0.11, ty + 0.11, tz - 0.11, tz + 0.11, PAL.steelBright, 0.85)
        end
        -- Front orange tritium bead sight on barrel band
        AddBox(body, 8.4, 9.2, -0.22, 0.22, 1.48, 1.98, PAL.steelDark, 0.35)
        AddBox(body, 8.5, 9.1, -0.11, 0.11, 1.94, 2.16, PAL.frontSight, 0, true)

        -- SHORT CUT-OFF UNDERBARREL MAGAZINE TUBE (x = -1.8..8.8) + Steel Barrel Clamp
        AddCylX(body, -1.8, 8.8, 0, -0.22, 0.44, 0.44, 14, false, true, PAL.parkSteel, 0.52)
        AddCylX(body, 8.6, 9.25, 0, -0.22, 0.48, 0.46, 14, true, true, PAL.steelDark, 0.48)
        -- Bolted figure-8 steel barrel clamp linking barrel & mag tube
        AddBox(body, 7.6, 8.4, -0.58, 0.58, -0.72, 1.56, PAL.steelDark, 0.42)
        AddCylX(body, 7.55, 8.45, 0.58, 0.42, 0.14, 0.14, 8, true, true, PAL.steelBright, 0.72)
        -- Twin polished steel action bars connecting pump to receiver
        AddBox(body, -2.0, 7.5, -0.56, -0.42, -0.35, -0.14, PAL.steelBright, 0.72)
        AddBox(body, -2.0, 7.5,  0.42,  0.56, -0.35, -0.14, PAL.steelBright, 0.72)

        -- Left-side Tactical 4-Shell Breaching Saddle (+Y side)
        AddBox(body, -9.8, -3.4, 0.92, 1.12, -0.55, 0.95, PAL.steelDark, 0.25)
        for si = 0, 3 do
            local sx = -8.9 + si * 1.48
            AddCylZ(body, sx, 1.38, -0.82, 0.96, 0.36, 10, PAL.shellRed, 0.32)
            AddCylZ(body, sx, 1.38,  0.92, 1.24, 0.38, 10, PAL.brassRim, 0.75)
        end

        -- 2. SLIDING PUMP + BOTTOM VERTICAL FOLDING PUMP HANDLE! (slides back & forth on ValveBiped.Pump!)
        local pump = {}
        -- Compact ribbed tubular pump collar wrapping the short mag tube (x = 0.6..6.8)
        AddCylX(pump, 0.6, 6.8, 0, -0.22, 0.66, 0.66, 14, true, true, PAL.rubberGrip, 0.20)
        for rx = 1.0, 6.2, 0.72 do
            AddCylX(pump, rx, rx + 0.34, 0, -0.22, 0.71, 0.71, 14, true, true, PAL.rubberRidge, 0.25)
        end
        -- Bottom picatinny rail & rugged folding steel hinge block underneath pump
        AddBox(pump, 1.6, 5.8, -0.44, 0.44, -1.16, -0.78, PAL.steelDark, 0.42)
        AddBox(pump, 2.5, 4.9, -0.52, 0.52, -1.72, -1.08, PAL.parkSteel, 0.52)
        AddCylX(pump, 2.4, 5.0, 0, -1.42, 0.22, 0.22, 10, true, true, PAL.steelBright, 0.72)
        -- THE SIGNATURE BOTTOM VERTICAL PUMP HANDLE (angled slightly forward like Serbu Super-Shorty!)
        AddLoftedOct(pump, 2.9, -0.50, 0.50, -5.65, -1.58, 0.16, 4.7, -0.50, 0.50, -5.35, -1.58, 0.16, PAL.rubberGrip, 0.22)
        -- Horizontal knurled grip rings along the vertical pump handle
        for gz = -5.1, -2.2, 0.62 do
            AddBox(pump, 2.82, 4.76, -0.54, 0.54, gz, gz + 0.28, PAL.rubberRidge, 0.24)
        end
        -- Steel pommel cap at bottom of vertical pump handle
        AddBox(pump, 2.8, 4.75, -0.52, 0.52, -5.85, -5.52, PAL.steelDark, 0.52)

        -- 3. SINGLE BREACHING SHELL MESH (for live thumb-reload on ValveBiped.square!)
        local shell = {}
        AddCylX(shell, -1.1, 0.9, 0, 0, 0.38, 0.38, 10, true, true, PAL.shellRed, 0.35)
        AddCylX(shell, -1.45, -1.05, 0, 0, 0.41, 0.40, 10, true, true, PAL.brassRim, 0.78)

        return {
            body  = Compile(body),
            pump  = Compile(pump),
            shell = Compile(shell),
        }
    end

    local function EnsureMeshes()
        if not MESHES then MESHES = BuildBreacherMeshes() end
        return MESHES
    end

    local function DrawBreacher(gunMat, pumpSlideX)
        local meshes = EnsureMeshes()
        if not meshes then return end

        render.SetMaterial(GunMat)
        render.SetColorModulation(1, 1, 1)

        cam.PushModelMatrix(gunMat)
            meshes.body:Draw()
        cam.PopModelMatrix()

        local pOff = Matrix()
        pOff:Translate(Vector(pumpSlideX or 0, 0, 0))
        cam.PushModelMatrix(gunMat * pOff)
            meshes.pump:Draw()
        cam.PopModelMatrix()
    end

    function SWEP:PreDrawViewModel()
        render.SetBlend(0)
        render.MaterialOverride(InvisMat)
        render.OverrideDepthEnable(true, false)
    end

    hook.Add("PreDrawPlayerHands", "TBMG_Breacher_RestoreHands", function(hands, vm, ply, wep)
        if IsValid(wep) and wep:GetClass() == "weapon_tbmg_breaching_shotgun" then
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
        local gunBone = vm:LookupBone("ValveBiped.Gun")
        if not gunBone then return end
        local rawGunMat = vm:GetBoneMatrix(gunBone)
        if not rawGunMat then return end

        local gunMat = rawGunMat * VM_GUN_TO_LOCAL

        -- Live 1-to-1 pump travel driven directly by HL2 ValveBiped.Pump bone!
        local pumpSlideX = 0
        local pumpBone = vm:LookupBone("ValveBiped.Pump")
        local invRaw = rawGunMat:GetInverseTR() or rawGunMat:GetInverse()
        if pumpBone and invRaw then
            local rawPumpMat = vm:GetBoneMatrix(pumpBone)
            if rawPumpMat then
                local relPump = (invRaw * rawPumpMat):GetTranslation()
                pumpSlideX = math.Clamp(relPump.z - PUMP_REST_GUN_Z, -5.2, 0.5)
            end
        end

        DrawBreacher(gunMat, pumpSlideX)

        -- Render red-and-brass 12ga shell right in thumb during reload!
        if self.GetReloading and self:GetReloading() then
            local sqBone = vm:LookupBone("ValveBiped.square")
            if sqBone then
                local sqMat = vm:GetBoneMatrix(sqBone)
                if sqMat then
                    local meshes = EnsureMeshes()
                    if meshes and meshes.shell then
                        render.SetMaterial(GunMat)
                        cam.PushModelMatrix(sqMat * VM_GUN_TO_LOCAL)
                            meshes.shell:Draw()
                        cam.PopModelMatrix()
                    end
                end
            end
        end
    end

    function SWEP:DrawWorldModel()
        local owner = self:GetOwner()
        local gunMat = nil
        if IsValid(owner) then
            if TBMG_SWATGRIP then TBMG_SWATGRIP.Watch(owner) end
            local handBone = owner:LookupBone("ValveBiped.Bip01_R_Hand")
            if handBone then
                local hm = owner:GetBoneMatrix(handBone)
                if hm then gunMat = hm * WM_HAND_OFFSET end
            end
        end
        if not gunMat then
            local base = Matrix()
            base:Translate(self:GetPos())
            base:Rotate(self:GetAngles())
            gunMat = base * WM_DROP_OFFSET
        end

        local pumpSlideX = 0
        local lastShot = (self.GetLastShotTime and self:GetLastShotTime()) or 0
        local dt = CurTime() - lastShot
        if dt > 0.25 and dt < 0.65 then
            pumpSlideX = -3.4 * math.sin(((dt - 0.25) / 0.40) * math.pi)
        end

        DrawBreacher(gunMat, pumpSlideX)
    end
end
