include("shared.lua")

-- ============================================================================
-- GIANT FROG CLIENT RENDERER — Sculpted Bone-Rigged Realistic Bullfrog!
--   • Uses the real compiled, normal-mapped, wet-skinned Source model:
--       models/tbmg/frog/giant_frog.mdl
--   • Live procedural bone animation via BuildBonePositions:
--       - Breathing spine & pulsing throat vocal sac
--       - Tracking golden eyeballs & blinking upper eyelids
--       - Smoothly hinged lower jaw opening/closing
--       - Dynamic real-time bone-driven hand-punch & leg-kick bulges on the
--         cheeks/throat (Stage 1: In Mouth) and swollen belly/flanks/back
--         (Stage 2: Swallowed)!
--       - Athletic Death Jump: hops into the air with hind legs kicking out,
--         flips mid-air, and lands sprawled dead on the ground!
--   • Ultra-fast glossy bright-red stretchy sticky tongue mesh!
--   • Locked 3rd-person camera (drawviewer = false ALWAYS — never shows your
--     own avatar glitching inside!).
-- ============================================================================

local MODEL = "models/tbmg/frog/giant_frog.mdl"
util.PrecacheModel(MODEL)

local TongueMat = CreateMaterial("tbmg_giant_frog_tongue_v2", "UnlitGeneric", {
    ["$basetexture"] = "color/white",
    ["$vertexcolor"] = 1,
    ["$nocull"]      = 1,
    ["$color"]       = "[1 1 1]",
})

local SlimeMat = Material("effects/slime1")

local FSTATE_IDLE       = 0
local FSTATE_STARE      = 1
local FSTATE_TONGUE_OUT = 2
local FSTATE_TONGUE_REEL= 3
local FSTATE_IN_MOUTH   = 4
local FSTATE_SWALLOWING = 5
local FSTATE_SWALLOWED  = 6
local FSTATE_SPITOUT    = 7
local FSTATE_DEAD       = 8
local FSTATE_HOPPING    = 9

local sin, cos, max, min, abs, sqrt, pi, rad = math.sin, math.cos, math.max, math.min, math.abs, math.sqrt, math.pi, math.rad
local Clamp = math.Clamp

-- ------------------------------------------------------------------ Bone Matrix Solver (matches sh_tbmg_juniper_rig)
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
    if JointCache and JointCache.of == TBMG_FROG_BONES then return JointCache end
    if not TBMG_FROG_BONES then return nil end
    JointCache = { of = TBMG_FROG_BONES, order = TBMG_FROG_BONES, at = {}, parent = {} }
    for _, b in ipairs(TBMG_FROG_BONES) do
        JointCache.at[b[1]] = { b[3], b[4], b[5] }
        JointCache.parent[b[1]] = (b[2] ~= "") and b[2] or nil
    end
    return JointCache
end

local function SolveFrogBones(turns)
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

local function ApplyFrogBonePositions(body, count)
    local world = body.FrogWorld
    if not world or not body.FrogJoints then return end
    local base = body:GetWorldTransformMatrix()
    for id, joint in pairs(body.FrogJoints) do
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

-- ------------------------------------------------------------------ Glossy Bright-Red Stretchy Tongue Mesh
local TMP_VEC     = Vector()
local TMP_COL_VEC = Vector(1, 1, 1)
local TMP_COLOR   = Color(205, 245, 195, 230)
local DYN_PX, DYN_PY, DYN_PZ = {}, {}, {}
local DYN_CR, DYN_CG, DYN_CB = {}, {}, {}

local SUN_X, SUN_Y, SUN_Z   = 0.42, 0.28, 0.86
local VIEW_X, VIEW_Y, VIEW_Z = 0.75, 0.22, 0.62
local HALF_X, HALF_Y, HALF_Z = 0.63, 0.27, 0.73

local function ShadeTongue(nx, ny, nz, tipBright)
    local ndotl = nx * SUN_X + ny * SUN_Y + nz * SUN_Z
    local hl = ndotl * 0.44 + 0.56
    local ndotv = abs(nx * VIEW_X + ny * VIEW_Y + nz * VIEW_Z)
    local rim = ((1.0 - ndotv) ^ 2.4) * 0.24
    local ndoth = max(0, nx * HALF_X + ny * HALF_Y + nz * HALF_Z)
    local h4 = (ndoth * ndoth) * (ndoth * ndoth)
    local spec = (h4 * h4 * h4) * (0.58 + tipBright * 0.25)
    local s = hl + rim
    local r = min(1, (0.94 + tipBright * 0.06) * s + spec * 0.85) * 255
    local g = min(1, (0.12 + tipBright * 0.14) * s + spec * 0.78) * 255
    local b = min(1, (0.17 + tipBright * 0.14) * s + spec * 0.75) * 255
    return r, g, b
end

local function DrawRedTongue(startPos, tipPos, ambLum)
    local delta = tipPos - startPos
    local dist = delta:Length()
    if dist < 2 then return end

    local dir = delta / dist
    local up = (abs(dir.z) < 0.92) and Vector(0, 0, 1) or Vector(1, 0, 0)
    local right = dir:Cross(up):GetNormalized()
    local trueUp = right:Cross(dir):GetNormalized()

    local rings, segs = 12, 12
    local stride = segs + 1

    for ir = 0, rings do
        local t = ir / rings
        local arch = sin(t * pi) * min(9, dist * 0.035)
        local cx = startPos.x + delta.x * t + trueUp.x * arch
        local cy = startPos.y + delta.y * t + trueUp.y * arch
        local cz = startPos.z + delta.z * t + trueUp.z * arch

        -- Muscular base -> sleek glossy whip -> sticky bulbous red pad at the tip!
        local rad_r
        if t > 0.82 then
            local tipT = (t - 0.82) / 0.18
            rad_r = 5.4 + sin(tipT * pi) * 5.6
        else
            rad_r = Lerp(t, 10.5, 5.2)
        end
        local row = ir * stride
        local tipBright = (t > 0.80) and 0.16 or 0.0
        for is = 0, segs do
            local ang = (is / segs) * pi * 2
            local ca, sa = cos(ang), sin(ang)
            local nx = right.x * ca + trueUp.x * sa
            local ny = right.y * ca + trueUp.y * sa
            local nz = right.z * ca + trueUp.z * sa
            local idx = row + is
            DYN_PX[idx] = cx + nx * rad_r
            DYN_PY[idx] = cy + ny * rad_r
            DYN_PZ[idx] = cz + nz * rad_r
            DYN_CR[idx], DYN_CG[idx], DYN_CB[idx] = ShadeTongue(nx, ny, nz, tipBright)
        end
    end

    local lum = Clamp(ambLum * 1.15, 0.78, 1.15)
    TMP_COL_VEC:SetUnpacked(lum, lum, lum)
    TongueMat:SetVector("$color", TMP_COL_VEC)
    render.SetMaterial(TongueMat)

    mesh.Begin(MATERIAL_TRIANGLES, rings * segs * 2)
    for ir = 0, rings - 1 do
        local r0, r1 = ir * stride, (ir + 1) * stride
        for is = 0, segs - 1 do
            local i00, i10 = r0 + is, r0 + is + 1
            local i01, i11 = r1 + is, r1 + is + 1

            TMP_VEC:SetUnpacked(DYN_PX[i00], DYN_PY[i00], DYN_PZ[i00]) mesh.Position(TMP_VEC) mesh.Color(DYN_CR[i00], DYN_CG[i00], DYN_CB[i00], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(DYN_PX[i10], DYN_PY[i10], DYN_PZ[i10]) mesh.Position(TMP_VEC) mesh.Color(DYN_CR[i10], DYN_CG[i10], DYN_CB[i10], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(DYN_PX[i11], DYN_PY[i11], DYN_PZ[i11]) mesh.Position(TMP_VEC) mesh.Color(DYN_CR[i11], DYN_CG[i11], DYN_CB[i11], 255) mesh.AdvanceVertex()

            TMP_VEC:SetUnpacked(DYN_PX[i00], DYN_PY[i00], DYN_PZ[i00]) mesh.Position(TMP_VEC) mesh.Color(DYN_CR[i00], DYN_CG[i00], DYN_CB[i00], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(DYN_PX[i11], DYN_PY[i11], DYN_PZ[i11]) mesh.Position(TMP_VEC) mesh.Color(DYN_CR[i11], DYN_CG[i11], DYN_CB[i11], 255) mesh.AdvanceVertex()
            TMP_VEC:SetUnpacked(DYN_PX[i01], DYN_PY[i01], DYN_PZ[i01]) mesh.Position(TMP_VEC) mesh.Color(DYN_CR[i01], DYN_CG[i01], DYN_CB[i01], 255) mesh.AdvanceVertex()
        end
    end
    mesh.End()
end

-- ------------------------------------------------------------------ Entity Lifecycle
function ENT:Initialize()
    self:SetRenderBounds(Vector(-520, -520, -40), Vector(520, 520, 260))
    self.FrogModel      = nil
    self.ActiveBumps    = {}
    self.SeenBumpSeq    = 0
    self.LastHeadPos    = self:GetPos() + Vector(0, 0, 52)
    self.LastBodyPos    = self:GetPos() + Vector(0, 0, 36)
    self.LastAimYaw     = 0
    self.SalivaSpray    = {}
    self.WasSpitting    = false
    self.CachedAmbLum   = 0.92
    self.NextLightCheck = 0
    self.NextBlinkAt    = CurTime() + math.Rand(2.5, 5.5)
    self.BlinkEndAt     = 0
end

function ENT:OnRemove()
    if IsValid(self.FrogModel) then
        self.FrogModel:Remove()
        self.FrogModel = nil
    end
end

function ENT:EnsureFrogModel()
    if IsValid(self.FrogModel) then return self.FrogModel end
    if not TBMG_FROG_BONES then return nil end
    local mdl = ClientsideModel(MODEL, RENDERGROUP_OPAQUE)
    if not IsValid(mdl) then return nil end
    mdl:SetNoDraw(true)
    mdl.FrogJoints = {}
    for _, joint in ipairs(TBMG_FROG_BONES) do
        local id = mdl:LookupBone(joint[1])
        if id then mdl.FrogJoints[id] = joint end
    end
    mdl:AddCallback("BuildBonePositions", ApplyFrogBonePositions)
    self.FrogModel = mdl
    return mdl
end

-- Compute live bone transforms for every state (idle, stare, tongue, in-mouth, swallow, belly bulge, death jump!)
function ENT:BuildPose(now, st, elapsed, jawOpen, aimPitch)
    local turns = {}
    local idxSeed = self:EntIndex() * 1.37
    local breath = sin(now * 2.5 + idxSeed)
    local throatWave = max(0, sin(now * 3.1 + idxSeed))

    -- Natural blinking in idle, squinting when swallowing or flinching, wide-open dead-on stare during STARE!
    local lidClose = 0.0
    if st == FSTATE_IDLE then
        if now >= (self.NextBlinkAt or 0) then
            self.BlinkEndAt = now + 0.16
            self.NextBlinkAt = now + math.Rand(3.0, 6.5)
        end
        if now < (self.BlinkEndAt or 0) then
            lidClose = 1.0
        end
    elseif st == FSTATE_SWALLOWING then
        lidClose = 0.92 -- Real bullfrogs pull their eyelids/eyes down to gulp prey!
    elseif st == FSTATE_DEAD then
        lidClose = 1.0
    elseif now < (self:GetFlinchEnd() or 0) then
        lidClose = 0.70
    end

    -- Collect punch & kick struggle impulse magnitudes per anatomical zone!
    local bTop, bLeft, bRight, bLow, bFront = 0, 0, 0, 0, 0
    local bumps = self.ActiveBumps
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
            end
            bFront = max(bFront, env * 0.6)
        end
    end

    local flinch = (now < (self:GetFlinchEnd() or 0)) and 1.0 or 0.0
    local flinchScale = (st == FSTATE_IN_MOUTH) and 0.45 or 1.0
    local shkY = flinch * flinchScale * sin(now * 58.0) * 4.0
    local shkP = flinch * flinchScale * cos(now * 47.0) * 3.0

    -- Base subtle breathing (lift head upward & cap jaw pitch so jaw never clips through chest/body)
    local spineP = breath * 1.4 + shkP
    local headP  = aimPitch * 0.42 - jawOpen * 16.0 + shkP * 0.65
    local jawP   = jawOpen * 26.0
    local throatSc = 1.0 + throatWave * 0.12
    local bellyS   = 1.0
    local cheekLS, cheekRS = 1.0, 1.0

    if st == FSTATE_STARE then
        -- Crouches slightly forward, locks eyes dead-on, throat sac inflates & vibrates!
        local sT = Clamp(elapsed / 2.2, 0, 1)
        spineP = Lerp(sT, 0, 6.5)
        headP  = aimPitch * 0.55 - 4.5 * sT
        throatSc = 1.15 + sin(now * 16.0) * 0.12 * sT
        turns.hips = { 0, 0, 0, move = { sT * 4.5, 0, -sT * 3.0 } }

    elseif st == FSTATE_TONGUE_OUT or st == FSTATE_TONGUE_REEL then
        -- Tilts head up & snaps mouth wide open without the lower jaw clipping into the chest/throat!
        spineP   = 3.0
        headP    = aimPitch * 0.42 - 19.0
        jawP     = 28.0 * jawOpen
        throatSc = 0.80
        turns.hips = { 0, 0, 0, move = { 5.5, 0, 2.5 } }

    elseif st == FSTATE_IN_MOUTH then
        -- Opens & closes jaw cleanly; proportionate, natural cheek/throat punch bulges (no oversized ballooning!)
        local slow = 0.5 - 0.5 * cos(elapsed * 2.8)
        jawP     = (0.08 + slow * 0.36) * 26.0
        headP    = -6.5 - slow * 6.0 + (bTop - bLow) * 2.2 + shkP * 0.5
        throatSc = 1.06 + slow * 0.05 + bLow * 0.10
        cheekLS  = 1.04 + bLeft * 0.10
        cheekRS  = 1.04 + bRight * 0.10
        turns.cheek_L = { 0, 0, 0, move = { bLeft * 0.9,  bLeft * 2.2,  bTop * 1.0 }, scale = { 1 + bLeft * 0.07, cheekLS, 1 + bLeft * 0.08 } }
        turns.cheek_R = { 0, 0, 0, move = { bRight * 0.9, -bRight * 2.2, bTop * 1.0 }, scale = { 1 + bRight * 0.07, cheekRS, 1 + bRight * 0.08 } }

    elseif st == FSTATE_SWALLOWING then
        -- Dramatic gulp: mouth snaps shut, head tilts back, gulp wave slides down throat into belly!
        local gT = Clamp(elapsed / 0.70, 0, 1)
        local wave = sin(gT * pi)
        spineP   = -wave * 10.0
        headP    = -wave * 20.0
        jawP     = 0.0
        throatSc = 1.0 + wave * 0.38
        bellyS   = Lerp(gT, 1.0, 1.24)

    elseif st == FSTATE_SWALLOWED then
        -- Swollen churning belly + smooth organic punch & kick bulges (zero vertex tearing!)
        local churn = sin(now * 4.2 + idxSeed)
        jawP     = 0.0
        throatSc = 1.05 + sin(now * 3.0) * 0.06 + bFront * 0.16
        bellyS   = 1.24 + churn * 0.035
        turns.belly = {
            shkP * 0.5, shkY * 0.4, 0,
            move  = { 1.5, (bLeft - bRight) * 3.2, 1.8 - bLow * 3.0 },
            scale = { bellyS * 0.97, bellyS * (1.05 + (bLeft + bRight) * 0.06), bellyS * (1.03 + bLow * 0.10) },
        }
        turns.belly_L = {
            0, 0, 0,
            move  = { bLeft * 2.5,  bLeft * 7.5,  bLeft * 2.0 },
            scale = { 1.06 + bLeft * 0.18, 1.10 + bLeft * 0.24, 1.06 + bLeft * 0.18 },
        }
        turns.belly_R = {
            0, 0, 0,
            move  = { bRight * 2.5, -bRight * 7.5, bRight * 2.0 },
            scale = { 1.06 + bRight * 0.18, 1.10 + bRight * 0.24, 1.06 + bRight * 0.18 },
        }
        turns.belly_top = {
            0, 0, 0,
            move  = { bTop * 2.0, 0, bTop * 7.0 },
            scale = { 1.04 + bTop * 0.15, 1.06 + bTop * 0.16, 1.06 + bTop * 0.24 },
        }

    elseif st == FSTATE_HOPPING then
        -- Real athletic frog hop: crouch low -> kick hind legs straight out mid-air -> reach front hands to land!
        local crouchDur = 0.20
        local leapDur   = 0.52
        if elapsed < crouchDur then
            local c = Clamp(elapsed / crouchDur, 0, 1)
            local ease = c * c * (3 - 2 * c)
            spineP   = 10.0 * ease
            headP    = -6.0 * ease
            turns.hips = { 0, 0, 0, move = { -3.0 * ease, 0, -6.5 * ease } }
            for _, s in ipairs({ { "L", 1 }, { "R", -1 } }) do
                local side, sg = s[1], s[2]
                turns["thigh_" .. side] = { -16 * ease, sg * (8 * ease), 0 }
                turns["shin_" .. side]  = { 18 * ease, 0, 0 }
            end
        else
            local u = Clamp((elapsed - crouchDur) / leapDur, 0, 1)
            local air = sin(u * pi)
            local pitchAir = Lerp(u, -24.0, 18.0) * air
            turns.root = { pitchAir, 0, 0 }
            spineP = -8.0 * air
            headP  = -10.0 * air
            for _, s in ipairs({ { "L", 1 }, { "R", -1 } }) do
                local side, sg = s[1], s[2]
                -- Hind legs kick straight back during flight, then fold back in for landing!
                turns["thigh_" .. side] = { 44 * air, sg * (-18 * air), sg * (16 * air) }
                turns["shin_" .. side]  = { -64 * air, 0, 0 }
                turns["foot_" .. side]  = { 42 * air, 0, 0 }
                -- Front arms tuck back during launch, then reach forward to absorb landing!
                local reach = Clamp((u - 0.45) / 0.55, 0, 1)
                turns["arm_" .. side]   = { -24 * air + 26 * reach, sg * (-14 * air), 0 }
                turns["fore_" .. side]  = { -18 * air + 16 * reach, 0, 0 }
            end
        end

    elseif st == FSTATE_SPITOUT then
        local spT = Clamp(elapsed / 1.10, 0, 1)
        spineP   = Lerp(spT, 4.0, 0.0)
        headP    = Lerp(spT, -17.0, 0.0)
        jawP     = Lerp(spT, 28.0, 0.0)
        bellyS   = Lerp(spT, 1.20, 1.0)

    elseif st == FSTATE_DEAD then
        -- ATHLETIC LITTLE DEATH JUMP INTO THE AIR, FLIP ONTO BACK & LAND DEAD!
        local jumpDur = 0.62
        local u = Clamp(elapsed / jumpDur, 0, 1)
        local zHop = 4.0 * 64.0 * u * (1.0 - u)
        local xHop = -18.0 * u
        if elapsed > jumpDur and elapsed < 0.82 then
            local bu = (elapsed - jumpDur) / 0.20
            zHop = 4.0 * 7.0 * bu * (1.0 - bu)
        end
        local flipEase = u * u * (3.0 - 2.0 * u)
        local rollAng  = flipEase * 168.0
        local pitchAng = sin(u * pi) * -28.0 + flipEase * 6.0
        local restZ    = flipEase * 52.0

        turns.root = { pitchAng, 0, rollAng, move = { xHop, 0, zHop + restZ } }

        -- Hind legs explosively KICK STRAIGHT OUT during the jump, then sprawl limply dead!
        local kick = sin(Clamp(u * 1.15, 0, 1) * pi)
        local sprawl = flipEase
        for _, s in ipairs({ { "L", 1 }, { "R", -1 } }) do
            local side, sg = s[1], s[2]
            turns["thigh_" .. side] = { 34 * kick + 26 * sprawl, sg * (-18 * kick - 22 * sprawl), sg * (24 * kick + 18 * sprawl) }
            turns["shin_" .. side]  = { -52 * kick - 36 * sprawl, 0, sg * (16 * sprawl) }
            turns["foot_" .. side]  = { 38 * kick + 24 * sprawl, 0, 0 }
            turns["arm_" .. side]   = { -28 * kick - 18 * sprawl, sg * (26 * sprawl), sg * (-32 * kick - 26 * sprawl) }
            turns["fore_" .. side]  = { -22 * sprawl, 0, sg * (-20 * sprawl) }
        end
        jawP = 18.0 * flipEase + 14.0 * kick -- Slight limp open mouth after death!
        throatSc = 0.88
    end

    local jawClear = Clamp(jawP / 28.0, 0, 1)
    turns.spine  = turns.spine  or { spineP, shkY * 0.45, 0 }
    turns.belly  = turns.belly  or { 0, 0, 0, scale = { bellyS, bellyS, bellyS } }
    turns.throat = turns.throat or { 0, 0, 0, move = { -jawClear * 4.5, 0, -(throatSc - 1.0) * 4.5 - jawClear * 4.0 }, scale = { throatSc * (1.0 - jawClear * 0.14), throatSc * 1.03, throatSc * (1.0 - jawClear * 0.12) } }
    turns.head   = turns.head   or { headP, shkY * 0.75, 0 }
    turns.jaw    = turns.jaw    or { jawP, 0, 0, move = { jawClear * 2.2, 0, jawClear * 1.4 } }

    -- Eyelid closing/squinting & golden eyeball target-tracking!
    local eyePitch = Clamp(aimPitch * 0.45, -18, 18)
    local eyeYaw   = 0
    if st == FSTATE_STARE or st == FSTATE_TONGUE_OUT then
        local stTgt = self:GetStareTarget()
        if IsValid(stTgt) then
            local toTgt = (stTgt:WorldSpaceCenter() - self.LastHeadPos):Angle()
            eyeYaw = Clamp(math.AngleDifference(toTgt.y, self:GetAimYaw()), -24, 24)
        end
    end
    for _, side in ipairs({ "L", "R" }) do
        turns["eye_" .. side] = { eyePitch, eyeYaw, 0 }
        turns["lid_" .. side] = { lidClose * 48.0, 0, 0 }
    end

    return turns
end

function ENT:Draw(flags)
    if flags and bit.band(flags, STUDIO_SHADOWDEPTHTEXTURE) ~= 0 then return end

    local now      = CurTime()
    local basePos  = self:GetPos()
    local st       = self:GetFrogState()
    local elapsed  = now - (self:GetStateStart() or now)
    local yaw      = self:GetAimYaw()
    local aimPitch = self:GetAimPitch() or 0
    local yawRad   = rad(yaw)
    local fwdX, fwdY = cos(yawRad), sin(yawRad)
    local jawOpen  = Clamp(self:GetJawOpen() or 0, 0, 1)

    -- Track struggle punches & kicks (hand punch + opposing leg kick!)
    local seq = self:GetBumpSeq() or 0
    if seq ~= self.SeenBumpSeq then
        self.SeenBumpSeq = seq
        local z = Clamp(self:GetLastBumpZone() or 1, 1, 6)
        local opp = ({ 4, 3, 2, 1, 6, 5 })[z] or 4
        self.ActiveBumps[#self.ActiveBumps + 1] = { zone = z,   born = now,         life = 0.46 }
        self.ActiveBumps[#self.ActiveBumps + 1] = { zone = opp, born = now + 0.045, life = 0.50 }
    end

    self.LastBodyPos:SetUnpacked(basePos.x - fwdX * 4, basePos.y - fwdY * 4, basePos.z + 36)
    self.LastHeadPos:SetUnpacked(basePos.x + fwdX * 40, basePos.y + fwdY * 40, basePos.z + 50)
    self.LastAimYaw = yaw

    if now >= (self.NextLightCheck or 0) then
        self.NextLightCheck = now + 0.18
        local lightCol = render.GetLightColor(self.LastHeadPos)
        self.CachedAmbLum = Clamp(max(lightCol.x, lightCol.y, lightCol.z) * 1.35 + 0.36, 0.42, 1.12)
    end

    -- Smooth client-side hop arc interpolation for buttery 60+ FPS leaps!
    local drawPos = basePos
    if st == FSTATE_HOPPING then
        local crouchDur = 0.20
        local leapDur   = 0.52
        if elapsed >= crouchDur then
            local u = Clamp((elapsed - crouchDur) / leapDur, 0, 1)
            local p = LerpVector(u, self:GetHopStart(), self:GetHopEnd())
            drawPos = Vector(p.x, p.y, p.z + 4.0 * 62.0 * u * (1.0 - u))
        else
            drawPos = self:GetHopStart()
        end
    end

    -- Draw the real sculpted, normal-mapped, bone-rigged Giant Bullfrog model!
    local mdl = self:EnsureFrogModel()
    if IsValid(mdl) then
        local turns = self:BuildPose(now, st, elapsed, jawOpen, aimPitch)
        local world = SolveFrogBones(turns)
        mdl:SetPos(drawPos)
        mdl:SetAngles(Angle(0, yaw, 0))
        mdl.FrogWorld = world
        mdl:InvalidateBoneCache()
        mdl:SetupBones()
        local deadAlpha = (st == FSTATE_DEAD and elapsed > 4.2) and Clamp(1.0 - (elapsed - 4.2) / 1.25, 0.02, 1.0) or 1.0
        if deadAlpha < 0.99 then render.SetBlend(deadAlpha) end
        mdl:DrawModel()
        if deadAlpha < 0.99 then render.SetBlend(1) end
    end

    -- Ultra-fast glossy bright-red sticky tongue anchored right inside the open mouth cavity!
    if st == FSTATE_TONGUE_OUT or st == FSTATE_TONGUE_REEL then
        local mouthStart = Vector(drawPos.x + fwdX * 32, drawPos.y + fwdY * 32, drawPos.z + 42)
        local tgtPos = self:GetTongueTarget()
        local tipPos
        if st == FSTATE_TONGUE_OUT then
            local t = Clamp(elapsed / 0.12, 0, 1)
            tipPos = LerpVector(t, mouthStart, tgtPos)
        else
            local t = Clamp(elapsed / 0.18, 0, 1)
            local victim = self:GetTrappedVictim()
            if IsValid(victim) then
                tipPos = tgtPos
            else
                tipPos = LerpVector(t, tgtPos, mouthStart)
            end
        end
        DrawRedTongue(mouthStart, tipPos, self.CachedAmbLum)
    end
end

function ENT:DrawTranslucent()
    local st = self:GetFrogState()
    if st == FSTATE_DEAD then return end
    local spray = self.SalivaSpray
    if st ~= FSTATE_SPITOUT and #spray == 0 then
        self.WasSpitting = false
        return
    end

    local hp = self.LastHeadPos
    if not hp then return end
    local now = CurTime()

    if st == FSTATE_SPITOUT then
        local yawRad = rad(self.LastAimYaw or 0)
        local fwdX, fwdY = cos(yawRad), sin(yawRad)
        local rightX, rightY = -fwdY, fwdX
        local burstCount = (not self.WasSpitting) and 30 or 3
        self.WasSpitting = true
        for _ = 1, burstCount do
            if #spray >= 48 then break end
            local fSpd = math.Rand(210, 520)
            local rSpd = math.Rand(-200, 200)
            spray[#spray + 1] = {
                px   = hp.x + fwdX * 22 + rightX * math.Rand(-16, 16),
                py   = hp.y + fwdY * 22 + rightY * math.Rand(-16, 16),
                pz   = hp.z + math.Rand(-6, 6),
                vx   = fwdX * fSpd + rightX * rSpd,
                vy   = fwdY * fSpd + rightY * rSpd,
                vz   = math.Rand(35, 210),
                born = now,
                life = math.Rand(0.80, 1.45),
                size = math.Rand(6.5, 14.0),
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
            TMP_COLOR.a = Clamp((1 - age / s.life) * 230, 0, 230)
            render.DrawSprite(TMP_VEC, s.size, s.size * 1.3, TMP_COLOR)
        end
    end
end

-- Hide first-person weapon & hands viewmodel while inside the Giant Frog
hook.Add("PreDrawViewModel", "TBMG_GiantFrogHideViewModel", function()
    local lp = LocalPlayer()
    if IsValid(lp) and lp:GetNWBool("TBMG_FrogTrapped", false) then
        return true
    end
end)

hook.Add("PreDrawPlayerHands", "TBMG_GiantFrogHideHands", function()
    local lp = LocalPlayer()
    if IsValid(lp) and lp:GetNWBool("TBMG_FrogTrapped", false) then
        return true
    end
end)

-- Locked 3rd-person exterior camera (NO interior stomach, NEVER draws your own avatar!)
hook.Add("CalcView", "TBMG_GiantFrogLockedThirdPerson", function(ply, pos, angles, fov)
    if not IsValid(ply) or not ply:Alive() then return end
    if not ply:GetNWBool("TBMG_FrogTrapped", false) then return end
    local frog = ply:GetNWEntity("TBMG_FrogEnt", NULL)
    if not IsValid(frog) then return end

    local st     = frog:GetFrogState()
    local yawRad = rad(frog:GetAimYaw() or 0)
    local fwd    = Vector(cos(yawRad), sin(yawRad), 0)
    local right  = Vector(-sin(yawRad), cos(yawRad), 0)

    local focusPos, desiredCam
    if st == FSTATE_SWALLOWED or st == FSTATE_SWALLOWING then
        focusPos   = frog.LastBodyPos or (frog:GetPos() + Vector(0, 0, 38))
        desiredCam = focusPos + fwd * 124 + right * 82 + Vector(0, 0, 26)
    else
        focusPos   = frog.LastHeadPos or (frog:GetPos() + Vector(0, 0, 50))
        desiredCam = focusPos + fwd * 116 + right * 46 + Vector(0, 0, 14)
    end

    local tr = util.TraceLine({
        start  = focusPos,
        endpos = desiredCam,
        filter = { frog, ply },
        mask   = MASK_SOLID_BRUSHONLY,
    })
    local camPos = tr.Hit and (tr.HitPos - (desiredCam - focusPos):GetNormalized() * 14) or desiredCam

    local bumpAge = CurTime() - (frog:GetLastBumpTime() or 0)
    if bumpAge >= 0 and bumpAge < 0.16 then
        local shakeAmp = (st == FSTATE_IN_MOUTH) and 2.2 or 4.2
        local mag = (1 - bumpAge / 0.16) * shakeAmp
        camPos = camPos + Vector(math.Rand(-mag, mag), math.Rand(-mag, mag), math.Rand(-mag, mag))
    end

    return {
        origin     = camPos,
        angles     = (focusPos - camPos):Angle(),
        fov        = fov,
        drawviewer = false,
    }
end)

-- Minimal stage banner & struggle bar while trapped inside the Giant Frog
hook.Add("HUDPaint", "TBMG_GiantFrogTrappedHUD", function()
    local ply = LocalPlayer()
    if not IsValid(ply) or not ply:Alive() or not ply:GetNWBool("TBMG_FrogTrapped", false) then return end
    local frog = ply:GetNWEntity("TBMG_FrogEnt", NULL)
    if not IsValid(frog) then return end

    local st = frog:GetFrogState()
    if st ~= FSTATE_IN_MOUTH and st ~= FSTATE_SWALLOWING and st ~= FSTATE_SWALLOWED then return end

    local sw, sh = ScrW(), ScrH()
    local w, h = 340, 56
    local x, y = (sw - w) * 0.5, sh - 122

    local swallowed  = (st == FSTATE_SWALLOWED)
    local swallowing = (st == FSTATE_SWALLOWING)
    local accent = swallowed and Color(255, 80, 65, 235) or (swallowing and Color(255, 175, 60, 235) or Color(125, 235, 110, 235))
    local title  = swallowed and "SWALLOWED — HEAVY DIGESTION DAMAGE!" or (swallowing and "GULP! BEING SWALLOWED DOWN..." or "IN FROG'S MOUTH — Slow Damage")

    draw.RoundedBox(8, x, y, w, h, Color(12, 16, 14, 195))
    draw.SimpleText(title, "DermaDefaultBold", sw * 0.5, y + 14, accent, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    draw.SimpleText("Mash [CLICK], [E], [R], or [SPACE] to punch & kick out!", "DermaDefault", sw * 0.5, y + 30, Color(235, 240, 235, 225), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

    local needed = max(1, frog:GetStruggleNeeded() or 10)
    local frac   = Clamp((frog:GetStruggleCount() or 0) / needed, 0, 1)
    local bx, by, bw, bh = x + 16, y + 42, w - 32, 8
    draw.RoundedBox(4, bx, by, bw, bh, Color(40, 48, 42, 220))
    if frac > 0 then
        draw.RoundedBox(4, bx, by, bw * frac, bh, accent)
    end
end)
