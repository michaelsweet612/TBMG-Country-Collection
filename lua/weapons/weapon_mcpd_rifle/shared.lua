--[[===========================================================================
    MCPD SWAT Rifle (`weapon_mcpd_rifle`)
    ---------------------------------------------------------------------------
    Part of "TbMg's Country Collection" (Q -> Weapons).
    The blacked-out assault rifle MCPD SWAT carry. 30 rounds, full auto, uses
    SMG ammo. The gun model is in cl_tbmg_swat_rifle.lua and is drawn over the
    hidden stock shotgun model.
===========================================================================--]]

AddCSLuaFile()

SWEP.PrintName       = "MCPD SWAT Rifle"
SWEP.Author          = "TbMg's Country Collection"
SWEP.Category        = "TbMg's Country Collection: Weapons"
SWEP.Instructions    = "[LMB] Full auto • [RMB] Aim • [double RMB] Magnifier • [R] Reload"
SWEP.Spawnable       = true
SWEP.AdminOnly       = false

SWEP.Slot            = 2
SWEP.SlotPos         = 4
SWEP.DrawAmmo        = true
SWEP.DrawCrosshair   = true
SWEP.AutoSwitchTo    = false
SWEP.AutoSwitchFrom  = false
SWEP.Weight          = 6

SWEP.ViewModel       = "models/weapons/c_shotgun.mdl"
SWEP.WorldModel      = "models/weapons/w_shotgun.mdl"
SWEP.ViewModelFOV    = 60
SWEP.UseHands        = true
SWEP.HoldType        = "ar2"

SWEP.Primary.ClipSize      = 30
SWEP.Primary.DefaultClip   = 120
SWEP.Primary.Automatic     = true
SWEP.Primary.Ammo          = "SMG1"

SWEP.Secondary.ClipSize    = -1
SWEP.Secondary.DefaultClip = -1
SWEP.Secondary.Automatic   = false
SWEP.Secondary.Ammo        = "none"

local function RegisterForNPCs()
    for _, v in pairs(list.Get("NPCUsableWeapons")) do
        if v.class == "weapon_mcpd_rifle" then return end
    end
    list.Add("NPCUsableWeapons", { class = "weapon_mcpd_rifle", title = "MCPD SWAT Rifle", category = "TbMg's Country Collection" })
end
RegisterForNPCs()

function SWEP:CanBePickedUpByNPCs() return true end
function SWEP:GetCapabilities() return bit.bor(CAP_WEAPON_RANGE_ATTACK1, CAP_INNATE_RANGE_ATTACK1) end
function SWEP:GetNPCBurstSettings() return 3, 6, 0.09 end
function SWEP:GetNPCRestTimes() return 0.35, 0.7 end
function SWEP:GetNPCBulletSpread() return 3 end

function SWEP:ApplyOwnerHoldType()
    local owner = self:GetOwner()
    -- metrocops have no rifle animations, so they hold it like a submachine gun
    if IsValid(owner) and owner:IsNPC() and owner:GetClass() == "npc_metropolice" then
        self:SetHoldType("smg")
    else
        self:SetHoldType("ar2")
    end
end

function SWEP:Initialize() self:ApplyOwnerHoldType() end
function SWEP:Equip() self:ApplyOwnerHoldType() end
function SWEP:OwnerChanged() self:ApplyOwnerHoldType() end

function SWEP:Deploy()
    self:ApplyOwnerHoldType()
    if self.SetReloadStart then self:SetReloadStart(0) end
    return true
end

function SWEP:Holster()
    if self.SetReloadStart then self:SetReloadStart(0) end     -- putting it away drops the reload
    return true
end

function SWEP:SetupDataTables()
    self:NetworkVar("Float", 0, "ReloadStart")            -- when this magazine swap began, 0 = not reloading
end

local HEAT_SHOT, HEAT_COOL = 0.4, 2.5                      -- spread gained per round, and lost per second

local RELOAD_TIME = 2.4                                   -- matches TBMG_SWATGRIP.RELOAD_TIME

local function Reloading(self)
    local start = self.GetReloadStart and self:GetReloadStart() or 0
    return start > 0 and CurTime() - start < RELOAD_TIME
end

function SWEP:PrimaryAttack(npcShootPos, npcShootDir)
    local owner = self:GetOwner()
    if not IsValid(owner) then return end
    local isPly = owner:IsPlayer()
    if isPly and Reloading(self) then return end

    if self:Clip1() <= 0 then
        if isPly then
            self:EmitSound("weapons/pistol/pistol_empty.wav", 70)
            self:SetNextPrimaryFire(CurTime() + 0.25)
            self:Reload()
        else
            self:EmitSound("weapons/smg1/smg1_reload.wav", 74, 90)
            self:SetClip1(self.Primary.ClipSize)
            self:SetNextPrimaryFire(CurTime() + 1.6)
        end
        return
    end
    self:SetNextPrimaryFire(CurTime() + 0.09)

    -- A tap lands exactly where the crosshair is. Holding the trigger opens the spread up (the crosshair opens with
    -- it); aimed down the sight it stays much tighter. Nothing random is added to your view, so it never pulls off.
    local now = CurTime()
    self.TBMG_Heat = math.max(0, (self.TBMG_Heat or 0) - (now - (self.TBMG_HeatAt or now)) * HEAT_COOL)
    local aimed = isPly and owner:KeyDown(IN_ATTACK2)
    local spread = isPly and (aimed and 0.007 or 0.022) * math.min(1, self.TBMG_Heat) or 0.045
    self.TBMG_Heat, self.TBMG_HeatAt = math.min(1, self.TBMG_Heat + HEAT_SHOT), now
    owner:FireBullets({
        Num      = 1,
        Src      = npcShootPos or owner:GetShootPos(),
        Dir      = npcShootDir or owner:GetAimVector(),
        Spread   = Vector(spread, spread, 0),
        Damage   = isPly and 15 or 6,           -- head shots are worth more, see below
        Force    = 4,
        Tracer   = 1,
        AmmoType = "SMG1",
    })
    self:EmitSound("weapons/ar2/fire1.wav", 90, 112, 1, CHAN_WEAPON)
    self:TakePrimaryAmmo(1)
    owner:MuzzleFlash()
    self:SetNWFloat("TBMG_Kick", CurTime())
    if isPly then
        owner:SetAnimation(PLAYER_ATTACK1)
        owner:ViewPunch(Angle(-0.5, 0, 0))
    end
end

function SWEP:NPCShoot_Primary(shootPos, shootDir)
    if CurTime() < self:GetNextPrimaryFire() then return end
    self:PrimaryAttack(shootPos, shootDir)
end

-- aiming and the magnifier are done on your own screen only (below), so the server does no extra work
function SWEP:SecondaryAttack() end

if SERVER then
    -- your shots: 15 anywhere on the body, 50 for clipping the head, 100 through the middle of the skull
    local SKULL = 4.2
    local function HeadDamage(victim, hitgroup, dmg)
        local att = dmg:GetAttacker()
        if not (IsValid(att) and att:IsPlayer() and dmg:IsBulletDamage()) then return end
        local wep = att:GetActiveWeapon()
        if not (IsValid(wep) and wep:GetClass() == "weapon_mcpd_rifle") then return end
        local worth = 15
        if hitgroup == HITGROUP_HEAD then
            worth = 50
            local bone = victim:LookupBone("ValveBiped.Bip01_Head1")
            local at = bone and victim:GetBonePosition(bone)
            if at then
                -- how close the bullet's line passed to the middle of the head
                local from = dmg:GetDamagePosition()
                local dir = (from - att:GetShootPos()):GetNormalized()
                local mid = at + Vector(0, 0, 3) - from
                if (mid - dir * mid:Dot(dir)):Length() <= SKULL then worth = 100 end
            end
        end
        dmg:SetDamage(worth)
        return false                                 -- our numbers, not the usual head / limb multipliers
    end
    hook.Add("ScaleNPCDamage", "TBMG_SwatRifle_Damage", HeadDamage)
    hook.Add("ScalePlayerDamage", "TBMG_SwatRifle_Damage", HeadDamage)
end

-- A magazine swap of our own: the borrowed shotgun model only knows how to push in shells, which left
-- the gun tipped up afterwards. The gun stays level; the hands and magazine are moved by cl_tbmg_swat_grip.
function SWEP:Reload()
    local owner = self:GetOwner()
    if not IsValid(owner) or not owner:IsPlayer() then return end
    if Reloading(self) or self:Clip1() >= self.Primary.ClipSize or owner:GetAmmoCount(self.Primary.Ammo) <= 0 then return end
    self:SetReloadStart(CurTime())
    self:SetNextPrimaryFire(CurTime() + RELOAD_TIME)
    owner:SetAnimation(PLAYER_RELOAD)
    self:EmitSound("weapons/smg1/smg1_reload.wav", 72, 90)
end

function SWEP:Think()
    if (self.GetReloadStart and self:GetReloadStart() or 0) <= 0 or Reloading(self) then return end
    local owner = self:GetOwner()
    if not IsValid(owner) then return end
    local take = math.min(self.Primary.ClipSize - self:Clip1(), owner:GetAmmoCount(self.Primary.Ammo))
    if take > 0 then
        self:SetClip1(self:Clip1() + take)
        owner:RemoveAmmo(take, self.Primary.Ammo)
    end
    self:SetReloadStart(0)
end

if CLIENT then
    TBMG_SWATGUN = TBMG_SWATGUN or {}
    local InvisMat = CreateMaterial("tbmg_swat_rifle_invis_v1", "UnlitGeneric", {
        ["$basetexture"] = "color/white",
        ["$alpha"]       = "0",
        ["$translucent"] = "1",
    })

    local function DrawRifle(wep, matrix, mag, flip)
        TBMG_SWATGUN.Draw(TBMG_SWATGUN.Kick(wep, matrix), mag, flip)
    end

    -- ---- aiming: hold right mouse; double right click swings the magnifier over (or away again)
    local DOUBLE = 0.32
    local wasDown, lastPress = false, -10

    local function Ease(t) return t * t * (3 - 2 * t) end
    local function Aim(wep) return Ease(wep.TBMG_Aim or 0), Ease(wep.TBMG_Flip or 0) end

    --- true once you are looking through the magnifier
    local function Scoped(wep) return (wep.TBMG_Aim or 0) > 0.92 and (wep.TBMG_Flip or 0) > 0.92 end

    hook.Add("Think", "TBMG_SwatRifle_Aim", function()
        local ply = LocalPlayer()
        if not IsValid(ply) then return end
        local wep = ply:GetActiveWeapon()
        if not IsValid(wep) or wep:GetClass() ~= "weapon_mcpd_rifle" then wasDown = false return end
        local down = ply:KeyDown(IN_ATTACK2)
        if down and not wasDown then
            if CurTime() - lastPress <= DOUBLE then
                wep.TBMG_Magnified = not wep.TBMG_Magnified
                surface.PlaySound("weapons/smg1/switch_single.wav")
                local cv = GetConVar("tbmg_captions_guns")          -- only your own ears hear this one
                if gui.AddCaption and (not cv or cv:GetBool()) then gui.AddCaption("<clr:255,215,140>[Magnifier flips]", 1.6, false) end
                lastPress = -10
            else
                lastPress = CurTime()
            end
        end
        wasDown = down
        local reloading = TBMG_SWATGRIP and TBMG_SWATGRIP.ReloadAge(wep)
        local dt = FrameTime()
        wep.TBMG_Aim = math.Approach(wep.TBMG_Aim or 0, (down and not reloading) and 1 or 0, dt / 0.18)
        wep.TBMG_Flip = math.Approach(wep.TBMG_Flip or 0, wep.TBMG_Magnified and 1 or 0, dt / 0.28)
        wep.BobScale = 1 - 0.9 * wep.TBMG_Aim        -- hold still while aiming
        wep.SwayScale = 1 - 0.9 * wep.TBMG_Aim
    end)

    --- the rifle's place in first person: in your hands, or raised so the sight is in front of your eye
    function TBMG_SWATGUN.ViewGun(wep, vm)
        local bone = IsValid(vm) and vm:LookupBone("ValveBiped.Gun")
        local mat = bone and vm:GetBoneMatrix(bone)
        if not mat then return end
        local m = mat * TBMG_SWATGUN.ViewMatrix()
        local a = Aim(wep)
        if a > 0 then
            local eye, ang, at = EyePos(), EyeAngles(), TBMG_SWATGUN.SIGHT
            local aimed = eye + ang:Forward() * (TBMG_SWATGUN.EYE - at[1]) + ang:Right() * at[2] - ang:Up() * at[3]
            local pos, turned = m:GetTranslation(), m:GetAngles()
            m:SetAngles(LerpAngle(a, turned, ang))
            m:SetTranslation(LerpVector(a, pos, aimed))
        end
        return m
    end

    function SWEP:TranslateFOV(fov)
        local a, f = Aim(self)
        if a <= 0 then return fov end
        -- a touch closer with the plain sight, three times through the magnifier
        local zoom = 1 + a * (0.2 + 1.8 * f)
        return math.deg(2 * math.atan(math.tan(math.rad(fov) / 2) / zoom))
    end

    function SWEP:AdjustMouseSensitivity()
        local a, f = Aim(self)
        if a > 0 then return 1 - a * (0.2 + 0.45 * f) end
    end

    --- hip fire: four ticks that open with the spread (the shot goes inside them); aimed, the sight is the aim
    function SWEP:DoDrawCrosshair(x, y)
        if (self.TBMG_Aim or 0) > 0.3 then return true end
        local heat = math.max(0, (self.TBMG_Heat or 0) - (CurTime() - (self.TBMG_HeatAt or 0)) * HEAT_COOL)
        local sc = math.Clamp(ScrH() / 720, 0.8, 2.2)
        local gap = math.Round((5 + heat * 17) * sc)
        local len = math.Round(7 * sc)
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

    -- the view through the magnifier: a round eyepiece with the red ring and dot in the middle
    local function Disc(x, y, r0, r1, col)
        surface.SetDrawColor(col)
        draw.NoTexture()
        for i = 0, 63 do
            local a, b = i / 64 * math.pi * 2, (i + 1) / 64 * math.pi * 2
            local ca, sa, cb, sb = math.cos(a), math.sin(a), math.cos(b), math.sin(b)
            surface.DrawPoly({
                { x = x + ca * r1, y = y + sa * r1 }, { x = x + cb * r1, y = y + sb * r1 },
                { x = x + cb * r0, y = y + sb * r0 }, { x = x + ca * r0, y = y + sa * r0 },
            })
        end
    end

    local BLACK, BEZEL, SHADE, RED = Color(0, 0, 0, 255), Color(24, 26, 30, 255), Color(0, 0, 0, 110), Color(255, 60, 40, 235)

    function SWEP:DrawHUD()
        if not Scoped(self) then return end
        local x, y, h = ScrW() / 2, ScrH() / 2, ScrH()
        local r = h * 0.41
        Disc(x, y, r, math.sqrt(x * x + y * y) + 4, BLACK)
        Disc(x, y, r - h * 0.022, r, BEZEL)
        Disc(x, y, r - h * 0.045, r - h * 0.022, SHADE)
        Disc(x, y, h * 0.032, h * 0.036, RED)
        Disc(x, y, 0, h * 0.0035, RED)
        surface.SetDrawColor(RED)
        for _, d in ipairs({ { 0, -1 }, { 0, 1 }, { -1, 0 }, { 1, 0 } }) do
            local from, to = h * 0.036, h * 0.05
            surface.DrawLine(x + d[1] * from, y + d[2] * from, x + d[1] * to, y + d[2] * to)
        end
    end

    --- where the magazine is right now: nil = in the gun, false = out of sight, else how far it has moved
    local function Magazine(wep)
        local t = TBMG_SWATGRIP and TBMG_SWATGRIP.ReloadAge(wep)
        if not t then return nil end
        local _, at = TBMG_SWATGRIP.Reload(t)
        return at or false
    end

    -- the gun comes up into view for the swap and turns its magazine well to you, muzzle level
    local WELL = { 23.4, -9, -9.3 }                     -- about where the magazine goes in, from the eye
    function SWEP:GetViewModelPosition(pos, ang)
        local t = TBMG_SWATGRIP and TBMG_SWATGRIP.ReloadAge(self)
        if t then
            local _, _, lift = TBMG_SWATGRIP.Reload(t)
            local turned = Angle(ang.p, ang.y, ang.r)
            turned:RotateAroundAxis(ang:Up(), lift[4])
            turned:RotateAroundAxis(turned:Forward(), lift[5])
            -- turn about the magazine well, not about your eye
            local function Well(a) return a:Forward() * WELL[1] - a:Right() * WELL[2] + a:Up() * WELL[3] end
            pos = pos + Well(ang) - Well(turned) - ang:Right() * lift[1] + ang:Up() * lift[2] + ang:Forward() * lift[3]
            ang = turned
        end
        local a = Aim(self)
        if a > 0 then
            -- bring the arms in with the rifle
            pos = pos - ang:Forward() * (8.4 * a) - ang:Right() * (9 * a) + ang:Up() * (2 * a)
        end
        return pos, ang
    end

    local function RestoreRender()
        render.OverrideDepthEnable(false, false)
        render.MaterialOverride(nil)
        render.SetBlend(1)
    end

    -- the stock shotgun still animates, it just isn't seen
    function SWEP:PreDrawViewModel()
        if Scoped(self) then return true end            -- your eye is at the magnifier
        local hands = LocalPlayer():GetHands()
        if TBMG_SWATGRIP and IsValid(hands) then TBMG_SWATGRIP.WatchHands(hands) end
        render.SetBlend(0)
        render.MaterialOverride(InvisMat)
        render.OverrideDepthEnable(true, false)
    end

    hook.Add("PreDrawPlayerHands", "TBMG_SwatRifle_Hands", function(_, _, _, wep)
        if IsValid(wep) and wep:GetClass() == "weapon_mcpd_rifle" then RestoreRender() end
    end)

    function SWEP:PostDrawViewModel(vm)
        RestoreRender()
        local gun = TBMG_SWATGUN.ViewGun(self, vm)
        if gun then
            local _, flip = Aim(self)
            DrawRifle(self, gun, Magazine(self), flip)
        end
    end

    function SWEP:DrawWorldModel()
        local owner = self:GetOwner()
        if IsValid(owner) then
            if TBMG_SWATGRIP then TBMG_SWATGRIP.Watch(owner) end      -- the support hand takes its grip
            local bone = owner:LookupBone("ValveBiped.Bip01_R_Hand")
            local mat = bone and owner:GetBoneMatrix(bone)
            if mat then
                DrawRifle(self, mat * TBMG_SWATGUN.HandMatrix())
                return
            end
        end
        local lying = Matrix()
        lying:Translate(self:GetPos() + Vector(0, 0, 3))
        lying:Rotate(self:GetAngles())
        DrawRifle(self, lying)
    end
end
