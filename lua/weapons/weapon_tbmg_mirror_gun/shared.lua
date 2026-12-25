--[[===========================================================================
    Tactical Mirror Gun / Optiwand (Under-Door & Corner Inspection Camera)
    ---------------------------------------------------------------------------
    Part of "TbMg's Country Collection" (Q -> Weapons -> TbMg's Country Collection).
      • Custom 3D sculpted SWAT Optiwand with pistol grip, wrist LCD monitor,
        slim carbon-fiber wand rod, and angled mirror-camera lens head.
      • Hold [LMB] or press [RMB] (toggle) while facing any closed door to
        slide the Mirror Gun UNDERNEATH the door and view a LIVE camera feed
        of the room on the other side!
      • Move [A]/[D] or look left/right while peeking to pan the under-door
        camera ±68° and check corners!
      • Automatically scans and highlights contacts inside the room
        (Suspects / Armed NPCs, Civilians, Officers).
      • Away from a door, peeks around hallway corners ([R] flips left/right)!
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

if CLIENT then
    SWEP.WepSelectIcon = surface.GetTextureID("entities/weapon_tbmg_mirror_gun")
end

local DOOR_CLASSES = {
    prop_door_rotating = true,
    func_door_rotating = true,
    func_door          = true,
}

function SWEP:SetupDataTables()
    self:NetworkVar("Bool", 0, "Peeking")
    self:NetworkVar("Int", 0, "CornerSide")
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

function SWEP:PrimaryAttack()
    -- Hold LMB handled in Think / Client HUD so holding feels seamless
end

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
-- CLIENT: 3D OPTIWAND MODEL + LIVE UNDER-DOOR CAMERA FEED & CONTACT SCANNER
-- ============================================================================
if CLIENT then
    local Parts = nil
    local InMirrorRender = false
    local PanYaw = 0
    local PeekLerp = 0
    local LastSoundPeek = false

    local function EnsureParts()
        if Parts then return Parts end
        local function mk(mdl)
            local e = ClientsideModel(mdl, RENDERGROUP_OPAQUE)
            if IsValid(e) then
                e:SetNoDraw(true)
                e:SetMaterial("models/debug/debugwhite")
            end
            return e
        end
        Parts = {
            box  = mk("models/hunter/blocks/cube025x025x025.mdl"),
            tube = mk("models/hunter/tubes/tube1x1x1.mdl"),
        }
        return Parts
    end

    local function DrawPiece(ent, basePos, baseAng, lPos, lAng, scale, r, g, b)
        if not IsValid(ent) then return end
        local p, a = LocalToWorld(lPos, lAng, basePos, baseAng)
        local m = Matrix()
        m:Scale(scale)
        ent:EnableMatrix("RenderMultiply", m)
        ent:SetPos(p)
        ent:SetAngles(a)
        ent:SetupBones()
        render.SetColorModulation(r, g, b)
        ent:DrawModel()
    end

    local function DrawOptiwandModel(basePos, baseAng, isPeeking, s)
        local p = EnsureParts()
        if not p then return end

        -- Tactical rubber pistol grip
        DrawPiece(p.box, basePos, baseAng, Vector(0, 0, -2.0 * s), Angle(18, 0, 0), Vector(0.18 * s, 0.16 * s, 0.44 * s), 0.10, 0.11, 0.13)
        -- Main handheld receiver housing
        DrawPiece(p.box, basePos, baseAng, Vector(1.6 * s, 0, 0.5 * s), Angle(0, 0, 0), Vector(0.42 * s, 0.20 * s, 0.22 * s), 0.15, 0.16, 0.19)
        -- Wrist/top LCD tactical monitor housing & glowing green screen!
        DrawPiece(p.box, basePos, baseAng, Vector(0.5 * s, 0, 2.5 * s), Angle(-22, 0, 0), Vector(0.10 * s, 0.46 * s, 0.34 * s), 0.08, 0.09, 0.11)
        local sr, sg, sb = isPeeking and 0.18 or 0.06, isPeeking and 0.92 or 0.38, isPeeking and 0.48 or 0.22
        DrawPiece(p.box, basePos, baseAng, Vector(0.1 * s, 0, 2.5 * s), Angle(-22, 0, 0), Vector(0.06 * s, 0.40 * s, 0.28 * s), sr, sg, sb)
        -- Long slim black carbon-fiber fiber-optic wand rod
        DrawPiece(p.tube, basePos, baseAng, Vector(14.0 * s, 0, 0.6 * s), Angle(90, 0, 0), Vector(0.014 * s, 0.014 * s, 0.48 * s), 0.11, 0.12, 0.14)
        -- Angled mirror / camera tip housing
        DrawPiece(p.box, basePos, baseAng, Vector(25.0 * s, 0, 0.6 * s), Angle(0, 0, 0), Vector(0.16 * s, 0.18 * s, 0.12 * s), 0.22, 0.24, 0.28)
        -- Mirror silver reflective face + green micro camera LED
        DrawPiece(p.box, basePos, baseAng, Vector(25.4 * s, 0, 1.15 * s), Angle(-32, 0, 0), Vector(0.12 * s, 0.16 * s, 0.04 * s), 0.78, 0.88, 0.94)
        DrawPiece(p.box, basePos, baseAng, Vector(25.8 * s, 0, 0.5 * s), Angle(0, 0, 0), Vector(0.05 * s, 0.05 * s, 0.05 * s), 0.15, 1.0, 0.45)

        render.SetColorModulation(1, 1, 1)
    end

    local function IsActivelyPeeking(wep, owner)
        if not IsValid(owner) then return false end
        local toggled = (wep.GetPeeking and wep:GetPeeking()) or false
        return toggled or owner:KeyDown(IN_ATTACK)
    end

    -- Compute live mirror camera origin, angles, and mode ("door" vs "corner")
    local function ComputeMirrorCamera(wep, owner)
        local eye = owner:EyePos()
        local aim = owner:GetAimVector()

        -- Check for a door directly ahead within 130u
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

            -- Floor under the door
            local flTr = util.TraceLine({
                start  = c + inward * 24,
                endpos = c + inward * 24 - Vector(0, 0, 140),
                filter = { owner, door },
                mask   = MASK_SOLID_BRUSHONLY,
            })
            local floorZ = flTr.Hit and flTr.HitPos.z or (owner:GetPos().z)
            local camPos = Vector(c.x, c.y, floorZ + 14) + inward * 20

            local baseAng = inward:Angle()
            local camAng = Angle(-13, math.NormalizeAngle(baseAng.y + PanYaw), 0)
            return camPos, camAng, "UNDER-DOOR FEED", door
        end

        -- Corner peek mode (extends mirror 42u forward + 30u to chosen side)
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

    function SWEP:PreDrawViewModel(vm)
        if IsValid(vm) then vm:SetMaterial("engine/occlusionproxy") end
    end

    function SWEP:PostDrawViewModel(vm)
        if IsValid(vm) then vm:SetMaterial("") end
        if not IsValid(vm) then return end

        local owner = self:GetOwner()
        if not IsValid(owner) then return end

        local peeking = IsActivelyPeeking(self, owner)
        PeekLerp = Lerp(FrameTime() * 10, PeekLerp, peeking and 1 or 0)

        local bone = vm:LookupBone("ValveBiped.Bip01_R_Hand")
        if not bone then return end
        local bm = vm:GetBoneMatrix(bone)
        if not bm then return end

        local pos, ang = bm:GetTranslation(), bm:GetAngles()
        ang:RotateAroundAxis(ang:Right(), -10 + PeekLerp * 36)
        ang:RotateAroundAxis(ang:Up(), -6)
        ang:RotateAroundAxis(ang:Forward(), 180)

        local off = ang:Forward() * (3.5 + PeekLerp * 3.5) + ang:Up() * (1.2 - PeekLerp * 4.5) + ang:Right() * -1.4
        DrawOptiwandModel(pos + off, ang, peeking, 0.85)
    end

    function SWEP:DrawWorldModel()
        local owner = self:GetOwner()
        if not IsValid(owner) then
            DrawOptiwandModel(self:GetPos(), self:GetAngles(), false, 0.9)
            return
        end
        local bone = owner:LookupBone("ValveBiped.Bip01_R_Hand")
        if not bone then return end
        local bm = owner:GetBoneMatrix(bone)
        if not bm then return end
        local pos, ang = bm:GetTranslation(), bm:GetAngles()
        ang:RotateAroundAxis(ang:Right(), 24)
        ang:RotateAroundAxis(ang:Forward(), 180)
        DrawOptiwandModel(pos + ang:Forward() * 3.5 + ang:Up() * -0.5, ang, IsActivelyPeeking(self, owner), 0.92)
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
            -- Subtle prompt when looking at a door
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

        -- Smooth camera pan using [A]/[D] keys!
        local ft = FrameTime()
        if owner:KeyDown(IN_MOVELEFT) then
            PanYaw = math.Clamp(PanYaw + ft * 85, -68, 68)
        elseif owner:KeyDown(IN_MOVERIGHT) then
            PanYaw = math.Clamp(PanYaw - ft * 85, -68, 68)
        end

        local camPos, camAng, feedLabel, door = ComputeMirrorCamera(self, owner)

        -- Tactical Optiwand Monitor Viewport (crisp large PiP in center-bottom!)
        local monW = math.floor(math.Clamp(sw * 0.48, 460, 780))
        local monH = math.floor(monW * 0.58)
        local monX = math.floor((sw - monW) * 0.5)
        local monY = math.floor(sh - monH - 54)

        -- Monitor outer rugged casing
        draw.RoundedBox(10, monX - 10, monY - 34, monW + 20, monH + 64, Color(16, 20, 24, 242))
        surface.SetDrawColor(55, 225, 130, 200)
        surface.DrawOutlinedRect(monX - 10, monY - 34, monW + 20, monH + 64, 2)

        -- Live 3D camera render from underneath the door!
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

        -- Subtle tactical green CRT overlay & scanlines
        surface.SetDrawColor(18, 85, 42, 32)
        surface.DrawRect(monX, monY, monW, monH)
        surface.SetDrawColor(0, 0, 0, 26)
        for sy = monY, monY + monH, 4 do
            surface.DrawRect(monX, sy, monW, 1)
        end

        -- Center crosshair reticle inside Optiwand display
        local cx, cy = monX + monW * 0.5, monY + monH * 0.5
        surface.SetDrawColor(110, 255, 165, 190)
        surface.DrawLine(cx - 14, cy, cx - 5, cy)
        surface.DrawLine(cx + 5, cy, cx + 14, cy)
        surface.DrawLine(cx, cy - 14, cx, cy - 5)
        surface.DrawLine(cx, cy + 5, cx, cy + 14)

        -- Scan & display live room contacts!
        local suspects, civilians, officers, markers = ScanContacts(camPos, camAng, owner, door)

        -- Top bar inside monitor bezel
        draw.SimpleText("OPTIWAND MK-IV  •  " .. feedLabel, "DermaDefaultBold", monX + 4, monY - 22, Color(110, 255, 165), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        draw.SimpleText(string.format("PAN: %+d°", math.floor(-PanYaw)), "DermaDefaultBold", monX + monW - 4, monY - 22, Color(180, 240, 200), TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)

        -- Bottom contact readout bar
        local summary
        local sumCol
        if suspects > 0 or civilians > 0 or officers > 0 then
            summary = string.format("CONTACTS: %d SUSPECT/HOSTILE  |  %d CIVILIAN  |  %d OFFICER", suspects, civilians, officers)
            sumCol = (suspects > 0) and Color(255, 105, 85) or Color(125, 245, 160)
        else
            summary = "NO CONTACTS IN VIEW  •  [A]/[D] PAN CAMERA  |  [RMB] CLOSE"
            sumCol = Color(155, 220, 185)
        end
        draw.SimpleText(summary, "DermaDefaultBold", monX + monW * 0.5, monY + monH + 8, sumCol, TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)

        -- Quick contact tag strip at top-left of camera feed
        local tagY = monY + 8
        for i = 1, math.min(#markers, 4) do
            local m = markers[i]
            draw.RoundedBox(4, monX + 8, tagY, 138, 18, Color(10, 16, 14, 185))
            draw.SimpleText(string.format("◆ %s (%dm)", m.kind, m.dist), "DermaDefaultBold", monX + 14, tagY + 2, m.col, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
            tagY = tagY + 22
        end
    end
end
