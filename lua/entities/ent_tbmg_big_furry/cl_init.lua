include("shared.lua")

-- ============================================================================
-- THE BIG FURRY CLIENT RENDERER — VRChat-Avatar-Style Giant Wolf/Fox!
--   • Compiled sculpted bone-rigged Source model: models/tbmg/furry/big_furry.mdl
--   • Live procedural bone animation:
--       - Digitigrade giant stride, breathing chest, expressive ear twitches,
--         plush wagging 3-segment fox tail, tracking anime eyes & blinking!
--       - Giant paw pickup & lift-to-mouth animation
--       - Playful mouth-toss animation with proportionate cheek bumps (10 punches)
--       - Smooth traveling neck/throat swallow bulge (20 punches)
--       - Swollen belly with clean localized punch bumps (45 punches)
--       - Full seated VRChat pose when sitting on top of the player (12 punches)
-- ============================================================================

local MODEL = "models/tbmg/furry/big_furry.mdl"
util.PrecacheModel(MODEL)

local BFSTATE_IDLE     = 0
local BFSTATE_CHASE    = 1
local BFSTATE_PICKUP   = 2
local BFSTATE_IN_MOUTH = 3
local BFSTATE_THROAT   = 4
local BFSTATE_BELLY    = 5
local BFSTATE_SPITOUT  = 6
local BFSTATE_SIT_DROP = 7
local BFSTATE_SITTING  = 8
local BFSTATE_STANDUP  = 9
local BFSTATE_DEAD     = 10

local sin, cos, max, abs, pi, rad = math.sin, math.cos, math.max, math.abs, math.pi, math.rad
local Clamp = math.Clamp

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
    if JointCache and JointCache.of == TBMG_BIG_FURRY_BONES then return JointCache end
    if not TBMG_BIG_FURRY_BONES then return nil end
    JointCache = { of = TBMG_BIG_FURRY_BONES, order = TBMG_BIG_FURRY_BONES, at = {}, parent = {} }
    for _, b in ipairs(TBMG_BIG_FURRY_BONES) do
        JointCache.at[b[1]] = { b[3], b[4], b[5] }
        JointCache.parent[b[1]] = (b[2] ~= "") and b[2] or nil
    end
    return JointCache
end

local function SolveFurryBones(turns)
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

local function ApplyFurryBonePositions(body, count)
    local world = body.FurryWorld
    if not world or not body.FurryJoints then return end
    local base = body:GetWorldTransformMatrix()
    for id, joint in pairs(body.FurryJoints) do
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

-- ------------------------------------------------------------------ Lifecycle
function ENT:Initialize()
    self:SetRenderBounds(Vector(-220, -220, -40), Vector(220, 220, 310))
    self.FurryModel   = nil
    self.ActiveBumps  = {}
    self.SeenBumpSeq  = 0
    self.WalkPhase    = 0
    self.NextBlinkAt  = CurTime() + math.Rand(2.4, 5.2)
    self.BlinkEndAt   = 0
    self.NextEarFlick = CurTime() + math.Rand(2.0, 5.5)
    self.EarFlickSide = 1
    self.EarFlickEnd  = 0
end

function ENT:OnRemove()
    if IsValid(self.FurryModel) then
        self.FurryModel:Remove()
        self.FurryModel = nil
    end
end

function ENT:EnsureFurryModel()
    if IsValid(self.FurryModel) then return self.FurryModel end
    if not TBMG_BIG_FURRY_BONES then return nil end
    local mdl = ClientsideModel(MODEL, RENDERGROUP_OPAQUE)
    if not IsValid(mdl) then return nil end
    mdl:SetNoDraw(true)
    mdl.FurryJoints = {}
    for _, joint in ipairs(TBMG_BIG_FURRY_BONES) do
        local id = mdl:LookupBone(joint[1])
        if id then mdl.FurryJoints[id] = joint end
    end
    mdl:AddCallback("BuildBonePositions", ApplyFurryBonePositions)
    self.FurryModel = mdl
    return mdl
end

function ENT:BuildPose(now, st, elapsed, jawOpen, aimPitch, moveSpd, throatProg)
    local turns = {}
    local seed = self:EntIndex() * 1.91
    local breath = sin(now * 2.1 + seed)

    -- Natural VRChat blinking & playful ear flicks!
    local lidClose = 0.0
    if st == BFSTATE_DEAD then
        lidClose = 1.0
    elseif st == BFSTATE_THROAT then
        lidClose = 0.72
    elseif now < (self:GetFlinchEnd() or 0) then
        lidClose = 0.55
    else
        if now >= (self.NextBlinkAt or 0) then
            self.BlinkEndAt = now + 0.14
            self.NextBlinkAt = now + math.Rand(2.6, 5.8)
        end
        if now < (self.BlinkEndAt or 0) then lidClose = 1.0 end
    end

    if now >= (self.NextEarFlick or 0) then
        self.EarFlickEnd  = now + 0.28
        self.EarFlickSide = (math.random() < 0.5) and 1 or -1
        self.NextEarFlick = now + math.Rand(2.8, 6.2)
    end
    local earFlick = (now < (self.EarFlickEnd or 0)) and sin(((self.EarFlickEnd - now) / 0.28) * pi) * 18.0 or 0.0

    -- Collect proportionate punch struggle bumps
    local bLeft, bRight, bFront, bTop = 0, 0, 0, 0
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
            if b.zone == 1 then bLeft  = max(bLeft,  env)
            elseif b.zone == 2 then bRight = max(bRight, env)
            elseif b.zone == 3 then bFront = max(bFront, env)
            else bTop = max(bTop, env)
            end
        end
    end

    local flinch = (now < (self:GetFlinchEnd() or 0)) and 1.0 or 0.0
    local shkY = flinch * sin(now * 52.0) * 2.8
    local shkP = flinch * cos(now * 44.0) * 2.2

    -- Walk cycle
    local walkRate = (moveSpd > 8) and (moveSpd * 0.032) or 0
    self.WalkPhase = (self.WalkPhase or 0) + FrameTime() * walkRate
    local stride = (moveSpd > 8) and sin(self.WalkPhase) or 0
    local stepBob = (moveSpd > 8) and abs(cos(self.WalkPhase)) * 5.0 or (breath * 1.4)

    -- Default expressive VRChat idle / chase pose
    local hipsZ  = stepBob
    local spineP = breath * 1.5 + ((moveSpd > 8) and 6.0 or 0)
    local chestP = breath * 1.2
    local headP  = aimPitch * 0.45 - jawOpen * 8.0 + shkP * 0.6
    local headY  = shkY * 0.7
    local headR  = sin(now * 1.4 + seed) * 3.5
    local jawP   = jawOpen * 32.0
    local tailWag = sin(now * ((st == BFSTATE_CHASE or st == BFSTATE_IN_MOUTH) and 4.6 or 2.4) + seed) * 22.0

    -- Walking digitigrade legs & counter-swinging arms
    for _, pair in ipairs({ { "L", 1 }, { "R", -1 } }) do
        local side, sg = pair[1], pair[2]
        local sw = stride * sg
        turns["thigh_" .. side] = { sw * 26, 0, sg * 2 }
        turns["shin_" .. side]  = { max(0, -sw) * 22, 0, 0 }
        turns["ankle_" .. side] = { sw * 10, 0, 0 }
        turns["foot_" .. side]  = { -sw * 14, 0, 0 }
        turns["arm_" .. side]   = { -sw * 20 + 6, 0, sg * (6 + breath * 1.5) }
        turns["fore_" .. side]  = { -14 - max(0, sw) * 12, 0, 0 }
    end

    -- State-specific animations!
    if st == BFSTATE_PICKUP then
        local u = Clamp(elapsed / 0.95, 0, 1)
        local ease = u * u * (3 - 2 * u)
        local bend = sin(u * pi)
        spineP = 18.0 * bend - 6.0 * ease
        headP  = 16.0 * bend - 14.0 * ease
        jawP   = Lerp(ease, 10.0, 34.0)
        -- Right paw scoops down to grab player then lifts smoothly right up to the open mouth!
        turns.arm_R  = { Lerp(ease, 42, -98), Lerp(ease, -10, -24), Lerp(ease, -12, -18) }
        turns.fore_R = { Lerp(ease, -22, -62), Lerp(ease, 0, -22), 0 }
        turns.hand_R = { Lerp(ease, 10, -25), 0, 0 }
        turns.arm_L  = { -16 * ease, 8 * ease, 14 * ease }
        turns.fore_L = { -28 * ease, 0, 0 }

    elseif st == BFSTATE_IN_MOUTH then
        -- Playfully tosses & juggles victim inside mouth; proportionate cheek bumps!
        local toss = sin(elapsed * 3.4)
        local slow = 0.5 - 0.5 * cos(elapsed * 3.4)
        jawP   = (0.16 + slow * 0.48) * 32.0
        headP  = -10.0 - slow * 7.0 + bTop * 2.5 + shkP * 0.5
        headR  = toss * 10.0 + (bLeft - bRight) * 3.0
        turns.cheek_L = { 0, 0, 0, move = { bLeft * 1.2,  bLeft * 2.4, bTop * 1.0 }, scale = { 1 + bLeft * 0.08, 1.05 + bLeft * 0.12, 1 + bLeft * 0.08 } }
        turns.cheek_R = { 0, 0, 0, move = { bRight * 1.2, -bRight * 2.4, bTop * 1.0 }, scale = { 1 + bRight * 0.08, 1.05 + bRight * 0.12, 1 + bRight * 0.08 } }
        turns.arm_R   = { -48 + toss * 8, -14, -12 }
        turns.fore_R  = { -52, -12, 0 }

    elseif st == BFSTATE_THROAT then
        -- Head tilts back as the player slowly slides down neck_mid -> neck_low!
        local p = Clamp(throatProg, 0, 1)
        local midW = max(0, 1.0 - abs(p - 0.28) / 0.36)
        local lowW = max(0, 1.0 - abs(p - 0.72) / 0.38)
        local punchBoost = (bLeft + bRight + bFront + bTop) * 0.16
        headP  = -18.0 * (1.0 - p * 0.55) + shkP * 0.5
        spineP = -6.0 * sin(p * pi)
        jawP   = 0.0
        local midS = 1.0 + midW * (0.42 + punchBoost)
        local lowS = 1.0 + lowW * (0.46 + punchBoost)
        turns.neck_mid = { -4 * midW, (bLeft - bRight) * 4, 0, scale = { midS, midS, 1.0 + midW * 0.12 } }
        turns.neck_low = { -4 * lowW, (bLeft - bRight) * 4, 0, scale = { lowS, lowS, 1.0 + lowW * 0.12 } }
        -- Hands gently rub throat/chest as the player slides down!
        turns.arm_L  = { -58, 18, 16 }
        turns.fore_L = { -64, 24, 0 }
        turns.arm_R  = { -58, -18, -16 }
        turns.fore_R = { -64, -24, 0 }

    elseif st == BFSTATE_BELLY then
        -- Swollen plush belly with clean localized punch bumps!
        local churn = sin(now * 3.6 + seed) * 0.03
        local bs = 1.38 + churn
        jawP = 0.0
        turns.belly = {
            shkP * 0.4, shkY * 0.3, 0,
            move  = { 3.5 + bFront * 3.0, (bLeft - bRight) * 2.5, -1.5 },
            scale = { bs + bFront * 0.12, bs + (bLeft + bRight) * 0.08, bs * 0.98 + bTop * 0.08 },
        }
        turns.belly_L     = { 0, 0, 0, move = { bLeft * 1.5,   bLeft * 4.5,  bLeft * 1.2 },  scale = { 1.08 + bLeft * 0.16,  1.10 + bLeft * 0.20,  1.08 + bLeft * 0.14 } }
        turns.belly_R     = { 0, 0, 0, move = { bRight * 1.5, -bRight * 4.5, bRight * 1.2 }, scale = { 1.08 + bRight * 0.16, 1.10 + bRight * 0.20, 1.08 + bRight * 0.14 } }
        turns.belly_front = { 0, 0, 0, move = { bFront * 5.0, 0, bTop * 2.5 },               scale = { 1.12 + bFront * 0.22, 1.08 + bFront * 0.14, 1.08 + bTop * 0.16 } }
        -- Satisfied arms resting near belly!
        turns.arm_L  = { -24, 14, 14 }
        turns.fore_L = { -48, 22, 0 }
        turns.arm_R  = { -24, -14, -14 }
        turns.fore_R = { -48, -22, 0 }

    elseif st == BFSTATE_SIT_DROP or st == BFSTATE_SITTING or st == BFSTATE_STANDUP then
        -- Full VRChat seated pose right on top of the player!
        local sitF = 1.0
        if st == BFSTATE_SIT_DROP then
            local u = Clamp(elapsed / 0.52, 0, 1)
            sitF = u * u * (3 - 2 * u)
        elseif st == BFSTATE_STANDUP then
            local u = Clamp(elapsed / 0.75, 0, 1)
            sitF = 1.0 - (u * u * (3 - 2 * u))
        end
        local wiggle = (st == BFSTATE_SITTING) and (sin(now * 4.5) * 2.5 + (bLeft - bRight) * 4.0) or 0
        hipsZ  = -76.0 * sitF + (bTop * 4.5)
        spineP = 6.0 * sitF
        headP  = 24.0 * sitF + shkP * 0.5
        headR  = wiggle
        tailWag = sin(now * 3.8 + seed) * 16.0
        for _, pair in ipairs({ { "L", 1 }, { "R", -1 } }) do
            local side, sg = pair[1], pair[2]
            turns["thigh_" .. side] = { -84 * sitF, sg * (20 * sitF), sg * (12 * sitF) }
            turns["shin_" .. side]  = { 32 * sitF, 0, 0 }
            turns["ankle_" .. side] = { -18 * sitF, 0, 0 }
            turns["foot_" .. side]  = { 16 * sitF, 0, 0 }
            turns["arm_" .. side]   = { -28 * sitF, sg * (10 * sitF), sg * (14 * sitF) }
            turns["fore_" .. side]  = { -34 * sitF, 0, 0 }
        end

    elseif st == BFSTATE_SPITOUT then
        local u = Clamp(elapsed / 1.05, 0, 1)
        spineP = Lerp(u, 14.0, 0.0)
        headP  = Lerp(u, -12.0, 0.0)
        jawP   = Lerp(u, 34.0, 0.0)

    elseif st == BFSTATE_DEAD then
        local u = Clamp(elapsed / 0.85, 0, 1)
        local ease = u * u * (3 - 2 * u)
        turns.root = { -86 * ease, 0, 14 * ease, move = { -30 * ease, 0, 18 * ease } }
        jawP = 18 * ease
        tailWag = 0
    end

    turns.hips   = turns.hips   or { 0, 0, 0, move = { 0, 0, hipsZ } }
    turns.spine  = turns.spine  or { spineP, shkY * 0.3, 0 }
    turns.chest  = turns.chest  or { chestP, shkY * 0.3, 0 }
    turns.head   = turns.head   or { headP, headY, headR }
    turns.jaw    = turns.jaw    or { jawP, 0, 0 }
    turns.tail_1 = { -6, tailWag * 0.55, 0 }
    turns.tail_2 = { -8, tailWag * 0.75, 0 }
    turns.tail_3 = { -6, tailWag * 0.90, 0 }

    -- Expressive ear twitches + anime eye tracking & blinking!
    turns.ear_L = { -4 + ((self.EarFlickSide == 1) and earFlick or 0), 0, -4 - ((self.EarFlickSide == 1) and earFlick * 0.5 or 0) }
    turns.ear_R = { -4 + ((self.EarFlickSide == -1) and earFlick or 0), 0, 4 + ((self.EarFlickSide == -1) and earFlick * 0.5 or 0) }
    for _, side in ipairs({ "L", "R" }) do
        turns["eye_" .. side] = { Clamp(aimPitch * 0.35, -14, 14), 0, 0 }
        turns["lid_" .. side] = { lidClose * 46.0, 0, 0 }
    end

    return turns
end

function ENT:Draw(flags)
    if flags and bit.band(flags, STUDIO_SHADOWDEPTHTEXTURE) ~= 0 then return end

    local now      = CurTime()
    local st       = self:GetFurryState()
    local elapsed  = now - (self:GetStateStart() or now)
    local yaw      = self:GetAimYaw()
    local aimPitch = self:GetAimPitch() or 0
    local jawOpen  = Clamp(self:GetJawOpen() or 0, 0, 1)
    local moveSpd  = self:GetMoveSpeed() or 0
    local throatP  = self:GetThroatProg() or 0

    local seq = self:GetBumpSeq() or 0
    if seq ~= self.SeenBumpSeq then
        self.SeenBumpSeq = seq
        local z = Clamp(self:GetLastBumpZone() or 1, 1, 4)
        self.ActiveBumps[#self.ActiveBumps + 1] = { zone = z, born = now, life = 0.42 }
    end

    local mdl = self:EnsureFurryModel()
    if IsValid(mdl) then
        local turns = self:BuildPose(now, st, elapsed, jawOpen, aimPitch, moveSpd, throatP)
        local world = SolveFurryBones(turns)
        mdl:SetPos(self:GetPos())
        mdl:SetAngles(Angle(0, yaw, 0))
        mdl.FurryWorld = world
        mdl:InvalidateBoneCache()
        mdl:SetupBones()
        local deadAlpha = (st == BFSTATE_DEAD and elapsed > 5.0) and Clamp(1.0 - (elapsed - 5.0) / 1.4, 0.02, 1.0) or 1.0
        if deadAlpha < 0.99 then render.SetBlend(deadAlpha) end
        mdl:DrawModel()
        if deadAlpha < 0.99 then render.SetBlend(1) end
    end
end

-- Hide first-person viewmodel & hands while trapped by The Big Furry
hook.Add("PreDrawViewModel", "TBMG_BigFurryHideViewModel", function()
    local lp = LocalPlayer()
    if IsValid(lp) and lp:GetNWBool("TBMG_BigFurryTrapped", false) then
        return true
    end
end)

hook.Add("PreDrawPlayerHands", "TBMG_BigFurryHideHands", function()
    local lp = LocalPlayer()
    if IsValid(lp) and lp:GetNWBool("TBMG_BigFurryTrapped", false) then
        return true
    end
end)

-- Dynamic 3rd-person camera framing mouth / sliding neck / belly / seated giant!
hook.Add("CalcView", "TBMG_BigFurryLockedView", function(ply, pos, angles, fov)
    if not IsValid(ply) or not ply:Alive() then return end
    if not ply:GetNWBool("TBMG_BigFurryTrapped", false) then return end
    local furry = ply:GetNWEntity("TBMG_BigFurryEnt", NULL)
    if not IsValid(furry) then return end

    local st     = furry:GetFurryState()
    local yawRad = rad(furry:GetAimYaw() or 0)
    local fwd    = Vector(cos(yawRad), sin(yawRad), 0)
    local right  = Vector(-sin(yawRad), cos(yawRad), 0)
    local base   = furry:GetPos()

    local focusPos, desiredCam
    if st == BFSTATE_SIT_DROP or st == BFSTATE_SITTING or st == BFSTATE_STANDUP then
        focusPos   = base + Vector(0, 0, 58)
        desiredCam = base + fwd * 195 + right * 72 + Vector(0, 0, 74)
    elseif st == BFSTATE_BELLY then
        focusPos   = base + fwd * 14 + Vector(0, 0, 118)
        desiredCam = focusPos + fwd * 165 + right * 70 + Vector(0, 0, 18)
    elseif st == BFSTATE_THROAT then
        local tp = Clamp(furry:GetThroatProg() or 0, 0, 1)
        focusPos   = base + fwd * 16 + Vector(0, 0, Lerp(tp, 174, 130))
        desiredCam = focusPos + fwd * 148 + right * 56 + Vector(0, 0, 12)
    else
        focusPos   = base + fwd * 22 + Vector(0, 0, 184)
        desiredCam = focusPos + fwd * 142 + right * 52 + Vector(0, 0, 10)
    end

    local tr = util.TraceLine({
        start  = focusPos,
        endpos = desiredCam,
        filter = { furry, ply },
        mask   = MASK_SOLID_BRUSHONLY,
    })
    local camPos = tr.Hit and (tr.HitPos - (desiredCam - focusPos):GetNormalized() * 14) or desiredCam

    local bumpAge = CurTime() - (furry:GetLastBumpTime() or 0)
    if bumpAge >= 0 and bumpAge < 0.14 then
        local mag = (1 - bumpAge / 0.14) * 2.6
        camPos = camPos + Vector(math.Rand(-mag, mag), math.Rand(-mag, mag), math.Rand(-mag, mag))
    end

    return {
        origin     = camPos,
        angles     = (focusPos - camPos):Angle(),
        fov        = fov,
        drawviewer = false,
    }
end)

-- Stage & punch counter HUD while grabbed/swallowed/sat on by The Big Furry
hook.Add("HUDPaint", "TBMG_BigFurryTrappedHUD", function()
    local ply = LocalPlayer()
    if not IsValid(ply) or not ply:Alive() or not ply:GetNWBool("TBMG_BigFurryTrapped", false) then return end
    local furry = ply:GetNWEntity("TBMG_BigFurryEnt", NULL)
    if not IsValid(furry) then return end

    local st = furry:GetFurryState()
    if st ~= BFSTATE_IN_MOUTH and st ~= BFSTATE_THROAT and st ~= BFSTATE_BELLY and st ~= BFSTATE_SITTING then return end

    local sw, sh = ScrW(), ScrH()
    local w, h = 390, 62
    local x, y = (sw - w) * 0.5, sh - 126

    local count  = furry:GetStruggleCount() or 0
    local needed = max(1, furry:GetStruggleNeeded() or 10)
    local frac   = Clamp(count / needed, 0, 1)

    local accent, title
    if st == BFSTATE_IN_MOUTH then
        accent = Color(90, 235, 255, 240)
        title  = string.format("IN MOUTH — Punch to Escape (%d / %d)", count, needed)
    elseif st == BFSTATE_THROAT then
        accent = Color(140, 185, 255, 240)
        title  = string.format("GOING DOWN THE NECK — Punch to Escape (%d / %d)", count, needed)
    elseif st == BFSTATE_BELLY then
        accent = Color(255, 115, 115, 240)
        title  = string.format("IN THE BELLY — Punch to Escape (%d / %d)", count, needed)
    else
        accent = Color(255, 195, 90, 240)
        title  = string.format("SAT ON BY THE BIG FURRY — Shove Out (%d / %d)", count, needed)
    end

    draw.RoundedBox(8, x, y, w, h, Color(14, 16, 26, 205))
    draw.SimpleText(title, "DermaDefaultBold", sw * 0.5, y + 16, accent, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    draw.SimpleText("Mash [CLICK], [E], [R], or [SPACE] to punch your way out!", "DermaDefault", sw * 0.5, y + 34, Color(235, 240, 250, 230), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

    local bx, by, bw, bh = x + 18, y + 48, w - 36, 8
    draw.RoundedBox(4, bx, by, bw, bh, Color(38, 42, 62, 220))
    if frac > 0 then
        draw.RoundedBox(4, bx, by, bw * frac, bh, accent)
    end
end)
