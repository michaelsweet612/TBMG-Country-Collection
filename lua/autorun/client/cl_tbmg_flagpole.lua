--[[===========================================================================
    TBMG Country Flagpoles — Shared 3D Pole & Billowing Cloth Mesh Renderer
    ---------------------------------------------------------------------------
    Renders a proud ~236u flagpole (tiered stone/concrete pedestal, brushed
    aluminum shaft, cleat, taut halyard rope, pulley truck, golden finial orb)
    with a real-time 12x7 double-sided billowing 3D cloth mesh displaying the
    custom TBMG Country / TBMG Country USA flag textures!
===========================================================================--]]

if not CLIENT then return end

TBMG_FLAGPOLE = TBMG_FLAGPOLE or {}

local WhiteMat = Material("models/debug/debugwhite")
local FlagMatCache = {}

local POLE_HEIGHT = 232

local function GetFlagMaterial(matPath)
    if not FlagMatCache[matPath] then
        FlagMatCache[matPath] = Material(matPath, "smooth")
    end
    return FlagMatCache[matPath]
end

local function EnsurePoleAssets(ent)
    if not IsValid(ent.PoleCyl) then
        ent.PoleCyl = ClientsideModel("models/hunter/tubes/tube1x1x2.mdl", RENDERGROUP_OPAQUE)
        if not IsValid(ent.PoleCyl) then
            ent.PoleCyl = ClientsideModel("models/props_c17/oildrum001.mdl", RENDERGROUP_OPAQUE)
        end
        if IsValid(ent.PoleCyl) then
            ent.PoleCyl:SetNoDraw(true)
            ent.PoleCyl:SetMaterial("models/debug/debugwhite")
        end
    end
    if not IsValid(ent.PoleCube) then
        ent.PoleCube = ClientsideModel("models/hunter/blocks/cube025x025x025.mdl", RENDERGROUP_OPAQUE)
        if IsValid(ent.PoleCube) then
            ent.PoleCube:SetNoDraw(true)
            ent.PoleCube:SetMaterial("models/debug/debugwhite")
        end
    end
    if not IsValid(ent.FinialSphere) then
        ent.FinialSphere = ClientsideModel("models/hunter/misc/sphere025x025.mdl", RENDERGROUP_OPAQUE)
        if IsValid(ent.FinialSphere) then
            ent.FinialSphere:SetNoDraw(true)
            ent.FinialSphere:SetMaterial("models/debug/debugwhite")
        end
    end
end

local function DrawPart(mdl, ent, localPos, localAng, scaleVec, r, g, b)
    if not IsValid(mdl) then return end
    local m = Matrix()
    m:Scale(scaleVec)
    mdl:SetPos(ent:LocalToWorld(localPos))
    mdl:SetAngles(ent:LocalToWorldAngles(localAng))
    mdl:EnableMatrix("RenderMultiply", m)
    render.SetColorModulation(r, g, b)
    mdl:DrawModel()
end

function TBMG_FLAGPOLE.Cleanup(ent)
    if IsValid(ent.PoleCyl)      then ent.PoleCyl:Remove()      end
    if IsValid(ent.PoleCube)     then ent.PoleCube:Remove()     end
    if IsValid(ent.FinialSphere) then ent.FinialSphere:Remove() end
end

function TBMG_FLAGPOLE.Draw(ent, flagMatPath, flagW, flagH)
    EnsurePoleAssets(ent)
    local cube   = ent.PoleCube
    local sphere = ent.FinialSphere
    if not IsValid(cube) then return end

    flagW = flagW or 106
    flagH = flagH or 64

    local ang0 = Angle(0, 0, 0)

    -- ========================================================================
    -- 1. STONE PEDESTAL BASE, BRUSHED STEEL POLE, CLEAT, HALYARD, & GOLD FINIAL
    -- ========================================================================
    render.MaterialOverride(WhiteMat)

    -- Tiered Octagonal-Look Concrete Pedestal Base
    DrawPart(cube, ent, Vector(0, 0, 4.5),  ang0,            Vector(2.65, 2.65, 0.76), 0.44, 0.45, 0.48)
    DrawPart(cube, ent, Vector(0, 0, 4.5),  Angle(0, 45, 0), Vector(2.65, 2.65, 0.76), 0.44, 0.45, 0.48)
    DrawPart(cube, ent, Vector(0, 0, 12.0), ang0,            Vector(1.85, 1.85, 0.65), 0.54, 0.55, 0.58)
    DrawPart(cube, ent, Vector(0, 0, 12.0), Angle(0, 45, 0), Vector(1.85, 1.85, 0.65), 0.54, 0.55, 0.58)
    -- Chrome Collar Flange
    DrawPart(cube, ent, Vector(0, 0, 17.5), ang0,            Vector(0.95, 0.95, 0.35), 0.74, 0.76, 0.80)
    DrawPart(cube, ent, Vector(0, 0, 17.5), Angle(0, 45, 0), Vector(0.95, 0.95, 0.35), 0.74, 0.76, 0.80)

    -- Tall Brushed-Aluminum Tapered Pole Shaft (Octagonal double-cube prism for silky round silhouette!)
    DrawPart(cube, ent, Vector(0, 0, 74),  ang0,            Vector(0.46, 0.46, 9.8),  0.76, 0.78, 0.82)
    DrawPart(cube, ent, Vector(0, 0, 74),  Angle(0, 45, 0), Vector(0.46, 0.46, 9.8),  0.76, 0.78, 0.82)
    DrawPart(cube, ent, Vector(0, 0, 180), ang0,            Vector(0.36, 0.36, 9.0),  0.80, 0.82, 0.86)
    DrawPart(cube, ent, Vector(0, 0, 180), Angle(0, 45, 0), Vector(0.36, 0.36, 9.0),  0.80, 0.82, 0.86)

    -- Halyard Cleat at Hand Height + Pulley Truck at Top + Taut White Halyard Rope
    DrawPart(cube, ent, Vector(4.2, 0, 56),  ang0,            Vector(0.35, 0.14, 0.52), 0.52, 0.54, 0.58)
    DrawPart(cube, ent, Vector(2.4, 0, 227), ang0,            Vector(0.62, 0.42, 0.36), 0.68, 0.70, 0.74)
    DrawPart(cube, ent, Vector(3.8, 0, 141), ang0,            Vector(0.05, 0.05, 14.5), 0.92, 0.92, 0.88)

    -- Gleaming Golden Spherical Finial Orb at Peak (Z = 237)
    if IsValid(sphere) then
        DrawPart(sphere, ent, Vector(0, 0, POLE_HEIGHT + 5.5), ang0, Vector(0.76, 0.76, 0.76), 0.96, 0.78, 0.18)
    else
        DrawPart(cube, ent, Vector(0, 0, POLE_HEIGHT + 5.0), ang0, Vector(0.60, 0.60, 0.60), 0.96, 0.78, 0.18)
    end

    render.SetColorModulation(1, 1, 1)
    render.MaterialOverride(nil)

    -- ========================================================================
    -- 2. SMOOTH FULL-MAST <-> HALF-MAST ANIMATION + 12x7 BILLOWING CLOTH MESH
    -- ========================================================================
    local halfMast = ent.GetHalfMast and ent:GetHalfMast() or false
    local targetTopZ = halfMast and (POLE_HEIGHT - 84) or (POLE_HEIGHT - 6)
    ent.ClientFlagTopZ = Lerp(math.min(1, FrameTime() * 4.2), ent.ClientFlagTopZ or targetTopZ, targetTopZ)
    local topZ = ent.ClientFlagTopZ

    local flagMat = GetFlagMaterial(flagMatPath)
    if not flagMat then return end

    local cols = 12
    local rows = 7
    local now  = CurTime() + (ent:EntIndex() * 0.73)
    local gust = 0.78 + 0.22 * math.sin(now * 1.15)

    -- Precompute billowing vertex grid & subtle cloth-fold lighting
    local gridPos   = {}
    local gridShade = {}
    local gridU     = {}
    local gridV     = {}

    local startX = 4.2
    for ix = 0, cols do
        local u = ix / cols
        -- Wave amplitude grows smoothly from 0 at the hoist (pole) to full billow at the fly edge!
        local amp = (u ^ 1.25) * 9.5 * gust
        local phase1 = u * 6.8 - now * 6.2
        local phase2 = u * 13.4 - now * 10.6
        gridPos[ix]   = {}
        gridShade[ix] = {}
        gridU[ix]     = u

        for iz = 0, rows do
            local v = iz / rows
            gridV[iz] = v

            -- Slight vertical wave phase skew makes the lower fly edge flutter organically
            local vSkew = v * 1.15
            local wy = math.sin(phase1 + vSkew) * amp + math.sin(phase2 - v * 1.8) * (amp * 0.24)
            -- Slight natural gravity droop toward the outer fly tip
            local droop = (u ^ 1.55) * (6.5 + (1.0 - gust) * 5.0)
            local flutterZ = math.cos(phase1 * 1.3 + v * 2.0) * (u * 1.8)
            -- Subtle horizontal foreshortening so the cloth looks taut rather than stretchy
            local pullBack = math.abs(wy) * 0.14
            local lx = startX + u * flagW - pullBack
            local lz = (topZ - v * flagH) - droop + flutterZ

            gridPos[ix][iz] = ent:LocalToWorld(Vector(lx, wy, lz))

            -- Cloth-fold directional shading based on wave slope
            local slope = math.cos(phase1 + vSkew) * (0.65 + 0.35 * u)
            local shade = math.Clamp(math.floor(220 + slope * 35), 168, 255)
            gridShade[ix][iz] = shade
        end
    end

    -- Render crisp double-sided textured cloth (both front & back windings = 100% solid from all 360 deg!)
    render.SetMaterial(flagMat)
    local triCount = cols * rows * 4 -- 2 front + 2 back triangles per quad
    mesh.Begin(MATERIAL_TRIANGLES, triCount)
    for ix = 0, cols - 1 do
        local u0, u1 = gridU[ix], gridU[ix + 1]
        for iz = 0, rows - 1 do
            local v0, v1 = gridV[iz], gridV[iz + 1]

            local p00 = gridPos[ix][iz]
            local p10 = gridPos[ix + 1][iz]
            local p11 = gridPos[ix + 1][iz + 1]
            local p01 = gridPos[ix][iz + 1]

            local s00 = gridShade[ix][iz]
            local s10 = gridShade[ix + 1][iz]
            local s11 = gridShade[ix + 1][iz + 1]
            local s01 = gridShade[ix][iz + 1]

            -- Front Face (2 triangles)
            mesh.Position(p00) mesh.TexCoord(0, u0, v0) mesh.Color(s00, s00, s00, 255) mesh.AdvanceVertex()
            mesh.Position(p10) mesh.TexCoord(0, u1, v0) mesh.Color(s10, s10, s10, 255) mesh.AdvanceVertex()
            mesh.Position(p11) mesh.TexCoord(0, u1, v1) mesh.Color(s11, s11, s11, 255) mesh.AdvanceVertex()

            mesh.Position(p00) mesh.TexCoord(0, u0, v0) mesh.Color(s00, s00, s00, 255) mesh.AdvanceVertex()
            mesh.Position(p11) mesh.TexCoord(0, u1, v1) mesh.Color(s11, s11, s11, 255) mesh.AdvanceVertex()
            mesh.Position(p01) mesh.TexCoord(0, u0, v1) mesh.Color(s01, s01, s01, 255) mesh.AdvanceVertex()

            -- Back Face (reversed winding so never backface-culled from behind!)
            mesh.Position(p00) mesh.TexCoord(0, u0, v0) mesh.Color(s00, s00, s00, 255) mesh.AdvanceVertex()
            mesh.Position(p11) mesh.TexCoord(0, u1, v1) mesh.Color(s11, s11, s11, 255) mesh.AdvanceVertex()
            mesh.Position(p10) mesh.TexCoord(0, u1, v0) mesh.Color(s10, s10, s10, 255) mesh.AdvanceVertex()

            mesh.Position(p00) mesh.TexCoord(0, u0, v0) mesh.Color(s00, s00, s00, 255) mesh.AdvanceVertex()
            mesh.Position(p01) mesh.TexCoord(0, u0, v1) mesh.Color(s01, s01, s01, 255) mesh.AdvanceVertex()
            mesh.Position(p11) mesh.TexCoord(0, u1, v1) mesh.Color(s11, s11, s11, 255) mesh.AdvanceVertex()
        end
    end
    mesh.End()
end
