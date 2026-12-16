--[[ MCPD traffic stops for the other drivers: a patrol car that SEES one speeding, running a red light
     or cutting in lights up and follows; cars already pull over for a siren, so it stops behind them.
     Players are left alone unless they make a nuisance of themselves (see sv_mcpd_police.lua). ]]

if not SERVER then return end

local CARS = { ent_tbmg_civilian_car = true, ent_tbmg_van = true, ent_tbmg_taxi = true }
local active = {}                       -- [cruiser] = the stop it is making

local function Speed(car) return car:GetVelocity():Length2D() end

local function Offence(car, now)
    if car.TBMG_RanRed and now - car.TBMG_RanRed < 3 then return "ran a red light" end
    if car.TBMG_CutOff and now - car.TBMG_CutOff < 3 then return "cut in" end
    local limit = car.TBMG_Highway and TBMG_ROADS.HighwaySpeed or TBMG_ROADS.CityLimit
    if Speed(car) > limit * 1.08 then return "speeding" end
end

local function CanSee(cop, car)
    local tr = util.TraceLine({ start = cop:GetPos() + Vector(0, 0, 50), endpos = car:GetPos() + Vector(0, 0, 40),
        mask = MASK_SOLID_BRUSHONLY })
    return not tr.Hit
end

local function Free(cop)
    return not cop.Dismounted and cop.PatrolMode and not cop.TBMG_Stopping and not IsValid(cop.PlayerDriver)
        and not (cop.GetPursuitTarget and IsValid(cop:GetPursuitTarget()))
        and not (cop.GetSirenActive and cop:GetSirenActive())
end

local function Finish(cop, stop)
    active[cop] = nil
    if IsValid(cop) then
        cop.TBMG_Stopping = nil
        if cop.SetSirenActive then cop:SetSirenActive(false) end
    end
    if IsValid(stop.car) then
        stop.car.TBMG_Stopped, stop.car.TBMG_Reckless, stop.car.TBMG_RanRed, stop.car.TBMG_CutOff = nil, nil, nil, nil
        stop.car.TBMG_NoStopUntil = CurTime() + 60
    end
end

timer.Create("TBMG_Pullovers", 0.5, 0, function()
    if not (TBMG_ROADS and TBMG_ROADS.Driving) then return end
    local now = CurTime()

    for cop, stop in pairs(active) do
        local car = stop.car
        if not IsValid(cop) or not IsValid(car) or now - stop.since > 35 or cop.Dismounted or IsValid(cop.PlayerDriver)
            or (cop.GetPursuitTarget and IsValid(cop:GetPursuitTarget())) then
            Finish(cop, stop)
        else
            local d = cop:GetPos():Distance(car:GetPos())
            if d < 420 and Speed(car) < 25 and Speed(cop) < 25 then
                stop.stopped = stop.stopped or now
                if now - stop.stopped > 7 then Finish(cop, stop) end       -- ticket written
            elseif d > 3200 then
                Finish(cop, stop)                                             -- lost them
            end
        end
    end

    for _, cop in ipairs(ents.FindByClass("ent_mcpd_cruiser")) do
        if IsValid(cop) and Free(cop) then
            for car, t in pairs(TBMG_ROADS.Driving) do
                if IsValid(car) and now - t < 1.5 and CARS[car:GetClass()] and not car.TBMG_Stopped
                    and now >= (car.TBMG_NoStopUntil or 0) and not IsValid(car.PlayerDriver)
                    and cop:GetPos():DistToSqr(car:GetPos()) < 1100 * 1100 then
                    local why = Offence(car, now)
                    if why and CanSee(cop, car) then
                        local stop = { car = car, since = now, why = why }
                        cop.TBMG_Stopping, car.TBMG_Stopped, active[cop] = stop, true, stop
                        break
                    end
                end
            end
        end
    end
end)
