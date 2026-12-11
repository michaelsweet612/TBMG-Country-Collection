include("shared.lua")

local FleshMat = Material("models/flesh")
local SlimeMat = Material("effects/slime1")

local UPPER_CENTER = Vector(0, 0, 280)
local LOWER_CENTER = Vector(1020, 0, 0)
local TUNNEL_X0    = 215
local TUNNEL_X1    = 775
local TUNNEL_PITCH = 26.565

local function BuildHydraStomachGeometry()
    local nodules = {}
    local idx = 0

    -- 1. Primary Circular Upper Stomach Walls & Ceiling (leaving +X circular tunnel opening wide open!)
    local upperRings = {
        { z = 22,  r = 236, count = 20, sc = 2.55, sz = 1.35, mat = 1, skipOpening = true  },
        { z = 72,  r = 238, count = 20, sc = 2.65, sz = 1.45, mat = 2, skipOpening = true  },
        { z = 122, r = 236, count = 20, sc = 2.60, sz = 1.40, mat = 1, skipOpening = true  },
        { z = 168, r = 210, count = 18, sc = 2.40, sz = 1.25, mat = 2, skipOpening = false },
        { z = 205, r = 138, count = 12, sc = 2.25, sz = 0.95, mat = 1, skipOpening = false },
    }
    for rIdx, ring in ipairs(upperRings) do
        local angOff = (rIdx % 2) * (math.pi / ring.count)
        for i = 0, ring.count - 1 do
            local a = (i / ring.count) * (math.pi * 2) + angOff
            local normA = math.atan2(math.sin(a), math.cos(a))
            if ring.skipOpening and math.abs(normA) < 0.42 then continue end
            idx = idx + 1
            local hue = math.sin(idx * 3.1) * 0.5 + 0.5
            nodules[#nodules + 1] = {
                pos    = UPPER_CENTER + Vector(math.cos(a) * ring.r, math.sin(a) * ring.r, ring.z),
                ang    = Angle(0, math.deg(a), 0),
                scale  = Vector(ring.sc * 0.72, ring.sc, ring.sc * ring.sz),
                matIdx = ((idx + ring.mat) % 2 == 0) and 1 or 2,
                phase  = idx * 0.65,
                cr = Lerp(hue, 0.52, 0.84), cg = Lerp(hue, 0.10, 0.22), cb = Lerp(hue, 0.11, 0.22),
            }
        end
    end

    -- 2. Circular Fleshy Sphincter Tunnel Entrance Ring at (+226, 0, 280+74)
    for i = 0, 11 do
        idx = idx + 1
        local a = (i / 12) * (math.pi * 2)
        nodules[#nodules + 1] = {
            pos    = UPPER_CENTER + Vector(224, math.cos(a) * 84, 74 + math.sin(a) * 80),
            ang    = Angle(0, 0, math.deg(a)),
            scale  = Vector(1.65, 1.85, 1.85),
            matIdx = (i % 2 == 0) and 1 or 2,
            phase  = i * 0.5,
            cr = 0.76, cg = 0.22, cb = 0.18,
        }
    end

    -- 3. 14 Concentric Circular Rings Lining the ENTIRE Descending Circular Fleshy Tunnel!
    local radPitch = math.rad(TUNNEL_PITCH)
    local upN = Vector(math.sin(radPitch), 0, math.cos(radPitch))
    local ringCount = 14
    for r = 0, ringCount - 1 do
        local frac = (r + 0.5) / ringCount
        local tx = Lerp(frac, TUNNEL_X0, TUNNEL_X1)
        local tz = Lerp(frac, UPPER_CENTER.z, LOWER_CENTER.z)
        local tubeAxisCenter = Vector(tx, 0, tz) + upN * 74

        for k = 0, 9 do
            idx = idx + 1
            local a = (k / 10) * (math.pi * 2) + (r % 2) * 0.314
            local cosA, sinA = math.cos(a), math.sin(a)
            local ringPos = tubeAxisCenter + Vector(0, cosA * 92, 0) + upN * (sinA * 82)
            local hue = math.sin(idx * 2.7) * 0.5 + 0.5
            nodules[#nodules + 1] = {
                pos    = ringPos,
                ang    = Angle(TUNNEL_PITCH, 0, math.deg(a)),
                scale  = Vector(2.15, 1.90, 1.90),
                matIdx = ((r + k) % 2 == 0) and 1 or 2,
                phase  = r * 0.7 + k * 0.3,
                isTube = true,
                cr = Lerp(hue, 0.48, 0.80), cg = Lerp(hue, 0.12, 0.24), cb = Lerp(hue, 0.12, 0.22),
            }
        end
    end

    -- 4. Colossal Deeper Lower Circular Stomach Cavern Walls & Ceiling (leaving -X tunnel arrival open!)
    local lowerRings = {
        { z = 28,  r = 282, count = 22, sc = 2.95, sz = 1.50, mat = 1, skipEntry = true  },
        { z = 88,  r = 285, count = 22, sc = 3.05, sz = 1.55, mat = 2, skipEntry = true  },
        { z = 148, r = 280, count = 22, sc = 2.95, sz = 1.45, mat = 1, skipEntry = false },
        { z = 205, r = 240, count = 18, sc = 2.70, sz = 1.25, mat = 2, skipEntry = false },
        { z = 246, r = 148, count = 12, sc = 2.45, sz = 0.95, mat = 1, skipEntry = false },
    }
    for rIdx, ring in ipairs(lowerRings) do
        local angOff = (rIdx % 2) * (math.pi / ring.count)
        for i = 0, ring.count - 1 do
            local a = (i / ring.count) * (math.pi * 2) + angOff
            local normA = math.atan2(math.sin(a), math.cos(a))
            if ring.skipEntry and math.abs(math.abs(normA) - math.pi) < 0.38 then continue end
            idx = idx + 1
            local hue = math.sin(idx * 3.7) * 0.5 + 0.5
            nodules[#nodules + 1] = {
                pos    = LOWER_CENTER + Vector(math.cos(a) * ring.r, math.sin(a) * ring.r, ring.z),
                ang    = Angle(0, math.deg(a), 0),
                scale  = Vector(ring.sc * 0.72, ring.sc, ring.sc * ring.sz),
                matIdx = ((idx + ring.mat) % 2 == 0) and 1 or 2,
                phase  = idx * 0.6,
                cr = Lerp(hue, 0.44, 0.78), cg = Lerp(hue, 0.14, 0.28), cb = Lerp(hue, 0.10, 0.20),
            }
        end
    end

    return nodules
end

function ENT:Initialize()
    self:SetRenderBounds(Vector(-400, -400, -80), Vector(1450, 400, 560))
    self.ShellModel  = nil
    self.NoduleModel = nil
    self.BoneModel   = nil
    self.Nodules     = BuildHydraStomachGeometry()
    self.Bubbles     = {}

    for i = 1, 56 do
        local inLower = (i > 22)
        local ang = math.Rand(0, math.pi * 2)
        local rad = inLower and math.Rand(16, 245) or math.Rand(14, 195)
        local base = inLower and LOWER_CENTER or UPPER_CENTER
        self.Bubbles[i] = {
            x       = base.x + math.cos(ang) * rad,
            y       = base.y + math.sin(ang) * rad,
            baseZ   = base.z + (inLower and 16 or 12),
            phase   = math.Rand(0, 10),
            speed   = math.Rand(0.65, 1.45),
            size    = math.Rand(5.5, 13.5),
            inLower = inLower,
        }
    end
end

function ENT:OnRemove()
    if IsValid(self.ShellModel) then self.ShellModel:Remove() end
    if IsValid(self.NoduleModel) then self.NoduleModel:Remove() end
    if IsValid(self.BoneModel) then self.BoneModel:Remove() end
end

function ENT:EnsureClientModels()
    if not IsValid(self.ShellModel) then
        self.ShellModel = ClientsideModel("models/hunter/misc/sphere375x375.mdl", RENDERGROUP_OPAQUE)
        if IsValid(self.ShellModel) then self.ShellModel:SetNoDraw(true) end
    end
    if not IsValid(self.NoduleModel) then
        self.NoduleModel = ClientsideModel("models/hunter/misc/sphere075x075.mdl", RENDERGROUP_OPAQUE)
        if IsValid(self.NoduleModel) then self.NoduleModel:SetNoDraw(true) end
    end
    if not IsValid(self.BoneModel) then
        self.BoneModel = ClientsideModel("models/gibs/hgibs_rib.mdl", RENDERGROUP_OPAQUE)
        if IsValid(self.BoneModel) then self.BoneModel:SetNoDraw(true) end
    end
end

function ENT:IsLocalPlayerInside()
    local lp = LocalPlayer()
    if not IsValid(lp) or not lp:GetNWBool("BG_Swallowed", false) then return false end
    return lp:GetNWEntity("BG_ActiveStomach", NULL) == self
end

function ENT:Think()
    if not self:IsLocalPlayerInside() then return end
    local now = CurTime()
    local chewing = self:GetIsChewing()
    local pulse = chewing and (1.20 + math.sin(now * 14) * 0.22) or (0.96 + math.sin(now * 2.1) * 0.10)
    local c = self:GetPos()

    -- Upper Primary Circular Stomach crimson heartbeat light
    local dl1 = DynamicLight(self:EntIndex() + 9200)
    if dl1 then
        dl1.pos        = c + UPPER_CENTER + Vector(0, 0, 125)
        dl1.r          = math.Clamp(math.floor(190 * pulse), 100, 245)
        dl1.g          = math.Clamp(math.floor(46 * pulse),  24, 90)
        dl1.b          = math.Clamp(math.floor(38 * pulse),  20, 80)
        dl1.brightness = 3.2
        dl1.Decay      = 1000
        dl1.Size       = 680
        dl1.DieTime    = now + 0.15
    end

    -- Mid-Tunnel eerie glowing crimson-toxic light beckoning deeper inside!
    local dl2 = DynamicLight(self:EntIndex() + 9201)
    if dl2 then
        dl2.pos        = c + Vector(500, 0, 210)
        dl2.r          = math.Clamp(math.floor(155 * pulse), 80, 220)
        dl2.g          = math.Clamp(math.floor(110 * pulse), 55, 165)
        dl2.b          = 34
        dl2.brightness = 2.8
        dl2.Decay      = 1000
        dl2.Size       = 620
        dl2.DieTime    = now + 0.15
    end

    -- Deeper Lower Cavern abyssal acid-green + crimson glow
    local dl3 = DynamicLight(self:EntIndex() + 9202)
    if dl3 then
        dl3.pos        = c + LOWER_CENTER + Vector(0, 0, 130)
        dl3.r          = math.Clamp(math.floor(125 * pulse), 70, 195)
        dl3.g          = math.Clamp(math.floor(165 * pulse), 85, 225)
        dl3.b          = 40
        dl3.brightness = 3.4
        dl3.Decay      = 1000
        dl3.Size       = 780
        dl3.DieTime    = now + 0.15
    end
end

function ENT:Draw()
    if not self:IsLocalPlayerInside() then return end

    self:EnsureClientModels()
    if not IsValid(self.ShellModel) then return end

    local now = CurTime()
    local c = self:GetPos()
    local chewing    = self:GetIsChewing()
    local convulsing = now < (self:GetConvulseEnd() or 0)

    local squeeze = 1.0 + math.sin(now * 2.0) * 0.020
    if chewing then
        squeeze = 0.92 + math.sin(now * 13.0) * 0.045
    elseif convulsing then
        squeeze = 0.95 + math.sin(now * 26.0) * 0.040
    end

    -- 1. Sealed Inside-Out Crimson Shells for Upper & Deeper Lower Circular Chambers
    render.CullMode(MATERIAL_CULLMODE_CW)
    render.MaterialOverride(FleshMat)
    render.SetColorModulation(0.42, 0.08, 0.10)

    self.ShellModel:SetPos(c + UPPER_CENTER + Vector(0, 0, 105))
    self.ShellModel:SetAngles(Angle(0, 0, 0))
    local upMat = Matrix()
    upMat:Scale(Vector(3.15 * squeeze, 3.15 * squeeze, 1.85))
    self.ShellModel:EnableMatrix("RenderMultiply", upMat)
    self.ShellModel:DrawModel()

    render.SetColorModulation(0.32, 0.12, 0.09)
    self.ShellModel:SetPos(c + LOWER_CENTER + Vector(0, 0, 120))
    self.ShellModel:SetAngles(Angle(0, 0, 0))
    local lowMat = Matrix()
    lowMat:Scale(Vector(3.70 * squeeze, 3.70 * squeeze, 2.20))
    self.ShellModel:EnableMatrix("RenderMultiply", lowMat)
    self.ShellModel:DrawModel()
    render.CullMode(MATERIAL_CULLMODE_CCW)

    -- 2. Dense Bumpy Red Fleshy Walls Across Primary Stomach, Circular Tunnel, & Lower Cavern (100% pure flesh!)
    if IsValid(self.NoduleModel) then
        render.MaterialOverride(FleshMat)
        for _, n in ipairs(self.Nodules) do
            local wave = 1.0 + math.sin(now * (chewing and 11.0 or 2.4) + n.phase) * (chewing and 0.11 or 0.045)
            self.NoduleModel:SetPos(c + n.pos)
            self.NoduleModel:SetAngles(n.ang)
            local m = Matrix()
            m:Scale(n.scale * wave)
            self.NoduleModel:EnableMatrix("RenderMultiply", m)
            local mult = (n.matIdx == 2) and 0.90 or 1.0
            render.SetColorModulation(n.cr * mult, n.cg * mult, n.cb * mult)
            self.NoduleModel:DrawModel()
        end
    end

    -- 3. Floating Skeletal Rib Bones Bobbing in the Deeper Lower Acid Cavern!
    if IsValid(self.BoneModel) then
        render.MaterialOverride(nil)
        render.SetColorModulation(0.82, 0.85, 0.72)
        for i = 1, 8 do
            local a = (i / 8) * (math.pi * 2) + now * 0.08
            local rad = 85 + (i % 3) * 58
            local bob = math.sin(now * 1.8 + i * 1.3) * 3.5
            self.BoneModel:SetPos(c + LOWER_CENTER + Vector(math.cos(a) * rad, math.sin(a) * rad, 15 + bob))
            self.BoneModel:SetAngles(Angle(15 + math.sin(now + i) * 12, math.deg(a), 30))
            local bm = Matrix()
            bm:Scale(Vector(2.2, 2.2, 2.2))
            self.BoneModel:EnableMatrix("RenderMultiply", bm)
            self.BoneModel:DrawModel()
        end
    end

    render.SetColorModulation(1, 1, 1)
    render.MaterialOverride(nil)
end

function ENT:DrawTranslucent()
    if not self:IsLocalPlayerInside() then return end

    local now = CurTime()
    local c = self:GetPos()

    -- Single clean green acid surface in Upper Stomach & Lower Cavern (ZERO multi-layer z-fighting!)
    render.SetMaterial(SlimeMat)
    local upAcidPos = c + UPPER_CENTER + Vector(0, 0, 11 + math.sin(now * 2.3) * 1.2)
    render.DrawQuadEasy(upAcidPos, Vector(0, 0, 1), 475, 475, Color(42, 138, 32, 224), now * 4.0)

    local lowAcidPos = c + LOWER_CENTER + Vector(0, 0, 16 + math.sin(now * 2.1 + 1.5) * 2.0)
    render.DrawQuadEasy(lowAcidPos, Vector(0, 0, 1), 575, 575, Color(46, 158, 36, 236), -now * 4.5)

    -- Rising Acid Bubbles Across Both Chambers
    render.SetMaterial(SlimeMat)
    for _, b in ipairs(self.Bubbles) do
        local cyc = (now * b.speed + b.phase) % 2.4
        if cyc < 1.6 then
            local t = cyc / 1.6
            local grow = math.sin(t * math.pi)
            local bPos = Vector(c.x + b.x, c.y + b.y, c.z + b.baseZ + 1.5 + t * 6.5)
            local sz = b.size * (0.45 + grow * 0.95)
            local col = b.inLower and Color(110, 220, 52, math.floor(grow * 225)) or Color(85, 185, 48, math.floor(grow * 195))
            render.DrawSprite(bPos, sz, sz, col)
        end
    end
end
