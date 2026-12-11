include("shared.lua")

-- ============================================================================
-- CIVILIAN GOBBLER — Client Procedural Animations, Giant-Head Bite,
--                    Zero-Clip Head Shrink + Custom Pushing-Against-NPC Anim!
-- ============================================================================

local WhiteMat  = Material("models/debug/debugwhite")
local BITE_TOTAL_SEC = 0.72

local PLAYER_STRUGGLE_BONES = {
    "ValveBiped.Bip01_Head1",
    "ValveBiped.Bip01_Spine",
    "ValveBiped.Bip01_Spine1",
    "ValveBiped.Bip01_Spine2",
    "ValveBiped.Bip01_L_Clavicle",
    "ValveBiped.Bip01_R_Clavicle",
    "ValveBiped.Bip01_L_UpperArm",
    "ValveBiped.Bip01_R_UpperArm",
    "ValveBiped.Bip01_L_Forearm",
    "ValveBiped.Bip01_R_Forearm",
    "ValveBiped.Bip01_L_Hand",
    "ValveBiped.Bip01_R_Hand",
}

local GobblerBoneApplied = {} -- [ply] = true (tracks players needing clean bone reset!)

function ENT:Initialize()
    self:SetRenderBounds(Vector(-48, -48, -8), Vector(48, 48, 128))
    self.HeadScaleCur = 1.0
    self.MouthProp    = nil
end

function ENT:OnRemove()
    if IsValid(self.MouthProp) then self.MouthProp:Remove() end
end

local function SetBoneAng(ent, name, ang)
    local b = ent:LookupBone(name)
    if b and b >= 0 then ent:ManipulateBoneAngles(b, ang) end
end

local function SetBoneScale(ent, name, vec)
    local b = ent:LookupBone(name)
    if b and b >= 0 then ent:ManipulateBoneScale(b, vec) end
end

local function ResetAllPlayerStruggleBones(ply)
    if not IsValid(ply) then return end
    for _, bName in ipairs(PLAYER_STRUGGLE_BONES) do
        local b = ply:LookupBone(bName)
        if b and b >= 0 then
            ply:ManipulateBoneScale(b, Vector(1, 1, 1))
            ply:ManipulateBoneAngles(b, Angle(0, 0, 0))
            ply:ManipulateBonePosition(b, Vector(0, 0, 0))
        end
    end
end

function ENT:EnsureMouthProp()
    if not IsValid(self.MouthProp) then
        self.MouthProp = ClientsideModel("models/hunter/misc/sphere025x025.mdl", RENDERGROUP_OPAQUE)
        if IsValid(self.MouthProp) then
            self.MouthProp:SetNoDraw(true)
            self.MouthProp:SetMaterial("models/debug/debugwhite")
        end
    end
end

function ENT:Draw()
    local now = CurTime()
    local dt  = FrameTime()

    local grabbedPly = self:GetGrabbedPlayer()
    local isGrabbing = IsValid(grabbedPly)
    local biteStart  = self:GetBiteAnimStart() or 0
    local biteAge    = now - biteStart
    local isBiting   = (biteStart > 0 and biteAge >= 0 and biteAge < BITE_TOTAL_SEC)
    local pushing    = now < (self:GetPushBurstUntil() or 0)
    local flinching  = now < (self:GetFlinchEnd() or 0)
    local belly      = self:GetBellyFullness() or 0

    -- 1. Compute Civilian Gobbler Head Scale (Normal = 1.0 | Grab Gulp = ~2.25 | Giant-Head Bite = ~3.95 -> back to 1.0!)
    local targetHeadScale = 1.0
    local mouthOpenAmt    = 0.0
    local leanPitch       = 0.0

    if isBiting then
        -- Sudden GIANT HEAD inflation (0..0.22s), dramatic chomp snap (0.22..0.34s), fast shrink back to 1.0 (0.34..0.72s)!
        if biteAge < 0.22 then
            local t = biteAge / 0.22
            local easeOut = 1 - (1 - t) * (1 - t)
            targetHeadScale = Lerp(easeOut, 1.0, 3.95)
            mouthOpenAmt    = easeOut
            leanPitch       = Lerp(easeOut, 0, 26)
        elseif biteAge < 0.34 then
            local t = (biteAge - 0.22) / 0.12
            targetHeadScale = Lerp(t, 3.95, 3.55)
            mouthOpenAmt    = 1.0 - t -- Snaps jaws shut on bite!
            leanPitch       = 30
        else
            local t = math.Clamp((biteAge - 0.34) / (BITE_TOTAL_SEC - 0.34), 0, 1)
            local easeIn = t * t
            targetHeadScale = Lerp(easeIn, 3.55, 1.0)
            mouthOpenAmt    = 0.0
            leanPitch       = Lerp(t, 24, 0)
        end
    elseif isGrabbing then
        local elapsed = math.max(0, now - (self:GetGrabStartTime() or now))
        local dur     = math.max(0.5, self:GetGrabDuration() or 6.5)
        local prog    = math.Clamp(elapsed / dur, 0, 1)
        targetHeadScale = Lerp(prog, 2.05, 2.55) + math.sin(now * 14) * 0.10
        mouthOpenAmt    = 0.85 + 0.15 * math.sin(now * 16)
        leanPitch       = pushing and -10 or Lerp(prog, 14, 24)
    elseif self:GetIsChasing() then
        targetHeadScale = 1.08 + 0.06 * math.sin(now * 10)
        leanPitch       = 8
    end

    self.HeadScaleCur = Lerp(math.min(1, dt * 22), self.HeadScaleCur or 1.0, targetHeadScale)
    SetBoneScale(self, "ValveBiped.Bip01_Head1", Vector(self.HeadScaleCur, self.HeadScaleCur, self.HeadScaleCur))

    -- 2. Swollen Belly Bulge when holding swallowed victims!
    if belly > 0.01 then
        local pulse = 1.0 + math.sin(now * 4.5) * 0.05
        local sx = 1.0 + belly * 0.45
        local sy = (1.0 + belly * 1.15) * pulse
        local sz = (1.0 + belly * 0.95) * pulse
        SetBoneScale(self, "ValveBiped.Bip01_Spine",  Vector(sx, sy, sz))
        SetBoneScale(self, "ValveBiped.Bip01_Spine1", Vector(1.0 + belly * 0.25, 1.0 + belly * 0.85, 1.0 + belly * 0.72))
    else
        SetBoneScale(self, "ValveBiped.Bip01_Spine",  Vector(1, 1, 1))
        SetBoneScale(self, "ValveBiped.Bip01_Spine1", Vector(1, 1, 1))
    end

    -- 3. Gobbler Upper-Body & Grasping Arms Procedural Animation!
    local flinchBack = flinching and -14 or 0
    SetBoneAng(self, "ValveBiped.Bip01_Spine2", Angle(0, leanPitch + flinchBack, 0))

    if isGrabbing then
        local pullWave = math.sin(now * 15) * 8
        local pushRecoil = pushing and -18 or 0
        SetBoneAng(self, "ValveBiped.Bip01_L_UpperArm", Angle( 22, -62 + pushRecoil + pullWave, -24))
        SetBoneAng(self, "ValveBiped.Bip01_R_UpperArm", Angle(-22, -62 + pushRecoil - pullWave,  24))
        SetBoneAng(self, "ValveBiped.Bip01_L_Forearm",  Angle( 0, -48 - pullWave * 0.5, 0))
        SetBoneAng(self, "ValveBiped.Bip01_R_Forearm",  Angle( 0, -48 + pullWave * 0.5, 0))
    elseif isBiting then
        SetBoneAng(self, "ValveBiped.Bip01_L_UpperArm", Angle( 18, -58, -18))
        SetBoneAng(self, "ValveBiped.Bip01_R_UpperArm", Angle(-18, -58,  18))
        SetBoneAng(self, "ValveBiped.Bip01_L_Forearm",  Angle( 0, -34, 0))
        SetBoneAng(self, "ValveBiped.Bip01_R_Forearm",  Angle( 0, -34, 0))
    elseif self:GetIsChasing() then
        -- Hungry arms reaching forward while sprinting!
        local reach = math.sin(now * 12) * 10
        SetBoneAng(self, "ValveBiped.Bip01_L_UpperArm", Angle( 12, -52 + reach, -12))
        SetBoneAng(self, "ValveBiped.Bip01_R_UpperArm", Angle(-12, -52 - reach,  12))
        SetBoneAng(self, "ValveBiped.Bip01_L_Forearm",  Angle( 0, -28, 0))
        SetBoneAng(self, "ValveBiped.Bip01_R_Forearm",  Angle( 0, -28, 0))
    else
        SetBoneAng(self, "ValveBiped.Bip01_L_UpperArm", Angle(0, 0, 0))
        SetBoneAng(self, "ValveBiped.Bip01_R_UpperArm", Angle(0, 0, 0))
        SetBoneAng(self, "ValveBiped.Bip01_L_Forearm",  Angle(0, 0, 0))
        SetBoneAng(self, "ValveBiped.Bip01_R_Forearm",  Angle(0, 0, 0))
    end

    self:DrawModel()

    -- 4. Cavernous Open Mouth Cavity Overlay right on Gobbler's face during Grab or Giant-Head Bite!
    --    (HL2 `ValveBiped.Bip01_Head1` verified axes: +X = up, -Y = front face, +Y = back!)
    if mouthOpenAmt > 0.08 then
        self:EnsureMouthProp()
        local headIdx = self:LookupBone("ValveBiped.Bip01_Head1")
        if headIdx and headIdx >= 0 and IsValid(self.MouthProp) then
            local hMat = self:GetBoneMatrix(headIdx)
            if hMat then
                local hPos = hMat:GetTranslation()
                local hAng = hMat:GetAngles()
                local hUp    = hAng:Forward()   -- +X = top of head
                local hFront = -hAng:Right()    -- -Y = front face
                local sc = self.HeadScaleCur

                local mouthCenter = hPos + hFront * (4.3 * sc) + hUp * (1.2 * sc)
                local mouthAng    = hFront:Angle()

                -- Outer fleshy lips rim
                local rimM = Matrix()
                rimM:Scale(Vector(0.28 * sc, 0.72 * sc * mouthOpenAmt, 0.86 * sc * mouthOpenAmt))
                self.MouthProp:SetPos(mouthCenter)
                self.MouthProp:SetAngles(mouthAng)
                self.MouthProp:EnableMatrix("RenderMultiply", rimM)
                render.MaterialOverride(WhiteMat)
                render.SetColorModulation(0.58, 0.14, 0.16)
                self.MouthProp:DrawModel()

                -- Deep dark gullet interior
                local pitM = Matrix()
                pitM:Scale(Vector(0.22 * sc, 0.56 * sc * mouthOpenAmt, 0.70 * sc * mouthOpenAmt))
                self.MouthProp:SetPos(mouthCenter + hFront * (0.45 * sc))
                self.MouthProp:SetAngles(mouthAng)
                self.MouthProp:EnableMatrix("RenderMultiply", pitM)
                render.SetColorModulation(0.08, 0.02, 0.03)
                self.MouthProp:DrawModel()

                render.SetColorModulation(1, 1, 1)
                render.MaterialOverride(nil)
            end
        end
    end
end

-- ============================================================================
-- CUSTOM FULL-SIZE PLAYER PUSHING-AGAINST-NPC ANIMATION + SHRUNK HEAD (ZERO CLIP!)
-- ============================================================================

hook.Add("PrePlayerDraw", "TBMG_GobblerPlayerPushAnim", function(ply)
    if not IsValid(ply) then return end
    local grabbed = ply:GetNWBool("TBMG_GobblerGrabbed", false)
    local grabber = grabbed and ply:GetNWEntity("TBMG_GobblerGrabber", NULL) or NULL

    if grabbed and IsValid(grabber) then
        GobblerBoneApplied[ply] = true
        local now      = CurTime()
        local pushing  = now < (grabber:GetPushBurstUntil() or 0)
        local pushWave = math.sin(now * 20)
        local thrust   = pushing and 18 or (pushWave * 9)

        -- 1. Shrink grabbed player's head TINY (`0.06`) so it NEVER clips/phases through the Gobbler!
        SetBoneScale(ply, "ValveBiped.Bip01_Head1", Vector(0.06, 0.06, 0.06))

        -- 2. Custom Full-Size Pushing-Against-NPC Animation:
        --    Torso leans back straining away while both arms & palms shove hard against the Gobbler!
        SetBoneAng(ply, "ValveBiped.Bip01_Spine",  Angle(0, -10 - (pushing and 7 or 0), pushWave * 3))
        SetBoneAng(ply, "ValveBiped.Bip01_Spine1", Angle(0, -12 - (pushing and 6 or 0), -pushWave * 2))
        SetBoneAng(ply, "ValveBiped.Bip01_Spine2", Angle(0, -8  + thrust * 0.25, pushWave * 4))

        SetBoneAng(ply, "ValveBiped.Bip01_L_Clavicle", Angle( 8, 12,  6))
        SetBoneAng(ply, "ValveBiped.Bip01_R_Clavicle", Angle(-8, 12, -6))

        -- Arms raised forward shoving both hands straight into the Gobbler's chest/shoulders!
        SetBoneAng(ply, "ValveBiped.Bip01_L_UpperArm", Angle( 24, -74 - thrust * 0.65, -26))
        SetBoneAng(ply, "ValveBiped.Bip01_R_UpperArm", Angle(-24, -74 - thrust * 0.65,  26))
        SetBoneAng(ply, "ValveBiped.Bip01_L_Forearm",  Angle( 0,  -36 + thrust * 0.95,  14))
        SetBoneAng(ply, "ValveBiped.Bip01_R_Forearm",  Angle( 0,  -36 + thrust * 0.95, -14))
        -- Wrists flexed back so open palms press flat against the Gobbler!
        SetBoneAng(ply, "ValveBiped.Bip01_L_Hand",     Angle( 0,  -42, 0))
        SetBoneAng(ply, "ValveBiped.Bip01_R_Hand",     Angle( 0,  -42, 0))
    elseif GobblerBoneApplied[ply] then
        GobblerBoneApplied[ply] = nil
        ResetAllPlayerStruggleBones(ply)
    end
end)

-- Periodic client safety cleanup (handles players leaving PVS or respawning!)
hook.Add("Think", "TBMG_GobblerBoneCleanupGuard", function()
    for ply, _ in pairs(GobblerBoneApplied) do
        if not IsValid(ply) then
            GobblerBoneApplied[ply] = nil
        elseif not ply:GetNWBool("TBMG_GobblerGrabbed", false) or not IsValid(ply:GetNWEntity("TBMG_GobblerGrabber", NULL)) then
            GobblerBoneApplied[ply] = nil
            ResetAllPlayerStruggleBones(ply)
        end
    end
end)

-- Cinematic Side-Angle Struggle Camera during Grab so the player clearly sees
-- their full-size character pushing against the Civilian Gobbler with zero clipping!
hook.Add("CalcView", "TBMG_GobblerStruggleCam", function(ply, origin, angles, fov)
    if not IsValid(ply) or not ply:Alive() or not ply:GetNWBool("TBMG_GobblerGrabbed", false) then return end
    local grabber = ply:GetNWEntity("TBMG_GobblerGrabber", NULL)
    if not IsValid(grabber) then return end

    local mid    = (ply:GetPos() + grabber:GetPos()) * 0.5 + Vector(0, 0, 48)
    local toGob  = (grabber:GetPos() - ply:GetPos())
    toGob.z = 0
    if toGob:LengthSqr() < 1 then toGob = Vector(1, 0, 0) else toGob:Normalize() end
    local side   = Vector(-toGob.y, toGob.x, 0)

    local camGoal = mid + side * 88 - toGob * 28 + Vector(0, 0, 12)
    local tr = util.TraceHull({
        start  = mid,
        endpos = camGoal,
        mins   = Vector(-6, -6, -6),
        maxs   = Vector( 6,  6,  6),
        filter = { ply, grabber },
        mask   = MASK_SOLID_BRUSHONLY,
    })
    local camPos = tr.Hit and (tr.HitPos + tr.HitNormal * 8) or camGoal
    local camAng = (mid - camPos):Angle()

    return {
        origin     = camPos,
        angles     = camAng,
        fov        = fov,
        drawviewer = true,
    }
end)

hook.Add("ShouldDrawLocalPlayer", "TBMG_GobblerDrawLocalPly", function(ply)
    if IsValid(ply) and ply:Alive() and ply:GetNWBool("TBMG_GobblerGrabbed", false) then
        return true
    end
end)

-- Struggle HUD Overlay (Escape Progress + Swallow Countdown!)
hook.Add("HUDPaint", "TBMG_CivilianGobblerGrabHUD", function()
    if BARNACLE_GIANT and BARNACLE_GIANT.ShowEscapeHints and not BARNACLE_GIANT.ShowEscapeHints() then return end
    local lp = LocalPlayer()
    if not IsValid(lp) or not lp:Alive() or not lp:GetNWBool("TBMG_GobblerGrabbed", false) then return end
    local grabber = lp:GetNWEntity("TBMG_GobblerGrabber", NULL)
    if not IsValid(grabber) then return end

    local prog = grabber:GetGrabStruggle() or 0
    local need = math.max(1, grabber:GetGrabNeeded() or 12)
    local escFrac = math.Clamp(prog / need, 0, 1)

    local elapsed = math.max(0, CurTime() - (grabber:GetGrabStartTime() or CurTime()))
    local dur     = math.max(0.5, grabber:GetGrabDuration() or 6.5)
    local timeLeftFrac = math.Clamp(1.0 - (elapsed / dur), 0, 1)

    local sw, sh = ScrW(), ScrH()
    local pulse  = 0.5 + 0.5 * math.sin(CurTime() * 14)

    surface.SetDrawColor(215, 72, 28, math.floor(38 + pulse * 44))
    surface.DrawRect(0, 0, sw, 16)
    surface.DrawRect(0, sh - 16, sw, 16)
    surface.DrawRect(0, 16, 16, sh - 32)
    surface.DrawRect(sw - 16, 16, 16, sh - 32)

    local bw, bh = 440, 22
    local bx, by = math.floor((sw - bw) * 0.5), math.floor(sh * 0.77)
    draw.RoundedBox(8, bx - 16, by - 44, bw + 32, bh + 72, Color(18, 12, 14, 220))
    draw.SimpleText("PUSH BACK! MASH [CLICK] / [E] / [SPACE] TO ESCAPE!", "DermaDefaultBold", sw * 0.5, by - 24, Color(255, 165 + math.floor(pulse * 85), 95), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

    -- Escape push-back progress bar
    draw.RoundedBox(5, bx, by, bw, bh, Color(42, 24, 24, 235))
    if escFrac > 0 then
        draw.RoundedBox(5, bx + 2, by + 2, math.floor((bw - 4) * escFrac), bh - 4, Color(88 + math.floor((1 - escFrac) * 140), 215, 92, 245))
    end
    draw.SimpleText(string.format("PUSH BACK PROGRESS: %d / %d", prog, need), "DermaDefaultBold", sw * 0.5, by + bh * 0.5, Color(255, 255, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

    -- Time remaining before swallowed whole
    local ty = by + bh + 8
    draw.RoundedBox(4, bx, ty, bw, 12, Color(38, 16, 18, 235))
    if timeLeftFrac > 0 then
        draw.RoundedBox(4, bx + 2, ty + 2, math.floor((bw - 4) * timeLeftFrac), 8, Color(235, 65 + math.floor(timeLeftFrac * 120), 45, 240))
    end
end)
