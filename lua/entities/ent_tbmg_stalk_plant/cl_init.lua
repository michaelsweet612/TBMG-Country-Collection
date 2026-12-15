include("shared.lua")

-- The head is the Carnivorous Plant's two lobes, made smaller and stood on a stalk.
-- Like the Venus Flytrap it hangs sideways: the lobes are an upper and a lower jaw
-- opening toward you. When somebody steps close the whole head turns to them,
-- rears back, then lunges straight at them, snaps shut, and carries them back up.

local OPEN, WARN, SNAP, HOLD, OPENING, EMPTY, DEAD = 0, 1, 2, 3, 4, 5, 6

local HEAD = 0.55               -- the pad plant is this much bigger
local sin, cos, min, max, pi = math.sin, math.cos, math.min, math.max, math.pi

local function lerp(t, a, b) return a + (b - a) * t end
local function ease(t) t = math.Clamp(t, 0, 1) return t * t * (3 - 2 * t) end

function ENT:Initialize()
    self:SetRenderBounds(Vector(-120, -120, -10), Vector(120, 120, 220))
end

--- shut amount, how far out on the lunge the head is (0 resting .. 1 at the prey), how far it is
--- rearing back, how much it has turned to face the prey, and the shake
function ENT:Pose(now)
    local state = self:GetTrapState()
    local elapsed = now - self:GetStateStart()
    local c, lunge, rear, turn, jx = 0, 0, 0, 0, 0
    if state == WARN then
        rear, turn = ease(elapsed / 0.7), ease(elapsed / 0.45)
    elseif state == SNAP then
        rear, turn = 1 - ease(elapsed / 0.08), 1
        lunge = ease(elapsed / 0.14)
        c = ease((elapsed - 0.1) / 0.1)
    elseif state == HOLD or state == EMPTY then
        c, lunge, turn = 1, 1 - ease(elapsed / 0.9), 1 - ease((elapsed - 0.5) / 1.2)
    elseif state == OPENING then
        c = 1 - ease(elapsed / 1.1)
    end
    return c, lunge, rear, turn, jx
end

local function V(x, y, z, r, g, b, shade)
    return { x, y, z, min(255, r * shade), min(255, g * shade), min(255, b * shade) }
end

local function Tri(out, a, b, c)
    out[#out + 1] = a
    out[#out + 1] = b
    out[#out + 1] = c
end

--- the stalk: a tube along a curve from the root to the back of the head
local function Stalk(out, p0, p1, p2)
    local SEG, SIDES = 14, 8
    local function At(t)
        local u = 1 - t
        return u * u * p0[1] + 2 * u * t * p1[1] + t * t * p2[1], u * u * p0[2] + 2 * u * t * p1[2] + t * t * p2[2],
               u * u * p0[3] + 2 * u * t * p1[3] + t * t * p2[3]
    end
    local function Ring(i, k)
        local t = i / SEG
        local x, y, z = At(t)
        local ax, ay, az = At(min(1, t + 0.02))
        local bx, by, bz = At(max(0, t - 0.02))
        local dx, dz = ax - bx, az - bz
        local l = math.sqrt(dx * dx + dz * dz)
        dx, dz = dx / l, dz / l
        local a = k / SIDES * pi * 2
        local nx, ny, nz = -dz * cos(a), sin(a), dx * cos(a)
        local r = lerp(t, 9, 5.5) * (1 + 0.14 * max(0, sin(t * 21)))                 -- knuckled
        local shade = 0.62 + 0.38 * math.abs(nx * 0.35 + ny * 0.25 + nz * 0.9)
        return V(x + nx * r, y + ny * r, z + nz * r, lerp(t, 58, 108), lerp(t, 82, 122), lerp(t, 26, 34), shade)
    end
    for i = 0, SEG - 1 do
        for k = 0, SIDES - 1 do
            local a, b, c, d = Ring(i, k), Ring(i + 1, k), Ring(i + 1, k + 1), Ring(i, k + 1)
            Tri(out, a, b, c)
            Tri(out, a, c, d)
        end
    end
end

--- long leaves round the foot of the stalk
local function Foot(out)
    for k = 0, 6 do
        local a = k / 7 * pi * 2 + 0.35
        local ca, sa = cos(a), sin(a)
        local long = 46 + 14 * (k % 3)
        local function P(d, w, z, g) return V(ca * d - sa * w, sa * d + ca * w, z, 52 + g * 0.4, 80 + g, 28, 1) end
        local root, l, r, mid, tip = P(0, 0, 2, 0), P(long * 0.55, 11, 3, 14), P(long * 0.55, -11, 3, 14),
            P(long * 0.55, 0, 9, 34), P(long, 0, 1, 24)
        Tri(out, root, l, mid)
        Tri(out, root, mid, r)
        Tri(out, mid, l, tip)
        Tri(out, mid, tip, r)
    end
end

local function Draw(self, tris)
    if #tris == 0 then return end
    mesh.Begin(MATERIAL_TRIANGLES, #tris / 3)
    self.Emit(tris)
    mesh.End()
end

--- degrees from the plant's resting way round to where the prey is, and how far off (flat) it is
function ENT:Prey()
    local at = self:GetNWVector("StrikePos", vector_origin)
    if at == vector_origin then return 0, 0, 36 end
    local rel = self:WorldToLocal(at)
    return math.deg(math.atan2(rel.y, rel.x)) - 0, math.sqrt(rel.x * rel.x + rel.y * rel.y), rel.z
end

function ENT:Draw()
    local now = CurTime()
    local state = self:GetTrapState()
    local c, lunge, rear, turn, jx = self:Pose(now)
    local pos, yaw = self:GetPos(), self:GetAngles().y
    local H, reach = self.StalkHeight, self.Reach

    -- turn the whole plant toward whoever is under it, then work out the lunge in that frame (x = toward them)
    local bearing, dist, preyZ = self:Prey()
    local face = bearing * turn
    local pyaw = yaw + face

    -- the head: resting up on the stalk looking out, rearing back when it is about to strike, then out at the prey
    local breathe = sin(now * 1.4) * 2.5 * (1 - lunge)
    local restX, restZ = 6 - 12 * rear, H + breathe + 8 * rear
    local hx = lerp(lunge, restX, math.Clamp(dist - 16, 10, 112)) + jx
    local hz = lerp(lunge, restZ, preyZ + 4)
    self.LastHeadPos = LocalToWorld(Vector(hx, 0, hz + 16), angle_zero, pos, Angle(0, pyaw, 0))
    self.CamDist = 165

    local bulge
    local age = now - self:GetLastBumpTime()
    if state == HOLD and age >= 0 and age < 0.22 then
        local seq = self:GetBumpSeq()
        bulge = { s = seq % 2 == 0 and 1 or -1, u = ((seq * 37) % 11) / 11 - 0.45, v = 0.5, k = 1 - age / 0.22 }
        hx = hx + math.Rand(-2, 2)
    end

    local lc = render.GetLightColor(pos + Vector(0, 0, 40))
    local dead = state == DEAD and 0.45 or 1
    render.SetColorModulation(math.Clamp(0.34 + lc.x * 1.15, 0.34, 1.2) * dead,
                              math.Clamp(0.34 + lc.y * 1.15, 0.34, 1.2) * dead,
                              math.Clamp(0.34 + lc.z * 1.15, 0.34, 1.2) * dead)
    render.SetMaterial(self.Mat)

    -- the foot stays put; the stalk leans over toward the prey with the head
    local m = Matrix()
    m:Translate(pos)
    m:Rotate(Angle(0, yaw, 0))
    cam.PushModelMatrix(m)
    local foot = {}
    Foot(foot)
    Draw(self, foot)
    cam.PopModelMatrix()

    local s = Matrix()
    s:Translate(pos)
    s:Rotate(Angle(0, pyaw, 0))
    cam.PushModelMatrix(s)
    local stalk = {}
    Stalk(stalk, { 0, 0, 0 }, { -26 + lunge * 44, 0, math.min(hz * 0.75 + 30, hz + 10) }, { hx - 7, 0, hz + 2 })
    Draw(self, stalk)
    cam.PopModelMatrix()

    -- the lobes: an upper and a lower jaw facing out, a little tipped down at rest, level to strike
    local h = Matrix()
    h:Translate(pos)
    h:Rotate(Angle(0, pyaw, 0))
    h:Translate(Vector(hx, 0, hz))
    h:Rotate(Angle(lerp(lunge, 16, 0) * (1 - c), 0, 0))
    h:Rotate(Angle(0, 90, 90))
    h:Scale(Vector(HEAD, HEAD, HEAD))
    cam.PushModelMatrix(h)
    local shake
    if state == WARN then shake = 0.45 + 0.55 * min(1, (now - self:GetStateStart()) / 0.6) end
    if bulge or shake or (c > 0 and c < 1) then
        Draw(self, self.BuildLobes(c, bulge, shake))
    else
        local key = c >= 1 and "shut" or "open"
        self.Lobes = self.Lobes or {}
        local made = self.Lobes[key]
        if not made then
            local tris = self.BuildLobes(c >= 1 and 1 or 0)
            made = Mesh()
            mesh.Begin(made, MATERIAL_TRIANGLES, #tris / 3)
            self.Emit(tris)
            mesh.End()
            self.Lobes[key] = made
        end
        made:Draw()
    end
    cam.PopModelMatrix()
    render.SetColorModulation(1, 1, 1)
end

function ENT:OnRemove()
    for _, m in pairs(self.Lobes or {}) do m:Destroy() end
    self.Lobes = nil
end
