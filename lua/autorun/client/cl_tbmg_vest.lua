--[[===========================================================================
    TbMg vests for people — the same style as Angel's MCPD vest: a smooth shell
    with the shading baked into it, shoulder straps and white lettering.
    Worn by DOT workers and MCPD Parking Enforcement officers.
    The chest shapes come from cl_tbmg_vest_fit.lua.
===========================================================================--]]

TBMG_VEST = TBMG_VEST or {}
local V = TBMG_VEST

local sqrt, max, min, floor = math.sqrt, math.max, math.min, math.floor
local sin, cos, pi = math.sin, math.cos, math.pi

surface.CreateFont("TBMG_Vest_Font", { font = "Roboto", size = 34, weight = 900, antialias = true })

local Mat = CreateMaterial("tbmg_vest_v1", "UnlitGeneric", {
    ["$basetexture"] = "color/white",
    ["$vertexcolor"] = "1",
    ["$nocull"]      = "1",
})

V.STYLES = {
    dot = {
        body = { 236, 104, 14 }, trim = { 160, 66, 10 }, stripe = { 222, 240, 96 }, strap = { 222, 240, 96 },
        front = "DOT", back = "DOT", ink = Color(30, 26, 22), frontScale = 0.095, backScale = 0.15,
    },
    parking = {
        body = { 24, 46, 104 }, trim = { 40, 66, 132 }, stripe = { 232, 236, 60 }, strap = { 40, 66, 132 },
        front = "MCPD", back = "PARKING", ink = Color(242, 248, 255), frontScale = 0.085, backScale = 0.085,
        badge = { 248, 204, 62 },
    },
}

-- heights (vest space): bottom hem, two reflective stripes, chest, collar
local BANDS = {
    { -8.0, -7.2, "trim" }, { -7.2, -6.0, "body" }, { -6.0, -4.4, "stripe" }, { -4.4, -2.4, "body" },
    { -2.4, -0.8, "stripe" }, { -0.8, 2, "body" }, { 2, 4, "body" }, { 4, 6, "body" }, { 6, 8, "body" },
    { 8, 9.5, "body" }, { 9.5, 10.8, "trim" },
}

-- same key + fill + rim light as Angel's model
local function Norm(x, y, z) local l = sqrt(x * x + y * y + z * z) if l < 1e-6 then return 1, 0, 0 end return x / l, y / l, z / l end
local LKX, LKY, LKZ = Norm(0.55, 0.25, 0.78)
local LFX, LFY, LFZ = Norm(-0.62, -0.40, 0.35)

local function Vert(p, n, col)
    local d1  = (n[1] * LKX + n[2] * LKY + n[3] * LKZ) * 0.5 + 0.5
    local d2  = max(0, n[1] * LFX + n[2] * LFY + n[3] * LFZ) * 0.20
    local rim = (1 - math.abs(n[1])) ^ 2.2 * 0.12
    local mul = 0.62 + d1 ^ 1.2 * 0.45 + d2 + rim
    return { p[1], p[2], p[3], n[1], n[2], n[3],
             floor(min(255, col[1] * mul + rim * 10)), floor(min(255, col[2] * mul + rim * 16)), floor(min(255, col[3] * mul + rim * 20)) }
end

-- outline of the chest at height z: centre and the 32 distances from it
local function RingAt(fit, z, grow)
    local rings = fit.rings
    local a, b = rings[1], rings[#rings]
    for i = 1, #rings - 1 do
        if z >= rings[i].z and z <= rings[i + 1].z then a, b = rings[i], rings[i + 1] break end
    end
    local t = (b.z > a.z) and math.Clamp((z - a.z) / (b.z - a.z), 0, 1) or 0
    local cx = a.cx + (b.cx - a.cx) * t
    local pts, n = {}, #a.r
    for i = 1, n do
        local ang = (i - 1) / n * pi * 2
        local r = a.r[i] + (b.r[i] - a.r[i]) * t + grow
        pts[i] = { cx + cos(ang) * r, sin(ang) * r, z }
    end
    return pts, cx
end

local function Quad(out, a, b, c, d)
    out[#out + 1], out[#out + 2], out[#out + 3] = a, b, c
    out[#out + 1], out[#out + 2], out[#out + 3] = a, c, d
end

local function Shell(out, fit, z0, z1, col, grow)
    local lo, c0 = RingAt(fit, z0, grow)
    local hi, c1 = RingAt(fit, z1, grow)
    local n = #lo
    local function Side(ring, i, cx)
        local prev, nxt = ring[(i - 2) % n + 1], ring[i % n + 1]
        local nx, ny = Norm(nxt[2] - prev[2], -(nxt[1] - prev[1]), 0)
        if nx * (ring[i][1] - cx) + ny * ring[i][2] < 0 then nx, ny = -nx, -ny end
        return Vert(ring[i], { nx, ny, 0 }, col)
    end
    for i = 1, n do
        local j = i % n + 1
        Quad(out, Side(lo, i, c0), Side(lo, j, c0), Side(hi, j, c1), Side(hi, i, c1))
    end
end

local function Strap(out, fit, side, col)
    local path, y, w, t = fit.strap, fit.strapY * side, 1.25, 0.45
    for i = 1, #path - 1 do
        local a, b = path[i], path[i + 1]
        local dx, dz = b[1] - a[1], b[2] - a[2]
        local nx, _, nz = Norm(dz, 0, -dx)                      -- away from the shoulder
        if nz < 0 and math.abs(nz) > math.abs(nx) then nx, nz = -nx, -nz end
        local n = { nx, 0, nz }
        local function P(q, yy, lift) return { q[1] + nx * lift, yy, q[2] + nz * lift } end
        Quad(out, Vert(P(a, y - w, t), n, col), Vert(P(a, y + w, t), n, col), Vert(P(b, y + w, t), n, col), Vert(P(b, y - w, t), n, col))
        for _, e in ipairs({ -w, w }) do
            local en = { 0, e > 0 and 1 or -1, 0 }
            Quad(out, Vert(P(a, y + e, 0), en, col), Vert(P(a, y + e, t), en, col), Vert(P(b, y + e, t), en, col), Vert(P(b, y + e, 0), en, col))
        end
    end
end

local function Badge(out, fit, col)
    local pts, cx = RingAt(fit, 6.8, 0)
    local y = fit.strapY * 0.75
    local x = cx
    for i = 1, #pts do                                         -- front of the chest at that side
        local a, b = pts[i], pts[i % #pts + 1]
        if a[1] > cx and (a[2] - y) * (b[2] - y) <= 0 and a[2] ~= b[2] then x = a[1] + (b[1] - a[1]) * (y - a[2]) / (b[2] - a[2]) end
    end
    local shape = { { 0, 1.7 }, { 1.25, 1.1 }, { 1.0, -0.7 }, { 0, -1.6 }, { -1.0, -0.7 }, { -1.25, 1.1 } }
    local tip = Vert({ x + 0.7, y, 6.8 }, { 1, 0, 0 }, col)
    for i = 1, #shape do
        local a, b = shape[i], shape[i % #shape + 1]
        local va = Vert({ x + 0.15, y + a[1], 6.8 + a[2] }, { Norm(0.6, a[1] * 0.4, a[2] * 0.4) }, col)
        local vb = Vert({ x + 0.15, y + b[1], 6.8 + b[2] }, { Norm(0.6, b[1] * 0.4, b[2] * 0.4) }, col)
        out[#out + 1], out[#out + 2], out[#out + 3] = tip, va, vb
    end
end

-- where the flat lettering has to sit so the chest doesn't poke through it
local function Outermost(fit, z0, z1, sideIndex, sign)
    local best = nil
    for z = z0, z1, 0.5 do
        local pts = RingAt(fit, z, 0)
        for k = -2, 2 do
            local x = pts[(sideIndex - 1 + k) % #pts + 1][1] * sign
            if not best or x > best then best = x end
        end
    end
    return best * sign + 0.25 * sign
end

local cache = {}
function V.Build(style, shape)
    local id = style .. "/" .. shape
    if cache[id] then return cache[id] end
    local st, fit = V.STYLES[style], TBMG_VEST_FIT[shape]
    local verts = {}
    for _, band in ipairs(BANDS) do
        Shell(verts, fit, band[1], band[2], st[band[3]], (band[3] == "body") and 0 or 0.12)
    end
    Strap(verts, fit, 1, st.strap)
    Strap(verts, fit, -1, st.strap)
    if st.badge then Badge(verts, fit, st.badge) end

    local m = Mesh()
    mesh.Begin(m, MATERIAL_TRIANGLES, floor(#verts / 3))
    for _, v in ipairs(verts) do
        mesh.Position(Vector(v[1], v[2], v[3]))
        mesh.Normal(Vector(v[4], v[5], v[6]))
        mesh.TexCoord(0, 0, 0)
        mesh.Color(v[7], v[8], v[9], 255)
        mesh.AdvanceVertex()
    end
    mesh.End()

    cache[id] = {
        mesh = m, style = st,
        front = Vector(Outermost(fit, 2.0, 4.6, 1, 1), 0, 3.3),
        back = Vector(Outermost(fit, 2.0, 4.6, 17, -1), 0, 3.3),
    }
    return cache[id]
end

function V.ShapeFor(model)
    model = string.lower(model or "")
    if string.find(model, "police", 1, true) then return "police" end
    if string.find(model, "female", 1, true) then return "female" end
    return "male"
end

-- Draws a vest at a chest bone (position and angles of ValveBiped.Bip01_Spine2).
function V.DrawAt(style, model, bonePos, boneAng)
    if not TBMG_VEST_FIT then return end
    local vest = V.Build(style, V.ShapeFor(model))
    -- the bone's x runs up the spine and its y out of the chest
    local fwd = LocalToWorld(Vector(0, 1, 0), angle_zero, vector_origin, boneAng)
    local up = LocalToWorld(Vector(1, 0, 0), angle_zero, vector_origin, boneAng)
    local ang = fwd:AngleEx(up)

    local light = render.GetLightColor(bonePos)
    render.SetColorModulation(math.Clamp(0.55 + light.x * 0.6, 0.5, 1.1), math.Clamp(0.55 + light.y * 0.6, 0.5, 1.1), math.Clamp(0.56 + light.z * 0.6, 0.5, 1.1))
    local mtx = Matrix()
    mtx:Translate(bonePos)
    mtx:Rotate(ang)
    cam.PushModelMatrix(mtx)
        render.SetMaterial(Mat)
        vest.mesh:Draw()
    cam.PopModelMatrix()
    render.SetColorModulation(1, 1, 1)

    local st = vest.style
    local frontPos, frontAng = LocalToWorld(vest.front, Angle(0, 90, 90), bonePos, ang)
    cam.Start3D2D(frontPos, frontAng, st.frontScale)
        draw.SimpleText(st.front, "TBMG_Vest_Font", 0, 0, st.ink, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    cam.End3D2D()
    local backPos, backAng = LocalToWorld(vest.back, Angle(0, -90, 90), bonePos, ang)
    cam.Start3D2D(backPos, backAng, st.backScale)
        draw.SimpleText(st.back, "TBMG_Vest_Font", 0, 0, st.ink, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    cam.End3D2D()
end

-- who wears one
local wearers = {}
timer.Create("TBMG_Vest_Wearers", 0.5, 0, function()
    local list = {}
    for _, npc in ipairs(ents.FindByClass("npc_citizen")) do
        if npc:GetNWBool("TBMG_DOTWorker", false) then list[#list + 1] = { npc, "dot" } end
    end
    for _, npc in ipairs(ents.FindByClass("npc_metropolice")) do
        if npc:GetNWBool("MCPD_IsParkingOfficer", false) then list[#list + 1] = { npc, "parking" } end
    end
    wearers = list
end)

hook.Add("PostDrawOpaqueRenderables", "TBMG_Vests", function(_, sky)
    if sky then return end
    local eye = EyePos()
    for _, w in ipairs(wearers) do
        local npc = w[1]
        if IsValid(npc) and not npc:IsDormant() and not npc:GetNoDraw() and npc:GetNWBool("MCPD_Alive", true)
           and npc:GetPos():DistToSqr(eye) < 9000000 then
            local bone = npc:LookupBone("ValveBiped.Bip01_Spine2")
            local m = bone and npc:GetBoneMatrix(bone)
            if m and m:GetTranslation():LengthSqr() > 1 then
                V.DrawAt(w[2], npc:GetModel(), m:GetTranslation(), m:GetAngles())
            end
        end
    end
end)
