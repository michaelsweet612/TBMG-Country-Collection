--[[===========================================================================
    MCPD ballistic shield team. Sent only when somebody is badly wanted: two SWAT
    officers behind armour plates who push in ahead of everyone and soak up the
    gunfire. Nothing gets through the front of a shield.
===========================================================================--]]

TBMG_BALLISTIC = TBMG_BALLISTIC or {}
local B = TBMG_BALLISTIC

local STARS = 5                 -- "really wanted"
local TEAM, AGAIN = 2, 45       -- how many; seconds before another team after one is put down
local HOLD_AT = 240             -- they push up to about this far from the suspect

local CV = CreateConVar("tbmg_mcpd_ballistic", "1", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED),
    "Send the MCPD ballistic shield team after somebody with 5 or more stars (1 = on [default], 0 = off).", 0, 1)

local team = {}                 -- npc -> suspect
B.Team = team
local nextSend = {}             -- suspect -> not before

local function Stars(ply) return ply:GetNWInt("MCPD_WantedStars", 0) end

local function Wanted(ply)
    return IsValid(ply) and ply:Alive() and Stars(ply) >= STARS and not ply:GetNWBool("MCPD_PlayerOnDuty", false)
        and not (TBMG_IgnorePlayers and TBMG_IgnorePlayers())
end

--- the officer for one place in the team, or nil if there is nowhere to put them
local function Send(suspect)
    local P = MCPD_POLICE
    if not (P and P.SpawnArmedOfficerAt and P.FindReinforcementSpawnPos) then return nil end
    local pos = P.FindReinforcementSpawnPos(suspect)
    if not pos then return nil end
    local npc = P.SpawnArmedOfficerAt(pos, 5, suspect)          -- a SWAT officer, on the force like any other
    if not IsValid(npc) then return nil end
    npc.TBMG_Ballistic, npc.MCPD_IsReinforcement = true, true
    npc.PrintName = "MCPD Ballistic SWAT"
    if TBMG_SYNC then
        TBMG_SYNC.SetFlag(npc, TBMG_SYNC.F_BALLISTIC, true)
        TBMG_SYNC.SetEntity(npc, { name = npc.PrintName })
    end
    npc:SetMaxHealth(320)
    npc:SetHealth(320)
    local state = P.GetActiveMCPDTable and P.GetActiveMCPDTable()[npc]
    if state then state.swatSidearm = true end                  -- one hand is for the shield: pistol only
    npc:StripWeapons()
    npc:Give("weapon_mcpd_glock")
    return npc
end

local nextThink = 0
hook.Add("Think", "TBMG_Ballistic", function()
    local now = CurTime()
    if now < nextThink then return end
    nextThink = now + 1

    local count = {}
    for npc, suspect in pairs(team) do
        if not IsValid(npc) or npc:Health() <= 0 then
            team[npc] = nil
            if IsValid(suspect) then nextSend[suspect] = now + AGAIN end
        elseif not Wanted(suspect) then
            team[npc] = nil
            npc:Remove()                                        -- called off
        else
            count[suspect] = (count[suspect] or 0) + 1
            if not (TBMG_IsAIDisabled and TBMG_IsAIDisabled()) then
                npc:AddEntityRelationship(suspect, D_HT, 99)
                npc:UpdateEnemyMemory(suspect, suspect:GetPos())
                npc:SetEnemy(suspect)
                if npc:GetPos():Distance(suspect:GetPos()) > HOLD_AT or not npc:Visible(suspect) then
                    npc:SetLastPosition(suspect:GetPos())       -- first in, shield up
                    npc:SetSchedule(SCHED_FORCED_GO_RUN)
                end
            end
        end
    end

    if not CV:GetBool() then return end
    for _, ply in ipairs(player.GetAll()) do
        if Wanted(ply) and now >= (nextSend[ply] or 0) then
            local have = count[ply] or 0
            for _ = have + 1, TEAM do
                local npc = Send(ply)
                if IsValid(npc) then
                    team[npc] = ply
                    if have == 0 and TBMG_NotifyEvent then
                        TBMG_NotifyEvent(ply, "[MCPD] The ballistic shield team is moving in on you.")
                    end
                    have = have + 1
                end
            end
        end
    end
end)

hook.Add("EntityTakeDamage", "TBMG_Ballistic_Shield", function(target, dmg)
    if not target.TBMG_Ballistic then return end
    local att = dmg:GetAttacker()
    if not IsValid(att) or att == target then return end
    local to = att:GetPos() - target:GetPos()
    to.z = 0
    to:Normalize()
    if target:GetForward():Dot(to) <= 0.25 then return end      -- flanked: the plate only covers the front
    if dmg:IsDamageType(DMG_BLAST) then
        dmg:ScaleDamage(0.3)
        return
    end
    target:EmitSound("physics/metal/metal_solid_impact_bullet" .. math.random(1, 4) .. ".wav", 80, 90)
    local ed = EffectData()
    ed:SetOrigin(dmg:GetDamagePosition())
    ed:SetNormal(to)
    util.Effect("MetalSpark", ed, true, true)
    dmg:SetDamage(0)
    return true
end)

hook.Add("PlayerDisconnected", "TBMG_Ballistic", function(ply) nextSend[ply] = nil end)
