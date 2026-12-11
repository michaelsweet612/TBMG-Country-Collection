include("shared.lua")

local FleshMat = Material("models/flesh")
local SlimeMat = Material("effects/slime1")

--- Generates 103 clustered organic RED FLESH half-circle nodules embedded halfway into
--- EVERY inner stomach wall, ceiling, and floor perimeter!
local function BuildRedFleshyHalfCircles()
    local nodules = {}
    local idx = 0

    local rings = {
        { z = 14,  r = 124, count = 16, sc = 1.65, sz = 1.15, mat = 1 }, -- Lower wall rim above acid
        { z = 44,  r = 126, count = 18, sc = 1.75, sz = 1.30, mat = 2 }, -- Lower-mid fleshy wall
        { z = 78,  r = 124, count = 18, sc = 1.80, sz = 1.35, mat = 1 }, -- Eye-level bumpy red wall
        { z = 112, r = 116, count = 16, sc = 1.70, sz = 1.25, mat = 2 }, -- Upper curved red wall
        { z = 144, r = 84,  count = 12, sc = 1.65, sz = 1.05, mat = 1 }, -- Lower ceiling curve
        { z = 160, r = 42,  count = 7,  sc = 1.50, sz = 0.85, mat = 2 }, -- Top ceiling around throat
    }

    for rIdx, ring in ipairs(rings) do
        local angOffset = (rIdx % 2) * (math.pi / ring.count)
        for i = 0, ring.count - 1 do
            idx = idx + 1
            local a = (i / ring.count) * (math.pi * 2) + angOffset
            local jitterA = math.sin(idx * 12.7) * 0.08
            local jitterZ = math.cos(idx * 7.3) * 6.5
            local sizeVar = 0.84 + (math.sin(idx * 4.9) * 0.5 + 0.5) * 0.36
            local hueVar  = math.sin(idx * 3.1) * 0.5 + 0.5

            -- 100% rich wet RED organic stomach flesh hues (deep crimson -> vivid meaty red-pink)
            local cr = Lerp(hueVar, 0.56, 0.86)
            local cg = Lerp(hueVar, 0.11, 0.22)
            local cb = Lerp(hueVar, 0.12, 0.22)

            nodules[#nodules + 1] = {
                ang    = a + jitterA,
                r      = ring.r,
                z      = ring.z + jitterZ,
                scaleX = ring.sc * sizeVar * 0.65, -- Protruding fleshy half-circle!
                scaleY = ring.sc * sizeVar,
                scaleZ = ring.sc * sizeVar * ring.sz,
                matIdx = ((idx + ring.mat) % 2 == 0) and 1 or 2,
                phase  = idx * 0.75,
                cr = cr, cg = cg, cb = cb,
            }
        end
    end

    -- Bumpy red fleshy half-circles across the stomach floor beneath the dark stomach acid!
    for i = 1, 16 do
        local a = (i / 16) * (math.pi * 2) + (i % 3) * 0.25
        local rad = 22 + ((i * 29) % 82)
        local sz = 0.95 + ((i * 17) % 10) * 0.07
        nodules[#nodules + 1] = {
            isFloor = true,
            x       = math.cos(a) * rad,
            y       = math.sin(a) * rad,
            z       = -4,
            scaleX  = sz * 1.15,
            scaleY  = sz * 1.15,
            scaleZ  = sz * 0.55,
            matIdx  = (i % 2 == 0) and 1 or 2,
            phase   = i * 1.1,
            cr = 0.52, cg = 0.10, cb = 0.11,
        }
    end

    return nodules
end

function ENT:Initialize()
    self:SetRenderBounds(Vector(-250, -250, -40), Vector(250, 250, 240))
    self.ShellModel  = nil
    self.NoduleModel = nil
    self.Nodules     = BuildRedFleshyHalfCircles()
    self.Bubbles     = {}
    self.AcidDrips   = {}
    self.NextDrip    = 0

    for i = 1, 32 do
        local ang = math.Rand(0, math.pi * 2)
        local rad = math.Rand(8, 104)
        self.Bubbles[i] = {
            x     = math.cos(ang) * rad,
            y     = math.sin(ang) * rad,
            phase = math.Rand(0, 10),
            speed = math.Rand(0.7, 1.5),
            size  = math.Rand(4.5, 11.0),
        }
    end
end

function ENT:OnRemove()
    if IsValid(self.ShellModel) then self.ShellModel:Remove() end
    if IsValid(self.NoduleModel) then self.NoduleModel:Remove() end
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
end

function ENT:IsLocalPlayerInside()
    local lp = LocalPlayer()
    if not IsValid(lp) or not lp:GetNWBool("BG_Swallowed", false) then return false end
    return lp:GetNWEntity("BG_ActiveStomach", NULL) == self
end

function ENT:Think()
    -- Warm moody crimson organic interior light pulsing like a living heartbeat!
    if self:IsLocalPlayerInside() then
        local dlight = DynamicLight(self:EntIndex() + 9000)
        if dlight then
            local now = CurTime()
            local chewing = self:GetIsChewing()
            local pulse = chewing and (1.22 + math.sin(now * 14) * 0.25) or (0.96 + math.sin(now * 2.2) * 0.12)
            dlight.pos        = self:GetPos() + Vector(0, 0, 92)
            dlight.r          = math.Clamp(math.floor(180 * pulse), 100, 245)
            dlight.g          = math.Clamp(math.floor(42 * pulse),  22, 85)
            dlight.b          = math.Clamp(math.floor(38 * pulse),  20, 78)
            dlight.brightness = 2.9
            dlight.Decay      = 1000
            dlight.Size       = 400
            dlight.DieTime    = now + 0.15
        end
    end
end

function ENT:Draw()
    if not self:IsLocalPlayerInside() then return end

    self:EnsureClientModels()
    if not IsValid(self.ShellModel) then return end

    local now = CurTime()
    local basePos = self:GetPos()
    local center  = basePos + Vector(0, 0, 78)

    local chewing    = self:GetIsChewing()
    local convulsing = now < (self:GetConvulseEnd() or 0)

    local squeeze = 1.0 + math.sin(now * 2.1) * 0.022
    if chewing then
        squeeze = 0.89 + math.sin(now * 13.0) * 0.055
    elseif convulsing then
        squeeze = 0.94 + math.sin(now * 28.0) * 0.048
    end

    -- 1. Sealed inside-out deep RED fleshy stomach backdrop dome
    render.CullMode(MATERIAL_CULLMODE_CW)
    render.MaterialOverride(FleshMat)
    render.SetColorModulation(0.46, 0.08, 0.10)

    self.ShellModel:SetPos(center)
    self.ShellModel:SetAngles(Angle(0, 0, 0))
    local shellMat = Matrix()
    shellMat:Scale(Vector(1.58 * squeeze, 1.58 * squeeze, 1.14))
    self.ShellModel:EnableMatrix("RenderMultiply", shellMat)
    self.ShellModel:DrawModel()
    render.CullMode(MATERIAL_CULLMODE_CCW)

    -- 2. 103 Bumpy RED FLESH Half-Circle Nodules covering EVERY wall, ceiling, & floor (100% pure flesh!)
    if IsValid(self.NoduleModel) then
        render.MaterialOverride(FleshMat)
        for _, n in ipairs(self.Nodules) do
            local wave = 1.0 + math.sin(now * (chewing and 12.0 or 2.4) + n.phase) * (chewing and 0.12 or 0.045)
            if n.isFloor then
                self.NoduleModel:SetPos(Vector(basePos.x + n.x, basePos.y + n.y, basePos.z + n.z))
                self.NoduleModel:SetAngles(Angle(0, 0, 0))
            else
                local r = n.r * squeeze
                self.NoduleModel:SetPos(Vector(basePos.x + math.cos(n.ang) * r, basePos.y + math.sin(n.ang) * r, basePos.z + n.z))
                self.NoduleModel:SetAngles(Angle(0, math.deg(n.ang), 0))
            end
            local m = Matrix()
            m:Scale(Vector(n.scaleX * wave, n.scaleY * wave, n.scaleZ * wave))
            self.NoduleModel:EnableMatrix("RenderMultiply", m)
            local mult = (n.matIdx == 2) and 0.90 or 1.0
            render.SetColorModulation(n.cr * mult, n.cg * mult, n.cb * mult)
            self.NoduleModel:DrawModel()
        end

        -- Overhead puckered dark-crimson fleshy esophagus throat sphincter
        render.MaterialOverride(FleshMat)
        render.SetColorModulation(0.34, 0.06, 0.07)
        self.NoduleModel:SetPos(basePos + Vector(0, 0, 162))
        self.NoduleModel:SetAngles(Angle(0, 0, 0))
        local tm = Matrix()
        tm:Scale(Vector(2.5, 2.5, 0.55))
        self.NoduleModel:EnableMatrix("RenderMultiply", tm)
        self.NoduleModel:DrawModel()
    end

    render.SetColorModulation(1, 1, 1)
    render.MaterialOverride(nil)
end

function ENT:DrawTranslucent()
    if not self:IsLocalPlayerInside() then return end

    local now = CurTime()
    local basePos = self:GetPos()
    local acidZ = basePos.z + 15 + math.sin(now * 2.4) * 1.4

    -- 1. Single clean green stomach acid pool (NO multi-layer z-fighting!)
    local acidCenter = Vector(basePos.x, basePos.y, acidZ)
    render.SetMaterial(SlimeMat)
    render.DrawQuadEasy(acidCenter, Vector(0, 0, 1), 275, 275, Color(42, 138, 32, 232), now * 4.0)

    -- 2. Rising & popping dark digestive acid bubbles + faint steam wisps
    for _, b in ipairs(self.Bubbles) do
        local cyc = (now * b.speed + b.phase) % 2.4
        if cyc < 1.6 then
            local t = cyc / 1.6
            local grow = math.sin(t * math.pi)
            local bPos = Vector(basePos.x + b.x, basePos.y + b.y, acidZ + 1.5 + t * 5.5)
            local sz = b.size * (0.4 + grow * 0.9)
            render.DrawSprite(bPos, sz, sz, Color(85, 185, 48, math.floor(grow * 210)))
        end
    end

    -- 3. Dripping crimson/acid digestive fluid falling from the throat above
    if now >= (self.NextDrip or 0) then
        self.NextDrip = now + math.Rand(0.22, 0.48)
        local ang = math.Rand(0, math.pi * 2)
        local rad = math.Rand(4, 86)
        self.AcidDrips[#self.AcidDrips + 1] = {
            x    = math.cos(ang) * rad,
            y    = math.sin(ang) * rad,
            born = now,
            life = math.Rand(0.85, 1.35),
            size = math.Rand(4.0, 7.2),
        }
    end

    for i = #self.AcidDrips, 1, -1 do
        local d = self.AcidDrips[i]
        local age = now - d.born
        if age >= d.life then
            table.remove(self.AcidDrips, i)
        else
            local z = (basePos.z + 154) - 115 * age * age
            if z > acidZ then
                render.DrawSprite(
                    Vector(basePos.x + d.x, basePos.y + d.y, z),
                    d.size,
                    d.size * 1.5,
                    Color(140, 195, 60, 200)
                )
            end
        end
    end
end
