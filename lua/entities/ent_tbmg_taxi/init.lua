AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

--[[===========================================================================
    TBMG TAXI: a Crown Victoria cab with an NPC driver.
      • Drives around on its own (same road AI as civilian traffic).
      • Press [E] at it to get in the back (from a distance, [E] flags it down).
      • The rider picks a spot on a map and the driver takes them there, using
        the route planner in sv_tbmg_nav.lua.
===========================================================================--]]

util.AddNetworkString("TBMG_TaxiMenu")
util.AddNetworkString("TBMG_TaxiGo")
util.AddNetworkString("TBMG_TaxiStop")
util.AddNetworkString("TBMG_TaxiRoute")

local DRIVERS = 6
local CRUISE_TRIP, LATERAL, BRAKING = 420, 230, 260   -- trip speed, cornering and slowing limits
local WHEELBASE, FULL_LOCK = 128, math.rad(42)

local function Say(ply, text)
    if IsValid(ply) then ply:ChatPrint("[TbMg Taxi] " .. text) end
end

local function Flat(a, b)
    return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2)
end

function ENT:Initialize()
    self.MaxHP             = 240
    self.IsCivilianTraffic = true
    self.IsDestroyed       = false
    self.PlayerDriver      = NULL   -- never set: the NPC always drives
    self.PlayerSeat        = NULL
    self.SmoothSteer       = 0
    self.RoadTurnBias      = math.Rand(-1, 1)
    self.NextBiasFlip      = CurTime() + math.Rand(5, 11)
    self.ReverseUntil      = 0
    self.ReverseSign       = 1
    self.NextHornTime      = 0
    self.WaitUntil         = 0

    local info = TBMG_VehInfo("taxi")
    self:SetModel(info.model)
    self:SetDriverVariant(math.random(1, DRIVERS))
    self:SetEngineActive(true)
    self:SetTaxiState(TBMG_TAXI_CRUISE)

    self:PhysicsInit(SOLID_VPHYSICS)
    self:SetMoveType(MOVETYPE_VPHYSICS)
    self:SetSolid(SOLID_VPHYSICS)
    self:SetUseType(SIMPLE_USE)
    self:SetHealth(self.MaxHP)
    self:SetMaxHealth(self.MaxHP)

    local phys = self:GetPhysicsObject()
    if IsValid(phys) then
        phys:SetMass(1360)
        phys:SetMaterial("gmod_ice")
        phys:SetDamping(0.18, 2.1)
        phys:Wake()
    end

    self.EnginePatch = CreateSound(self, "vehicles/v8/v8_idle_loop1.wav")
    if self.EnginePatch then self.EnginePatch:PlayEx(0.3, 96) end
end

function ENT:OnRemove()
    if self.EnginePatch then self.EnginePatch:Stop() self.EnginePatch = nil end
    if IsValid(self.PlayerSeat) then self.PlayerSeat:Remove() end
end

--- Stop and wait for someone (spawned from the menu, or flagged down)
function ENT:Wait(seconds)
    if self.IsDestroyed or IsValid(self.Rider) then return end
    self.WaitUntil = CurTime() + seconds
    self:SetTaxiState(TBMG_TAXI_WAITING)
end

-- ------------------------------------------------------------------ riders
function ENT:Board(ply)
    if self.IsDestroyed or IsValid(self.Rider) then return end
    if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() or ply:InVehicle() then return end
    if CurTime() < (ply.TBMG_NextVehEnter or 0) then return end
    ply.TBMG_NextVehEnter = CurTime() + 0.6

    local seat = ents.Create("prop_vehicle_prisoner_pod")
    if not IsValid(seat) then return end
    seat:SetModel("models/nova/airboat_seat.mdl")
    seat:SetKeyValue("vehiclescript", "scripts/vehicles/prisoner_pod.txt")
    seat:SetPos(self:LocalToWorld(self.RiderSeat))
    seat:SetAngles(self:LocalToWorldAngles(Angle(0, 0, 0)))
    seat:Spawn()
    seat:Activate()
    seat:SetNoDraw(true)
    seat:DrawShadow(false)
    seat:SetSolid(SOLID_NONE)
    seat:SetCollisionGroup(COLLISION_GROUP_IN_VEHICLE)
    seat:SetParent(self)
    seat.DoNotDuplicate     = true
    seat.TBMG_ParentVehicle = self
    seat:SetNWBool("TBMG_IsTBMGSeat", true)
    seat:SetNWBool("TBMG_IsTaxiSeat", true)
    seat:SetNWEntity("TBMG_ParentVehicle", self)

    self.PlayerSeat = seat
    self.Rider      = ply
    self:SetPassenger(ply)
    self:SetFare(3)
    self:SetDistLeft(0)
    self:SetTaxiState(TBMG_TAXI_ASKING)
    self.Route = nil
    ply:EnterVehicle(seat)
    self:EmitSound("vo/npc/male01/hi0" .. math.random(1, 2) .. ".wav", 70, 100)
    self:SendMenu(ply)
end

function ENT:Use(activator)
    self:Board(activator)
end

--- Called by the traffic code when the rider presses E to get out
function ENT:OnPlayerExitVehicle(ply)
    if ply ~= self.Rider then return end
    ply.TBMG_NextVehEnter = CurTime() + 1     -- the same [E] press must not put them straight back in
    Say(ply, string.format("That's $%.2f on the meter. Have a good one!", self:GetFare()))
    self:EndRide()
    -- Get out on the kerb side if there is room
    timer.Simple(0.05, function()
        if not IsValid(self) or not IsValid(ply) or not ply:Alive() or ply:InVehicle() then return end
        local _, right = TBMG_TRAFFIC.GetJeepAxes(self)
        local goal = self:GetPos() + right * 76 + Vector(0, 0, 14)
        local tr = util.TraceHull({ start = self:GetPos() + Vector(0, 0, 42), endpos = goal, mins = Vector(-16, -16, 0),
            maxs = Vector(16, 16, 72), filter = { self, ply }, mask = MASK_PLAYERSOLID })
        if not tr.Hit then ply:SetPos(goal) end
    end)
end

function ENT:EndRide()
    self.Rider  = nil
    self.Route  = nil
    self.PlanId = (self.PlanId or 0) + 1
    self:SetPassenger(NULL)
    self:SetDistLeft(0)
    if IsValid(self.PlayerSeat) and not IsValid(self.PlayerSeat:GetDriver()) then self.PlayerSeat:Remove() end
    self.PlayerSeat = NULL
    self.WaitUntil  = CurTime() + 4
    self:SetTaxiState(TBMG_TAXI_WAITING)
end

function ENT:OnPlayerHornOrSiren(ply, key)
    if key == IN_RELOAD and ply == self.Rider then self:SendMenu(ply) end
end

-- ------------------------------------------------------------------ destinations
local PLACE_CLASSES = {
    { "info_player_start",         "Spawn point" },
    { "ent_mcpd_terminal",         "Police terminal" },
    { "ent_tbmg_atm",              "Cash machine" },
    { "ent_tbmg_hotdog_stand",     "Hot dog stand" },
    { "ent_tbmg_shop_building",    "Shop" },
    { "ent_mcpd_shooting_range",   "Shooting range" },
}

function ENT:SendMenu(ply)
    local places = {}
    local pos = self:GetPos()
    for _, info in ipairs(PLACE_CLASSES) do
        local found = ents.FindByClass(info[1])
        table.sort(found, function(a, b) return a:GetPos():DistToSqr(pos) < b:GetPos():DistToSqr(pos) end)
        for i = 1, math.min(#found, 2) do
            places[#places + 1] = { info[2] .. (i > 1 and " (2)" or ""), found[i]:GetPos() }
        end
    end
    for _, other in ipairs(player.GetAll()) do
        if other ~= ply and other:Alive() then places[#places + 1] = { other:Nick(), other:GetPos() } end
    end

    net.Start("TBMG_TaxiMenu")
        net.WriteEntity(self)
        net.WriteUInt(math.min(#places, 24), 5)
        for i = 1, math.min(#places, 24) do
            net.WriteString(places[i][1])
            net.WriteVector(places[i][2])
        end
    net.Send(ply)
end

local function SendRoute(self, ply, pts)
    local count = math.min(#pts, 160)
    net.Start("TBMG_TaxiRoute")
        net.WriteEntity(self)
        net.WriteUInt(count, 8)
        for i = 1, count do
            net.WriteVector(pts[math.floor((i - 1) / math.max(1, count - 1) * (#pts - 1)) + 1])
        end
    net.Send(ply)
end

local function PathLength(pts, from)
    local len = 0
    for i = math.max(2, (from or 1) + 1), #pts do len = len + Flat(pts[i - 1], pts[i]) end
    return len
end

--- Plan a route to goal and set off. replan = true while already on the way.
function ENT:DriveTo(goal, replan)
    self.PlanId = (self.PlanId or 0) + 1
    local id = self.PlanId
    self.Goal = goal
    self:SetDestination(goal)
    self:SetTaxiState(TBMG_TAXI_PLANNING)
    if not replan then self.StuckCount = 0 end

    TBMG_NAV.Plan(self:GetPos(), goal, function(pts, reached)
        if not IsValid(self) or self.PlanId ~= id or not IsValid(self.Rider) then return end
        if not pts or #pts < 2 or PathLength(pts) < 120 then
            self:SetTaxiState(TBMG_TAXI_ASKING)
            if pts and reached then Say(self.Rider, "You're already there.")
            else Say(self.Rider, "I can't find a road that way. Pick somewhere else.") end
            return
        end
        if not reached and not replan then
            Say(self.Rider, string.format("I can't drive right up to it. I'll get as close as I can (about %s short).",
                TBMG_DistanceFor(self.Rider, pts[#pts]:Distance(goal))))
        elseif not replan then
            Say(self.Rider, "Sure thing. Sit back.")
        end
        self.Route      = pts
        self.RouteIndex = 1
        self.StuckCheck = CurTime() + 2.5
        self.StuckPos   = self:GetPos()
        self.BlockedFor = 0
        self:SetTaxiState(TBMG_TAXI_DRIVING)
        SendRoute(self, self.Rider, pts)
    end)
end

local function RiderTaxi(ply, ent)
    return IsValid(ent) and ent:GetClass() == "ent_tbmg_taxi" and ent.Rider == ply
        and ply:InVehicle() and ply:GetVehicle() == ent.PlayerSeat and not ent.IsDestroyed
end

-- Height of the street under a point the rider clicked on the map
local function StreetAt(x, y, nearZ)
    local function Down(top)
        local tr = util.TraceLine({ start = Vector(x, y, top), endpos = Vector(x, y, nearZ - 6000), mask = MASK_SOLID_BRUSHONLY })
        if tr.Hit and not tr.StartSolid and not tr.HitSky then return tr.HitPos end
    end
    return Down(nearZ + 220) or Down(nearZ + 3000) or Vector(x, y, nearZ)
end

net.Receive("TBMG_TaxiGo", function(_, ply)
    local ent = net.ReadEntity()
    local pos = net.ReadVector()
    local findGround = net.ReadBool()
    if not RiderTaxi(ply, ent) then return end
    if CurTime() < (ply.TBMG_NextTaxiOrder or 0) then return end
    ply.TBMG_NextTaxiOrder = CurTime() + 1
    if not (math.abs(pos.x) < 33000 and math.abs(pos.y) < 33000 and math.abs(pos.z) < 33000) then return end
    if findGround then pos = StreetAt(pos.x, pos.y, ent:GetPos().z) end
    ent:DriveTo(pos)
end)

net.Receive("TBMG_TaxiStop", function(_, ply)
    local ent = net.ReadEntity()
    if not RiderTaxi(ply, ent) then return end
    ent.PlanId = (ent.PlanId or 0) + 1
    ent.Route = nil
    ent:SetTaxiState(TBMG_TAXI_ASKING)
    ent:SetDistLeft(0)
end)

-- [E] from a few steps away: get in. From further off: flag the taxi down.
hook.Add("KeyPress", "TBMG_TaxiHail", function(ply, key)
    if key ~= IN_USE or not IsValid(ply) or not ply:Alive() or ply:InVehicle() then return end
    local ent = ply:GetEyeTrace().Entity
    if not IsValid(ent) or ent:GetClass() ~= "ent_tbmg_taxi" or IsValid(ent.Rider) or ent.IsDestroyed then return end
    local dist = ply:GetPos():Distance(ent:GetPos())
    if dist <= 190 then
        ent:Board(ply)
    elseif dist <= 1500 and ent:GetTaxiState() == TBMG_TAXI_CRUISE then
        ent:Wait(25)
        Say(ply, "Taxi stopping for you. Walk up and press [E].")
    end
end)

-- ------------------------------------------------------------------ driving
function ENT:Apply(phys, dt, steer, speed, reversing, signal)
    local braking = math.abs(speed) < math.abs(self.LastFwd or 0) - 40 or speed == 0
    TBMG_TRAFFIC.UpdateVehicleSignals(self, steer, braking, reversing, signal or 0)
    self.LastFwd = TBMG_TRAFFIC.ApplyJeepSuspensionPhysics(self, phys, dt, steer, speed, reversing)
end

-- How far (0..1) a car-width sweep gets in a direction, and what it hit
function ENT:Feel(from, dir, len, half)
    local tr = util.TraceHull({ start = from, endpos = from + dir * len, mins = Vector(-half, -half, -6),
        maxs = Vector(half, half, 22), filter = { self, self.PlayerSeat, self.Rider }, mask = MASK_SOLID })
    return tr.Hit and tr.Fraction or 1, tr
end

function ENT:Arrive(note)
    self.Route = nil
    self:SetDistLeft(0)
    self:SetTaxiState(TBMG_TAXI_ARRIVED)
    self:EmitSound("buttons/bell1.wav", 70, 100)
    Say(self.Rider, note .. string.format(" Fare: $%.2f. Press [E] to get out, or [R] for somewhere else.", self:GetFare()))
end

function ENT:FollowRoute(phys, dt)
    local now   = CurTime()
    local pts   = self.Route
    local pos   = self:GetPos()
    local nose, right = TBMG_TRAFFIC.GetJeepAxes(self)
    local vel   = phys:GetVelocity()
    local fwd   = vel.x * nose.x + vel.y * nose.y
    local speed = math.abs(fwd)

    -- Where we are on the route
    local i, best = self.RouteIndex, Flat(pos, pts[self.RouteIndex])
    for k = self.RouteIndex + 1, math.min(#pts, self.RouteIndex + 10) do
        local d = Flat(pos, pts[k])
        if d < best then i, best = k, d end
    end
    local moved = 0
    for k = self.RouteIndex + 1, i do moved = moved + Flat(pts[k - 1], pts[k]) end
    self.RouteIndex = i
    self:SetFare(self:GetFare() + moved * 0.0012)

    local remain = PathLength(pts, i) + best
    self:SetDistLeft(remain)
    if remain < 120 or (i >= #pts - 1 and best < 170) then
        self:Apply(phys, dt, 0, 0, false)
        if speed < 25 then self:Arrive("Here we are.") end
        return
    end
    if best > 420 and now > (self.NextReplan or 0) then     -- knocked well off the route
        self.NextReplan = now + 4
        self:DriveTo(self.Goal, true)
        return
    end

    -- Aim at a point a little way ahead
    local look = math.Clamp(90 + speed * 0.42, 110, 250)
    local aim, run = pts[#pts], 0
    for k = i + 1, #pts do
        run = run + Flat(pts[k - 1], pts[k])
        if run >= look then aim = pts[k] break end
    end
    local to = aim - pos
    local ahead, side = to.x * nose.x + to.y * nose.y, to.x * right.x + to.y * right.y
    local alpha = math.atan2(-side, ahead)                   -- + = it is to our left

    local front = pos + Vector(0, 0, 36) + nose * 112
    local rear  = pos + Vector(0, 0, 36) - nose * 112

    if now < (self.BackUntil or 0) then                      -- backing out of trouble
        if self:Feel(rear, -nose, 34, 30) < 1 then self.BackUntil = 0 end
        self:Apply(phys, dt, self.BackSteer or 0, -120, true)
        return
    end

    -- Facing the wrong way, or too tight to turn in one go: three point turn
    if math.abs(alpha) < 0.5 then self.Backs = 0 end
    if math.abs(alpha) > 0.6 and speed < 140 and (self.Backs or 0) < 9 then
        local turn = alpha > 0 and 1 or -1
        local blocked = self:Feel(front, nose, 46, 30) < 1
        if blocked then
            self.Backs = (self.Backs or 0) + 1
            self.BackUntil, self.BackSteer = now + 1.2, -turn
            self:Apply(phys, dt, -turn, -120, true)
            return
        end
        if math.abs(alpha) > 1.95 then
            self:Apply(phys, dt, turn, 120, false)
            self.StuckCheck, self.StuckPos = now + 2.5, pos
            return
        end
    end

    local dist = math.max(60, math.sqrt(ahead * ahead + side * side))
    local steer = math.Clamp(math.atan(2 * math.sin(alpha) / dist * WHEELBASE) / FULL_LOCK, -1, 1)

    -- Slow for bends coming up, and for the end of the trip
    local want = CRUISE_TRIP
    local along = 0
    for k = i + 1, math.min(#pts - 2, i + 9), 1 do
        along = along + Flat(pts[k - 1], pts[k])
        local a = pts[math.max(i, k - 1)] - pts[math.max(i, k - 2)]
        local b = pts[k + 2] - pts[k]
        local bend = math.abs(math.rad(math.AngleDifference(b:Angle().y, a:Angle().y)))
        if bend > 0.2 and a:LengthSqr() > 1 then
            local corner = math.sqrt(LATERAL * 170 / bend)
            want = math.min(want, math.sqrt(corner * corner + 2 * BRAKING * math.max(0, along - 60)))
        end
    end
    want = math.min(want, math.sqrt(2 * BRAKING * math.max(0, remain - 110)) + 55)
    want = math.max(110, want * (1 - math.min(0.55, math.abs(alpha) * 0.45)))

    -- Feel for walls: ahead, and a little to each side to stay off the kerbs
    local len = 60 + speed * 0.35
    local lDir = (nose * 0.88 - right * 0.47):GetNormalized()
    local rDir = (nose * 0.88 + right * 0.47):GetNormalized()
    local lf, lt = self:Feel(front, lDir, len, 12)
    local rf, rt = self:Feel(front, rDir, len, 12)
    if lt.HitWorld then steer = steer - (1 - lf) * 0.55 end
    if rt.HitWorld then steer = steer + (1 - rf) * 0.55 end
    local cf, ct = self:Feel(front, nose, 50 + speed * 0.55, 30)
    if ct.HitWorld then want = math.min(want, 80 + cf * 320) end
    steer = math.Clamp(steer, -1, 1)

    -- People, traffic and sirens
    local signal = 0
    local yielding, pullSteer, pullSpeed, sirenSignal = TBMG_TRAFFIC.CheckEmergencySirenYield(self, pos, nose, right)
    if yielding then
        steer, want, signal = pullSteer, pullSpeed, sirenSignal
        self.StuckCheck, self.StuckPos = now + 2.5, pos
    else
        if TBMG_DOT and TBMG_DOT.Detour then steer, want = TBMG_DOT.Detour(pos, nose, right, steer, want, 52, 104) end
        local cap = TBMG_TRAFFIC.ComputeTrafficFollowSpeed(self, pos, nose, want)
        if cap then want = math.min(want, cap) end
    end

    -- Stuck behind something that won't move: honk, then find another way
    if not yielding and want < 25 then
        self.BlockedFor = (self.BlockedFor or 0) + dt
        if self.BlockedFor > 3 and now > self.NextHornTime then
            self.NextHornTime = now + 4
            self:EmitSound("ambient/alarms/klaxon1.wav", 74, 126, 0.35, CHAN_AUTO)
        end
    else
        self.BlockedFor = 0
    end

    local stuck = (self.BlockedFor or 0) > 9
    if now >= (self.StuckCheck or 0) then
        if want > 60 and Flat(pos, self.StuckPos or pos) < 34 then stuck = true end
        self.StuckCheck, self.StuckPos = now + 2.5, pos
    end
    if stuck then
        self.BlockedFor, self.Backs = 0, 0
        self.StuckCount = (self.StuckCount or 0) + 1
        TBMG_NAV.Avoid(pos + nose * 180, 45)
        if self.StuckCount >= 5 then
            self:Apply(phys, dt, 0, 0, false)
            self:Arrive("Road's blocked, this is as far as I can take you.")
            return
        end
        self.BackUntil, self.BackSteer = now + 1.4, -steer
        self.NextReplan = now + 1.6
        self.ReplanAt = now + 1.5
    end
    if self.ReplanAt and now >= self.ReplanAt then
        self.ReplanAt = nil
        self:DriveTo(self.Goal, true)
        return
    end

    self:Apply(phys, dt, steer, want, false, signal)
end

function ENT:Cruise(phys, dt)
    local now = CurTime()
    local pos = self:GetPos()
    local nose, right = TBMG_TRAFFIC.GetJeepAxes(self)

    if now >= self.NextBiasFlip then
        self.NextBiasFlip = now + math.Rand(5, 11)
        self.RoadTurnBias = math.Rand(-1, 1)
    end

    local yielding, pullSteer, pullSpeed, signal = TBMG_TRAFFIC.CheckEmergencySirenYield(self, pos, nose, right)
    if yielding then
        self:Apply(phys, dt, pullSteer, pullSpeed, false, signal)
        return
    end

    local vel = phys:GetVelocity()
    local fwd = vel.x * nose.x + vel.y * nose.y
    if TBMG_AUTOPILOT and TBMG_AUTOPILOT.ComputeDriveCommand then
        local cmd = TBMG_AUTOPILOT.ComputeDriveCommand(self, pos, nose, right, fwd, { profile = "sedan", maxSpeed = 300, filter = { self } })
        TBMG_TRAFFIC.UpdateVehicleSignals(self, cmd.steer, cmd.isBraking, cmd.isReversing, cmd.forcedSignal or 0)
        self.LastFwd = TBMG_TRAFFIC.ApplyJeepSuspensionPhysics(self, phys, dt, cmd.steer, cmd.targetSpeed, cmd.isReversing)
    else
        local steer, clear = TBMG_TRAFFIC.ComputeRoadSteering(self, pos, nose, right, { self }, nil, false)
        self:Apply(phys, dt, steer, clear < 0.48 and 160 or 280, false)
    end
end

function ENT:Think()
    local now = CurTime()
    local dt  = 0.025
    local phys = self:GetPhysicsObject()

    if self.IsDestroyed or not IsValid(phys) or not TBMG_TRAFFIC then
        self:NextThink(now + 0.25)
        return true
    end

    -- Rider died, left the server or was pulled out some other way
    if self.Rider ~= nil and (not IsValid(self.Rider) or not self.Rider:Alive() or not IsValid(self.PlayerSeat) or self.Rider:GetVehicle() ~= self.PlayerSeat) then
        self:EndRide()
    end

    local state = self:GetTaxiState()
    local frozen = TBMG_IsAIDisabled and TBMG_IsAIDisabled()
    phys:Wake()

    if frozen then
        self:Apply(phys, dt, 0, 0, false)
    elseif state == TBMG_TAXI_CRUISE then
        self:Cruise(phys, dt)
    elseif state == TBMG_TAXI_DRIVING and self.Route then
        self:FollowRoute(phys, dt)
    else
        self:Apply(phys, dt, 0, 0, false)
        if state == TBMG_TAXI_WAITING and now >= self.WaitUntil then self:SetTaxiState(TBMG_TAXI_CRUISE) end
    end

    self:NextThink(now + dt)
    return true
end

function ENT:OnTakeDamage(dmginfo)
    local dmg = dmginfo:GetDamage()
    if dmg <= 0 or self.IsDestroyed then return end
    self:SetHealth(self:Health() - dmg)
    if self:Health() > 0 then return end

    self.IsDestroyed = true
    self:SetEngineActive(false)
    self:SetNWInt("TBMG_TurnSignal", 3)
    self:Ignite(8)
    if self.EnginePatch then self.EnginePatch:Stop() self.EnginePatch = nil end
    local rider = self.Rider
    if IsValid(rider) and rider:InVehicle() then
        rider:ExitVehicle()
        Say(rider, "The cab's wrecked!")
    end
    self:EndRide()
    local phys = self:GetPhysicsObject()
    if IsValid(phys) then phys:SetMaterial("metalvehicle") end
    timer.Simple(18, function() if IsValid(self) and not self.TBMG_DOTClaimed then self:Remove() end end)
end
