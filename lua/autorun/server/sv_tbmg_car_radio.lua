--[[===========================================================================
    TBMG Car Radio & Ignition Controller (Server)
    ---------------------------------------------------------------------------
    • Every car only turns ON when a player gets inside (both TBMG vehicles and
      vanilla GMod driveable vehicles) and shuts OFF when empty/exited.
    • Tracks whether each player is specifically inside a car (ignoring plain
      standalone chairs/pods so scroll wheel & E/R stay normal outside cars).
    • Inside a car:
        - Tap [E] (< 0.35s)   -> Previous Radio Channel (-1)
        - Hold [E] (>= 0.35s) -> Exit Vehicle cleanly
        - Press [R]           -> Next Radio Channel (+1)
        - Scroll Wheel        -> Handled client-side (GTA 5 Radio Wheel)
    • Remembers the last tuned station per car entity.
===========================================================================--]]

if not SERVER then return end

util.AddNetworkString("TBMG_Radio_State")
util.AddNetworkString("TBMG_Radio_Step")
util.AddNetworkString("TBMG_Radio_SetStation")

local STATION_COUNT      = 4   -- 1: TBMG FM, 2: TBMG Interview, 3: TBMG 6 News, 4: Radio Off
local HOLD_EXIT_SECONDS  = 0.35
local ENTER_E_GRACE      = 0.32

local ActiveHoldPlayers  = {}

--- Returns: isCar (bool), carEnt (Entity|nil), isVanillaDriveable (bool)
local function ClassifyVehicle(veh)
    if not IsValid(veh) then return false, nil, false end

    -- TBMG custom vehicles use a hidden prisoner_pod seat parented to the car entity
    if IsValid(veh.TBMG_ParentVehicle) then
        return true, veh.TBMG_ParentVehicle, false
    end

    local cls = string.lower(veh:GetClass() or "")
    if cls == "prop_vehicle_jeep" or cls == "prop_vehicle_airboat" or cls == "prop_vehicle_jalopy" then
        return true, veh, true
    end

    -- Standalone chairs / benches are prisoner_pods with no vehicle parent -> NOT a car!
    if cls == "prop_vehicle_prisoner_pod" then
        local par = veh:GetParent()
        if IsValid(par) then
            local pcls = string.lower(par:GetClass() or "")
            if par.IsSimfphyscar
                or string.find(pcls, "simfphys", 1, true)
                or string.find(pcls, "glide", 1, true)
                or string.find(pcls, "lvs", 1, true)
                or string.find(pcls, "car", 1, true)
                or string.find(pcls, "veh", 1, true) then
                return true, par, false
            end
        end
        return false, nil, false
    end

    return true, veh, true
end

local function SetVanillaEngine(veh, on)
    if not IsValid(veh) then return end
    if on then
        if veh.EnableEngine then veh:EnableEngine(true) end
        if veh.StartEngine then veh:StartEngine(true) end
        veh:Fire("TurnOn")
    else
        if veh.StartEngine then veh:StartEngine(false) end
        if veh.EnableEngine then veh:EnableEngine(false) end
        veh:Fire("TurnOff")
    end
end

local function SendRadioState(ply, inCar, stationIdx)
    if not IsValid(ply) or not ply:IsPlayer() then return end
    net.Start("TBMG_Radio_State")
        net.WriteBool(inCar == true)
        net.WriteUInt(math.Clamp(tonumber(stationIdx) or 1, 1, STATION_COUNT), 4)
    net.Send(ply)
end

local function SendRadioStep(ply, delta)
    if not IsValid(ply) or not ply:IsPlayer() then return end
    net.Start("TBMG_Radio_Step")
        net.WriteInt(delta < 0 and -1 or 1, 4)
    net.Send(ply)
end

local function ClearPlayerCarState(ply, notifyClient)
    if not IsValid(ply) then return end
    local wasInCar = ply._tbmgInCar == true
    ply._tbmgInCar        = false
    ply._tbmgCarEnt       = nil
    ply._tbmgCarSeat      = nil
    ply._tbmgUseDownAt    = nil
    ply._tbmgAllowCarExit = nil
    ActiveHoldPlayers[ply] = nil
    ply:SetNWFloat("TBMG_RadioExitHoldStart", 0)
    if notifyClient and wasInCar then
        SendRadioState(ply, false, STATION_COUNT)
    end
end

-- ============================================================================
-- VANILLA VEHICLE IGNITION: OFF UNTIL PLAYER GETS IN
-- ============================================================================

hook.Add("PlayerSpawnedVehicle", "TBMG_VanillaVehicleOffOnSpawn", function(ply, veh)
    if not IsValid(veh) then return end
    -- Defer 1 tick so TBMG_ConvertSpawnmenuVehicles converts TBMG entries first
    timer.Simple(0, function()
        if not IsValid(veh) then return end
        local isCar, _, isVanilla = ClassifyVehicle(veh)
        if isCar and isVanilla and not IsValid(veh:GetDriver()) then
            SetVanillaEngine(veh, false)
        end
    end)
end)

hook.Add("OnEntityCreated", "TBMG_MapVehicleOffOnSpawn", function(ent)
    if not IsValid(ent) then return end
    local cls = ent:GetClass()
    if cls ~= "prop_vehicle_jeep" and cls ~= "prop_vehicle_airboat" and cls ~= "prop_vehicle_jalopy" then return end
    timer.Simple(0.15, function()
        if IsValid(ent) and not IsValid(ent:GetDriver()) then
            SetVanillaEngine(ent, false)
        end
    end)
end)

-- ============================================================================
-- ENTER / EXIT VEHICLE LIFECYCLE
-- ============================================================================

hook.Add("PlayerEnteredVehicle", "TBMG_CarRadio_Enter", function(ply, veh)
    if not IsValid(ply) or not IsValid(veh) then return end
    local isCar, carEnt, isVanilla = ClassifyVehicle(veh)
    if not isCar then
        ClearPlayerCarState(ply, true)
        return
    end

    if isVanilla then
        SetVanillaEngine(veh, true)
    end

    ply._tbmgInCar        = true
    ply._tbmgCarEnt       = carEnt
    ply._tbmgCarSeat      = veh
    ply._tbmgCarEnterAt   = CurTime()
    ply._tbmgUseDownAt    = nil
    ply._tbmgAllowCarExit = nil
    ActiveHoldPlayers[ply] = nil
    ply:SetNWFloat("TBMG_RadioExitHoldStart", 0)

    local savedStation = IsValid(carEnt) and tonumber(carEnt._tbmgRadioStation) or 1
    savedStation = math.Clamp(savedStation, 1, STATION_COUNT)
    SendRadioState(ply, true, savedStation)
end)

hook.Add("PlayerLeaveVehicle", "TBMG_CarRadio_Leave", function(ply, veh)
    if IsValid(ply) then
        ClearPlayerCarState(ply, true)
    end
    if IsValid(veh) then
        local isCar, _, isVanilla = ClassifyVehicle(veh)
        if isCar and isVanilla then
            timer.Simple(0, function()
                if IsValid(veh) and not IsValid(veh:GetDriver()) then
                    SetVanillaEngine(veh, false)
                end
            end)
        end
    end
end)

hook.Add("PlayerDeath", "TBMG_CarRadio_Death", function(ply)
    ClearPlayerCarState(ply, true)
end)

hook.Add("PlayerSilentDeath", "TBMG_CarRadio_SilentDeath", function(ply)
    ClearPlayerCarState(ply, true)
end)

hook.Add("PlayerDisconnected", "TBMG_CarRadio_Disconnect", function(ply)
    ActiveHoldPlayers[ply] = nil
end)

-- ============================================================================
-- [E] TAP = PREV CHANNEL / HOLD [E] = EXIT CAR,  [R] = NEXT CHANNEL
-- ============================================================================

hook.Add("CanExitVehicle", "TBMG_CarRadio_HoldEToExit", function(veh, ply)
    if not IsValid(ply) or not ply._tbmgInCar then return end
    if not ply:Alive() or ply._tbmgAllowCarExit then return end
    if not ply:KeyDown(IN_USE) then return end

    -- Record E-hold start if CanExitVehicle fires before KeyPress on this tick
    local now = CurTime()
    if not ply._tbmgUseDownAt and now >= (ply._tbmgCarEnterAt or 0) + ENTER_E_GRACE then
        ply._tbmgUseDownAt = now
        ActiveHoldPlayers[ply] = true
        ply:SetNWFloat("TBMG_RadioExitHoldStart", now)
    end
    return false
end)

hook.Add("KeyPress", "TBMG_CarRadio_KeyPress", function(ply, key)
    if not IsValid(ply) or not ply:Alive() or not ply._tbmgInCar or not ply:InVehicle() then return end

    local now = CurTime()
    if key == IN_RELOAD then
        if now < (ply._tbmgRadioNextKey or 0) then return end
        ply._tbmgRadioNextKey = now + 0.10
        SendRadioStep(ply, 1)
    elseif key == IN_USE then
        -- Ignore the initial [E] key press used to enter the vehicle
        if now < (ply._tbmgCarEnterAt or 0) + ENTER_E_GRACE then return end
        if not ply._tbmgUseDownAt then
            ply._tbmgUseDownAt = now
            ActiveHoldPlayers[ply] = true
            ply:SetNWFloat("TBMG_RadioExitHoldStart", now)
        end
    end
end)

hook.Add("KeyRelease", "TBMG_CarRadio_KeyRelease", function(ply, key)
    if key ~= IN_USE or not IsValid(ply) then return end

    local downAt = ply._tbmgUseDownAt
    ply._tbmgUseDownAt = nil
    ActiveHoldPlayers[ply] = nil
    ply:SetNWFloat("TBMG_RadioExitHoldStart", 0)

    if not downAt or not ply._tbmgInCar or not ply:InVehicle() then return end

    local held = CurTime() - downAt
    if held < HOLD_EXIT_SECONDS then
        -- Quick tap [E] -> Previous Radio Channel!
        local now = CurTime()
        if now >= (ply._tbmgRadioNextKey or 0) then
            ply._tbmgRadioNextKey = now + 0.08
            SendRadioStep(ply, -1)
        end
    end
end)

hook.Add("Think", "TBMG_CarRadio_ExitHoldTick", function()
    if next(ActiveHoldPlayers) == nil then return end
    local now = CurTime()
    for ply, _ in pairs(ActiveHoldPlayers) do
        if not IsValid(ply) or not ply:Alive() or not ply._tbmgInCar or not ply:InVehicle() or not ply:KeyDown(IN_USE) then
            ActiveHoldPlayers[ply] = nil
            if IsValid(ply) then
                ply._tbmgUseDownAt = nil
                ply:SetNWFloat("TBMG_RadioExitHoldStart", 0)
            end
        elseif ply._tbmgUseDownAt and (now - ply._tbmgUseDownAt) >= HOLD_EXIT_SECONDS then
            ply._tbmgUseDownAt = nil
            ActiveHoldPlayers[ply] = nil
            ply:SetNWFloat("TBMG_RadioExitHoldStart", 0)
            ply._tbmgAllowCarExit = true
            ply:ExitVehicle()
            ply._tbmgAllowCarExit = nil
        end
    end
end)

-- ============================================================================
-- PERSIST TUNED STATION ON THE CAR ENTITY
-- ============================================================================

net.Receive("TBMG_Radio_SetStation", function(_, ply)
    if not IsValid(ply) or not ply._tbmgInCar or not ply:InVehicle() then return end
    local now = CurTime()
    if now < (ply._tbmgRadioNetLimit or 0) then return end
    ply._tbmgRadioNetLimit = now + 0.04

    local stIdx = math.Clamp(net.ReadUInt(4), 1, STATION_COUNT)
    if IsValid(ply._tbmgCarEnt) then
        ply._tbmgCarEnt._tbmgRadioStation = stIdx
    end
end)
