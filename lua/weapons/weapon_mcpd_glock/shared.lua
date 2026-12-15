--[[===========================================================================
    MCPD Glock (Custom Sculpted 3D Glock 18C/17 + Under-Barrel Flashlight)
    ---------------------------------------------------------------------------
    Part of "TbMg's Country Collection" (Q -> Weapons -> TbMg's Country Collection).
      • Custom sculpted 3D Glock 18C/17 IMesh model (nitride steel slide with
        live blowback & empty slide-lock, ported compensator, 3-dot tritium
        night sights, animated fire-selector switch, textured polymer frame,
        brushed steel chamber & barrel, animated 18-rd / 31-rd stick magazine,
        and dead-center bolted under-barrel Streamlight TLR-1 tactical light).
      • Clean zero-tint c_hands preservation (player hands render in 100%
        normal skin & sleeve colors).
      • Normal HL2 pistol damage (14 dmg/shot).
      • Reload & Tactical Mode Controls:
          - [LMB]                  Fire (Semi-Automatic or Full-Automatic)
          - [RMB]                  Toggle Under-Barrel Tactical Flashlight
          - [R] (when not full)    Normal Reload
          - Double-Click [R] (when full)  Swap Standard Mag (18) <-> Extended Mag (31)
          - Hold [R] OR Triple-Click [R] (when full)  Switch Semi-Auto <-> Full-Auto
      • Optional Manual Keybinds (unbound by default — bind in console if desired):
          mcpd_glock_toggle_mode   — Switch Semi-Auto / Full-Auto
          mcpd_glock_toggle_mag    — Swap Standard / Extended Magazine
          mcpd_glock_toggle_light  — Toggle Under-Barrel Flashlight
===========================================================================--]]

AddCSLuaFile()

SWEP.PrintName       = "MCPD Glock"
SWEP.Author          = "TbMg's Country Collection"
SWEP.Category        = "TbMg's Country Collection: Weapons"
SWEP.Instructions    = "[LMB] Fire • [RMB] Flashlight • [R] Reload • When Full: 2x [R] Bigger Mag (18/31) • Hold [R] or 3x [R] Semi/Full-Auto"
SWEP.Purpose         = "Blacked-out MCPD service pistol with under-barrel flashlight, extended 31-round mag swap, and Semi/Full-Auto selector."

SWEP.Spawnable       = true
SWEP.AdminOnly       = false

SWEP.Slot            = 1
SWEP.SlotPos         = 2
SWEP.DrawAmmo        = true
SWEP.DrawCrosshair   = true
SWEP.AutoSwitchTo    = false
SWEP.AutoSwitchFrom  = false

SWEP.ViewModel       = "models/weapons/c_pistol.mdl"
SWEP.WorldModel      = "models/weapons/w_pistol.mdl"
SWEP.ViewModelFOV    = 56
SWEP.UseHands        = true
SWEP.HoldType        = "pistol"

local MAG_STD_SIZE   = 18
local MAG_EXT_SIZE   = 31

SWEP.Primary.ClipSize      = MAG_STD_SIZE
SWEP.Primary.DefaultClip   = MAG_STD_SIZE * 4
SWEP.Primary.Automatic     = false
SWEP.Primary.Ammo          = "Pistol"

SWEP.Secondary.ClipSize    = -1
SWEP.Secondary.DefaultClip = -1
SWEP.Secondary.Automatic   = false
SWEP.Secondary.Ammo        = "none"

function SWEP:SetupDataTables()
    self:NetworkVar("Bool",  0, "FullAuto")
    self:NetworkVar("Bool",  1, "ExtendedMag")
    self:NetworkVar("Bool",  2, "FlashlightOn")
    self:NetworkVar("Bool",  3, "SlideLocked")
    self:NetworkVar("Float", 0, "ReloadFinishTime")
    self:NetworkVar("Float", 1, "LastShotTime")
end

local HEAT_COOL = 1.8                                  -- spread lost per second after a shot

function SWEP:GetCurrentMaxClip()
    return self:GetExtendedMag() and MAG_EXT_SIZE or MAG_STD_SIZE
end

-- Register with Garry's Mod's NPCUsableWeapons list (adds the Spawnmenu monkey badge & NPC Weapon Override entry!)
local function RegisterMCPDGlockForNPCs()
    for _, v in pairs(list.Get("NPCUsableWeapons")) do
        if v.class == "weapon_mcpd_glock" then return end
    end
    list.Add("NPCUsableWeapons", {
        class    = "weapon_mcpd_glock",
        title    = "MCPD Glock",
        category = "TbMg's Country Collection",
    })
end
RegisterMCPDGlockForNPCs()

function SWEP:CanBePickedUpByNPCs()
    return true
end

function SWEP:GetCapabilities()
    return bit.bor(CAP_WEAPON_RANGE_ATTACK1, CAP_INNATE_RANGE_ATTACK1)
end

function SWEP:GetNPCBurstSettings()
    return 1, 3, 0.16
end

function SWEP:GetNPCRestTimes()
    return 0.45, 0.95
end

function SWEP:GetNPCBulletSpread(proficiency)
    return 3.5
end

function SWEP:ApplyOwnerHoldType()
    local owner = self:GetOwner()
    -- Combine Soldiers lack native "pistol" animations; "smg" prevents T-posing while Citizens/Cops use "pistol"!
    if IsValid(owner) and owner:IsNPC() and owner:GetClass() == "npc_combine_s" then
        self:SetHoldType("smg")
    else
        self:SetHoldType("pistol")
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
    self:SetFullAuto(false)
    self:SetExtendedMag(false)
    self:SetFlashlightOn(false)
    self:SetSlideLocked(false)
    self:SetReloadFinishTime(0)
    self:SetLastShotTime(0)
    self.Primary.ClipSize  = MAG_STD_SIZE
    self.Primary.Automatic = false

    -- Keep entity pure white so c_hands & attachments are never darkened
    self:SetColor(Color(255, 255, 255, 255))

    self._RTapCount     = 0
    self._RLastTapTime  = 0
    self._RHoldStart    = 0
    self._RHoldHandled  = false
    self._LastStatusTxt = ""
    self._LastStatusEnd = 0
end

function SWEP:Deploy()
    self:ApplyOwnerHoldType()
    self.Primary.ClipSize  = self:GetCurrentMaxClip()
    self.Primary.Automatic = self:GetFullAuto()
    self:SendWeaponAnim(ACT_VM_DRAW)
    self:SetNextPrimaryFire(CurTime() + 0.35)
    self._RTapCount    = 0
    self._RHoldStart   = 0
    self._RHoldHandled = false
    return true
end

function SWEP:Holster()
    if CLIENT then
        self:DestroyTacticalLight()
    end
    self._RTapCount    = 0
    self._RHoldStart   = 0
    self._RHoldHandled = false
    return true
end

function SWEP:OnRemove()
    if CLIENT then
        self:DestroyTacticalLight()
    end
end

function SWEP:ToggleFireMode()
    local nextAuto = not self:GetFullAuto()
    self:SetFullAuto(nextAuto)
    self.Primary.Automatic = nextAuto

    if SERVER then
        local owner = self:GetOwner()
        self:EmitSound(nextAuto and "weapons/smg1/switch_burst.wav" or "weapons/smg1/switch_single.wav", 72, nextAuto and 108 or 98, 0.9, CHAN_WEAPON)
        if IsValid(owner) and owner:IsPlayer() then
            owner:PrintMessage(HUD_PRINTCENTER, nextAuto and "MCPD Glock: FULL-AUTOMATIC" or "MCPD Glock: SEMI-AUTOMATIC")
        end
    end
end

function SWEP:ToggleMagazineSize()
    local owner = self:GetOwner()
    if not IsValid(owner) or not owner:IsPlayer() then return end

    local nextExt  = not self:GetExtendedMag()
    local newMax   = nextExt and MAG_EXT_SIZE or MAG_STD_SIZE
    local curClip  = self:Clip1()

    self:SetExtendedMag(nextExt)
    self.Primary.ClipSize = newMax

    if SERVER then
        if nextExt then
            -- Swapping UP to 33-round Extended Mag: pull extra rounds from Pistol reserve!
            local reserve = owner:GetAmmoCount(self.Primary.Ammo)
            local need    = math.max(0, newMax - curClip)
            local take    = math.min(need, reserve)
            if take > 0 then
                owner:RemoveAmmo(take, self.Primary.Ammo)
                self:SetClip1(curClip + take)
            end
        else
            -- Swapping DOWN to 18-round Standard Mag: return excess rounds safely to Pistol reserve!
            if curClip > newMax then
                local excess = curClip - newMax
                self:SetClip1(newMax)
                owner:GiveAmmo(excess, self.Primary.Ammo, true)
            end
        end
        self:SetSlideLocked(self:Clip1() <= 0)

        self:SendWeaponAnim(ACT_VM_RELOAD)
        owner:SetAnimation(PLAYER_RELOAD)
        self:EmitSound("weapons/pistol/pistol_reload1.wav", 75, nextExt and 92 or 106, 0.9, CHAN_WEAPON)
        local finish = CurTime() + 1.15
        self:SetReloadFinishTime(finish)
        self:SetNextPrimaryFire(finish)
        owner:PrintMessage(HUD_PRINTCENTER, nextExt and "MCPD Glock: EXTENDED MAG (31 ROUNDS)" or "MCPD Glock: STANDARD MAG (18 ROUNDS)")
    end
end

function SWEP:ToggleFlashlight()
    local nextOn = not self:GetFlashlightOn()
    self:SetFlashlightOn(nextOn)
    if SERVER then
        self:EmitSound("items/flashlight1.wav", 68, nextOn and 110 or 94, 0.85, CHAN_AUTO)
    end
end

function SWEP:StartNormalReload()
    local owner = self:GetOwner()
    if not IsValid(owner) or not owner:IsPlayer() then return end
    local maxClip = self:GetCurrentMaxClip()
    local curClip = self:Clip1()
    if curClip >= maxClip then return end

    local reserve = owner:GetAmmoCount(self.Primary.Ammo)
    if reserve <= 0 then return end

    local now = CurTime()
    if now < self:GetReloadFinishTime() then return end

    self:SendWeaponAnim(ACT_VM_RELOAD)
    owner:SetAnimation(PLAYER_RELOAD)
    self:EmitSound("weapons/pistol/pistol_reload1.wav", 75, 100, 0.9, CHAN_WEAPON)

    local finish = now + 1.35
    self:SetReloadFinishTime(finish)
    self:SetNextPrimaryFire(finish)

    if SERVER then
        local wepRef = self
        local plyRef = owner
        timer.Simple(1.25, function()
            if not IsValid(wepRef) or not IsValid(plyRef) then return end
            if wepRef:GetOwner() ~= plyRef then return end
            local cap  = wepRef:GetCurrentMaxClip()
            local cur  = wepRef:Clip1()
            local res  = plyRef:GetAmmoCount(wepRef.Primary.Ammo)
            local take = math.min(math.max(0, cap - cur), res)
            if take > 0 then
                plyRef:RemoveAmmo(take, wepRef.Primary.Ammo)
                wepRef:SetClip1(cur + take)
            end
            wepRef:SetSlideLocked(wepRef:Clip1() <= 0)
        end)
    end
end

function SWEP:PrimaryAttack(npcShootPos, npcShootDir)
    local now = CurTime()
    if now < self:GetReloadFinishTime() then return end

    local owner = self:GetOwner()
    if not IsValid(owner) then return end

    local isPly = owner:IsPlayer()
    self.Primary.Automatic = self:GetFullAuto()
    self.Primary.ClipSize  = self:GetCurrentMaxClip()

    if self:Clip1() <= 0 then
        if not isPly then
            -- MCPD NPCs smoothly reload their custom Glock magazine automatically
            self:EmitSound("weapons/pistol/pistol_reload1.wav", 74, 100, 0.85, CHAN_WEAPON)
            self:SetClip1(self:GetCurrentMaxClip())
            self:SetSlideLocked(false)
            self:SetReloadFinishTime(now + 1.35)
            self:SetNextPrimaryFire(now + 1.35)
            return
        end
        self:EmitSound("weapons/pistol/pistol_empty.wav", 70, 100, 0.85, CHAN_WEAPON)
        self:SetNextPrimaryFire(now + 0.25)
        self:StartNormalReload()
        return
    end

    local isAuto = self:GetFullAuto()
    self:SetNextPrimaryFire(now + (isPly and (isAuto and 0.088 or 0.13) or 0.19))

    -- A tap lands exactly on the crosshair; holding it down or hammering the trigger opens the spread up (the crosshair
    -- opens with it). Nothing random is added to your view, so a shot never pulls off the sight.
    local spread = 0.048
    if isPly then
        self.TBMG_Heat = math.max(0, (self.TBMG_Heat or 0) - (now - (self.TBMG_HeatAt or now)) * HEAT_COOL)
        spread = (isAuto and 0.030 or 0.016) * math.min(1, self.TBMG_Heat)
        self.TBMG_Heat, self.TBMG_HeatAt = math.min(1, self.TBMG_Heat + (isAuto and 0.30 or 0.34)), now
    end
    local srcPos = npcShootPos or owner:GetShootPos()
    local aimDir = npcShootDir
    if not aimDir or aimDir:LengthSqr() < 0.01 then
        if not isPly and IsValid(owner:GetEnemy()) then
            aimDir = (owner:GetEnemy():WorldSpaceCenter() - srcPos):GetNormalized()
        else
            aimDir = owner:GetAimVector()
        end
    end

    local bullet = {
        Num        = 1,
        Src        = srcPos,
        Dir        = aimDir,
        Spread     = Vector(spread, spread, 0),
        Tracer     = 1,
        TracerName = "Tracer",
        Force      = 4,
        Damage     = isPly and 14 or 8, -- Normal HL2 Pistol damage for players, fair MCPD cop damage for NPCs!
        AmmoType   = self.Primary.Ammo,
    }

    if isPly then owner:LagCompensation(true) end
    owner:FireBullets(bullet)
    if isPly then owner:LagCompensation(false) end

    self:TakePrimaryAmmo(1)
    self:SetLastShotTime(now)
    self:SetSlideLocked(self:Clip1() <= 0)
    if isPly then
        self:SendWeaponAnim(ACT_VM_PRIMARYATTACK)
        owner:SetAnimation(PLAYER_ATTACK1)
        owner:ViewPunch(Angle(isAuto and -1.1 or -0.8, 0, 0))
    end
    owner:MuzzleFlash()

    self:EmitSound("weapons/pistol/pistol_fire2.wav", 82, isAuto and math.random(102, 110) or math.random(95, 102), 0.92, CHAN_WEAPON)
end

function SWEP:NPCShoot_Primary(shootPos, shootDir)
    if CurTime() < self:GetNextPrimaryFire() then return end
    self:PrimaryAttack(shootPos, shootDir)
end

function SWEP:SecondaryAttack()
    self:SetNextSecondaryFire(CurTime() + 0.25)
    if SERVER then
        self:ToggleFlashlight()
    end
end

-- Override engine Reload() so our custom [R] tap / double-click / hold / triple-click controller handles everything cleanly!
function SWEP:Reload()
    -- Handled deterministically in SWEP:Think()
end

function SWEP:Think()
    self.Primary.Automatic = self:GetFullAuto()
    self.Primary.ClipSize  = self:GetCurrentMaxClip()

    if not SERVER then return end

    local owner = self:GetOwner()
    if not IsValid(owner) or not owner:IsPlayer() then return end

    local now     = CurTime()
    local maxClip = self:GetCurrentMaxClip()
    local isFull  = (self:Clip1() >= maxClip)

    -- 1. Fresh press of [R]
    if owner:KeyPressed(IN_RELOAD) then
        if not isFull then
            -- Not full yet -> 1 click reloads normally!
            self._RTapCount    = 0
            self._RHoldStart   = 0
            self._RHoldHandled = false
            self:StartNormalReload()
        else
            -- Already reloaded! Track hold & multi-tap clicks:
            --   Hold [R] (0.50s)   -> Switch Semi-Auto <-> Full-Auto
            --   Double-Click [R]   -> Swap Standard Mag (18) <-> Extended Mag (33)
            --   Triple-Click [R]   -> Switch Semi-Auto <-> Full-Auto
            self._RHoldStart   = now
            self._RHoldHandled = false

            if (now - (self._RLastTapTime or 0)) <= 0.42 then
                self._RTapCount = (self._RTapCount or 0) + 1
            else
                self._RTapCount = 1
            end
            self._RLastTapTime = now

            if self._RTapCount >= 3 then
                self._RTapCount    = 0
                self._RHoldHandled = true
                self:ToggleFireMode()
            end
        end
    end

    -- 2. Holding [R] while already full -> Switch Semi / Full-Auto cleanly!
    if isFull and owner:KeyDown(IN_RELOAD) and (self._RHoldStart or 0) > 0 and not self._RHoldHandled then
        if (now - self._RHoldStart) >= 0.48 then
            self._RHoldHandled = true
            self._RTapCount    = 0
            self:ToggleFireMode()
        end
    end

    if not owner:KeyDown(IN_RELOAD) then
        self._RHoldStart = 0
    end

    -- 3. Tap window closed after 2 clicks (and no 3rd click came in) -> Swap Standard <-> Extended Bigger Mag!
    if (self._RTapCount or 0) == 2 and not owner:KeyDown(IN_RELOAD) and (now - (self._RLastTapTime or 0)) > 0.36 then
        self._RTapCount = 0
        if isFull and now >= self:GetReloadFinishTime() then
            self:ToggleMagazineSize()
        end
    elseif (self._RTapCount or 0) == 1 and not owner:KeyDown(IN_RELOAD) and (now - (self._RLastTapTime or 0)) > 0.42 then
        self._RTapCount = 0
    end
end

-- ============================================================================
-- OPTIONAL UNBOUND MANUAL KEYBIND CONSOLE COMMANDS (Player can bind in console)
-- ============================================================================

if SERVER then
    local function GetHeldGlock(ply)
        if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return nil end
        local wep = ply:GetActiveWeapon()
        if IsValid(wep) and wep:GetClass() == "weapon_mcpd_glock" then
            return wep
        end
        return nil
    end

    concommand.Add("mcpd_glock_toggle_mode", function(ply)
        local w = GetHeldGlock(ply)
        if IsValid(w) then w:ToggleFireMode() end
    end)

    concommand.Add("mcpd_glock_toggle_mag", function(ply)
        local w = GetHeldGlock(ply)
        if IsValid(w) then w:ToggleMagazineSize() end
    end)

    concommand.Add("mcpd_glock_toggle_light", function(ply)
        local w = GetHeldGlock(ply)
        if IsValid(w) then w:ToggleFlashlight() end
    end)
end

-- ============================================================================
-- CLIENT: CUSTOM SCULPTED 3D GLOCK 18C/17 IMESH, BOLTED FLASHLIGHT & HL2 HUD
-- ============================================================================

if CLIENT then
    local GlowMat = Material("sprites/light_glow02_add")

    -- Invisible override material used ONLY while engine draws stock c_pistol.mdl
    -- so its 41 bones animate cleanly without drawing a single pixel or depth value.
    local InvisMat = CreateMaterial("mcpd_glock_invis_override_v1", "UnlitGeneric", {
        ["$basetexture"] = "color/white",
        ["$alpha"]       = "0",
        ["$translucent"] = "1",
    })

    -- Vertex-colored sculpted gun material (no backface culling, crisp shading)
    local GlockMat = CreateMaterial("mcpd_glock_sculpt_opaque_v1", "UnlitGeneric", {
        ["$basetexture"] = "color/white",
        ["$vertexcolor"] = "1",
        ["$nocull"]      = "1",
    })

    -- Cached procedural 3D Glock 18C/17 meshes (built once lazily on first draw)
    local GLOCK_MESHES = nil

    -- ------------------------------------------------------------------------
    -- PROCEDURAL 3D GLOCK 18C/17 + STREAMLIGHT TLR-1 FLASHLIGHT MESH BUILDER
    -- Glock-local coordinate system (right-handed, det = +1):
    --   +X = Forward out muzzle (0.00 rear backplate .. 9.86 slide front .. 10.80 bezel)
    --   +Y = Left side of gun (visible in first-person); -Y = Right (ejection port)
    --    Y = 0.00 is the EXACT mathematical centerline of barrel, rail & flashlight!
    --   +Z = Up (0.00 slide seam .. +1.56 top of slide .. -1.68 flashlight center .. -4.55 grip base)
    -- ------------------------------------------------------------------------
    local function BuildGlockMeshes()
        local PAL = {
            slideSteel   = {  52,  57,  66 }, -- Tenifer / DLC dark gunmetal nitride slide
            slideDark    = {  24,  27,  33 }, -- Deep serration grooves, backplate & comp ports
            slideEdge    = {  76,  83,  95 }, -- Machined extractor & selector lever metal
            polymer      = {  34,  37,  43 }, -- Matte charcoal Glock polymer lower frame
            polymerStip  = {  23,  25,  30 }, -- Stippled grip panel texture & trigger guard recess
            polymerRail  = {  28,  31,  37 }, -- Picatinny accessory rail & magwell lip
            steelPin     = { 112, 120, 134 }, -- Frame cross-pins & steel controls
            chamberSatin = { 138, 146, 158 }, -- Brushed stainless-gunmetal chamber hood
            barrelSteel  = {  62,  68,  78 }, -- Dark blued 9mm inner steel barrel
            crownSilver  = { 164, 172, 186 }, -- Machined muzzle crown chamfer
            boreBlack    = {   6,   7,   9 }, -- Deep 9mm recessed bore
            lightBody    = {  28,  32,  40 }, -- Matte black-anodized TLR-1 aluminum housing
            lightClamp   = {  38,  43,  52 }, -- Machined Picatinny rail clamp & rocker switches
            lightBezel   = {  44,  49,  59 }, -- Crenellated tactical bezel head
            lightRing    = { 176, 184, 198 }, -- Signature Streamlight silver accent ring
            lightScrew   = { 142, 150, 164 }, -- Knurled thumbscrew on left clamp
            reflector    = { 196, 208, 224 }, -- Parabolic chrome reflector cup
            lensOff      = {  34,  50,  74 }, -- Coated optical glass lens when OFF
            lensOn       = { 248, 253, 255 }, -- Incandescent white LED emitter when ON
            magBody      = {  29,  32,  38 }, -- Matte polymer Glock magazine sleeve
            magFloor     = {  22,  25,  30 }, -- Textured Glock magazine floorplate / +2 pad
            witnessBrass = { 178, 152,  82 }, -- Subtle brass witness holes on 31-rd stick mag
            sightBody    = {  26,  29,  35 }, -- Combat iron sight steel housing
            tritium      = { 175, 255, 195 }, -- Luminous green-white 3-dot tritium night sights
            dotWhite     = { 235, 240, 248 }, -- Glock 18C Semi-Auto indicator dot
            dotRed       = { 242,  52,  52 }, -- Glock 18C Full-Auto indicator dot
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
                spec = math.pow(math.max(0, n:Dot(HALF_KEY)), 20) * specBoost
            end
            local mul = 0.44 + math.pow(d1, 1.15) * 0.58 + d2 + upLift + botBounce
            local r = math.Clamp(math.floor(col[1] * mul + spec * 215), 0, 255)
            local g = math.Clamp(math.floor(col[2] * mul + spec * 224), 0, 255)
            local b = math.Clamp(math.floor(col[3] * mul + spec * 238), 0, 255)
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
            PushQuad(tris, p001, p101, p111, p011, Vector( 0,  0,  1), col, spec, emissive) -- Top
            PushQuad(tris, p010, p110, p100, p000, Vector( 0,  0, -1), col, spec, emissive) -- Bottom
            PushQuad(tris, p100, p110, p111, p101, Vector( 1,  0,  0), col, spec, emissive) -- Front
            PushQuad(tris, p010, p000, p001, p011, Vector(-1,  0,  0), col, spec, emissive) -- Back
            PushQuad(tris, p010, p011, p111, p110, Vector( 0,  1,  0), col, spec, emissive) -- Left (+Y)
            PushQuad(tris, p100, p101, p001, p000, Vector( 0, -1,  0), col, spec, emissive) -- Right (-Y)
        end

        -- Extruded chamfered profile along X (for realistic beveled Glock slide & frame!)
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

        -- Slanted prism for 18-degree Glock grip, trigger struts & angled magazines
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

        -- Smooth cylinder / conical frustum along +X (barrel, bore, TLR-1 flashlight!)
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

        -- Small cylinder along Y (cross-pins, selector drum, flashlight thumbscrew)
        local function AddCylY(tris, cx, y0, y1, cz, r, sides, col, spec)
            local c0 = Vector(cx, y0, cz)
            local c1 = Vector(cx, y1, cz)
            local n0 = Vector(0, -1, 0)
            local n1 = Vector(0,  1, 0)
            for i = 0, sides - 1 do
                local a0 = (i / sides) * math.pi * 2
                local a1 = ((i + 1) / sides) * math.pi * 2
                local ca0, sa0 = math.cos(a0), math.sin(a0)
                local ca1, sa1 = math.cos(a1), math.sin(a1)
                local p00 = Vector(cx + ca0 * r, y0, cz + sa0 * r)
                local p01 = Vector(cx + ca1 * r, y0, cz + sa1 * r)
                local p10 = Vector(cx + ca0 * r, y1, cz + sa0 * r)
                local p11 = Vector(cx + ca1 * r, y1, cz + sa1 * r)
                local na  = Vector(ca0, 0, sa0)
                local nb  = Vector(ca1, 0, sa1)
                PushTri(tris, p00, na, p11, nb, p01, nb, col, spec)
                PushTri(tris, p00, na, p10, na, p11, nb, col, spec)
                PushTri(tris, c0, n0, p00, n0, p01, n0, col, spec)
                PushTri(tris, c1, n1, p11, n1, p10, n1, col, spec)
            end
        end

        -- ====================================================================
        -- 1. FRAME + STEEL BARREL + CHAMBER + DEAD-CENTER TLR-1 FLASHLIGHT
        -- ====================================================================
        local frameTris = {}

        -- Polymer dust cover & upper receiver rails (flat top, subtly chamfered underside)
        AddChamferBox(frameTris, 1.15, 9.72, -0.60, 0.60, -0.88, 0.02, 0.04, 0.04, 0.11, 0.11, PAL.polymer, 0.12)
        -- Beavertail tang curving smoothly over the right hand web
        AddSlantedPrism(frameTris, 0.85, 1.85, 0.18, 1.55, -0.54, 0.54, -0.64, -0.02, PAL.polymer, 0.12)
        -- Recessed frame-to-slide dark channel shadow strip
        AddBox(frameTris, 0.30, 9.65, -0.56, 0.56, -0.04, 0.08, PAL.slideDark, 0.06)

        -- Front under-barrel Picatinny rail (with 3 cross-slots!)
        AddBox(frameTris, 6.45, 9.62, -0.44, 0.44, -1.04, -0.86, PAL.polymerRail, 0.12)
        for sx = 7.05, 8.85, 0.72 do
            AddBox(frameTris, sx, sx + 0.28, -0.48, 0.48, -1.06, -0.94, PAL.slideDark, 0.05)
        end

        -- Ergonomic 18-degree raked Glock polymer grip (sized to hug c_hands perfectly!)
        AddSlantedPrism(frameTris, 0.68, 2.86, 1.55, 3.68, -0.57, 0.57, -4.52, -0.60, PAL.polymer, 0.10)
        -- Slightly wider ergonomic backstrap contour
        AddSlantedPrism(frameTris, 0.58, 1.05, 1.42, 1.88, -0.48, 0.48, -4.35, -0.78, PAL.polymer, 0.10)
        -- Stippled textured side panels on BOTH sides of the grip
        AddSlantedPrism(frameTris, 0.96, 2.58, 1.72, 3.32,  0.55,  0.60, -4.18, -1.08, PAL.polymerStip, 0.04)
        AddSlantedPrism(frameTris, 0.96, 2.58, 1.72, 3.32, -0.60, -0.55, -4.18, -1.08, PAL.polymerStip, 0.04)
        -- 3 subtle Glock front-strap finger groove contours
        for fi = 0, 2 do
            local fz = -1.78 - fi * 0.86
            local fx = 3.55 + (fz + 0.60) * 0.21
            AddBox(frameTris, fx - 0.12, fx + 0.16, -0.44, 0.44, fz - 0.14, fz + 0.14, PAL.polymerStip, 0.08)
        end
        -- Flared tactical magwell collar at bottom of grip
        AddSlantedPrism(frameTris, 0.60, 2.94, 0.68, 2.88, -0.63, 0.63, -4.58, -4.22, PAL.polymerRail, 0.14)

        -- Squared Glock trigger guard (signature straight front hook + serrations)
        AddSlantedPrism(frameTris, 3.05, 3.45, 3.22, 3.65, -0.34, 0.34, -2.18, -1.35, PAL.polymer, 0.10) -- Rear strut
        AddBox(frameTris, 3.15, 6.20, -0.34, 0.34, -2.18, -1.90, PAL.polymer, 0.10)                       -- Bottom bar
        AddBox(frameTris, 5.88, 6.20, -0.34, 0.34, -2.18, -0.82, PAL.polymer, 0.10)                       -- Squared front
        for gz = -2.06, -1.10, 0.24 do
            AddBox(frameTris, 6.18, 6.26, -0.30, 0.30, gz, gz + 0.10, PAL.polymerStip, 0.06)              -- Front finger serrations
        end

        -- Glock Safe-Action trigger + inner safety tab
        AddSlantedPrism(frameTris, 4.46, 4.78, 4.72, 5.04, -0.15, 0.15, -1.80, -0.84, PAL.slideDark, 0.16)
        AddSlantedPrism(frameTris, 4.72, 4.86, 4.92, 5.06, -0.05, 0.05, -1.72, -1.12, PAL.slideEdge, 0.22)

        -- Left-side & ambidextrous frame controls (right in first-person view!)
        AddBox(frameTris, 2.20, 3.62,  0.58,  0.71, -0.24,  0.04, PAL.steelPin,    0.34) -- Extended slide-stop lever
        AddBox(frameTris, 2.20, 2.52,  0.60,  0.76, -0.26,  0.06, PAL.slideEdge,   0.38) -- Slide-stop thumb pad
        AddBox(frameTris, 3.12, 3.68,  0.56,  0.70, -1.42, -0.96, PAL.polymerStip, 0.14) -- Checkered mag release button
        AddBox(frameTris, 5.38, 5.76, -0.68,  0.68, -0.50, -0.24, PAL.steelPin,    0.32) -- Ambidextrous takedown tab
        -- 3 machined steel frame cross-pins
        AddCylY(frameTris, 1.65, -0.61, 0.61, -0.36, 0.09, 8, PAL.steelPin, 0.45)
        AddCylY(frameTris, 3.88, -0.61, 0.61, -0.44, 0.11, 8, PAL.steelPin, 0.45)
        AddCylY(frameTris, 5.02, -0.61, 0.61, -0.24, 0.09, 8, PAL.steelPin, 0.45)

        -- Brushed stainless-gunmetal chamber hood (gleams inside ejection port & on slide blowback!)
        AddChamferBox(frameTris, 4.70, 6.82, -0.49, 0.49, 0.22, 1.46, 0.10, 0.10, 0.0, 0.0, PAL.chamberSatin, 0.52)
        -- 9mm steel inner barrel, chamfered silver crown & deep recessed black bore (Y = 0.00!)
        AddCylX(frameTris, 6.72, 9.96, 0.00, 0.90, 0.35, 0.35, 14, false, true, PAL.barrelSteel, 0.42)
        AddCylX(frameTris, 9.93, 9.99, 0.00, 0.90, 0.34, 0.31, 14, false, true, PAL.crownSilver, 0.58)
        AddCylX(frameTris, 9.97, 10.01, 0.00, 0.90, 0.21, 0.21, 12, false, true, PAL.boreBlack,  0.00)
        -- Steel recoil spring guide rod under barrel (revealed when slide cycles back!)
        AddCylX(frameTris, 6.55, 9.72, 0.00, 0.30, 0.16, 0.16, 10, false, true, PAL.steelPin, 0.42)

        -- --------------------------------------------------------------------
        -- STREAMLIGHT TLR-1 / SUREFIRE X300 UNDER-BARREL TACTICAL FLASHLIGHT
        -- Bolted DEAD-CENTER (Y = 0.00) directly onto the Glock Picatinny rail!
        -- --------------------------------------------------------------------
        -- Upper rail clamp saddle clasping tightly around the Glock Picatinny rail (ZERO gap!)
        AddChamferBox(frameTris, 6.82, 9.42, -0.58, 0.58, -1.34, -0.84, 0.06, 0.06, 0.08, 0.08, PAL.lightClamp, 0.26)
        -- Left-side knurled steel rail locking thumbscrew (clearly visible in first-person!)
        AddCylY(frameTris, 8.12, 0.56, 0.78, -1.10, 0.19, 10, PAL.lightScrew, 0.50)
        -- Rear battery cap & ambidextrous twin rocker toggle paddles hugging front of trigger guard
        AddBox(frameTris, 6.52, 6.86, -0.46,  0.46, -2.02, -1.24, PAL.lightClamp, 0.22)
        AddBox(frameTris, 6.18, 6.72,  0.34,  0.54, -1.62, -1.14, PAL.lightBody,  0.20) -- Left rocker paddle
        AddBox(frameTris, 6.18, 6.72, -0.54, -0.34, -1.62, -1.14, PAL.lightBody,  0.20) -- Right rocker paddle
        -- Main machined aluminum flashlight body cylinder (DEAD CENTER: cy = 0.00, cz = -1.68!)
        AddCylX(frameTris, 6.65, 9.74, 0.00, -1.68, 0.52, 0.52, 16, true, false, PAL.lightBody, 0.34)
        -- Tapered step-up collar to head
        AddCylX(frameTris, 9.74, 10.02, 0.00, -1.68, 0.52, 0.62, 16, false, false, PAL.lightBezel, 0.38)
        -- Signature Streamlight silver-titanium accent ring around bezel
        AddCylX(frameTris, 10.04, 10.18, 0.00, -1.68, 0.642, 0.642, 16, true, true, PAL.lightRing, 0.60)
        -- Forward machined bezel head (protrudes slightly past muzzle like real X300U / TLR-1 HL!)
        AddCylX(frameTris, 10.02, 10.80, 0.00, -1.68, 0.62, 0.62, 16, false, true, PAL.lightBezel, 0.42)
        -- Parabolic metallic chrome reflector ring inside bezel front
        AddCylX(frameTris, 10.74, 10.82, 0.00, -1.68, 0.51, 0.51, 16, false, true, PAL.reflector, 0.65)

        -- ====================================================================
        -- 1B. DYNAMIC FLASHLIGHT FRONT LED LENS (OFF vs. BRIGHT GLOWING ON!)
        -- ====================================================================
        local lensOffTris, lensOnTris = {}, {}
        AddCylX(lensOffTris, 10.78, 10.84, 0.00, -1.68, 0.44, 0.44, 14, false, true, PAL.lensOff, 0.55, false)
        AddCylX(lensOnTris,  10.78, 10.85, 0.00, -1.68, 0.45, 0.45, 14, false, true, PAL.lensOn,  0.00, true)

        -- ====================================================================
        -- 2. RECIPROCATING GLOCK 18C/17 NITRIDE STEEL SLIDE
        -- ====================================================================
        local slideTris = {}

        -- Rear slide section (with iconic 45-degree Glock top edge bevels!)
        AddChamferBox(slideTris, 0.00, 4.72, -0.64, 0.64, 0.02, 1.56, 0.14, 0.16, 0.00, 0.00, PAL.slideSteel, 0.40)
        -- Mid slide left wall (opposite right-side ejection port cutout!)
        AddChamferBox(slideTris, 4.72, 6.80,  0.22, 0.64, 0.02, 1.56, 0.14, 0.16, 0.00, 0.00, PAL.slideSteel, 0.40)
        -- Mid slide lower-right rail beneath ejection port so frame seam stays solid
        AddBox(slideTris, 4.72, 6.80, -0.64, -0.46, 0.02, 0.42, PAL.slideSteel, 0.36)
        -- Front slide section (with crisp bullnose front chamfer at muzzle!)
        AddChamferBox(slideTris, 6.80, 9.76, -0.64, 0.64, 0.02, 1.56, 0.14, 0.16, 0.00, 0.00, PAL.slideSteel, 0.40)
        AddChamferBox(slideTris, 9.76, 9.88, -0.58, 0.58, 0.06, 1.48, 0.14, 0.14, 0.06, 0.06, PAL.slideSteel, 0.42)

        -- Rear slide backplate (with classic recessed horizontal plate lines)
        AddBox(slideTris, -0.04, 0.02, -0.52, 0.52, 0.10, 1.38, PAL.slideDark, 0.24)
        AddBox(slideTris, -0.06, 0.00, -0.34, 0.34, 0.56, 0.92, PAL.slideEdge, 0.32)

        -- Right-side machined steel extractor bar behind ejection port
        AddBox(slideTris, 3.86, 4.76, -0.66, -0.58, 0.80, 1.18, PAL.slideEdge, 0.48)

        -- 8 Rear Cocking Serrations (both sides of slide)
        for i = 0, 7 do
            local sx = 0.62 + i * 0.28
            AddBox(slideTris, sx, sx + 0.12,  0.62,  0.665, 0.18, 1.32, PAL.slideDark, 0.12)
            AddBox(slideTris, sx, sx + 0.12, -0.665, -0.62, 0.18, 1.32, PAL.slideDark, 0.12)
        end
        -- 5 Front Tactical Cocking Serrations (both sides of slide — Gen 5 / 18C look!)
        for i = 0, 4 do
            local sx = 7.42 + i * 0.28
            AddBox(slideTris, sx, sx + 0.12,  0.62,  0.665, 0.18, 1.32, PAL.slideDark, 0.12)
            AddBox(slideTris, sx, sx + 0.12, -0.665, -0.62, 0.18, 1.32, PAL.slideDark, 0.12)
        end

        -- Glock 18C Signature Twin Top Compensator Ports!
        AddBox(slideTris, 7.68, 8.16, -0.25, 0.25, 1.53, 1.58, PAL.boreBlack, 0.05)
        AddBox(slideTris, 8.34, 8.82, -0.25, 0.25, 1.53, 1.58, PAL.boreBlack, 0.05)

        -- Glock 18C Left-Side Fire-Selector Drum Boss (visible in first-person!)
        AddCylY(slideTris, 1.24, 0.62, 0.72, 0.86, 0.22, 10, PAL.slideEdge, 0.42)

        -- Combat U-Notch Rear Sight & Front Blade Sight (steel housing)
        AddBox(slideTris, 0.44, 1.10, -0.45,  0.45, 1.54, 1.66, PAL.sightBody, 0.26) -- Rear dovetail base
        AddBox(slideTris, 0.48, 1.06,  0.14,  0.45, 1.66, 1.92, PAL.sightBody, 0.28) -- Rear left post
        AddBox(slideTris, 0.48, 1.06, -0.45, -0.14, 1.66, 1.92, PAL.sightBody, 0.28) -- Rear right post
        AddBox(slideTris, 9.04, 9.52, -0.11,  0.11, 1.54, 1.93, PAL.sightBody, 0.28) -- Front blade post

        -- ====================================================================
        -- 2B. SELF-LUMINOUS TRITIUM 3-DOT NIGHT SIGHTS & SELECTOR DOTS (GLOW IN DARK!)
        -- ====================================================================
        local sightGlowTris = {}
        -- 2 Rear green-white tritium dots facing the shooter (-X face)
        AddBox(sightGlowTris, 0.44, 0.50,  0.22,  0.37, 1.72, 1.86, PAL.tritium,  0, true)
        AddBox(sightGlowTris, 0.44, 0.50, -0.37, -0.22, 1.72, 1.86, PAL.tritium,  0, true)
        -- 1 Front green-white tritium dot facing the shooter (-X face)
        AddBox(sightGlowTris, 9.00, 9.06, -0.075, 0.075, 1.73, 1.88, PAL.tritium, 0, true)
        -- Glock 18C Selector position indicator dots on left side of slide (+Y)
        AddBox(sightGlowTris, 1.54, 1.66,  0.63,  0.675, 1.10, 1.22, PAL.dotWhite, 0, true) -- Upper = Semi-Auto
        AddBox(sightGlowTris, 1.54, 1.66,  0.63,  0.675, 0.50, 0.62, PAL.dotRed,   0, true) -- Lower = Full-Auto!

        -- ====================================================================
        -- 2C. ANIMATED GLOCK 18C FIRE-SELECTOR LEVER (FLIPS SEMI <-> FULL-AUTO!)
        -- ====================================================================
        local selSemiTris, selAutoTris = {}, {}
        -- Upward tab pointing to white Semi-Auto dot
        AddSlantedPrism(selSemiTris, 1.18, 1.38, 1.40, 1.62, 0.68, 0.80, 0.80, 1.14, PAL.slideEdge, 0.45)
        -- Downward tab pointing to red Full-Auto dot!
        AddSlantedPrism(selAutoTris, 1.40, 1.62, 1.18, 1.38, 0.68, 0.80, 0.54, 0.90, PAL.dotRed,    0.38)

        -- ====================================================================
        -- 3A. STANDARD 18-ROUND GLOCK MAGAZINE
        -- ====================================================================
        local magStdTris = {}
        -- Upper magazine sleeve seated inside grip (moves cleanly during reload!)
        AddSlantedPrism(magStdTris, 0.78, 2.74, 1.46, 3.42, -0.49, 0.49, -4.55, -1.25, PAL.magBody,  0.14)
        -- Flush classic Glock polymer baseplate with subtle front lip toe
        AddSlantedPrism(magStdTris, 0.64, 2.98, 0.72, 2.86, -0.58, 0.58, -4.96, -4.52, PAL.magFloor, 0.16)

        -- ====================================================================
        -- 3B. EXTENDED 31-ROUND GLOCK "HAPPY STICK" MAGAZINE
        -- ====================================================================
        local magExtTris = {}
        -- Upper magazine sleeve inside grip
        AddSlantedPrism(magExtTris, 0.78, 2.74, 1.46, 3.42, -0.49, 0.49, -4.55, -1.25, PAL.magBody, 0.14)
        -- Long iconic 31-round stick extension continuing smoothly at the exact 18-deg grip rake!
        -- Slope = dx/dz = (1.46 - 0.78) / (-1.25 - (-4.55)) = +0.206
        local extZb = -7.95
        local extShift = (extZb - (-4.55)) * 0.206 -- -0.70 backward along X
        AddSlantedPrism(magExtTris, 0.78 + extShift, 2.74 + extShift, 0.78, 2.74, -0.49, 0.49, extZb, -4.55, PAL.magBody, 0.16)
        -- Subtle rear steel/brass witness holes down the spine of the stick mag
        for wi = 0, 4 do
            local wz = -5.15 - wi * 0.58
            local wx = 0.76 + (wz - (-4.55)) * 0.206
            AddBox(magExtTris, wx - 0.05, wx + 0.06, -0.10, 0.10, wz - 0.07, wz + 0.07, PAL.witnessBrass, 0.45)
        end
        -- Chunky tactical +2 extended basepad at bottom of 31-round stick!
        local padZb = -8.40
        local padShift = (padZb - (-4.55)) * 0.206
        AddSlantedPrism(magExtTris, 0.64 + padShift, 2.98 + padShift, 0.70 + extShift, 2.90 + extShift, -0.58, 0.58, padZb, extZb + 0.08, PAL.magFloor, 0.18)

        -- the raw triangles: they are joined into as few meshes as the moving parts allow
        return {
            frame        = frameTris,
            lensOff      = lensOffTris,
            lensOn       = lensOnTris,
            slide        = slideTris,
            sightGlow    = sightGlowTris,
            selectorSemi = selSemiTris,
            selectorAuto = selAutoTris,
            magStd       = magStdTris,
            magExt       = magExtTris,
        }, Compile
    end

    local GLOCK_TRIS, GLOCK_COMPILE

    --- One mesh out of several parts ("frame+lensOff"), made the first time it is needed.
    local function Piece(name)
        local m = GLOCK_MESHES and GLOCK_MESHES[name]
        if m then return m end
        if not GLOCK_TRIS then GLOCK_TRIS, GLOCK_COMPILE = BuildGlockMeshes() end
        local all = {}
        for part in string.gmatch(name, "[^+]+") do
            for _, t in ipairs(GLOCK_TRIS[part]) do all[#all + 1] = t end
        end
        GLOCK_MESHES = GLOCK_MESHES or {}
        m = GLOCK_COMPILE(all)
        GLOCK_MESHES[name] = m
        return m
    end

    -- what moves on its own: the frame (with the lamp lens), the slide (with its selector), the magazine
    local BODY  = { [false] = "frame+lensOff", [true] = "frame" }                          -- by lamp on
    local SLIDE = { [false] = "slide+selectorSemi", [true] = "slide+selectorAuto" }        -- by full auto
    local MAG   = { [false] = "magStd", [true] = "magExt" }                                -- by extended mag
    local GLOW  = { [false] = "sightGlow", [true] = "sightGlow+lensOn" }                   -- the parts that shine

    -- and all of it as a single piece, for the usual moment when nothing is moving
    local WHOLE = {}
    for _, light in ipairs({ false, true }) do
        WHOLE[light] = {}
        for _, auto in ipairs({ false, true }) do
            WHOLE[light][auto] = {}
            for _, ext in ipairs({ false, true }) do
                WHOLE[light][auto][ext] = BODY[light] .. "+" .. SLIDE[auto] .. "+" .. MAG[ext]
            end
        end
    end

    -- have the usual one ready, so drawing the gun for the first time doesn't hitch
    hook.Add("InitPostEntity", "MCPD_Glock_BuildAhead", function()
        Piece(WHOLE[false][false][false])
        Piece(GLOW[false])
    end)

    -- Helper: Render complete custom sculpted Glock 18C/17 with dynamic lighting,
    -- slide blowback, animated magazine reload, flipping selector & bolted flashlight!
    local function DrawCustomGlock(wep, gunMatrix, slideShiftX, magMatrix, isViewModel)
        local isLight = wep:GetFlashlightOn() == true
        local isAuto  = wep:GetFullAuto() == true
        local isExt   = wep:GetExtendedMag() == true

        -- Sample surrounding world light cleanly so gun matches bright sun & dark alleys
        local gunPos = gunMatrix:GetTranslation()
        local lc = render.GetLightColor(gunPos)
        local boost = isLight and 0.10 or 0
        local lr = math.Clamp(0.32 + lc.x * 1.15 + boost, 0.32, 1.30)
        local lg = math.Clamp(0.32 + lc.y * 1.15 + boost, 0.32, 1.30)
        local lb = math.Clamp(0.34 + lc.z * 1.15 + boost, 0.34, 1.30)

        local sliding = slideShiftX and math.abs(slideShiftX) > 0.001
        local atRest = not sliding and (not magMatrix or magMatrix == gunMatrix)

        -- the slide reciprocates along Glock -X on fire and locks back on empty
        local slideMatrix = gunMatrix
        if sliding then
            local sOff = Matrix()
            sOff:SetTranslation(Vector(slideShiftX, 0, 0))
            slideMatrix = gunMatrix * sOff
        end

        render.SetMaterial(GlockMat)
        render.SetColorModulation(lr, lg, lb)

        if atRest then
            cam.PushModelMatrix(gunMatrix)
                Piece(WHOLE[isLight][isAuto][isExt]):Draw()
            cam.PopModelMatrix()
        else
            cam.PushModelMatrix(gunMatrix)
                Piece(BODY[isLight]):Draw()
            cam.PopModelMatrix()
            cam.PushModelMatrix(magMatrix or gunMatrix)
                Piece(MAG[isExt]):Draw()
            cam.PopModelMatrix()
            cam.PushModelMatrix(slideMatrix)
                Piece(SLIDE[isAuto]):Draw()
            cam.PopModelMatrix()
        end

        -- self-luminous night sights and the lit lamp lens (not darkened)
        render.SetColorModulation(1, 1, 1)
        if atRest then
            cam.PushModelMatrix(gunMatrix)
                Piece(GLOW[isLight]):Draw()
            cam.PopModelMatrix()
        else
            cam.PushModelMatrix(slideMatrix)
                Piece("sightGlow"):Draw()
            cam.PopModelMatrix()
            if isLight then
                cam.PushModelMatrix(gunMatrix)
                    Piece("lensOn"):Draw()
                cam.PopModelMatrix()
            end
        end

        if isLight then
            local lensWorldPos = LocalToWorld(Vector(10.96, 0.00, -1.68), angle_zero, gunPos, gunMatrix:GetAngles())
            local glowSize = isViewModel and 3.8 or 9.5
            render.SetMaterial(GlowMat)
            render.DrawSprite(lensWorldPos, glowSize, glowSize, Color(220, 242, 255, isViewModel and 175 or 225))
        end

        render.SetColorModulation(1, 1, 1)
    end

    surface.CreateFont("MCPD_Glock_HL2Mag", {
        font      = "Verdana",
        size      = 13,
        weight    = 900,
        antialias = true,
    })

    local function DrawBulletIcon(cx, cy, sc, col)
        local bw = math.max(3, math.Round(3.4 * sc))
        local bh = math.max(8, math.Round(10.5 * sc))
        local tipH = math.max(3, math.Round(4.2 * sc))
        local halfW = bw * 0.5

        surface.SetDrawColor(col)
        draw.NoTexture()
        -- Pointed bullet tip
        surface.DrawPoly({
            { x = cx,         y = cy - bh * 0.5 - tipH },
            { x = cx + halfW, y = cy - bh * 0.5 },
            { x = cx - halfW, y = cy - bh * 0.5 },
        })
        -- Main brass body
        surface.DrawRect(math.Round(cx - halfW), math.Round(cy - bh * 0.5), bw, bh)
        -- Tiny rim line at bottom
        surface.DrawRect(math.Round(cx - halfW - 1), math.Round(cy + bh * 0.5 + 1), bw + 2, math.max(1, math.Round(1.4 * sc)))
    end

    local function DrawFlashlightIcon(cx, cy, sc, isOn)
        local col = isOn and Color(255, 236, 95, 255) or Color(255, 200, 0, 62)
        surface.SetDrawColor(col)
        draw.NoTexture()

        -- Handle cylinder
        local hW = math.Round(10 * sc)
        local hH = math.Round(4.5 * sc)
        surface.DrawRect(math.Round(cx - hW * 0.8), math.Round(cy - hH * 0.5), hW, hH)

        -- Flared tactical head
        local headX = math.Round(cx + hW * 0.2)
        surface.DrawPoly({
            { x = headX,                 y = math.Round(cy - hH * 0.5) },
            { x = headX + math.Round(5 * sc), y = math.Round(cy - hH * 0.95) },
            { x = headX + math.Round(5 * sc), y = math.Round(cy + hH * 0.95) },
            { x = headX,                 y = math.Round(cy + hH * 0.5) },
        })

        -- Glowing light rays when turned ON!
        if isOn then
            local rayX1 = headX + math.Round(7 * sc)
            local rayX2 = headX + math.Round(13 * sc)
            surface.SetDrawColor(255, 245, 165, 245)
            surface.DrawLine(rayX1, math.Round(cy - 3 * sc), rayX2, math.Round(cy - 6.5 * sc))
            surface.DrawLine(rayX1, math.Round(cy),          rayX2 + math.Round(1.5 * sc), math.Round(cy))
            surface.DrawLine(rayX1, math.Round(cy + 3 * sc), rayX2, math.Round(cy + 6.5 * sc))
        end
    end

    local function DrawMagazineIcon(cx, cy, sc, isExt)
        local hl2Gold = Color(255, 220, 0, 245)
        local hl2Dark = Color(24, 20, 8, 225)
        local magW    = math.Round(11.5 * sc)
        local magH    = isExt and math.Round(22.5 * sc) or math.Round(14.5 * sc)
        local skew    = math.Round(2.6 * sc)
        local topY    = math.Round(cy - magH * 0.5)
        local botY    = topY + magH

        draw.NoTexture()
        surface.SetDrawColor(hl2Gold)
        -- Classic slanted pistol magazine silhouette (noticeably longer stick mag for 31!)
        surface.DrawPoly({
            { x = cx - magW * 0.5 + skew, y = topY },
            { x = cx + magW * 0.5 + skew, y = topY },
            { x = cx + magW * 0.5 - skew, y = botY },
            { x = cx - magW * 0.5 - skew, y = botY },
        })
        -- Thicker magazine baseplate / floorplate
        surface.DrawRect(math.Round(cx - magW * 0.5 - skew - 1.5 * sc), botY - math.Round(1.5 * sc), math.Round(magW + 3.0 * sc), math.Round(3.0 * sc))

        -- Number cleanly etched onto the magazine ("31" or "18")
        draw.SimpleText(
            isExt and "31" or "18",
            "MCPD_Glock_HL2Mag",
            cx,
            math.Round((topY + botY) * 0.5),
            hl2Dark,
            TEXT_ALIGN_CENTER,
            TEXT_ALIGN_CENTER
        )
    end

    local LIT = {}                                  -- guns with a lamp burning

    function SWEP:DestroyTacticalLight()
        if IsValid(self._ProjLight) then
            self._ProjLight:Remove()
            self._ProjLight = nil
        end
    end

    function SWEP:UpdateTacticalLight()
        local owner = self:GetOwner()
        local active = self:GetFlashlightOn()
            and IsValid(owner)
            and owner:Alive()
            and owner:GetActiveWeapon() == self

        if not active then
            self:DestroyTacticalLight()
            return
        end

        if not IsValid(self._ProjLight) then
            local pt = ProjectedTexture()
            pt:SetTexture("effects/flashlight001")
            pt:SetFarZ(950)
            pt:SetNearZ(8)
            pt:SetFOV(54)
            pt:SetBrightness(2.4)
            pt:SetColor(Color(232, 242, 255))
            self._ProjLight = pt
            LIT[self] = true
        end

        local eyePos = owner:EyePos()
        local eyeAng = owner:EyeAngles()
        local beamPos = eyePos + eyeAng:Forward() * 14 + eyeAng:Right() * 5.2 + eyeAng:Up() * -4.2
        self._ProjLight:SetPos(beamPos)
        self._ProjLight:SetAngles(eyeAng)
        self._ProjLight:Update()
    end

    -- Right-handed (det = +1) viewmodel transform from c_pistol.mdl ValveBiped.Bip01_R_Hand -> Glock-local space
    local VM_LOCAL_OFFSET = Matrix()
    VM_LOCAL_OFFSET:Translate(Vector(1.80, -1.47, -2.86))
    VM_LOCAL_OFFSET:Rotate(Angle(0, 0, 180))

    -- Worldmodel transform when held in player's ValveBiped.Bip01_R_Hand
    local WM_HAND_OFFSET = Matrix()
    WM_HAND_OFFSET:Translate(Vector(1.30, -1.85, -3.40))
    WM_HAND_OFFSET:Rotate(Angle(0, 0, 180))

    -- Worldmodel transform when dropped on the floor (matches w_pistol.mdl physics hull)
    local WM_DROP_OFFSET = Matrix()
    WM_DROP_OFFSET:Translate(Vector(-4.60, 0.00, 0.20))

    -- 1. Hide ONLY stock HL2 c_pistol.mdl mesh while still letting engine update its 41 bones!
    function SWEP:PreDrawViewModel(vm, wep, ply)
        render.SetBlend(0)
        render.MaterialOverride(InvisMat)
        render.OverrideDepthEnable(true, false)
    end

    -- 2. IMMEDIATELY restore normal render state BEFORE c_hands draw so player hands
    --    render in 100% original un-tinted skin/sleeve colors and write clean depth!
    hook.Add("PreDrawPlayerHands", "MCPD_Glock_RestoreHandsRender", function(hands, vm, ply, wep)
        if IsValid(wep) and wep:GetClass() == "weapon_mcpd_glock" then
            render.OverrideDepthEnable(false, false)
            render.MaterialOverride(nil)
            render.SetBlend(1)
            render.SetColorModulation(1, 1, 1)
        end
    end)

    -- 3. Draw our custom sculpted 3D Glock 18C/17 right inside the player's normal hands!
    function SWEP:PostDrawViewModel(vm, wep, ply)
        -- Failsafe restore (covers playermodels without c_hands)
        render.OverrideDepthEnable(false, false)
        render.MaterialOverride(nil)
        render.SetBlend(1)
        render.SetColorModulation(1, 1, 1)

        if not IsValid(vm) then return end

        local handBone = vm:LookupBone("ValveBiped.Bip01_R_Hand")
        if not handBone then return end
        local handMat = vm:GetBoneMatrix(handBone)
        if not handMat then return end

        local gunMatrix = handMat * VM_LOCAL_OFFSET
        local invHand   = handMat:GetInverseTR() or handMat:GetInverse()

        -- Crisp live slide blowback (blends HL2 ValveBiped.square bone + responsive shot pulse + empty lockback!)
        local now = CurTime()
        local curClip = self:Clip1()
        if self._LastClientClip ~= nil and curClip < self._LastClientClip then
            self._LastShotClientTime = now
        end
        self._LastClientClip = curClip

        local slideShiftX = 0
        local slideBone = vm:LookupBone("ValveBiped.square")
        if slideBone and invHand then
            local slideBoneMat = vm:GetBoneMatrix(slideBone)
            if slideBoneMat then
                local relSlide = (invHand * slideBoneMat):GetTranslation()
                slideShiftX = math.Clamp(relSlide.x - 6.10, -2.20, 0.10)
            end
        end

        -- Crisp visual blowback kick for 0.085s after each shot so full-auto looks super snappy
        if self._LastShotClientTime then
            local dt = now - self._LastShotClientTime
            if dt >= 0 and dt < 0.085 then
                local k = math.sin((dt / 0.085) * math.pi)
                slideShiftX = math.min(slideShiftX, -1.55 * k)
            end
        end

        -- Authentic Glock slide-lock open when magazine hits 0 (closes cleanly during reload!)
        if curClip <= 0 and now >= self:GetReloadFinishTime() then
            slideShiftX = math.min(slideShiftX, -1.48)
        end

        -- Animated magazine transform (tracks ValveBiped.clip smoothly during reloads!)
        local magMatrix = gunMatrix
        local clipBone = vm:LookupBone("ValveBiped.clip")
        if clipBone and invHand then
            local clipBoneMat = vm:GetBoneMatrix(clipBone)
            if clipBoneMat then
                local relClip = invHand * clipBoneMat
                local isReloading = now < self:GetReloadFinishTime()
                if not isReloading and not self._ClipToGunMat then
                    local relPos = relClip:GetTranslation()
                    if relPos:DistToSqr(Vector(3.82, -1.41, -0.59)) < 0.35 then
                        local invRest = relClip:GetInverseTR() or relClip:GetInverse()
                        if invRest then
                            self._ClipToGunMat = invRest * VM_LOCAL_OFFSET
                        end
                    end
                end
                if isReloading and self._ClipToGunMat then
                    magMatrix = clipBoneMat * self._ClipToGunMat
                end
            end
        end

        DrawCustomGlock(self, gunMatrix, slideShiftX, magMatrix, true)
        self:UpdateTacticalLight()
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

        -- Never rely on client Clip1() for worldmodels (Source returns -1/0 for NPCs & dropped guns!).
        -- Use server-networked LastShotTime for live per-shot blowback + SlideLocked only when truly empty!
        local now = CurTime()
        local slideShiftX = 0
        local shotAge = now - self:GetLastShotTime()
        if shotAge >= 0 and shotAge < 0.085 then
            local k = math.sin((shotAge / 0.085) * math.pi)
            slideShiftX = -1.42 * k
        end
        if self:GetSlideLocked() and now >= self:GetReloadFinishTime() then
            slideShiftX = math.min(slideShiftX, -1.42)
        end
        DrawCustomGlock(self, gunMatrix, slideShiftX, gunMatrix, false)
        self:UpdateTacticalLight()
    end

    -- Clean up ProjectedTexture whenever weapon stops being drawn/equipped
    hook.Add("Think", "MCPD_Glock_LightCleanup", function()
        if not next(LIT) then return end
        local ply = LocalPlayer()
        if not IsValid(ply) then return end
        local active = ply:GetActiveWeapon()
        for wep in pairs(LIT) do
            if not IsValid(wep) or not wep._ProjLight then
                LIT[wep] = nil
            elseif wep ~= active or not wep:GetFlashlightOn() then
                wep:DestroyTacticalLight()
                LIT[wep] = nil
            end
        end
    end)

    -- Classic Half-Life 2 styled icon cluster sitting cleanly right above the default HL2 bottom-right AMMO counter!
    --- four ticks that open with the spread: the shot goes inside them
    function SWEP:DoDrawCrosshair(x, y)
        local heat = math.max(0, (self.TBMG_Heat or 0) - (CurTime() - (self.TBMG_HeatAt or 0)) * HEAT_COOL)
        local sc = math.Clamp(ScrH() / 720, 0.8, 2.2)
        local gap = math.Round((4 + heat * 15) * sc)
        local len = math.Round(6 * sc)
        for _, c in ipairs({ { Color(0, 0, 0, 150), 1 }, { Color(255, 255, 255, 235), 0 } }) do
            surface.SetDrawColor(c[1])
            local o = c[2]
            surface.DrawRect(x - 1 - o, y - gap - len - o, 2 + o * 2, len + o * 2)
            surface.DrawRect(x - 1 - o, y + gap - o, 2 + o * 2, len + o * 2)
            surface.DrawRect(x - gap - len - o, y - 1 - o, len + o * 2, 2 + o * 2)
            surface.DrawRect(x + gap - o, y - 1 - o, len + o * 2, 2 + o * 2)
            surface.DrawRect(x - 1 - o, y - 1 - o, 2 + o * 2, 2 + o * 2)
        end
        return true
    end

    function SWEP:DrawHUD()
        local sw, sh = ScrW(), ScrH()
        local sc = math.Clamp(sh / 480, 1.0, 2.5)

        -- Aligns directly above Source's stock CHudAmmo panel (same 136x36 proportions & 16px right margin)
        local boxW = math.Round(136 * sc)
        local boxH = math.Round(32 * sc)
        local bx   = sw - math.Round(152 * sc)
        local by   = sh - math.Round(88 * sc)
        local midY = by + boxH * 0.5

        -- Exact classic HL2 translucent dark rounded backdrop
        draw.RoundedBox(math.Round(6 * sc), bx, by, boxW, boxH, Color(0, 0, 0, 82))

        local isLight = self:GetFlashlightOn()
        local isAuto  = self:GetFullAuto()
        local isExt   = self:GetExtendedMag()
        local hl2Gold = Color(255, 220, 0, 245)

        -- 1. Left: Flashlight icon (lights up glowing yellow with rays when ON!)
        DrawFlashlightIcon(bx + math.Round(24 * sc), midY, sc, isLight)

        -- Subtle vertical HL2 amber dividers
        surface.SetDrawColor(255, 220, 0, 38)
        surface.DrawRect(bx + math.Round(48 * sc), by + math.Round(6 * sc), 1, boxH - math.Round(12 * sc))
        surface.DrawRect(bx + math.Round(94 * sc), by + math.Round(6 * sc), 1, boxH - math.Round(12 * sc))

        -- 2. Center: Fire mode (1 bullet = Semi-Auto, 3 bullets = Full-Auto!)
        local midX = bx + math.Round(71 * sc)
        if isAuto then
            local gap = math.Round(6.2 * sc)
            DrawBulletIcon(midX - gap, midY + math.Round(1.5 * sc), sc, hl2Gold)
            DrawBulletIcon(midX,       midY + math.Round(1.5 * sc), sc, hl2Gold)
            DrawBulletIcon(midX + gap, midY + math.Round(1.5 * sc), sc, hl2Gold)
        else
            DrawBulletIcon(midX, midY + math.Round(1.5 * sc), sc, hl2Gold)
        end

        -- 3. Right: Magazine icon (compact "18" mag vs. bigger extended "31" stick mag!)
        DrawMagazineIcon(bx + math.Round(115 * sc), midY, sc, isExt)
    end
end
