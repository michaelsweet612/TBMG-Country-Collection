AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- Modes: "patrol" (cruising, free to take a job), "tow" (fetching / hauling a wreck),
--        "closure" (parked with cones out), "player" (someone is driving it / left it parked)
local SPECS = {
    tow_truck     = { name = "DOT Tow Truck",     hp = 600,  mass = 2600, cruise = 300, profile = "dot_tow",     player = 560,
                      dyn = { L = 150, maxDeg = 38, latA = 250, accel = 420, brake = 700, rev = 220, grip = 7.2 } },
    flatbed_ts    = { name = "DOT Flatbed (TerraKing)", hp = 650, mass = 2800, cruise = 300, profile = "dot_tow", player = 560,
                      dyn = { L = 160, maxDeg = 38, latA = 250, accel = 420, brake = 700, rev = 220, grip = 7.2 } },
    flatbed_mv    = { name = "DOT Flatbed (MW)",  hp = 650,  mass = 2800, cruise = 300, profile = "dot_tow",     player = 560,
                      dyn = { L = 160, maxDeg = 38, latA = 250, accel = 420, brake = 700, rev = 220, grip = 7.2 } },
    heavy_wrecker = { name = "DOT Heavy Wrecker", hp = 1500, mass = 5200, cruise = 260, profile = "dot_wrecker", player = 460,
                      dyn = { L = 170, maxDeg = 36, latA = 220, accel = 320, brake = 600, rev = 180, grip = 6.6 } },
    dot_truck     = { name = "DOT Truck",         hp = 450,  mass = 1900, cruise = 300, profile = "van",         player = 640,
                      dyn = { L = 134, maxDeg = 40, latA = 300, accel = 500, brake = 780, rev = 250, grip = 8.0 } },
}

local ENGINE = "vehicles/v8/v8_idle_loop1.wav"

function ENT:KeyValue(key, value)
    if key == "tbmg_dot_mode" then self.Mode = value end
    if key == "tbmg_dot_variant" then self.Variant = value end
    if key == "tbmg_dot_side" then self.Side = value end
end

function ENT:Initialize()
    self.Variant = SPECS[self.Variant] and self.Variant or "tow_truck"
    self.Mode = self.Mode or "patrol"
    self.Side = self.Side or "left"      -- which arrow the board shows
    self:SetNWString("TBMG_DOTSide", self.Side)
    local spec = SPECS[self.Variant]

    self.PrintName     = spec.name
    self.MaxHP         = spec.hp
    self.IsDestroyed   = false
    self.IsDOTUnit     = true
    self.AP_IgnoreCones = true          -- they're the ones putting them out
    self.PlayerDriver  = NULL
    self.PlayerSeat    = NULL
    self.TBMG_Dyn      = spec.dyn
    self.RoadTurnBias  = math.Rand(-1, 1)

    self:SetNWString("TBMG_ModelKey", self.Variant)
    self:SetModel(TBMG_VehInfo(self.Variant).model)
    self:SetDriverVariant(math.random(1, 4))
    self:PhysicsInit(SOLID_VPHYSICS)
    self:SetMoveType(MOVETYPE_VPHYSICS)
    self:SetSolid(SOLID_VPHYSICS)
    self:SetUseType(SIMPLE_USE)
    self:SetMaxHealth(spec.hp)
    self:SetHealth(spec.hp)

    local phys = self:GetPhysicsObject()
    if IsValid(phys) then
        phys:SetMass(spec.mass)
        phys:SetMaterial("gmod_ice")
        phys:SetDamping(0.18, 2.2)
        phys:Wake()
    end
    self:SetEngine(self.Mode == "patrol" or self.Mode == "tow")
end

function ENT:SetEngine(on)
    self:SetEngineActive(on)
    if on and not self.EnginePatch then
        self.EnginePatch = CreateSound(self, ENGINE)
        if self.EnginePatch then self.EnginePatch:PlayEx(0.34, self.Variant == "heavy_wrecker" and 70 or 84) end
    elseif not on and self.EnginePatch then
        self.EnginePatch:Stop()
        self.EnginePatch = nil
    end
end

function ENT:OnRemove()
    if self.EnginePatch then self.EnginePatch:Stop() end
    self:StopSound("vehicles/apc/apc_start_loop3.wav")
    if IsValid(self.PlayerSeat) then self.PlayerSeat:Remove() end
    self:PickUpCones()
    if TBMG_CLEAN then
        TBMG_CLEAN.Abort(self)
        TBMG_CLEAN.Cleared(self)
    end
    if self.Load and TBMG_DOT then
        if self.Mode == "player" then TBMG_DOT.Drop(self, self.Load)      -- your car isn't thrown away with your truck
        else TBMG_DOT.Scrap(self.Load) end
    end
end

--- Put a freshly spawned truck on the ground facing the way the player looks
function ENT:Place(yaw)
    local pos = self:GetPos() + Vector(0, 0, 22)
    local ang = Angle(0, yaw - 90, 0)
    self:SetPos(pos)
    self:SetAngles(ang)
    local phys = self:GetPhysicsObject()
    if IsValid(phys) then
        phys:SetPos(pos)
        phys:SetAngles(ang)
        phys:Wake()
    end
    if self.Mode == "closure" then self:CloseRoad() end
end

-- ============================================================================
-- CONES, WORKER AND ROAD CLOSURE
-- ============================================================================

function ENT:AddCone(cone)
    if not IsValid(cone) then return end
    self.MyCones = self.MyCones or {}
    self.MyCones[#self.MyCones + 1] = cone
    self:DeleteOnRemove(cone)
end

function ENT:PickUpCones()
    for _, c in ipairs(self.MyCones or {}) do
        if IsValid(c) then c:Remove() end
    end
    self.MyCones = nil
    if IsValid(self.Worker) then self.Worker:Remove() end
    self.ConeQueue = nil
    if TBMG_DOT then TBMG_DOT.Blocks[self] = nil end
end

function ENT:SpawnWorker(pos, yaw)
    local tr = util.TraceLine({ start = pos + Vector(0, 0, 60), endpos = pos - Vector(0, 0, 120), mask = MASK_SOLID_BRUSHONLY })
    if not tr.Hit or tr.StartSolid then return end
    local npc = ents.Create("npc_citizen")
    if not IsValid(npc) then return end
    npc:SetPos(tr.HitPos + Vector(0, 0, 2))
    npc:SetAngles(Angle(0, yaw, 0))
    npc:SetKeyValue("citizentype", "1")
    npc:SetKeyValue("spawnflags", "1048576")     -- doesn't tag along with players
    npc:Spawn()
    npc:Activate()
    TBMG_DOT.PostWorker(npc, yaw, self.Side)
    self.Worker = npc
    self:DeleteOnRemove(npc)
end

--- Cones go out one at a time, as if somebody were setting them down
function ENT:QueueCones(spots)
    self.ConeQueue, self.NextCone = spots, CurTime() + 0.3
end

--- Where the cones go. "along" is ahead of the truck, "side" to its right; traffic comes from behind.
--- left / right: a taper that pushes traffic that way. both: a V, pass either side. block: straight across.
function ENT:ClosureSpots()
    local nose, right = TBMG_TRAFFIC.GetJeepAxes(self)
    local base = self:GetPos()
    local function At(along, side) return base + nose * along + right * side end
    local spots, kind = {}, self.Side

    if kind == "block" then
        local line = At(-220, 0)
        spots[1] = line
        for _, dir in ipairs({ -1, 1 }) do
            local last = line
            for i = 1, 12 do
                local p = At(-220, dir * i * 55)
                if util.TraceLine({ start = last + Vector(0, 0, 30), endpos = p + Vector(0, 0, 30), mask = MASK_SOLID_BRUSHONLY }).Hit then break end
                if i > 4 then                                        -- at least this wide, then as wide as the road
                    local ok, isRoad = TBMG_TRAFFIC.ProbeRoadSurface(p + Vector(0, 0, 20))
                    if not (ok and isRoad) then break end
                end
                spots[#spots + 1], last = p, p
            end
        end
        local lo, hi = spots[1], spots[1]                        -- the ends of the line, and a bit past them
        for _, p in ipairs(spots) do
            local side = (p - base):Dot(right)
            if side < (lo - base):Dot(right) then lo = p end
            if side > (hi - base):Dot(right) then hi = p end
        end
        self.StopLine = { lo - right * 220, hi + right * 220 }
    elseif kind == "both" then
        spots[1] = At(-462, 0)
        for i = 5, 0, -1 do
            local along, side = -150 - i * 52, 78 - i * 13
            spots[#spots + 1] = At(along, -side)
            spots[#spots + 1] = At(along, side)
        end
        for i = 1, 5 do
            spots[#spots + 1] = At(-150 + i * 66, -78)
            spots[#spots + 1] = At(-150 + i * 66, 78)
        end
    else
        local m = (kind == "right") and -1 or 1
        for i = 6, 0, -1 do spots[#spots + 1] = At(-150 - i * 52, m * (-62 + i * 24)) end
        for i = 1, 5 do spots[#spots + 1] = At(-150 + i * 66, m * -66) end
        spots[#spots + 1] = At(206, m * -30)
        spots[#spots + 1] = At(228, m * 16)
    end

    local post = At(-150, 30)
    if kind == "right" then post = At(-150, -30)
    elseif kind == "both" then post = At(-190, 0)
    elseif kind == "block" then post = At(-165, 0) end
    return spots, post
end

function ENT:CloseRoad()
    local spots, post = self:ClosureSpots()
    self:QueueCones(spots)
    if self.StopLine then TBMG_DOT.Blocks[self] = self.StopLine end
    self:SpawnWorker(post, self:GetAngles().y - 90)          -- facing the traffic
    self:SetNWBool("TBMG_Lights", true)
    self:SetNWBool("TBMG_BoardUp", true)

    timer.Simple(1.5, function()     -- once it has settled on its springs, chock it
        if not IsValid(self) or self.Mode ~= "closure" then return end
        local phys = self:GetPhysicsObject()
        if IsValid(phys) then phys:EnableMotion(false) end
    end)
end

-- ============================================================================
-- TOWING JOB
-- ============================================================================

function ENT:StartTow(wreck)
    self.Mode = "tow"
    self.Wreck = wreck
    self.Stage, self.StageStart = "go", CurTime()
    self.Stuck, self.StuckPos, self.NextStuck = 0, self:GetPos(), CurTime() + 8
    self:SetEngine(true)
    self:SetNWBool("TBMG_Lights", true)
    self:RouteTo(wreck:GetPos())
end

function ENT:RouteTo(goal)
    self.Goal, self.Route, self.RouteIndex = goal, nil, 1
    if TBMG_NAV and TBMG_NAV.Plan then
        TBMG_NAV.Plan(self:GetPos(), goal, function(pts)
            if IsValid(self) and self.Goal == goal and pts and #pts > 1 then self.Route = pts end
        end)
    end
end

--- Drive toward self.Goal, along the planned route when there is one
function ENT:DriveGoal(phys, dt)
    local pos = self:GetPos()
    local aim = self.Goal
    local pts = self.Route
    if pts then
        local i = self.RouteIndex
        while i < #pts and (pts[i] - pos):Length2D() < 260 do i = i + 1 end
        self.RouteIndex = i
        aim = pts[i]
    end
    self:Steer(phys, dt, aim)
end

function ENT:Steer(phys, dt, aim)
    local spec = SPECS[self.Variant]
    local pos = self:GetPos()
    local nose, right = TBMG_TRAFFIC.GetJeepAxes(self)
    local vel = phys:GetVelocity()
    local fwd = vel.x * nose.x + vel.y * nose.y
    if TBMG_AUTOPILOT and TBMG_AUTOPILOT.ComputeDriveCommand then
        local cmd = TBMG_AUTOPILOT.ComputeDriveCommand(self, pos, nose, right, fwd, {
            profile = spec.profile, maxSpeed = self.HaulSpeed or spec.cruise, filter = { self }, goalPos = aim,
            ignoreRedLights = self.HaulSpeed ~= nil,
        })
        TBMG_TRAFFIC.UpdateVehicleSignals(self, cmd.steer, cmd.isBraking, cmd.isReversing, cmd.forcedSignal or 0)
        TBMG_TRAFFIC.ApplyJeepSuspensionPhysics(self, phys, dt, cmd.steer, cmd.targetSpeed, cmd.isReversing)
    else
        local steer, clear = TBMG_TRAFFIC.ComputeRoadSteering(self, pos, nose, right, { self }, aim, false)
        TBMG_TRAFFIC.ApplyJeepSuspensionPhysics(self, phys, dt, steer, clear < 0.48 and 130 or spec.cruise, false)
    end
end

function ENT:Halt(phys, dt)
    TBMG_TRAFFIC.ApplyJeepSuspensionPhysics(self, phys, dt, 0, 0, false)
end

--- Lost or wedged: turn up next to the wreck instead
function ENT:WarpNear(phys, wreck)
    for i = 0, 11 do
        local a = math.rad(i * 30)
        local spot = wreck:GetPos() + Vector(math.cos(a), math.sin(a), 0) * 340
        local tr = util.TraceLine({ start = spot + Vector(0, 0, 80), endpos = spot - Vector(0, 0, 300), mask = MASK_SOLID_BRUSHONLY })
        if tr.Hit and not tr.StartSolid and TBMG_DOT.ClearSpot(tr.HitPos, 110) then
            local ang = Angle(0, (spot - wreck:GetPos()):Angle().y - 90, 0)     -- back end toward the wreck
            self:SetPos(tr.HitPos + Vector(0, 0, 22))
            self:SetAngles(ang)
            phys:SetPos(tr.HitPos + Vector(0, 0, 22))
            phys:SetAngles(ang)
            phys:SetVelocity(vector_origin)
            return
        end
    end
end

--- Cone off the wreck (and its trailer) so traffic goes round
function ENT:ConeScene(wreck)
    local spots = {}
    for _, ent in ipairs({ wreck, wreck.Trailer }) do
        if IsValid(ent) then
            local radius = self.Variant == "heavy_wrecker" and 210 or 150
            local centre = ent:GetPos()
            for i = 0, 7 do
                local a = math.rad(i * 45)
                local spot = centre + Vector(math.cos(a), math.sin(a), 0) * radius
                if (spot - self:GetPos()):Length2D() > 130 then spots[#spots + 1] = spot end
            end
        end
    end
    self:QueueCones(spots)
end

function ENT:Leave()
    self.Stage, self.StageStart = "leave", CurTime()
    self:PickUpCones()
    local spot = TBMG_DOT.FindSpot(self:GetPos(), 1300, 2600)
    local nose = TBMG_TRAFFIC.GetJeepAxes(self)
    self:RouteTo(spot or (self:GetPos() + nose * 2000))
end

function ENT:FinishJob()
    if self.Load then
        TBMG_DOT.Scrap(self.Load)
        self.Load = nil
    end
    self.Wreck, self.Route, self.Goal = nil, nil, nil
    if TBMG_CLEAN then TBMG_CLEAN.Cleared(self) end          -- whatever road litter it carried off
    if self.Dispatched then
        self:Remove()           -- gone round the corner
        return
    end
    self.Mode = "patrol"
    self:SetNWBool("TBMG_Lights", false)
end

function ENT:TowJob(now, phys, dt)
    local wreck = self.Wreck
    if self.Stage == "go" or self.Stage == "load" then
        if not self.Load and (not IsValid(wreck) or IsValid(wreck.PlayerDriver) or wreck.TBMG_Towed) then
            self:Halt(phys, dt)
            self:Leave()
            return
        end
    end

    if self.Stage == "go" then
        local dist = (wreck:GetPos() - self:GetPos()):Length2D()
        if dist < (self.Variant == "heavy_wrecker" and 520 or 430) then
            self.Stage, self.StageStart = "load", now
            self:ConeScene(wreck)
            return
        end
        if now >= self.NextStuck then
            if (self:GetPos() - self.StuckPos):Length2D() < 90 then self.Stuck = self.Stuck + 1 end
            self.NextStuck, self.StuckPos = now + 8, self:GetPos()
        end
        if self.Stuck >= 2 or now - self.StageStart > 45 then
            self.Stuck, self.StageStart = 0, now
            self:WarpNear(phys, wreck)
        end
        if (self.Goal - wreck:GetPos()):Length2D() > 250 then self:RouteTo(wreck:GetPos()) end     -- it moved
        self:DriveGoal(phys, dt)
    elseif self.Stage == "load" then
        self:Halt(phys, dt)
        self:SetNWInt("TBMG_TurnSignal", 3)
        local t = now - self.StageStart
        if t > 4 and not self.Load then
            self.Load = TBMG_DOT.Hook(self, wreck)
        end
        if self.Load and self.Load.attached and t > 8.5 then
            self:SetNWInt("TBMG_TurnSignal", 0)
            self:Leave()
        end
    else
        if self.Drag and self.Drag.wild and TBMG_CLEAN then        -- a long ride through the city first
            TBMG_CLEAN.Roam(self)
            self.StageStart = now
        end
        self:DriveGoal(phys, dt)
        local t = now - self.StageStart
        if now >= (self.NextSeenCheck or 0) then
            self.NextSeenCheck = now + 0.7
            if (t > 5 and not TBMG_DOT.Seen(self:GetPos())) or t > 35 then self:FinishJob() end
        end
    end
end

-- ============================================================================
-- PLAYER DRIVING
-- ============================================================================

function ENT:Use(activator)
    if self.IsDestroyed or not IsValid(activator) or not activator:IsPlayer() or not activator:Alive() then return end
    if IsValid(self.PlayerDriver) or activator:InVehicle() then return end

    local wasMode = self.Mode
    if TBMG_CLEAN then
        TBMG_CLEAN.Abort(self)
        TBMG_CLEAN.Cleared(self)
    end
    self:SetNWBool("TBMG_BoardUp", false)
    self.Mode = "player"
    self.Wreck, self.Route, self.Dispatched = nil, nil, false
    self:PickUpCones()
    self:SetNWInt("TBMG_TurnSignal", 0)
    local phys = self:GetPhysicsObject()
    if IsValid(phys) then phys:EnableMotion(true) end
    self:SetEngine(true)

    local seat = TBMG_VehSeatPos(self.Variant)
    local hint = self.Variant == "dot_truck" and "[DOT Truck] W/A/S/D drive, Left click lights, [R] horn, [E] exit."
        or "[DOT] Back up to a vehicle and Left click to load it (click again to unload). [R] horn, [E] exit."
    if not (TBMG_TRAFFIC and TBMG_TRAFFIC.EnterStolenVehicle(self, activator, seat, Angle(0, 0, 0), hint)) then
        self.Mode = wasMode
    end
end

function ENT:OnPlayerExitVehicle()
    self:SetEngine(false)
    local phys = self:GetPhysicsObject()
    if IsValid(phys) then phys:SetMaterial("metalvehicle") end
end

--- The closest vehicle behind the truck that it could carry
function ENT:FindBehind(ply)
    local back = self:LocalToWorld(Vector(0, -230, 30))
    local best, bestDist, tooBig = nil, 420 * 420, false
    for class, kind in pairs(TBMG_DOT.Towable) do
        for _, ent in ipairs(ents.FindByClass(class)) do
            if ent ~= self and not ent.TBMG_Towed and not IsValid(ent.PlayerDriver) then
                local d = ent:GetPos():DistToSqr(back)
                if d < bestDist then
                    if (kind == "heavy_wrecker" or ent.IsArmored) and self.Variant ~= "heavy_wrecker" then tooBig = true
                    else best, bestDist = ent, d end
                end
            end
        end
    end
    if not best and IsValid(ply) then
        ply:ChatPrint(tooBig and "[DOT] That one needs the Heavy Wrecker." or "[DOT] Nothing behind you to load.")
    end
    return best
end

function ENT:OnPlayerHornOrSiren(ply, key)
    if key == IN_RELOAD then
        self:EmitSound("ambient/alarms/klaxon1.wav", 80, self.Variant == "heavy_wrecker" and 80 or 100, 0.5)
        return
    end
    if self.Variant == "dot_truck" then
        self:SetNWBool("TBMG_Lights", not self:GetNWBool("TBMG_Lights", false))
        return
    end
    if CurTime() < (self.NextWinch or 0) then return end
    self.NextWinch = CurTime() + 3.2
    if self.Load then
        TBMG_DOT.Drop(self, self.Load)
        self.Load = nil
        self:SetNWBool("TBMG_Lights", false)
        return
    end
    local target = self:FindBehind(ply)
    if target then
        self.Load = TBMG_DOT.Hook(self, target)
        self:SetNWBool("TBMG_Lights", true)
    end
end

function ENT:OnTakeDamage(dmginfo)
    local dmg = dmginfo:GetDamage()
    if dmg <= 0 or self.IsDestroyed then return end
    self:SetHealth(self:Health() - dmg)
    if self:Health() > 0 then return end
    self.IsDestroyed = true
    self:Ignite(8)
    self:PickUpCones()
    if TBMG_CLEAN then
        TBMG_CLEAN.Abort(self)
        TBMG_CLEAN.Cleared(self)
    end
    if self.Load then
        TBMG_DOT.Drop(self, self.Load)
        self.Load = nil
    end
    self:SetEngine(false)
    self:SetNWBool("TBMG_Lights", false)
    self:SetNWInt("TBMG_TurnSignal", 0)
    local phys = self:GetPhysicsObject()
    if IsValid(phys) then
        phys:EnableMotion(true)
        phys:SetMaterial("metalvehicle")
    end
end

function ENT:Think()
    local now = CurTime()
    local dt = 0.025
    local phys = self:GetPhysicsObject()
    if not IsValid(phys) or not TBMG_TRAFFIC or not TBMG_DOT then
        self:NextThink(now + 0.25)
        return true
    end

    if self.Load then TBMG_DOT.Winch(self, self.Load) end
    if self.Drag and TBMG_CLEAN then TBMG_CLEAN.Haul(self) end

    if self.ConeQueue and now >= self.NextCone then
        local spot = table.remove(self.ConeQueue, 1)
        if spot then
            self:AddCone(TBMG_DOT.PlaceConeFrom(self:GetPos(), spot))
            self.NextCone = now + 0.3
        else
            self.ConeQueue = nil
        end
    end

    if IsValid(self.PlayerDriver) then
        phys:Wake()
        TBMG_TRAFFIC.DriveStolenJeep(self, phys, dt, SPECS[self.Variant].player)
        self:NextThink(now)
        return true
    end

    if self.IsDestroyed or self.Mode == "player" or self.Mode == "closure" or (TBMG_IsAIDisabled and TBMG_IsAIDisabled()) then
        self:NextThink(now + 0.05)
        return true
    end

    if self.Mode == "clean" then                     -- road litter job (sv_tbmg_cleanup.lua)
        if TBMG_CLEAN then TBMG_CLEAN.TruckThink(self, now, phys, dt) end
        self:NextThink(now + dt)
        return true
    end

    phys:Wake()
    if self.Mode == "tow" then
        self:TowJob(now, phys, dt)
    else
        self:Steer(phys, dt, nil)
    end
    self:NextThink(now + dt)
    return true
end
