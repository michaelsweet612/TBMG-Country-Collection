include("shared.lua")

local MatGlow = Material("sprites/light_glow02_add")
local ReaderMat = CreateMaterial("tbmg_keyreader_sculpt_v1", "UnlitGeneric", {
    ["$basetexture"] = "color/white",
    ["$vertexcolor"] = "1",
    ["$nocull"]      = "1",
})

local MESH = nil
local function EnsureReaderMesh()
    if MESH then return MESH end
    local PAL = {
        housing = {  34,  38,  46 }, -- Matte anodized aluminum wall mount
        slot    = {  12,  14,  18 }, -- Deep vertical keycard swipe slot groove
        bezel   = {  54,  62,  74 }, -- Machined front bevel face
        stripe  = { 196,  38,  42 }, -- Bank security accent line
        gold    = { 228, 184,  58 }, -- Card icon emblem
    }
    local KEY_DIR = Vector(0.45, 0.45, 0.76):GetNormalized()
    local tris = {}
    local function AddBox(x0, x1, y0, y1, z0, z1, col)
        local function q(p1, p2, p3, p4, n)
            local mul = 0.50 + math.Clamp(n:Dot(KEY_DIR) * 0.5 + 0.5, 0, 1) * 0.55
            local r = math.Clamp(math.floor(col[1] * mul), 0, 255)
            local g = math.Clamp(math.floor(col[2] * mul), 0, 255)
            local b = math.Clamp(math.floor(col[3] * mul), 0, 255)
            tris[#tris + 1] = { p1, n, r, g, b, 255, p2, n, r, g, b, 255, p3, n, r, g, b, 255 }
            tris[#tris + 1] = { p1, n, r, g, b, 255, p3, n, r, g, b, 255, p4, n, r, g, b, 255 }
        end
        local p000, p100 = Vector(x0, y0, z0), Vector(x1, y0, z0)
        local p110, p010 = Vector(x1, y1, z0), Vector(x0, y1, z0)
        local p001, p101 = Vector(x0, y0, z1), Vector(x1, y0, z1)
        local p111, p011 = Vector(x1, y1, z1), Vector(x0, y1, z1)
        q(p001, p101, p111, p011, Vector( 0,  0,  1))
        q(p010, p110, p100, p000, Vector( 0,  0, -1))
        q(p100, p110, p111, p101, Vector( 1,  0,  0))
        q(p010, p000, p001, p011, Vector(-1,  0,  0))
        q(p010, p011, p111, p110, Vector( 0,  1,  0))
        q(p100, p101, p001, p000, Vector( 0, -1,  0))
    end

    -- Wall-mounted card reader (+X points out from wall toward player)
    AddBox(0.0, 2.2, -4.4, 4.4, -7.2, 7.2, PAL.housing)
    AddBox(2.0, 2.7, -3.8, 1.4, -6.4, 6.4, PAL.bezel)
    -- Vertical keycard swipe groove on right side
    AddBox(1.8, 3.2,  1.6, 2.6, -6.6, 6.6, PAL.slot)
    AddBox(2.0, 3.1,  2.6, 3.8, -6.4, 6.4, PAL.bezel)
    -- Security stripe & gold tap card icon
    AddBox(2.6, 2.9, -3.4, 1.0,  2.6, 3.4, PAL.stripe)
    AddBox(2.6, 2.9, -2.6, 0.2, -3.8, -0.8, PAL.gold)

    local m = Mesh()
    mesh.Begin(m, MATERIAL_TRIANGLES, #tris)
    for i = 1, #tris do
        local t = tris[i]
        mesh.Position(t[1])  mesh.Normal(t[2])  mesh.TexCoord(0, 0, 0) mesh.Color(t[3],  t[4],  t[5],  t[6])  mesh.AdvanceVertex()
        mesh.Position(t[7])  mesh.Normal(t[8])  mesh.TexCoord(0, 1, 0) mesh.Color(t[9],  t[10], t[11], t[12]) mesh.AdvanceVertex()
        mesh.Position(t[13]) mesh.Normal(t[14]) mesh.TexCoord(0, 1, 1) mesh.Color(t[15], t[16], t[17], t[18]) mesh.AdvanceVertex()
    end
    mesh.End()
    MESH = m
    return MESH
end

function ENT:Draw()
    local meshObj = EnsureReaderMesh()
    if meshObj then
        local m = Matrix()
        m:Translate(self:GetPos())
        m:Rotate(self:GetAngles())
        render.SetMaterial(ReaderMat)
        render.SetColorModulation(1, 1, 1)
        cam.PushModelMatrix(m)
            meshObj:Draw()
        cam.PopModelMatrix()
    end

    local unlocked = self:GetNWBool("TBMG_ReaderUnlocked", false)
    local denied   = self:GetNWBool("TBMG_ReaderDenied", false)
    local flash    = CurTime() < self:GetNWFloat("TBMG_ReaderFlashUntil", 0)

    local col = unlocked and Color(65, 255, 130, 245) or Color(255, 45, 38, 245)
    if denied and flash and math.sin(CurTime() * 32) < 0 then
        col = Color(255, 180, 45, 245)
    end

    local ledPos = self:LocalToWorld(Vector(3.1, -1.2, 4.8))
    render.SetMaterial(MatGlow)
    render.DrawSprite(ledPos, flash and 18 or 12, flash and 18 or 12, col)
    render.DrawSprite(ledPos, 5, 5, Color(255, 255, 255, 240))
end
