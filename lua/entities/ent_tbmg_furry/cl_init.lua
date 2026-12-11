include("shared.lua")

local WhiteMat   = Material("models/debug/debugwhite")
local SparkleMat = Material("sprites/light_glow02_add")

local FUR_THEMES = {
    { main = {0.22, 0.58, 0.94}, belly = {0.95, 0.96, 0.98}, ear = {0.96, 0.56, 0.68}, eye = {0.15, 0.85, 0.95}, paw = {0.92, 0.94, 0.98} },
    { main = {0.92, 0.44, 0.14}, belly = {0.97, 0.94, 0.88}, ear = {0.94, 0.58, 0.62}, eye = {0.96, 0.72, 0.14}, paw = {0.20, 0.16, 0.15} },
    { main = {0.62, 0.34, 0.90}, belly = {0.98, 0.78, 0.88}, ear = {0.98, 0.52, 0.74}, eye = {0.94, 0.28, 0.72}, paw = {0.98, 0.82, 0.90} },
    { main = {0.22, 0.84, 0.66}, belly = {0.18, 0.20, 0.24}, ear = {0.95, 0.50, 0.65}, eye = {0.18, 0.96, 0.45}, paw = {0.16, 0.18, 0.22} },
    { main = {0.94, 0.74, 0.26}, belly = {0.98, 0.94, 0.80}, ear = {0.94, 0.62, 0.64}, eye = {0.42, 0.24, 0.12}, paw = {0.98, 0.92, 0.76} },
}

function ENT:Initialize()
    self:SetRenderBounds(Vector(-56, -56, -10), Vector(56, 56, 108))
    self.SphereMdl = nil
    self.WalkPhase = 0
    self.Sparkles  = {}
    self.NextSpark = 0
end

function ENT:OnRemove()
    if IsValid(self.SphereMdl) then self.SphereMdl:Remove() end
end

function ENT:DrawPart(basePos, baseAng, localPos, localAng, scaleVec, col)
    if not IsValid(self.SphereMdl) then return end
    local wPos, wAng = LocalToWorld(localPos, localAng, basePos, baseAng)
    self.SphereMdl:SetPos(wPos)
    self.SphereMdl:SetAngles(wAng)
    local m = Matrix()
    m:Scale(scaleVec)
    self.SphereMdl:EnableMatrix("RenderMultiply", m)
    render.SetColorModulation(col[1], col[2], col[3])
    self.SphereMdl:DrawModel()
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

    local now     = CurTime()
    local spd     = self:GetMoveSpeed()
    local happy   = now < self:GetHappyUntil()
    local panic   = now < self:GetPanicUntil()
    local sitting = self:GetIsSitting()
    local zoomies = self:GetIsZoomies()
    local hopAge  = now - self:GetHopStart()
    local hopZ    = (hopAge >= 0 and hopAge < 0.45) and (math.sin((hopAge / 0.45) * math.pi) * 22) or 0
    local spinAge = now - self:GetSpinStart()
    local spinYaw = (spinAge >= 0 and spinAge < 0.55) and ((spinAge / 0.55) * 360) or 0

    self.WalkPhase = (self.WalkPhase or 0) + FrameTime() * (spd > 5 and (spd * 0.088) or 1.5)
    local walkSwing = (spd > 5) and math.sin(self.WalkPhase) or 0
    local walkBob   = (spd > 5) and math.abs(math.cos(self.WalkPhase)) * 2.6 or (math.sin(now * 2.4) * 0.6)
    local sitDrop   = sitting and -11.0 or 0

    local themeIdx  = math.Clamp(self:GetFurTheme(), 1, #FUR_THEMES)
    local th        = FUR_THEMES[themeIdx]
    local blackCol  = {0.07, 0.07, 0.09}
    local whiteCol  = {0.98, 0.98, 1.00}
    local collarCol = self:GetIsFollowing() and {0.22, 0.85, 0.36} or {0.88, 0.22, 0.28}
    local bellCol   = {0.98, 0.84, 0.18}

    local basePos = self:GetPos() + Vector(0, 0, hopZ)
    local baseAng = self:GetAngles() + Angle(zoomies and 10 or 0, spinYaw, 0)
    local ang0    = Angle(0, 0, 0)

    render.MaterialOverride(WhiteMat)

    -- 1. Legs & Oversized Paws (tucked forward when sitting!)
    local lLegX = sitting and 8.0 or (walkSwing * 8.0)
    local rLegX = sitting and 8.0 or (-walkSwing * 8.0)
    local lLegZ = sitting and 0 or (math.max(0,  walkSwing) * 4.5)
    local rLegZ = sitting and 0 or (math.max(0, -walkSwing) * 4.5)

    self:DrawPart(basePos, baseAng, Vector(lLegX * 0.5,  6.2, (sitting and 9 or 16) + lLegZ * 0.5), Angle(sitting and -72 or (walkSwing * 22), 0, 0),  Vector(0.92, 0.85, 1.75), th.main)
    self:DrawPart(basePos, baseAng, Vector(rLegX * 0.5, -6.2, (sitting and 9 or 16) + rLegZ * 0.5), Angle(sitting and -72 or (-walkSwing * 22), 0, 0), Vector(0.92, 0.85, 1.75), th.main)
    self:DrawPart(basePos, baseAng, Vector(lLegX + (sitting and 6.0 or 3.2),  6.4, 4.5 + lLegZ), ang0, Vector(1.45, 0.95, 0.72), th.paw)
    self:DrawPart(basePos, baseAng, Vector(rLegX + (sitting and 6.0 or 3.2), -6.4, 4.5 + rLegZ), ang0, Vector(1.45, 0.95, 0.72), th.paw)

    -- 2. Plush Torso, Belly Patch, Collar + Gold Collar Bell!
    local torsoZ = 35 + walkBob + sitDrop
    self:DrawPart(basePos, baseAng, Vector(0, 0, torsoZ), ang0, Vector(1.55, 1.80, 2.25), th.main)
    self:DrawPart(basePos, baseAng, Vector(5.2, 0, torsoZ - 1.5), ang0, Vector(1.12, 1.25, 1.72), th.belly)
    self:DrawPart(basePos, baseAng, Vector(0.5, 0, torsoZ + 13.5), ang0, Vector(1.15, 1.25, 0.42), collarCol)
    self:DrawPart(basePos, baseAng, Vector(7.4, 0, torsoZ + 11.8), ang0, Vector(0.36, 0.36, 0.36), bellCol)

    -- 3. Swinging Plush Arms (waves enthusiastically on praise/zoomies!)
    local lArmPitch = -walkSwing * 28
    local rArmPitch =  walkSwing * 28
    local lArmPos   = Vector(-walkSwing * 5.0,  12.2, torsoZ + 2.5)
    local rArmPos   = Vector( walkSwing * 5.0, -12.2, torsoZ + 2.5)
    if happy or zoomies then
        local wave = math.sin(now * 16.0) * 20
        rArmPos   = Vector(4.0, -14.5, torsoZ + 12.0)
        rArmPitch = -135 + wave
        if zoomies then
            lArmPos   = Vector(4.0, 14.5, torsoZ + 12.0)
            lArmPitch = -135 - wave
        end
    elseif panic then
        lArmPos   = Vector(2.0,  14.5, torsoZ + 11.0)
        rArmPos   = Vector(2.0, -14.5, torsoZ + 11.0)
        lArmPitch = -140 + math.sin(now * 18) * 20
        rArmPitch = -140 - math.sin(now * 18) * 20
    end
    self:DrawPart(basePos, baseAng, lArmPos, Angle(lArmPitch, 0,  12), Vector(0.75, 0.72, 1.72), th.main)
    self:DrawPart(basePos, baseAng, rArmPos, Angle(rArmPitch, 0, -12), Vector(0.75, 0.72, 1.72), th.main)
    local lPawPos = (zoomies or panic) and (lArmPos + Vector(0, 1.5, 9.5)) or (lArmPos + Vector(0, 1.5, -9.5))
    local rPawPos = (happy or zoomies or panic) and (rArmPos + Vector(0, -1.5, 9.5)) or (rArmPos + Vector(0, -1.5, -9.5))
    self:DrawPart(basePos, baseAng, lPawPos, ang0, Vector(0.88, 0.88, 0.88), th.paw)
    self:DrawPart(basePos, baseAng, rPawPos, ang0, Vector(0.88, 0.88, 0.88), th.paw)

    -- 4. Oversized Expressive Fursuit Head
    local headZ    = torsoZ + 22.5
    local headTilt = (happy or zoomies) and (math.sin(now * 9.0) * 12) or (math.sin(now * 1.9) * 3)
    local headPos  = Vector(1.2, 0, headZ)
    local headAng  = Angle(0, 0, headTilt)

    self:DrawPart(basePos, baseAng, headPos, headAng, Vector(1.85, 1.95, 1.80), th.main)
    self:DrawPart(basePos, baseAng, headPos + Vector(2.5,  8.5, -3.0), headAng, Vector(0.95, 0.85, 0.82), th.belly)
    self:DrawPart(basePos, baseAng, headPos + Vector(2.5, -8.5, -3.0), headAng, Vector(0.95, 0.85, 0.82), th.belly)
    self:DrawPart(basePos, baseAng, headPos + Vector(11.2, 0, -2.2), headAng, Vector(1.18, 1.02, 0.82), th.belly)
    self:DrawPart(basePos, baseAng, headPos + Vector(17.2, 0, -0.4), headAng, Vector(0.46, 0.56, 0.36), blackCol)

    for _, side in ipairs({ 1, -1 }) do
        local ey = side * 5.6
        self:DrawPart(basePos, baseAng, headPos + Vector(9.2,  ey, 3.6), headAng, Vector(0.36, 0.54, 0.62), whiteCol)
        self:DrawPart(basePos, baseAng, headPos + Vector(10.5, ey, 3.5), headAng, Vector(0.24, 0.38, 0.44), th.eye)
        self:DrawPart(basePos, baseAng, headPos + Vector(11.2, ey, 3.4), headAng, Vector(0.16, 0.22, 0.26), blackCol)
        self:DrawPart(basePos, baseAng, headPos + Vector(11.5, ey + side * 0.8, 4.6), headAng, Vector(0.10, 0.12, 0.12), whiteCol)
    end

    -- 5. Tall Pointed Fursuit Ears
    local earTwitch = (math.sin(now * 2.3) > 0.92) and (math.sin(now * 28.0) * 14) or 0
    for _, side in ipairs({ 1, -1 }) do
        local rollAng = side * -18 + (side == 1 and earTwitch or 0)
        local earPos  = headPos + Vector(-0.5, side * 8.2, 13.5)
        self:DrawPart(basePos, baseAng, earPos, Angle(-6, 0, rollAng), Vector(0.58, 0.85, 1.75), th.main)
        self:DrawPart(basePos, baseAng, earPos + Vector(2.4, -side * 0.4, -0.5), Angle(-6, 0, rollAng), Vector(0.32, 0.52, 1.25), th.ear)
    end

    -- 6. Multi-Segment Fluffy Wagging Tail
    local wagFreq = (happy or zoomies) and 18.0 or (panic and 20.0 or 5.5)
    local wagAmp  = (happy or zoomies) and 28.0 or 14.0
    local wagYaw  = math.sin(now * wagFreq) * wagAmp

    local tBasePos = Vector(-9.5, 0, torsoZ - 8.5)
    for seg = 1, 4 do
        local tAng = Angle(25 - seg * 7, wagYaw * (seg * 0.42), 0)
        local rad  = (seg == 4) and 0.95 or (0.68 + seg * 0.14)
        local segOff = Vector(-seg * 5.8, math.sin(math.rad(wagYaw)) * (seg * 4.2), seg * 2.6)
        local segCol = (seg == 4) and th.belly or th.main
        self:DrawPart(basePos, baseAng, tBasePos + segOff, tAng, Vector(rad * 1.25, rad, rad), segCol)
    end

    render.SetColorModulation(1, 1, 1)
    render.MaterialOverride(nil)
end

function ENT:DrawTranslucent()
    local now = CurTime()
    local happy   = now < self:GetHappyUntil()
    local zoomies = self:GetIsZoomies()
    if (happy or zoomies) and now >= (self.NextSpark or 0) then
        self.NextSpark = now + 0.10
        self.Sparkles[#self.Sparkles + 1] = {
            pos  = self:GetPos() + Vector(math.Rand(-22, 22), math.Rand(-22, 22), math.Rand(35, 72)),
            born = now,
            life = 0.75,
            col  = happy and Color(255, 145, 220) or Color(120, 235, 255),
        }
    end
    if #self.Sparkles == 0 then return end

    render.SetMaterial(SparkleMat)
    for i = #self.Sparkles, 1, -1 do
        local s = self.Sparkles[i]
        local age = now - s.born
        if age >= s.life then
            table.remove(self.Sparkles, i)
        else
            local frac = age / s.life
            local a = math.floor((1 - frac) * 210)
            local sz = 14 * (1 - frac * 0.5)
            render.DrawSprite(s.pos + Vector(0, 0, frac * 26), sz, sz, Color(s.col.r, s.col.g, s.col.b, a))
        end
    end
end
