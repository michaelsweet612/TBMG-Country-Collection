--[[===========================================================================
    Gangs: three crews, each in its own color: clothes, backward cap, bandana.

      red    hostile. Armed, and now and then picks a shootout with the MCPD
             or the Green Gang for no reason at all.
      green  chill. Armed, but only shoots back.
      blue   peaceful. No guns at all; they run.

    Members of a crew back each other up. Stock HL2 citizens are left alone.
===========================================================================--]]

TBMG_GANGS = TBMG_GANGS or {}
local G = TBMG_GANGS

local CV = CreateConVar("tbmg_gang_red_shootouts", "1", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "The Red Gang sometimes starts shootouts with the MCPD or the Green Gang for no reason (1 = on [default], 0 = off).", 0, 1)

G.CREWS = {
    red   = { health = 120, guns = { "weapon_pistol", "weapon_pistol", "weapon_smg1", "weapon_smg1", "weapon_shotgun" } },
    green = { health = 120, guns = { "weapon_pistol", "weapon_pistol", "weapon_pistol", "weapon_smg1" } },
    blue  = { health = 100 },
}

local BACKUP = 700                                  -- crew mates this close join in
local SIGHT = 1600                                  -- how close somebody has to be for Red to start something

local members = {}                                  -- npc -> state
G.Members = members

local nextShootout = 0                              -- so it isn't one long gunfight

local function Alive(e) return IsValid(e) and e:Health() > 0 end

local function Police()
    return MCPD_POLICE and MCPD_POLICE.GetActiveMCPDTable and MCPD_POLICE.GetActiveMCPDTable() or {}
end

local function IsCop(e)
    return IsValid(e) and (e.IsMCPDUnit or e.IsMCPDMilitary or e:GetClass() == "npc_metropolice")
end

local function Truce()
    return MCPD_POLICE and MCPD_POLICE.IsApexTruceActive and MCPD_POLICE.IsApexTruceActive()
end

function G.Init(npc, colour, gun)
    local crew = G.CREWS[colour]
    if not (crew and IsValid(npc)) or members[npc] then return end
    local name = colour:sub(1, 1):upper() .. colour:sub(2) .. " Gang Member"
    npc.TBMG_Gang = colour
    npc.PrintName, npc.TBMGCivType = name, "gang_" .. colour
    npc.IsTBMGCivilian = false                      -- not for the everyday civilian errands
    npc:SetName(name)
    if TBMG_SYNC then
        TBMG_SYNC.SetEntity(npc, { gang = colour, civType = "gang_" .. colour })
    end
    npc:SetKeyValue("spawnflags", tostring(bit.bor(npc:GetSpawnFlags(), 1048576)))     -- nobody can recruit them with "use"
    if TBMG_GANG_Dress then TBMG_GANG_Dress(npc, colour) end
    npc:SetMaxHealth(crew.health)
    npc:SetHealth(crew.health)

    local had = npc:GetActiveWeapon()
    if IsValid(had) then had:Remove() end
    if crew.guns then
        npc:CapabilitiesAdd(CAP_WEAPON_RANGE_ATTACK1)
        npc:CapabilitiesAdd(CAP_MOVE_SHOOT)
        gun = gun or crew.guns[math.random(1, #crew.guns)]
        npc:Give(gun)
        npc:SelectWeapon(gun)
        npc:SetCurrentWeaponProficiency(WEAPON_PROFICIENCY_AVERAGE)
    else
        npc:CapabilitiesRemove(bit.bor(CAP_WEAPON_RANGE_ATTACK1, CAP_WEAPON_RANGE_ATTACK2))
    end

    -- at peace with everyone until somebody gives them a reason
    npc:AddRelationship("npc_metropolice D_LI 50")
    for _, ply in ipairs(player.GetAll()) do npc:AddEntityRelationship(ply, D_LI, 99) end
    for cop in pairs(Police()) do
        if IsValid(cop) then
            npc:AddEntityRelationship(cop, D_LI, 99)
            cop:AddEntityRelationship(npc, D_LI, 99)
        end
    end

    members[npc] = { colour = colour, home = npc:GetPos(), angry = {}, nextWalk = CurTime() + math.Rand(3, 8),
                     nextTry = CurTime() + math.Rand(6, 14) }
end

--- One member turns on somebody (never the blue crew, who have nothing to do it with).
local function TurnOn(npc, state, foe)
    if state.colour == "blue" or not IsValid(foe) or foe == npc then return end
    state.angry[foe] = true
    npc:AddEntityRelationship(foe, D_HT, 99)
    npc:UpdateEnemyMemory(foe, foe:GetPos())
    if not Alive(npc:GetEnemy()) then npc:SetEnemy(foe) end
    if IsCop(foe) then
        foe:AddEntityRelationship(npc, D_HT, 99)
        foe:UpdateEnemyMemory(npc, npc:GetPos())
        if MCPD_POLICE and MCPD_POLICE.ForceNPCStars then
            MCPD_POLICE.ForceNPCStars(npc, 3, "Overwatch: Code 3 — " .. (state.colour == "red" and "Red" or "Green") .. " Gang opened fire on MCPD officers!")
        end
    end
end

--- get away from `foe`: what the blue crew does instead of fighting
local function Scatter(npc, state, foe)
    local away = npc:GetPos() - foe:GetPos()
    away.z = 0
    if away:LengthSqr() < 1 then away = Vector(1, 0, 0) end
    npc:SetLastPosition(npc:GetPos() + away:GetNormalized() * 420)
    npc:SetSchedule(SCHED_FORCED_GO_RUN)
    state.nextWalk = CurTime() + 8
end

--- Somebody did something to this member: the whole crew nearby answers.
function G.Provoke(npc, foe)
    local state = members[npc]
    if not state or not IsValid(foe) or foe == npc or Truce() then return end
    if members[foe] and members[foe].colour == state.colour then return end       -- accidents among friends
    local pos = npc:GetPos()
    for mate, mstate in pairs(members) do
        if mstate.colour == state.colour and Alive(mate) and (mate == npc or mate:GetPos():DistToSqr(pos) <= BACKUP * BACKUP) then
            if state.colour == "blue" then Scatter(mate, mstate, foe) else TurnOn(mate, mstate, foe) end
        end
    end
end

--- Red decides it doesn't like the look of an officer, or of somebody in green.
function G.PickFight(npc)
    local state = members[npc]
    if not state or state.colour ~= "red" or Truce() then return false end
    local mark, best = nil, SIGHT * SIGHT
    local function Consider(e)
        if not Alive(e) then return end
        local d = e:GetPos():DistToSqr(npc:GetPos())
        if d < best and npc:Visible(e) then mark, best = e, d end
    end
    for cop in pairs(Police()) do Consider(cop) end
    for other, ostate in pairs(members) do
        if ostate.colour == "green" then Consider(other) end
    end
    if not mark then return false end
    local rival = members[mark] ~= nil
    G.Provoke(npc, mark)
    if rival then G.Provoke(mark, npc) end                              -- green fire back
    npc:SetEnemy(mark)
    npc:EmitSound("vo/npc/male01/gethellout.wav", 85, 100)
    if TBMG_NotifyEvent then
        local who = rival and "the Green Gang" or "the MCPD"
        for _, ply in ipairs(player.GetAll()) do
            if ply:GetPos():DistToSqr(npc:GetPos()) <= 1500 * 1500 then
                TBMG_NotifyEvent(ply, "[Gangs] The Red Gang just opened fire on " .. who .. "!")
            end
        end
    end
    return true
end

local function Calm(npc, state)
    for foe in pairs(state.angry) do
        if not IsValid(foe) or foe:Health() <= 0 or (foe:IsPlayer() and not foe:Alive()) then
            state.angry[foe] = nil
            if IsValid(foe) then npc:AddEntityRelationship(foe, D_LI, 99) end
            if npc:GetEnemy() == foe then npc:SetEnemy(NULL) end
        end
    end
end

local nextThink = 0
hook.Add("Think", "TBMG_Gangs", function()
    if not next(members) then return end
    if TBMG_IsAIDisabled and TBMG_IsAIDisabled() then return end
    local now = CurTime()
    if now < nextThink then return end
    nextThink = now + 1

    for npc, state in pairs(members) do
        if not Alive(npc) then
            members[npc] = nil
        else
            Calm(npc, state)
            local fighting = next(state.angry) ~= nil or Alive(npc:GetEnemy())
            if state.colour == "red" and not fighting and now >= state.nextTry then
                state.nextTry = now + math.Rand(10, 20)
                if CV:GetBool() and now >= nextShootout and math.random() < 0.6 and G.PickFight(npc) then
                    nextShootout = now + math.Rand(30, 60)
                    fighting = true
                end
            end
            if not fighting and now >= state.nextWalk then              -- hang about on their patch
                state.nextWalk = now + math.Rand(7, 15)
                local ang, far = math.Rand(0, math.pi * 2), math.Rand(60, 220)
                npc:SetLastPosition(state.home + Vector(math.cos(ang) * far, math.sin(ang) * far, 0))
                npc:SetSchedule(SCHED_FORCED_GO)
            end
        end
    end
end)

hook.Add("EntityTakeDamage", "TBMG_Gangs_Provoked", function(target, dmg)
    if not members[target] then return end
    local att = dmg:GetAttacker()
    if IsValid(att) and (att:IsPlayer() or att:IsNPC()) then G.Provoke(target, att) end
end)

-- spawned from the menu (or pasted from a dupe). Go by the menu entry's name, as
-- the other TbMg NPCs do: the key value tag does not always reach the entity.
hook.Add("PlayerSpawnedNPC", "TBMG_Gangs_Spawned", function(_, ent)
    if not IsValid(ent) then return end
    local info = ent.NPCName and TBMG_CIVILIANS and TBMG_CIVILIANS.EntryByKey and TBMG_CIVILIANS.EntryByKey[ent.NPCName]
    local colour = string.match((info and info.typeId) or ent.TBMGCivType or "", "^gang_(%a+)$")
    if colour then G.Init(ent, colour) end
end)
