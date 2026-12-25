--[[===========================================================================
    The Big Grenade (Giant Heavy Fragmentation Grenade — 500 DMG Lethal Blast)
    ---------------------------------------------------------------------------
    Part of "TbMg's Country Collection" (Q -> Weapons -> TbMg's Country Collection).
      • Oversized sculpted 3D giant military grenade in first-person & worldmodel.
      • [LMB] Heavy Throw  |  [RMB] Underhand Lob
      • Detonates after a 2.85s blinking fuse with a colossal 500-damage blast
        that wipes out everyone exposed in the blast zone!
===========================================================================--]]

AddCSLuaFile()

game.AddAmmoType({
    name     = "TBMG_BigGrenade",
    dmgtype  = DMG_BLAST,
    tracer   = TRACER_NONE,
    plydmg   = 500,
    npcdmg   = 500,
    force    = 4000,
    maxcarry = 12,
})

SWEP.PrintName       = "The Big Grenade"
SWEP.Author          = "TbMg's Country Collection"
SWEP.Category        = "TbMg's Country Collection"
SWEP.Instructions    = "[LMB] Heavy Throw • [RMB] Underhand Lob • Massive 500-DMG lethal blast zone!"
SWEP.Purpose         = "A giant heavy grenade that creates a massive 500-damage explosion wiping out anyone in the blast zone."

SWEP.Spawnable       = true
SWEP.AdminOnly       = false

SWEP.Slot            = 4
SWEP.SlotPos         = 6
SWEP.DrawAmmo        = true
SWEP.DrawCrosshair   = true
SWEP.AutoSwitchTo    = false
SWEP.AutoSwitchFrom  = false

SWEP.ViewModel       = "models/weapons/c_grenade.mdl"
SWEP.WorldModel      = "models/weapons/w_grenade.mdl"
SWEP.ViewModelFOV    = 62
SWEP.UseHands        = true
SWEP.HoldType        = "grenade"

SWEP.Primary.ClipSize      = -1
SWEP.Primary.DefaultClip   = 4
SWEP.Primary.Automatic     = false
SWEP.Primary.Ammo          = "TBMG_BigGrenade"

SWEP.Secondary.ClipSize    = -1
SWEP.Secondary.DefaultClip = -1
SWEP.Secondary.Automatic   = false
SWEP.Secondary.Ammo        = "none"

if CLIENT then
    SWEP.WepSelectIcon = surface.GetTextureID("entities/weapon_tbmg_big_grenade")
end

function SWEP:Initialize()
    self:SetHoldType(self.HoldType)
    self:SetColor(Color(255, 255, 255, 255))
end

function SWEP:Deploy()
    self:SetHoldType(self.HoldType)
    self:SendWeaponAnim(ACT_VM_DRAW)
    self:SetNextPrimaryFire(CurTime() + 0.45)
    self:SetNextSecondaryFire(CurTime() + 0.45)
    return true
end

function SWEP:ThrowBigGrenade(speed, lift)
    local owner = self:GetOwner()
    if not IsValid(owner) or not owner:IsPlayer() then return end
    if owner:GetAmmoCount(self.Primary.Ammo) <= 0 then return end

    local now = CurTime()
    self:SetNextPrimaryFire(now + 1.45)
    self:SetNextSecondaryFire(now + 1.45)
    self:SendWeaponAnim(ACT_VM_THROW)
    owner:SetAnimation(PLAYER_ATTACK1)
    if IsFirstTimePredicted() then
        self:EmitSound("weapons/pinpull.wav", 75, 86, 0.9, CHAN_ITEM)
    end

    if not SERVER then return end
    local wepRef = self
    local plyRef = owner
    timer.Simple(0.38, function()
        if not IsValid(wepRef) or not IsValid(plyRef) or not plyRef:Alive() then return end
        if plyRef:GetAmmoCount(wepRef.Primary.Ammo) <= 0 then return end

        local aim = plyRef:GetAimVector()
        local spawnPos = plyRef:GetShootPos() + aim * 24 + plyRef:GetRight() * 7 - Vector(0, 0, 5)
        local tr = util.TraceLine({
            start  = plyRef:GetShootPos(),
            endpos = spawnPos,
            filter = { plyRef, wepRef },
            mask   = MASK_SOLID_BRUSHONLY,
        })
        if tr.Hit then spawnPos = tr.HitPos - aim * 8 end

        local nade = ents.Create("ent_tbmg_big_grenade")
        if not IsValid(nade) then return end
        nade:SetPos(spawnPos)
        nade:SetAngles(plyRef:EyeAngles())
        nade:SetOwner(plyRef)
        nade.Thrower   = plyRef
        nade.WeaponEnt = wepRef
        nade:Spawn()
        nade:Activate()

        local phys = nade:GetPhysicsObject()
        if IsValid(phys) then
            phys:SetVelocity(aim * speed + plyRef:GetVelocity() + Vector(0, 0, lift))
            phys:AddAngleVelocity(Vector(math.Rand(-220, 220), math.Rand(-220, 220), math.Rand(-220, 220)))
        end

        plyRef:RemoveAmmo(1, wepRef.Primary.Ammo)
        plyRef:EmitSound("weapons/slam/throw.wav", 80, 76, 0.95, CHAN_WEAPON)

        if plyRef:GetAmmoCount(wepRef.Primary.Ammo) <= 0 then
            timer.Simple(0.35, function()
                if IsValid(plyRef) and IsValid(wepRef) and plyRef:GetAmmoCount(wepRef.Primary.Ammo) <= 0 then
                    plyRef:StripWeapon(wepRef:GetClass())
                end
            end)
        else
            wepRef:SendWeaponAnim(ACT_VM_DRAW)
        end
    end)
end

function SWEP:PrimaryAttack()
    self:ThrowBigGrenade(760, 120)
end

function SWEP:SecondaryAttack()
    self:ThrowBigGrenade(340, 65)
end

-- ============================================================================
-- CLIENT: GIANT SCULPTED 3D GRENADE OVERLAY (ZERO-TINT C_HANDS!)
-- ============================================================================
if CLIENT then
    local InvisMat = CreateMaterial("tbmg_big_grenade_invis_v1", "UnlitGeneric", {
        ["$basetexture"] = "color/white",
        ["$alpha"]       = "0",
        ["$translucent"] = "1",
        ["$no_draw"]     = "1",
    })

    local NadeMat = CreateMaterial("tbmg_big_grenade_mat_v1", "UnlitGeneric", {
        ["$basetexture"] = "color/white",
        ["$vertexcolor"] = "1",
        ["$nocull"]      = "1",
    })

    local IconMat = Material("entities/weapon_tbmg_big_grenade.png", "smooth mips")
    local BigNadeMesh = nil

    local function BuildBigNadeMesh()
        local PAL = {
            olive     = {  62,  94,  50 }, -- Military olive fragmentation body
            oliveDark = {  38,  60,  32 }, -- Deep waffle grooves & bottom cap
            hazard    = { 244, 198,  42 }, -- High-vis yellow mega-explosive band
            collar    = { 154, 140,  74 }, -- Heavy brass fuse housing
            spoon     = {  76,  84,  94 }, -- Steel safety lever spoon
            ring      = { 200, 208, 220 }, -- Oversized steel pull-pin ring
            ledRed    = { 255,  52,  36 }, -- Glowing armed warning LED
        }

        local KEY_DIR  = Vector(0.35, 0.55, 0.76):GetNormalized()
        local FILL_DIR = Vector(-0.55, -0.45, 0.40):GetNormalized()
        local VIEW_DIR = Vector(-0.62, 0.45, 0.42):GetNormalized()
        local HALF_KEY = (KEY_DIR + VIEW_DIR):GetNormalized()

        local function Shade(col, norm, spec, emissive)
            if emissive then return col[1], col[2], col[3], 255 end
            local n = norm:GetNormalized()
            local d1 = math.Clamp(n:Dot(KEY_DIR) * 0.5 + 0.5, 0, 1)
            local d2 = math.max(0, n:Dot(FILL_DIR)) * 0.28
            local sp = (spec and spec > 0) and (math.pow(math.max(0, n:Dot(HALF_KEY)), 16) * spec) or 0
            local mul = 0.46 + math.pow(d1, 1.15) * 0.58 + d2
            return
                math.Clamp(math.floor(col[1] * mul + sp * 200), 0, 255),
                math.Clamp(math.floor(col[2] * mul + sp * 210), 0, 255),
                math.Clamp(math.floor(col[3] * mul + sp * 225), 0, 255),
                255
        end

        local tris = {}
        local function Tri(p1, n1, p2, n2, p3, n3, col, spec, em)
            local r1, g1, b1, a1 = Shade(col, n1, spec, em)
            local r2, g2, b2, a2 = Shade(col, n2, spec, em)
            local r3, g3, b3, a3 = Shade(col, n3, spec, em)
            tris[#tris + 1] = { p1, n1, r1, g1, b1, a1, p2, n2, r2, g2, b2, a2, p3, n3, r3, g3, b3, a3 }
        end
        local function Quad(p1, p2, p3, p4, n, col, spec, em)
            Tri(p1, n, p2, n, p3, n, col, spec, em)
            Tri(p1, n, p3, n, p4, n, col, spec, em)
        end
        local function Box(x0, x1, y0, y1, z0, z1, col, spec, em)
            local p000 = Vector(x0, y0, z0) local p100 = Vector(x1, y0, z0)
            local p110 = Vector(x1, y1, z0) local p010 = Vector(x0, y1, z0)
            local p001 = Vector(x0, y0, z1) local p101 = Vector(x1, y0, z1)
            local p111 = Vector(x1, y1, z1) local p011 = Vector(x0, y1, z1)
            Quad(p001, p101, p111, p011, Vector(0, 0, 1), col, spec, em)
            Quad(p010, p110, p100, p000, Vector(0, 0, -1), col, spec, em)
            Quad(p100, p110, p111, p101, Vector(1, 0, 0), col, spec, em)
            Quad(p010, p000, p001, p011, Vector(-1, 0, 0), col, spec, em)
            Quad(p010, p011, p111, p110, Vector(0, 1, 0), col, spec, em)
            Quad(p100, p101, p001, p000, Vector(0, -1, 0), col, spec, em)
        end

        -- Giant ribbed ellipsoid grenade body (center 0,0,0; radius 5.4 wide x 6.8 tall!)
        local rings, segs = 12, 16
        for ir = 0, rings - 1 do
            local v0 = -math.pi * 0.48 + (ir / rings) * math.pi * 0.96
            local v1 = -math.pi * 0.48 + ((ir + 1) / rings) * math.pi * 0.96
            local z0, z1 = math.sin(v0) * 6.8, math.sin(v1) * 6.8
            local rib0 = 1 + 0.06 * math.sin(ir * 3.0)
            local rib1 = 1 + 0.06 * math.sin((ir + 1) * 3.0)
            local r0, r1 = math.cos(v0) * 5.4 * rib0, math.cos(v1) * 5.4 * rib1
            local col = (ir == 6 or ir == 7) and PAL.hazard or ((ir % 2 == 0) and PAL.olive or PAL.oliveDark)
            for is = 0, segs - 1 do
                local a0 = (is / segs) * math.pi * 2
                local a1 = ((is + 1) / segs) * math.pi * 2
                local c0, s0, c1, s1 = math.cos(a0), math.sin(a0), math.cos(a1), math.sin(a1)
                local p00 = Vector(c0 * r0, s0 * r0, z0)
                local p01 = Vector(c1 * r0, s1 * r0, z0)
                local p10 = Vector(c0 * r1, s0 * r1, z1)
                local p11 = Vector(c1 * r1, s1 * r1, z1)
                local n00 = Vector(c0, s0, math.sin(v0) * 0.6):GetNormalized()
                local n01 = Vector(c1, s1, math.sin(v0) * 0.6):GetNormalized()
                local n10 = Vector(c0, s0, math.sin(v1) * 0.6):GetNormalized()
                local n11 = Vector(c1, s1, math.sin(v1) * 0.6):GetNormalized()
                Tri(p00, n00, p01, n01, p11, n11, col, 0.22)
                Tri(p00, n00, p11, n11, p10, n10, col, 0.22)
            end
        end

        -- Heavy brass fuse neck & top striker block
        Box(-2.2, 2.2, -2.2, 2.2, 6.2, 8.6, PAL.collar, 0.45)
        Box(-2.6, 2.6, -1.8, 1.8, 8.4, 10.1, PAL.spoon, 0.42)
        -- Curved steel safety spoon hugging the right/front side
        Box(2.2, 5.8, -1.3, 1.3, 8.4, 9.6, PAL.spoon, 0.45)
        Box(5.2, 6.4, -1.2, 1.2, -1.5, 9.2, PAL.spoon, 0.45)
        -- Oversized steel pull-pin ring on left side (+Y)
        Box(-0.6, 0.6, 1.8, 4.6, 8.8, 9.5, PAL.ring, 0.55)
        Box(-0.6, 0.6, 4.1, 4.8, 6.4, 9.5, PAL.ring, 0.55)
        Box(-0.6, 0.6, 1.8, 4.6, 6.4, 7.1, PAL.ring, 0.55)
        -- Armed glowing red LED on top
        Box(-0.9, 0.9, -0.9, 0.9, 10.0, 11.1, PAL.ledRed, 0, true)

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

    local function DrawBigNade(wep, mat)
        if not BigNadeMesh then BigNadeMesh = BuildBigNadeMesh() end
        local owner = wep:GetOwner()
        local lpos = IsValid(owner) and (owner:GetPos() + Vector(0, 0, 48)) or wep:GetPos()
        local lit = render.GetLightColor(lpos)
        render.SetMaterial(NadeMat)
        render.SetColorModulation(
            math.Clamp(0.48 + lit.x * 0.7, 0.38, 1.15),
            math.Clamp(0.48 + lit.y * 0.7, 0.38, 1.15),
            math.Clamp(0.48 + lit.z * 0.7, 0.38, 1.15)
        )
        cam.PushModelMatrix(mat)
            BigNadeMesh:Draw()
        cam.PopModelMatrix()
        render.SetColorModulation(1, 1, 1)
    end

    local VM_OFF = Matrix()
    VM_OFF:Translate(Vector(4.6, -2.6, 0.6))
    VM_OFF:Rotate(Angle(-15, 0, 180))
    VM_OFF:Scale(Vector(0.82, 0.82, 0.82))

    local WM_OFF = Matrix()
    WM_OFF:Translate(Vector(4.2, -2.4, 0.0))
    WM_OFF:Rotate(Angle(0, 0, 180))
    WM_OFF:Scale(Vector(1.05, 1.05, 1.05))

    function SWEP:PreDrawViewModel()
        render.SetBlend(0)
        render.MaterialOverride(InvisMat)
        render.OverrideDepthEnable(true, false)
    end

    hook.Add("PreDrawPlayerHands", "TBMG_BigGrenade_RestoreHands", function(_, _, _, wep)
        if IsValid(wep) and wep:GetClass() == "weapon_tbmg_big_grenade" then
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
        local bone = vm:LookupBone("ValveBiped.Bip01_R_Hand")
        local bmat = bone and vm:GetBoneMatrix(bone)
        if not bmat then return end
        DrawBigNade(self, bmat * VM_OFF)
    end

    function SWEP:DrawWorldModel()
        local owner = self:GetOwner()
        if IsValid(owner) then
            local bone = owner:LookupBone("ValveBiped.Bip01_R_Hand")
            local bmat = bone and owner:GetBoneMatrix(bone)
            if bmat then
                DrawBigNade(self, bmat * WM_OFF)
                return
            end
        end
        local m = Matrix()
        m:Translate(self:GetPos() + Vector(0, 0, 7))
        m:Rotate(self:GetAngles())
        DrawBigNade(self, m)
    end

    function SWEP:DrawWeaponSelection(x, y, wide, tall, alpha)
        draw.RoundedBox(8, x + 6, y + 6, wide - 12, tall - 12, Color(18, 22, 26, math.floor(alpha * 0.9)))
        surface.SetDrawColor(255, 255, 255, alpha)
        surface.SetMaterial(IconMat)
        local sz = math.min(wide - 24, tall - 24)
        surface.DrawTexturedRect(x + (wide - sz) * 0.5, y + (tall - sz) * 0.5, sz, sz)
    end
end
