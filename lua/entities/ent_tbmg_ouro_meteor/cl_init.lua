include("shared.lua")

local GlowMat   = Material("sprites/light_glow02_add")
local RingMat   = Material("effects/select_ring")
local SphereMat = Material("models/props_combine/portalball001_sheet")

function ENT:Initialize()
    self:SetRenderBounds(Vector(-180, -180, -760), Vector(180, 180, 220))
end

function ENT:Draw()
    local now = CurTime()
    local pos = self:GetPos()
    local tgt = self:GetTargetPos()
    local dur = math.max(0.25, self:GetFallDuration())
    local frac = math.Clamp((now - self:GetSpawnTime()) / dur, 0, 1)
    local isFinal = self:GetIsFinalMeteor()

    -- Draw blazing purple meteorite core (larger crimson-violet aura for the Final Meteor!)
    local rad = isFinal and 44 or 32
    local colCore = isFinal and Color(255, 95, 195, 245) or Color(190, 70, 255, 240)
    local colHalo = isFinal and Color(255, 165, 235, 255) or Color(235, 160, 255, 255)

    render.SetMaterial(SphereMat)
    render.DrawSphere(pos, rad, 18, 14, colCore)

    render.SetMaterial(GlowMat)
    render.DrawSprite(pos, rad * 3.8, rad * 3.8, colCore)
    render.DrawSprite(pos, rad * 1.9, rad * 1.9, colHalo)
    -- Trailing meteor comet wake upward!
    render.DrawSprite(pos + Vector(0, 0, 42), rad * 2.4, rad * 2.4, Color(165, 45, 255, 160))

    -- Glowing ground impact telegraph circle!
    if tgt and tgt:LengthSqr() > 1 then
        local radius = isFinal and 165 or 140
        render.SetMaterial(RingMat)
        render.DrawQuadEasy(tgt + Vector(0, 0, 5), Vector(0, 0, 1), radius * 2, radius * 2, colCore, now * 145)
        render.DrawQuadEasy(tgt + Vector(0, 0, 6), Vector(0, 0, 1), radius * 2 * frac, radius * 2 * frac, colHalo, -now * 165)
    end
end
