--[[===========================================================================
    The Black Figure & The Missing Figure — Auto-Spawner, Player Awareness
    Glass-Breaking System, & Glitchy Red Error Chat
    ---------------------------------------------------------------------------
    Part of "TbMg's Country Collection" (bundled inside npc_grigori_brother).
===========================================================================--]]

TBMG_Figures = TBMG_Figures or {}

util.AddNetworkString("TBMG_GlitchChat")
util.AddNetworkString("TBMG_GTaskUpdate")

-- ============================================================================
-- GLITCHY RED ERROR MESSAGES (ONLY SENT WHEN `tbmg_black_figure_glitch_chat` = 1)
-- ============================================================================

local GLITCH_MESSAGES = {
    "ERROR 7: [0x00000007] UNHANDLED_OBSERVER_EXCEPTION",
    "ERR_07 // models/gman_high.mdl :: LIGHT_ABSORPTION = NaN",
    "ERROR 7 — DO NOT TURN AROUND [MEM_ADDR 0x777F00]",
    "FATAL_ERR_07: entity_index(-1) IS STANDING BEHIND YOU",
    "SYS.ERR_007 :: r_render_shadow FAILED // IT IS STILL THERE",
    "ERROR 7: [CORRUPT_PACKET] 01001001 01010100 00100000 01010011 01000101 01000101 01010011",
    "WARNING // ERROR 7: PROXIMITY_CHECK OVERFLOW — DO NOT APPROACH",
    "ERR_07::NULL_LIGHT_SURFACE — WHY DID YOU LOOK AT IT?",
    "ERROR 7 [0x0007DEAD]: SOURCE_ENGINE_VISIBILITY_LEAK DETECTED",
    "CRITICAL_ERR_7: INVALID_ENTITY_POINTER // IT KNOWS WHERE YOU ARE",
    "ERR_0007 // TEXTURE_MISSING :: DO NOT TRUST THE WINDOWS",
    "ERROR 7: SEGMENTATION FAULT AT 0x00000000 (OBSERVER_COUNT = 1)",
}

-- ============================================================================
-- PLAYER AWARENESS SYSTEM (FOR THE MISSING FIGURE'S STEALTH GLASS-BREAKING)
-- ============================================================================
-- Tracks each player's suspicion/awareness (0..100).
-- - Rapidly spinning camera or looking at The Missing Figure raises awareness.
-- - Breaking a window right next to a player spikes awareness to 100 and puts
--   that player on a 2-to-5 minute quiet cooldown (`math.Rand(120, 300)`).
-- - Glass only shatters when awareness is low (< 20), cooldown has expired,
--   and the player is NOT looking at the glass pane!

local PlayerAwareness = {}

local function GetAwarenessState(ply)
    local sid = ply:SteamID64() or tostring(ply:EntIndex())
    local st = PlayerAwareness[sid]
    if not st then
        st = {
            awareness     = 0,
            lastAng       = ply:EyeAngles(),
            lastUpdate    = CurTime(),
            cooldownUntil = CurTime() + math.Rand(25, 65), -- Short grace window on join
            lastBreakTime = 0,
        }
        PlayerAwareness[sid] = st
    end
    return st
end

local function UpdatePlayerAwareness()
    local now = CurTime()
    local missingFigs = ents.FindByClass("ent_tbmg_missing_figure")

    for _, ply in ipairs(player.GetAll()) do
        if IsValid(ply) and ply:Alive() then
            local st = GetAwarenessState(ply)
            local dt = math.Clamp(now - (st.lastUpdate or now), 0.05, 1.0)
            st.lastUpdate = now

            local curAng = ply:EyeAngles()
            local dyaw = math.abs(math.AngleDifference(curAng.y, st.lastAng.y))
            local dpitch = math.abs(math.AngleDifference(curAng.p, st.lastAng.p))
            local turnRate = (dyaw + dpitch) / dt
            st.lastAng = curAng

            -- Checking around nervously (high camera turn rate) keeps awareness elevated
            if turnRate > 95 then
                st.awareness = math.min(100, st.awareness + 14 * dt)
            elseif turnRate > 45 then
                st.awareness = math.min(100, st.awareness + 4 * dt)
            else
                -- Player is calm / focused on something else -> awareness slowly fades
                local decayRate = (now < st.cooldownUntil) and 0.45 or 3.2
                st.awareness = math.max(0, st.awareness - decayRate * dt)
            end

            -- If the player is actively looking straight at any Missing Figure, spike awareness
            local eyePos = ply:EyePos()
            local aimVec = ply:GetAimVector()
            for _, fig in ipairs(missingFigs) do
                if IsValid(fig) then
                    local toFig = (fig:GetPos() + Vector(0, 0, 56) - eyePos)
                    local dist = toFig:Length()
                    if dist > 1 and dist < 1600 then
                        local dot = aimVec:Dot(toFig / dist)
                        if dot > 0.82 then
                            local tr = util.TraceLine({
                                start  = eyePos,
                                endpos = fig:GetPos() + Vector(0, 0, 56),
                                filter = { ply, fig },
                                mask   = MASK_SOLID_BRUSHONLY,
                            })
                            if not tr.Hit then
                                st.awareness = math.min(100, st.awareness + 38 * dt)
                                -- Spotted! Extend quiet cooldown slightly so it doesn't break glass right in front of them
                                if st.cooldownUntil < now + 35 then
                                    st.cooldownUntil = now + math.Rand(35, 75)
                                end
                            end
                        end
                    end
                end
            end
        end
    end
end

local function IsBreakableGlass(ent)
    if not IsValid(ent) then return false end
    local cls = ent:GetClass()
    if cls == "func_breakable_surf" then
        return true
    end
    if cls == "func_breakable" then
        local mdl = string.lower(ent:GetModel() or "")
        local mat = string.lower(ent:GetMaterial() or "")
        if string.find(mat, "glass", 1, true) or string.find(mdl, "glass", 1, true) then
            return true
        end
        -- Many HL2 map windows are func_breakable with material type MAT_GLASS
        if ent.GetMaterialType and ent:GetMaterialType() == MAT_GLASS then
            return true
        end
        return false
    end
    if cls == "prop_physics" or cls == "prop_physics_multiplayer" then
        local mdl = string.lower(ent:GetModel() or "")
        if string.find(mdl, "glass", 1, true) or string.find(mdl, "window", 1, true) then
            return true
        end
        local phys = ent:GetPhysicsObject()
        if IsValid(phys) then
            local pmat = string.lower(phys:GetMaterial() or "")
            if string.find(pmat, "glass", 1, true) then
                return true
            end
        end
    end
    return false
end

local GLASS_BREAK_SOUNDS = {
    "physics/glass/glass_largesheet_break1.wav",
    "physics/glass/glass_sheet_break1.wav",
}

function TBMG_Figures.TryStealthGlassBreak(figureEnt)
    if TBMG_IsAIDisabled and TBMG_IsAIDisabled() then return false end
    if TBMG_IgnorePlayers and TBMG_IgnorePlayers() then return false end

    local now = CurTime()

    for _, ply in ipairs(player.GetAll()) do
        if IsValid(ply) and ply:Alive() then
            local st = GetAwarenessState(ply)

            -- Wait until the 2-5 minute awareness cooldown is over AND player isn't actively suspicious
            if now >= st.cooldownUntil and st.awareness < 20 then
                local eyePos = ply:EyePos()
                local aimVec = ply:GetAimVector()

                -- Look for breakable glass RIGHT NEXT TO the player (70..340 units)
                local candidates = {}
                for _, ent in ipairs(ents.FindInSphere(ply:GetPos(), 340)) do
                    if IsBreakableGlass(ent) then
                        local gPos = ent:WorldSpaceCenter()
                        local toGlass = gPos - eyePos
                        local dist = toGlass:Length()
                        if dist >= 55 and dist <= 340 then
                            local dot = aimVec:Dot(toGlass / dist)
                            -- Player must NOT be looking at the window (caught off-guard!)
                            if dot < 0.25 then
                                candidates[#candidates + 1] = ent
                            end
                        end
                    end
                end

                if #candidates > 0 then
                    local targetGlass = candidates[math.random(1, #candidates)]
                    local gPos = targetGlass:WorldSpaceCenter()

                    -- Sudden shatter without warning!
                    sound.Play(GLASS_BREAK_SOUNDS[math.random(1, #GLASS_BREAK_SOUNDS)], gPos, 82, math.random(94, 106), 1.0)

                    local dmg = DamageInfo()
                    dmg:SetDamage(9999)
                    dmg:SetDamageType(DMG_CLUB)
                    dmg:SetAttacker(IsValid(figureEnt) and figureEnt or game.GetWorld())
                    dmg:SetInflictor(IsValid(figureEnt) and figureEnt or game.GetWorld())
                    dmg:SetDamagePosition(gPos)
                    targetGlass:TakeDamageInfo(dmg)
                    if IsValid(targetGlass) then
                        targetGlass:Fire("Break", "", 0)
                    end

                    -- Player is now AWARE that something just broke glass next to them ->
                    -- Stop for 2 to 5 minutes before suddenly coming back!
                    st.awareness     = 100
                    st.lastBreakTime = now
                    st.cooldownUntil = now + math.Rand(120, 300)
                    return true
                end
            end
        end
    end

    return false
end

-- ============================================================================
-- DISTANT LINE-OF-SIGHT VANTAGE POINT FINDER (FOR THE BLACK FIGURE)
-- ============================================================================

local function FindStalkerSpawnPos(ply, minDist, maxDist, requireLOS)
    if not IsValid(ply) or not ply:Alive() then return nil end
    local pPos = ply:GetPos()
    local pEye = ply:EyePos()
    local aim  = ply:GetAimVector()

    for attempt = 1, 24 do
        -- Prefer peripheral/behind angles on early attempts so he appears naturally watching you
        local ang
        if attempt <= 14 then
            local baseYaw = math.rad(ply:EyeAngles().y + 180 + math.Rand(-125, 125))
            ang = baseYaw
        else
            ang = math.Rand(0, math.pi * 2)
        end

        local dist = math.Rand(minDist, maxDist)
        local candXY = Vector(pPos.x + math.cos(ang) * dist, pPos.y + math.sin(ang) * dist, pPos.z + 240)

        -- Trace down to solid ground
        local groundTr = util.TraceLine({
            start  = candXY,
            endpos = candXY - Vector(0, 0, 720),
            mask   = MASK_SOLID_BRUSHONLY,
        })

        if groundTr.Hit and not groundTr.StartSolid and not groundTr.HitSky and groundTr.HitNormal.z > 0.72 then
            local pos = groundTr.HitPos

            -- Verify standing clearance (hull fits cleanly)
            local hullTr = util.TraceHull({
                start  = pos + Vector(0, 0, 4),
                endpos = pos + Vector(0, 0, 4),
                mins   = Vector(-16, -16, 0),
                maxs   = Vector(16, 16, 72),
                mask   = MASK_SOLID,
            })

            if not hullTr.Hit and bit.band(util.PointContents(pos + Vector(0, 0, 12)), CONTENTS_WATER) == 0 then
                local figEye = pos + Vector(0, 0, 64)

                -- Ensure far enough from ALL players
                local tooClose = false
                for _, other in ipairs(player.GetAll()) do
                    if IsValid(other) and other:Alive() and other:GetPos():DistToSqr(pos) < (minDist * 0.75) ^ 2 then
                        tooClose = true
                        break
                    end
                end

                if not tooClose then
                    if not requireLOS then
                        return pos
                    end

                    -- Must be able to SEE the player from afar!
                    local losTr = util.TraceLine({
                        start  = figEye,
                        endpos = pEye,
                        filter = { ply },
                        mask   = MASK_SOLID_BRUSHONLY,
                    })
                    if not losTr.Hit then
                        -- Avoid popping directly inside the player's dead-center crosshair if possible
                        local toFig = (figEye - pEye):GetNormalized()
                        if attempt > 16 or aim:Dot(toFig) < 0.85 then
                            return pos
                        end
                    end
                end
            end
        end
    end

    return nil
end

-- ============================================================================
-- MAIN BACKGROUND DIRECTOR (AUTO-SPAWN + AWARENESS + GLITCHY RED CHAT)
-- ============================================================================

local NextBlackSpawn   = 0
local NextMissingSpawn = 0
local NextTheGSpawn    = 0
local NextGlitchChat   = 0

hook.Add("Think", "TBMG_Figures_DirectorThink", function()
    if TBMG_BG and not TBMG_BG.On("figures") then return end
    local now = CurTime()

    if TBMG_IsAIDisabled and TBMG_IsAIDisabled() then return end

    -- 1. Update player awareness every tick (lightweight)
    UpdatePlayerAwareness()

    local players = {}
    for _, ply in ipairs(player.GetAll()) do
        if IsValid(ply) and ply:Alive() then
            players[#players + 1] = ply
        end
    end
    if #players == 0 then return end

    if TBMG_IgnorePlayers and TBMG_IgnorePlayers() then return end

    -- 2. The Black Figure Auto-Spawner (DEFAULT ON = 1)
    local cvBlack = GetConVar("tbmg_black_figure_autospawn")
    if cvBlack and cvBlack:GetBool() and now >= NextBlackSpawn then
        NextBlackSpawn = now + math.Rand(20, 38)

        local existing = ents.FindByClass("ent_tbmg_black_figure")
        if #existing == 0 then
            local targetPly = players[math.random(1, #players)]
            local spawnPos = FindStalkerSpawnPos(targetPly, 950, 2350, true)
            if spawnPos then
                local fig = ents.Create("ent_tbmg_black_figure")
                if IsValid(fig) then
                    local faceAng = (targetPly:GetPos() - spawnPos):Angle()
                    faceAng.p = 0
                    faceAng.r = 0
                    fig:SetPos(spawnPos)
                    fig:SetAngles(faceAng)
                    fig.IsAutoSpawned = true
                    fig:Spawn()
                    fig:Activate()
                end
            end
        end
    end

    -- 3. The Missing Figure Auto-Spawner (DEFAULT OFF = 0; toggleable in Context Menu)
    local cvMissing = GetConVar("tbmg_missing_figure_autospawn")
    if cvMissing and cvMissing:GetBool() and now >= NextMissingSpawn then
        NextMissingSpawn = now + math.Rand(35, 65)

        local existing = ents.FindByClass("ent_tbmg_missing_figure")
        if #existing == 0 then
            local targetPly = players[math.random(1, #players)]
            local spawnPos = FindStalkerSpawnPos(targetPly, 650, 1550, false)
            if spawnPos then
                local fig = ents.Create("ent_tbmg_missing_figure")
                if IsValid(fig) then
                    fig:SetPos(spawnPos)
                    fig:SetAngles(Angle(0, math.Rand(0, 360), 0))
                    fig.IsAutoSpawned = true
                    fig:Spawn()
                    fig:Activate()
                end
            end
        end
    end

    -- 3B. The G Auto-Spawner (DEFAULT OFF = 0 — spawns manually unless enabled in Context Menu!)
    local cvTheG = GetConVar("tbmg_the_g_autospawn")
    if cvTheG and cvTheG:GetBool() and now >= NextTheGSpawn then
        NextTheGSpawn = now + math.Rand(45, 85)

        local existing = ents.FindByClass("ent_tbmg_the_g")
        if #existing == 0 then
            local targetPly = players[math.random(1, #players)]
            local spawnPos = FindStalkerSpawnPos(targetPly, 500, 1200, true)
            if spawnPos then
                local fig = ents.Create("ent_tbmg_the_g")
                if IsValid(fig) then
                    local faceAng = (targetPly:GetPos() - spawnPos):Angle()
                    faceAng.p = 0
                    faceAng.r = 0
                    fig:SetPos(spawnPos)
                    fig:SetAngles(faceAng)
                    fig.IsAutoSpawned = true
                    fig:Spawn()
                    fig:Activate()
                end
            end
        end
    end

    -- 4. Creepy Glitchy Red Error Chat (DEFAULT OFF = 0 — does NOTHING unless enabled!)
    local cvGlitch = GetConVar("tbmg_black_figure_glitch_chat")
    if cvGlitch and cvGlitch:GetBool() then
        if NextGlitchChat == 0 then
            NextGlitchChat = now + math.Rand(15, 35)
        elseif now >= NextGlitchChat then
            NextGlitchChat = now + math.Rand(45, 105)
            local msg = GLITCH_MESSAGES[math.random(1, #GLITCH_MESSAGES)]
            net.Start("TBMG_GlitchChat")
                net.WriteString(msg)
            net.Broadcast()
        end
    else
        NextGlitchChat = 0
    end
end)

-- ============================================================================
-- CONSOLE COMMAND: RESTORE CORRUPTED PROP TEXTURES
-- ============================================================================

concommand.Add("tbmg_restore_missing_textures", function(ply)
    if IsValid(ply) and not (TBMG_IsServerOwner and TBMG_IsServerOwner(ply)) then return end
    local count = 0
    for _, ent in ipairs(ents.GetAll()) do
        if IsValid(ent) and ent.TBMG_MissingCorrupted then
            ent:SetMaterial(ent.TBMG_OrigMaterial or "")
            if istable(ent.TBMG_OrigSubMaterials) then
                for idx, origMat in pairs(ent.TBMG_OrigSubMaterials) do
                    ent:SetSubMaterial(idx, origMat or "")
                end
            end
            ent.TBMG_MissingCorrupted = nil
            ent.TBMG_OrigMaterial = nil
            ent.TBMG_OrigSubMaterials = nil
            count = count + 1
        end
    end
    if IsValid(ply) and TBMG_NotifyAdmin then
        TBMG_NotifyAdmin(ply, "[TBMG] Restored textures on " .. count .. " corrupted prop(s).")
    end
end)

-- ============================================================================
-- CLEAN ON/OFF TOGGLE CALLBACKS + REMOVE ALL FIGURES COMMAND
-- ============================================================================

local function RemoveAutoFigures(cls)
    for _, ent in ipairs(ents.FindByClass(cls)) do
        if IsValid(ent) and ent.IsAutoSpawned then
            ent:Remove()
        end
    end
end

cvars.AddChangeCallback("tbmg_black_figure_autospawn", function(_, _, newVal)
    if tonumber(newVal) == 0 then RemoveAutoFigures("ent_tbmg_black_figure") end
end, "TBMG_BlackFigureToggle")

cvars.AddChangeCallback("tbmg_missing_figure_autospawn", function(_, _, newVal)
    if tonumber(newVal) == 0 then RemoveAutoFigures("ent_tbmg_missing_figure") end
end, "TBMG_MissingFigureToggle")

cvars.AddChangeCallback("tbmg_the_g_autospawn", function(_, _, newVal)
    if tonumber(newVal) == 0 then RemoveAutoFigures("ent_tbmg_the_g") end
end, "TBMG_TheGToggle")

concommand.Add("tbmg_remove_figures", function(ply)
    if IsValid(ply) and not (TBMG_IsServerOwner and TBMG_IsServerOwner(ply)) then return end
    local removed = 0
    for _, cls in ipairs({ "ent_tbmg_black_figure", "ent_tbmg_missing_figure", "ent_tbmg_the_g" }) do
        for _, ent in ipairs(ents.FindByClass(cls)) do
            if IsValid(ent) then
                ent:Remove()
                removed = removed + 1
            end
        end
    end
    if IsValid(ply) and TBMG_NotifyAdmin then
        TBMG_NotifyAdmin(ply, "[TBMG] Removed " .. removed .. " figure(s).")
    end
end)

-- ============================================================================
-- THE G-MAN — RANDOM MISSION ASSIGNMENT & LIVE COMPLETION TRACKER
-- ============================================================================

local G_TASKS = {
    { id = "escape_6stars", label = "Reach 6 Stars & Escape the Police",          goal = 2,    reward = 50000 },
    { id = "kill_npcs",     label = "Eliminate 3 NPCs",                           goal = 3,    reward = 1500  },
    { id = "smash_props",   label = "Break 4 Props or Crates",                    goal = 4,    reward = 1200  },
    { id = "jump_times",    label = "Jump 10 Times",                              goal = 10,   reward = 800   },
    { id = "get_wanted",    label = "Reach a 2-Star (or higher) Wanted Level",    goal = 1,    reward = 1500  },
    { id = "drive_vehicle", label = "Drive Any Vehicle for 8 Seconds",            goal = 8,    reward = 1200  },
    { id = "sprint_dist",   label = "Sprint 1,200 Units",                         goal = 1200, reward = 1000  },
    { id = "eat_hotdog",    label = "Eat a Hot Dog from the Hot Dog Stand",       goal = 1,    reward = 1500  },
}

local GMAN_COMPLETE_VO = {
    "vo/citadel/gman_exit05.wav",
    "vo/citadel/gman_exit09.wav",
    "vo/citadel/gman_exit10.wav",
}

local PlayerGTasks = {}

local function SendGTaskState(ply)
    if not IsValid(ply) then return end
    local sid = ply:SteamID64() or tostring(ply:EntIndex())
    local t = PlayerGTasks[sid]
    net.Start("TBMG_GTaskUpdate")
        if t then
            net.WriteBool(true)
            net.WriteString(t.label)
            net.WriteInt(math.floor(t.progress), 32)
            net.WriteInt(t.goal, 32)
            net.WriteInt(t.reward, 32)
        else
            net.WriteBool(false)
            net.WriteString("")
            net.WriteInt(0, 32)
            net.WriteInt(0, 32)
            net.WriteInt(0, 32)
        end
    net.Send(ply)
end

local function CompleteGTask(ply, t)
    local sid = ply:SteamID64() or tostring(ply:EntIndex())
    PlayerGTasks[sid] = nil
    SendGTaskState(ply)

    local overflowBanked = 0
    if MCPD_POLICE and MCPD_POLICE.AddCash then
        local before = TBMG_GetPlayerPocketExact and TBMG_GetPlayerPocketExact(ply) or ply:GetNWInt("MCPD_Cash", 0)
        local cap    = TBMG_GetMaxPocketCash and TBMG_GetMaxPocketCash() or 999999
        local room   = math.max(0, cap - before)
        local toPocket = math.min(t.reward, room)
        local overflow = t.reward - toPocket
        if toPocket > 0 then
            MCPD_POLICE.AddCash(ply, toPocket)
        end
        if overflow > 0 and TBMG_BANK and TBMG_BANK.CreditDirectDeposit then
            overflowBanked = TBMG_BANK.CreditDirectDeposit(ply, overflow, "G-MAN TBMG-TRANSFER")
        elseif overflow > 0 then
            MCPD_POLICE.AddCash(ply, overflow)
        end
    end

    ply:EmitSound(GMAN_COMPLETE_VO[math.random(1, #GMAN_COMPLETE_VO)], 75, 100, 0.9)
    if TBMG_NotifyMoney then
        if overflowBanked > 0 then
            TBMG_NotifyMoney(ply, "[The G-Man] Mission complete: \"" .. t.label .. "\" (+$" .. string.Comma(t.reward) .. " — $" .. string.Comma(overflowBanked) .. " sent via TBMG-Transfer!)")
        else
            TBMG_NotifyMoney(ply, "[The G-Man] Mission complete: \"" .. t.label .. "\" (+$" .. string.Comma(t.reward) .. ")")
        end
    end
end

function TBMG_Figures.HasActiveGTask(ply)
    if not IsValid(ply) then return false end
    local sid = ply:SteamID64() or tostring(ply:EntIndex())
    return PlayerGTasks[sid] ~= nil
end

function TBMG_Figures.OnPlayerEscapedWanted(ply, escapedStars)
    if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return end
    local sid = ply:SteamID64() or tostring(ply:EntIndex())
    local t = PlayerGTasks[sid]
    if not t or t.id ~= "escape_6stars" then return end
    if t.reached6 or (escapedStars or 0) >= 6 then
        t.progress = t.goal
        CompleteGTask(ply, t)
    end
end

hook.Add("PlayerDeath", "TBMG_GTask_ResetEscapeOnDeath", function(ply)
    if not IsValid(ply) then return end
    local sid = ply:SteamID64() or tostring(ply:EntIndex())
    local t = PlayerGTasks[sid]
    if t and t.id == "escape_6stars" and t.reached6 then
        t.reached6 = false
        t.progress = 0
        t.label    = "Reach 6 Stars & Escape the Police"
        SendGTaskState(ply)
    end
end)

function TBMG_Figures.AssignRandomGTask(ply, gEnt, allowReroll)
    if not IsValid(ply) or not ply:IsPlayer() then return end
    local sid = ply:SteamID64() or tostring(ply:EntIndex())
    local cur = PlayerGTasks[sid]
    if cur and not allowReroll then return end

    local cvMaxStars = GetConVar("mcpd_max_wanted_stars")
    local maxStars = cvMaxStars and cvMaxStars:GetInt() or 8

    local pool = {}
    for _, def in ipairs(G_TASKS) do
        local allowed = true
        -- Never assign the 6-star escape mission if the server owner capped max stars below 6!
        if def.id == "escape_6stars" and maxStars < 6 then allowed = false end
        if def.id == "get_wanted" and maxStars < 2 then allowed = false end
        if allowed and ((not cur) or def.id ~= cur.id) then
            pool[#pool + 1] = def
        end
    end
    if #pool == 0 then pool[1] = G_TASKS[2] end

    local picked = pool[math.random(1, #pool)]
    PlayerGTasks[sid] = {
        id       = picked.id,
        label    = picked.label,
        goal     = picked.goal,
        reward   = picked.reward,
        progress = 0,
        reached6 = false,
        lastPos  = ply:GetPos(),
    }
    SendGTaskState(ply)

    if TBMG_NotifyEvent then
        TBMG_NotifyEvent(ply, "[The G-Man] New mission: " .. picked.label .. " (+$" .. string.Comma(picked.reward) .. ")")
    end
end

local function AdvanceGTask(ply, taskId, amount)
    if not IsValid(ply) or not ply:IsPlayer() then return end
    local sid = ply:SteamID64() or tostring(ply:EntIndex())
    local t = PlayerGTasks[sid]
    if not t or t.id ~= taskId then return end
    t.progress = math.min(t.goal, t.progress + amount)
    if t.progress >= t.goal then
        CompleteGTask(ply, t)
    else
        SendGTaskState(ply)
    end
end

hook.Add("OnNPCKilled", "TBMG_GTask_NPCKills", function(npc, attacker)
    if IsValid(attacker) and attacker:IsPlayer() then
        AdvanceGTask(attacker, "kill_npcs", 1)
    end
end)

hook.Add("PropBreak", "TBMG_GTask_PropBreak", function(attacker, prop)
    if IsValid(attacker) and attacker:IsPlayer() then
        AdvanceGTask(attacker, "smash_props", 1)
    end
end)

hook.Add("KeyPress", "TBMG_GTask_Jumps", function(ply, key)
    if key == IN_JUMP and IsValid(ply) and ply:OnGround() then
        AdvanceGTask(ply, "jump_times", 1)
    end
end)

hook.Add("PlayerUse", "TBMG_GTask_Hotdog", function(ply, ent)
    if IsValid(ply) and IsValid(ent) and ent:GetClass() == "ent_tbmg_hotdog" then
        AdvanceGTask(ply, "eat_hotdog", 1)
    end
end)

local NextGTaskPoll = 0
hook.Add("Think", "TBMG_GTask_ContinuousPoll", function()
    if TBMG_BG and not TBMG_BG.On("figures") then return end
    local now = CurTime()
    if now < NextGTaskPoll then return end
    NextGTaskPoll = now + 0.5

    for _, ply in ipairs(player.GetAll()) do
        if IsValid(ply) and ply:Alive() then
            local sid = ply:SteamID64() or tostring(ply:EntIndex())
            local t = PlayerGTasks[sid]
            if t then
                if t.id == "escape_6stars" then
                    if not t.reached6 and ply:GetNWInt("MCPD_WantedStars", 0) >= 6 then
                        t.reached6 = true
                        t.progress = 1
                        t.label    = "6 Stars Reached — Escape the Police!"
                        SendGTaskState(ply)
                    end
                elseif t.id == "get_wanted" then
                    if ply:GetNWInt("MCPD_WantedStars", 0) >= 2 then
                        AdvanceGTask(ply, "get_wanted", 1)
                    end
                elseif t.id == "drive_vehicle" then
                    if ply:InVehicle() or IsValid(ply:GetNWEntity("TBMG_DrivingVeh", NULL)) then
                        AdvanceGTask(ply, "drive_vehicle", 0.5)
                    end
                elseif t.id == "sprint_dist" then
                    local curPos = ply:GetPos()
                    if ply:KeyDown(IN_SPEED) and ply:GetVelocity():Length2D() > 160 then
                        local moved = curPos:Distance(t.lastPos or curPos)
                        if moved > 10 and moved < 500 then
                            AdvanceGTask(ply, "sprint_dist", moved)
                        end
                    end
                    t.lastPos = curPos
                end
            end
        end
    end
end)
