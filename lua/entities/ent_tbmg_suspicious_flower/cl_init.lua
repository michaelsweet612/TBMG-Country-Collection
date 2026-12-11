include("shared.lua")

-- ============================================================================
-- TBMG SUSPICIOUS FLOWER — SCULPTED ORGANIC IMESH RENDERER
--   • Replaces flat black squished spheres & beaded stem with crisp GPU-cached
--     organic meshes (`UnlitGeneric` + `$vertexcolor` + `$nocull`):
--     1. Sculpted emerald-green base bulb + 6 arched tapered rosette leaves.
--     2. Continuous smooth 8-sided Bezier green vine stalk (zero gaps/beads!).
--     3. Green sepal calyx + 7 sculpted cupped pink-rose petals & golden pollen
--        dome when disguised -> fierce crimson jagged petals framing snapping
--        barnacle jaws when transformed!
-- ============================================================================

local FlowerMat = CreateMaterial("tbmg_suspicious_flower_v2", "UnlitGeneric", {
    ["$basetexture"] = "color/white",
    ["$vertexcolor"] = 1,
    ["$nocull"]      = 1,
})

local TONGUE_BONES = {
    "Barnacle.tongue1", "Barnacle.tongue2", "Barnacle.tongue3", "Barnacle.tongue4",
    "Barnacle.tongue5", "Barnacle.tongue6", "Barnacle.tongue7", "Barnacle.tongue8",
}

local FSTATE_COIL    = 2
local FSTATE_LUNGE   = 3
local FSTATE_RETRACT = 4

local SUN_DIR  = Vector(0.45, 0.30, 0.84):GetNormalized()
local FILL_DIR = Vector(-0.52, -0.34, 0.44):GetNormalized()

local MESH_BASE_ROSETTE = nil
local MESH_CALYX        = nil
local MESH_PETALS_CUTE  = nil
local MESH_PETALS_FIERCE = nil
local MESH_CORE         = nil
local MESHES_BUILT      = false

local _matWork = Matrix()
local _vecScl  = Vector(1, 1, 1)
local _angWork = Angle(0, 0, 0)

local function EvalBezier(p0, p1, p2, t)
    local u = 1 - t
    return p0 * (u * u) + p1 * (2 * u * t) + p2 * (t * t)
end

local function PushTri(p0, c0, p1, c1, p2, c2)
    mesh.Position(p0) mesh.Color(c0[1], c0[2], c0[3], 255) mesh.AdvanceVertex()
    mesh.Position(p1) mesh.Color(c1[1], c1[2], c1[3], 255) mesh.AdvanceVertex()
    mesh.Position(p2) mesh.Color(c2[1], c2[2], c2[3], 255) mesh.AdvanceVertex()
end

local function ShadeFloral(nx, ny, nz, r, g, b, specAmt)
    local ndotl = nx * SUN_DIR.x + ny * SUN_DIR.y + nz * SUN_DIR.z
    local wrap  = math.Clamp(ndotl * 0.42 + 0.64, 0.32, 1.12)
    local fill  = math.max(0, nx * FILL_DIR.x + ny * FILL_DIR.y + nz * FILL_DIR.z) * 0.18
    local spec  = math.pow(math.max(0, ndotl), 10) * (specAmt or 0.10)
    local shade = wrap + fill
    return {
        math.Clamp(math.floor((r * shade + spec) * 255), 0, 255),
        math.Clamp(math.floor((g * shade + spec) * 255), 0, 255),
        math.Clamp(math.floor((b * shade + spec * 0.85) * 255), 0, 255),
    }
end

-- 1. Rooted Green Stem Bulb + 6 Sculpted Arched Rosette Leaves (baseScale = 1.0 unit size)
local function BuildBaseRosetteMesh()
    local bulbU, bulbV = 12, 5
    local leafCount    = 6
    local leafV, leafU = 6, 2 -- 2 columns across leaf width (left edge -> midrib -> right edge)
    local totalTris    = bulbU * bulbV * 2 + leafCount * leafV * leafU * 2

    local m = Mesh(FlowerMat)
    mesh.Begin(m, MATERIAL_TRIANGLES, totalTris)

    -- A. Plump rooted green bulb mound (z = 0..7.5, r = 9.5 -> 3.0)
    local bP, bC = {}, {}
    for iv = 0, bulbV do
        local v   = iv / bulbV
        local phi = v * math.pi * 0.5
        local rad = math.cos(phi) * 9.0 + 1.4
        local z   = math.sin(phi) * 7.2
        bP[iv], bC[iv] = {}, {}
        for iu = 0, bulbU do
            local a = (iu / bulbU) * math.pi * 2
            local ca, sa = math.cos(a), math.sin(a)
            local r = Lerp(v, 0.16, 0.28)
            local g = Lerp(v, 0.42, 0.68)
            local b = Lerp(v, 0.12, 0.18)
            bP[iv][iu] = Vector(ca * rad, sa * rad, z)
            bC[iv][iu] = ShadeFloral(ca * math.cos(phi), sa * math.cos(phi), math.sin(phi) + 0.25, r, g, b, 0.08)
        end
    end
    for iv = 0, bulbV - 1 do
        for iu = 0, bulbU - 1 do
            PushTri(bP[iv][iu], bC[iv][iu], bP[iv][iu + 1], bC[iv][iu + 1], bP[iv + 1][iu + 1], bC[iv + 1][iu + 1])
            PushTri(bP[iv][iu], bC[iv][iu], bP[iv + 1][iu + 1], bC[iv + 1][iu + 1], bP[iv + 1][iu], bC[iv + 1][iu])
        end
    end

    -- B. 6 Sculpted Broad Arched Leaves with Crisp Lighter Lime Midrib!
    for li = 0, leafCount - 1 do
        local la     = (li / leafCount) * math.pi * 2 + 0.26
        local ca, sa = math.cos(la), math.sin(la)
        local tx, ty = -sa, ca
        local lP, lC = {}, {}

        for iv = 0, leafV do
            local v = iv / leafV -- 0 = stem root, 1 = pointed arched tip
            local dist = 4.5 + v * 22.0
            local zArch = 2.8 + math.sin(v * math.pi * 0.86) * 7.6 - v * v * 3.4
            -- Broad lush teardrop leaf blade tapering to a crisp tip
            local halfW = math.sin(math.pow(v, 0.72) * math.pi) * 7.4
            if v == 0 then halfW = 2.2 end
            if v == 1 then halfW = 0.2 end

            lP[iv], lC[iv] = {}, {}
            for iu = 0, leafU do
                local u   = iu - 1 -- -1 (left edge), 0 (central vein), +1 (right edge)
                local cup = (1 - u * u) * -1.4 -- Gentle upward V-trough fold along leaf midrib
                local px  = ca * dist + tx * (u * halfW)
                local py  = sa * dist + ty * (u * halfW)
                local pz  = math.max(0.6, zArch + cup)

                local isRib = (iu == 1)
                local r = isRib and Lerp(v, 0.34, 0.46) or Lerp(v, 0.18, 0.28)
                local g = isRib and Lerp(v, 0.76, 0.86) or Lerp(v, 0.56, 0.74)
                local b = isRib and Lerp(v, 0.20, 0.24) or Lerp(v, 0.14, 0.20)

                local nx = ca * 0.22 + tx * (u * 0.35)
                local ny = sa * 0.22 + ty * (u * 0.35)
                local nz = 0.90
                lP[iv][iu] = Vector(px, py, pz)
                lC[iv][iu] = ShadeFloral(nx, ny, nz, r, g, b, 0.12)
            end
        end

        for iv = 0, leafV - 1 do
            for iu = 0, leafU - 1 do
                PushTri(lP[iv][iu], lC[iv][iu], lP[iv][iu + 1], lC[iv][iu + 1], lP[iv + 1][iu + 1], lC[iv + 1][iu + 1])
                PushTri(lP[iv][iu], lC[iv][iu], lP[iv + 1][iu + 1], lC[iv + 1][iu + 1], lP[iv + 1][iu], lC[iv + 1][iu])
            end
        end
    end

    mesh.End()
    return m
end

-- 2. Green Sepal Calyx Cup Behind the Flower Bloom (bloom-local: +X = forward, Y/Z = radial)
local function BuildCalyxMesh()
    local count = 6
    local vSegs = 4
    local uSegs = 2
    local m = Mesh(FlowerMat)
    mesh.Begin(m, MATERIAL_TRIANGLES, count * vSegs * uSegs * 2)

    for si = 0, count - 1 do
        local a      = (si / count) * math.pi * 2 + 0.52
        local cy, cz = math.cos(a), math.sin(a)
        local ty, tz = -cz, cy
        local pG, cG = {}, {}

        for iv = 0, vSegs do
            local v     = iv / vSegs
            local xPos  = Lerp(v, -3.5, 1.2) - v * v * 1.4
            local rad   = 2.0 + v * 7.8
            local halfW = math.sin(math.pow(v, 0.65) * math.pi) * 2.8
            if v == 0 then halfW = 1.2 end
            if v == 1 then halfW = 0.15 end

            pG[iv], cG[iv] = {}, {}
            for iu = 0, uSegs do
                local u  = iu - 1
                local py = cy * rad + ty * (u * halfW)
                local pz = cz * rad + tz * (u * halfW)
                local px = xPos + (1 - u * u) * 0.6
                pG[iv][iu] = Vector(px, py, pz)
                cG[iv][iu] = ShadeFloral(-0.35, cy * 0.85, cz * 0.85, Lerp(v, 0.16, 0.28), Lerp(v, 0.48, 0.72), Lerp(v, 0.14, 0.20), 0.08)
            end
        end

        for iv = 0, vSegs - 1 do
            for iu = 0, uSegs - 1 do
                PushTri(pG[iv][iu], cG[iv][iu], pG[iv][iu + 1], cG[iv][iu + 1], pG[iv + 1][iu + 1], cG[iv + 1][iu + 1])
                PushTri(pG[iv][iu], cG[iv][iu], pG[iv + 1][iu + 1], cG[iv + 1][iu + 1], pG[iv + 1][iu], cG[iv + 1][iu])
            end
        end
    end

    mesh.End()
    return m
end

-- 3. Sculpted 7-Petal Flower Crown (Cute Pink-Rose Bloom OR Fierce Crimson Predatory Collar!)
--    Bloom-local space: +X = facing out of flower center, Y/Z = petal ring plane.
local function BuildPetalRingMesh(isFierce)
    local petalCount = 7
    local vSegs      = 6
    local uSegs      = 4
    local m = Mesh(FlowerMat)
    mesh.Begin(m, MATERIAL_TRIANGLES, petalCount * vSegs * uSegs * 2)

    for pi = 0, petalCount - 1 do
        local a      = (pi / petalCount) * math.pi * 2
        local cy, cz = math.cos(a), math.sin(a)
        local ty, tz = -cz, cy
        local pG, cG = {}, {}

        for iv = 0, vSegs do
            local v = iv / vSegs -- 0 = inner flower throat, 1 = petal tip
            local rad, xPos, halfW
            if not isFierce then
                -- Cute lush cupped hibiscus/daisy petals (~14u outer radius)
                rad   = 3.4 + v * 11.4
                xPos  = math.sin(v * math.pi * 0.78) * 3.2 - v * v * 1.4
                halfW = math.sin(math.pow(v, 0.62) * math.pi) * 4.9
                if v == 0 then halfW = 1.6 end
                if v == 1 then halfW = 0.6 end
            else
                -- Fierce giant sweeping pointed crimson monster petals framing the jaws!
                rad   = 11.0 + v * 28.0
                xPos  = -3.0 + math.sin(v * math.pi * 0.65) * 7.5 - v * v * 11.5
                halfW = math.sin(math.pow(v, 0.58) * math.pi) * 11.2
                if v == 0 then halfW = 4.2 end
                if v == 1 then halfW = 0.3 end
            end

            pG[iv], cG[iv] = {}, {}
            for iu = 0, uSegs do
                local u   = (iu / uSegs) * 2 - 1 -- -1..+1 across petal width
                local cup = (1 - u * u) * (isFierce and -2.4 or -1.1)
                local px  = xPos + cup
                local py  = cy * rad + ty * (u * halfW)
                local pz  = cz * rad + tz * (u * halfW)

                local r, g, b
                if not isFierce then
                    -- Warm sunny cream throat -> rich rosy pink -> soft pastel pink petal tips!
                    local midVein = 1.0 - math.abs(u)
                    if v < 0.25 then
                        local t = v / 0.25
                        r = Lerp(t, 1.00, 0.98)
                        g = Lerp(t, 0.78, 0.34)
                        b = Lerp(t, 0.38, 0.56)
                    else
                        local t = (v - 0.25) / 0.75
                        r = Lerp(t, 0.96, 1.00)
                        g = Lerp(t, 0.30, 0.56) + midVein * 0.06
                        b = Lerp(t, 0.52, 0.72) + midVein * 0.05
                    end
                else
                    -- Deep blood-crimson base -> scarlet petals with bright pale-pink central ribs!
                    local midVein = math.pow(math.max(0, 1.0 - math.abs(u) * 2.2), 2)
                    r = Lerp(v, 0.62, 0.90) + midVein * 0.10
                    g = Lerp(v, 0.06, 0.14) + midVein * 0.24
                    b = Lerp(v, 0.10, 0.18) + midVein * 0.20
                end

                local nx = 0.78
                local ny = cy * 0.45 + ty * (u * 0.32)
                local nz = cz * 0.45 + tz * (u * 0.32)
                pG[iv][iu] = Vector(px, py, pz)
                cG[iv][iu] = ShadeFloral(nx, ny, nz, math.Clamp(r, 0, 1), math.Clamp(g, 0, 1), math.Clamp(b, 0, 1), 0.14)
            end
        end

        for iv = 0, vSegs - 1 do
            for iu = 0, uSegs - 1 do
                PushTri(pG[iv][iu], cG[iv][iu], pG[iv][iu + 1], cG[iv][iu + 1], pG[iv + 1][iu + 1], cG[iv + 1][iu + 1])
                PushTri(pG[iv][iu], cG[iv][iu], pG[iv + 1][iu + 1], cG[iv + 1][iu + 1], pG[iv + 1][iu], cG[iv + 1][iu])
            end
        end
    end

    mesh.End()
    return m
end

-- 4. Plump Sunny-Golden Flower Center Pollen Dome (bloom-local: +X = forward)
local function BuildCoreMesh()
    local uSegs, vSegs = 14, 6
    local pG, cG = {}, {}

    for iv = 0, vSegs do
        local v   = iv / vSegs
        local phi = v * math.pi * 0.5
        local rad = math.cos(phi) * 4.8
        local x   = math.sin(phi) * 3.6 + 0.4
        pG[iv], cG[iv] = {}, {}

        for iu = 0, uSegs do
            local a      = (iu / uSegs) * math.pi * 2
            local cy, cz = math.cos(a), math.sin(a)
            local bump   = math.sin(a * 7.0 + v * 5.0) * 0.04
            local r = math.Clamp(Lerp(v, 0.94, 1.00) + bump, 0, 1)
            local g = math.Clamp(Lerp(v, 0.58, 0.88) + bump, 0, 1)
            local b = math.Clamp(Lerp(v, 0.08, 0.18), 0, 1)

            pG[iv][iu] = Vector(x, cy * rad, cz * rad)
            cG[iv][iu] = ShadeFloral(math.sin(phi) + 0.35, cy * math.cos(phi), cz * math.cos(phi), r, g, b, 0.16)
        end
    end

    local m = Mesh(FlowerMat)
    mesh.Begin(m, MATERIAL_TRIANGLES, uSegs * vSegs * 2)
    for iv = 0, vSegs - 1 do
        for iu = 0, uSegs - 1 do
            PushTri(pG[iv][iu], cG[iv][iu], pG[iv][iu + 1], cG[iv][iu + 1], pG[iv + 1][iu + 1], cG[iv + 1][iu + 1])
            PushTri(pG[iv][iu], cG[iv][iu], pG[iv + 1][iu + 1], cG[iv + 1][iu + 1], pG[iv + 1][iu], cG[iv + 1][iu])
        end
    end
    mesh.End()
    return m
end

local function EnsureMeshes()
    if MESHES_BUILT then return end
    MESHES_BUILT       = true
    MESH_BASE_ROSETTE  = BuildBaseRosetteMesh()
    MESH_CALYX         = BuildCalyxMesh()
    MESH_PETALS_CUTE   = BuildPetalRingMesh(false)
    MESH_PETALS_FIERCE = BuildPetalRingMesh(true)
    MESH_CORE          = BuildCoreMesh()
end

-- Continuous Smooth 8-Sided Curved Green Vine Stalk (ZERO disconnected beads!)
local STEM_SEGS  = 10
local STEM_SIDES = 8
local _stemRings = {}
local _stemCols  = {}
for iv = 0, STEM_SEGS do
    _stemRings[iv] = {}
    _stemCols[iv]  = {}
    for iu = 0, STEM_SIDES do
        _stemRings[iv][iu] = Vector(0, 0, 0)
        _stemCols[iv][iu]  = { 80, 180, 60 }
    end
end

local function DrawFlowerStem(p0, p1, p2, tf, lum)
    local rBase = Lerp(tf, 2.1, 9.6)
    local rTip  = Lerp(tf, 1.5, 6.8)

    for iv = 0, STEM_SEGS do
        local t = iv / STEM_SEGS
        local u = 1 - t
        local cx = p0.x * u * u + p1.x * 2 * u * t + p2.x * t * t
        local cy = p0.y * u * u + p1.y * 2 * u * t + p2.y * t * t
        local cz = p0.z * u * u + p1.z * 2 * u * t + p2.z * t * t

        local tx = (p1.x - p0.x) * 2 * u + (p2.x - p1.x) * 2 * t
        local ty = (p1.y - p0.y) * 2 * u + (p2.y - p1.y) * 2 * t
        local tz = (p1.z - p0.z) * 2 * u + (p2.z - p1.z) * 2 * t
        local tl = math.sqrt(tx * tx + ty * ty + tz * tz)
        if tl < 0.001 then tx, ty, tz = 0, 0, 1 else tx, ty, tz = tx / tl, ty / tl, tz / tl end

        -- Orthogonal frame around tangent
        local rx, ry, rz
        if math.abs(tz) > 0.92 then
            rx, ry, rz = 1, 0, 0
        else
            rx, ry, rz = -ty, tx, 0
            local rl = math.sqrt(rx * rx + ry * ry)
            rx, ry = rx / rl, ry / rl
        end
        local fx = ry * tz - rz * ty
        local fy = rz * tx - rx * tz
        local fz = rx * ty - ry * tx

        local rad = Lerp(t, rBase, rTip)
        for iu = 0, STEM_SIDES do
            local a = (iu / STEM_SIDES) * math.pi * 2
            local ca, sa = math.cos(a), math.sin(a)
            local nx = rx * ca + fx * sa
            local ny = ry * ca + fy * sa
            local nz = rz * ca + fz * sa

            local pt = _stemRings[iv][iu]
            pt.x = cx + nx * rad
            pt.y = cy + ny * rad
            pt.z = cz + nz * rad

            local ndotl = nx * SUN_DIR.x + ny * SUN_DIR.y + nz * SUN_DIR.z
            local wrap  = math.Clamp(ndotl * 0.42 + 0.62, 0.30, 1.08) * lum
            local ridge = (iu % 2 == 0) and 1.05 or 0.90
            local col   = _stemCols[iv][iu]
            col[1] = math.Clamp(math.floor(Lerp(t, 0.18, 0.28) * wrap * ridge * 255), 0, 255)
            col[2] = math.Clamp(math.floor(Lerp(t, 0.54, 0.76) * wrap * ridge * 255), 0, 255)
            col[3] = math.Clamp(math.floor(Lerp(t, 0.14, 0.22) * wrap * ridge * 255), 0, 255)
        end
    end

    mesh.Begin(MATERIAL_TRIANGLES, STEM_SEGS * STEM_SIDES * 2)
    for iv = 0, STEM_SEGS - 1 do
        for iu = 0, STEM_SIDES - 1 do
            PushTri(_stemRings[iv][iu], _stemCols[iv][iu], _stemRings[iv][iu + 1], _stemCols[iv][iu + 1], _stemRings[iv + 1][iu + 1], _stemCols[iv + 1][iu + 1])
            PushTri(_stemRings[iv][iu], _stemCols[iv][iu], _stemRings[iv + 1][iu + 1], _stemCols[iv + 1][iu + 1], _stemRings[iv + 1][iu], _stemCols[iv + 1][iu])
        end
    end
    mesh.End()
end

local function DrawMeshXform(m, pos, ang, sx, sy, sz)
    if not m then return end
    _matWork:Identity()
    _matWork:SetTranslation(pos)
    _matWork:SetAngles(ang)
    _vecScl.x, _vecScl.y, _vecScl.z = sx, sy, sz
    _matWork:Scale(_vecScl)
    cam.PushModelMatrix(_matWork)
        m:Draw()
    cam.PopModelMatrix()
end

function ENT:Initialize()
    self:SetRenderBounds(Vector(-260, -260, -16), Vector(260, 260, 240))
    self.HeadModel      = nil
    self.NextLightCheck = 0
    self.CachedAmbLum   = 1.0
end

function ENT:OnRemove()
    if IsValid(self.HeadModel) then self.HeadModel:Remove() end
end

function ENT:EnsureHeadModel()
    if not IsValid(self.HeadModel) then
        self.HeadModel = ClientsideModel("models/barnacle.mdl", RENDERGROUP_OPAQUE)
        if IsValid(self.HeadModel) then
            self.HeadModel:SetNoDraw(true)
            for _, bName in ipairs(TONGUE_BONES) do
                local b = self.HeadModel:LookupBone(bName)
                if b then self.HeadModel:ManipulateBoneScale(b, Vector(0, 0, 0)) end
            end
        end
    end
end

function ENT:Draw()
    EnsureMeshes()

    local now  = CurTime()
    local pos  = self:GetPos()
    local tf   = math.Clamp(self:GetTransformFrac(), 0, 1)
    local yaw  = self:GetAimYaw()
    local radY = math.rad(yaw)
    local fwd  = Vector(math.cos(radY), math.sin(radY), 0)
    local sway = math.sin(now * 2.1 + self:EntIndex()) * 2.4

    if now >= (self.NextLightCheck or 0) then
        self.NextLightCheck = now + 0.15
        local lc = render.GetLightColor(pos + Vector(0, 0, 24))
        self.CachedAmbLum = math.Clamp(math.max(lc.x, lc.y, lc.z) * 1.15 + 0.56, 0.58, 1.08)
    end
    local lum = self.CachedAmbLum or 1.0

    -- Compute stem curve & head aim
    local stemBase = pos + Vector(0, 0, 3)
    local stemCtrl = pos - fwd * Lerp(tf, -2, 18) + Vector(0, 0, Lerp(tf, 16, 105))
    local stemTip  = pos + fwd * Lerp(tf, 3.5, 46) + Vector(sway * (1 - tf), 0, Lerp(tf, 27, 128))
    local aimDir   = (fwd * 0.92 + Vector(0, 0, -0.32)):GetNormalized()

    local st      = self:GetPlantState()
    local elapsed = now - (self:GetStateStart() or now)
    if tf > 0.5 then
        local strike = self:GetStrikeTargetPos()
        if st == FSTATE_COIL then
            local t = math.Clamp(elapsed / 0.36, 0, 1)
            stemTip = pos - fwd * (24 * t) + Vector(0, 0, 126 - 14 * t)
            aimDir  = (strike - stemTip):GetNormalized()
        elseif st == FSTATE_LUNGE then
            local t = math.Clamp(elapsed / 0.24, 0, 1)
            stemTip = LerpVector(t, pos - fwd * 12 + Vector(0, 0, 112), strike - (strike - pos):GetNormalized() * 22)
            aimDir  = (strike - stemTip):GetNormalized()
        elseif st == FSTATE_RETRACT then
            local t = math.Clamp(elapsed / 0.42, 0, 1)
            stemTip = LerpVector(t, strike - (strike - pos):GetNormalized() * 22, pos + fwd * 46 + Vector(0, 0, 128))
            aimDir  = (strike - stemTip):GetNormalized()
        end
    end

    render.SetMaterial(FlowerMat)
    render.SetColorModulation(lum, lum, lum)

    -- 1. Sculpted Emerald-Green Base Bulb + 6 Arched Rosette Leaves
    local baseScale = Lerp(tf, 0.62, 1.48)
    _angWork.p, _angWork.y, _angWork.r = 0, yaw + sway * 0.6, 0
    DrawMeshXform(MESH_BASE_ROSETTE, pos, _angWork, baseScale, baseScale, baseScale)

    -- 2. Seamless Continuous Curved Green Vine Stem
    DrawFlowerStem(stemBase, stemCtrl, stemTip, tf, lum)

    -- 3. Green Calyx + Sculpted Petals + Golden Center (or Fierce Crimson Collar + Snapping Jaws!)
    local bloomAng
    if tf < 0.2 then
        -- Friendly flower head tilted gently upward & slightly forward so the bloom faces the player!
        bloomAng = Angle(-52, yaw, sway * 1.4)
    else
        bloomAng = aimDir:Angle()
        bloomAng.r = math.sin(now * 2.2) * 5.0
    end

    local calyxScl = Lerp(tf, 1.0, 2.35)
    DrawMeshXform(MESH_CALYX, stemTip, bloomAng, calyxScl, calyxScl, calyxScl)

    if tf < 0.35 then
        local cuteScl = Lerp(tf / 0.35, 1.0, 1.38)
        DrawMeshXform(MESH_PETALS_CUTE, stemTip, bloomAng, cuteScl, cuteScl, cuteScl)
        local coreScl = Lerp(tf / 0.35, 1.0, 0.45)
        DrawMeshXform(MESH_CORE, stemTip, bloomAng, coreScl, coreScl, coreScl)
    else
        local monsterScl = Lerp((tf - 0.35) / 0.65, 0.58, 1.08)
        DrawMeshXform(MESH_PETALS_FIERCE, stemTip, bloomAng, monsterScl, monsterScl, monsterScl)
    end

    render.SetColorModulation(1, 1, 1)

    -- 4. Snapping Green Barnacle Monster Jaws emerging out of the crimson petals when transformed!
    if tf >= 0.25 then
        self:EnsureHeadModel()
        if IsValid(self.HeadModel) then
            render.MaterialOverride(nil)
            render.SetColorModulation(0.52, 0.86, 0.42)
            self.HeadModel:SetModelScale(Lerp(tf, 0.35, 1.75), 0)
            local headAng = Angle(bloomAng.p - 90, bloomAng.y, 0)
            self.HeadModel:SetPos(stemTip - aimDir * 12)
            self.HeadModel:SetAngles(headAng)
            self.HeadModel:DrawModel()
            render.SetColorModulation(1, 1, 1)
        end
    end
end
