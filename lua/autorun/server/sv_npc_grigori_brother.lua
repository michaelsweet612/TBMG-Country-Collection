--[[===========================================================================
    npc_grigori_brother — Server Logic (TbMg's Country Collection)
    ---------------------------------------------------------------------------
    Handles:
      1. Friendly ("Father Brother Friendly") & Hostile ("Father Brother Hostile")
         variants with clean killfeed + HUD name tagging (stock npc_monk untouched)
      2. Built-in Top Hat attachment (models/player/items/humans/top_hat.mdl)
      3. Personal Weapon Inventory:
           - Built-in: SPAS-12 Shotgun, 9mm Pistol, .357 Revolver, & Gunship RPG
           - Picks up dropped or player-given weapons (AR2, SMG, Crossbow, Annabelle)
           - Real bonemerged Metro Police `drawpistol` animation for pistol & shotgun
           - Close-range SPAS-12 double-blasts + live RPG rocket launch vs Gunships
      4. Combine Grenade Throwing:
           - Real bonemerged Combine Soldier `grenThrow` animation tossing live
             `npc_grenade_frag` at enemy clusters
      5. 10x enhanced 360-degree threat scanning, immediate Metrocop "MCPD!" yell,
         auto-patrol, wall-corner pursuit, & physical wall-licking during monologue_5
      6. All 66 mastered voice clips, isolated grenade/explosive vs general danger cries,
         horrible-aim roasts, gun-pointing warnings, 10-round player betrayal (permanent
         player-only hostility), 1-minute notice timer, and E-key command menu
===========================================================================--]]

if not SERVER then return end

NPC_GRIGORI_BROTHER = NPC_GRIGORI_BROTHER or {}
local CONFIG = NPC_GRIGORI_BROTHER.Config

-- ============================================================================
-- NETWORK STRINGS & RESOURCE PRECACHING
-- ============================================================================

util.AddNetworkString("GrigoriBrother_SpawnPrompt")
util.AddNetworkString("GrigoriBrother_FollowChoice")
util.AddNetworkString("GrigoriBrother_OpenCommandMenu")
util.AddNetworkString("GrigoriBrother_Command")
util.AddNetworkString("GrigoriBrother_Caption")
util.AddNetworkString("GrigoriBrother_StopCaption")

local function RegisterAndPrecacheAssets()
    if not CONFIG or not CONFIG.VoiceLines then return end
    for _, lines in pairs(CONFIG.VoiceLines) do
        for _, line in ipairs(lines) do
            if line.file then
                local relPath = CONFIG.SoundFolder .. line.file
                resource.AddSingleFile("sound/" .. relPath)
                util.PrecacheSound(relPath)
            end
        end
    end

    if CONFIG.TopHatModel then util.PrecacheModel(CONFIG.TopHatModel) end
    if CONFIG.DanceModel then util.PrecacheModel(CONFIG.DanceModel) end
    util.PrecacheModel("models/police.mdl")
    util.PrecacheModel("models/combine_soldier.mdl")
    util.PrecacheModel("models/weapons/w_missile_closed.mdl")

    util.PrecacheSound("weapons/shotgun/shotgun_dbl_fire7.wav")
    util.PrecacheSound("weapons/shotgun/shotgun_cock.wav")
    util.PrecacheSound("weapons/pistol/pistol_reload1.wav")
    util.PrecacheSound("weapons/rpg/rocketfire1.wav")
    util.PrecacheSound("weapons/slam/throw.wav")
    util.PrecacheSound("items/ammo_pickup.wav")
    util.PrecacheSound("physics/metal/weapon_impact_soft1.wav")
end
RegisterAndPrecacheAssets()

-- ============================================================================
-- CONSTANTS & FACTION / WEAPON TABLES
-- ============================================================================

local PRIORITY_LOW      = 1
local PRIORITY_NORMAL   = 2
local PRIORITY_HIGH     = 3
local PRIORITY_CRITICAL = 4

local ActiveBrothers = {}
local PlayerAimStats = {}

-- Non-firearm weapons ignored for "pointing a gun at him" and horrible-aim detection
local NON_FIREARM_WEAPONS = {
    gmod_tool         = true,
    gmod_camera       = true,
    weapon_physgun    = true,
    weapon_physcannon = true,
    weapon_medkit     = true,
    weapon_fists      = true,
    weapon_crowbar    = true,
    weapon_stunstick  = true,
    weapon_bugbait    = true,
    weapon_frag       = true,
    weapon_slam       = true,
    none              = true,
}

local function IsPlayerHoldingFirearm(ply)
    if not IsValid(ply) or not ply:Alive() then return false end
    local wep = ply:GetActiveWeapon()
    if not IsValid(wep) then return false end
    local cls = string.lower(wep:GetClass() or "")
    if cls == "" or NON_FIREARM_WEAPONS[cls] then return false end
    local ht = string.lower(wep.GetHoldType and (wep:GetHoldType() or "") or "")
    if ht == "normal" or ht == "melee" or ht == "melee2" or ht == "fist" or ht == "knife" or ht == "camera" or ht == "slam" or ht == "grenade" then
        return false
    end
    return true
end

local function IsAimTargetEntity(ent)
    if not IsValid(ent) then return false end
    if ent:IsNPC() and ent:Health() > 0 then return true end
    if ent:IsPlayer() and ent:Alive() then return true end
    if ent.IsSandBarnacle or ent.IsPlantBarnacle or ent.IsTBMGFurry then return true end
    return false
end

local function HasNearbyAimTargetForPlayer(ply)
    if not IsValid(ply) or not ply:Alive() then return false end
    local eyePos = ply:EyePos()
    local aimDir = ply:GetAimVector()
    for _, ent in ipairs(ents.FindInSphere(eyePos, 1250)) do
        if IsValid(ent) and ent ~= ply and IsAimTargetEntity(ent) then
            local toEnt = ent:WorldSpaceCenter() - eyePos
            local distSqr = toEnt:LengthSqr()
            if distSqr > 100 then
                toEnt:Normalize()
                if aimDir:Dot(toEnt) >= 0.72 then
                    return true
                end
            end
        end
    end
    return false
end

local FRIENDLY_NPC_CLASSES = {
    npc_citizen     = true,
    npc_alyx        = true,
    npc_barney      = true,
    npc_vortigaunt  = true,
    npc_kleiner     = true,
    npc_eli         = true,
    npc_mossman     = true,
    npc_magnusson   = true,
    npc_dog         = true,
    npc_monk        = true,
    npc_fisherman   = true,
}

local COMBINE_NPC_CLASSES = {
    npc_combine_s       = true,
    npc_metropolice     = true,
    npc_strider         = true,
    npc_hunter          = true,
    npc_manhack         = true,
    npc_cscanner        = true,
    npc_clawscanner     = true,
    npc_turret_floor    = true,
    npc_rollermine      = true,
    npc_helicopter      = true,
    npc_combinegunship  = true,
    npc_combinedropship = true,
    npc_stalker         = true,
    npc_sniper          = true,
    npc_breen           = true,
    npc_combine_camera  = true,
}

local MONSTER_NPC_CLASSES = {
    npc_zombie           = true,
    npc_zombie_torso     = true,
    npc_fastzombie       = true,
    npc_fastzombie_torso = true,
    npc_poisonzombie     = true,
    npc_zombine          = true,
    npc_headcrab         = true,
    npc_headcrab_fast    = true,
    npc_headcrab_black   = true,
    npc_antlion          = true,
    npc_antlionguard     = true,
    npc_antlion_worker   = true,
    npc_barnacle         = true,
}

-- Heavy / armored / aerial threats that make him pull an RPG out of nowhere!
local HEAVY_THREAT_CLASSES = {
    npc_combinegunship  = true,
    npc_helicopter      = true,
    npc_strider         = true,
    npc_combinedropship = true,
    npc_antlionguard    = true,
}

-- Native HL2 weapons supported directly by Source NPC AI
local NATIVE_NPC_WEAPONS = {
    weapon_ar2       = true,
    weapon_smg1      = true,
    weapon_crossbow  = true,
    weapon_annabelle = true,
    weapon_shotgun   = true,
    weapon_pistol    = true,
    weapon_357       = true,
    weapon_rpg       = true,
    weapon_alyxgun   = true,
    weapon_crowbar   = true,
    weapon_stunstick = true,
}

-- Pure non-combat sandbox tools Father's Brother ignores
local NON_COMBAT_TOOLS = {
    gmod_tool         = true,
    gmod_camera       = true,
    weapon_physgun    = true,
    weapon_physcannon = true,
    weapon_medkit     = true,
    weapon_fists      = true,
    none              = true,
}

local GRENADE_CLASSES = {
    npc_grenade_frag    = true,
    grenade_ar2         = true,
    prop_combine_ball   = true,
    npc_satchel         = true,
    npc_grenade_bugbait = true,
}

local DANGER_PROJECTILE_CLASSES = {
    rpg_missile      = true,
    crossbow_bolt    = true,
    hunter_flechette = true,
}

-- ============================================================================
-- FACTION & GEOMETRY HELPERS
-- ============================================================================

local function IsNativeNPCWeapon(wepClass)
    if not wepClass or wepClass == "" then return false end
    return NATIVE_NPC_WEAPONS[wepClass] == true
end

--- Father's Brother doesn't care if a weapon is NPC-incompatible!
--- He can pick up and shoot ANY combat weapon or player-only SWEP.
local function IsWeaponUsableByBrother(wepClass)
    if not wepClass or wepClass == "" then return false end
    if NON_COMBAT_TOOLS[wepClass] then return false end
    if NATIVE_NPC_WEAPONS[wepClass] then return true end
    if weapons.GetStored(wepClass) ~= nil then return true end
    for _, v in pairs(list.Get("NPCUsableWeapons") or {}) do
        if v.class == wepClass then return true end
    end
    -- Allow any HL2/GMod weapon_* entity class even if not in NPCUsableWeapons
    return string.StartWith(string.lower(wepClass), "weapon_")
end

--- Extracts firing stats & world model from any player-only / custom SWEP so
--- Father's Brother can visibly hold and actually shoot it in combat!
local function CaptureWeaponMeta(wepEnt, wepClass)
    local stored = weapons.GetStored(wepClass) or {}
    local prim = (IsValid(wepEnt) and istable(wepEnt.Primary) and wepEnt.Primary)
        or (istable(stored.Primary) and stored.Primary)
        or {}

    local worldModel = ""
    if IsValid(wepEnt) and wepEnt.GetWeaponWorldModel then
        worldModel = wepEnt:GetWeaponWorldModel() or ""
    end
    if worldModel == "" and isstring(stored.WorldModel) then
        worldModel = stored.WorldModel
    end
    if worldModel == "" or not util.IsValidModel(worldModel) then
        worldModel = "models/weapons/w_smg1.mdl"
    end

    local dmg = tonumber(prim.Damage) or (IsValid(wepEnt) and tonumber(wepEnt.Damage)) or tonumber(stored.Damage) or 22
    dmg = math.Clamp(dmg, 8, 95)

    local numShots = tonumber(prim.NumShots) or tonumber(prim.NumberofShots) or 1
    numShots = math.Clamp(math.floor(numShots), 1, 10)

    local delay = tonumber(prim.Delay)
    if not delay or delay <= 0 then
        local rpm = tonumber(prim.RPM) or tonumber(stored.RPM)
        if rpm and rpm > 10 then
            delay = 60 / rpm
        else
            delay = (numShots >= 4) and 0.85 or 0.24
        end
    end
    delay = math.Clamp(delay, 0.11, 1.35)

    local spread = tonumber(prim.Spread) or tonumber(prim.Cone) or ((numShots >= 4) and 0.08 or 0.042)
    spread = math.Clamp(spread, 0.01, 0.14)

    local snd = prim.Sound or (IsValid(wepEnt) and wepEnt.ShootSound) or stored.ShootSound
    if istable(snd) then snd = snd[1] end
    if not isstring(snd) or snd == "" then
        snd = (numShots >= 4) and "weapons/shotgun/shotgun_fire7.wav" or "weapons/smg1/smg1_fire1.wav"
    end

    local low = string.lower(wepClass or "")
    local isShotgun = (numShots >= 4) or (string.find(low, "shotgun", 1, true) ~= nil) or (string.find(low, "spas", 1, true) ~= nil)

    return {
        class      = wepClass,
        worldModel = worldModel,
        damage     = dmg,
        numShots   = numShots,
        delay      = delay,
        spread     = spread,
        sound      = snd,
        isShotgun  = isShotgun,
        isNative   = IsNativeNPCWeapon(wepClass),
    }
end

local function IsHackedResistanceUnit(ent)
    if not IsValid(ent) then return false end
    local cls = ent:GetClass()
    local sf = ent:GetSpawnFlags()
    if cls == "npc_turret_floor" and bit.band(sf, 512) ~= 0 then return true end
    if cls == "npc_rollermine" and (bit.band(sf, 65536) ~= 0 or bit.band(sf, 262144) ~= 0) then return true end
    if cls == "npc_manhack" and bit.band(sf, 2097152) ~= 0 then return true end
    return false
end

local function IsResistanceSide(ent)
    if not IsValid(ent) then return false end
    if ent:IsPlayer() then return true end
    if ent.IsGrigoriBrother then return not ent.IsGrigoriBrotherHostile end
    if IsHackedResistanceUnit(ent) then return true end
    return FRIENDLY_NPC_CLASSES[ent:GetClass()] == true
end

local function IsCombineSide(ent)
    if not IsValid(ent) then return false end
    if ent.IsGrigoriBrother then return ent.IsGrigoriBrotherHostile == true end
    if IsHackedResistanceUnit(ent) then return false end
    return COMBINE_NPC_CLASSES[ent:GetClass()] == true
end

local function IsBetrayedPlayer(state, ply)
    return state ~= nil and state.betrayedPlayers ~= nil and IsValid(ply) and ply:IsPlayer() and state.betrayedPlayers[ply] == true
end

local function IsSameFaction(npc, other)
    if not IsValid(npc) or not IsValid(other) then return false end
    local state = ActiveBrothers[npc]
    if npc.IsGrigoriBrotherHostile then
        return IsCombineSide(other)
    else
        if other:IsPlayer() and IsBetrayedPlayer(state, other) then
            return false
        end
        return IsResistanceSide(other)
    end
end

local function ApplyFactionRelationships(npc, isHostile)
    if not IsValid(npc) then return end
    local state = ActiveBrothers[npc]

    -- Global Apex Threat Emergency Truce: BOTH Friendly & Hostile Father Brother unite with EVERYONE to kill the Apex Threat!
    if MCPD_POLICE and MCPD_POLICE.IsApexTruceActive and MCPD_POLICE.IsApexTruceActive() then
        local apexTarget = MCPD_POLICE.GetApexCombatTarget and MCPD_POLICE.GetApexCombatTarget() or NULL
        for _, ply in ipairs(player.GetAll()) do
            if IsValid(ply) then
                npc:AddEntityRelationship(ply, D_LI, 99)
                if npc:GetEnemy() == ply then npc:SetEnemy(NULL) end
            end
        end
        for _, other in ipairs(ents.GetAll()) do
            if IsValid(other) and other ~= npc and other:IsNPC() then
                if IsValid(apexTarget) and (other == apexTarget or other == MCPD_POLICE.ActiveApexThreat) then
                    npc:AddEntityRelationship(other, D_HT, 99)
                else
                    npc:AddEntityRelationship(other, D_LI, 99)
                    other:AddEntityRelationship(npc, D_LI, 99)
                    if npc:GetEnemy() == other then npc:SetEnemy(NULL) end
                end
            end
        end
        if IsValid(apexTarget) then
            npc:AddEntityRelationship(apexTarget, D_HT, 99)
            npc:UpdateEnemyMemory(apexTarget, apexTarget:GetPos())
            npc:SetEnemy(apexTarget)
        end
        return
    end

    if isHostile then
        for _, ply in ipairs(player.GetAll()) do
            if IsValid(ply) then
                npc:AddEntityRelationship(ply, D_HT, 99)
            end
        end

        for _, other in ipairs(ents.GetAll()) do
            if IsValid(other) and other ~= npc and other:IsNPC() then
                if IsCombineSide(other) then
                    npc:AddEntityRelationship(other, D_LI, 99)
                    other:AddEntityRelationship(npc, D_LI, 99)
                elseif IsResistanceSide(other) or MONSTER_NPC_CLASSES[other:GetClass()] then
                    npc:AddEntityRelationship(other, D_HT, 99)
                    other:AddEntityRelationship(npc, D_HT, 99)
                end
            end
        end
    else
        for _, ply in ipairs(player.GetAll()) do
            if IsValid(ply) then
                if IsBetrayedPlayer(state, ply) then
                    npc:AddEntityRelationship(ply, D_HT, 99)
                else
                    npc:AddEntityRelationship(ply, D_LI, 99)
                end
            end
        end

        for _, other in ipairs(ents.GetAll()) do
            if IsValid(other) and other ~= npc and other:IsNPC() then
                if IsResistanceSide(other) then
                    npc:AddEntityRelationship(other, D_LI, 99)
                    other:AddEntityRelationship(npc, D_LI, 99)
                elseif IsCombineSide(other) or MONSTER_NPC_CLASSES[other:GetClass()] then
                    npc:AddEntityRelationship(other, D_HT, 99)
                    other:AddEntityRelationship(npc, D_HT, 99)
                end
            end
        end
    end
end

local function PointToSegmentDistSqr(pt, segA, segB)
    local ab = segB - segA
    local abLenSqr = ab:LengthSqr()
    if abLenSqr < 0.0001 then
        return pt:DistToSqr(segA)
    end
    local t = math.Clamp((pt - segA):Dot(ab) / abLenSqr, 0, 1)
    local closest = segA + ab * t
    return pt:DistToSqr(closest)
end

local function CanSeeShooter(npc, attacker)
    if not IsValid(npc) or not IsValid(attacker) or attacker:IsWorld() then
        return false
    end

    if npc:GetEnemy() == attacker and npc:Visible(attacker) then
        return true
    end

    local eyePos = npc:EyePos()
    local atkPos = (attacker:IsPlayer() or attacker:IsNPC()) and attacker:EyePos() or attacker:WorldSpaceCenter()
    local toAtk = atkPos - eyePos
    if toAtk:LengthSqr() < 1 then
        return true
    end
    toAtk:Normalize()

    local aimDir = npc:GetAimVector()
    if aimDir:LengthSqr() < 0.01 then
        aimDir = npc:GetForward()
    end
    if aimDir:Dot(toAtk) < CONFIG.ShooterFOVCos then
        return false
    end

    if npc:Visible(attacker) then
        return true
    end

    local tr = util.TraceLine({
        start = eyePos,
        endpos = atkPos,
        filter = { npc, attacker },
        mask = MASK_SOLID_BRUSHONLY,
    })
    return not tr.Hit
end

local function TryRelocateNearPlayer(npc, ply)
    if not IsValid(npc) or not IsValid(ply) or not ply:Alive() then return false end

    local mins, maxs = npc:OBBMins(), npc:OBBMaxs()
    local plyPos = ply:GetPos()
    local forward = ply:GetForward()
    forward.z = 0
    if forward:LengthSqr() < 0.01 then
        forward = Vector(1, 0, 0)
    else
        forward:Normalize()
    end
    local right = forward:Cross(Vector(0, 0, 1))

    local candidateOffsets = {
        -forward * 130,
        -forward * 140 + right * 75,
        -forward * 140 - right * 75,
        -forward * 210,
        right * 120,
        -right * 120,
        forward * 140,
    }

    for _, offset in ipairs(candidateOffsets) do
        local startPos = plyPos + offset + Vector(0, 0, 36)
        local groundTr = util.TraceHull({
            start = startPos,
            endpos = startPos - Vector(0, 0, 140),
            mins = mins,
            maxs = maxs,
            filter = { npc, ply },
            mask = MASK_NPCSOLID,
        })

        if groundTr.Hit and not groundTr.StartSolid and not groundTr.AllSolid then
            local dest = groundTr.HitPos + Vector(0, 0, 4)
            local checkTr = util.TraceHull({
                start = dest,
                endpos = dest,
                mins = mins,
                maxs = maxs,
                filter = { npc },
                mask = MASK_NPCSOLID,
            })

            if not checkTr.Hit then
                npc:SetPos(dest)
                npc:DropToFloor()
                npc:ClearSchedule()
                npc:SetEnemy(NULL)
                return true
            end
        end
    end

    return false
end

--- Traces 8 horizontal rays around the NPC to find a nearby vertical wall.
local function FindNearbyWall(npc)
    if not IsValid(npc) then return nil, nil end
    local origin = npc:GetPos() + Vector(0, 0, 44)
    local dist = CONFIG.WallLickDetectDist or 150
    local bestPos, bestNorm = nil, nil
    local bestFrac = 1.0

    for i = 0, 7 do
        local rad = i * (math.pi * 0.25)
        local dir = Vector(math.cos(rad), math.sin(rad), 0)
        local tr = util.TraceLine({
            start = origin,
            endpos = origin + dir * dist,
            filter = { npc },
            mask = MASK_SOLID_BRUSHONLY,
        })
        if tr.Hit and tr.HitWorld and math.abs(tr.HitNormal.z) < 0.35 and tr.Fraction < bestFrac then
            bestFrac = tr.Fraction
            bestPos = tr.HitPos
            bestNorm = tr.HitNormal
        end
    end

    return bestPos, bestNorm
end

-- ============================================================================
-- AVATAR TOP HAT, DANCE, & BONEMERGED HL2 ACTION ANIMATIONS
-- (Metro Police `drawpistol` + Combine Soldier `grenThrow`)
-- ============================================================================

local function StopActionPuppet(npc, state)
    if not state then return end
    state.playingActionAnim = false

    if IsValid(npc) and not state.dancing then
        npc:SetNoDraw(false)
        local wep = npc:GetActiveWeapon()
        if IsValid(wep) and not state.customWeaponUsesProp then
            wep:SetNoDraw(false)
        end
        if IsValid(state.customWeaponProp) then
            state.customWeaponProp:SetNoDraw(false)
        end
        if IsValid(state.topHatProp) then
            state.topHatProp:SetParent(npc)
            state.topHatProp:AddEffects(EF_BONEMERGE)
        end
    end

    if IsValid(state.animVisual) then
        state.animVisual:Remove()
        state.animVisual = nil
    end
    if IsValid(state.animDriver) then
        state.animDriver:Remove()
        state.animDriver = nil
    end
end

local function RemoveAvatarProps(state)
    if not state then return end
    if IsValid(state.animVisual) then
        state.animVisual:Remove()
        state.animVisual = nil
    end
    if IsValid(state.animDriver) then
        state.animDriver:Remove()
        state.animDriver = nil
    end
    if IsValid(state.danceProp) then
        state.danceProp:Remove()
        state.danceProp = nil
    end
    if IsValid(state.customWeaponProp) then
        state.customWeaponProp:Remove()
        state.customWeaponProp = nil
    end
    if IsValid(state.topHatProp) then
        state.topHatProp:Remove()
        state.topHatProp = nil
    end
end

local function AttachTopHat(npc, state)
    if not IsValid(npc) or not state then return end
    if not CONFIG.TopHatEnabled or not CONFIG.TopHatModel then return end
    if IsValid(state.topHatProp) then return end

    local hat = ents.Create("prop_dynamic_override")
    if not IsValid(hat) then return end

    hat:SetModel(CONFIG.TopHatModel)
    hat:SetPos(npc:GetPos())
    hat:SetAngles(npc:GetAngles())
    hat:Spawn()
    hat:SetNotSolid(true)
    hat:SetCollisionGroup(COLLISION_GROUP_IN_VEHICLE)
    hat:SetMoveType(MOVETYPE_NONE)
    hat:SetParent(npc)
    hat:AddEffects(EF_BONEMERGE)

    if state.isHostile then
        hat:SetColor(Color(215, 110, 110))
    end

    state.topHatProp = hat
end

--- Plays a real HL2 animation sequence (from models/police.mdl or models/combine_soldier.mdl)
--- directly on Father's Brother via an invisible ValveBiped bonemerge driver + Top Hat!
local function PlayBonemergedAnim(npc, state, driverModel, seqName, duration, midDelay, midCallback, endCallback)
    if not IsValid(npc) or npc:Health() <= 0 or not state then return false end
    if state.dancing or state.playingActionAnim then return false end

    local driver = ents.Create("prop_dynamic_override")
    if not IsValid(driver) then return false end

    driver:SetModel(driverModel)
    driver:SetPos(npc:GetPos())
    driver:SetAngles(Angle(0, npc:GetAngles().y, 0))
    driver:Spawn()
    driver:SetMoveType(MOVETYPE_NONE)
    driver:SetNotSolid(true)
    driver:SetCollisionGroup(COLLISION_GROUP_IN_VEHICLE)
    -- Alpha 0 keeps the HL2 skeleton animating every frame while completely invisible!
    driver:SetRenderMode(RENDERMODE_TRANSALPHA)
    driver:SetColor(Color(255, 255, 255, 0))
    driver:Fire("SetAnimation", seqName, 0)

    local visual = ents.Create("prop_dynamic_override")
    if not IsValid(visual) then
        driver:Remove()
        return false
    end

    visual:SetModel(CONFIG.Model)
    visual:SetPos(driver:GetPos())
    visual:SetAngles(driver:GetAngles())
    visual:Spawn()
    visual:SetMoveType(MOVETYPE_NONE)
    visual:SetNotSolid(true)
    visual:SetCollisionGroup(COLLISION_GROUP_IN_VEHICLE)
    visual:SetParent(driver)
    visual:AddEffects(EF_BONEMERGE)

    if IsValid(state.topHatProp) then
        state.topHatProp:SetParent(visual)
        state.topHatProp:AddEffects(EF_BONEMERGE)
    end

    npc:SetNoDraw(true)
    local wep = npc:GetActiveWeapon()
    if IsValid(wep) then
        wep:SetNoDraw(true)
    end
    if IsValid(state.customWeaponProp) then
        state.customWeaponProp:SetNoDraw(true)
    end

    state.playingActionAnim = true
    state.animDriver = driver
    state.animVisual = visual

    if midDelay and isfunction(midCallback) then
        timer.Simple(midDelay, function()
            if not IsValid(npc) or npc:Health() <= 0 or ActiveBrothers[npc] ~= state then return end
            midCallback(driver, visual)
        end)
    end

    timer.Simple(duration or 0.65, function()
        if ActiveBrothers[npc] == state then
            StopActionPuppet(npc, state)
            if isfunction(endCallback) and IsValid(npc) and npc:Health() > 0 then
                endCallback()
            end
        else
            if IsValid(visual) then visual:Remove() end
            if IsValid(driver) then driver:Remove() end
        end
    end)

    return true
end

local function StopDancing(npc, state)
    if not state or not state.dancing then return end
    state.dancing = false

    if IsValid(npc) then
        npc:SetNWBool("GB_Dancing", false)
        npc:SetNoDraw(false)
        local wep = npc:GetActiveWeapon()
        if IsValid(wep) and not state.customWeaponUsesProp then
            wep:SetNoDraw(false)
        end
        if IsValid(state.customWeaponProp) then
            state.customWeaponProp:SetNoDraw(false)
        end
        if IsValid(state.topHatProp) then
            state.topHatProp:SetParent(npc)
            state.topHatProp:AddEffects(EF_BONEMERGE)
        end
        npc:SetNPCState(NPC_STATE_IDLE)
        npc:ClearSchedule()
    end

    if IsValid(state.danceProp) then
        state.danceProp:Remove()
        state.danceProp = nil
    end
end

local function StartDancing(npc, state, requestedSeq)
    if not IsValid(npc) or npc:Health() <= 0 or not state then return end

    if state.playingActionAnim then
        StopActionPuppet(npc, state)
    end
    if state.dancing then
        StopDancing(npc, state)
    end

    state.wallLicking = false
    local seqList = CONFIG.DanceSequences or { "taunt_dance" }
    state.danceIndex = ((state.danceIndex or 0) % #seqList) + 1
    local seqName = requestedSeq or seqList[state.danceIndex]

    local dancer = ents.Create("prop_dynamic_override")
    if not IsValid(dancer) then return end

    dancer:SetModel(CONFIG.DanceModel or "models/player/monk.mdl")
    dancer:SetPos(npc:GetPos())
    dancer:SetAngles(Angle(0, npc:GetAngles().y, 0))
    dancer:Spawn()
    dancer:SetMoveType(MOVETYPE_NONE)
    dancer:SetNotSolid(true)
    dancer:SetCollisionGroup(COLLISION_GROUP_IN_VEHICLE)
    dancer.GB_ParentBrother = npc

    dancer:Fire("SetDefaultAnimation", seqName, 0)
    dancer:Fire("SetAnimation", seqName, 0)

    if IsValid(state.topHatProp) then
        state.topHatProp:SetParent(dancer)
        state.topHatProp:AddEffects(EF_BONEMERGE)
    end

    npc:ClearSchedule()
    npc:SetNPCState(NPC_STATE_SCRIPT)
    npc:SetNoDraw(true)
    local wep = npc:GetActiveWeapon()
    if IsValid(wep) then
        wep:SetNoDraw(true)
    end
    if IsValid(state.customWeaponProp) then
        state.customWeaponProp:SetNoDraw(true)
    end

    state.danceProp = dancer
    state.dancing = true
    npc:SetNWBool("GB_Dancing", true)
end

-- ============================================================================
-- PERSONAL WEAPON INVENTORY, METRO POLICE DRAW, RPG ROCKETS, & GRENADES
-- ============================================================================

--- Cleans up any hand-mounted world-model prop used for NPC-incompatible player weapons.
local function RemoveCustomWeaponVisual(state)
    if not state then return end
    if IsValid(state.customWeaponProp) then
        state.customWeaponProp:Remove()
        state.customWeaponProp = nil
    end
    state.customWeaponUsesProp = false
end

--- Mounts a player-only SWEP's world model directly onto Father's Brother's right hand
--- so he visually holds even NPC-incompatible player weapons!
local function AttachCustomWeaponVisual(npc, state, worldModel)
    RemoveCustomWeaponVisual(state)
    if not IsValid(npc) or not state or not worldModel or worldModel == "" then return end
    if not util.IsValidModel(worldModel) then return end

    local prop = ents.Create("prop_dynamic_override")
    if not IsValid(prop) then return end

    prop:SetModel(worldModel)
    prop:SetPos(npc:GetPos())
    prop:SetAngles(npc:GetAngles())
    prop:Spawn()
    prop:SetNotSolid(true)
    prop:SetCollisionGroup(COLLISION_GROUP_IN_VEHICLE)
    prop:SetMoveType(MOVETYPE_NONE)

    local attId = npc:LookupAttachment("anim_attachment_RH")
    if attId and attId > 0 then
        prop:SetParent(npc, attId)
        prop:SetLocalPos(Vector(0, 0, 0))
        prop:SetLocalAngles(Angle(0, 0, 0))
    else
        prop:SetParent(npc)
        prop:AddEffects(EF_BONEMERGE)
    end

    state.customWeaponProp = prop
    state.customWeaponUsesProp = true
end

--- Swaps active weapon using the real Metro Police `drawpistol` bonemerged animation
--- (works for built-in HL2 weapons AND any player-only / NPC-incompatible SWEP!).
local function StartWeaponSwap(npc, state, targetWeaponClass, forceBypassCD)
    if not IsValid(npc) or npc:Health() <= 0 or not state then return end
    if state.swappingWeapon or state.dancing or state.playingActionAnim then return end
    if not state.inventory or not state.inventory[targetWeaponClass] then return end

    local now = CurTime()
    if not forceBypassCD and now < (state.nextWeaponSwap or 0) then return end

    local curWep = npc:GetActiveWeapon()
    local curEffective = state.activeCustomWeapon or (IsValid(curWep) and curWep:GetClass() or "")
    if curEffective == targetWeaponClass then return end

    state.swappingWeapon = true
    state.nextWeaponSwap = now + (state.isHostile and CONFIG.WeaponSwapCooldown or math.max(1.8, (CONFIG.WeaponSwapCooldown or 3.2) - 1.0))

    npc:EmitSound("physics/metal/weapon_impact_soft1.wav", 72, math.random(95, 105), 0.75, CHAN_ITEM)

    local function CompleteSwap()
        if not IsValid(npc) or npc:Health() <= 0 or ActiveBrothers[npc] ~= state then return end

        RemoveCustomWeaponVisual(state)

        local oldWep = npc:GetActiveWeapon()
        if IsValid(oldWep) then
            oldWep:Remove()
        end

        local isNative = IsNativeNPCWeapon(targetWeaponClass)

        if isNative then
            state.activeCustomWeapon = nil
            local newWep = npc:Give(targetWeaponClass)
            if IsValid(newWep) then
                npc:SelectWeapon(targetWeaponClass)
            end
        else
            -- Player-only / NPC-incompatible weapon: try giving it directly first; if Source rejects it,
            -- equip a hidden weapon_smg1 stance carrier and mount the real SWEP world model in his hand!
            state.activeCustomWeapon = targetWeaponClass
            local meta = state.customWeaponMeta and state.customWeaponMeta[targetWeaponClass]
            if not meta then
                meta = CaptureWeaponMeta(nil, targetWeaponClass)
                state.customWeaponMeta = state.customWeaponMeta or {}
                state.customWeaponMeta[targetWeaponClass] = meta
            end

            local ok, newWep = pcall(function() return npc:Give(targetWeaponClass) end)
            if ok and IsValid(newWep) then
                pcall(function() npc:SelectWeapon(targetWeaponClass) end)
                state.customWeaponUsesProp = false
            else
                -- Carrier keeps proper two-handed combat stance while the player SWEP prop renders in his hand
                local carrier = npc:Give("weapon_smg1")
                if IsValid(carrier) then
                    carrier:SetNoDraw(true)
                    npc:SelectWeapon("weapon_smg1")
                end
                AttachCustomWeaponVisual(npc, state, meta.worldModel)
            end
        end

        npc:SetCurrentWeaponProficiency(state.isHostile and WEAPON_PROFICIENCY_VERY_GOOD or WEAPON_PROFICIENCY_PERFECT)

        if targetWeaponClass == CONFIG.PrimaryWeapon then
            npc:EmitSound("weapons/shotgun/shotgun_cock.wav", 78, math.random(97, 103), 0.9, CHAN_ITEM)
        elseif targetWeaponClass == CONFIG.HeavyWeapon then
            npc:EmitSound("items/ammo_pickup.wav", 80, 92, 0.95, CHAN_ITEM)
        else
            npc:EmitSound("weapons/pistol/pistol_reload1.wav", 75, math.random(98, 104), 0.85, CHAN_ITEM)
        end

        state.swappingWeapon = false
    end

    -- Real Metro Police draw animation on Father's Brother!
    local started = PlayBonemergedAnim(
        npc,
        state,
        "models/police.mdl",
        "drawpistol",
        CONFIG.WeaponSwapDuration or 0.65,
        nil,
        nil,
        CompleteSwap
    )

    if not started then
        timer.Simple(0.35, CompleteSwap)
    end
end

--- Forces any player-only / NPC-incompatible SWEP Father's Brother holds to actually fire
--- live bullets, sound, muzzle flash, and attack gesture at his target!
local function FireCustomPlayerWeapon(npc, state, enemy, now)
    if not IsValid(npc) or npc:Health() <= 0 or not state then return end
    if not state.activeCustomWeapon then return end
    if state.swappingWeapon or state.dancing or state.playingActionAnim then return end
    if now < (state.nextCustomFire or 0) then return end
    if not IsValid(enemy) then return end
    if (enemy:IsPlayer() and not enemy:Alive()) or (enemy:IsNPC() and enemy:Health() <= 0) then return end
    if npc:GetPos():DistToSqr(enemy:GetPos()) > (1800 * 1800) then return end
    if not npc:Visible(enemy) then return end

    local cls = state.activeCustomWeapon
    local meta = (state.customWeaponMeta and state.customWeaponMeta[cls]) or CaptureWeaponMeta(nil, cls)

    state.nextCustomFire = now + (meta.delay or 0.25)

    local shootPos = npc:GetShootPos()
    local aimPos = enemy:WorldSpaceCenter()
    if not state.isHostile and enemy.HeadTarget then
        local ht = enemy:HeadTarget(shootPos)
        if ht and ht:LengthSqr() > 1 then
            aimPos = LerpVector(0.55, aimPos, ht) -- Friendly Father Brother's exclusive Perfect Aim!
        end
    end
    local aimDir = (aimPos - shootPos):GetNormalized()

    -- Smoothly turn to face the enemy when firing a custom player gun
    local faceAng = aimDir:Angle()
    npc:SetAngles(Angle(0, faceAng.y, 0))

    -- Friendly Father Brother ONLY gets exclusive razor-tight Perfect Aim; Hostile keeps original spread!
    local useSpread = meta.spread or 0.042
    if not state.isHostile then
        useSpread = meta.isShotgun and math.min(useSpread, 0.045) or 0.004
    end

    -- Fire real bullets (guarded against re-entering EntityFireBullets double-blast logic)
    local curWep = npc:GetActiveWeapon()
    state.firingCustomWeapon = true
    npc:FireBullets({
        Attacker  = npc,
        Inflictor = IsValid(curWep) and curWep or npc,
        Num       = meta.numShots or 1,
        Src       = shootPos,
        Dir       = aimDir,
        Spread    = Vector(useSpread, useSpread, 0),
        Tracer    = 1,
        Force     = meta.isShotgun and 6 or 3,
        Damage    = meta.damage or 22,
    })
    state.firingCustomWeapon = false

    -- Muzzle flash at right hand / barrel
    local muzzlePos = shootPos + aimDir * 24
    local attId = npc:LookupAttachment("anim_attachment_RH")
    if attId and attId > 0 then
        local att = npc:GetAttachment(attId)
        if att then
            muzzlePos = att.Pos + aimDir * 14
        end
    end
    local ef = EffectData()
    ef:SetOrigin(muzzlePos)
    ef:SetAngles(faceAng)
    ef:SetScale(meta.isShotgun and 1.2 or 0.85)
    util.Effect("MuzzleEffect", ef, true, true)

    npc:EmitSound(meta.sound or "weapons/smg1/smg1_fire1.wav", 86, math.random(96, 104), 0.95, CHAN_WEAPON)

    -- Play crisp upper-body recoil gesture
    local gest = meta.isShotgun and ACT_GESTURE_RANGE_ATTACK_SHOTGUN or ACT_GESTURE_RANGE_ATTACK_SMG1
    local seq = npc:SelectWeightedSequence(gest)
    if seq and seq >= 0 then
        npc:AddGestureSequence(seq, true)
    end
end

--- Fires a live HL2 RPG rocket straight at aerial/heavy targets (Gunships, Helicopters, Striders).
local function FireRPGRocket(npc, state, target, now)
    if not IsValid(npc) or not IsValid(target) then return end
    if now < (state.nextRPGFire or 0) then return end

    local curWep = npc:GetActiveWeapon()
    if not IsValid(curWep) or curWep:GetClass() ~= CONFIG.HeavyWeapon then return end

    state.nextRPGFire = now + (CONFIG.RPGFireCooldown or 3.6)

    local shootPos = npc:GetShootPos()
    local aimTarget = target:WorldSpaceCenter()
    local dir = (aimTarget - shootPos):GetNormalized()
    local spawnPos = shootPos + dir * 48 + Vector(0, 0, 6)

    -- Face the heavy target cleanly
    local faceAng = dir:Angle()
    npc:SetAngles(Angle(0, faceAng.y, 0))

    local rocket = ents.Create("rpg_missile")
    if not IsValid(rocket) then return end

    rocket:SetPos(spawnPos)
    rocket:SetAngles(faceAng)
    rocket:SetOwner(npc)
    rocket:SetSaveValue("m_flDamage", 150)
    rocket:Spawn()
    rocket:SetVelocity(dir * 1350)

    npc:EmitSound("weapons/rpg/rocketfire1.wav", 95, math.random(96, 104), 1.0, CHAN_WEAPON)

    -- Gentle homing assist so his rockets reliably hit moving Gunships / Helicopters!
    local timerName = "GrigoriBrother_RPG_" .. rocket:EntIndex()
    timer.Create(timerName, 0.12, 35, function()
        if not IsValid(rocket) or not IsValid(target) or (target:IsNPC() and target:Health() <= 0) then
            timer.Remove(timerName)
            return
        end
        local toTgt = (target:WorldSpaceCenter() - rocket:GetPos()):GetNormalized()
        rocket:SetAngles(toTgt:Angle())
        rocket:SetVelocity(toTgt * 1450)
    end)
end

--- Picks the best gun from his personal inventory based on enemy type & distance.
local function UpdateWeaponChoice(npc, state, now)
    if not IsValid(npc) or state.swappingWeapon or state.playingActionAnim or state.dancing then return end

    local curWep = npc:GetActiveWeapon()
    local curCls = state.activeCustomWeapon or (IsValid(curWep) and curWep:GetClass() or "")

    local enemy = npc:GetEnemy()
    if IsValid(enemy) and ((enemy:IsPlayer() and enemy:Alive()) or (enemy:IsNPC() and enemy:Health() > 0)) then
        local enemyCls = enemy:GetClass()

        -- Priority 1: Heavy / Aerial threat (Gunship, Helicopter, Strider, Antlion Guard) -> RPG out of nowhere!
        if HEAVY_THREAT_CLASSES[enemyCls] and state.inventory[CONFIG.HeavyWeapon] then
            if curCls ~= CONFIG.HeavyWeapon then
                StartWeaponSwap(npc, state, CONFIG.HeavyWeapon, true)
            elseif npc:Visible(enemy) then
                FireRPGRocket(npc, state, enemy, now)
            end
            return
        end

        -- If he is holding a custom player-only SWEP, keep firing it at normal enemies!
        if state.activeCustomWeapon then
            FireCustomPlayerWeapon(npc, state, enemy, now)
            return
        end

        local dist = npc:GetPos():Distance(enemy:GetPos())

        -- Priority 2: Super far away -> randomly pick .357 Revolver, 9mm Pistol, collected custom gun, or sniper/rifle!
        if dist >= CONFIG.PistolSwitchDist then
            local isAlreadyLongRange = (curCls == CONFIG.SecondaryWeapon)
                or (curCls == CONFIG.RevolverWeapon)
                or (curCls == "weapon_crossbow")
                or (curCls == "weapon_annabelle")
                or (curCls == "weapon_ar2")
                or (state.preferredCustomWeapon and curCls == state.preferredCustomWeapon)

            if not isAlreadyLongRange then
                local longPool = {}
                if state.preferredCustomWeapon and state.inventory[state.preferredCustomWeapon] then
                    longPool[#longPool + 1] = state.preferredCustomWeapon
                end
                if state.inventory[CONFIG.RevolverWeapon] then longPool[#longPool + 1] = CONFIG.RevolverWeapon end
                if state.inventory[CONFIG.SecondaryWeapon] then longPool[#longPool + 1] = CONFIG.SecondaryWeapon end
                if state.inventory["weapon_crossbow"] then longPool[#longPool + 1] = "weapon_crossbow" end
                if state.inventory["weapon_annabelle"] then longPool[#longPool + 1] = "weapon_annabelle" end
                if state.inventory["weapon_ar2"] then longPool[#longPool + 1] = "weapon_ar2" end

                if #longPool > 0 then
                    StartWeaponSwap(npc, state, longPool[math.random(1, #longPool)])
                end
            end
            return
        end

        -- Priority 3: Close range -> SPAS-12 shotgun for heavy double-blasts (unless holding a preferred custom gun)!
        if dist <= CONFIG.ShotgunSwitchDist then
            if dist <= CONFIG.DoubleBlastDist then
                if curCls ~= CONFIG.PrimaryWeapon then
                    StartWeaponSwap(npc, state, CONFIG.PrimaryWeapon)
                end
            else
                -- Mid-close range: swap off RPG/sidearms to collected custom SWEP, AR2/SMG, or SPAS-12!
                if curCls == CONFIG.HeavyWeapon or curCls == CONFIG.SecondaryWeapon or curCls == CONFIG.RevolverWeapon then
                    local midPool = { CONFIG.PrimaryWeapon }
                    if state.preferredCustomWeapon and state.inventory[state.preferredCustomWeapon] then
                        midPool[#midPool + 1] = state.preferredCustomWeapon
                        midPool[#midPool + 1] = state.preferredCustomWeapon
                    end
                    if state.inventory["weapon_ar2"] then midPool[#midPool + 1] = "weapon_ar2" end
                    if state.inventory["weapon_smg1"] then midPool[#midPool + 1] = "weapon_smg1" end
                    StartWeaponSwap(npc, state, midPool[math.random(1, #midPool)])
                end
            end
            return
        end

        -- Priority 4: Mid-far (750-1000 u) -> don't keep holding RPG against normal infantry
        if curCls == CONFIG.HeavyWeapon then
            local fallback = (state.preferredCustomWeapon and state.inventory[state.preferredCustomWeapon])
                and state.preferredCustomWeapon or CONFIG.PrimaryWeapon
            StartWeaponSwap(npc, state, fallback, true)
        end
    else
        -- Out of combat: keep any player-given/collected custom gun equipped; otherwise patrol with SPAS-12!
        local patrolGun = (state.preferredCustomWeapon and state.inventory[state.preferredCustomWeapon])
            and state.preferredCustomWeapon or CONFIG.PrimaryWeapon
        if curCls ~= patrolGun and (now - (state.lastCombatTime or 0)) >= 4.0 then
            StartWeaponSwap(npc, state, patrolGun)
        end
    end
end

--- Scans for ANY dropped combat weapon (even player-only / NPC-incompatible SWEPs!)
--- on the ground and adds it straight into his personal inventory.
local function ScanGroundWeapons(npc, state, now)
    if not IsValid(npc) or state.dancing or state.playingActionAnim or state.wallLicking then return end
    if IsValid(npc:GetEnemy()) and npc:GetEnemy():Health() > 0 then return end

    local npcPos = npc:GetPos()
    local radius = CONFIG.GroundPickupRadius or 260
    local nearestWep = nil
    local nearestDistSqr = radius * radius

    for _, ent in ipairs(ents.FindInSphere(npcPos, radius)) do
        if IsValid(ent) and ent:IsWeapon() and not IsValid(ent:GetOwner()) then
            local cls = ent:GetClass()
            if not state.inventory[cls] and IsWeaponUsableByBrother(cls) then
                local d2 = npcPos:DistToSqr(ent:GetPos())
                if d2 < nearestDistSqr then
                    nearestDistSqr = d2
                    nearestWep = ent
                end
            end
        end
    end

    if not IsValid(nearestWep) then return end

    if nearestDistSqr <= (105 * 105) then
        local cls = nearestWep:GetClass()
        state.inventory[cls] = true
        if not IsNativeNPCWeapon(cls) then
            state.customWeaponMeta = state.customWeaponMeta or {}
            state.customWeaponMeta[cls] = CaptureWeaponMeta(nearestWep, cls)
            state.preferredCustomWeapon = cls
        end
        nearestWep:Remove()
        npc:EmitSound("items/ammo_pickup.wav", 78, 100, 0.9, CHAN_ITEM)
        -- Immediately equip newly discovered player/custom weapon so he shows it off!
        if not IsNativeNPCWeapon(cls) then
            StartWeaponSwap(npc, state, cls, true)
        end
    elseif not state.following then
        npc:SetLastPosition(nearestWep:GetPos())
        npc:SetSchedule(SCHED_FORCED_GO)
    end
end

--- Tosses a live HL2 frag grenade using the real Combine Soldier `grenThrow` animation
--- whenever 2+ enemies are clustered in front of him!
local function TryThrowGrenade(npc, state, primaryThreat, now)
    if not CONFIG.GrenadeThrowEnabled then return false end
    if not IsValid(npc) or not IsValid(primaryThreat) then return false end
    if state.dancing or state.playingActionAnim or state.swappingWeapon then return false end
    if now < (state.nextGrenadeThrow or 0) then return false end
    if HEAVY_THREAT_CLASSES[primaryThreat:GetClass()] then return false end

    local npcPos = npc:GetPos()
    local tgtPos = primaryThreat:GetPos()
    local dist = npcPos:Distance(tgtPos)
    if dist < CONFIG.GrenadeThrowMinDist or dist > CONFIG.GrenadeThrowMaxDist then return false end

    -- Count living enemies clustered near primaryThreat & check no allies will be team-killed!
    local enemyCount = 0
    local centerSum = Vector(0, 0, 0)
    for _, ent in ipairs(ents.FindInSphere(tgtPos, 280)) do
        if IsValid(ent) and ent ~= npc then
            if IsSameFaction(npc, ent) then
                if (ent:IsPlayer() and ent:Alive()) or (ent:IsNPC() and ent:Health() > 0) then
                    return false -- Ally too close to target!
                end
            elseif (ent:IsNPC() and ent:Health() > 0 and (npc:Disposition(ent) == D_HT or npc:Disposition(ent) == D_FR))
                or (ent:IsPlayer() and ent:Alive() and (state.isHostile or IsBetrayedPlayer(state, ent)))
            then
                enemyCount = enemyCount + 1
                centerSum = centerSum + ent:GetPos()
            end
        end
    end

    if enemyCount < (CONFIG.GrenadeThrowMinEnemies or 2) then return false end

    local clusterPos = centerSum / enemyCount
    local eyePos = npc:EyePos()
    local midArc = (eyePos + clusterPos) * 0.5 + Vector(0, 0, 110)
    local arcCheck = util.TraceLine({
        start = eyePos + Vector(0, 0, 12),
        endpos = midArc,
        filter = { npc },
        mask = MASK_SOLID_BRUSHONLY,
    })
    if arcCheck.Hit then return false end

    state.nextGrenadeThrow = now + (CONFIG.GrenadeThrowCooldown or 14.0)

    local toCluster = clusterPos - npcPos
    npc:SetAngles(Angle(0, toCluster:Angle().y, 0))

    PlayBonemergedAnim(
        npc,
        state,
        "models/combine_soldier.mdl",
        "grenThrow",
        1.05,
        0.45,
        function()
            if not IsValid(npc) or npc:Health() <= 0 then return end
            local startPos = npc:EyePos() + npc:GetForward() * 26 + Vector(0, 0, 10)
            local gren = ents.Create("npc_grenade_frag")
            if not IsValid(gren) then return end

            gren:SetPos(startPos)
            gren:SetAngles(npc:GetAngles())
            gren:SetOwner(npc)
            gren:SetPhysicsAttacker(npc)
            gren.GB_ThrownByBrother = npc
            gren:Spawn()
            gren:Fire("SetTimer", "2.6", 0)

            -- Compute clean ballistic throw velocity landing right in the enemy cluster
            local diff = clusterPos - startPos
            local horiz = Vector(diff.x, diff.y, 0)
            local horizDist = horiz:Length()
            local flightTime = math.Clamp(horizDist / 620, 0.55, 1.35)
            local gravity = 600
            local vx = diff.x / flightTime
            local vy = diff.y / flightTime
            local vz = (diff.z + 0.5 * gravity * flightTime * flightTime) / flightTime
            local throwVel = Vector(vx, vy, math.Clamp(vz, 140, 520))

            local phys = gren:GetPhysicsObject()
            if IsValid(phys) then
                phys:Wake()
                phys:SetVelocity(throwVel)
                phys:AddAngleVelocity(Vector(math.random(-250, 250), math.random(-250, 250), math.random(-250, 250)))
            end

            npc:EmitSound("weapons/slam/throw.wav", 85, math.random(95, 105), 1.0, CHAN_WEAPON)
        end
    )

    return true
end

-- ============================================================================
-- VOICE, PER-CLIP COOLDOWNS, CLOSED CAPTIONS, & LIP-SYNC NETWORKING
-- ============================================================================

local function StopSpeech(npc, state)
    if not IsValid(npc) or not state then return end

    if state.currentSound then
        npc:StopSound(state.currentSound)
        state.currentSound = nil
    end

    state.speechID = (state.speechID or 0) + 1
    state.speakingUntil = 0
    state.lastSpeechPriority = 0

    net.Start("GrigoriBrother_StopCaption")
        net.WriteUInt(npc:EntIndex(), 16)
        net.WriteUInt(state.speechID, 16)
    net.Broadcast()
end

function NPC_GRIGORI_BROTHER.Speak(npc, category, priority, cooldownKey, cooldownSec, forceIndex)
    if not IsValid(npc) or npc:Health() <= 0 then return false end

    local state = ActiveBrothers[npc]
    if not state then return false end

    local lines = CONFIG.VoiceLines[category]
    if not lines or #lines == 0 then return false end

    local now = CurTime()
    priority = priority or PRIORITY_NORMAL
    local cdKey = cooldownKey or category

    if cooldownSec and cooldownSec > 0 then
        local nextAllowed = state.cooldowns[cdKey] or 0
        if now < nextAllowed then
            return false
        end
    end

    local isSpeaking = now < (state.speakingUntil or 0)
    if isSpeaking then
        if priority < PRIORITY_CRITICAL and priority <= (state.lastSpeechPriority or 0) then
            return false
        end
    elseif priority < PRIORITY_HIGH then
        if now < (state.speakingUntil or 0) + CONFIG.GlobalMinLineGap then
            return false
        end
    end

    local lineIndex = forceIndex
    if not lineIndex then
        local ready = {}
        local fallback = {}
        local lastIdx = state.lastLineIndex[category]

        for idx, entry in ipairs(lines) do
            local clipKey = entry.file or (category .. "_" .. idx)
            local clipReady = now >= (state.clipCooldowns[clipKey] or 0)
            if clipReady and (#lines == 1 or idx ~= lastIdx) then
                ready[#ready + 1] = idx
            elseif #lines == 1 or idx ~= lastIdx then
                fallback[#fallback + 1] = idx
            end
        end

        if #ready > 0 then
            lineIndex = ready[math.random(1, #ready)]
        elseif #fallback > 0 then
            lineIndex = fallback[math.random(1, #fallback)]
        else
            lineIndex = 1
        end
    end

    local line = lines[lineIndex]
    if not line then return false end

    local soundPath = NPC_GRIGORI_BROTHER.GetSoundPath(line)
    if not soundPath then return false end

    state.lastLineIndex[category] = lineIndex

    StopSpeech(npc, state)

    npc:EmitSound(soundPath, CONFIG.VoiceSoundLevel, CONFIG.VoicePitch, CONFIG.VoiceVolume, CHAN_VOICE)

    local dur = line.duration or 6.0
    state.currentSound = soundPath
    state.speakingUntil = now + dur
    state.lastSpeechPriority = priority

    if cooldownSec and cooldownSec > 0 then
        state.cooldowns[cdKey] = now + cooldownSec
    end
    state.clipCooldowns[line.file] = now + math.max(dur + 8.0, CONFIG.PerClipCooldown or 75.0)

    local radiusSqr = CONFIG.CaptionRadius * CONFIG.CaptionRadius
    local npcPos = npc:GetPos()
    local recipients = {}
    for _, ply in ipairs(player.GetAll()) do
        if IsValid(ply) and ply:GetPos():DistToSqr(npcPos) <= radiusSqr then
            recipients[#recipients + 1] = ply
        end
    end

    if #recipients > 0 then
        net.Start("GrigoriBrother_Caption")
            net.WriteUInt(npc:EntIndex(), 16)
            net.WriteUInt(state.speechID, 16)
            net.WriteString(category)
            net.WriteUInt(lineIndex, 8)
        net.Send(recipients)
    end

    return true, dur, lineIndex
end

--- Speaks ONLY general non-grenade hazard lines (fire, incoming flying objects, general cover/danger).
local function SpeakDanger(npc, cooldownSec)
    local cats = CONFIG.DangerCategories or { "fire_danger" }
    local chosen = cats[math.random(1, #cats)]
    return NPC_GRIGORI_BROTHER.Speak(npc, chosen, PRIORITY_HIGH, "fire_danger", cooldownSec or CONFIG.HazardCooldown)
end

--- Speaks ONLY explosive-device warning lines (RPG rockets, satchels, explosive blasts).
local function SpeakExplosiveDanger(npc, cooldownSec)
    return NPC_GRIGORI_BROTHER.Speak(npc, "explosive_danger", PRIORITY_HIGH, "explosive_danger", cooldownSec or CONFIG.GrenadeCooldown)
end

--- Speaks ONLY grenade/explosive warnings when a live grenade is spotted (never fire/cover/bullet lines).
local function SpeakGrenadeDanger(npc, state, cooldownSec)
    local cd = cooldownSec or CONFIG.GrenadeCooldown
    local now = CurTime()
    local grenClipReady = (not state) or (now >= (state.clipCooldowns["react_grenade.wav"] or 0))
    if grenClipReady and math.random() < 0.55 then
        if NPC_GRIGORI_BROTHER.Speak(npc, "grenade_danger", PRIORITY_HIGH, "grenade_danger", cd) then
            return true
        end
    end
    if NPC_GRIGORI_BROTHER.Speak(npc, "explosive_danger", PRIORITY_HIGH, "grenade_danger", cd) then
        return true
    end
    return NPC_GRIGORI_BROTHER.Speak(npc, "grenade_danger", PRIORITY_HIGH, "grenade_danger", cd)
end

-- ============================================================================
-- WALL-LICKING ANIMATION ROUTINE (monologue_5.wav)
-- Turns to the wall, leans in close during tasting (4.6s - 9.2s), then leans away!
-- ============================================================================

local function StartWallLickRoutine(npc, state, wallPos, wallNorm, speechID)
    if not IsValid(npc) or not state or not wallPos or not wallNorm then return end
    if state.dancing or state.playingActionAnim then return end

    state.wallLicking = true
    local wallYaw = (-wallNorm):Angle().y
    local standPos = Vector(wallPos.x + wallNorm.x * 28, wallPos.y + wallNorm.y * 28, npc:GetPos().z)
    local leanPos  = Vector(wallPos.x + wallNorm.x * 18, wallPos.y + wallNorm.y * 18, npc:GetPos().z)
    local backPos  = Vector(wallPos.x + wallNorm.x * 36, wallPos.y + wallNorm.y * 36, npc:GetPos().z)

    local function IsRoutineStillValid()
        return IsValid(npc)
            and npc:Health() > 0
            and ActiveBrothers[npc] == state
            and state.wallLicking
            and state.speechID == speechID
            and not state.dancing
            and not state.playingActionAnim
            and not (IsValid(npc:GetEnemy()) and npc:GetEnemy():Health() > 0)
    end

    -- Phase 1 (0.0s): Walk up to wall & turn to face it
    npc:ClearSchedule()
    npc:SetLastPosition(standPos)
    npc:SetSchedule(SCHED_FORCED_GO)
    timer.Simple(1.2, function()
        if not IsRoutineStillValid() then return end
        npc:ClearSchedule()
        npc:SetAngles(Angle(0, wallYaw, 0))
        npc:SetPoseParameter("head_yaw", 0)
        npc:SetPoseParameter("head_pitch", 6)
    end)

    -- Phase 2 (4.6s): Lean closely toward the wall during the licking/tasting moment!
    timer.Simple(4.6, function()
        if not IsRoutineStillValid() then return end
        npc:ClearSchedule()
        npc:SetAngles(Angle(0, wallYaw, 0))
        local tr = util.TraceHull({
            start = npc:GetPos(),
            endpos = leanPos,
            mins = npc:OBBMins(),
            maxs = npc:OBBMaxs(),
            filter = { npc },
            mask = MASK_NPCSOLID,
        })
        if not tr.Hit then
            npc:SetPos(leanPos)
        end
        npc:SetPoseParameter("head_pitch", 24)
        npc:SetPoseParameter("head_yaw", 0)
    end)

    -- Phase 3 (9.2s): Pull/lean back away from the wall in disgust ("They taste horrible!")
    timer.Simple(9.2, function()
        if not IsRoutineStillValid() then
            if state then state.wallLicking = false end
            return
        end
        local tr = util.TraceHull({
            start = npc:GetPos(),
            endpos = backPos,
            mins = npc:OBBMins(),
            maxs = npc:OBBMaxs(),
            filter = { npc },
            mask = MASK_NPCSOLID,
        })
        if not tr.Hit then
            npc:SetPos(backPos)
        end
        npc:SetPoseParameter("head_pitch", -20)
        timer.Simple(2.2, function()
            if IsValid(npc) then
                npc:SetPoseParameter("head_pitch", 0)
            end
            if state then
                state.wallLicking = false
            end
        end)
    end)
end

-- ============================================================================
-- INSTANCE INITIALIZATION & CLEANUP
-- ============================================================================

local function SendSpawnPrompt(npc, ply)
    if not IsValid(npc) or not IsValid(ply) then return end
    local state = ActiveBrothers[npc]
    if not state or state.isHostile or IsBetrayedPlayer(state, ply) then return end

    state.promptOpenFor = ply
    net.Start("GrigoriBrother_SpawnPrompt")
        net.WriteEntity(npc)
    net.Send(ply)
end

local function InitBrother(npc, owner)
    if not IsValid(npc) then return end
    if ActiveBrothers[npc] then return end

    local isHostile = (npc.IsGrigoriBrotherHostile == true)
        or (npc.NPCName == CONFIG.HostileClassKey)

    local cleanName = isHostile and CONFIG.HostileName or CONFIG.FriendlyName
    local npcKey = isHostile and CONFIG.HostileClassKey or CONFIG.OfficialName

    npc.IsGrigoriBrother = true
    npc.IsGrigoriBrotherHostile = isHostile
    npc.PrintName = cleanName
    npc.NPCName = npcKey

    -- Tag entity cleanly for killfeed & third-party HUD name-detector mods!
    npc:SetName(cleanName)
    npc:SetNWBool("IsGrigoriBrother", true)
    npc:SetNWBool("IsGrigoriBrotherHostile", isHostile)
    npc:SetNWString("Name", cleanName)
    npc:SetNWString("PrintName", cleanName)
    npc:SetNWString("NPCName", npcKey)

    local curWep = npc:GetActiveWeapon()
    if not IsValid(curWep) then
        npc:Give(CONFIG.PrimaryWeapon)
    end
    -- Exclusive Perfect Aim + iconic Grigori combat capabilities for Friendly Father Brother ONLY!
    -- Hostile Father Brother stays strictly at his original WEAPON_PROFICIENCY_VERY_GOOD!
    if isHostile then
        npc:SetCurrentWeaponProficiency(WEAPON_PROFICIENCY_VERY_GOOD)
    else
        npc:SetCurrentWeaponProficiency(WEAPON_PROFICIENCY_PERFECT)
        npc:CapabilitiesAdd(bit.bor(CAP_OPEN_DOORS, CAP_AUTO_DOORS, CAP_USE, CAP_DUCK, CAP_MOVE_JUMP))
    end

    if isHostile then
        npc:SetKeyValue("SquadName", "overwatch")
    else
        npc:SetKeyValue("SquadName", "npc_grigori_brother_solo_" .. npc:EntIndex())
    end

    ApplyFactionRelationships(npc, isHostile)

    local now = CurTime()
    local state = {
        isHostile              = isHostile,
        owner                  = IsValid(owner) and owner or nil,
        followTarget           = nil,
        following              = false,
        promptOpenFor          = nil,
        speechID               = 0,
        currentSound           = nil,
        speakingUntil          = 0,
        lastSpeechPriority     = 0,
        cooldowns              = {},
        clipCooldowns          = {},
        lastLineIndex          = {},
        memory                 = {},
        trackedGrenades        = {},
        topHatProp             = nil,
        danceProp              = nil,
        animDriver             = nil,
        animVisual             = nil,
        dancing                = false,
        playingActionAnim      = false,
        wallLicking            = false,
        danceIndex             = 0,
        closeFollowTime        = {},
        noticePrompted         = {},
        inventory              = {
            [CONFIG.PrimaryWeapon]   = true,
            [CONFIG.SecondaryWeapon] = true,
            [CONFIG.RevolverWeapon]  = true,
            [CONFIG.HeavyWeapon]     = true,
            -- Iconic Father Grigori Winchester rifle (`weapon_annabelle`) in Friendly Brother's loadout!
            ["weapon_annabelle"]     = (not isHostile) or nil,
        },
        nextBarrelSnipe        = now + 2.0,
        nextMedkitToss         = now + 6.0,
        nextRegenTick          = now + 2.0,
        customWeaponMeta       = {},
        customWeaponProp       = nil,
        customWeaponUsesProp   = false,
        activeCustomWeapon     = nil,
        preferredCustomWeapon  = nil,
        nextCustomFire         = 0,
        firingCustomWeapon     = false,
        swappingWeapon         = false,
        nextWeaponSwap         = now + 1.0,
        nextRPGFire            = 0,
        nextGrenadeThrow       = now + 3.0,
        nextDoubleBlast        = 0,
        firingDoubleBlast      = false,
        lastHitGroup           = HITGROUP_GENERIC,
        lastHitTime            = 0,
        playerHits             = {},
        playerLastHitTime      = {},
        betrayedPlayers        = {},
        gunAimTime             = {},
        nextPlayerShotSequence = 0,
        lastCombatTime         = 0,
        wasInCombat            = false,
        foughtCombine          = false,
        pursuitTarget          = nil,
        pursuitLastPos         = nil,
        pursuitLastVel         = Vector(0, 0, 0),
        pursuitLastSeen        = 0,
        patrolAnchor           = npc:GetPos(),
        nextPatrolMove         = now + math.Rand(3.5, 6.5),
        lastKnownPos           = npc:GetPos(),
        stuckSince             = nil,
        lastPlayerPos          = IsValid(owner) and owner:GetPos() or nil,
        playerIdleSince        = now,
        lastSawPlayer          = now,
        missedPlayerSpoken     = false,
        lastRelRefresh         = now,
        nextThreatScan         = now + 0.25,
        nextPickupScan         = now + 1.5,
        nextMemoryScan         = now + 1.5,
        nextHazardScan         = now + 0.4,
        nextGunAimScan         = now + 0.5,
        nextFollowTick         = now + 0.6,
        nextBanter             = now + math.Rand(CONFIG.BanterMinInterval, CONFIG.BanterMaxInterval),
    }

    ActiveBrothers[npc] = state
    AttachTopHat(npc, state)
end

hook.Add("EntityKeyValue", "GrigoriBrother_TagKeyValue", function(ent, key, value)
    if key == "grigori_brother" and value == "1" then
        ent.IsGrigoriBrother = true
        ent:SetNWBool("IsGrigoriBrother", true)
    elseif key == "grigori_brother_hostile" and value == "1" then
        ent.IsGrigoriBrother = true
        ent.IsGrigoriBrotherHostile = true
        ent:SetNWBool("IsGrigoriBrother", true)
        ent:SetNWBool("IsGrigoriBrotherHostile", true)
    end
end)

hook.Add("PlayerSpawnedNPC", "GrigoriBrother_PlayerSpawnedNPC", function(ply, ent)
    if not IsValid(ent) then return end
    if ent.NPCName == CONFIG.OfficialName
        or ent.NPCName == CONFIG.HostileClassKey
        or ent.IsGrigoriBrother
    then
        InitBrother(ent, ply)
    end
end)

hook.Add("PlayerInitialSpawn", "GrigoriBrother_PlayerJoinRel", function(ply)
    timer.Simple(1.0, function()
        if not IsValid(ply) then return end
        for npc, state in pairs(ActiveBrothers) do
            if IsValid(npc) then
                npc:AddEntityRelationship(ply, (state.isHostile or IsBetrayedPlayer(state, ply)) and D_HT or D_LI, 99)
            end
        end
    end)
end)

-- ============================================================================
-- E-KEY COMMAND MENU ("Make this NPC do...") & FOLLOW / DANCE / GIVE GUN
-- ============================================================================

local function SetFollowMode(npc, state, ply, enable)
    if not IsValid(npc) or not state or state.isHostile then return end

    if enable and IsValid(ply) then
        if state.dancing then StopDancing(npc, state) end
        state.wallLicking = false
        state.following = true
        state.followTarget = ply
        state.lastPlayerPos = ply:GetPos()
        state.playerIdleSince = CurTime()
        state.lastSawPlayer = CurTime()
        state.missedPlayerSpoken = false
        state.stuckSince = nil

        npc:SetNWEntity("GB_FollowTarget", ply)
        npc:SetKeyValue("SquadName", "npc_grigori_brother_ally_" .. ply:EntIndex())
        ApplyFactionRelationships(npc, false)

        NPC_GRIGORI_BROTHER.Speak(npc, "follow_accepted", PRIORITY_CRITICAL, "follow_choice", 1.0)
    else
        state.following = false
        state.followTarget = nil
        state.patrolAnchor = npc:GetPos()
        npc:SetNWEntity("GB_FollowTarget", NULL)
        npc:SetKeyValue("SquadName", "npc_grigori_brother_solo_" .. npc:EntIndex())
        ApplyFactionRelationships(npc, false)

        NPC_GRIGORI_BROTHER.Speak(npc, "follow_declined", PRIORITY_CRITICAL, "follow_choice", 1.0)
    end
end

hook.Add("PlayerUse", "GrigoriBrother_OpenUseMenu", function(ply, ent)
    if not CONFIG.AllowUseMenu then return end
    if not IsValid(ply) or not IsValid(ent) then return end

    local npc = ent.IsGrigoriBrother and ent or ent.GB_ParentBrother
    if not IsValid(npc) or not npc.IsGrigoriBrother then return end

    local state = ActiveBrothers[npc]
    if not state or state.isHostile or IsBetrayedPlayer(state, ply) then return end

    local now = CurTime()
    if (state.lastUseMenu or 0) + 0.75 > now then return end
    state.lastUseMenu = now

    state.menuOpenFor = ply
    net.Start("GrigoriBrother_OpenCommandMenu")
        net.WriteEntity(npc)
        net.WriteBool(state.following == true)
        net.WriteBool(state.dancing == true)
    net.Send(ply)
end)

net.Receive("GrigoriBrother_FollowChoice", function(_, ply)
    if not IsValid(ply) then return end

    local npc = net.ReadEntity()
    local accepted = net.ReadBool()

    if not IsValid(npc) or not npc.IsGrigoriBrother then return end
    local state = ActiveBrothers[npc]
    if not state or state.isHostile or IsBetrayedPlayer(state, ply) then return end

    if state.promptOpenFor ~= ply and state.owner ~= ply then return end
    state.promptOpenFor = nil

    SetFollowMode(npc, state, ply, accepted)
end)

net.Receive("GrigoriBrother_Command", function(_, ply)
    if not IsValid(ply) then return end

    local npc = net.ReadEntity()
    local cmd = net.ReadString()

    if not IsValid(npc) or not npc.IsGrigoriBrother then return end
    local state = ActiveBrothers[npc]
    if not state or state.isHostile or IsBetrayedPlayer(state, ply) then return end

    if state.menuOpenFor ~= ply and npc:GetPos():DistToSqr(ply:GetPos()) > (320 * 320) then return end

    if cmd == "follow_now" then
        SetFollowMode(npc, state, ply, true)
    elseif cmd == "stop_follow" then
        SetFollowMode(npc, state, ply, false)
    elseif cmd == "dance" then
        StartDancing(npc, state)
    elseif cmd == "stop_dance" then
        StopDancing(npc, state)
    elseif cmd == "give_weapon" then
        local plyWep = ply:GetActiveWeapon()
        if IsValid(plyWep) then
            local cls = plyWep:GetClass()
            if IsWeaponUsableByBrother(cls) then
                state.inventory[cls] = true
                if not IsNativeNPCWeapon(cls) then
                    state.customWeaponMeta = state.customWeaponMeta or {}
                    state.customWeaponMeta[cls] = CaptureWeaponMeta(plyWep, cls)
                    state.preferredCustomWeapon = cls
                else
                    state.preferredCustomWeapon = nil
                end
                npc:EmitSound("items/ammo_pickup.wav", 80, 100, 1.0, CHAN_ITEM)
                StartWeaponSwap(npc, state, cls, true)
            end
        end
    end
end)

-- ============================================================================
-- STOCK npc_monk VOICE INTERCEPTION & NEARBY NPC SPEECH RESPONSE
-- ============================================================================

hook.Add("EntityEmitSound", "GrigoriBrother_InterceptVoice", function(data)
    local ent = data.Entity
    if not IsValid(ent) then return end

    local snd = string.lower(data.SoundName or "")

    if ent.IsGrigoriBrother then
        if string.StartWith(snd, string.lower(CONFIG.SoundFolder)) then
            return
        end

        if string.find(snd, "weapon", 1, true)
            or string.find(snd, "footstep", 1, true)
            or string.find(snd, "physics", 1, true)
            or string.find(snd, "items/", 1, true)
        then
            return
        end

        local isStockVoice = string.find(snd, "vo/ravenholm/", 1, true) ~= nil
            or string.find(snd, "vo/npc/", 1, true) ~= nil
            or string.find(snd, "npc/monk/", 1, true) ~= nil
            or data.Channel == CHAN_VOICE

        if not isStockVoice then return end

        if ActiveBrothers[ent] then
            if string.find(snd, "firetrap", 1, true) or string.find(snd, "pyre", 1, true) or string.find(snd, "burn", 1, true) then
                SpeakDanger(ent, CONFIG.HazardCooldown)
            elseif string.find(snd, "pain", 1, true) or string.find(snd, "help", 1, true) then
                NPC_GRIGORI_BROTHER.Speak(ent, "injury_general", PRIORITY_HIGH, "injury", CONFIG.InjuryCooldown)
            elseif string.find(snd, "kill", 1, true) or string.find(snd, "madlaugh", 1, true) or string.find(snd, "engage", 1, true) then
                NPC_GRIGORI_BROTHER.Speak(ent, "combat_taunt", PRIORITY_NORMAL, "combat_taunt", CONFIG.CombatTauntCooldown)
            end
        end

        return false
    end

    -- Nearby NPC spoke -> occasionally snap back
    if next(ActiveBrothers) and ent:IsNPC() then
        local isNpcSpeech = (data.Channel == CHAN_VOICE)
            or string.find(snd, "vo/", 1, true) ~= nil
        if isNpcSpeech then
            local speakerPos = ent:GetPos()
            for npc, state in pairs(ActiveBrothers) do
                if IsValid(npc) and npc:Health() > 0
                    and not IsValid(npc:GetEnemy())
                    and npc:GetPos():DistToSqr(speakerPos) <= (360 * 360)
                    and CurTime() >= (state.speakingUntil or 0)
                then
                    if math.random() < 0.45 then
                        timer.Simple(0.85, function()
                            if IsValid(npc) and npc:Health() > 0 and ActiveBrothers[npc] == state then
                                NPC_GRIGORI_BROTHER.Speak(npc, "respond_npc", PRIORITY_LOW, "respond_npc", CONFIG.NpcRespondCooldown)
                            end
                        end)
                    end
                    break
                end
            end
        end
    end
end)

-- ============================================================================
-- HITGROUP INJURY, 10-ROUND PLAYER BETRAYAL, & BULLET/DOUBLE-BLAST HANDLERS
-- ============================================================================

local function TriggerHitgroupInjuryReaction(npc, state, hitgroup)
    if hitgroup == HITGROUP_HEAD then
        NPC_GRIGORI_BROTHER.Speak(npc, "injury_head", PRIORITY_HIGH, "injury", CONFIG.InjuryCooldown)
    elseif hitgroup == HITGROUP_LEFTARM or hitgroup == HITGROUP_RIGHTARM then
        NPC_GRIGORI_BROTHER.Speak(npc, "injury_hand", PRIORITY_HIGH, "injury", CONFIG.InjuryCooldown)
    elseif hitgroup == HITGROUP_LEFTLEG or hitgroup == HITGROUP_RIGHTLEG then
        NPC_GRIGORI_BROTHER.Speak(npc, "injury_leg", PRIORITY_HIGH, "injury", CONFIG.InjuryCooldown)
    else
        NPC_GRIGORI_BROTHER.Speak(npc, "injury_general", PRIORITY_HIGH, "injury", CONFIG.InjuryCooldown)
    end
end

local function TriggerPlayerShotReaction(npc, state, attacker)
    if not IsValid(npc) or not state or not IsValid(attacker) or not attacker:IsPlayer() then return end

    local now = CurTime()

    if IsBetrayedPlayer(state, attacker) then
        npc:AddEntityRelationship(attacker, D_HT, 99)
        npc:UpdateEnemyMemory(attacker, attacker:GetPos())
        local hg = (now - (state.lastHitTime or 0) <= 0.15) and state.lastHitGroup or HITGROUP_GENERIC
        if math.random() < 0.55 then
            TriggerHitgroupInjuryReaction(npc, state, hg)
        else
            NPC_GRIGORI_BROTHER.Speak(npc, "bullet_under_fire", PRIORITY_HIGH, "bullet_under_fire", CONFIG.UnderFireCooldown)
        end
        return
    end

    local lastHit = state.playerLastHitTime[attacker] or 0
    if (now - lastHit) >= 0.04 then
        state.playerLastHitTime[attacker] = now
        state.playerHits[attacker] = (state.playerHits[attacker] or 0) + 1
    end

    local hits = state.playerHits[attacker] or 1
    local threshold = CONFIG.BetrayalHitThreshold or 10

    if hits >= threshold then
        state.betrayedPlayers[attacker] = true
        if state.dancing then StopDancing(npc, state) end
        state.wallLicking = false
        if state.following and state.followTarget == attacker then
            state.following = false
            state.followTarget = nil
            npc:SetNWEntity("GB_FollowTarget", NULL)
        end

        npc:AddEntityRelationship(attacker, D_HT, 99)
        npc:SetEnemy(attacker)
        npc:UpdateEnemyMemory(attacker, attacker:GetPos())
        state.pursuitTarget = attacker
        state.pursuitLastPos = attacker:GetPos()
        state.pursuitLastSeen = now
        state.lastCombatTime = now
        state.wasInCombat = true

        NPC_GRIGORI_BROTHER.Speak(npc, "combat_pain", PRIORITY_CRITICAL, "player_betrayal", 2.0)
        return
    end

    npc:AddEntityRelationship(attacker, D_LI, 99)

    if hits >= 4 and now >= (state.nextPlayerShotSequence or 0) then
        state.nextPlayerShotSequence = now + CONFIG.PlayerShotSequenceCooldown
        NPC_GRIGORI_BROTHER.Speak(npc, "player_shot_followup", PRIORITY_HIGH, "player_shot_part2", CONFIG.PlayerShotSequenceCooldown)
    else
        NPC_GRIGORI_BROTHER.Speak(npc, "mad_player_shooting", PRIORITY_HIGH, "mad_player_shooting", CONFIG.PlayerShotMadCooldown)
    end
end

local function HandleBulletNearBrother(npc, attacker, isDirectHit, tr)
    if not IsValid(npc) or npc:Health() <= 0 then return end
    local state = ActiveBrothers[npc]
    if not state then return end

    local shooterKnown = CanSeeShooter(npc, attacker)

    if isDirectHit and not state.isHostile and IsValid(attacker) and attacker:IsPlayer() then
        if shooterKnown or IsBetrayedPlayer(state, attacker) then
            TriggerPlayerShotReaction(npc, state, attacker)
        else
            local now = CurTime()
            if (now - (state.playerLastHitTime[attacker] or 0)) >= 0.04 then
                state.playerLastHitTime[attacker] = now
                state.playerHits[attacker] = (state.playerHits[attacker] or 0) + 1
            end
            if (state.playerHits[attacker] or 0) >= (CONFIG.BetrayalHitThreshold or 10) then
                TriggerPlayerShotReaction(npc, state, attacker)
            else
                NPC_GRIGORI_BROTHER.Speak(npc, "bullet_unknown", PRIORITY_HIGH, "bullet_unknown", CONFIG.UnknownBulletCooldown)
            end
        end
        return
    end

    if not shooterKnown then
        if not isDirectHit and tr and tr.HitWorld and tr.HitNormal and tr.HitNormal.z > 0.6 then
            if math.random() < 0.55 then
                NPC_GRIGORI_BROTHER.Speak(npc, "bullet_ground", PRIORITY_HIGH, "bullet_ground", CONFIG.GroundBulletCooldown)
            else
                NPC_GRIGORI_BROTHER.Speak(npc, "bullet_unknown", PRIORITY_HIGH, "bullet_unknown", CONFIG.UnknownBulletCooldown)
            end
        else
            local spoke = NPC_GRIGORI_BROTHER.Speak(npc, "bullet_unknown", PRIORITY_HIGH, "bullet_unknown", CONFIG.UnknownBulletCooldown)
            if spoke and not IsValid(npc:GetEnemy()) then
                npc:SetSchedule(SCHED_ALERT_SCAN)
            end
        end

        if IsValid(attacker) and not IsSameFaction(npc, attacker) then
            npc:UpdateEnemyMemory(attacker, attacker:GetPos())
        end
        return
    end

    if isDirectHit then
        if IsValid(attacker) and attacker ~= state.followTarget and attacker:IsNPC() and IsSameFaction(npc, attacker) then
            npc:AddEntityRelationship(attacker, D_LI, 99)
            return
        end
        local hg = (CurTime() - (state.lastHitTime or 0) <= 0.15) and state.lastHitGroup or HITGROUP_GENERIC
        TriggerHitgroupInjuryReaction(npc, state, hg)
    else
        if tr and tr.HitWorld and tr.HitNormal and tr.HitNormal.z > 0.6 then
            NPC_GRIGORI_BROTHER.Speak(npc, "bullet_ground", PRIORITY_HIGH, "bullet_ground", CONFIG.GroundBulletCooldown)
        elseif tr and tr.StartPos and tr.StartPos.z > (npc:EyePos().z + 110) then
            NPC_GRIGORI_BROTHER.Speak(npc, "bullet_sky", PRIORITY_HIGH, "bullet_under_fire", CONFIG.UnderFireCooldown)
        elseif not state.isHostile and IsValid(attacker) and attacker:IsPlayer() and not IsBetrayedPlayer(state, attacker) then
            -- Friendly player intentionally firing shots right past Father Brother's head!
            local toNpc = (npc:WorldSpaceCenter() - attacker:EyePos()):GetNormalized()
            if attacker:GetAimVector():Dot(toNpc) >= 0.94 then
                NPC_GRIGORI_BROTHER.Speak(npc, "mad_player_shooting", PRIORITY_HIGH, "mad_player_shooting", CONFIG.PlayerShotMadCooldown)
            end
        elseif IsValid(attacker) and (npc:Disposition(attacker) == D_HT or npc:Disposition(attacker) == D_FR) then
            NPC_GRIGORI_BROTHER.Speak(npc, "bullet_under_fire", PRIORITY_HIGH, "bullet_under_fire", CONFIG.UnderFireCooldown)
        end
    end
end

hook.Add("ScaleNPCDamage", "GrigoriBrother_TrackHitGroup", function(npc, hitgroup)
    if IsValid(npc) and npc.IsGrigoriBrother and ActiveBrothers[npc] then
        ActiveBrothers[npc].lastHitGroup = hitgroup
        ActiveBrothers[npc].lastHitTime = CurTime()
    end
end)

hook.Add("EntityFireBullets", "GrigoriBrother_DetectBulletsAndDoubleBlast", function(attacker, bulletData)
    if not next(ActiveBrothers) then return end

    if IsValid(attacker) and attacker.IsGrigoriBrother and ActiveBrothers[attacker] then
        local state = ActiveBrothers[attacker]
        if state.firingDoubleBlast or state.firingCustomWeapon then return end

        local wep = attacker:GetActiveWeapon()
        local enemy = attacker:GetEnemy()
        local now = CurTime()
        local modifiedBullets = false

        -- Exclusive Perfect Aim for Friendly Father Brother ONLY (Hostile stays 100% original!)
        if not state.isHostile and IsValid(enemy) and ((enemy:IsPlayer() and enemy:Alive()) or (enemy:IsNPC() and enemy:Health() > 0)) then
            local wepCls = IsValid(wep) and wep:GetClass() or ""
            local isShotgun = (wepCls == CONFIG.PrimaryWeapon) or (bulletData.Num and bulletData.Num >= 4)
            local aimPos = enemy:WorldSpaceCenter()
            if enemy.HeadTarget and not isShotgun then
                local ht = enemy:HeadTarget(bulletData.Src or attacker:GetShootPos())
                if ht and ht:LengthSqr() > 1 then
                    aimPos = LerpVector(0.55, aimPos, ht)
                end
            end
            local exactDir = (aimPos - (bulletData.Src or attacker:GetShootPos())):GetNormalized()
            bulletData.Dir = exactDir
            bulletData.Spread = isShotgun and Vector(0.052, 0.052, 0) or Vector(0.003, 0.003, 0)
            modifiedBullets = true
        end

        if IsValid(wep)
            and wep:GetClass() == CONFIG.PrimaryWeapon
            and IsValid(enemy)
            and enemy:Health() > 0
            and now >= (state.nextDoubleBlast or 0)
            and attacker:GetPos():DistToSqr(enemy:GetPos()) <= (CONFIG.DoubleBlastDist * CONFIG.DoubleBlastDist)
        then
            local blastCD = state.isHostile and CONFIG.DoubleBlastCooldown or math.max(1.15, (CONFIG.DoubleBlastCooldown or 1.6) - 0.35)
            state.nextDoubleBlast = now + blastCD
            timer.Simple(0.06, function()
                if not IsValid(attacker) or attacker:Health() <= 0 or ActiveBrothers[attacker] ~= state then return end
                if not IsValid(enemy) or enemy:Health() <= 0 then return end
                local curWep = attacker:GetActiveWeapon()
                if not IsValid(curWep) or curWep:GetClass() ~= CONFIG.PrimaryWeapon then return end

                local shootPos = attacker:GetShootPos()
                local aimDir = (enemy:WorldSpaceCenter() - shootPos):GetNormalized()
                local dblSpread = state.isHostile and 0.085 or 0.055

                state.firingDoubleBlast = true
                attacker:FireBullets({
                    Attacker  = attacker,
                    Inflictor = curWep,
                    Num       = 7,
                    Src       = shootPos,
                    Dir       = aimDir,
                    Spread    = Vector(dblSpread, dblSpread, 0),
                    Tracer    = 1,
                    Force     = 6,
                    Damage    = 9,
                })
                state.firingDoubleBlast = false

                attacker:EmitSound("weapons/shotgun/shotgun_dbl_fire7.wav", 88, math.random(96, 104), 1.0, CHAN_WEAPON)
            end)
        end
        if modifiedBullets then return true end
        return
    end

    local oldCallback = bulletData.Callback
    local impactR2 = CONFIG.BulletImpactRadius * CONFIG.BulletImpactRadius
    local whizR2 = CONFIG.BulletWhizRadius * CONFIG.BulletWhizRadius

    -- Horrible-Aim Tracking: one shotRecord per EntityFireBullets call (groups shotgun pellets as 1 shot)
    local trackPlayerAim = IsValid(attacker) and attacker:IsPlayer() and IsPlayerHoldingFirearm(attacker)
    local shotRecord = nil
    if trackPlayerAim then
        shotRecord = {
            hitTarget = false,
            hadTarget = HasNearbyAimTargetForPlayer(attacker),
        }
        timer.Simple(0.06, function()
            if not IsValid(attacker) or not attacker:Alive() then return end
            local stat = PlayerAimStats[attacker]
            if not stat then
                stat = { misses = 0, lastMiss = 0 }
                PlayerAimStats[attacker] = stat
            end
            if shotRecord.hitTarget then
                stat.misses = 0
                return
            end
            if not shotRecord.hadTarget then return end

            local now = CurTime()
            if (now - (stat.lastMiss or 0)) > 6.5 then
                stat.misses = 0
            end
            stat.misses = stat.misses + 1
            stat.lastMiss = now

            if stat.misses >= 4 then
                local plyPos = attacker:GetPos()
                local bestNpc = nil
                local bestDist2 = 1250 * 1250
                for npc, _ in pairs(ActiveBrothers) do
                    if IsValid(npc) and npc:Health() > 0 then
                        local d2 = npc:GetPos():DistToSqr(plyPos)
                        if d2 <= bestDist2 and npc:Visible(attacker) then
                            bestDist2 = d2
                            bestNpc = npc
                        end
                    end
                end
                if IsValid(bestNpc) then
                    if NPC_GRIGORI_BROTHER.Speak(bestNpc, "player_horrible_aim", PRIORITY_HIGH, "player_horrible_aim", CONFIG.HorribleAimCooldown) then
                        stat.misses = 0
                    end
                end
            end
        end)
    end

    bulletData.Callback = function(atk, tr, dmginfo)
        local ret
        if isfunction(oldCallback) then
            ret = oldCallback(atk, tr, dmginfo)
        end

        if shotRecord and tr and IsValid(tr.Entity) and IsAimTargetEntity(tr.Entity) and tr.Entity ~= atk then
            shotRecord.hitTarget = true
        end

        if tr and tr.StartPos and tr.HitPos then
            for npc, state in pairs(ActiveBrothers) do
                if IsValid(npc) and npc:Health() > 0 and atk ~= npc then
                    local isDirect = (tr.Entity == npc)
                    local center = npc:WorldSpaceCenter()
                    if isDirect
                        or tr.HitPos:DistToSqr(center) <= impactR2
                        or PointToSegmentDistSqr(center, tr.StartPos, tr.HitPos) <= whizR2
                    then
                        HandleBulletNearBrother(npc, atk, isDirect, tr)
                    elseif IsValid(atk) and not IsSameFaction(npc, atk)
                        and tr.StartPos:DistToSqr(center) <= (1400 * 1400)
                        and not IsValid(npc:GetEnemy())
                    then
                        npc:UpdateEnemyMemory(atk, atk:GetPos())
                        state.pursuitTarget = atk
                        state.pursuitLastPos = atk:GetPos()
                        state.pursuitLastSeen = CurTime()
                    end
                end
            end
        end

        return ret
    end

    return true
end)

hook.Add("EntityTakeDamage", "GrigoriBrother_TakeDamage", function(target, dmginfo)
    if not next(ActiveBrothers) or not IsValid(target) then return end

    local attacker = dmginfo:GetAttacker()

    -- Any landed hit by a player resets their horrible-aim miss streak
    if IsValid(attacker) and attacker:IsPlayer() and target ~= attacker and IsAimTargetEntity(target) then
        if PlayerAimStats[attacker] then
            PlayerAimStats[attacker].misses = 0
        end
    end

    if target.IsGrigoriBrother and ActiveBrothers[target] then
        local state = ActiveBrothers[target]

        if state.dancing then StopDancing(target, state) end
        state.wallLicking = false

        if IsValid(attacker) and attacker:IsNPC() and IsSameFaction(target, attacker) then
            target:AddEntityRelationship(attacker, D_LI, 99)
            attacker:AddEntityRelationship(target, D_LI, 99)
            return
        end

        -- Iconic Father Grigori Ravenholm toughness for Friendly Father Brother ONLY!
        -- (65% fire resistance + quick extinguish + 30% zombie/headcrab melee resistance)
        if not state.isHostile then
            if dmginfo:IsDamageType(DMG_BURN) or dmginfo:IsDamageType(DMG_SLOWBURN) then
                dmginfo:ScaleDamage(0.35)
                if target:IsOnFire() then
                    timer.Simple(1.8, function()
                        if IsValid(target) and target:IsOnFire() then target:Extinguish() end
                    end)
                end
            elseif IsValid(attacker) and attacker:IsNPC() and MONSTER_NPC_CLASSES[attacker:GetClass()] then
                dmginfo:ScaleDamage(0.70)
            end
        end

        if dmginfo:IsDamageType(DMG_BURN) or dmginfo:IsDamageType(DMG_SLOWBURN) then
            SpeakDanger(target, CONFIG.HazardCooldown)
        elseif dmginfo:IsExplosionDamage() or dmginfo:IsDamageType(DMG_BLAST) then
            SpeakExplosiveDanger(target, CONFIG.HazardCooldown)
            timer.Simple(CONFIG.GrenadeAftermathDelay, function()
                if IsValid(target) and target:Health() > 0 and ActiveBrothers[target] then
                    NPC_GRIGORI_BROTHER.Speak(target, "grenade_aftermath", PRIORITY_HIGH, "grenade_aftermath", 24.0)
                end
            end)
        elseif not state.isHostile and IsValid(attacker) and attacker:IsPlayer() then
            if CanSeeShooter(target, attacker) or IsBetrayedPlayer(state, attacker) then
                TriggerPlayerShotReaction(target, state, attacker)
            else
                local now = CurTime()
                if (now - (state.playerLastHitTime[attacker] or 0)) >= 0.04 then
                    state.playerLastHitTime[attacker] = now
                    state.playerHits[attacker] = (state.playerHits[attacker] or 0) + 1
                end
                if (state.playerHits[attacker] or 0) >= (CONFIG.BetrayalHitThreshold or 10) then
                    TriggerPlayerShotReaction(target, state, attacker)
                else
                    NPC_GRIGORI_BROTHER.Speak(target, "bullet_unknown", PRIORITY_HIGH, "bullet_unknown", CONFIG.UnknownBulletCooldown)
                end
            end
        elseif dmginfo:IsBulletDamage() then
            if CanSeeShooter(target, attacker) then
                local hg = (CurTime() - (state.lastHitTime or 0) <= 0.15) and state.lastHitGroup or HITGROUP_GENERIC
                TriggerHitgroupInjuryReaction(target, state, hg)
            else
                NPC_GRIGORI_BROTHER.Speak(target, "bullet_unknown", PRIORITY_HIGH, "bullet_unknown", CONFIG.UnknownBulletCooldown)
            end
        elseif IsValid(attacker) and attacker ~= target then
            local hg = (CurTime() - (state.lastHitTime or 0) <= 0.15) and state.lastHitGroup or HITGROUP_GENERIC
            TriggerHitgroupInjuryReaction(target, state, hg)
        end

        if not state.isHostile and IsValid(attacker) and attacker:IsPlayer() then
            target:AddEntityRelationship(attacker, IsBetrayedPlayer(state, attacker) and D_HT or D_LI, 99)
        elseif IsValid(attacker) and not IsSameFaction(target, attacker) then
            target:AddEntityRelationship(attacker, D_HT, 99)
            target:UpdateEnemyMemory(attacker, attacker:GetPos())
            if IsCombineSide(attacker) then
                state.foughtCombine = true
            end
        end
        return
    end

    if IsValid(attacker) and (attacker:IsNPC() or attacker:IsPlayer()) then
        local targetPos = target:GetPos()
        for npc, state in pairs(ActiveBrothers) do
            if IsValid(npc) and npc:Health() > 0 and not IsSameFaction(npc, attacker) then
                local isProtected = false
                if state.isHostile then
                    isProtected = target:IsNPC() and IsCombineSide(target)
                        and npc:GetPos():DistToSqr(targetPos) <= (1200 * 1200)
                else
                    isProtected = (state.following and target == state.followTarget)
                        or (target:IsNPC() and IsResistanceSide(target) and npc:GetPos():DistToSqr(targetPos) <= (1100 * 1100))
                end

                if isProtected then
                    npc:AddEntityRelationship(attacker, D_HT, 99)
                    npc:UpdateEnemyMemory(attacker, attacker:GetPos())
                    state.pursuitTarget = attacker
                    state.pursuitLastPos = attacker:GetPos()
                    state.pursuitLastSeen = CurTime()
                    if IsCombineSide(attacker) then
                        state.foughtCombine = true
                    end
                end
            end
        end
    end
end)

-- ============================================================================
-- FACTION SYNC FOR NEWLY SPAWNED NPCS & CLEANUP
-- ============================================================================

hook.Add("OnEntityCreated", "GrigoriBrother_FactionSync", function(ent)
    if not next(ActiveBrothers) or not IsValid(ent) then return end
    timer.Simple(0.1, function()
        if not IsValid(ent) or not ent:IsNPC() then return end
        for npc, state in pairs(ActiveBrothers) do
            if IsValid(npc) and npc ~= ent then
                if state.isHostile then
                    if IsCombineSide(ent) then
                        npc:AddEntityRelationship(ent, D_LI, 99)
                        ent:AddEntityRelationship(npc, D_LI, 99)
                    elseif IsResistanceSide(ent) or MONSTER_NPC_CLASSES[ent:GetClass()] then
                        npc:AddEntityRelationship(ent, D_HT, 99)
                        ent:AddEntityRelationship(npc, D_HT, 99)
                    end
                else
                    if IsResistanceSide(ent) then
                        npc:AddEntityRelationship(ent, D_LI, 99)
                        ent:AddEntityRelationship(npc, D_LI, 99)
                    elseif IsCombineSide(ent) or MONSTER_NPC_CLASSES[ent:GetClass()] then
                        npc:AddEntityRelationship(ent, D_HT, 99)
                        ent:AddEntityRelationship(npc, D_HT, 99)
                    end
                end
            end
        end
    end)
end)

hook.Add("EntityRemoved", "GrigoriBrother_CleanupAndAftermath", function(ent)
    if not IsValid(ent) then return end

    if ActiveBrothers[ent] then
        RemoveAvatarProps(ActiveBrothers[ent])
        StopSpeech(ent, ActiveBrothers[ent])
        ActiveBrothers[ent] = nil
        return
    end

    for npc, state in pairs(ActiveBrothers) do
        if state.trackedGrenades and state.trackedGrenades[ent] then
            state.trackedGrenades[ent] = nil
            timer.Simple(CONFIG.GrenadeAftermathDelay, function()
                if not IsValid(npc) or npc:Health() <= 0 or not ActiveBrothers[npc] then return end
                NPC_GRIGORI_BROTHER.Speak(npc, "grenade_aftermath", PRIORITY_HIGH, "grenade_aftermath", 22.0)
            end)
        end
    end
end)

hook.Add("OnNPCKilled", "GrigoriBrother_MemoryDeathUpdate", function(victim)
    if not IsValid(victim) then return end

    if ActiveBrothers[victim] then
        RemoveAvatarProps(ActiveBrothers[victim])
        StopSpeech(victim, ActiveBrothers[victim])
        ActiveBrothers[victim] = nil
        return
    end

    local idx = victim:EntIndex()
    local now = CurTime()
    for _, state in pairs(ActiveBrothers) do
        local mem = state.memory[idx]
        if mem then
            mem.alive = false
            mem.diedAt = now
        end
        if state.pursuitTarget == victim then
            state.pursuitTarget = nil
        end
    end
end)

-- ============================================================================
-- 10x ENHANCED THREAT SCANNER, METROCOP MCPD YELL, GRENADES, & WALL PURSUIT
-- ============================================================================

local function PickPatrolPoint(npc, anchorPos)
    local mins, maxs = npc:OBBMins(), npc:OBBMaxs()
    for _ = 1, 5 do
        local ang = math.Rand(0, math.pi * 2)
        local rad = math.Rand(140, CONFIG.PatrolRadius)
        local candidate = anchorPos + Vector(math.cos(ang) * rad, math.sin(ang) * rad, 36)

        local groundTr = util.TraceHull({
            start = candidate,
            endpos = candidate - Vector(0, 0, 140),
            mins = mins,
            maxs = maxs,
            filter = { npc },
            mask = MASK_NPCSOLID,
        })

        if groundTr.Hit and not groundTr.StartSolid and not groundTr.AllSolid then
            return groundTr.HitPos + Vector(0, 0, 4)
        end
    end
    return nil
end

-- ============================================================================
-- FATHER BROTHER TACTICAL THREAT ASSESSMENT, COVER RETREAT, DUCKING, & CORNER
-- BLIND-FIRING AROUND WALLS WHEN OVERWHELMED!
-- ============================================================================

local function FindCornerCoverSpot(npc, threatPos)
    if not IsValid(npc) or not threatPos then return nil end
    local npcPos = npc:GetPos()
    local threatEye = threatPos + Vector(0, 0, 52)
    local mins, maxs = npc:OBBMins(), npc:OBBMaxs()
    local bestCover = nil
    local bestScore = -math.huge

    -- Sweep 12 radial rays around Father Brother to find a real solid wall/corner!
    for i = 0, 11 do
        local rad = i * (math.pi / 6)
        local dir = Vector(math.cos(rad), math.sin(rad), 0)
        local wallTr = util.TraceLine({
            start  = npcPos + Vector(0, 0, 44),
            endpos = npcPos + Vector(0, 0, 44) + dir * 360,
            filter = { npc },
            mask   = MASK_SOLID_BRUSHONLY,
        })
        if wallTr.Hit and wallTr.HitWorld and math.abs(wallTr.HitNormal.z) < 0.35 then
            local wallNorm = Vector(wallTr.HitNormal.x, wallTr.HitNormal.y, 0):GetNormalized()
            local wallTang = Vector(-wallNorm.y, wallNorm.x, 0)
            -- Stand snugly on the safe side of this wall (~28u off the wall surface)
            local baseSpot = wallTr.HitPos + wallNorm * 28
            local groundTr = util.TraceLine({
                start  = baseSpot + Vector(0, 0, 24),
                endpos = baseSpot - Vector(0, 0, 110),
                filter = { npc },
                mask   = MASK_SOLID_BRUSHONLY,
            })
            if groundTr.Hit and not groundTr.StartSolid then
                local spot = groundTr.HitPos + Vector(0, 0, 2)
                -- Must block line of sight from threat while ducked behind this wall!
                local duckEye = spot + Vector(0, 0, 38)
                local shieldTr = util.TraceLine({
                    start  = threatEye,
                    endpos = duckEye,
                    filter = { npc },
                    mask   = MASK_SOLID_BRUSHONLY,
                })
                if shieldTr.Hit then
                    -- Check if either the left or right side of this wall forms a real corner to blind-fire around!
                    for _, sideSign in ipairs({ 1, -1 }) do
                        local peekDir = wallTang * sideSign
                        local peekPos = spot + peekDir * 44 + Vector(0, 0, 46)
                        local clearCornerTr = util.TraceLine({
                            start  = spot + Vector(0, 0, 46),
                            endpos = peekPos,
                            filter = { npc },
                            mask   = MASK_SOLID_BRUSHONLY,
                        })
                        if not clearCornerTr.Hit then
                            local fireLineTr = util.TraceLine({
                                start  = peekPos,
                                endpos = threatEye,
                                filter = { npc },
                                mask   = MASK_SOLID_BRUSHONLY,
                            })
                            if not fireLineTr.Hit then
                                local hullTr = util.TraceHull({
                                    start  = spot + Vector(0, 0, 6),
                                    endpos = spot + Vector(0, 0, 6),
                                    mins   = mins,
                                    maxs   = maxs,
                                    filter = { npc },
                                    mask   = MASK_NPCSOLID,
                                })
                                if not hullTr.Hit then
                                    local distFromMe = npcPos:Distance(spot)
                                    local awayBonus  = (spot - threatPos):Length() * 0.25
                                    local score = awayBonus - distFromMe * 0.6
                                    if score > bestScore then
                                        bestScore = score
                                        bestCover = {
                                            coverPos = spot,
                                            wallNorm = wallNorm,
                                            peekSide = peekDir,
                                            peekPos  = peekPos,
                                        }
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    return bestCover
end

local function FireBlindBurstAroundCorner(npc, state, cover, target, now)
    if not IsValid(npc) or not IsValid(target) or not cover then return end
    local peekOrigin = cover.peekPos or (npc:GetPos() + cover.peekSide * 42 + Vector(0, 0, 44))
    local aimPos     = target:WorldSpaceCenter() + Vector(0, 0, math.Rand(-6, 8))
    local aimDir     = (aimPos - peekOrigin):GetNormalized()

    -- Visually lean / angle toward the corner edge while staying crouched behind cover!
    local cornerAng = (cover.peekSide + aimDir * 0.6):Angle()
    npc:SetAngles(Angle(0, cornerAng.y, 0))

    local curWep = npc:GetActiveWeapon()
    local wepCls = IsValid(curWep) and curWep:GetClass() or "weapon_shotgun"
    local isShotgun = (wepCls == "weapon_shotgun" or wepCls == "weapon_annabelle")
    local shots = isShotgun and 1 or math.random(2, 4)

    for b = 0, shots - 1 do
        timer.Simple(b * 0.11, function()
            if not IsValid(npc) or npc:Health() <= 0 or ActiveBrothers[npc] ~= state or not IsValid(target) then return end
            local liveDir = (target:WorldSpaceCenter() - peekOrigin):GetNormalized()
            state.firingCustomWeapon = true
            npc:FireBullets({
                Attacker  = npc,
                Inflictor = IsValid(curWep) and curWep or npc,
                Num       = isShotgun and 6 or 1,
                Src       = peekOrigin,
                Dir       = liveDir,
                Spread    = isShotgun and Vector(0.095, 0.095, 0) or Vector(0.068, 0.068, 0),
                Tracer    = 1,
                Force     = 4,
                Damage    = isShotgun and 11 or 15,
            })
            state.firingCustomWeapon = false

            local snd = isShotgun and "weapons/shotgun/shotgun_fire7.wav"
                or ((wepCls == "weapon_ar2") and "weapons/ar2/fire1.wav"
                or ((wepCls == "weapon_357") and "weapons/357/357_fire2.wav"
                or "weapons/pistol/pistol_fire2.wav"))
            npc:EmitSound(snd, 88, math.random(95, 105), 0.92, CHAN_WEAPON)

            local ef = EffectData()
            ef:SetOrigin(peekOrigin)
            ef:SetAngles(liveDir:Angle())
            ef:SetScale(1.0)
            util.Effect("MuzzleEffect", ef, true, true)
        end)
    end
end

local function UpdateTacticalCoverAndBlindFire(npc, state, threatCount, primaryThreat, now)
    if state.dancing or state.playingActionAnim or state.wallLicking then
        state.tacticalCover = nil
        return false
    end

    local hpFrac = npc:Health() / math.max(1, npc:GetMaxHealth())
    local overwhelmed = (threatCount >= 3) or (threatCount >= 2 and hpFrac <= 0.62)

    if state.tacticalCover then
        local cov = state.tacticalCover
        -- Exit cover cleanly if threat died, no longer overwhelmed, expired, or enemies flanked around our wall!
        if not IsValid(primaryThreat)
            or ((primaryThreat:IsPlayer() and not primaryThreat:Alive()) or (primaryThreat:IsNPC() and primaryThreat:Health() <= 0))
            or threatCount <= 1
            or now >= (cov.expireAt or 0)
        then
            state.tacticalCover = nil
            state.nextCoverCooldown = now + 11.0
            npc:ClearSchedule()
            return false
        end

        local npcPos = npc:GetPos()
        local distToCover = npcPos:Distance(cov.coverPos)

        if cov.phase == "retreating" then
            if distToCover <= 58 or now >= (cov.retreatDeadline or 0) then
                cov.phase = "ducking"
                cov.nextBlindFire = now + math.Rand(0.85, 1.35)
                npc:StopMoving()
                npc:ClearSchedule()
                npc:SetSchedule(SCHED_COWER)
            else
                npc:SetLastPosition(cov.coverPos)
                npc:SetSchedule(SCHED_FORCED_GO_RUN)
            end
            return true

        elseif cov.phase == "ducking" then
            -- Verify cover still shields us from primaryThreat (if flanked, bail out cleanly!)
            local shieldCheck = util.TraceLine({
                start  = primaryThreat:WorldSpaceCenter(),
                endpos = npcPos + Vector(0, 0, 38),
                filter = { npc, primaryThreat },
                mask   = MASK_SOLID_BRUSHONLY,
            })
            if not shieldCheck.Hit then
                state.tacticalCover = nil
                state.nextCoverCooldown = now + 8.0
                npc:ClearSchedule()
                return false
            end

            -- Keep Father Brother visibly ducked/crouched tucked behind the wall!
            local curSched = npc.GetCurrentSchedule and npc:GetCurrentSchedule() or -1
            if curSched ~= SCHED_COWER then
                npc:SetSchedule(SCHED_COWER)
            end
            npc:SetActivity(ACT_CROUCHIDLE)

            -- Periodically reach weapon around the wall corner and blind-fire a burst at the enemy crowd!
            if now >= (cov.nextBlindFire or 0) then
                cov.nextBlindFire = now + math.Rand(1.45, 2.25)
                -- Refresh corner peek offset from current ground pos so bullets always clear the wall edge
                cov.peekPos = npcPos + cov.peekSide * 44 + Vector(0, 0, 46)
                FireBlindBurstAroundCorner(npc, state, cov, primaryThreat, now)
            end
            return true
        end
    end

    -- Trigger tactical cover retreat when Father Brother recognizes there are too many enemies!
    if overwhelmed and IsValid(primaryThreat) and now >= (state.nextCoverCooldown or 0) then
        local cover = FindCornerCoverSpot(npc, primaryThreat:GetPos())
        if cover then
            cover.phase           = "retreating"
            cover.retreatDeadline = now + 3.2
            cover.expireAt        = now + math.Rand(8.5, 11.5)
            cover.nextBlindFire   = now + 1.5
            state.tacticalCover   = cover
            state.pursuingAroundWall = false

            SpeakDanger(npc, 8.0)
            npc:SetLastPosition(cover.coverPos)
            npc:SetSchedule(SCHED_FORCED_GO_RUN)
            return true
        else
            -- No corner wall nearby -> brief tactical fall-back using HL2 cover schedule!
            state.nextCoverCooldown = now + 7.5
            SpeakDanger(npc, 10.0)
            npc:SetSchedule(SCHED_TAKE_COVER_FROM_ENEMY)
        end
    end

    return false
end

local function ScanThreatsAndAwareness(npc, state, now)
    local npcPos = npc:GetPos()
    local bestThreat = nil
    local bestScore = -1
    local sawMetrocopNow = false
    local sawGunshipNow = false
    local nearbyThreatCount = 0

    for _, ent in ipairs(ents.FindInSphere(npcPos, CONFIG.ThreatScanRadius)) do
        if IsValid(ent) and ent ~= npc then
            local isPotentialTarget = false
            if ent:IsNPC() and ent:Health() > 0 then
                local disp = npc:Disposition(ent)
                isPotentialTarget = (disp == D_HT or disp == D_FR)
            elseif (state.isHostile or IsBetrayedPlayer(state, ent)) and ent:IsPlayer() and ent:Alive() and not (GetConVar("ai_ignoreplayers") and GetConVar("ai_ignoreplayers"):GetBool()) then
                isPotentialTarget = true
            end

            if isPotentialTarget then
                local dist = npcPos:Distance(ent:GetPos())
                if dist <= 950 then
                    nearbyThreatCount = nearbyThreatCount + 1
                end
                if npc:Visible(ent) then
                    npc:UpdateEnemyMemory(ent, ent:GetPos())
                    local cls = ent:GetClass()
                    if cls == "npc_metropolice" and not state.isHostile then
                        sawMetrocopNow = true
                    elseif (cls == "npc_combinegunship" or cls == "npc_helicopter") and not state.isHostile then
                        sawGunshipNow = true
                    end

                    local score = (CONFIG.ThreatScanRadius - dist)
                    if HEAVY_THREAT_CLASSES[cls] or (ent.BG_BullseyeOwner and IsValid(ent.BG_BullseyeOwner) and ent.BG_BullseyeOwner.IsHydraBoss) then
                        score = score + 550 -- Prioritize aerial/boss threats with RPG!
                    elseif ent == npc:GetEnemy() then
                        score = score + 220
                    end
                    if score > bestScore then
                        bestScore = score
                        bestThreat = ent
                    end
                end
            end
        end
    end

    -- Immediate high-priority sight yells!
    if sawGunshipNow then
        NPC_GRIGORI_BROTHER.Speak(npc, "react_gunship", PRIORITY_HIGH, "react_gunship", 22.0)
    elseif sawMetrocopNow then
        NPC_GRIGORI_BROTHER.Speak(npc, "react_metrocop", PRIORITY_HIGH, "react_metrocop", 22.0)
    end

    -- Tactical Cover & Corner Blind-Fire Maneuver when outnumbered/overwhelmed!
    local coverTarget = IsValid(bestThreat) and bestThreat or (IsValid(npc:GetEnemy()) and npc:GetEnemy() or state.pursuitTarget)
    if UpdateTacticalCoverAndBlindFire(npc, state, nearbyThreatCount, coverTarget, now) then
        state.lastCombatTime = now
        state.wasInCombat = true
        return
    end

    -- Case 1: Active visible threat spotted!
    if IsValid(bestThreat) then
        if state.dancing then StopDancing(npc, state) end
        state.wallLicking = false
        state.lastCombatTime = now
        state.wasInCombat = true
        if IsCombineSide(bestThreat) then
            state.foughtCombine = true
        end

        local curEnemy = npc:GetEnemy()
        if not IsValid(curEnemy)
            or curEnemy:Health() <= 0
            or not npc:Visible(curEnemy)
            or HEAVY_THREAT_CLASSES[bestThreat:GetClass()]
            or npcPos:DistToSqr(bestThreat:GetPos()) < npcPos:DistToSqr(curEnemy:GetPos()) * 0.65
        then
            npc:SetEnemy(bestThreat)
        end

        if state.pursuingAroundWall then
            state.pursuingAroundWall = false
            npc:ClearSchedule()
        end

        state.pursuitTarget = bestThreat
        state.pursuitLastPos = bestThreat:GetPos()
        state.pursuitLastVel = bestThreat:GetVelocity()
        state.pursuitLastSeen = now

        -- Throw a Combine frag grenade if 2+ enemies are clustered in front!
        if not TryThrowGrenade(npc, state, bestThreat, now) then
            UpdateWeaponChoice(npc, state, now)
        end
        return
    end

    -- Case 2: Spotted threat ducked behind a wall / around a corner -> push around the wall!
    local target = state.pursuitTarget
    if IsValid(target)
        and ((target:IsPlayer() and target:Alive()) or (target:IsNPC() and target:Health() > 0))
        and (now - (state.pursuitLastSeen or 0)) <= CONFIG.WallPursuitDuration
    then
        local targetPos = target:GetPos()
        local distToTarget = npcPos:Distance(targetPos)
        local leashOK = true
        if not state.isHostile and state.following and IsValid(state.followTarget) and state.followTarget:Alive() then
            leashOK = npcPos:Distance(state.followTarget:GetPos()) < CONFIG.FollowCombatPullDist
        end

        if leashOK and distToTarget <= CONFIG.WallPursuitMaxDist then
            state.lastCombatTime = now
            state.pursuingAroundWall = true

            local goalPos = targetPos
            if state.pursuitLastPos and npcPos:DistToSqr(state.pursuitLastPos) > (150 * 150) then
                local vel = state.pursuitLastVel or Vector(0, 0, 0)
                vel.z = 0
                if vel:LengthSqr() > 400 then
                    goalPos = state.pursuitLastPos + vel:GetNormalized() * 140
                else
                    goalPos = state.pursuitLastPos
                end
            end

            npc:UpdateEnemyMemory(target, targetPos)
            npc:SetLastPosition(goalPos)
            npc:SetSchedule(SCHED_FORCED_GO_RUN)
            UpdateWeaponChoice(npc, state, now)
            return
        end
    end

    state.pursuitTarget = nil
    state.pursuingAroundWall = false

    -- Post-combat relief / Combine escape check
    if state.wasInCombat and (now - (state.lastCombatTime or 0)) >= CONFIG.PostCombatDelay then
        state.wasInCombat = false
        if not state.isHostile then
            local plyAliveNearby = false
            if state.following and IsValid(state.followTarget) and state.followTarget:Alive() and npc:Visible(state.followTarget) then
                plyAliveNearby = true
            else
                for _, ply in ipairs(player.GetAll()) do
                    if IsValid(ply) and ply:Alive() and not IsBetrayedPlayer(state, ply) and ply:GetPos():DistToSqr(npcPos) <= (900 * 900) and npc:Visible(ply) then
                        plyAliveNearby = true
                        break
                    end
                end
            end

            if state.foughtCombine and math.random() < 0.55 then
                NPC_GRIGORI_BROTHER.Speak(npc, "escaped_combine", PRIORITY_NORMAL, "post_combat", CONFIG.PostCombatCooldown)
            elseif plyAliveNearby then
                NPC_GRIGORI_BROTHER.Speak(npc, "relieved_player_alive", PRIORITY_NORMAL, "post_combat", CONFIG.PostCombatCooldown)
            end
        end
        state.foughtCombine = false
    end

    -- Case 3: Idle look-around head sweep & automatic area patrol with SPAS-12
    if state.dancing or state.wallLicking or state.playingActionAnim then return end

    npc:SetPoseParameter("head_yaw", math.sin(now * 1.45 + npc:EntIndex()) * 42)
    UpdateWeaponChoice(npc, state, now)

    if CONFIG.PatrolEnabled and (state.isHostile or not state.following) then
        if now >= (state.nextPatrolMove or 0) then
            state.nextPatrolMove = now + CONFIG.PatrolInterval + math.Rand(0, 3.0)
            if math.random() < 0.35 then
                npc:SetSchedule(SCHED_ALERT_SCAN)
            else
                local dest = PickPatrolPoint(npc, state.patrolAnchor or npcPos)
                if dest then
                    npc:SetLastPosition(dest)
                    npc:SetSchedule(SCHED_FORCED_GO)
                end
            end
        end
    end
end

-- ============================================================================
-- PERIODIC SCANNERS (HAZARDS, NPC MEMORY, MONOLOGUING, & PERMANENT FOLLOWER)
-- ============================================================================

local function ScanHazards(npc, state, now)
    if npc:IsOnFire() then
        SpeakDanger(npc, CONFIG.HazardCooldown)
        return
    end

    local npcPos = npc:GetPos()
    local plyPos = (not state.isHostile and state.following and IsValid(state.followTarget) and state.followTarget:Alive())
        and state.followTarget:GetPos() or nil

    for _, ent in ipairs(ents.FindInSphere(npcPos, 480)) do
        if IsValid(ent) and ent ~= npc then
            local cls = ent:GetClass()

            -- Ignore his own thrown grenades so he doesn't panic at his own throw!
            -- Grenades ONLY trigger grenade/explosive warning lines (never fire/general cover lines)!
            if GRENADE_CLASSES[cls] and ent.GB_ThrownByBrother ~= npc then
                state.trackedGrenades[ent] = now
                SpeakGrenadeDanger(npc, state, CONFIG.GrenadeCooldown)
                return
            end

            if cls == "env_fire" or cls == "entityflame"
                or (ent:IsOnFire() and ent:GetPos():DistToSqr(npcPos) <= 260 * 260)
            then
                SpeakDanger(npc, CONFIG.HazardCooldown)
                return
            end

            if cls == "rpg_missile" and ent:GetOwner() ~= npc then
                SpeakExplosiveDanger(npc, CONFIG.HazardCooldown)
                return
            elseif DANGER_PROJECTILE_CLASSES[cls] and ent:GetOwner() ~= npc then
                SpeakDanger(npc, CONFIG.HazardCooldown)
                return
            elseif string.StartWith(cls, "prop_physics") then
                local vel = ent:GetVelocity()
                if vel:LengthSqr() >= 380 * 380 then
                    local velDir = vel:GetNormalized()
                    local toNpc = (npcPos - ent:GetPos()):GetNormalized()
                    local approachingNpc = velDir:Dot(toNpc) > 0.55
                    local approachingPly = plyPos and (velDir:Dot((plyPos - ent:GetPos()):GetNormalized()) > 0.55)
                    if approachingNpc or approachingPly then
                        SpeakDanger(npc, CONFIG.HazardCooldown)
                        return
                    end
                end
            end
        end
    end
end

local function ScanNPCMemory(npc, state, now)
    for idx, entry in pairs(state.memory) do
        if (now - entry.lastSeen) > CONFIG.MemoryDuration then
            state.memory[idx] = nil
        end
    end

    local npcPos = npc:GetPos()
    for _, other in ipairs(ents.FindInSphere(npcPos, CONFIG.MemoryScanRadius)) do
        if IsValid(other) and other ~= npc and other:IsNPC() and other:Health() > 0 then
            if npc:Visible(other) then
                local idx = other:EntIndex()
                local cls = other:GetClass()
                local disp = npc:Disposition(other)
                local isHostile = (disp == D_HT or disp == D_FR)

                local kind = "friendly"
                if cls == "npc_monk" and not other.IsGrigoriBrother then
                    kind = "monk_brother"
                elseif cls == "npc_metropolice" then
                    kind = "metrocop"
                elseif cls == "npc_combinegunship" or cls == "npc_helicopter" then
                    kind = "gunship"
                elseif cls == "npc_manhack" then
                    kind = "manhack"
                elseif cls == "npc_barnacle" then
                    kind = "barnacle"
                    isHostile = true
                elseif cls == "npc_citizen" then
                    kind = "civilian"
                elseif string.find(cls, "headcrab", 1, true) then
                    kind = "headcrab"
                    isHostile = true
                elseif string.find(cls, "zombie", 1, true) or string.find(cls, "zombine", 1, true) then
                    kind = "zombie"
                    isHostile = true
                elseif isHostile then
                    kind = "hostile"
                end

                local existing = state.memory[idx]
                local isNewSighting = (existing == nil)

                state.memory[idx] = {
                    class     = cls,
                    kind      = kind,
                    isHostile = isHostile,
                    firstSeen = existing and existing.firstSeen or now,
                    lastSeen  = now,
                    alive     = true,
                }

                if isNewSighting then
                    if kind == "monk_brother" then
                        NPC_GRIGORI_BROTHER.Speak(npc, "react_monk", PRIORITY_NORMAL, "react_monk", 35.0)
                    elseif kind == "metrocop" and not state.isHostile then
                        NPC_GRIGORI_BROTHER.Speak(npc, "react_metrocop", PRIORITY_HIGH, "react_metrocop", 22.0)
                    elseif kind == "gunship" and not state.isHostile then
                        NPC_GRIGORI_BROTHER.Speak(npc, "react_gunship", PRIORITY_HIGH, "react_gunship", 22.0)
                    elseif kind == "manhack" and isHostile then
                        NPC_GRIGORI_BROTHER.Speak(npc, "react_manhacks", PRIORITY_NORMAL, "react_manhacks", 22.0)
                    elseif kind == "headcrab" then
                        NPC_GRIGORI_BROTHER.Speak(npc, "react_headcrab", PRIORITY_NORMAL, "react_headcrab", 22.0)
                    elseif kind == "barnacle" then
                        NPC_GRIGORI_BROTHER.Speak(npc, "react_barnacle", PRIORITY_NORMAL, "react_barnacle", 45.0)
                    elseif kind == "civilian" and not state.isHostile then
                        NPC_GRIGORI_BROTHER.Speak(npc, "react_civilian", PRIORITY_LOW, "react_civilian", 35.0)
                    elseif kind == "zombie" then
                        NPC_GRIGORI_BROTHER.Speak(npc, "joke_zombies", PRIORITY_NORMAL, "joke_zombies", 35.0)
                    end
                end
            end
        end
    end
end

local function RunMemoryAndMonologueBanter(npc, state, now)
    state.nextBanter = now + math.Rand(CONFIG.BanterMinInterval, CONFIG.BanterMaxInterval)

    local enemy = npc:GetEnemy()
    if IsValid(enemy) and enemy:Health() > 0 then
        if math.random() < 0.55 then
            NPC_GRIGORI_BROTHER.Speak(npc, "combat_taunt", PRIORITY_NORMAL, "combat_taunt", CONFIG.CombatTauntCooldown)
        else
            NPC_GRIGORI_BROTHER.Speak(npc, "hostile_jokes", PRIORITY_NORMAL, "hostile_jokes", CONFIG.CombatTauntCooldown)
        end
        return
    end

    -- Quiet / nothing happening around: Monologuing V1-V10 is his primary random idle behavior!
    local wallPos, wallNorm = FindNearbyWall(npc)
    local nearWall = (wallPos ~= nil)

    -- Higher chance of picking wall-licking monologue (monologue_5.wav, index 5) when next to a wall!
    if nearWall and now >= (state.clipCooldowns["monologue_5.wav"] or 0) and math.random() < 0.40 then
        local spoke = NPC_GRIGORI_BROTHER.Speak(npc, "monologue", PRIORITY_LOW, "monologue", 14.0, 5)
        if spoke then
            StartWallLickRoutine(npc, state, wallPos, wallNorm, state.speechID)
            return
        end
    end

    if math.random() < 0.65 then
        local spoke, _, pickedIdx = NPC_GRIGORI_BROTHER.Speak(npc, "monologue", PRIORITY_LOW, "monologue", 14.0)
        if spoke then
            if pickedIdx == 5 and nearWall then
                StartWallLickRoutine(npc, state, wallPos, wallNorm, state.speechID)
            end
            return
        end
    end

    local sawMonk, sawMetrocop, sawGunship, sawManhack, sawHeadcrab, sawBarnacle, sawCivilian, sawZombie, sawHostile = false, false, false, false, false, false, false, false, false

    for _, mem in pairs(state.memory) do
        if (now - mem.lastSeen) <= CONFIG.MemoryDuration then
            if mem.kind == "monk_brother" then sawMonk = true
            elseif mem.kind == "metrocop" then sawMetrocop = true
            elseif mem.kind == "gunship" then sawGunship = true
            elseif mem.kind == "manhack" then sawManhack = true
            elseif mem.kind == "headcrab" then sawHeadcrab = true
            elseif mem.kind == "barnacle" then sawBarnacle = true
            elseif mem.kind == "civilian" then sawCivilian = true
            elseif mem.kind == "zombie" then sawZombie = true
            elseif mem.isHostile then sawHostile = true
            end
        end
    end

    local pool = {}
    if sawMonk then pool[#pool + 1] = "react_monk" end
    if sawMetrocop and not state.isHostile then pool[#pool + 1] = "react_metrocop" end
    if sawGunship and not state.isHostile then pool[#pool + 1] = "react_gunship" end
    if sawManhack and not state.isHostile then pool[#pool + 1] = "react_manhacks" end
    if sawHeadcrab then pool[#pool + 1] = "react_headcrab" end
    if sawBarnacle then pool[#pool + 1] = "react_barnacle" end
    if sawCivilian and not state.isHostile then pool[#pool + 1] = "react_civilian" end
    if sawZombie then
        pool[#pool + 1] = "joke_zombies"
        pool[#pool + 1] = "hostile_jokes"
    end
    if sawHostile then
        pool[#pool + 1] = "hostile_jokes"
        if not state.isHostile then
            pool[#pool + 1] = "ask_hostiles"
        end
    end

    pool[#pool + 1] = "monologue"
    if not state.isHostile then
        pool[#pool + 1] = "ask_hostiles"
    end

    local chosen = pool[math.random(1, #pool)]
    local spoke, _, pickedIdx = NPC_GRIGORI_BROTHER.Speak(npc, chosen, PRIORITY_LOW, chosen, 22.0)
    if spoke and chosen == "monologue" and pickedIdx == 5 and nearWall then
        StartWallLickRoutine(npc, state, wallPos, wallNorm, state.speechID)
    end
end

local function RunFollowerTick(npc, state, now)
    if (now - state.lastRelRefresh) >= 4.0 then
        state.lastRelRefresh = now
        ApplyFactionRelationships(npc, state.isHostile)
    end

    if state.isHostile or state.dancing or state.playingActionAnim then return end

    -- If NOT following yet: 1 minute (60s) of standing closely next to him triggers the ask popup!
    if not state.following then
        local inCombat = IsValid(npc:GetEnemy()) and npc:GetEnemy():Health() > 0
        if inCombat then return end

        local npcPos = npc:GetPos()
        local noticeR2 = CONFIG.NoticePlayerDist * CONFIG.NoticePlayerDist
        local decayR2 = (CONFIG.NoticePlayerDist + 95) * (CONFIG.NoticePlayerDist + 95)

        for _, ply in ipairs(player.GetAll()) do
            if IsValid(ply) and ply:Alive() and not state.noticePrompted[ply] and not IsBetrayedPlayer(state, ply) then
                local d2 = npcPos:DistToSqr(ply:GetPos())
                if d2 <= noticeR2 then
                    state.closeFollowTime[ply] = (state.closeFollowTime[ply] or 0) + CONFIG.FollowTickInterval
                    if state.closeFollowTime[ply] >= CONFIG.NoticePlayerTime then
                        state.noticePrompted[ply] = true
                        state.wallLicking = false
                        npc:ClearSchedule()
                        local lookAng = (ply:GetPos() - npcPos):Angle()
                        lookAng.p = 0
                        lookAng.r = 0
                        npc:SetAngles(lookAng)

                        SendSpawnPrompt(npc, ply)
                        NPC_GRIGORI_BROTHER.Speak(npc, "spawn_prompt", PRIORITY_NORMAL, "spawn_prompt", 5.0)
                        break
                    end
                elseif d2 > decayR2 and (state.closeFollowTime[ply] or 0) > 0 then
                    state.closeFollowTime[ply] = math.max(0, state.closeFollowTime[ply] - CONFIG.FollowTickInterval * 0.5)
                end
            end
        end
        return
    end

    local ply = state.followTarget
    if not IsValid(ply) or not ply:Alive() then return end

    local npcPos = npc:GetPos()
    local plyPos = ply:GetPos()
    local dist = npcPos:Distance(plyPos)
    local canSeePly = (dist <= 1200) and npc:Visible(ply)

    if canSeePly then
        local absentTime = now - (state.lastSawPlayer or now)
        if absentTime >= CONFIG.PlayerLongAbsenceDelay then
            NPC_GRIGORI_BROTHER.Speak(npc, "player_long_absence", PRIORITY_NORMAL, "player_reunion", 45.0)
        elseif absentTime >= CONFIG.PlayerMissingDelay then
            NPC_GRIGORI_BROTHER.Speak(npc, "player_found", PRIORITY_NORMAL, "player_reunion", 45.0)
        end
        state.lastSawPlayer = now
        state.missedPlayerSpoken = false
    elseif not state.missedPlayerSpoken and (now - (state.lastSawPlayer or now)) >= CONFIG.PlayerMissingDelay then
        if NPC_GRIGORI_BROTHER.Speak(npc, "player_missing", PRIORITY_LOW, "player_missing", 45.0) then
            state.missedPlayerSpoken = true
        end
    end

    if canSeePly and dist <= 520 then
        local wep = ply:GetActiveWeapon()
        if IsValid(wep) and wep:GetMaxClip1() > 0 and wep:Clip1() == 0 then
            NPC_GRIGORI_BROTHER.Speak(npc, "reload_reminder", PRIORITY_LOW, "reload_reminder", CONFIG.ReloadReminderCooldown)
        end
    end

    local inCombat = (IsValid(npc:GetEnemy()) and npc:GetEnemy():Health() > 0) or state.pursuingAroundWall

    if state.lastPlayerPos and plyPos:DistToSqr(state.lastPlayerPos) > 75 * 75 then
        state.lastPlayerPos = plyPos
        state.playerIdleSince = now
    elseif not inCombat and canSeePly and dist <= 450 then
        if (now - (state.playerIdleSince or now)) >= CONFIG.ImpatientMinIdleTime then
            if NPC_GRIGORI_BROTHER.Speak(npc, "idle_impatient", PRIORITY_LOW, "idle_impatient", CONFIG.ImpatientCooldown) then
                state.playerIdleSince = now
            end
        end
    end

    if inCombat and dist < CONFIG.FollowCombatPullDist then
        state.stuckSince = nil
        state.lastKnownPos = npcPos
        return
    end

    if dist >= CONFIG.FollowCatchupDist then
        state.wallLicking = false
        if TryRelocateNearPlayer(npc, ply) then
            state.stuckSince = nil
            state.lastKnownPos = npc:GetPos()
        end
        return
    end

    if dist > CONFIG.FollowWalkDist then
        state.wallLicking = false
        local dirFromPly = npcPos - plyPos
        dirFromPly.z = 0
        if dirFromPly:LengthSqr() < 1 then
            dirFromPly = -ply:GetForward()
            dirFromPly.z = 0
        end
        dirFromPly:Normalize()

        local targetPos = plyPos + dirFromPly * 115
        npc:SetLastPosition(targetPos)
        if dist > CONFIG.FollowRunDist then
            npc:SetSchedule(SCHED_FORCED_GO_RUN)
            if dist > 480 and canSeePly then
                NPC_GRIGORI_BROTHER.Speak(npc, "catching_up", PRIORITY_LOW, "catching_up", CONFIG.CatchingUpCooldown)
            end
        else
            npc:SetSchedule(SCHED_FORCED_GO)
        end

        if state.lastKnownPos and npcPos:DistToSqr(state.lastKnownPos) < 22 * 22 then
            state.stuckSince = state.stuckSince or now
            local stuckDur = now - state.stuckSince
            if stuckDur >= CONFIG.StuckSpeakSeconds then
                NPC_GRIGORI_BROTHER.Speak(npc, "npc_stuck", PRIORITY_NORMAL, "npc_stuck", CONFIG.StuckSpeakCooldown)
            end
            if stuckDur >= CONFIG.StuckRelocateSeconds then
                if TryRelocateNearPlayer(npc, ply) then
                    state.stuckSince = nil
                end
            end
        else
            state.stuckSince = nil
        end
    else
        state.stuckSince = nil
    end

    state.lastKnownPos = npc:GetPos()
end

--- Detects a friendly player continuously aiming a firearm directly at Father Brother!
local function CheckPlayerPointingGun(npc, state, now)
    if state.isHostile or state.dancing or state.playingActionAnim then return end
    if IsValid(npc:GetEnemy()) and npc:GetEnemy():Health() > 0 then return end

    local npcCenter = npc:WorldSpaceCenter()
    local maxDist2 = 460 * 460
    state.gunAimTime = state.gunAimTime or {}

    for _, ply in ipairs(player.GetAll()) do
        if IsValid(ply) and ply:Alive() and not IsBetrayedPlayer(state, ply) then
            local d2 = npcCenter:DistToSqr(ply:EyePos())
            local aimingAtMe = false
            if d2 <= maxDist2 and IsPlayerHoldingFirearm(ply) then
                local tr = ply:GetEyeTrace()
                if tr and tr.Entity == npc then
                    aimingAtMe = true
                else
                    local toNpc = (npcCenter - ply:EyePos()):GetNormalized()
                    if ply:GetAimVector():Dot(toNpc) >= 0.975 and npc:Visible(ply) then
                        aimingAtMe = true
                    end
                end
                if aimingAtMe and d2 > (180 * 180) and not CanSeeShooter(npc, ply) then
                    aimingAtMe = false
                end
            end

            if aimingAtMe then
                state.gunAimTime[ply] = (state.gunAimTime[ply] or 0) + 0.35
                if state.gunAimTime[ply] >= 1.4 then
                    state.gunAimTime[ply] = 0
                    local spoke = NPC_GRIGORI_BROTHER.Speak(npc, "player_aiming_at_me", PRIORITY_HIGH, "player_aiming_at_me", CONFIG.PointingGunCooldown)
                    if spoke then
                        local lookAng = (ply:GetPos() - npc:GetPos()):Angle()
                        lookAng.p = 0
                        lookAng.r = 0
                        npc:SetAngles(lookAng)
                    end
                end
            elseif (state.gunAimTime[ply] or 0) > 0 then
                state.gunAimTime[ply] = math.max(0, state.gunAimTime[ply] - 0.5)
            end
        end
    end
end

hook.Add("PlayerDisconnected", "GrigoriBrother_CleanAimStats", function(ply)
    PlayerAimStats[ply] = nil
end)

-- ============================================================================
-- ICONIC FATHER GRIGORI COMBAT & ALLY SUPPORT (FRIENDLY BROTHER ONLY!)
--   1. Ravenholm Explosive Barrel Sniping (detonates red barrels beside enemies!)
--   2. Ally Medkit Toss (tosses an HL2 health vial to hurt friendly players!)
--   3. Out-of-Combat Grigori Health Regeneration (+4 HP/s after 7s out of combat)
-- ============================================================================

local function RunFriendlyGrigoriCombatPerks(npc, state, now)
    if state.isHostile or state.dancing or state.playingActionAnim then return end

    local npcPos = npc:GetPos()
    local enemy  = npc:GetEnemy()
    local inCombat = IsValid(enemy) and ((enemy:IsPlayer() and enemy:Alive()) or (enemy:IsNPC() and enemy:Health() > 0))

    -- 1. Out-of-combat health recovery (matches Grigori's legendary Ravenholm durability)
    if now >= (state.nextRegenTick or 0) then
        state.nextRegenTick = now + 1.0
        if (not inCombat) and (now - (state.lastCombatTime or 0)) >= 7.0 then
            local maxHP = npc:GetMaxHealth()
            if maxHP > 0 and npc:Health() < maxHP then
                npc:SetHealth(math.min(maxHP, npc:Health() + 4))
            end
        end
    end

    -- 2. Ravenholm Trap Master: Snipe explosive barrels/gas cans right beside an enemy!
    if inCombat and now >= (state.nextBarrelSnipe or 0) and not state.swappingWeapon then
        state.nextBarrelSnipe = now + 1.8
        local enemyPos = enemy:GetPos()
        if npcPos:DistToSqr(enemyPos) <= (1250 * 1250) then
            for _, prop in ipairs(ents.FindInSphere(enemyPos, 175)) do
                if IsValid(prop) and (prop:GetClass() == "prop_physics" or prop:GetClass() == "prop_physics_multiplayer") then
                    local mdl = string.lower(prop:GetModel() or "")
                    if string.find(mdl, "explosive", 1, true) or string.find(mdl, "gascan", 1, true) or string.find(mdl, "propane", 1, true) then
                        local bPos = prop:WorldSpaceCenter()
                        -- Safety check: don't blow up Friendly Brother or friendly players!
                        local safe = (bPos:DistToSqr(npcPos) >= (220 * 220))
                        if safe then
                            for _, ply in ipairs(player.GetAll()) do
                                if IsValid(ply) and ply:Alive() and not IsBetrayedPlayer(state, ply) then
                                    if bPos:DistToSqr(ply:GetPos()) < (220 * 220) then
                                        safe = false
                                        break
                                    end
                                end
                            end
                        end
                        if safe and npc:Visible(prop) then
                            local shootPos = npc:GetShootPos()
                            local aimDir = (bPos - shootPos):GetNormalized()
                            local faceAng = aimDir:Angle()
                            npc:SetAngles(Angle(0, faceAng.y, 0))
                            local curWep = npc:GetActiveWeapon()
                            state.firingCustomWeapon = true
                            npc:FireBullets({
                                Attacker  = npc,
                                Inflictor = IsValid(curWep) and curWep or npc,
                                Num       = 1,
                                Src       = shootPos,
                                Dir       = aimDir,
                                Spread    = Vector(0.002, 0.002, 0),
                                Tracer    = 1,
                                Force     = 5,
                                Damage    = 65,
                            })
                            state.firingCustomWeapon = false
                            npc:EmitSound("weapons/357/357_fire2.wav", 86, math.random(96, 104), 0.9, CHAN_WEAPON)
                            state.nextBarrelSnipe = now + 5.5
                            break
                        end
                    end
                end
            end
        end
    end

    -- 3. Ally Supply Toss: Toss an HL2 health vial to a hurt friendly player nearby!
    if now >= (state.nextMedkitToss or 0) then
        state.nextMedkitToss = now + 2.5
        for _, ply in ipairs(player.GetAll()) do
            if IsValid(ply) and ply:Alive() and not IsBetrayedPlayer(state, ply) and ply:Health() <= 55 then
                local d2 = npcPos:DistToSqr(ply:GetPos())
                if d2 <= (480 * 480) and d2 >= (65 * 65) and npc:Visible(ply) then
                    local vial = ents.Create("item_healthvial")
                    if IsValid(vial) then
                        local startPos = npc:GetShootPos() + npc:GetForward() * 18
                        local toPly = (ply:WorldSpaceCenter() - startPos)
                        local dist = math.max(1, toPly:Length())
                        vial:SetPos(startPos)
                        vial:Spawn()
                        vial:Activate()
                        local phys = vial:GetPhysicsObject()
                        local throwVel = (toPly / dist) * math.Clamp(dist * 1.15, 180, 420) + Vector(0, 0, 145)
                        if IsValid(phys) then phys:SetVelocity(throwVel) else vial:SetVelocity(throwVel) end
                        npc:EmitSound("items/medshot4.wav", 78, 105, 0.85, CHAN_ITEM)
                        if TBMG_NotifyEvent then TBMG_NotifyEvent(ply, "[Father Brother] Tossed you a health vial!") end
                        state.nextMedkitToss = now + 22.0
                        break
                    end
                end
            end
        end
    end
end

-- ============================================================================
-- MASTER SERVER THINK LOOP
-- ============================================================================

hook.Add("Think", "GrigoriBrother_MainThink", function()
    if not next(ActiveBrothers) then return end

    local now = CurTime()
    for npc, state in pairs(ActiveBrothers) do
        if not IsValid(npc) or npc:Health() <= 0 then
            RemoveAvatarProps(state)
            ActiveBrothers[npc] = nil
        else
            -- Smooth full-rate firing for player-only / NPC-incompatible custom SWEPs
            if state.activeCustomWeapon and now >= (state.nextCustomFire or 0) then
                local enemy = npc:GetEnemy()
                if IsValid(enemy) then
                    FireCustomPlayerWeapon(npc, state, enemy, now)
                end
            end

            -- Friendly Father Brother ONLY: iconic Ravenholm barrel sniping, ally medkit toss & regen!
            if not state.isHostile then
                RunFriendlyGrigoriCombatPerks(npc, state, now)
            end

            if now >= state.nextThreatScan then
                state.nextThreatScan = now + CONFIG.ThreatScanInterval
                ScanThreatsAndAwareness(npc, state, now)
            end

            if now >= state.nextPickupScan then
                state.nextPickupScan = now + 1.5
                ScanGroundWeapons(npc, state, now)
            end

            if now >= state.nextHazardScan then
                state.nextHazardScan = now + 0.35
                ScanHazards(npc, state, now)
            end

            if now >= (state.nextGunAimScan or 0) then
                state.nextGunAimScan = now + 0.35
                CheckPlayerPointingGun(npc, state, now)
            end

            if now >= state.nextMemoryScan then
                state.nextMemoryScan = now + CONFIG.MemoryScanInterval
                ScanNPCMemory(npc, state, now)
            end

            if now >= state.nextFollowTick then
                state.nextFollowTick = now + CONFIG.FollowTickInterval
                RunFollowerTick(npc, state, now)
            end

            if now >= state.nextBanter then
                RunMemoryAndMonologueBanter(npc, state, now)
            end
        end
    end
end)
