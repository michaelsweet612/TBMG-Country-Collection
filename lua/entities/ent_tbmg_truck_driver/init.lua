AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- ============================================================================
-- TBMG TRUCK DRIVER — Unstoppable GTA 5 Train-Style Articulated Semi Cab!
--   • Uses brush-only road navigation (`MASK_SOLID_BRUSHONLY`): follows roads
--     and turns around solid buildings, NEVER braking or swerving for people,
--     NPCs, props, or other vehicles!
--   • Blasts a balanced semi/train air horn (`ambient/alarms/train_horn2.wav`)
--     when anyone is in its lane ahead (110u–960u), then plows straight
--     through with ZERO slowdown, ZERO damage, and ZERO flinch!
--   • Pulls a real linked 5th-wheel articulated trailer (`ent_tbmg_truck_trailer`)
--     using true tractor-trailer turning kinematics!
-- ============================================================================

local STRAIGHT_SPEED = 560  -- Smooth highway semi cruise speed
local BRIDGE_SPEED   = 740  -- Open straightaway / bridge overdrive
local CORNER_SPEED   = 265
local MAX_YAW_RATE   = 44   -- deg/sec (heavy authentic semi-truck turn rate)
local HORN_SOUND     = "ambient/alarms/train_horn2.wav"
local DIESEL_SOUND   = "vehicles/diesel_loop2.wav"

local TRUCKER_NPC_MODELS = {
    "models/humans/group01/male_01.mdl",
    "models/humans/group01/male_02.mdl",
    "models/humans/group01/male_04.mdl",
    "models/humans/group01/male_07.mdl",
    "models/humans/group01/male_08.mdl",
    "models/humans/group01/male_09.mdl",
}

util.PrecacheSound(HORN_SOUND)
util.PrecacheSound(DIESEL_SOUND)
util.PrecacheModel("models/props_silo/tire2.mdl")

local AGGRESSIVE_PAINTS = { 1, 4, 5 } -- Red, midnight black, construction orange
local PEACEFUL_PAINTS   = { 2, 3, 6 } -- Highway blue, fleet white, forest green

function ENT:Initialize()
    self.IsTBMGTruckPart = true
    self.IsTBMGTruckCab  = true
    local peaceful       = self.InitialPeaceful == true
    self.PrintName       = peaceful and "Peaceful Truck Driver" or "Aggressive Truck Driver"
    self.IsTanker        = self.InitialTanker == true
    if self.IsTanker then self.PrintName = "Fuel Tanker Truck" end
    self.SpawnTime       = CurTime()
    self.CurYaw          = self:GetAngles().y
    self.CurPitch        = 0
    self.CurRoll         = 0
    self.CurSpeed        = 0
    self.SmoothSteer     = 0
    self.RoadTurnBias    = math.Rand(-1, 1)
    self.NextBiasFlip    = CurTime() + math.Rand(6.0, 12.0)
    self.ReverseUntil    = 0
    self.ReverseSign     = 1
    self.LastCheckPos    = self:GetPos()
    self.LastMoveCheck   = CurTime()
    self.NextHornTime    = CurTime() + 0.8
    self.RecentHits      = {} -- [ent] = nextImpactTime
    self.Trailer         = NULL
    self.PlayerDriver    = NULL
    self.PlayerSeat      = NULL
    self.DriverHijacked  = false
    self.DriverDead      = false
    self.IsDestroyed     = false
    self.DriverHP        = 100
    self.CabHP           = 900

    self:SetModel(TBMG_VehInfo("semi_civ").model)
    -- Real full-body kinematic VPhysics box covering the ENTIRE cab, hood, sleeper, and bumper!
    self:PhysicsInit(SOLID_VPHYSICS)   -- the compiled model's own collision shape
    self:SetSolid(SOLID_VPHYSICS)
    self:SetMoveType(MOVETYPE_NONE)
    self:SetUseType(SIMPLE_USE)
    self:SetCustomCollisionCheck(true)
    self:DrawShadow(true)
    self:SetMaxHealth(self.CabHP)
    self:SetHealth(self.CabHP)

    local phys = self:GetPhysicsObject()
    if IsValid(phys) then
        phys:EnableMotion(false)
        phys:SetMaterial("metalvehicle")
        phys:Wake()
    end

    self:SetDriverVariant(math.random(1, 6))
    local paintPool = peaceful and PEACEFUL_PAINTS or AGGRESSIVE_PAINTS
    self:SetPaintStyle(paintPool[math.random(1, #paintPool)])
    self:SetDriverHP(self.DriverHP)
    self:SetDriverDead(false)
    self:SetDriverPresent(true)
    self:SetIsPeaceful(peaceful)
    self:SetNWString("PrintName", self.PrintName)
    self:SetCabSpeed(0)
    self:SetSteerAngle(0)
    self:SetHornUntil(0)
    self:SetTrailerEnt(NULL)

    -- Snap cleanly onto road surface on spawn
    local gTr = util.TraceLine({
        start  = self:GetPos() + Vector(0, 0, 80),
        endpos = self:GetPos() - Vector(0, 0, 260),
        filter = { self },
        mask   = MASK_SOLID_BRUSHONLY,
    })
    if gTr.Hit and not gTr.StartSolid then
        self:SetPos(gTr.HitPos)
        local phys = self:GetPhysicsObject()
        if IsValid(phys) then phys:SetPos(gTr.HitPos) end
    end

    self.EnginePatch = CreateSound(self, DIESEL_SOUND)
    if self.EnginePatch then
        self.EnginePatch:PlayEx(0.42, 92)
    end

    self:SpawnLinkedTrailer()
end

function ENT:SpawnLinkedTrailer()
    if IsValid(self.Trailer) then return end
    local trl = ents.Create("ent_tbmg_truck_trailer")
    if not IsValid(trl) then return end

    local kingpinPos = self:LocalToWorld(Vector(-66, 0, 44))
    local cabYaw     = self.CurYaw or self:GetAngles().y
    local fwd        = Angle(0, cabYaw, 0):Forward()

    trl.CabOwner    = self
    trl.IsTanker    = self.IsTanker
    trl.TrailerYaw  = cabYaw
    trl.PaintStyle  = self:GetPaintStyle()
    trl:SetPos(kingpinPos - fwd * 135 - Vector(0, 0, 44))
    trl:SetAngles(Angle(0, cabYaw, 0))
    trl:Spawn()
    trl:Activate()
    trl:SetCabEnt(self)
    trl:SetPaintStyle(self:GetPaintStyle())

    self.Trailer = trl
    self:SetTrailerEnt(trl)
end

function ENT:OnRemove()
    self:StopSound(HORN_SOUND)
    if self.EnginePatch then
        self.EnginePatch:Stop()
        self.EnginePatch = nil
    end
    if IsValid(self.Trailer) then
        self.Trailer:Remove()
        self.Trailer = NULL
    end
    if IsValid(self.PlayerSeat) then
        self.PlayerSeat:Remove()
        self.PlayerSeat = nil
    end
end

function ENT:OnPlayerHornOrSiren(ply, key)
    local now = CurTime()
    if now < (self.NextPlayerHorn or 0) then return end
    self.NextPlayerHorn = now + 1.8
    self:SetHornUntil(now + 1.65)
    self:EmitSound(HORN_SOUND, 82, math.random(106, 114), 0.62, CHAN_VOICE)
    if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
        BARNACLE_GIANT.EmitCaption(self, "[Semi truck air horn]", 2.2, 1600, "255,195,70", "tbmg_truck_horn", 1.8)
    end
end

function ENT:OnPlayerExitVehicle(ply)
    self.CurSpeed = 0
    self:SetCabSpeed(0)
end

function ENT:Use(activator, caller)
    if self.IsDestroyed or not IsValid(activator) or not activator:IsPlayer() or not activator:Alive() then return end
    if IsValid(self.PlayerDriver) or activator:InVehicle() then return end

    -- Yank the trucker NPC out onto the street if alive and hijacked for the first time!
    if (not self.DriverHijacked) and (not self.DriverDead) then
        self.DriverHijacked = true
        self:SetDriverPresent(false)
        local sidePos = self:GetPos() - self:GetRight() * 78 + Vector(0, 0, 14)
        local civ = ents.Create("npc_citizen")
        if IsValid(civ) then
            local idx = math.Clamp(self:GetDriverVariant(), 1, #TRUCKER_NPC_MODELS)
            civ:SetPos(sidePos)
            civ:SetAngles(Angle(0, self.CurYaw + 90, 0))
            civ:SetModel(TRUCKER_NPC_MODELS[idx])
            civ:SetKeyValue("citizentype", "1")
            civ:Spawn()
            civ:Activate()
            civ:SetHealth(100)
            civ:SetMaxHealth(100)
            civ.IsTBMGCivilian = true
            civ.PrintName = "Truck Driver"
            civ:SetNWString("PrintName", "Truck Driver")
            civ:AddEntityRelationship(activator, D_FR, 99)
            civ:SetSchedule(SCHED_RUN_FROM_ENEMY)
        end
    else
        self.DriverHijacked = true
        self:SetDriverPresent(false)
    end

    self:SetNWInt("TBMG_TurnSignal", 0)
    if not self.EnginePatch then
        self.EnginePatch = CreateSound(self, DIESEL_SOUND)
        if self.EnginePatch then self.EnginePatch:PlayEx(0.42, 92) end
    end

    if TBMG_TRAFFIC and TBMG_TRAFFIC.EnterStolenVehicle then
        TBMG_TRAFFIC.EnterStolenVehicle(self, activator, TBMG_VehSeatPos("semi_civ"), Angle(0, -90, 0),
            "[TBMG Semi Truck] Driving! W/A/S/D steer & drive, [SPACE] brake, [R] or [CLICK] air horn, [E] exit!")
    end
end

--- Kills the seated semi-truck driver: spawns a movable server ragdoll, stops the engine, turns on hazards,
--- and lets the big rig coast to a smooth halt while staying hijackable!
function ENT:KillDriver(attacker, dmginfo)
    if self.DriverDead then return end
    self.DriverDead = true
    self:SetDriverDead(true)
    self:SetDriverPresent(false)
    self:SetDriverHP(0)
    self:SetNWInt("TBMG_TurnSignal", 3) -- Emergency hazard blinkers ON!

    if self.EnginePatch then
        self.EnginePatch:Stop()
        self.EnginePatch = nil
    end

    self:EmitSound("vo/npc/male01/pain09.wav", 86, math.random(92, 102), 1.0, CHAN_VOICE)
    self:EmitSound("vehicles/v8/skid_normalfriction.wav", 84, math.random(90, 102), 0.72, CHAN_AUTO)
    if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
        BARNACLE_GIANT.EmitCaption(self, "[Semi truck driver killed — rig coasting to a stop!]", 3.2, 1600, "255,140,100", "tbmg_truck_driver_dead", 2.0)
    end

    -- Spawn a movable server-side trucker ragdoll beside the driver cab door (also feeds EMS dispatch chain!)
    local idx = math.Clamp(self:GetDriverVariant(), 1, #TRUCKER_NPC_MODELS)
    local dropPos = self:LocalToWorld(Vector(22, 62, 54))
    local tr = util.TraceHull({
        start  = self:LocalToWorld(Vector(22, 20, 66)),
        endpos = dropPos,
        mins   = Vector(-16, -16, -16),
        maxs   = Vector( 16,  16,  16),
        filter = { self, self.Trailer },
        mask   = MASK_SOLID_BRUSHONLY,
    })
    if tr.Hit then
        dropPos = self:LocalToWorld(Vector(22, -62, 54))
    end

    local rag = ents.Create("prop_ragdoll")
    if IsValid(rag) then
        rag:SetModel(TRUCKER_NPC_MODELS[idx])
        rag:SetPos(dropPos)
        rag:SetAngles(Angle(0, (self.CurYaw or 0) + 90, 0))
        rag:Spawn()
        rag:Activate()
        rag.PrintName = "Slain Truck Driver"
        rag:SetNWString("PrintName", "Slain Truck Driver")
        local fwd = Angle(0, self.CurYaw or 0, 0):Forward()
        local baseVel = fwd * math.Clamp(self.CurSpeed or 0, -180, 260) + Vector(0, 0, 55)
        for i = 0, math.min(14, rag:GetPhysicsObjectCount() - 1) do
            local bp = rag:GetPhysicsObjectNum(i)
            if IsValid(bp) then
                bp:SetVelocity(baseVel + VectorRand() * 35)
            end
        end
        -- only a body that is going to stay is worth an ambulance
        if TBMG_KeepCorpses() and TBMG_EMERGENCY and TBMG_EMERGENCY.RegisterDeadBody then
            TBMG_EMERGENCY.RegisterDeadBody(rag, dropPos, "Truck Driver", attacker)
        end
        TBMG_CleanupCorpse(rag)
    end

    -- Trigger witnessed civilian-murder reporting if a player shot the trucker in front of witnesses!
    if IsValid(attacker) and attacker:IsPlayer() and not attacker:GetNWBool("MCPD_PlayerOnDuty", false) then
        if TBMG_CIVILIANS and TBMG_CIVILIANS.ReportWitnessedDeath then
            TBMG_CIVILIANS.ReportWitnessedDeath(attacker, self:GetPos(), "truck_driver")
        end
    end
end

-- Killable Driver + Destructible Cab:
--   • Shots into the windshield/cockpit or blasts/fire damage & kill the driver (100 HP)!
--   • Shots to the body/engine damage the heavy steel cab (900 HP); at 0 HP the rig ignites & explodes!
function ENT:OnTakeDamage(dmginfo)
    if self.IsDestroyed then return end
    local dmg = dmginfo:GetDamage()
    if dmg <= 0 then return end

    local dmgPos   = dmginfo:GetDamagePosition()
    local lp       = self:WorldToLocal(dmgPos)
    local attacker = dmginfo:GetAttacker()

    local isAreaDmg = dmginfo:IsExplosionDamage()
        or dmginfo:IsDamageType(DMG_BLAST)
        or dmginfo:IsDamageType(DMG_BURN)
        or dmginfo:IsDamageType(DMG_SHOCK)
        or dmginfo:IsDamageType(DMG_SONIC)

    -- Driver cockpit & windshield zone (matches seated DriverMdl at local Vector(22, 20, 62))
    local inCockpit = (lp.x >= -14 and lp.x <= 58 and lp.y >= -34 and lp.y <= 48 and lp.z >= 44 and lp.z <= 118)

    local driverAlive = (not self.DriverDead) and (not self.DriverHijacked) and (not IsValid(self.PlayerDriver))
    if driverAlive and (inCockpit or isAreaDmg) then
        local driverDmg = inCockpit and dmg or (dmg * 0.65)
        self.DriverHP = math.max(0, (self.DriverHP or 100) - driverDmg)
        self:SetDriverHP(math.ceil(self.DriverHP))

        if inCockpit then
            local bEd = EffectData()
            bEd:SetOrigin(dmgPos)
            util.Effect("BloodImpact", bEd, true, true)
            self:EmitSound("physics/glass/glass_impact_bullet" .. math.random(1, 4) .. ".wav", 76, math.random(95, 108), 0.7, CHAN_AUTO)
        end
        if self.DriverHP > 0 then
            self:EmitSound("vo/npc/male01/pain0" .. math.random(1, 7) .. ".wav", 80, math.random(94, 106), 0.85, CHAN_VOICE)
        else
            self:KillDriver(attacker, dmginfo)
        end
    else
        local ed = EffectData()
        ed:SetOrigin(dmgPos)
        ed:SetNormal(Vector(0, 0, 1))
        ed:SetMagnitude(1.2)
        ed:SetScale(1.0)
        util.Effect("MetalSpark", ed, true, true)
    end

    -- Apply structural damage to the heavy steel cab
    local cabMult = isAreaDmg and 1.35 or 1.0
    self.CabHP = math.max(0, (self.CabHP or 900) - dmg * cabMult)
    self:SetHealth(math.ceil(self.CabHP))

    if self.CabHP <= 0 and not self.IsDestroyed then
        if self.IsTanker then self:Detonate(attacker) return end
        self.IsDestroyed = true
        if not self.DriverDead and not self.DriverHijacked then
            self:KillDriver(attacker, dmginfo)
        end
        if self.EnginePatch then
            self.EnginePatch:Stop()
            self.EnginePatch = nil
        end
        self:SetNWInt("TBMG_TurnSignal", 3)
        self:Ignite(9)          -- it burns a moment, then sv_tbmg_vehicle_damage.lua blows it up

        timer.Simple(22, function()
            if IsValid(self) and not IsValid(self.PlayerDriver) and not self.TBMG_DOTClaimed then
                self:Remove()
            end
        end)
    end
end

-- A burnt-out half of the rig becomes a loose physics wreck and gets tossed
local function MakeWreck(ent, lift)
    ent.IsTBMGTruckPart = false
    ent.IsTBMGTruckCab  = false
    ent:SetCustomCollisionCheck(false)
    ent:CollisionRulesChanged()
    ent:SetNWBool("TBMG_Wreck", true)
    ent:SetColor(Color(44, 36, 30))
    ent:SetMoveType(MOVETYPE_VPHYSICS)
    ent:SetSolid(SOLID_VPHYSICS)
    local phys = ent:GetPhysicsObject()
    if IsValid(phys) then
        phys:EnableMotion(true)
        phys:SetMass(4000)
        phys:Wake()
        phys:SetVelocity(Vector(math.Rand(-90, 90), math.Rand(-90, 90), lift))
        phys:AddAngleVelocity(Vector(math.Rand(-90, 90), math.Rand(-60, 60), math.Rand(-40, 40)))
    end
    ent:Ignite(25, 160)
end

-- Torn scraps of the tank
local function FlingDebris(center)
    for i = 1, 9 do
        local scrap = ents.Create("prop_physics")
        if IsValid(scrap) then
            scrap:SetModel("models/gibs/metal_gib" .. (i % 5 + 1) .. ".mdl")
            scrap:SetPos(center + VectorRand() * 40 + Vector(0, 0, 40))
            scrap:SetAngles(AngleRand())
            scrap:Spawn()
            scrap:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
            scrap:SetColor(Color(70, 55, 45))
            if i <= 4 then scrap:Ignite(8) end
            local phys = scrap:GetPhysicsObject()
            if IsValid(phys) then
                phys:SetVelocity(Vector(math.Rand(-600, 600), math.Rand(-600, 600), math.Rand(350, 800)))
                phys:AddAngleVelocity(VectorRand() * 500)
            end
            SafeRemoveEntityDelayed(scrap, 25)
        end
    end
end

--- The fuel tanker goes up: huge blast that flings everything around it
function ENT:Detonate(attacker)
    if self.Detonated then return end
    self.Detonated   = true
    self.IsDestroyed = true
    self.CurSpeed    = 0
    self:SetCabSpeed(0)
    self:SetNWInt("TBMG_TurnSignal", 0)
    if self.EnginePatch then
        self.EnginePatch:Stop()
        self.EnginePatch = nil
    end

    local trailer = self.Trailer
    local center  = IsValid(trailer) and trailer:LocalToWorld(Vector(0, 0, 102)) or self:LocalToWorld(Vector(-60, 0, 90))

    if not self.DriverDead and not self.DriverHijacked then
        self:KillDriver(attacker)
    end
    local driver = self.PlayerDriver
    if IsValid(driver) and driver:InVehicle() then driver:ExitVehicle() end

    local rig = { [self] = true }
    if IsValid(trailer) then rig[trailer] = true end
    if TBMG_BLAST then TBMG_BLAST.Explode(center, attacker, self, rig) end

    -- One tick later, so the blast has finished before the wreck turns solid and loose
    timer.Simple(0, function()
        if not IsValid(self) then return end
        self.Wrecked = true
        MakeWreck(self, 330)
        if IsValid(trailer) then
            if trailer.IsTanker then
                trailer:SetModel(TBMG_VehInfo("tanker_wreck").model)
                trailer:SetNWBool("TBMG_TankBlown", true)
                FlingDebris(center)
            end
            MakeWreck(trailer, 460)
            if trailer.IsTanker then trailer:SetColor(Color(215, 205, 195)) end      -- the wreck model is already burnt
            constraint.NoCollide(self, trailer, 0, 0)
        end
    end)
    timer.Simple(30, function() if IsValid(self) and not self.TBMG_DOTClaimed then self:Remove() end end)
end

--- Checks forward lane corridor (110u–960u) for any player, NPC, or vehicle and blasts the semi/train horn!
function ENT:CheckForwardHorn(now, pos, fwd, right)
    if now < (self.NextHornTime or 0) then return end

    local checkStart = pos + fwd * 165 + Vector(0, 0, 46)
    local checkEnd   = pos + fwd * 960 + Vector(0, 0, 46)
    local tr = util.TraceHull({
        start  = checkStart,
        endpos = checkEnd,
        mins   = Vector(-68, -68, -28),
        maxs   = Vector( 68,  68,  48),
        filter = { self, self.Trailer },
        mask   = MASK_SOLID,
    })

    local foundTarget = false
    if tr.Hit and IsValid(tr.Entity) and not tr.Entity:IsWorld() and not tr.Entity.IsTBMGTruckPart then
        local e = tr.Entity
        if e:IsPlayer() or e:IsNPC() or e:IsVehicle() or e.IsSimfphyscar or e.LVS or e.IsGlideVehicle
            or e:GetClass() == "ent_tbmg_civilian_car"
            or e:GetClass() == "ent_tbmg_taxi"
            or e:GetClass() == "ent_mcpd_cruiser"
            or e:GetClass() == "ent_mcpd_suspect_car"
            or e:GetClass() == "ent_mcpd_apc"
        then
            foundTarget = true
        end
    end

    if not foundTarget then
        -- Secondary player/NPC corridor check (in case a thin prop blocked the hull trace)
        for _, ply in ipairs(player.GetAll()) do
            if IsValid(ply) and ply:Alive() then
                local rel = ply:GetPos() - pos
                local along = rel:Dot(fwd)
                local lat   = math.abs(rel:Dot(right))
                if along >= 110 and along <= 940 and lat <= 86 and math.abs(rel.z) <= 115 then
                    foundTarget = true
                    break
                end
            end
        end
    end

    if foundTarget then
        self.NextHornTime = now + math.Rand(3.5, 4.8)
        self:SetHornUntil(now + 1.65)
        -- Balanced volume (82 dB, 0.62 vol) so it's an unmistakable deep semi/train horn without being too loud!
        self:EmitSound(HORN_SOUND, 82, math.random(106, 114), 0.62, CHAN_VOICE)
        if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
            BARNACLE_GIANT.EmitCaption(self, "[Semi truck air horn]", 2.6, 1600, "255,195,70", "tbmg_truck_horn", 3.0)
        end
    end
end

--- GTA 5 Train Bullbar Plow-Through Sweep:
--- Blasts cars, props, NPCs, & players violently out of the way with ZERO slowdown to the truck!
function ENT:RunPlowThroughSweep(now, pos, fwd, right)
    local sweepCenter = pos + fwd * 124 + Vector(0, 0, 52)
    local found = ents.FindInSphere(sweepCenter, 138)

    for _, ent in ipairs(found) do
        if IsValid(ent) and ent ~= self and ent ~= self.Trailer and ent ~= self.PlayerDriver and ent ~= self.PlayerSeat and not ent:IsWorld() and not ent.IsTBMGTruckPart then
            local nextAllowed = self.RecentHits[ent] or 0
            if now >= nextAllowed then
                local eCenter = ent:WorldSpaceCenter()
                local rel     = eCenter - pos
                local along   = rel:Dot(fwd)
                local lat     = rel:Dot(right)
                local dz      = eCenter.z - pos.z

                -- Strictly inside the front bullbar / cab impact box (leaves roof riders completely unharmed!)
                if along >= 58 and along <= 178 and math.abs(lat) <= 64 and dz >= -8 and dz <= 118 then
                    self.RecentHits[ent] = now + 0.35

                    local sideSign = (lat >= 0) and 1 or -1
                    local launchDir = (fwd * 0.62 + right * (sideSign * 0.78)):GetNormalized()

                    if ent:IsPlayer() and ent:Alive() then
                        -- Don't crush players riding safely on top of the cab/trailer roof!
                        if ent:GetPos().z < pos.z + 112 then
                            self:EmitSound("physics/body/body_medium_impact_hard" .. math.random(1, 6) .. ".wav", 90, math.random(84, 96), 0.95, CHAN_AUTO)
                            if ent:InVehicle() then
                                local v = ent:GetVehicle()
                                if IsValid(v) then
                                    local vp = v:GetPhysicsObject()
                                    if IsValid(vp) then
                                        vp:Wake()
                                        vp:SetVelocity(launchDir * 920 + Vector(0, 0, 310))
                                        vp:AddAngleVelocity(Vector(math.Rand(-220, 220), math.Rand(-220, 220), sideSign * 320))
                                    end
                                end
                            end
                            local dmg = DamageInfo()
                            dmg:SetDamage(9999)
                            dmg:SetDamageType(DMG_CRUSH)
                            dmg:SetDamageForce(launchDir * 65000 + Vector(0, 0, 18000))
                            dmg:SetDamagePosition(eCenter)
                            dmg:SetAttacker(self)
                            dmg:SetInflictor(self)
                            ent:TakeDamageInfo(dmg)
                        end
                    elseif ent:IsNPC() and ent:Health() > 0 then
                        self:EmitSound("physics/body/body_medium_impact_hard" .. math.random(1, 6) .. ".wav", 86, math.random(86, 98), 0.85, CHAN_AUTO)
                        local dmg = DamageInfo()
                        dmg:SetDamage(9999)
                        dmg:SetDamageType(DMG_CRUSH)
                        dmg:SetDamageForce(launchDir * 58000 + Vector(0, 0, 16000))
                        dmg:SetDamagePosition(eCenter)
                        dmg:SetAttacker(self)
                        dmg:SetInflictor(self)
                        ent:TakeDamageInfo(dmg)
                    else
                        local phys = ent:GetPhysicsObject()
                        if IsValid(phys) then
                            local ed = EffectData()
                            ed:SetOrigin(eCenter)
                            ed:SetNormal(-fwd)
                            ed:SetMagnitude(2.0)
                            ed:SetScale(1.4)
                            util.Effect("MetalSpark", ed, true, true)
                            self:EmitSound("physics/metal/metal_box_impact_hard3.wav", 88, math.random(82, 96), 0.88, CHAN_AUTO)

                            if phys:IsMotionEnabled() then
                                phys:Wake()
                                phys:SetVelocity(launchDir * 880 + Vector(0, 0, 290))
                                phys:AddAngleVelocity(Vector(math.Rand(-260, 260), math.Rand(-260, 260), sideSign * 360))
                            end

                            -- Also deal crush damage to custom traffic/police vehicles so they spark/bail cleanly
                            local cls = ent:GetClass()
                            if cls == "ent_tbmg_civilian_car" or cls == "ent_tbmg_taxi" or cls == "ent_tbmg_van" or cls == "ent_mcpd_cruiser" or cls == "ent_mcpd_swat_van" or cls == "ent_mcpd_semi" or cls == "ent_mcpd_suspect_car" or cls == "ent_mcpd_apc" then
                                local dmg = DamageInfo()
                                dmg:SetDamage(140)
                                dmg:SetDamageType(DMG_CRUSH)
                                dmg:SetAttacker(IsValid(self.PlayerDriver) and self.PlayerDriver or self)
                                dmg:SetInflictor(self)
                                ent:TakeDamageInfo(dmg)
                                -- Crashing a stolen semi into a police vehicle = instant 2★ Wanted!
                                if (cls == "ent_mcpd_cruiser" or cls == "ent_mcpd_swat_van" or cls == "ent_mcpd_semi") and IsValid(self.PlayerDriver) and MCPD_POLICE and MCPD_POLICE.ReportPoliceVehicleCrime then
                                    MCPD_POLICE.ReportPoliceVehicleCrime(self.PlayerDriver, ent, "ram")
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    -- Prune stale hit cooldown entries occasionally
    if math.random() < 0.08 then
        for k, t in pairs(self.RecentHits) do
            if not IsValid(k) or now > t + 1.0 then self.RecentHits[k] = nil end
        end
    end
end

function ENT:Think()
    local now = CurTime()
    -- the time that really passed, so it moves at the speed it says it is doing
    local dt  = math.Clamp(now - (self.LastDriveAt or (now - 0.025)), 0.005, 0.066)
    self.LastDriveAt = now
    local pos = self:GetPos()

    if self.Detonated then
        self:NextThink(now + 0.5)
        return true
    end

    if now >= (self.NextBiasFlip or 0) then
        self.NextBiasFlip = now + math.Rand(6.0, 12.0)
        self.RoadTurnBias = math.Rand(-1, 1)
    end

    local fwd   = Angle(0, self.CurYaw, 0):Forward()
    local right = Vector(fwd.y, -fwd.x, 0) -- +right in GMod world coords (`Angle:Right()`)

    local playerDriven = IsValid(self.PlayerDriver) and self.PlayerDriver:Alive() and self.PlayerDriver:InVehicle()
    local isReversing  = false
    local targetSteer  = 0
    local targetSpeed  = 0
    local forcedSignal = 0
    local coastingDead = false

    if playerDriven then
        local ply = self.PlayerDriver
        local throttle = 0
        if ply:KeyDown(IN_FORWARD) then throttle = throttle + 1 end
        if ply:KeyDown(IN_BACK)    then throttle = throttle - 1 end
        if ply:KeyDown(IN_MOVELEFT)  then targetSteer = targetSteer + 1 end
        if ply:KeyDown(IN_MOVERIGHT) then targetSteer = targetSteer - 1 end
        local handbrake = ply:KeyDown(IN_JUMP)
        isReversing = (throttle < 0)
        targetSpeed = handbrake and 0 or ((throttle > 0) and (TBMG_TRAFFIC and TBMG_TRAFFIC.PlayerHighway(self) and TBMG_ROADS.HighwaySpeed or 720) or ((throttle < 0) and -210 or 0))
    elseif self.DriverDead or self.IsDestroyed or self.DriverHijacked or (TBMG_IsAIDisabled and TBMG_IsAIDisabled()) then
        -- Dead driver / destroyed / parked empty semi: coast realistically to a full halt!
        coastingDead = (self.DriverDead or self.IsDestroyed) and math.abs(self.CurSpeed or 0) > 6
        if not coastingDead then
            self.CurSpeed = 0
            self:SetCabSpeed(0)
            self:NextThink(now + 0.12)
            return true
        end
        targetSteer  = 0
        targetSpeed  = 0
        forcedSignal = 3
    else
        -- the moment a peaceful driver touches the highway they turn aggressive; off it they calm down again
        if self.TBMG_Highway and self:GetIsPeaceful() then
            self.TBMG_CalmAfter = true
            self:SetIsPeaceful(false)
        elseif not self.TBMG_Highway and self.TBMG_CalmAfter and (CurTime() - (self.TBMG_LastHighway or 0)) > 2 then
            self.TBMG_CalmAfter = nil
            self:SetIsPeaceful(true)
        end
        if self.TBMG_Highway then self.TBMG_LastHighway = CurTime() end
        local isPeaceful = self:GetIsPeaceful()
        if TBMG_AUTOPILOT and TBMG_AUTOPILOT.ComputeDriveCommand then
            local cmd = TBMG_AUTOPILOT.ComputeDriveCommand(self, pos, fwd, right, self.CurSpeed or 0, {
                profile            = "semi_trailer",
                brushOnly          = not isPeaceful,
                ignoreRedLights    = not isPeaceful,
                ignoreTrafficYield = not isPeaceful,
                maxSpeed           = isPeaceful and 355 or STRAIGHT_SPEED,
                filter             = { self, self.Trailer },
            })
            targetSteer  = cmd.steer
            targetSpeed  = cmd.targetSpeed
            isReversing  = cmd.isReversing
            forcedSignal = cmd.forcedSignal or 0

            -- Aggressive Truck Driver kicks into highway overdrive on open straightaways!
            if (not isPeaceful) and (not isReversing) and cmd.clearFrac > 0.85 and math.abs(targetSteer) < 0.16 then
                local longTr = util.TraceLine({
                    start  = pos + Vector(0, 0, 74) + fwd * 165,
                    endpos = pos + Vector(0, 0, 74) + fwd * 1050,
                    filter = { self, self.Trailer },
                    mask   = MASK_SOLID_BRUSHONLY,
                })
                if not longTr.Hit then
                    targetSpeed = math.max(targetSpeed, BRIDGE_SPEED)
                end
            end
            if cmd.shouldHonk and now >= (self.NextHornTime or 0) then
                self.NextHornTime = now + math.Rand(5.0, 8.0)
                self:SetHornUntil(now + 1.3)
                self:EmitSound(HORN_SOUND, 78, math.random(108, 116), 0.50, CHAN_VOICE)
            end
        else
            local desiredSteer = TBMG_TRAFFIC and TBMG_TRAFFIC.ComputeRoadSteering and TBMG_TRAFFIC.ComputeRoadSteering(self, pos, fwd, right, { self, self.Trailer }, nil, false, not isPeaceful) or 0
            targetSteer = desiredSteer
            targetSpeed = Lerp(math.abs(self.SmoothSteer or 0), isPeaceful and 355 or STRAIGHT_SPEED, CORNER_SPEED)
        end
    end

    self.SmoothSteer = Lerp(math.min(1, dt * 5.2), self.SmoothSteer or 0, math.Clamp(targetSteer, -1, 1))
    self:SetSteerAngle(self.SmoothSteer)

    if TBMG_TRAFFIC and TBMG_TRAFFIC.UpdateVehicleSignals then
        TBMG_TRAFFIC.UpdateVehicleSignals(self, self.SmoothSteer, targetSpeed < (self.CurSpeed or 0) - 70, isReversing, forcedSignal)
    end

    -- Realistic diesel acceleration (slower rolling coast when driver just died!)
    local accel = coastingDead and 185 or ((math.abs(targetSpeed) > math.abs(self.CurSpeed)) and 320 or 440)
    if (self.TBMG_Highway or (playerDriven and self.PlayerOnHighway)) and not coastingDead then accel = (math.abs(targetSpeed) > math.abs(self.CurSpeed)) and 750 or 900 end
    local spdDelta = math.Clamp(targetSpeed - self.CurSpeed, -accel * dt, accel * dt)
    self.CurSpeed = self.CurSpeed + spdDelta
    self:SetCabSpeed(self.CurSpeed)

    -- 2. Apply unstoppable kinematic forward motion + heavy semi yaw turn rate
    local speedRatio = math.Clamp(math.abs(self.CurSpeed) / 140, 0.2, 1.0)
    local dirSign    = (self.CurSpeed >= 0) and 1 or -1
    if TBMG_TRAFFIC and TBMG_TRAFFIC.GetYawRate then
        -- real turning geometry: no spinning on the spot, wide at low speed, grip-limited at high speed
        local lockMul = playerDriven and Lerp(math.Clamp((math.abs(self.CurSpeed) - 120) / 420, 0, 1), 1.0, 0.5) or 1
        local latMul = 1
        if playerDriven and self.PlayerOnHighway then latMul, lockMul = TBMG_TRAFFIC.HighwaySteering(self, self.CurSpeed, latMul, lockMul) end
        self.CurYaw = (self.CurYaw + TBMG_TRAFFIC.GetYawRate(self, self.CurSpeed, self.SmoothSteer, latMul, lockMul) * dt) % 360
    else
        self.CurYaw = (self.CurYaw + self.SmoothSteer * MAX_YAW_RATE * speedRatio * dirSign * dt) % 360
    end

    fwd   = Angle(0, self.CurYaw, 0):Forward()
    right = Vector(fwd.y, -fwd.x, 0)

    local nextXY = pos + fwd * (self.CurSpeed * dt)

    if playerDriven and math.abs(self.CurSpeed) > 1
        and TBMG_TRAFFIC.SemiHitsWall(self, pos, nextXY, fwd, self.CurSpeed, dt) then
        self.CurSpeed = 0
        self:SetCabSpeed(0)
        nextXY = pos
    end

    -- 3. 4-Point Ground Height & Slope Conforming (glides effortlessly over curbs, hills, and ramps!)
    local function SampleGroundZ(pt)
        local tr = util.TraceLine({
            start  = Vector(pt.x, pt.y, pos.z + 72),
            endpos = Vector(pt.x, pt.y, pos.z - 140),
            filter = { self, self.Trailer },
            mask   = MASK_SOLID_BRUSHONLY,
        })
        if tr.Hit and not tr.StartSolid then return tr.HitPos.z end
        return nil
    end

    local zFront = SampleGroundZ(nextXY + fwd * 96)
    local zRear  = SampleGroundZ(nextXY - fwd * 76)
    local zLeft  = SampleGroundZ(nextXY - right * 44)
    local zRight = SampleGroundZ(nextXY + right * 44)

    local targetZ = pos.z
    if zFront and zRear then
        targetZ = (zFront + zRear) * 0.5
        local wantPitch = math.Clamp(-math.deg(math.atan2(zFront - zRear, 172)), -22, 22)
        self.CurPitch = Lerp(math.min(1, dt * 8), self.CurPitch or 0, wantPitch)
    elseif zFront then
        targetZ = zFront
    elseif zRear then
        targetZ = zRear
    end
    if zLeft and zRight then
        local wantRoll = math.Clamp(math.deg(math.atan2(zLeft - zRight, 88)), -16, 16)
        self.CurRoll = Lerp(math.min(1, dt * 8), self.CurRoll or 0, wantRoll)
    end

    local newPos = Vector(nextXY.x, nextXY.y, Lerp(math.min(1, dt * 14), pos.z, targetZ))
    local newAng = Angle(self.CurPitch, self.CurYaw, self.CurRoll)
    if util.IsInWorld(newPos + Vector(0, 0, 48)) then
        self:SetPos(newPos)
    end
    self:SetAngles(newAng)

    -- Sync kinematic VPhysics collision box every tick so cars & props collide SOLIDLY with the entire cab!
    local cabPhys = self:GetPhysicsObject()
    if IsValid(cabPhys) then
        cabPhys:SetPos(self:GetPos())
        cabPhys:SetAngles(newAng)
    end

    -- Modulate heavy diesel engine rumble
    if self.EnginePatch then
        local wantPitch = math.Clamp(82 + (math.abs(self.CurSpeed) / STRAIGHT_SPEED) * 34, 82, 120)
        self.EnginePatch:ChangePitch(math.Round(wantPitch), 0.1)
    end

    -- 4. Forward Lane Horn Warning & High-Speed Bullbar Impact Sweep!
    --    Aggressive Truck Driver (or hijacking player at speed) plows recklessly through traffic;
    --    Peaceful Truck Driver NEVER plows through vehicles or pedestrians!
    if not isReversing and math.abs(self.CurSpeed) > 135 then
        local isPeaceful = self:GetIsPeaceful()
        if (not isPeaceful) or playerDriven then
            if not playerDriven and not self.DriverDead then
                self:CheckForwardHorn(now, newPos, fwd, right)
            end
            self:RunPlowThroughSweep(now, newPos, fwd, right)
        end
    end

    -- 5. Update Linked Articulated 5th-Wheel Semi Trailer!
    if IsValid(self.Trailer) and self.Trailer.UpdateFromCab then
        self.Trailer:UpdateFromCab(self, dt, self.CurSpeed)
    else
        self:SpawnLinkedTrailer()
    end

    self:NextThink(playerDriven and now or (now + 0.025))
    return true
end
