--[[===========================================================================
    The SWAT rifle's support hand: a thumb-over-top grip (fingers wrap under the
    handguard, thumb comes over it, so the hand closes in a circle) and the
    magazine swap for the player's reload. Works on any HL2 skeleton, so it is
    used for SWAT officers, players holding the rifle and first-person hands.

    Points are given in the rifle's own space (+X muzzle, +Y left, +Z up).
===========================================================================--]]

TBMG_SWATGRIP = TBMG_SWATGRIP or {}
local G = TBMG_SWATGRIP

local sqrt, cos, sin, pi, atan2, max, min = math.sqrt, math.cos, math.sin, math.pi, math.atan2 or math.atan, math.max, math.min

-- ---------------------------------------------------------------- vectors as { x, y, z }
local function V(x, y, z) return { x, y, z } end
local function Add(a, b) return { a[1] + b[1], a[2] + b[2], a[3] + b[3] } end
local function Sub(a, b) return { a[1] - b[1], a[2] - b[2], a[3] - b[3] } end
local function Mul(a, s) return { a[1] * s, a[2] * s, a[3] * s } end
local function Dot(a, b) return a[1] * b[1] + a[2] * b[2] + a[3] * b[3] end
local function Cross(a, b) return { a[2] * b[3] - a[3] * b[2], a[3] * b[1] - a[1] * b[3], a[1] * b[2] - a[2] * b[1] } end
local function Len(a) return sqrt(Dot(a, a)) end
local function Unit(a) local l = Len(a) if l < 1e-6 then return { 1, 0, 0 } end return Mul(a, 1 / l) end
local function Lerp(a, b, t) return Add(a, Mul(Sub(b, a), t)) end

-- a bone is { pos, x, y, z }: where it is and which way its own axes point
local function ToLocal(f, p) local d = Sub(p, f.pos) return { Dot(d, f.x), Dot(d, f.y), Dot(d, f.z) } end
local function ToWorld(f, l) return Add(f.pos, Add(Mul(f.x, l[1]), Add(Mul(f.y, l[2]), Mul(f.z, l[3])))) end
-- the direction v after the turn that took bone `was` to bone `now`
local function Carry(was, now, v)
    return Add(Mul(now.x, Dot(v, was.x)), Add(Mul(now.y, Dot(v, was.y)), Mul(now.z, Dot(v, was.z))))
end
-- v after the smallest turn that takes direction a to direction b
local function Swing(a, b, v)
    local k, c = Cross(a, b), Dot(a, b)
    if c < -0.999 then return Sub(Mul(a, 2 * Dot(a, v)), v) end
    return Add(Mul(v, c), Add(Cross(k, v), Mul(k, Dot(k, v) / (1 + c))))
end
--- carry a bone along with its parent, then point its `oldDir` at `newDir`
local function Turned(was, parentWas, parentNow, pos, oldDir, newDir)
    local carried = { pos = pos, x = Carry(parentWas, parentNow, was.x), y = Carry(parentWas, parentNow, was.y), z = Carry(parentWas, parentNow, was.z) }
    if oldDir then
        local from = Unit(Carry(parentWas, parentNow, oldDir))
        carried.x, carried.y, carried.z = Swing(from, newDir, carried.x), Swing(from, newDir, carried.y), Swing(from, newDir, carried.z)
    end
    return carried
end

-- ---------------------------------------------------------------- the grips

-- the support hand: low on the left side of the handguard with a straight wrist, fingers wrapped
-- under it and only the thumb resting up over the top
G.HOLD = {
    wrist = V(0.6, 3.0, -0.7), fwd = V(0.75, -0.47, -0.47), across = V(-0.66, -0.53, -0.53), elbow = V(-0.35, 0.6, -1.0),
    centre = V(0, 0, 0.55), axis = V(1, 0, 0), side = V(0, 1, 0),
    fingers = { 1.95, 1.95 }, thumb = { 2.0, 2.5 }, lead = 0.4,
    thumbPath = { V(3.0, 2.2, 0.9), V(4.2, 1.45, 2.2), V(5.4, 0.5, 2.55) },
}
-- the hand round the magazine, fingers across its front
G.MAG = {
    wrist = V(-8.6, 2.6, -7.6), fwd = V(0.86, -0.28, 0.42), across = V(0.3, -0.1, -0.95), elbow = V(-0.2, 1.0, -0.8),
    centre = V(-5.5, 0, 0), axis = V(0, 0, 1), side = V(0, 1, 0),
    fingers = { 1.25, 2.35 }, thumb = { 1.25, 2.35 }, lead = 0.15,
}
-- the open palm under the magazine, to knock it home
G.SLAP = {
    wrist = V(-6.6, 2.4, -10.6), fwd = V(0.62, -0.78, 0.05), across = V(-0.78, -0.62, 0), elbow = V(-0.2, 0.8, -0.9),
    centre = V(-4.6, 0, -8.2), axis = V(1, 0, 0), side = V(0, 1, 0),
    fingers = { 2.6, 1.6 }, thumb = { 2.6, 1.6 }, lead = 0.3,
}
-- the trigger hand round the pistol grip, first finger laid on the trigger
G.RIGHT = {
    hand = "R", wrist = V(-15.7, -1.9, -4.1), fwd = V(0.97, 0.16, 0.12), across = V(-0.24, 0.0, -0.97), elbow = V(-0.5, -0.7, -0.8),
    centre = V(-13.0, 0, -4.0), axis = V(0.3, 0, 0.95), side = V(0, -1, 0), way = 1,
    fingers = { 1.3, 1.85 }, thumb = { 1.35, 1.9 }, lead = 0.1,
    indexPath = { V(-10.6, -1.35, -2.4), V(-9.2, -0.9, -2.4), V(-8.5, -0.2, -2.6) },
}

-- in first person the arms have to come up from the bottom of the screen, not from beside the camera
G.FIRST_PERSON = {
    shoulder = V(6.5, 1.5, -6), elbow = V(-0.3, 0.35, -1.0),
    shoulderR = V(2.0, -2.0, -5.0), elbowR = V(-0.45, -0.6, -1.0),
    low = V(-2.0, 1.0, -6.5),          -- the left shoulder drops out of the picture while reloading
}

-- ---------------------------------------------------------------- solving

local FINGERS = { "Finger0", "Finger1", "Finger2", "Finger3", "Finger4" }

--- the next joint round an ellipse: `len` from p, turning the way `way` says
local function Round(pu, pv, len, a, b, way)
    local from = atan2(pv / b, pu / a)
    local lastT, lastD = from, sqrt((cos(from) * a - pu) ^ 2 + (sin(from) * b - pv) ^ 2)
    if lastD >= len then                                      -- too far out: head straight for it
        local du, dv = cos(from) * a - pu, sin(from) * b - pv
        return pu + du / lastD * len, pv + dv / lastD * len
    end
    for i = 1, 64 do
        local t = from + way * i * pi / 64
        local d = sqrt((cos(t) * a - pu) ^ 2 + (sin(t) * b - pv) ^ 2)
        if d >= len then
            local at = lastT + (t - lastT) * (len - lastD) / max(1e-4, d - lastD)
            return cos(at) * a, sin(at) * b
        end
        lastT, lastD = t, d
    end
    return cos(lastT) * a, sin(lastT) * b
end

--- New places for one arm (grip.hand says which, left if it doesn't).
--- bones: name -> bone for "X_UpperArm", "X_Forearm", "X_Hand" and the fifteen finger bones
--- gun: { pos, x, y, z, scale }. offset moves the grip (the magazine coming out).
--- view: G.FIRST_PERSON for your own hands
function G.Solve(bones, gun, grip, offset, view)
    offset = offset or V(0, 0, 0)
    local k = gun.scale or 1
    local S = (grip.hand or "L") .. "_"
    local function Dir(v) return Add(Mul(gun.x, v[1]), Add(Mul(gun.y, v[2]), Mul(gun.z, v[3]))) end
    local function Point(p) return Add(gun.pos, Mul(Dir(p), k)) end
    local function InGun(p) local d = Sub(p, gun.pos) return { Dot(d, gun.x) / k, Dot(d, gun.y) / k, Dot(d, gun.z) / k } end

    local shoulder, forearm, palm = bones[S .. "UpperArm"], bones[S .. "Forearm"], bones[S .. "Hand"]
    local upper, fore, hand = shoulder, forearm, palm
    local out = {}

    -- the arm: put the elbow out to the side and reach for the wrist
    local a, b = Len(Sub(fore.pos, upper.pos)), Len(Sub(hand.pos, fore.pos))
    local right = grip.hand == "R"
    if view then
        local push = right and view.shoulderR or view.shoulder
        upper = { pos = Add(upper.pos, Mul(Dir(push), k)), x = upper.x, y = upper.y, z = upper.z }
    end
    local elbowTo = view and (right and view.elbowR or view.elbow) or grip.elbow
    local shift = Sub(upper.pos, shoulder.pos)
    fore = { pos = Add(fore.pos, shift), x = fore.x, y = fore.y, z = fore.z }
    hand = { pos = Add(hand.pos, shift), x = hand.x, y = hand.y, z = hand.z }
    local want = Point(Add(grip.wrist, offset))
    local reach = Sub(want, upper.pos)
    local d = max(math.abs(a - b) + 0.2, min(a + b - 0.05, Len(reach)))
    local dir = Unit(reach)
    local wrist = Add(upper.pos, Mul(dir, d))
    local pole = Dir(elbowTo)
    pole = Unit(Sub(pole, Mul(dir, Dot(pole, dir))))
    local ca = max(-1, min(1, (a * a + d * d - b * b) / (2 * a * d)))
    local elbow = Add(upper.pos, Add(Mul(dir, a * ca), Mul(pole, a * sqrt(1 - ca * ca))))
    out[S .. "UpperArm"] = Turned(upper, upper, upper, upper.pos, Sub(fore.pos, upper.pos), Unit(Sub(elbow, upper.pos)))
    out[S .. "Forearm"] = Turned(fore, upper, out[S .. "UpperArm"], elbow, Sub(hand.pos, fore.pos), Unit(Sub(wrist, elbow)))

    -- the hand: line up wrist-to-knuckles and index-to-little-finger with what the grip asks
    local fl = Unit(ToLocal(palm, bones[S .. "Finger2"].pos))
    local al = Sub(ToLocal(palm, bones[S .. "Finger4"].pos), ToLocal(palm, bones[S .. "Finger1"].pos))
    al = Unit(Sub(al, Mul(fl, Dot(al, fl))))
    local nl = Mul(Cross(fl, al), -1)
    local f = Unit(Dir(grip.fwd))
    local c = Dir(grip.across)
    c = Unit(Sub(c, Mul(f, Dot(c, f))))
    local n = Mul(Cross(f, c), -1)
    local function Axis(i) return Add(Mul(f, fl[i]), Add(Mul(c, al[i]), Mul(n, nl[i]))) end
    local placed = { pos = wrist, x = Axis(1), y = Axis(2), z = Axis(3) }
    out[S .. "Hand"] = placed

    -- half of the hand's twist goes into the forearm, so the wrist doesn't pinch
    local along = Unit(Sub(wrist, elbow))
    local bone = out[S .. "Forearm"]
    local was, now = Carry(fore, bone, hand.y), placed.y
    local p, q = Unit(Sub(was, Mul(along, Dot(was, along)))), Unit(Sub(now, Mul(along, Dot(now, along))))
    local twist = atan2(Dot(Cross(p, q), along), Dot(p, q)) * 0.5
    local ct, st = cos(twist), sin(twist)
    local function Spin(v) return Add(Mul(v, ct), Add(Mul(Cross(along, v), st), Mul(along, Dot(along, v) * (1 - ct)))) end
    bone.x, bone.y, bone.z = Spin(bone.x), Spin(bone.y), Spin(bone.z)

    -- the fingers: joint by joint round the grip, except the ones told exactly where to lie
    local axis, side = Unit(grip.axis), Unit(grip.side)
    local upv = Cross(axis, side)
    local centre = Add(grip.centre, offset)
    for fi, name in ipairs(FINGERS) do
        local names = { name, name .. "1", name .. "2" }
        local b1, b2, b3 = bones[S .. names[1]], bones[S .. names[2]], bones[S .. names[3]]
        if b1 and b2 and b3 then
            local thumb = fi == 1
            local size = thumb and grip.thumb or grip.fingers
            local way = (grip.way or -1) * (thumb and -1 or 1)
            local path = (thumb and grip.thumbPath) or (fi == 2 and grip.indexPath) or nil
            local lengths = { Len(Sub(b2.pos, b1.pos)), Len(Sub(b3.pos, b2.pos)) }
            lengths[3] = lengths[2] * 0.85
            local at = ToWorld(placed, ToLocal(palm, b1.pos))
            local was, parentWas, parentNow = { b1, b2, b3 }, palm, placed
            local dirs = { Sub(b2.pos, b1.pos), Sub(b3.pos, b2.pos), Sub(b3.pos, b2.pos) }
            for j = 1, 3 do
                local nextPoint
                if path then
                    nextPoint = Point(Add(path[j], offset))
                else
                    local rel = Sub(InGun(at), centre)
                    local far, pu, pv = Dot(rel, axis), Dot(rel, side), Dot(rel, upv)
                    local len = lengths[j] / k
                    local lead = thumb and grip.lead * len or 0
                    local nu, nv = Round(pu, pv, sqrt(max(0.01, len * len - lead * lead)), size[1], size[2], way)
                    nextPoint = Point(Add(centre, Add(Mul(axis, far + lead), Add(Mul(side, nu), Mul(upv, nv)))))
                end
                local newDir = Unit(Sub(nextPoint, at))
                local bone = Turned(was[j], parentWas, parentNow, at, dirs[j], newDir)
                out[S .. names[j]] = bone
                parentWas, parentNow = was[j], bone
                at = Add(at, Mul(newDir, lengths[j]))
            end
        end
    end
    return out
end

--- part way from one solved arm to another
function G.Blend(one, two, t)
    local out = {}
    for name, a in pairs(one) do
        local b = two[name] or a
        local x = Unit(Lerp(a.x, b.x, t))
        local z = Lerp(a.z, b.z, t)
        z = Unit(Sub(z, Mul(x, Dot(z, x))))
        out[name] = { pos = Lerp(a.pos, b.pos, t), x = x, y = Cross(z, x), z = z }
    end
    return out
end

-- ---------------------------------------------------------------- shouldering (SWAT)

-- the metrocop's own animations hold a long gun at the belly, so officers who are aiming are
-- posed here instead: stock in the shoulder, sight up at the eye, both arms on the gun
G.HAND_AXES = { V(0.981, 0.0349, 0.1907), V(0.0343, -0.9994, 0.0067), V(0.1908, 0, -0.9816) }
G.AIM = {
    weapon_mcpd_rifle   = { butt = V(-24.6, 0, -0.4), sight = V(-10.0, 0, 4.1), hand = V(-16.0, -1.8, -5.2) },
    weapon_mcpd_beanbag = { butt = V(-23.2, 0, -1.8), sight = V(-9.2, 0, 2.3),  hand = V(-12.3, -1.9, -5.9), fore = V(3.6, 0, -1.1) },
}

local BLADE = math.rad(28)                     -- the body turns this far so the support shoulder leads

local function TurnZ(v, c, s) return { v[1] * c - v[2] * s, v[1] * s + v[2] * c, v[3] } end
local function TurnOn(axis, ang, v)
    local c, s = cos(ang), sin(ang)
    return Add(Mul(v, c), Add(Mul(Cross(axis, v), s), Mul(axis, Dot(axis, v) * (1 - c))))
end

--- bones: the upper body by short name ("Spine2", "Head1", "R_UpperArm" ... "L_Finger42")
--- target: what they are aiming at. spec: G.AIM[weapon class]. k: how big the gun is drawn
--- Returns the new places for those bones and where the gun ends up.
function G.Aim(bones, target, spec, k)
    local right0, left0 = bones.R_UpperArm, bones.L_UpperArm
    local across = Sub(left0.pos, right0.pos)
    local face = Unit(Cross({ across[1], across[2], 0 }, { 0, 0, 1 }))          -- the way the chest faces now
    local flat = Sub(target, right0.pos)
    flat = Unit({ flat[1], flat[2], 0 })

    -- 1. turn the upper body so the chest is bladed to the target
    local want = TurnZ(flat, cos(-BLADE), sin(-BLADE))
    local turn = atan2(face[1] * want[2] - face[2] * want[1], face[1] * want[1] + face[2] * want[2])
    turn = max(-1.4, min(1.4, turn))
    local c, sn = cos(turn), sin(turn)
    local hub = bones.Spine2.pos
    local new = {}
    for name, b in pairs(bones) do
        new[name] = { pos = Add(hub, TurnZ(Sub(b.pos, hub), c, sn)), x = TurnZ(b.x, c, sn), y = TurnZ(b.y, c, sn), z = TurnZ(b.z, c, sn) }
    end

    -- 2. put the gun in the shoulder, pointing at the target
    local shoulder = new.R_UpperArm.pos
    local eye = Add(new.Head1.pos, { 0, 0, 3 })
    local f = Unit(Sub(target, eye))
    f = Unit({ f[1], f[2], max(-0.62, min(0.62, f[3])) })
    local r = Unit(Cross(f, { 0, 0, 1 }))
    local u = Cross(r, f)
    local gun = { x = f, y = Mul(r, -1), z = u, scale = k }
    local function Dir(v) return Add(Mul(gun.x, v[1]), Add(Mul(gun.y, v[2]), Mul(gun.z, v[3]))) end
    local pocket = Add(shoulder, Add(Mul(r, -2.6), Mul(f, 1.6)))
    gun.pos = Sub(pocket, Mul(Dir(spec.butt), k))
    -- bring the sight up to the eye
    local sight = Add(gun.pos, Mul(Dir(spec.sight), k))
    local lift = max(0, min(5, eye[3] - 1.2 - sight[3]))
    gun.pos = Add(gun.pos, { 0, 0, lift })

    -- 3. the head turns to the sight and settles on the stock
    local head = new.Head1
    local tipped = {}
    local look = atan2(want[1] * flat[2] - want[2] * flat[1], want[1] * flat[1] + want[2] * flat[2])
    local lc, ls = cos(look), sin(look)
    for _, axis in ipairs({ "x", "y", "z" }) do
        local v = TurnZ(head[axis], lc, ls)
        v = TurnOn(r, math.asin(f[3]) - 0.14, v)          -- nod with the aim, and down to the stock
        tipped[axis] = TurnOn(f, 0.2, v)                  -- cheek over to the gun
    end
    new.Head1 = { pos = head.pos, x = tipped.x, y = tipped.y, z = tipped.z }

    -- 4. the trigger hand goes exactly where the gun is drawn from
    local upper, fore, hand = new.R_UpperArm, new.R_Forearm, new.R_Hand
    local a, b = Len(Sub(fore.pos, upper.pos)), Len(Sub(hand.pos, fore.pos))
    local wrist = Add(gun.pos, Mul(Dir(spec.hand), k))
    local reach = Sub(wrist, upper.pos)
    local d = max(math.abs(a - b) + 0.2, min(a + b - 0.05, Len(reach)))
    local dir = Unit(reach)
    wrist = Add(upper.pos, Mul(dir, d))
    local pole = Add(Mul(r, 0.55), Mul(u, -1.0))              -- elbow down and a little out
    pole = Unit(Sub(pole, Mul(dir, Dot(pole, dir))))
    local ca = max(-1, min(1, (a * a + d * d - b * b) / (2 * a * d)))
    local elbow = Add(upper.pos, Add(Mul(dir, a * ca), Mul(pole, a * sqrt(1 - ca * ca))))
    new.R_UpperArm = Turned(upper, upper, upper, upper.pos, Sub(fore.pos, upper.pos), Unit(Sub(elbow, upper.pos)))
    new.R_Forearm = Turned(fore, upper, new.R_UpperArm, elbow, Sub(hand.pos, fore.pos), Unit(Sub(wrist, elbow)))
    new.R_Hand = { pos = wrist, x = Dir(G.HAND_AXES[1]), y = Dir(G.HAND_AXES[2]), z = Dir(G.HAND_AXES[3]) }
    -- the fingers ride on the hand
    for name, bone in pairs(bones) do
        if name:sub(1, 8) == "R_Finger" then
            local rel = ToLocal(bones.R_Hand, bone.pos)
            new[name] = { pos = ToWorld(new.R_Hand, rel), x = Carry(bones.R_Hand, new.R_Hand, bone.x),
                          y = Carry(bones.R_Hand, new.R_Hand, bone.y), z = Carry(bones.R_Hand, new.R_Hand, bone.z) }
        end
    end

    -- 5. the support hand takes the handguard
    for name, bone in pairs(G.Solve(new, gun, G.HOLD, spec.fore)) do new[name] = bone end
    return new, gun
end

-- ---------------------------------------------------------------- reloading

G.RELOAD_TIME = 1.35            -- a trained officer's quick magazine change
local PACE = 2.4 / G.RELOAD_TIME     -- the moves below are laid out over 2.4 s; they are played this much faster

local function Ease(t) t = max(0, min(1, t)) return t * t * (3 - 2 * t) end

-- where the hand takes the magazine: { time, left, up, forward } from seated in the gun
local PATH = {
    { 0.00,  0.0, 0.0,   0.0 },
    { 0.42,  0.0, 0.0,   0.0 },      -- got hold of it
    { 0.66, -0.7, 0.3,  -4.5 },      -- drawn straight out of the well
    { 0.98, -3.0, 6.0, -17.0 },      -- away to the pouch, out of sight
    { 1.14, -3.0, 6.0, -17.0 },      -- (the fresh one comes out here)
    { 1.46, -0.7, 0.8,  -4.5 },      -- brought up under the well
    { 1.58, -0.2, 0.1,  -2.2 },      -- lined up
    { 1.70,  0.0, 0.0,   0.0 },      -- pushed in
}

local function Along(t)
    for i = 2, #PATH do
        local a, b = PATH[i - 1], PATH[i]
        if t <= b[1] then
            local e = Ease((t - a[1]) / (b[1] - a[1]))
            return V(a[2] + (b[2] - a[2]) * e, a[3] + (b[3] - a[3]) * e, a[4] + (b[4] - a[4]) * e)
        end
    end
    return V(0, 0, 0)
end

--- At `t` seconds into a reload:
---   u     how far the hand has left the handguard for the magazine (0..1)
---   mag   how far the magazine (and the hand holding it) has moved from its seat
---   lift  how the whole view model comes up so you can watch: { left, up, forward, turn, cant } — the last
---         two in degrees (muzzle to the left, top to the right) so the magazine well faces you
---   slap  how far the hand has turned from holding the magazine to hitting its floor (0..1)
---   drop  how far the slapping palm is below the magazine
--- The muzzle never tips up, and everything is level again when it ends.
function G.Reload(t)
    if not t or t < 0 or t >= G.RELOAD_TIME then return 0, V(0, 0, 0), { 0, 0, 0, 0, 0 }, 0, 0 end
    t = t * PACE
    local e = Ease(t / 0.3) * (1 - Ease((t - 2.0) / 0.4))
    local jolt = (t > 1.92 and t < 2.02) and sin((t - 1.92) / 0.1 * pi) * 0.25 or 0
    local lift = { 2.5 * e, 1.8 * e + jolt, 5 * e, 9 * e, 7 * e }       -- the gun comes up only a little, like a real mag change
    local u = Ease(t / 0.28) * (1 - Ease((t - 2.04) / 0.34))
    local slap = Ease((t - 1.70) / 0.14)
    local drop = 0
    if t >= 1.70 and t < 1.92 then drop = 2.6 * sin(min(1, (t - 1.70) / 0.22) * pi) end      -- back, then up hard
    return u, Along(t), lift, slap, drop
end

--- The left arm at this moment of a reload (or just holding, when t is nil)
function G.Pose(bones, gun, t, view)
    local u, mag, _, slap, drop = G.Reload(t)
    if u <= 0 then return G.Solve(bones, gun, G.HOLD, nil, view) end
    if view and view.low then
        view = { shoulder = Add(view.shoulder, Mul(view.low, u)), elbow = view.elbow, shoulderR = view.shoulderR, elbowR = view.elbowR }
    end
    local busy
    if slap >= 1 then
        busy = G.Solve(bones, gun, G.SLAP, V(0, 0, -drop), view)
    else
        busy = G.Solve(bones, gun, G.MAG, mag, view)
        if slap > 0 then busy = G.Blend(busy, G.Solve(bones, gun, G.SLAP, V(0, 0, -drop), view), slap) end
    end
    if u >= 1 then return busy end
    return G.Blend(G.Solve(bones, gun, G.HOLD, nil, view), busy, u)
end

-- ---------------------------------------------------------------- in game

if not CLIENT then return end

local ARM = {}
for _, side in ipairs({ "L_", "R_" }) do
    for _, part in ipairs({ "UpperArm", "Forearm", "Hand" }) do ARM[#ARM + 1] = side .. part end
    for _, f in ipairs(FINGERS) do ARM[#ARM + 1] = side .. f ARM[#ARM + 1] = side .. f .. "1" ARM[#ARM + 1] = side .. f .. "2" end
end

local function Arr(v) return { v.x, v.y, v.z } end
local function Vec(a) return Vector(a[1], a[2], a[3]) end

local function ReadBone(matrix)
    local ang = matrix:GetAngles()
    return { pos = Arr(matrix:GetTranslation()), x = Arr(ang:Forward()), y = Arr(-ang:Right()), z = Arr(ang:Up()) }
end

--- the bones from `root` names down (and any helper bones hanging off them), parents first
local function ArmIds(ent, body)
    local model = ent:GetModel()
    local cache = body and "TBMG_BodyIds" or "TBMG_ArmIds"
    if ent[cache] and ent[cache].model == model then return ent[cache] end
    local ids, driven, inside = { model = model }, {}, {}
    for _, name in ipairs(ARM) do
        local id = ent:LookupBone("ValveBiped.Bip01_" .. name)
        if id then driven[id] = name end
    end
    for _, name in ipairs({ "Spine2", "Head1" }) do
        local id = ent:LookupBone("ValveBiped.Bip01_" .. name)
        if id then driven[id] = name end
    end
    for id = 0, ent:GetBoneCount() - 1 do
        local parent = ent:GetBoneParent(id)
        local root = body and driven[id] == "Spine2" or (not body and (driven[id] == "L_UpperArm" or driven[id] == "R_UpperArm"))
        if root or inside[parent] then
            inside[id] = true
            ids[#ids + 1] = { id = id, parent = parent, name = driven[id] }
        end
    end
    ent[cache] = ids
    return ids
end

local function ReadAll(ent, ids)
    local bones, old = {}, {}
    for _, e in ipairs(ids) do
        local m = ent:GetBoneMatrix(e.id)
        if not m then return end
        old[e.id] = ReadBone(m)
        if e.name then bones[e.name] = old[e.id] end
    end
    return bones, old
end

--- put the posed bones on the model; anything not posed rides along with its parent
local function Write(ent, ids, old, posed)
    local new = {}
    for _, e in ipairs(ids) do
        local b = e.name and posed[e.name]
        if not b then
            local p, was = new[e.parent], old[e.id]
            if p then
                local pw = old[e.parent]
                b = { pos = ToWorld(p, ToLocal(pw, was.pos)), x = Carry(pw, p, was.x), y = Carry(pw, p, was.y), z = Carry(pw, p, was.z) }
            else
                b = was
            end
        end
        new[e.id] = b
        local m = ent:GetBoneMatrix(e.id)
        m:SetAngles(Vec(b.x):AngleEx(Vec(b.z)))
        m:SetTranslation(Vec(b.pos))
        ent:SetBoneMatrix(e.id, m)
    end
end

-- the riot shields pose the same left arm (cl_tbmg_riot.lua)
G.ArmIds, G.ReadAll, G.WriteBones, G.Turned = ArmIds, ReadAll, Write, Turned

--- Move the left arm of `ent` onto the rifle whose grip space is `gunMatrix`
local function Apply(ent, gunMatrix, scale, t, onlyNear, view)
    local ids = ArmIds(ent)
    local bones, old = ReadAll(ent, ids)
    if not bones then return end
    if not (bones.L_UpperArm and bones.L_Forearm and bones.L_Hand and bones.L_Finger1 and bones.L_Finger2 and bones.L_Finger4) then return end

    local ang = gunMatrix:GetAngles()
    local gun = { pos = Arr(gunMatrix:GetTranslation()), x = Arr(ang:Forward()), y = Arr(-ang:Right()), z = Arr(ang:Up()), scale = scale }
    -- officers only take this grip while their animation already has the hand near the handguard
    if onlyNear then
        local w = G.HOLD.wrist
        local at = Add(gun.pos, Mul(Add(Mul(gun.x, w[1]), Add(Mul(gun.y, w[2]), Mul(gun.z, w[3]))), scale))
        if Len(Sub(at, bones.L_Hand.pos)) > onlyNear then return end
    end

    local posed = G.Pose(bones, gun, t, view)
    -- your own trigger hand on the pistol grip (seen from outside, the animation already has it there)
    if view and bones.R_UpperArm and bones.R_Forearm and bones.R_Hand and bones.R_Finger1 and bones.R_Finger2 and bones.R_Finger4 then
        for name, b in pairs(G.Solve(bones, gun, G.RIGHT, nil, view)) do posed[name] = b end
    end
    Write(ent, ids, old, posed)
end

local function Rifle(owner)
    local wep = IsValid(owner) and owner.GetActiveWeapon and owner:GetActiveWeapon()
    if IsValid(wep) and wep:GetClass() == "weapon_mcpd_rifle" then return wep end
end

--- An officer with the rifle or beanbag gun up: ease into the shouldered pose and follow the target.
--- Returns true when it posed them.
local function Shoulder(ent, wep, spec)
    local S = TBMG_SYNC
    local aiming = S and S.HasFlag(ent, S.F_AIMING) or false
    local now = CurTime()
    local dt = min(0.1, now - (ent.TBMG_AimClock or now))
    ent.TBMG_AimClock = now
    ent.TBMG_AimUp = math.Approach(ent.TBMG_AimUp or 0, aiming and 1 or 0, dt * 4)
    local up = ent.TBMG_AimUp
    if aiming then
        local at = (S and S.GetAimAt(ent)) or (ent:GetPos() + ent:GetForward() * 200 + Vector(0, 0, 56))
        ent.TBMG_AimPoint = ent.TBMG_AimPoint and LerpVector(min(1, dt * 9), ent.TBMG_AimPoint, at) or at
    end
    if up <= 0 or not ent.TBMG_AimPoint then ent.TBMG_AimPoint = nil return false end

    local ids = ArmIds(ent, true)
    local bones, old = ReadAll(ent, ids)
    if not (bones and bones.Spine2 and bones.Head1 and bones.R_Hand and bones.L_Finger4) then return false end
    local posed = G.Aim(bones, Arr(ent.TBMG_AimPoint), spec, TBMG_SWATGUN.WM_SCALE)
    if up < 1 then posed = G.Blend(bones, posed, up * up * (3 - 2 * up)) end
    Write(ent, ids, old, posed)
    return true
end

--- seconds into the rifle's reload, or nil
function G.ReloadAge(wep)
    local start = wep.GetReloadStart and wep:GetReloadStart() or 0
    if start <= 0 then return nil end
    local t = CurTime() - start
    if t >= 0 and t < G.RELOAD_TIME then return t end
end

--- SWAT officers and players seen from outside
function G.Watch(ent)
    if ent.TBMG_Gripping then return end
    ent.TBMG_Gripping = ent:AddCallback("BuildBonePositions", function(e)
        if e:IsDormant() then return end
        local far = e:GetPos():DistToSqr(EyePos())
        if far > 2800 * 2800 then return end
        local wep = e.GetActiveWeapon and e:GetActiveWeapon()
        if not IsValid(wep) then return end
        local spec = G.AIM[wep:GetClass()]
        if not spec then return end
        if e:IsNPC() and Shoulder(e, wep, spec) then return end
        if far > 1500 * 1500 or not Rifle(e) then return end      -- fingers can't be seen from further off
        local bone = e:LookupBone("ValveBiped.Bip01_R_Hand")
        local hand = bone and e:GetBoneMatrix(bone)
        if hand then Apply(e, TBMG_SWATGUN.Kick(wep, hand * TBMG_SWATGUN.HandMatrix()), TBMG_SWATGUN.WM_SCALE, nil, 13) end
    end)
end

--- your own hands in first person
function G.WatchHands(hands)
    if hands.TBMG_Gripping then return end
    hands.TBMG_Gripping = hands:AddCallback("BuildBonePositions", function(e)
        local ply = LocalPlayer()
        local wep = Rifle(ply)
        if not wep then return end
        local vm = ply:GetViewModel()
        local gun = TBMG_SWATGUN.ViewGun(wep, vm)
        if gun then Apply(e, TBMG_SWATGUN.Kick(wep, gun), 1, G.ReloadAge(wep), nil, G.FIRST_PERSON) end
    end)
end
