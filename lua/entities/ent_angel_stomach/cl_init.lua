include("shared.lua")

-- ============================================================================
-- ANGEL'S CUSTOM ANATOMICAL J-SHAPED HUMAN-STYLE STOMACH INTERIOR
--   • Classic curved J-shaped human stomach anatomy:
--       1. Esophagus / Cardia entrance chute curving down from upper-left
--       2. Domed upper Fundus vaulting overhead
--       3. Broad curved Greater Curvature & concave Lesser Curvature (Corpus)
--       4. Longitudinal wavy mucosal rugae folds sculpted along the walls
--       5. Tapering Pyloric Antrum curving right into the Pyloric Sphincter
--       6. Warm translucent rosy-amber gastric fluid pool with rising bubbles
--   • Strictly visible ONLY to players currently inside THIS stomach!
-- ============================================================================

local StomachWallMat = CreateMaterial("tbmg_angel_stomach_mucosa_v1", "UnlitGeneric", {
    ["$basetexture"] = "color/white",
    ["$vertexcolor"] = "1",
    ["$nocull"]      = "1",
})

local StomachFluidMat = CreateMaterial("tbmg_angel_stomach_fluid_v1", "UnlitGeneric", {
    ["$basetexture"] = "color/white",
    ["$vertexcolor"] = "1",
    ["$vertexalpha"] = "1",
    ["$translucent"] = "1",
    ["$nocull"]      = "1",
})

local BubbleMat = Material("sprites/light_glow02_add")

local MUCOSA_RIDGE = { 222, 118, 134 } -- Warm healthy rosy-pink mucosa ridge
local MUCOSA_VAL   = { 134,  48,  66 } -- Deep crimson-rose fold valley
local MUCOSA_SPH   = { 172,  66,  86 } -- Esophageal & pyloric sphincter rings
local FLUID_COL    = { 218, 142, 112 } -- Warm rosy-amber gastric pool

local function MixC(a, b, t)
    t = math.Clamp(t, 0, 1)
    return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t }
end

local STOMACH_MESH       = nil
local STOMACH_FLUID_MESH = nil

-- Build the anatomical J-shaped curved human stomach interior shell ONCE!
local function EnsureAngelStomachMeshes()
    if STOMACH_MESH and STOMACH_FLUID_MESH then
        return STOMACH_MESH, STOMACH_FLUID_MESH
    end

    -- Anatomical J-curve centerline stations:
    --   Cardia/Esophagus (top-left) -> Fundus bulge -> Wide curved Corpus basin -> Pyloric Antrum -> Pyloric Sphincter (right)
    local stations = {
        { pos = Vector(-105, -18, 245), rx =  24, ry =  24, rugae = 1.6, isSph = true  }, -- Upper Esophagus chute
        { pos = Vector(-102, -16, 204), rx =  34, ry =  32, rugae = 2.6, isSph = true  }, -- Cardia sphincter opening
        { pos = Vector(-112, -16, 152), rx =  92, ry =  86, rugae = 5.5, isSph = false }, -- Rounded Fundus upper dome
        { pos = Vector( -96, -12,  92), rx = 106, ry =  96, rugae = 6.8, isSph = false }, -- Upper Corpus (broad greater curve)
        { pos = Vector( -62, -10,  72), rx = 112, ry = 100, rugae = 7.5, isSph = false }, -- Mid-left Corpus
        { pos = Vector( -16,  -6,  66), rx = 114, ry = 100, rugae = 7.8, isSph = false }, -- Deep J-curve bottom basin (center)
        { pos = Vector(  36,   0,  66), rx = 110, ry =  96, rugae = 7.4, isSph = false }, -- Lower right Corpus
        { pos = Vector(  82,   8,  68), rx = 102, ry =  88, rugae = 6.5, isSph = false }, -- Beginning of Pyloric Antrum
        { pos = Vector( 122,  22,  74), rx =  74, ry =  64, rugae = 5.0, isSph = false }, -- Tapering Pyloric Antrum
        { pos = Vector( 150,  36,  79), rx =  40, ry =  36, rugae = 3.2, isSph = true  }, -- Pyloric Canal
        { pos = Vector( 168,  44,  82), rx =  14, ry =  14, rugae = 1.4, isSph = true  }, -- Closed Pyloric Sphincter ring!
    }

    local segs = 32
    local ringPts, ringCols = {}, {}
    local nSt = #stations

    for si = 1, nSt do
        local st = stations[si]
        local tang
        if si == 1 then
            tang = (stations[2].pos - stations[1].pos):GetNormalized()
        elseif si == nSt then
            tang = (stations[nSt].pos - stations[nSt - 1].pos):GetNormalized()
        else
            tang = (stations[si + 1].pos - stations[si - 1].pos):GetNormalized()
        end

        local ref = (math.abs(tang.y) < 0.85) and Vector(0, 1, 0) or Vector(1, 0, 0)
        local u1  = tang:Cross(ref):GetNormalized()
        local u2  = tang:Cross(u1):GetNormalized()

        ringPts[si], ringCols[si] = {}, {}
        for j = 0, segs do
            local ang = (j / segs) * math.pi * 2
            local ca, sa = math.cos(ang), math.sin(ang)

            -- Organic wavy longitudinal stomach rugae ridges!
            local rugaeWave = math.sin(ang * 10 + si * 0.48) * 0.65 + math.cos(ang * 16 - si * 0.35) * 0.35
            local rMod      = st.rugae * rugaeWave

            -- Slight greater-curvature asymmetry (lower outer belly bulges wider than inner lesser curve!)
            local rx = st.rx + rMod
            local ry = st.ry + rMod
            local pt = st.pos + u1 * (ca * rx) + u2 * (sa * ry)

            -- Keep floor cleanly flat-ish near walkable Z=-6 so the player stands solidly inside the J-curve!
            if pt.z < -8 and si >= 3 and si <= 9 then
                pt.z = -8 - (pt.z + 8) * 0.12
            end

            -- Smooth soft internal mucosa lighting + ridge/valley contrast
            local foldT = math.Clamp(rugaeWave * 0.5 + 0.5, 0, 1)
            local baseC = st.isSph and MixC(MUCOSA_VAL, MUCOSA_SPH, foldT) or MixC(MUCOSA_VAL, MUCOSA_RIDGE, foldT)
            -- Gentle top-center warmth & cozy depth darkening near floor and sphincter ends
            local endFade = (si <= 2 or si >= nSt - 1) and 0.62 or 1.0
            local zShade  = math.Clamp(0.62 + (pt.z / 210) * 0.42, 0.54, 1.05) * endFade
            local spec    = math.pow(foldT, 3.0) * 24

            ringPts[si][j] = pt
            ringCols[si][j] = {
                math.Clamp(math.floor(baseC[1] * zShade + spec), 0, 255),
                math.Clamp(math.floor(baseC[2] * zShade + spec * 0.7), 0, 255),
                math.Clamp(math.floor(baseC[3] * zShade + spec * 0.8), 0, 255),
            }
        end
    end

    local tris = {}
    local function PushTri(p1, c1, p2, c2, p3, c3)
        tris[#tris + 1] = { p1, c1, p2, c2, p3, c3 }
    end

    for si = 1, nSt - 1 do
        for j = 0, segs - 1 do
            local p1, c1 = ringPts[si][j],         ringCols[si][j]
            local p2, c2 = ringPts[si][j + 1],     ringCols[si][j + 1]
            local p3, c3 = ringPts[si + 1][j + 1], ringCols[si + 1][j + 1]
            local p4, c4 = ringPts[si + 1][j],     ringCols[si + 1][j]
            PushTri(p1, c1, p2, c2, p3, c3)
            PushTri(p1, c1, p3, c3, p4, c4)
        end
    end

    -- Seal both ends (dark closed Esophagus top & tight closed Pyloric Sphincter!)
    local topCtr = stations[1].pos + Vector(0, 0, 12)
    local darkEnd = { 62, 20, 30 }
    for j = 0, segs - 1 do
        PushTri(topCtr, darkEnd, ringPts[1][j + 1], ringCols[1][j + 1], ringPts[1][j], ringCols[1][j])
    end
    local botCtr = stations[nSt].pos + Vector(10, 4, 2)
    for j = 0, segs - 1 do
        PushTri(botCtr, darkEnd, ringPts[nSt][j], ringCols[nSt][j], ringPts[nSt][j + 1], ringCols[nSt][j + 1])
    end

    STOMACH_MESH = Mesh()
    mesh.Begin(STOMACH_MESH, MATERIAL_TRIANGLES, #tris)
    for i = 1, #tris do
        local t = tris[i]
        mesh.Position(t[1]) mesh.TexCoord(0, 0, 0) mesh.Color(t[2][1], t[2][2], t[2][3], 255) mesh.AdvanceVertex()
        mesh.Position(t[3]) mesh.TexCoord(0, 1, 0) mesh.Color(t[4][1], t[4][2], t[4][3], 255) mesh.AdvanceVertex()
        mesh.Position(t[5]) mesh.TexCoord(0, 1, 1) mesh.Color(t[6][1], t[6][2], t[6][3], 255) mesh.AdvanceVertex()
    end
    mesh.End()

    -- Build translucent curved gastric liquid surface resting gently on the lower J-basin floor!
    local fSegs = 28
    local fCtr  = Vector(6, -4, 9)
    STOMACH_FLUID_MESH = Mesh()
    mesh.Begin(STOMACH_FLUID_MESH, MATERIAL_TRIANGLES, fSegs)
    for i = 0, fSegs - 1 do
        local a1 = (i / fSegs) * math.pi * 2
        local a2 = ((i + 1) / fSegs) * math.pi * 2
        local p1 = fCtr + Vector(math.cos(a1) * 138, math.sin(a1) * 98, 0)
        local p2 = fCtr + Vector(math.cos(a2) * 138, math.sin(a2) * 98, 0)
        mesh.Position(fCtr) mesh.TexCoord(0, 0.5, 0.5) mesh.Color(FLUID_COL[1], FLUID_COL[2], FLUID_COL[3], 115) mesh.AdvanceVertex()
        mesh.Position(p1)   mesh.TexCoord(0, 0, 1)     mesh.Color(156, 78, 86, 95) mesh.AdvanceVertex()
        mesh.Position(p2)   mesh.TexCoord(0, 1, 1)     mesh.Color(156, 78, 86, 95) mesh.AdvanceVertex()
    end
    mesh.End()

    return STOMACH_MESH, STOMACH_FLUID_MESH
end

function ENT:Initialize()
    self:SetRenderBounds(Vector(-260, -220, -40), Vector(260, 220, 290))
    self.Bubbles = {}
    for i = 1, 24 do
        self.Bubbles[i] = {
            x     = math.Rand(-95, 105),
            y     = math.Rand(-62, 62),
            phase = math.Rand(0, 10),
            speed = math.Rand(0.6, 1.3),
            size  = math.Rand(4.0, 9.0),
        }
    end
end

function ENT:IsLocalPlayerInside()
    local lp = LocalPlayer()
    if not IsValid(lp) or not lp:GetNWBool("BG_Swallowed", false) then return false end
    return lp:GetNWEntity("BG_ActiveStomach", NULL) == self
end

function ENT:Think()
    if not self:IsLocalPlayerInside() then return end
    local dlight = DynamicLight(self:EntIndex() + 9400)
    if dlight then
        local now = CurTime()
        local chewing = self:GetIsChewing()
        local pulse = chewing and (1.18 + math.sin(now * 12) * 0.20) or (0.98 + math.sin(now * 2.0) * 0.10)
        dlight.pos        = self:GetPos() + Vector(0, -6, 86)
        dlight.r          = math.Clamp(math.floor(225 * pulse), 130, 255)
        dlight.g          = math.Clamp(math.floor(108 * pulse),  60, 160)
        dlight.b          = math.Clamp(math.floor(118 * pulse),  65, 175)
        dlight.brightness = 2.6
        dlight.Decay      = 1000
        dlight.Size       = 440
        dlight.DieTime    = now + 0.15
    end
end

function ENT:Draw()
    if not self:IsLocalPlayerInside() then return end

    local wallMesh, fluidMesh = EnsureAngelStomachMeshes()
    local now        = CurTime()
    local basePos    = self:GetPos()
    local chewing    = self:GetIsChewing()
    local convulsing = now < (self:GetConvulseEnd() or 0)

    -- Gentle living peristalsis breathing + convulsion squeeze when punched!
    local sqX = 1.0 + math.sin(now * 1.9) * 0.018
    local sqY = 1.0 + math.cos(now * 1.9) * 0.022
    local sqZ = 1.0 + math.sin(now * 1.9 + 1.0) * 0.014
    if chewing then
        sqX = 0.94 + math.sin(now * 11.0) * 0.045
        sqY = 0.92 + math.cos(now * 11.0) * 0.055
    elseif convulsing then
        sqX = 0.95 + math.sin(now * 26.0) * 0.048
        sqY = 0.94 + math.cos(now * 26.0) * 0.048
    end

    local mWall = Matrix()
    mWall:Translate(basePos)
    mWall:Scale(Vector(sqX, sqY, sqZ))
    render.SetColorModulation(1, 1, 1)
    render.SetMaterial(StomachWallMat)
    cam.PushModelMatrix(mWall)
        wallMesh:Draw()
    cam.PopModelMatrix()

    -- Soft rippling gastric fluid pool across the lower curved J-basin!
    local mFluid = Matrix()
    mFluid:Translate(basePos + Vector(0, 0, math.sin(now * 2.4) * 1.2))
    render.SetMaterial(StomachFluidMat)
    cam.PushModelMatrix(mFluid)
        fluidMesh:Draw()
    cam.PopModelMatrix()

    -- Warm gentle bubbling sparkles on the fluid surface
    render.SetMaterial(BubbleMat)
    for _, b in ipairs(self.Bubbles) do
        local cyc = (now * b.speed + b.phase) % 2.4
        local sz  = b.size * math.sin(math.Clamp(cyc / 1.4, 0, 1) * math.pi)
        if sz > 0.5 then
            local bPos = basePos + Vector(b.x, b.y, 10 + cyc * 1.6)
            render.DrawSprite(bPos, sz, sz, Color(255, 200, 195, 160))
        end
    end
end
