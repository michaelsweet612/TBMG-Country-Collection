include("shared.lua")

-- ============================================================================
-- Juniper's body: teal scales, a cream belly, curled copper horns, coral wings
-- and a red scarf. Each moving piece is its own mesh, built once around the joint
-- it turns on (x forward, y left, z up) and posed every frame.
-- ============================================================================

local sin, cos, min, max, abs, floor, sqrt, pi = math.sin, math.cos, math.min, math.max, math.abs, math.floor, math.sqrt, math.pi

local Mat = CreateMaterial("tbmg_juniper_v1", "UnlitGeneric", { ["$basetexture"] = "color/white", ["$vertexcolor"] = "1", ["$nocull"] = "1" })

local TEAL, DARK, CREAM, SEAM = { 58, 164, 150 }, { 34, 112, 112 }, { 240, 218, 172 }, { 214, 182, 134 }
local CORAL, COPPER, CLAW = { 232, 132, 104 }, { 196, 122, 62 }, { 238, 232, 214 }
local SCARF, LEATHER, MOUTHPINK = { 194, 50, 56 }, { 128, 86, 52 }, { 214, 96, 112 }

local function Hash(a, b)
    local v = sin(a * 12.9898 + b * 78.233) * 43758.5453
    return v - floor(v)
end

local function V(x, y, z, col, nx, ny, nz, k)
    local shade = (0.66 + 0.34 * max(0, nx * 0.42 + ny * 0.20 + nz * 0.88)) * (k or 1)
    return { x, y, z, min(255, col[1] * shade), min(255, col[2] * shade), min(255, col[3] * shade) }
end

local function Tri(out, a, b, c)
    out[#out + 1] = a
    out[#out + 1] = b
    out[#out + 1] = c
end

--- a squashed ball at c with radii r; paint(nx, ny, nz, z) picks each point's colour
local function Ball(out, c, r, paint, seg, ring)
    seg, ring = seg or 20, ring or 14
    local function P(i, j)
        local a, b = i / seg * pi * 2, -pi / 2 + j / ring * pi
        local nx, ny, nz = cos(b) * cos(a), cos(b) * sin(a), sin(b)
        local x, y, z = c.x + nx * r.x, c.y + ny * r.y, c.z + nz * r.z
        local col = paint(nx, ny, nz, z)
        local lx, ly, lz = nx / r.x, ny / r.y, nz / r.z
        local l = sqrt(lx * lx + ly * ly + lz * lz)
        return V(x, y, z, col, lx / l, ly / l, lz / l, 0.95 + 0.10 * Hash(i % seg, j))
    end
    for i = 0, seg - 1 do
        for j = 0, ring - 1 do
            local a, b, d, e = P(i, j), P(i + 1, j), P(i + 1, j + 1), P(i, j + 1)
            Tri(out, a, b, d)
            Tri(out, a, d, e)
        end
    end
end

--- a tube through `pts` with a radius at each, painted like a Ball
local function Tube(out, pts, radii, paint, sides)
    sides = sides or 10
    local rings = {}
    for i = 1, #pts do
        local dir = (pts[min(#pts, i + 1)] - pts[max(1, i - 1)]):GetNormalized()
        local side = dir:Cross(Vector(0, 0, 1))
        if side:LengthSqr() < 0.001 then side = Vector(0, 1, 0) end
        side:Normalize()
        local up = side:Cross(dir)
        rings[i] = {}
        for k = 0, sides do
            local a = k / sides * pi * 2
            local n = side * cos(a) + up * sin(a)
            local p = pts[i] + n * radii[i]
            rings[i][k] = V(p.x, p.y, p.z, paint(n.x, n.y, n.z, p.z), n.x, n.y, n.z)
        end
    end
    for i = 1, #pts - 1 do
        for k = 0, sides - 1 do
            local a, b, c, d = rings[i][k], rings[i + 1][k], rings[i + 1][k + 1], rings[i][k + 1]
            Tri(out, a, b, c)
            Tri(out, a, c, d)
        end
    end
end

local function Cone(out, base, tip, rad, col)
    Tube(out, { base, base + (tip - base) * 0.55, tip }, { rad, rad * 0.55, 0.05 }, function() return col end, 6)
end

local function Flat(out, col, a, b, c)
    Tri(out, V(a.x, a.y, a.z, col, 0.5, 0.2, 0.8), V(b.x, b.y, b.z, col, 0.5, 0.2, 0.8), V(c.x, c.y, c.z, col, 0.3, 0.2, 0.6))
end

local function Skin() return TEAL end
--- teal all over with a cream front, ribbed across
local function Fronted(edge)
    return function(nx, ny, nz, z)
        if nx > edge and abs(ny) < 0.72 then return (z % 10 < 1.6) and SEAM or CREAM end
        if nz > 0.3 and nx < -0.5 then return DARK end
        return TEAL
    end
end

-- ------------------------------------------------------------------ the pieces

local PART = {}

function PART.body(out)
    Ball(out, Vector(0, 0, 60), Vector(36, 43, 39), Fronted(0.42), 32, 24)        -- round belly and wide hips
    Ball(out, Vector(0, 0, 94), Vector(24, 27, 30), Fronted(0.48), 26, 18)        -- narrower up top
    Tube(out, { Vector(1, 0, 108), Vector(9, 0, 120), Vector(10, 0, 132), Vector(14, 0, 142) }, { 16, 10.5, 9, 9 },
        Fronted(0.45), 14)                                                        -- a slim, curved neck
    for k = 0, 4 do                                                               -- ridge down her back
        local z = 116 - k * 17
        local x = -26 - sin(k / 4 * pi) * 11
        Cone(out, Vector(x + 3, 0, z), Vector(x - 9, 0, z + 7), 5, COPPER)
    end
    for k = 1, 46 do                                                              -- freckles
        local a, z = pi * (0.62 + Hash(k, 1) * 0.76), 44 + Hash(k, 2) * 64
        local rx = 37.3 * sqrt(max(0.08, 1 - ((z - 62) / 41) ^ 2))
        local p = Vector(cos(a) * rx, sin(a) * rx * 1.1, z)
        Ball(out, p, Vector(1.0, 1.5, 1.5), function() return { 46, 138, 132 } end, 6, 4)
    end
    -- scarf and satchel
    local ring = {}
    for k = 0, 16 do
        local a = k / 16 * pi * 2
        ring[#ring + 1] = Vector(6 + cos(a) * 17, sin(a) * 18, 116 + cos(a) * -3)
    end
    local radii = {}
    for k = 1, #ring do radii[k] = 4 end
    Tube(out, ring, radii, function() return SCARF end, 6)
    Flat(out, SCARF, Vector(23, 3, 114), Vector(30, 14, 97), Vector(27, -1, 95))
    Flat(out, SCARF, Vector(23, 3, 114), Vector(29, -9, 100), Vector(25, -12, 110))
    Ball(out, Vector(2, 40, 56), Vector(12, 7, 11), function(nx, ny, nz) return nz > 0.45 and SCARF or LEATHER end, 12, 8)
    local strap = { Vector(8, 40, 66), Vector(26, 24, 92), Vector(27, -4, 110), Vector(8, -18, 118) }
    Tube(out, strap, { 1.8, 1.8, 1.8, 1.8 }, function() return LEATHER end, 5)
end

function PART.head(out)                  -- joint: top of the neck
    local LASH, LID, ROSE = { 46, 30, 52 }, { 150, 118, 196 }, { 240, 130, 160 }
    Ball(out, Vector(6, 0, 10), Vector(16, 15.5, 14.5), Skin, 24, 18)
    Tube(out, { Vector(14, 0, 9), Vector(28, 0, 7.5), Vector(38, 0, 7.5) }, { 9.5, 6.6, 4.6 },           -- a slender snout
        function(nx, ny, nz) return nz < -0.3 and CREAM or TEAL end, 14)
    Ball(out, Vector(38, 0, 7.5), Vector(5, 4.8, 4.4), function(nx, ny, nz) return nz < -0.3 and CREAM or TEAL end, 12, 9)
    for _, s in ipairs({ -1, 1 }) do
        Ball(out, Vector(40.5, s * 2.6, 10), Vector(1.1, 1.1, 1), function() return DARK end, 6, 5)       -- nostril
        -- eyes set into the head, so neither one sticks out past her face
        Ball(out, Vector(16.6, s * 8.9, 13.6), Vector(4.8, 3.0, 4.6), function() return CLAW end, 16, 12)
        Ball(out, Vector(19.6, s * 10.4, 13.2), Vector(2.1, 1.7, 3.1), function() return { 150, 70, 170 } end, 10, 8)
        Ball(out, Vector(20.6, s * 11.1, 13.2), Vector(1.0, 0.9, 1.9), function() return { 30, 20, 34 } end, 8, 6)
        Ball(out, Vector(21.2, s * 11.3, 15.2), Vector(0.8, 0.8, 0.8), function() return { 255, 255, 255 } end, 6, 4)
        -- a soft coloured lid hugging the eye, a dark lash line and three lashes flicking up and back
        Tube(out, { Vector(11.5, s * 9.4, 16.6), Vector(17, s * 11.2, 18.6), Vector(21.6, s * 9.4, 16.8) }, { 1.2, 1.9, 1.0 },
            function() return LID end, 8)
        Tube(out, { Vector(11, s * 10.4, 16.4), Vector(17, s * 12.6, 17.4), Vector(22.2, s * 10.4, 15.6) }, { 0.6, 0.8, 0.45 },
            function() return LASH end, 5)
        for k, tip in ipairs({ { 6, 13.6, 20.6 }, { 9, 14.2, 21.8 }, { 12.5, 14, 22.2 } }) do
            local from = Vector(10 + k * 2.3, s * (11.2 + k * 0.35), 16.9)
            local to = Vector(tip[1], s * tip[2], tip[3])
            Tube(out, { from, (from + to) * 0.5 + Vector(0, s * 0.5, -0.5), to }, { 0.7, 0.5, 0.1 }, function() return LASH end, 5)
        end
        Ball(out, Vector(20, s * 9.3, 6.8), Vector(3.0, 0.9, 1.8), function() return ROSE end, 8, 6)     -- blush
        -- slim horns swept straight back, and soft frills where ears would be
        Tube(out, { Vector(2, s * 7, 22), Vector(-12, s * 11, 30), Vector(-27, s * 14, 33), Vector(-40, s * 14, 31) },
            { 4.2, 3.4, 2.1, 0.3 }, function() return COPPER end, 8)
        Flat(out, CORAL, Vector(1, s * 13.5, 14), Vector(-20, s * 24, 22), Vector(-9, s * 16, 8))
        Flat(out, CORAL, Vector(1, s * 13.5, 9), Vector(-18, s * 23, 7), Vector(-4, s * 13, 2))
        Cone(out, Vector(33, s * 4, 3.6), Vector(33.6, s * 4, 0), 0.9, CLAW)                              -- little fang
    end
    -- a flower tucked by one horn
    for k = 0, 4 do
        local t = k / 5 * pi * 2
        Ball(out, Vector(4 + cos(t) * 4.6, 13.5, 24 + sin(t) * 4.6), Vector(3.4, 1.8, 3.4), function() return ROSE end, 9, 7)
    end
    Ball(out, Vector(4, 15, 24), Vector(2.4, 1.6, 2.4), function() return { 255, 220, 90 } end, 8, 6)
    Ball(out, Vector(20, 0, 2.6), Vector(14, 6, 2), function() return MOUTHPINK end, 12, 8)
end

function PART.jaw(out)                   -- joint: back of the mouth
    Ball(out, Vector(16, 0, -2), Vector(17, 6.6, 3.4), function(nx, ny, nz) return nz > 0.3 and MOUTHPINK or CREAM end, 16, 10)
end

local function Arm(s)                    -- joint: shoulder
    return function(out)
        Tube(out, { Vector(0, 0, 2), Vector(5, s * 9, -14), Vector(10, s * 8, -26), Vector(22, s * -2, -30) },
            { 11, 9, 7.5, 6 }, Skin, 12)
        Ball(out, Vector(25, s * -7, -30), Vector(8.5, 7.5, 6.5), function() return DARK end, 12, 9)
        for k = -1, 1 do
            Cone(out, Vector(30, s * -7 + k * 4.4, -30), Vector(39, s * -7 + k * 5.2, -34), 2.2, CLAW)
        end
    end
end
PART.armR, PART.armL = Arm(-1), Arm(1)

local function Leg(s)                    -- joint: hip
    return function(out)
        Ball(out, Vector(2, s * 7, -10), Vector(26, 21, 30), Skin, 26, 20)                                                     -- thigh
        Tube(out, { Vector(3, s * 6, -22), Vector(-4, s * 6, -34), Vector(4, s * 5, -40) }, { 11, 8.5, 8 }, Skin, 10)
        Ball(out, Vector(12, s * 4, -40), Vector(18, 12, 6.5), function(nx, ny, nz) return nz < -0.2 and CREAM or DARK end, 16, 10)
        for k = -1, 1 do
            Cone(out, Vector(27, s * 4 + k * 6.5, -42), Vector(37, s * 4 + k * 7.5, -45.5), 2.6, CLAW)
        end
    end
end
PART.legR, PART.legL = Leg(-1), Leg(1)

function PART.tail(out)                  -- joint: base of the tail
    local pts = { Vector(8, 0, 6), Vector(-18, 0, -12), Vector(-44, 0, -30), Vector(-70, 0, -35), Vector(-94, 0, -30), Vector(-112, 0, -18) }
    Tube(out, pts, { 20, 17, 11, 7.5, 4.5, 0.6 }, function(nx, ny, nz) return nz < -0.45 and CREAM or TEAL end, 14)
    for k = 2, 5 do
        local p = pts[k]
        Cone(out, p + Vector(0, 0, ({ 0, 15, 10, 6, 3.5 })[k]), p + Vector(-9, 0, ({ 0, 26, 19, 14, 10 })[k]), 4, COPPER)
    end
end

local function Wing(s)                   -- joint: shoulder blade
    return function(out)
        local root, elbow, tip = Vector(0, 0, 0), Vector(-16, s * 36, 66), Vector(-28, s * 80, 58)
        local f1, f2, f3 = Vector(-34, s * 80, -8), Vector(-24, s * 52, -30), Vector(-8, s * 18, -24)
        local bone = function() return TEAL end
        Tube(out, { root, elbow, tip }, { 6, 4.5, 1.4 }, bone, 8)
        Tube(out, { elbow, f1 }, { 2.6, 0.6 }, bone, 6)
        Tube(out, { elbow, f2 }, { 2.6, 0.6 }, bone, 6)
        Cone(out, elbow, elbow + Vector(-2, s * 1, 14), 3.4, COPPER)
        -- the skin, scalloped between the finger bones
        local m1, m2, m3 = Vector(-26, s * 70, 24), Vector(-24, s * 60, -4), Vector(-12, s * 32, -10)
        Flat(out, CORAL, elbow, tip, m1) Flat(out, CORAL, elbow, m1, f1) Flat(out, CORAL, elbow, f1, m2)
        Flat(out, CORAL, elbow, m2, f2) Flat(out, CORAL, elbow, f2, m3) Flat(out, CORAL, elbow, m3, f3)
        Flat(out, CORAL, elbow, f3, root)
    end
end
PART.wingR, PART.wingL = Wing(-1), Wing(1)

function PART.bottle(out)                -- the blue potion
    Ball(out, Vector(0, 0, 0), Vector(6, 6, 6.5), function() return { 70, 140, 255 } end, 12, 9)
    Tube(out, { Vector(0, 0, 5), Vector(0, 0, 13) }, { 2.4, 2.4 }, function() return { 190, 220, 255 } end, 8)
    Ball(out, Vector(0, 0, 14), Vector(3, 3, 2), function() return LEATHER end, 8, 5)
end

function PART.bulge(out)                 -- somebody on the way down
    Ball(out, Vector(0, 0, 0), Vector(13, 14, 13), function(nx) return nx > 0.3 and CREAM or TEAL end, 14, 10)
end

local MESHES = {}
local function Mesh_(name)
    local m = MESHES[name]
    if m then return m end
    local tris = {}
    PART[name](tris)
    m = Mesh(Mat)
    mesh.Begin(m, MATERIAL_TRIANGLES, #tris / 3)
    for i = 1, #tris do
        local p = tris[i]
        mesh.Position(Vector(p[1], p[2], p[3]))
        mesh.Color(p[4], p[5], p[6], 255)
        mesh.TexCoord(0, 0, 0)
        mesh.AdvanceVertex()
    end
    mesh.End()
    MESHES[name] = m
    return m
end

local function Put(base, name, pivot, ang, scale)
    local m = Matrix()
    m:Set(base)
    m:Translate(pivot)
    if ang then m:Rotate(ang) end
    if scale then m:Scale(scale) end
    cam.PushModelMatrix(m)
    Mesh_(name):Draw()
    cam.PopModelMatrix()
    return m
end

-- ------------------------------------------------------------------ posing

function ENT:Initialize()
    self:SetRenderBounds(Vector(-260, -260, -10), Vector(260, 260, 370))
end

--- a held player is in the picture, not just her
function ENT:ShowsHeld()
    local act = self:GetAct()
    return act == JUNIPER_HOLD or act == JUNIPER_GULP or act == JUNIPER_POTION
end

local function ease(t) t = math.Clamp(t, 0, 1) return t * t * (3 - 2 * t) end

local function Pose(self, now)
    local act, t = self:GetAct(), now - self:GetStateStart()
    local P = {
        drop = 0, roll = 0, breathe = 1 + sin(now * 1.8) * 0.012,
        head = Angle(sin(now * 0.9) * 3, sin(now * 0.55) * 9, 0), jaw = 0,
        armR = 8 + sin(now * 1.8) * 2, armL = 8 + sin(now * 1.8) * 2, legR = 0, legL = 0,
        tail = sin(now * 1.3) * 11, wing = sin(now * 1.1) * 4,
    }
    if self:GetWalking() then
        local fast = act == JUNIPER_CHASE
        local s = sin(now * (fast and 10 or 6))
        P.legR, P.legL = s * 30, -s * 30
        P.armR, P.armL = 8 - s * 18, 8 + s * 18
        P.drop = -abs(s) * 3
        P.tail = s * 14
    end
    if act == JUNIPER_CHASE then
        P.head, P.wing = Angle(8, 0, 0), sin(now * 6) * 12
    elseif act == JUNIPER_TALK then
        P.head = Angle(7 + sin(now * 2.6) * 6, 0, sin(now * 1.2) * 5)
        P.jaw = max(0, sin(now * 9)) * (t < 2.5 and 12 or 0)
    elseif act == JUNIPER_HOLD then
        local k = ease(t / 0.35)
        P.armR = Lerp(k, 8, -35)
        P.head = Angle(Lerp(k, 0, 24), -16, 0)
        local lick = now - self:GetLickAt()
        if lick >= 0 and lick < 0.8 then P.jaw, P.head = 22, Angle(34, -20, 0) end
    elseif act == JUNIPER_GULP then
        local k = ease(t / 0.8)
        P.armR = Lerp(k, -35, -72)
        P.head = Angle(t < 0.9 and Lerp(k, 24, -14) or Lerp(ease((t - 0.9) / 0.5), -14, 4), Lerp(k, -16, 0), 0)
        P.jaw = t < 0.9 and 46 * k or 46 * (1 - ease((t - 0.9) / 0.2))
    elseif act == JUNIPER_STOMP then
        P.legR = Lerp(ease(t / 0.4), 0, -58) * (t > 0.45 and 1 - ease((t - 0.45) / 0.1) * 0.5 or 1)
        P.wing = 18
    elseif act == JUNIPER_PIN then
        P.legR, P.head = -28, Angle(30, -18, 0)
    elseif act == JUNIPER_SIT then
        local k = ease(t / 0.4)
        P.drop, P.legR, P.legL = -26 * k, -82 * k, -82 * k
        P.armR, P.armL, P.head = 4, 4, Angle(-4, sin(now * 0.7) * 16, 0)
    elseif act == JUNIPER_THROAT then
        P.head, P.jaw = Angle(14 + sin(now * 14) * 3, 0, 0), 10 + max(0, sin(now * 7)) * 12
        P.armR, P.armL = -52, -52
    elseif act == JUNIPER_SPIT then
        P.head, P.jaw = Angle(16, 0, 0), t < 0.9 and 48 or 0
    elseif act == JUNIPER_POTION then
        P.armR = -35
        P.armL = Lerp(ease(t / 0.6), 8, -62)
        P.head = Angle(22, -10, 0)
        if t > 3.3 then
            P.armR = -35 - 37 * ease((t - 3.3) / 0.6)
            P.head, P.jaw = Angle(-10, 0, 0), 44 * (1 - ease((t - 4.2) / 0.2))
        end
    elseif act == JUNIPER_DOWN then
        P.roll, P.jaw = 82 * ease(t / 0.9), 20
        P.head = Angle(20, 0, 0)
    end
    return P, act, t
end

--- a copy of whoever is under her foot, flat on their back
function ENT:DrawPinned(victim, yaw)
    local model = IsValid(victim) and victim:GetModel()
    if not model then return end
    if not IsValid(self.Flat) or self.Flat:GetModel() ~= model then
        if IsValid(self.Flat) then self.Flat:Remove() end
        self.Flat = ClientsideModel(model, RENDERGROUP_OPAQUE)
        if not IsValid(self.Flat) then return end
        self.Flat:SetNoDraw(true)
    end
    local at = self:LocalToWorld(JUNIPER_FOOT + Vector(-34, 0, 6))
    self.Flat:SetPos(at)
    self.Flat:SetAngles(Angle(-90, yaw, 0))
    self.Flat:SetupBones()
    self.Flat:DrawModel()
end

function ENT:Draw()
    local now = CurTime()
    local P, act, t = Pose(self, now)
    local pos, yaw = self:GetPos(), self:GetAngles().y

    -- where a held player's camera looks
    local look, dist = JUNIPER_HAND, 230
    if act == JUNIPER_PIN then look, dist = JUNIPER_FOOT + Vector(-20, 0, 24), 270
    elseif act == JUNIPER_SIT then look, dist = Vector(14, 0, 52), 320
    elseif act == JUNIPER_THROAT or act == JUNIPER_SPIT then look, dist = JUNIPER_NECK, 240 end
    self.LastHeadPos = LocalToWorld(look, angle_zero, pos, Angle(0, yaw, 0))
    self.CamDist = dist

    local lc = render.GetLightColor(pos + Vector(0, 0, 80))
    render.SetColorModulation(math.Clamp(0.38 + lc.x * 1.15, 0.38, 1.18), math.Clamp(0.38 + lc.y * 1.15, 0.38, 1.18),
        math.Clamp(0.38 + lc.z * 1.15, 0.38, 1.18))
    render.SetMaterial(Mat)

    local base = Matrix()
    base:Translate(pos + Vector(0, 0, (P.drop + sin(P.roll * pi / 180) * 26) * JUNIPER_SIZE))
    base:Rotate(Angle(0, yaw, P.roll))
    base:Scale(Vector(1, 1, 1) * JUNIPER_SIZE)

    local bump = max(0, 1 - (now - self:GetLastBumpTime()) / 0.25)
    local wob = 1 + bump * 0.045 * sin(now * 40)
    Put(base, "body", Vector(0, 0, 0), nil, Vector(wob, wob, P.breathe))
    local head = Put(base, "head", Vector(14, 0, 138 * P.breathe), P.head, Vector(1.28, 1.28, 1.28))
    Put(head, "jaw", Vector(8, 0, 3.5), Angle(P.jaw, 0, 0))
    Put(base, "armR", Vector(6, -28, 104), Angle(P.armR, 0, 0))
    local armL = Put(base, "armL", Vector(6, 28, 104), Angle(P.armL, 0, 0))
    Put(base, "legR", Vector(0, -22, 46), Angle(P.legR, 0, 0))
    Put(base, "legL", Vector(0, 22, 46), Angle(P.legL, 0, 0))
    Put(base, "tail", Vector(-26, 0, 40), Angle(0, P.tail, 0))
    Put(base, "wingR", Vector(-22, -12, 108), Angle(0, -P.wing, P.wing))
    Put(base, "wingL", Vector(-22, 12, 108), Angle(0, P.wing, -P.wing))

    -- swallowing: a lump travels down her front; stuck in the throat it stays and kicks
    if act == JUNIPER_GULP and t > 0.9 then
        local k = ease((t - 0.9) / 0.9)
        Put(base, "bulge", LerpVector(k, Vector(12, 0, 122), Vector(20, 0, 72)), nil, Vector(1, 1, 1) * (1 - 0.35 * k))
    elseif act == JUNIPER_THROAT then
        Put(base, "bulge", Vector(11, 0, 120) + Vector(bump * 5, sin(now * 33) * bump * 4, 0))
    elseif act == JUNIPER_POTION and t > 0.5 and t < 3.3 then
        local tip = ease((t - 1.0) / 0.4) * 105
        Put(armL, "bottle", Vector(27, -10, -24), Angle(tip, 0, tip * 0.4))
    end
    render.SetColorModulation(1, 1, 1)

    if act == JUNIPER_HOLD and now - self:GetLickAt() < 0.8 then               -- a friendly lick
        local k = sin((now - self:GetLickAt()) / 0.8 * pi)
        local from = LocalToWorld(Vector(50, -3, 137) * JUNIPER_SIZE, angle_zero, pos, Angle(0, yaw, 0))
        local to = LocalToWorld(JUNIPER_HAND + Vector(2, 2, 12 + sin(now * 14) * 6), angle_zero, pos, Angle(0, yaw, 0))
        local mid = LerpVector(k, from, to)
        render.SetColorMaterial()
        render.DrawBeam(from, mid, 12, 0, 1, Color(226, 104, 122))
        render.DrawSphere(mid, 6.5, 8, 8, Color(226, 104, 122))
    elseif act == JUNIPER_POTION and t > 1.3 and t < 3.2 then                   -- the potion going over them
        local hand = LocalToWorld(JUNIPER_HAND, angle_zero, pos, Angle(0, yaw, 0))
        render.SetColorMaterial()
        for k = 0, 6 do
            local f = (now * 2 + k / 7) % 1
            render.DrawSphere(hand + Vector(sin(k * 2.1) * 6, cos(k * 1.7) * 6, 26 - f * 40), 1.8, 6, 6, Color(80, 150, 255, 220))
        end
    end

    if act == JUNIPER_PIN then
        self:DrawPinned(self:GetTrappedVictim(), yaw)
    elseif IsValid(self.Flat) then
        self.Flat:Remove()
    end
end

function ENT:OnRemove()
    if IsValid(self.Flat) then self.Flat:Remove() end
end

-- ------------------------------------------------------------------ the chat menu

net.Receive("TBMG_Juniper_Menu", function()
    local ent = net.ReadEntity()
    if IsValid(TBMG_JuniperMenu) then TBMG_JuniperMenu:Remove() end
    local frame = vgui.Create("DFrame")
    TBMG_JuniperMenu = frame
    frame:SetSize(330, 190)
    frame:SetPos(ScrW() / 2 - 165, ScrH() * 0.62)
    frame:SetTitle("Juniper the Dragon")
    frame:MakePopup()
    local picked = false
    local function Choose(n)
        picked = true
        if IsValid(ent) then
            net.Start("TBMG_Juniper_Pick")
            net.WriteEntity(ent)
            net.WriteUInt(n, 2)
            net.SendToServer()
        end
        frame:Close()
    end
    for n, label in ipairs({ "Talk to her", "Get eaten (she shrinks you and shows you round)", "Say goodbye" }) do
        local b = vgui.Create("DButton", frame)
        b:Dock(TOP)
        b:DockMargin(6, 6, 6, 0)
        b:SetTall(40)
        b:SetText(label)
        b.DoClick = function() Choose(n) end
    end
    frame.OnClose = function()
        if not picked then Choose(3) end
    end
end)
