--[[===========================================================================
    Bank of TBMG Heist Security System (`sv_tbmg_bank_heist.lua`)
    ---------------------------------------------------------------------------
    Manages the Bank's locked security doors, Keycard Reader slots, and the
    explosive C4 Door Blow-Off -> Instant Bank Alarm + Instant 5-Star Response!
      • Automatically locks the Bank Back Door (`tbmg_bank_back_door`) and
        Bank Staff Counter Door (`tbmg_bank_staff_door`) on map load/cleanup.
      • Mounts physical `ent_tbmg_keycard_reader` slots right beside them so
        players can swipe a `weapon_tbmg_keycard` to unlock quietly.
      • If a player blows ANY Bank Security Door (or `tbmg_vault_door`) with
        Breaching C4 (`ent_tbmg_c4`):
          1. PHYSICALLY BLOWS THE DOOR OFF ITS HINGES (spawns a real flying
             heavy metal `prop_physics` door slab launched violently inward!).
          2. INSTANTLY triggers the Bank Alarm (45s loud klaxon + flashing red
             alarm alert across the city!).
          3. INSTANTLY escalates the player to 5 WANTED STARS (full SWAT response!).
===========================================================================--]]

if not SERVER then return end

TBMG_BANK_HEIST = TBMG_BANK_HEIST or {}
local H = TBMG_BANK_HEIST

H.Readers     = H.Readers or {}
H.BlownProps  = H.BlownProps or {}
H.BankDoors   = H.BankDoors or {}

local BANK_DOOR_NAMES = {
    tbmg_bank_back_door  = true,
    tbmg_bank_staff_door = true,
    tbmg_vault_door      = true,
}

local function IsOurCityMap()
    return string.StartWith(game.GetMap() or "", "tbmg_main_city")
end

local function ClearHeistProps()
    for _, ent in ipairs(H.Readers or {}) do
        if IsValid(ent) then ent:Remove() end
    end
    for _, ent in ipairs(H.BlownProps or {}) do
        if IsValid(ent) then ent:Remove() end
    end
    H.Readers    = {}
    H.BlownProps = {}
    H.BankDoors  = {}
    timer.Remove("TBMG_BankAlarmKlaxon")
end

local function SpawnReaderAt(pos, ang, linkedDoor)
    local r = ents.Create("ent_tbmg_keycard_reader")
    if not IsValid(r) then return nil end
    r:SetPos(pos)
    r:SetAngles(ang)
    r:Spawn()
    r.LinkedDoor = linkedDoor
    H.Readers[#H.Readers + 1] = r
    return r
end

local function SetupBankSecurity()
    if not IsOurCityMap() then return end
    ClearHeistProps()

    -- 1. Bank Exterior Back Door (`tbmg_bank_back_door`)
    local backDoor = ents.FindByName("tbmg_bank_back_door")[1]
    if IsValid(backDoor) then
        backDoor.TBMG_BankSecurityDoor = true
        backDoor.TBMG_BankLocked = true
        backDoor.TBMG_PlayerLocked = true
        backDoor.TBMG_BlownOff = false
        backDoor:SetNoDraw(false)
        backDoor:SetNotSolid(false)
        backDoor:Fire("Close")
        backDoor:Fire("Lock")
        H.BankDoors[backDoor] = "back"

        local mOut = ents.FindByName("tbmg_bank_back_reader_out")[1]
        local mIn  = ents.FindByName("tbmg_bank_back_reader_in")[1]
        local rOut, rIn
        if IsValid(mOut) then
            rOut = SpawnReaderAt(mOut:GetPos(), mOut:GetAngles(), backDoor)
        else
            rOut = SpawnReaderAt(backDoor:WorldSpaceCenter() + Vector(38, 12, 6), Angle(0, 90, 0), backDoor)
        end
        if IsValid(mIn) then
            rIn = SpawnReaderAt(mIn:GetPos(), mIn:GetAngles(), backDoor)
        else
            rIn = SpawnReaderAt(backDoor:WorldSpaceCenter() + Vector(38, -12, 6), Angle(0, 270, 0), backDoor)
        end
        if IsValid(rOut) and IsValid(rIn) then
            rOut.PartnerReader = rIn
            rIn.PartnerReader  = rOut
        end
    end

    -- 2. Bank Staff Counter Door (`tbmg_bank_staff_door`, or fallback find near (698, 3510, 56) on older map copy!)
    local staffDoor = ents.FindByName("tbmg_bank_staff_door")[1]
    if not IsValid(staffDoor) then
        for _, d in ipairs(ents.FindByClass("prop_door_rotating")) do
            if IsValid(d) and d:GetPos():DistToSqr(Vector(698, 3510, 56)) < 180 * 180 then
                staffDoor = d
                break
            end
        end
    end
    if IsValid(staffDoor) then
        staffDoor.TBMG_BankSecurityDoor = true
        staffDoor.TBMG_BankLocked = true
        staffDoor.TBMG_PlayerLocked = true
        staffDoor.TBMG_BlownOff = false
        staffDoor:SetNoDraw(false)
        staffDoor:SetNotSolid(false)
        staffDoor:Fire("Close")
        staffDoor:Fire("Lock")
        H.BankDoors[staffDoor] = "staff"

        local mStaff = ents.FindByName("tbmg_bank_staff_reader")[1]
        local rFront, rBack
        if IsValid(mStaff) then
            rFront = SpawnReaderAt(mStaff:GetPos(), mStaff:GetAngles(), staffDoor)
            rBack  = SpawnReaderAt(mStaff:GetPos() + Vector(0, 26, 0), Angle(0, 90, 0), staffDoor)
        else
            local c = staffDoor:WorldSpaceCenter()
            rFront = SpawnReaderAt(c + Vector(-34, -14, 6), Angle(0, 270, 0), staffDoor)
            rBack  = SpawnReaderAt(c + Vector(-34,  14, 6), Angle(0,  90, 0), staffDoor)
        end
        if IsValid(rFront) and IsValid(rBack) then
            rFront.PartnerReader = rBack
            rBack.PartnerReader  = rFront
        end
    end

    -- 3. Bank Vault Door (`tbmg_vault_door`)
    local vaultDoor = ents.FindByName("tbmg_vault_door")[1]
    if IsValid(vaultDoor) then
        vaultDoor.TBMG_BankSecurityDoor = true
        vaultDoor.TBMG_IsVaultDoor = true
        vaultDoor.TBMG_BlownOff = false
        vaultDoor:SetNoDraw(false)
        vaultDoor:SetNotSolid(false)
        H.BankDoors[vaultDoor] = "vault"
    end
end

hook.Add("InitPostEntity", "TBMG_BankHeist_Setup", function()
    timer.Simple(1.5, SetupBankSecurity)
end)

hook.Add("PostCleanupMap", "TBMG_BankHeist_Cleanup", function()
    timer.Simple(0.5, SetupBankSecurity)
end)

function H.IsBankSecurityDoor(ent)
    if not IsValid(ent) then return false end
    if ent.TBMG_BankSecurityDoor then return true end
    local name = ent:GetName() or ""
    return BANK_DOOR_NAMES[name] == true
end

function H.FindNearestReader(pos, maxDist)
    local best, bestD2 = nil, (maxDist or 72) * (maxDist or 72)
    for _, r in ipairs(H.Readers or {}) do
        if IsValid(r) then
            local d2 = r:GetPos():DistToSqr(pos)
            if d2 < bestD2 then
                bestD2 = d2
                best = r
            end
        end
    end
    return best
end

function H.TryKeycardOnDoor(ply, door, forceLock)
    if not IsValid(door) then return false end
    for _, r in ipairs(H.Readers or {}) do
        if IsValid(r) and r.LinkedDoor == door then
            r:SwipeKeycard(ply, forceLock)
            return true
        end
    end
    return false
end

local function TriggerBankHeistAlarm(alarmPos, attacker)
    local alarmEnd = CurTime() + 45
    SetGlobalFloat("tbmg_alarm_until", alarmEnd)

    -- Loud echoing bank security klaxon pulses for 45 seconds!
    sound.Play("ambient/alarms/klaxon1.wav", alarmPos, 115, 100, 1.0)
    timer.Create("TBMG_BankAlarmKlaxon", 1.8, 24, function()
        if CurTime() >= GetGlobalFloat("tbmg_alarm_until", 0) then
            timer.Remove("TBMG_BankAlarmKlaxon")
            return
        end
        sound.Play("ambient/alarms/klaxon1.wav", alarmPos, 110, 102, 0.95)
    end)

    -- Alert all players on screen
    for _, ply in ipairs(player.GetAll()) do
        if IsValid(ply) then
            if TBMG_NotifyEvent then
                TBMG_NotifyEvent(ply, "[BANK ALARM] EXPLOSIVE BREACH AT BANK OF TBMG! 5-STAR SWAT RESPONSE DISPATCHED!")
            end
            if TBMG_SendNotice then
                TBMG_SendNotice(ply, "BANK OF TBMG ALARM! SECURITY DOOR BLOWN OFF — 5 STARS!", "255,55,45", 6.5)
            end
        end
    end

    -- INSTANT 5 WANTED STARS on the player who blew the bank door!
    if IsValid(attacker) and attacker:IsPlayer() and MCPD_POLICE and MCPD_POLICE.SetWantedLevel then
        local curStars = (MCPD_POLICE.GetEntityStars and MCPD_POLICE.GetEntityStars(attacker)) or 0
        local targetStars = math.max(curStars, 5)
        MCPD_POLICE.SetWantedLevel(attacker, targetStars, false, "EXPLOSIVE BANK BREACH — 5-STAR SWAT RESPONSE!", false, false, true)
        if MCPD_POLICE.AlertNearbyForce then
            MCPD_POLICE.AlertNearbyForce(attacker, 4500)
        end
    end
end

--- Called by `ent_tbmg_c4` when Breaching C4 detonates on ANY Bank Security Door (Back Door, Staff Door, or Vault Door)!
function H.OnBankDoorBlown(door, attacker, blastPos, inwardDir)
    if not IsValid(door) then return false end
    if not H.IsBankSecurityDoor(door) then return false end
    if door.TBMG_BlownOff then return true end

    door.TBMG_BlownOff = true
    door.TBMG_BankLocked = false
    door.TBMG_PlayerLocked = false

    local doorCenter = door:WorldSpaceCenter()
    local doorAng = door:GetAngles()
    local dir = inwardDir or (doorCenter - (blastPos or doorCenter)):GetNormalized()
    dir.z = 0
    if dir:LengthSqr() < 0.01 then dir = Vector(0, -1, 0) else dir:Normalize() end

    -- Physically hide & disable collision on the map door so the doorway is blown completely clean off its hinges!
    door:Fire("Unlock")
    door:Fire("Open")
    door:SetNoDraw(true)
    door:SetNotSolid(true)
    door:SetCollisionGroup(COLLISION_GROUP_IN_VEHICLE)

    -- Spawn a real flying physics metal door slab launched violently across the room!
    local slab = ents.Create("prop_physics")
    if IsValid(slab) then
        local isVault = door.TBMG_IsVaultDoor or (door:GetName() == "tbmg_vault_door")
        local mdl = isVault
            and (util.IsValidModel("models/props_phx/construct/metal_plate2x2.mdl") and "models/props_phx/construct/metal_plate2x2.mdl" or "models/props_doors/door03_slotted_left.mdl")
            or (door:GetModel() and util.IsValidModel(door:GetModel()) and string.StartWith(door:GetModel(), "models/") and door:GetModel() or "models/props_doors/door03_slotted_left.mdl")

        slab:SetModel(mdl)
        slab:SetPos(doorCenter + dir * 18)
        slab:SetAngles(isVault and (doorAng + Angle(90, 0, 0)) or doorAng)
        slab:Spawn()
        slab:SetColor(isVault and Color(110, 118, 128) or Color(185, 192, 200))

        local phys = slab:GetPhysicsObject()
        if IsValid(phys) then
            phys:SetMass(isVault and 450 or 160)
            phys:Wake()
            phys:SetVelocity(dir * (isVault and 540 or 680) + Vector(math.Rand(-90, 90), math.Rand(-90, 90), 190))
            phys:AddAngleVelocity(Vector(math.Rand(-320, 320), math.Rand(-320, 320), math.Rand(-260, 260)))
        end
        H.BlownProps[#H.BlownProps + 1] = slab
    end

    -- Heavy metallic hinge-ripping audio + shower of sparks
    sound.Play("physics/metal/metal_box_break1.wav", doorCenter, 108, 82, 1.0)
    sound.Play("physics/metal/metal_solid_impact_hard4.wav", doorCenter, 105, 76, 1.0)
    local ed = EffectData()
    ed:SetOrigin(doorCenter)
    ed:SetNormal(dir)
    ed:SetMagnitude(6)
    ed:SetScale(3.5)
    util.Effect("MetalSpark", ed, true, true)
    util.Effect("ManhackSparks", ed, true, true)

    -- Update linked keycard readers to flashing denied/breached state
    for _, r in ipairs(H.Readers or {}) do
        if IsValid(r) and r.LinkedDoor == door then
            r:SetNWBool("TBMG_ReaderDenied", true)
            r:SetNWFloat("TBMG_ReaderFlashUntil", CurTime() + 45)
        end
    end

    -- INSTANT BANK ALARM + INSTANT 5 WANTED STARS!
    TriggerBankHeistAlarm(doorCenter, attacker)
    return true
end
