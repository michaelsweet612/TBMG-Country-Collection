--[[===========================================================================
    Handcuffs SWEP (`weapon_tbmg_handcuffs`)
    ---------------------------------------------------------------------------
    Part of "TbMg's Country Collection" (Q -> Weapons).
      • Stand BEHIND someone with the cuffs out and press [E] (or left click).
        They are cuffed and you are holding them straight away.
      • Held up like a pistol. Once on, the cuffs are on their wrists and you have them by the arms.
      • While holding: [LMB] take to jail, [RMB] teleport them where you aim,
        [R] uncuff, [E] let go (press [E] on them to grab them again).
    The rules live in sh_tbmg_handcuffs.lua / sv_tbmg_handcuffs.lua.
===========================================================================--]]

AddCSLuaFile()

SWEP.PrintName          = "Handcuffs"
SWEP.Author             = "TbMg's Country Collection"
SWEP.Instructions       = "Stand behind someone and press E. Holding them: Left click = jail, Right click = teleport, R = uncuff, E = let go."
SWEP.Category           = "TbMg's Country Collection"
SWEP.Spawnable          = true
SWEP.AdminOnly          = false

SWEP.Slot               = 4
SWEP.SlotPos            = 2
SWEP.DrawAmmo           = false
SWEP.DrawCrosshair      = true
SWEP.AutoSwitchTo       = false
SWEP.AutoSwitchFrom     = false
SWEP.Weight             = 1

SWEP.ViewModel          = "models/weapons/c_pistol.mdl"
SWEP.WorldModel         = "models/Items/BoxSRounds.mdl"      -- only a stand-in: the cuffs are drawn by the code below
SWEP.UseHands           = true
SWEP.ViewModelFOV       = 68
SWEP.HoldType           = "pistol"

SWEP.Primary.ClipSize       = -1
SWEP.Primary.DefaultClip    = -1
SWEP.Primary.Automatic      = false
SWEP.Primary.Ammo           = "none"

SWEP.Secondary.ClipSize     = -1
SWEP.Secondary.DefaultClip  = -1
SWEP.Secondary.Automatic    = false
SWEP.Secondary.Ammo         = "none"

local GRAB_VIEWMODEL = "models/weapons/c_arms.mdl"

function SWEP:Initialize()
    self:SetHoldType(self.HoldType)
end

function SWEP:Deploy()
    self:SetHoldType(self.HoldType)
    self.Grabbing = false
    return true
end

-- Cuffs in the hand until they are on someone; then both hands hold that person
function SWEP:Think()
    if CLIENT then return end
    local ply = self:GetOwner()
    if not IsValid(ply) or not ply:IsPlayer() then return end
    local grabbing = IsValid(ply:GetNWEntity("TBMG_Escorting"))
    if grabbing == (self.Grabbing == true) then return end
    self.Grabbing = grabbing
    self:SetHoldType(grabbing and "duel" or "pistol")
    local vm = ply:GetViewModel()
    if not IsValid(vm) then return end
    vm:SetWeaponModel(grabbing and GRAB_VIEWMODEL or self.ViewModel, self)
    local seq = grabbing and vm:LookupSequence("fists_idle_01") or vm:SelectWeightedSequence(ACT_VM_DRAW)
    if seq and seq >= 0 then vm:SendViewModelMatchingSequence(seq) end
end

function SWEP:PrimaryAttack()
    self:SetNextPrimaryFire(CurTime() + 0.6)
    if CLIENT then return end
    local ply = self:GetOwner()
    if not IsValid(ply) or not ply:IsPlayer() then return end

    local held = TBMG_CUFFS.Held(ply)
    if IsValid(held) then
        TBMG_CUFFS.Jail(ply, held)
        return
    end
    local ent = TBMG_CUFFS.LookTarget(ply)
    if not IsValid(ent) then return end
    if TBMG_CUFFS.IsCuffed(ent) then TBMG_CUFFS.Grab(ply, ent)
    else TBMG_CUFFS.Cuff(ply, ent) end
end

function SWEP:SecondaryAttack()
    self:SetNextSecondaryFire(CurTime() + 0.6)
    if CLIENT then return end
    local ply = self:GetOwner()
    if not IsValid(ply) or not ply:IsPlayer() then return end
    local held = TBMG_CUFFS.Held(ply)
    if IsValid(held) then TBMG_CUFFS.Teleport(ply, held) end
end

function SWEP:Reload()
    if CLIENT or CurTime() < (self.NextUncuff or 0) then return end
    self.NextUncuff = CurTime() + 0.8
    local ply = self:GetOwner()
    if not IsValid(ply) or not ply:IsPlayer() then return end
    local ent = TBMG_CUFFS.Held(ply)
    if not IsValid(ent) then ent = TBMG_CUFFS.LookTarget(ply) end
    if IsValid(ent) then TBMG_CUFFS.Uncuff(ent) end
end

if CLIENT then
    -- ---- real handcuffs: a solid 3D model built once from triangles (steel bracelets, lock housings, swivels, chain links)
    local CuffMat = CreateMaterial("tbmg_cuffs_steel_v1", "UnlitGeneric", {
        ["$basetexture"] = "color/white",
        ["$vertexcolor"] = "1",
        ["$nocull"]      = "1",
    })
    local LIGHT = Vector(0.35, 0.3, 0.88):GetNormalized()
    local NICKEL, DARK, BRIGHT = { 196, 202, 212 }, { 104, 110, 122 }, { 226, 230, 238 }
    local R, TUBE = 2.2, 0.42                     -- bracelet radius and thickness (source units)
    local meshes

    local function Add(tris, a, b, c, col)
        local n = (b - a):Cross(c - a)
        if n:LengthSqr() < 1e-9 then return end
        n:Normalize()
        local k = 0.5 + 0.5 * math.max(0, n:Dot(LIGHT)) + 0.12 * math.abs(n.x)
        local r, g, bl = math.min(255, col[1] * k), math.min(255, col[2] * k), math.min(255, col[3] * k)
        tris[#tris + 1] = { a, b, c, n, r, g, bl }
    end

    local function Quad(tris, a, b, c, d, col) Add(tris, a, b, c, col) Add(tris, a, c, d, col) end

    local function Box(tris, cx, cy, cz, sx, sy, sz, col)
        local x0, x1, y0, y1, z0, z1 = cx - sx, cx + sx, cy - sy, cy + sy, cz - sz, cz + sz
        local v = function(x, y, z) return Vector(x, y, z) end
        Quad(tris, v(x0, y0, z0), v(x1, y0, z0), v(x1, y1, z0), v(x0, y1, z0), col)
        Quad(tris, v(x0, y0, z1), v(x0, y1, z1), v(x1, y1, z1), v(x1, y0, z1), col)
        Quad(tris, v(x0, y0, z0), v(x0, y0, z1), v(x1, y0, z1), v(x1, y0, z0), col)
        Quad(tris, v(x0, y1, z0), v(x1, y1, z0), v(x1, y1, z1), v(x0, y1, z1), col)
        Quad(tris, v(x0, y0, z0), v(x0, y1, z0), v(x0, y1, z1), v(x0, y0, z1), col)
        Quad(tris, v(x1, y0, z0), v(x1, y0, z1), v(x1, y1, z1), v(x1, y1, z0), col)
    end

    --- a round bar swept along a path: P(t) is the centre line, N(t) points outward in the path's plane, axis is the other direction
    local function Sweep(tris, P, N, axis, t0, t1, steps, r, col)
        local sides = 8
        local ring = function(t)
            local p, n, pts = P(t), N(t), {}
            for j = 0, sides - 1 do
                local b = j / sides * math.pi * 2
                pts[j] = p + n * (math.cos(b) * r) + axis * (math.sin(b) * r)
            end
            return pts
        end
        local prev = ring(t0)
        for i = 1, steps do
            local cur = ring(t0 + (t1 - t0) * i / steps)
            for j = 0, sides - 1 do
                local k = (j + 1) % sides
                Quad(tris, prev[j], cur[j], cur[k], prev[k], col)
            end
            prev = cur
        end
    end

    local function BuildCuff()      -- the bracelet's axis is local x; its swivel is at the bottom (-z), its lock at the top (+z)
        local t = {}
        local X = Vector(1, 0, 0)
        local P = function(a) return Vector(0, math.cos(a) * R, math.sin(a) * R) end
        local N = function(a) return Vector(0, math.cos(a), math.sin(a)) end
        Sweep(t, P, N, X, math.rad(112), math.rad(112 + 316), 22, TUBE, NICKEL)        -- the open arc (gap at the top)
        Box(t, 0, 0, R + 0.1, 0.78, 0.85, 0.62, DARK)                                  -- the lock housing
        Box(t, 0, 0, R + 0.1, 0.5, 0.88, 0.2, BRIGHT)                                  -- its steel plate
        Box(t, 0.82, 0, R + 0.1, 0.05, 0.22, 0.22, { 20, 22, 26 })                     -- keyhole
        Box(t, 0, 0, -R, 0.7, 0.75, 0.5, DARK)                                         -- the swivel block
        Box(t, 0, 0, -R - 0.55, 0.3, 0.3, 0.35, BRIGHT)                                -- chain eye
        for k = -3, 3 do Box(t, 0, k * 0.22, R - 0.95, 0.07, 0.05, 0.28, DARK) end     -- the ratchet jaw teeth
        return t
    end

    local function BuildLink()      -- a stadium-shaped chain link, long axis local x, flat in x-y
        local t = {}
        local L, W = 0.9, 0.5
        local Z = Vector(0, 0, 1)
        -- built from two half circles and two straight bars
        local semi = function(cx, flip)
            local PP = function(a) return Vector(cx + math.cos(a) * W * flip, math.sin(a) * W, 0) end
            local NN = function(a) return Vector(math.cos(a) * flip, math.sin(a), 0) end
            Sweep(t, PP, NN, Z, -math.pi / 2, math.pi / 2, 7, 0.17, BRIGHT)
        end
        semi(L, 1)
        semi(-L, -1)
        for _, y in ipairs({ -W, W }) do
            Sweep(t, function(u) return Vector(u, y, 0) end, function() return Vector(0, y > 0 and 1 or -1, 0) end, Z, -L, L, 1, 0.17, BRIGHT)
        end
        return t
    end

    local function Compile(tris)
        local m = Mesh()
        mesh.Begin(m, MATERIAL_TRIANGLES, #tris)
        for _, tr in ipairs(tris) do
            for i = 1, 3 do
                mesh.Position(tr[i]) mesh.Normal(tr[4]) mesh.TexCoord(0, 0, 0)
                mesh.Color(tr[5], tr[6], tr[7], 255)
                mesh.AdvanceVertex()
            end
        end
        mesh.End()
        return m
    end

    local function Meshes()
        if not meshes then meshes = { cuff = Compile(BuildCuff()), link = Compile(BuildLink()) } end
        return meshes
    end

    --- one bracelet: axis = the way the wrist goes through it, up = which way its lock faces
    local function DrawCuff(pos, axis, up, roll)
        local m = Matrix()
        m:Translate(pos)
        m:Rotate(axis:AngleEx(up))
        if roll then m:Rotate(Angle(0, 0, roll)) end
        render.SetMaterial(CuffMat)
        cam.PushModelMatrix(m)
        Meshes().cuff:Draw()
        cam.PopModelMatrix()
    end

    local function DrawLink(pos, dir, roll)
        local m = Matrix()
        m:Translate(pos)
        m:Rotate(dir:Angle())
        m:Rotate(Angle(0, 0, roll))
        render.SetMaterial(CuffMat)
        cam.PushModelMatrix(m)
        Meshes().link:Draw()
        cam.PopModelMatrix()
    end

    --- links strung between two points
    local function DrawChain(a, b)
        local d = b - a
        local len = d:Length()
        if len < 0.5 then return end
        local dir = d / len
        local n = math.Clamp(math.floor(len / 1.8 + 0.5), 1, 9)
        local sag = Vector(0, 0, -math.min(2.5, len * 0.12))
        for i = 1, n do
            local t = (i - 0.5) / n
            DrawLink(a + d * t + sag * math.sin(t * math.pi), dir, (i % 2) * 90)
        end
    end

    local InvisMat = CreateMaterial("tbmg_cuffs_invis_v1", "UnlitGeneric", {
        ["$basetexture"] = "color/white",
        ["$alpha"]       = "0",
        ["$translucent"] = "1",
    })

    local function RestoreRender()
        render.OverrideDepthEnable(false, false)
        render.MaterialOverride(nil)
        render.SetBlend(1)
    end

    local function Escorting(ply)
        return IsValid(ply) and IsValid(ply:GetNWEntity("TBMG_Escorting"))
    end

    -- the pistol still animates, it just isn't seen
    function SWEP:PreDrawViewModel()
        if Escorting(LocalPlayer()) then return end
        render.SetBlend(0)
        render.MaterialOverride(InvisMat)
        render.OverrideDepthEnable(true, false)
    end

    hook.Add("PreDrawPlayerHands", "TBMG_Cuffs_Hands", function(_, _, _, wep)
        if IsValid(wep) and wep:GetClass() == "weapon_tbmg_handcuffs" then RestoreRender() end
    end)

    -- one bracelet in the fist, held up, the other hanging under it on its chain
    local function DrawHeldCuffs(pos, ang)
        local fwd, up, side = ang:Forward(), ang:Up(), ang:Right()
        local swing = math.sin(CurTime() * 2.2) * 0.5
        local low = pos - up * 10 + side * swing
        DrawCuff(pos, fwd, up)
        DrawCuff(low, fwd, up, 180)
        DrawChain(pos - up * (R + 1.1), low + up * (R + 1.1))
    end

    function SWEP:PostDrawViewModel()
        RestoreRender()
        if Escorting(LocalPlayer()) then return end     -- they're on the suspect now
        local ang = EyeAngles()
        DrawHeldCuffs(EyePos() + ang:Forward() * 17 + ang:Right() * 5 - ang:Up() * 1.5, ang)
    end

    function SWEP:DrawWorldModel()
        local ply = self:GetOwner()
        if not IsValid(ply) then                      -- lying on the ground
            DrawHeldCuffs(self:GetPos() + Vector(0, 0, 4), Angle(0, self:GetAngles().y, 90))
            return
        end
        if Escorting(ply) then return end
        local bone = ply:LookupBone("ValveBiped.Bip01_R_Hand")
        if not bone then return end
        local pos = ply:GetBonePosition(bone)
        local ang = Angle(0, ply:EyeAngles().y, 0)
        DrawHeldCuffs(pos + Vector(0, 0, 4), ang)
    end

    -- ---- cuffs around the wrists of anyone who is cuffed
    local cuffed, nextLook = {}, 0

    hook.Add("PostDrawOpaqueRenderables", "TBMG_Cuffs_OnWrists", function(depth, sky)
        if sky then return end
        if CurTime() >= nextLook then
            nextLook = CurTime() + 0.25
            cuffed = {}
            for _, ent in ipairs(ents.GetAll()) do
                if IsValid(ent) and ent:GetNWBool("TBMG_Cuffed", false) then cuffed[#cuffed + 1] = ent end
            end
        end
        for _, ent in ipairs(cuffed) do
            if IsValid(ent) and ent ~= LocalPlayer() then
                local wrists = {}
                for _, hand in ipairs({ "R", "L" }) do
                    local h = ent:LookupBone("ValveBiped.Bip01_" .. hand .. "_Hand")
                    local f = ent:LookupBone("ValveBiped.Bip01_" .. hand .. "_Forearm")
                    local hp = h and ent:GetBonePosition(h)
                    local fp = f and ent:GetBonePosition(f)
                    if hp and fp then
                        local along = (hp - fp):GetNormalized()
                        local side = along:Cross(Vector(0, 0, 1)):GetNormalized()
                        local up = side:Cross(along)
                        local at = hp - along * 0.6
                        DrawCuff(at, along, up)
                        wrists[#wrists + 1] = at
                    end
                end
                if #wrists == 2 then
                    DrawChain(wrists[1], wrists[2])
                end
            end
        end
    end)

    local function Prompt(text, color)
        local x, y = ScrW() * 0.5, ScrH() * 0.62
        surface.SetFont("DermaLarge")
        local w, h = surface.GetTextSize(text)
        draw.RoundedBox(8, x - w * 0.5 - 16, y - h * 0.5 - 8, w + 32, h + 16, Color(12, 16, 24, 215))
        draw.SimpleText(text, "DermaLarge", x, y, color, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end

    function SWEP:DrawHUD()
        local ply = LocalPlayer()
        local white = Color(240, 248, 255)
        if IsValid(ply:GetNWEntity("TBMG_Escorting")) then
            Prompt("Left click: Jail   •   Right click: Teleport   •   R: Uncuff   •   E: Let go", white)
            return
        end
        local ent = TBMG_CUFFS.LookTarget(ply)
        if not IsValid(ent) then return end
        if ent:GetNWBool("TBMG_Cuffed", false) then
            Prompt("Press E to grab   •   R: Uncuff", white)
        elseif TBMG_CUFFS.IsBehind(ply, ent) then
            Prompt("Press E to handcuff", Color(110, 240, 150))
        else
            Prompt("Get behind them to handcuff", Color(255, 190, 90))
        end
    end
end
