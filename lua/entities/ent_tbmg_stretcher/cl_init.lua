include("shared.lua")

local MODEL_HIGH = "models/tbmg/vehicles/stretcher.mdl"
local MODEL_LOW  = "models/tbmg/vehicles/stretcher_low.mdl"

local function Sequence(mdl, ...)
    for _, name in ipairs({ ... }) do
        local id = mdl:LookupSequence(name)
        if id and id >= 0 then return id end
    end
    return 0
end

--- A clientside model owned by this stretcher, made again if the model wanted changes
function ENT:Puppet(slot, path)
    self.Puppets = self.Puppets or {}
    local m = self.Puppets[slot]
    if IsValid(m) and m.WantedModel == path then return m end
    if IsValid(m) then m:Remove() end
    m = ClientsideModel(path, RENDERGROUP_OPAQUE)
    if not IsValid(m) then return nil end
    m:SetNoDraw(true)
    m.WantedModel = path
    self.Puppets[slot] = m
    return m
end

--- Draw a model at a place given in the stretcher's own space
function ENT:Place(mdl, lpos, lang, z)
    local pos, ang = LocalToWorld(lpos, lang, self:GetPos(), self:GetAngles())
    if z then pos.z = z end
    mdl:SetPos(pos)
    mdl:SetAngles(ang)
    mdl:SetRenderOrigin(pos)
    mdl:SetRenderAngles(ang)
    mdl:SetupBones()
    mdl:DrawModel()
end

local function Pose(mdl, seq)
    if mdl:GetSequence() ~= seq then mdl:ResetSequence(seq) end
end

local function Dress(mdl)
    if TBMG_VEST and TBMG_VEST.Wear then TBMG_VEST.Wear(mdl, "ems") end
end

function ENT:DrawMedic(slot, path, lpos, lang, z, walking)
    local m = self:Puppet(slot, path)
    if not m then return end
    if walking then
        Pose(m, Sequence(m, "walk_all", "walk_all_moderate", "idle_subtle"))
        m:SetPoseParameter("move_x", 1)
        m:SetCycle((self.Walked or 0) / 62 % 1)
    else
        Pose(m, Sequence(m, "idle_subtle", "LineIdle01", "idle_angry"))
        m:SetCycle(CurTime() * 0.12 % 1)
    end
    self:Place(m, lpos, lang, z)
    Dress(m)
end

--- The medic riding in the back, bent over the patient and working
function ENT:DrawRider(path)
    local m = self:Puppet("rider", path)
    if not m then return end
    Pose(m, Sequence(m, "crouch_idled", "crouch_idleD", "crouchidle", "crouch_idle"))
    m:SetCycle(CurTime() * 0.2 % 1)
    local push = math.sin(CurTime() * 7)
    for i, name in ipairs({ "ValveBiped.Bip01_R_Forearm", "ValveBiped.Bip01_L_Forearm" }) do
        local bone = m:LookupBone(name)
        if bone then m:ManipulateBoneAngles(bone, Angle(0, -28 + push * 14, 0)) end
    end
    self:Place(m, Vector(26, 6, 0), Angle(0, 180, 0))
    Dress(m)
end

function ENT:Draw()
    local folded, crew = self:GetFolded(), self:GetCrew()
    local top = folded and self.TopLow or self.TopHigh

    local bed = self:Puppet("bed", folded and MODEL_LOW or MODEL_HIGH)
    if bed then self:Place(bed, vector_origin, angle_zero) end

    if self:GetHasPatient() then
        local p = self:Puppet("patient", self:GetPatient())
        if p then
            p:SetSkin(self:GetPatientSkin())
            Pose(p, Sequence(p, "idle_subtle", "LineIdle01", "idle_all_01"))
            p:SetCycle(0)
            self:Place(p, Vector(0, -35, top + 4.5), Angle(-90, -90, 0))      -- flat on their back, head at +Y
        end
    end

    if crew == 2 then
        self:DrawRider(self:GetMedicB())
        return
    end
    if crew == 0 then return end

    local pos = self:GetPos()
    if self.LastPos then self.Walked = (self.Walked or 0) + pos:Distance(self.LastPos) end
    self.LastPos = pos

    local ground, rolling = self:GetGroundZ(), self:GetRolling()
    if crew == 1 then
        self:DrawMedic("medicA", self:GetMedicA(), Vector(0, 52, 0), Angle(0, 90, 0), ground, rolling)
        self:DrawMedic("medicB", self:GetMedicB(), Vector(0, -52, 0), Angle(0, 90, 0), ground, rolling)
    else
        self:DrawMedic("medicA", self:GetMedicA(), Vector(0, -54, 0), Angle(0, 90, 0), ground, false)
        self:DrawMedic("medicB", self:GetMedicB(), Vector(30, -34, 0), Angle(0, 90, 0), ground, false)
    end
end

function ENT:Think()
    self:SetRenderBounds(Vector(-80, -110, -50), Vector(80, 110, 120))
end

function ENT:OnRemove()
    for _, m in pairs(self.Puppets or {}) do
        if IsValid(m) then m:Remove() end
    end
    self.Puppets = nil
end
