include("shared.lua")

local WhiteMat   = Material("models/debug/debugwhite")
local EyeHaloMat = Material("sprites/light_glow02_add")
local EyeGlowMat = CreateMaterial("tbmg_hostile_furry_eye_unlit", "UnlitGeneric", {
    ["$basetexture"] = "color/white",
    ["$model"]       = 1,
})

function ENT:Initialize()
    self:SetRenderBounds(Vector(-62, -62, -10), Vector(62, 62, 114))
    self.SphereMdl = nil
    self.WalkPhase = 0
    self.EyeWorldPos = {}
end

function ENT:OnRemove()
    if IsValid(self.SphereMdl) then self.SphereMdl:Remove() end
end

function ENT:DrawPart(basePos, baseAng, localPos, localAng, scaleVec, col)
    if not IsValid(self.SphereMdl) then return Vector(0, 0, 0) end
    local wPos, wAng = LocalToWorld(localPos, localAng, basePos, baseAng)
    self.SphereMdl:SetPos(wPos)
    self.SphereMdl:SetAngles(wAng)
    local m = Matrix()
    m:Scale(scaleVec)
    self.SphereMdl:EnableMatrix("RenderMultiply", m)
    render.SetColorModulation(col[1], col[2], col[3])
    self.SphereMdl:DrawModel()
    return wPos
end

function ENT:Draw()
    if not IsValid(self.SphereMdl) then
        self.SphereMdl = ClientsideModel("models/hunter/misc/sphere025x025.mdl", RENDERGROUP_OPAQUE)
        if IsValid(self.SphereMdl) then
            self.SphereMdl:SetNoDraw(true)
            self.SphereMdl:SetMaterial("models/debug/debugwhite")
        end
    end
    if not IsValid(self.SphereMdl) then return end

    local now      = CurTime()
    local spd      = self:GetMoveSpeed()
    local chasing  = self:GetIsChasing()
    local grabbing = IsValid(self:GetGrabbedPlayer())
    local jaw      = math.Clamp(self:GetJawOpen(), 0, 1)
    local full     = math.Clamp(self:GetBellyFullness(), 0, 1.25)
    local shakeOsc = grabbing and math.sin(now * 22) or 0

    self.WalkPhase = (self.WalkPhase or 0) + FrameTime() * (spd > 5 and (spd * 0.088) or 1.8)
    local walkSwing = (spd > 5) and math.sin(self.WalkPhase) or 0
    local walkBob   = (spd > 5) and math.abs(math.cos(self.WalkPhase)) * 3.0 or (math.sin(now * 2.8) * 0.8)

    local furMain  = {0.14, 0.12, 0.16} -- Midnight black-charcoal fur
    local furTrim  = {0.72, 0.10, 0.14} -- Deep blood-crimson belly & markings
    local earIn    = {0.88, 0.18, 0.22}
    local pawCol   = {0.09, 0.08, 0.10}
    local fangCol  = {0.98, 0.96, 0.90}
    local mouthCol = {0.42, 0.04, 0.06}

    local flinch = (now < (self:GetPunchFlinchEnd() or 0)) and Vector(math.Rand(-2, 2), math.Rand(-2, 2), math.Rand(-1, 1)) or Vector(0, 0, 0)
    local basePos = self:GetPos() + flinch
    local baseAng = self:GetAngles() + Angle(chasing and 12 or 0, 0, 0)
    local ang0    = Angle(0, 0, 0)

    render.MaterialOverride(WhiteMat)

    -- 1. Stalking Predatory Legs & Clawed Paws
    local lLegX, rLegX = walkSwing * 9.0, -walkSwing * 9.0
    local lLegZ, rLegZ = math.max(0, walkSwing) * 5.0, math.max(0, -walkSwing) * 5.0
    self:DrawPart(basePos, baseAng, Vector(lLegX * 0.5,  6.8, 17 + lLegZ * 0.5), Angle(walkSwing * 24, 0, 0),  Vector(1.00, 0.92, 1.85), furMain)
    self:DrawPart(basePos, baseAng, Vector(rLegX * 0.5, -6.8, 17 + rLegZ * 0.5), Angle(-walkSwing * 24, 0, 0), Vector(1.00, 0.92, 1.85), furMain)
    self:DrawPart(basePos, baseAng, Vector(lLegX + 3.5,  7.0, 4.8 + lLegZ), ang0, Vector(1.55, 1.00, 0.76), pawCol)
    self:DrawPart(basePos, baseAng, Vector(rLegX + 3.5, -7.0, 4.8 + rLegZ), ang0, Vector(1.55, 1.00, 0.76), pawCol)

    -- 2. Bulky Torso + Swelling Predatory Belly (grows noticeably rounder as it swallows prey!)
    local torsoZ = 37 + walkBob
    local bellySwell = 1.0 + full * 0.55
    self:DrawPart(basePos, baseAng, Vector(0, 0, torsoZ), ang0, Vector(1.68 * bellySwell, 1.92 * bellySwell, 2.38), furMain)
    self:DrawPart(basePos, baseAng, Vector(5.8 + full * 5.0, 0, torsoZ - 2.0), ang0, Vector(1.22 * bellySwell, 1.38 * bellySwell, 1.85), furTrim)

    -- 3. Reaching / Grabbing & Shaking Arms
    local reach = chasing or grabbing
    local lArmPitch = grabbing and (-82 + shakeOsc * 22) or (chasing and (-72 + math.sin(now * 14) * 14) or (-walkSwing * 28))
    local rArmPitch = grabbing and (-82 - shakeOsc * 22) or (chasing and (-72 - math.sin(now * 14) * 14) or ( walkSwing * 28))
    local armSwayY  = grabbing and (shakeOsc * 7.5) or 0
    local lArmPos   = reach and Vector(11.0,  13.5 + armSwayY, torsoZ + 6.5) or Vector(-walkSwing * 5.0,  13.2, torsoZ + 2.5)
    local rArmPos   = reach and Vector(11.0, -13.5 + armSwayY, torsoZ + 6.5) or Vector( walkSwing * 5.0, -13.2, torsoZ + 2.5)
    self:DrawPart(basePos, baseAng, lArmPos, Angle(lArmPitch, 0,  10), Vector(0.82, 0.78, 1.85), furMain)
    self:DrawPart(basePos, baseAng, rArmPos, Angle(rArmPitch, 0, -10), Vector(0.82, 0.78, 1.85), furMain)
    local lPawPos = reach and (lArmPos + Vector(11.5, -1.5, 2.5)) or (lArmPos + Vector(0, 1.5, -9.5))
    local rPawPos = reach and (rArmPos + Vector(11.5,  1.5, 2.5)) or (rArmPos + Vector(0, -1.5, -9.5))
    self:DrawPart(basePos, baseAng, lPawPos, ang0, Vector(0.96, 0.96, 0.96), furTrim)
    self:DrawPart(basePos, baseAng, rPawPos, ang0, Vector(0.96, 0.96, 0.96), furTrim)

    -- 4. Oversized Menacing Head with Hinged Gaping Toothy Jaw!
    local headZ   = torsoZ + 24.0
    local headPos = Vector(2.2, 0, headZ)
    local headAng = Angle(chasing and -8 or 0, 0, math.sin(now * 3.5) * 4)

    self:DrawPart(basePos, baseAng, headPos, headAng, Vector(1.98, 2.08, 1.92), furMain)
    self:DrawPart(basePos, baseAng, headPos + Vector(2.6,  9.2, -2.5), headAng, Vector(1.02, 0.88, 0.85), furTrim)
    self:DrawPart(basePos, baseAng, headPos + Vector(2.6, -9.2, -2.5), headAng, Vector(1.02, 0.88, 0.85), furTrim)

    -- Upper snout + gaping crimson throat + hinged lower jaw + sharp fangs!
    local upperSnout = headPos + Vector(12.2, 0, 0.6 + jaw * 3.2)
    local lowerJaw   = headPos + Vector(11.4, 0, -4.4 - jaw * 7.2)
    self:DrawPart(basePos, baseAng, upperSnout, Angle(-jaw * 18, 0, 0), Vector(1.30, 1.15, 0.72), furMain)
    self:DrawPart(basePos, baseAng, upperSnout + Vector(6.8, 0, 1.4), ang0, Vector(0.48, 0.58, 0.38), pawCol)
    self:DrawPart(basePos, baseAng, lowerJaw, Angle(jaw * 36, 0, 0), Vector(1.24, 1.05, 0.56), furTrim)

    -- Deep dark gaping mouth cavity when jaws stretch open
    if jaw > 0.15 then
        self:DrawPart(basePos, baseAng, headPos + Vector(10.5, 0, -2.2 - jaw * 2.0), ang0, Vector(0.95, 0.96, 0.70 + jaw * 0.95), mouthCol)
    end
    -- Sharp White Fangs lining upper & lower jaws!
    for _, fy in ipairs({ -4.2, -1.6, 1.6, 4.2 }) do
        self:DrawPart(basePos, baseAng, upperSnout + Vector(5.2, fy, -3.2), ang0, Vector(0.18, 0.16, 0.44), fangCol)
        self:DrawPart(basePos, baseAng, lowerJaw   + Vector(4.8, fy,  2.8), ang0, Vector(0.18, 0.16, 0.42), fangCol)
    end

    -- 5. Tall Jagged Ears
    for _, side in ipairs({ 1, -1 }) do
        local earPos = headPos + Vector(-0.5, side * 8.8, 14.8)
        self:DrawPart(basePos, baseAng, earPos, Angle(-8, 0, side * -20), Vector(0.62, 0.88, 1.92), furMain)
        self:DrawPart(basePos, baseAng, earPos + Vector(2.4, -side * 0.4, -0.5), Angle(-8, 0, side * -20), Vector(0.34, 0.54, 1.35), earIn)
    end

    -- 6. Thrashing Predatory Tail
    local wagYaw = math.sin(now * (chasing and 15.0 or 6.0)) * 22.0
    local tBasePos = Vector(-10.5, 0, torsoZ - 8.5)
    for seg = 1, 4 do
        local rad = (seg == 4) and 1.05 or (0.72 + seg * 0.15)
        local segOff = Vector(-seg * 6.2, math.sin(math.rad(wagYaw)) * (seg * 4.5), seg * 2.8)
        self:DrawPart(basePos, baseAng, tBasePos + segOff, Angle(22 - seg * 7, wagYaw * seg * 0.4, 0), Vector(rad * 1.28, rad, rad), (seg == 4) and furTrim or furMain)
    end

    -- 7. Glowing Unlit Yellow Predatory Eyes (ZERO dynamic light cast!)
    render.MaterialOverride(EyeGlowMat)
    self.EyeWorldPos = {}
    for idxE, side in ipairs({ 1, -1 }) do
        local ey = side * 6.0
        local ePos = self:DrawPart(basePos, baseAng, headPos + Vector(10.8, ey, 4.4), headAng, Vector(0.34, 0.54, 0.48), {1.0, 0.90, 0.12})
        self.EyeWorldPos[idxE] = ePos
    end

    render.SetColorModulation(1, 1, 1)
    render.MaterialOverride(nil)
end

function ENT:DrawTranslucent()
    if not self.EyeWorldPos then return end
    render.SetMaterial(EyeHaloMat)
    for _, ePos in ipairs(self.EyeWorldPos) do
        render.DrawSprite(ePos, 18, 18, Color(255, 225, 45, 165))
    end
end

-- Client HUD struggle bar when grabbed & shaken by a Hostile Furry (Global Eating OFF)
hook.Add("HUDPaint", "TBMG_HostileFurryGrabHUD", function()
    if BARNACLE_GIANT and BARNACLE_GIANT.ShowEscapeHints and not BARNACLE_GIANT.ShowEscapeHints() then return end
    local lp = LocalPlayer()
    if not IsValid(lp) or not lp:Alive() or not lp:GetNWBool("TBMG_FurryGrabbed", false) then return end
    local grabber = lp:GetNWEntity("TBMG_FurryGrabber", NULL)
    local prog = IsValid(grabber) and grabber:GetGrabStruggle() or 0
    local need = IsValid(grabber) and math.max(1, grabber:GetGrabNeeded()) or 8
    local frac = math.Clamp(prog / need, 0, 1)

    local sw, sh = ScrW(), ScrH()
    local pulse  = 0.5 + 0.5 * math.sin(CurTime() * 14)

    -- Crimson danger border pulse
    surface.SetDrawColor(195, 20, 28, math.floor(42 + pulse * 48))
    surface.DrawRect(0, 0, sw, 18)
    surface.DrawRect(0, sh - 18, sw, 18)
    surface.DrawRect(0, 18, 18, sh - 36)
    surface.DrawRect(sw - 18, 18, 18, sh - 36)

    -- Struggle prompt + escape progress bar
    local bw, bh = 420, 22
    local bx, by = math.floor((sw - bw) * 0.5), math.floor(sh * 0.78)
    draw.RoundedBox(8, bx - 16, by - 40, bw + 32, bh + 54, Color(16, 12, 16, 215))
    draw.SimpleText("GRABBED! MASH [CLICK] / [E] / [SPACE] TO BREAK FREE!", "DermaDefaultBold", sw * 0.5, by - 22, Color(255, 110 + math.floor(pulse * 110), 110), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

    draw.RoundedBox(5, bx, by, bw, bh, Color(42, 22, 26, 235))
    if frac > 0 then
        draw.RoundedBox(5, bx + 2, by + 2, math.floor((bw - 4) * frac), bh - 4, Color(235, 72 + math.floor(frac * 140), 58, 245))
    end
    draw.SimpleText(string.format("ESCAPE PROGRESS: %d / %d", prog, need), "DermaDefaultBold", sw * 0.5, by + bh * 0.5, Color(255, 255, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end)
