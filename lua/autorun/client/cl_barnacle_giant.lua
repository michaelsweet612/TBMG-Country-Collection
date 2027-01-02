--[[===========================================================================
    Plant Barnacle — Client Authentic Half-Life 2 Side Hint UI, Heartbeat, &
    Hold-C Context Menu Settings
    ---------------------------------------------------------------------------
    Handles:
      1. Authentic Half-Life 2 HUD Hint on the side of the screen (amber-gold
         HL2 typography, [MOUSE1] keycap + "PUNCH TO ESCAPE", NO punch count
         numbers, NO progress bar, NO weird screen filter!)
      2. Organic muffled heartbeat pulse inside the stomach that speeds up as
         you get closer to forcing it to gag you out
      3. HL2-styled "You have been digested by the Barnacle" death notice
         (clears automatically the instant you respawn)
      4. Hold 'C' Context Menu icon ("Barnacle Settings") + Q Utilities panel
===========================================================================--]]

if not CLIENT then return end

BARNACLE_GIANT = BARNACLE_GIANT or {}

-- (All Barnacle toggles & sliders now live inside the unified Hold-C "TBMG Settings" window in cl_mcpd_police.lua!)

-- ============================================================================
-- AUTHENTIC HALF-LIFE 2 HUD FONTS & STATE
-- ============================================================================

surface.CreateFont("Barnacle_HL2HintKey", {
    font      = "Verdana",
    size      = 15,
    weight    = 800,
    antialias = true,
})

surface.CreateFont("Barnacle_HL2HintText", {
    font      = "Verdana",
    size      = 17,
    weight    = 700,
    antialias = true,
})

surface.CreateFont("Barnacle_HL2Digested", {
    font      = "Verdana",
    size      = 32,
    weight    = 700,
    antialias = true,
})

surface.CreateFont("Barnacle_HL2DigestedSub", {
    font      = "Verdana",
    size      = 15,
    weight    = 600,
    antialias = true,
})

local EatenState = {
    isEaten       = false,
    isChewing     = false,
    struggleFrac  = 0,
    stomach       = NULL,
    isSand        = false,
    atTopZone     = true,
    eatenSince    = 0,
    nextHeartbeat = 0,
}

local DigestedDeath     = false
local DigestedWasSand   = false
local DigestedBy      = ""

-- ============================================================================
-- NETWORK RECEIVERS
-- ============================================================================

local HeartbeatPatch = nil

local function StopHeartbeatSound()
    if HeartbeatPatch then
        HeartbeatPatch:Stop()
        HeartbeatPatch = nil
    end
    local lp = LocalPlayer()
    if IsValid(lp) then
        lp:StopSound("player/heartbeat1.wav")
        lp:StopSound("ambient/levels/canals/toxic_slime_loop1.wav")
    end
end

net.Receive("BarnacleGiant_State", function()
    local wasEaten = EatenState.isEaten
    EatenState.isEaten      = net.ReadBool()
    EatenState.isChewing    = net.ReadBool()
    EatenState.struggleFrac = net.ReadFloat()
    EatenState.stomach      = net.ReadEntity()
    EatenState.isSand       = net.ReadBool()
    EatenState.atTopZone    = net.ReadBool()

    if EatenState.isEaten and not wasEaten then
        EatenState.eatenSince = CurTime()
    elseif not EatenState.isEaten then
        -- Immediately kill the looping heartbeat & acid sound on escape / spit-out!
        StopHeartbeatSound()
    end
end)

net.Receive("BarnacleGiant_ChewPulse", function()
    if IsValid(LocalPlayer()) then
        util.ScreenShake(LocalPlayer():GetPos(), 6.0, 8.0, 0.72, 256)
    end
end)

net.Receive("BarnacleGiant_Digested", function()
    DigestedDeath   = net.ReadBool()
    DigestedWasSand = net.ReadBool()
    DigestedBy      = net.ReadString()
    if DigestedDeath then
        EatenState.isEaten   = false
        EatenState.isChewing = false
        StopHeartbeatSound()
    end
end)

-- Native Closed Captions ONLY for real audio/SFX (NEVER prints SFX into chat!)
net.Receive("BarnacleGiant_Caption", function()
    local text  = net.ReadString()
    local dur   = net.ReadFloat()
    local color = net.ReadString()
    if not text or text == "" then return end
    if BARNACLE_GIANT and BARNACLE_GIANT.ShowCreatureCaptions and not BARNACLE_GIANT.ShowCreatureCaptions() then return end

    if gui and gui.AddCaption then
        local col = (color and color ~= "") and color or "175,235,140"
        gui.AddCaption(string.format("<clr:%s>%s", col, text), math.Clamp(dur or 2.5, 1.2, 6.0), false)
    end
end)

-- ============================================================================
-- ORGANIC INTERNAL HEARTBEAT PULSE (STOPPABLE CSoundPatch — NEVER STICKS!)
-- ============================================================================

hook.Add("Think", "BarnacleGiant_StomachHeartbeat", function()
    local lp = LocalPlayer()
    if not IsValid(lp) then
        StopHeartbeatSound()
        return
    end

    if lp:Alive() and DigestedDeath then
        DigestedDeath = false
    end

    if not EatenState.isEaten or not lp:Alive() or not lp:GetNWBool("BG_Swallowed", false) then
        if HeartbeatPatch then
            StopHeartbeatSound()
        end
        return
    end

    -- Use a proper stoppable CSoundPatch (`CreateSound`) instead of `surface.PlaySound`
    -- because HL2's `player/heartbeat1.wav` has an embedded WAV loop cue that never stops on surface.PlaySound!
    local frac = math.Clamp(EatenState.struggleFrac or 0, 0, 1)
    local targetVol   = Lerp(frac, 0.55, 0.95)
    local targetPitch = math.Round(Lerp(frac, 88, 134))

    if not HeartbeatPatch then
        HeartbeatPatch = CreateSound(lp, "player/heartbeat1.wav")
        if HeartbeatPatch then
            HeartbeatPatch:PlayEx(targetVol, targetPitch)
        end
        if gui and gui.AddCaption and (not BARNACLE_GIANT or not BARNACLE_GIANT.ShowCreatureCaptions or BARNACLE_GIANT.ShowCreatureCaptions()) then
            gui.AddCaption("<clr:255,165,165>[Heartbeat pounding]", 2.4, false)
            EatenState.nextHeartbeatCaption = CurTime() + 6.5
        end
    elseif not HeartbeatPatch:IsPlaying() then
        HeartbeatPatch:PlayEx(targetVol, targetPitch)
    else
        HeartbeatPatch:ChangeVolume(targetVol, 0.15)
        HeartbeatPatch:ChangePitch(targetPitch, 0.15)
        if frac >= 0.65 and CurTime() >= (EatenState.nextHeartbeatCaption or 0) and gui and gui.AddCaption
            and (not BARNACLE_GIANT or not BARNACLE_GIANT.ShowCreatureCaptions or BARNACLE_GIANT.ShowCreatureCaptions())
        then
            gui.AddCaption("<clr:255,140,140>[Heartbeat racing]", 2.2, false)
            EatenState.nextHeartbeatCaption = CurTime() + 7.5
        end
    end
end)

-- ============================================================================
-- AUTHENTIC HALF-LIFE 2 SIDE HINT UI & DIGESTED DEATH NOTICE
-- ============================================================================

hook.Add("HUDPaint", "BarnacleGiant_HL2SideHintAndDeath", function()
    local lp = LocalPlayer()
    if not IsValid(lp) then return end

    if lp:Alive() and DigestedDeath then
        DigestedDeath = false
    end

    local sw, sh = ScrW(), ScrH()
    local now = CurTime()

    -- 1. HL2-styled Digestion Death Notice (clears automatically on respawn!)
    if DigestedDeath and not lp:Alive() then
        local text = "You have been digested by " .. ((DigestedBy and DigestedBy ~= "") and DigestedBy or "the Barnacle")
        surface.SetFont("Barnacle_HL2Digested")
        local tw = surface.GetTextSize(text)
        local boxW = math.max(tw + 64, 480)
        local boxH = 92
        local boxX = (sw - boxW) * 0.5
        local boxY = sh * 0.38

        draw.RoundedBox(6, boxX, boxY, boxW, boxH, Color(0, 0, 0, 175))

        draw.SimpleText(
            text,
            "Barnacle_HL2Digested",
            sw * 0.5,
            boxY + 36,
            Color(255, 220, 60, 245),
            TEXT_ALIGN_CENTER,
            TEXT_ALIGN_CENTER
        )
        draw.SimpleText(
            "Respawn to continue",
            "Barnacle_HL2DigestedSub",
            sw * 0.5,
            boxY + 68,
            Color(255, 220, 60, 155),
            TEXT_ALIGN_CENTER,
            TEXT_ALIGN_CENTER
        )
        return
    end

    -- 2. Authentic Half-Life 2 Side Hint (toggleable via Information -> Show Escape Prompts!)
    if not EatenState.isEaten or not lp:Alive() then return end
    if BARNACLE_GIANT and BARNACLE_GIANT.ShowEscapeHints and not BARNACLE_GIANT.ShowEscapeHints() then return end

    local fadeIn = math.Clamp((now - (EatenState.eatenSince or now)) / 0.45, 0, 1)
    local pulse = 0.72 + 0.28 * math.sin(now * 4.5)

    local bindName, hintText
    if EatenState.isSand and not EatenState.atTopZone then
        bindName = string.upper(input.LookupBinding("+jump") or "SPACE")
        hintText = "JUMP UP TO THE TOP"
    else
        bindName = string.upper(input.LookupBinding("+attack") or "MOUSE1")
        hintText = EatenState.isSand and "PUNCH TO ESCAPE" or "STRUGGLE / PUNCH TO ESCAPE"
    end
    surface.SetFont("Barnacle_HL2HintKey")
    local keyW = math.max(56, surface.GetTextSize(bindName) + 18)
    surface.SetFont("Barnacle_HL2HintText")
    local txtW = surface.GetTextSize(hintText)

    local padX = 14
    local boxW = padX + keyW + 12 + txtW + padX
    local boxH = 44
    local boxX = sw - boxW - 28
    local boxY = sh * 0.56

    -- Classic HL2 translucent dark rounded HUD box
    draw.RoundedBox(6, boxX, boxY, boxW, boxH, Color(0, 0, 0, math.floor(140 * fadeIn)))

    -- Classic HL2 amber keycap outline on the left of the hint
    local keyX = boxX + padX
    local keyY = boxY + 9
    local keyH = 26
    local amberA = math.floor(235 * fadeIn * pulse)
    draw.RoundedBox(4, keyX, keyY, keyW, keyH, Color(255, 200, 30, math.floor(35 * fadeIn)))
    surface.SetDrawColor(255, 220, 60, amberA)
    surface.DrawOutlinedRect(keyX, keyY, keyW, keyH, 1)

    draw.SimpleText(
        bindName,
        "Barnacle_HL2HintKey",
        keyX + keyW * 0.5,
        keyY + keyH * 0.5,
        Color(255, 225, 80, amberA),
        TEXT_ALIGN_CENTER,
        TEXT_ALIGN_CENTER
    )

    -- Classic HL2 amber hint label right next to the keycap (ZERO punch counter!)
    draw.SimpleText(
        hintText,
        "Barnacle_HL2HintText",
        keyX + keyW + 12,
        boxY + boxH * 0.5,
        Color(255, 220, 60, math.floor(230 * fadeIn)),
        TEXT_ALIGN_LEFT,
        TEXT_ALIGN_CENTER
    )
end)

-- ============================================================================
-- HIDE SWALLOWED PLAYERS IN STOMACHS FROM ALL OUTSIDE PLAYERS
-- (Only players inside the EXACT same stomach can see each other!)
-- ============================================================================

hook.Add("PrePlayerDraw", "BarnacleGiant_HideSwallowedPlayersFromOutsiders", function(ply)
    local lp = LocalPlayer()
    if not IsValid(lp) then return end

    -- Never draw the local player's own avatar while trapped/eaten inside any creature or stomach!
    if ply == lp then
        if ply:GetNWBool("TBMG_FrogTrapped", false)
            or ply:GetNWBool("TBMG_EchidnaTrapped", false)
            or ply:GetNWBool("TBMG_BigFurryTrapped", false)
            or ply:GetNWBool("TBMG_FurryGrabbed", false)
            or ply:GetNWBool("TBMG_FireBabaTrapped", false)
            or ply:GetNWBool("TBMG_DekuTrapped", false) then
            return true
        end
        if ply:GetNWBool("TBMG_VenusTrapped", false) then
            local trap = ply:GetNWEntity("TBMG_VenusTrapEnt", NULL)
            if not (IsValid(trap) and trap.ShowsHeld and trap:ShowsHeld()) then
                return true
            end
        end
        if ply:GetNWBool("BG_Swallowed", false) and not ply:GetNWBool("TBMG_GobblerGrabbed", false) then
            return true
        end
        return
    end

    if not ply:GetNWBool("BG_Swallowed", false) then return end
    local victimStomach = ply:GetNWEntity("BG_ActiveStomach", NULL)
    if not IsValid(victimStomach) then return end

    local myStomach = lp:GetNWBool("BG_Swallowed", false) and lp:GetNWEntity("BG_ActiveStomach", NULL) or NULL
    if myStomach ~= victimStomach then
        return true
    end
end)
