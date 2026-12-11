include("shared.lua")

local FleshMat = Material("models/flesh")
local SlimeMat = Material("effects/slime1")

local TUBE_HALF_X = 106
local TUBE_HALF_Y = 46
local TUBE_HEIGHT = 428

-- Exact visual slabs matching the physical standable S-bend platforms & climb ledges!
local PLATFORM_SLABS = {
    -- { centerX, centerY, centerZ, halfX, halfY, thickZ, isLedge }
    { cx = -35, cy = 0, cz = 321, sx = 72, sy = 47, sz = 4.5, isLedge = false }, -- Tier 3: Top Right-Turn Platform
    { cx =  82, cy = 0, cz = 269, sx = 24, sy = 47, sz = 4.5, isLedge = true  }, -- Right Chute Step Ledge
    { cx =  35, cy = 0, cz = 215, sx = 72, sy = 47, sz = 4.5, isLedge = false }, -- Tier 2: Back-Left Platform
    { cx = -82, cy = 0, cz = 161, sx = 24, sy = 47, sz = 4.5, isLedge = true  }, -- Left Chute Step Ledge
    { cx = -58, cy = 0, cz = 109, sx = 48, sy = 47, sz = 4.5, isLedge = false }, -- Tier 1: Midway Drop Platform
    { cx =  16, cy = 0, cz =  55, sx = 24, sy = 47, sz = 4.5, isLedge = true  }, -- Acid Pit Climb-Out Ledge
}

--- Generates bumpy slimy TAN fleshy half-circle nodules covering the tight tube walls,
--- ceilings, and curvy S-bend platforms!
local function BuildCurvyTubeNodules()
    local nodules = {}
    local idx = 0

    -- Tight side walls (Y = +48 and Y = -48) running the full X & Z span of the curvy tube
    for _, sideY in ipairs({ TUBE_HALF_Y + 4, -(TUBE_HALF_Y + 4) }) do
        for z = 24, 408, 42 do
            for x = -96, 96, 38 do
                idx = idx + 1
                local hue = math.sin(idx * 3.7) * 0.5 + 0.5
                local depthBright = Lerp(z / TUBE_HEIGHT, 0.70, 1.05)
                nodules[#nodules + 1] = {
                    x = x + math.sin(idx * 7.1) * 5,
                    y = sideY,
                    z = z + math.cos(idx * 5.3) * 4,
                    scaleX = 1.15,
                    scaleY = 0.62, -- Protruding half-circle into the tight tube!
                    scaleZ = 1.15,
                    matIdx = (idx % 2 == 0) and 1 or 2,
                    phase  = idx * 0.6,
                    cr = Lerp(hue, 0.72, 0.88) * depthBright,
                    cg = Lerp(hue, 0.56, 0.72) * depthBright,
                    cb = Lerp(hue, 0.36, 0.48) * depthBright,
                }
            end
        end
    end

    -- End walls (X = +108 and X = -108)
    for _, endX in ipairs({ TUBE_HALF_X + 4, -(TUBE_HALF_X + 4) }) do
        for z = 24, 408, 44 do
            for y = -32, 32, 32 do
                idx = idx + 1
                local hue = math.sin(idx * 4.3) * 0.5 + 0.5
                local depthBright = Lerp(z / TUBE_HEIGHT, 0.70, 1.05)
                nodules[#nodules + 1] = {
                    x = endX,
                    y = y,
                    z = z + math.sin(idx * 6.1) * 4,
                    scaleX = 0.62,
                    scaleY = 1.05,
                    scaleZ = 1.12,
                    matIdx = (idx % 2 == 0) and 1 or 2,
                    phase  = idx * 0.7,
                    cr = Lerp(hue, 0.70, 0.86) * depthBright,
                    cg = Lerp(hue, 0.54, 0.70) * depthBright,
                    cb = Lerp(hue, 0.34, 0.46) * depthBright,
                }
            end
        end
    end

    -- Bumpy organic tan flesh cushions lining each standable platform & stepping ledge!
    for _, p in ipairs(PLATFORM_SLABS) do
        local stepX = p.isLedge and 22 or 34
        for x = p.cx - p.sx + 14, p.cx + p.sx - 14, stepX do
            for y = -26, 26, 26 do
                idx = idx + 1
                nodules[#nodules + 1] = {
                    x = x,
                    y = y,
                    z = p.cz - 3,
                    scaleX = 0.88,
                    scaleY = 0.88,
                    scaleZ = 0.36,
                    matIdx = p.isLedge and 2 or 1,
                    phase  = idx * 0.5,
                    cr = p.isLedge and 0.90 or 0.78,
                    cg = p.isLedge and 0.74 or 0.61,
                    cb = p.isLedge and 0.48 or 0.39,
                }
            end
        end
    end

    return nodules
end

function ENT:Initialize()
    self:SetRenderBounds(Vector(-260, -260, -40), Vector(260, 260, TUBE_HEIGHT + 80))
    self.BoxModel    = nil
    self.NoduleModel = nil
    self.Nodules     = BuildCurvyTubeNodules()
    self.Bubbles     = {}
    self.SlimeDrips  = {}
    self.NextDrip    = 0

    for i = 1, 22 do
        self.Bubbles[i] = {
            x     = math.Rand(-90, 90),
            y     = math.Rand(-34, 34),
            phase = math.Rand(0, 10),
            speed = math.Rand(0.8, 1.5),
            size  = math.Rand(4.0, 9.0),
        }
    end
end

function ENT:OnRemove()
    if IsValid(self.BoxModel)    then self.BoxModel:Remove()    end
    if IsValid(self.NoduleModel) then self.NoduleModel:Remove() end
end

function ENT:EnsureClientModels()
    if not IsValid(self.BoxModel) then
        self.BoxModel = ClientsideModel("models/hunter/blocks/cube025x025x025.mdl", RENDERGROUP_OPAQUE)
        if IsValid(self.BoxModel) then self.BoxModel:SetNoDraw(true) end
    end
    if not IsValid(self.NoduleModel) then
        self.NoduleModel = ClientsideModel("models/hunter/misc/sphere075x075.mdl", RENDERGROUP_OPAQUE)
        if IsValid(self.NoduleModel) then self.NoduleModel:SetNoDraw(true) end
    end
end

function ENT:IsLocalPlayerInside()
    local lp = LocalPlayer()
    if not IsValid(lp) or not lp:GetNWBool("BG_Swallowed", false) then return false end
    return lp:GetNWEntity("BG_ActiveStomach", NULL) == self
end

function ENT:Think()
    if not self:IsLocalPlayerInside() then return end
    local now     = CurTime()
    local basePos = self:GetPos()
    local lp      = LocalPlayer()

    -- Warm sandy-tan organic interior light moving along the tight curvy tube with the player!
    local dlight = DynamicLight(self:EntIndex() + 9300)
    if dlight then
        dlight.pos        = lp:EyePos() + Vector(0, 0, 10)
        dlight.r          = 222
        dlight.g          = 186
        dlight.b          = 128
        dlight.brightness = 2.9
        dlight.Decay      = 1000
        dlight.Size       = 360
        dlight.DieTime    = now + 0.14
    end

    -- Bright sunlit top-mouth glow right above the Tier 3 Top Escape Zone (-66, 0, 412)!
    local topLight = DynamicLight(self:EntIndex() + 9301)
    if topLight then
        topLight.pos        = basePos + Vector(-66, 0, 410)
        topLight.r          = 255
        topLight.g          = 234
        topLight.b          = 178
        topLight.brightness = 3.5
        topLight.Decay      = 1000
        topLight.Size       = 300
        topLight.DieTime    = now + 0.14
    end
end

function ENT:DrawBoxSlab(pos, halfX, halfY, halfZ, r, g, b, mat)
    if not IsValid(self.BoxModel) then return end
    -- cube025x025x025 has side length 11.86u (half = 5.93u)
    local m = Matrix()
    m:Scale(Vector(halfX / 5.93, halfY / 5.93, halfZ / 5.93))
    self.BoxModel:SetPos(pos)
    self.BoxModel:SetAngles(Angle(0, 0, 0))
    self.BoxModel:EnableMatrix("RenderMultiply", m)
    render.MaterialOverride(mat)
    render.SetColorModulation(r, g, b)
    self.BoxModel:DrawModel()
end

function ENT:Draw()
    if not self:IsLocalPlayerInside() then return end

    self:EnsureClientModels()
    if not IsValid(self.BoxModel) then return end

    local now     = CurTime()
    local basePos = self:GetPos()
    local chewing = self:GetIsChewing()
    local convulse = now < (self:GetConvulseEnd() or 0)
    local pulse   = chewing and (1.0 + math.sin(now * 13.0) * 0.08) or (convulse and (1.0 + math.sin(now * 26.0) * 0.07) or (1.0 + math.sin(now * 2.4) * 0.025))

    -- 1. Sealed Inside-Out Slimy TAN Tight-Tube Shell (completely blocks any outside world visuals!)
    render.CullMode(MATERIAL_CULLMODE_CW)
    self:DrawBoxSlab(basePos + Vector(0, 0, TUBE_HEIGHT * 0.5), TUBE_HALF_X + 6, TUBE_HALF_Y + 6, TUBE_HEIGHT * 0.5 + 6, 0.64, 0.49, 0.31, FleshMat)
    render.CullMode(MATERIAL_CULLMODE_CCW)

    -- 2. Solid Visible Standable S-Bend Platforms & Climbable Fleshy Step Ledges (100% pure flesh!)
    for _, p in ipairs(PLATFORM_SLABS) do
        local r = p.isLedge and 0.86 or 0.72
        local g = p.isLedge and 0.70 or 0.56
        local b = p.isLedge and 0.44 or 0.35
        self:DrawBoxSlab(basePos + Vector(p.cx, p.cy, p.cz), p.sx, p.sy, p.sz, r, g, b, FleshMat)
    end

    -- 3. Bumpy Slimy Tan Organic Half-Circle Nodules lining walls & platforms (100% pure flesh!)
    if IsValid(self.NoduleModel) then
        render.MaterialOverride(FleshMat)
        for _, n in ipairs(self.Nodules) do
            local w = pulse + math.sin(now * 2.8 + n.phase) * 0.04
            self.NoduleModel:SetPos(Vector(basePos.x + n.x, basePos.y + n.y, basePos.z + n.z))
            self.NoduleModel:SetAngles(Angle(0, 0, 0))
            local m = Matrix()
            m:Scale(Vector(n.scaleX * w, n.scaleY * w, n.scaleZ * w))
            self.NoduleModel:EnableMatrix("RenderMultiply", m)
            local mult = (n.matIdx == 2) and 0.92 or 1.0
            render.SetColorModulation(n.cr * mult, n.cg * mult, n.cb * mult)
            self.NoduleModel:DrawModel()
        end

        -- Overhead glowing sandy-tan fleshy mouth sphincter right over Tier 3 Top Escape Zone (-66, 0, 424)!
        render.MaterialOverride(FleshMat)
        render.SetColorModulation(0.96, 0.82, 0.56)
        self.NoduleModel:SetPos(basePos + Vector(-66, 0, TUBE_HEIGHT - 2))
        self.NoduleModel:SetAngles(Angle(0, 0, 0))
        local tm = Matrix()
        tm:Scale(Vector(1.85, 1.85, 0.42))
        self.NoduleModel:EnableMatrix("RenderMultiply", tm)
        self.NoduleModel:DrawModel()
    end

    render.SetColorModulation(1, 1, 1)
    render.MaterialOverride(nil)
end

function ENT:DrawTranslucent()
    if not self:IsLocalPlayerInside() then return end

    local now     = CurTime()
    local basePos = self:GetPos()
    local acidZ   = basePos.z + 18 + math.sin(now * 2.6) * 1.4

    -- 1. Single clean green stomach acid pit (NO multi-layer z-fighting!)
    local acidCenter = Vector(basePos.x, basePos.y, acidZ)
    render.SetMaterial(SlimeMat)
    render.DrawQuadEasy(acidCenter, Vector(0, 0, 1), 226, 112, Color(52, 148, 36, 232), now * 4.2)

    -- 2. Acid bubbles in bottom chamber
    for _, b in ipairs(self.Bubbles) do
        local cyc = (now * b.speed + b.phase) % 2.4
        if cyc < 1.6 then
            local t = cyc / 1.6
            local grow = math.sin(t * math.pi)
            local bPos = Vector(basePos.x + b.x, basePos.y + b.y, acidZ + 1.5 + t * 5.5)
            local sz = b.size * (0.4 + grow * 0.9)
            render.DrawSprite(bPos, sz, sz, Color(185, 165, 68, math.floor(grow * 215)))
        end
    end

    -- 3. Dripping tan viscous slime falling along the curvy digestive tube!
    if now >= (self.NextDrip or 0) then
        self.NextDrip = now + math.Rand(0.18, 0.38)
        self.SlimeDrips[#self.SlimeDrips + 1] = {
            x    = math.Rand(-90, 90),
            y    = math.Rand(-32, 32),
            born = now,
            life = math.Rand(1.2, 2.0),
            size = math.Rand(4.0, 7.5),
        }
    end

    for i = #self.SlimeDrips, 1, -1 do
        local d = self.SlimeDrips[i]
        local age = now - d.born
        if age >= d.life then
            table.remove(self.SlimeDrips, i)
        else
            local z = (basePos.z + TUBE_HEIGHT - 14) - 135 * age * age
            if z > acidZ then
                render.DrawSprite(
                    Vector(basePos.x + d.x, basePos.y + d.y, z),
                    d.size,
                    d.size * 1.5,
                    Color(218, 190, 128, 195)
                )
            end
        end
    end
end
