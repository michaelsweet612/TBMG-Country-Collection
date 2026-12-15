--[[===========================================================================
    MCPD Riot Control: a line of officers behind shields.

    They stand shoulder to shoulder and do not move. They carry only less-lethal
    gear: beanbag shotguns and tasers, plus a baton for anybody who walks right
    up. The shields stop most of what comes from the front. On-duty players are
    left alone.
===========================================================================--]]

TBMG_RIOT = TBMG_RIOT or {}
local R = TBMG_RIOT

local COUNT, GAP = 6, 36
local WARN, SHOOT, BATON = 300, 190, 82       -- shouted at, shot, hit with the baton
local ANGRY_RANGE, ANGRY_TIME = 750, 12       -- how far the line answers somebody who attacked it

local officers = {}                           -- npc -> state
R.Officers = officers
local handled = {}                            -- target -> when the line may shoot them again
local struck = {}                             -- target -> when it may swing at them again

--- One officer at `pos`, facing `yaw`, with "beanbag" or "taser".
function R.Spawn(pos, yaw, kit)
    local npc = ents.Create("npc_metropolice")
    if not IsValid(npc) then return nil end
    npc:SetKeyValue("manhacks", "0")
    npc:SetKeyValue("spawnflags", "8192")                  -- their gear is not left lying about
    npc:SetPos(pos)
    npc:SetAngles(Angle(0, yaw, 0))
    npc:Spawn()
    npc:Activate()
    npc.IsMCPDUnit, npc.IsMCPDAreaGuard, npc.TBMG_Riot = true, true, true     -- police, but never sent anywhere
    npc.PrintName = "MCPD Riot Control"
    npc:SetNWString("PrintName", npc.PrintName)
    npc:SetNWBool("IsMCPDUnit", true)
    npc:SetNWBool("MCPD_IsSWAT", true)                     -- the black kit and helmet
    npc:SetNWBool("TBMG_Riot", true)
    if TBMG_SWAT_Dress then TBMG_SWAT_Dress(npc) end
    npc:SetMaxHealth(260)
    npc:SetHealth(260)
    -- no legs to move with and no gun AI: the line decides when to use what is in their hands
    npc:CapabilitiesClear()
    npc:CapabilitiesAdd(bit.bor(CAP_ANIMATEDFACE, CAP_TURN_HEAD))
    npc:Give(kit == "taser" and "weapon_mcpd_taser" or "weapon_mcpd_beanbag")
    npc:AddRelationship("player D_LI 99")
    npc:AddRelationship("npc_citizen D_LI 99")
    npc:AddRelationship("npc_metropolice D_LI 99")
    npc:DropToFloor()
    npc:SetMoveType(MOVETYPE_NONE)
    officers[npc] = { kit = kit, yaw = yaw, angry = {}, nextBaton = 0, nextShot = 0 }
    return npc
end

--- A row of them across `yaw`, centred on `pos`.
function R.Line(pos, yaw, count)
    count = count or COUNT
    local right = Angle(0, yaw, 0):Right()
    local made = {}
    for i = 1, count do
        local at = pos + right * ((i - (count + 1) / 2) * GAP)
        local tr = util.TraceLine({ start = at + Vector(0, 0, 40), endpos = at - Vector(0, 0, 200), mask = MASK_SOLID_BRUSHONLY })
        if tr.Hit then at = tr.HitPos end
        local npc = R.Spawn(at + Vector(0, 0, 2), yaw, i % 2 == 0 and "taser" or "beanbag")
        if IsValid(npc) then made[#made + 1] = npc end
    end
    return made
end

local function Threat(e)
    if not IsValid(e) then return false end
    if e:IsPlayer() then
        return e:Alive() and e:GetMoveType() ~= MOVETYPE_NOCLIP and not e:GetNWBool("MCPD_PlayerOnDuty", false)
            and not (TBMG_IgnorePlayers and TBMG_IgnorePlayers()) and not e:GetNWBool("TBMG_InDragon", false)
    end
    return TBMG_IsNPC(e) and e:Health() > 0
end

local function Shout(npc, state, path, now)
    if now < (state.nextShout or 0) then return end
    state.nextShout = now + 4
    npc:EmitSound(path, 80, 100)
end

local function Baton(npc, state, foe, now)
    state.nextBaton = now + 1.1
    local seq = npc:LookupSequence("swinggesture")
    if seq and seq > 0 then npc:AddGestureSequence(seq) end
    npc:SetNWFloat("TBMG_BatonAt", now)
    npc:EmitSound("weapons/stunstick/stunstick_fleshhit" .. math.random(1, 2) .. ".wav", 82, 100)
    local away = foe:GetPos() - npc:GetPos()
    away.z = 0
    away:Normalize()
    local hurt = math.min(7, foe:Health() - 5)                -- it never finishes anybody off
    if hurt > 0 then
        local dmg = DamageInfo()
        dmg:SetDamage(hurt)
        dmg:SetDamageType(DMG_CLUB)
        dmg:SetAttacker(npc)
        dmg:SetInflictor(npc)
        foe:TakeDamageInfo(dmg)
    end
    foe:SetVelocity(away * 330 + Vector(0, 0, 170))
    if foe:IsPlayer() then foe:ViewPunch(Angle(-8, math.Rand(-6, 6), math.Rand(-4, 4))) end
end

local function Shoot(npc, state, foe, now)
    state.nextShot = now + (state.kit == "taser" and 4.5 or 1.6)
    local wep = npc:GetActiveWeapon()
    if not (IsValid(wep) and wep.NPCShoot_Primary) then return end
    local from = npc:GetShootPos()
    wep:NPCShoot_Primary(from, (foe:WorldSpaceCenter() - from):GetNormalized())
    npc:RestartGesture(ACT_GESTURE_RANGE_ATTACK_SMG1)
end

--- somebody has gone for one of them: the whole line takes note
local function Angered(who)
    if not (IsValid(who) and (who:IsPlayer() or who:IsNPC())) or who.TBMG_Riot then return end
    for _, other in pairs(officers) do other.angry[who] = CurTime() + ANGRY_TIME end
end

--- who last threw `ent`, if anybody did
local function Thrower(ent)
    if not IsValid(ent) then return nil end
    if IsValid(ent.TBMG_Thrower) and CurTime() - (ent.TBMG_ThrownAt or 0) < 5 then return ent.TBMG_Thrower end
    local who = ent.GetPhysicsAttacker and ent:GetPhysicsAttacker(5)
    if IsValid(who) then return who end
    return nil
end

local function Thrown(ply, ent)
    if IsValid(ent) then ent.TBMG_Thrower, ent.TBMG_ThrownAt = ply, CurTime() end
end
hook.Add("PhysgunDrop", "TBMG_Riot_Thrown", Thrown)
hook.Add("GravGunPunt", "TBMG_Riot_Thrown", Thrown)
hook.Add("OnPlayerPhysicsDrop", "TBMG_Riot_Thrown", Thrown)

--- anything flying at an officer, whether or not it manages to hurt
local function Incoming(npc)
    local at = npc:WorldSpaceCenter()
    for _, ent in ipairs(ents.FindInSphere(at, 90)) do
        if IsValid(ent) and ent ~= npc and not ent:IsPlayer() and not ent:IsNPC() and not ent:IsWeapon() then
            local vel = ent:GetVelocity()
            if vel:LengthSqr() > 200 * 200 and vel:Dot(at - ent:GetPos()) > 0 then
                local who = Thrower(ent)
                if who then Angered(who) end
            end
        end
    end
end

local nextThink = 0
hook.Add("Think", "TBMG_Riot", function()
    if not next(officers) then return end
    local now = CurTime()
    if now < nextThink then return end
    nextThink = now + 0.1
    if TBMG_IsAIDisabled and TBMG_IsAIDisabled() then return end

    local people = player.GetAll()
    for npc, state in pairs(officers) do
        if not IsValid(npc) or npc:Health() <= 0 then
            officers[npc] = nil
        else
            Incoming(npc)
            -- who is nearest: anybody walking up, or anybody who attacked the line
            local foe, best, angry = nil, WARN, false
            local pos = npc:GetPos()
            for _, ply in ipairs(people) do
                if Threat(ply) then
                    local d = ply:GetPos():Distance(pos)
                    local mad = (state.angry[ply] or 0) > now and d < ANGRY_RANGE
                    if (mad and not angry) or (mad == angry and d < best) or (mad and d < best) then foe, best, angry = ply, d, mad end
                end
            end
            for who, untilWhen in pairs(state.angry) do
                if untilWhen <= now or not IsValid(who) then
                    state.angry[who] = nil
                elseif not who:IsPlayer() and Threat(who) then
                    local d = who:GetPos():Distance(pos)
                    if d < ANGRY_RANGE and (not angry or d < best) then foe, best, angry = who, d, true end
                end
            end

            if foe then
                local turn = math.NormalizeAngle((foe:GetPos() - pos):Angle().y - state.yaw)
                npc:SetAngles(Angle(0, state.yaw + math.Clamp(turn, -55, 55), 0))
                if best <= BATON then
                    if now >= state.nextBaton and now >= (struck[foe] or 0) then
                        struck[foe] = now + 0.7
                        Shout(npc, state, "npc/metropolice/vo/movebackrightnow.wav", now)
                        Baton(npc, state, foe, now)
                    end
                elseif (best <= SHOOT or angry) and math.abs(turn) < 75 then
                    if now >= state.nextShot and now >= (handled[foe] or 0) and npc:Visible(foe) then
                        handled[foe] = now + 1.0                  -- one officer at a time, not all six at once
                        Shoot(npc, state, foe, now)
                    end
                else
                    Shout(npc, state, "npc/metropolice/vo/movealong.wav", now)
                end
            else
                npc:SetAngles(Angle(0, state.yaw, 0))
            end
        end
    end
end)

hook.Add("EntityTakeDamage", "TBMG_Riot_Shield", function(target, dmg)
    local state = officers[target]
    if not state then return end
    local att = dmg:GetAttacker()
    if not IsValid(att) or att == target or att.TBMG_Riot then return end
    if att:IsPlayer() or att:IsNPC() then
        Angered(att)
    else                                                        -- hit by a thing: who threw it?
        Angered(Thrower(dmg:GetInflictor()) or Thrower(att))
    end
    local to = att:GetPos() - target:GetPos()
    to.z = 0
    to:Normalize()
    if not dmg:IsDamageType(DMG_BLAST) and target:GetForward():Dot(to) > 0.4 then
        dmg:ScaleDamage(0.12)                                    -- caught on the shield
        target:EmitSound("physics/metal/metal_solid_impact_bullet" .. math.random(1, 4) .. ".wav", 76, 110)
    end
end)

hook.Add("PhysgunPickup", "TBMG_Riot_StayPut", function(_, ent)
    if ent.TBMG_Riot then return false end
end)

-- spawned from the menu: the one marker becomes the whole line
hook.Add("PlayerSpawnedNPC", "TBMG_Riot_Spawned", function(ply, ent)
    if not IsValid(ent) or ent:GetClass() ~= "ent_tbmg_riot_line" then return end
    local pos, yaw = ent:GetPos(), ent:GetAngles().y
    ent:Remove()
    local made = R.Line(pos, yaw)
    if not (IsValid(ply) and #made > 0) then return end
    undo.Create("MCPD Riot Line")
    for _, npc in ipairs(made) do
        undo.AddEntity(npc)
        ply:AddCleanup("npcs", npc)
    end
    undo.SetPlayer(ply)
    undo.Finish()
end)
