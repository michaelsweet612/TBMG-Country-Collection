include("shared.lua")

-- ============================================================================
-- LUIGI'S MANSION 2-STYLE VENUS FLYTRAP CLIENT RENDERER
--   • Uses the real compiled, normal-mapped, 19-bone-rigged Source model:
--       models/tbmg/venus/venus_flytrap.mdl
--   • Live procedural bone animation via BuildBonePositions:
--       - Authentic angular zig-zag thorny vine stalk (stem1..stem3 -> neck)
--       - Accordion spring coil-back -> far-reaching straight-out 265u lunge!
--       - Eating posture: gently lays its head down lower, keeps jaws mostly
--         closed, and chews very lightly to keep trapped prey tightly contained!
--       - Dynamic real-time bone-driven hand-punch & leg-kick outward bulges
--         across the upper pod (pod_top, pod_L, pod_R) and lower jaw
--         (jaw_bot, jaw_L, jaw_R), plus fluttering 5-petal curled calyx leaves!
--   • Locked 3rd-person camera (compatible with Juniper & other TBMG_VenusTrapped
--     users via trap.ShowsHeld & trap.CamDist; NEVER shows local player's own
--     avatar inside the Venus Flytrap!).
-- ============================================================================

local MODEL = "models/tbmg/venus/venus_flytrap.mdl"
util.PrecacheModel(MODEL)

local SlimeMat = Material("effects/slime1")

local VSTATE_IDLE     = 0
local VSTATE_COIL     = 1
local VSTATE_LUNGE    = 2
local VSTATE_CHOMPING = 3
local VSTATE_SPITOUT  = 4
local VSTATE_DIZZY    = 5
local VSTATE_DEAD     = 6

local sin, cos, max, min, abs, sqrt, pi, rad, deg, atan2 =
    math.sin, math.cos, math.max, math.min, math.abs, math.sqrt, math.pi, math.rad, math.deg, math.atan2
local Clamp = math.Clamp

local TMP_VEC   = Vector()
local TMP_COLOR = Color(225, 248, 255, 235)

-- ------------------------------------------------------------------ Bone Matrix Solver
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
    return m[1] * x + m[2] * y + m[3] * z + m[4],
           m[5] * x + m[6] * y + m[7] * z + m[8],
           m[9] * x + m[10] * y + m[11] * z + m[12]
end

local function Turn(p, y, r)
    local cp, sp, cy, sy, cr, sr = cos(rad(p)), sin(rad(p)), cos(rad(y)), sin(rad(y)), cos(rad(r)), sin(rad(r))
    return {
        cy * cp, cy * sp * sr - sy * cr, cy * sp * cr + sy * sr, 0,
        sy * cp, sy * sp * sr + cy * cr, sy * sp * cr - cy * sr, 0,
        -sp,     cp * sr,                cp * cr,                0,
    }
end

local function About(m, jx, jy, jz, mx, my, mz, sx, sy, sz)
    local o = {
        m[1] * sx, m[2] * sy, m[3] * sz, 0,
        m[5] * sx, m[6] * sy, m[7] * sz, 0,
        m[9] * sx, m[10] * sy, m[11] * sz, 0,
    }
    local x, y, z = Apply(o, jx, jy, jz)
    o[4], o[8], o[12] = jx + mx - x, jy + my - y, jz + mz - z
    return o
end

local JointCache
local function GetJoints()
    if JointCache and JointCache.of == TBMG_VENUS_BONES then return JointCache end
    if not TBMG_VENUS_BONES then return nil end
    JointCache = { of = TBMG_VENUS_BONES, order = TBMG_VENUS_BONES, at = {}, parent = {} }
    for _, b in ipairs(TBMG_VENUS_BONES) do
        JointCache.at[b[1]] = { b[3], b[4], b[5] }
        JointCache.parent[b[1]] = (b[2] ~= "") and b[2] or nil
    end
    return JointCache
end

local function SolveVenusBones(turns)
    local J = GetJoints()
    if not J then return nil end
    local world = {}
    local function Bone(name)
        if world[name] then return world[name] end
        local parent = J.parent[name]
        local above = parent and Bone(parent) or Identity()
        local t = turns[name]
        local m = above
        if t then
            local j, mv, sc = J.at[name], t.move, t.scale
            local loc = About(
                Turn(t[1] or 0, t[2] or 0, t[3] or 0),
                j[1], j[2], j[3],
                mv and mv[1] or 0, mv and mv[2] or 0, mv and mv[3] or 0,
                sc and sc[1] or 1, sc and sc[2] or 1, sc and sc[3] or 1
            )
            m = Mul(above, loc)
        end
        world[name] = m
        return m
    end
    for _, b in ipairs(J.order) do
        Bone(b[1])
    end
    return world
end

local function ApplyVenusBonePositions(body, count)
    local world = body.VenusWorld
    if not world or not body.VenusJoints then return end
    local base = body:GetWorldTransformMatrix()
    for id, joint in pairs(body.VenusJoints) do
        local d = world[joint[1]]
        if d and id < count and body:GetBoneMatrix(id) then
            local x, y, z = joint[3], joint[4], joint[5]
            body:SetBoneMatrix(id, base * Matrix({
                { d[1], d[2],  d[3],  d[1] * x + d[2] * y + d[3] * z + d[4] },
                { d[5], d[6],  d[7],  d[5] * x + d[6] * y + d[7] * z + d[8] },
                { d[9], d[10], d[11], d[9] * x + d[10] * y + d[11] * z + d[12] },
                { 0, 0, 0, 1 },
            }))
        end
    end
end

-- ------------------------------------------------------------------ Entity Lifecycle
function ENT:Initialize()
    self:SetRenderBounds(Vector(-320, -320, -32), Vector(320, 320, 260))
    self.VenusModel   = nil
    self.ActiveBumps  = {}
    self.SeenBumpSeq  = 0
    self.LastHeadPos  = self:GetPos() + Vector(0, 0, 92)
    self.LastAimYaw   = 0
    self.SalivaSpray  = {}
    self.WasSpitting  = false
end

function ENT:OnRemove()
    if IsValid(self.VenusModel) then
        self.VenusModel:Remove()
        self.VenusModel = nil
    end
end

function ENT:EnsureModels()
    -- Keep method for live-icon studio compatibility
    self:EnsureVenusModel()
end

function ENT:EnsureVenusModel()
    if IsValid(self.VenusModel) then return self.VenusModel end
    if not TBMG_VENUS_BONES then return nil end
    local mdl = ClientsideModel(MODEL, RENDERGROUP_OPAQUE)
    if not IsValid(mdl) then return nil end
    mdl:SetNoDraw(true)
    mdl.VenusJoints = {}
    for _, joint in ipairs(TBMG_VENUS_BONES) do
        local id = mdl:LookupBone(joint[1])
        if id then mdl.VenusJoints[id] = joint end
    end
    mdl:AddCallback("BuildBonePositions", ApplyVenusBonePositions)
    self.VenusModel = mdl
    return mdl
end

-- ------------------------------------------------------------------ Pose Solver (LM2 Zig-Zag Neck, Huge Lunge, Laid-Down Light Chew!)
function ENT:BuildPose(now, st, elapsed, jawOpen, basePos, yaw)
    local turns = {}
    local idxSeed = (self.EntIndex and self:EntIndex() or 1) * 1.43
    local sway    = sin(now * 1.85 + idxSeed)
    local bob     = cos(now * 2.35 + idxSeed)

    -- Collect punch & kick bulge envelopes per anatomical zone!
    local bTop, bLeft, bRight, bLow = 0, 0, 0, 0
    local bumps = self.ActiveBumps
    if bumps then
        for i = #bumps, 1, -1 do
            local b = bumps[i]
            local age = now - b.born
            if age >= b.life then
                table.remove(bumps, i)
            elseif age >= 0 then
                local t = age / b.life
                local env = (t < 0.22) and (t / 0.22) or max(0, 1.0 - (t - 0.22) / 0.78)
                env = env * env * (3 - 2 * env)
                local z = b.zone
                if z == 1 then bTop   = max(bTop,   env)
                elseif z == 2 then bLeft  = max(bLeft,  env)
                elseif z == 3 then bRight = max(bRight, env)
                elseif z == 4 then bLow   = max(bLow,   env)
                elseif z == 5 then bLeft  = max(bLeft,  env * 0.85); bTop = max(bTop, env * 0.75)
                elseif z == 6 then bRight = max(bRight, env * 0.85); bTop = max(bTop, env * 0.75)
                elseif z == 7 then bRight = max(bRight, env * 0.78); bLow = max(bLow, env * 0.85)
                elseif z == 8 then bLeft  = max(bLeft,  env * 0.78); bLow = max(bLow, env * 0.85)
                end
            end
        end
    end

    local flinch = (now < (self:GetFlinchEnd() or 0)) and 1.0 or 0.0
    local shkY = flinch * sin(now * 56.0) * 5.5
    local shkP = flinch * cos(now * 48.0) * 4.2

    -- Default IDLE pose: Iconic Luigi's Mansion 2 angular Z-zig-zag thorny stalk!
    -- Verified FK: (0,12) -> (-48,37) -> (+12,44) -> (-38,80) -> (-5,94), head at (+25, 89)!
    local s1P, s1R = -62.0 + bob * 2.5,  14.0 + sway * 4.0
    local s2P, s2R = 146.0 - bob * 4.5, -26.0 - sway * 5.5
    local s3P, s3R = -138.0 + bob * 3.5, 16.0 + sway * 4.0
    local nkP, nkR = 122.0 + bob * 1.5,  -4.0 - sway * 2.0
    local wantHeadP = 8.0 + shkP
    local hdY       = shkY
    local upJawP    = -(jawOpen * 26.0)
    local loJawP    =  (jawOpen * 29.0)
    local leafFlare = 0.0
    local headScale = 1.0
    local stemScaleZ = 1.0

    if st == VSTATE_COIL then
        -- Accordion-coils all 4 zig-zag segments tightly BACK like a spring, flares back leaves, opens jaws WIDE!
        local t = Clamp(elapsed / 0.34, 0, 1)
        t = t * t * (3 - 2 * t)
        s1P, s1R  = Lerp(t,  -62.0,  -76.0), Lerp(t,  14.0,  18.0)
        s2P, s2R  = Lerp(t,  146.0,  162.0), Lerp(t, -26.0, -32.0)
        s3P, s3R  = Lerp(t, -138.0, -156.0), Lerp(t,  16.0,  22.0)
        nkP, nkR  = Lerp(t,  122.0,  114.0), Lerp(t,  -4.0,  -8.0)
        wantHeadP = Lerp(t,    8.0,  -18.0)
        local openA = Clamp(jawOpen, 0.35, 1.0)
        upJawP    = -(openA * 28.0)
        loJawP    =  (openA * 32.0)
        leafFlare = t * 18.0

    elseif st == VSTATE_LUNGE then
        -- HUGE FAR-REACHING LUNGE: unfolds all 4 zig-zag bends straight out toward strikePos (up to 265u!)
        local t = Clamp(elapsed / 0.26, 0, 1)
        local strikeT = 1.0 - (1.0 - t) * (1.0 - t) * (1.0 - t)

        local strike = self:GetStrikePos()
        local yawRad = rad(yaw)
        local fwdX, fwdY = cos(yawRad), sin(yawRad)
        local dx, dy, dz = strike.x - basePos.x, strike.y - basePos.y, strike.z - (basePos.z + 12.0)
        local horizDist = max(25.0, dx * fwdX + dy * fwdY)
        local totalDist = sqrt(horizDist * horizDist + dz * dz)
        local aimElevFromVert = Clamp(deg(atan2(horizDist, max(dz, -20.0))), 28.0, 96.0)

        -- Straighten zig-zag folds proportionally to lunge distance (rigid vine + pod = 242u!)
        local reachFrac = Clamp((totalDist - 55.0) / 187.0, 0.25, 1.0)
        local zFold = (1.0 - reachFrac * 0.94)

        local end_s1P = aimElevFromVert - 46.0 * zFold
        local end_s2P =  92.0 * zFold
        local end_s3P = -78.0 * zFold
        local end_nkP =  32.0 * zFold
        local end_headP = Clamp(deg(atan2(-dz, horizDist)) * 0.55, -22.0, 22.0)

        local extraStretch = (totalDist > 232.0) and Clamp(totalDist / 232.0, 1.0, 1.15) or 1.0
        stemScaleZ = Lerp(strikeT, 1.0, extraStretch)

        s1P = Lerp(strikeT,  -76.0, end_s1P)
        s2P = Lerp(strikeT,  162.0, end_s2P)
        s3P = Lerp(strikeT, -156.0, end_s3P)
        nkP = Lerp(strikeT,  114.0, end_nkP)
        s1R = Lerp(strikeT,   18.0,   4.0 * zFold)
        s2R = Lerp(strikeT,  -32.0,  -8.0 * zFold)
        s3R = Lerp(strikeT,   22.0,   6.0 * zFold)
        nkR = Lerp(strikeT,   -8.0,  -2.0 * zFold)
        wantHeadP = Lerp(strikeT, -18.0, end_headP)

        -- Wide open during launch, snaps SHUT on impact!
        local snapOpen = (t < 0.72) and Lerp(t / 0.72, 1.0, 0.78) or Lerp((t - 0.72) / 0.28, 0.78, 0.0)
        upJawP = -(snapOpen * 28.0)
        loJawP =  (snapOpen * 32.0)
        leafFlare = Lerp(strikeT, 18.0, -14.0)

    elseif st == VSTATE_CHOMPING then
        -- LAYS ITS HEAD DOWN A LITTLE BIT (~31u lower at z~58), CLOSES JAWS, AND CHEWS VERY LIGHTLY!
        local settleT = Clamp(elapsed / 0.45, 0, 1)
        settleT = settleT * (2.0 - settleT)

        local lightChew = 0.5 - 0.5 * cos(now * 4.4 + idxSeed)
        local gentleBob = sin(now * 4.4 + idxSeed) * 1.6
        local softSway  = sin(now * 2.0 + idxSeed) * 2.8

        -- Verified FK: lowers head gently forward & down to (+43, 58.5) with +24 deg downward resting tilt!
        s1P = Lerp(settleT,  -56.0,  -66.0) + gentleBob * 0.40
        s2P = Lerp(settleT,  132.0,  158.0) - gentleBob * 0.55
        s3P = Lerp(settleT, -108.0, -118.0) + gentleBob * 0.35
        nkP = Lerp(settleT,  112.0,  144.0)
        s1R = -12.0 + softSway * 0.4
        s2R =  22.0 - softSway * 0.6
        s3R = -14.0 + softSway * 0.4
        nkR =   4.0
        wantHeadP = Lerp(settleT, 12.0, 24.0) + (bTop - bLow) * 5.5 + shkP * 0.85
        hdY       = (bLeft - bRight) * 5.0 + shkY * 0.9

        -- Clenches jaws TIGHTER when victim punches/kicks, otherwise ONLY very light tiny chew nibbles!
        local clench = (flinch > 0.1 or bTop > 0.15 or bLow > 0.15 or bLeft > 0.15 or bRight > 0.15) and 0.0 or 1.0
        local chewDeg = (0.4 + lightChew * 4.0) * clench
        upJawP    = -chewDeg
        loJawP    =  chewDeg * 1.1
        leafFlare = -8.0 - lightChew * 2.5
        headScale = 1.08 + lightChew * 0.022

        -- Dramatic bone-driven outward hand-punch & leg-kick bulges on the closed green pod!
        turns.pod_top = {
            0, 0, 0,
            move  = { bTop * 3.0, 0, bTop * 15.0 },
            scale = { 1 + bTop * 0.24, 1 + bTop * 0.22, 1 + bTop * 0.40 },
        }
        turns.pod_L = {
            0, 0, 0,
            move  = { bLeft * 3.5,  bLeft * 16.5, bLeft * 4.0 },
            scale = { 1 + bLeft * 0.24, 1 + bLeft * 0.42, 1 + bLeft * 0.26 },
        }
        turns.pod_R = {
            0, 0, 0,
            move  = { bRight * 3.5, -bRight * 16.5, bRight * 4.0 },
            scale = { 1 + bRight * 0.24, 1 + bRight * 0.42, 1 + bRight * 0.26 },
        }
        turns.jaw_bot = {
            0, 0, 0,
            move  = { bLow * 3.0, 0, -bLow * 14.5 },
            scale = { 1 + bLow * 0.24, 1 + bLow * 0.22, 1 + bLow * 0.38 },
        }
        turns.jaw_L = {
            0, 0, 0,
            move  = { bLeft * 2.5,  bLeft * 13.5, -bLeft * 3.5 },
            scale = { 1 + bLeft * 0.20, 1 + bLeft * 0.34, 1 + bLeft * 0.22 },
        }
        turns.jaw_R = {
            0, 0, 0,
            move  = { bRight * 2.5, -bRight * 13.5, -bRight * 3.5 },
            scale = { 1 + bRight * 0.20, 1 + bRight * 0.34, 1 + bRight * 0.22 },
        }

    elseif st == VSTATE_SPITOUT then
        local spT = Clamp(elapsed / 0.55, 0, 1)
        s1P, s1R  = Lerp(spT,  -46.0,  -62.0), Lerp(spT,   8.0,  14.0)
        s2P, s2R  = Lerp(spT,  112.0,  146.0), Lerp(spT, -16.0, -26.0)
        s3P, s3R  = Lerp(spT, -104.0, -138.0), Lerp(spT,  10.0,  16.0)
        nkP, nkR  = Lerp(spT,   98.0,  122.0), Lerp(spT,  -2.0,  -4.0)
        wantHeadP = Lerp(spT,   -8.0,    8.0)
        local openA = Lerp(spT, 1.0, 0.0)
        upJawP    = -(openA * 28.0)
        loJawP    =  (openA * 32.0)
        leafFlare = Lerp(spT, 20.0, 0.0)

    elseif st == VSTATE_DIZZY then
        local dSway = sin(now * 6.5) * 14.0
        s1P, s1R  =  -66.0,  12.0 + dSway * 0.5
        s2P, s2R  =  150.0, -22.0 - dSway * 0.7
        s3P, s3R  = -132.0,  14.0 + dSway * 0.5
        nkP, nkR  =  124.0,  -4.0
        wantHeadP =   16.0
        hdY       = dSway
        upJawP    = -3.0
        loJawP    =  3.0
        leafFlare = -10.0

    elseif st == VSTATE_DEAD then
        -- Wilts forward and collapses limply so head rests right on top of the ground!
        local t2 = Clamp(elapsed / 0.85, 0, 1)
        t2 = t2 * t2
        s1P, s1R  = Lerp(t2,  -62.0,  40.0), Lerp(t2,  14.0,  10.0)
        s2P, s2R  = Lerp(t2,  146.0,  44.0), Lerp(t2, -26.0, -12.0)
        s3P, s3R  = Lerp(t2, -138.0,  20.0), Lerp(t2,  16.0,   8.0)
        nkP, nkR  = Lerp(t2,  122.0, -24.0), Lerp(t2,  -4.0,  -4.0)
        wantHeadP = Lerp(t2,    8.0,  14.0)
        upJawP    = -7.0 * t2
        loJawP    = 11.0 * t2
        leafFlare = -24.0 * t2
    end

    -- Exact counter-pitch so the head ALWAYS aims at wantHeadP regardless of zig-zag stem fold!
    local hdP = wantHeadP - (s1P + s2P + s3P + nkP)

    if stemScaleZ > 1.001 then
        turns.stem1 = { s1P, 0, s1R, scale = { 1, 1, stemScaleZ } }
        turns.stem2 = { s2P, 0, s2R }
        turns.stem3 = { s3P, 0, s3R }
        turns.neck  = { nkP, 0, nkR }
        -- Neutralize parent Z stretch on head so the pod stays 100% undistorted at maximum lunge!
        turns.head  = { hdP, hdY, 0, scale = { headScale, headScale, headScale / stemScaleZ } }
    else
        turns.stem1 = { s1P, 0, s1R }
        turns.stem2 = { s2P, 0, s2R }
        turns.stem3 = { s3P, 0, s3R }
        turns.neck  = { nkP, 0, nkR }
        turns.head  = { hdP, hdY, 0, scale = { headScale, headScale, headScale } }
    end

    turns.jaw_up  = { upJawP, 0, 0 }
    turns.jaw_low = { loJawP, 0, 0 }

    -- Subtle living flutter + flare on all 5 curled calyx leaves behind the head!
    local lf = sin(now * 2.6 + idxSeed) * 2.8
    turns.leaf_top = { -leafFlare + lf,        0,  0 }
    turns.leaf_UL  = { -leafFlare * 0.5,  leafFlare * 0.6 + lf, -lf * 0.5 }
    turns.leaf_UR  = { -leafFlare * 0.5, -leafFlare * 0.6 - lf,  lf * 0.5 }
    turns.leaf_LL  = {  leafFlare * 0.5,  leafFlare * 0.5 - lf,  lf * 0.4 }
    turns.leaf_LR  = {  leafFlare * 0.5, -leafFlare * 0.5 + lf, -lf * 0.4 }

    return turns
end

-- ------------------------------------------------------------------ Drawing
function ENT:Draw(flags)
    if flags and bit.band(flags, STUDIO_SHADOWDEPTHTEXTURE) ~= 0 then return end

    -- Defensive init in case called on a live-icon studio proxy without Initialize()
    if not self.ActiveBumps then self.ActiveBumps = {} end
    if not self.LastHeadPos then self.LastHeadPos = self:GetPos() + Vector(0, 0, 92) end
    if not self.SalivaSpray then self.SalivaSpray = {} end

    local now     = CurTime()
    local basePos = self:GetPos()
    local st      = self:GetTrapState() or VSTATE_IDLE
    local elapsed = now - (self:GetStateStart() or now)
    local yaw     = self:GetAimYaw() or 0
    local jawOpen = Clamp(self:GetJawOpen() or 0.0, 0, 1)

    -- Track incoming struggle punches & kicks (hand punch + opposing leg kick!)
    local seq = self:GetBumpSeq() or 0
    if seq ~= (self.SeenBumpSeq or 0) then
        self.SeenBumpSeq = seq
        local z = Clamp(self:GetLastBumpZone() or 1, 1, 6)
        local opp = ({ 4, 7, 8, 1, 7, 8 })[z] or 4
        self.ActiveBumps[#self.ActiveBumps + 1] = { zone = z,   born = now,         life = 0.48 }
        self.ActiveBumps[#self.ActiveBumps + 1] = { zone = opp, born = now + 0.045, life = 0.52 }
    end

    self.LastAimYaw = yaw

    local mdl = self:EnsureVenusModel()
    if IsValid(mdl) then
        local turns = self:BuildPose(now, st, elapsed, jawOpen, basePos, yaw)
        local world = SolveVenusBones(turns)
        mdl:SetPos(basePos)
        mdl:SetAngles(Angle(0, yaw, 0))
        mdl.VenusWorld = world
        mdl:InvalidateBoneCache()
        mdl:SetupBones()
        mdl:DrawModel()

        -- Update exact live world head center from the solved head bone for camera & saliva spray!
        local hm = world and world["head"]
        if hm then
            -- Pod center sits ~30u forward of head hinge (0, 0, 224) in bind space
            local lx, ly, lz = Apply(hm, 30.0, 0.0, 224.0)
            local yr = rad(yaw)
            local cy, sy = cos(yr), sin(yr)
            self.LastHeadPos:SetUnpacked(
                basePos.x + lx * cy - ly * sy,
                basePos.y + lx * sy + ly * cy,
                basePos.z + lz
            )
        end
    end
end

function ENT:DrawTranslucent()
    local st = self:GetTrapState()
    if st == VSTATE_DEAD then return end
    local spray = self.SalivaSpray
    if not spray or (st ~= VSTATE_SPITOUT and #spray == 0) then
        self.WasSpitting = false
        return
    end

    local hp = self.LastHeadPos
    if not hp then return end
    local now = CurTime()

    if st == VSTATE_SPITOUT then
        local yawRad = rad(self.LastAimYaw or 0)
        local fwdX, fwdY = cos(yawRad), sin(yawRad)
        local rightX, rightY = -fwdY, fwdX
        local burstCount = (not self.WasSpitting) and 32 or 3
        self.WasSpitting = true
        for _ = 1, burstCount do
            if #spray >= 48 then break end
            local fSpd = math.Rand(210, 560)
            local rSpd = math.Rand(-220, 220)
            local rOff = math.Rand(-22, 22)
            spray[#spray + 1] = {
                px   = hp.x + fwdX * 18 + rightX * rOff,
                py   = hp.y + fwdY * 18 + rightY * rOff,
                pz   = hp.z + math.Rand(-8, 8),
                vx   = fwdX * fSpd + rightX * rSpd,
                vy   = fwdY * fSpd + rightY * rSpd,
                vz   = math.Rand(30, 220),
                born = now,
                life = math.Rand(0.85, 1.55),
                size = math.Rand(6.5, 15.0),
                tint = math.random() < 0.35,
            }
        end
    else
        self.WasSpitting = false
    end

    if #spray == 0 then return end
    render.SetMaterial(SlimeMat)

    for i = #spray, 1, -1 do
        local s = spray[i]
        local age = now - s.born
        if age >= s.life then
            table.remove(spray, i)
        else
            TMP_VEC:SetUnpacked(s.px + s.vx * age, s.py + s.vy * age, s.pz + s.vz * age - 340 * age * age)
            local alpha = Clamp((1 - age / s.life) * 235, 0, 235)
            if s.tint then
                TMP_COLOR.r, TMP_COLOR.g, TMP_COLOR.b, TMP_COLOR.a = 185, 245, 145, alpha
            else
                TMP_COLOR.r, TMP_COLOR.g, TMP_COLOR.b, TMP_COLOR.a = 225, 248, 255, alpha
            end
            render.DrawSprite(TMP_VEC, s.size, s.size * 1.35, TMP_COLOR)
        end
    end
end

-- Hide first-person weapon & hands viewmodel while trapped inside the Venus Flytrap in 3rd-person!
hook.Add("PreDrawViewModel", "TBMG_VenusHideViewModel", function()
    local lp = LocalPlayer()
    if IsValid(lp) and lp:GetNWBool("TBMG_VenusTrapped", false) then
        return true
    end
end)

hook.Add("PreDrawPlayerHands", "TBMG_VenusHideHands", function()
    local lp = LocalPlayer()
    if IsValid(lp) and lp:GetNWBool("TBMG_VenusTrapped", false) then
        return true
    end
end)

-- ============================================================================
-- LUIGI'S MANSION 2 LOCKED 3RD-PERSON CAMERA (Also shared by Juniper via ShowsHeld / CamDist!)
-- ============================================================================

hook.Add("CalcView", "TBMG_VenusFlytrapLockedThirdPerson", function(ply, pos, angles, fov)
    if not IsValid(ply) or not ply:Alive() then return end
    if not ply:GetNWBool("TBMG_VenusTrapped", false) then return end
    local trap = ply:GetNWEntity("TBMG_VenusTrapEnt", NULL)
    if not IsValid(trap) then return end

    local headPos = trap.LastHeadPos or (trap:GetPos() + Vector(0, 0, 62))
    local yawRad  = rad(trap:GetAimYaw() or 0)
    local fwd     = Vector(cos(yawRad), sin(yawRad), 0)
    local right   = Vector(-sin(yawRad), cos(yawRad), 0)

    local back = trap.CamDist or 122
    local desiredCam = headPos + fwd * back + right * 44 + Vector(0, 0, 10)
    local tr = util.TraceLine({
        start  = headPos,
        endpos = desiredCam,
        filter = { trap, ply },
        mask   = MASK_SOLID_BRUSHONLY,
    })
    local camPos = tr.Hit and (tr.HitPos - (desiredCam - headPos):GetNormalized() * 14) or desiredCam

    local bumpAge = CurTime() - (trap:GetLastBumpTime() or 0)
    if bumpAge >= 0 and bumpAge < 0.16 then
        local mag = (1 - bumpAge / 0.16) * 4.2
        camPos = camPos + Vector(math.Rand(-mag, mag), math.Rand(-mag, mag), math.Rand(-mag, mag))
    end

    return {
        origin     = camPos,
        angles     = (headPos - camPos):Angle(),
        fov        = fov,
        drawviewer = trap.ShowsHeld ~= nil and trap:ShowsHeld() or false,
    }
end)
