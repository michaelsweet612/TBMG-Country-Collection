AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- ============================================================================
-- TBMG ARTICULATED 5TH-WHEEL SEMI TRAILER
--   • Pivots smoothly behind the semi cab's 5th-wheel hitch using real-life
--     nonholonomic tractor-trailer kinematics (dθ/dt = (v / L) * sin(θ_cab - θ_trl)).
--   • Independently conforms rear tandem axles to hills/curbs/ramps.
--   • Walkable roof (players can ride on top like the GTA 5 train!) and
--     unstoppable side/tail clearance sweep so nothing snags the trailer.
-- ============================================================================

local KINGPIN_LOCAL_X  = 135
local KINGPIN_LOCAL_Z  = 44
local TANDEM_WHEELBASE = 275 -- distance from kingpin (+135) to rear tandem midpoint (-140)
local MAX_ARTIC_DEG    = 74  -- mechanical jackknife stop

function ENT:Initialize()
    self.IsTBMGTruckPart    = true
    self.IsTBMGTruckTrailer = true
    self.PrintName          = "TBMG Semi Trailer"
    self.TrailerYaw         = self.TrailerYaw or self:GetAngles().y
    self.TrailerPitch       = 0
    self.TrailerRoll        = 0
    self.RecentHits         = {}

    self:SetModel(TBMG_VehInfo(self.IsTanker and "tanker" or "trailer").model)
    self:SetNWBool("TBMG_Tanker", self.IsTanker == true)
    self.TankHP = 500
    -- Real full-length kinematic VPhysics box covering the ENTIRE 53-foot semi trailer!
    self:PhysicsInit(SOLID_VPHYSICS)   -- the compiled model's own collision shape
    self:SetSolid(SOLID_VPHYSICS)
    self:SetMoveType(MOVETYPE_NONE)
    self:SetCustomCollisionCheck(true)
    self:DrawShadow(true)
    self:SetMaxHealth(999999)
    self:SetHealth(999999)
    self:SetAdVariant(math.random(1, 8))
    self:SetAdSeed(math.random(1, 2000000000))

    local phys = self:GetPhysicsObject()
    if IsValid(phys) then
        phys:EnableMotion(false)
        phys:SetMaterial("metalvehicle")
        phys:Wake()
    end
end

-- Box trailers are indestructible (bullets and explosions just spark).
-- A fuel tanker takes the damage and, shot too many times, blows up.
function ENT:OnTakeDamage(dmginfo)
    local ed = EffectData()
    ed:SetOrigin(dmginfo:GetDamagePosition())
    ed:SetNormal(Vector(0, 0, 1))
    ed:SetMagnitude(1.1)
    ed:SetScale(0.9)
    util.Effect("MetalSpark", ed, true, true)
    self:SetHealth(999999)

    local cab = self.CabOwner
    if not self.IsTanker or not IsValid(cab) or cab.Detonated then return end
    self.TankHP = self.TankHP - dmginfo:GetDamage()
    if self.TankHP <= 0 then cab:Detonate(dmginfo:GetAttacker()) end
end

--- Called every tick by the linked `ent_tbmg_truck_driver` cab!
function ENT:UpdateFromCab(cab, dt, cabSpeed)
    if not IsValid(cab) then
        self:Remove()
        return
    end

    local now = CurTime()
    local cabYaw = cab:GetAngles().y
    local kingpinPos = cab:LocalToWorld(Vector(-66, 0, KINGPIN_LOCAL_Z))

    -- 1. Real-life 5th-wheel tractor-trailer nonholonomic turning kinematics!
    local diffDeg = math.AngleDifference(cabYaw, self.TrailerYaw)
    local dYawDeg = math.deg((cabSpeed * dt / TANDEM_WHEELBASE) * math.sin(math.rad(diffDeg)))
    self.TrailerYaw = (self.TrailerYaw + dYawDeg) % 360

    -- Mechanical 5th-wheel articulation stop (±74 deg) so trailer never clips into the sleeper cab
    local relAfter = math.AngleDifference(self.TrailerYaw, cabYaw)
    if math.abs(relAfter) > MAX_ARTIC_DEG then
        self.TrailerYaw = (cabYaw + math.Clamp(relAfter, -MAX_ARTIC_DEG, MAX_ARTIC_DEG)) % 360
    end

    -- 2. Ground-slope pitch & roll conforming under the trailer's rear tandem axles
    local horizFwd   = Angle(0, self.TrailerYaw, 0):Forward()
    local horizRight = Vector(horizFwd.y, -horizFwd.x, 0)
    local rearAxleXY = kingpinPos - horizFwd * TANDEM_WHEELBASE

    local function SampleGroundZ(pt)
        local tr = util.TraceLine({
            start  = Vector(pt.x, pt.y, kingpinPos.z + 48),
            endpos = Vector(pt.x, pt.y, kingpinPos.z - 160),
            filter = { self, cab },
            mask   = MASK_SOLID_BRUSHONLY,
        })
        if tr.Hit and not tr.StartSolid then return tr.HitPos.z end
        return nil
    end

    local zRearL = SampleGroundZ(rearAxleXY - horizRight * 44)
    local zRearR = SampleGroundZ(rearAxleXY + horizRight * 44)
    local zRear  = (zRearL and zRearR) and ((zRearL + zRearR) * 0.5) or (zRearL or zRearR)

    if zRear then
        local frontGroundZ = kingpinPos.z - KINGPIN_LOCAL_Z
        local wantPitch = math.Clamp(-math.deg(math.atan2(frontGroundZ - zRear, TANDEM_WHEELBASE)), -20, 20)
        self.TrailerPitch = Lerp(math.min(1, dt * 8), self.TrailerPitch or 0, wantPitch)
    end
    if zRearL and zRearR then
        local wantRoll = math.Clamp(math.deg(math.atan2(zRearL - zRearR, 88)), -14, 14)
        self.TrailerRoll = Lerp(math.min(1, dt * 8), self.TrailerRoll or 0, wantRoll)
    end

    local trlAng = Angle(self.TrailerPitch, self.TrailerYaw, self.TrailerRoll)
    local trlFwd = trlAng:Forward()
    local trlPos = kingpinPos - trlFwd * KINGPIN_LOCAL_X - Vector(0, 0, KINGPIN_LOCAL_Z)

    self:SetPos(trlPos)
    self:SetAngles(trlAng)

    -- Sync kinematic VPhysics collision box every tick so crashing a car into ANY part of the trailer collides SOLIDLY!
    local trlPhys = self:GetPhysicsObject()
    if IsValid(trlPhys) then
        trlPhys:SetPos(trlPos)
        trlPhys:SetAngles(trlAng)
    end

    -- 3. Side/tail clearance sweep so cars/props wedged under the swinging trailer get knocked clear cleanly!
    if math.abs(cabSpeed) > 60 then
        local found = ents.FindInSphere(trlPos + Vector(0, 0, 56), 210)
        for _, ent in ipairs(found) do
            if IsValid(ent) and ent ~= self and ent ~= cab and not ent:IsWorld() and not ent.IsTBMGTruckPart then
                if now >= (self.RecentHits[ent] or 0) then
                    local eCenter = ent:WorldSpaceCenter()
                    local rel     = eCenter - trlPos
                    local along   = rel:Dot(horizFwd)
                    local lat     = rel:Dot(horizRight)
                    local dz      = eCenter.z - trlPos.z

                    -- Strictly beneath the trailer roof so roof riders stay 100% safe!
                    if along >= -192 and along <= 154 and math.abs(lat) <= 58 and dz >= 0 and dz <= 128 then
                        self.RecentHits[ent] = now + 0.45
                        local sideSign = (lat >= 0) and 1 or -1
                        local pushDir  = (horizRight * sideSign * 0.85 + horizFwd * 0.35):GetNormalized()

                        if ent:IsPlayer() and ent:Alive() then
                            if ent:GetPos().z < trlPos.z + 126 then
                                ent:SetVelocity(pushDir * 420 + Vector(0, 0, 140))
                            end
                        elseif ent:IsNPC() and ent:Health() > 0 then
                            local dmg = DamageInfo()
                            dmg:SetDamage(250)
                            dmg:SetDamageType(DMG_CRUSH)
                            dmg:SetDamageForce(pushDir * 35000 + Vector(0, 0, 10000))
                            dmg:SetAttacker(cab)
                            dmg:SetInflictor(self)
                            ent:TakeDamageInfo(dmg)
                        else
                            local phys = ent:GetPhysicsObject()
                            if IsValid(phys) and phys:IsMotionEnabled() then
                                phys:Wake()
                                phys:SetVelocity(pushDir * 560 + Vector(0, 0, 190))
                                phys:AddAngleVelocity(Vector(math.Rand(-160, 160), math.Rand(-160, 160), sideSign * 220))
                            end
                        end
                    end
                end
            end
        end
        if math.random() < 0.06 then
            for k, t in pairs(self.RecentHits) do
                if not IsValid(k) or now > t + 1.0 then self.RecentHits[k] = nil end
            end
        end
    end
end

function ENT:Think()
    -- Self-clean if parent cab was removed externally
    if not IsValid(self.CabOwner) then
        self:Remove()
        return true
    end
    self:NextThink(CurTime() + 0.5)
    return true
end
