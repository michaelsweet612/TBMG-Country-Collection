include("shared.lua")

-- ============================================================================
-- FIRE BABA HEAD — CLIENT RENDERER
--   • ALWAYS bounces on its rounded rear bump with MOUTH FACING THE SKY (-88°)!
--   • Windup: opens mouth VERY WIDE & FLAT facing sky right before lunging!
--   • Air Lunge: flips wide flat blanket mouth downward to scoop target!
--   • Roll Twice: rolls 2 full 360° tumbles (720°) across the floor on catch!
--   • Upside Chew: settles facing SKY (-88°) and chews VERY QUICKLY & INTENSELY!
--   • Spit Up: opens wide facing sky (-86°) and launches victim upward!
-- ============================================================================

local HSTATE_WINDUP      = 0
local HSTATE_AIR_LUNGE   = 1
local HSTATE_ROLL_TWICE  = 2
local HSTATE_UPSIDE_CHEW = 3
local HSTATE_SPIT_UP     = 4
local HSTATE_HOP_BACK    = 5
local HSTATE_IDLE_HUNT   = 6
local HSTATE_HOP_CHASE   = 7
local HSTATE_RECOVER     = 8
local HSTATE_DEAD        = 9

local ROLL_DURATION = 1.12
local SPIT_WINDUP   = 0.55
local CHEW_BEAT     = 0.34  -- one pop up into a tall bud and back down
local SIT_DEPTH     = 26    -- entity origin sits this far above the floor

local BUMP_DIRS = {
    [1] = { dir = Vector( 0.05,  0.00,  0.99):GetNormalized(), push = 18.0, radius = 0.62 },
    [2] = { dir = Vector( 0.05,  0.99,  0.14):GetNormalized(), push = 19.0, radius = 0.60 },
    [3] = { dir = Vector( 0.05, -0.99,  0.14):GetNormalized(), push = 19.0, radius = 0.60 },
    [4] = { dir = Vector( 0.05,  0.00, -0.99):GetNormalized(), push = 18.0, radius = 0.62 },
    [5] = { dir = Vector( 0.14,  0.70,  0.70):GetNormalized(), push = 18.0, radius = 0.60 },
    [6] = { dir = Vector( 0.14, -0.70,  0.70):GetNormalized(), push = 18.0, radius = 0.60 },
}

local OPPOSITE_KICK_ZONE = {
    [1] = 4, [2] = 5, [3] = 6, [4] = 1, [5] = 3, [6] = 2,
}

local BlobMat   = Material("sprites/sent_ball")
local TMP_VEC   = Vector()
local TMP_COLOR = Color(255, 145, 35, 235)

function ENT:Initialize()
    self:SetRenderBounds(Vector(-96, -96, -40), Vector(96, 96, 96))
    self.ActiveBumps    = {}
    self.SeenBumpSeq    = 0
    self.LastHeadPos    = self:GetPos()
    self.LastAimYaw     = 0
    self.EmberSpray     = {}
    self.WasSpitting    = false
    self.CachedAmbLum   = 0.92
    self.NextLightCheck = 0
end

function ENT:Draw(flags)
    if flags and bit.band(flags, STUDIO_SHADOWDEPTHTEXTURE) ~= 0 then return end
    if not TBMG_FIREBABA_RENDER or not TBMG_FIREBABA_RENDER.DrawHead then return end

    local now     = CurTime()
    local pos     = self:GetPos()
    local st      = self:GetHeadState()
    local elapsed = now - (self:GetStateStart() or now)
    local yaw     = self:GetAimYaw()

    -- Track struggle bumps when chewing!
    local seq = self:GetBumpSeq() or 0
    if seq ~= self.SeenBumpSeq then
        self.SeenBumpSeq = seq
        local hz = math.Clamp(self:GetLastBumpZone() or 1, 1, 6)
        local hc = BUMP_DIRS[hz] or BUMP_DIRS[1]
        local lz = OPPOSITE_KICK_ZONE[hz] or 4
        local lc = BUMP_DIRS[lz] or BUMP_DIRS[4]
        self.ActiveBumps[#self.ActiveBumps + 1] = {
            dir = hc.dir, push = hc.push, radius = hc.radius, born = now, life = 0.48,
        }
        self.ActiveBumps[#self.ActiveBumps + 1] = {
            dir = lc.dir, push = lc.push, radius = lc.radius, born = now + 0.04, life = 0.52,
        }
    end
    for i = #self.ActiveBumps, 1, -1 do
        if (now - self.ActiveBumps[i].born) >= self.ActiveBumps[i].life then
            table.remove(self.ActiveBumps, i)
        end
    end

    if now >= (self.NextLightCheck or 0) then
        self.NextLightCheck = now + 0.18
        local lc = render.GetLightColor(pos + Vector(0, 0, 12))
        self.CachedAmbLum = math.Clamp(math.max(lc.x, lc.y, lc.z) * 1.35 + 0.36, 0.44, 1.14)
    end

    local drawPos    = Vector(pos.x, pos.y, pos.z)
    local headPitch  = -88.0  -- Default: MOUTH ALWAYS FACING STRAIGHT UP TOWARD THE SKY!
    local headRoll   = 0.0
    local mode       = "normal"
    local chewPulse  = 0
    local extraScale = 1.0
    local lenScale, wideScale

    if st == HSTATE_WINDUP then
        -- Mouth facing sky OPENS SUPER WIDE right before launching!
        local wt = math.Clamp(elapsed / 0.42, 0, 1)
        drawPos.z = drawPos.z - math.sin(wt * math.pi) * 6.0
        headPitch = -88.0
        mode      = (wt >= 0.22) and "blanket" or "normal"
    elseif st == HSTATE_AIR_LUNGE then
        -- Wide open & flattened like a big blanket flipping downward to catch the target!
        local lt = math.Clamp(elapsed / 0.22, 0, 1)
        headPitch = Lerp(lt, -60.0, 86.0)
        mode      = "blanket"
    elseif st == HSTATE_ROLL_TWICE then
        -- ROLLS TWO FULL 360-DEGREE TUMBLES (720°) across the floor before chewing!
        local rf = math.Clamp(elapsed / ROLL_DURATION, 0, 1)
        headPitch = -88.0 + rf * 720.0
        headRoll  = math.sin(rf * math.pi * 4.0) * 16.0
        mode      = "closed"
    elseif st == HSTATE_UPSIDE_CHEW then
        -- Sits upright, mouth shut and to the sky: squat dome <-> tall teardrop, quick
        local s = 0.5 - 0.5 * math.cos(elapsed * math.pi * 2 / CHEW_BEAT)
        lenScale, wideScale = Lerp(s, 0.62, 1.45), Lerp(s, 1.45, 0.80)
        drawPos.z = drawPos.z - SIT_DEPTH + 29.5 * lenScale
        if now < (self:GetFlinchEnd() or 0) then
            drawPos.x = drawPos.x + math.Rand(-4.5, 4.5)
            drawPos.y = drawPos.y + math.Rand(-4.5, 4.5)
        end
        mode = "closed"
    elseif st == HSTATE_SPIT_UP then
        -- swells flat and wide, squeezes up tall, pops the victim out the top
        if elapsed < 0.45 then
            local t = math.Clamp(elapsed / 0.45, 0, 1)
            t = t * t * (3 - 2 * t)
            lenScale, wideScale = Lerp(t, 1.0, 0.55), Lerp(t, 1.1, 1.68)
            mode = "closed"
        elseif elapsed < SPIT_WINDUP then
            local t = (elapsed - 0.45) / (SPIT_WINDUP - 0.45)
            lenScale, wideScale = Lerp(t, 0.55, 1.55), Lerp(t, 1.68, 0.72)
            mode = "closed"
        else
            mode = "spit"
        end
        if lenScale then drawPos.z = drawPos.z - SIT_DEPTH + 29.5 * lenScale end
        headPitch = -86.0
    elseif st == HSTATE_HOP_BACK or st == HSTATE_HOP_CHASE then
        -- Bounces on its rear bump with MOUTH ALWAYS FACING THE SKY (-88°)!
        headPitch = -88.0 + math.sin(now * 14.0) * 10.0
        headRoll  = math.sin(now * 11.0) * 12.0
        mode      = "normal"
    elseif st == HSTATE_RECOVER then
        -- Lands back upright on its rear bump facing the sky!
        local rt = math.Clamp(elapsed / 0.35, 0, 1)
        headPitch = Lerp(rt, 45.0, -88.0)
        mode      = (rt < 0.25) and "blanket" or "normal"
    elseif st == HSTATE_IDLE_HUNT then
        -- Resting / bouncing lightly on its little rear bump, MOUTH ALWAYS FACING THE SKY!
        local bob = math.abs(math.sin(now * 4.2 + self:EntIndex()))
        drawPos.z = drawPos.z + bob * 5.5
        headPitch = -88.0 + math.sin(now * 3.0) * 6.0
        headRoll  = math.sin(now * 2.4 + self:EntIndex()) * 7.0
        mode      = "normal"
    elseif st == HSTATE_DEAD then
        local dt = math.Clamp(elapsed / 0.65, 0, 1)
        extraScale = math.Clamp(1.0 - math.max(0, elapsed - 1.35) / 0.95, 0.05, 1.0)
        headPitch = Lerp(dt, -88.0, 22.0)
        headRoll  = Lerp(dt, 0, 58.0)
        drawPos.z = drawPos.z - (1.0 - extraScale) * 12.0
        mode      = "closed"
    end

    -- the trapped player's camera stays put while the pod pumps up and down
    self.LastHeadPos = lenScale and pos or drawPos
    self.LastAimYaw  = yaw

    local headAng = Angle(headPitch, yaw, headRoll)
    TBMG_FIREBABA_RENDER.DrawHead(drawPos, headAng, mode, chewPulse, self.CachedAmbLum, self.ActiveBumps, now, false, extraScale, lenScale, wideScale)
end

function ENT:DrawTranslucent()
    local st = self:GetHeadState()
    local spray = self.EmberSpray
    local now = CurTime()
    local popped = st == HSTATE_SPIT_UP and (now - (self:GetStateStart() or now)) >= SPIT_WINDUP
    if not popped and #spray == 0 then
        self.WasSpitting = false
        return
    end
    local hp = self.LastHeadPos or self:GetPos()

    if popped and not self.WasSpitting then
        for _ = 1, 24 do
            spray[#spray + 1] = {
                px = hp.x + math.Rand(-12, 12),
                py = hp.y + math.Rand(-12, 12),
                pz = hp.z + 24,
                vx = math.Rand(-150, 150),
                vy = math.Rand(-150, 150),
                vz = math.Rand(180, 400),
                born = now,
                life = math.Rand(0.55, 1.05),
                size = math.Rand(5.0, 12.5),
                light = math.random() < 0.35,
            }
        end
    end
    self.WasSpitting = popped

    if #spray == 0 then return end
    render.SetMaterial(BlobMat)
    for i = #spray, 1, -1 do
        local s = spray[i]
        local age = now - s.born
        if age >= s.life then
            table.remove(spray, i)
        else
            TMP_VEC:SetUnpacked(s.px + s.vx * age, s.py + s.vy * age, s.pz + s.vz * age - 240 * age * age)
            if s.light then
                TMP_COLOR.r, TMP_COLOR.g, TMP_COLOR.b = 196, 255, 110
            else
                TMP_COLOR.r, TMP_COLOR.g, TMP_COLOR.b = 110, 214, 48
            end
            TMP_COLOR.a = math.Clamp((1 - age / s.life) * 400, 0, 245)
            render.DrawSprite(TMP_VEC, s.size, s.size, TMP_COLOR)
        end
    end
end
