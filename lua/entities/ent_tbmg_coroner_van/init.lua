--[[===========================================================================
    The Coroner — MCPD Crime Scene & Body Recovery Van
    "Cleaning up scenes and crime scenes for MCPD"
    ---------------------------------------------------------------------------
    • Uses TBMG_AUTOPILOT (profile = "van") to drive cleanly along roads.
    • Arrives at unrevived bodies, stops with amber flashers + hazards, deploys
      an MCPD Coroner Officer who inspects each body and zips it into a black
      body bag that lifts itself into the back of the van (all of them in one
      visit), re-boards, and drives off around the corner before disappearing.
    • Stealable/drivable by the player via [E] ([R] toggles amber flashers).
===========================================================================--]]

AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

function ENT:Initialize()
    self:SetModel(TBMG_VehInfo("coroner_van").model)
    self:PhysicsInit(SOLID_VPHYSICS)
    self:SetMoveType(MOVETYPE_VPHYSICS)
    self:SetSolid(SOLID_VPHYSICS)
    self:SetUseType(SIMPLE_USE)

    local phys = self:GetPhysicsObject()
    if IsValid(phys) then
        phys:SetMass(1680)
        phys:SetMaterial("gmod_ice")
        phys:Wake()
    end

    self:SetMaxHealth(440)
    self:SetHealth(440)
    self:SetEngineActive(true)
    self:SetSirenActive(false)
    self:SetNWString("TBMG_VehicleType", "coroner_van")

    self.IsCoronerVan     = true
    self.SpawnTime        = CurTime()
    self.DispatchStartTime = CurTime()
    self.DispatchState    = "patrol" -- "enroute" | "on_scene" | "departing" | "patrol"
    self.DispatchPos      = nil
    self.BodyRecord       = nil
    self.SceneBodies      = {}
    self.LoadedCount      = 0
    self.IsAutoDispatched = false
    self.BodyLoaded       = false
    self.DeployedNow      = false
    self.DeployedOfficer  = nil
    self.BailedOut        = false
    self.IsDestroyed      = false
    self.NextHornTime     = CurTime() + 4

    self.EnginePatch = CreateSound(self, "vehicles/v8/v8_idle_loop1.wav")
    if self.EnginePatch then self.EnginePatch:PlayEx(0.32, 86) end
end

function ENT:StartFlashers()
    self:SetSirenActive(true)
end

function ENT:StopFlashers()
    self:SetSirenActive(false)
end

function ENT:AddSceneBody(bodyRec)
    if not bodyRec then return end
    self.SceneBodies = self.SceneBodies or {}
    for _, existing in ipairs(self.SceneBodies) do
        if existing == bodyRec then return end
    end
    table.insert(self.SceneBodies, bodyRec)
    if not self.BodyRecord or not IsValid(self.BodyRecord.ragdoll) or self.BodyRecord.state == "resolved" then
        self.BodyRecord = bodyRec
        if IsValid(bodyRec.ragdoll) then
            self.DispatchPos = bodyRec.ragdoll:GetPos()
            self.ParkGoalPos = nil
        elseif bodyRec.reportedPos then
            self.DispatchPos = bodyRec.reportedPos
            self.ParkGoalPos = nil
        end
    end
end

function ENT:AssignBodyCall(bodyRec, isAuto)
    self.BodyRecord        = bodyRec
    self.SceneBodies       = bodyRec and { bodyRec } or {}
    self.LoadedCount       = 0
    self.ParkGoalPos       = nil
    self.DispatchStartTime = CurTime()
    self.DispatchPos       = bodyRec and (IsValid(bodyRec.ragdoll) and bodyRec.ragdoll:GetPos() or bodyRec.reportedPos) or nil
    self.DispatchState     = self.DispatchPos and "enroute" or "patrol"
    self.IsAutoDispatched  = isAuto and true or false
    self.BodyLoaded        = false
    if self.DispatchState == "enroute" then
        self:StartFlashers()
    end
end

function ENT:OnRemove()
    if self.EnginePatch then self.EnginePatch:Stop() self.EnginePatch = nil end
    if IsValid(self.PlayerDriver) and TBMG_TRAFFIC and TBMG_TRAFFIC.ExitStolenVehicle then
        TBMG_TRAFFIC.ExitStolenVehicle(self)
    end
end

function ENT:OnPlayerHornOrSiren(ply, key)
    if self:GetSirenActive() then
        self:StopFlashers()
        if IsValid(ply) then ply:ChatPrint("[The Coroner] Amber flashers OFF.") end
    else
        self:StartFlashers()
        if IsValid(ply) then ply:ChatPrint("[The Coroner] Amber flashers ON.") end
    end
end

function ENT:OnPlayerExitVehicle(ply)
    self.BailedOut = true
    self:SetEngineActive(false)
    local phys = self:GetPhysicsObject()
    if IsValid(phys) then phys:SetMaterial("metalvehicle") end
end

function ENT:Use(activator, caller)
    if self.IsDestroyed or not IsValid(activator) or not activator:IsPlayer() or not activator:Alive() then return end
    if IsValid(self.PlayerDriver) or activator:InVehicle() then return end

    self.BailedOut = true
    self:SetEngineActive(true)
    if not self.EnginePatch then
        self.EnginePatch = CreateSound(self, "vehicles/v8/v8_idle_loop1.wav")
        if self.EnginePatch then self.EnginePatch:PlayEx(0.34, 88) end
    end

    if TBMG_TRAFFIC and TBMG_TRAFFIC.EnterStolenVehicle then
        TBMG_TRAFFIC.EnterStolenVehicle(self, activator, TBMG_VehSeatPos("coroner_van"), Angle(0, 0, 0),
            "[The Coroner] Driving MCPD Coroner Van! W/A/S/D steer, [SPACE] brake, [R] toggle flashers, [E] exit.")
    end
end

function ENT:DeployCoronerOfficer()
    if self.DeployedNow then return end
    self.DeployedNow   = true
    self.DispatchState = "on_scene"
    self.ParkGoalPos   = nil
    if TBMG_EMERGENCY and TBMG_EMERGENCY.NudgeBodyClearOfVehicle then
        if self.BodyRecord and IsValid(self.BodyRecord.ragdoll) then
            TBMG_EMERGENCY.NudgeBodyClearOfVehicle(self.BodyRecord.ragdoll, self)
        end
        if self.SceneBodies then
            for _, bRec in ipairs(self.SceneBodies) do
                if bRec and IsValid(bRec.ragdoll) then
                    TBMG_EMERGENCY.NudgeBodyClearOfVehicle(bRec.ragdoll, self)
                end
            end
        end
    end
    self:StartFlashers()
    self:SetNWInt("TBMG_TurnSignal", 3) -- Hazards while parked on scene
    self:EmitSound("doors/door_metal_medium_open1.wav", 75, 96, 0.75)

    local nose, carRight = TBMG_TRAFFIC.GetJeepAxes(self)
    local spPos = self:GetPos() - nose * 136 + Vector(0, 0, 12)
    local tr = util.TraceHull({
        start  = self:GetPos() + Vector(0, 0, 44),
        endpos = spPos,
        mins   = Vector(-16, -16, 0),
        maxs   = Vector(16, 16, 72),
        filter = { self },
        mask   = MASK_NPCSOLID,
    })
    if tr.Hit then
        spPos = self:GetPos() + carRight * -86 + Vector(0, 0, 12)
    end

    local primaryBody = self.BodyRecord
    if (not primaryBody or not IsValid(primaryBody.ragdoll) or primaryBody.state == "resolved")
       and TBMG_EMERGENCY and TBMG_EMERGENCY.FindNextBodyForCoroner then
        primaryBody = TBMG_EMERGENCY.FindNextBodyForCoroner(self:GetPos(), nil, nil)
    end

    if TBMG_EMERGENCY and TBMG_EMERGENCY.SpawnCoronerOfficer then
        local officer = TBMG_EMERGENCY.SpawnCoronerOfficer(spPos, Angle(0, self:GetAngles().y, 0), self, primaryBody)
        if IsValid(officer) then
            self.DeployedOfficer = officer
            if primaryBody and TBMG_EMERGENCY.BindBodyToCoroner then
                TBMG_EMERGENCY.BindBodyToCoroner(officer, primaryBody)
            end
        end
    end
end

function ENT:OnCoronerOfficerReturned(loadedBody)
    local shouldLeave    = self.IsAutoDispatched or loadedBody or self.BodyLoaded
    self.DeployedNow     = false
    self.DeployedOfficer = nil
    self.BodyRecord      = nil
    self.SceneBodies     = {}
    self.LoadedCount     = 0
    self.DispatchPos     = nil
    self.DispatchState   = shouldLeave and "departing" or "patrol"
    self.DepartStartTime = CurTime()
    self:SetNWInt("TBMG_TurnSignal", 0)
    self:StopFlashers()
    self:EmitSound("doors/door_metal_medium_close1.wav", 78, 92, 0.85)
    local phys = self:GetPhysicsObject()
    if IsValid(phys) then phys:SetMaterial("gmod_ice") end
end

function ENT:ShouldDespawnAroundCorner(now)
    local elapsed = now - (self.DepartStartTime or now)
    if elapsed >= 28 then return true end
    if elapsed < 5.5 then return false end

    local myCenter = self:GetPos() + Vector(0, 0, 56)
    for _, ply in ipairs(player.GetAll()) do
        if IsValid(ply) and ply:Alive() then
            local d = ply:GetPos():Distance(myCenter)
            if d < 650 then
                return false
            end
            if d < 2200 then
                local tr = util.TraceLine({
                    start  = ply:EyePos(),
                    endpos = myCenter,
                    mask   = MASK_SOLID_BRUSHONLY,
                })
                if not tr.Hit then
                    return false -- Still in sight; wait until around a corner!
                end
            end
        end
    end
    return true
end

function ENT:OnTakeDamage(dmginfo)
    local dmg = dmginfo:GetDamage()
    if dmg <= 0 then return end
    self:SetHealth(self:Health() - dmg)
    if self:Health() <= 0 and not self.IsDestroyed then
        self.IsDestroyed = true
        self.BailedOut   = true
        self:StopFlashers()
        self:SetEngineActive(false)
        self:Ignite(6)
        timer.Simple(12, function()
            if IsValid(self) and not IsValid(self.PlayerDriver) and not self.TBMG_DOTClaimed then self:Remove() end
        end)
    end
end

function ENT:Think()
    local now = CurTime()
    local dt  = 0.025

    if IsValid(self.PlayerDriver) then
        local phys = self:GetPhysicsObject()
        if IsValid(phys) and TBMG_TRAFFIC then
            phys:Wake()
            TBMG_TRAFFIC.DriveStolenJeep(self, phys, dt, 580)
        end
        self:NextThink(now)
        return true
    end

    if TBMG_IsAIDisabled and TBMG_IsAIDisabled() then
        self:NextThink(now + 0.25)
        return true
    end

    if self.BailedOut or self.IsDestroyed then
        self:NextThink(now + 0.25)
        return true
    end

    local pos  = self:GetPos()
    local phys = self:GetPhysicsObject()
    if not IsValid(phys) or not TBMG_TRAFFIC then
        self:NextThink(now + 0.2)
        return true
    end
    phys:Wake()

    -- Parked on scene while Coroner Officer inspects, drags body by the hand, and loads it in
    if self.DispatchState == "on_scene" then
        local vel = phys:GetVelocity()
        phys:SetVelocity(Vector(vel.x * 0.78, vel.y * 0.78, vel.z))
        if not IsValid(self.DeployedOfficer) or self.DeployedOfficer:Health() <= 0 then
            self:OnCoronerOfficerReturned(self.BodyLoaded)
        end
        self:NextThink(now + 0.1)
        return true
    end

    -- After loading body (or auto-dispatched), drive around the corner and disappear cleanly
    if self.DispatchState == "departing" then
        if self:ShouldDespawnAroundCorner(now) then
            self:Remove()
            return
        end
    end

    local goalPos = nil
    if self.DispatchState == "enroute" then
        if (not self.BodyRecord or not IsValid(self.BodyRecord.ragdoll) or self.BodyRecord.state == "resolved") and self.SceneBodies then
            for _, bRec in ipairs(self.SceneBodies) do
                if bRec and IsValid(bRec.ragdoll) and bRec.state ~= "resolved" and bRec.state ~= "revived" then
                    self.BodyRecord  = bRec
                    self.DispatchPos = bRec.ragdoll:GetPos()
                    self.ParkGoalPos = nil
                    break
                end
            end
        end
        if self.BodyRecord and IsValid(self.BodyRecord.ragdoll) then
            local liveBodyPos = self.BodyRecord.ragdoll:GetPos()
            if not self.DispatchPos or self.DispatchPos:Distance(liveBodyPos) > 130 then
                self.DispatchPos = liveBodyPos
                self.ParkGoalPos = nil
            end
        end
        if not self.DispatchPos then
            self:OnCoronerOfficerReturned(false)
        else
            if not self.ParkGoalPos and TBMG_EMERGENCY and TBMG_EMERGENCY.ComputeCurbsideParkPos then
                self.ParkGoalPos = TBMG_EMERGENCY.ComputeCurbsideParkPos(self.DispatchPos, pos, self)
            end
            goalPos = self.ParkGoalPos or self.DispatchPos
            local distToBody = pos:Distance(self.DispatchPos)
            local distToPark = pos:Distance(goalPos)
            -- Stop cleanly beside the body with generous clearance so we NEVER park on top of it!
            local enrouteElapsed = now - (self.DispatchStartTime or self.SpawnTime)
            if distToBody <= 310 or distToPark <= 130 or (enrouteElapsed > 26 and distToBody <= 520) then
                self:DeployCoronerOfficer()
                self:NextThink(now + 0.1)
                return true
            elseif enrouteElapsed > 48 then
                self:DeployCoronerOfficer()
                self:NextThink(now + 0.1)
                return true
            end
        end
    end

    local nose, carRight = TBMG_TRAFFIC.GetJeepAxes(self)
    local curVel = phys:GetVelocity()
    local curFwd = curVel.x * nose.x + curVel.y * nose.y

    local approachCap = (self.DispatchState == "enroute") and 390 or 300
    if self.DispatchState == "enroute" and self.DispatchPos then
        local dBody = pos:Distance(self.DispatchPos)
        if dBody < 620 then
            approachCap = math.Clamp(Lerp((dBody - 300) / 320, 125, 340), 125, 340)
        end
    end

    if TBMG_AUTOPILOT and TBMG_AUTOPILOT.ComputeDriveCommand then
        local cmd = TBMG_AUTOPILOT.ComputeDriveCommand(self, pos, nose, carRight, curFwd, {
            profile     = "van",
            goalPos     = goalPos,
            isEmergency = (self.DispatchState == "enroute"),
            maxSpeed    = approachCap,
            filter      = { self },
        })
        if cmd.shouldHonk and now >= (self.NextHornTime or 0) then
            self.NextHornTime = now + math.Rand(5.0, 9.0)
            self:EmitSound("ambient/alarms/klaxon1.wav", 76, 94, 0.35, CHAN_AUTO)
        end
        TBMG_TRAFFIC.UpdateVehicleSignals(self, cmd.steer, cmd.isBraking, cmd.isReversing, cmd.forcedSignal or 0)
        TBMG_TRAFFIC.ApplyJeepSuspensionPhysics(self, phys, dt, cmd.steer, cmd.targetSpeed, cmd.isReversing)
    end

    self:NextThink(now + dt)
    return true
end
