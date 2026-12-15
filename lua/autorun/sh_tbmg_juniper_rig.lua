--[[===========================================================================
    Juniper's movements. Each act turns her joints (sh_tbmg_juniper_bones.lua,
    written by tools/dragon/build.py) and works out where every bone ends up as
    a 3x4 matrix about her standing shape. The client gives those to the model;
    nothing here touches the game, so it can be checked outside it.

    Angles are the game's: pitch tips the nose down (and swings a hanging limb
    back), yaw turns to her left, roll tips her left side up.
===========================================================================--]]

if SERVER then AddCSLuaFile() end

TBMG_JUNIPER_RIG = TBMG_JUNIPER_RIG or {}
local R = TBMG_JUNIPER_RIG

local sin, cos, sqrt, max, min, abs, pi, rad = math.sin, math.cos, math.sqrt, math.max, math.min, math.abs, math.pi, math.rad
local acos = math.acos

local function clamp(v, a, b) return v < a and a or v > b and b or v end
local function ease(t) t = clamp(t, 0, 1) return t * t * (3 - 2 * t) end
local function lerp(t, a, b) return a + (b - a) * t end

-- ------------------------------------------------------------------ small matrices { r11,r12,r13,tx, r21,.. }
local function Identity() return { 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0 } end

local function Mul(a, b)
    local c = {}
    for i = 0, 2 do
        local r = i * 4
        local a1, a2, a3, a4 = a[r + 1], a[r + 2], a[r + 3], a[r + 4]
        c[r + 1] = a1 * b[1] + a2 * b[5] + a3 * b[9]
        c[r + 2] = a1 * b[2] + a2 * b[6] + a3 * b[10]
        c[r + 3] = a1 * b[3] + a2 * b[7] + a3 * b[11]
        c[r + 4] = a1 * b[4] + a2 * b[8] + a3 * b[12] + a4
    end
    return c
end

local function Apply(m, x, y, z)
    return m[1] * x + m[2] * y + m[3] * z + m[4], m[5] * x + m[6] * y + m[7] * z + m[8], m[9] * x + m[10] * y + m[11] * z + m[12]
end

--- the game's Angle(pitch, yaw, roll) as a rotation
local function Turn(p, y, r)
    local cp, sp, cy, sy, cr, sr = cos(rad(p)), sin(rad(p)), cos(rad(y)), sin(rad(y)), cos(rad(r)), sin(rad(r))
    return { cy * cp, cy * sp * sr - sy * cr, cy * sp * cr + sy * sr, 0,
             sy * cp, sy * sp * sr + cy * cr, sy * sp * cr - cy * sr, 0,
             -sp, cp * sr, cp * cr, 0 }
end

--- the smallest turn taking direction (ax,ay,az) to (bx,by,bz), both unit
local function Swing(ax, ay, az, bx, by, bz)
    local kx, ky, kz = ay * bz - az * by, az * bx - ax * bz, ax * by - ay * bx
    local c = ax * bx + ay * by + az * bz
    local s = 1 / (1 + max(c, -0.999))
    return { c + kx * kx * s, kx * ky * s - kz, kx * kz * s + ky, 0,
             ky * kx * s + kz, c + ky * ky * s, ky * kz * s - kx, 0,
             kz * kx * s - ky, kz * ky * s + kx, c + kz * kz * s, 0 }
end

--- turn (and scale and move) about the joint (jx, jy, jz)
local function About(m, jx, jy, jz, mx, my, mz, sx, sy, sz)
    local o = { m[1] * sx, m[2] * sy, m[3] * sz, 0, m[5] * sx, m[6] * sy, m[7] * sz, 0, m[9] * sx, m[10] * sy, m[11] * sz, 0 }
    local x, y, z = Apply(o, jx, jy, jz)
    o[4], o[8], o[12] = jx + mx - x, jy + my - y, jz + mz - z
    return o
end

-- ------------------------------------------------------------------ the skeleton
local joints
local function Joints()
    if joints and joints.of == TBMG_JUNIPER_BONES then return joints end
    joints = { of = TBMG_JUNIPER_BONES, order = TBMG_JUNIPER_BONES, at = {}, parent = {} }
    for _, b in ipairs(TBMG_JUNIPER_BONES) do
        joints.at[b[1]] = { b[3], b[4], b[5] }
        joints.parent[b[1]] = b[2] ~= "" and b[2] or nil
    end
    return joints
end

--- where each bone ends up: { name = matrix }, from turns { name = { p, y, r, move =, scale = } }
function R.Solve(turns, reach)
    local J = Joints()
    local world = {}
    local function Bone(name)
        if world[name] then return world[name] end
        local parent = J.parent[name]
        local above = parent and Bone(parent) or Identity()
        local t = turns[name]
        local m = above
        if t then
            local j, mv, sc = J.at[name], t.move, t.scale
            local local_ = About(Turn(t[1] or 0, t[2] or 0, t[3] or 0), j[1], j[2], j[3], mv and mv[1] or 0, mv and mv[2] or 0,
                mv and mv[3] or 0, sc and sc[1] or 1, sc and sc[2] or 1, sc and sc[3] or 1)
            m = Mul(above, local_)
        end
        world[name] = m
        return m
    end

    -- limbs that reach for a point: solved in two bones after the body above them has moved
    for upper, want in pairs(reach or {}) do
        local lower, tip = want.lower, want.tip
        local parent = J.parent[upper]
        local P = Bone(parent)
        local s, e, w = J.at[upper], J.at[lower], J.at[tip]
        local hx, hy, hz = w[1] + want.off[1], w[2] + want.off[2], w[3] + want.off[3]      -- the palm / sole
        -- the target seen from the parent's own space (its turn is a rotation: transpose undoes it)
        local dx, dy, dz = want[1] - P[4], want[2] - P[8], want[3] - P[12]
        local gx = P[1] * dx + P[5] * dy + P[9] * dz
        local gy = P[2] * dx + P[6] * dy + P[10] * dz
        local gz = P[3] * dx + P[7] * dy + P[11] * dz
        local a = sqrt((e[1] - s[1]) ^ 2 + (e[2] - s[2]) ^ 2 + (e[3] - s[3]) ^ 2)
        local b = sqrt((hx - e[1]) ^ 2 + (hy - e[2]) ^ 2 + (hz - e[3]) ^ 2)
        local k = want.k or 1
        if k < 1 then                                                       -- ease from where the limb hangs
            gx, gy, gz = lerp(k, hx, gx), lerp(k, hy, gy), lerp(k, hz, gz)
        end
        local rx, ry, rz = gx - s[1], gy - s[2], gz - s[3]
        local len = sqrt(rx * rx + ry * ry + rz * rz)
        local d = clamp(len, abs(a - b) + 0.5, a + b - 0.5)
        rx, ry, rz = rx / len, ry / len, rz / len
        local px, py, pz = want.pole[1], want.pole[2], want.pole[3]
        local dot = px * rx + py * ry + pz * rz
        px, py, pz = px - rx * dot, py - ry * dot, pz - rz * dot
        local pl = sqrt(px * px + py * py + pz * pz)
        px, py, pz = px / pl, py / pl, pz / pl
        local c = clamp((a * a + d * d - b * b) / (2 * a * d), -1, 1)
        local sn = sqrt(1 - c * c)
        local ex, ey, ez = s[1] + rx * a * c + px * a * sn, s[2] + ry * a * c + py * a * sn, s[3] + rz * a * c + pz * a * sn
        local tx, ty, tz = s[1] + rx * d, s[2] + ry * d, s[3] + rz * d
        -- upper: point it at the new elbow
        local R1 = Swing((e[1] - s[1]) / a, (e[2] - s[2]) / a, (e[3] - s[3]) / a, (ex - s[1]) / a, (ey - s[2]) / a, (ez - s[3]) / a)
        local U = About(R1, s[1], s[2], s[3], 0, 0, 0, 1, 1, 1)
        -- lower: carried by the upper, then turned about the new elbow to the target
        local cx, cy, cz = Apply(U, hx, hy, hz)
        local v1x, v1y, v1z = (cx - ex) / b, (cy - ey) / b, (cz - ez) / b
        local v2x, v2y, v2z = tx - ex, ty - ey, tz - ez
        local v2 = sqrt(v2x * v2x + v2y * v2y + v2z * v2z)
        local R2 = Swing(v1x, v1y, v1z, v2x / v2, v2y / v2, v2z / v2)
        local L = Mul(About(R2, ex, ey, ez, 0, 0, 0, 1, 1, 1), U)
        world[upper] = Mul(P, U)
        world[lower] = Mul(P, L)
        world[tip] = world[lower]
        if want.turn then                                                   -- a last twist of the hand or foot
            local t = want.turn
            world[tip] = Mul(world[lower], About(Turn(t[1], t[2], t[3]), w[1], w[2], w[3], 0, 0, 0, 1, 1, 1))
        end
    end
    for _, b in ipairs(J.order) do Bone(b[1]) end
    return world
end

--- where a standing point carried by `bone` ends up
function R.Point(world, bone, x, y, z)
    return Apply(world[bone] or Identity(), x, y, z)
end

-- ------------------------------------------------------------------ the places the game cares about
R.HAND = { 80, -20, 150 }
R.GULP = { 78, -12, 170 }      -- her hand brings them up to here, into her open mouth
R.MOUTH = { 74, -8, 180 }      -- where they go out of sight      -- where a held player is (her right hand)
R.PINNED = { 56, -48, 15 }     -- her right foot, on somebody lying under it

local function ArmReach(side, x, y, z, k)
    local s = side == "L" and 1 or -1
    return "arm_" .. side, { x, y, z, lower = "fore_" .. side, tip = "hand_" .. side, off = { 7, -s * 2, -2 },
        pole = { -0.2, s * 0.8, -0.6 }, k = k }
end

local function LegReach(side, x, y, z, k)
    local s = side == "L" and 1 or -1
    return "thigh_" .. side, { x, y, z, lower = "shin_" .. side, tip = "foot_" .. side, off = { 12, 0, -9 },
        pole = { 1, s * 0.2, 0.3 }, k = k }
end

local TAILS = { "tail1", "tail2", "tail3", "tail4" }

--[[ The pose for `act` (JUNIPER_*), `t` seconds into it. `s` carries: now, walking,
     lick (seconds since she last licked, or nil), bump (0..1, somebody struggling).
     Returns turns, reach, and extras for the client (tongue out, mouth open...). ]]
function R.Pose(act, t, s)
    local now = s.now
    local breath = sin(now * 1.7)
    local T, reach, extra = {}, {}, {}

    local function Set(name, p, y, r, move, scale) T[name] = { p or 0, y or 0, r or 0, move = move, scale = scale } end

    local neck1, neck2, head, jaw = 0, 0, 0, 0
    local headYaw, headRoll = sin(now * 0.53) * 7, sin(now * 0.37) * 3
    local chest, spine = breath * 0.8, 0
    local tailYaw, tailSpeed, tailLift = 7, 1.3, 0
    local wingFold, wingFlap, wingLift = 14, sin(now * 1.1) * 4, 0
    local belly = 1 + breath * 0.022
    local lidBlink = 0
    local hips = { 0, 0, 0 }
    local tongueOut, tongueCurl = 0, 0

    -- a blink now and then
    local blink = (now + 0.37) % 4.3
    if blink < 0.22 then lidBlink = sin(blink / 0.22 * pi) end

    if s.walking then
        local fast = act == JUNIPER_CHASE
        local w = now * (fast and 9.5 or 5.6)
        local a = sin(w)
        local swing = fast and 34 or 24
        Set("thigh_L", -a * swing, 0, 0)
        Set("thigh_R", a * swing, 0, 0)
        Set("shin_L", max(0, cos(w)) * swing * 1.1, 0, 0)
        Set("shin_R", max(0, -cos(w)) * swing * 1.1, 0, 0)
        Set("foot_L", a * swing * 0.45, 0, 0)
        Set("foot_R", -a * swing * 0.45, 0, 0)
        Set("arm_L", a * 16, 0, 0)
        Set("arm_R", -a * 16, 0, 0)
        hips = { 0, a * 3.5, -abs(cos(w)) * 5 }
        spine = a * 3
        tailYaw, tailSpeed = 13, fast and 9.5 or 5.6
        headYaw = -a * 3
    end

    if act == JUNIPER_CHASE then
        neck1, head, chest = 10, -6, 6
        wingFold, wingFlap, wingLift = -4, sin(now * 6) * 10, 8
        tailSpeed = 5
    elseif act == JUNIPER_TALK then
        head = 4 + sin(now * 2.3) * 6
        headRoll = sin(now * 1.1) * 8
        if t < 3.2 then jaw = max(0, sin(now * 10.5)) * 13 + max(0, sin(now * 17)) * 4 end
        local g = ease(t / 0.5) * (1 - ease((t - 3.0) / 0.5))
        local key, val = ArmReach("L", 92, 46, 165 + sin(now * 3) * 9, g)
        if g > 0 then reach[key] = val end
    elseif act == JUNIPER_HOLD then
        local k = ease(t / 0.45)
        local key, val = ArmReach("R", R.HAND[1], R.HAND[2], R.HAND[3], k)
        reach[key] = val
        chest = lerp(k, chest, 4)
        neck1, neck2, head = 0, 8 * k, 50 * k                                    -- chin down, looking at them
        headYaw, headRoll = -8 * k, -5 * k
        local lick = s.lick
        if lick and lick >= 0 and lick < 1.05 then
            -- a broad dog lick: down to them, then drag the tongue slowly upward
            local u = lick / 1.05
            local out = sin(clamp(u / 0.95, 0, 1) * pi)
            local drag = ease((u - 0.18) / 0.62)
            neck1 = neck1 + out * lerp(drag, 12, -2)
            neck2 = neck2 + out * lerp(drag, 6, -3)
            head = head + out * lerp(drag, 12, -20)
            jaw = out * 32
            tongueOut, tongueCurl = out, lerp(drag, 0.35, -1.3)
            lidBlink = max(lidBlink, out * 0.8)                                  -- eyes half shut, enjoying it
        end
    elseif act == JUNIPER_GULP then
        -- down over them with her mouth wide, up with them, head back, and down it goes
        local held = 1 - ease((t - 0.62) / 0.4)
        local dip = ease(t / 0.45) * held
        local back = ease((t - 0.82) / 0.3) * (1 - ease((t - 1.5) / 0.3))
        chest = lerp(1 - held, 4, chest)
        neck1 = 2 * dip - 8 * back
        neck2 = 8 * held - 14 * back
        head = 50 * held - 8 * dip - 26 * back
        headYaw = -8 * held
        local up = ease(t / 0.45)
        local key, val = ArmReach("R", lerp(up, R.HAND[1], R.GULP[1]), lerp(up, R.HAND[2], R.GULP[2]), lerp(up, R.HAND[3], R.GULP[3]),
            1 - ease((t - 0.95) / 0.4))
        reach[key] = val
        jaw = 50 * ease(t / 0.3) * (1 - ease((t - 0.76) / 0.18))
        tongueOut, tongueCurl = 0.6 * ease(t / 0.25) * (1 - ease((t - 0.55) / 0.2)), 0.6
        local down = (t - 1.0) / 0.8
        if down > 0 and down < 1 then extra.lump = down end
        if t > 0.95 then lidBlink = 1 - ease((t - 1.55) / 0.25) end
    elseif act == JUNIPER_REGULP then
        local k = ease(t / 0.35) * (1 - ease((t - 1.45) / 0.3))
        neck1, neck2, head = -8 * k, -14 * k, -24 * k
        jaw = 16 * ease(t / 0.2) * (1 - ease((t - 0.45) / 0.15))
        local down = (t - 0.45) / 0.85
        if down > 0 and down < 1 then extra.lump = down end
        local key, val = ArmReach("L", 82, 24, 130 - sin(t * 5) * 6, ease((t - 0.9) / 0.3))
        if t > 0.9 then reach[key] = val end
        lidBlink = max(lidBlink, k * 0.9)
    elseif act == JUNIPER_STOMP then
        local up = ease(t / 0.34)
        local down = ease((t - 0.42) / 0.12)
        Set("thigh_R", -52 * up * (1 - down), 0, 0)
        Set("shin_R", 34 * up * (1 - down), 0, 0)
        hips = { 0, 7 * up * (1 - down), -6 * down }
        chest, neck1, head = -5 * up + 16 * down, 8 * down, 12 * down
        wingFold, wingLift = -6, 14 * up
        tailYaw = 4
    elseif act == JUNIPER_PIN then
        local key, val = LegReach("R", R.PINNED[1], R.PINNED[2], R.PINNED[3], 1)
        reach[key] = val
        hips = { 0, 6, 0 }
        chest, neck1, neck2, head = 8, 16, 10, 14
        headYaw, headRoll = -16, sin(now * 0.8) * 9
        jaw = max(0, sin(now * 2.2)) * 4
    elseif act == JUNIPER_SIT then
        local k = ease(t / 0.55)
        hips = { -8 * k, 0, -62 * k }
        for _, side in ipairs({ "L", "R" }) do
            local y = side == "L" and 62 or -62
            local key, val = LegReach(side, 62, y, 12, k)
            reach[key] = val
        end
        spine = 0
        chest = -4 * k
        head = -2 + sin(now * 0.6) * 4
        headYaw = sin(now * 0.45) * 16
        tailLift = 8 * k
        belly = belly + (s.bump or 0) * 0.05 * sin(now * 38)
        lidBlink = max(lidBlink, 0.55 * k)                                     -- quite content
    elseif act == JUNIPER_THROAT then
        neck1, neck2, head = 12 + sin(now * 9) * 3, -4, 6 + sin(now * 13) * 3
        headRoll = sin(now * 7) * 7
        jaw = 12 + max(0, sin(now * 6)) * 14
        tongueOut = 0.35 + max(0, sin(now * 6)) * 0.2
        for _, side in ipairs({ "L", "R" }) do
            local key, val = ArmReach(side, 62, side == "L" and 17 or -17, 205, ease(t / 0.3))
            reach[key] = val
        end
        extra.stuck = 1
        lidBlink = max(lidBlink, 0.35)
    elseif act == JUNIPER_SPIT then
        local k = ease(t / 0.18) * (1 - ease((t - 0.95) / 0.25))
        neck1, neck2, head = 22 * k, 10 * k, 2 * k
        jaw = 44 * k
        tongueOut, tongueCurl = 0.9 * k, 0.5
        chest = 12 * k
    elseif act == JUNIPER_POTION then
        local k = ease(t / 0.4)
        local lift = ease((t - 3.3) / 0.55)
        local key, val = ArmReach("R", lerp(lift, R.HAND[1], R.GULP[1]), lerp(lift, R.HAND[2], R.GULP[2]), lerp(lift, R.HAND[3], R.GULP[3]), k)
        reach[key] = val
        local pour = ease((t - 0.5) / 0.5) * (1 - ease((t - 3.0) / 0.4))
        key, val = ArmReach("L", R.HAND[1] - 4, R.HAND[2] + 26, R.HAND[3] + 34, pour)
        if pour > 0 then reach[key] = val end
        chest = 4 * k
        neck1, neck2, head = 2 * lift, 8 * k, 46 * k - 6 * lift                       -- then she takes them
        headYaw = -8
        jaw = 44 * lift * (1 - ease((t - 4.15) / 0.2))
        if t > 3.3 then tongueOut, tongueCurl = 0.5 * lift, 0.4 end
        if t > 4.2 then
            local after = ease((t - 4.2) / 0.3)
            neck1, neck2, head = 2 * (1 - after) - 6 * after, 8 * (1 - after) - 8 * after, 40 * (1 - after) - 18 * after
        end
    elseif act == JUNIPER_DOWN then
        local k = ease(t / 1.0)
        extra.fall = k
        neck1, head, jaw = 14 * k, 18 * k, 18 * k
        lidBlink = k
        wingFold = 40 * k
        tailYaw = 0
    elseif not s.walking then
        -- standing about: weight shifting, an occasional look over
        hips = { 0, sin(now * 0.45) * 2.4, 0 }
        headRoll = headRoll + max(0, sin(now * 0.21)) * 5
    end

    -- the pieces
    Set("hips", 0, 0, 0, hips)
    Set("spine", spine * 0.4, spine, 0)
    Set("belly", 0, 0, 0, nil, { belly, belly, 1 + (belly - 1) * 0.4 })
    Set("chest", chest, 0, 0)
    Set("neck1", neck1, headYaw * 0.3, 0)
    Set("neck2", neck2, headYaw * 0.3, headRoll * 0.3)
    Set("head", head, headYaw * 0.4, headRoll * 0.7)
    Set("jaw", jaw, 0, 0)
    local lump = extra.stuck and (1.9 + (s.bump or 0) * 0.35 * sin(now * 40)) or 1
    if extra.lump and extra.lump < 0.35 then lump = 1 + sin(extra.lump / 0.35 * pi) * 1.0 end
    Set("throat", 0, 0, 0, extra.stuck and { 2, sin(now * 31) * (s.bump or 0) * 3, 0 } or nil, { lump, lump, lump })
    if extra.lump and extra.lump >= 0.3 then
        local d = sin(clamp((extra.lump - 0.3) / 0.7, 0, 1) * pi)
        T.belly.scale = { belly + d * 0.16, belly + d * 0.12, 1 + d * 0.06 }
    end
    Set("tongue1", -4 * tongueCurl * tongueOut, 0, 0, { 20 * tongueOut, 0, -3 * tongueOut })
    Set("tongue2", 12 * tongueCurl * tongueOut, 0, 0)
    Set("tongue3", 17 * tongueCurl * tongueOut, 0, 0)
    Set("lid_L", 46 * lidBlink, 0, 0)
    Set("lid_R", 46 * lidBlink, 0, 0)
    for i, name in ipairs(TAILS) do
        Set(name, -tailLift * (i == 1 and 1 or 0.4), sin(now * tailSpeed - i * 0.85) * tailYaw * (0.55 + i * 0.22), 0)
    end
    -- wings: folded back a little, flapping from the shoulder
    Set("wing_L", 0, wingFold, wingFlap * 0.5 + wingLift)
    Set("wing_R", 0, -wingFold, -(wingFlap * 0.5 + wingLift))
    Set("wing2_L", 0, wingFold * 0.4, wingFlap)
    Set("wing2_R", 0, -wingFold * 0.4, -wingFlap)
    if extra.fall then
        Set("root", 0, 0, 84 * extra.fall, { 0, 0, 34 * sin(extra.fall * pi / 2) })
    end
    return T, reach, extra
end
