--[[===========================================================================
    Handcuffs — cuffing, walking someone along, teleporting them, taking them
    to jail and letting them go. Works on NPCs with arms and on players.
===========================================================================--]]

local CUFFS_CLASS = "weapon_tbmg_handcuffs"
local LOOSE_AFTER = 60      -- a cuffed player nobody is holding gets free after this many seconds

local Cuffed = {}           -- [person] = { holder, weapon, moveType, since, nextFreeze }

local function PoseArms(ent, behindBack)
    local bones = {
        { "ValveBiped.Bip01_L_UpperArm", Angle( 22, -48, -28) },
        { "ValveBiped.Bip01_R_UpperArm", Angle(-22, -48,  28) },
        { "ValveBiped.Bip01_L_Forearm",  Angle( 14, -52,  18) },
        { "ValveBiped.Bip01_R_Forearm",  Angle(-14, -52, -18) },
    }
    for _, b in ipairs(bones) do
        local idx = ent:LookupBone(b[1])
        if idx then ent:ManipulateBoneAngles(idx, behindBack and b[2] or Angle(0, 0, 0)) end
    end
end

local function Say(ply, msg)
    if IsValid(ply) and ply:IsPlayer() then ply:ChatPrint("[Handcuffs] " .. msg) end
end

local function NameOf(ent)
    if ent:IsPlayer() then return ent:Nick() end
    if MCPD_POLICE and MCPD_POLICE.GetCleanEntityName then return MCPD_POLICE.GetCleanEntityName(ent) end
    return "The suspect"
end

local function HasCuffsOut(ply)
    local wep = ply:GetActiveWeapon()
    return IsValid(wep) and wep:GetClass() == CUFFS_CLASS
end

function TBMG_CUFFS.IsCuffed(ent)
    return Cuffed[ent] ~= nil
end

function TBMG_CUFFS.Held(officer)
    local ent = officer:GetNWEntity("TBMG_Escorting")
    if IsValid(ent) and Cuffed[ent] and Cuffed[ent].holder == officer then return ent end
    return NULL
end

--- Stop walking them along. They stay cuffed where they are.
function TBMG_CUFFS.LetGo(officer)
    local ent = TBMG_CUFFS.Held(officer)
    officer:SetNWEntity("TBMG_Escorting", NULL)
    if not IsValid(ent) then return end
    Cuffed[ent].holder = nil
    Cuffed[ent].since = CurTime()
    ent:SetNWEntity("TBMG_CuffHolder", NULL)
end

function TBMG_CUFFS.Grab(officer, ent)
    local st = Cuffed[ent]
    if not st or Cuffed[officer] then return end
    if IsValid(st.holder) and st.holder ~= officer then
        Say(officer, "Someone else is holding them.")
        return
    end
    TBMG_CUFFS.LetGo(officer)
    st.holder = officer
    ent:SetNWEntity("TBMG_CuffHolder", officer)
    officer:SetNWEntity("TBMG_Escorting", ent)
end

function TBMG_CUFFS.Cuff(officer, ent)
    if Cuffed[ent] or Cuffed[officer] then return false end
    if not TBMG_CUFFS.IsPerson(ent) or not TBMG_CUFFS.IsBehind(officer, ent) then return false end
    if ent:IsNPC() and ent:Health() <= 0 then return false end
    if ent:IsPlayer() then
        local jailed = MCPD_POLICE and MCPD_POLICE.GetImprisonedTable and MCPD_POLICE.GetImprisonedTable()
        if ent:InVehicle() or (jailed and jailed[ent]) then return false end
    end

    local st = { since = CurTime() }
    local wep = ent:GetActiveWeapon()
    if IsValid(wep) then st.weapon = wep:GetClass() end
    Cuffed[ent] = st
    ent:SetNWBool("TBMG_Cuffed", true)
    PoseArms(ent, true)
    ent:EmitSound("physics/metal/metal_chainlink_impact_hard1.wav", 78, 118, 0.9)

    if ent:IsNPC() then
        if IsValid(wep) then wep:Remove() end
        st.moveType = ent:GetMoveType()
        ent.TBMG_Cuffed = true
        if MCPD_POLICE and MCPD_POLICE.SetWantedLevel then      -- in custody: officers stop shooting
            MCPD_POLICE.SetWantedLevel(ent, 0, false, "", true, false, true)
        end
        ent:StopMoving()
        ent:ClearSchedule()
        ent:SetMoveType(MOVETYPE_NONE)
        ent:SetSchedule(SCHED_NPC_FREEZE)
    else
        ent:SetActiveWeapon(NULL)
        Say(ent, "You've been handcuffed.")
    end

    TBMG_CUFFS.Grab(officer, ent)
    return true
end

function TBMG_CUFFS.Uncuff(ent)
    local st = Cuffed[ent]
    if not st then return end
    if IsValid(st.holder) then TBMG_CUFFS.LetGo(st.holder) end
    Cuffed[ent] = nil
    if not IsValid(ent) then return end
    ent:SetNWBool("TBMG_Cuffed", false)
    ent:SetNWEntity("TBMG_CuffHolder", NULL)
    PoseArms(ent, false)

    if ent:IsNPC() then
        ent.TBMG_Cuffed = nil
        ent:SetMoveType(st.moveType or MOVETYPE_STEP)
        ent:SetSchedule(SCHED_IDLE_STAND)
        if st.weapon then ent:Give(st.weapon) end
    elseif st.weapon then
        ent:SelectWeapon(st.weapon)
    end
end

--- Players go to the MCPD cell; NPCs are booked and taken away
function TBMG_CUFFS.Jail(officer, ent)
    if not Cuffed[ent] then return end
    local name = NameOf(ent)
    if ent:IsPlayer() then
        if not (MCPD_POLICE and MCPD_POLICE.SendPlayerToPrison) then return end
        TBMG_CUFFS.Uncuff(ent)
        MCPD_POLICE.SendPlayerToPrison(ent, "handcuffed")
    else
        TBMG_CUFFS.LetGo(officer)
        Cuffed[ent] = nil
        if MCPD_POLICE and MCPD_POLICE.SetWantedLevel then
            MCPD_POLICE.SetWantedLevel(ent, 0, false, "", true, false, true)
        end
        officer:EmitSound("npc/metropolice/vo/off1.wav", 74, 100, 0.75)
        ent:Remove()
    end
    Say(officer, name .. " has been taken to jail.")
end

--- Puts them where the officer is aiming, still cuffed
function TBMG_CUFFS.Teleport(officer, ent)
    if not Cuffed[ent] then return end
    local eye = officer:GetShootPos()
    local aim = util.TraceLine({ start = eye, endpos = eye + officer:GetAimVector() * 5000, filter = { officer, ent }, mask = MASK_PLAYERSOLID })
    if not aim.Hit or aim.HitSky then
        Say(officer, "Aim at the spot where you want them.")
        return
    end
    local spot = aim.HitPos + aim.HitNormal * 20
    local down = util.TraceHull({
        start = spot + Vector(0, 0, 4),
        endpos = spot - Vector(0, 0, 600),
        mins = Vector(-16, -16, 0),
        maxs = Vector(16, 16, 72),
        filter = { officer, ent },
        mask = MASK_PLAYERSOLID,
    })
    if down.StartSolid or not down.Hit then
        Say(officer, "There's no room for them there.")
        return
    end
    TBMG_CUFFS.LetGo(officer)
    ent:EmitSound("ambient/machines/teleport1.wav", 70, 140, 0.5)
    ent:SetPos(down.HitPos)
    if ent:IsPlayer() then ent:SetLocalVelocity(Vector(0, 0, 0)) end
end

--- What [E] does with the cuffs out. True means the cuffs used the key press.
local function UseKey(ply)
    if IsValid(TBMG_CUFFS.Held(ply)) then
        TBMG_CUFFS.LetGo(ply)
        return true
    end
    local ent = TBMG_CUFFS.LookTarget(ply)
    if not IsValid(ent) then return false end
    if Cuffed[ent] then
        TBMG_CUFFS.Grab(ply, ent)
        return true
    end
    return TBMG_CUFFS.Cuff(ply, ent)
end

-- [E] is taken here so the same press doesn't also open that person's talk menu
hook.Add("StartCommand", "TBMG_Cuffs_Buttons", function(ply, cmd)
    if Cuffed[ply] then
        cmd:RemoveKey(IN_ATTACK)
        cmd:RemoveKey(IN_ATTACK2)
        cmd:RemoveKey(IN_RELOAD)
        cmd:RemoveKey(IN_USE)
        cmd:RemoveKey(IN_JUMP)
        return
    end
    if not cmd:KeyDown(IN_USE) or not HasCuffsOut(ply) then
        ply.TBMG_CuffUse = nil
        return
    end
    if ply.TBMG_CuffUse == nil then ply.TBMG_CuffUse = UseKey(ply) end
    if ply.TBMG_CuffUse then cmd:RemoveKey(IN_USE) end
end)

hook.Add("Tick", "TBMG_Cuffs_Hold", function()
    if next(Cuffed) == nil then return end
    local now = CurTime()
    for ent, st in pairs(Cuffed) do
        local officer = st.holder
        if officer and not (IsValid(officer) and officer:Alive() and not officer:InVehicle() and HasCuffsOut(officer)) then
            if IsValid(officer) then TBMG_CUFFS.LetGo(officer) end
            st.holder, st.since = nil, now
            if IsValid(ent) then ent:SetNWEntity("TBMG_CuffHolder", NULL) end
            officer = nil
        end

        if not IsValid(ent) then
            Cuffed[ent] = nil
        elseif ent:IsPlayer() then
            if not officer and now - st.since > LOOSE_AFTER then
                TBMG_CUFFS.Uncuff(ent)
                Say(ent, "The cuffs came loose.")
            end
        elseif ent:Health() <= 0 then
            Cuffed[ent] = nil
        else
            if officer then
                ent:SetPos(TBMG_CUFFS.EscortSpot(officer, ent))
                ent:SetAngles(Angle(0, officer:EyeAngles().y, 0))
            end
            if now >= (st.nextFreeze or 0) then
                st.nextFreeze = now + 0.25
                ent:StopMoving()
                ent:SetSchedule(SCHED_NPC_FREEZE)
            end
        end
    end
end)

hook.Add("PlayerSwitchWeapon", "TBMG_Cuffs_NoWeapons", function(ply)
    if Cuffed[ply] then return true end
end)
hook.Add("PlayerCanPickupWeapon", "TBMG_Cuffs_NoPickup", function(ply)
    if Cuffed[ply] then return false end
end)
hook.Add("CanPlayerEnterVehicle", "TBMG_Cuffs_NoDriving", function(ply)
    if Cuffed[ply] then return false end
end)
hook.Add("PlayerNoClip", "TBMG_Cuffs_NoNoclip", function(ply, wants)
    if wants and Cuffed[ply] then return false end
end)

local function Free(ply)
    TBMG_CUFFS.LetGo(ply)
    TBMG_CUFFS.Uncuff(ply)
end
hook.Add("PlayerDeath", "TBMG_Cuffs_Death", Free)
hook.Add("PlayerSpawn", "TBMG_Cuffs_Spawn", Free)
hook.Add("PlayerDisconnected", "TBMG_Cuffs_Leave", Free)
