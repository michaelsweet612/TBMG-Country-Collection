include("shared.lua")

-- ============================================================================
-- Juniper's body is the model tools/dragon builds (models/tbmg/dragon). Her
-- movements come from autorun/sh_tbmg_juniper_rig.lua: each frame it says where
-- every joint ends up, and the model's bones are put there.
-- ============================================================================

local sin, cos, min, max, pi = math.sin, math.cos, math.min, math.max, math.pi

local MODEL = "models/tbmg/dragon/juniper.mdl"
local BLEND = 0.22                               -- seconds to flow from one movement into the next

util.PrecacheModel(MODEL)

local function ease(t) t = math.Clamp(t, 0, 1) return t * t * (3 - 2 * t) end

local function Bones(body, count)
    local world = body.JunWorld
    if not world then return end
    local base = body:GetWorldTransformMatrix()
    for id, joint in pairs(body.JunJoints) do
        local d = world[joint[1]]
        if d and id < count and body:GetBoneMatrix(id) then
            local x, y, z = joint[3], joint[4], joint[5]
            body:SetBoneMatrix(id, base * Matrix({
                { d[1], d[2],  d[3],  d[1] * x + d[2] * y + d[3] * z + d[4] },
                { d[5], d[6],  d[7],  d[5] * x + d[6] * y + d[7] * z + d[8] },
                { d[9], d[10], d[11], d[9] * x + d[10] * y + d[11] * z + d[12] },
                { 0, 0, 0, 1 } }))
        end
    end
end

function ENT:Body()
    if IsValid(self.Model3D) then return self.Model3D end
    local body = ClientsideModel(MODEL, RENDERGROUP_OPAQUE)
    if not IsValid(body) then return nil end
    body:SetNoDraw(true)
    body.JunJoints = {}
    for _, joint in ipairs(TBMG_JUNIPER_BONES) do
        local id = body:LookupBone(joint[1])
        if id then body.JunJoints[id] = joint end
    end
    body:AddCallback("BuildBonePositions", Bones)
    self.Model3D = body
    return body
end

function ENT:Initialize()
    self:SetRenderBounds(Vector(-260, -260, -10), Vector(260, 260, 380))
end

--- a held player is in the picture, not just her
function ENT:ShowsHeld()
    local act = self:GetAct()
    return act == JUNIPER_HOLD or act == JUNIPER_GULP or act == JUNIPER_POTION
end

--- a copy of whoever is under her foot, flat on their back
function ENT:DrawPinned(victim, yaw)
    local model = IsValid(victim) and victim:GetModel()
    if not model then return end
    if not IsValid(self.Flat) or self.Flat:GetModel() ~= model then
        if IsValid(self.Flat) then self.Flat:Remove() end
        self.Flat = ClientsideModel(model, RENDERGROUP_OPAQUE)
        if not IsValid(self.Flat) then return end
        self.Flat:SetNoDraw(true)
    end
    local at = self:LocalToWorld(JUNIPER_FOOT + Vector(36, 0, 6))
    self.Flat:SetPos(at)
    self.Flat:SetAngles(Angle(-90, yaw, 0))
    self.Flat:SetupBones()
    self.Flat:DrawModel()
end

--- the blue potion, tipped over whoever is in her other hand
function ENT:DrawBottle(world, t, now, yaw)
    local pos = self:GetPos()
    local function Out(v) return LocalToWorld(v, angle_zero, pos, Angle(0, yaw, 0)) end
    local x, y, z = TBMG_JUNIPER_RIG.Point(world, "hand_L", 52, 51, 128)
    local at = Out(Vector(x, y, z))
    if not IsValid(self.Bottle) then
        self.Bottle = ClientsideModel("models/props_junk/glassbottle01a.mdl", RENDERGROUP_OPAQUE)
        if not IsValid(self.Bottle) then return end
        self.Bottle:SetNoDraw(true)
        self.Bottle:SetModelScale(2.2, 0)
    end
    local tip = ease((t - 1.0) / 0.4) * 115
    self.Bottle:SetPos(at)
    self.Bottle:SetAngles(Angle(0, yaw - 70, tip))
    self.Bottle:SetupBones()
    render.SetColorModulation(0.35, 0.6, 1)
    self.Bottle:DrawModel()
    render.SetColorModulation(1, 1, 1)
    if t > 1.3 and t < 3.2 then                                    -- the potion going over them
        local to = Out(JUNIPER_HAND + Vector(0, 0, 22))
        render.SetColorMaterial()
        for k = 0, 8 do
            local f = (now * 2 + k / 9) % 1
            local p = LerpVector(f, at, to)
            p.z = p.z + sin(f * pi) * 8
            render.DrawSphere(p + Vector(sin(k * 2.1) * 3, cos(k * 1.7) * 3, 0), 2.0, 6, 6, Color(80, 150, 255, 220))
        end
    end
end

--- where her joints are this frame, flowing out of the last movement
function ENT:Posed(now, act, t)
    local lick = now - self:GetLickAt()
    local turns, reach, extra = TBMG_JUNIPER_RIG.Pose(act, t, {
        now = now + self:EntIndex() * 1.37, walking = self:GetWalking(),
        lick = lick >= 0 and lick or nil, bump = max(0, 1 - (now - self:GetLastBumpTime()) / 0.25),
    })
    local world = TBMG_JUNIPER_RIG.Solve(turns, reach)
    local walking = self:GetWalking()
    if self.ShownAct ~= act or self.ShownWalking ~= walking then
        self.From, self.FromAt = self.Shown, now
        self.ShownAct, self.ShownWalking = act, walking
    end
    local from = self.From
    if from then
        local k = ease((now - self.FromAt) / BLEND)
        if k >= 1 then
            self.From = nil
        else
            for name, m in pairs(world) do
                local was = from[name]
                if was then
                    for i = 1, 12 do m[i] = was[i] + (m[i] - was[i]) * k end
                end
            end
        end
    end
    self.Shown = world
    return world, extra
end

function ENT:Draw()
    local now = CurTime()
    local act, t = self:GetAct(), now - self:GetStateStart()
    local pos, yaw = self:GetPos(), self:GetAngles().y

    -- where a held player's camera looks
    local look, dist = JUNIPER_HAND, 230
    if act == JUNIPER_PIN then look, dist = JUNIPER_FOOT + Vector(0, 0, 30), 270
    elseif act == JUNIPER_SIT then look, dist = Vector(30, 0, 80), 320
    elseif act == JUNIPER_THROAT or act == JUNIPER_SPIT or act == JUNIPER_REGULP then look, dist = JUNIPER_NECK, 240 end
    self.LastHeadPos = LocalToWorld(look, angle_zero, pos, Angle(0, yaw, 0))
    self.CamDist = dist

    local body = self:Body()
    if not body then return end
    local world = self:Posed(now, act, t)
    body:SetPos(pos)
    body:SetAngles(Angle(0, yaw, 0))
    body.JunWorld = world
    body:InvalidateBoneCache()
    body:SetupBones()
    body:DrawModel()

    if act == JUNIPER_POTION and t > 0.3 and t < 3.6 then self:DrawBottle(world, t, now, yaw) end

    if act == JUNIPER_PIN then
        self:DrawPinned(self:GetTrappedVictim(), yaw)
    elseif IsValid(self.Flat) then
        self.Flat:Remove()
    end
end

function ENT:OnRemove()
    if IsValid(self.Flat) then self.Flat:Remove() end
    if IsValid(self.Model3D) then self.Model3D:Remove() end
    if IsValid(self.Bottle) then self.Bottle:Remove() end
end

-- ------------------------------------------------------------------ the chat menu

net.Receive("TBMG_Juniper_Menu", function()
    local ent = net.ReadEntity()
    if IsValid(TBMG_JuniperMenu) then TBMG_JuniperMenu:Remove() end
    local frame = vgui.Create("DFrame")
    TBMG_JuniperMenu = frame
    frame:SetSize(330, 190)
    frame:SetPos(ScrW() / 2 - 165, ScrH() * 0.62)
    frame:SetTitle("Juniper the Dragon")
    frame:MakePopup()
    local picked = false
    local function Choose(n)
        picked = true
        if IsValid(ent) then
            net.Start("TBMG_Juniper_Pick")
            net.WriteEntity(ent)
            net.WriteUInt(n, 2)
            net.SendToServer()
        end
        frame:Close()
    end
    for n, label in ipairs({ "Talk to her", "Get eaten (she shrinks you and shows you round)", "Say goodbye" }) do
        local b = vgui.Create("DButton", frame)
        b:Dock(TOP)
        b:DockMargin(6, 6, 6, 0)
        b:SetTall(40)
        b:SetText(label)
        b.DoClick = function() Choose(n) end
    end
    frame.OnClose = function()
        if not picked then Choose(3) end
    end
end)
