AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- The DOT clean-up worker. He walks his job himself (no map nodes needed): cones
-- out, every prop into the back of the truck, cones back in, then into the cab.
local MODELS = { "models/humans/group01/male_02.mdl", "models/humans/group01/male_05.mdl",
                 "models/humans/group01/male_08.mdl", "models/humans/group01/female_02.mdl" }
local SPEED, ARMFUL = 100, 4
local BED = Vector(-64, -82, 0)                    -- beside the bed, in the truck's space
local DOOR = Vector(-66, 12, 0)

function ENT:Initialize()
    self:SetModel(MODELS[math.random(1, #MODELS)])
    self:SetSolid(SOLID_BBOX)
    self:SetCollisionBounds(Vector(-13, -13, 0), Vector(13, 13, 72))
    self:SetCollisionGroup(COLLISION_GROUP_DEBRIS_TRIGGER)
    self:SetMoveType(MOVETYPE_NONE)
    self.Path, self.Cones, self.Wait = {}, {}, 0.8
    self.Step = "out"
    self.NextCone, self.Slot = 1, 0
    self:Pose("idle")
end

function ENT:Pose(kind)
    if self.PoseNow == kind then return end
    self.PoseNow = kind
    local names = { idle = { "idle_subtle", "LineIdle01" }, walk = { "walk_all" }, stoop = { "pickup", "Stand_to_crouch" } }
    for _, name in ipairs(names[kind]) do
        local seq = self:LookupSequence(name)
        if seq and seq >= 0 then
            self:ResetSequence(seq)
            self:SetPlaybackRate(1)
            break
        end
    end
    self:SetWalking(kind == "walk")
end

-- ---------------------------------------------------------------- walking round the truck
local X0, X1, Y0, Y1 = -54, 54, -132, 124

local function Crosses(a, b)                       -- does the straight line cut through the truck?
    for i = 1, 19 do
        local p = a + (b - a) * (i / 20)
        if p.x > X0 and p.x < X1 and p.y > Y0 and p.y < Y1 then return true end
    end
    return false
end

function ENT:PathTo(goal)
    local truck = self.Truck
    local a, b = truck:WorldToLocal(self:GetPos()), truck:WorldToLocal(goal)
    self.Path = { goal }
    if not Crosses(a, b) then return end
    local nodes = { a, b, Vector(-64, -144, 0), Vector(64, -144, 0), Vector(-64, 136, 0), Vector(64, 136, 0) }
    local dist, from, open = { [1] = 0 }, {}, { [1] = true }
    while next(open) do
        local best
        for i in pairs(open) do if not best or dist[i] < dist[best] then best = i end end
        open[best] = nil
        for j = 2, #nodes do
            if j ~= best and not Crosses(nodes[best], nodes[j]) then
                local d = dist[best] + (nodes[j] - nodes[best]):Length2D()
                if not dist[j] or d < dist[j] then dist[j], from[j], open[j] = d, best, true end
            end
        end
    end
    local path, i = { goal }, from[2]
    while i and i ~= 1 do
        table.insert(path, 1, truck:LocalToWorld(nodes[i]))
        i = from[i]
    end
    self.Path = path
end

function ENT:Walk(dt)
    local goal = self.Path[1]
    if not goal then return true end
    local pos = self:GetPos()
    local to = Vector(goal.x - pos.x, goal.y - pos.y, 0)
    local len = to:Length()
    if len > 4 then
        self:Pose("walk")
        local step = math.min(len, SPEED * dt)
        local p = pos + to * (step / len)
        local tr = util.TraceLine({ start = p + Vector(0, 0, 36), endpos = p - Vector(0, 0, 90), mask = MASK_SOLID_BRUSHONLY })
        if tr.Hit and not tr.StartSolid then p.z = tr.HitPos.z end
        self:SetPos(p)
        self:SetAngles(Angle(0, to:Angle().y, 0))
        return false
    end
    table.remove(self.Path, 1)
    return self.Path[1] == nil
end

function ENT:Face(pos)
    local d = pos - self:GetPos()
    self:SetAngles(Angle(0, d:Angle().y, 0))
end

local function Bed(self) return self.Truck:LocalToWorld(BED) end

-- ---------------------------------------------------------------- props in hand and in the bed
function ENT:Take(prop)
    local phys = prop:GetPhysicsObject()
    if IsValid(phys) then phys:EnableMotion(false) end
    prop:SetMoveType(MOVETYPE_NONE)
    prop:SetSolid(SOLID_NONE)
    local c = prop:OBBCenter()
    local size = prop:OBBMaxs() - prop:OBBMins()
    prop:SetAngles(Angle(0, self:GetAngles().y, 0))
    prop:SetParent(self)
    prop:SetLocalAngles(angle_zero)
    prop:SetLocalPos(Vector(12 + size.x / 2, 0, 42) - c)
    self.Held = prop
    self:SetCarrying(true)
    prop:EmitSound("physics/body/body_medium_impact_soft" .. math.random(1, 3) .. ".wav", 60, 110, 0.6)
end

--- Where the next thing goes in the back of the truck (stacking as it fills)
function ENT:BedSlot(prop)
    self.Slot = self.Slot + 1
    local i = self.Slot - 1
    local x = ({ -18, 18, 0 })[i % 3 + 1]
    local y = -66 - math.floor(i % 6 / 3) * 30
    local z = 35 - prop:OBBMins().z + math.floor(i / 6) * 16
    local c = prop:OBBCenter()
    return Vector(x - c.x, y - c.y, z)
end

function ENT:Stow()
    local prop, truck = self.Held, self.Truck
    self.Held = nil
    self:SetCarrying(false)
    if not IsValid(prop) then return end
    prop:SetParent(truck)
    prop:SetLocalPos(self:BedSlot(prop))
    prop:SetLocalAngles(angle_zero)
    prop:EmitSound("physics/metal/metal_box_impact_soft" .. math.random(1, 3) .. ".wav", 62, 100, 0.7)
    self.Job.loaded = self.Job.loaded or {}
    self.Job.loaded[#self.Job.loaded + 1] = prop
end

-- ---------------------------------------------------------------- the job, one step at a time
--- What to do next; each step sets a path and what happens on arrival
function ENT:Next()
    local job, truck = self.Job, self.Truck
    local plan = job.plan

    if self.Step == "out" then                     -- cones out, an armful at a time
        if self.NextCone > #plan.cones then
            self.Step = "props"
            return
        end
        if self:GetCones() == 0 then
            self:PathTo(Bed(self))
            self.Arrive = function()
                self:Face(truck:GetPos())
                self:SetCones(math.min(ARMFUL, #plan.cones - self.NextCone + 1))
                self:SetCarrying(true)
                self:Pose("stoop")
                self.Wait = 0.7
            end
        else
            local spot = plan.cones[self.NextCone]
            local back = (self:GetPos() - spot)
            back.z = 0
            back:Normalize()
            self:PathTo(spot + back * 22)
            self.Arrive = function()
                self:Face(spot)
                self:Pose("stoop")
                self.Wait = 0.5
                local cone = TBMG_DOT.PlaceCone(spot)
                if cone then
                    job.coneEnts = job.coneEnts or {}
                    job.coneEnts[#job.coneEnts + 1] = cone
                end
                self.NextCone = self.NextCone + 1
                self:SetCones(self:GetCones() - 1)
                if self:GetCones() == 0 then self:SetCarrying(false) end
            end
        end

    elseif self.Step == "props" then               -- nearest first, one by one
        if IsValid(self.Held) then
            self:PathTo(Bed(self))
            self.Arrive = function()
                self:Face(truck:GetPos())
                self:Stow()
                self:Pose("stoop")
                self.Wait = 0.8
            end
            return
        end
        local best, bestDist
        for _, p in ipairs(job.props) do
            if IsValid(p) and p.TBMG_CleanJob == job and not IsValid(p:GetParent()) and not p.TBMG_Held and not p:IsPlayerHolding() then
                local d = p:GetPos():DistToSqr(self:GetPos())
                if not best or d < bestDist then best, bestDist = p, d end
            end
        end
        if not best then
            self.Step, job.closing = "in", true
            return
        end
        local at = best:WorldSpaceCenter()
        local back = self:GetPos() - at
        back.z = 0
        back:Normalize()
        local d = best:OBBMaxs() - best:OBBMins()
        self:PathTo(at + back * (math.max(d.x, d.y) / 2 + 16))
        self.Arrive = function()
            if not IsValid(best) or best.TBMG_Held then return end
            if (best:WorldSpaceCenter() - self:GetPos()):Length2D() > 110 then return end     -- it was moved
            self:Face(best:WorldSpaceCenter())
            self:Pose("stoop")
            self.Wait, self.Grab = 0.9, best
        end

    elseif self.Step == "in" then                  -- collect the cones again
        local cones = job.coneEnts or {}
        if self:GetCones() >= ARMFUL or (#cones == 0 and self:GetCones() > 0) then
            self:PathTo(Bed(self))
            self.Arrive = function()
                self:Face(truck:GetPos())
                self:SetCones(0)
                self:SetCarrying(false)
                self:Pose("stoop")
                self.Wait = 0.7
            end
        elseif #cones == 0 then
            self.Step = "leave"
        else
            local cone = cones[#cones]
            if not IsValid(cone) then
                table.remove(cones)
                return
            end
            local back = self:GetPos() - cone:GetPos()
            back.z = 0
            back:Normalize()
            self:PathTo(cone:GetPos() + back * 20)
            self.Arrive = function()
                self:Face(IsValid(cone) and cone:GetPos() or truck:GetPos())
                self:Pose("stoop")
                self.Wait = 0.45
                if IsValid(cone) then cone:Remove() end
                table.remove(cones)
                self:SetCones(self:GetCones() + 1)
                self:SetCarrying(true)
            end
        end

    else                                           -- sign down, back in the cab
        truck:SetNWBool("TBMG_BoardUp", false)
        TBMG_DOT.Blocks[truck], TBMG_DOT.Blocks[self] = nil, nil
        self:PathTo(truck:LocalToWorld(DOOR))
        self.Arrive = function()
            self:Face(truck:GetPos())
            self.Wait, self.Boarding = 1.6, true
        end
    end
end

function ENT:Think()
    local now = CurTime()
    local dt = math.min(now - (self.Last or now), 0.1)
    self.Last = now
    self:NextThink(now)
    if not IsValid(self.Truck) then
        self:Remove()
        return true
    end

    if self.Wait > 0 then
        self.Wait = self.Wait - dt
        if self.Wait <= 0 then
            if IsValid(self.Grab) and not self.Grab.TBMG_Held then self:Take(self.Grab) end
            self.Grab = nil
            if self.Boarding then self.Done = true end
        end
        return true
    end

    if not self:Walk(dt) then return true end
    self:Pose("idle")
    local arrive = self.Arrive
    self.Arrive = nil
    if arrive then arrive() else self:Next() end
    return true
end

function ENT:OnTakeDamage()
    if self.Hurt then return end
    self.Hurt = true
    self:EmitSound("vo/npc/male01/ow0" .. math.random(1, 2) .. ".wav", 75)
    local truck = self.Truck
    if IsValid(truck) and TBMG_CLEAN then
        TBMG_CLEAN.Abort(truck)
        truck.Mode = "tow"
        truck:Leave()
    end
end

function ENT:OnRemove()
    if TBMG_DOT and TBMG_DOT.Blocks then TBMG_DOT.Blocks[self] = nil end
end
