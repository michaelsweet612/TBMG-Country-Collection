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

-- the hand on the handguard: palm against its left side, thumb over the rail
G.HOLD = {
    wrist = V(-0.7, 2.75, 2.9), fwd = V(0.62, -0.12, -0.78), across = V(-0.78, 0.0, -0.62), elbow = V(-0.3, 1.0, -0.55),
    centre = V(0, 0, 0.55), axis = V(1, 0, 0), side = V(0, 1, 0),
    fingers = { 1.95, 1.95 }, thumb = { 2.0, 2.5 }, lead = 0.4,
}
-- the hand round the magazine, fingers across its front
G.MAG = {
    wrist = V(-8.6, 2.6, -7.6), fwd = V(0.86, -0.28, 0.42), across = V(0.3, -0.1, -0.95), elbow = V(-0.2, 1.0, -0.8),
    centre = V(-5.5, 0, 0), axis = V(0, 0, 1), side = V(0, 1, 0),
    fingers = { 1.25, 2.35 }, thumb = { 1.25, 2.35 }, lead = 0.15,
}

-- in first person the arm has to come up from the bottom of the screen, not from beside the camera
G.FIRST_PERSON = { shoulder = V(6.5, 1.5, -6), elbow = V(-0.3, 0.35, -1.0) }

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

--- New places for the left arm.
--- bones: name -> bone for "L_UpperArm", "L_Forearm", "L_Hand" and the fifteen finger bones
--- gun: { pos, x, y, z, scale }. grip: G.HOLD or G.MAG, offset moves it (the magazine coming out).
--- view: G.FIRST_PERSON for your own hands
function G.Solve(bones, gun, grip, offset, view)
    offset = offset or V(0, 0, 0)
    local k = gun.scale or 1
    local function Dir(v) return Add(Mul(gun.x, v[1]), Add(Mul(gun.y, v[2]), Mul(gun.z, v[3]))) end
    local function Point(p) return Add(gun.pos, Mul(Dir(p), k)) end
    local function InGun(p) local d = Sub(p, gun.pos) return { Dot(d, gun.x) / k, Dot(d, gun.y) / k, Dot(d, gun.z) / k } end

    local upper, fore, hand = bones.L_UpperArm, bones.L_Forearm, bones.L_Hand
    local out = {}

    -- the arm: put the elbow out to the side and reach for the wrist
    local a, b = Len(Sub(fore.pos, upper.pos)), Len(Sub(hand.pos, fore.pos))
    if view then upper = { pos = Add(upper.pos, Mul(Dir(view.shoulder), k)), x = upper.x, y = upper.y, z = upper.z } end
    local elbowTo = view and view.elbow or grip.elbow
    local shoulderShift = Sub(upper.pos, bones.L_UpperArm.pos)
    fore = { pos = Add(fore.pos, shoulderShift), x = fore.x, y = fore.y, z = fore.z }
    local was = bones.L_Hand
    hand = { pos = Add(was.pos, shoulderShift), x = was.x, y = was.y, z = was.z }
    local want = Point(Add(grip.wrist, offset))
    local reach = Sub(want, upper.pos)
    local d = max(math.abs(a - b) + 0.2, min(a + b - 0.05, Len(reach)))
    local dir = Unit(reach)
    local wrist = Add(upper.pos, Mul(dir, d))
    local pole = Dir(elbowTo)
    pole = Unit(Sub(pole, Mul(dir, Dot(pole, dir))))
    local ca = max(-1, min(1, (a * a + d * d - b * b) / (2 * a * d)))
    local elbow = Add(upper.pos, Add(Mul(dir, a * ca), Mul(pole, a * sqrt(1 - ca * ca))))
    out.L_UpperArm = Turned(upper, upper, upper, upper.pos, Sub(fore.pos, upper.pos), Unit(Sub(elbow, upper.pos)))
    out.L_Forearm = Turned(fore, upper, out.L_UpperArm, elbow, Sub(hand.pos, fore.pos), Unit(Sub(wrist, elbow)))

    -- the hand: line up wrist-to-knuckles and index-to-little-finger with what the grip asks
    local fl = Unit(ToLocal(bones.L_Hand, bones.L_Finger2.pos))
    local al = Sub(ToLocal(bones.L_Hand, bones.L_Finger4.pos), ToLocal(bones.L_Hand, bones.L_Finger1.pos))
    al = Unit(Sub(al, Mul(fl, Dot(al, fl))))
    local nl = Mul(Cross(fl, al), -1)                          -- out of a left palm
    local f = Unit(Dir(grip.fwd))
    local c = Dir(grip.across)
    c = Unit(Sub(c, Mul(f, Dot(c, f))))
    local n = Mul(Cross(f, c), -1)
    local function Axis(i) return Add(Mul(f, fl[i]), Add(Mul(c, al[i]), Mul(n, nl[i]))) end
    out.L_Hand = { pos = wrist, x = Axis(1), y = Axis(2), z = Axis(3) }

    -- half of the hand's twist goes into the forearm, so the wrist doesn't pinch
    local axis = Unit(Sub(wrist, elbow))
    local bone = out.L_Forearm
    local was, now = Carry(fore, bone, hand.y), out.L_Hand.y
    local p, q = Unit(Sub(was, Mul(axis, Dot(was, axis)))), Unit(Sub(now, Mul(axis, Dot(now, axis))))
    local twist = atan2(Dot(Cross(p, q), axis), Dot(p, q)) * 0.5
    local ct, st = cos(twist), sin(twist)
    local function Spin(v) return Add(Mul(v, ct), Add(Mul(Cross(axis, v), st), Mul(axis, Dot(axis, v) * (1 - ct)))) end
    bone.x, bone.y, bone.z = Spin(bone.x), Spin(bone.y), Spin(bone.z)

    -- the fingers: joint by joint round the grip
    local axis, side = Unit(grip.axis), Unit(grip.side)
    local upv = Cross(axis, side)
    local centre = Add(grip.centre, offset)
    for fi, name in ipairs(FINGERS) do
        local names = { name, name .. "1", name .. "2" }
        local b1, b2, b3 = bones["L_" .. names[1]], bones["L_" .. names[2]], bones["L_" .. names[3]]
        if b1 and b2 and b3 then
            local thumb = fi == 1
            local size, way = thumb and grip.thumb or grip.fingers, thumb and 1 or -1
            local lengths = { Len(Sub(b2.pos, b1.pos)), Len(Sub(b3.pos, b2.pos)) }
            lengths[3] = lengths[2] * 0.85
            local at = ToWorld(out.L_Hand, ToLocal(bones.L_Hand, b1.pos))
            local was, parentWas, parentNow = { b1, b2, b3 }, bones.L_Hand, out.L_Hand
            local dirs = { Sub(b2.pos, b1.pos), Sub(b3.pos, b2.pos), Sub(b3.pos, b2.pos) }
            for j = 1, 3 do
                local rel = Sub(InGun(at), centre)
                local along, pu, pv = Dot(rel, axis), Dot(rel, side), Dot(rel, upv)
                local len = lengths[j] / k
                local lead = thumb and grip.lead * len or 0
                local nu, nv = Round(pu, pv, sqrt(max(0.01, len * len - lead * lead)), size[1], size[2], way)
                local nextPoint = Point(Add(centre, Add(Mul(axis, along + lead), Add(Mul(side, nu), Mul(upv, nv)))))
                local newDir = Unit(Sub(nextPoint, at))
                local bone = Turned(was[j], parentWas, parentNow, at, dirs[j], newDir)
                out["L_" .. names[j]] = bone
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

-- ---------------------------------------------------------------- reloading

G.RELOAD_TIME = 2.1

local function Ease(t) t = max(0, min(1, t)) return t * t * (3 - 2 * t) end

--- At `t` seconds into a reload: how far the hand is from the handguard to the
--- magazine (0..1), where the magazine is (nil = out of the gun and out of sight),
--- and how far the whole view model comes up and in so you can watch, as
--- { left, up, forward }. It only slides: the gun never tips.
function G.Reload(t)
    if not t or t < 0 or t >= G.RELOAD_TIME then return 0, V(0, 0, 0), { 0, 0, 0 } end
    local e0 = Ease(t / 0.3) * (1 - Ease((t - 1.65) / 0.42))
    local lift = { 2.6 * e0, 5.4 * e0, 7 * e0 }
    if t < 0.32 then return Ease(t / 0.32), V(0, 0, 0), lift end
    if t < 0.78 then local e = Ease((t - 0.32) / 0.46) return 1, V(-1.6 * e, 2.4 * e, -9 * e), lift end
    if t < 0.98 then return 1, nil, lift end
    if t < 1.45 then local e = 1 - Ease((t - 0.98) / 0.47) return 1, V(-1.6 * e, 2.4 * e, -9 * e), lift end
    if t < 1.62 then return 1, V(0, 0, 0.3 * sin((t - 1.45) / 0.17 * pi)), lift end
    return 1 - Ease((t - 1.62) / 0.42), V(0, 0, 0), lift
end

--- The left arm at this moment of a reload (or just holding, when t is nil)
function G.Pose(bones, gun, t, view)
    local u, mag = G.Reload(t)
    if u <= 0 then return G.Solve(bones, gun, G.HOLD, nil, view) end
    local onMag = G.Solve(bones, gun, G.MAG, mag or V(-1.6, 2.4, -9), view)
    if u >= 1 then return onMag end
    return G.Blend(G.Solve(bones, gun, G.HOLD, nil, view), onMag, u)
end

-- ---------------------------------------------------------------- in game

if not CLIENT then return end

local ARM = { "L_UpperArm", "L_Forearm", "L_Hand" }
for _, f in ipairs(FINGERS) do ARM[#ARM + 1] = "L_" .. f ARM[#ARM + 1] = "L_" .. f .. "1" ARM[#ARM + 1] = "L_" .. f .. "2" end

local function Arr(v) return { v.x, v.y, v.z } end
local function Vec(a) return Vector(a[1], a[2], a[3]) end

local function ReadBone(matrix)
    local ang = matrix:GetAngles()
    return { pos = Arr(matrix:GetTranslation()), x = Arr(ang:Forward()), y = Arr(-ang:Right()), z = Arr(ang:Up()) }
end

--- the arm's bones (and any helper bones hanging off them), parents first
local function ArmIds(ent)
    local model = ent:GetModel()
    if ent.TBMG_ArmModel == model then return ent.TBMG_ArmIds end
    local ids, driven, inArm = {}, {}, {}
    for _, name in ipairs(ARM) do
        local id = ent:LookupBone("ValveBiped.Bip01_" .. name)
        if id then driven[id] = name end
    end
    for id = 0, ent:GetBoneCount() - 1 do
        local parent = ent:GetBoneParent(id)
        if driven[id] == "L_UpperArm" or inArm[parent] then
            inArm[id] = true
            ids[#ids + 1] = { id = id, parent = parent, name = driven[id] }
        end
    end
    ent.TBMG_ArmModel, ent.TBMG_ArmIds = model, ids
    return ids
end

--- Move the left arm of `ent` onto the rifle whose grip space is `gunMatrix`
local function Apply(ent, gunMatrix, scale, t, onlyNear, view)
    local ids = ArmIds(ent)
    local bones, old = {}, {}
    for _, e in ipairs(ids) do
        local m = ent:GetBoneMatrix(e.id)
        if not m then return end
        old[e.id] = ReadBone(m)
        if e.name then bones[e.name] = old[e.id] end
    end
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

local function Rifle(owner)
    local wep = IsValid(owner) and owner.GetActiveWeapon and owner:GetActiveWeapon()
    if IsValid(wep) and wep:GetClass() == "weapon_mcpd_rifle" then return wep end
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
        if e:GetPos():DistToSqr(EyePos()) > 1500 * 1500 then return end     -- fingers can't be seen from there
        local wep = Rifle(e)
        if not wep then return end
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
        local bone = IsValid(vm) and vm:LookupBone("ValveBiped.Gun")
        local mat = bone and vm:GetBoneMatrix(bone)
        if mat then Apply(e, TBMG_SWATGUN.Kick(wep, mat * TBMG_SWATGUN.ViewMatrix()), 1, G.ReloadAge(wep), nil, G.FIRST_PERSON) end
    end)
end
