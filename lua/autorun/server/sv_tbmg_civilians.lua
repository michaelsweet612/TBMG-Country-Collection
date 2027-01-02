--[[===========================================================================
    TBMG Civilians — Server Logic (Male/Female Voices, Personalities, & 5% Cop Call)
    ---------------------------------------------------------------------------
    1. Sketchy Civilian (Male / Female):
         - Press E -> super-difficult ridiculous "Good Boy" mini-game for +$5!
    2. Sketchy Snitch (Male / Female):
         - Works for MCPD! Instant snitch on E -> runs to nearby cop OR brick phone!
    3. Regular Civilian (Male / Female):
         - Self-defense pistol when attacked; stops hunting if you escape (~14s)
           while keeping a personal grudge until you die!
    4. Unique Per-Spawn Personalities:
         - Friendly greeters randomly say "Hi!" when you walk near them.
         - Rare 5% chance a civilian randomly calls MCPD on you for no reason
           (ONLY if `tbmg_civ_random_call_cops` is turned ON in Hold-C TBMG Settings;
           OFF by default!).
===========================================================================--]]

if not SERVER then return end

TBMG_CIVILIANS = TBMG_CIVILIANS or {}
TBMG_CIVS = TBMG_CIVILIANS
local CONFIG = TBMG_CIVILIANS.Config

util.AddNetworkString("TBMG_OpenGoodBoyGame")
util.AddNetworkString("TBMG_GoodBoyResult")
util.AddNetworkString("TBMG_OpenGunShop")
util.AddNetworkString("TBMG_BuyGunShopItem")
util.AddNetworkString("TBMG_OpenPropShop")
util.AddNetworkString("TBMG_BuyPropShopItem")
util.AddNetworkString("TBMG_OpenHotdogMenu")
util.AddNetworkString("TBMG_BuyHotdogs")

local ActiveCivilians = {} -- [npc] = state
local ActiveCriminals = {} -- [npc] = state (fast crouch-sneak + pickpocket + random crime AI)

local function PickRandom(tbl)
    if not tbl or #tbl == 0 then return nil end
    return tbl[math.random(1, #tbl)]
end

local function PlayCivVoice(npc, state, category)
    if not IsValid(npc) or npc:Health() <= 0 or not state then return end
    local prefix = (CONFIG.VoicePrefix and CONFIG.VoicePrefix[state.gender or "male"]) or "vo/npc/male01/"
    local clip = PickRandom(CONFIG.VoiceClips and CONFIG.VoiceClips[category])
    if not clip then return end
    npc:EmitSound(prefix .. clip, 88, math.random(97, 103), 1.0, CHAN_VOICE)
end

local function InitTBMGCivilian(npc, typeId, gender, cleanName, npcKey)
    if not IsValid(npc) or ActiveCivilians[npc] then return end

    -- Ensure randomized diverse Male/Female model (never stuck on one clone!)
    local mdl = string.lower(npc:GetModel() or "")
    local isGang         = (typeId == "rpg_gang")
    local isGunDealer    = (typeId == "gun_dealer")
    local isSketchyGun   = (typeId == "sketchy_gun_dealer")
    local isShopNormal   = (typeId == "shop_normal")
    local isShopComputer = (typeId == "shop_computer")
    local isShopDetonate = (typeId == "shop_detonate")
    local isShopSketchy  = (typeId == "shop_sketchy")
    local isPropShop     = (isShopNormal or isShopComputer or isShopDetonate or isShopSketchy)
    local isSketchyDeal  = (isSketchyGun or isShopSketchy)
    local isBuilder      = (typeId == "construction_worker")
    local isRich         = (typeId == "rich_civilian")
    local isCriminal     = (typeId == "criminal")
    local pool = (isGang or isSketchyDeal or isCriminal) and CONFIG.AllRebelModels or CONFIG.AllCitizenModels
    if pool and #pool > 0 and (mdl == "" or not string.find(mdl, "group0", 1, true)) then
        npc:SetModel(PickRandom(pool))
        mdl = string.lower(npc:GetModel() or "")
    end

    -- Auto-detect Male vs Female voice from the randomized model!
    gender = string.find(mdl, "female", 1, true) and "female" or "male"

    npc.IsTBMGCivilian        = (not isGang) and (not isSketchyDeal) and (not isCriminal)
    npc.IsTBMGRPGGang         = isGang
    npc.IsTBMGCriminal        = isCriminal
    npc.IsGunDealer           = isGunDealer or isSketchyGun
    npc.IsPropShopDealer      = isPropShop
    npc.IsSketchyGunDealer    = isSketchyDeal
    npc.IsConstructionWorker  = isBuilder
    npc.IsRichCivilian        = isRich
    npc.TBMGCivType           = typeId
    npc.TBMGCivGender         = gender
    local fallbackName = isShopSketchy and "Sketchy Shop Dealer"
        or (isShopDetonate and "Detonate Shop Dealer"
        or (isShopComputer and "Computer Shop Dealer"
        or (isShopNormal and "Normal Shop Dealer"
        or (isCriminal and "Criminal"
        or (isRich and "Rich Civilian"
        or (isBuilder and "Construction Worker"
        or (isGang and "RPG Gang Member"
        or (isSketchyGun and "Sketchy Gun Dealer"
        or (isGunDealer and "Normal Gun Dealer" or "Civilian")))))))))
    npc.PrintName             = cleanName or fallbackName
    npc.NPCName               = npcKey or "tbmg_regular_civilian"

    npc:SetName(npc.PrintName)
    if TBMG_SYNC then
        local S = TBMG_SYNC
        local flags = 0
        if npc.IsTBMGCivilian then flags = bit.bor(flags, S.F_CIVILIAN) end
        if isGang             then flags = bit.bor(flags, S.F_RPG_GANG) end
        if isCriminal         then flags = bit.bor(flags, S.F_CRIMINAL, S.F_CROWBAR) end
        if npc.IsGunDealer    then flags = bit.bor(flags, S.F_GUN_DEALER) end
        if isPropShop         then flags = bit.bor(flags, S.F_PROP_SHOP) end
        if isSketchyDeal      then flags = bit.bor(flags, S.F_SKETCHY_DEALER) end
        if isBuilder          then flags = bit.bor(flags, S.F_BUILDER) end
        if isRich             then flags = bit.bor(flags, S.F_RICH_CIV) end
        local customName = (cleanName and cleanName ~= "" and cleanName ~= fallbackName) and cleanName or nil
        S.SetEntity(npc, { flags = flags, civType = typeId, name = customName })
    end

    local maxHP = isGang and 150 or (isSketchyDeal and 140 or (isShopDetonate and 130 or (isCriminal and 125 or ((isGunDealer or isPropShop) and 120 or (isBuilder and 115 or 50)))))
    npc:SetMaxHealth(maxHP)
    npc:SetHealth(maxHP)

    if isGang then
        npc:CapabilitiesAdd(CAP_WEAPON_RANGE_ATTACK1)
        npc:CapabilitiesAdd(CAP_MOVE_SHOOT)
        npc:Give("weapon_rpg")
        npc:SelectWeapon("weapon_rpg")
        npc:SetCurrentWeaponProficiency(WEAPON_PROFICIENCY_VERY_GOOD)
    elseif isCriminal then
        -- Resistance-outfit Criminal: visibly holds a crowbar while crouch-sneaking behind players to steal $15,
        -- and pulls a concealed firearm when committing random crimes against police or fighting back!
        npc:CapabilitiesAdd(CAP_WEAPON_RANGE_ATTACK1)
        npc:CapabilitiesAdd(CAP_MOVE_SHOOT)
        local wep = npc:GetActiveWeapon()
        if IsValid(wep) then wep:Remove() end
        npc:SetCurrentWeaponProficiency(WEAPON_PROFICIENCY_GOOD)
    elseif isSketchyDeal then
        -- Sketchy Gun / Shop Dealer: stays calm/unarmed until actually wanted/confronted by MCPD, then immediately pulls an SMG & shoots back!
        npc:SetColor(isShopSketchy and Color(156, 146, 152) or Color(168, 158, 166))
        npc:CapabilitiesAdd(CAP_WEAPON_RANGE_ATTACK1)
        npc:CapabilitiesAdd(CAP_MOVE_SHOOT)
        local wep = npc:GetActiveWeapon()
        if IsValid(wep) then wep:Remove() end
        npc:SetCurrentWeaponProficiency(WEAPON_PROFICIENCY_GOOD)
    elseif isShopDetonate then
        npc:SetColor(Color(255, 228, 200))
        local wep = npc:GetActiveWeapon()
        if IsValid(wep) then wep:Remove() end
    elseif isShopComputer then
        npc:SetColor(Color(218, 240, 255))
        local wep = npc:GetActiveWeapon()
        if IsValid(wep) then wep:Remove() end
    elseif isGunDealer or isShopNormal then
        npc:SetColor(Color(232, 244, 255))
        local wep = npc:GetActiveWeapon()
        if IsValid(wep) then wep:Remove() end
    else
        local wep = npc:GetActiveWeapon()
        if IsValid(wep) then wep:Remove() end
    end

    for _, ply in ipairs(player.GetAll()) do
        if IsValid(ply) then npc:AddEntityRelationship(ply, D_LI, 99) end
    end

    -- Immediately neutralize stock HL2 citizen-vs-metrocop hostility on frame 0 (ZERO brief fight glitch on spawn!)
    if not isGang then
        for _, cop in ipairs(ents.FindByClass("npc_metropolice")) do
            if IsValid(cop) and cop.IsMCPDUnit then
                npc:AddEntityRelationship(cop, D_LI, 99)
                cop:AddEntityRelationship(npc, D_LI, 99)
            end
        end
    end

    -- Roll individual personality traits (civilians mostly mind their own business and let MCPD deal with players!)
    local isGreeter = (not isGang and not isSketchyDeal and not isCriminal and not isBuilder and typeId ~= "sketchy_snitch") and (math.random() < 0.25)

    local state = {
        typeId             = typeId,
        gender             = gender,
        isGreeter          = isGreeter,
        nextGreetTime      = CurTime() + math.Rand(6.0, 14.0),
        nextRandomCall     = CurTime() + math.Rand(12.0, 24.0),
        nextCreatureReport = CurTime() + math.Rand(2.0, 4.0),
        nextRPGShot        = CurTime() + 0.6,
        snitching          = false,
        reportingCreature  = false,
        snitchTargetPly    = NULL,
        snitchCop          = NULL,
        lastInteract       = 0,
        grudges            = {},
        homePos            = npc:GetPos(),
        nextPatrol         = CurTime() + math.Rand(4, 9),
        -- Construction Worker project state
        buildProject       = nil,
        nextBuildAction    = CurTime() + math.Rand(2.5, 4.5),
        builtProps         = {},
        -- Hot Dog Stand & Bitcoin ATM errand state
        hotdogTargetStand  = NULL,
        eatingHotdog       = false,
        activeHotdog       = NULL,
        nextHotdogCraving  = CurTime() + math.Rand(25.0, 65.0),
        atmTarget          = NULL,
        usingATM           = false,
        nextBitcoinDeposit = CurTime() + (isRich and math.Rand(30.0, 60.0) or math.Rand(45.0, 95.0)),
        -- Criminal crouch-sneak pickpocket & random-crime state
        sneaking            = isCriminal,
        sneakFast           = false,
        nextBrainTick       = CurTime() + 0.2,
        nextSneakPath       = 0,
        lastSneakGoal       = nil,
        nextStealTime       = CurTime() + 1.5,
        fleeAfterStealUntil = 0,
        fleeFromPos         = nil,
        nextRandomCrime     = CurTime() + math.Rand(14.0, 26.0),
        flankSide           = (math.random() < 0.5) and 1 or -1,
        stolenByPly         = {},
    }
    ActiveCivilians[npc] = state
    if isCriminal then
        ActiveCriminals[npc] = state
    end

    -- Sketchy Gun Dealer stays calm until an MCPD officer actually spots him (then gets 3* and pulls his SMG to shoot back!)

    -- RPG Gang Members IMMEDIATELY open fire on MCPD and are INSTANTLY 5 stars on spawn!
    if isGang then
        local function EngageMCPDNow()
            if not IsValid(npc) or npc:Health() <= 0 then return end
            local nearestCop, bestD2 = nil, math.huge
            for _, cop in ipairs(ents.FindByClass("npc_metropolice")) do
                if IsValid(cop) and cop:Health() > 0 and cop.IsMCPDUnit then
                    npc:AddEntityRelationship(cop, D_HT, 99)
                    cop:AddEntityRelationship(npc, D_HT, 99)
                    npc:UpdateEnemyMemory(cop, cop:GetPos())
                    cop:UpdateEnemyMemory(npc, npc:GetPos())
                    local d2 = cop:GetPos():DistToSqr(npc:GetPos())
                    if d2 < bestD2 then
                        bestD2 = d2
                        nearestCop = cop
                    end
                end
            end
            if IsValid(nearestCop) then
                npc:SetEnemy(nearestCop)
                npc:SetSchedule(SCHED_RANGE_ATTACK1)
                if MCPD_POLICE and MCPD_POLICE.ForceNPCFiveStars then
                    MCPD_POLICE.ForceNPCFiveStars(npc)
                end
            end
        end
        EngageMCPDNow()
        timer.Simple(0.12, EngageMCPDNow)
    end
end

hook.Add("EntityKeyValue", "TBMGCiv_TagKeyValue", function(ent, key, value)
    if key == "tbmg_civ_type" then
        ent.TBMGCivType = value
        if value == "rpg_gang" then
            ent.IsTBMGRPGGang = true
        elseif value == "criminal" then
            ent.IsTBMGCriminal = true
        elseif value == "sketchy_gun_dealer" then
            ent.IsGunDealer = true
            ent.IsSketchyGunDealer = true
        elseif value == "shop_sketchy" then
            ent.IsPropShopDealer = true
            ent.IsSketchyGunDealer = true
        elseif value == "shop_normal" or value == "shop_computer" or value == "shop_detonate" then
            ent.IsPropShopDealer = true
            ent.IsTBMGCivilian = true
        elseif string.sub(value, 1, 5) == "gang_" then
            ent.TBMG_Gang = string.sub(value, 6)        -- sv_tbmg_gangs.lua looks after them
        elseif value == "gun_dealer" then
            ent.IsGunDealer = true
            ent.IsTBMGCivilian = true
        else
            ent.IsTBMGCivilian = true
        end
    elseif key == "tbmg_fleeing_chase" and value == "1" then
        ent.TBMG_IsFleeingChaseSpawner = true
    elseif key == "tbmg_patrol_cruise" and value == "1" then
        ent.TBMG_IsPatrolCruiserSpawner = true
    elseif key == "tbmg_spawn_apc" and value == "1" then
        ent.TBMG_IsAPCSpawner = true
    elseif key == "tbmg_spawn_chopper" and value == "1" then
        ent.TBMG_IsChopperSpawner = true
    elseif key == "tbmg_civilian_car" and value == "1" then
        ent.TBMG_IsCivilianCarSpawner = true
    elseif key == "tbmg_civilian_van" and value == "1" then
        ent.TBMG_IsCivilianVanSpawner = true
    elseif key == "tbmg_hotdog_stand" and value == "1" then
        ent.TBMG_IsHotdogStandSpawner = true
    elseif key == "tbmg_swat_van" and value == "1" then
        ent.TBMG_IsSwatVanSpawner = true
    elseif key == "tbmg_truck_driver" and value == "1" then
        ent.TBMG_IsTruckDriverSpawner = true
    elseif key == "tbmg_truck_driver_peaceful" and value == "1" then
        ent.TBMG_IsPeacefulTruckSpawner = true
    end
end)

local SHOPKEEPER_BUILDING_TYPES = {
    shop_normal        = true,
    shop_computer      = true,
    shop_detonate      = true,
    shop_sketchy       = true,
    gun_dealer         = true,
    sketchy_gun_dealer = true,
}

local function SpawnShopkeeperBuildingFor(npc, typeId, ply)
    if not IsValid(npc) or not SHOPKEEPER_BUILDING_TYPES[typeId] then return end
    if IsValid(npc.TBMG_ShopBuilding) then return end

    local bldg = ents.Create("ent_tbmg_shop_building")
    if not IsValid(bldg) then return end

    local yaw = IsValid(ply) and (ply:EyeAngles().y + 180) or npc:GetAngles().y
    local bAng = Angle(0, yaw, 0)
    -- Center the building neatly around the shopkeeper so the shopkeeper stands right behind the front counter!
    local basePos = npc:GetPos()
    local fwd = bAng:Forward()
    local bPos = basePos + fwd * 12

    bldg:SetPos(bPos)
    bldg:SetAngles(bAng)
    bldg:SetShopType(typeId)
    bldg:SetShopkeeper(npc)
    bldg:Spawn()
    bldg:Activate()

    -- Place shopkeeper cleanly behind the counter facing customers!
    local standPos = bldg:LocalToWorld(Vector(-10, 0, 2))
    npc:SetPos(standPos)
    npc:SetAngles(bAng)
    npc.TBMG_ShopBuilding = bldg
    local st = ActiveCivilians[npc]
    if st then
        st.homePos = standPos
        st.shopStandPos = standPos
        st.shopFaceYaw = yaw
    end
end

hook.Add("PlayerSpawnedNPC", "TBMGCiv_PlayerSpawnedNPC", function(ply, ent)
    if not IsValid(ent) then return end
    local info = ent.NPCName and TBMG_CIVILIANS.EntryByKey[ent.NPCName] or nil
    if (info and info.typeId == "fleeing_chase") or ent.TBMG_IsFleeingChaseSpawner or ent.TBMGCivType == "fleeing_chase" then
        local spawnPos = ent:GetPos()
        local yaw = IsValid(ply) and ply:EyeAngles().y or ent:GetAngles().y
        ent:Remove()
        if MCPD_POLICE and MCPD_POLICE.SpawnFleeingChasePair then
            MCPD_POLICE.SpawnFleeingChasePair(spawnPos, yaw, ply)
        end
        return
    end
    local cruiserType = (info and info.typeId) or ent.TBMGCivType
    if cruiserType == "patrol_cruiser" or cruiserType == "crown_vic" or cruiserType == "foot_explorer"
        or cruiserType == "interceptor" or cruiserType == "pink_interceptor" or cruiserType == "parking_enforce"
        or ent.TBMG_IsPatrolCruiserSpawner
    then
        local spawnPos = ent:GetPos()
        local yaw = IsValid(ply) and ply:EyeAngles().y or ent:GetAngles().y
        local variant = (cruiserType == "crown_vic" or cruiserType == "foot_explorer" or cruiserType == "interceptor"
            or cruiserType == "pink_interceptor" or cruiserType == "parking_enforce") and cruiserType or "cruiser"
        ent:Remove()
        if MCPD_POLICE and MCPD_POLICE.SpawnPatrolCruiser then
            MCPD_POLICE.SpawnPatrolCruiser(spawnPos, yaw, ply, variant)
        end
        return
    end
    if cruiserType == "police_van" then
        local spawnPos = ent:GetPos()
        local yaw = IsValid(ply) and ply:EyeAngles().y or ent:GetAngles().y
        ent:Remove()
        if TBMG_TRAFFIC and TBMG_TRAFFIC.SpawnPoliceVan then
            TBMG_TRAFFIC.SpawnPoliceVan(spawnPos, yaw, ply)
        end
        return
    end
    if cruiserType == "mcpd_semi" then
        local spawnPos = ent:GetPos()
        local yaw = IsValid(ply) and ply:EyeAngles().y or ent:GetAngles().y
        ent:Remove()
        if TBMG_TRAFFIC and TBMG_TRAFFIC.SpawnPoliceSemi then
            TBMG_TRAFFIC.SpawnPoliceSemi(spawnPos, yaw, ply)
        end
        return
    end
    if (info and info.typeId == "standalone_apc") or ent.TBMG_IsAPCSpawner or ent.TBMGCivType == "standalone_apc" then
        local spawnPos = ent:GetPos()
        local yaw = IsValid(ply) and ply:EyeAngles().y or ent:GetAngles().y
        ent:Remove()
        if MCPD_POLICE and MCPD_POLICE.SpawnStandaloneAPC then
            MCPD_POLICE.SpawnStandaloneAPC(spawnPos, yaw, ply)
        end
        return
    end
    if (info and info.typeId == "standalone_chop") or ent.TBMG_IsChopperSpawner or ent.TBMGCivType == "standalone_chop" then
        local spawnPos = ent:GetPos()
        local yaw = IsValid(ply) and ply:EyeAngles().y or ent:GetAngles().y
        ent:Remove()
        if MCPD_POLICE and MCPD_POLICE.SpawnStandaloneChopper then
            MCPD_POLICE.SpawnStandaloneChopper(spawnPos, yaw, ply)
        end
        return
    end
    local opt = info and string.StartWith(info.typeId or "", "opt_") and info.typeId
    if opt then                                        -- the lighter traffic cars belong to the optimized map only
        local spawnPos = ent:GetPos()
        local yaw = IsValid(ply) and ply:EyeAngles().y or ent:GetAngles().y
        ent:Remove()
        if not (TBMG_TRAFFIC and TBMG_TRAFFIC.OnOptimizedMap()) then
            if IsValid(ply) then ply:ChatPrint("Optimized NPC vehicles only spawn on the map tbmg_main_city_optimized.") end
        elseif opt == "opt_van" then
            TBMG_TRAFFIC.SpawnCivilianVan(spawnPos, yaw, ply, false, opt)
        else
            TBMG_TRAFFIC.SpawnCivilianCar(spawnPos, yaw, ply, false, opt)
        end
        return
    end
    if (info and info.typeId == "civilian_car") or ent.TBMG_IsCivilianCarSpawner or ent.TBMGCivType == "civilian_car" then
        local spawnPos = ent:GetPos()
        local yaw = IsValid(ply) and ply:EyeAngles().y or ent:GetAngles().y
        ent:Remove()
        if TBMG_TRAFFIC and TBMG_TRAFFIC.SpawnCivilianCar then
            TBMG_TRAFFIC.SpawnCivilianCar(spawnPos, yaw, ply, false)
        end
        return
    end
    local pickup = info and (info.typeId == "pickup_f150" and "f150" or info.typeId == "pickup_rancher" and "rancher")
    if pickup or (info and info.typeId == "tanker_driver") then
        local spawnPos = ent:GetPos()
        local yaw = IsValid(ply) and ply:EyeAngles().y or ent:GetAngles().y
        ent:Remove()
        if pickup and TBMG_TRAFFIC and TBMG_TRAFFIC.SpawnCivilianCar then
            TBMG_TRAFFIC.SpawnCivilianCar(spawnPos, yaw, ply, false, pickup)
        elseif TBMG_TRAFFIC and TBMG_TRAFFIC.SpawnTruckDriver then
            TBMG_TRAFFIC.SpawnTruckDriver(spawnPos, yaw, ply, false, true, true)
        end
        return
    end
    if (info and info.typeId == "civilian_van") or ent.TBMG_IsCivilianVanSpawner or ent.TBMGCivType == "civilian_van" then
        local spawnPos = ent:GetPos()
        local yaw = IsValid(ply) and ply:EyeAngles().y or ent:GetAngles().y
        ent:Remove()
        if TBMG_TRAFFIC and TBMG_TRAFFIC.SpawnCivilianVan then
            TBMG_TRAFFIC.SpawnCivilianVan(spawnPos, yaw, ply, false)
        end
        return
    end
    if (info and info.typeId == "security_guard") or ent.TBMGCivType == "security_guard" then
        local spawnPos = ent:GetPos()
        local yaw = IsValid(ply) and ply:EyeAngles().y + 180 or ent:GetAngles().y
        ent:Remove()
        local firms = { "tbmg", "blinks", "lumis" }
        local guard = TBMG_GUARD.Spawn(spawnPos, yaw, firms[math.random(1, #firms)])
        if IsValid(ply) and IsValid(guard) then
            undo.Create("Security Guard")
                undo.AddEntity(guard)
                undo.SetPlayer(ply)
            undo.Finish()
        end
        return
    end
    local armored = info and TBMG_ARMORED[info.typeId] and info.typeId or TBMG_ARMORED[ent.TBMGCivType or ""] and ent.TBMGCivType
    if armored then
        local spawnPos = ent:GetPos()
        local yaw = IsValid(ply) and ply:EyeAngles().y or ent:GetAngles().y
        ent:Remove()
        if TBMG_TRAFFIC and TBMG_TRAFFIC.SpawnCivilianVan then
            TBMG_TRAFFIC.SpawnCivilianVan(spawnPos, yaw, ply, false, armored)
        end
        return
    end
    if (info and info.typeId == "swat_van") or ent.TBMG_IsSwatVanSpawner or ent.TBMGCivType == "swat_van" then
        local spawnPos = ent:GetPos()
        local yaw = IsValid(ply) and ply:EyeAngles().y or ent:GetAngles().y
        ent:Remove()
        if TBMG_TRAFFIC and TBMG_TRAFFIC.SpawnSwatVan then
            TBMG_TRAFFIC.SpawnSwatVan(spawnPos, yaw, ply, nil, false)
        end
        return
    end
    if (info and info.typeId == "bank_atm") or ent.TBMGCivType == "bank_atm" then
        local spawnPos = ent:GetPos()
        local yaw = IsValid(ply) and (ply:EyeAngles().y + 180) or ent:GetAngles().y
        ent:Remove()
        local atm = ents.Create("ent_tbmg_atm")
        if IsValid(atm) then
            atm:SetPos(spawnPos)
            atm:SetAngles(Angle(0, yaw, 0))
            atm:Spawn()
            atm:Activate()
            if IsValid(ply) then
                undo.Create("Bank ATM")
                    undo.AddEntity(atm)
                    undo.SetPlayer(ply)
                undo.Finish()
            end
        end
        return
    end
    if (info and info.typeId == "hotdog_stand") or ent.TBMG_IsHotdogStandSpawner or ent.TBMGCivType == "hotdog_stand" then
        local spawnPos = ent:GetPos()
        local yaw = IsValid(ply) and (ply:EyeAngles().y + 90) or ent:GetAngles().y
        ent:Remove()
        local stand = ents.Create("ent_tbmg_hotdog_stand")
        if IsValid(stand) then
            stand:SetPos(spawnPos)
            stand:SetAngles(Angle(0, yaw, 0))
            stand:Spawn()
            stand:Activate()
            if IsValid(ply) then
                undo.Create("Hot Dog Stand")
                    undo.AddEntity(stand)
                    undo.SetPlayer(ply)
                undo.Finish()
            end
        end
        return
    end
    if (info and info.typeId == "truck_driver") or ent.TBMG_IsTruckDriverSpawner or ent.TBMGCivType == "truck_driver" then
        local spawnPos = ent:GetPos()
        local yaw = IsValid(ply) and ply:EyeAngles().y or ent:GetAngles().y
        ent:Remove()
        if TBMG_TRAFFIC and TBMG_TRAFFIC.SpawnTruckDriver then
            TBMG_TRAFFIC.SpawnTruckDriver(spawnPos, yaw, ply, false, false)
        end
        return
    end
    if (info and info.typeId == "truck_driver_peaceful") or ent.TBMG_IsPeacefulTruckSpawner or ent.TBMGCivType == "truck_driver_peaceful" then
        local spawnPos = ent:GetPos()
        local yaw = IsValid(ply) and ply:EyeAngles().y or ent:GetAngles().y
        ent:Remove()
        if TBMG_TRAFFIC and TBMG_TRAFFIC.SpawnTruckDriver then
            TBMG_TRAFFIC.SpawnTruckDriver(spawnPos, yaw, ply, false, true)
        end
        return
    end
    if ent.TBMG_Gang or (info and string.sub(info.typeId, 1, 5) == "gang_") then return end    -- gangs are not civilians
    if info then
        InitTBMGCivilian(ent, info.typeId, nil, info.name, info.key)
        if SHOPKEEPER_BUILDING_TYPES[info.typeId] then
            SpawnShopkeeperBuildingFor(ent, info.typeId, ply)
        end
    elseif ent.TBMGCivType then
        InitTBMGCivilian(ent, ent.TBMGCivType, nil, ent.PrintName or "Civilian", ent.NPCName)
        if SHOPKEEPER_BUILDING_TYPES[ent.TBMGCivType] then
            SpawnShopkeeperBuildingFor(ent, ent.TBMGCivType, ply)
        end
    end
end)

function TBMG_CIVILIANS.OpenShopMenuForDealer(ply, ent)
    if not IsValid(ply) or not ply:IsPlayer() or not IsValid(ent) or ent:Health() <= 0 then return false end
    local state = ActiveCivilians[ent]
    if not state then return false end
    local now = CurTime()
    if now < (state.lastInteract or 0) + 0.65 then return false end
    state.lastInteract = now

    if state.typeId == "gun_dealer" or state.typeId == "sketchy_gun_dealer" then
        PlayCivVoice(ent, state, "greet")
        local cash = ply.MCPD_Cash
        if cash == nil then cash = ply:GetNWInt("MCPD_Cash", 25000) end
        net.Start("TBMG_OpenGunShop")
            net.WriteEntity(ent)
            net.WriteBool(state.typeId == "sketchy_gun_dealer")
            net.WriteInt(cash, 32)
        net.Send(ply)
        return true
    elseif state.typeId == "shop_normal" or state.typeId == "shop_computer" or state.typeId == "shop_detonate" or state.typeId == "shop_sketchy" then
        PlayCivVoice(ent, state, "greet")
        local cash = ply.MCPD_Cash
        if cash == nil then cash = ply:GetNWInt("MCPD_Cash", 25000) end
        net.Start("TBMG_OpenPropShop")
            net.WriteEntity(ent)
            net.WriteString(state.typeId)
            net.WriteInt(cash, 32)
        net.Send(ply)
        return true
    end
    return false
end

hook.Add("EntityRemoved", "TBMGCiv_Cleanup", function(ent)
    ActiveCivilians[ent] = nil
    ActiveCriminals[ent] = nil
    -- Only remove the shop building if the shopkeeper was deleted/undone while alive (keep building if killed in combat!)
    if IsValid(ent.TBMG_ShopBuilding) and ent.Health and ent:Health() > 0 then
        ent.TBMG_ShopBuilding:Remove()
        ent.TBMG_ShopBuilding = nil
    end
end)

-- Reset Regular Civilian personal grudges when the player dies!
hook.Add("PlayerDeath", "TBMGCiv_ResetGrudgeOnDeath", function(ply)
    if not IsValid(ply) then return end
    for npc, state in pairs(ActiveCivilians) do
        if IsValid(npc) and state.grudges and state.grudges[ply] then
            state.grudges[ply] = nil
            npc:AddEntityRelationship(ply, D_LI, 99)
            if npc:GetEnemy() == ply then
                npc:SetEnemy(NULL)
                npc:ClearSchedule()
            end
            if not next(state.grudges) then
                local w = npc:GetActiveWeapon()
                if IsValid(w) then w:Remove() end
            end
        end
    end
end)

-- ============================================================================
-- SNITCH / BRICK PHONE CALLER (SNITCHES + RARE 5% PARANOID CALLS)
-- ============================================================================

--- Finds nearest UNIFORMED living MCPD officer (STRICTLY skips Undercover Officers — civilians don't know they're cops!)
local function FindNearestLivingMCPD(pos, maxDist)
    local best, bestD2 = nil, maxDist * maxDist
    for _, ent in ipairs(ents.FindByClass("npc_metropolice")) do
        if IsValid(ent) and ent:Health() > 0 and ent.IsMCPDUnit and not ent.IsMCPDUndercover then
            local d2 = ent:GetPos():DistToSqr(pos)
            if d2 < bestD2 then
                bestD2 = d2
                best = ent
            end
        end
    end
    for _, ent in ipairs(ents.FindByClass("npc_combine_s")) do
        if IsValid(ent) and ent:Health() > 0 and ent.IsMCPDUnit and not ent.IsMCPDUndercover then
            local d2 = ent:GetPos():DistToSqr(pos)
            if d2 < bestD2 then
                bestD2 = d2
                best = ent
            end
        end
    end
    return best
end

local CREATURE_CLASSES = {
    ent_barnacle_hydra         = "Hydra Plant Barnacle",
    ent_barnacle_plant         = "Plant Barnacle",
    ent_barnacle_sand          = "Sand Barnacle",
    ent_zelda_likelike         = "Like Like",
    ent_zelda_ceiling_likelike = "Ceiling Like Like",
    ent_zelda_dekulike         = "Deku Like",
    ent_zelda_firebaba         = "Fire Baba",
    ent_zelda_firebaba_head    = "Fire Baba Head",
    ent_tbmg_venus_flytrap     = "Venus Flytrap",
    ent_tbmg_giant_frog        = "Giant Bullfrog",
    ent_tbmg_big_furry         = "Big Furry",
    ent_tbmg_highland_worm     = "Highland Worm",
    ent_tbmg_queen_bee         = "Queen Bee",
    ent_tbmg_killer_bee        = "Killer Bee",
    ent_tbmg_ouroboros         = "Ouroboros",
    ent_tbmg_delta             = "Delta",
    ent_tbmg_lambda            = "Lambda",
    ent_tbmg_worm              = "Worm",
    ent_tbmg_honey_worm        = "Honey Worm",
    ent_tbmg_honey_bee         = "Honey Bee",
    ent_tbmg_harpy             = "Harpy",
    ent_tbmg_queen_harpy       = "Queen Harpy",
    ent_tbmg_lamia             = "Lamia",
    ent_tbmg_lamia_mage        = "Lamia Mage",
    ent_tbmg_arachne           = "Arachne",
    ent_tbmg_lizardman         = "Lizardman",
    ent_tbmg_lizardman_general = "Lizardman General",
    ent_tbmg_salamander        = "Salamander",
    ent_tbmg_cybele            = "Cybele",
    ent_tbmg_dryad             = "Dryad",
    ent_tbmg_undine            = "Undine",
    ent_tbmg_hungry_housewife  = "The Hungry Housewife",
    ent_tbmg_carnivorous_plant = "Carnivorous Plant",
    ent_tbmg_stalk_plant = "Carnivorous Stalk",
    ent_tbmg_carnivorous_platform = "Carnivorous Platform",
    ent_tbmg_civilian_gobbler  = "Civilian Gobbler",
    ent_tbmg_furry_hostile     = "Hostile Furry",
    ent_tbmg_suspicious_plant  = "Suspicious Bush",
    ent_tbmg_suspicious_flower = "Suspicious Flower",
    ent_tbmg_headcrab_dumb     = "Dumb Headcrab",
    ent_tbmg_headcrab_smart    = "Smart Headcrab",
    ent_tbmg_black_figure      = "The Black Figure",
    ent_tbmg_missing_figure    = "The Missing Figure",
    npc_barnacle               = "Barnacle",
}

-- ============================================================================
-- CONSTRUCTION WORKER RANDOM BUILDING BLUEPRINTS (100% VERIFIED HL2/PHX PROPS!)
-- ============================================================================

local CONSTRUCTION_BLUEPRINTS = {
    {
        name = "Timber Guard Shack",
        parts = {
            { mdl = "models/props_wasteland/wood_fence01a.mdl",    pos = Vector(  0, -64,  68), ang = Angle(0,   0, 0), snd = "wood" },
            { mdl = "models/props_wasteland/wood_fence01a.mdl",    pos = Vector(-64,   0,  68), ang = Angle(0,  90, 0), snd = "wood" },
            { mdl = "models/props_wasteland/wood_fence01a.mdl",    pos = Vector( 64,   0,  68), ang = Angle(0,  90, 0), snd = "wood" },
            { mdl = "models/hunter/plates/plate4x4.mdl",           pos = Vector(  0,   0, 138), ang = Angle(0,   0, 0), snd = "wood", mat = "models/props_debris/plasterwall039c" },
            { mdl = "models/props_junk/wood_crate001a.mdl",        pos = Vector(-34, -34,  20), ang = Angle(0,   8, 0), snd = "wood" },
            { mdl = "models/props_c17/oildrum001.mdl",             pos = Vector( 34, -36,   0), ang = Angle(0,  45, 0), snd = "metal" },
        },
    },
    {
        name = "Concrete Checkpoint Bunker",
        parts = {
            { mdl = "models/props_c17/concrete_barrier001a.mdl",   pos = Vector(  0, -56,   0), ang = Angle(0,  90, 0), snd = "concrete" },
            { mdl = "models/props_c17/concrete_barrier001a.mdl",   pos = Vector(-64,   0,   0), ang = Angle(0,   0, 0), snd = "concrete" },
            { mdl = "models/props_c17/concrete_barrier001a.mdl",   pos = Vector( 64,   0,   0), ang = Angle(0,   0, 0), snd = "concrete" },
            { mdl = "models/props_junk/wood_crate001a.mdl",        pos = Vector(-28, -22,  20), ang = Angle(0,   0, 0), snd = "wood" },
            { mdl = "models/props_junk/wood_crate001a.mdl",        pos = Vector(-28, -22,  60), ang = Angle(0,  15, 0), snd = "wood" },
            { mdl = "models/props_c17/oildrum001.mdl",             pos = Vector( 32, -24,   0), ang = Angle(0,   0, 0), snd = "metal" },
            { mdl = "models/props_junk/cinderblock01a.mdl",        pos = Vector( 20,  22,  11), ang = Angle(0,  90, 0), snd = "concrete" },
        },
    },
    {
        name = "Mini Watchtower",
        parts = {
            { mdl = "models/props_junk/wood_crate001a.mdl",        pos = Vector(-42, -42,  20), ang = Angle(0,   0, 0), snd = "wood" },
            { mdl = "models/props_junk/wood_crate001a.mdl",        pos = Vector( 42, -42,  20), ang = Angle(0,   0, 0), snd = "wood" },
            { mdl = "models/props_junk/wood_crate001a.mdl",        pos = Vector(-42,  42,  20), ang = Angle(0,   0, 0), snd = "wood" },
            { mdl = "models/props_junk/wood_crate001a.mdl",        pos = Vector( 42,  42,  20), ang = Angle(0,   0, 0), snd = "wood" },
            { mdl = "models/hunter/plates/plate3x3.mdl",           pos = Vector(  0,   0,  42), ang = Angle(0,   0, 0), snd = "wood", mat = "models/props_debris/plasterwall039c" },
            { mdl = "models/props_c17/concrete_barrier001a.mdl",   pos = Vector(  0, -56,  44), ang = Angle(0,  90, 0), snd = "concrete" },
            { mdl = "models/props_c17/oildrum001.mdl",             pos = Vector( 24,  18,  44), ang = Angle(0,   0, 0), snd = "metal" },
        },
    },
    {
        name = "Roadside Supply Depot",
        parts = {
            { mdl = "models/props_lab/blastdoor001b.mdl",          pos = Vector(  0, -52,   0), ang = Angle(0,  90, 0), snd = "metal" },
            { mdl = "models/props_c17/concrete_barrier001a.mdl",   pos = Vector(-56,   4,   0), ang = Angle(0,   0, 0), snd = "concrete" },
            { mdl = "models/props_c17/concrete_barrier001a.mdl",   pos = Vector( 56,   4,   0), ang = Angle(0,   0, 0), snd = "concrete" },
            { mdl = "models/props_junk/wood_crate001a.mdl",        pos = Vector(-18, -14,  20), ang = Angle(0,   0, 0), snd = "wood" },
            { mdl = "models/props_junk/wood_crate001a.mdl",        pos = Vector( 24, -14,  20), ang = Angle(0,   5, 0), snd = "wood" },
            { mdl = "models/props_junk/wood_crate001a.mdl",        pos = Vector(  3, -14,  60), ang = Angle(0,  -6, 0), snd = "wood" },
            { mdl = "models/props_c17/oildrum001.mdl",             pos = Vector(  0,  32,   0), ang = Angle(0,   0, 0), snd = "metal" },
        },
    },
    {
        name = "Timber Shelter",
        parts = {
            { mdl = "models/props_wasteland/wood_fence01a.mdl",    pos = Vector(  0, -64,  68), ang = Angle(0,   0, 0), snd = "wood" },
            { mdl = "models/props_wasteland/wood_fence01a.mdl",    pos = Vector(-64,   0,  68), ang = Angle(0,  90, 0), snd = "wood" },
            { mdl = "models/props_wasteland/wood_fence01a.mdl",    pos = Vector( 64,   0,  68), ang = Angle(0,  90, 0), snd = "wood" },
            { mdl = "models/props_debris/wood_board04a.mdl",       pos = Vector(-34,  58,  32), ang = Angle(0,   0, 0), snd = "wood" },
            { mdl = "models/props_debris/wood_board04a.mdl",       pos = Vector( 34,  58,  32), ang = Angle(0,   0, 0), snd = "wood" },
            { mdl = "models/hunter/plates/plate4x4.mdl",           pos = Vector(  0,   0, 138), ang = Angle(0,   0, 0), snd = "wood", mat = "models/props_c17/metalladder002" },
            { mdl = "models/props_junk/wood_crate001a.mdl",        pos = Vector(  0, -34,  20), ang = Angle(0,   0, 0), snd = "wood" },
        },
    },
}

local MAX_PROPS_PER_WORKER = 24

local function FindClearBuildSite(npc, anchorPos)
    local origin = anchorPos or npc:GetPos()
    for _ = 1, 10 do
        local a = math.Rand(0, math.pi * 2)
        local r = math.Rand(175, 420)
        local cand = origin + Vector(math.cos(a) * r, math.sin(a) * r, 48)
        local floorTr = util.TraceLine({
            start  = cand,
            endpos = cand - Vector(0, 0, 140),
            filter = { npc },
            mask   = MASK_SOLID_BRUSHONLY,
        })
        if floorTr.Hit and not floorTr.StartSolid and floorTr.HitNormal.z >= 0.88 then
            local sitePos = floorTr.HitPos
            local clearTr = util.TraceHull({
                start  = sitePos + Vector(0, 0, 18),
                endpos = sitePos + Vector(0, 0, 150),
                mins   = Vector(-72, -72, 0),
                maxs   = Vector( 72,  72, 8),
                filter = { npc },
                mask   = MASK_NPCSOLID,
            })
            if not clearTr.Hit and not clearTr.StartSolid then
                -- Don't build directly on top of a player
                local tooClosePly = false
                for _, ply in ipairs(player.GetAll()) do
                    if IsValid(ply) and ply:GetPos():DistToSqr(sitePos) < (145 * 145) then
                        tooClosePly = true
                        break
                    end
                end
                if not tooClosePly then
                    return sitePos, math.random(0, 3) * 90
                end
            end
        end
    end
    return nil, 0
end

local function PlayBuildHammerFX(npc, pos, sndKind)
    if sndKind == "metal" then
        npc:EmitSound("physics/metal/metal_box_impact_hard" .. math.random(1, 3) .. ".wav", 84, math.random(92, 108), 0.9, CHAN_AUTO)
    elseif sndKind == "concrete" then
        npc:EmitSound("physics/concrete/concrete_impact_hard" .. math.random(1, 3) .. ".wav", 84, math.random(92, 108), 0.9, CHAN_AUTO)
    else
        npc:EmitSound("physics/wood/wood_plank_impact_hard" .. math.random(1, 5) .. ".wav", 84, math.random(94, 108), 0.9, CHAN_AUTO)
    end
    local ed = EffectData()
    ed:SetOrigin(pos)
    ed:SetNormal(Vector(0, 0, 1))
    util.Effect("MetalSpark", ed, true, true)
end

local function RunConstructionWorkerTick(npc, state, now)
    if not IsValid(npc) or npc:Health() <= 0 then return end
    if now < (state.nextBuildAction or 0) then return end

    -- Prune any deleted props from worker's personal cap list
    state.builtProps = state.builtProps or {}
    for i = #state.builtProps, 1, -1 do
        if not IsValid(state.builtProps[i]) then table.remove(state.builtProps, i) end
    end

    if not state.buildProject then
        local sitePos, siteYaw = FindClearBuildSite(npc, state.homePos)
        if not sitePos then
            state.nextBuildAction = now + 4.0
            return
        end
        local bp = CONSTRUCTION_BLUEPRINTS[math.random(1, #CONSTRUCTION_BLUEPRINTS)]
        state.buildProject = {
            bp        = bp,
            origin    = sitePos,
            ang       = Angle(0, siteYaw, 0),
            step      = 1,
            announced = false,
        }
        state.nextBuildAction = now + 1.0
        return
    end

    local proj = state.buildProject
    local part = proj.bp.parts[proj.step]
    if not part then
        -- Completed the entire structure!
        PlayCivVoice(npc, state, "sketchy_win")
        state.buildProject    = nil
        state.nextBuildAction = now + math.Rand(10.0, 16.0)
        return
    end

    local partWorldPos, partWorldAng = LocalToWorld(part.pos, part.ang, proj.origin, proj.ang)
    local standSpot = proj.origin + proj.ang:Forward() * 98
    local npcPos = npc:GetPos()
    local d2 = npcPos:DistToSqr(partWorldPos)

    if d2 > (190 * 190) then
        npc:SetLastPosition(standSpot)
        npc:SetSchedule(SCHED_FORCED_GO)
        state.nextBuildAction = now + 1.2
        return
    end

    -- Close enough -> face piece, hammer/weld it into place cleanly!
    local lookAng = (partWorldPos - npcPos):Angle()
    npc:SetAngles(Angle(0, lookAng.y, 0))
    npc:StopMoving()

    -- Recycle oldest built prop if this worker already reached MAX_PROPS_PER_WORKER
    while #state.builtProps >= MAX_PROPS_PER_WORKER do
        local oldest = table.remove(state.builtProps, 1)
        if IsValid(oldest) then oldest:Remove() end
    end

    local prop = ents.Create("prop_physics")
    if IsValid(prop) then
        prop:SetModel(part.mdl)
        prop:SetPos(partWorldPos)
        prop:SetAngles(partWorldAng)
        if part.mat then prop:SetMaterial(part.mat) end
        prop:Spawn()
        prop:Activate()
        prop.TBMG_BuiltByWorker = npc
        local phys = prop:GetPhysicsObject()
        if IsValid(phys) then
            phys:EnableMotion(false)
            phys:Sleep()
        end
        state.builtProps[#state.builtProps + 1] = prop
        PlayBuildHammerFX(npc, partWorldPos, part.snd)
    end

    proj.step = proj.step + 1
    state.nextBuildAction = now + math.Rand(1.5, 2.2)
end

local function TriggerCreatureReport(npc, state, creatureEnt, creatureName)
    if not IsValid(npc) or npc:Health() <= 0 or not state or not IsValid(creatureEnt) then return end
    if state.snitching or state.reportingCreature then return end

    -- Civilians ONLY report to uniformed officers (walking right past Undercover Officers!)
    local nearCop = FindNearestLivingMCPD(npc:GetPos(), 2400)
    if not IsValid(nearCop) then return end

    state.reportingCreature  = true
    state.nextCreatureReport = CurTime() + 24.0
    local spotPos = creatureEnt:GetPos()

    PlayCivVoice(npc, state, "snitch_help")

    if npc:GetPos():DistToSqr(nearCop:GetPos()) <= (1450 * 1450) then
        -- Stop ~110u short of the officer instead of sprinting into his face
        local stopPos = MCPD_POLICE and MCPD_POLICE.GetStopShortPos and MCPD_POLICE.GetStopShortPos(npc:GetPos(), nearCop:GetPos(), 110)
        if stopPos then
            npc:SetLastPosition(stopPos)
            npc:SetSchedule(SCHED_FORCED_GO_RUN)
        else
            npc:StopMoving()
        end
        timer.Simple(2.4, function()
            if not IsValid(npc) or ActiveCivilians[npc] ~= state then return end
            state.reportingCreature = false
            if npc:Health() > 0 and MCPD_POLICE and MCPD_POLICE.ReportCreatureSighting then
                MCPD_POLICE.ReportCreatureSighting(spotPos, creatureEnt, creatureName, npc, nearCop)
                if IsValid(nearCop) and npc:GetPos():DistToSqr(nearCop:GetPos()) <= (170 * 170) and MCPD_POLICE.StepNPCAwayFrom then
                    MCPD_POLICE.StepNPCAwayFrom(npc, nearCop:GetPos(), 170, 240, false)
                end
            end
        end)
    else
        -- Uniformed officer is far -> civilian pulls out phone and reports the creature's location!
        npc:StopMoving()
        npc:ClearSchedule()
        if TBMG_SYNC then TBMG_SYNC.SetFlag(npc, TBMG_SYNC.F_BRICK_PHONE, true) end
        npc:EmitSound("buttons/button17.wav", 80, 120, 0.85, CHAN_ITEM)
        timer.Simple(2.0, function()
            if not IsValid(npc) or ActiveCivilians[npc] ~= state then return end
            if TBMG_SYNC then TBMG_SYNC.SetFlag(npc, TBMG_SYNC.F_BRICK_PHONE, false) end
            state.reportingCreature = false
            if npc:Health() > 0 and MCPD_POLICE and MCPD_POLICE.ReportCreatureSighting then
                MCPD_POLICE.ReportCreatureSighting(spotPos, creatureEnt, creatureName, npc, nearCop)
            end
        end)
    end
end

local function TriggerSnitch(npc, state, suspect, isRandomCall, customClaim, desiredStars, isRealCrime)
    if not IsValid(npc) or npc:Health() <= 0 or not state or not IsValid(suspect) then return end
    local isPly = suspect:IsPlayer()
    if isPly and (not suspect:Alive() or suspect:GetNWBool("MCPD_PlayerOnDuty", false)) then return end
    if (not isPly) and suspect:IsNPC() and suspect:Health() <= 0 then return end
    if state.snitching then return end
    if MCPD_POLICE and MCPD_POLICE.IsCivilWarActive and MCPD_POLICE.IsCivilWarActive() then return end

    state.snitching       = true
    state.snitchTargetPly = suspect
    local crimePos        = suspect:GetPos()
    local claim           = customClaim
    if not claim or claim == "" then
        claim = PickRandom(CONFIG.RandomFalseClaims) or "Walking too fast in their neighborhood!"
    end
    local starsToReport   = desiredStars or 1

    PlayCivVoice(npc, state, "snitch_help")

    local function IsSuspectAlive(s)
        if not IsValid(s) then return false end
        if s:IsPlayer() then return s:Alive() end
        if s:IsNPC() then return s:Health() > 0 end
        return true
    end

    local copRange = isRealCrime and 1800 or 1100
    local nearCop  = ((not isRandomCall) or isRealCrime) and FindNearestLivingMCPD(npc:GetPos(), copRange) or NULL
    if IsValid(nearCop) then
        state.snitchCop = nearCop
        -- Stop ~110u short of the officer instead of sprinting into his face
        local stopPos = MCPD_POLICE and MCPD_POLICE.GetStopShortPos and MCPD_POLICE.GetStopShortPos(npc:GetPos(), nearCop:GetPos(), 110)
        if stopPos then
            npc:SetLastPosition(stopPos)
            npc:SetSchedule(SCHED_FORCED_GO_RUN)
        else
            npc:StopMoving()
        end
        if isPly and TBMG_NotifyEvent then
            if isRealCrime then
                TBMG_NotifyEvent(suspect, "[Civilian Witness] Running to tell an MCPD officer on you for: \"" .. claim .. "\"")
            else
                TBMG_NotifyEvent(suspect, "[Sketchy Snitch] Running to tell an MCPD officer on you for: \"" .. claim .. "\"")
            end
        end

        timer.Simple(2.4, function()
            if not IsValid(npc) or npc:Health() <= 0 or ActiveCivilians[npc] ~= state then return end
            state.snitching = false
            if IsSuspectAlive(suspect) and MCPD_POLICE and MCPD_POLICE.ReportSnitchCrime then
                MCPD_POLICE.ReportSnitchCrime(suspect, crimePos, npc, isRandomCall, claim, starsToReport, isRealCrime)
            end
            -- Done reporting: step back out of the officer's personal space
            if IsValid(nearCop) and npc:GetPos():DistToSqr(nearCop:GetPos()) <= (170 * 170) and MCPD_POLICE and MCPD_POLICE.StepNPCAwayFrom then
                MCPD_POLICE.StepNPCAwayFrom(npc, nearCop:GetPos(), 170, 240, false)
            end
        end)
    else
        -- Pull out brick phone to ear & call MCPD!
        npc:StopMoving()
        npc:ClearSchedule()
        if TBMG_SYNC then TBMG_SYNC.SetFlag(npc, TBMG_SYNC.F_BRICK_PHONE, true) end
        npc:EmitSound("buttons/button17.wav", 80, 120, 0.85, CHAN_ITEM)
        if isPly and TBMG_NotifyEvent then
            if isRealCrime then
                TBMG_NotifyEvent(suspect, "[Civilian Witness] Pulled out a phone and reported you to MCPD for: \"" .. claim .. "\"")
            elseif isRandomCall then
                TBMG_NotifyEvent(suspect, "[Civilian] Someone pulled out a phone and reported you for: \"" .. claim .. "\"")
            else
                TBMG_NotifyEvent(suspect, "[Sketchy Snitch] Pulled out a brick phone and reported you for: \"" .. claim .. "\"")
            end
        end

        timer.Simple(2.2, function()
            if not IsValid(npc) or ActiveCivilians[npc] ~= state then return end
            if TBMG_SYNC then TBMG_SYNC.SetFlag(npc, TBMG_SYNC.F_BRICK_PHONE, false) end
            state.snitching = false
            if npc:Health() > 0 and IsSuspectAlive(suspect) and MCPD_POLICE and MCPD_POLICE.ReportSnitchCrime then
                MCPD_POLICE.ReportSnitchCrime(suspect, crimePos, npc, isRandomCall, claim, starsToReport, isRealCrime)
            end
        end)
    end
end

-- ============================================================================
-- REAL WITNESSED CRIME REPORTING (CONTROLLED BY `tbmg_civ_witness_reports`)
-- Civilians report actual gunfire, assaults, and murders they witness —
-- blaming the ACTUAL criminal (Player OR NPC, NEVER blaming a player for an NPC!)
-- ============================================================================

local function FindWitnessCivilian(originPos, suspect, excludeNpc, maxDist)
    local cv = GetConVar("tbmg_civ_witness_reports")
    if cv and not cv:GetBool() then return nil, nil end
    if MCPD_POLICE and MCPD_POLICE.IsCivilWarActive and MCPD_POLICE.IsCivilWarActive() then return nil, nil end
    if MCPD_POLICE and MCPD_POLICE.IsApexTruceActive and MCPD_POLICE.IsApexTruceActive() then return nil, nil end
    if MCPD_POLICE and MCPD_POLICE.CountActiveMCPD and MCPD_POLICE.CountActiveMCPD() <= 0 then return nil, nil end

    local bestNpc, bestState, bestD2 = nil, nil, (maxDist or 1000) * (maxDist or 1000)
    for npc, st in pairs(ActiveCivilians) do
        if IsValid(npc) and npc ~= excludeNpc and npc ~= suspect and npc:Health() > 0 and not st.snitching and not st.reportingCreature then
            if st.typeId ~= "rpg_gang" and st.typeId ~= "sketchy_gun_dealer" and st.typeId ~= "criminal" then
                local d2 = npc:GetPos():DistToSqr(originPos)
                if d2 < bestD2 and (not IsValid(suspect) or npc:Visible(suspect)) then
                    bestD2 = d2
                    bestNpc = npc
                    bestState = st
                end
            end
        end
    end
    return bestNpc, bestState
end

local function IsPlayerShootingHostileThreat(ply)
    if not IsValid(ply) or not ply:IsPlayer() then return false end
    local tr = ply:GetEyeTrace()
    if tr and IsValid(tr.Entity) then
        local e = tr.Entity
        if (e:GetNWInt("MCPD_WantedStars", 0) or 0) >= 2 then return true end
        if e.IsTBMGRPGGang or e.IsSketchyGunDealer or e.IsTBMGCriminal or e.IsZeldaCreature or e.IsBarnacleCreature or e.IsHydraBoss then return true end
        if e:IsNPC() and e:Disposition(ply) == D_HT then return true end
    end
    return false
end

hook.Add("EntityFireBullets", "TBMGCiv_WitnessGunfire", function(attacker)
    local cvGun = GetConVar("tbmg_civ_report_gunfire")
    if not cvGun or not cvGun:GetBool() then return end
    if not IsValid(attacker) then return end
    if attacker.IsMCPDUnit or attacker.IsMCPDMilitary or attacker.MCPD_IsPrisonGuard then return end
    local isPly = attacker:IsPlayer()
    if isPly then
        if not attacker:Alive() or attacker:GetNWBool("MCPD_PlayerOnDuty", false) or (TBMG_IgnorePlayers and TBMG_IgnorePlayers()) then return end
        if IsPlayerShootingHostileThreat(attacker) then return end -- Don't snitch on a player defending against a criminal/monster!
    elseif not attacker:IsNPC() or attacker:Health() <= 0 then
        return
    end

    local now = CurTime()
    if now < (attacker.TBMG_NextCivGunWitness or 0) then return end
    if (attacker:GetNWInt("MCPD_WantedStars", 0) or 0) >= 2 then return end

    local witness, wState = FindWitnessCivilian(attacker:GetPos(), attacker, attacker, 900)
    if IsValid(witness) and wState then
        attacker.TBMG_NextCivGunWitness = now + 18.0
        local stars = isPly and 1 or 2
        TriggerSnitch(witness, wState, attacker, false, "Discharging a firearm in public and causing a nuisance!", stars, true)
    end
end)

hook.Add("OnNPCKilled", "TBMGCiv_WitnessMurder", function(victim, rawAttacker, inflictor)
    if not IsValid(victim) then return end
    local attacker = (MCPD_POLICE and MCPD_POLICE.ResolveTrueCriminalAttacker)
        and MCPD_POLICE.ResolveTrueCriminalAttacker(rawAttacker, inflictor, nil)
        or rawAttacker
    if not IsValid(attacker) or attacker == victim then return end
    if attacker.IsMCPDUnit or attacker.IsMCPDMilitary or attacker.MCPD_IsPrisonGuard then return end

    local isPly = attacker:IsPlayer()
    if isPly then
        if not attacker:Alive() or attacker:GetNWBool("MCPD_PlayerOnDuty", false) or (TBMG_IgnorePlayers and TBMG_IgnorePlayers()) then return end
        -- Ignore legal self-defense if the victim attacked the player first
        if victim.MCPD_AttackedPlayers and (victim.MCPD_AttackedPlayers[attacker] or 0) > CurTime() then return end
    elseif not (attacker:IsNPC() or attacker:IsNextBot()) then
        return
    elseif attacker:IsNPC() and attacker:Health() <= 0 then
        return
    end

    if victim.IsTBMGCriminal then
        local cState = ActiveCriminals[victim] or ActiveCivilians[victim]
        ActiveCriminals[victim] = nil
        if isPly and cState and cState.stolenByPly then
            local owed = cState.stolenByPly[attacker] or 0
            if owed > 0 then
                cState.stolenByPly[attacker] = 0
                if MCPD_POLICE and MCPD_POLICE.AddPlayerCash then
                    MCPD_POLICE.AddPlayerCash(attacker, owed)
                else
                    attacker.MCPD_Cash = (attacker.MCPD_Cash or 0) + owed
                    attacker:SetNWInt("MCPD_Cash", attacker.MCPD_Cash)
                end
                if TBMG_NotifyMoney then
                    TBMG_NotifyMoney(attacker, "[Criminal] Recovered your stolen $" .. string.Comma(owed) .. " from the dead Criminal!")
                end
            end
        end
        return
    end
    if victim.IsTBMGRPGGang or victim.IsSketchyGunDealer then return end

    local killedCop = victim.IsMCPDUnit or victim.IsMCPDMilitary          -- not stock metrocops
    local killedCiv = victim.IsTBMGCivilian or victim.IsHotdogVendor or victim:GetClass() == "npc_citizen"
    if not killedCop and not killedCiv then return end

    if killedCop then
        local cvCopMurder = GetConVar("tbmg_civ_report_cop_murder")
        if cvCopMurder and not cvCopMurder:GetBool() then return end
    elseif killedCiv then
        local cvCivMurder = GetConVar("tbmg_civ_report_civ_murder")
        if cvCivMurder and not cvCivMurder:GetBool() then return end
    end

    local witness, wState = FindWitnessCivilian(victim:GetPos(), attacker, victim, 1200)
    if IsValid(witness) and wState then
        local claim = killedCop and "Murdering an MCPD Officer!" or "Murdering an innocent civilian!"
        local stars = killedCop and 3 or 2
        TriggerSnitch(witness, wState, attacker, false, claim, stars, true)
    end
end)

--- Exposed helper so non-NPC deaths (e.g. slain Semi-Truck Driver) can still trigger witnessed murder reports!
function TBMG_CIVILIANS.ReportWitnessedDeath(attacker, deathPos, kind)
    if not IsValid(attacker) then return end
    if attacker:IsPlayer() and (not attacker:Alive() or attacker:GetNWBool("MCPD_PlayerOnDuty", false)) then return end
    local cvCivMurder = GetConVar("tbmg_civ_report_civ_murder")
    if cvCivMurder and not cvCivMurder:GetBool() then return end
    local witness, wState = FindWitnessCivilian(deathPos or attacker:GetPos(), attacker, nil, 1200)
    if IsValid(witness) and wState then
        local claim = (kind == "truck_driver") and "Killing a semi-truck driver!" or "Murdering an innocent civilian!"
        TriggerSnitch(witness, wState, attacker, false, claim, 2, true)
    end
end

-- ============================================================================
-- PRESS 'E' INTERACTIONS
-- ============================================================================

hook.Add("PlayerUse", "TBMGCiv_PlayerUse", function(ply, ent)
    if not IsValid(ply) or not ply:Alive() or not IsValid(ent) then return end
    local state = ActiveCivilians[ent]
    if not state then return end

    local now = CurTime()
    if now < (state.lastInteract or 0) + 1.0 then return end
    state.lastInteract = now

    if state.typeId == "sketchy_snitch" then
        TriggerSnitch(ent, state, ply, false)
    elseif state.typeId == "sketchy_money" then
        PlayCivVoice(ent, state, "greet")
        state.goodBoyPending = state.goodBoyPending or {}
        state.goodBoyPending[ply] = now + 30
        net.Start("TBMG_OpenGoodBoyGame")
            net.WriteEntity(ent)
        net.Send(ply)
    elseif state.typeId == "gun_dealer" or state.typeId == "sketchy_gun_dealer" then
        PlayCivVoice(ent, state, "greet")
        local cash = ply.MCPD_Cash
        if cash == nil then cash = ply:GetNWInt("MCPD_Cash", 25000) end
        net.Start("TBMG_OpenGunShop")
            net.WriteEntity(ent)
            net.WriteBool(state.typeId == "sketchy_gun_dealer")
            net.WriteInt(cash, 32)
        net.Send(ply)
    elseif state.typeId == "shop_normal" or state.typeId == "shop_computer" or state.typeId == "shop_detonate" or state.typeId == "shop_sketchy" then
        PlayCivVoice(ent, state, "greet")
        local cash = ply.MCPD_Cash
        if cash == nil then cash = ply:GetNWInt("MCPD_Cash", 25000) end
        net.Start("TBMG_OpenPropShop")
            net.WriteEntity(ent)
            net.WriteString(state.typeId)
            net.WriteInt(cash, 32)
        net.Send(ply)
    elseif state.typeId == "construction_worker" then
        PlayCivVoice(ent, state, "greet")
        if state.buildProject and state.buildProject.bp then
            if TBMG_NotifyEvent then TBMG_NotifyEvent(ply, "[Construction Worker] Watch your step! Building a " .. state.buildProject.bp.name .. " right here!") end
        else
            if TBMG_NotifyEvent then TBMG_NotifyEvent(ply, "[Construction Worker] Scouting a good flat spot to build a structure.") end
            state.nextBuildAction = CurTime() + 0.4
        end
    elseif state.typeId == "regular" and not state.grudges[ply] then
        PlayCivVoice(ent, state, "greet")
    end
end)

net.Receive("TBMG_BuyGunShopItem", function(_, ply)
    if not IsValid(ply) or not ply:Alive() then return end
    local npc = net.ReadEntity()
    local itemId = net.ReadString()
    if not IsValid(npc) or not ActiveCivilians[npc] or npc:Health() <= 0 then return end
    if npc:GetPos():DistToSqr(ply:GetPos()) > (340 * 340) then return end

    local state = ActiveCivilians[npc]
    if state.typeId ~= "gun_dealer" and state.typeId ~= "sketchy_gun_dealer" then return end

    local isSketchy = (state.typeId == "sketchy_gun_dealer")
    local catalog = CONFIG.GunShopItems and CONFIG.GunShopItems[isSketchy and "sketchy" or "normal"] or {}
    local item = nil
    for _, entry in ipairs(catalog) do
        if entry.id == itemId then
            item = entry
            break
        end
    end
    if not item then return end

    local cvFree = GetConVar("tbmg_shops_free")
    local cost   = (cvFree and cvFree:GetBool()) and 0 or item.price

    local cash = ply.MCPD_Cash
    if cash == nil then cash = ply:GetNWInt("MCPD_Cash", 25000) end
    if cost > 0 and cash < cost then
        if TBMG_NotifyMoney then TBMG_NotifyMoney(ply, "[" .. (isSketchy and "Sketchy Gun Dealer" or "Normal Gun Dealer") .. "] Not enough cash! Need $" .. string.Comma(cost) .. " (You have $" .. string.Comma(cash) .. ").") end
        return
    end

    if cost > 0 then
        if MCPD_POLICE and MCPD_POLICE.AddPlayerCash then
            MCPD_POLICE.AddPlayerCash(ply, -cost)
        else
            ply.MCPD_Cash = math.max(0, cash - cost)
            ply:SetNWInt("MCPD_Cash", ply.MCPD_Cash)
        end
    end

    if item.kind == "weapon" then
        ply:Give(item.class)
        if item.ammoType and item.ammoAmt then
            ply:GiveAmmo(item.ammoAmt, item.ammoType, false)
        end
        ply:SelectWeapon(item.class)
    elseif item.kind == "health" then
        ply:SetHealth(math.min(ply:GetMaxHealth(), ply:Health() + (item.amount or 50)))
    elseif item.kind == "armor" then
        ply:SetArmor(math.min(100, ply:Armor() + (item.amount or 30)))
    elseif item.kind == "ammo" then
        ply:GiveAmmo(item.ammoAmt or 100, item.ammoType or "Pistol", false)
    elseif item.kind == "ammo_bundle" then
        ply:GiveAmmo(90, "AR2", false)
        ply:GiveAmmo(24, "Buckshot", false)
        ply:GiveAmmo(135, "SMG1", false)
        ply:GiveAmmo(3, "RPG_Round", false)
        ply:GiveAmmo(3, "Grenade", false)
    end

    ply:EmitSound("items/ammo_pickup.wav", 78, 102, 0.9, CHAN_ITEM)
    PlayCivVoice(npc, state, "sketchy_win")
    local newCash = ply.MCPD_Cash or ply:GetNWInt("MCPD_Cash", 0)
    if TBMG_NotifyMoney then TBMG_NotifyMoney(ply, "[" .. (isSketchy and "Sketchy Gun Dealer" or "Normal Gun Dealer") .. "] Purchased " .. item.name .. " for $" .. string.Comma(cost) .. "! Cash left: $" .. string.Comma(newCash)) end
end)

local function GetSafeShopSpawnPos(ply, offsetIdx)
    local eyePos = ply:EyePos()
    local fwd    = Angle(0, ply:EyeAngles().y, 0):Forward()
    local right  = Angle(0, ply:EyeAngles().y, 0):Right()
    local sideOff = ((offsetIdx or 0) == 0) and 0 or (((offsetIdx % 2 == 1) and 1 or -1) * math.ceil(offsetIdx / 2) * 26)
    local tr = util.TraceLine({
        start  = eyePos,
        endpos = eyePos + fwd * 86 + right * sideOff,
        filter = ply,
    })
    local base = tr.HitPos - fwd * 14
    local floorTr = util.TraceLine({
        start  = base + Vector(0, 0, 24),
        endpos = base - Vector(0, 0, 120),
        filter = ply,
    })
    if floorTr.Hit then
        return floorTr.HitPos + Vector(0, 0, 14)
    end
    return base
end

net.Receive("TBMG_BuyPropShopItem", function(_, ply)
    if not IsValid(ply) or not ply:Alive() then return end
    local npc    = net.ReadEntity()
    local itemId = net.ReadString()
    if not IsValid(npc) or not ActiveCivilians[npc] or npc:Health() <= 0 then return end
    if npc:GetPos():DistToSqr(ply:GetPos()) > (360 * 360) then return end

    local state = ActiveCivilians[npc]
    local shopType = state.typeId
    local catalog = CONFIG.PropShopItems and CONFIG.PropShopItems[shopType]
    if not catalog then return end

    local item = nil
    for _, entry in ipairs(catalog) do
        if entry.id == itemId then
            item = entry
            break
        end
    end
    if not item then return end

    local dealerLabel = npc.PrintName or "Shop Dealer"
    local cvFree = GetConVar("tbmg_shops_free")
    local cost   = (cvFree and cvFree:GetBool()) and 0 or item.price

    local cash = ply.MCPD_Cash
    if cash == nil then cash = ply:GetNWInt("MCPD_Cash", 25000) end
    if cost > 0 and cash < cost then
        if TBMG_NotifyMoney then
            TBMG_NotifyMoney(ply, "[" .. dealerLabel .. "] Not enough cash! Need $" .. string.Comma(cost) .. " (You have $" .. string.Comma(cash) .. ").")
        end
        return
    end

    if item.kind == "clear_wanted" then
        local cleared = MCPD_POLICE and MCPD_POLICE.ClearPlayerWanted and MCPD_POLICE.ClearPlayerWanted(ply, false) or false
        if not cleared then
            if TBMG_NotifyMoney then
                TBMG_NotifyMoney(ply, "[" .. dealerLabel .. "] You aren't currently wanted — save your cash!")
            end
            return
        end
    end

    if cost > 0 then
        if MCPD_POLICE and MCPD_POLICE.AddPlayerCash then
            MCPD_POLICE.AddPlayerCash(ply, -cost)
        else
            ply.MCPD_Cash = math.max(0, cash - cost)
            ply:SetNWInt("MCPD_Cash", ply.MCPD_Cash)
        end
    end

    local spawnYaw = Angle(0, ply:EyeAngles().y + 180, 0)

    if item.kind == "prop" and item.model then
        util.PrecacheModel(item.model)
        local prop = ents.Create("prop_physics")
        if IsValid(prop) then
            prop:SetModel(item.model)
            local pos = GetSafeShopSpawnPos(ply, 0)
            prop:SetPos(pos)
            prop:SetAngles(spawnYaw)
            prop:Spawn()
            prop:Activate()
            -- Lift cleanly above floor using prop's real bottom bound
            local mins = prop:OBBMins()
            if mins and mins.z < 0 then
                prop:SetPos(pos + Vector(0, 0, math.min(64, -mins.z)))
            end
            if prop.SetCreator then prop:SetCreator(ply) end
            local phys = prop:GetPhysicsObject()
            if IsValid(phys) then phys:Wake() end
            undo.Create(item.name)
                undo.AddEntity(prop)
                undo.SetPlayer(ply)
            undo.Finish()
        end
    elseif item.kind == "entity" and item.class then
        local cnt = math.Clamp(tonumber(item.count) or 1, 1, 5)
        undo.Create(item.name)
        for i = 1, cnt do
            local e = ents.Create(item.class)
            if IsValid(e) then
                e:SetPos(GetSafeShopSpawnPos(ply, i - 1))
                e:SetAngles(spawnYaw)
                e.TBMG_Owner = ply
                e:Spawn()
                e:Activate()
                if e.SetCreator then e:SetCreator(ply) end
                undo.AddEntity(e)
            end
        end
        undo.SetPlayer(ply)
        undo.Finish()
    elseif item.kind == "weapon" and item.class then
        ply:Give(item.class)
        if item.ammoType and item.ammoAmt then
            ply:GiveAmmo(item.ammoAmt, item.ammoType, false)
        end
        ply:SelectWeapon(item.class)
    elseif item.kind == "health" then
        ply:SetHealth(math.min(ply:GetMaxHealth(), ply:Health() + (item.amount or 50)))
    elseif item.kind == "armor" then
        ply:SetArmor(math.min(100, ply:Armor() + (item.amount or 100)))
    end

    ply:EmitSound("items/ammo_pickup.wav", 78, 104, 0.9, CHAN_ITEM)
    PlayCivVoice(npc, state, "sketchy_win")
    local newCash = ply.MCPD_Cash or ply:GetNWInt("MCPD_Cash", 0)
    if TBMG_NotifyMoney then
        TBMG_NotifyMoney(ply, "[" .. dealerLabel .. "] Purchased " .. item.name .. " for $" .. string.Comma(cost) .. "! Cash left: $" .. string.Comma(newCash))
    end
end)

-- Press [E] on the Hot Dog Vendor NPC -> opens the Hot Dog Stand Order Menu (only if vendor is still working the stand!)
hook.Add("PlayerUse", "TBMG_HotdogVendorUse", function(ply, ent)
    if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return end
    if not IsValid(ent) or not ent.IsHotdogVendor or not IsValid(ent.TBMG_HotdogStand) then return end
    if not ent.TBMG_HotdogStand:HasActiveVendor() then return end
    local now = CurTime()
    if now < (ply.TBMG_NextHotdogUse or 0) then return end
    ply.TBMG_NextHotdogUse = now + 0.6
    ent.TBMG_HotdogStand:OpenOrderMenuFor(ply)
    return false
end)

-- Attacking or killing the Hot Dog Vendor shuts down the stand & triggers witnessed crime if MCPD is watching!
hook.Add("EntityTakeDamage", "TBMG_HotdogVendorAttacked", function(target, dmginfo)
    if not IsValid(target) or not target.IsHotdogVendor then return end
    local stand = target.TBMG_HotdogStand
    if IsValid(stand) and stand.AbandonStand then
        stand:AbandonStand(dmginfo:GetAttacker(), "vendor_attacked")
    end
end)

hook.Add("OnNPCKilled", "TBMG_HotdogVendorKilled", function(npc, attacker)
    if not IsValid(npc) or not npc.IsHotdogVendor then return end
    local stand = npc.TBMG_HotdogStand
    if IsValid(stand) and stand.AbandonStand then
        stand:AbandonStand(attacker, "vendor_killed")
    end
end)

net.Receive("TBMG_BuyHotdogs", function(_, ply)
    if not IsValid(ply) or not ply:Alive() then return end
    local stand = net.ReadEntity()
    local qty   = math.Clamp(net.ReadUInt(8), 1, 50)
    if not IsValid(stand) or stand:GetClass() ~= "ent_tbmg_hotdog_stand" then return end
    if stand:GetPos():DistToSqr(ply:GetPos()) > (380 * 380) then return end

    if not stand:HasActiveVendor() then
        if TBMG_SendNotice then
            TBMG_SendNotice(ply, "[Hot Dog Stand] Vendor is gone — purchases closed! Walk behind the counter & press [E] for a FREE hot dog.", "255,185,75", 3.8)
        end
        return
    end

    local exactCost = qty * 20.99
    local charge    = math.Round(exactCost)
    local cash      = ply.MCPD_Cash
    if cash == nil then cash = ply:GetNWInt("MCPD_Cash", 25000) end
    if cash < charge then
        if TBMG_NotifyMoney then
            TBMG_NotifyMoney(ply, string.format("[Hot Dog Stand] Not enough cash! Need $%.2f (You have $%s).", exactCost, string.Comma(cash)))
        end
        return
    end

    if MCPD_POLICE and MCPD_POLICE.AddPlayerCash then
        MCPD_POLICE.AddPlayerCash(ply, -charge)
    else
        ply.MCPD_Cash = math.max(0, cash - charge)
        ply:SetNWInt("MCPD_Cash", ply.MCPD_Cash)
    end

    -- Spawn edible `ent_tbmg_hotdog` props neatly across the SOLID stainless-steel counter top (up to 20 props at once, rest instant HP!)
    local spawnCnt = math.min(qty, 20)
    for i = 1, spawnCnt do
        local dog = ents.Create("ent_tbmg_hotdog")
        if IsValid(dog) then
            local colIdx = (i - 1) % 5
            local rowIdx = math.floor((i - 1) / 5)
            local offX = -26 + colIdx * 13 + math.Rand(-2, 2)
            local offY = -10 + (rowIdx % 2) * 16 + math.Rand(-2, 2)
            local offZ = 50.5 + math.floor((i - 1) / 10) * 6.5
            dog:SetPos(stand:LocalToWorld(Vector(offX, offY, offZ)))
            dog:SetAngles(Angle(0, math.Rand(0, 360), 0))
            dog:Spawn()
            dog:Activate()
            local dphys = dog:GetPhysicsObject()
            if IsValid(dphys) then
                dphys:SetVelocity(Vector(0, 0, 2))
            end
        end
    end
    if qty > spawnCnt then
        local bonus = (qty - spawnCnt) * 15
        ply:SetHealth(math.min((ply:GetMaxHealth() or 100) + 100, ply:Health() + bonus))
    end

    ply:EmitSound("items/ammo_pickup.wav", 78, 114, 0.9, CHAN_ITEM)
    if TBMG_NotifyMoney then
        TBMG_NotifyMoney(ply, string.format("[Hot Dog Stand] Ordered %d Hot Dog%s for $%.2f (50%% OFF from $100 each!).", qty, (qty == 1) and "" or "s", exactCost))
    end
    if TBMG_SendGuide then
        TBMG_SendGuide(ply, "[Hot Dog Stand] Press [E] on the hot dogs on the counter to eat them (+25 HP).")
    end
end)

net.Receive("TBMG_GoodBoyResult", function(_, ply)
    if not IsValid(ply) or not ply:Alive() then return end
    local npc = net.ReadEntity()
    local won = net.ReadBool()

    if not IsValid(npc) or not ActiveCivilians[npc] then return end
    local state = ActiveCivilians[npc]
    if state.typeId ~= "sketchy_money" then return end
    if npc:GetPos():DistToSqr(ply:GetPos()) > (320 * 320) then return end

    local now = CurTime()
    local expires = state.goodBoyPending and state.goodBoyPending[ply]
    if not expires or now > expires then return end
    state.goodBoyPending[ply] = nil
    if now < (ply.TBMG_NextGoodBoyAt or 0) then return end
    ply.TBMG_NextGoodBoyAt = now + 1.5

    if won then
        local reward = CONFIG.GoodBoyReward or 5
        if MCPD_POLICE and MCPD_POLICE.AddPlayerCash then
            MCPD_POLICE.AddPlayerCash(ply, reward)
        else
            ply.MCPD_Cash = (ply.MCPD_Cash or 25000) + reward
            ply:SetNWInt("MCPD_Cash", ply.MCPD_Cash)
        end
        PlayCivVoice(npc, state, "sketchy_win")
        if TBMG_NotifyMoney then TBMG_NotifyMoney(ply, "[Sketchy Civilian] +$" .. reward .. " (Total Cash: $" .. string.Comma(ply:GetNWInt("MCPD_Cash", 0)) .. ")") end
    else
        PlayCivVoice(npc, state, "sketchy_fail")
        if TBMG_NotifyEvent then TBMG_NotifyEvent(ply, "[Sketchy Civilian] Too slow! No $5 for you!") end
    end
end)

-- ============================================================================
-- SELF-DEFENSE & PERSISTENT GRUDGE MEMORY (UNTIL DEATH!)
-- ============================================================================

hook.Add("EntityTakeDamage", "TBMGCiv_SelfDefense", function(target, dmginfo)
    if not IsValid(target) then return end
    local state = ActiveCivilians[target]
    if not state then return end

    local attacker = (MCPD_POLICE and MCPD_POLICE.ResolveTrueCriminalAttacker)
        and MCPD_POLICE.ResolveTrueCriminalAttacker(dmginfo:GetAttacker(), dmginfo:GetInflictor(), dmginfo)
        or dmginfo:GetAttacker()
    if not IsValid(attacker) or attacker == target then return end
    if attacker.IsMCPDUnit or attacker.IsMCPDMilitary or attacker.MCPD_IsPrisonGuard then return end

    local isPly = attacker:IsPlayer()
    if isPly and not attacker:Alive() then return end
    if (not isPly) and not (attacker:IsNPC() or attacker:IsNextBot()) then return end
    if attacker:IsNPC() and attacker:Health() <= 0 then return end

    if state.typeId == "sketchy_snitch" then
        TriggerSnitch(target, state, attacker, false)
    elseif state.typeId == "rpg_gang" or state.typeId == "sketchy_gun_dealer" or state.typeId == "shop_sketchy" or state.typeId == "criminal" then
        if state.typeId == "criminal" then
            state.sneaking = false
            if TBMG_SYNC then TBMG_SYNC.SetFlag(target, TBMG_SYNC.F_CROWBAR, false) end
            local curWep = target:GetActiveWeapon()
            if not IsValid(curWep) or (curWep:GetClass() ~= "weapon_pistol" and curWep:GetClass() ~= "weapon_smg1") then
                target:CapabilitiesAdd(CAP_WEAPON_RANGE_ATTACK1)
                target:CapabilitiesAdd(CAP_MOVE_SHOOT)
                target:Give("weapon_pistol")
                target:SelectWeapon("weapon_pistol")
            end
        elseif state.typeId == "shop_sketchy" or state.typeId == "sketchy_gun_dealer" then
            local curWep = target:GetActiveWeapon()
            if not IsValid(curWep) or curWep:GetClass() ~= "weapon_smg1" then
                target:CapabilitiesAdd(CAP_WEAPON_RANGE_ATTACK1)
                target:CapabilitiesAdd(CAP_MOVE_SHOOT)
                target:Give("weapon_smg1")
                target:SelectWeapon("weapon_smg1")
            end
        end
        target:AddEntityRelationship(attacker, D_HT, 99)
        target:UpdateEnemyMemory(attacker, attacker:GetPos())
        target:SetEnemy(attacker)
        PlayCivVoice(target, state, "gang_battle")
    elseif state.typeId == "regular" or state.typeId == "rich_civilian" or state.typeId == "gun_dealer" or state.typeId == "shop_normal" or state.typeId == "shop_computer" or state.typeId == "shop_detonate" or state.typeId == "construction_worker" then
        if isPly and MCPD_POLICE and MCPD_POLICE.IsCivilWarActive and MCPD_POLICE.IsCivilWarActive() then
            -- During Civil War, armed civilians are allied with players UNLESS a player shoots them — then they shoot back!
            target:AddEntityRelationship(attacker, D_HT, 99)
            target:UpdateEnemyMemory(attacker, attacker:GetPos())
            target:SetEnemy(attacker)
            PlayCivVoice(target, state, "civ_defend")
            return
        end
        -- Regular civilians, licensed dealers, & construction workers shout for help & flee away,
        -- while any witnessing civilian reports the ACTUAL attacker (Player OR NPC) to MCPD!
        PlayCivVoice(target, state, "civ_defend")
        local cvAssault = GetConVar("tbmg_civ_report_assault")
        local now = CurTime()
        if (not cvAssault or cvAssault:GetBool()) and now >= (attacker.TBMG_NextCivAssaultWitness or 0) then
            local witness, wState = FindWitnessCivilian(target:GetPos(), attacker, target, 950)
            if IsValid(witness) and wState then
                attacker.TBMG_NextCivAssaultWitness = now + 14.0
                TriggerSnitch(witness, wState, attacker, false, "Assaulting a civilian and causing a public nuisance!", isPly and 1 or 2, true)
            end
        end
        local away = (target:GetPos() - attacker:GetPos())
        away.z = 0
        if away:LengthSqr() > 4 then away:Normalize() else away = -target:GetForward() end
        target:SetLastPosition(target:GetPos() + away * 420)
        target:SetSchedule(SCHED_FORCED_GO_RUN)
    end
end)

-- ============================================================================
-- UNLIMITED SINGLE-FILE WALL-CURVING QUEUE SOLVER (HOT DOG STANDS & ATMS)
-- Lines up civilians straight behind each other indefinitely; when the line
-- reaches a wall or obstacle, it smoothly curves along open space like real life!
-- ============================================================================

local QUEUE_HULL_MINS = Vector(-14, -14, 0)
local QUEUE_HULL_MAXS = Vector(14, 14, 52)
local QUEUE_Z_LIFT    = Vector(0, 0, 20)

local function RotateDir2D(dir, deg)
    local rad = math.rad(deg)
    local c, s = math.cos(rad), math.sin(rad)
    return Vector(dir.x * c - dir.y * s, dir.x * s + dir.y * c, 0):GetNormalized()
end

local function SnapQueuePosToGround(pos, ignoreEnt)
    local tr = util.TraceLine({
        start  = pos + Vector(0, 0, 42),
        endpos = pos - Vector(0, 0, 76),
        mask   = MASK_NPCSOLID_BRUSHONLY,
        filter = ignoreEnt,
    })
    if tr.Hit and not tr.StartSolid then
        return tr.HitPos, true
    end
    return pos, false
end

local function IsQueueStepClear(prevPos, candRawPos, slots, ignoreEnt)
    -- 1. Check horizontal corridor from prevPos to candRawPos (walls / static props)
    local trStep = util.TraceHull({
        start  = prevPos + QUEUE_Z_LIFT,
        endpos = candRawPos + QUEUE_Z_LIFT,
        mins   = QUEUE_HULL_MINS,
        maxs   = QUEUE_HULL_MAXS,
        mask   = MASK_NPCSOLID_BRUSHONLY,
        filter = ignoreEnt,
    })
    if trStep.Hit or trStep.StartSolid then return nil end

    -- 2. Verify solid ground (no stepping off cliffs/rooftops, follows ramps/stairs smoothly!)
    local snapped, hasGround = SnapQueuePosToGround(candRawPos, ignoreEnt)
    if not hasGround or math.abs(snapped.z - prevPos.z) > 40 then return nil end

    -- 3. Prevent looping directly back on top of an earlier person in line
    for i = 1, #slots do
        local s = slots[i]
        local dx, dy = snapped.x - s.x, snapped.y - s.y
        if (dx * dx + dy * dy) < (30 * 30) then return nil end
    end

    return snapped
end

local function GetCurvedQueueSlotPos(anchorEnt, firstLocal, backLocal, slotIndex, spacing)
    spacing = spacing or 42
    slotIndex = math.max(1, math.floor(slotIndex or 1))
    local now = CurTime()
    local aPos = anchorEnt:GetPos()
    local aAng = anchorEnt:GetAngles()

    local cache = anchorEnt._TBMGQueuePath
    local needsRebuild = (not cache)
        or (now > (cache.expire or 0))
        or (cache.aPos:DistToSqr(aPos) > 64)
        or (math.abs(math.AngleDifference(cache.aYaw or 0, aAng.y)) > 3)

    if needsRebuild then
        local firstRaw = anchorEnt:LocalToWorld(firstLocal)
        local backRaw  = anchorEnt:LocalToWorld(backLocal)
        local initDir  = Vector(backRaw.x - firstRaw.x, backRaw.y - firstRaw.y, 0)
        if initDir:LengthSqr() < 0.001 then initDir = Vector(1, 0, 0) else initDir:Normalize() end

        local firstSnapped = SnapQueuePosToGround(firstRaw, anchorEnt)
        cache = {
            aPos     = aPos,
            aYaw     = aAng.y,
            expire   = now + 2.5,
            slots    = { firstSnapped },
            curDir   = initDir,
            turnSign = 0, -- 0 = straight so far; +1 = curve left; -1 = curve right
        }
        anchorEnt._TBMGQueuePath = cache
    end

    -- Extend the cached queue path seamlessly as far as needed (NO upper length cap!)
    while #cache.slots < slotIndex do
        local prevPos = cache.slots[#cache.slots]
        local curDir  = cache.curDir
        local placed  = nil
        local newDir  = curDir

        -- 1. Always try going straight back first!
        local straightCand = IsQueueStepClear(prevPos, prevPos + curDir * spacing, cache.slots, anchorEnt)
        if straightCand then
            placed = straightCand
        else
            -- Hit a wall/obstacle -> pick whichever side has more open space (just like a real-life line!)
            if cache.turnSign == 0 then
                local leftDir  = RotateDir2D(curDir, 85)
                local rightDir = RotateDir2D(curDir, -85)
                local trL = util.TraceHull({
                    start  = prevPos + QUEUE_Z_LIFT,
                    endpos = prevPos + QUEUE_Z_LIFT + leftDir * 190,
                    mins   = QUEUE_HULL_MINS,
                    maxs   = QUEUE_HULL_MAXS,
                    mask   = MASK_NPCSOLID_BRUSHONLY,
                    filter = anchorEnt,
                })
                local trR = util.TraceHull({
                    start  = prevPos + QUEUE_Z_LIFT,
                    endpos = prevPos + QUEUE_Z_LIFT + rightDir * 190,
                    mins   = QUEUE_HULL_MINS,
                    maxs   = QUEUE_HULL_MAXS,
                    mask   = MASK_NPCSOLID_BRUSHONLY,
                    filter = anchorEnt,
                })
                cache.turnSign = (trL.Fraction >= trR.Fraction) and 1 or -1
            end

            local s = cache.turnSign
            local tryAngles = {
                28 * s, 52 * s, 76 * s, 90 * s, 112 * s,
                -28 * s, -52 * s, -76 * s, -90 * s, -112 * s,
                135 * s, -135 * s,
            }
            for _, angDeg in ipairs(tryAngles) do
                local d = RotateDir2D(curDir, angDeg)
                local cand = IsQueueStepClear(prevPos, prevPos + d * spacing, cache.slots, anchorEnt)
                if cand then
                    placed = cand
                    newDir = d
                    -- If we had to reverse around a corner, remember the new bend direction
                    if (angDeg * s) < 0 then
                        cache.turnSign = -s
                    end
                    break
                end
            end
        end

        if placed then
            cache.slots[#cache.slots + 1] = placed
            cache.curDir = newDir
        else
            -- Ultra-tight dead-end fallback: gently step slightly offset so nobody ever gets stuck
            cache.slots[#cache.slots + 1] = prevPos + curDir * 12
            break
        end
    end

    local idx = math.min(slotIndex, #cache.slots)
    local slotPos = cache.slots[idx]
    local facePos = (idx == 1) and aPos or cache.slots[idx - 1]
    return slotPos, facePos
end

-- ============================================================================
-- THINK LOOP: GREETINGS, RARE 5% RANDOM COP CALLS (OFF BY DEFAULT), & GRUDGES
-- ============================================================================

local nextCivTick = 0
hook.Add("Think", "TBMGCiv_MainThink", function()
    if not next(ActiveCivilians) then return end
    local now = CurTime()
    if now < nextCivTick then return end
    nextCivTick = now + 1.0

    local cvRandomCall = GetConVar("tbmg_civ_random_call_cops")
    local allowRandomCalls = cvRandomCall and cvRandomCall:GetBool() or false

    for npc, state in pairs(ActiveCivilians) do
        if not IsValid(npc) or npc:Health() <= 0 then
            ActiveCivilians[npc] = nil
            continue
        end

        -- Do NOT let ambient wander / hotdog / ATM / greeting AI fight civilians who are reporting to or guiding an MCPD officer!
        if npc.MCPD_CivAssistBusy or npc.TBMG_RunningToReportBody then
            continue
        end

        local npcPos = npc:GetPos()
        local anyActiveThreat = false

        -- 0. RPG Gang Member: fires rockets at MCPD normally, OR unites against Global Apex Threat during Emergency Truce!
        if state.typeId == "rpg_gang" then
            local wep = npc:GetActiveWeapon()
            if not IsValid(wep) or wep:GetClass() ~= "weapon_rpg" then
                npc:Give("weapon_rpg")
                npc:SelectWeapon("weapon_rpg")
            end

            local truceTarget = (MCPD_POLICE and MCPD_POLICE.IsApexTruceActive and MCPD_POLICE.IsApexTruceActive())
                and MCPD_POLICE.GetApexCombatTarget() or NULL
            local rpgTarget = IsValid(truceTarget) and truceTarget or FindNearestLivingMCPD(npcPos, 3200)

            if IsValid(rpgTarget) then
                anyActiveThreat = true
                npc:AddEntityRelationship(rpgTarget, D_HT, 99)
                npc:UpdateEnemyMemory(rpgTarget, rpgTarget:GetPos())
                npc:SetEnemy(rpgTarget)
                if not IsValid(truceTarget) then
                    rpgTarget:AddEntityRelationship(npc, D_HT, 99)
                    if MCPD_POLICE and MCPD_POLICE.ForceNPCFiveStars then
                        MCPD_POLICE.ForceNPCFiveStars(npc)
                    end
                end

                -- Actively fire RPG rockets when target is in sight (HL2 citizens hesitate to fire RPG on their own)
                local d2 = npcPos:DistToSqr(rpgTarget:GetPos())
                if d2 >= (180 * 180) and d2 <= (2800 * 2800) and npc:Visible(rpgTarget) and now >= (state.nextRPGShot or 0) then
                    state.nextRPGShot = now + math.Rand(3.2, 4.6)
                    local aimDir = (rpgTarget:WorldSpaceCenter() - npc:EyePos()):GetNormalized()
                    npc:SetAngles(Angle(0, aimDir:Angle().y, 0))
                    npc:SetSchedule(SCHED_RANGE_ATTACK1)

                    local rocket = ents.Create("rpg_missile")
                    if IsValid(rocket) then
                        rocket:SetPos(npc:EyePos() + aimDir * 36 + Vector(0, 0, -4))
                        rocket:SetAngles(aimDir:Angle())
                        rocket:SetOwner(npc)
                        rocket:Spawn()
                        rocket:Activate()
                        rocket:SetVelocity(aimDir * 1150)
                        npc:EmitSound("weapons/rpg/rocketfire1.wav", 95, math.random(96, 104), 1.0, CHAN_WEAPON)
                    end
                end
            end
        end

        -- 0a. Construction Worker: actively scouts open ground and builds random prop structures piece-by-piece!
        local cvBuild = GetConVar("tbmg_civ_construction_build")
        if state.typeId == "construction_worker" and (not cvBuild or cvBuild:GetBool()) and not anyActiveThreat and not state.snitching and not state.reportingCreature then
            RunConstructionWorkerTick(npc, state, now)
        end

        -- 0b. Sketchy Gun / Shop Dealer: stays calm until a uniformed MCPD officer actually spots him (or he is wanted!),
        -- then INSTANTLY pulls out a black-market SMG and shoots back at officers!
        if state.typeId == "sketchy_gun_dealer" or state.typeId == "shop_sketchy" then
            local myStars = npc:GetNWInt("MCPD_WantedStars", 0)
            local nearCop = FindNearestLivingMCPD(npcPos, 1150)
            local cvSketchyAggro = GetConVar("tbmg_sketchy_police_aggro")
            if (not cvSketchyAggro or cvSketchyAggro:GetBool()) and myStars < 2 and IsValid(nearCop) and nearCop:Visible(npc) then
                if MCPD_POLICE and MCPD_POLICE.ForceNPCStars then
                    local cap = (state.typeId == "shop_sketchy") and "Overwatch: Code 3 — Illegal Sketchy Shop Dealer spotted!" or "Overwatch: Code 3 — Illegal Sketchy Gun Dealer spotted!"
                    MCPD_POLICE.ForceNPCStars(npc, 3, cap)
                    myStars = 3
                end
            end
            if myStars >= 2 then
                local wep = npc:GetActiveWeapon()
                if not IsValid(wep) or (wep:GetClass() ~= "weapon_smg1" and wep:GetClass() ~= "weapon_shotgun") then
                    npc:CapabilitiesAdd(CAP_WEAPON_RANGE_ATTACK1)
                    npc:CapabilitiesAdd(CAP_MOVE_SHOOT)
                    npc:Give("weapon_smg1")
                    npc:SelectWeapon("weapon_smg1")
                end
                if IsValid(nearCop) then
                    npc:AddEntityRelationship(nearCop, D_HT, 99)
                    if npc:Visible(nearCop) then
                        anyActiveThreat = true
                        npc:UpdateEnemyMemory(nearCop, nearCop:GetPos())
                        npc:SetEnemy(nearCop)
                    end
                end
            end
        end

        -- 0c. CIVIL WAR ("Judgment Waiver"): ALL civilians instantly arm up & team up together against MCPD!
        local isCivilWar = MCPD_POLICE and MCPD_POLICE.IsCivilWarActive and MCPD_POLICE.IsCivilWarActive() or false
        if isCivilWar then
            if not npc._TBMG_CivilWarArmed or not IsValid(npc:GetActiveWeapon()) then
                TBMG_CIVS.ArmSingleForCivilWar(npc)
            end
            local curEn = npc:GetEnemy()
            local hasLiveVisibleCop = IsValid(curEn) and curEn:IsNPC() and curEn:Health() > 0
                and (curEn.IsMCPDUnit or curEn.IsMCPDMilitary or curEn:GetClass() == "npc_metropolice" or curEn:GetClass() == "npc_combine_s")
                and npc:Visible(curEn)
            if hasLiveVisibleCop then
                -- Let native HL2 rebel combat AI shoot, take cover, and strafe without schedule interruption!
                anyActiveThreat = true
            else
                local nearCop = FindNearestLivingMCPD(npcPos, 3200)
                if IsValid(nearCop) then
                    anyActiveThreat = true
                    npc:AddEntityRelationship(nearCop, D_HT, 99)
                    npc:UpdateEnemyMemory(nearCop, nearCop:GetPos())
                    if not IsValid(curEn) or (curEn:IsNPC() and curEn:Health() <= 0) or npc:Visible(nearCop) then
                        npc:SetEnemy(nearCop)
                    end
                    if not npc:Visible(nearCop) and now >= (state.nextCivilWarNudge or 0) and npc:GetPos():DistToSqr(nearCop:GetPos()) > (240 * 240) then
                        local cs = npc.GetCurrentSchedule and npc:GetCurrentSchedule() or -1
                        if cs == SCHED_IDLE_STAND or cs == SCHED_ALERT_STAND or cs == SCHED_IDLE_WANDER or cs == SCHED_NONE then
                            state.nextCivilWarNudge = now + 3.5
                            npc:SetLastPosition(nearCop:GetPos())
                            npc:SetSchedule(SCHED_FORCED_GO_RUN)
                        end
                    end
                end
            end
        -- 0c-alt. Normal Peacetime: ANY Wanted Civilian (regular / sketchy / dealer) pulls out a gun & shoots back at MCPD officers!
        elseif state.typeId ~= "rpg_gang" and state.typeId ~= "sketchy_gun_dealer" and state.typeId ~= "criminal" and npc:GetNWInt("MCPD_WantedStars", 0) >= 2 then
            local wep = npc:GetActiveWeapon()
            if not IsValid(wep) or (wep:GetClass() ~= "weapon_pistol" and wep:GetClass() ~= "weapon_smg1") then
                npc:CapabilitiesAdd(CAP_WEAPON_RANGE_ATTACK1)
                npc:CapabilitiesAdd(CAP_MOVE_SHOOT)
                npc:Give("weapon_pistol")
                npc:SelectWeapon("weapon_pistol")
            end
            local nearCop = FindNearestLivingMCPD(npcPos, 1400)
            if IsValid(nearCop) then
                npc:AddEntityRelationship(nearCop, D_HT, 99)
                if npc:Visible(nearCop) then
                    anyActiveThreat = true
                    npc:UpdateEnemyMemory(nearCop, nearCop:GetPos())
                    npc:SetEnemy(nearCop)
                end
            end
        end

        -- 0d. Calm Civilians automatically spot dangerous creatures & run over to uniformed MCPD officers to report them!
        local cvReportCreatures = GetConVar("tbmg_civ_report_creatures")
        if (not cvReportCreatures or cvReportCreatures:GetBool()) and not isCivilWar and not anyActiveThreat and not state.snitching and not state.reportingCreature
            and state.typeId ~= "rpg_gang" and state.typeId ~= "sketchy_gun_dealer" and state.typeId ~= "shop_sketchy" and state.typeId ~= "criminal"
            and npc:GetNWInt("MCPD_WantedStars", 0) < 2 and now >= (state.nextCreatureReport or 0)
        then
            state.nextCreatureReport = now + 3.0
            for _, ent in ipairs(ents.FindInSphere(npcPos, 920)) do
                if IsValid(ent) and not ent.IsDead then
                    local cName = CREATURE_CLASSES[ent:GetClass()]
                    if cName and (ent:GetClass() ~= "npc_barnacle" or ent:Health() > 0) and npc:Visible(ent) then
                        TriggerCreatureReport(npc, state, ent, cName)
                        break
                    end
                end
            end
        end

        -- 1. Regular Civilian / Rich Civilian / Normal Gun Dealer personal grudge memory
        if (state.typeId == "regular" or state.typeId == "rich_civilian" or state.typeId == "gun_dealer") and next(state.grudges) then
            for ply, g in pairs(state.grudges) do
                if not IsValid(ply) or not ply:Alive() then
                    state.grudges[ply] = nil
                else
                    local dist = npcPos:Distance(ply:GetPos())
                    local canSee = (dist <= 950) and npc:Visible(ply)
                    if canSee then
                        g.lastSeen = now
                        g.activelyHunting = true
                        anyActiveThreat = true
                        local wep = npc:GetActiveWeapon()
                        if not IsValid(wep) or wep:GetClass() ~= "weapon_pistol" then
                            npc:Give("weapon_pistol")
                            npc:SelectWeapon("weapon_pistol")
                        end
                        npc:AddEntityRelationship(ply, D_HT, 99)
                        npc:SetEnemy(ply)
                    elseif g.activelyHunting and (now - (g.lastSeen or now)) >= 14.0 then
                        g.activelyHunting = false
                        if npc:GetEnemy() == ply then
                            npc:SetEnemy(NULL)
                            npc:ClearSchedule()
                        end
                    elseif g.activelyHunting then
                        anyActiveThreat = true
                    end
                end
            end
        end

        -- 2. Casual personality behaviors when not fighting or snitching
        if not anyActiveThreat and not state.snitching then
            for _, ply in ipairs(player.GetAll()) do
                if IsValid(ply) and ply:Alive() and not state.grudges[ply] then
                    local d2 = npcPos:DistToSqr(ply:GetPos())

                    -- Friendly greeters randomly say "Hi!" when you walk nearby
                    local cvGreet = GetConVar("tbmg_civ_friendly_greetings")
                    if state.isGreeter and (not cvGreet or cvGreet:GetBool()) and d2 <= (220 * 220) and now >= (state.nextGreetTime or 0) and npc:Visible(ply) then
                        state.nextGreetTime = now + math.Rand(14.0, 26.0)
                        local ang = (ply:GetPos() - npcPos):Angle()
                        npc:SetAngles(Angle(0, ang.y, 0))
                        PlayCivVoice(npc, state, "greet")
                        break
                    end

                    -- Rare 5% chance to call MCPD for no reason (ONLY when enabled in Hold-C TBMG Settings!)
                    if state.typeId ~= "rpg_gang" and state.typeId ~= "sketchy_gun_dealer" and state.typeId ~= "criminal" and allowRandomCalls and d2 <= (420 * 420) and now >= (state.nextRandomCall or 0) and npc:Visible(ply) then
                        state.nextRandomCall = now + math.Rand(20.0, 35.0)
                        if math.random() < 0.05 then
                            TriggerSnitch(npc, state, ply, true)
                            break
                        end
                    end
                end
            end

            -- 2A. Civilians occasionally LINE UP in an unlimited single-file line at Hot Dog Stands
            --     (curves cleanly around walls like real life!), chat using HL2 citizen voice lines,
            --     buy 1 neat hot dog on the counter, & actually eat it cleanly!
            local doingErrand = false
            local canDoErrands = (not isCivilWar) and (not npc.TBMG_OpenCarry) and (state.typeId == "regular" or state.typeId == "rich_civilian" or state.typeId == "sketchy_money" or state.typeId == "construction_worker")
            local cvHotdogErrand = GetConVar("tbmg_civ_hotdog_errands")
            if canDoErrands and (not cvHotdogErrand or cvHotdogErrand:GetBool()) then
                local function GetOrCleanQueue(st)
                    st.CustomerQueue = st.CustomerQueue or {}
                    for i = #st.CustomerQueue, 1, -1 do
                        local qNpc = st.CustomerQueue[i]
                        local qSt  = ActiveCivilians[qNpc]
                        if not IsValid(qNpc) or qNpc:Health() <= 0 or not qSt or qSt.hotdogTargetStand ~= st or qSt.snitching or qSt.reportingCreature then
                            if qSt and IsValid(qSt.activeHotdog) then
                                qSt.activeHotdog:Remove()
                                qSt.activeHotdog = NULL
                            end
                            if qSt then qSt.eatingHotdog = false end
                            table.remove(st.CustomerQueue, i)
                        end
                    end
                    return st.CustomerQueue
                end

                if IsValid(state.hotdogTargetStand) then
                    local stand = state.hotdogTargetStand
                    if stand.HasActiveVendor and stand:HasActiveVendor() then
                        local q = GetOrCleanQueue(stand)
                        local mySlot = nil
                        for idx, qNpc in ipairs(q) do
                            if qNpc == npc then mySlot = idx break end
                        end
                        if not mySlot then
                            q[#q + 1] = npc
                            mySlot = #q
                        end

                        if mySlot then
                            doingErrand = true
                            -- Unlimited single-file line right in front of the Hot Dog Stand counter (curves cleanly along walls!)
                            local slotPos, facePos = GetCurvedQueueSlotPos(stand, Vector(0, 56, 0), Vector(0, 98, 0), mySlot, 42)
                            local dist2 = npcPos:DistToSqr(slotPos)

                            if state.eatingHotdog then
                                -- Hold position facing the counter while eating their hot dog
                                npc:StopMoving()
                                npc:SetAngles(Angle(0, (stand:GetPos() - npcPos):Angle().y, 0))
                            elseif mySlot == 1 and dist2 <= (74 * 74) then
                                npc:StopMoving()
                                npc:SetAngles(Angle(0, (stand:GetPos() - npcPos):Angle().y, 0))
                                state.eatingHotdog = true

                                -- Serve 1 neat hot dog squarely on the counter (frozen so it NEVER bounces/falls on the ground!)
                                local dog = ents.Create("ent_tbmg_hotdog")
                                if IsValid(dog) then
                                    dog:SetPos(stand:LocalToWorld(Vector(0, 2, 47.4)))
                                    dog:SetAngles(Angle(0, stand:GetAngles().y + 90, 0))
                                    dog:Spawn()
                                    dog:Activate()
                                    dog:SetMoveType(MOVETYPE_NONE)
                                    dog:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
                                    local phys = dog:GetPhysicsObject()
                                    if IsValid(phys) then phys:EnableMotion(false) end
                                    state.activeHotdog = dog
                                end

                                stand:EmitSound("items/ammo_pickup.wav", 72, 114, 0.72, CHAN_ITEM)
                                stand:EmitSound("buttons/button14.wav", 68, 122, 0.60, CHAN_AUTO)
                                PlayCivVoice(npc, state, "sketchy_win")

                                -- Step 1 (0.85s): Civilian picks up the hot dog and takes a bite!
                                timer.Simple(0.85, function()
                                    if not IsValid(npc) or npc:Health() <= 0 or ActiveCivilians[npc] ~= state then
                                        if IsValid(dog) then dog:Remove() end
                                        return
                                    end
                                    if IsValid(dog) then
                                        dog:SetPos(npc:GetPos() + Vector(0, 0, 50) + npc:GetForward() * 14)
                                    end
                                    npc:EmitSound("npc/barnacle/barnacle_crunch2.wav", 70, math.random(108, 122), 0.75, CHAN_AUTO)
                                end)

                                -- Step 2 (1.85s): Civilian finishes eating the hot dog cleanly, heals, & steps out of line!
                                timer.Simple(1.85, function()
                                    if IsValid(dog) then dog:Remove() end
                                    if ActiveCivilians[npc] ~= state then return end
                                    state.activeHotdog = NULL
                                    state.eatingHotdog = false
                                    if IsValid(npc) and npc:Health() > 0 then
                                        npc:EmitSound("npc/barnacle/barnacle_gulp2.wav", 70, math.random(106, 118), 0.72, CHAN_AUTO)
                                        npc:SetHealth(math.min(npc:GetMaxHealth() or 100, npc:Health() + 25))
                                    end
                                    if IsValid(stand) and stand.CustomerQueue then
                                        for idx = #stand.CustomerQueue, 1, -1 do
                                            if stand.CustomerQueue[idx] == npc then
                                                table.remove(stand.CustomerQueue, idx)
                                            end
                                        end
                                    end
                                    state.hotdogTargetStand = NULL
                                    state.nextHotdogCraving = CurTime() + math.Rand(75.0, 140.0)
                                end)
                            elseif dist2 <= (34 * 34) then
                                -- Waiting patiently in single-file line -> face the person ahead of them & speak classic HL2 lines
                                npc:StopMoving()
                                npc:SetAngles(Angle(0, (facePos - npcPos):Angle().y, 0))
                                if now >= (state.nextQueueChatter or 0) then
                                    state.nextQueueChatter = now + math.Rand(7.5, 14.5)
                                    PlayCivVoice(npc, state, "hotdog_queue")
                                end
                            else
                                npc:SetLastPosition(slotPos)
                                npc:SetSchedule(SCHED_FORCED_GO)
                            end
                        end
                    else
                        if IsValid(state.activeHotdog) then state.activeHotdog:Remove() state.activeHotdog = NULL end
                        state.eatingHotdog = false
                        state.hotdogTargetStand = NULL
                    end
                elseif now >= (state.nextHotdogCraving or 0) and not IsValid(state.atmTarget) then
                    -- Normal, relaxed 25% chance to feel like grabbing a hot dog so everyone doesn't swarm the stand!
                    if math.random() >= 0.25 then
                        state.nextHotdogCraving = now + math.Rand(35.0, 75.0)
                    else
                        local bestStand, bestD2 = nil, 1600 * 1600
                        for _, st in ipairs(ents.FindByClass("ent_tbmg_hotdog_stand")) do
                            if IsValid(st) and st.HasActiveVendor and st:HasActiveVendor() then
                                local d2 = npcPos:DistToSqr(st:GetPos())
                                if d2 < bestD2 then bestD2 = d2 bestStand = st end
                            end
                        end
                        if IsValid(bestStand) then
                            local q = GetOrCleanQueue(bestStand)
                            q[#q + 1] = npc
                            state.hotdogTargetStand = bestStand
                            state.nextQueueChatter  = now + math.Rand(2.5, 6.5)
                            doingErrand = true
                            local slotPos = GetCurvedQueueSlotPos(bestStand, Vector(0, 56, 0), Vector(0, 98, 0), #q, 42)
                            npc:SetLastPosition(slotPos)
                            npc:SetSchedule(SCHED_FORCED_GO)
                        else
                            state.nextHotdogCraving = now + math.Rand(30.0, 60.0)
                        end
                    end
                end
            end

            -- 2B. Civilians & Rich Civilians RARELY buy or sell (50/50) Bitcoin (TBMG Coin) at ATMs or via mobile phone!
            --     • Unlimited single-file ATM line behind each other that curves smoothly along walls like real life!
            --     • Rich Civilian has a 50/50 chance each cycle to trade $1,000,000,000,000 ($1 Trillion)!
            --     • Regular Civilians have a rare 25% chance each cycle to trade ($500-$18,000, 8% chance of $1 Trillion whale!).
            local cvBtcTrades = GetConVar("tbmg_civ_bitcoin_trades")
            if canDoErrands and (not cvBtcTrades or cvBtcTrades:GetBool()) and not doingErrand and TBMG_BANK and TBMG_BANK.RecordCivilianBitcoinDeposit then
                local function GetOrCleanATMQueue(atm)
                    atm.CustomerQueue = atm.CustomerQueue or {}
                    for i = #atm.CustomerQueue, 1, -1 do
                        local qNpc = atm.CustomerQueue[i]
                        local qSt  = ActiveCivilians[qNpc]
                        if not IsValid(qNpc) or qNpc:Health() <= 0 or not qSt or qSt.atmTarget ~= atm or qSt.snitching or qSt.reportingCreature then
                            if qSt then qSt.usingATM = false end
                            table.remove(atm.CustomerQueue, i)
                        end
                    end
                    return atm.CustomerQueue
                end

                local function ExecuteCivBitcoinTrade(viaATM, atmEnt)
                    local isRichCiv  = (state.typeId == "rich_civilian")
                    local isTrillion = isRichCiv or (math.random() < 0.08)
                    local depAmt     = isTrillion and 1000000000000 or math.random(500, 18000)
                    local label      = isRichCiv and "Rich Civilian" or (npc.PrintName or "Civilian")
                    if viaATM and IsValid(atmEnt) then
                        atmEnt:EmitSound("buttons/button14.wav", 74, 126, 0.72, CHAN_AUTO)
                    else
                        if TBMG_SYNC then TBMG_SYNC.SetFlag(npc, TBMG_SYNC.F_BRICK_PHONE, true) end
                        npc:EmitSound("buttons/button14.wav", 68, 124, 0.62, CHAN_ITEM)
                        timer.Simple(2.2, function()
                            if IsValid(npc) and ActiveCivilians[npc] == state and not state.snitching and not state.reportingCreature then
                                if TBMG_SYNC then TBMG_SYNC.SetFlag(npc, TBMG_SYNC.F_BRICK_PHONE, false) end
                            end
                        end)
                    end
                    -- 50/50 chance to either BUY (deposit) or SELL (cash out) Bitcoin!
                    if math.random() < 0.50 and TBMG_BANK.RecordCivilianBitcoinWithdraw then
                        TBMG_BANK.RecordCivilianBitcoinWithdraw(label, depAmt, isRichCiv)
                    else
                        TBMG_BANK.RecordCivilianBitcoinDeposit(label, depAmt, isRichCiv)
                    end
                end

                if IsValid(state.atmTarget) then
                    local atm = state.atmTarget
                    local q = GetOrCleanATMQueue(atm)
                    local mySlot = nil
                    for idx, qNpc in ipairs(q) do
                        if qNpc == npc then mySlot = idx break end
                    end
                    if not mySlot then
                        q[#q + 1] = npc
                        mySlot = #q
                    end

                    doingErrand = true
                    -- Unlimited single-file line right in front of the ATM screen (curves smoothly along walls!)
                    local slotPos, facePos = GetCurvedQueueSlotPos(atm, Vector(42, 0, 0), Vector(84, 0, 0), mySlot, 42)
                    local dist2 = npcPos:DistToSqr(slotPos)

                    if state.usingATM then
                        npc:StopMoving()
                        npc:SetAngles(Angle(0, (atm:GetPos() - npcPos):Angle().y, 0))
                    elseif mySlot == 1 and dist2 <= (74 * 74) then
                        npc:StopMoving()
                        npc:SetAngles(Angle(0, (atm:GetPos() - npcPos):Angle().y, 0))
                        state.usingATM = true
                        atm:EmitSound("buttons/button15.wav", 68, 118, 0.58, CHAN_AUTO)

                        -- Pause briefly at the ATM screen while making the Bitcoin trade, then step out of line!
                        timer.Simple(1.5, function()
                            if ActiveCivilians[npc] ~= state then return end
                            state.usingATM = false
                            if IsValid(npc) and npc:Health() > 0 then
                                ExecuteCivBitcoinTrade(true, atm)
                            end
                            if IsValid(atm) and atm.CustomerQueue then
                                for idx = #atm.CustomerQueue, 1, -1 do
                                    if atm.CustomerQueue[idx] == npc then
                                        table.remove(atm.CustomerQueue, idx)
                                    end
                                end
                            end
                            local isRichCiv = (state.typeId == "rich_civilian")
                            state.atmTarget = NULL
                            state.nextBitcoinDeposit = CurTime() + (isRichCiv and math.Rand(65.0, 115.0) or math.Rand(90.0, 150.0))
                        end)
                    elseif dist2 <= (34 * 34) then
                        -- Waiting patiently in single-file line -> face the person right in front of them!
                        npc:StopMoving()
                        npc:SetAngles(Angle(0, (facePos - npcPos):Angle().y, 0))
                    else
                        npc:SetLastPosition(slotPos)
                        npc:SetSchedule(SCHED_FORCED_GO)
                    end
                elseif now >= (state.nextBitcoinDeposit or 0) then
                    local isRichCiv = (state.typeId == "rich_civilian")
                    local investChance = isRichCiv and 0.50 or 0.25
                    if math.random() >= investChance then
                        state.nextBitcoinDeposit = now + (isRichCiv and math.Rand(40.0, 75.0) or math.Rand(55.0, 105.0))
                    else
                        local bestATM, bestD2 = nil, 1600 * 1600
                        for _, atm in ipairs(ents.FindByClass("ent_tbmg_atm")) do
                            if IsValid(atm) then
                                local d2 = npcPos:DistToSqr(atm:GetPos())
                                if d2 < bestD2 then bestD2 = d2 bestATM = atm end
                            end
                        end
                        if IsValid(bestATM) then
                            local q = GetOrCleanATMQueue(bestATM)
                            q[#q + 1] = npc
                            state.atmTarget = bestATM
                            doingErrand = true
                            local slotPos = GetCurvedQueueSlotPos(bestATM, Vector(42, 0, 0), Vector(84, 0, 0), #q, 42)
                            npc:SetLastPosition(slotPos)
                            npc:SetSchedule(SCHED_FORCED_GO)
                        else
                            -- No ATM placed nearby -> buy/sell Bitcoin right from their mobile phone!
                            ExecuteCivBitcoinTrade(false, NULL)
                            state.nextBitcoinDeposit = now + (isRichCiv and math.Rand(65.0, 115.0) or math.Rand(90.0, 150.0))
                        end
                    end
                end
            end

            -- Shopkeepers with a dedicated building stay behind their counter facing customers!
            if IsValid(npc.TBMG_ShopBuilding) and state.shopStandPos then
                if not IsValid(npc:GetEnemy()) then
                    if npc:GetPos():DistToSqr(state.shopStandPos) > (34 * 34) then
                        npc:SetLastPosition(state.shopStandPos)
                        npc:SetSchedule(SCHED_FORCED_GO)
                    else
                        npc:StopMoving()
                        npc:SetAngles(Angle(0, state.shopFaceYaw or npc:GetAngles().y, 0))
                    end
                end
            -- Casual wandering (skip if Construction Worker is actively working on a building, Criminal is sneaking, or running an errand!)
            elseif not doingErrand and not npc.TBMG_OpenCarry and state.typeId ~= "construction_worker" and state.typeId ~= "criminal" and now >= (state.nextPatrol or 0) then
                state.nextPatrol = now + math.Rand(7, 14)
                local off = Vector(math.Rand(-180, 180), math.Rand(-180, 180), 0)
                npc:SetLastPosition(state.homePos + off)
                npc:SetSchedule(SCHED_FORCED_GO)
            end
        end
    end
end)

-- ============================================================================
-- CRIMINAL CIVILIAN AI (RESISTANCE OUTFIT + CROWBAR + CROUCH-SNEAK PICKPOCKET
-- $15 FROM BEHIND + RANDOM CRIMES LIKE SHOOTING POLICE + POLICE WITNESS FIRE!)
-- ============================================================================

local function FindWitnessingMCPDOfficers(originPos, criminalNpc, victimEnt, maxDist)
    local maxD2 = (maxDist or 1400) * (maxDist or 1400)
    local seen = {}
    local function ScanClass(cls)
        for _, cop in ipairs(ents.FindByClass(cls)) do
            if IsValid(cop) and cop ~= criminalNpc and cop:Health() > 0
                and (cop.IsMCPDUnit or cop.IsMCPDMilitary)
                and not cop.MCPD_IsPrisonGuard
            then
                if cop:GetPos():DistToSqr(originPos) <= maxD2 then
                    if cop:Visible(criminalNpc) or (IsValid(victimEnt) and cop:Visible(victimEnt)) then
                        seen[#seen + 1] = cop
                    end
                end
            end
        end
    end
    ScanClass("npc_metropolice")
    ScanClass("npc_combine_s")
    ScanClass("npc_citizen") -- Catches Undercover MCPD Officers too!
    return seen
end

local function EnsureCriminalCrowbar(npc, state)
    local wep = npc:GetActiveWeapon()
    if IsValid(wep) then wep:Remove() end
    if TBMG_SYNC then TBMG_SYNC.SetFlag(npc, TBMG_SYNC.F_CROWBAR, true) end
end

local function EnsureCriminalGun(npc, state, preferSMG)
    state.sneaking = false
    if TBMG_SYNC then TBMG_SYNC.SetFlag(npc, TBMG_SYNC.F_CROWBAR, false) end
    local wep = npc:GetActiveWeapon()
    local curCls = IsValid(wep) and wep:GetClass() or ""
    if curCls ~= "weapon_pistol" and curCls ~= "weapon_smg1" then
        local gun = preferSMG and "weapon_smg1" or "weapon_pistol"
        npc:CapabilitiesAdd(CAP_WEAPON_RANGE_ATTACK1)
        npc:CapabilitiesAdd(CAP_MOVE_SHOOT)
        npc:Give(gun)
        npc:SelectWeapon(gun)
        npc:SetCurrentWeaponProficiency(WEAPON_PROFICIENCY_GOOD)
    end
end

local function AlertPoliceToCriminal(crimNpc, state, witnesses, stars, caption, notifyPly, plyMsg)
    if MCPD_POLICE and MCPD_POLICE.ForceNPCStars then
        MCPD_POLICE.ForceNPCStars(crimNpc, stars or 2, caption)
    end
    EnsureCriminalGun(crimNpc, state, (stars or 2) >= 3)
    local nearestCop, bestD2 = nil, math.huge
    for _, cop in ipairs(witnesses or {}) do
        if IsValid(cop) and cop:Health() > 0 then
            cop:AddEntityRelationship(crimNpc, D_HT, 99)
            cop:UpdateEnemyMemory(crimNpc, crimNpc:GetPos())
            cop:SetEnemy(crimNpc)
            crimNpc:AddEntityRelationship(cop, D_HT, 99)
            crimNpc:UpdateEnemyMemory(cop, cop:GetPos())
            local d2 = cop:GetPos():DistToSqr(crimNpc:GetPos())
            if d2 < bestD2 then bestD2 = d2 nearestCop = cop end
        end
    end
    if IsValid(nearestCop) then
        crimNpc:SetEnemy(nearestCop)
    end
    if IsValid(notifyPly) and plyMsg and TBMG_NotifyEvent then
        TBMG_NotifyEvent(notifyPly, plyMsg)
    end
end

local nextCrimAnimTick = 0
hook.Add("Think", "TBMGCiv_CriminalFastThink", function()
    if not next(ActiveCriminals) then return end
    local now = CurTime()
    if now < nextCrimAnimTick then return end
    nextCrimAnimTick = now + 0.10

    local cvAI = GetConVar("ai_disabled")
    if cvAI and cvAI:GetBool() then return end

    local isCivilWar  = MCPD_POLICE and MCPD_POLICE.IsCivilWarActive and MCPD_POLICE.IsCivilWarActive() or false
    local ignorePlys  = TBMG_IgnorePlayers and TBMG_IgnorePlayers() or false

    for npc, state in pairs(ActiveCriminals) do
        if not IsValid(npc) or npc:Health() <= 0 or ActiveCivilians[npc] ~= state then
            ActiveCriminals[npc] = nil
            continue
        end

        -- 1. Fast 0.10s Crouch-Sneak Animation Keeper (overrides TASK_WALK_PATH resetting to upright ACT_WALK!)
        if state.sneaking and not isCivilWar then
            if npc:IsMoving() then
                local wantAct = state.sneakFast and ACT_RUN_CROUCH or ACT_WALK_CROUCH
                if npc:SelectWeightedSequence(wantAct) == -1 then
                    wantAct = ACT_WALK_CROUCH
                end
                if npc:GetMovementActivity() ~= wantAct then
                    npc:SetMovementActivity(wantAct)
                end
            else
                if npc:SelectWeightedSequence(ACT_CROUCHIDLE) ~= -1 and npc:GetIdealActivity() ~= ACT_CROUCHIDLE then
                    npc:SetIdealActivity(ACT_CROUCHIDLE)
                end
            end
        end

        -- 2. Crisp 0.35s Criminal Brain (Sneak-Behind $15 Pickpocket, Police-Witness Shootout, & Random Crimes!)
        if now < (state.nextBrainTick or 0) then continue end
        state.nextBrainTick = now + 0.35

        if isCivilWar then
            state.sneaking = false
            if TBMG_SYNC then TBMG_SYNC.SetFlag(npc, TBMG_SYNC.F_CROWBAR, false) end
            continue
        end

        local npcPos  = npc:GetPos()
        local myStars = npc:GetNWInt("MCPD_WantedStars", 0) or 0
        local curEn   = npc:GetEnemy()
        local hasLiveEnemy = IsValid(curEn) and ((curEn:IsPlayer() and curEn:Alive()) or (curEn:IsNPC() and curEn:Health() > 0))

        -- 0. If an On-Duty MCPD Player spots this Criminal nearby, PANIC & FLEE instead of pickpocketing them!
        if not ignorePlys then
            local nearCopPly = nil
            for _, ply in ipairs(player.GetAll()) do
                if IsValid(ply) and ply:Alive() and ply:GetNWBool("MCPD_PlayerOnDuty", false) then
                    if ply:GetPos():DistToSqr(npcPos) <= (820 * 820) and npc:Visible(ply) then
                        nearCopPly = ply
                        break
                    end
                end
            end
            if IsValid(nearCopPly) then
                state.sneaking = false
                npc:AddEntityRelationship(nearCopPly, D_FR, 99)
                local away = (npcPos - nearCopPly:GetPos())
                away.z = 0
                if away:LengthSqr() > 4 then away:Normalize() else away = Vector(1, 0, 0) end
                npc:SetLastPosition(npcPos + away * 540)
                npc:SetSchedule(SCHED_FORCED_GO_RUN)
                continue
            end
        end

        -- A. Wanted by Police or Actively Fighting -> Pull gun & shoot back!
        if myStars >= 2 or hasLiveEnemy then
            EnsureCriminalGun(npc, state, myStars >= 3)
            if not hasLiveEnemy then
                local nearCop = FindNearestLivingMCPD(npcPos, 1500)
                if IsValid(nearCop) then
                    npc:AddEntityRelationship(nearCop, D_HT, 99)
                    npc:UpdateEnemyMemory(nearCop, nearCop:GetPos())
                    if npc:Visible(nearCop) then
                        npc:SetEnemy(nearCop)
                    end
                end
            end
            continue
        end

        -- B. Post-Steal Sprint Getaway (runs away after pickpocketing $15!)
        if now < (state.fleeAfterStealUntil or 0) then
            state.sneaking = false
            EnsureCriminalCrowbar(npc, state)
            if now >= (state.nextSneakPath or 0) then
                state.nextSneakPath = now + 1.0
                local fromPos = state.fleeFromPos or (npcPos - npc:GetForward() * 64)
                local away = npcPos - fromPos
                away.z = 0
                if away:LengthSqr() > 4 then away:Normalize() else away = -npc:GetForward() end
                npc:SetLastPosition(npcPos + away * 380)
                npc:SetSchedule(SCHED_FORCED_GO_RUN)
            end
            continue
        end

        -- C. Periodic Random Crimes (Shooting at Police OR Crowbar-Mugging a Civilian!)
        local cvCrimCrimes = GetConVar("tbmg_crim_random_crimes")
        if (not cvCrimCrimes or cvCrimCrimes:GetBool()) and now >= (state.nextRandomCrime or 0) then
            state.nextRandomCrime = now + math.Rand(16.0, 30.0)
            local nearCop = FindNearestLivingMCPD(npcPos, 1350)
            if IsValid(nearCop) and (npc:Visible(nearCop) or npcPos:DistToSqr(nearCop:GetPos()) <= (850 * 850)) and math.random() < 0.72 then
                -- Random Crime #1: Pull a gun and open fire on MCPD Police!
                EnsureCriminalGun(npc, state, math.random() < 0.45)
                PlayCivVoice(npc, state, "gang_battle")
                local aimYaw = (nearCop:GetPos() - npcPos):Angle().y
                npc:SetAngles(Angle(0, aimYaw, 0))
                npc:AddEntityRelationship(nearCop, D_HT, 99)
                npc:UpdateEnemyMemory(nearCop, nearCop:GetPos())
                npc:SetEnemy(nearCop)
                npc:SetSchedule(SCHED_RANGE_ATTACK1)

                local witnesses = FindWitnessingMCPDOfficers(npcPos, npc, nearCop, 1600)
                if #witnesses == 0 then witnesses = { nearCop } end
                AlertPoliceToCriminal(npc, state, witnesses, 3, "Overwatch: Code 3 — Criminal opened fire on MCPD officers!")

                for _, ply in ipairs(player.GetAll()) do
                    if IsValid(ply) and ply:Alive() and ply:GetPos():DistToSqr(npcPos) <= (1500 * 1500) and TBMG_NotifyEvent then
                        TBMG_NotifyEvent(ply, "[Criminal] A Criminal pulled a weapon and started shooting at MCPD police!")
                    end
                end
                continue
            else
                -- Random Crime #2: Mug a nearby innocent civilian with the crowbar!
                local bestVictim, bestVD2 = nil, 650 * 650
                for otherNpc, oState in pairs(ActiveCivilians) do
                    if IsValid(otherNpc) and otherNpc ~= npc and otherNpc:Health() > 0
                        and (oState.typeId == "regular" or oState.typeId == "rich_civilian" or oState.typeId == "sketchy_money")
                    then
                        local vd2 = npcPos:DistToSqr(otherNpc:GetPos())
                        if vd2 < bestVD2 and npc:Visible(otherNpc) then
                            bestVD2 = vd2
                            bestVictim = otherNpc
                        end
                    end
                end
                if IsValid(bestVictim) and math.random() < 0.50 then
                    if bestVD2 <= (110 * 110) then
                        EnsureCriminalCrowbar(npc, state)
                        npc:SetAngles(Angle(0, (bestVictim:GetPos() - npcPos):Angle().y, 0))
                        npc:EmitSound("weapons/crowbar/crowbar_impact1.wav", 84, math.random(95, 108), 0.9, CHAN_WEAPON)
                        npc:EmitSound("items/ammo_pickup.wav", 74, 118, 0.8, CHAN_ITEM)
                        local dmg = DamageInfo()
                        dmg:SetDamage(14)
                        dmg:SetDamageType(DMG_CLUB)
                        dmg:SetAttacker(npc)
                        dmg:SetInflictor(npc)
                        bestVictim:TakeDamageInfo(dmg)

                        local witnesses = FindWitnessingMCPDOfficers(npcPos, npc, bestVictim, 1400)
                        if #witnesses > 0 then
                            AlertPoliceToCriminal(npc, state, witnesses, 2, "Overwatch: Code 2 — Criminal caught mugging a civilian!")
                        else
                            state.fleeAfterStealUntil = now + 4.0
                            state.fleeFromPos = bestVictim:GetPos()
                        end
                        continue
                    end
                end
            end
        end

        -- D. Core Behavior: Hold Crowbar & Crouch-Sneak Up Behind a Player to Steal Cash!
        EnsureCriminalCrowbar(npc, state)

        local cvCrimRob = GetConVar("tbmg_crim_rob_players")
        local canRobPlayers = (not cvCrimRob) or cvCrimRob:GetBool()
        local targetPly, bestPD2 = nil, 1250 * 1250
        if canRobPlayers and not ignorePlys then
            for _, ply in ipairs(player.GetAll()) do
                if IsValid(ply) and ply:Alive() and not ply:GetNWBool("MCPD_InPrison", false) then
                    local d2 = npcPos:DistToSqr(ply:GetPos())
                    if d2 < bestPD2 then
                        bestPD2 = d2
                        targetPly = ply
                    end
                end
            end
        end

        if IsValid(targetPly) then
            local plyPos   = targetPly:GetPos()
            local plyFwd   = Angle(0, targetPly:EyeAngles().y, 0):Forward()
            local plyRight = Angle(0, targetPly:EyeAngles().y, 0):Right()
            local toCrim   = npcPos - plyPos
            toCrim.z       = 0
            local dist     = toCrim:Length()
            local toCrimDir = (dist > 1) and (toCrim / dist) or -plyFwd
            local facingDot = toCrimDir:Dot(plyFwd) -- +1 = directly in front of player's eyes, -1 = directly behind player's back!

            -- Pickpocket Trigger ($15 theft once crouched right behind the player!)
            if dist <= 78 and (facingDot <= 0.30 or dist <= 56) and now >= (state.nextStealTime or 0) then
                state.nextStealTime = now + math.Rand(15.0, 24.0)
                local cvStealAmt = GetConVar("tbmg_crim_steal_amount")
                local stealAmt   = math.Clamp(cvStealAmt and cvStealAmt:GetInt() or 15, 1, 500)
                local curCash = targetPly.MCPD_Cash
                if curCash == nil then curCash = targetPly:GetNWInt("MCPD_Cash", 0) end
                local stolen = math.min(stealAmt, math.max(0, curCash))
                if stolen > 0 then
                    if MCPD_POLICE and MCPD_POLICE.AddPlayerCash then
                        MCPD_POLICE.AddPlayerCash(targetPly, -stolen)
                    else
                        targetPly.MCPD_Cash = math.max(0, curCash - stolen)
                        targetPly:SetNWInt("MCPD_Cash", targetPly.MCPD_Cash)
                    end
                    state.stolenByPly[targetPly] = (state.stolenByPly[targetPly] or 0) + stolen
                end

                -- Mark legal self-defense so killing the pickpocket never gets the player wanted!
                npc.MCPD_AttackedPlayers = npc.MCPD_AttackedPlayers or {}
                npc.MCPD_AttackedPlayers[targetPly] = now + 60.0

                npc:EmitSound("items/ammo_pickup.wav", 80, 118, 0.9, CHAN_ITEM)
                npc:EmitSound("physics/cardboard/cardboard_box_impact_soft2.wav", 72, 115, 0.75, CHAN_AUTO)
                PlayCivVoice(npc, state, "sketchy_win")

                if TBMG_NotifyMoney then
                    if stolen > 0 then
                        TBMG_NotifyMoney(targetPly, "[Criminal] A sneaky Criminal crept up behind you and stole $" .. stolen .. "! (Cash: $" .. string.Comma(targetPly:GetNWInt("MCPD_Cash", 0)) .. ")")
                    else
                        TBMG_NotifyMoney(targetPly, "[Criminal] A sneaky Criminal crept up behind you to steal $" .. stealAmt .. ", but your pockets were empty!")
                    end
                end

                -- POLICE WITNESS CHECK: If ANY MCPD officer sees the Criminal stealing from you, they IMMEDIATELY start shooting at the Criminal!
                local cvPolStop = GetConVar("mcpd_police_stop_criminals")
                local witnesses = (not cvPolStop or cvPolStop:GetBool()) and FindWitnessingMCPDOfficers(npcPos, npc, targetPly, 1400) or {}
                if #witnesses > 0 then
                    AlertPoliceToCriminal(
                        npc, state, witnesses, 2,
                        "Overwatch: Code 2 — Criminal caught stealing from a citizen! Engaging suspect!",
                        targetPly,
                        "[MCPD] Police saw the Criminal stealing money from you and opened fire!"
                    )
                else
                    -- If no cop directly saw it, check if a civilian witnessed the theft and reports the Criminal!
                    local cvAssault = GetConVar("tbmg_civ_report_assault")
                    if not cvAssault or cvAssault:GetBool() then
                        local civWit, civState = FindWitnessCivilian(npcPos, npc, npc, 850)
                        if IsValid(civWit) and civState then
                            TriggerSnitch(civWit, civState, npc, false, "Pickpocketing a citizen in broad daylight!", 2, true)
                        end
                    end
                    -- Bolt away after pickpocketing!
                    state.fleeAfterStealUntil = now + 4.5
                    state.fleeFromPos = plyPos
                    state.sneaking = false
                    local away = (npcPos - plyPos)
                    away.z = 0
                    if away:LengthSqr() > 4 then away:Normalize() else away = -plyFwd end
                    npc:SetLastPosition(npcPos + away * 380)
                    npc:SetSchedule(SCHED_FORCED_GO_RUN)
                end
                continue
            end

            -- Otherwise: Crouch-sneak toward the blind spot directly behind the player's back!
            local goalPos
            if facingDot > 0.35 and dist < 340 then
                -- Player is looking right at them -> flank around their side to get behind their back!
                goalPos = plyPos + plyRight * (state.flankSide or 1) * 115 - plyFwd * 75
            else
                goalPos = plyPos - plyFwd * 44
            end

            state.sneaking  = true
            state.sneakFast = (dist > 230)

            local movedGoal = (not state.lastSneakGoal) or (state.lastSneakGoal:DistToSqr(goalPos) > (34 * 34))
            if movedGoal or now >= (state.nextSneakPath or 0) or not npc:IsMoving() then
                state.nextSneakPath = now + 0.70
                state.lastSneakGoal = goalPos
                npc:SetLastPosition(goalPos)
                npc:SetSchedule(SCHED_FORCED_GO)
                local wantAct = state.sneakFast and ACT_RUN_CROUCH or ACT_WALK_CROUCH
                if npc:SelectWeightedSequence(wantAct) == -1 then wantAct = ACT_WALK_CROUCH end
                npc:SetMovementActivity(wantAct)
            end
        else
            -- No player nearby: prowl around crouched holding the crowbar!
            state.sneaking  = true
            state.sneakFast = false
            if now >= (state.nextPatrol or 0) then
                state.nextPatrol = now + math.Rand(5.0, 10.0)
                local off = Vector(math.Rand(-220, 220), math.Rand(-220, 220), 0)
                npc:SetLastPosition(state.homePos + off)
                npc:SetSchedule(SCHED_FORCED_GO)
                npc:SetMovementActivity(ACT_WALK_CROUCH)
            end
        end
    end
end)

-- ============================================================================
-- CIVIL WAR ("JUDGMENT WAIVER") ARMED CIVILIAN COALITION HELPERS
-- ============================================================================

local CIVIL_WAR_WEAPONS = {
    "weapon_smg1",
    "weapon_pistol",
    "weapon_shotgun",
    "weapon_ar2",
    "weapon_357",
}

local function IsValidCivilianRebel(ent)
    if not IsValid(ent) or not ent:IsNPC() or ent:Health() <= 0 then return false end
    if ent.IsMCPDUnit or ent.IsMCPDMilitary or ent.MCPD_IsPrisonGuard then return false end
    if ActiveCivilians[ent] then return true end
    local cls = ent:GetClass()
    return cls == "npc_citizen" or cls == "npc_alyx" or cls == "npc_barney"
end

function TBMG_CIVS.ArmSingleForCivilWar(npc)
    if not IsValidCivilianRebel(npc) then return false end

    local state = ActiveCivilians[npc]
    if state then
        state.snitching = false
        state.reportingCreature = false
        if state.typeId == "criminal" then
            state.sneaking = false
            if TBMG_SYNC then TBMG_SYNC.SetFlag(npc, TBMG_SYNC.F_CROWBAR, false) end
        end
    end

    if not npc._TBMG_CivilWarArmed then
        local curWep = npc:GetActiveWeapon()
        npc._TBMG_PreCivilWarWep = IsValid(curWep) and curWep:GetClass() or ""
        npc._TBMG_CivilWarArmed  = true

        -- Give a real firearm automatically without warning (unless already carrying an RPG/heavy gun!)
        local hasGun = IsValid(curWep) and (
            curWep:GetClass() == "weapon_rpg" or curWep:GetClass() == "weapon_smg1"
            or curWep:GetClass() == "weapon_shotgun" or curWep:GetClass() == "weapon_ar2"
            or curWep:GetClass() == "weapon_pistol" or curWep:GetClass() == "weapon_357"
            or curWep:GetClass() == "weapon_annabelle"
        )
        if not hasGun then
            npc:CapabilitiesAdd(CAP_WEAPON_RANGE_ATTACK1)
            npc:CapabilitiesAdd(CAP_MOVE_SHOOT)
            local pick = CIVIL_WAR_WEAPONS[math.random(1, #CIVIL_WAR_WEAPONS)]
            npc:Give(pick)
            npc:SelectWeapon(pick)
        end
        npc:SetCurrentWeaponProficiency(WEAPON_PROFICIENCY_GOOD)
        npc:SetKeyValue("SquadName", "tbmg_civil_war_rebels")
    else
        -- Ensure weapon stays equipped if dropped/stripped
        local curWep = npc:GetActiveWeapon()
        if not IsValid(curWep) then
            npc:CapabilitiesAdd(CAP_WEAPON_RANGE_ATTACK1)
            npc:CapabilitiesAdd(CAP_MOVE_SHOOT)
            local pick = CIVIL_WAR_WEAPONS[math.random(1, #CIVIL_WAR_WEAPONS)]
            npc:Give(pick)
            npc:SelectWeapon(pick)
        end
    end

    -- Fast O(1) class-level relationships so ALL civilians team up together against MCPD with zero O(N^2) lag!
    npc:AddRelationship("npc_metropolice D_HT 99")
    npc:AddRelationship("npc_combine_s D_HT 99")
    npc:AddRelationship("npc_citizen D_LI 95")
    npc:AddRelationship("npc_alyx D_LI 95")
    npc:AddRelationship("npc_barney D_LI 95")
    for _, ply in ipairs(player.GetAll()) do
        if IsValid(ply) and npc:Disposition(ply) ~= D_HT then
            npc:AddEntityRelationship(ply, D_LI, 90)
        end
    end
    -- Update memory of existing active MCPD units (fast table lookup, NOT ents.GetAll()!)
    if MCPD_POLICE and MCPD_POLICE.GetActiveMCPDTable then
        for cop, _ in pairs(MCPD_POLICE.GetActiveMCPDTable()) do
            if IsValid(cop) and cop:Health() > 0 then
                npc:AddEntityRelationship(cop, D_HT, 99)
                npc:UpdateEnemyMemory(cop, cop:GetPos())
            end
        end
    end

    return true
end

function TBMG_CIVS.ArmAllForCivilWar()
    local armedCount = 0
    for _, ent in ipairs(ents.GetAll()) do
        if IsValidCivilianRebel(ent) then
            if TBMG_CIVS.ArmSingleForCivilWar(ent) then
                armedCount = armedCount + 1
                local nearCop = FindNearestLivingMCPD(ent:GetPos(), 3200)
                if IsValid(nearCop) then
                    ent:SetEnemy(nearCop)
                end
            end
        end
    end
    return armedCount
end

function TBMG_CIVS.RestoreFromCivilWar()
    for _, ent in ipairs(ents.GetAll()) do
        if IsValid(ent) and ent:IsNPC() and ent._TBMG_CivilWarArmed then
            local preWep = ent._TBMG_PreCivilWarWep or ""
            ent._TBMG_CivilWarArmed  = nil
            ent._TBMG_PreCivilWarWep = nil

            local state = ActiveCivilians[ent]
            local naturallyArmed = state and (state.typeId == "rpg_gang" or state.typeId == "sketchy_gun_dealer")
            if not naturallyArmed then
                local curWep = ent:GetActiveWeapon()
                if preWep == "" then
                    if IsValid(curWep) then curWep:Remove() end
                    if state and state.typeId == "criminal" then
                        if TBMG_SYNC then TBMG_SYNC.SetFlag(ent, TBMG_SYNC.F_CROWBAR, true) end
                    end
                elseif not IsValid(curWep) or curWep:GetClass() ~= preWep then
                    if IsValid(curWep) then curWep:Remove() end
                    ent:Give(preWep)
                    ent:SelectWeapon(preWep)
                end
            end

            ent:SetEnemy(NULL)
            ent:ClearSchedule()
            ent:AddRelationship("npc_metropolice D_LI 90")
            ent:AddRelationship("npc_combine_s D_LI 90")
            if MCPD_POLICE and MCPD_POLICE.GetActiveMCPDTable then
                for cop, _ in pairs(MCPD_POLICE.GetActiveMCPDTable()) do
                    if IsValid(cop) and cop:Health() > 0 then
                        ent:AddEntityRelationship(cop, D_LI, 90)
                    end
                end
            end
        end
    end
end
