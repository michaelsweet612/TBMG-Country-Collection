--[[===========================================================================
    Plant Barnacle — Server Swallow, Multi-Victim Capacity, Anti-Glitch Locks,
    NPC Bullseye Damage Bridge, & Digestion Manager
    ---------------------------------------------------------------------------
    Handles:
      1. Multi-victim tracking per Plant Barnacle (max 2 Players/NPCs + max 15 Headcrabs!)
      2. Swallowed Players & NPCs share the SAME 3D RED fleshy stomach chamber!
      3. Strict anti-glitch locks specifically for swallowed players:
           - Noclip disabled (`PlayerNoClip`)
           - Deleting / Undo / Properties / Toolgun / Physgun / Spawning disabled
             so swallowed players can NEVER delete stomach parts or glitch out!
      4. Weapon confiscation + `weapon_fists` lock (`barnacle_lock_weapons`)
      5. Zero inside damage (only outside attacks hurt the Plant Barnacle!)
      6. Hidden `npc_bullseye` damage forwarding so ALL HL2 NPCs shoot & kill it!
      7. Rhythmic 5 dmg / 5s pause chewing + digestion death banner ("You have
         been digested by the Barnacle") clearing automatically on respawn
===========================================================================--]]

if not SERVER then return end

BARNACLE_GIANT = BARNACLE_GIANT or {}
local CONFIG = BARNACLE_GIANT.Config

-- ============================================================================
-- NETWORK STRINGS & SOUND/MODEL PRECACHING
-- ============================================================================

util.AddNetworkString("BarnacleGiant_State")
util.AddNetworkString("BarnacleGiant_ChewPulse")
util.AddNetworkString("BarnacleGiant_Digested")
util.AddNetworkString("BarnacleGiant_Caption")

local function PrecacheBarnacleAssets()
    util.PrecacheModel("models/barnacle.mdl")
    util.PrecacheModel("models/hunter/misc/sphere025x025.mdl")
    util.PrecacheModel("models/hunter/misc/sphere075x075.mdl")
    util.PrecacheModel("models/hunter/misc/sphere175x175.mdl")
    util.PrecacheModel("models/hunter/misc/sphere375x375.mdl")
    util.PrecacheModel("models/hunter/plates/plate5x5.mdl")
    util.PrecacheModel("models/gibs/antlion_gib_medium_1.mdl")
    for _, m in ipairs(CONFIG.BoneGibModels or {}) do
        util.PrecacheModel(m)
    end
    for _, v in pairs(CONFIG.Sounds or {}) do
        if istable(v) then
            for _, s in ipairs(v) do
                if isstring(s) then util.PrecacheSound(s) end
            end
        elseif isstring(v) then
            util.PrecacheSound(v)
        end
    end
end
PrecacheBarnacleAssets()

-- ============================================================================
-- SWALLOWED STATE TABLES & ELIGIBILITY
-- ============================================================================

local SwallowedPlayers = {} -- [ply] = state
local SwallowedNPCs    = {} -- [npc] = state

-- ============================================================================
-- STOMACH OCCUPANT VISIBILITY ISOLATION
--   • Swallowed NPCs disappear completely when NO player is inside that stomach
--     (NEVER visible floating up in the sky!).
--   • When a player IS inside that stomach, ONLY players inside that exact same
--     stomach can see those NPCs; all outside players still see NOTHING in the sky!
-- ============================================================================

local function StomachHasAnyPlayer(stomach)
    if not IsValid(stomach) then return false end
    for ply, st in pairs(SwallowedPlayers) do
        if IsValid(ply) and st.phase == "eaten" and st.stomach == stomach then
            return true
        end
    end
    return false
end

local function ApplySwallowedNPCVisibility(npc, stomach)
    if not IsValid(npc) then return end
    local hasPly = StomachHasAnyPlayer(stomach)
    local wep = npc:GetActiveWeapon()

    npc:SetNoDraw(not hasPly)
    npc:DrawShadow(false)
    if IsValid(wep) then
        wep:SetNoDraw(not hasPly)
        wep:DrawShadow(false)
    end

    for _, ply in ipairs(player.GetAll()) do
        if IsValid(ply) then
            local st = SwallowedPlayers[ply]
            local canSee = hasPly and (st ~= nil) and (st.phase == "eaten") and (st.stomach == stomach)
            npc:SetPreventTransmit(ply, not canSee)
            if IsValid(wep) then
                wep:SetPreventTransmit(ply, not canSee)
            end
        end
    end
end

local function RefreshStomachNPCVisibility(stomach)
    if not IsValid(stomach) then return end
    for npc, st in pairs(SwallowedNPCs) do
        if IsValid(npc) and st.phase == "eaten" and st.stomach == stomach then
            ApplySwallowedNPCVisibility(npc, stomach)
        end
    end
end

local function RestoreReleasedNPCVisibility(npc, diedInside)
    if not IsValid(npc) then return end
    local wep = npc:GetActiveWeapon()
    if not diedInside then
        npc:SetNoDraw(false)
        npc:DrawShadow(true)
        if IsValid(wep) then
            wep:SetNoDraw(false)
            wep:DrawShadow(true)
        end
        for _, ply in ipairs(player.GetAll()) do
            if IsValid(ply) then
                npc:SetPreventTransmit(ply, false)
                if IsValid(wep) then
                    wep:SetPreventTransmit(ply, false)
                end
            end
        end
    else
        npc:SetNoDraw(true)
        npc:DrawShadow(false)
        if IsValid(wep) then
            wep:SetNoDraw(true)
            wep:DrawShadow(false)
        end
    end
end

hook.Add("PlayerInitialSpawn", "BarnacleGiant_HideSwallowedNPCsForNewPlayer", function(ply)
    if not IsValid(ply) then return end
    for npc, st in pairs(SwallowedNPCs) do
        if IsValid(npc) and st.phase == "eaten" then
            npc:SetPreventTransmit(ply, true)
            local wep = npc:GetActiveWeapon()
            if IsValid(wep) then wep:SetPreventTransmit(ply, true) end
        end
    end
end)

local function GetBarnacleCaptionName(barnacle)
    if not IsValid(barnacle) then return "Barnacle" end
    if barnacle.CaptionName then return barnacle.CaptionName end
    if barnacle.IsHydraBoss then return "Hydra Plant Barnacle" end
    if barnacle.IsHostileFurry then return "Hostile Furry" end
    if barnacle.IsCivilianGobbler then return "Civilian Gobbler" end
    if barnacle.IsSuspiciousPlant then return "Suspicious Plant" end
    if barnacle.IsSandBarnacle then return "Sand Barnacle" end
    if barnacle.IsCeilingLikeLike then return "Ceiling Like Like" end
    if barnacle.IsZeldaLikeLike then return "Like Like" end
    -- anything else that borrows a stomach goes by its own name (Angel is not a plant)
    local name = barnacle.PrintName
    if isstring(name) and name ~= "" then return name end
    return "Plant Barnacle"
end

--- a creature may word its own captions (ENT.Captions); the rest use the barnacle's wording
local function Caption(barnacle, key, text)
    local own = IsValid(barnacle) and barnacle.Captions
    return own and own[key] or text
end

local function GetBarnacleCaptionColor(barnacle, urgent)
    if IsValid(barnacle) and barnacle.CaptionColor then
        return barnacle.CaptionColor
    elseif IsValid(barnacle) and barnacle.IsSandBarnacle then
        return urgent and "255,145,80" or "240,210,140"
    elseif IsValid(barnacle) and barnacle.IsCeilingLikeLike then
        return urgent and "255,115,95" or "255,185,75"
    elseif IsValid(barnacle) and barnacle.IsZeldaLikeLike then
        return urgent and "255,115,105" or "235,155,140"
    end
    return urgent and "255,130,95" or "175,235,140"
end

--- Accessibility Closed Captions broadcaster for ALL Barnacles & Creatures.
--- Displays native Source Closed Captions (`gui.AddCaption`) for nearby players & swallowed victims,
--- with optional per-entity cooldown throttling so ambient/rapid hits stay clean and readable.
function BARNACLE_GIANT.EmitCaption(originOrEnt, text, duration, radius, colorStr, cooldownKey, cooldownSec, onlyRecipient, excludePly)
    if not text or text == "" then return end
    if BARNACLE_GIANT.ShowCreatureCaptions and not BARNACLE_GIANT.ShowCreatureCaptions() then return end

    local ent = isentity(originOrEnt) and IsValid(originOrEnt) and originOrEnt or nil
    local pos = ent and ent:GetPos() or (isvector(originOrEnt) and originOrEnt or nil)

    if ent and cooldownKey and cooldownSec and cooldownSec > 0 then
        local now = CurTime()
        ent.BG_CaptionCD = ent.BG_CaptionCD or {}
        if now < (ent.BG_CaptionCD[cooldownKey] or 0) then return end
        ent.BG_CaptionCD[cooldownKey] = now + cooldownSec
    end

    local recipients = {}
    local seen = {}

    if IsValid(onlyRecipient) and onlyRecipient:IsPlayer() then
        recipients[1] = onlyRecipient
    else
        local r2 = (radius or 1100) * (radius or 1100)
        for _, ply in ipairs(player.GetAll()) do
            if IsValid(ply) and ply ~= excludePly then
                local inRange = (not pos) or (ply:GetPos():DistToSqr(pos) <= r2)
                local insideThis = ent and SwallowedPlayers[ply] and SwallowedPlayers[ply].barnacle == ent
                if (inRange or insideThis) and not seen[ply] then
                    seen[ply] = true
                    recipients[#recipients + 1] = ply
                end
            end
        end
    end

    if #recipients == 0 then return end
    -- so the automatic sound captions (sv_tbmg_captions.lua) do not say it twice
    for _, ply in ipairs(recipients) do ply.TBMG_ExplicitCaption = CurTime() end

    net.Start("BarnacleGiant_Caption")
        net.WriteString(text)
        net.WriteFloat(duration or 2.5)
        net.WriteString(colorStr or "175,235,140")
    net.Send(recipients)
end

local UNEATABLE_NPC_CLASSES = {
    npc_combinegunship  = true,
    npc_helicopter      = true,
    npc_combinedropship = true,
    npc_strider         = true,
    npc_barnacle        = true,
    npc_turret_floor    = true,
    npc_turret_ceiling  = true,
    npc_combine_camera  = true,
    npc_rollermine      = true,
    npc_cscanner        = true,
    npc_clawscanner     = true,
    npc_manhack         = true,
    npc_antlionguard    = true,
    npc_bullseye        = true,
    npc_crow            = true,
    npc_pigeon          = true,
    npc_seagull         = true,
}

function BARNACLE_GIANT.GetSwallowState(ply)
    if not IsValid(ply) then return nil end
    return SwallowedPlayers[ply]
end

function BARNACLE_GIANT.IsPlayerSwallowed(ply)
    return IsValid(ply) and SwallowedPlayers[ply] ~= nil
end

function BARNACLE_GIANT.IsNPCSwallowed(npc)
    return IsValid(npc) and SwallowedNPCs[npc] ~= nil
end

function BARNACLE_GIANT.GetNPCHolder(npc)
    local state = SwallowedNPCs[npc]
    if state then return state.barnacle, state.phase == "eaten" end
end

function BARNACLE_GIANT.IsPlayerTrappedAnywhere(ply)
    if not IsValid(ply) or not ply:IsPlayer() then return false end
    if SwallowedPlayers[ply] ~= nil then return true end
    return ply:GetNWBool("BG_Swallowed", false)
        or ply:GetNWBool("TBMG_FrogTrapped", false)
        or ply:GetNWBool("TBMG_EchidnaTrapped", false)
        or ply:GetNWBool("TBMG_BigFurryTrapped", false)
        or ply:GetNWBool("TBMG_FurryGrabbed", false)
        or ply:GetNWBool("TBMG_VenusTrapped", false)
        or ply:GetNWBool("TBMG_FireBabaTrapped", false)
        or ply:GetNWBool("TBMG_DekuTrapped", false)
        or ply:GetNWBool("TBMG_GobblerGrabbed", false)
        or ply:GetNWBool("TBMG_InDragon", false)
end

function BARNACLE_GIANT.CanGrabPlayer(ply, barnacle)
    if (TBMG_IsAIDisabled and TBMG_IsAIDisabled()) or (TBMG_IgnorePlayers and TBMG_IgnorePlayers()) then return false end
    if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return false end
    if SwallowedPlayers[ply] ~= nil then return false end
    if ply:GetNWBool("TBMG_FrogTrapped", false)
        or ply:GetNWBool("TBMG_EchidnaTrapped", false)
        or ply:GetNWBool("TBMG_BigFurryTrapped", false)
        or ply:GetNWBool("TBMG_FurryGrabbed", false)
        or ply:GetNWBool("TBMG_VenusTrapped", false)
        or ply:GetNWBool("TBMG_FireBabaTrapped", false)
        or ply:GetNWBool("TBMG_DekuTrapped", false)
        or ply:GetNWBool("TBMG_GobblerGrabbed", false)
        or ply:GetNWBool("TBMG_InDragon", false) then
        return false
    end
    if ply:InVehicle() then return false end
    if ply:GetMoveType() == MOVETYPE_NOCLIP then return false end
    if CurTime() < (ply.BG_ImmuneUntil or 0) then return false end
    if IsValid(barnacle) and barnacle.HasCapacityFor and not barnacle:HasCapacityFor(ply) then
        return false
    end
    return true
end

function BARNACLE_GIANT.CanGrabNPC(ent, barnacle)
    if not TBMG_IsNPC(ent) then return false end
    if ent:Health() <= 0 then return false end
    if SwallowedNPCs[ent] ~= nil then return false end
    if ent.TBMG_FrogCaptured or ent.TBMG_VenusCaptured then return false end
    -- Angel has a stomach of his own, but he can still be eaten
    if (ent.IsGiantBarnacle and not ent.IsAngelWolf) or ent.BG_BullseyeOwner then return false end
    if UNEATABLE_NPC_CLASSES[ent:GetClass()] then return false end
    if CurTime() < (ent.BG_ImmuneUntil or 0) then return false end

    local cv = GetConVar("barnacle_eat_npcs")
    if cv and not cv:GetBool() then return false end
    if IsValid(barnacle) then
        if not barnacle:GetNWBool("BG_OptEatNPCs", true) then return false end
        if barnacle.HasCapacityFor and not barnacle:HasCapacityFor(ent) then return false end
    end
    return true
end

function BARNACLE_GIANT.CanGrabTarget(ent, barnacle)
    if not IsValid(ent) then return false end
    if ent:IsPlayer() then
        return BARNACLE_GIANT.CanGrabPlayer(ent, barnacle)
    elseif TBMG_IsNPC(ent) then
        return BARNACLE_GIANT.CanGrabNPC(ent, barnacle)
    end
    return false
end

local function GetEscapePunchCount()
    local cv = GetConVar("barnacle_punches_escape")
    return math.Clamp(cv and cv:GetInt() or CONFIG.PunchesToEscape or 15, 3, 40)
end

local function GetChewDamage()
    local cv = GetConVar("barnacle_chew_damage")
    return math.Clamp(cv and cv:GetInt() or CONFIG.ChewDamage or 5, 1, 50)
end

local function ShouldLockWeapons()
    local cv = GetConVar("barnacle_lock_weapons")
    return (not cv) or cv:GetBool()
end

--- Networks eaten state cleanly (sends internal struggleFrac 0..1 ONLY for heartbeat pacing — NO numbers shown on HUD!)
local function SyncPlayerState(ply, state)
    if not IsValid(ply) then return end
    local maxP = GetEscapePunchCount()
    net.Start("BarnacleGiant_State")
        if state and state.phase == "eaten" then
            local isSand = (state.isSandBarnacle == true)
            local atTop  = (not isSand) or (IsValid(state.stomach) and state.stomach.IsInTopEscapeZone and state.stomach:IsInTopEscapeZone(ply) == true) or false
            net.WriteBool(true)
            net.WriteBool(state.isChewing == true)
            net.WriteFloat(math.Clamp((state.punches or 0) / math.max(1, maxP), 0, 1))
            net.WriteEntity(IsValid(state.stomach) and state.stomach or NULL)
            net.WriteBool(isSand)
            net.WriteBool(atTop)
        else
            net.WriteBool(false)
            net.WriteBool(false)
            net.WriteFloat(0)
            net.WriteEntity(NULL)
            net.WriteBool(false)
            net.WriteBool(false)
        end
    net.Send(ply)
end

-- ============================================================================
-- WEAPON SNAPSHOT, CONFISCATION, LOCK, & RESTORATION
-- ============================================================================

local function SaveAndLockWeapons(ply, state)
    state.savedWeapons = {}
    state.savedAmmo    = {}
    state.savedWalk    = TBMG_SLOW.Normal(ply)
    state.savedRun     = select(2, TBMG_SLOW.Normal(ply))
    state.savedJump    = select(3, TBMG_SLOW.Normal(ply))
    state.didLockWeps  = ShouldLockWeapons()

    local activeWep = ply:GetActiveWeapon()
    state.savedActive = IsValid(activeWep) and activeWep:GetClass() or ""

    if not state.didLockWeps then return end

    for _, wep in ipairs(ply:GetWeapons()) do
        if IsValid(wep) then
            state.savedWeapons[#state.savedWeapons + 1] = {
                class = wep:GetClass(),
                clip1 = wep:Clip1(),
                clip2 = wep:Clip2(),
            }
        end
    end

    local ammoTbl = ply:GetAmmo()
    if istable(ammoTbl) then
        for ammoId, count in pairs(ammoTbl) do
            if count and count > 0 then
                state.savedAmmo[ammoId] = count
            end
        end
    end

    ply.BG_WeaponsLocked = false
    ply:StripWeapons()
    local fists = ply:Give("weapon_fists")
    if IsValid(fists) then
        ply:SelectWeapon("weapon_fists")
    end
    ply.BG_WeaponsLocked = true
end

local function RestoreWeapons(ply, state)
    if not IsValid(ply) or not state then return end

    ply.BG_WeaponsLocked = false
    ply:SetNoDraw(false)
    ply:SetWalkSpeed(state.savedWalk or 200)
    ply:SetRunSpeed(state.savedRun or 400)
    ply:SetJumpPower(state.savedJump or 200)

    if not ply:Alive() or not state.didLockWeps then return end

    ply:StripWeapons()
    ply:RemoveAllAmmo()

    for _, wInfo in ipairs(state.savedWeapons or {}) do
        local given = ply:Give(wInfo.class, true)
        if IsValid(given) then
            if wInfo.clip1 and wInfo.clip1 >= 0 then given:SetClip1(wInfo.clip1) end
            if wInfo.clip2 and wInfo.clip2 >= 0 then given:SetClip2(wInfo.clip2) end
        end
    end

    for ammoId, count in pairs(state.savedAmmo or {}) do
        ply:SetAmmo(count, ammoId)
    end

    if state.savedActive and state.savedActive ~= "" and ply:HasWeapon(state.savedActive) then
        ply:SelectWeapon(state.savedActive)
    end
end

-- ============================================================================
-- PLAYER GRAB, STOMACH TELEPORT, & RELEASE
-- ============================================================================

function BARNACLE_GIANT.BeginGrab(ply, barnacle)
    if not BARNACLE_GIANT.CanGrabPlayer(ply, barnacle) or not IsValid(barnacle) then return nil end

    local state = {
        barnacle     = barnacle,
        stomach      = nil,
        phase        = "grabbed",
        punches      = 0,
        lastPunch    = 0,
        isChewing    = false,
        nextChewTime = 0,
        chewEndTime  = 0,
        chewDmgDone  = false,
        nextAcidSnd  = 0,
        savedPos     = ply:GetPos(),
    }

    SwallowedPlayers[ply] = state
    SaveAndLockWeapons(ply, state)

    ply:SetNWBool("BG_Swallowed", true)
    ply:SetMoveType(MOVETYPE_NONE)
    ply:SetVelocity(Vector(0, 0, 0))
    return state
end

function BARNACLE_GIANT.EnterEatenState(ply, barnacle, stomachEnt, slotOffset)
    if not IsValid(ply) or not ply:Alive() then return end
    local state = SwallowedPlayers[ply]
    if not state then
        state = BARNACLE_GIANT.BeginGrab(ply, barnacle)
        if not state then return end
    end

    local now = CurTime()
    state.barnacle          = barnacle
    state.stomach           = IsValid(stomachEnt) and stomachEnt or nil
    state.isSandBarnacle    = IsValid(barnacle) and (barnacle.IsSandBarnacle == true) or false
    state.phase             = "eaten"
    state.punches           = 0
    state.lastValidTopPunch = now
    state.lastTopZoneState  = true
    state.nextJumpClimb     = 0
    state.isChewing         = false
    state.nextChewTime      = now + 1.8
    state.chewEndTime       = 0
    state.chewDmgDone       = false
    state.nextAcidSnd       = now + 2.4

    ply:SetNWBool("BG_Swallowed", true)
    ply:SetNWEntity("BG_ActiveStomach", IsValid(stomachEnt) and stomachEnt or NULL)
    ply:SetCustomCollisionCheck(true)
    ply:CollisionRulesChanged()

    if IsValid(stomachEnt) then
        ply:SetNoDraw(false)
        ply:SetMoveType(MOVETYPE_WALK)
        ply:SetPos(stomachEnt:GetSpawnPoint(slotOffset or 0))
        ply:SetVelocity(Vector(0, 0, 0))
        if state.isSandBarnacle then
            ply:SetWalkSpeed(165)
            ply:SetRunSpeed(210)
            ply:SetJumpPower(268) -- Crisp platform-to-platform climbing up the curvy slimy S-bends!
            ply:SetEyeAngles(Angle(6, 0, 0)) -- Look straight down the first right-turn bend!
        else
            ply:SetWalkSpeed(175)
            ply:SetRunSpeed(225)
            ply:SetJumpPower(190)
        end
        ply:EmitSound(BARNACLE_GIANT.PickRandom(CONFIG.Sounds.water_splash), 82, 92, 0.9, CHAN_AUTO)
        ply:EmitSound(CONFIG.Sounds.acid_loop, 64, 100, 0.50, CHAN_STATIC)
        local cName = GetBarnacleCaptionName(barnacle)
        local cCol  = GetBarnacleCaptionColor(barnacle, false)
        BARNACLE_GIANT.EmitCaption(ply, Caption(barnacle, "splash", "[Splash into " .. cName .. " stomach acid]"), 2.6, 0, cCol, "stomach_splash", 1.5, ply)
    end

    if state.didLockWeps and ply:HasWeapon("weapon_fists") then
        ply:SelectWeapon("weapon_fists")
    end

    if IsValid(barnacle) and barnacle.RegisterSwallowedVictim then
        barnacle:RegisterSwallowedVictim(ply)
    end

    if IsValid(stomachEnt) then
        RefreshStomachNPCVisibility(stomachEnt)
    end

    SyncPlayerState(ply, state)
end

function BARNACLE_GIANT.ReleaseVictim(ply, escapedByPunch, diedInside)
    local state = SwallowedPlayers[ply]
    if not state then return end

    local barnacle   = state.barnacle
    local oldStomach = state.stomach
    SwallowedPlayers[ply] = nil
    if IsValid(oldStomach) then
        RefreshStomachNPCVisibility(oldStomach)
    end

    if IsValid(ply) then
        ply:StopSound(CONFIG.Sounds.acid_loop)
        ply:StopSound(CONFIG.Sounds.heartbeat)
        ply:SetNWBool("BG_Swallowed", false)
        ply:SetNWEntity("BG_ActiveStomach", NULL)
        ply:CollisionRulesChanged()
        ply:SetNoDraw(false)

        SyncPlayerState(ply, nil)

        if not diedInside then
            -- Brief 1.2s launch immunity so the victim clears the mouth without awkward 4-second hesitation!
            ply.BG_ImmuneUntil = CurTime() + 1.2

            local exitPos = state.savedPos
            local ejectVel = Vector(0, 0, 120)
            if IsValid(barnacle) and barnacle.GetSpitOutTransform then
                exitPos, ejectVel = barnacle:GetSpitOutTransform()
            end

            ply:SetMoveType(MOVETYPE_WALK)
            if exitPos then ply:SetPos(exitPos) end
            RestoreWeapons(ply, state)
            ply:SetVelocity(ejectVel or Vector(0, 0, 120))

            if escapedByPunch and IsValid(barnacle) then
                barnacle:EmitSound(BARNACLE_GIANT.PickRandom(CONFIG.Sounds.bark), 90, 92, 1.0, CHAN_VOICE)
                local cName = GetBarnacleCaptionName(barnacle)
                BARNACLE_GIANT.EmitCaption(barnacle, Caption(barnacle, "spit", "[" .. cName .. " spits victim out]"), 2.6, 1100, GetBarnacleCaptionColor(barnacle, true), "spit_out", 0.6)
                if barnacle.OnVictimEscaped then barnacle:OnVictimEscaped(ply) end
            end
        else
            ply.BG_WeaponsLocked = false
            ply:SetWalkSpeed(state.savedWalk or 200)
            ply:SetRunSpeed(state.savedRun or 400)
            ply:SetJumpPower(state.savedJump or 200)
        end
    end

    if IsValid(barnacle) and barnacle.UnregisterSwallowedVictim then
        barnacle:UnregisterSwallowedVictim(ply, diedInside)
    end
end

-- ============================================================================
-- NPC & HEADCRAB GRAB, STOMACH PLACEMENT (VISIBLE TO PLAYERS INSIDE!), & DIGESTION
-- ============================================================================

function BARNACLE_GIANT.BeginNPCGrab(npc, barnacle)
    if not BARNACLE_GIANT.CanGrabNPC(npc, barnacle) or not IsValid(barnacle) then return nil end

    local state = {
        barnacle     = barnacle,
        stomach      = nil,
        isHeadcrab   = BARNACLE_GIANT.IsHeadcrabClass(npc:GetClass()),
        phase        = "grabbed",
        isChewing    = false,
        nextChewTime = 0,
        chewEndTime  = 0,
        chewDmgDone  = false,
        savedMove    = npc:GetMoveType(),
        savedPos     = npc:GetPos(),
        slotOffset   = math.random(1, 12),
    }

    SwallowedNPCs[npc] = state
    npc:SetMoveType(MOVETYPE_NONE)
    npc:ClearSchedule()
    npc:SetNPCState(NPC_STATE_SCRIPT)
    return state
end

function BARNACLE_GIANT.EnterNPCEaten(npc, barnacle, stomachEnt)
    if not IsValid(npc) or npc:Health() <= 0 then return end
    local state = SwallowedNPCs[npc]
    if not state then
        state = BARNACLE_GIANT.BeginNPCGrab(npc, barnacle)
        if not state then return end
    end

    local now = CurTime()
    state.barnacle     = barnacle
    state.stomach      = IsValid(stomachEnt) and stomachEnt or nil
    state.phase        = "eaten"
    state.isChewing    = false
    state.nextChewTime = now + math.Rand(1.5, 3.0)
    state.chewEndTime  = 0
    state.chewDmgDone  = false

    npc:SetNWBool("BG_Swallowed", true)
    npc:SetNWEntity("BG_ActiveStomach", IsValid(stomachEnt) and stomachEnt or NULL)
    npc:SetCustomCollisionCheck(true)
    npc:CollisionRulesChanged()

    -- Place the swallowed NPC/Headcrab inside the stomach chamber, but hide it completely from
    -- outside players — ONLY players actually inside THIS exact stomach can see them!
    if IsValid(stomachEnt) then
        npc:SetNotSolid(true)
        local spawnPt = stomachEnt:GetSpawnPoint(state.slotOffset)
        npc:SetPos(spawnPt)
        npc:SetMoveType(MOVETYPE_NONE)
        npc:ClearSchedule()
        npc:SetNPCState(NPC_STATE_SCRIPT)

        state.exploreLocalPos  = spawnPt - stomachEnt:GetPos()
        state.explorePath      = nil
        state.exploreStep      = 1
        state.explorePauseEnd  = now + math.Rand(0.4, 1.4)
        state.exploreYaw       = math.Rand(0, 360)
        state.exploreSpeed     = state.isHeadcrab and math.Rand(58, 78) or math.Rand(68, 96)
        state.lastExploreThink = now

        ApplySwallowedNPCVisibility(npc, stomachEnt)
    else
        npc:SetNoDraw(true)
        npc:DrawShadow(false)
        npc:SetNotSolid(true)
    end

    if IsValid(barnacle) and barnacle.RegisterSwallowedVictim then
        barnacle:RegisterSwallowedVictim(npc)
    end
end

function BARNACLE_GIANT.ReleaseNPCVictim(npc, diedInside)
    local state = SwallowedNPCs[npc]
    if not state then return end

    local barnacle = state.barnacle
    SwallowedNPCs[npc] = nil

    if IsValid(npc) then
        npc:SetNWBool("BG_Swallowed", false)
        npc:SetNWEntity("BG_ActiveStomach", NULL)
        RestoreReleasedNPCVisibility(npc, diedInside)
        npc:SetNotSolid(false)

        if not diedInside and npc:Health() > 0 then
            npc.BG_ImmuneUntil = CurTime() + 1.4
            local exitPos = state.savedPos
            if IsValid(barnacle) and barnacle.GetSpitOutTransform then
                exitPos = barnacle:GetSpitOutTransform()
            end
            npc:SetMoveType(state.savedMove or MOVETYPE_STEP)
            if exitPos then
                npc:SetPos(exitPos)
                npc:DropToFloor()
            end
            npc:SetNPCState(NPC_STATE_ALERT)
            npc:ClearSchedule()
        end
    end

    if IsValid(barnacle) and barnacle.UnregisterSwallowedVictim then
        barnacle:UnregisterSwallowedVictim(npc, diedInside)
    end
end

function BARNACLE_GIANT.ReleaseAnyVictim(ent, escapedByPunch, diedInside)
    if not IsValid(ent) then return end
    if ent:IsPlayer() then
        BARNACLE_GIANT.ReleaseVictim(ent, escapedByPunch, diedInside)
    elseif ent:IsNPC() then
        BARNACLE_GIANT.ReleaseNPCVictim(ent, diedInside)
    end
end

-- ============================================================================
-- STRICT ANTI-GLITCH LOCKS WHILE EATEN (NO NOCLIP, NO DELETING, NO UNDO, NO SPAWNING!)
-- ============================================================================

local function IsProtectedStomachEntity(ent)
    if not IsValid(ent) then return false end
    local cls = ent:GetClass()
    return cls == "ent_barnacle_stomach" or cls == "ent_barnacle_sand_stomach" or cls == "ent_barnacle_hydra_stomach" or cls == "ent_angel_stomach" or cls == "ent_tbmg_dragon_stomach" or ent.BG_StomachWall ~= nil or ent:GetNWBool("BG_IsStomachWall", false)
end

hook.Add("PlayerNoClip", "BarnacleGiant_DisableNoclipWhenEaten", function(ply, desired)
    if desired and IsValid(ply) and SwallowedPlayers[ply] ~= nil then
        return false
    end
end)

hook.Add("CanProperty", "BarnacleGiant_BlockDeleteAndProperties", function(ply, property, ent)
    if IsProtectedStomachEntity(ent) then return false end
    if IsValid(ply) and SwallowedPlayers[ply] ~= nil then return false end
end)

hook.Add("CanTool", "BarnacleGiant_BlockToolgunWhenEaten", function(ply, tr)
    if tr and IsProtectedStomachEntity(tr.Entity) then return false end
    if IsValid(ply) and SwallowedPlayers[ply] ~= nil then return false end
end)

hook.Add("CanUndo", "BarnacleGiant_BlockUndoWhenEaten", function(ply)
    if IsValid(ply) and SwallowedPlayers[ply] ~= nil then return false end
end)

hook.Add("PhysgunPickup", "BarnacleGiant_BlockPhysgunInStomach", function(ply, ent)
    if IsProtectedStomachEntity(ent) then return false end
    if IsValid(ply) and SwallowedPlayers[ply] ~= nil then return false end
end)

local BLOCKED_SPAWN_HOOKS = {
    "PlayerSpawnProp",
    "PlayerSpawnNPC",
    "PlayerSpawnSENT",
    "PlayerSpawnRagdoll",
    "PlayerSpawnVehicle",
    "PlayerSpawnEffect",
    "PlayerSpawnObject",
    "PlayerSpawnSWEP",
}
for _, hName in ipairs(BLOCKED_SPAWN_HOOKS) do
    hook.Add(hName, "BarnacleGiant_BlockSpawnWhenEaten_" .. hName, function(ply)
        if IsValid(ply) and SwallowedPlayers[ply] ~= nil then
            return false
        end
    end)
end

hook.Add("PlayerSwitchWeapon", "BarnacleGiant_LockFistsSwitch", function(ply, _, newWep)
    if IsValid(ply) and ply.BG_WeaponsLocked then
        if not IsValid(newWep) or newWep:GetClass() ~= "weapon_fists" then
            return true
        end
    end
end)

hook.Add("PlayerCanPickupWeapon", "BarnacleGiant_LockFistsPickup", function(ply, wep)
    if IsValid(ply) and ply.BG_WeaponsLocked then
        if not IsValid(wep) or wep:GetClass() ~= "weapon_fists" then
            return false
        end
    end
end)

hook.Add("PlayerGiveSWEP", "BarnacleGiant_BlockGiveSWEP", function(ply)
    if IsValid(ply) and ply.BG_WeaponsLocked then return false end
end)

-- ============================================================================
-- INSIDE-DAMAGE IMMUNITY + NPC BULLSEYE DAMAGE FORWARDING
-- ============================================================================

hook.Add("EntityTakeDamage", "BarnacleGiant_DamageAndBullseyeBridge", function(target, dmginfo)
    if not IsValid(target) then return end

    -- 1. Forward damage dealt by outside NPCs/players to a Plant/Hydra Barnacle's hidden `npc_bullseye`!
    if IsValid(target.BG_BullseyeOwner) then
        local plant = target.BG_BullseyeOwner
        local attacker = dmginfo:GetAttacker()
        local inflictor = dmginfo:GetInflictor()

        -- Strictly block self-damage from the Plant/Hydra Barnacle's own acid spit or shockwaves!
        if attacker == plant or inflictor == plant
            or (IsValid(inflictor) and inflictor:GetClass() == "grenade_spit" and (inflictor:GetOwner() == plant or attacker == plant))
            or (IsValid(inflictor) and inflictor:GetOwner() == plant and not dmginfo:IsDamageType(DMG_BLAST))
        then
            dmginfo:SetDamage(0)
            return true
        end

        -- Block swallowed victims from hurting the bullseye from inside
        if IsValid(attacker) then
            if attacker:IsPlayer() and SwallowedPlayers[attacker] and SwallowedPlayers[attacker].barnacle == plant then
                dmginfo:SetDamage(0)
                return true
            elseif attacker:IsNPC() and SwallowedNPCs[attacker] and SwallowedNPCs[attacker].barnacle == plant then
                dmginfo:SetDamage(0)
                return true
            end
        end

        if not plant.IsDead then
            plant:TakeDamageInfo(dmginfo)
        end
        target:SetHealth(99999)
        dmginfo:SetDamage(0)
        return true
    end

    -- 2. Protect Plant Barnacle from being damaged by its OWN swallowed victims inside!
    if target.IsGiantBarnacle then
        local attacker = dmginfo:GetAttacker()
        if IsValid(attacker) then
            if attacker:IsPlayer() and SwallowedPlayers[attacker] and SwallowedPlayers[attacker].barnacle == target then
                dmginfo:SetDamage(0)
                return true
            elseif attacker:IsNPC() and SwallowedNPCs[attacker] and SwallowedNPCs[attacker].barnacle == target then
                dmginfo:SetDamage(0)
                return true
            end
        end
        local inflictor = dmginfo:GetInflictor()
        if IsValid(inflictor) and IsValid(inflictor:GetOwner()) and inflictor:GetOwner():IsPlayer() then
            local st = SwallowedPlayers[inflictor:GetOwner()]
            if st and st.barnacle == target then
                dmginfo:SetDamage(0)
                return true
            end
        end
    end
end)

-- ============================================================================
-- SAND BARNACLE CURVY DIGESTIVE TUBE PHYSICS: STANDABLE PLATFORMS + PERISTALSIS!
-- ============================================================================

hook.Add("SetupMove", "BarnacleGiant_SandStomachVerticalPhysics", function(ply, mv, cmd)
    if not IsValid(ply) or not ply:Alive() then return end
    local state = SwallowedPlayers[ply]
    if not state or state.phase ~= "eaten" or not state.isSandBarnacle then return end
    if not IsValid(state.stomach) then return end

    local dt  = FrameTime()
    local vel = mv:GetVelocity()

    -- Gentle slimy peristalsis slowly pushes you along each curvy S-bend toward the next drop!
    if state.stomach.GetPeristalsisPush then
        local push = state.stomach:GetPeristalsisPush(ply)
        if push:LengthSqr() > 0.1 then
            vel.x = vel.x + push.x * dt * 2.2
            vel.y = vel.y + push.y * dt * 2.2
        end
    end

    -- Softly cushion downward falls through drop chutes so sliding deeper feels slimy & smooth (no fall slam!)
    if vel.z < -185 then
        vel.z = Lerp(math.min(1, dt * 10), vel.z, -185)
    end

    mv:SetVelocity(vel)
end)

-- ============================================================================
-- PUNCH-OUT ESCAPE (TOP-ZONE ONLY + 12s RESET FOR SAND BARNACLE!)
-- ============================================================================

hook.Add("KeyPress", "BarnacleGiant_PunchEscapeQTE", function(ply, key)
    if key ~= IN_ATTACK and key ~= IN_ATTACK2 then return end
    if not IsValid(ply) or not ply:Alive() then return end

    local state = SwallowedPlayers[ply]
    if not state or state.phase ~= "eaten" then return end

    local now = CurTime()
    if now < (state.lastPunch or 0) + (CONFIG.PunchCooldown or 0.30) then return end
    state.lastPunch = now

    -- Sand Barnacle Rule: punching below the top escape zone makes ZERO difference!
    if state.isSandBarnacle and IsValid(state.stomach) and state.stomach.IsInTopEscapeZone then
        if not state.stomach:IsInTopEscapeZone(ply) then
            ply:EmitSound(BARNACLE_GIANT.PickRandom(CONFIG.Sounds.punch_flesh), 74, math.random(68, 78), 0.65, CHAN_AUTO)
            ply:ViewPunch(Angle(math.Rand(-0.8, 0.8), math.Rand(-1.2, 1.2), 0))
            BARNACLE_GIANT.EmitCaption(ply, "[Muffled stomach punch]", 2.0, 0, "240,210,140", "muffled_punch", 2.0, ply)
            return
        end
    end

    local maxP = GetEscapePunchCount()
    state.punches = (state.punches or 0) + 1
    state.lastValidTopPunch = now
    local frac = state.punches / math.max(1, maxP)

    -- Squishy fleshy punch feedback that intensifies as you get closer to forcing a gag!
    local pitch = math.Round(Lerp(frac, 94, 114) + math.random(-4, 4))
    ply:EmitSound(BARNACLE_GIANT.PickRandom(CONFIG.Sounds.punch_flesh), 84, pitch, 0.95, CHAN_AUTO)
    ply:ViewPunch(Angle(math.Rand(-2.2, 2.2), math.Rand(-3.0, 3.0), math.Rand(-1.8, 1.8)))
    BARNACLE_GIANT.EmitCaption(ply, "[Fleshy stomach punch]", 1.8, 0, "255,225,130", "stomach_punch", 1.6, ply)

    if IsValid(state.barnacle) then
        if state.punches % 3 == 0 or frac >= 0.8 then
            state.barnacle:EmitSound(BARNACLE_GIANT.PickRandom(CONFIG.Sounds.bark), 88, math.random(88, 106), 0.9, CHAN_VOICE)
            local cName = GetBarnacleCaptionName(state.barnacle)
            BARNACLE_GIANT.EmitCaption(state.barnacle, Caption(state.barnacle, "gag", "[" .. cName .. " gagging sound]"), 2.2, 1000, GetBarnacleCaptionColor(state.barnacle, true), "gagging", 1.5)
        end
        if state.barnacle.OnVictimPunch then
            state.barnacle:OnVictimPunch(ply, state.punches, maxP)
        end
    end

    if IsValid(state.stomach) and state.stomach.PulseConvulsion then
        state.stomach:PulseConvulsion()
    end

    if state.punches >= maxP then
        BARNACLE_GIANT.ReleaseVictim(ply, true, false)
    else
        SyncPlayerState(ply, state)
    end
end)

hook.Add("PlayerDeath", "BarnacleGiant_CleanupOnDeath", function(ply)
    if IsValid(ply) and SwallowedPlayers[ply] then
        BARNACLE_GIANT.ReleaseVictim(ply, false, true)
    end
end)

hook.Add("PlayerSilentDeath", "BarnacleGiant_CleanupOnSilentDeath", function(ply)
    if IsValid(ply) and SwallowedPlayers[ply] then
        BARNACLE_GIANT.ReleaseVictim(ply, false, true)
    end
end)

hook.Add("OnNPCKilled", "BarnacleGiant_CleanupDeadNPC", function(npc)
    if IsValid(npc) and SwallowedNPCs[npc] then
        BARNACLE_GIANT.ReleaseNPCVictim(npc, true)
    end
end)

hook.Add("EntityRemoved", "BarnacleGiant_CleanupRemovedNPC", function(ent)
    if SwallowedNPCs[ent] then
        BARNACLE_GIANT.ReleaseNPCVictim(ent, true)
    end
end)

hook.Add("PlayerSpawn", "BarnacleGiant_ClearDigestedBanner", function(ply)
    if not IsValid(ply) then return end
    ply.BG_WeaponsLocked = false
    ply:SetNWEntity("BG_ActiveStomach", NULL)
    if ply.BG_DigestedByBarnacle then
        ply.BG_DigestedByBarnacle = false
        net.Start("BarnacleGiant_Digested")
            net.WriteBool(false)
            net.WriteBool(false)
            net.WriteString("")
        net.Send(ply)
    end
end)

hook.Add("PlayerDisconnected", "BarnacleGiant_CleanupDisconnect", function(ply)
    if SwallowedPlayers[ply] then
        BARNACLE_GIANT.ReleaseVictim(ply, false, true)
    end
end)

-- ============================================================================
-- MASTER SWALLOW / RHYTHMIC 5-DAMAGE CHEW / MULTI-VICTIM DIGESTION LOOP
-- ============================================================================

hook.Add("Think", "BarnacleGiant_SwallowThink", function()
    local now = CurTime()

    -- 1. Swallowed Players (up to 2 together in the same red fleshy stomach!)
    for ply, state in pairs(SwallowedPlayers) do
        if not IsValid(ply) or not ply:Alive() then
            BARNACLE_GIANT.ReleaseVictim(ply, false, true)
            continue
        end

        if not IsValid(state.barnacle) or state.barnacle.IsDead then
            BARNACLE_GIANT.ReleaseVictim(ply, false, false)
            continue
        end

        -- Strictly prevent noclip while eaten
        if state.phase == "eaten" and ply:GetMoveType() == MOVETYPE_NOCLIP then
            ply:SetMoveType(MOVETYPE_WALK)
        end

        if state.didLockWeps then
            local activeWep = ply:GetActiveWeapon()
            if not IsValid(activeWep) or activeWep:GetClass() ~= "weapon_fists" then
                if not ply:HasWeapon("weapon_fists") then
                    ply.BG_WeaponsLocked = false
                    ply:Give("weapon_fists")
                    ply.BG_WeaponsLocked = true
                end
                ply:SelectWeapon("weapon_fists")
            end
        end

        if state.phase ~= "eaten" then continue end

        if IsValid(state.stomach) then
            state.stomach:ConfinePlayer(ply)
            if now >= (state.nextAcidSnd or 0) then
                state.nextAcidSnd = now + math.Rand(2.4, 4.8)
                local isGurgle = (math.random() < 0.55)
                local pool = isGurgle and CONFIG.Sounds.acid_gurgle or CONFIG.Sounds.acid_sizzle
                ply:EmitSound(BARNACLE_GIANT.PickRandom(pool), 78, math.random(92, 108), 0.78, CHAN_AUTO)
                local cName = GetBarnacleCaptionName(state.barnacle)
                local acidTxt = isGurgle and Caption(state.barnacle, "bubble", "[" .. cName .. " stomach acid bubbling]")
                    or Caption(state.barnacle, "sizzle", "[" .. cName .. " stomach acid sizzling]")
                BARNACLE_GIANT.EmitCaption(ply, acidTxt, 2.4, 0, GetBarnacleCaptionColor(state.barnacle, false), "acid_amb", 4.2, ply)
            end

            -- Sand Barnacle ONLY: live top-zone HUD sync + 12-second inactivity punch reset!
            if state.isSandBarnacle and state.stomach.IsInTopEscapeZone then
                local atTop = state.stomach:IsInTopEscapeZone(ply)
                if atTop ~= state.lastTopZoneState then
                    state.lastTopZoneState = atTop
                    SyncPlayerState(ply, state)
                end

                local resetSecs = CONFIG.SandPunchResetSeconds or 12.0
                if (state.punches or 0) > 0 and (now - (state.lastValidTopPunch or now)) >= resetSecs then
                    state.punches = 0
                    state.lastValidTopPunch = now
                    SyncPlayerState(ply, state)
                end
            end
        end

        -- Rhythmic Chewing: Chew (1.4s, 5 damage) -> Stop Chewing for 5.0 seconds -> Repeat!
        if not state.isChewing then
            if now >= (state.nextChewTime or 0) then
                state.isChewing   = true
                state.chewEndTime = now + (CONFIG.ChewAnimDuration or 1.4)
                state.chewDmgDone = false

                if state.barnacle.OnChewStart then state.barnacle:OnChewStart() end
                if IsValid(state.stomach) and state.stomach.SetChewing then state.stomach:SetChewing(true) end

                state.barnacle:EmitSound(BARNACLE_GIANT.PickRandom(CONFIG.Sounds.crunch), 88, math.random(90, 104), 0.95, CHAN_AUTO)
                ply:EmitSound(BARNACLE_GIANT.PickRandom(CONFIG.Sounds.digest), 84, math.random(92, 105), 0.9, CHAN_AUTO)
                local cName = GetBarnacleCaptionName(state.barnacle)
                local cCol  = GetBarnacleCaptionColor(state.barnacle, true)
                BARNACLE_GIANT.EmitCaption(ply, Caption(state.barnacle, "chew", "[" .. cName .. " digesting & chewing sound]"), 2.6, 0, cCol, "digest_ply", 2.0, ply)
                BARNACLE_GIANT.EmitCaption(state.barnacle, Caption(state.barnacle, "digest", "[" .. cName .. " digesting sound]"), 2.4, 1000, GetBarnacleCaptionColor(state.barnacle, false), "digest_out", 2.5, nil, ply)

                net.Start("BarnacleGiant_ChewPulse")
                net.Send(ply)

                SyncPlayerState(ply, state)
            end
        else
            if not state.chewDmgDone and now >= (state.chewEndTime - (CONFIG.ChewAnimDuration or 1.4) * 0.65) then
                state.chewDmgDone = true
                ply:ViewPunch(Angle(math.Rand(3.2, 6.0), math.Rand(-3.5, 3.5), math.Rand(-2.5, 2.5)))

                local chewDmg = GetChewDamage()
                if state.isSandBarnacle and IsValid(state.stomach) and state.stomach.GetDepthDamage then
                    -- Sand Barnacle depth-scaling damage: 5 at top -> 6 -> 7 -> 8 -> 9 -> 10 at bottom!
                    chewDmg = state.stomach:GetDepthDamage(ply)
                end
                if ply:Health() <= chewDmg then
                    local captor = state.barnacle
                    local wasSand = (state.isSandBarnacle == true)
                    ply.BG_DigestedByBarnacle = true
                    net.Start("BarnacleGiant_Digested")
                        net.WriteBool(true)
                        net.WriteBool(wasSand)
                        net.WriteString(IsValid(captor) and captor.CaptionName
                            or "the " .. (IsValid(captor) and GetBarnacleCaptionName(captor) or "Barnacle"))
                    net.Send(ply)

                    if IsValid(captor) then
                        captor:EmitSound(BARNACLE_GIANT.PickRandom(CONFIG.Sounds.gulp), 90, 88, 1.0, CHAN_AUTO)
                        local cName = GetBarnacleCaptionName(captor)
                        BARNACLE_GIANT.EmitCaption(captor, Caption(captor, "final", "[" .. cName .. " final gulp — prey digested]"), 2.8, 1100, GetBarnacleCaptionColor(captor, true), "digested_gulp", 1.0)
                        if captor.OnVictimFullyDigested then captor:OnVictimFullyDigested(true) end
                    end
                    BARNACLE_GIANT.ReleaseVictim(ply, false, true)

                    local dmg = DamageInfo()
                    ply:SetArmor(0)          -- armor would leave them alive and the death read as a suicide
                    dmg:SetDamage(chewDmg + 50)
                    dmg:SetAttacker(IsValid(captor) and captor or game.GetWorld())
                    dmg:SetInflictor(TBMG_DigestMark(IsValid(captor) and captor or game.GetWorld()))
                    dmg:SetDamageType(DMG_ACID)
                    ply:TakeDamageInfo(dmg)
                    if ply:Alive() then ply:Kill() end
                    continue
                else
                    ply:SetHealth(math.max(1, ply:Health() - chewDmg))
                    local dmg = DamageInfo()
                    dmg:SetDamage(0.01)
                    dmg:SetAttacker(state.barnacle)
                    dmg:SetInflictor(state.barnacle)
                    dmg:SetDamageType(DMG_ACID)
                    ply:TakeDamageInfo(dmg)
                end
            end

            if now >= (state.chewEndTime or 0) then
                state.isChewing    = false
                state.nextChewTime = now + (CONFIG.ChewPauseSeconds or 5.0)
                if state.barnacle.OnChewStop then state.barnacle:OnChewStop() end
                if IsValid(state.stomach) and state.stomach.SetChewing then state.stomach:SetChewing(false) end
                SyncPlayerState(ply, state)
            end
        end
    end

    -- 2. Swallowed NPCs & Headcrabs (visibly squirming in the red stomach acid until digested!)
    for npc, state in pairs(SwallowedNPCs) do
        if not IsValid(npc) or npc:Health() <= 0 then
            BARNACLE_GIANT.ReleaseNPCVictim(npc, true)
            continue
        end

        if not IsValid(state.barnacle) or state.barnacle.IsDead then
            BARNACLE_GIANT.ReleaseNPCVictim(npc, false)
            continue
        end

        if state.phase ~= "eaten" then continue end

        -- Smoothly walk & explore inside the stomach (including walking DOWN the circular tunnel into the deeper Hydra cavern!)
        if IsValid(state.stomach) then
            local stom = state.stomach
            local stomPos = stom:GetPos()
            local dt = math.Clamp(now - (state.lastExploreThink or now), 0.001, 0.1)
            state.lastExploreThink = now

            local cvExplore = GetConVar("barnacle_npc_explore_stomach")
            local canExplore = (not cvExplore) or cvExplore:GetBool()

            if canExplore and stom.PickExplorePath and stom.GetExploreFloorZ then
                local curLocal = state.exploreLocalPos or (npc:GetPos() - stomPos)
                local moving = false

                if now >= (state.explorePauseEnd or 0) then
                    if not state.explorePath or not state.explorePath[state.exploreStep or 1] then
                        state.explorePath = stom:PickExplorePath(curLocal)
                        state.exploreStep = 1
                    end

                    local goal = state.explorePath and state.explorePath[state.exploreStep or 1]
                    if goal then
                        local diff = Vector(goal.x - curLocal.x, goal.y - curLocal.y, 0)
                        local dist = diff:Length()
                        local stepDist = (state.exploreSpeed or 78) * dt

                        if dist <= math.max(10, stepDist) then
                            curLocal.x = goal.x
                            curLocal.y = goal.y
                            state.exploreStep = (state.exploreStep or 1) + 1
                            if not state.explorePath[state.exploreStep] then
                                state.explorePath = nil
                                state.explorePauseEnd = now + math.Rand(1.1, 2.6)
                            end
                        else
                            local dir = diff / dist
                            curLocal.x = curLocal.x + dir.x * stepDist
                            curLocal.y = curLocal.y + dir.y * stepDist
                            local desiredYaw = math.deg(math.atan2(dir.y, dir.x))
                            state.exploreYaw = math.ApproachAngle(state.exploreYaw or desiredYaw, desiredYaw, 210 * dt)
                            moving = true
                        end
                    end
                else
                    -- Gently glance around while pausing to inspect the stomach!
                    state.exploreYaw = (state.exploreYaw or 0) + math.sin(now * 1.4 + (state.slotOffset or 1)) * 22 * dt
                end

                curLocal.z = stom:GetExploreFloorZ(curLocal)
                state.exploreLocalPos = curLocal
                npc:SetPos(stomPos + curLocal)
                npc:SetAngles(Angle(0, state.exploreYaw or 0, 0))

                -- Drive genuine Source walking / idle animation sequence!
                local desiredAct = moving and ACT_WALK or ACT_IDLE
                local seq = npc:SelectWeightedSequence(desiredAct)
                if (not seq or seq < 0) and moving then
                    seq = npc:SelectWeightedSequence(ACT_RUN)
                end
                if seq and seq >= 0 then
                    if npc:GetSequence() ~= seq then
                        npc:ResetSequence(seq)
                        npc:SetCycle(0)
                    end
                    npc:SetPlaybackRate(moving and 1.0 or 0.75)
                    npc:FrameAdvance(dt)
                end
            else
                -- Fallback for Sand Barnacle tube
                local basePt = stom:GetSpawnPoint(state.slotOffset)
                local bob = math.sin(now * 3.0 + state.slotOffset) * 3.0
                npc:SetPos(basePt + Vector(0, 0, bob))
                npc:SetAngles(Angle(0, (now * 28 + state.slotOffset * 40) % 360, 0))
            end
        end
        npc:SetMoveType(MOVETYPE_NONE)
        npc:ClearSchedule()

        local isHydraCaptor = IsValid(state.barnacle) and (state.barnacle.IsHydraBoss == true)
        local cvHydraInt = GetConVar("hydra_npc_digest_interval")
        local hydraInterval = math.Clamp(cvHydraInt and cvHydraInt:GetFloat() or 0.45, 0.15, 5.0)
        if not state.isChewing then
            if now >= (state.nextChewTime or 0) then
                state.isChewing   = true
                state.chewEndTime = now + (isHydraCaptor and (hydraInterval * 0.5) or (CONFIG.ChewAnimDuration or 1.4))
                state.chewDmgDone = false
                if state.barnacle.OnChewStart then state.barnacle:OnChewStart() end
                if not isHydraCaptor or math.random() < 0.28 then
                    state.barnacle:EmitSound(BARNACLE_GIANT.PickRandom(CONFIG.Sounds.crunch), 86, math.random(90, 106), 0.9, CHAN_AUTO)
                    local cName = GetBarnacleCaptionName(state.barnacle)
                    BARNACLE_GIANT.EmitCaption(state.barnacle, Caption(state.barnacle, "digest", "[" .. cName .. " digesting sound]"), 2.4, 950, GetBarnacleCaptionColor(state.barnacle, false), "digest_npc", 3.5)
                end
            end
        else
            local hitFrac = isHydraCaptor and (hydraInterval * 0.22) or ((CONFIG.ChewAnimDuration or 1.4) * 0.65)
            if not state.chewDmgDone and now >= (state.chewEndTime - hitFrac) then
                state.chewDmgDone = true
                -- Hydra Boss rapidly digests NPCs (controlled by Context Menu ConVars; swallowed players remain 100% unaffected!)
                local cvHydraDmg = GetConVar("hydra_npc_digest_damage")
                local hydraDmg = math.Clamp(cvHydraDmg and cvHydraDmg:GetInt() or 10, 1, 100)
                local chewDmg = isHydraCaptor and hydraDmg or (state.isHeadcrab and 18 or (CONFIG.NPCChewDamage or 28))
                if npc:Health() <= chewDmg then
                    local captor = state.barnacle
                    local wasLarge = not state.isHeadcrab
                    if IsValid(captor) then
                        captor:EmitSound(BARNACLE_GIANT.PickRandom(CONFIG.Sounds.gulp), 88, 86, 0.95, CHAN_AUTO)
                        local cName = GetBarnacleCaptionName(captor)
                        BARNACLE_GIANT.EmitCaption(captor, Caption(captor, "final", "[" .. cName .. " gulp — prey digested]"), 2.6, 1000, GetBarnacleCaptionColor(captor, false), "digested_npc", 2.0)
                        if captor.OnVictimFullyDigested then captor:OnVictimFullyDigested(wasLarge) end
                    end
                    BARNACLE_GIANT.ReleaseNPCVictim(npc, true)
                    if IsValid(npc) then npc:Remove() end
                    continue
                else
                    npc:SetHealth(npc:Health() - chewDmg)
                end
            end

            if now >= (state.chewEndTime or 0) then
                state.isChewing    = false
                state.nextChewTime = now + (isHydraCaptor and (hydraInterval * 0.5) or (state.isHeadcrab and 3.0 or 4.2))
                if state.barnacle.OnChewStop then state.barnacle:OnChewStop() end
            end
        end
    end
end)
