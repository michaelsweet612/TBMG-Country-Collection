include("shared.lua")

-- ============================================================================
-- ANGEL — ULTRA-DETAILED SCULPTED 3D BLUE WOLF & FLUID PROCEDURAL ANIMATION
--   100% custom vertex-shaded IMesh character faithful to the reference art:
--     • Rich velvety 3-point + Fresnel rim-lit turquoise-cyan & snow-white fur
--     • Exact inverted-hourglass cyan forehead-to-nose stripe & crisp snow-white
--       oval eye masks framed by thick curved dark charcoal eyebrows
--     • 12-lock sweeping layered aqua-cyan crown hair crest curving to the right
--     • 18 layered pointed cheek, temple & jaw fur tufts (painterly wolf ruff!)
--     • True hollow concave outward-tilted wolf ears fading cyan -> royal blue
--       -> dark navy tips with 7 feathery cream-white inner ear tufts
--     • Sleek trapezoidal glossy royal-blue glasses with sculpted bridge, temple
--       hinge blocks + silver pins, and translucent reflective glass lenses
--     • Huge luminous sky-blue anime wolf eyes with cobalt outer ring, aqua lower
--       glow crescent, dark lashes, triple catchlights & natural blinking
--     • Glossy textured dark-navy heart-shaped wolf nose with philtrum & comma
--       nostrils, joyful open smile with upper teeth row, canine fangs, & wide
--       contoured glossy coral-pink tongue
--     • Lush 13-tuft V-shaped snow-white chest mane, athletic digitigrade body,
--       4-toe sculpted wolf paws, fluffy multi-tufted plume tail, & MCPD K-9 gear
-- ============================================================================

local SparkleMat = Material("sprites/light_glow02_add")

local AngelFurMat = CreateMaterial("tbmg_angel_sculpt_opaque_v5", "UnlitGeneric", {
    ["$basetexture"] = "color/white",
    ["$vertexcolor"] = "1",
    ["$nocull"]      = "1",
})

local AngelGlassMat = CreateMaterial("tbmg_angel_sculpt_glass_v5", "UnlitGeneric", {
    ["$basetexture"] = "color/white",
    ["$vertexcolor"] = "1",
    ["$vertexalpha"] = "1",
    ["$translucent"] = "1",
    ["$nocull"]      = "1",
})

surface.CreateFont("TBMG_Angel_VestFont", { font = "Roboto", size = 34, weight = 900, antialias = true })
surface.CreateFont("TBMG_Angel_HUDTitle", { font = "Roboto", size = 16, weight = 900, antialias = true })
surface.CreateFont("TBMG_Angel_HUDSub",   { font = "Roboto", size = 13, weight = 700, antialias = true })

-- Exact reference-matched palette (0..255 RGB)
local PAL = {
    furCyan      = {  32, 174, 218 }, -- Primary vibrant turquoise-cyan coat
    furSky       = {  98, 218, 248 }, -- Luminous sky-aqua crown & fur tips
    furDeep      = {  16, 102, 160 }, -- Rich cobalt-teal fur shadow / underside
    furNavy      = {  12,  46, 114 }, -- Deep navy contour / ear tips
    hairTop      = { 134, 236, 255 }, -- Bright glossy cyan hair sheen
    hairMid      = {  46, 192, 234 }, -- Main cyan swept hair locks
    hairShadow   = {  18, 118, 172 }, -- Deep teal-cyan hair under-shadow
    earRoyal     = {  22,  82, 186 }, -- Mid-upper royal blue ear gradient
    earNavy      = {  12,  38, 108 }, -- Darker navy-royal ear tip & outer edge
    earInner     = { 250, 245, 242 }, -- Soft warm cream-white inner ear fluff
    earInnerSh   = { 176, 152, 166 }, -- Soft warm dusky-pink deep inner scoop
    whiteFur     = { 249, 252, 255 }, -- Crisp snow-white eye mask, cheeks, mane, paws
    whiteShade   = { 194, 218, 238 }, -- Soft cool blue-white shadow fur
    glasses      = {  24,  62, 214 }, -- Signature vivid royal-blue glasses frame
    glassesHi    = {  92, 148, 255 }, -- Glossy bevel highlight on glasses frame
    glassesPin   = { 192, 214, 246 }, -- Subtle metallic silver hinge accent
    noseNavy     = {  18,  44,  86 }, -- Glossy textured dark-navy canine nose
    noseHi       = { 106, 152, 204 }, -- Bright wet specular highlight on top of nose
    darkInk      = {  14,  17,  24 }, -- Eyebrows, lashes, pupils, mouth cavity
    scleraShade  = { 212, 224, 238 }, -- Soft upper-sclera eyelid shading
    irisDeep     = {  14,  72, 178 }, -- Deep cobalt outer iris limbal ring
    irisSky      = {  58, 198, 255 }, -- Luminous electric sky-blue iris
    irisBright   = { 150, 234, 255 }, -- Bright lower crescent glow inside iris
    tonguePink   = { 244, 128, 142 }, -- Warm coral-pink wolf tongue
    tongueHi     = { 255, 180, 188 }, -- Glossy wet tongue top sheen
    tongueDeep   = { 196,  76,  98 }, -- Center tongue groove & back shadow
    pawPad       = {  34,  48,  78 }, -- Dark slate-blue wolf paw pads
    vestNavy     = {  20,  30,  54 }, -- Dark navy MCPD tactical K-9 vest
    vestStrap    = {  36,  48,  74 }, -- Vest MOLLE webbing & shoulder straps
    goldBadge    = { 248, 204,  62 }, -- Gold MCPD shield badge
    holsterBlk   = {  18,  22,  28 }, -- Matte-black drop-leg holster
    gunMetal     = {  48,  54,  66 }, -- Holstered pistol slide/grip
}

-- ============================================================================
-- PROCEDURAL SCULPTED IMESH BUILDER (3-Point + Fresnel Rim Stylized Fur)
-- ============================================================================

local LIGHT_KEY  = Vector(0.55, 0.25, 0.78):GetNormalized()
local LIGHT_FILL = Vector(-0.62, -0.40, 0.35):GetNormalized()

local function MixCol(c1, c2, t)
    t = math.Clamp(t, 0, 1)
    return {
        c1[1] + (c2[1] - c1[1]) * t,
        c1[2] + (c2[2] - c1[2]) * t,
        c1[3] + (c2[3] - c1[3]) * t,
    }
end

local function ShadeVertex(baseCol, norm, specBoost, alpha)
    local n = norm:GetNormalized()
    local d1 = math.Clamp(n:Dot(LIGHT_KEY) * 0.5 + 0.5, 0, 1)
    local hl = math.pow(d1, 1.22)
    local d2 = math.max(0, n:Dot(LIGHT_FILL)) * 0.22
    local rim = math.pow(1 - math.abs(n.x), 2.1) * 0.17
    local spec = 0
    if specBoost and specBoost > 0 then
        local h = (LIGHT_KEY + Vector(0.78, 0.14, 0.34)):GetNormalized()
        spec = math.pow(math.max(0, n:Dot(h)), 16) * specBoost
    end
    local mul = 0.45 + hl * 0.57 + d2 + rim
    local r = math.Clamp(math.floor(baseCol[1] * mul + spec * 230 + rim * 14), 0, 255)
    local g = math.Clamp(math.floor(baseCol[2] * mul + spec * 242 + rim * 22), 0, 255)
    local b = math.Clamp(math.floor(baseCol[3] * mul + spec * 255 + rim * 28), 0, 255)
    return r, g, b, alpha or 255
end

local function EmitTri(tris, p1, n1, c1, p2, n2, c2, p3, n3, c3, spec, alpha)
    local r1, g1, b1, a1 = ShadeVertex(c1, n1, spec, alpha)
    local r2, g2, b2, a2 = ShadeVertex(c2, n2, spec, alpha)
    local r3, g3, b3, a3 = ShadeVertex(c3, n3, spec, alpha)
    tris[#tris + 1] = {
        p1, n1, r1, g1, b1, a1,
        p2, n2, r2, g2, b2, a2,
        p3, n3, r3, g3, b3, a3,
    }
end

local function EmitQuad(tris, p1, n1, c1, p2, n2, c2, p3, n3, c3, p4, n4, c4, spec, alpha)
    EmitTri(tris, p1, n1, c1, p2, n2, c2, p3, n3, c3, spec, alpha)
    EmitTri(tris, p1, n1, c1, p3, n3, c3, p4, n4, c4, spec, alpha)
end

local function CompileMesh(tris)
    local m = Mesh()
    mesh.Begin(m, MATERIAL_TRIANGLES, #tris)
    for i = 1, #tris do
        local t = tris[i]
        mesh.Position(t[1])  mesh.Normal(t[2])  mesh.TexCoord(0, 0, 0) mesh.Color(t[3],  t[4],  t[5],  t[6])  mesh.AdvanceVertex()
        mesh.Position(t[7])  mesh.Normal(t[8])  mesh.TexCoord(0, 1, 0) mesh.Color(t[9],  t[10], t[11], t[12]) mesh.AdvanceVertex()
        mesh.Position(t[13]) mesh.Normal(t[14]) mesh.TexCoord(0, 1, 1) mesh.Color(t[15], t[16], t[17], t[18]) mesh.AdvanceVertex()
    end
    mesh.End()
    return m
end

-- Helper: Loft a smooth tube/blade along a sequence of rings
local function AddLoft(tris, rings, sides, capStart, capEnd, spec, alpha)
    local ringPts, ringNorms, ringCols = {}, {}, {}
    for ri = 1, #rings do
        local rg = rings[ri]
        ringPts[ri], ringNorms[ri], ringCols[ri] = {}, {}, {}
        for si = 0, sides do
            local ang = (si / sides) * math.pi * 2
            local ca, sa = math.cos(ang), math.sin(ang)
            local ox, oy = ca * rg.rx, sa * rg.ry
            if rg.deform2D then
                ox, oy = rg.deform2D(ox, oy, ca, sa, ri, #rings)
            end
            local pt  = rg.center + rg.right * ox + rg.up * oy
            local nrm = (rg.right * (ca / math.max(rg.rx, 0.05)) + rg.up * (sa / math.max(rg.ry, 0.05))):GetNormalized()
            if rg.nBias then nrm = (nrm + rg.nBias):GetNormalized() end
            ringPts[ri][si]   = pt
            ringNorms[ri][si] = nrm
            ringCols[ri][si]  = rg.colFn and rg.colFn(ang, ca, sa, ri, #rings) or (rg.col or PAL.furCyan)
        end
    end
    for ri = 1, #rings - 1 do
        for si = 0, sides - 1 do
            EmitQuad(
                tris,
                ringPts[ri][si],         ringNorms[ri][si],         ringCols[ri][si],
                ringPts[ri][si + 1],     ringNorms[ri][si + 1],     ringCols[ri][si + 1],
                ringPts[ri + 1][si + 1], ringNorms[ri + 1][si + 1], ringCols[ri + 1][si + 1],
                ringPts[ri + 1][si],     ringNorms[ri + 1][si],     ringCols[ri + 1][si],
                spec, alpha
            )
        end
    end
    if capStart and #rings >= 2 then
        local rg = rings[1]
        local nCap = (rings[1].center - rings[2].center):GetNormalized()
        local cCap = rg.col or ringCols[1][0]
        for si = 0, sides - 1 do
            EmitTri(tris, rg.center, nCap, cCap, ringPts[1][si + 1], nCap, ringCols[1][si + 1], ringPts[1][si], nCap, ringCols[1][si], spec, alpha)
        end
    end
    if capEnd and #rings >= 2 then
        local rg = rings[#rings]
        local nCap = (rings[#rings].center - rings[#rings - 1].center):GetNormalized()
        local cCap = rg.col or ringCols[#rings][0]
        for si = 0, sides - 1 do
            EmitTri(tris, rg.center, nCap, cCap, ringPts[#rings][si], nCap, ringCols[#rings][si], ringPts[#rings][si + 1], nCap, ringCols[#rings][si + 1], spec, alpha)
        end
    end
end

-- Helper: Sculpted curved pointed fur tuft / hair blade along a 3D spine curve
local function AddCurvedBlade(tris, pts, widths, thicks, upVec, colStart, colMid, colTip, spec)
    local rings = {}
    local n = #pts
    for i = 1, n do
        local t = (i - 1) / math.max(n - 1, 1)
        local tang
        if i == 1 then tang = (pts[2] - pts[1]):GetNormalized()
        elseif i == n then tang = (pts[n] - pts[n - 1]):GetNormalized()
        else tang = (pts[i + 1] - pts[i - 1]):GetNormalized() end
        local side = tang:Cross(upVec)
        if side:LengthSqr() < 0.001 then side = Vector(0, 1, 0) else side:Normalize() end
        local up = side:Cross(tang):GetNormalized()
        local col = (t < 0.5) and MixCol(colStart, colMid, t * 2) or MixCol(colMid, colTip, (t - 0.5) * 2)
        rings[i] = {
            center = pts[i],
            right  = side,
            up     = up,
            rx     = math.max(widths[i], 0.035),
            ry     = math.max(thicks[i], 0.035),
            col    = col,
        }
    end
    AddLoft(tris, rings, 8, true, true, spec or 0.08, 255)
end

-- Helper: Smooth sculpted ellipsoid with vertex color & shape deformation
local function AddSculptSphere(tris, center, rx, ry, rz, segU, segV, colFn, spec, alpha, deformFn)
    local gridP, gridN, gridC = {}, {}, {}
    for iv = 0, segV do
        local v = iv / segV
        local phi = (v - 0.5) * math.pi
        local cp, sp = math.cos(phi), math.sin(phi)
        gridP[iv], gridN[iv], gridC[iv] = {}, {}, {}
        for iu = 0, segU do
            local u = iu / segU
            local theta = u * math.pi * 2
            local ct, st = math.cos(theta), math.sin(theta)
            local lx, ly, lz = cp * ct * rx, cp * st * ry, sp * rz
            if deformFn then
                lx, ly, lz = deformFn(lx, ly, lz, ct, st, cp, sp)
            end
            local pt  = center + Vector(lx, ly, lz)
            local nrm = Vector(cp * ct / math.max(rx, 0.1), cp * st / math.max(ry, 0.1), sp / math.max(rz, 0.1)):GetNormalized()
            gridP[iv][iu] = pt
            gridN[iv][iu] = nrm
            gridC[iv][iu] = colFn(lx, ly, lz, ct, st, cp, sp)
        end
    end
    for iv = 0, segV - 1 do
        for iu = 0, segU - 1 do
            EmitQuad(
                tris,
                gridP[iv][iu],         gridN[iv][iu],         gridC[iv][iu],
                gridP[iv][iu + 1],     gridN[iv][iu + 1],     gridC[iv][iu + 1],
                gridP[iv + 1][iu + 1], gridN[iv + 1][iu + 1], gridC[iv + 1][iu + 1],
                gridP[iv + 1][iu],     gridN[iv + 1][iu],     gridC[iv + 1][iu],
                spec, alpha
            )
        end
    end
end

-- ============================================================================
-- BUILD ALL HIGH-DETAIL ANGEL WOLF MESHES ONCE (Shared Across All Instances!)
-- ============================================================================

local ANGEL_MESHES = nil

local function BuildAngelHeadMesh()
    local tris = {}

    -- 1. High-resolution sculpted canine cranium (32x24) with EXACT Angel portrait markings:
    --    - Inverted-hourglass turquoise-cyan center stripe narrowing between eyes & widening onto snout
    --    - Large crisp snow-white oval eye masks extending up beneath the dark arched eyebrows
    --    - Fluffy full snow-white cheeks & chin seamlessly blending into cyan outer temples/crown
    AddSculptSphere(tris, Vector(0, 0, 0), 8.2, 8.85, 8.25, 32, 24, function(x, y, z)
        local ay = math.abs(y)
        -- Inverted-hourglass center stripe: narrowest between eye centers (z ~ 1.5), wider at forehead & nose bridge!
        local stripeHalfW = 1.28 + math.abs(z - 1.5) * 0.24
        local inCenterStripe = (x > 1.8) and (ay < stripeHalfW) and (z > -1.0)
        -- Huge expressive white eye masks around both eyes
        local eyeDist = math.sqrt(((ay - 4.05) / 3.05) ^ 2 + ((z - 1.35) / 3.35) ^ 2)
        local inWhiteCheek = (x > -0.2) and (z < -0.55 - (ay * 0.10)) and (ay < 8.7)
        if inCenterStripe then
            local tCrown = math.Clamp((z + 1.0) / 8.5, 0, 1)
            return MixCol(PAL.furCyan, PAL.furSky, tCrown * 0.65)
        elseif (eyeDist < 1.0 and x > 1.6) or inWhiteCheek then
            local blend = inWhiteCheek and 1.0 or math.Clamp((1.0 - eyeDist) * 5.2, 0, 1)
            return MixCol(PAL.furCyan, PAL.whiteFur, blend)
        end
        if z > 4.4 then
            return MixCol(PAL.furCyan, PAL.furSky, math.Clamp((z - 4.4) / 3.8, 0, 0.78))
        end
        return MixCol(PAL.furDeep, PAL.furCyan, math.Clamp((z + 7.2) / 10.8, 0, 1))
    end, 0.05, 255, function(x, y, z)
        local ay = math.abs(y)
        -- Fuller soft anime-wolf cheeks below eyes, sleeker back skull, gentle brow curve
        if z < 0.2 and x > -1.5 then
            y = y * (1 + math.Clamp((-z + 0.2) / 10.5, 0, 0.16))
        end
        if x < -2.0 then
            y = y * 0.91
            z = z * 0.94
        end
        if x > 4.0 and z > 2.6 and z < 5.3 and ay > 1.3 and ay < 5.8 then
            x = x + 0.62
        end
        return x, y, z
    end)

    -- 2. Fuller, cuter anime-wolf snout (matching exact portrait proportions & turquoise-cyan top bridge!)
    local snoutRings = {}
    local snoutProfile = {
        { x =  5.2, z = -1.25, rx = 5.65, ry = 3.95 },
        { x =  7.4, z = -1.62, rx = 4.75, ry = 3.35 },
        { x =  9.6, z = -1.95, rx = 3.85, ry = 2.75 },
        { x = 11.4, z = -2.12, rx = 2.85, ry = 2.10 },
        { x = 12.6, z = -2.02, rx = 1.85, ry = 1.42 },
    }
    for i, sp in ipairs(snoutProfile) do
        local frac = (i - 1) / (#snoutProfile - 1)
        snoutRings[i] = {
            center = Vector(sp.x, 0, sp.z),
            right  = Vector(0, 1, 0),
            up     = Vector(0, 0, 1),
            rx     = sp.rx,
            ry     = sp.ry,
            colFn  = function(ang, ca, sa)
                -- Crisp cyan bridge stripe right down the top of the snout to the nose!
                local bridgeThresh = 0.44 + frac * 0.10
                if sa > bridgeThresh and math.abs(ca) < (0.64 - frac * 0.08) then
                    local t = math.Clamp((sa - bridgeThresh) / 0.28, 0, 1)
                    return MixCol(PAL.whiteFur, MixCol(PAL.furCyan, PAL.furSky, frac * 0.28), t)
                end
                if sa < -0.58 then
                    return PAL.whiteShade
                end
                return PAL.whiteFur
            end,
        }
    end
    AddLoft(tris, snoutRings, 22, false, true, 0.04, 255)

    -- 3. Soft rounded snow-white upper muzzle / whisker pads + vertical philtrum cleft
    for _, side in ipairs({ 1, -1 }) do
        AddSculptSphere(tris, Vector(10.05, side * 2.12, -2.55), 2.55, 2.02, 1.48, 14, 10, function() return PAL.whiteFur end, 0.04, 255)
    end
    AddCurvedBlade(tris, {
        Vector(12.55, 0, -2.52),
        Vector(12.35, 0, -3.05),
        Vector(11.95, 0, -3.45),
    }, { 0.14, 0.16, 0.12 }, { 0.12, 0.14, 0.10 }, Vector(0, 1, 0), PAL.darkInk, PAL.darkInk, PAL.darkInk, 0.05)

    -- 4. Wide joyful open-mouth smile + neat white upper teeth row + upper & lower wolf fangs + chin fluff!
    AddSculptSphere(tris, Vector(8.8, 0, -3.95), 3.45, 3.35, 1.75, 16, 12, function() return PAL.darkInk end, 0.02, 255)
    -- Contoured lower snow-white jaw framing the pink tongue
    AddSculptSphere(tris, Vector(8.95, 0, -5.45), 3.25, 2.95, 1.15, 16, 10, function(_, _, z)
        return (z < -5.75) and PAL.whiteShade or PAL.whiteFur
    end, 0.04, 255)
    -- Soft chin fur tufts under lower jaw
    for _, cy in ipairs({ -1.35, 0, 1.35 }) do
        AddCurvedBlade(tris, {
            Vector(8.6, cy, -5.85),
            Vector(8.2, cy * 1.15, -6.95),
            Vector(7.6, cy * 1.25, -7.85),
        }, { 1.05, 0.72, 0.08 }, { 0.75, 0.50, 0.06 }, Vector(1, 0, 0), PAL.whiteFur, PAL.whiteFur, PAL.whiteShade, 0.03)
    end
    -- Neat small white upper incisors row (exact portrait detail!)
    for _, ty in ipairs({ -1.05, -0.62, -0.20, 0.20, 0.62, 1.05 }) do
        AddSculptSphere(tris, Vector(11.35 - math.abs(ty) * 0.25, ty, -3.42), 0.22, 0.20, 0.26, 8, 6, function() return PAL.whiteFur end, 0.22, 255)
    end
    -- Happy upturned dark smile lips + pointed upper & lower canine fangs!
    for _, side in ipairs({ 1, -1 }) do
        AddCurvedBlade(tris, {
            Vector(6.55, side * 4.25, -2.95),
            Vector(8.65, side * 3.45, -3.72),
            Vector(10.85, side * 1.95, -3.60),
            Vector(11.85, side * 0.65, -3.42),
        }, { 0.34, 0.42, 0.36, 0.22 }, { 0.28, 0.36, 0.30, 0.18 }, Vector(0, 0, 1), PAL.darkInk, PAL.darkInk, PAL.darkInk, 0.05)
        -- Lower smile corner rim
        AddCurvedBlade(tris, {
            Vector(6.85, side * 3.95, -3.25),
            Vector(8.55, side * 3.15, -4.55),
            Vector(10.25, side * 1.95, -5.15),
        }, { 0.28, 0.32, 0.24 }, { 0.22, 0.26, 0.18 }, Vector(0, 0, 1), PAL.darkInk, PAL.darkInk, PAL.darkInk, 0.04)
        -- Cute pointed upper canine fang!
        AddCurvedBlade(tris, {
            Vector(10.65, side * 1.72, -3.25),
            Vector(10.85, side * 1.68, -3.86),
            Vector(10.75, side * 1.62, -4.34),
        }, { 0.30, 0.20, 0.035 }, { 0.28, 0.18, 0.035 }, Vector(1, 0, 0), PAL.whiteFur, PAL.whiteFur, PAL.whiteFur, 0.25)
        -- Cute lower canine fang peeking neatly beside the pink tongue!
        AddCurvedBlade(tris, {
            Vector(10.35, side * 1.92, -4.95),
            Vector(10.52, side * 1.88, -4.48),
            Vector(10.45, side * 1.82, -4.16),
        }, { 0.24, 0.15, 0.03 }, { 0.22, 0.14, 0.03 }, Vector(1, 0, 0), PAL.whiteFur, PAL.whiteFur, PAL.whiteFur, 0.25)
    end

    -- 5. Wide glossy textured dark-navy HEART-SHAPED WOLF NOSE + curved comma nostrils!
    AddSculptSphere(tris, Vector(12.95, 0, -1.52), 1.62, 2.42, 1.56, 20, 14, function(x, y, z)
        if z > 0.28 and x > 0.05 then
            return MixCol(PAL.noseNavy, PAL.noseHi, math.Clamp((z - 0.28) / 0.95, 0, 0.92))
        end
        return PAL.noseNavy
    end, 0.68, 255, function(x, y, z)
        -- Distinct canine heart/mushroom taper + gentle central dimple!
        if z < 0 then
            y = y * (1 + z * 0.26)
        end
        if z > 0.4 then
            z = z - math.exp(-(y * y) * 1.8) * 0.16
        end
        return x, y, z
    end)
    -- Curved comma-shaped dark nostrils
    for _, side in ipairs({ 1, -1 }) do
        AddSculptSphere(tris, Vector(14.18, side * 0.98, -1.78), 0.38, 0.50, 0.36, 10, 8, function() return PAL.darkInk end, 0.12, 255)
        AddSculptSphere(tris, Vector(13.92, side * 1.34, -1.62), 0.24, 0.26, 0.24, 8, 6, function() return PAL.darkInk end, 0.08, 255)
    end

    -- 6. 18 LAYERED FEATHERED CHEEK, TEMPLE & JAW FUR TUFTS (Iconic Fluffy Portrait Silhouette!)
    for _, side in ipairs({ 1, -1 }) do
        -- Upper cyan temple tuft fanning above glasses arm
        AddCurvedBlade(tris, {
            Vector( 0.6, side * 7.2,  2.2),
            Vector( 0.0, side * 9.8,  2.0),
            Vector(-0.6, side * 11.8, 1.3),
        }, { 1.35, 0.95, 0.08 }, { 1.15, 0.72, 0.06 }, Vector(0, 0, 1), PAL.furCyan, PAL.furSky, PAL.furSky, 0.08)
        -- Wide upper-outer turquoise-cyan cheek flare blade right below glasses hinge!
        AddCurvedBlade(tris, {
            Vector( 1.2, side * 6.8, -0.1),
            Vector( 0.6, side * 10.2, -0.8),
            Vector( 0.0, side * 13.0, -1.7),
        }, { 1.75, 1.42, 0.10 }, { 1.55, 1.05, 0.08 }, Vector(0, 0, 1), PAL.furCyan, PAL.furSky, PAL.furCyan, 0.08)
        -- Secondary bright-sky cyan cheek spike tucked cleanly right behind it
        AddCurvedBlade(tris, {
            Vector(-0.2, side * 6.9, -1.1),
            Vector(-1.0, side * 10.4, -2.1),
            Vector(-1.8, side * 12.9, -3.2),
        }, { 1.55, 1.18, 0.09 }, { 1.35, 0.88, 0.07 }, Vector(0, 0, 1), PAL.furDeep, PAL.furCyan, PAL.furSky, 0.07)
        -- Hero wide snow-white upper cheek ruff flaring boldly outward!
        AddCurvedBlade(tris, {
            Vector( 3.0, side * 6.2, -1.55),
            Vector( 2.4, side * 10.1, -2.55),
            Vector( 1.7, side * 13.2, -3.75),
        }, { 2.05, 1.60, 0.10 }, { 1.75, 1.18, 0.08 }, Vector(0, 0, 1), PAL.whiteFur, PAL.whiteFur, PAL.whiteShade, 0.05)
        -- Mid snow-white feathered cheek lock
        AddCurvedBlade(tris, {
            Vector( 3.6, side * 5.6, -2.85),
            Vector( 2.9, side * 9.3, -4.25),
            Vector( 2.1, side * 12.1, -5.65),
        }, { 1.85, 1.38, 0.09 }, { 1.55, 1.02, 0.07 }, Vector(0, 0, 1), PAL.whiteFur, PAL.whiteFur, PAL.whiteShade, 0.05)
        -- Lower snow-white jawline fluff sweeping down-outward
        AddCurvedBlade(tris, {
            Vector( 3.8, side * 4.6, -4.25),
            Vector( 3.0, side * 7.6, -6.05),
            Vector( 2.1, side * 9.8, -7.75),
        }, { 1.65, 1.18, 0.09 }, { 1.38, 0.88, 0.07 }, Vector(0, 0, 1), PAL.whiteFur, PAL.whiteFur, PAL.whiteShade, 0.04)
        -- Inner-jaw snow-white soft whisker tuft
        AddCurvedBlade(tris, {
            Vector( 4.8, side * 3.8, -4.65),
            Vector( 4.2, side * 6.2, -6.35),
            Vector( 3.5, side * 7.8, -7.75),
        }, { 1.25, 0.88, 0.08 }, { 1.02, 0.65, 0.06 }, Vector(0, 0, 1), PAL.whiteFur, PAL.whiteShade, PAL.whiteShade, 0.04)
        -- Deep cyan lower-back neck ruff blade framing the white cheek from behind
        AddCurvedBlade(tris, {
            Vector(-1.2, side * 6.2, -2.8),
            Vector(-2.2, side * 9.4, -4.5),
            Vector(-3.0, side * 11.4, -6.1),
        }, { 1.55, 1.15, 0.09 }, { 1.30, 0.85, 0.07 }, Vector(0, 0, 1), PAL.furDeep, PAL.furCyan, PAL.furSky, 0.06)
        -- Lower nape cyan fur spike behind ear base
        AddCurvedBlade(tris, {
            Vector(-3.8, side * 5.2,  1.2),
            Vector(-5.4, side * 7.6,  0.2),
            Vector(-6.6, side * 9.2, -1.0),
        }, { 1.45, 1.05, 0.09 }, { 1.25, 0.80, 0.07 }, Vector(0, 0, 1), PAL.furDeep, PAL.furCyan, PAL.furCyan, 0.05)
    end

    -- 7. Thick, expressive tapered dark charcoal EYEBROWS arched cleanly above white eye masks!
    for _, side in ipairs({ 1, -1 }) do
        AddCurvedBlade(tris, {
            Vector(7.25, side * 1.55, 4.35),
            Vector(6.95, side * 3.35, 5.28),
            Vector(6.10, side * 5.15, 5.18),
            Vector(4.85, side * 6.45, 4.35),
        }, { 0.44, 0.72, 0.62, 0.24 }, { 0.34, 0.54, 0.46, 0.18 }, Vector(1, 0, 0), PAL.darkInk, PAL.darkInk, PAL.darkInk, 0.10)
    end

    -- 8. LUSH 12-LOCK SWEEPING CYAN CROWN HAIR FLOOF (Curving upward & sweeping across to Angel's left/-Y!)
    -- Hero sweeping front wave lock
    AddCurvedBlade(tris, {
        Vector( 0.4,  1.2,  7.7),
        Vector( 3.4, -0.4,  9.7),
        Vector( 6.4, -2.8,  9.3),
        Vector( 8.2, -5.5,  7.5),
    }, { 2.55, 2.35, 1.55, 0.09 }, { 1.65, 1.38, 0.85, 0.07 }, Vector(0, 0, 1), PAL.furCyan, PAL.hairMid, PAL.hairTop, 0.18)
    -- Lush upper swooping crown wave right above it
    AddCurvedBlade(tris, {
        Vector(-0.8,  2.0,  7.9),
        Vector( 2.0,  0.4, 11.1),
        Vector( 5.2, -2.2, 11.6),
        Vector( 7.4, -5.2, 10.2),
    }, { 2.35, 2.10, 1.42, 0.08 }, { 1.48, 1.22, 0.74, 0.06 }, Vector(0, 0, 1), PAL.furCyan, PAL.hairMid, PAL.hairTop, 0.22)
    -- High luminous highlight crest lock arcing right over top
    AddCurvedBlade(tris, {
        Vector(-1.4,  1.6,  8.2),
        Vector( 1.2,  0.2, 12.2),
        Vector( 4.2, -2.4, 13.0),
        Vector( 6.4, -5.4, 11.8),
    }, { 1.95, 1.65, 1.08, 0.07 }, { 1.25, 0.98, 0.60, 0.05 }, Vector(0, 0, 1), PAL.hairMid, PAL.hairTop, PAL.hairTop, 0.26)
    -- Tall spiky central-left upright crest lock (matches tall peak between ears in portrait!)
    AddCurvedBlade(tris, {
        Vector(-0.6,  1.6,  7.8),
        Vector( 0.4,  2.4, 11.4),
        Vector( 1.8,  2.0, 14.0),
        Vector( 3.2,  0.6, 15.2),
    }, { 1.95, 1.55, 0.96, 0.07 }, { 1.28, 0.98, 0.58, 0.05 }, Vector(1, 0, 0), PAL.hairShadow, PAL.hairMid, PAL.hairTop, 0.22)
    -- Second tall spiky plume just behind it
    AddCurvedBlade(tris, {
        Vector(-2.0,  0.8,  7.6),
        Vector(-1.2,  1.8, 10.9),
        Vector(-0.1,  1.8, 13.4),
        Vector( 1.2,  0.6, 14.5),
    }, { 1.85, 1.40, 0.85, 0.07 }, { 1.18, 0.88, 0.52, 0.05 }, Vector(1, 0, 0), PAL.furDeep, PAL.hairMid, PAL.hairTop, 0.18)
    -- Secondary shorter spiky tuft on left side of crown
    AddCurvedBlade(tris, {
        Vector( 0.2,  2.8,  7.5),
        Vector( 1.4,  4.1, 10.4),
        Vector( 2.8,  4.4, 12.2),
    }, { 1.55, 1.05, 0.07 }, { 1.02, 0.68, 0.05 }, Vector(1, 0, 0), PAL.furCyan, PAL.hairMid, PAL.hairTop, 0.18)
    -- Swept lower fringe curling neatly above right brow
    AddCurvedBlade(tris, {
        Vector( 2.0, -1.0,  7.3),
        Vector( 4.6, -2.9,  8.3),
        Vector( 6.8, -5.1,  7.1),
        Vector( 7.8, -6.7,  5.5),
    }, { 1.80, 1.38, 0.84, 0.07 }, { 1.08, 0.82, 0.48, 0.05 }, Vector(0, 0, 1), PAL.hairShadow, PAL.furCyan, PAL.hairTop, 0.15)
    -- Fine accent lock tucking forward between the brows
    AddCurvedBlade(tris, {
        Vector( 2.8,  0.4,  7.4),
        Vector( 5.4, -0.8,  7.8),
        Vector( 7.4, -2.4,  6.8),
    }, { 1.35, 0.92, 0.06 }, { 0.82, 0.54, 0.05 }, Vector(0, 0, 1), PAL.furCyan, PAL.hairMid, PAL.hairTop, 0.16)
    -- Deep under-shadow volume locks behind the crown so the silhouette stays lush from back/side views!
    AddCurvedBlade(tris, {
        Vector(-2.8, -0.4,  7.4),
        Vector(-1.4, -2.2, 10.2),
        Vector( 1.0, -4.4, 10.8),
        Vector( 3.2, -6.2,  9.5),
    }, { 1.90, 1.45, 0.92, 0.07 }, { 1.25, 0.92, 0.56, 0.05 }, Vector(0, 0, 1), PAL.furDeep, PAL.furCyan, PAL.hairMid, 0.12)
    AddCurvedBlade(tris, {
        Vector(-3.8,  1.2,  6.8),
        Vector(-5.4,  1.4,  8.4),
        Vector(-6.8,  0.6,  8.2),
    }, { 1.80, 1.35, 0.08 }, { 1.25, 0.88, 0.06 }, Vector(0, 1, 0), PAL.furDeep, PAL.furCyan, PAL.furSky, 0.10)
    AddCurvedBlade(tris, {
        Vector(-3.8, -1.6,  6.6),
        Vector(-5.4, -2.4,  7.9),
        Vector(-6.6, -3.2,  7.2),
    }, { 1.75, 1.28, 0.08 }, { 1.20, 0.85, 0.06 }, Vector(0, 1, 0), PAL.furDeep, PAL.furCyan, PAL.furSky, 0.10)
    -- Left brow accent tuft balancing hair frame
    AddCurvedBlade(tris, {
        Vector( 1.2,  2.6,  7.4),
        Vector( 3.2,  4.4,  8.9),
        Vector( 4.8,  5.6,  8.2),
    }, { 1.50, 1.05, 0.07 }, { 0.96, 0.65, 0.05 }, Vector(0, 0, 1), PAL.furCyan, PAL.hairMid, PAL.hairTop, 0.16)

    return CompileMesh(tris)
end

-- True HOLLOW CONCAVE tall pointed Wolf Ear (side = +1 left, -1 right)
-- Seamless gradient: Turquoise-cyan base -> Royal blue mid -> Dark navy tip + 7 feathery cream inner tufts!
local function BuildAngelEarMesh(side)
    local tris = {}
    local rings = {}
    local hSteps = 12
    for i = 0, hSteps do
        local t = i / hSteps
        local z = t * 15.6
        local xCurve = -math.sin(t * math.pi * 0.72) * 1.25 + t * 1.05
        local yCurve = side * (t * 2.55)
        local w = (1 - math.pow(t, 1.15)) * 4.75 + 0.12
        local d = (1 - math.pow(t, 1.08)) * 2.35 + 0.08
        rings[i + 1] = {
            center = Vector(xCurve, yCurve, z),
            right  = Vector(0, 1, 0),
            up     = Vector(1, 0, 0),
            rx     = w,
            ry     = d,
            -- Indents front center face inward to sculpt a REAL 3D hollow concave ear scoop!
            deform2D = function(ox, oy, ca, sa)
                if sa > 0.12 and math.abs(ca) < 0.78 and t > 0.06 and t < 0.88 then
                    local scoop = (1 - (ca / 0.78) ^ 2) * math.sin(t * math.pi) * 1.45
                    oy = oy - scoop
                end
                return ox, oy
            end,
            colFn  = function(ang, ca, sa)
                local outerRim = (ca * side > 0.44) or (t > 0.78) or (ca * side < -0.78 and t > 0.45)
                if sa > 0.15 and (not outerRim) and t < 0.86 then
                    -- Deep dusky-pink hollow inner scoop surrounded by creamy white inner rim!
                    if t > 0.24 and t < 0.76 and math.abs(ca) < 0.48 then
                        return MixCol(PAL.earInner, PAL.earInnerSh, math.sin(((t - 0.24) / 0.52) * math.pi) * 0.85)
                    end
                    return PAL.earInner
                end
                if t < 0.30 then
                    return MixCol(PAL.furCyan, PAL.earRoyal, t / 0.30)
                elseif t < 0.66 then
                    return MixCol(PAL.earRoyal, PAL.earNavy, (t - 0.30) / 0.36)
                else
                    return PAL.earNavy
                end
            end,
        }
    end
    AddLoft(tris, rings, 16, true, true, 0.09, 255)

    -- 7 overlapping feathery cream-white INNER EAR FUR TUFTS curving across the hollow scoop!
    local earTufts = {
        { z = 1.4, len = 3.8, w = 1.05, up = 0.8 },
        { z = 2.6, len = 3.7, w = 0.98, up = 1.1 },
        { z = 3.9, len = 3.5, w = 0.92, up = 1.3 },
        { z = 5.2, len = 3.2, w = 0.85, up = 1.5 },
        { z = 6.6, len = 2.8, w = 0.74, up = 1.6 },
        { z = 8.0, len = 2.2, w = 0.62, up = 1.5 },
        { z = 9.4, len = 1.6, w = 0.48, up = 1.4 },
    }
    for _, tf in ipairs(earTufts) do
        AddCurvedBlade(tris, {
            Vector(0.85, side * (-1.95 + tf.z * 0.16), tf.z),
            Vector(1.55, side * (-1.95 + tf.z * 0.16 + tf.len * 0.52), tf.z + tf.up * 0.55),
            Vector(1.25, side * (-1.95 + tf.z * 0.16 + tf.len),        tf.z + tf.up),
        }, { tf.w, tf.w * 0.65, 0.05 }, { 0.52, 0.34, 0.04 }, Vector(1, 0, 0), PAL.whiteFur, PAL.earInner, PAL.whiteFur, 0.04)
    end
    -- Subtle outer-base cyan fur tuft framing outer ear edge
    AddCurvedBlade(tris, {
        Vector(-0.4, side * 3.8, 1.8),
        Vector(-0.6, side * 5.2, 2.8),
        Vector(-0.8, side * 6.0, 3.8),
    }, { 1.10, 0.72, 0.06 }, { 0.82, 0.52, 0.05 }, Vector(1, 0, 0), PAL.furCyan, PAL.furSky, PAL.earRoyal, 0.06)

    return CompileMesh(tris)
end

-- Wider sculpted glossy coral-pink wolf tongue with subtle center cleft!
local function BuildAngelTongueMesh()
    local tris = {}
    -- Left & right contoured lobes creating a realistic gentle central cleft!
    for _, side in ipairs({ 1, -1 }) do
        AddCurvedBlade(tris, {
            Vector( 9.0, side * 0.58, -3.95),
            Vector(10.7, side * 0.68, -4.55),
            Vector(12.2, side * 0.56, -5.55),
            Vector(12.8, side * 0.28, -6.55),
        }, { 1.25, 1.38, 1.15, 0.55 }, { 0.46, 0.52, 0.44, 0.22 }, Vector(0, 0, 1), PAL.tongueDeep, PAL.tonguePink, PAL.tongueHi, 0.38)
    end
    -- Smooth center cleft ribbon
    AddCurvedBlade(tris, {
        Vector( 9.2, 0, -4.05),
        Vector(10.8, 0, -4.68),
        Vector(12.2, 0, -5.68),
        Vector(12.7, 0, -6.52),
    }, { 0.52, 0.55, 0.44, 0.22 }, { 0.32, 0.36, 0.30, 0.16 }, Vector(0, 0, 1), PAL.tongueDeep, PAL.tongueDeep, PAL.tonguePink, 0.22)
    return CompileMesh(tris)
end

-- HUGE GLOSSY SKY-BLUE ANIME WOLF EYES (multi-ring iris + aqua lower crescent + triple catchlights!)
local function BuildAngelEyesOpenMesh()
    local tris = {}
    for _, side in ipairs({ 1, -1 }) do
        local c = Vector(7.52, side * 3.92, 1.48)
        local nFwd = Vector(0.92, side * 0.33, 0.10):GetNormalized()
        local right = nFwd:Cross(Vector(0, 0, 1)):GetNormalized()
        local up = right:Cross(nFwd):GetNormalized()

        local function AddDisc(offset, rx, rz, col, spec)
            local segs = 22
            local ctr = c + offset
            for i = 0, segs - 1 do
                local a1 = (i / segs) * math.pi * 2
                local a2 = ((i + 1) / segs) * math.pi * 2
                local p1 = ctr + right * (math.cos(a1) * rx) + up * (math.sin(a1) * rz)
                local p2 = ctr + right * (math.cos(a2) * rx) + up * (math.sin(a2) * rz)
                EmitTri(tris, ctr, nFwd, col, p1, nFwd, col, p2, nFwd, col, spec or 0.18, 255)
            end
        end

        -- Thick sculpted dark upper eyeliner & lash rim
        AddDisc(up * 0.24 - nFwd * 0.08, 2.52, 2.66, PAL.darkInk, 0.06)
        -- Soft cool-shaded upper sclera shadow
        AddDisc(Vector(0, 0, 0), 2.34, 2.48, PAL.scleraShade, 0.08)
        -- Bright snow-white lower/main sclera
        AddDisc(nFwd * 0.08 - up * 0.14, 2.26, 2.34, PAL.whiteFur, 0.10)
        -- Deep cobalt outer iris limbal ring (slightly looking gently inward like portrait!)
        local gazeOff = -right * (side * 0.14)
        AddDisc(nFwd * 0.20 + gazeOff, 1.72, 1.84, PAL.irisDeep, 0.28)
        -- Luminous electric sky-blue iris body
        AddDisc(nFwd * 0.30 + gazeOff - up * 0.10, 1.50, 1.60, PAL.irisSky, 0.36)
        -- Bright glowing aqua lower-iris crescent highlight (signature portrait eye sheen!)
        AddDisc(nFwd * 0.36 + gazeOff - up * 0.42, 1.12, 0.92, PAL.irisBright, 0.48)
        -- Deep glossy obsidian pupil
        AddDisc(nFwd * 0.45 + gazeOff + up * 0.08, 1.02, 1.10, PAL.darkInk, 0.55)
        -- Primary big glossy oval white catchlight (upper-left of each iris!)
        AddDisc(nFwd * 0.58 + gazeOff + right * 0.54 + up * 0.62, 0.54, 0.58, PAL.whiteFur, 0.90)
        -- Crisp secondary white sparkle dot on lower-right iris
        AddDisc(nFwd * 0.58 + gazeOff - right * 0.48 - up * 0.56, 0.24, 0.24, PAL.whiteFur, 0.90)
        -- Tiny tertiary micro-glint beside primary catchlight
        AddDisc(nFwd * 0.58 + gazeOff + right * 0.14 + up * 0.92, 0.15, 0.15, PAL.whiteFur, 0.85)
    end
    return CompileMesh(tris)
end

-- Joyful "^ ^" smiling closed eyes (for natural blinking & happy head rubs!)
local function BuildAngelEyesClosedMesh()
    local tris = {}
    for _, side in ipairs({ 1, -1 }) do
        AddCurvedBlade(tris, {
            Vector(8.2, side * 1.95, 1.15),
            Vector(8.5, side * 3.92, 2.65),
            Vector(7.5, side * 5.85, 1.20),
        }, { 0.36, 0.48, 0.34 }, { 0.28, 0.34, 0.25 }, Vector(1, 0, 0), PAL.darkInk, PAL.darkInk, PAL.darkInk, 0.1)
    end
    return CompileMesh(tris)
end

-- Exact TRAPEZOIDAL GLOSSY ROYAL-BLUE GLASSES + sculpted bridge, temple hinge blocks & translucent lenses!
local function BuildAngelGlassesMeshes()
    local frameTris = {}
    local lensTris  = {}

    local function AddTubeLoop(pts, radius, closed, topThicken)
        local count = #pts
        local rings = {}
        for i = 1, count do
            local prev = pts[i == 1 and (closed and count or 1) or (i - 1)]
            local nxt  = pts[i == count and (closed and 1 or count) or (i + 1)]
            local tang = (nxt - prev)
            if tang:LengthSqr() < 0.0001 then tang = Vector(0, 1, 0) else tang:Normalize() end
            local ref  = (math.abs(tang.x) < 0.85) and Vector(1, 0, 0) or Vector(0, 0, 1)
            local u1   = tang:Cross(ref):GetNormalized()
            local u2   = tang:Cross(u1):GetNormalized()
            local rMul = (topThicken and pts[i].z > 2.2) and 1.22 or 1.0
            rings[i] = {
                center = pts[i],
                right  = u1,
                up     = u2,
                rx     = radius * rMul,
                ry     = radius * 1.18 * rMul,
                colFn  = function(_, _, sa)
                    return (sa > 0.28) and PAL.glassesHi or PAL.glasses
                end,
            }
        end
        if closed then rings[#rings + 1] = rings[1] end
        AddLoft(frameTris, rings, 10, not closed, not closed, 0.58, 255)
    end

    for _, side in ipairs({ 1, -1 }) do
        local loop = {}
        local segs = 24
        for i = 0, segs - 1 do
            local a = (i / segs) * math.pi * 2
            local ca, sa = math.cos(a), math.sin(a)
            -- Sleek modern trapezoidal rounded-rectangle rim (wider top brow bar, softly tapered bottom!)
            local sx = (ca >= 0 and 1 or -1) * math.pow(math.abs(ca), 0.46) * (3.22 + sa * 0.22)
            local sz = (sa >= 0 and 1 or -1) * math.pow(math.abs(sa), 0.48) * 2.42
            local wy = side * (4.22 + sx * side)
            local wx = 9.72 - math.abs(wy - side * 3.8) * 0.24 - (math.abs(wy) * 0.14)
            local wz = 1.58 + sz + (sx * side * 0.06) -- subtle confident upward outer cant!
            loop[#loop + 1] = Vector(wx, wy, wz)
        end
        AddTubeLoop(loop, 0.44, true, true)

        -- Chunky sculpted temple hinge block + tiny silver pin accent (matches reference glasses!)
        AddSculptSphere(frameTris, Vector(7.55, side * 7.42, 2.55), 0.72, 0.54, 0.78, 10, 8, function(_, _, z)
            return (z > 0.2) and PAL.glassesHi or PAL.glasses
        end, 0.55, 255)
        AddSculptSphere(frameTris, Vector(7.45, side * 7.92, 2.58), 0.26, 0.12, 0.16, 8, 6, function() return PAL.glassesPin end, 0.85, 255)

        -- Sleek tapered temple arm extending cleanly past cheek fur toward ear!
        AddTubeLoop({
            Vector( 7.50, side * 7.48, 2.55),
            Vector( 5.00, side * 8.35, 2.70),
            Vector( 1.20, side * 8.55, 2.82),
            Vector(-2.40, side * 7.95, 2.42),
        }, 0.40, false, false)

        -- Subtle pale-blue tinted glass lens + crisp angled specular reflection!
        local ctr = Vector(8.98, side * 4.22, 1.58)
        local nF  = Vector(0.94, side * 0.32, 0.08):GetNormalized()
        for i = 1, #loop do
            local p1 = loop[i]
            local p2 = loop[(i % #loop) + 1]
            EmitTri(lensTris, ctr, nF, { 165, 224, 255 }, p1, nF, { 195, 236, 255 }, p2, nF, { 195, 236, 255 }, 0.35, 36)
        end
        -- Crisp diagonal white glare reflection on upper-outer glass lens
        local g1 = Vector(8.76, side * 5.25, 3.25)
        local g2 = Vector(8.56, side * 6.05, 3.12)
        local g3 = Vector(8.94, side * 4.75, 1.65)
        local g4 = Vector(9.14, side * 4.05, 1.78)
        EmitQuad(lensTris, g1, nF, PAL.whiteFur, g2, nF, PAL.whiteFur, g3, nF, PAL.whiteFur, g4, nF, PAL.whiteFur, 0.25, 105)
    end

    -- Bold sculpted arched nose bridge connecting left & right rims cleanly!
    AddTubeLoop({
        Vector(9.48,  1.22, 2.15),
        Vector(9.82,  0.55, 2.48),
        Vector(9.92,  0.00, 2.55),
        Vector(9.82, -0.55, 2.48),
        Vector(9.48, -1.22, 2.15),
    }, 0.46, false, false)

    return CompileMesh(frameTris), CompileMesh(lensTris)
end

-- Athletic sculpted anthro wolf torso + lush 13-tuft V-shaped snow-white chest mane & cyan shoulder fluff!
local function BuildAngelTorsoMesh()
    local tris = {}
    local rings = {}
    local profile = {
        { z = -11.5, rx = 4.6, ry = 5.4, xOff = -0.3 },
        { z =  -8.0, rx = 5.8, ry = 6.9, xOff =  0.0 },
        { z =  -3.5, rx = 5.1, ry = 5.9, xOff =  0.2 },
        { z =   1.8, rx = 5.8, ry = 6.7, xOff =  0.5 },
        { z =   7.2, rx = 6.6, ry = 8.2, xOff =  0.4 },
        { z =  11.0, rx = 5.3, ry = 6.6, xOff =  0.2 },
        { z =  12.8, rx = 3.6, ry = 3.9, xOff =  0.3 },
    }
    for i, p in ipairs(profile) do
        rings[i] = {
            center = Vector(p.xOff, 0, p.z),
            right  = Vector(1, 0, 0),
            up     = Vector(0, 1, 0),
            rx     = p.rx,
            ry     = p.ry,
            colFn  = function(ang, ca)
                local frontThresh = (p.z > 2) and 0.20 or 0.42
                if ca > frontThresh then
                    local t = math.Clamp((ca - frontThresh) / 0.34, 0, 1)
                    return MixCol(PAL.furCyan, PAL.whiteFur, t)
                end
                if ca < -0.35 then
                    return MixCol(PAL.furCyan, PAL.furDeep, math.Clamp((-ca - 0.35) / 0.65, 0, 0.58))
                end
                return PAL.furCyan
            end,
        }
    end
    AddLoft(tris, rings, 20, true, true, 0.05, 255)

    -- Lush 13-tuft layered snow-white V-SHAPED CHEST MANE (matches dense portrait chest fur!)
    local maneBlades = {
        { Vector(4.8,  0.0, 11.6), Vector(7.0,  0.0,  7.4), Vector(7.5,  0.0,  2.2), 2.5 },
        { Vector(4.5,  2.1, 11.4), Vector(6.7,  2.8,  7.8), Vector(7.0,  2.2,  3.4), 2.1 },
        { Vector(4.5, -2.1, 11.4), Vector(6.7, -2.8,  7.8), Vector(7.0, -2.2,  3.4), 2.1 },
        { Vector(3.8,  4.0, 11.0), Vector(5.8,  5.4,  8.0), Vector(6.0,  5.6,  4.6), 1.8 },
        { Vector(3.8, -4.0, 11.0), Vector(5.8, -5.4,  8.0), Vector(6.0, -5.6,  4.6), 1.8 },
        { Vector(2.6,  5.6, 10.2), Vector(4.4,  7.4,  7.8), Vector(4.6,  7.8,  5.4), 1.5 },
        { Vector(2.6, -5.6, 10.2), Vector(4.4, -7.4,  7.8), Vector(4.6, -7.8,  5.4), 1.5 },
        { Vector(5.5,  1.1,  9.4), Vector(7.6,  1.3,  5.4), Vector(7.4,  0.6,  1.2), 1.7 },
        { Vector(5.5, -1.1,  9.4), Vector(7.6, -1.3,  5.4), Vector(7.4, -0.6,  1.2), 1.7 },
        { Vector(5.2,  3.2,  8.6), Vector(7.0,  4.2,  5.4), Vector(6.6,  3.6,  2.4), 1.5 },
        { Vector(5.2, -3.2,  8.6), Vector(7.0, -4.2,  5.4), Vector(6.6, -3.6,  2.4), 1.5 },
        { Vector(5.6,  0.0,  6.4), Vector(7.2,  0.4,  2.6), Vector(6.8,  0.0, -0.8), 1.5 },
        { Vector(5.2,  0.0, 12.2), Vector(6.4,  0.0,  9.8), Vector(6.6,  0.0,  7.6), 1.8 },
    }
    for _, mb in ipairs(maneBlades) do
        AddCurvedBlade(tris, { mb[1], mb[2], mb[3] }, { mb[4], mb[4] * 0.78, 0.12 }, { 1.40, 0.96, 0.10 }, Vector(1, 0, 0), PAL.whiteFur, PAL.whiteFur, PAL.whiteShade, 0.04)
    end
    -- Layered jagged turquoise-cyan SHOULDER COLLAR FLUFF framing the snow-white chest!
    for _, side in ipairs({ 1, -1 }) do
        AddCurvedBlade(tris, {
            Vector( 0.8, side * 5.6, 11.4),
            Vector( 1.2, side * 8.8,  9.8),
            Vector( 1.0, side * 11.0, 7.6),
        }, { 1.95, 1.42, 0.12 }, { 1.50, 0.98, 0.10 }, Vector(1, 0, 0), PAL.furSky, PAL.furCyan, PAL.furDeep, 0.06)
        AddCurvedBlade(tris, {
            Vector(-1.0, side * 5.8, 10.6),
            Vector(-1.4, side * 9.0,  8.6),
            Vector(-1.6, side * 10.8, 6.4),
        }, { 1.75, 1.25, 0.10 }, { 1.35, 0.88, 0.08 }, Vector(1, 0, 0), PAL.furCyan, PAL.furCyan, PAL.furDeep, 0.05)
    end

    return CompileMesh(tris)
end

-- Sculpted tapered anatomical limb segment with optional double elbow/thigh fur tufts!
local function BuildLimbSegMesh(colTop, colBot, rTop, rMid, rBot, addTuft)
    local tris = {}
    local rings = {
        { center = Vector(0, 0,   0.0), right = Vector(1, 0, 0), up = Vector(0, 1, 0), rx = rTop * 0.92, ry = rTop * 0.92, col = colTop },
        { center = Vector(0, 0,  -2.2), right = Vector(1, 0, 0), up = Vector(0, 1, 0), rx = rTop,        ry = rTop * 0.96, col = colTop },
        { center = Vector(0, 0,  -5.5), right = Vector(1, 0, 0), up = Vector(0, 1, 0), rx = rMid,        ry = rMid * 0.96, col = MixCol(colTop, colBot, 0.45) },
        { center = Vector(0, 0,  -8.6), right = Vector(1, 0, 0), up = Vector(0, 1, 0), rx = rBot * 1.05, ry = rBot * 1.02, col = colBot },
        { center = Vector(0, 0, -10.0), right = Vector(1, 0, 0), up = Vector(0, 1, 0), rx = rBot * 0.85, ry = rBot * 0.85, col = colBot },
    }
    AddLoft(tris, rings, 12, true, true, 0.05, 255)
    if addTuft then
        AddCurvedBlade(tris, {
            Vector(-rMid * 0.65, 0, -3.8),
            Vector(-rMid * 1.45, 0, -5.8),
            Vector(-rMid * 1.95, 0, -7.8),
        }, { 1.25, 0.82, 0.08 }, { 0.92, 0.60, 0.06 }, Vector(0, 1, 0), colTop, colTop, colBot, 0.05)
        AddCurvedBlade(tris, {
            Vector(-rMid * 0.55, 0, -6.2),
            Vector(-rMid * 1.25, 0, -8.0),
            Vector(-rMid * 1.65, 0, -9.6),
        }, { 0.95, 0.62, 0.07 }, { 0.72, 0.48, 0.05 }, Vector(0, 1, 0), colTop, colBot, colBot, 0.05)
    end
    return CompileMesh(tris)
end

-- Sculpted 4-toe snow-white wolf paw with dark paw pads underneath!
local function BuildWolfPawMesh()
    local tris = {}
    AddSculptSphere(tris, Vector(1.5, 0, 1.35), 3.45, 2.75, 1.58, 14, 10, function(_, _, z)
        return (z < 0.35) and PAL.pawPad or PAL.whiteFur
    end, 0.04, 255)
    local toes = {
        { x = 3.95, y = -1.85, r = 0.88 },
        { x = 4.65, y = -0.64, r = 0.96 },
        { x = 4.65, y =  0.64, r = 0.96 },
        { x = 3.95, y =  1.85, r = 0.88 },
    }
    for _, t in ipairs(toes) do
        AddSculptSphere(tris, Vector(t.x, t.y, 1.05), 1.42, t.r, 1.02, 10, 8, function(_, _, z)
            return (z < 0.35) and PAL.pawPad or PAL.whiteFur
        end, 0.04, 255)
    end
    return CompileMesh(tris)
end

-- Extra-plush flowing wolf tail segment with layered fur tufts!
local function BuildTailSegMesh(colA, colB, rA, rB, addSideFluff)
    local tris = {}
    local rings = {
        { center = Vector( 0.5, 0, 0), right = Vector(0, 1, 0), up = Vector(0, 0, 1), rx = rA * 0.90, ry = rA * 0.90, col = colA },
        { center = Vector(-2.2, 0, 0), right = Vector(0, 1, 0), up = Vector(0, 0, 1), rx = (rA + rB) * 0.55, ry = (rA + rB) * 0.55, col = MixCol(colA, colB, 0.45) },
        { center = Vector(-5.8, 0, 0), right = Vector(0, 1, 0), up = Vector(0, 0, 1), rx = rB, ry = rB, col = colB },
    }
    AddLoft(tris, rings, 12, true, true, 0.06, 255)
    if addSideFluff then
        for _, side in ipairs({ 1, -1 }) do
            AddCurvedBlade(tris, {
                Vector(-1.2, side * (rA * 0.6), 0),
                Vector(-3.8, side * (rA * 1.15), -0.4),
                Vector(-6.2, side * (rA * 0.95), -0.8),
            }, { 1.45, 0.95, 0.08 }, { 1.10, 0.72, 0.06 }, Vector(0, 0, 1), colA, colB, colB, 0.05)
        end
    end
    return CompileMesh(tris)
end

-- Sculpted contoured MCPD K-9 Tactical Vest & Drop-Leg Holster!
local function BuildMCPDVestMesh()
    local tris = {}
    local rings = {
        { center = Vector(0.4, 0, -4.2), right = Vector(1, 0, 0), up = Vector(0, 1, 0), rx = 6.2, ry = 7.2, col = PAL.vestNavy },
        { center = Vector(0.6, 0,  1.5), right = Vector(1, 0, 0), up = Vector(0, 1, 0), rx = 6.9, ry = 7.9, col = PAL.vestNavy },
        { center = Vector(0.5, 0,  7.5), right = Vector(1, 0, 0), up = Vector(0, 1, 0), rx = 7.3, ry = 8.5, col = PAL.vestNavy },
        { center = Vector(0.3, 0,  9.2), right = Vector(1, 0, 0), up = Vector(0, 1, 0), rx = 6.3, ry = 7.1, col = PAL.vestStrap },
    }
    AddLoft(tris, rings, 16, true, true, 0.14, 255)
    for _, side in ipairs({ 1, -1 }) do
        AddCurvedBlade(tris, {
            Vector( 3.2, side * 4.8,  8.4),
            Vector( 0.4, side * 5.2, 12.2),
            Vector(-3.0, side * 4.8,  8.4),
        }, { 1.45, 1.55, 1.45 }, { 0.65, 0.68, 0.65 }, Vector(0, 1, 0), PAL.vestStrap, PAL.vestStrap, PAL.vestStrap, 0.12)
    end
    -- Gold shield badge on upper-left chest
    AddSculptSphere(tris, Vector(7.45, 3.6, 5.2), 0.48, 1.32, 1.62, 12, 10, function() return PAL.goldBadge end, 0.62, 255)
    return CompileMesh(tris)
end

local function BuildThighHolsterMesh()
    local tris = {}
    local strapRings = {
        { center = Vector(0, 0,  1.2), right = Vector(1, 0, 0), up = Vector(0, 1, 0), rx = 4.4, ry = 4.4, col = PAL.vestStrap },
        { center = Vector(0, 0, -1.2), right = Vector(1, 0, 0), up = Vector(0, 1, 0), rx = 4.3, ry = 4.3, col = PAL.vestStrap },
    }
    AddLoft(tris, strapRings, 12, true, true, 0.12, 255)
    AddSculptSphere(tris, Vector(0.4, -4.7, -0.5), 2.1, 1.35, 3.6, 10, 8, function() return PAL.holsterBlk end, 0.18, 255)
    AddCurvedBlade(tris, {
        Vector( 0.4, -4.8, 2.2),
        Vector(-1.4, -4.9, 4.4),
        Vector(-2.6, -4.9, 5.2),
    }, { 1.05, 0.98, 0.85 }, { 0.68, 0.65, 0.58 }, Vector(0, 1, 0), PAL.gunMetal, PAL.holsterBlk, PAL.gunMetal, 0.25)
    return CompileMesh(tris)
end

local function EnsureAngelMeshes()
    if ANGEL_MESHES then return ANGEL_MESHES end
    local glassFrame, glassLens = BuildAngelGlassesMeshes()
    ANGEL_MESHES = {
        Head        = BuildAngelHeadMesh(),
        EarL        = BuildAngelEarMesh( 1),
        EarR        = BuildAngelEarMesh(-1),
        Tongue      = BuildAngelTongueMesh(),
        EyesOpen    = BuildAngelEyesOpenMesh(),
        EyesClosed  = BuildAngelEyesClosedMesh(),
        GlassFrame  = glassFrame,
        GlassLens   = glassLens,
        Torso       = BuildAngelTorsoMesh(),
        Neck        = BuildLimbSegMesh(PAL.furCyan, PAL.whiteFur, 3.6, 3.8, 4.3, false),
        UpperArm    = BuildLimbSegMesh(PAL.furCyan, PAL.furCyan, 2.75, 2.45, 2.15, true),
        ForeArm     = BuildLimbSegMesh(PAL.furCyan, PAL.whiteFur, 2.15, 1.95, 1.75, true),
        Thigh       = BuildLimbSegMesh(PAL.furCyan, PAL.furCyan, 3.85, 3.35, 2.55, true),
        Shin        = BuildLimbSegMesh(PAL.furCyan, PAL.whiteFur, 2.55, 2.15, 1.75, true),
        Hock        = BuildLimbSegMesh(PAL.whiteFur, PAL.whiteFur, 1.75, 1.55, 1.45, false),
        Paw         = BuildWolfPawMesh(),
        TailBase    = BuildTailSegMesh(PAL.furCyan, PAL.furSky, 2.8, 3.8, true),
        TailMid     = BuildTailSegMesh(PAL.furSky,  PAL.furCyan, 3.8, 4.2, true),
        TailTip     = BuildTailSegMesh(PAL.whiteFur, PAL.whiteFur, 3.9, 0.35, false),
        BellyBulge  = (function()
            local t = {}
            AddSculptSphere(t, Vector(0, 0, 0), 5.6, 5.8, 5.8, 16, 12, function(_, _, z)
                return (z < -1.5) and PAL.whiteShade or PAL.whiteFur
            end, 0.04, 255)
            return CompileMesh(t)
        end)(),
        Vest        = BuildMCPDVestMesh(),
        Holster     = BuildThighHolsterMesh(),
    }
    return ANGEL_MESHES
end

local function DrawSculptMesh(mObj, worldPos, worldAng, scaleVec, mat)
    if not mObj then return end
    local mtx = Matrix()
    mtx:Translate(worldPos)
    mtx:Rotate(worldAng)
    if scaleVec then mtx:Scale(scaleVec) end
    render.SetMaterial(mat or AngelFurMat)
    cam.PushModelMatrix(mtx)
        mObj:Draw()
    cam.PopModelMatrix()
end

-- ============================================================================
-- ENTITY LIFECYCLE & SMOOTH 60-144 FPS PROCEDURAL ANIMATION
-- ============================================================================

function ENT:Initialize()
    self:SetRenderBounds(Vector(-72, -72, -12), Vector(72, 72, 128))
    self.RenderPos   = self:GetPos()
    self.RenderYaw   = self:GetAngles().y
    self.WalkPhase   = 0
    self.QuadBlend   = 0
    self.SitBlend    = 0
    self.SpeedSmooth = 0
    self.LeanSmooth  = 0
    self.LookYaw     = 0
    self.LookPitch   = 0
    self.NextBlinkAt = CurTime() + math.Rand(2.2, 4.5)
    self.BlinkEndAt  = 0
    self.EarFlickL   = 0
    self.EarFlickR   = 0
    self.NextFlickAt = CurTime() + math.Rand(1.8, 5.0)
    self.HeldMdl     = nil
    self.HeldMdlPath = ""
    self.Hearts      = {}
    self.NextHeart   = 0
end

function ENT:OnRemove()
    if IsValid(self.HeldMdl) then self.HeldMdl:Remove() end
end

function ENT:Draw()
    local meshes = EnsureAngelMeshes()
    local now    = CurTime()
    local ft     = math.Clamp(FrameTime(), 0.001, 0.08)

    -- Stomach visibility isolation: ONLY render Angel to players inside that exact same stomach!
    local myStomach = self:GetNWEntity("BG_ActiveStomach", NULL)
    if IsValid(myStomach) then
        local lp = LocalPlayer()
        if not IsValid(lp) or not lp:GetNWBool("BG_Swallowed", false) or lp:GetNWEntity("BG_ActiveStomach", NULL) ~= myStomach then
            return
        end
    end

    -- 1. ULTRA-SMOOTH 60-144 FPS INTERPOLATION
    local netPos = self:GetPos()
    local netYaw = self:GetAngles().y
    if (not self.RenderPos) or self.RenderPos:DistToSqr(netPos) > (240 * 240) then
        self.RenderPos = netPos
        self.RenderYaw = netYaw
    else
        self.RenderPos = LerpVector(math.Clamp(ft * 20, 0, 1), self.RenderPos, netPos)
        self.RenderYaw = LerpAngle(math.Clamp(ft * 16, 0, 1), Angle(0, self.RenderYaw or netYaw, 0), Angle(0, netYaw, 0)).y
    end

    -- Smooth speed, posture blends, & turn banking
    self.SpeedSmooth = Lerp(math.Clamp(ft * 10, 0, 1), self.SpeedSmooth or 0, self:GetMoveSpeed())
    local spd        = self.SpeedSmooth
    local moveAmt    = math.Clamp(spd / 135, 0, 1)

    local targetQ    = self:GetIsQuadruped() and 1.0 or 0.0
    self.QuadBlend   = Lerp(math.Clamp(ft * 7.5, 0, 1), self.QuadBlend or 0, targetQ)
    local q          = self.QuadBlend

    local targetSit  = (self:GetIsSitting() and q < 0.25) and 1.0 or 0.0
    self.SitBlend    = Lerp(math.Clamp(ft * 7.0, 0, 1), self.SitBlend or 0, targetSit)
    local sit        = self.SitBlend

    local targetLean = math.Clamp((self:GetTurnRate() or 0) * -0.065 * math.Clamp(spd / 120, 0, 1.4), -16, 16)
    self.LeanSmooth  = Lerp(math.Clamp(ft * 8.5, 0, 1), self.LeanSmooth or 0, targetLean)
    local lean       = self.LeanSmooth

    -- Living ambient states
    local patting      = now < self:GetPatUntil()
    local pattingOwner = now < self:GetPattingOwnerUntil()
    local happy        = patting or pattingOwner or (now < self:GetHappyUntil()) or self:GetAskingGoodJob()
    local mcpdMode     = self:GetMCPDMode()
    local belly        = self:GetBellyFullness()
    local struggle     = now < self:GetStruggleUntil()

    if now >= (self.NextBlinkAt or 0) then
        self.BlinkEndAt  = now + 0.14
        self.NextBlinkAt = now + math.Rand(2.6, 5.4)
    end
    local eyesClosed = patting or (now < (self.BlinkEndAt or 0))

    if now >= (self.NextFlickAt or 0) then
        if math.random() < 0.5 then self.EarFlickL = now + 0.24 else self.EarFlickR = now + 0.24 end
        self.NextFlickAt = now + math.Rand(2.0, 5.8)
    end
    local flickL = (now < (self.EarFlickL or 0)) and (math.sin((self.EarFlickL - now) / 0.24 * math.pi) * 15) or 0
    local flickR = (now < (self.EarFlickR or 0)) and (math.sin((self.EarFlickR - now) / 0.24 * math.pi) * 15) or 0

    local hopAge = now - self:GetHopStart()
    local hopZ   = (hopAge >= 0 and hopAge < 0.42) and (math.sin((hopAge / 0.42) * math.pi) * 18) or 0

    -- Natural stride & rotary gallop gait phase
    local stepFreq   = (spd > 5) and (spd * (0.056 + q * 0.022)) or 0
    self.WalkPhase   = (self.WalkPhase or 0) + ft * stepFreq
    local ph         = self.WalkPhase
    local breath     = math.sin(now * 2.4)
    local biBob      = math.abs(math.sin(ph)) * 2.1 * moveAmt * (1 - q)
    local quadBound  = math.sin(ph * 1.15) * 3.8 * moveAmt * q
    local spineFlex  = math.cos(ph * 1.15) * 10.5 * moveAmt * q
    local hipSwayY   = math.sin(ph) * 1.1 * moveAmt * (1 - q)
    local hipYaw     = math.sin(ph) * 6.5 * moveAmt * (1 - q)

    local basePos    = self.RenderPos + Vector(0, 0, hopZ)
    local baseAng    = Angle(0, self.RenderYaw, 0)

    -- Real-world light sampling
    local lCol = render.GetLightColor(basePos + Vector(0, 0, 38))
    local lr = math.Clamp(0.58 + lCol.x * 0.50, 0.54, 1.14)
    local lg = math.Clamp(0.58 + lCol.y * 0.50, 0.54, 1.14)
    local lb = math.Clamp(0.60 + lCol.z * 0.50, 0.56, 1.16)
    render.SetColorModulation(lr, lg, lb)

    -- ========================================================================
    -- 1. TORSO & NECK
    -- ========================================================================
    local torsoZ     = Lerp(q, Lerp(sit, 36.2, 23.8) + biBob + breath * 0.35, 22.8 + quadBound)
    local torsoX     = Lerp(q, Lerp(sit, 0.0, -3.5), -1.0)
    local torsoPitch = Lerp(q, Lerp(sit, 4.0 + moveAmt * 6.5, -6.0), 75.0 + spineFlex)
    local torsoLocalPos = Vector(torsoX, hipSwayY, torsoZ)
    local torsoLocalAng = Angle(torsoPitch, hipYaw, lean)

    local torsoPos, torsoAng = LocalToWorld(torsoLocalPos, torsoLocalAng, basePos, baseAng)
    local breathSc = Vector(1 + breath * 0.015, 1 + breath * 0.018, 1)
    DrawSculptMesh(meshes.Torso, torsoPos, torsoAng, breathSc)

    if belly > 0.06 then
        local jiggle = struggle and Vector(math.sin(now * 28) * 1.4, math.cos(now * 24) * 1.6, math.sin(now * 20) * 1.1) or Vector(0, 0, 0)
        local bPos, bAng = LocalToWorld(Vector(4.2 + belly * 2.8, 0, -2.5) + jiggle, Angle(0, 0, 0), torsoPos, torsoAng)
        DrawSculptMesh(meshes.BellyBulge, bPos, bAng, Vector(0.85 + belly * 0.55, 0.92 + belly * 0.52, 0.92 + belly * 0.42))
    end

    local neckBasePos, neckBaseAng = LocalToWorld(Vector(0.6, 0, 11.4), Angle(Lerp(q, -4, -52), 0, 0), torsoPos, torsoAng)
    DrawSculptMesh(meshes.Neck, neckBasePos + neckBaseAng:Up() * 7.8, neckBaseAng, Vector(0.88, 0.92, 0.85))

    -- ========================================================================
    -- 2. HEAD WITH LIVE LOOK-AT, TALL CONCAVE EARS, GLASSES & EXPRESSIONS!
    -- ========================================================================
    local headAttachPos, headAttachAng = LocalToWorld(Vector(0.8, 0, 9.2), Angle(Lerp(q, 0, -18), 0, -lean * 0.55), neckBasePos, neckBaseAng)

    local lookTarget = self:GetLookTarget()
    if not IsValid(lookTarget) then lookTarget = self:GetOwnerPlayer() end
    local goalLookYaw, goalLookPitch = 0, 0
    if IsValid(lookTarget) then
        local tEye = lookTarget:IsPlayer() and lookTarget:EyePos() or (lookTarget:WorldSpaceCenter() + Vector(0, 0, 8))
        if tEye:DistToSqr(headAttachPos) < (950 * 950) then
            local toT = (tEye - headAttachPos):Angle()
            goalLookYaw   = math.Clamp(math.AngleDifference(toT.y, self.RenderYaw), -52, 52)
            goalLookPitch = math.Clamp(math.AngleDifference(toT.p, 0), -26, 28)
        end
    end
    self.LookYaw   = Lerp(math.Clamp(ft * 6.5, 0, 1), self.LookYaw or 0, goalLookYaw)
    self.LookPitch = Lerp(math.Clamp(ft * 6.5, 0, 1), self.LookPitch or 0, goalLookPitch)

    local patNod   = patting and (7.5 + math.sin(now * 9.5) * 5.2) or 0
    local idleTilt = (self:GetHeadTilt() or 0) + (patting and (math.sin(now * 4.8) * 9.5) or (happy and (math.sin(now * 4.2) * 5.5) or (math.sin(now * 1.4) * 2.0)))
    local headWorldAng = Angle(
        math.Clamp(self.LookPitch + patNod + Lerp(q, 0, -4), -32, 34),
        self.RenderYaw + self.LookYaw,
        idleTilt + lean * 0.35
    )

    DrawSculptMesh(meshes.Head, headAttachPos, headWorldAng)
    DrawSculptMesh(eyesClosed and meshes.EyesClosed or meshes.EyesOpen, headAttachPos, headWorldAng)

    local tongueAng = headWorldAng + Angle((happy and math.sin(now * 10) * 4.0 or 0) + breath * 1.4, 0, 0)
    DrawSculptMesh(meshes.Tongue, headAttachPos, tongueAng)

    -- Tall outward-tilted (~22°) concave wolf ears matching reference angle!
    local earPitch = Lerp(q, 0, -24) + (patting and -14 or 0) + (happy and 4 or 0)
    local earRoll  = patting and 14 or (q * 10)
    local earLPos, earLAng = LocalToWorld(Vector(-1.1,  4.45, 6.2), Angle(earPitch + flickL, -10, -22 - earRoll - flickL * 0.5), headAttachPos, headWorldAng)
    local earRPos, earRAng = LocalToWorld(Vector(-1.1, -4.45, 6.2), Angle(earPitch + flickR,  10,  22 + earRoll + flickR * 0.5), headAttachPos, headWorldAng)
    DrawSculptMesh(meshes.EarL, earLPos, earLAng)
    DrawSculptMesh(meshes.EarR, earRPos, earRAng)

    DrawSculptMesh(meshes.GlassFrame, headAttachPos, headWorldAng)

    -- ========================================================================
    -- 3. ARTICULATED ARMS (NO WEIRD ARM-WAVING!) & DIGITIGRADE WOLF LEGS
    -- ========================================================================
    for _, side in ipairs({ 1, -1 }) do
        local biPhase   = ph + ((side == 1) and math.pi or 0)
        local qfPhase   = ph * 1.15 + ((side == 1) and 0.0 or 0.72)

        -- Natural subtle breathing sway when idle; clean swing while walking (no upward arm wave!)
        local idleArm   = breath * 2.2 * side
        local biShPitch = math.sin(biPhase) * 26 * moveAmt + idleArm * (1 - moveAmt)
        local biElPitch = -math.max(0, math.sin(biPhase)) * 30 * moveAmt - 12
        local qShPitch  = math.sin(qfPhase) * 42 * moveAmt - 82
        local qElPitch  = math.max(0, -math.cos(qfPhase)) * 46 * moveAmt + 16

        -- Gentle comforting head-pat ONLY when inside another creature's stomach!
        if pattingOwner and q < 0.25 and side == -1 then
            biShPitch = -86 + math.sin(now * 6.5) * 9
            biElPitch = -24 + math.sin(now * 6.5) * 8
        elseif sit > 0.15 and q < 0.25 then
            biShPitch = Lerp(sit, biShPitch, -18)
            biElPitch = Lerp(sit, biElPitch, -10)
        end

        local shPitch = Lerp(q, biShPitch, qShPitch)
        local elPitch = Lerp(q, biElPitch, qElPitch)
        local shRoll  = side * Lerp(q, 11, 2)

        local shPos, shAng = LocalToWorld(Vector(Lerp(q, 0.8, 1.8), side * Lerp(q, 8.2, 6.2), 7.8), Angle(shPitch, 0, shRoll), torsoPos, torsoAng)
        DrawSculptMesh(meshes.UpperArm, shPos, shAng, Vector(1, 1, 1.12))

        local elPos, elAng = LocalToWorld(Vector(0, 0, -10.8), Angle(elPitch, 0, -shRoll * 0.5), shPos, shAng)
        DrawSculptMesh(meshes.ForeArm, elPos, elAng, Vector(1, 1, 1.05))

        local handPos, handAng = LocalToWorld(Vector(0, 0, -10.2), Angle(Lerp(q, 72, 12), 0, 0), elPos, elAng)
        DrawSculptMesh(meshes.Paw, handPos, handAng, Vector(0.76, 0.76, 0.76))

        -- ---- HIND DIGITIGRADE WOLF LEGS ----
        local biHipPh   = ph + ((side == 1) and 0 or math.pi)
        local qhPhase   = ph * 1.15 + math.pi + ((side == 1) and 0.0 or 0.65)

        local biThPitch = -math.sin(biHipPh) * 30 * moveAmt - 14
        local biKnPitch = math.max(0, math.sin(biHipPh + 0.6)) * 42 * moveAmt + 28
        local biHkPitch = -28 - math.max(0, math.sin(biHipPh + 0.6)) * 22 * moveAmt

        if sit > 0.05 and q < 0.25 then
            biThPitch = Lerp(sit, biThPitch, -78)
            biKnPitch = Lerp(sit, biKnPitch, 74)
            biHkPitch = Lerp(sit, biHkPitch, -64)
        end

        local qThPitch  = math.sin(qhPhase) * 44 * moveAmt - 96
        local qKnPitch  = 42 + math.max(0, math.cos(qhPhase)) * 38 * moveAmt
        local qHkPitch  = -38 - math.max(0, math.cos(qhPhase)) * 24 * moveAmt

        local thPitch   = Lerp(q, biThPitch, qThPitch)
        local knPitch   = Lerp(q, biKnPitch, qKnPitch)
        local hkPitch   = Lerp(q, biHkPitch, qHkPitch)

        local hipPos, hipAng = LocalToWorld(Vector(-0.4, side * 5.2, -9.2), Angle(thPitch, 0, side * 3), torsoPos, torsoAng)
        DrawSculptMesh(meshes.Thigh, hipPos, hipAng, Vector(1, 1, 1.18))

        if mcpdMode and side == -1 then
            local holPos, holAng = LocalToWorld(Vector(0, 0, -5.0), Angle(0, 0, 0), hipPos, hipAng)
            DrawSculptMesh(meshes.Holster, holPos, holAng)
        end

        local knPos, knAng = LocalToWorld(Vector(0, 0, -11.4), Angle(knPitch, 0, 0), hipPos, hipAng)
        DrawSculptMesh(meshes.Shin, knPos, knAng, Vector(1, 1, 0.96))

        local hkPos, hkAng = LocalToWorld(Vector(0, 0, -9.2), Angle(hkPitch, 0, 0), knPos, knAng)
        DrawSculptMesh(meshes.Hock, hkPos, hkAng, Vector(1, 1, 0.62))

        local pawPos, _ = LocalToWorld(Vector(0, 0, -5.8), Angle(0, 0, 0), hkPos, hkAng)
        local pawPitch = Lerp(sit, -math.max(0, math.sin(biHipPh)) * 14 * moveAmt * (1 - q), -8)
        DrawSculptMesh(meshes.Paw, pawPos, Angle(pawPitch, self.RenderYaw, 0), Vector(1.02, 0.96, 0.95))
    end

    -- ========================================================================
    -- 4. EXTRA-PLUSH FLOWING WOLF TAIL
    -- ========================================================================
    local wagSpeed = (patting or happy) and 13.5 or (spd > 10 and 8.5 or 3.6)
    local wagAmp   = (patting or happy) and 22.0 or (spd > 10 and 12.0 or 8.5)
    local tPos, tAng = LocalToWorld(Vector(-4.6, 0, -8.5), Angle(Lerp(q, -22 + sit * 30, -58), math.sin(now * wagSpeed) * wagAmp - lean * 1.1, 0), torsoPos, torsoAng)

    local tailSegs = {
        { m = meshes.TailBase, sc = Vector(1.0, 1.0, 1.0), dp = -8,  lag = 0.0 },
        { m = meshes.TailMid,  sc = Vector(1.0, 1.0, 1.0), dp = -10, lag = 0.55 },
        { m = meshes.TailMid,  sc = Vector(1.0, 1.06, 1.06), dp = -8, lag = 1.10 },
        { m = meshes.TailMid,  sc = Vector(0.95, 0.98, 0.98), dp = -4, lag = 1.65 },
        { m = meshes.TailTip,  sc = Vector(1.14, 1.04, 1.04), dp =  4, lag = 2.20 },
    }
    for _, ts in ipairs(tailSegs) do
        local segYaw = math.sin(now * wagSpeed - ts.lag) * (wagAmp * 0.65)
        tAng = tAng + Angle(ts.dp * (1 - q * 0.55), segYaw * 0.35, 0)
        DrawSculptMesh(ts.m, tPos, tAng, ts.sc)
        tPos = tPos - tAng:Forward() * 5.2
    end

    -- ========================================================================
    -- 5. SCULPTED MCPD K-9 TACTICAL VEST & CRISP "MCPD" LETTERING!
    -- ========================================================================
    if mcpdMode then
        DrawSculptMesh(meshes.Vest, torsoPos, torsoAng)

        render.SetColorModulation(1, 1, 1)
        local frontPos, frontAng = LocalToWorld(Vector(7.25, 0, 1.8), Angle(0, 90, 90), torsoPos, torsoAng)
        cam.Start3D2D(frontPos, frontAng, 0.095)
            draw.SimpleText("MCPD", "TBMG_Angel_VestFont", 0, 0, Color(242, 248, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        cam.End3D2D()

        local backPos, backAng = LocalToWorld(Vector(-7.15, 0, 1.8), Angle(0, -90, 90), torsoPos, torsoAng)
        cam.Start3D2D(backPos, backAng, 0.105)
            draw.SimpleText("MCPD", "TBMG_Angel_VestFont", 0, 0, Color(242, 248, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        cam.End3D2D()
        render.SetColorModulation(lr, lg, lb)
    end

    -- ========================================================================
    -- 6. TRANSLUCENT GLASS LENSES
    -- ========================================================================
    render.SetColorModulation(1, 1, 1)
    DrawSculptMesh(meshes.GlassLens, headAttachPos, headWorldAng, nil, AngelGlassMat)

    -- ========================================================================
    -- 7. CAUGHT PROP OR LIVE GRENADE CARRIED IN ANGEL'S MOUTH!
    -- ========================================================================
    if self:GetHoldingGrenade() or self:GetHoldingProp() then
        local mdlPath = self:GetHoldingGrenade() and "models/weapons/w_grenade.mdl" or self:GetHeldPropModel()
        if mdlPath and mdlPath ~= "" then
            if (not IsValid(self.HeldMdl)) or self.HeldMdlPath ~= mdlPath then
                if IsValid(self.HeldMdl) then self.HeldMdl:Remove() end
                self.HeldMdl = ClientsideModel(mdlPath, RENDERGROUP_OPAQUE)
                self.HeldMdlPath = mdlPath
                if IsValid(self.HeldMdl) then self.HeldMdl:SetNoDraw(true) end
            end
            if IsValid(self.HeldMdl) then
                local mPos, mAng = LocalToWorld(Vector(12.6, 0, -4.1), Angle(0, 90, 0), headAttachPos, headWorldAng)
                self.HeldMdl:SetPos(mPos)
                self.HeldMdl:SetAngles(mAng)
                local sc = self:GetHoldingGrenade() and 1.0 or 0.55
                local mat = Matrix()
                mat:Scale(Vector(sc, sc, sc))
                self.HeldMdl:EnableMatrix("RenderMultiply", mat)
                self.HeldMdl:DrawModel()
            end
        end
    elseif IsValid(self.HeldMdl) then
        self.HeldMdl:Remove()
        self.HeldMdl = nil
        self.HeldMdlPath = ""
    end

    -- ========================================================================
    -- 8. FLOATING SPARKLES WHEN HAPPY OR GETTING HEAD RUBS!
    -- ========================================================================
    if (patting or happy) and now >= (self.NextHeart or 0) then
        self.NextHeart = now + (patting and 0.14 or 0.42)
        self.Hearts[#self.Hearts + 1] = {
            pos  = headAttachPos + Vector(math.Rand(-12, 12), math.Rand(-12, 12), 11),
            vel  = Vector(math.Rand(-7, 7), math.Rand(-7, 7), math.Rand(20, 32)),
            born = now,
            life = 1.0,
        }
    end
    if #self.Hearts > 0 then
        render.SetMaterial(SparkleMat)
        for i = #self.Hearts, 1, -1 do
            local h = self.Hearts[i]
            local age = now - h.born
            if age >= h.life then
                table.remove(self.Hearts, i)
            else
                h.pos = h.pos + h.vel * ft
                local a = math.floor((1 - age / h.life) * 230)
                render.DrawSprite(h.pos, 9, 9, Color(115, 232, 255, a))
            end
        end
    end
end

-- ============================================================================
-- CLEAN INTERACTION PROMPT WHEN AIMING AT ANGEL (NORMAL OR POLICE K-9)
-- ============================================================================

hook.Add("HUDPaint", "TBMG_Angel_HUDPrompts", function()
    local lp = LocalPlayer()
    if not IsValid(lp) or not lp:Alive() then return end

    local tr = lp:GetEyeTrace()
    if not tr or not IsValid(tr.Entity) then return end
    local cls = tr.Entity:GetClass()
    if cls ~= "ent_tbmg_angel" and cls ~= "ent_tbmg_angel_police" then return end
    local angel = tr.Entity
    if lp:GetPos():DistToSqr(angel:GetPos()) > (175 * 175) then return end

    local headThresh = angel:GetPos().z + (angel:GetIsQuadruped() and 24 or 46)
    local aimingHead = tr.HitPos and (tr.HitPos.z >= headThresh)
    local sw, sh     = ScrW(), ScrH()
    local badge      = angel:GetMCPDMode() and "Angel [MCPD K-9 Partner]" or "Angel"
    local isFollow   = angel.GetIsFollowing and angel:GetIsFollowing() or false

    local cvEat = GetConVar("tbmg_angel_can_eat_player")
    local cvHng = GetConVar("tbmg_angel_hunger")
    local hungerOn = (cvEat and cvEat:GetBool()) and (cvHng and cvHng:GetBool())

    if aimingHead then
        draw.SimpleTextOutlined(
            badge .. " — Press [E] for Head Rubs!",
            "TBMG_Angel_HUDTitle",
            sw * 0.5, sh * 0.57,
            Color(135, 235, 255),
            TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER,
            1, Color(0, 0, 0, 220)
        )
    else
        local followHint = isFollow and "Press [E] to Wait Here" or "Press [E] to Follow You"
        local tip
        if angel:GetAskingGoodJob() then
            tip = "\"Did I do a good job?\" (Aim at Angel's HEAD & press [E] for Head Rubs!)"
        elseif hungerOn then
            local hunger = math.floor(angel:GetHunger() or 0)
            tip = followHint .. "  |  Aim at Head + [E] to Pet  |  Hunger: " .. hunger .. "%"
        else
            tip = followHint .. "  |  Aim at Head + [E] to Pet  |  Hold C + Right-Click for Menu"
        end
        draw.SimpleTextOutlined(
            badge .. " — " .. tip,
            "TBMG_Angel_HUDSub",
            sw * 0.5, sh * 0.57,
            Color(225, 245, 255),
            TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER,
            1, Color(0, 0, 0, 220)
        )
    end
end)
