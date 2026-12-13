--[[===========================================================================
    EMS STRETCHER RUN
    Two paramedics take the stretcher out of the back of the ambulance, roll it
    to the patient, load them on, roll back, slide it in and shut the doors.
    One drives, one rides in the back working on the patient, and they leave.
===========================================================================--]]

AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- places in the ambulance's own space (its nose is +Y)
local STOW   = Vector(-11, -68, 39)       -- in the patient compartment
local BEHIND = Vector(-11, -184, 39)      -- clear of the rear step
local ROLL_SPEED = 95

function ENT:Initialize()
    self:SetModel("models/tbmg/vehicles/stretcher.mdl")
    self:SetMoveType(MOVETYPE_NONE)
    self:SetSolid(SOLID_NONE)
    self:DrawShadow(false)
    self:SetFolded(true)
end

local function Ground(pos, filter)
    local tr = util.TraceLine({ start = pos + Vector(0, 0, 50), endpos = pos - Vector(0, 0, 220),
        mask = MASK_SOLID_BRUSHONLY, filter = filter })
    return tr.Hit and not tr.StartSolid and tr.HitPos.z or pos.z
end

--- amb = the ambulance, rec = the patient's body record, medics = the paramedics who carry them
function ENT:Begin(amb, rec, medics)
    self.Amb, self.Rec, self.Medics = amb, rec, medics
    amb.StretcherJob = self
    amb:SetNWBool("TBMG_StretcherOut", true)

    self:SetPatient(rec.victimModel or "models/humans/group01/male_07.mdl")
    self:SetPatientSkin(rec.victimSkin or 0)
    self.PatientPos = IsValid(rec.ragdoll) and rec.ragdoll:GetPos() or rec.patientPos or amb:GetPos()

    local a = medics[1]
    local b = medics[2] or medics[1]
    self:SetMedicA(a:GetModel())
    self:SetMedicB(b:GetModel())

    self:SetPos(amb:LocalToWorld(STOW))
    self:SetAngles(amb:GetAngles())
    amb:SetRearDoors(true)
    self:Stage("fetch")
end

function ENT:Stage(name)
    self.StageName, self.StageStart = name, CurTime()
end

--- The way from the back of the ambulance to the patient, going round the ambulance if it has to
function ENT:PlanPath()
    local amb = self.Amb
    local start = amb:LocalToWorld(Vector(BEHIND.x, BEHIND.y, 0))
    local lp = amb:WorldToLocal(self.PatientPos)
    local path = { start }
    local side = lp.x >= 0 and 1 or -1
    if lp.y > -150 then
        path[#path + 1] = amb:LocalToWorld(Vector(side * 100, -190, 0))
        if lp.y > 60 then path[#path + 1] = amb:LocalToWorld(Vector(side * 100, math.min(lp.y, 210), 0)) end
    end
    -- stop beside the patient rather than on top of them
    local from = path[#path]
    local d = self.PatientPos - from
    d.z = 0
    local len = d:Length()
    path[#path + 1] = len > 34 and from + d * ((len - 34) / len) or from
    return path
end

--- Move along self.Path; true once at the end
function ENT:Roll(dt)
    local goal = self.Path[self.PathIndex]
    if not goal then return true end
    local pos = self:GetPos()
    local d = goal - pos
    d.z = 0
    local len = d:Length()
    local step = ROLL_SPEED * dt
    if len > 1 then
        local want = d:Angle().y - 90
        local ang = self:GetAngles()
        self:SetAngles(Angle(0, math.ApproachAngle(ang.y, want, 420 * dt), 0))
    end
    if len <= step then
        self.PathIndex = self.PathIndex + 1
        pos = Vector(goal.x, goal.y, pos.z)
    else
        pos = pos + d * (step / len)
    end
    pos.z = Ground(pos, self)
    self:SetPos(pos)
    self:SetGroundZ(pos.z)
    return self.Path[self.PathIndex] == nil
end

function ENT:AmbGone()
    local amb = self.Amb
    return not IsValid(amb) or amb.IsDestroyed or amb.BailedOut
end

function ENT:Abort()
    local amb = self.Amb
    if IsValid(amb) then
        amb.StretcherJob, amb.StretcherPatient = nil, nil
        amb:SetNWBool("TBMG_StretcherOut", false)
    end
    for _, m in ipairs(self.Medics or {}) do
        if IsValid(m) then m.MedicState = "idle" end
    end
    self:Remove()
end

local function Ease(f) return f * f * (3 - 2 * f) end

function ENT:Think()
    local now = CurTime()
    local dt = math.min(now - (self.LastThink or now), 0.1)
    self.LastThink = now
    self:NextThink(now)
    if self.StageName == "transport" then
        self:NextThink(now + 0.5)
        return true
    end
    if self:AmbGone() then self:Abort() return end
    if TBMG_IsAIDisabled and TBMG_IsAIDisabled() then return true end

    local amb, t = self.Amb, now - self.StageStart
    local stage = self.StageName

    if stage == "fetch" then
        -- the medics come to the back doors
        local at = amb:LocalToWorld(Vector(BEHIND.x, BEHIND.y, 0))
        local ready = true
        for i, m in ipairs(self.Medics) do
            if IsValid(m) and m:Health() > 0 then
                local spot = at + amb:GetForward() * (i == 1 and -34 or 34)
                if m:GetPos():DistToSqr(spot) > 80 * 80 then
                    ready = false
                    if (m.NextRunOrder or 0) < now then
                        m.NextRunOrder = now + 0.6
                        m:SetLastPosition(spot)
                        m:SetSchedule(SCHED_FORCED_GO_RUN)
                    end
                end
            end
        end
        if ready or t > 9 then
            local alive = 0
            for _, m in ipairs(self.Medics) do
                if IsValid(m) and m:Health() > 0 then alive = alive + 1 m:Remove() end
            end
            if alive == 0 then self:Abort() return end
            self.Medics = {}
            self:SetGroundZ(Ground(at, self))
            self:SetCrew(3)
            self:EmitSound("physics/metal/metal_box_impact_soft2.wav", 70, 110)
            self:Stage("unload")
        end

    elseif stage == "unload" then
        -- out of the back at floor height, then the legs drop to the ground
        local out = Ease(math.Clamp(t / 1.2, 0, 1))
        local down = Ease(math.Clamp((t - 1.2) / 0.6, 0, 1))
        local p = amb:LocalToWorld(LerpVector(out, STOW, BEHIND))
        p.z = Lerp(down, p.z, self:GetGroundZ())
        self:SetPos(p)
        self:SetAngles(amb:GetAngles())
        if down > 0.4 then self:SetFolded(false) end
        if t > 1.9 then
            self.Path, self.PathIndex = self:PlanPath(), 2
            self:SetCrew(1)
            self:SetRolling(true)
            self:Stage("to_patient")
        end

    elseif stage == "to_patient" then
        if self:Roll(dt) or t > 14 then
            self:SetRolling(false)
            self:SetFolded(true)
            self:Stage("lift")
        end

    elseif stage == "lift" then
        if t > 1.2 and not self:GetHasPatient() then
            self:SetHasPatient(true)
            if IsValid(self.Rec.ragdoll) then self.Rec.ragdoll:Remove() end
            self.Rec.state = "resolved"
            self:EmitSound("physics/body/body_medium_impact_soft" .. math.random(1, 4) .. ".wav", 68, 100)
        end
        if t > 2.2 then
            self:SetFolded(false)
            local back = {}
            for i = #self.Path - 1, 1, -1 do back[#back + 1] = self.Path[i] end
            self.Path, self.PathIndex = back, 1
            self:SetRolling(true)
            self:Stage("to_ambulance")
        end

    elseif stage == "to_ambulance" then
        if self:Roll(dt) or t > 14 then
            self:SetRolling(false)
            self:SetCrew(3)
            self.FromYaw = self:GetAngles().y
            self.From = self:GetPos()
            self:Stage("load")
        end

    elseif stage == "load" then
        -- turn head-first, fold the legs up to floor height and slide in
        local up = Ease(math.Clamp(t / 0.8, 0, 1))
        local slide = Ease(math.Clamp((t - 0.8) / 1.4, 0, 1))
        local behind = amb:LocalToWorld(BEHIND)
        local p = LerpVector(up, self.From, behind)
        if slide > 0 then p = amb:LocalToWorld(LerpVector(slide, BEHIND, STOW)) end
        self:SetPos(p)
        self:SetAngles(LerpAngle(up, Angle(0, self.FromYaw, 0), amb:GetAngles()))
        if up > 0.5 and not self:GetFolded() then
            self:SetFolded(true)
            self:EmitSound("physics/metal/metal_box_impact_soft1.wav", 70, 115)
        end
        if t > 2.4 then
            amb:SetRearDoors(false)
            self:SetParent(amb)
            self:SetLocalPos(STOW)
            self:SetLocalAngles(angle_zero)
            self:SetCrew(2)
            self:Stage("close")
        end

    elseif stage == "close" then
        if t > 1.6 and not (TBMG_EMS and TBMG_EMS.HoldForRelief(amb, t)) then
            self:Stage("transport")
            amb.StretcherJob, amb.StretcherPatient = nil, nil
            amb.HospitalTransport = true
            amb:OnAllParamedicsReturned()
            if TBMG_EMERGENCY and TBMG_EMERGENCY.Announce then
                TBMG_EMERGENCY.Announce(amb:GetPos(), "[EMS] Patient is loaded. Heading to the hospital.")
            end
        end
    end
    return true
end

function ENT:OnRemove()
    local amb = self.Amb
    if IsValid(amb) and amb.StretcherJob == self then
        amb.StretcherJob, amb.StretcherPatient = nil, nil
        amb:SetNWBool("TBMG_StretcherOut", false)
    end
end
