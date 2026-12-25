--[[===========================================================================
    Tactical Mirror Gun / Optiwand MK-IV (Under-Door & Corner Camera)
    ---------------------------------------------------------------------------
    Part of "TbMg's Country Collection" (Q -> Weapons -> TbMg's Country Collection).
      • Studio-shaded procedural 3D IMesh SWAT Optiwand with:
          - Ergonomic knurled tactical pistol grip & activation trigger
          - Machined gunmetal body with underside battery pack & cooling fins
          - Hinged ruggedized military LCD display screen with rubber bumpers,
            side buttons, status LEDs, and glowing tactical screen face
          - Telescoping carbon-fiber wand with brushed stainless locking collars
          - Articulated gimbal camera head with angled reflective mirror optic
            and 4 night-vision IR ring LEDs
      • Hold [LMB] or toggle [RMB] while facing any closed door to slide the
        Mirror Gun UNDERNEATH the door and view a LIVE 3D camera feed!
      • [A]/[D] pans the under-door camera ±68° with live contact scanner.
      • Away from doors, peeks around hallway corners ([R] flips side).
===========================================================================--]]

AddCSLuaFile()

SWEP.PrintName       = "Tactical Mirror Gun"
SWEP.Author          = "TbMg's Country Collection"
SWEP.Category        = "TbMg's Country Collection"
SWEP.Instructions    = "Hold [LMB] or Toggle [RMB] at a door to look underneath! • [A]/[D] Pan Camera • [R] Flip Corner Peek"
SWEP.Purpose         = "SWAT Optiwand mirror camera for inspecting underneath locked doors and around corners."

SWEP.Spawnable       = true
SWEP.AdminOnly       = false

SWEP.Slot            = 5
SWEP.SlotPos         = 5
SWEP.DrawAmmo        = false
SWEP.DrawCrosshair   = true
SWEP.DrawWeaponInfoBox = false
SWEP.BounceWeaponIcon  = false
SWEP.AutoSwitchTo    = false
SWEP.AutoSwitchFrom  = false

SWEP.ViewModel       = "models/weapons/c_pistol.mdl"
SWEP.WorldModel      = "models/weapons/w_pistol.mdl"
SWEP.ViewModelFOV    = 62
SWEP.UseHands        = true
SWEP.HoldType        = "pistol"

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

function SWEP:SetupDataTables()
    self:NetworkVar("Bool", 0, "Peeking")
    self:NetworkVar("Int",  0, "CornerSide")
end

function SWEP:Initialize()
    self:SetHoldType(self.HoldType)
    self:SetColor(Color(255, 255, 255, 255))
    if self.SetCornerSide then self:SetCornerSide(1) end
end

function SWEP:Deploy()
    self:SetHoldType(self.HoldType)
    self:SetNextPrimaryFire(CurTime() + 0.35)
    self:SetNextSecondaryFire(CurTime() + 0.35)
    if SERVER and self.SetPeeking then self:SetPeeking(false) end
    return true
end

function SWEP:Holster()
    if SERVER and self.SetPeeking then self:SetPeeking(false) end
    return true
end

function SWEP:PrimaryAttack() end

function SWEP:SecondaryAttack()
    local now = CurTime()
    self:SetNextSecondaryFire(now + 0.35)
    if IsFirstTimePredicted() then
        self:EmitSound("buttons/button15.wav", 65, 132)
    end
    if SERVER and self.SetPeeking and self.GetPeeking then
        self:SetPeeking(not self:GetPeeking())
    end
end

function SWEP:Reload()
    local now = CurTime()
    if (self._NextFlip or 0) > now then return end
    self._NextFlip = now + 0.35
    if IsFirstTimePredicted() then
        self:EmitSound("buttons/lightswitch2.wav", 65, 118)
    end
    if SERVER and self.GetCornerSide and self.SetCornerSide then
        local cur = self:GetCornerSide()
        self:SetCornerSide(cur >= 0 and -1 or 1)
    end
end

-- ============================================================================
-- CLIENT: STUDIO-SHADED 3D OPTIWAND MK-IV + LIVE UNDER-DOOR CAMERA FEED
-- ============================================================================
if CLIENT then
    local SelectIconMat = Material("entities/weapon_tbmg_mirror_gun.png", "noclamp smooth")
    function SWEP:DrawWeaponSelection(x, y, wide, tall, alpha)
        local size = math.min(wide, tall) - 8
        local ix = x + math.floor((wide - size) * 0.5)
        local iy = y + math.floor((tall - size) * 0.5)
        surface.SetDrawColor(255, 255, 255, alpha)
        surface.SetMaterial(SelectIconMat)
        surface.DrawTexturedRect(ix, iy, size, size)
    end

    local InvisMat = CreateMaterial("tbmg_optiwand_invis_v2", "UnlitGeneric", {
        ["$basetexture"] = "color/white",
        ["$alpha"]       = "0",
        ["$translucent"] = "1",
    })
    local WandMat = CreateMaterial("tbmg_optiwand_sculpt_v2", "UnlitGeneric", {
        ["$basetexture"] = "color/white",
        ["$vertexcolor"] = "1",
        ["$nocull"]      = "1",
    })

    local InMirrorRender = false
    local PanYaw = 0
    local PeekLerp = 0
    local LastSoundPeek = false

    TBMG_OPTIWAND_MESHES = TBMG_OPTIWAND_MESHES or nil

    function TBMG_GetOptiwandMeshes()
        if TBMG_OPTIWAND_MESHES then return TBMG_OPTIWAND_MESHES, WandMat end

        local PAL = {
            chassis     = {  40,  46,  54 }, -- Machined anodized slate-gunmetal housing
            chassisDark = {  24,  27,  32 }, -- Recessed chassis grooves, monitor bezel, bumpers
            gripRubber  = {  18,  20,  23 }, -- Knurled dark polymer pistol grip
            gripRib     = {  34,  37,  42 }, -- Grip finger grooves
            steelCollar = { 148, 158, 170 }, -- Brushed stainless locking collars & hinge pins
            carbonRod   = {  30,  34,  38 }, -- Sleek telescoping carbon-fiber fiber-optic rod
            mirrorGlass = { 175, 212, 224 }, -- Reflective angled optical glass mirror
            lensDark    = {  10,  16,  20 }, -- Optical camera lens aperture
            screenIdle  = {  24,  92,  58 }, -- Standby dim tactical screen
            screenLive  = {  58, 238, 138 }, -- Live active night-vision monitor screen
            screenGrid  = {  98, 255, 172 }, -- Bright HUD grid bar on physical LCD
            ledGreen    = {  72, 255, 138 }, -- Power & IR ring LEDs
            ledAmber    = { 255, 190,  42 }, -- Battery / signal indicator LED
            brassRing   = { 205, 166,  64 }, -- Battery pack contact collar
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
            local upLift = math.max(0, n.z) * 0.16
            local botBounce = math.max(0, -n.z) * 0.10
            local spec = (specBoost and specBoost > 0) and (math.pow(math.max(0, n:Dot(HALF_KEY)), 18) * specBoost) or 0
            local mul = 0.44 + math.pow(d1, 1.12) * 0.58 + d2 + upLift + botBounce
            return math.Clamp(math.floor(col[1] * mul + spec * 212), 0, 255),
                   math.Clamp(math.floor(col[2] * mul + spec * 218), 0, 255),
                   math.Clamp(math.floor(col[3] * mul + spec * 228), 0, 255),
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

        local function BuildVariant(isLive)
            local tris = {}

            -- 1. Ergonomic knurled polymer pistol grip + trigger guard + activation lever
            AddLoftedOct(tris, -1.5, -0.58, 0.58, -4.4, -0.3, 0.16, 0.65, -0.58, 0.58, -4.1, -0.3, 0.16, PAL.gripRubber, 0.18)
            for gz = -3.7, -1.1, 0.65 do
                AddBox(tris, -1.55, 0.72, -0.62, 0.62, gz, gz + 0.28, PAL.gripRib, 0.22)
            end
            AddBox(tris, -1.65, 0.80, -0.64, 0.64, -4.65, -4.32, PAL.chassisDark, 0.35)
            -- Trigger guard & stainless thumb/index activation trigger
            AddBox(tris, 0.6, 2.7, -0.24, 0.24, -1.85, -1.55, PAL.chassisDark, 0.38)
            AddBox(tris, 2.45, 2.75, -0.24, 0.24, -1.85, -0.45, PAL.chassisDark, 0.38)
            AddBox(tris, 1.15, 1.52, -0.14, 0.14, -1.45, -0.42, isLive and PAL.ledGreen or PAL.steelCollar, 0.6, isLive)

            -- 2. Machined gunmetal Optiwand transceiver chassis + underside battery pack
            AddLoftedOct(tris, -2.0, -0.82, 0.82, -0.55, 1.48, 0.22, 4.4, -0.76, 0.76, -0.45, 1.38, 0.20, PAL.chassis, 0.52)
            -- Cooling fin vents along sides
            for vx = -0.8, 3.2, 0.68 do
                AddBox(tris, vx, vx + 0.32, -0.86, 0.86, 0.15, 0.92, PAL.chassisDark, 0.30)
            end
            -- Underside rechargeable battery cylinder with brass contact collar
            AddCylX(tris, 2.8, 6.2, 0, -0.68, 0.42, 0.40, 12, true, true, PAL.chassisDark, 0.45)
            AddCylX(tris, 5.7, 6.1, 0, -0.68, 0.44, 0.44, 12, true, true, PAL.brassRing, 0.78)

            -- 3. Hinged Ruggedized Military LCD Display Screen (facing back toward user!)
            -- Dual stainless steel hinge pillar connecting chassis to tablet screen
            AddBox(tris, -0.5, 0.8, -0.52, 0.52, 1.35, 2.15, PAL.steelCollar, 0.75)
            -- Rugged black bezel housing + rubber corner bumpers
            AddBox(tris, -0.75, 0.18, -3.15, 3.15, 1.95, 5.85, PAL.chassisDark, 0.32)
            for _, by in ipairs({ -3.18, 2.68 }) do
                for _, bz in ipairs({ 1.92, 5.38 }) do
                    AddBox(tris, -0.84, 0.26, by, by + 0.52, bz, bz + 0.52, PAL.gripRubber, 0.20)
                end
            end
            -- Glowing physical LCD display surface (rear -X side facing the player's eyes!)
            local sCol = isLive and PAL.screenLive or PAL.screenIdle
            AddBox(tris, -0.80, -0.70, -2.72, 2.72, 2.38, 5.42, sCol, 0, true)
            -- Crisp tactical reticle crosshair bars right on the handheld LCD!
            AddBox(tris, -0.83, -0.78, -0.85, 0.85, 3.86, 3.94, PAL.screenGrid, 0, true)
            AddBox(tris, -0.83, -0.78, -0.04, 0.04, 3.15, 4.65, PAL.screenGrid, 0, true)
            -- Status power & signal LEDs on bezel bottom
            AddBox(tris, -0.82, -0.72, -2.55, -2.25, 2.04, 2.24, PAL.ledGreen, 0, true)
            AddBox(tris, -0.82, -0.72, -2.05, -1.75, 2.04, 2.24, PAL.ledAmber, 0, true)
            -- Side tactile brightness / pan buttons on right edge of monitor
            for bz = 2.65, 4.85, 0.72 do
                AddBox(tris, -0.55, -0.05, 3.14, 3.32, bz, bz + 0.42, PAL.steelCollar, 0.65)
            end

            -- 4. Telescoping Carbon-Fiber Fiber-Optic Wand + Machined Stainless Collars
            AddCylX(tris,  4.2, 11.4, 0, 0.48, 0.32, 0.26, 12, true, true, PAL.carbonRod, 0.48)
            AddCylX(tris, 11.2, 18.8, 0, 0.48, 0.22, 0.18, 12, true, true, PAL.carbonRod, 0.48)
            AddCylX(tris, 18.6, 24.4, 0, 0.48, 0.16, 0.14, 12, true, true, PAL.carbonRod, 0.48)
            -- 3 machined stainless steel compression locking collars along the wand
            AddCylX(tris,  4.2,  5.2, 0, 0.48, 0.42, 0.36, 12, true, true, PAL.steelCollar, 0.82)
            AddCylX(tris, 10.9, 11.7, 0, 0.48, 0.31, 0.28, 12, true, true, PAL.steelCollar, 0.82)
            AddCylX(tris, 18.3, 19.0, 0, 0.48, 0.24, 0.22, 12, true, true, PAL.steelCollar, 0.82)

            -- 5. Articulated Gimbal Mirror-Camera Head at the Tip!
            -- Gimbal yoke + beveled aluminum camera head shroud
            AddBox(tris, 24.2, 25.4, -0.42, 0.42, 0.12, 0.86, PAL.steelCollar, 0.78)
            AddLoftedOct(tris, 25.1, -0.92, 0.92, -0.25, 1.25, 0.22, 26.8, -0.82, 0.82, -0.15, 1.15, 0.20, PAL.chassis, 0.62)
            -- Reflective angled optical mirror glass face & recessed lens aperture
            AddBox(tris, 25.4, 26.6, -0.72, 0.72, 1.18, 1.32, PAL.mirrorGlass, 0.95)
            AddCylX(tris, 26.65, 26.95, 0, 0.50, 0.44, 0.40, 12, false, true, PAL.lensDark, 0.85)
            -- 4 tiny glowing green night-vision IR micro-LEDs around the camera lens!
            for i = 0, 3 do
                local a = (i / 4) * math.pi * 2 + math.pi * 0.25
                local ly, lz = math.cos(a) * 0.56, 0.50 + math.sin(a) * 0.56
                AddBox(tris, 26.72, 26.96, ly - 0.08, ly + 0.08, lz - 0.08, lz + 0.08, PAL.ledGreen, 0, true)
            end

            return Compile(tris)
        end

        TBMG_OPTIWAND_MESHES = {
            idle = BuildVariant(false),
            live = BuildVariant(true),
        }
        return TBMG_OPTIWAND_MESHES, WandMat
    end

    local function IsActivelyPeeking(wep, owner)
        if not IsValid(owner) then return false end
        local toggled = (wep.GetPeeking and wep:GetPeeking()) or false
        return toggled or owner:KeyDown(IN_ATTACK)
    end

    local function ComputeMirrorCamera(wep, owner)
        local eye = owner:EyePos()
        local aim = owner:GetAimVector()

        local tr = util.TraceLine({
            start  = eye,
            endpos = eye + aim * 130,
            filter = owner,
        })

        local door = tr.Entity
        if tr.Hit and IsValid(door) and DOOR_CLASSES[door:GetClass()] then
            local mins, maxs = door:OBBMins(), door:OBBMaxs()
            local size = maxs - mins
            local thin = size.x < size.y
            local n = thin and door:GetForward() or door:GetRight()
            n.z = 0
            if n:LengthSqr() < 0.01 then n = Vector(aim.x, aim.y, 0) end
            n:Normalize()

            local c = door:WorldSpaceCenter()
            local plySide = (owner:GetPos() - c):Dot(n)
            local inward = (plySide > 0) and (-n) or n

            local flTr = util.TraceLine({
                start  = c + inward * 24,
                endpos = c + inward * 24 - Vector(0, 0, 140),
                filter = { owner, door },
                mask   = MASK_SOLID_BRUSHONLY,
            })
            local floorZ = flTr.Hit and flTr.HitPos.z or owner:GetPos().z
            local camPos = Vector(c.x, c.y, floorZ + 14) + inward * 20

            local baseAng = inward:Angle()
            local camAng = Angle(-13, math.NormalizeAngle(baseAng.y + PanYaw), 0)
            return camPos, camAng, "UNDER-DOOR FEED", door
        end

        local side = (wep.GetCornerSide and wep:GetCornerSide()) or 1
        local right = owner:EyeAngles():Right()
        local fwd = owner:EyeAngles():Forward()
        local p1 = util.TraceLine({ start = eye, endpos = eye + fwd * 44, filter = owner })
        local tip = p1.HitPos - fwd * 4
        local p2 = util.TraceLine({ start = tip, endpos = tip + right * (32 * side), filter = owner })
        local camPos = p2.HitPos - right * (4 * side)
        local baseAng = owner:EyeAngles()
        local camAng = Angle(math.Clamp(baseAng.p, -45, 45), math.NormalizeAngle(baseAng.y + PanYaw - side * 22), 0)
        return camPos, camAng, (side >= 0 and "CORNER PEEK (RIGHT)" or "CORNER PEEK (LEFT)"), nil
    end

    -- Scan visible contacts from the mirror camera position (client-safe)
    local function ScanContacts(camPos, camAng, owner, door)
        local fwd = camAng:Forward()
        local suspects, civilians, officers = 0, 0, 0
        local markers = {}

        for _, ent in ipairs(ents.FindInSphere(camPos, 720)) do
            if IsValid(ent) and ent ~= owner and ent ~= door then
                local isPly = ent:IsPlayer() and ent:Alive()
                local isNpc = ent:IsNPC()
                if isPly or isNpc then
                    local targetPos = ent:WorldSpaceCenter()
                    local toEnt = (targetPos - camPos):GetNormalized()
                    if toEnt:Dot(fwd) > 0.35 then
                        local visTr = util.TraceLine({
                            start  = camPos,
                            endpos = targetPos,
                            filter = { owner, door },
                            mask   = MASK_SOLID,
                        })
                        if visTr.Entity == ent or visTr.Fraction >= 0.96 then
                            local cls = ent:GetClass()
                            local kind, col
                            if cls == "npc_metropolice" or cls == "npc_combine_s" then
                                officers = officers + 1
                                kind, col = "OFFICER", Color(90, 185, 255)
                            elseif cls == "npc_citizen" then
                                civilians = civilians + 1
                                kind, col = "CIVILIAN", Color(120, 245, 145)
                            else
                                suspects = suspects + 1
                                kind, col = "CONTACT", Color(255, 85, 65)
                            end
                            markers[#markers + 1] = {
                                pos  = targetPos,
                                kind = kind,
                                col  = col,
                                dist = math.floor(camPos:Distance(targetPos) / 39.37),
                            }
                        end
                    end
                end
            end
        end

        return suspects, civilians, officers, markers
    end

    function SWEP:PreDrawViewModel()
        render.SetBlend(0)
        render.MaterialOverride(InvisMat)
        render.OverrideDepthEnable(true, false)
    end

    hook.Add("PreDrawPlayerHands", "TBMG_Optiwand_RestoreHands", function(hands, vm, ply, wep)
        if IsValid(wep) and wep:GetClass() == "weapon_tbmg_mirror_gun" then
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
        local owner = self:GetOwner()
        if not IsValid(owner) then return end

        local meshes, mat = TBMG_GetOptiwandMeshes()
        if not meshes then return end

        local peeking = IsActivelyPeeking(self, owner)
        PeekLerp = Lerp(FrameTime() * 10, PeekLerp, peeking and 1 or 0)

        local bR = vm:LookupBone("ValveBiped.Bip01_R_Hand")
        if not bR then return end
        local mR = vm:GetBoneMatrix(bR)
        if not mR then return end

        local off = Matrix()
        off:Translate(Vector(3.2 + PeekLerp * 2.8, -1.35, -0.6 - PeekLerp * 3.8))
        off:Rotate(Angle(-8 + PeekLerp * 34, -4, 178))
        off:Scale(Vector(0.84, 0.84, 0.84))

        render.SetMaterial(mat)
        render.SetColorModulation(1, 1, 1)
        cam.PushModelMatrix(mR * off)
            if peeking then meshes.live:Draw() else meshes.idle:Draw() end
        cam.PopModelMatrix()
    end

    function SWEP:DrawWorldModel()
        local meshes, mat = TBMG_GetOptiwandMeshes()
        if not meshes then return end

        local owner = self:GetOwner()
        local peeking = IsActivelyPeeking(self, owner)
        local m = Matrix()

        if IsValid(owner) then
            local bR = owner:LookupBone("ValveBiped.Bip01_R_Hand")
            local mR = bR and owner:GetBoneMatrix(bR)
            if mR then
                local off = Matrix()
                off:Translate(Vector(3.4, -1.3, -0.5))
                off:Rotate(Angle(18, 0, 180))
                off:Scale(Vector(0.92, 0.92, 0.92))
                m = mR * off
            end
        else
            m:Translate(self:GetPos() + Vector(0, 0, 3.5))
            m:Rotate(self:GetAngles())
            m:Scale(Vector(0.92, 0.92, 0.92))
        end

        render.SetMaterial(mat)
        render.SetColorModulation(1, 1, 1)
        cam.PushModelMatrix(m)
            if peeking then meshes.live:Draw() else meshes.idle:Draw() end
        cam.PopModelMatrix()
    end

    function SWEP:DrawHUD()
        if InMirrorRender then return end
        local owner = self:GetOwner()
        if not IsValid(owner) then return end

        local peeking = IsActivelyPeeking(self, owner)
        if peeking ~= LastSoundPeek then
            LastSoundPeek = peeking
            surface.PlaySound(peeking and "buttons/blip1.wav" or "buttons/lightswitch2.wav")
            if not peeking then PanYaw = 0 end
        end

        local sw, sh = ScrW(), ScrH()
        if not peeking then
            local tr = util.TraceLine({
                start  = owner:EyePos(),
                endpos = owner:EyePos() + owner:GetAimVector() * 130,
                filter = owner,
            })
            local onDoor = tr.Hit and IsValid(tr.Entity) and DOOR_CLASSES[tr.Entity:GetClass()]
            local msg = onDoor
                and "DOOR READY  •  HOLD [LMB] OR PRESS [RMB] TO MIRROR UNDER DOOR"
                or "TACTICAL MIRROR GUN  •  HOLD [LMB] / [RMB] TO PEEK  |  [R] FLIP SIDE"
            surface.SetFont("DermaDefaultBold")
            local tw = surface.GetTextSize(msg)
            local bw = tw + 28
            draw.RoundedBox(6, math.floor((sw - bw) * 0.5), sh - 120, bw, 30, Color(12, 18, 22, 210))
            draw.SimpleText(msg, "DermaDefaultBold", sw * 0.5, sh - 105, onDoor and Color(110, 255, 165) or Color(200, 220, 230), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            return
        end

        local ft = FrameTime()
        if owner:KeyDown(IN_MOVELEFT) then
            PanYaw = math.Clamp(PanYaw + ft * 85, -68, 68)
        elseif owner:KeyDown(IN_MOVERIGHT) then
            PanYaw = math.Clamp(PanYaw - ft * 85, -68, 68)
        end

        local camPos, camAng, feedLabel, door = ComputeMirrorCamera(self, owner)

        local monW = math.floor(math.Clamp(sw * 0.48, 460, 780))
        local monH = math.floor(monW * 0.58)
        local monX = math.floor((sw - monW) * 0.5)
        local monY = math.floor(sh - monH - 54)

        draw.RoundedBox(10, monX - 10, monY - 34, monW + 20, monH + 64, Color(14, 18, 22, 244))
        surface.SetDrawColor(58, 232, 136, 215)
        surface.DrawOutlinedRect(monX - 10, monY - 34, monW + 20, monH + 64, 2)

        InMirrorRender = true
        render.RenderView({
            origin        = camPos,
            angles        = camAng,
            x             = monX,
            y             = monY,
            w             = monW,
            h             = monH,
            fov           = 92,
            drawhud       = false,
            drawviewmodel = false,
            dopostprocess = false,
        })
        InMirrorRender = false

        -- Crisp night-vision tint & subtle scanlines + corner brackets
        surface.SetDrawColor(16, 84, 42, 30)
        surface.DrawRect(monX, monY, monW, monH)
        surface.SetDrawColor(0, 0, 0, 24)
        for sy = monY, monY + monH, 4 do
            surface.DrawRect(monX, sy, monW, 1)
        end

        -- Corner optical framing brackets
        surface.SetDrawColor(95, 255, 165, 210)
        local brk = 20
        surface.DrawLine(monX + 8, monY + 8, monX + 8 + brk, monY + 8)
        surface.DrawLine(monX + 8, monY + 8, monX + 8, monY + 8 + brk)
        surface.DrawLine(monX + monW - 8, monY + 8, monX + monW - 8 - brk, monY + 8)
        surface.DrawLine(monX + monW - 8, monY + 8, monX + monW - 8, monY + 8 + brk)
        surface.DrawLine(monX + 8, monY + monH - 8, monX + 8 + brk, monY + monH - 8)
        surface.DrawLine(monX + 8, monY + monH - 8, monX + 8, monY + monH - 8 - brk)
        surface.DrawLine(monX + monW - 8, monY + monH - 8, monX + monW - 8 - brk, monY + monH - 8)
        surface.DrawLine(monX + monW - 8, monY + monH - 8, monX + monW - 8, monY + monH - 8 - brk)

        local cx, cy = monX + monW * 0.5, monY + monH * 0.5
        surface.SetDrawColor(110, 255, 165, 190)
        surface.DrawLine(cx - 16, cy, cx - 5, cy)
        surface.DrawLine(cx + 5, cy, cx + 16, cy)
        surface.DrawLine(cx, cy - 16, cx, cy - 5)
        surface.DrawLine(cx, cy + 5, cx, cy + 16)

        local suspects, civilians, officers, markers = ScanContacts(camPos, camAng, owner, door)

        draw.SimpleText("OPTIWAND MK-IV  •  " .. feedLabel .. "  •  REC ●", "DermaDefaultBold", monX + 4, monY - 22, Color(110, 255, 165), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        draw.SimpleText(string.format("PAN: %+d°  |  BAT 98%%", math.floor(-PanYaw)), "DermaDefaultBold", monX + monW - 4, monY - 22, Color(180, 240, 200), TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)

        local summary, sumCol
        if suspects > 0 or civilians > 0 or officers > 0 then
            summary = string.format("CONTACTS: %d SUSPECT/HOSTILE  |  %d CIVILIAN  |  %d OFFICER", suspects, civilians, officers)
            sumCol = (suspects > 0) and Color(255, 105, 85) or Color(125, 245, 160)
        else
            summary = "NO CONTACTS IN VIEW  •  [A]/[D] PAN CAMERA  |  [RMB] CLOSE"
            sumCol = Color(155, 220, 185)
        end
        draw.SimpleText(summary, "DermaDefaultBold", monX + monW * 0.5, monY + monH + 8, sumCol, TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)

        local tagY = monY + 14
        for i = 1, math.min(#markers, 4) do
            local m = markers[i]
            draw.RoundedBox(4, monX + 14, tagY, 142, 18, Color(10, 16, 14, 195))
            draw.SimpleText(string.format("◆ %s (%dm)", m.kind, m.dist), "DermaDefaultBold", monX + 20, tagY + 2, m.col, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
            tagY = tagY + 22
        end
    end
end
