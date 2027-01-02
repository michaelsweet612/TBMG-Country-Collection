--[[===========================================================================
    TBMG GTA 5-Style Car Radio (Client)
    ---------------------------------------------------------------------------
    • Only activates when the player is specifically inside a car (shuts off
      immediately on exit, death, or map shutdown).
    • Mouse Scroll Wheel ONLY switches radio stations while inside a car;
      outside a car, weapon scroll remains 100% untouched.
    • Controls inside a car:
        - Mouse Wheel Up / [E] tap    : Previous Radio Channel
        - Mouse Wheel Down / [R]      : Next Radio Channel
        - Hold [E] (0.35s)            : Exit Vehicle
    • 4 Channels (GTA 5 Radial Radio Wheel):
        1. TBMG FM        (Music + Advertisement after every 2 to 5 songs!)
        2. TBMG Interview (Dedicated live interview broadcast channel)
        3. TBMG 6 News    (Dedicated news broadcast channel)
        4. Radio Off      (Silence)
    • Live folder scan merges TBMG_RADIO_CATALOG with sound/tbmg/radio/* so
      newly added advertisements or tracks play after `tbmg_radio_reload`.
===========================================================================--]]

if not CLIENT then return end

local CV_VOLUME = CreateClientConVar("tbmg_radio_volume", "0.65", true, false, "TBMG Car Radio volume (0.0 to 1.0)", 0, 1)

local HOLD_EXIT_SECONDS = 0.35
local WHEEL_SHOW_TIME   = 3.0
local BANNER_SHOW_TIME  = 4.6

local STATIONS = {
    {
        id     = "music",
        name   = "TBMG FM",
        short  = "TBMG FM",
        freq   = "101.7 FM",
        sub    = "Music & Commercials",
        badge  = "MUSIC",
        color  = Color(46, 230, 166),
        angle  = -90, -- Top quadrant
    },
    {
        id     = "interview",
        name   = "TBMG INTERVIEW",
        short  = "INTERVIEW",
        freq   = "94.3 FM",
        sub    = "Live Talk & Interview",
        badge  = "INTERVIEW",
        color  = Color(183, 123, 255),
        angle  = 0, -- Right quadrant
    },
    {
        id     = "news",
        name   = "TBMG 6 NEWS",
        short  = "NEWS 6",
        freq   = "106.6 AM",
        sub    = "24/7 Breaking News",
        badge  = "NEWS",
        color  = Color(255, 76, 92),
        angle  = 90, -- Bottom quadrant
    },
    {
        id     = "off",
        name   = "RADIO OFF",
        short  = "OFF",
        freq   = "---",
        sub    = "Silence",
        badge  = "OFF",
        color  = Color(150, 162, 182),
        angle  = 180, -- Left quadrant
    },
}

local STATION_COUNT = #STATIONS
local OFF_IDX       = 4

-- Pre-created HUD fonts (never created inside HUDPaint)
surface.CreateFont("TBMG_Radio_Station", { font = "Roboto", size = 20, weight = 800, antialias = true })
surface.CreateFont("TBMG_Radio_Freq",    { font = "Roboto", size = 13, weight = 700, antialias = true })
surface.CreateFont("TBMG_Radio_Center",  { font = "Roboto", size = 18, weight = 800, antialias = true })
surface.CreateFont("TBMG_Radio_Track",   { font = "Roboto", size = 15, weight = 600, antialias = true })
surface.CreateFont("TBMG_Radio_Small",   { font = "Roboto", size = 13, weight = 600, antialias = true })
surface.CreateFont("TBMG_Radio_Badge",   { font = "Roboto", size = 12, weight = 900, antialias = true })

local Playlists = {
    music     = {},
    ads       = {},
    news      = {},
    interview = {},
}

local ShuffledQueues = {
    music = {},
    ads   = {},
    news  = {},
}

local RadioState = {
    InCar             = false,
    EnteredAt         = 0,
    StationIdx        = 1,
    Channel           = nil,
    PlayRequestId     = 0,
    CurrentTrack      = nil,
    IsPlayingAd       = false,
    TrackStartedAt    = 0,
    WheelUntil        = 0,
    WheelAlpha        = 0,
    BannerUntil       = 0,
    BannerAlpha       = 0,
    SongsSinceAd      = 0,
    SongsUntilAd      = math.random(2, 5),
    InterviewEpoch    = nil,
    NewsIndex         = 0,
    SavedMusicTrack   = nil,
    SavedMusicIsAd    = false,
    SavedMusicTime    = 0,
    LastSavedAt       = 0,
    ChannelFailStreak = 0,
}

-- ============================================================================
-- DYNAMIC PLAYLIST DISCOVERY (CATALOG + LIVE DISK SCAN FOR CONSTANT AD UPDATES)
-- ============================================================================

local function PrettifyFilename(fname)
    local stem = string.gsub(fname, "%.[^%.]+$", "")
    stem = string.gsub(stem, "[_%-]+", " ")
    stem = string.gsub(stem, "%s+", " ")
    stem = string.Trim(stem)
    stem = string.gsub(" " .. stem, "%W%l", string.upper):sub(2)
    return stem ~= "" and stem or fname
end

local function IsSupportedAudioExt(fname)
    local ext = string.lower(string.GetExtensionFromFilename(fname) or "")
    return ext == "mp3" or ext == "wav" or ext == "ogg"
end

local function BuildBucket(bucket)
    local list = {}
    local seen = {}
    local catalog = TBMG_RADIO_CATALOG and TBMG_RADIO_CATALOG[bucket] or nil

    if istable(catalog) then
        for _, entry in ipairs(catalog) do
            if istable(entry) and isstring(entry.file) and file.Exists(entry.file, "GAME") then
                local low = string.lower(entry.file)
                if not seen[low] then
                    seen[low] = true
                    list[#list + 1] = {
                        file     = entry.file,
                        title    = tostring(entry.title or PrettifyFilename(string.GetFileFromFilename(entry.file))),
                        duration = tonumber(entry.duration) or 0,
                    }
                end
            end
        end
    end

    -- Live scan so newly dropped ads/songs/news in sound/tbmg/radio/<bucket>/ appear automatically!
    local dir = "sound/tbmg/radio/" .. bucket .. "/"
    local files = file.Find(dir .. "*", "GAME") or {}
    table.sort(files)
    for _, fname in ipairs(files) do
        if IsSupportedAudioExt(fname) then
            local full = dir .. fname
            local low  = string.lower(full)
            if not seen[low] then
                seen[low] = true
                list[#list + 1] = {
                    file     = full,
                    title    = PrettifyFilename(fname),
                    duration = 0,
                }
            end
        end
    end

    return list
end

local function RefillShuffledQueue(bucket, lastFile)
    local src = Playlists[bucket]
    local q = {}
    if not src or #src == 0 then
        ShuffledQueues[bucket] = q
        return q
    end
    for i = 1, #src do
        q[i] = src[i]
    end
    for i = #q, 2, -1 do
        local j = math.random(1, i)
        q[i], q[j] = q[j], q[i]
    end
    -- Avoid immediate back-to-back repeat across shuffle boundaries
    if #q > 1 and lastFile and q[1].file == lastFile then
        q[1], q[#q] = q[#q], q[1]
    end
    ShuffledQueues[bucket] = q
    return q
end

local function PopNextShuffled(bucket, lastFile)
    local q = ShuffledQueues[bucket]
    if not q or #q == 0 then
        q = RefillShuffledQueue(bucket, lastFile)
    end
    if not q or #q == 0 then return nil end
    return table.remove(q, 1)
end

local function RebuildPlaylists(verbose)
    Playlists.music     = BuildBucket("music")
    Playlists.ads       = BuildBucket("ads")
    Playlists.news      = BuildBucket("news")
    Playlists.interview = BuildBucket("interview")

    ShuffledQueues.music = {}
    ShuffledQueues.ads   = {}
    ShuffledQueues.news  = {}

    if verbose then
        chat.AddText(
            Color(46, 230, 166), "[TBMG Radio] ",
            Color(235, 240, 248), string.format(
                "Reloaded radio library: %d music, %d ads, %d news, %d interview.",
                #Playlists.music, #Playlists.ads, #Playlists.news, #Playlists.interview
            )
        )
    end
end

-- ============================================================================
-- AUDIO ENGINE (STRICT SINGLE-CHANNEL BASS PLAYBACK, ZERO OVERLAP)
-- ============================================================================

local function SaveCurrentMusicProgress()
    if RadioState.StationIdx ~= 1 then return end
    if not RadioState.CurrentTrack then return end
    local pos = 0
    if IsValid(RadioState.Channel) then
        pos = RadioState.Channel:GetTime() or 0
    end
    RadioState.SavedMusicTrack = RadioState.CurrentTrack
    RadioState.SavedMusicIsAd  = RadioState.IsPlayingAd
    RadioState.SavedMusicTime  = pos
    RadioState.LastSavedAt     = CurTime()
end

local function StopAudio()
    RadioState.PlayRequestId = RadioState.PlayRequestId + 1
    if IsValid(RadioState.Channel) then
        RadioState.Channel:Stop()
    end
    RadioState.Channel = nil
end

local PlayNextForCurrentStation

local function PlayTrack(track, isAd, seekTime)
    StopAudio()
    if not RadioState.InCar or RadioState.StationIdx == OFF_IDX then return end
    if not track or not isstring(track.file) then
        RadioState.CurrentTrack = nil
        RadioState.IsPlayingAd  = false
        return
    end

    local reqId = RadioState.PlayRequestId
    RadioState.CurrentTrack   = track
    RadioState.IsPlayingAd    = (isAd == true)
    RadioState.TrackStartedAt = CurTime()
    RadioState.BannerUntil    = CurTime() + BANNER_SHOW_TIME

    sound.PlayFile(track.file, "noplay", function(chan, errId, errName)
        if reqId ~= RadioState.PlayRequestId or not RadioState.InCar or RadioState.StationIdx == OFF_IDX then
            if IsValid(chan) then chan:Stop() end
            return
        end

        if not IsValid(chan) then
            RadioState.ChannelFailStreak = (RadioState.ChannelFailStreak or 0) + 1
            if RadioState.ChannelFailStreak <= 4 then
                timer.Simple(0.35, function()
                    if reqId == RadioState.PlayRequestId and RadioState.InCar then
                        PlayNextForCurrentStation(true)
                    end
                end)
            end
            return
        end

        RadioState.ChannelFailStreak = 0
        RadioState.Channel = chan
        RadioState.TrackStartedAt = CurTime()
        local vol = math.Clamp(CV_VOLUME:GetFloat(), 0, 1)
        chan:SetVolume(vol)

        local len = chan:GetLength() or 0
        if len > 1 and track.duration <= 0 then
            track.duration = len
        end

        if seekTime and seekTime > 0.5 and len > 2 then
            local target = seekTime % len
            if target < (len - 1.5) then
                chan:SetTime(target)
            end
        end

        chan:Play()
    end)
end

PlayNextForCurrentStation = function(advancePastFinished)
    if not RadioState.InCar then
        StopAudio()
        return
    end

    local st = STATIONS[RadioState.StationIdx]
    if not st or st.id == "off" then
        StopAudio()
        RadioState.CurrentTrack = nil
        RadioState.IsPlayingAd  = false
        return
    end

    if st.id == "music" then
        -- If tuning back in (not advancing after a finished song) and we paused a recent song/ad, resume live!
        if not advancePastFinished and RadioState.SavedMusicTrack and file.Exists(RadioState.SavedMusicTrack.file, "GAME") then
            local saved = RadioState.SavedMusicTrack
            local elapsed = math.max(0, CurTime() - (RadioState.LastSavedAt or CurTime()))
            local dur = saved.duration or 0
            local resumeAt = (RadioState.SavedMusicTime or 0) + elapsed
            if dur <= 0 or resumeAt < (dur - 2.0) then
                RadioState.SavedMusicTrack = nil
                PlayTrack(saved, RadioState.SavedMusicIsAd, resumeAt)
                return
            end
            RadioState.SavedMusicTrack = nil
        end

        -- After every 2 to 5 songs, insert an advertisement from TbMG advertisement!
        if advancePastFinished then
            if RadioState.IsPlayingAd then
                -- Ad just finished -> back to music with a fresh 2..5 song window!
                RadioState.SongsSinceAd = 0
                RadioState.SongsUntilAd = math.random(2, 5)
            else
                RadioState.SongsSinceAd = RadioState.SongsSinceAd + 1
                if RadioState.SongsSinceAd >= RadioState.SongsUntilAd and #Playlists.ads > 0 then
                    local ad = PopNextShuffled("ads", RadioState.CurrentTrack and RadioState.CurrentTrack.file)
                    if ad then
                        PlayTrack(ad, true, 0)
                        return
                    end
                end
            end
        end

        local song = PopNextShuffled("music", RadioState.CurrentTrack and RadioState.CurrentTrack.file)
        if song then
            PlayTrack(song, false, 0)
        elseif #Playlists.ads > 0 then
            local ad = PopNextShuffled("ads", nil)
            PlayTrack(ad, true, 0)
        else
            StopAudio()
            RadioState.CurrentTrack = nil
        end

    elseif st.id == "interview" then
        local list = Playlists.interview
        if #list == 0 then
            StopAudio()
            RadioState.CurrentTrack = nil
            RadioState.IsPlayingAd  = false
            return
        end
        if not RadioState.InterviewEpoch then
            RadioState.InterviewEpoch = CurTime()
        end
        local track = list[1]
        local dur = track.duration or 0
        local seek = 0
        if not advancePastFinished and dur > 5 then
            seek = (CurTime() - RadioState.InterviewEpoch) % dur
        end
        PlayTrack(track, false, seek)

    elseif st.id == "news" then
        local list = Playlists.news
        if #list == 0 then
            StopAudio()
            RadioState.CurrentTrack = nil
            RadioState.IsPlayingAd  = false
            return
        end
        if advancePastFinished or RadioState.NewsIndex < 1 or RadioState.NewsIndex > #list then
            RadioState.NewsIndex = (RadioState.NewsIndex % #list) + 1
        end
        PlayTrack(list[RadioState.NewsIndex], false, 0)
    end
end

local function SetStation(newIdx, playClick)
    newIdx = ((newIdx - 1) % STATION_COUNT) + 1
    if RadioState.StationIdx == 1 and newIdx ~= 1 then
        SaveCurrentMusicProgress()
    end

    RadioState.StationIdx = newIdx
    RadioState.WheelUntil = CurTime() + WHEEL_SHOW_TIME

    if playClick then
        surface.PlaySound("buttons/lightswitch2.wav")
    end

    net.Start("TBMG_Radio_SetStation")
        net.WriteUInt(newIdx, 4)
    net.SendToServer()

    PlayNextForCurrentStation(false)
end

local function StepStation(delta)
    if not RadioState.InCar then return end
    SetStation(RadioState.StationIdx + (delta < 0 and -1 or 1), true)
end

-- ============================================================================
-- NETWORK & INPUT HOOKS
-- ============================================================================

net.Receive("TBMG_Radio_State", function()
    local inCar = net.ReadBool()
    local stIdx = math.Clamp(net.ReadUInt(4), 1, STATION_COUNT)

    if inCar then
        if #Playlists.music == 0 and #Playlists.ads == 0 and #Playlists.news == 0 and #Playlists.interview == 0 then
            RebuildPlaylists(false)
        end
        RadioState.InCar      = true
        RadioState.EnteredAt  = CurTime()
        RadioState.StationIdx = stIdx
        RadioState.WheelUntil = CurTime() + WHEEL_SHOW_TIME
        PlayNextForCurrentStation(false)
    else
        SaveCurrentMusicProgress()
        RadioState.InCar        = false
        RadioState.CurrentTrack = nil
        RadioState.IsPlayingAd  = false
        RadioState.WheelUntil   = 0
        RadioState.BannerUntil  = 0
        StopAudio()
    end
end)

net.Receive("TBMG_Radio_Step", function()
    local delta = net.ReadInt(4)
    if RadioState.InCar then
        StepStation(delta)
    end
end)

-- Scroll wheel ONLY changes radio station when specifically inside a car!
hook.Add("PlayerBindPress", "TBMG_CarRadio_ScrollWheel", function(ply, bind, pressed)
    if not pressed then return end
    if bind ~= "invprev" and bind ~= "invnext" then return end

    local lp = LocalPlayer()
    if not IsValid(lp) or not lp:InVehicle() or not RadioState.InCar then return end

    StepStation(bind == "invprev" and -1 or 1)
    return true
end)

hook.Add("Think", "TBMG_CarRadio_PlaybackTick", function()
    if not RadioState.InCar then return end

    local lp = LocalPlayer()
    if not IsValid(lp) or not lp:Alive() or (not lp:InVehicle() and (CurTime() - (RadioState.EnteredAt or 0)) > 0.75) then
        SaveCurrentMusicProgress()
        RadioState.InCar = false
        StopAudio()
        return
    end

    local chan = RadioState.Channel
    if not IsValid(chan) then return end

    local vol = math.Clamp(CV_VOLUME:GetFloat(), 0, 1)
    chan:SetVolume(vol)

    -- Advance seamlessly when the current song, ad, news clip, or interview ends
    local state = chan:GetState()
    if state == GMOD_CHANNEL_STOPPED and (CurTime() - (RadioState.TrackStartedAt or 0)) > 0.75 then
        PlayNextForCurrentStation(true)
    end
end)

hook.Add("ShutDown", "TBMG_CarRadio_ShutDown", function()
    StopAudio()
end)

hook.Add("InitPostEntity", "TBMG_CarRadio_Init", function()
    RebuildPlaylists(false)
end)

concommand.Add("tbmg_radio_reload", function()
    RebuildPlaylists(true)
    if RadioState.InCar and RadioState.StationIdx ~= OFF_IDX then
        PlayNextForCurrentStation(false)
    end
end)

concommand.Add("tbmg_radio_skip", function()
    if not RadioState.InCar then
        chat.AddText(Color(255, 180, 70), "[TBMG Radio] Get inside a car first to use the radio.")
        return
    end
    PlayNextForCurrentStation(true)
    RadioState.WheelUntil = CurTime() + 2.0
end)

concommand.Add("tbmg_radio_ad", function()
    if not RadioState.InCar then
        chat.AddText(Color(255, 180, 70), "[TBMG Radio] Get inside a car first to play an advertisement.")
        return
    end
    if #Playlists.ads == 0 then RebuildPlaylists(false) end
    local ad = PopNextShuffled("ads", RadioState.CurrentTrack and RadioState.CurrentTrack.file)
    if ad then
        RadioState.StationIdx = 1
        PlayTrack(ad, true, 0)
        RadioState.WheelUntil = CurTime() + 2.5
    end
end)

concommand.Add("tbmg_radio_restart_interview", function()
    RadioState.InterviewEpoch = CurTime()
    if RadioState.InCar and RadioState.StationIdx == 2 then
        PlayNextForCurrentStation(false)
    end
end)

-- ============================================================================
-- GTA 5 RADIAL RADIO WHEEL HUD + NOW PLAYING BANNER + HOLD [E] EXIT RING
-- ============================================================================

local function DrawRingSector(cx, cy, rInner, rOuter, degStart, degEnd, segs, col)
    draw.NoTexture()
    surface.SetDrawColor(col.r, col.g, col.b, col.a)
    local step = (degEnd - degStart) / segs
    for i = 0, segs - 1 do
        local a0 = math.rad(degStart + step * i)
        local a1 = math.rad(degStart + step * (i + 1))
        local c0, s0 = math.cos(a0), math.sin(a0)
        local c1, s1 = math.cos(a1), math.sin(a1)
        surface.DrawPoly({
            { x = cx + c0 * rInner, y = cy + s0 * rInner },
            { x = cx + c0 * rOuter, y = cy + s0 * rOuter },
            { x = cx + c1 * rOuter, y = cy + s1 * rOuter },
            { x = cx + c1 * rInner, y = cy + s1 * rInner },
        })
    end
end

local function DrawFilledCircle(cx, cy, r, segs, col)
    draw.NoTexture()
    surface.SetDrawColor(col.r, col.g, col.b, col.a)
    local poly = {}
    for i = 0, segs - 1 do
        local a = math.rad((i / segs) * 360)
        poly[#poly + 1] = { x = cx + math.cos(a) * r, y = cy + math.sin(a) * r }
    end
    surface.DrawPoly(poly)
end

local function ClipText(text, font, maxW)
    surface.SetFont(font)
    if surface.GetTextSize(text) <= maxW then return text end
    local out = text
    while #out > 4 and surface.GetTextSize(out .. "...") > maxW do
        out = string.sub(out, 1, #out - 1)
    end
    return out .. "..."
end

hook.Add("HUDPaint", "TBMG_CarRadio_HUD", function()
    local lp = LocalPlayer()
    if not IsValid(lp) or not lp:InVehicle() or not RadioState.InCar then return end

    local now = CurTime()
    local ft  = FrameTime()
    local sw, sh = ScrW(), ScrH()
    local st = STATIONS[RadioState.StationIdx] or STATIONS[1]

    -- Smooth fade for GTA 5 Radio Wheel
    local wantWheel = (now < RadioState.WheelUntil) and 1 or 0
    RadioState.WheelAlpha = Lerp(math.min(1, ft * (wantWheel > 0 and 14 or 5)), RadioState.WheelAlpha, wantWheel)

    -- Smooth fade for compact Now Playing pill (shown when wheel is closed)
    local wantBanner = (now < RadioState.BannerUntil and wantWheel == 0 and RadioState.StationIdx ~= OFF_IDX) and 1 or 0
    RadioState.BannerAlpha = Lerp(math.min(1, ft * (wantBanner > 0 and 10 or 5)), RadioState.BannerAlpha, wantBanner)

    local trackTitle = RadioState.CurrentTrack and RadioState.CurrentTrack.title or st.sub
    local isAd = RadioState.IsPlayingAd and RadioState.StationIdx == 1
    local accent = isAd and Color(255, 198, 54) or st.color

    -- 1. GTA 5 RADIAL RADIO WHEEL
    if RadioState.WheelAlpha > 0.01 then
        local a = RadioState.WheelAlpha
        local cx, cy = math.floor(sw * 0.5), math.floor(sh * 0.34)
        local rIn, rOut = 64, 146

        -- Outer soft halo ring
        DrawFilledCircle(cx, cy, rOut + 10, 48, Color(8, 12, 18, math.floor(175 * a)))

        -- 4 Station Quadrants
        for idx, s in ipairs(STATIONS) do
            local active = (idx == RadioState.StationIdx)
            local aStart = s.angle - 42
            local aEnd   = s.angle + 42
            local bgCol  = active
                and Color(math.floor(s.color.r * 0.28), math.floor(s.color.g * 0.28), math.floor(s.color.b * 0.28), math.floor(235 * a))
                or  Color(22, 27, 36, math.floor(215 * a))

            DrawRingSector(cx, cy, rIn + 3, rOut, aStart, aEnd, 18, bgCol)

            if active then
                -- Bright GTA 5 accent rim on the selected station
                DrawRingSector(cx, cy, rOut - 6, rOut + 2, aStart, aEnd, 18, Color(s.color.r, s.color.g, s.color.b, math.floor(250 * a)))
            end

            -- Quadrant label
            local rad = math.rad(s.angle)
            local lx = cx + math.cos(rad) * ((rIn + rOut) * 0.5)
            local ly = cy + math.sin(rad) * ((rIn + rOut) * 0.5)

            local txtCol = active and Color(255, 255, 255, math.floor(255 * a)) or Color(185, 195, 210, math.floor(210 * a))
            draw.SimpleText(s.short, "TBMG_Radio_Station", lx, ly - 7, txtCol, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            draw.SimpleText(s.freq, "TBMG_Radio_Freq", lx, ly + 11, Color(s.color.r, s.color.g, s.color.b, math.floor((active and 255 or 170) * a)), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end

        -- Center hub disc
        DrawFilledCircle(cx, cy, rIn - 2, 40, Color(12, 16, 23, math.floor(242 * a)))
        DrawRingSector(cx, cy, rIn - 4, rIn - 1, 0, 360, 40, Color(accent.r, accent.g, accent.b, math.floor(230 * a)))

        -- Center badge / frequency
        local hubTag = isAd and "AD BREAK" or st.badge
        draw.SimpleText(hubTag, "TBMG_Radio_Badge", cx, cy - 14, Color(accent.r, accent.g, accent.b, math.floor(255 * a)), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        draw.SimpleText(st.freq, "TBMG_Radio_Center", cx, cy + 5, Color(245, 248, 255, math.floor(255 * a)), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

        -- Bottom info card under the wheel (Station Name + Current Song / Ad + Keybind Hints)
        local cardW, cardH = 440, 74
        local cardX, cardY = cx - math.floor(cardW * 0.5), cy + rOut + 18
        draw.RoundedBox(8, cardX, cardY, cardW, cardH, Color(10, 14, 21, math.floor(225 * a)))
        surface.SetDrawColor(accent.r, accent.g, accent.b, math.floor(230 * a))
        surface.DrawRect(cardX, cardY, 4, cardH)

        local headerText = isAd and (st.name .. "  •  ADVERTISEMENT") or (st.name .. "  •  " .. st.freq)
        draw.SimpleText(headerText, "TBMG_Radio_Freq", cx, cardY + 14, Color(accent.r, accent.g, accent.b, math.floor(255 * a)), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

        local clippedTitle = ClipText(trackTitle, "TBMG_Radio_Track", cardW - 28)
        draw.SimpleText(clippedTitle, "TBMG_Radio_Track", cx, cardY + 36, Color(246, 250, 255, math.floor(255 * a)), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

        draw.SimpleText("[Scroll] / [E] Prev / [R] Next  •  Hold [E] to Exit  •  [LMB] Horn  •  [RMB] Siren", "TBMG_Radio_Small", cx, cardY + 58, Color(175, 186, 204, math.floor(220 * a)), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end

    -- 2. COMPACT NOW-PLAYING / COMMERCIAL BREAK PILL (top-center when track changes)
    if RadioState.BannerAlpha > 0.01 then
        local a = RadioState.BannerAlpha
        local bw, bh = 380, 50
        local bx = math.floor((sw - bw) * 0.5)
        local by = math.floor(Lerp(a, -bh, 22))

        draw.RoundedBox(8, bx, by, bw, bh, Color(10, 14, 21, math.floor(225 * a)))
        surface.SetDrawColor(accent.r, accent.g, accent.b, math.floor(245 * a))
        surface.DrawRect(bx, by, 4, bh)

        local label = isAd and "ADVERTISEMENT  •  TBMG FM" or (st.name .. "  •  " .. st.freq)
        draw.SimpleText(label, "TBMG_Radio_Badge", bx + 16, by + 15, Color(accent.r, accent.g, accent.b, math.floor(255 * a)), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        draw.SimpleText(ClipText(trackTitle, "TBMG_Radio_Track", bw - 28), "TBMG_Radio_Track", bx + 16, by + 34, Color(246, 250, 255, math.floor(255 * a)), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end

    -- 3. HOLD [E] TO EXIT CIRCULAR PROGRESS INDICATOR
    local holdStart = lp:GetNWFloat("TBMG_RadioExitHoldStart", 0)
    if holdStart > 0 then
        local held = now - holdStart
        if held >= 0.09 then
            local frac = math.Clamp(held / HOLD_EXIT_SECONDS, 0, 1)
            local ex, ey = math.floor(sw * 0.5), math.floor(sh * 0.80)
            DrawFilledCircle(ex, ey, 28, 32, Color(10, 14, 21, 220))
            DrawRingSector(ex, ey, 22, 27, -90, -90 + 360 * frac, 28, Color(255, 214, 70, 245))
            draw.SimpleText("E", "TBMG_Radio_Center", ex, ey, Color(255, 255, 255, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            draw.SimpleText("HOLD [E] TO EXIT CAR", "TBMG_Radio_Badge", ex, ey + 40, Color(245, 248, 255, 235), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
    end
end)
