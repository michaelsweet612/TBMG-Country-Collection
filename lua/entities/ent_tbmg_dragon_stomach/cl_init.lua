include("shared.lua")

-- Only seen by whoever is inside. The shape and the drawing are in autorun/sh_tbmg_flesh.lua.

local sin, cos = math.sin, math.cos

local lining          -- built once, shared by every visit

-- ropes of mucus from the roof, clear of where you walk
local STRANDS = {
    { from = Vector(-56, -52, 118), to = Vector(-30, -84, 58), sag = 22, width = 2.6, drip = true },
    { from = Vector(30, 58, 122), to = Vector(66, 66, 66), sag = 30, width = 2.2, drip = true },
    { from = Vector(62, -38, 120), to = Vector(96, -40, 70), sag = 16, width = 3.0, drip = false },
    { from = Vector(-20, 30, 134), to = Vector(8, 12, 130), sag = 46, width = 1.8, drip = true },
    { from = Vector(-86, 34, 92), to = Vector(-98, -18, 90), sag = 26, width = 2.0, drip = false },
}

-- what else she had today, going round in the pool
local SNACKS = {
    { "models/props_junk/watermelon01_chunk01a.mdl", 62, -38, 1.3 },
    { "models/props_junk/watermelon01_chunk02a.mdl", -54, 40, 1.2 },
    { "models/food/hotdog.mdl", 40, 46, 1.1 },
    { "models/props_junk/popcan01a.mdl", -66, -34, 1.0 },
    { "models/food/burger.mdl", 72, 20, 0.9 },
}

function ENT:Initialize()
    self:SetRenderBounds(Vector(-170, -150, -70), Vector(170, 150, 220))
end

function ENT:Think()
    if not self:IsLocalPlayerInside() then return end
    local now = CurTime()
    local pulse = self:GetIsChewing() and (1.1 + sin(now * 11) * 0.2) or (1 + sin(now * 1.9) * 0.07)
    local light = DynamicLight(self:EntIndex() + 9400)
    if light then
        light.pos, light.r, light.g, light.b = self:GetPos() + Vector(0, -10, 88), 220 * pulse, 120 * pulse, 110 * pulse
        light.brightness, light.Decay, light.Size, light.DieTime = 2, 1000, 420, now + 0.15
    end
end

function ENT:Snacks(base, now, stir)
    if not self.Food then
        self.Food = {}
        for k, s in ipairs(SNACKS) do
            local prop = ClientsideModel(s[1], RENDERGROUP_OPAQUE)
            if IsValid(prop) then
                prop:SetNoDraw(true)
                prop:SetModelScale(s[4], 0)
                self.Food[k] = prop
            end
        end
    end
    render.SetColorModulation(0.86, 0.74, 0.52)
    for k, prop in pairs(self.Food) do
        local s = SNACKS[k]
        local bob = sin(now * (1.1 + k * 0.13 + stir * 4) + k * 2) * (1.2 + stir * 3)
        prop:SetPos(base + Vector(s[2] + cos(now * 0.2 + k) * 5, s[3] + sin(now * 0.23 + k) * 5, 4.5 + bob))
        prop:SetAngles(Angle(sin(now * 0.6 + k) * 9, k * 71 + now * 4, cos(now * 0.5 + k) * 11))
        prop:SetupBones()
        prop:DrawModel()
    end
    render.SetColorModulation(1, 1, 1)
end

function ENT:Draw()
    if not self:IsLocalPlayerInside() then return end
    lining = lining or TBMG_FLESH.Bake(TBMG_FLESH.Chamber(TBMG_FLESH.COMBAT))

    local now, base = CurTime(), self:GetPos()
    local stir = self:GetIsChewing() and 1 or (now < (self:GetConvulseEnd() or 0) and 0.7 or 0)

    -- she breathes; churning and punches squeeze it
    local rate = stir > 0 and 13 or 1.9
    local deep = 0.012 + stir * 0.03
    local m = Matrix()
    m:Translate(base)
    m:Scale(Vector(1 + sin(now * rate) * deep, 1 + cos(now * rate) * deep, 1 + sin(now * rate + 1) * deep * 0.8))
    TBMG_FLESH.Draw(lining, m, now)

    self:Snacks(base, now, stir)
    TBMG_FLESH.Pool(base + Vector(0, 0, 4.5), 112, 88, now, stir)
    TBMG_FLESH.Bubbles(base + Vector(0, 0, 5), 96, 72, now, 26, stir)
    TBMG_FLESH.Strands(base, STRANDS, now)
end

function ENT:OnRemove()
    for _, prop in pairs(self.Food or {}) do
        if IsValid(prop) then prop:Remove() end
    end
    self.Food = nil
end
