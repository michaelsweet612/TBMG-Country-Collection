--[[===========================================================================
    Police shields, held in the left arm, and the riot line's batons.

    riot       a curved clear shield, black rim, black band reading MCPD
    ballistic  a thick black armour plate with a viewing window, SWAT MCPD
===========================================================================--]]

local sin, cos, sqrt, max, min, pi = math.sin, math.cos, math.sqrt, math.max, math.min, math.pi

local Solid = CreateMaterial("tbmg_shield_solid_v1", "UnlitGeneric", { ["$basetexture"] = "color/white", ["$vertexcolor"] = "1", ["$nocull"] = "1" })
local Clear = CreateMaterial("tbmg_shield_clear_v1", "UnlitGeneric", { ["$basetexture"] = "color/white", ["$vertexcolor"] = "1",
    ["$vertexalpha"] = "1", ["$translucent"] = "1", ["$nocull"] = "1" })

-- letters as strokes in a box 4 wide and 6 tall
local LETTERS = {
    M = { { 0, 0, 0, 6, 2, 2.6, 4, 6, 4, 0 } },
    C = { { 4, 5.2, 3, 6, 1, 6, 0, 5, 0, 1, 1, 0, 3, 0, 4, 0.8 } },
    P = { { 0, 0, 0, 6, 3, 6, 4, 5, 4, 4, 3, 3, 0, 3 } },
    D = { { 0, 0, 0, 6, 2.6, 6, 4, 4.6, 4, 1.4, 2.6, 0, 0, 0 } },
    S = { { 4, 5.2, 3, 6, 1, 6, 0, 5, 0, 4, 1, 3, 3, 3, 4, 2, 4, 1, 3, 0, 1, 0, 0, 0.8 } },
    W = { { 0, 6, 0.8, 0, 2, 4, 3.2, 0, 4, 6 } },
    A = { { 0, 0, 2, 6, 4, 0 }, { 0.8, 2.2, 3.2, 2.2 } },
    T = { { 0, 6, 4, 6 }, { 2, 6, 2, 0 } },
}

--[[ A shield is bent round the officer. Positions on it are given as s (along the
     curve, + toward the officer's left, which is the reader's right), z (up) and
     how far out of the face. ]]
local function Bend(spec, s, z, out)
    local a, r = s / spec.radius, spec.radius + (out or 0)
    return Vector(spec.front - spec.radius + cos(a) * r, spec.side + sin(a) * r, z)
end

--- half the width at height z, rounded off at the corners
local function Half(spec, z)
    local d = min(z - spec.low, spec.high - z)
    local c = spec.corner
    if d >= c then return spec.half end
    return spec.half - (c - sqrt(max(0, c * c - (c - d) * (c - d))))
end

local function Quad(out, a, b, c, d, col, alpha)
    for _, p in ipairs({ a, b, c, a, c, d }) do out[#out + 1] = { p.x, p.y, p.z, col[1], col[2], col[3], alpha or 255 } end
end

local BLACK, RIM, WHITE, BOLT = { 20, 21, 24 }, { 14, 15, 17 }, { 236, 240, 244 }, { 70, 74, 80 }

--- a flat-faced strip from (s0, z0) to (s1, z1), `w` wide, lying on the shield `lift` out from it
local function Stroke(out, spec, s0, z0, s1, z1, w, lift, col)
    local ds, dz = s1 - s0, z1 - z0
    local l = sqrt(ds * ds + dz * dz)
    if l < 0.001 then return end
    ds, dz = ds / l, dz / l
    local ns, nz = -dz * w / 2, ds * w / 2
    s0, z0, s1, z1 = s0 - ds * w * 0.4, z0 - dz * w * 0.4, s1 + ds * w * 0.4, z1 + dz * w * 0.4
    local parts = max(1, math.ceil(math.abs(s1 - s0) / 1.5))
    for i = 0, parts - 1 do
        local a, b = i / parts, (i + 1) / parts
        local sa, za = s0 + (s1 - s0) * a, z0 + (z1 - z0) * a
        local sb, zb = s0 + (s1 - s0) * b, z0 + (z1 - z0) * b
        Quad(out, Bend(spec, sa + ns, za + nz, lift), Bend(spec, sb + ns, zb + nz, lift),
            Bend(spec, sb - ns, zb - nz, lift), Bend(spec, sa - ns, za - nz, lift), col)
    end
end

local function Word(out, spec, text, z, tall, lift)
    local k = tall / 6
    local wide, gap = 4 * k, 1.6 * k
    local x = -(#text * wide + (#text - 1) * gap) / 2
    for i = 1, #text do
        for _, path in ipairs(LETTERS[text:sub(i, i)]) do
            for p = 1, #path - 3, 2 do
                Stroke(out, spec, x + path[p] * k, z + path[p + 1] * k, x + path[p + 2] * k, z + path[p + 3] * k, 1.15 * k, lift, WHITE)
            end
        end
        x = x + wide + gap
    end
end

--- a band across the whole face between heights z0 and z1
local function Band(out, spec, z0, z1, lift, col, alpha)
    local n = 16
    for i = 0, n - 1 do
        local a, b = i / n * 2 - 1, (i + 1) / n * 2 - 1
        local h0, h1 = Half(spec, z0), Half(spec, z1)
        Quad(out, Bend(spec, a * h0, z0, lift), Bend(spec, b * h0, z0, lift), Bend(spec, b * h1, z1, lift), Bend(spec, a * h1, z1, lift), col, alpha)
    end
end

--- the thick edge all the way round
local function Edge(out, spec, thick)
    local rows, pts = 28, {}
    for i = 0, rows do
        local z = spec.low + (spec.high - spec.low) * (0.5 - cos(i / rows * pi) * 0.5)
        pts[#pts + 1] = { Half(spec, z), z }
    end
    local path = {}
    for i = 1, #pts do path[#path + 1] = pts[i] end
    for i = #pts, 1, -1 do path[#path + 1] = { -pts[i][1], pts[i][2] } end
    path[#path + 1] = path[1]
    for i = 1, #path - 1 do
        local a, b = path[i], path[i + 1]
        for _, lift in ipairs({ 0.7, -thick - 0.3 }) do Stroke(out, spec, a[1], a[2], b[1], b[2], 1.6, lift, RIM) end
        Quad(out, Bend(spec, a[1], a[2], 0.7), Bend(spec, b[1], b[2], 0.7), Bend(spec, b[1], b[2], -thick - 0.3), Bend(spec, a[1], a[2], -thick - 0.3), RIM)
    end
end

--- the grip bar behind, where the hand closes
local function Handle(out, spec, depth)
    local g = spec.grip
    for _, dz in ipairs({ -4, 4 }) do
        Quad(out, g + Vector(0, -0.8, dz - 0.8), g + Vector(0, 0.8, dz - 0.8), g + Vector(depth, 0.8, dz + 0.8), g + Vector(depth, -0.8, dz + 0.8), BOLT)
    end
    Quad(out, g + Vector(0, -1.1, -5), g + Vector(0, 1.1, -5), g + Vector(0, 1.1, 5), g + Vector(0, -1.1, 5), BLACK)
    Quad(out, g + Vector(-1.1, 0, -5), g + Vector(1.1, 0, -5), g + Vector(1.1, 0, 5), g + Vector(-1.1, 0, 5), BLACK)
end

local SHIELDS = {
    riot = { radius = 34, front = 20, side = 5, half = 13.5, low = 17, high = 67, corner = 5, grip = Vector(15, 9, 45) },
    ballistic = { radius = 60, front = 21, side = 5, half = 15.5, low = 9, high = 71, corner = 4, grip = Vector(15, 9, 45) },
}
TBMG_RiotShieldSpecs = SHIELDS

local function Design(kind)
    local spec, solid, clear = SHIELDS[kind], {}, {}
    if kind == "riot" then
        Edge(solid, spec, 0.6)
        Band(solid, spec, 40, 50, 0.25, BLACK)
        Word(solid, spec, "MCPD", 42, 6, 0.55)
        for _, s in ipairs({ -12.3, 12.3 }) do
            for _, z in ipairs({ 39.2, 50.8 }) do Stroke(solid, spec, s, z - 1.2, s, z + 1.2, 1.6, 0.6, BOLT) end
        end
        -- clear polycarbonate with a soft shine down one side
        local rows = 20
        for i = 0, rows - 1 do
            local z0, z1 = spec.low + (spec.high - spec.low) * i / rows, spec.low + (spec.high - spec.low) * (i + 1) / rows
            local n = 12
            for j = 0, n - 1 do
                local a, b = j / n * 2 - 1, (j + 1) / n * 2 - 1
                local shine = (a > 0.05 and a < 0.4) and 62 or (a < -0.55 and 46 or 30)
                Quad(clear, Bend(spec, a * Half(spec, z0), z0), Bend(spec, b * Half(spec, z0), z0),
                    Bend(spec, b * Half(spec, z1), z1), Bend(spec, a * Half(spec, z1), z1), { 214, 232, 244 }, shine)
            end
        end
    else
        Edge(solid, spec, 2.0)
        local PLATE, BACK = { 46, 49, 55 }, { 30, 32, 36 }
        Band(solid, spec, spec.low, spec.low + 4, 0, PLATE)
        Band(solid, spec, spec.low + 4, 55, 0, PLATE)
        Band(solid, spec, 64, spec.high - 4, 0, PLATE)
        Band(solid, spec, spec.high - 4, spec.high, 0, PLATE)
        -- the plate either side of the window
        for _, side in ipairs({ { -1, -8 }, { 8, 1 } }) do
            for j = 0, 3 do
                local function S(f) return side[1] < 0 and -15.5 + 7.5 * f or 8 + 7.5 * f end
                Quad(solid, Bend(spec, S(j / 4), 55), Bend(spec, S((j + 1) / 4), 55), Bend(spec, S((j + 1) / 4), 64), Bend(spec, S(j / 4), 64), PLATE)
            end
        end
        for _, z in ipairs({ 55, 64 }) do Stroke(solid, spec, -8, z, 8, z, 1.4, 0.3, RIM) end
        for _, s in ipairs({ -8, 8 }) do Stroke(solid, spec, s, 55, s, 64, 1.4, 0.3, RIM) end
        Band(solid, spec, spec.low, 55, -2.0, BACK)
        Band(solid, spec, 64, spec.high, -2.0, BACK)
        Word(solid, spec, "SWAT", 44, 6.5, 0.3)
        Word(solid, spec, "MCPD", 34, 6.5, 0.3)
        for j = 0, 7 do
            local a, b = -8 + j * 2, -6 + j * 2
            Quad(clear, Bend(spec, a, 55), Bend(spec, b, 55), Bend(spec, b, 64), Bend(spec, a, 64), { 150, 190, 215 }, j == 4 and 130 or 80)
        end
    end
    Handle(solid, spec, SHIELDS[kind].front - SHIELDS[kind].grip.x - 1)
    return solid, clear
end

local function Make(tris, mat)
    local m = Mesh(mat)
    mesh.Begin(m, MATERIAL_TRIANGLES, #tris / 3)
    for i = 1, #tris do
        local p = tris[i]
        mesh.Position(Vector(p[1], p[2], p[3]))
        mesh.Color(p[4], p[5], p[6], p[7])
        mesh.TexCoord(0, 0, 0)
        mesh.AdvanceVertex()
    end
    mesh.End()
    return m
end

local BUILT = {}
local function Built(kind)
    if not BUILT[kind] then
        local solid, clear = Design(kind)
        BUILT[kind] = { solid = Make(solid, Solid), clear = Make(clear, Clear) }
    end
    return BUILT[kind]
end

local function KindOf(npc)
    local S = TBMG_SYNC
    if not S then return end
    if S.HasFlag(npc, S.F_BALLISTIC) then return "ballistic" end
    if S.HasFlag(npc, S.F_RIOT) then return "riot" end
end

-- ------------------------------------------------------------------ the arm that holds it

local function A(v) return { v.x, v.y, v.z } end

--- Bend the left arm so the hand is on the grip behind the shield
local function HoldShield(ent)
    -- the arm is only worth bending where it can be seen
    if ent:IsDormant() or ent:GetPos():DistToSqr(EyePos()) > 2400 * 2400 then return end
    local kind = KindOf(ent)
    local G = TBMG_SWATGRIP
    if not (kind and G and G.ArmIds) then return end
    local ids = G.ArmIds(ent)
    local bones, old = G.ReadAll(ent, ids)
    if not (bones and bones.L_UpperArm and bones.L_Forearm and bones.L_Hand) then return end

    local up, fore, hand = bones.L_UpperArm, bones.L_Forearm, bones.L_Hand
    local function V3(t) return Vector(t[1], t[2], t[3]) end
    local shoulder, elbowWas, handWas = V3(up.pos), V3(fore.pos), V3(hand.pos)
    local a, b = shoulder:Distance(elbowWas), elbowWas:Distance(handWas)
    local yaw = Angle(0, ent:GetAngles().y, 0)
    local grip = SHIELDS[kind].grip
    local goal = ent:GetPos() + yaw:Forward() * (grip.x - 1) - yaw:Right() * grip.y + Vector(0, 0, grip.z)
    local reach = goal - shoulder
    local d = math.Clamp(reach:Length(), math.abs(a - b) + 0.2, a + b - 0.2)
    local dir = reach:GetNormalized()
    local pole = Vector(0, 0, -1) - yaw:Right() * 0.7                       -- elbow down and out to the side
    local side = (pole - dir * pole:Dot(dir)):GetNormalized()
    local c = math.Clamp((a * a + d * d - b * b) / (2 * a * d), -1, 1)
    local elbow = shoulder + dir * (a * c) + side * (a * sqrt(1 - c * c))
    local at = shoulder + dir * d

    local newUp = G.Turned(up, up, up, up.pos, A(elbowWas - shoulder), A((elbow - shoulder):GetNormalized()))
    local carried = G.Turned(fore, up, newUp, A(elbow), nil)
    local oldDir = A(handWas - elbowWas)
    local newFore = G.Turned(fore, up, newUp, A(elbow), oldDir, A((at - elbow):GetNormalized()))
    local newHand = G.Turned(hand, fore, newFore, A(at), nil)
    G.WriteBones(ent, ids, old, { L_UpperArm = newUp, L_Forearm = newFore or carried, L_Hand = newHand })
end

-- ------------------------------------------------------------------ drawing

-- build the shields' meshes quietly after the map loads instead of in the middle of the first line coming into view
timer.Simple(9, function() pcall(Built, "riot") end)
timer.Simple(10.5, function() pcall(Built, "ballistic") end)

local officers = {}
timer.Create("TBMG_Riot_Find", 0.5, 0, function()
    if TBMG_BG and not TBMG_BG.On("gear") then officers = {} return end
    local list_ = {}
    for _, npc in ipairs(ents.FindByClass("npc_metropolice")) do
        if KindOf(npc) then
            list_[#list_ + 1] = npc
            if not npc.TBMG_ShieldArm then npc.TBMG_ShieldArm = npc:AddCallback("BuildBonePositions", HoldShield) end
        end
    end
    officers = list_
end)

local function Each(part, mat, eye)
    render.SetMaterial(mat)
    for _, npc in ipairs(officers) do
        local kind = IsValid(npc) and KindOf(npc)
        if kind and not npc:IsDormant() and not npc:GetNoDraw() and eye:DistToSqr(npc:GetPos()) < 3200 * 3200 then
            local m = Matrix()
            m:Translate(npc:GetPos())
            m:Rotate(Angle(0, npc:GetAngles().y, 0))
            local lit = npc.TBMG_ShieldLit
            local now = RealTime()
            if not lit or now > lit.t then
                local light = render.GetLightColor(npc:GetPos() + Vector(0, 0, 50))
                lit = { t = now + 0.3 + (npc:EntIndex() % 5) * 0.04, k = math.Clamp(0.45 + (light.x + light.y + light.z) * 0.4, 0.45, 1.15) }
                npc.TBMG_ShieldLit = lit
            end
            local k = lit.k
            render.SetColorModulation(k, k, k)
            cam.PushModelMatrix(m)
            Built(kind)[part]:Draw()
            cam.PopModelMatrix()
            render.SetColorModulation(1, 1, 1)
        end
    end
end

hook.Add("PostDrawOpaqueRenderables", "TBMG_Riot_Shields", function(depth, sky)
    if depth or sky then return end
    Each("solid", Solid, EyePos())
end)

hook.Add("PostDrawTranslucentRenderables", "TBMG_Riot_ShieldGlass", function(depth, sky)
    if depth or sky then return end
    local eye = EyePos()
    Each("clear", Clear, eye)

    for _, npc in ipairs(officers) do
        if IsValid(npc) and not npc:IsDormant() then
            local since = CurTime() - npc:GetNWFloat("TBMG_BatonAt", -10)
            if since >= 0 and since < 0.55 then                            -- the baton swinging over the shield
                local k, yaw = since / 0.55, Angle(0, npc:GetAngles().y, 0)
                local hand = npc:GetPos() + yaw:Forward() * 20 + yaw:Right() * 12 + Vector(0, 0, 62)
                local tip = hand + yaw:Forward() * (sin(k * pi) * 34) + Vector(0, 0, 24 - k * 44)
                render.SetColorMaterial()
                render.DrawBeam(hand, tip, 2.6, 0, 1, Color(22, 24, 28))
            end
        end
    end
end)
