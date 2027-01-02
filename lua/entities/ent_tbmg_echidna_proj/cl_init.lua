include("shared.lua")

local GlowMat = Material("sprites/light_glow02_add")
local CoreMat = Material("models/debug/debugwhite")

local PROJ_STYLE = {
    [1]  = { col = Color(168, 246, 82),  core = Color(224, 255, 165), sz = 28 }, -- Lambda Slime
    [2]  = { col = Color(165, 152, 114), core = Color(118, 108, 78),  sz = 24, solid = true }, -- Worm Rock
    [3]  = { col = Color(64, 232, 168),  core = Color(255, 224, 92),  sz = 34, blade = true }, -- Queen Harpy Feather Dagger
    [4]  = { col = Color(128, 175, 255), core = Color(230, 170, 255), sz = 36 }, -- Lamia Mage Bolt
    [5]  = { col = Color(255, 92, 235),  core = Color(255, 220, 255), sz = 44 }, -- Lamia Mage Homing Grab Orb
    [6]  = { col = Color(250, 235, 248), core = Color(255, 130, 190), sz = 32 }, -- Arachne Web Shot
    [7]  = { col = Color(216, 48, 236),  core = Color(255, 156, 255), sz = 34 }, -- Cybele Poison Venom
    [8]  = { col = Color(172, 118, 66),  core = Color(218, 174, 118), sz = 38, solid = true }, -- Dryad Mud Glob/Wave
    [9]  = { col = Color(86, 198, 255),  core = Color(228, 248, 255), sz = 42 }, -- Undine Water Rain/Wave
    [10] = { col = Color(96, 255, 128),  core = Color(232, 255, 228), sz = 36 }, -- Delta +15 HP Orb
}

function ENT:Initialize()
    self:SetRenderBounds(Vector(-48, -48, -48), Vector(48, 48, 48))
end

function ENT:Draw()
    self:DrawTranslucent()
end

function ENT:DrawTranslucent()
    local kind = self:GetProjKind()
    local st = PROJ_STYLE[kind] or PROJ_STYLE[1]
    local pos = self:GetPos()
    local t = CurTime()
    local pulse = 1.0 + math.sin(t * 16 + self:EntIndex()) * 0.14

    if st.solid then
        render.SetMaterial(CoreMat)
        render.SetColorModulation(st.col.r / 255, st.col.g / 255, st.col.b / 255)
        render.DrawSphere(pos, st.sz * 0.34 * pulse, 10, 8, st.col)
        render.SetColorModulation(1, 1, 1)
    elseif st.blade then
        -- Glowing emerald-gold razor feather dagger silhouette!
        local fwd = self:GetForward()
        render.SetMaterial(GlowMat)
        render.DrawBeam(pos - fwd * 22, pos + fwd * 14, 12, 0, 1, st.col)
        render.DrawSprite(pos, st.sz * pulse, st.sz * pulse, st.core)
    else
        render.SetMaterial(GlowMat)
        render.DrawSprite(pos, st.sz * 1.35 * pulse, st.sz * 1.35 * pulse, st.col)
        render.DrawSprite(pos, st.sz * 0.62 * pulse, st.sz * 0.62 * pulse, st.core)
    end
end
