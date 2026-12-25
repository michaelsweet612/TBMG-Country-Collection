--[[===========================================================================
    Breaching C4 (Military M112 C4 Demolition Charge + M57 Remote Clacker)
    ---------------------------------------------------------------------------
    Part of "TbMg's Country Collection" (Q -> Weapons -> TbMg's Country Collection).
      • Studio-shaded procedural 3D IMesh Military M112 C4 Brick (olive-drab
        wrapped demolition blocks, nylon Velcro cinch straps, recessed digital
        timer keypad with glowing red LCD, red/blue copper blasting cap wires,
        and blinking armed LED) + M57 Remote Detonator Clacker!
      • [LMB] Plant C4 onto any door, wall, floor, or prop (up to 102u).
      • [RMB] / [R] Squeeze the M57 clacker to detonate all planted charges!
      • Instantly unlocks and blasts locked/barricaded doors violently wide open!
===========================================================================--]]

AddCSLuaFile()

game.AddAmmoType({
    name     = "TBMG_BreachingC4",
    dmgtype  = DMG_BLAST,
    tracer   = TRACER_NONE,
    plydmg   = 280,
    npcdmg   = 280,
    force    = 3200,
    maxcarry = 10,
})

SWEP.PrintName       = "Breaching C4"
SWEP.Author          = "TbMg's Country Collection"
SWEP.Category        = "TbMg's Country Collection"
SWEP.Instructions    = "[LMB] Plant C4 on Door/Wall • [RMB] Detonate Planted Charges • Unlocks & blasts doors wide open!"
SWEP.Purpose         = "Military M112 tactical breaching C4 charge with M57 remote clacker detonator."

SWEP.Spawnable       = true
SWEP.AdminOnly       = false

SWEP.Slot            = 4
SWEP.SlotPos         = 7
SWEP.DrawAmmo        = true
SWEP.DrawCrosshair   = true
SWEP.DrawWeaponInfoBox = false
SWEP.BounceWeaponIcon  = false
SWEP.AutoSwitchTo    = false
SWEP.AutoSwitchFrom  = false

SWEP.ViewModel       = "models/weapons/c_slam.mdl"
SWEP.WorldModel      = "models/weapons/w_slam.mdl"
SWEP.ViewModelFOV    = 62
SWEP.UseHands        = true
SWEP.HoldType        = "slam"

SWEP.Primary.ClipSize      = -1
SWEP.Primary.DefaultClip   = 4
SWEP.Primary.Automatic     = false
SWEP.Primary.Ammo          = "TBMG_BreachingC4"

SWEP.Secondary.ClipSize    = -1
SWEP.Secondary.DefaultClip = -1
SWEP.Secondary.Automatic   = false
SWEP.Secondary.Ammo        = "none"

local DOOR_CLASSES = {
    prop_door_rotating = true,
    func_door_rotating = true,
    func_door          = true,
}

function SWEP:SetupDataTables()
    self:NetworkVar("Int",   0, "PlantedCount")
    self:NetworkVar("Float", 0, "LastClackTime")
end

function SWEP:Initialize()
    self:SetHoldType(self.HoldType)
    self:SetColor(Color(255, 255, 255, 255))
end

function SWEP:SyncPlantedCount()
    if not SERVER then return end
    local owner = self:GetOwner()
    local list = IsValid(owner) and owner._TBMG_PlantedC4 or {}
    local clean = {}
    for _, ent in ipairs(list) do
        if IsValid(ent) and not ent.Detonated then
            clean[#clean + 1] = ent
        end
    end
    if IsValid(owner) then owner._TBMG_PlantedC4 = clean end
    if self.SetPlantedCount then
        self:SetPlantedCount(#clean)
    end
end

function SWEP:Deploy()
    self:SetHoldType(self.HoldType)
    self:SendWeaponAnim(ACT_SLAM_TRIPMINE_DRAW)
    self:SetNextPrimaryFire(CurTime() + 0.45)
    self:SetNextSecondaryFire(CurTime() + 0.35)
    if SERVER then self:SyncPlantedCount() end
    return true
end

function SWEP:PrimaryAttack()
    local owner = self:GetOwner()
    if not IsValid(owner) or not owner:IsPlayer() then return end
    if owner:GetAmmoCount(self.Primary.Ammo) <= 0 then
        if IsFirstTimePredicted() then
            self:EmitSound("buttons/button10.wav", 65, 110)
        end
        self:SetNextPrimaryFire(CurTime() + 0.4)
        return
    end

    local tr = util.TraceLine({
        start  = owner:EyePos(),
        endpos = owner:EyePos() + owner:GetAimVector() * 102,
        filter = owner,
    })

    if not tr.Hit or tr.HitSky then
        if IsFirstTimePredicted() then
            self:EmitSound("buttons/button10.wav", 65, 95)
        end
        self:SetNextPrimaryFire(CurTime() + 0.35)
        return
    end

    local now = CurTime()
    self:SetNextPrimaryFire(now + 0.85)
    self:SetNextSecondaryFire(now + 0.4)
    self:SendWeaponAnim(ACT_SLAM_TRIPMINE_ATTACH)
    owner:SetAnimation(PLAYER_ATTACK1)

    if IsFirstTimePredicted() then
        self:EmitSound("buttons/button17.wav", 80, 112)
        self:EmitSound("physics/plastic/plastic_box_impact_hard2.wav", 72, 108)
    end

    if not SERVER then return end

    local c4 = ents.Create("ent_tbmg_c4")
    if not IsValid(c4) then return end

    local ang = tr.HitNormal:Angle()
    ang:RotateAroundAxis(ang:Right(), -90)
    c4:SetPos(tr.HitPos + tr.HitNormal * 1.4)
    c4:SetAngles(ang)
    c4:SetOwner(owner)
    c4.Planter = owner
    c4.SurfaceNormal = tr.HitNormal
    c4:Spawn()

    if IsValid(tr.Entity) and not tr.Entity:IsWorld() then
        if DOOR_CLASSES[tr.Entity:GetClass()] then
            c4.AttachedDoor = tr.Entity
            c4:SetParent(tr.Entity)
        elseif tr.Entity:GetClass() == "prop_physics" or tr.Entity:GetClass() == "prop_physics_multiplayer" then
            c4:SetParent(tr.Entity)
        end
    end

    owner:RemoveAmmo(1, self.Primary.Ammo)
    owner._TBMG_PlantedC4 = owner._TBMG_PlantedC4 or {}
    owner._TBMG_PlantedC4[#owner._TBMG_PlantedC4 + 1] = c4
    self:SyncPlantedCount()

    local wepRef = self
    timer.Simple(0.32, function()
        if IsValid(wepRef) and IsValid(owner) and owner:GetActiveWeapon() == wepRef then
            wepRef:SendWeaponAnim(ACT_SLAM_DETONATOR_IDLE)
        end
    end)
end

function SWEP:SecondaryAttack()
    local owner = self:GetOwner()
    if not IsValid(owner) or not owner:IsPlayer() then return end

    local now = CurTime()
    self:SetNextSecondaryFire(now + 0.65)
    self:SetNextPrimaryFire(now + 0.5)

    local count = (self.GetPlantedCount and self:GetPlantedCount()) or 0
    if SERVER then
        self:SyncPlantedCount()
        count = (self.GetPlantedCount and self:GetPlantedCount()) or 0
    end

    if count <= 0 then
        if IsFirstTimePredicted() then
            self:EmitSound("buttons/button10.wav", 65, 95)
        end
        return
    end

    if self.SetLastClackTime then self:SetLastClackTime(now) end
    self:SendWeaponAnim(ACT_SLAM_DETONATOR_DETONATE)
    owner:SetAnimation(PLAYER_ATTACK1)
    if IsFirstTimePredicted() then
        self:EmitSound("buttons/button15.wav", 78, 130)
    end

    if not SERVER then return end

    local toBlow = {}
    for _, ent in ipairs(owner._TBMG_PlantedC4 or {}) do
        if IsValid(ent) and not ent.Detonated then
            ent:SetNWBool("TBMG_C4Triggered", true)
            toBlow[#toBlow + 1] = ent
        end
    end

    for idx, c4 in ipairs(toBlow) do
        local delay = 0.22 + (idx - 1) * 0.08
        timer.Simple(delay, function()
            if IsValid(c4) and not c4.Detonated then
                c4:Detonate(owner)
            end
        end)
    end
end

function SWEP:Reload()
    self:SecondaryAttack()
end

-- ============================================================================
-- CLIENT: STUDIO-SHADED 3D M112 C4 CHARGE + M57 REMOTE CLACKER DETONATOR
-- ============================================================================
if CLIENT then
    local SelectIconMat = Material("entities/weapon_tbmg_c4.png", "noclamp smooth")
    function SWEP:DrawWeaponSelection(x, y, wide, tall, alpha)
        local size = math.min(wide, tall) - 8
        local ix = x + math.floor((wide - size) * 0.5)
        local iy = y + math.floor((tall - size) * 0.5)
        surface.SetDrawColor(255, 255, 255, alpha)
        surface.SetMaterial(SelectIconMat)
        surface.DrawTexturedRect(ix, iy, size, size)
    end

    local InvisMat = CreateMaterial("tbmg_c4_invis_v2", "UnlitGeneric", {
        ["$basetexture"] = "color/white",
        ["$alpha"]       = "0",
        ["$translucent"] = "1",
    })
    local C4Mat = CreateMaterial("tbmg_c4_sculpt_v2", "UnlitGeneric", {
        ["$basetexture"] = "color/white",
        ["$vertexcolor"] = "1",
        ["$nocull"]      = "1",
    })

    -- Shared global builder so `ent_tbmg_c4` renders the EXACT same AAA C4 brick when planted on doors!
    TBMG_C4_MESHES = TBMG_C4_MESHES or nil

    function TBMG_GetC4Meshes()
        if TBMG_C4_MESHES then return TBMG_C4_MESHES, C4Mat end

        local PAL = {
            olivePack   = {  84,  92,  66 }, -- Military M112 olive-drab C4 wrapper
            oliveSeam   = {  62,  70,  48 }, -- Folded wrapper seam
            nylonBlack  = {  22,  24,  28 }, -- Heavy black Velcro tactical cinch straps
            steelCase   = {  46,  52,  60 }, -- Machined aluminum detonator housing
            steelBright = { 156, 166, 178 }, -- Buckle clasps, blasting cap crimps, safety bail
            lcdDark     = {  24,  10,  10 }, -- Recessed LED/LCD screen backing
            lcdRed      = { 255,  54,  40 }, -- Glowing digital readout segments
            keyGray     = { 108, 114, 124 }, -- Tactile rubber keypad buttons
            wireRed     = { 216,  38,  32 }, -- Red detonator copper lead
            wireBlue    = {  38, 126, 224 }, -- Blue detonator copper lead
            wireYellow  = { 235, 192,  36 }, -- Yellow arming wire
            clackOlive  = {  58,  66,  52 }, -- M57 military clacker grip body
            clackLever  = {  32,  36,  40 }, -- M57 squeeze lever
            ledGreen    = {  68, 255, 130 }, -- Ready status LED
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
            local botBounce = math.max(0, -n.z) * 0.10
            local spec = (specBoost and specBoost > 0) and (math.pow(math.max(0, n:Dot(HALF_KEY)), 16) * specBoost) or 0
            local mul = 0.45 + math.pow(d1, 1.12) * 0.56 + d2 + upLift + botBounce
            return math.Clamp(math.floor(col[1] * mul + spec * 205), 0, 255),
                   math.Clamp(math.floor(col[2] * mul + spec * 212), 0, 255),
                   math.Clamp(math.floor(col[3] * mul + spec * 222), 0, 255),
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

        -- 1. PLANTED / HELD MILITARY M112 C4 DEMOLITION CHARGE (flat on XY plane, Z+ facing outward!)
        local brick = {}
        -- Twin olive-drab M112 demolition blocks packed side-by-side
        AddBox(brick, -4.4, -0.15, -3.1, 3.1, 0.0, 2.05, PAL.olivePack, 0.16)
        AddBox(brick,  0.15, 4.4,  -3.1, 3.1, 0.0, 2.05, PAL.olivePack, 0.16)
        AddBox(brick, -0.20, 0.20, -3.05, 3.05, 0.05, 1.92, PAL.oliveSeam, 0.12)
        -- Matte-black Velcro tactical cinch straps & brushed steel buckles
        for _, sy in ipairs({ -2.15, 2.15 }) do
            AddBox(brick, -4.52, 4.52, sy - 0.42, sy + 0.42, -0.05, 2.18, PAL.nylonBlack, 0.18)
            AddBox(brick,  2.85, 3.65, sy - 0.52, sy + 0.52, 2.02, 2.34, PAL.steelBright, 0.72)
        end
        -- Machined tactical digital timer & radio receiver module on top face
        AddBox(brick, -3.1, 2.6, -1.85, 1.85, 2.05, 2.82, PAL.steelCase, 0.48)
        -- Recessed LCD screen + glowing red armed readout bar
        AddBox(brick, -2.65, 1.65,  0.45, 1.52, 2.78, 2.90, PAL.lcdDark, 0.1)
        AddBox(brick, -2.35, -1.55, 0.72, 1.24, 2.86, 2.94, PAL.lcdRed, 0, true)
        AddBox(brick, -1.30, -0.55, 0.72, 1.24, 2.86, 2.94, PAL.lcdRed, 0, true)
        AddBox(brick, -0.25,  0.45, 0.72, 1.24, 2.86, 2.94, PAL.lcdRed, 0, true)
        AddBox(brick,  0.70,  1.35, 0.72, 1.24, 2.86, 2.94, PAL.lcdRed, 0, true)
        -- 8 raised rubber keypad buttons (2 rows x 4 cols)
        for row = 0, 1 do
            for col = 0, 3 do
                local kx = -2.45 + col * 1.08
                local ky = -1.45 + row * 0.78
                AddBox(brick, kx, kx + 0.78, ky, ky + 0.52, 2.80, 2.98, PAL.keyGray, 0.25)
            end
        end
        -- Brushed steel blasting-cap crimps & insulated red/blue/yellow detonator leads!
        AddCylZ(brick, 3.25,  0.65, 1.45, 2.65, 0.28, 10, PAL.steelBright, 0.78)
        AddCylZ(brick, 3.25, -0.65, 1.45, 2.65, 0.28, 10, PAL.steelBright, 0.78)
        -- Wire arches looping cleanly from timer into blasting caps
        AddBox(brick, 2.45, 3.35,  0.52,  0.76, 2.55, 2.78, PAL.wireRed, 0.35)
        AddBox(brick, 2.45, 3.35, -0.76, -0.52, 2.55, 2.78, PAL.wireBlue, 0.35)
        AddBox(brick, 2.45, 3.15, -0.14,  0.14, 2.40, 2.62, PAL.wireYellow, 0.35)
        -- Status LED bezel on corner of timer
        AddCylZ(brick, 2.15, 1.12, 2.80, 3.04, 0.24, 10, PAL.lcdRed, 0, true)
        -- Mini RF whip antenna stub on receiver
        AddCylZ(brick, -2.75, 1.55, 2.80, 4.45, 0.11, 8, PAL.nylonBlack, 0.35)

        -- 2. M57 MILITARY REMOTE CLACKER DETONATOR (held in right hand after planting!)
        local clacker = {}
        -- Ergonomic tapered olive/charcoal clacker body
        AddBox(clacker, -1.6, 1.6, -1.05, 1.05, -2.6, 2.4, PAL.clackOlive, 0.32)
        AddBox(clacker, -1.7, 1.7, -1.12, 1.12, -2.8, -2.1, PAL.nylonBlack, 0.25)
        -- Steel wire safety bail & firing squeeze lever on top
        AddBox(clacker, -1.35, 1.35, -0.65, 0.65, 2.4, 3.35, PAL.clackLever, 0.45)
        AddBox(clacker, -1.55, -1.25, -0.82, 0.82, 2.3, 3.65, PAL.steelBright, 0.78)
        AddBox(clacker,  1.25,  1.55, -0.82, 0.82, 2.3, 3.65, PAL.steelBright, 0.78)
        AddBox(clacker, -1.55,  1.55, -0.82, -0.58, 3.45, 3.72, PAL.steelBright, 0.78)
        -- Red fire button & green/red RF armed status LEDs + top antenna
        AddCylZ(clacker, 0, 1.08, 0.3, 1.35, 0.48, 12, PAL.lcdRed, 0.35, true)
        AddBox(clacker, -1.05, -0.55, 1.04, 1.18, 1.45, 1.85, PAL.ledGreen, 0, true)
        AddCylZ(clacker, -1.05, 0, 2.4, 5.4, 0.12, 8, PAL.nylonBlack, 0.35)

        TBMG_C4_MESHES = {
            brick   = Compile(brick),
            clacker = Compile(clacker),
        }
        return TBMG_C4_MESHES, C4Mat
    end

    function SWEP:PreDrawViewModel()
        render.SetBlend(0)
        render.MaterialOverride(InvisMat)
        render.OverrideDepthEnable(true, false)
    end

    hook.Add("PreDrawPlayerHands", "TBMG_C4_RestoreHands", function(hands, vm, ply, wep)
        if IsValid(wep) and wep:GetClass() == "weapon_tbmg_c4" then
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
        local meshes, mat = TBMG_GetC4Meshes()
        if not meshes then return end

        local owner = self:GetOwner()
        if not IsValid(owner) then return end
        local planted = (self.GetPlantedCount and self:GetPlantedCount()) or 0
        local hasAmmo = owner:GetAmmoCount(self.Primary.Ammo) > 0

        local bR = vm:LookupBone("ValveBiped.Bip01_R_Hand")
        if not bR then return end
        local mR = vm:GetBoneMatrix(bR)
        if not mR then return end

        render.SetMaterial(mat)
        render.SetColorModulation(1, 1, 1)

        if planted > 0 then
            -- Show M57 Remote Clacker Detonator in right hand (with squeeze animation on click!)
            local dt = CurTime() - ((self.GetLastClackTime and self:GetLastClackTime()) or 0)
            local squeeze = (dt >= 0 and dt < 0.25) and math.sin((dt / 0.25) * math.pi) or 0
            local off = Matrix()
            off:Translate(Vector(2.8, -1.2 - squeeze * 0.6, 0.2))
            off:Rotate(Angle(10 - squeeze * 14, -85, 165))
            off:Scale(Vector(0.88, 0.88, 0.88))
            cam.PushModelMatrix(mR * off)
                meshes.clacker:Draw()
            cam.PopModelMatrix()
        elseif hasAmmo then
            -- Show Military M112 C4 Demolition Charge cleanly held ready to plant!
            local off = Matrix()
            off:Translate(Vector(3.4, -1.8, 0.8))
            off:Rotate(Angle(-72, -18, 175))
            off:Scale(Vector(0.82, 0.82, 0.82))
            cam.PushModelMatrix(mR * off)
                meshes.brick:Draw()
            cam.PopModelMatrix()
        end
    end

    function SWEP:DrawWorldModel()
        local meshes, mat = TBMG_GetC4Meshes()
        if not meshes then return end

        local owner = self:GetOwner()
        local planted = (self.GetPlantedCount and self:GetPlantedCount()) or 0
        local m = Matrix()
        if IsValid(owner) then
            local bR = owner:LookupBone("ValveBiped.Bip01_R_Hand")
            local mR = bR and owner:GetBoneMatrix(bR)
            if mR then
                local off = Matrix()
                off:Translate(Vector(3.2, -1.4, 0.5))
                off:Rotate(planted > 0 and Angle(0, -80, 170) or Angle(-70, -15, 170))
                off:Scale(Vector(0.85, 0.85, 0.85))
                m = mR * off
            end
        else
            m:Translate(self:GetPos() + Vector(0, 0, 1.5))
            m:Rotate(self:GetAngles())
            m:Scale(Vector(0.95, 0.95, 0.95))
        end

        render.SetMaterial(mat)
        render.SetColorModulation(1, 1, 1)
        cam.PushModelMatrix(m)
            if planted > 0 then meshes.clacker:Draw() else meshes.brick:Draw() end
        cam.PopModelMatrix()
    end

    function SWEP:DrawHUD()
        local owner = self:GetOwner()
        if not IsValid(owner) then return end
        local planted = (self.GetPlantedCount and self:GetPlantedCount()) or 0
        local tr = util.TraceLine({
            start  = owner:EyePos(),
            endpos = owner:EyePos() + owner:GetAimVector() * 102,
            filter = owner,
        })
        local onDoor = tr.Hit and IsValid(tr.Entity) and DOOR_CLASSES[tr.Entity:GetClass()]
        local sw, sh = ScrW(), ScrH()
        local y = sh - 122

        local text, col
        if planted > 0 then
            text = string.format("BREACHING C4 ARMED (%d)  •  [RMB] DETONATE  |  [LMB] PLANT ANOTHER", planted)
            col = Color(255, 115, 65)
        elseif onDoor then
            text = "DOOR TARGETED  •  [LMB] PLANT BREACHING C4"
            col = Color(255, 205, 70)
        elseif tr.Hit and not tr.HitSky then
            text = "[LMB] PLANT BREACHING C4  •  [RMB] DETONATE"
            col = Color(220, 228, 238)
        else
            text = "MOVE CLOSER TO A DOOR OR WALL TO PLANT C4"
            col = Color(165, 175, 190)
        end

        surface.SetFont("DermaDefaultBold")
        local tw = surface.GetTextSize(text)
        local bw = tw + 28
        draw.RoundedBox(6, math.floor((sw - bw) * 0.5), y, bw, 30, Color(14, 18, 24, 210))
        draw.SimpleText(text, "DermaDefaultBold", sw * 0.5, y + 15, col, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end
end
